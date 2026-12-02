extends Node
# Test tự động cho kẹt xe (RescueManager.congestion_factor, junction_kind, light_green, congestion_penalty, GraphManager.find_path có edge_penalty).
# Chạy headless (từ thư mục project):
#   Godot_v4.7.2-stable_win64_console.exe --headless --fixed-fps 60 --path . res://tests/test_traffic_auto.tscn
# Thoát với mã 0 nếu mọi kiểm tra đạt, 1 nếu có kiểm tra trượt.

const FIXTURE_MAP := 'res://data/map_01.json'
const JunctionLayerScript := preload('res://graph/junction_layer.gd')
const EdgeDrawerScript := preload('res://graph/edge_drawer.gd')
const HINT_FONT := preload('res://assets/fonts/BeVietnamPro-Regular.ttf')

var _passed := 0
var _failed := 0
var _cars: Array = []


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_placement_hint_text()
	GraphManager.load_map(FIXTURE_MAP)
	EventBus.game_started.emit()
	_test_follow()
	_test_motorbike_lanes()
	_test_junction()
	_test_ring()
	_test_light()
	_test_yield_point()
	_test_penalty()
	await _test_debug_congestion()
	for c in _cars:
		c.free()
	print('\nKết quả: %d đạt, %d trượt' % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _test_placement_hint_text() -> void:
	print('\n== Chữ hướng dẫn đặt item')
	var max_width := 180.0
	var lines := EdgeDrawerScript._wrap_placement_hint(
			HINT_FONT, 'Footprint 2×2 bị công trình hoặc bãi đỗ chặn.', max_width, 14)
	var all_fit := not lines.is_empty()
	for line in lines:
		all_fit = all_fit and HINT_FONT.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x <= max_width
	_check(lines.size() > 1 and all_fit, 'thông báo tiếng Việt tự xuống dòng trong khung giới hạn')


# Ngã ba chữ T ở ô (19, 14): nhánh tây (18, 14), nhánh đông (20, 14), nhánh bắc (19, 13).
func _t_junction() -> Dictionary:
	var w := GraphManager.extend_road(-1, Vector2i(18, 14))
	var j := GraphManager.extend_road(w, Vector2i(19, 14))
	var e := GraphManager.extend_road(j, Vector2i(20, 14))
	var n := GraphManager.extend_road(j, Vector2i(19, 13))
	return {w = w, j = j, e = e, n = n}


func _edge_between(a: int, b: int) -> int:
	for eid in GraphManager.get_edges_of(a):
		if GraphManager.get_edge(eid).other_end(a) == b:
			return eid
	return -1


# Xe giả đang chạy từ node a tới node b, đặt ở vị trí pos.
func _car(id: int, pos: Vector2, a: int, b: int, state: int = Types.VehicleState.EN_ROUTE):
	var v = RescueManager.Vehicle.new()
	v.id = id
	v.position = pos
	v.heading = pos.direction_to(GraphManager.get_map_node(b).pos)
	v.state_id = state
	var p := PathResult.new()
	p.found = true
	p.node_ids.append(a)
	p.node_ids.append(b)
	p.edge_ids.append(_edge_between(a, b))
	v.path = p
	v.path_index = 0
	_cars.append(v)
	return v


func _test_follow() -> void:
	print('\n== Bám đuôi')
	var t := _t_junction()
	var jp: Vector2 = GraphManager.get_map_node(t.j).pos
	var start: Vector2 = GraphManager.get_map_node(t.w).pos
	var a = _car(1, start, t.w, t.j)
	var near = _car(2, start + Vector2(26, 0), t.w, t.j)
	var close = _car(3, start + Vector2(14, 0), t.w, t.j)
	var opposite = _car(4, jp, t.j, t.w)
	opposite.position = start + Vector2(26, 0)
	var behind = _car(5, start - Vector2(20, 0), t.w, t.j)
	var parked = _car(6, start + Vector2(14, 0), t.w, t.j, Types.VehicleState.DELIVERING)
	_check(RescueManager.congestion_factor(a, [a, near]) == RescueManager.FOLLOW_SLOW, 'xe phía trước cùng làn cách 26 px: chạy chậm 50%')
	_check(RescueManager.congestion_factor(a, [a, close]) == 0.0, 'cách 14 px: dừng chờ')
	_check(RescueManager.congestion_factor(a, [a, opposite]) == 1.0, 'xe ngược chiều ở làn bên kia không làm chậm')
	_check(RescueManager.congestion_factor(a, [a, behind]) == 1.0, 'xe phía sau không làm chậm')
	_check(RescueManager.congestion_factor(a, [a, parked]) == 1.0, 'xe đang dỡ hàng không chặn xe chỉ đi ngang')
	var unloading = _car(7, GraphManager.get_map_node(t.j).pos, t.w, t.j, Types.VehicleState.DELIVERING)
	unloading.current_node = t.j
	unloading.dest = t.j
	var queued = _car(8, GraphManager.get_map_node(t.j).pos - Vector2(25, 0), t.w, t.j)
	queued.dest = t.j
	queued.request = RescueManager.SosRequest.new()
	_check(RescueManager.congestion_factor(queued, [queued, unloading]) == 0.0, 'xe tới cùng SOS chờ xe trước dỡ hàng xong')


func _test_motorbike_lanes() -> void:
	print('\n== Xe máy 2 xe/làn, vượt nhau, đi sau ô tô/xe tải')
	var t := _t_junction()
	var start: Vector2 = GraphManager.get_map_node(t.w).pos
	var bike_a = _car(50, start, t.w, t.j)
	bike_a.type = Types.VehicleType.MOTORBIKE
	bike_a._bike_slot = 1
	var bike_b = _car(51, start + Vector2(12, 0), t.w, t.j)
	bike_b.type = Types.VehicleType.MOTORBIKE
	bike_b._bike_slot = -1
	_check(RescueManager.congestion_factor(bike_a, [bike_a, bike_b]) == 1.0,
			'2 xe máy khác tiểu làn đi song song không cản nhau')

	var bike_c = _car(52, start, t.w, t.j)
	bike_c.type = Types.VehicleType.MOTORBIKE
	bike_c._bike_slot = 1
	var bike_slow = _car(53, start + Vector2(18, 0), t.w, t.j)
	bike_slow.type = Types.VehicleType.MOTORBIKE
	bike_slow._bike_slot = 1
	var pass_factor := RescueManager.congestion_factor(bike_c, [bike_c, bike_slow], true)
	_check(bike_c._bike_slot == -1 and pass_factor == 1.0 and bike_c.traffic_stop_distance == INF,
			'xe máy tự chuyển tiểu làn để vượt xe máy phía trước')

	var bike_d = _car(54, start, t.w, t.j)
	bike_d.type = Types.VehicleType.MOTORBIKE
	bike_d._bike_slot = 1
	var car_front = _car(55, start + Vector2(18, 0), t.w, t.j)
	car_front.type = Types.VehicleType.CAR
	var behind_car := RescueManager.congestion_factor(bike_d, [bike_d, car_front], true)
	_check(bike_d._bike_slot == 1 and bike_d.traffic_stop_distance < INF and RescueManager.congestion_factor(bike_d, [bike_d, car_front]) == 0.0,
			'xe máy gặp ô tô phía trước không vượt mà phải đi đằng sau (%s)' % behind_car)

	var bike_e = _car(56, start, t.w, t.j)
	bike_e.type = Types.VehicleType.MOTORBIKE
	bike_e._bike_slot = 1
	var bike_left = _car(57, start + Vector2(18, 0), t.w, t.j)
	bike_left.type = Types.VehicleType.MOTORBIKE
	bike_left._bike_slot = -1
	var bike_right = _car(58, start + Vector2(18, 0), t.w, t.j)
	bike_right._bike_slot = 1
	bike_right.type = Types.VehicleType.MOTORBIKE
	_check(RescueManager.congestion_factor(bike_e, [bike_e, bike_left, bike_right], true) <= RescueManager.FOLLOW_SLOW
			and bike_e.traffic_stop_distance < INF
			and RescueManager.congestion_factor(bike_e, [bike_e, bike_left, bike_right]) == 0.0,
			'2 tiểu làn đều có xe máy phía trước: xe máy thứ 3 xếp sau')


# Ngã ba đường tự thành vòng xoay: xe sắp vào chỉ nhường xe đang ở trong vòng, không còn luật ai gần hơn đi trước.
func _test_junction() -> void:
	print('\n== Ngã ba một ô: nhường theo khoảng cách (không phải vòng xoay)')
	GraphManager.load_map(FIXTURE_MAP)
	EventBus.game_started.emit()
	var t := _t_junction()
	_check(GraphManager.get_edges_of(t.j).size() == 3, 'ô (19, 14) là ngã ba')
	_check(RescueManager.junction_kind(t.j) == RescueManager.JUNCTION_YIELD, 'ngã ba một ô chỉ là giao lộ: nhường theo khoảng cách')
	_check(RescueManager.junction_kind(t.w) == RescueManager.JUNCTION_NONE, 'đầu đường không phải nút giao')
	var clear_approach = _car(9, GraphManager.get_map_node(t.w).pos, t.w, t.j)
	clear_approach.type = Types.VehicleType.TRUCK
	clear_approach.path.node_ids.append(t.e)
	clear_approach.path.edge_ids.append(_edge_between(t.j, t.e))
	clear_approach.current_speed = Config.base_speed(clear_approach.type)
	var clear_speed: float = clear_approach._lookahead_speed_limit(
			35.0, Config.BRAKING[clear_approach.type], 1.0 / 60.0)
	_check(clear_speed >= Config.base_speed(clear_approach.type) * 0.99,
			'junction trống không làm xe giảm tốc vô cớ')
	var jp: Vector2 = GraphManager.get_map_node(t.j).pos
	var west = _car(10, jp - Vector2(35, 0), t.w, t.j)
	var inside = _car(11, jp - Vector2(0, 18), t.n, t.j)
	var blocked_factor: float = RescueManager.congestion_factor(
			clear_approach, [clear_approach, inside], true)
	var blocked_speed: float = clear_approach._approach_speed(
			0.0, clear_approach.traffic_stop_distance, Config.BRAKING[clear_approach.type], 1.0 / 60.0)
	_check(blocked_factor == 1.0 and clear_approach.traffic_stop_distance < INF
			and blocked_speed < clear_speed,
			'xe giảm tốc khi xe cắt ngang đang chiếm junction')
	_check(RescueManager.congestion_factor(west, [west, inside]) == 0.0, 'xe đang ở trong ngã ba được đi trước, xe sắp vào phải chờ')
	var far_north = _car(12, jp - Vector2(0, 42), t.n, t.j)
	_check(RescueManager.congestion_factor(west, [west, far_north]) == 1.0
			and RescueManager.congestion_factor(far_north, [west, far_north]) == 0.0, 'xe gần ngã ba hơn đi trước, xe xa hơn nhường')
	var layer = JunctionLayerScript.new()
	add_child(layer)
	_check(layer._rings.is_empty() and layer._lights.is_empty(), 'ngã ba một ô không vẽ vòng xoay, không đèn')
	layer.free()


# Vòng đường thường không tự kích hoạt luật roundabout; chỉ item đặt hợp lệ mới làm vậy.
func _test_ring() -> void:
	print('\n== Roundabout chỉ có hiệu lực khi đặt item')
	GraphManager.load_map(FIXTURE_MAP)
	EventBus.game_started.emit()
	_clear_item_inventory(Types.Reward.ROUNDABOUT)
	var loop := [Vector2i(6, 15), Vector2i(7, 15), Vector2i(7, 16), Vector2i(6, 16)]
	var last := -1
	for cell in loop:
		last = GraphManager.extend_road(last, cell)
	GraphManager.extend_road(last, loop[0])
	var loop_node := GraphManager.road_at(loop[0])
	_check(loop_node != -1 and GraphManager.get_edges_of(loop_node).size() == 2, 'vòng đường thường 2×2 được tạo đủ cạnh')
	_check(GraphManager.ring_of(loop_node) == -1, 'vòng đường tự vẽ không nhận diện thành roundabout item')
	_check(RescueManager.junction_kind(loop_node) != RescueManager.JUNCTION_RING, 'vòng đường thường không áp dụng luật roundabout')
	_check(GraphManager.get_rings().is_empty(), 'vòng đường thường không được vẽ như roundabout đã đặt')

	GraphManager.load_map(FIXTURE_MAP)
	EventBus.game_started.emit()
	var center := Vector2i(20, 12)
	var west := GraphManager.extend_road(-1, center + Vector2i(-1, 0))
	var junction := GraphManager.extend_road(west, center)
	GraphManager.extend_road(junction, center + Vector2i(1, 0))
	GraphManager.extend_road(junction, center + Vector2i(0, -1))
	_check(GraphManager.get_edges_of(junction).size() == 3, 'junction thử nghiệm có đủ 3 nhánh')
	_check(not GraphManager.can_place_roundabout(west), 'roundabout không đặt được ở đầu đường')
	_check(not GraphManager.get_roundabout_placement_error(west).is_empty(), 'lý do placement invalid có nội dung')
	_check(not GraphManager.place_roundabout(junction), 'không đặt nếu inventory rỗng')
	_check(GameManager.grant_reward(Types.Reward.ROUNDABOUT, 1), 'cấp một token roundabout cho test')
	_check(GraphManager.can_place_roundabout(junction), 'junction 3 nhánh với footprint trống hợp lệ')
	_check(GraphManager.place_roundabout(junction), 'đặt roundabout thành công')
	_check(GameManager.get_inventory(Types.Reward.ROUNDABOUT) == 0, 'đặt thành công tiêu thụ đúng một token')
	_check(GraphManager.ring_of(west) != -1 and RescueManager.junction_kind(west) == RescueManager.JUNCTION_RING,
			'roundabout đã đặt bật luật đi vòng')
	var ring: Dictionary = GraphManager.get_rings()[0]
	var ring_nodes: Array = ring.nodes
	_check(ring.size == 2 and ring_nodes.size() == 4, 'roundabout đặt theo vòng 2×2 gồm bốn nhánh')
	var ring_edges: Array = ring.edges
	var first_ring_edge := GraphManager.get_edge(ring_edges[0])
	var first_leg: Vector2 = first_ring_edge.curve[1] - first_ring_edge.curve[0]
	var last_leg: Vector2 = first_ring_edge.curve[-1] - first_ring_edge.curve[-2]
	var has_rounded_corner := false
	for i in range(2, first_ring_edge.curve.size() - 2):
		var segment: Vector2 = first_ring_edge.curve[i] - first_ring_edge.curve[i - 1]
		if not is_zero_approx(segment.x) and not is_zero_approx(segment.y):
			has_rounded_corner = true
			break
	_check(first_ring_edge.is_roundabout and first_ring_edge.curve.size() > 5
			and is_zero_approx(first_leg.y) and is_zero_approx(last_leg.x)
			and has_rounded_corner
			and first_ring_edge.length > first_ring_edge.curve[0].distance_to(first_ring_edge.curve[-1]),
			'các góc roundabout được bo nhẹ trên khung vuông 2×2')
	var north_cell := center + Vector2i(0, -1)
	var north_id := GraphManager.road_at(north_cell)
	var wet_level := GraphManager.cell_elevation(north_cell) + Config.SHALLOW_MAX * 2.0
	FloodManager.set_cell_level(north_cell, wet_level)
	FloodManager._update_edges()
	var wet_edge_count := 0
	var dry_edge_count := 0
	for edge_id in ring_edges:
		if GraphManager.get_edge(edge_id).state == Types.EdgeState.SHALLOW:
			wet_edge_count += 1
		else:
			dry_edge_count += 1
	_check(north_id != -1 and wet_edge_count == 2 and dry_edge_count == 2,
			'ngập một ô chỉ đổi trạng thái hai cạnh kề, không ngập cả vòng')
	FloodManager.fill_all(100.0)
	FloodManager._update_edges()
	_check(ring_edges.all(func(edge_id: int) -> bool:
		return GraphManager.get_edge(edge_id).state != Types.EdgeState.DRY),
			'đợt nước dâng tiếp theo có thể làm ngập toàn bộ các cạnh vòng')
	var ring_vehicle := RescueManager.Vehicle.new()
	ring_vehicle.type = Types.VehicleType.TRUCK
	ring_vehicle.path = PathResult.new()
	ring_vehicle.path.node_ids.append_array([
			int(ring_nodes[1]), int(ring_nodes[2]), int(ring_nodes[3])])
	ring_vehicle.path.edge_ids.append_array([
			_edge_between(int(ring_nodes[1]), int(ring_nodes[2])),
			_edge_between(int(ring_nodes[2]), int(ring_nodes[3]))])
	var ring_profile: Dictionary = ring_vehicle._road_turn_profile(
			GraphManager.get_edge(ring_vehicle.path.edge_ids[0]), int(ring_nodes[2]),
			GraphManager.get_edge(ring_vehicle.path.edge_ids[1]))
	_check(ring_profile.is_empty(), 'xe không thêm cua Bézier lên góc vuông của roundabout')
	ring_vehicle.free()
	var layer := JunctionLayerScript.new()
	add_child(layer)
	_check(layer._rings.size() == 1, 'lớp giao lộ vẽ roundabout đã đặt')
	layer.free()
	var active_ring_vehicle := RescueManager.Vehicle.new()
	active_ring_vehicle.id = 778
	active_ring_vehicle.type = Types.VehicleType.TRUCK
	active_ring_vehicle.state_id = Types.VehicleState.EN_ROUTE
	active_ring_vehicle.path = PathResult.new()
	active_ring_vehicle.path.node_ids.append_array([
			int(ring_nodes[1]), int(ring_nodes[2]), int(ring_nodes[3])])
	active_ring_vehicle.path.edge_ids.append_array([
			_edge_between(int(ring_nodes[1]), int(ring_nodes[2])),
			_edge_between(int(ring_nodes[2]), int(ring_nodes[3]))])
	RescueManager._vehicles[active_ring_vehicle.id] = active_ring_vehicle
	var active_ring_edge: int = active_ring_vehicle.path.edge_ids[0]
	_check(GraphManager.remove_roundabout(junction), 'xóa roundabout thành công')
	var retiring_ring_edge := GraphManager.get_edge(active_ring_edge)
	_check(retiring_ring_edge != null and retiring_ring_edge.pending_removal,
			'đoạn roundabout đang có xe dùng được giữ mờ')
	var retiring_layer := JunctionLayerScript.new()
	add_child(retiring_layer)
	_check(retiring_layer._rings.size() == 1 and retiring_layer._rings[0].retiring,
			'đảo và mũi tên roundabout cũng còn mờ cho tới khi xe đi hết')
	retiring_layer.free()
	active_ring_vehicle.state_id = Types.VehicleState.IDLE
	GraphManager._cleanup_retiring_roads()
	_check(GraphManager.get_edge(active_ring_edge) == null,
			'đoạn roundabout mờ được dọn khi xe đã hết chuyến')
	_check(GraphManager.get_retiring_rings().is_empty(),
			'hình roundabout mờ được dọn sau khi xe đi hết')
	RescueManager._vehicles.erase(active_ring_vehicle.id)
	active_ring_vehicle.free()
	_check(GameManager.get_inventory(Types.Reward.ROUNDABOUT) == 1, 'xóa roundabout hoàn lại đúng một token')
	_check(GraphManager.ring_of(west) == -1 and RescueManager.junction_kind(junction) == RescueManager.JUNCTION_YIELD,
			'sau khi xóa, junction trở lại luật thường')

	GraphManager.load_map(FIXTURE_MAP)
	EventBus.game_started.emit()
	_clear_item_inventory(Types.Reward.ROUNDABOUT)
	GameManager.grant_reward(Types.Reward.ROUNDABOUT, 1)
	var empty_center := Vector2i(20, 12)
	_check(GraphManager.can_place_roundabout_at(empty_center), 'bùng binh đặt được trên vùng trống chưa có nút giao')
	_check(GraphManager.place_roundabout_at(empty_center), 'đặt bùng binh trên ô trống thành công')
	var footprint := GraphManager.get_roundabout_cells(empty_center)
	_check(footprint.size() == 4 and footprint.all(func(cell: Vector2i) -> bool:
		return GraphManager.roundabout_at_cell(cell) != -1)
		and GraphManager.roundabout_at_cell(empty_center) != -1
		and GraphManager.roundabout_at_cell(empty_center + Vector2i(1, 1)) == -1,
			'vòng 2×2 dùng bốn ô cạnh, không chiếm ô chéo ngoài vòng')
	var center_id := GraphManager.road_at(empty_center)
	var west_port := GraphManager.road_at(empty_center + Vector2i(-1, 0))
	var east_port := GraphManager.road_at(empty_center + Vector2i(1, 0))
	_check(center_id != -1 and GraphManager.get_edges_of(center_id).is_empty(), 'ô giữa được dành riêng, không cần đường nối sẵn')
	_check(GraphManager.extend_road(west_port, empty_center + Vector2i(-2, 0)) != -1
			and GraphManager.extend_road(east_port, empty_center + Vector2i(2, 0)) != -1,
			'đường mới nối được vào hai cạnh bùng binh đã đặt')
	_check(RescueManager.junction_kind(west_port) == RescueManager.JUNCTION_RING,
			'bùng binh đặt trống vẫn áp dụng luật đi vòng')
	var corner_out := GraphManager.extend_road(-1, empty_center + Vector2i(2, 1))
	var corner_port := GraphManager.extend_road(corner_out, empty_center + Vector2i(1, 1))
	var west_out := GraphManager.road_at(empty_center + Vector2i(-2, 0))
	var south_port := GraphManager.road_at(empty_center + Vector2i(0, 1))
	var to_corner := GraphManager.find_path(west_out, corner_out, Types.VehicleType.CAR)
	var from_corner := GraphManager.find_path(corner_out, west_out, Types.VehicleType.CAR)
	_check(corner_port != -1 and RescueManager.junction_kind(corner_port) == RescueManager.JUNCTION_RING
			and to_corner.found and from_corner.found
			and to_corner.node_ids.has(east_port) and from_corner.node_ids.has(south_port)
			and not from_corner.node_ids.has(east_port),
			'đường nối vào ô góc bùng binh đi một chiều đúng vòng xoay')
	_check(GraphManager.remove_road(empty_center + Vector2i(1, 1))
			and not GraphManager.find_path(west_out, corner_out, Types.VehicleType.CAR).found
			and GraphManager.get_rings().size() == 1,
			'xóa ô góc bùng binh khôi phục cạnh cong mà không xóa bùng binh')
	_check(GraphManager.remove_roundabout(center_id), 'xóa bùng binh đặt trên ô trống thành công')
	_check(GraphManager.get_map_node(center_id) == null, 'xóa bùng binh dọn ô giữa tạm')


# Đèn chỉ bật tại junction nơi người chơi đã đặt item.
func _test_light() -> void:
	print('\n== Đèn giao thông ở ngã tư')
	GraphManager.load_map(FIXTURE_MAP)
	EventBus.game_started.emit()
	_clear_item_inventory(Types.Reward.TRAFFIC_LIGHT)
	var c := Vector2i(8, 14)
	var w := GraphManager.extend_road(-1, c - Vector2i(1, 0))
	var x := GraphManager.extend_road(w, c)
	var e := GraphManager.extend_road(x, c + Vector2i(1, 0))
	var n := GraphManager.extend_road(x, c - Vector2i(0, 1))
	GraphManager.extend_road(x, c + Vector2i(0, 1))
	_check(RescueManager.junction_kind(x) == RescueManager.JUNCTION_YIELD, 'ngã tư chưa đặt đèn vẫn là junction thường')
	_check(not GraphManager.has_traffic_light(x), 'junction không tự sinh traffic light')
	_check(GameManager.grant_reward(Types.Reward.TRAFFIC_LIGHT, 1), 'cấp một token traffic light cho test')
	_check(GraphManager.can_place_traffic_light(x), 'ngã tư 4 nhánh đủ điều kiện đặt đèn')
	_check(GraphManager.place_traffic_light(x), 'đặt traffic light thành công')
	_check(GameManager.get_inventory(Types.Reward.TRAFFIC_LIGHT) == 0, 'đặt đèn tiêu thụ đúng một token')
	_check(RescueManager.junction_kind(x) == RescueManager.JUNCTION_LIGHT, 'chỉ junction đã đặt đèn mới bật luật đèn')
	_check(RescueManager.light_green(x, Vector2.RIGHT) != RescueManager.light_green(x, Vector2.DOWN), 'mỗi lúc chỉ một trục xanh')
	var layer = JunctionLayerScript.new()
	add_child(layer)
	_check(layer._lights == [x] and layer._rings.is_empty() and layer.is_processing(), 'lớp vẽ nút giao nhận ra ngã tư có đèn, theo dõi đổi pha')
	layer.free()
	var cp: Vector2 = GraphManager.get_map_node(x).pos
	var saved_clock: float = RescueManager._clock
	RescueManager._clock = 0.0
	if RescueManager.light_green(x, Vector2.RIGHT):
		RescueManager._clock += RescueManager.LIGHT_PHASE  # bắt đầu từ pha trục ngang đỏ
	var west = _car(20, cp - Vector2(35, 0), w, x)
	var north = _car(21, cp - Vector2(0, 35), n, x)
	_check(RescueManager.congestion_factor(west, [west]) == 0.0 and west.at_red, 'trục ngang đỏ: xe phía tây dừng trước vạch')
	_check(RescueManager.congestion_factor(north, [north]) == 1.0 and not north.at_red, 'trục dọc xanh: xe phía bắc đi')
	RescueManager._clock += RescueManager.LIGHT_PHASE
	_check(RescueManager.congestion_factor(west, [west]) == 1.0 and not west.at_red, 'sau một pha: trục ngang xanh, xe phía tây đi')
	_check(RescueManager.congestion_factor(north, [north]) == 0.0 and north.at_red, 'sau một pha: trục dọc đỏ, xe phía bắc dừng')
	west.heading = Vector2.DOWN
	_check(RescueManager.congestion_factor(west, [west]) == 1.0 and not west.at_red,
			'pha đèn lấy hướng nhánh đường xe đang đi, không lấy hướng xe có thể đang lệch')
	west.heading = Vector2.RIGHT
	_test_light_vehicle_crossing(w, x, e, cp)
	var crossing = _car(22, cp - Vector2(0, 10), n, x)
	_check(RescueManager.congestion_factor(west, [west, crossing]) == 0.0, 'đèn xanh vẫn nhường xe còn trong ngã tư đi cắt ngang')
	var waiting_crossing = _car(25, cp - Vector2(0, RescueManager.JUNCTION_RADIUS), n, x)
	_check(RescueManager.congestion_factor(west, [west, waiting_crossing]) == 1.0,
			'xe chờ đèn đỏ ở vạch dừng không khóa hướng đang xanh')
	_test_light_turning(w, x, n, cp)
	RescueManager._clock -= RescueManager.LIGHT_PHASE
	var jam := RescueManager.congestion_factor(west, [west])
	_check(west.settle_jam(jam, RescueManager.JAM_GIVE_UP + 1.0) == 0.0 and west.jammed, 'chờ đèn đỏ quá JAM_GIVE_UP vẫn không vượt')
	var stuck = _car(23, cp - Vector2(35, 0), w, x)
	_check(stuck.settle_jam(0.0, RescueManager.JAM_GIVE_UP + 1.0) == RescueManager.FOLLOW_SLOW,
			'kẹt thường (không phải đèn đỏ) quá JAM_GIVE_UP thì đi chậm qua')
	_check(GraphManager.remove_traffic_light(x), 'xóa traffic light thành công')
	_check(GameManager.get_inventory(Types.Reward.TRAFFIC_LIGHT) == 1, 'xóa đèn hoàn lại đúng một token')
	_check(RescueManager.junction_kind(x) == RescueManager.JUNCTION_YIELD, 'xóa đèn trả junction về luật thường')
	RescueManager._clock = saved_clock


func _test_light_vehicle_crossing(from_id: int, junction_id: int, to_id: int, center: Vector2) -> void:
	while RescueManager.light_green(junction_id, Vector2.RIGHT):
		RescueManager._clock += 0.1
	var vehicle = _car(24, GraphManager.get_map_node(from_id).pos, from_id, junction_id)
	vehicle.path.node_ids.append(to_id)
	vehicle.path.edge_ids.append(_edge_between(junction_id, to_id))
	vehicle.current_node = from_id
	vehicle.dest = to_id
	RescueManager._vehicles[vehicle.id] = vehicle
	var start_x: float = vehicle.position.x
	for _frame in 30:
		vehicle.advance(1.0 / 60.0)
	_check(vehicle.position.x <= center.x - RescueManager.JUNCTION_RADIUS + 1.0,
			"xe dừng trước nút khi trục ngang đang đỏ")
	while not RescueManager.light_green(junction_id, Vector2.RIGHT):
		RescueManager._clock += RescueManager.LIGHT_PHASE
	for _frame in 90:
		vehicle.advance(1.0 / 60.0)
	_check(vehicle.position.x > center.x and vehicle.path_index >= 1,
			"xe đi hết nút giao khi trục ngang đang xanh (x %.1f -> %.1f)" % [start_x, vehicle.position.x])
	RescueManager._vehicles.erase(vehicle.id)


func _test_light_turning(from_id: int, junction_id: int, to_id: int, center: Vector2) -> void:
	while RescueManager.light_green(junction_id, Vector2.RIGHT):
		RescueManager._clock += 0.1
	var vehicle = _car(26, GraphManager.get_map_node(from_id).pos, from_id, junction_id)
	vehicle.path.node_ids.append(to_id)
	vehicle.path.edge_ids.append(_edge_between(junction_id, to_id))
	vehicle.current_node = from_id
	vehicle.dest = to_id
	RescueManager._vehicles[vehicle.id] = vehicle
	var incoming: Edge = GraphManager.get_edge(vehicle.path.edge_ids[0])
	var outgoing: Edge = GraphManager.get_edge(vehicle.path.edge_ids[1])
	_check(vehicle._road_turn_profile(incoming, junction_id, outgoing).is_empty(),
			'xe rẽ không được đưa vào trong nút khi đèn đỏ')
	for _frame in 120:
		vehicle.advance(1.0 / 60.0)
	_check(vehicle.path_index == 0
			and vehicle.position.distance_to(center) >= RescueManager.JUNCTION_RADIUS - 1.0,
			'xe rẽ dừng ngoài vạch đỏ, không vượt vào giao lộ')
	while not RescueManager.light_green(junction_id, Vector2.RIGHT):
		RescueManager._clock += RescueManager.LIGHT_PHASE
	for _frame in 120:
		vehicle.advance(1.0 / 60.0)
	_check(vehicle.path_index >= 1 and vehicle.heading.dot(Vector2.UP) > 0.8,
			'xe rẽ được đi qua nút sau khi đèn chuyển xanh')
	RescueManager._vehicles.erase(vehicle.id)


# Luật nhường cũ vẫn dùng ở điểm có từ 3 đường vào (bản đồ không có cổng) và ở chữ T trước cổng nhà.
func _test_yield_point() -> void:
	print('\n== Nhường theo khoảng cách ở điểm có 3 đường vào')
	GraphManager.load_map(FIXTURE_MAP)
	EventBus.game_started.emit()
	var p := 5  # Bệnh viện, ô (16, 8)
	var pc := GraphManager.cell_of(GraphManager.get_map_node(p).pos)
	var a := GraphManager.extend_road(p, pc - Vector2i(1, 0))
	GraphManager.extend_road(p, pc + Vector2i(1, 0))
	var c := GraphManager.extend_road(p, pc - Vector2i(0, 1))
	_check(GraphManager.get_edges_of(p).size() == 3 and RescueManager.junction_kind(p) == RescueManager.JUNCTION_YIELD,
			'điểm có 3 đường vào: nhường theo khoảng cách')
	var pp: Vector2 = GraphManager.get_map_node(p).pos
	var west = _car(30, pp - Vector2(35, 0), a, p)
	var inside = _car(31, pp - Vector2(0, 18), c, p)
	_check(RescueManager.congestion_factor(west, [west, inside]) == 0.0, 'xe đang ở trong nút được đi trước, xe sắp vào phải chờ')
	_check(RescueManager.congestion_factor(inside, [west, inside]) == 1.0, 'xe trong nút đi tiếp')
	var far_north = _car(32, pp - Vector2(0, 42), c, p)
	_check(RescueManager.congestion_factor(west, [west, far_north]) == 1.0
			and RescueManager.congestion_factor(far_north, [west, far_north]) == 0.0, 'xe gần nút hơn đi trước, xe xa hơn nhường')
	var tie_north = _car(33, pp - Vector2(0, 35), c, p)
	_check(RescueManager.congestion_factor(west, [west, tie_north]) == 1.0
			and RescueManager.congestion_factor(tie_north, [west, tie_north]) == 0.0, 'cách đều thì xe mã nhỏ đi trước, không cùng chờ nhau')
	# Chữ T trước cổng: ô đường nối điểm và hai ô đường khác (chỉ 2 nhánh đường) vẫn nhường theo khoảng cách.
	GraphManager.extend_road(a, pc + Vector2i(-1, -1))
	GraphManager.extend_road(a, pc + Vector2i(-1, 1))
	_check(RescueManager.junction_kind(a) == RescueManager.JUNCTION_YIELD, 'ô đường có 2 nhánh đường và 1 lối vào điểm: nhường theo khoảng cách')


func _test_penalty() -> void:
	print('\n== Tìm đường né chỗ đông')
	GraphManager.load_map(FIXTURE_MAP)
	EventBus.game_started.emit()
	var e03 := GraphManager.add_edge(0, 3)
	var e35 := GraphManager.add_edge(3, 5)
	var e57 := GraphManager.add_edge(5, 7)
	GraphManager.add_edge(0, 2)
	GraphManager.add_edge(2, 4)
	GraphManager.add_edge(4, 5)
	var p1 := GraphManager.find_path(0, 7, Types.VehicleType.TRUCK)
	_check(p1.edge_ids.has(e03), 'không có xe: đi đường ngắn 0-3-5-7')
	var p2 := GraphManager.find_path(0, 7, Types.VehicleType.TRUCK, {e03: 5.0})
	_check(not p2.edge_ids.has(e03) and p2.found, 'cạnh 0-3 đông xe: chuyển sang đường vòng 0-2-4-5-7')
	var busy = RescueManager.Vehicle.new()
	busy.id = 99
	busy.state_id = Types.VehicleState.EN_ROUTE
	busy.path = p1
	busy.path_index = 0
	_cars.append(busy)
	RescueManager._vehicles[99] = busy
	var pen: Dictionary = RescueManager.congestion_penalty()
	_check(pen.get(e03, 0.0) == RescueManager.CONGESTION_PATH_COST and pen.has(e35) and pen.has(e57),
			'xe đang chạy làm 3 cạnh sắp đi đắt thêm %.1f giây' % RescueManager.CONGESTION_PATH_COST)
	_check(RescueManager.congestion_penalty(busy).is_empty(), 'xe tự tính lại đường không né chính nó')
	RescueManager._vehicles.erase(99)
	var spawned := RescueManager.debug_spawn_congestion(4)
	var queued_requests := RescueManager.get_pending_requests()
	var same_target := queued_requests.size() == 4
	for request in queued_requests:
		same_target = same_target and request.node_id == queued_requests[0].node_id
	_check(spawned == 4 and same_target, 'debug stress tạo nhiều SOS trên cùng tuyến tới một điểm')
	var traffic_stats: Dictionary = RescueManager.debug_traffic_stats()
	_check(traffic_stats.has('moving') and traffic_stats.has('jammed'),
			'debug traffic stats cung cấp số xe chạy và xe ùn')


func _test_debug_congestion() -> void:
	print('\n== Stress test đoàn xe cùng tuyến')
	RescueManager._dispatch()
	var observed_jam := false
	for _frame in 900:
		await get_tree().process_frame
		var traffic: Dictionary = RescueManager.debug_traffic_stats()
		if int(traffic.jammed) > 0:
			observed_jam = true
			break
	_check(observed_jam, 'đoàn xe SOS cùng tuyến tạo được xe bám đuôi/ùn')


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
		print('  [ĐẠT] ' + label)
	else:
		_failed += 1
		printerr('  [TRƯỢT] ' + label)


func _clear_item_inventory(reward_id: int) -> void:
	while GameManager.get_inventory(reward_id) > 0:
		GameManager.try_consume_item(reward_id)
