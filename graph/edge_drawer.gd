extends Node2D
# Handles map input after the UI, using map-local coordinates even when zoomed.

const NO_CELL := Vector2i(-1, -1)
const PICK_RADIUS := 24.0
const DOT_COLOR := Color(0.2, 0.3, 0.4, 0.3)
const DOT_RADIUS := 1.5
# Chấm lưới lúc kéo (576 chấm) vẽ một lần ở lớp con _dots bằng một lệnh draw_multiline, chỉ bật tắt khi bắt đầu, thôi
# kéo: trước đây mỗi lần di chuột vẽ lại 576 hình tròn, làm tụt FPS rõ khi nối đường trên bản web.
var _dots: Node2D
const HOVER_COLOR := Color(0.2, 0.3, 0.4, 0.5)
const REJECT_COLOR := Color(1.0, 0.27, 0.0, 0.7)
const FERRY_PLACEABLE_FILL := Color(0.12, 0.76, 0.82, 0.22)
const FERRY_PLACEABLE_OUTLINE := Color(0.35, 0.92, 0.96, 0.85)
const REJECT_TIME := 0.4
const PLACEMENT_HINT_FONT := preload("res://assets/fonts/BeVietnamPro-Regular.ttf")
const PLACEMENT_HINT_FONT_SIZE := 14
const PLACEMENT_HINT_MAX_WIDTH := 320.0
const PLACEMENT_HINT_MARGIN := 8.0

## Chỉ cho vẽ trong ván (PLAYING, WAVE_BREAK, PAUSED), vì menu và màn hình khác để chuột đi xuyên qua.
## Scene thử tắt cờ này để chạy riêng, không cần GameManager.
@export var only_in_round := true

var active_tool: int = Types.ToolId.ROAD
var _start_cell := NO_CELL

var _painting := false
var _erasing := false
var _last_node := -1          # nút vừa tô, ô sau nối tiếp từ đây
var _last_cell := NO_CELL     # ô cuối cùng đã xử lý khi đang kéo
var _stroke_cells: Array[Vector2i] = []  # chuỗi ô trong nét kéo hiện tại để nhận diện nắn đường chéo
var _cursor := Vector2.ZERO
var _hover_cell := NO_CELL
var _reject_cell := NO_CELL
var _reject_reason := ""
var _reject_left := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_dots = Node2D.new()
	_dots.name = 'Dots'
	_dots.visible = false
	_dots.show_behind_parent = true
	_dots.draw.connect(_draw_dots)
	add_child(_dots)
	EventBus.game_started.connect(func() -> void: _on_tool_changed(Types.ToolId.ROAD))
	EventBus.game_state_changed.connect(func(_s: int) -> void: _cancel())  # bỏ thao tác dở khi tạm dừng, kết thúc
	EventBus.active_tool_changed.connect(_on_tool_changed)
	EventBus.road_changed.connect(queue_redraw)
	EventBus.ferry_routes_changed.connect(queue_redraw)
	EventBus.water_level_changed.connect(func(_level: float) -> void: queue_redraw())
	set_process(false)


func _on_tool_changed(tool_id: int) -> void:
	active_tool = tool_id
	_cancel()
	queue_redraw()


func _process(delta: float) -> void:
	_reject_left -= delta
	if _reject_left <= 0.0:
		set_process(false)
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventMouse or event is InputEventKey):
		return
	if only_in_round and not _in_round():
		return
	if event is InputEventMouse:
		_cursor = (make_input_local(event) as InputEventMouse).position
		_hover_cell = GraphManager.cell_of(_cursor)
	if event is InputEventMouseMotion:
		_on_mouse_motion()
	elif event is InputEventMouseButton:
		_on_mouse_button(event)
	else:
		_on_key(event)


func _on_mouse_motion() -> void:
	if _painting:
		_paint_to(_paint_cell())
	elif _erasing:
		_erase_to(_hover_cell)
	queue_redraw()


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and not event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_painting = false
			_stroke_cells.clear()
		if event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_RIGHT:
			_erasing = false
		_sync_dots()


