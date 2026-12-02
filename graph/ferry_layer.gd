extends Node2D
# FerryLayer (Feature D: Minimalist Ferry Docks & Stationed Pontoon Ferry)
# Thiết kế tối giản phong cách Mini Motorways:
# - Bến phà đứng yên tĩnh lặng tại 2 bờ (chỗ đón và chỗ trả).
# - Không vẽ vạch kẻ thẳng luồng hàng hải cắt qua sông.
# - Tàu phao neo đậu cố định tại bến khi chưa có xe qua lại.

const DOCK_TILE_COLOR := Color("#37474f")
const DOCK_TILE_BORDER := Color("#263238")
const DOCK_TILE_DECK := Color("#607d8b")
const DOCK_TILE_EDGE := Color("#fbc02d")
const BOLLARD_COLOR := Color("#20282c")
const INACTIVE_DOCK_COLOR := Color("#626b70")
const INACTIVE_MARKER_COLOR := Color("#f5b86b")
const STATUS_ICON_BACKGROUND := Color("#263238")
const WAIT_ICON_COLOR := Color("#fff3df")
const OUT_OF_ORDER_ICON_COLOR := Color("#ff5555")
const FERRY_SIZE := Vector2(28, 18)

var _ferry_texture: Texture2D = null
var _dock_overlay: Node2D
var _dock_border_active: StyleBoxFlat
var _dock_deck_active: StyleBoxFlat
var _dock_border_inactive: StyleBoxFlat
var _dock_deck_inactive: StyleBoxFlat

func _ready() -> void:
	z_index = -4  # phà trên mặt nước, dưới đường cầu và phương tiện
	if ResourceLoader.exists("res://assets/icons/pontoon_ferry.svg"):
		_ferry_texture = load("res://assets/icons/pontoon_ferry.svg")
	_dock_border_active = _rounded_dock_style(DOCK_TILE_BORDER)
	_dock_deck_active = _rounded_dock_style(DOCK_TILE_DECK)
	_dock_border_inactive = _rounded_dock_style(_with_alpha(INACTIVE_DOCK_COLOR.darkened(0.35), 0.55))
	_dock_deck_inactive = _rounded_dock_style(_with_alpha(INACTIVE_DOCK_COLOR, 0.55))

	_dock_overlay = Node2D.new()
	_dock_overlay.name = "DockOverlay"
	_dock_overlay.z_index = 3  # z hiệu dụng -1: trên nước, dưới đường và junction
	_dock_overlay.draw.connect(_draw_docks.bind(_dock_overlay))
	add_child(_dock_overlay)

	EventBus.ferry_routes_changed.connect(_queue_redraw_layers)
	EventBus.road_changed.connect(_queue_redraw_layers)
	EventBus.game_started.connect(_queue_redraw_layers)
	EventBus.water_level_changed.connect(func(_l: float) -> void: _queue_redraw_layers())

func _queue_redraw_layers() -> void:
	queue_redraw()
	if is_instance_valid(_dock_overlay):
		_dock_overlay.queue_redraw()

func _process(_delta: float) -> void:
	# Cập nhật hiển thị khi có xe qua lại trên phà
	var routes := GraphManager.get_ferry_routes()
	if not routes.is_empty():
		queue_redraw()
		if is_instance_valid(_dock_overlay):
			_dock_overlay.queue_redraw()

func _draw() -> void:
	var routes := GraphManager.get_ferry_routes()
	if routes.is_empty():
		return

	# Vẽ phà trên mặt nước; bến dưới đường để không che lối đi.
	var drawn_routes := {}
	if has_node("/root/RescueManager"):
		var vessels: Array = RescueManager.get_ferry_vessels()
		for fv in vessels:
			drawn_routes[fv.route_id] = true
			_draw_ferry_vessel(fv)

	# Fallback vẽ tàu đứng yên nếu RescueManager chưa khởi tạo tàu
	for r in routes:
		var rid: int = r.get("edge_id", -1)
		if not drawn_routes.has(rid):
			var pos_a: Vector2 = r.get("pos_a", Vector2.ZERO)
			var pos_b: Vector2 = r.get("pos_b", Vector2.ZERO)
			var route_nodes: Array = r.get("route_nodes", [])
			var first_water = GraphManager.get_map_node(route_nodes[1]) if route_nodes.size() >= 3 else null
			var next_water = GraphManager.get_map_node(route_nodes[2]) if route_nodes.size() >= 4 else first_water
			var dock_wait_pos: Vector2 = first_water.pos if first_water != null else pos_a
			if first_water != null and next_water != null and first_water != next_water:
				dock_wait_pos = first_water.pos.move_toward(next_water.pos,
						minf(18.0, first_water.pos.distance_to(next_water.pos) * 0.5))
			var dir_a: Vector2 = dock_wait_pos.direction_to(next_water.pos) if next_water != null else Vector2.ZERO
			if dir_a == Vector2.ZERO:
				dir_a = GraphManager.get_shore_river_direction(r.cell_a)
			_draw_stationed_ferry(dock_wait_pos, dir_a, r.get("open", true))