func _on_mouse_button(mb: InputEventMouseButton) -> void:
	if not mb.pressed or mb.button_index not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		return
	if mb.button_index == MOUSE_BUTTON_RIGHT and (_painting or _start_cell != NO_CELL):
		_cancel()
	elif active_tool == Types.ToolId.ERASE or (active_tool == Types.ToolId.ROAD and mb.button_index == MOUSE_BUTTON_RIGHT):
		_last_cell = _hover_cell
		if GameManager.is_in_play(_cursor) and not _erase_infrastructure(_hover_cell, _cursor):
			_erasing = true
			GraphManager.remove_road(_hover_cell)
	elif mb.button_index == MOUSE_BUTTON_RIGHT:
		_cancel()
		EventBus.active_tool_changed.emit(Types.ToolId.ROAD)
	elif active_tool == Types.ToolId.ROAD:
		_start_paint()
	else:
		_place_item(_hover_cell)
	_sync_dots()
	queue_redraw()
	get_viewport().set_input_as_handled()


func _place_item(cell: Vector2i) -> void:
	if not GameManager.is_in_play(GraphManager.cell_center(cell)):
		_reject(cell, "Vị trí nằm ngoài vùng chơi đã mở.")
		return
	var placed := false
	var reason := ""
	match active_tool:
		Types.ToolId.TRAFFIC_LIGHT:
			var junction := GraphManager.road_at(cell)
			reason = _traffic_light_error(cell, junction)
			placed = reason.is_empty() and GraphManager.place_traffic_light(junction)
		Types.ToolId.ROUNDABOUT:
			reason = _roundabout_error(cell)
			placed = reason.is_empty() and GraphManager.place_roundabout_at(cell)
		Types.ToolId.FERRY, Types.ToolId.HIGHWAY:
			if _start_cell == NO_CELL:
				if _can_start_route(cell):
					_start_cell = cell
				else:
					_reject(cell, _route_start_error(cell))
				return
			if GameManager.is_in_play(GraphManager.cell_center(_start_cell)):
				if active_tool == Types.ToolId.FERRY:
					reason = _route_endpoint_error(_start_cell, cell, GraphManager.can_place_ferry(_start_cell, cell))
					placed = reason.is_empty() and GraphManager.place_ferry(_start_cell, cell)
				else:
					reason = _route_endpoint_error(_start_cell, cell)
					placed = reason.is_empty() and GraphManager.place_highway(_start_cell, cell) != -1
	if not placed:
		_reject(cell, reason)
		return
	_start_cell = NO_CELL
	_reject_reason = ""
	if active_tool == Types.ToolId.FERRY and GameManager.get_inventory(Types.Reward.FERRY) == 0:
		EventBus.active_tool_changed.emit(Types.ToolId.ROAD)


func _traffic_light_error(cell: Vector2i, junction: int) -> String:
	if GameManager.get_inventory(Types.Reward.TRAFFIC_LIGHT) <= 0:
		return "Chưa có đèn giao thông để đặt."
	if not GameManager.is_in_play(GraphManager.cell_center(cell)):
		return "Nút giao nằm ngoài vùng chơi đã mở."
	return GraphManager.get_traffic_light_placement_error(junction)


func _roundabout_error(cell: Vector2i) -> String:
	if GameManager.get_inventory(Types.Reward.ROUNDABOUT) <= 0:
		return "Chưa có bùng binh để đặt."
	if not _roundabout_in_play(cell):
		return "Vùng 2×2 phải nằm trọn trong vùng chơi."
	return GraphManager.get_roundabout_placement_error_at(cell)


func _route_start_error(cell: Vector2i) -> String:
	if active_tool == Types.ToolId.FERRY:
		if GameManager.get_inventory(Types.Reward.FERRY) <= 0:
			return "Chưa có tàu phao để đặt."
		return GraphManager.get_ferry_dock_placement_error(cell)
	if GameManager.get_inventory(Types.Reward.HIGHWAY) <= 0:
		return "Chưa có cầu cao tốc để đặt."
	if not GraphManager.can_start_highway(cell):
		return "Chọn ô đất trống hoặc ô đường làm điểm đầu cầu."
	return ""


func _route_endpoint_error(start: Vector2i, end: Vector2i, ferry_route_valid := false) -> String:
	if not GameManager.is_in_play(GraphManager.cell_center(start)):
		return "Điểm đầu nằm ngoài vùng chơi đã mở."
	if not GameManager.is_in_play(GraphManager.cell_center(end)):
		return "Điểm cuối nằm ngoài vùng chơi đã mở."
	if active_tool == Types.ToolId.FERRY:
		if GameManager.get_inventory(Types.Reward.FERRY) <= 0:
			return "Chưa có tàu phao để đặt."
		if not ferry_route_valid:
			if end == start:
				return "Hãy chọn ô bến thứ hai khác bến đầu."
			var end_reason := GraphManager.get_ferry_dock_placement_error(end)
			if not end_reason.is_empty():
				return end_reason
			return "Chọn một ô được tô sáng ở bờ đối diện để hoàn tất tuyến phà."
		return ""
	if GameManager.get_inventory(Types.Reward.HIGHWAY) <= 0:
		return "Chưa có cầu cao tốc để đặt."
	if not GraphManager.can_start_highway(end):
		return "Điểm cuối cần là ô đất trống hoặc ô đường hợp lệ."
	if not GraphManager.can_place_highway(start, end):
		return "Không thể nối cầu cao tốc tại hai điểm đã chọn."
	return ""


func _can_start_route(cell: Vector2i) -> bool:
	if active_tool == Types.ToolId.FERRY:
		return GameManager.get_inventory(Types.Reward.FERRY) > 0 and GraphManager.can_start_ferry(cell)
	return GameManager.get_inventory(Types.Reward.HIGHWAY) > 0 and GraphManager.can_start_highway(cell)


func _roundabout_in_play(center: Vector2i) -> bool:
	if not GameManager.is_in_play(GraphManager.cell_center(center)):
		return false
	for cell in GraphManager.get_roundabout_cells(center):
		if not GameManager.is_in_play(GraphManager.cell_center(cell)):
			return false
	var center_pos := GraphManager.cell_center(center)
	for offset in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		if not GameManager.is_in_play(center_pos + offset * Config.CELL_SIZE):
			return false
	return true


func _on_key(key: InputEventKey) -> void:
	if not key.pressed or key.echo:
		return
	if key.keycode == KEY_1:
		EventBus.active_tool_changed.emit(Types.ToolId.ROAD)
	elif key.keycode == KEY_2 and GameManager.get_inventory(Types.Reward.HIGHWAY) > 0:
		EventBus.active_tool_changed.emit(Types.ToolId.HIGHWAY)
	elif key.keycode == KEY_3 and GameManager.get_inventory(Types.Reward.FERRY) > 0:
		EventBus.active_tool_changed.emit(Types.ToolId.FERRY)
	elif key.keycode == KEY_4 and GameManager.get_inventory(Types.Reward.ROUNDABOUT) > 0:
		EventBus.active_tool_changed.emit(Types.ToolId.ROUNDABOUT)
	elif key.keycode == KEY_5 and GameManager.get_inventory(Types.Reward.TRAFFIC_LIGHT) > 0:
		EventBus.active_tool_changed.emit(Types.ToolId.TRAFFIC_LIGHT)
	elif key.keycode == KEY_ESCAPE and (_painting or _erasing or active_tool != Types.ToolId.ROAD):
		var pending := _start_cell != NO_CELL or _painting or _erasing
		_cancel()
		if not pending:
			EventBus.active_tool_changed.emit(Types.ToolId.ROAD)
	elif key.keycode == KEY_DELETE and _start_cell == NO_CELL and _hover_cell != NO_CELL and GameManager.is_in_play(_cursor):
		_erase_at(_hover_cell, _cursor)
	else:
		return
	get_viewport().set_input_as_handled()


func _start_paint() -> void:
	var cell := _paint_cell()
	if not GameManager.is_in_play(GraphManager.cell_center(cell)):
		_reject(cell)  # ngoài vùng đã mở
		return
	_last_node = GraphManager.extend_road(-1, cell)
	if _last_node == -1:
		_reject(cell)
		return
	_last_cell = cell
	_stroke_cells = [cell]
	_painting = true