func _draw_docks(canvas: CanvasItem) -> void:
	var hovered_cell := GraphManager.cell_of(get_global_mouse_position())
	var waiting_routes := {}
	if has_node("/root/RescueManager"):
		for vessel in RescueManager.get_ferry_vessels():
			if vessel.dwell_timer > 0.0 and not vessel.is_sailing():
				waiting_routes[vessel.route_id] = true

	for r in GraphManager.get_ferry_routes():
		var route_nodes: Array = r.get("route_nodes", [])
		var first_water = GraphManager.get_map_node(route_nodes[1]) if route_nodes.size() >= 3 else null
		var last_water = GraphManager.get_map_node(route_nodes[-2]) if route_nodes.size() >= 3 else null
		var dir_a := Vector2.ZERO
		if first_water != null:
			dir_a = Vector2(GraphManager._water_cell(route_nodes[1]) - r.cell_a).normalized()
		if dir_a == Vector2.ZERO:
			dir_a = r.pos_a.direction_to(r.pos_b)
		var dir_b := Vector2.ZERO
		if last_water != null:
			dir_b = Vector2(GraphManager._water_cell(route_nodes[-2]) - r.cell_b).normalized()
		if dir_b == Vector2.ZERO:
			dir_b = r.pos_b.direction_to(r.pos_a)
		var access_a = GraphManager.get_map_node(r.get("access_road_a", -1))
		var access_b = GraphManager.get_map_node(r.get("access_road_b", -1))
		var active: bool = r.get("open", true)
		_draw_single_tile_dock(canvas, r.pos_a, dir_a, access_a.pos if access_a != null else r.pos_a, active)
		_draw_single_tile_dock(canvas, r.pos_b, dir_b, access_b.pos if access_b != null else r.pos_b, active)
		var is_waiting: bool = waiting_routes.has(r.get("edge_id", -1))
		if hovered_cell == r.cell_a:
			_draw_dock_status_icon(canvas, r.pos_a, active, is_waiting)
		elif hovered_cell == r.cell_b:
			_draw_dock_status_icon(canvas, r.pos_b, active, is_waiting)

func _draw_ferry_vessel(fv) -> void:
	var pos: Vector2 = fv.position
	var heading: Vector2 = fv.heading
	var active: bool = fv.route_dict.get("open", true)
	var traversing: bool = fv.is_traversing()
	if traversing and active:
		_draw_vessel_wake(pos, heading)
	_draw_stationed_ferry(pos, heading, active)

func _draw_dock_status_icon(canvas: CanvasItem, pos: Vector2, active: bool, is_waiting: bool) -> void:
	if not active:
		_draw_out_of_order_icon(canvas, pos + Vector2(0.0, -23.0))
	elif is_waiting:
		_draw_waiting_icon(canvas, pos + Vector2(0.0, -23.0))

func _draw_waiting_icon(canvas: CanvasItem, center: Vector2) -> void:
	canvas.draw_circle(center, 10.0, STATUS_ICON_BACKGROUND)
	canvas.draw_circle(center, 7.0, WAIT_ICON_COLOR, false, 1.8)
	canvas.draw_line(center, center + Vector2(0.0, -4.0), WAIT_ICON_COLOR, 1.8)
	canvas.draw_line(center, center + Vector2(3.5, 3.5), WAIT_ICON_COLOR, 1.8)