func _paint_to(to: Vector2i) -> void:
	for cell in _cells_to(to):
		if cell == _last_cell:
			continue
		_try_collapse_corner(cell)
		var next := GraphManager.extend_road(_last_node, cell) if GameManager.is_in_play(GraphManager.cell_center(cell)) else -1
		if next == -1:
			_painting = false
			_stroke_cells.clear()
			_sync_dots()
			_reject(cell)
			return
		_last_node = next
		_last_cell = cell
		if _stroke_cells.is_empty() or _stroke_cells[-1] != cell:
			_stroke_cells.append(cell)


# Nhận diện nét kéo chéo và gập góc vuông L thành 1 cạnh chéo duy nhất
func _try_collapse_corner(to: Vector2i) -> bool:
	if _stroke_cells.size() < 2:
		return false
	var a: Vector2i = _stroke_cells[-2]
	var b: Vector2i = _stroke_cells[-1]
	var c: Vector2i = to
	
	# C phải là ô chéo của A
	if absi(c.x - a.x) != 1 or absi(c.y - a.y) != 1:
		return false
	
	# Không tự động gập góc nếu A hoặc C là điểm công trình (nhà, kho, khu)
	# để người chơi có thể chủ động rẽ thẳng vào nhà hoặc từ nhà rẽ ra mà không bị gập góc mất đoạn nối
	if GraphManager.is_point_cell(a) or GraphManager.is_point_cell(c):
		return false
	
	# B phải là ô góc vuông trung gian giữa A và C
	if not ((b.x == a.x and b.y == c.y) or (b.x == c.x and b.y == a.y)):
		return false
	
	# Đường chéo A -> C phải hợp lệ theo luật bản đồ (không bị cấn góc công trình/cổng)
	if not GraphManager.diagonal_ok(a, c):
		return false
	
	# Ô góc B phải là ô đường thuần túy được tạo trong nét vẽ, chưa có nhánh rẽ nào khác
	var b_id: int = GraphManager.road_at(b)
	if b_id == -1:
		return false
	if GraphManager.is_point_cell(b) or GraphManager.is_gate_cell(b) or GraphManager.is_lot_cell(b):
		return false
	if GraphManager.get_edges_of(b_id).size() > 1:
		return false # B đã có đường khác rẽ vào, không được phá vỡ
	
	# Hợp lệ: Gỡ bỏ góc B, trả lại 1 hạn mức đường và nối thẳng chéo A -> C
	GraphManager.remove_road(b)
	_stroke_cells.pop_back()
	_last_node = GraphManager.get_node_at_cell(a)
	_last_cell = a
	return true


func _erase_to(to: Vector2i) -> void:
	for cell in _cells_to(to):
		_last_cell = cell
		var pos := _cursor if cell == to else GraphManager.cell_center(cell)
		if not GameManager.is_in_play(pos):
			continue
		if _erase_infrastructure(cell, pos):
			_erasing = false
			_sync_dots()
			return
		GraphManager.remove_road(cell)


func _erase_at(cell: Vector2i, position_on_map: Vector2) -> void:
	if GameManager.is_in_play(position_on_map) and not _erase_infrastructure(cell, position_on_map):
		GraphManager.remove_road(cell)


func _erase_infrastructure(cell: Vector2i, position_on_map: Vector2) -> bool:
	var highway := GraphManager.highway_at_position(position_on_map)
	if highway != -1:
		return GraphManager.remove_highway(highway)
	var ring := GraphManager.roundabout_at_cell(cell)
	if ring != -1:
		return GraphManager.remove_roundabout(ring)
	if GraphManager.remove_traffic_light(GraphManager.road_at(cell)):
		return true
	return GraphManager.remove_ferry_at_cell(cell)


# Các ô từ _last_cell tới to, mỗi bước sang ô kề, để chuột lia nhanh không làm đứt đường.
func _cells_to(to: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var steps := maxi(absi(to.x - _last_cell.x), absi(to.y - _last_cell.y))
	for i in range(1, steps + 1):
		out.append(Vector2i(Vector2(_last_cell).lerp(Vector2(to), float(i) / steps).round()))
	return out


# Ô dưới con trỏ khi tô; con trỏ chạm vào một điểm thì lấy ô của điểm đó.
func _paint_cell() -> Vector2i:
	var point := _node_at(_cursor)
	return GraphManager.cell_of(GraphManager.get_map_node(point).pos) if point != -1 else _hover_cell


func _draw() -> void:
	if active_tool == Types.ToolId.FERRY:
		_draw_ferry_preview()
	elif active_tool == Types.ToolId.HIGHWAY:
		_draw_highway_preview()
	elif _hover_cell != NO_CELL:
		var outline := _cell_rect(_hover_cell)
		var color := HOVER_COLOR
		var draw_roundabout := false
		if active_tool == Types.ToolId.TRAFFIC_LIGHT:
			color = _preview_color(GameManager.get_inventory(Types.Reward.TRAFFIC_LIGHT) > 0
				and GameManager.is_in_play(GraphManager.cell_center(_hover_cell))
				and GraphManager.can_place_traffic_light(GraphManager.road_at(_hover_cell)))
		elif active_tool == Types.ToolId.ROUNDABOUT:
			draw_roundabout = true
			color = _preview_color(GameManager.get_inventory(Types.Reward.ROUNDABOUT) > 0
				and _roundabout_in_play(_hover_cell)
				and GraphManager.can_place_roundabout_at(_hover_cell))
		if draw_roundabout:
			var size := Vector2.ONE * Config.CELL_SIZE * 2.0
			var square := Rect2(GraphManager.cell_center(_hover_cell) - size / 2.0, size)
			draw_rect(square, color, false, 2.0)
		else:
			draw_rect(outline, color, false, 2.0)
		if active_tool == Types.ToolId.TRAFFIC_LIGHT:
			var traffic_reason := _traffic_light_error(_hover_cell, GraphManager.road_at(_hover_cell))
			if not traffic_reason.is_empty():
				_draw_placement_hint(traffic_reason, GraphManager.cell_center(_hover_cell))
		elif active_tool == Types.ToolId.ROUNDABOUT:
			var roundabout_reason := _roundabout_error(_hover_cell)
			if not roundabout_reason.is_empty():
				_draw_placement_hint(roundabout_reason, GraphManager.cell_center(_hover_cell))
	if _reject_left > 0.0:
		draw_rect(_cell_rect(_reject_cell), REJECT_COLOR)
		if not _reject_reason.is_empty():
			_draw_placement_hint(_reject_reason, GraphManager.cell_center(_reject_cell))


func _draw_placement_hint(text: String, anchor: Vector2) -> void:
	var map_width := Config.GRID_COLS * Config.CELL_SIZE
	var text_width := minf(PLACEMENT_HINT_MAX_WIDTH, map_width - PLACEMENT_HINT_MARGIN * 2.0 - 18.0)
	var lines := _wrap_placement_hint(PLACEMENT_HINT_FONT, text, text_width, PLACEMENT_HINT_FONT_SIZE)
	var line_height := PLACEMENT_HINT_FONT.get_height(PLACEMENT_HINT_FONT_SIZE)
	var box_width := 0.0
	for line in lines:
		box_width = maxf(box_width,
				PLACEMENT_HINT_FONT.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, PLACEMENT_HINT_FONT_SIZE).x)
	var box_size := Vector2(box_width + 18.0, line_height * lines.size() + 10.0)
	var pos := anchor + Vector2(20.0, -box_size.y - 12.0)
	pos.x = clampf(pos.x, PLACEMENT_HINT_MARGIN, map_width - box_size.x - PLACEMENT_HINT_MARGIN)
	pos.y = clampf(pos.y, PLACEMENT_HINT_MARGIN,
			Config.GRID_ROWS * Config.CELL_SIZE - box_size.y - PLACEMENT_HINT_MARGIN)
	draw_rect(Rect2(pos, box_size), Color("#142331"))
	draw_rect(Rect2(pos, box_size), Color("#557086"), false, 1.0)
	for i in lines.size():
		var baseline := pos.y + 5.0 + PLACEMENT_HINT_FONT.get_ascent(PLACEMENT_HINT_FONT_SIZE) + line_height * i
		draw_string(PLACEMENT_HINT_FONT, Vector2(pos.x + 9.0, baseline), lines[i],
				HORIZONTAL_ALIGNMENT_LEFT, -1, PLACEMENT_HINT_FONT_SIZE, Color("#f2f8ff"))