func _draw_out_of_order_icon(canvas: CanvasItem, center: Vector2) -> void:
	canvas.draw_circle(center, 10.0, STATUS_ICON_BACKGROUND)
	canvas.draw_circle(center, 7.0, OUT_OF_ORDER_ICON_COLOR, false, 1.8)
	canvas.draw_line(center + Vector2(-5.0, -5.0), center + Vector2(5.0, 5.0),
			OUT_OF_ORDER_ICON_COLOR, 2.2)

func _draw_vessel_wake(pos: Vector2, heading: Vector2) -> void:
	var wake_color := Color(1.0, 1.0, 1.0, 0.42)
	var rear := pos - heading * 10.0
	var normal := heading.rotated(PI / 2.0)
	draw_line(rear - heading * 2.0, rear - heading * 10.0 + normal * 6.0, wake_color, 1.2)
	draw_line(rear - heading * 2.0, rear - heading * 10.0 - normal * 6.0, wake_color, 1.2)

func _draw_single_tile_dock(canvas: CanvasItem, pos: Vector2, water_dir: Vector2, access_pos: Vector2, active: bool) -> void:
	if water_dir.is_zero_approx():
		water_dir = Vector2.RIGHT
	water_dir = water_dir.normalized()
	var access_dir := pos.direction_to(access_pos)
	if access_dir.is_zero_approx():
		access_dir = -water_dir

	var edge_color := DOCK_TILE_EDGE if active else _with_alpha(INACTIVE_MARKER_COLOR.darkened(0.25), 0.55)
	var border_color := DOCK_TILE_BORDER if active else _with_alpha(INACTIVE_DOCK_COLOR.darkened(0.35), 0.55)
	var gangway_color := DOCK_TILE_DECK if active else _with_alpha(INACTIVE_DOCK_COLOR, 0.55)
	var bollard_color := BOLLARD_COLOR if active else _with_alpha(BOLLARD_COLOR, 0.55)
	canvas.draw_line(pos + access_dir * 32.0, pos + access_dir * 14.0, border_color, 20.0)
	canvas.draw_line(pos + access_dir * 32.0, pos + access_dir * 14.0,
			gangway_color, 15.0)

	canvas.draw_set_transform(pos, water_dir.angle(), Vector2.ONE)
	canvas.draw_style_box(_dock_border_active if active else _dock_border_inactive,
			Rect2(-20.0, -16.0, 40.0, 32.0))
	canvas.draw_style_box(_dock_deck_active if active else _dock_deck_inactive,
			Rect2(-17.0, -13.0, 34.0, 26.0))
	canvas.draw_line(Vector2(13.0, 12.0), Vector2(13.0, -12.0), edge_color, 2.0)
	canvas.draw_circle(Vector2(16.0, 12.0), 2.0, bollard_color)
	canvas.draw_circle(Vector2(16.0, -12.0), 2.0, bollard_color)
	canvas.draw_set_transform(Vector2.ZERO)

func _with_alpha(color: Color, alpha: float) -> Color:
	color.a *= alpha
	return color

func _rounded_dock_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(4)
	return style

# Vẽ tàu phao neo đậu đứng yên tại bến (không dập dềnh)
func _draw_stationed_ferry(at: Vector2, heading: Vector2, active: bool = true) -> void:
	draw_set_transform(at, heading.angle(), Vector2.ONE)
	var tint := Color.WHITE if active else Color(0.52, 0.56, 0.59, 0.55)
	if _ferry_texture != null:
		draw_texture_rect(_ferry_texture, Rect2(-FERRY_SIZE / 2.0, FERRY_SIZE), false, tint)
	else:
		var hull_color := Color("#2b4f63") if active else Color(0.28, 0.33, 0.36, 0.55)
		var cabin_color := Color("#cfd8dc") if active else Color(0.55, 0.60, 0.62, 0.55)
		draw_rect(Rect2(-FERRY_SIZE.x / 2.0, -FERRY_SIZE.y / 2.0, FERRY_SIZE.x, FERRY_SIZE.y), hull_color)
		draw_rect(Rect2(-FERRY_SIZE.x / 2.0 + 3, -FERRY_SIZE.y / 2.0 + 3, FERRY_SIZE.x - 6, FERRY_SIZE.y - 6), cabin_color)
	draw_set_transform(Vector2.ZERO)