static func _wrap_placement_hint(font: Font, text: String, max_width: float, font_size: int) -> PackedStringArray:
	var lines := PackedStringArray()
	var current := ""
	for word in text.split(" ", false):
		var candidate := word if current.is_empty() else current + " " + word
		if not current.is_empty() \
				and font.get_string_size(candidate, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > max_width:
			lines.append(current)
			current = word
		else:
			current = candidate
	if not current.is_empty():
		lines.append(current)
	return lines


func _preview_color(valid: bool) -> Color:
	return Color(0.25, 0.85, 1.0, 0.85) if valid else REJECT_COLOR


func _draw_highway_preview() -> void:
	if _start_cell == NO_CELL:
		if _hover_cell != NO_CELL:
			var reason := "Vị trí nằm ngoài vùng chơi đã mở." if not GameManager.is_in_play(GraphManager.cell_center(_hover_cell)) \
					else _route_start_error(_hover_cell)
			var valid := reason.is_empty()
			draw_circle(GraphManager.cell_center(_hover_cell), 8.0, _preview_color(valid), false, 2.0)
			if not reason.is_empty():
				_draw_placement_hint(reason, GraphManager.cell_center(_hover_cell))
		return
	var start := GraphManager.cell_center(_start_cell)
	draw_circle(start, 8.0, _preview_color(true), false, 2.0)
	if _hover_cell == NO_CELL or _hover_cell == _start_cell:
		return
	var points := GraphManager.get_highway_preview_points(_start_cell, _hover_cell)
	var end := GraphManager.cell_center(_hover_cell)
	var reason := _route_endpoint_error(_start_cell, _hover_cell)
	var valid := reason.is_empty() and not points.is_empty()
	var color := _preview_color(valid)
	if valid:
		draw_polyline(points, color, 5.0, true)
	else:
		draw_dashed_line(start, end, color, 3.0, 8.0)
	draw_circle(end, 8.0, color, false, 2.0)
	if not reason.is_empty():
		_draw_placement_hint(reason, GraphManager.cell_center(_hover_cell))


func _draw_ferry_preview() -> void:
	var time_sec := Time.get_ticks_msec() / 1000.0
	var pulse := 0.8 + 0.2 * sin(time_sec * 5.0)
	_draw_ferry_placement_highlights()

	if _start_cell != NO_CELL:
		var p_start: Vector2 = GraphManager.ferry_endpoint_position(_start_cell)
		# Bến bờ A đã chọn
		draw_circle(p_start, 13.0 * pulse, Color(0.15, 0.65, 0.85, 0.4))
		draw_circle(p_start, 7.0, Color(0.2, 0.8, 1.0, 0.9))

		# Đường nối preview sang bờ B / con trỏ
		if _hover_cell != NO_CELL and _hover_cell != _start_cell:
			var p_hover: Vector2 = GraphManager.ferry_endpoint_position(_hover_cell)
			var pts: PackedVector2Array = GraphManager.get_ferry_preview_points(_start_cell, _hover_cell)
			var reason := _route_endpoint_error(_start_cell, _hover_cell, not pts.is_empty())
			var valid := reason.is_empty() and not pts.is_empty()
			var col: Color = Color(0.25, 0.85, 1.0, 0.85) if valid else Color(1.0, 0.3, 0.2, 0.75)

			if valid and pts.size() >= 2:
				for i in range(pts.size() - 1):
					var p1 := pts[i]
					var p2 := pts[i + 1]
					var d := p1.distance_to(p2)
					var steps := maxi(2, int(d / 14.0))
					for s in steps:
						if s % 2 == 0:
							var t1 := float(s) / steps
							var t2 := float(s + 1) / steps
							draw_line(p1.lerp(p2, t1), p1.lerp(p2, t2), col, 2.5)
			else:
				var dist := p_start.distance_to(p_hover)
				var steps := maxi(3, int(dist / 14.0))
				for s in steps:
					if s % 2 == 0:
						var pt1 := p_start.lerp(p_hover, float(s) / steps)
						var pt2 := p_start.lerp(p_hover, float(s + 1) / steps)
						draw_line(pt1, pt2, col, 2.5)

			draw_circle(p_hover, 8.0, col, false, 2.0)
			if not reason.is_empty():
				_draw_placement_hint(reason, p_hover)
	else:
		if _hover_cell != NO_CELL:
			if not GameManager.is_in_play(GraphManager.cell_center(_hover_cell)):
				draw_rect(_cell_rect(_hover_cell), REJECT_COLOR, false, 2.0)
				_draw_placement_hint("Vị trí nằm ngoài vùng chơi đã mở.", GraphManager.cell_center(_hover_cell))
				return
			var p_hover: Vector2 = GraphManager.ferry_endpoint_position(_hover_cell)
			var reason := _route_start_error(_hover_cell)
			var is_road := reason.is_empty()
			if is_road:
				# Gợi ý ô đường hợp lệ để bắt đầu đặt bến phà
				draw_circle(p_hover, 8.0, Color(0.2, 0.8, 1.0, 0.9), false, 2.5)
			else:
				# Ô đất trống hoặc nước: không thể bắt đầu từ đây
				draw_rect(_cell_rect(_hover_cell), Color(0.6, 0.6, 0.6, 0.3), false, 1.5)
				_draw_placement_hint(reason, p_hover)


func _draw_ferry_placement_highlights() -> void:
	if GameManager.get_inventory(Types.Reward.FERRY) <= 0:
		return
	for y in Config.GRID_ROWS:
		for x in Config.GRID_COLS:
			var cell := Vector2i(x, y)
			if not GameManager.is_in_play(GraphManager.cell_center(cell)):
				continue
			var valid := GraphManager.can_start_ferry(cell) if _start_cell == NO_CELL \
					else GraphManager.can_place_ferry(_start_cell, cell)
			if valid:
				var rect := _cell_rect(cell)
				draw_rect(rect, FERRY_PLACEABLE_FILL)
				draw_rect(rect, FERRY_PLACEABLE_OUTLINE, false, 1.5)


# Chấm lưới hiện trong lúc kéo tô hoặc xóa.
func _sync_dots() -> void:
	if _dots != null:
		_dots.visible = _painting or _erasing


func _draw_dots() -> void:
	var segs := PackedVector2Array()
	for y in Config.GRID_ROWS:
		for x in Config.GRID_COLS:
			var c := GraphManager.cell_center(Vector2i(x, y))
			segs.append(c - Vector2(DOT_RADIUS, 0.0))
			segs.append(c + Vector2(DOT_RADIUS, 0.0))
	_dots.draw_multiline(segs, DOT_COLOR, DOT_RADIUS * 2.0)


func _cell_rect(cell: Vector2i) -> Rect2:
	return Rect2(Vector2(cell * Config.CELL_SIZE), Vector2.ONE * Config.CELL_SIZE)


func _cancel() -> void:
	_painting = false
	_erasing = false
	_stroke_cells.clear()
	_sync_dots()
	_hover_cell = NO_CELL
	_start_cell = NO_CELL
	_reject_reason = ""
	_reject_left = 0.0
	queue_redraw()


func _reject(cell: Vector2i, reason := "") -> void:
	_reject_cell = cell
	_reject_reason = reason
	_reject_left = REJECT_TIME
	set_process(true)


func _in_round() -> bool:
	return GameManager.state in [
		Types.GameState.PLAYING,
		Types.GameState.WAVE_BREAK,
		Types.GameState.PAUSED,
	]


# Điểm gần nhất trong bán kính PICK_RADIUS, hoặc -1.
func _node_at(p: Vector2) -> int:
	var best := -1
	var best_d := PICK_RADIUS
	for id in GraphManager.get_node_ids():
		var n := GraphManager.get_map_node(id)
		if n != null and n.pos.distance_to(p) < best_d:
			best_d = n.pos.distance_to(p)
			best = id
	return best
