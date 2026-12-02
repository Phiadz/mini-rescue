extends Node
# Test tự động cho đường theo ô: ô đường, đoạn, hạn mức, lũ theo đoạn, xe hai làn.
# Chạy headless (từ thư mục project):
#   Godot_v4.7.2-stable_win64_console.exe --headless --fixed-fps 60 --path . res://tests/test_road_auto.tscn
# Chỉ test hình học highway: thêm "-- highway_only" vào cuối lệnh.
# Chỉ test cua ôm: thêm "-- turn_only" vào cuối lệnh.
# Thoát với mã 0 nếu mọi kiểm tra đạt, 1 nếu có kiểm tra trượt.

const FIXTURE_MAP := 'res://data/map_01.json'  # bản đồ cố định cho test
const EDGE_LAYER_SCRIPT = preload('res://graph/edge_layer.gd')
const HUB := 0        # Kho Bắc, ô (5, 3)
const MARKET := 3     # Khu Chợ Cũ, ô (10, 5)
const CHAIN: Array[Vector2i] = [Vector2i(6, 3), Vector2i(7, 4), Vector2i(8, 4), Vector2i(9, 5)]

var _passed := 0
var _failed := 0
var _road_changed := 0
var _warnings: Array[int] = []
var _rescued := 0
var _points: Array = []
var _failed_sos := 0


func _ready() -> void:
	EventBus.road_changed.connect(func() -> void: _road_changed += 1)
	EventBus.flood_warning.connect(func(e: int, _s: float) -> void: _warnings.append(e))
	EventBus.sos_rescued.connect(func(_r: int, p: int) -> void:
		_rescued += 1
		_points.append(p))
	EventBus.sos_failed.connect(func(_r: int) -> void: _failed_sos += 1)
	_run.call_deferred()


func _run() -> void:
	if OS.get_cmdline_user_args().has("turn_only"):
		_test_vehicle_turn()
		print('\nKết quả: %d đạt, %d trượt' % [_passed, _failed])
		get_tree().quit(1 if _failed > 0 else 0)
		return
	if OS.get_cmdline_user_args().has("highway_only"):
		_test_highway_endpoints()
		_test_highway_occlusion()
		_test_highway_anchors()
		print('\nKết quả: %d đạt, %d trượt' % [_passed, _failed])
		get_tree().quit(1 if _failed > 0 else 0)
		return
	_test_cells()
	_test_highway_endpoints()
	_test_highway_occlusion()
	_test_highway_anchors()
	_test_highway_retirement()
	_test_budget()
	_test_segments()
	_test_remove()
	_test_flood()
	await _test_vehicle_lane()
	await _test_erase_under_vehicle()
	await _test_finish_segment()
	await _test_multi_unit()
	_test_saigon_map()
	print('\nKết quả: %d đạt, %d trượt' % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _test_cells() -> void:
	print('\n== Ô đường')
	_fresh()
	_check(GraphManager.cell_of(Vector2(200, 120)) == Vector2i(5, 3), 'cell_of đổi tọa độ sang ô')
	_check(GraphManager.cell_center(Vector2i(5, 3)) == Vector2(220, 140), 'cell_center trả tâm ô')
	var free := GraphManager.extend_road(-1, Vector2i(20, 10))
	var n := GraphManager.get_map_node(free)
	_check(free >= 0 and n.kind == Types.NodeKind.ROAD, 'tô ô trống tạo nút loại ROAD')
	_check(n.pos == GraphManager.cell_center(Vector2i(20, 10)), 'nút ô đường nằm ở tâm ô')
	_check(GraphManager.get_node_ids().size() == 10, 'get_node_ids vẫn chỉ trả 10 điểm')
	_check(GraphManager.extend_road(-1, Vector2i(-1, 0)) == -1, 'ô ngoài lưới bên trái bị từ chối')
	_check(GraphManager.extend_road(-1, Vector2i(32, 0)) == -1, 'ô ngoài lưới bên phải bị từ chối')
	var used: int = GraphManager.get_edge_budget().used
	_check(GraphManager.extend_road(-1, _cell(HUB)) == HUB, 'ô của một điểm trả về chính điểm đó')
	_check(GraphManager.get_edge_budget().used == used, 'chạm vào điểm không tốn hạn mức')

	var a := GraphManager.extend_road(HUB, CHAIN[0])
	_check(a >= 0 and GraphManager.get_edges_of(HUB).size() == 1, 'kéo từ điểm sang ô kề tạo một cạnh')
	_check(GraphManager.extend_road(a, Vector2i(9, 9)) == -1, 'ô không kề với nút trước bị từ chối')
	var b := GraphManager.extend_road(a, CHAIN[1])
	var diag := GraphManager.get_edge(GraphManager.get_edges_of(b)[0])
	_check(absf(diag.length - 40.0 * sqrt(2.0)) < 0.1, 'cạnh chéo dài bằng đường chéo ô')
	var edges := GraphManager.get_edge_ids().size()
	var budget: int = GraphManager.get_edge_budget().used
	GraphManager.extend_road(a, CHAIN[1])
	_check(GraphManager.get_edge_ids().size() == edges and GraphManager.get_edge_budget().used == budget,
			'kéo lại đoạn đã có không tạo thêm và không tốn hạn mức')

	_fresh()
	_chain()
	var p := GraphManager.find_path(HUB, MARKET, Types.VehicleType.TRUCK)
	_check(p.found and p.node_ids[0] == HUB and p.node_ids[-1] == MARKET and p.node_ids.size() == 6,
			'find_path đi qua 4 ô từ Kho Bắc tới Chợ Cũ')

	_fresh()
	var top := GraphManager.extend_road(-1, Vector2i(20, 10))
	var below := GraphManager.extend_road(-1, Vector2i(20, 11))
	_check(GraphManager.get_edges_of(top).is_empty() and GraphManager.get_edges_of(below).is_empty(),
			'hai ô nằm sát nhau không tự nối')


func _test_budget() -> void:
	print('\n== Hạn mức theo ô')
	_fresh()
	var limit: int = GraphManager.get_edge_budget().limit
	for i in limit:
		GraphManager.extend_road(-1, Vector2i(i % Config.GRID_COLS, 16 + i / Config.GRID_COLS))
	_check(GraphManager.get_edge_budget().used == limit, 'tô đúng %d ô thì dùng hết hạn mức' % limit)
	_check(GraphManager.extend_road(-1, Vector2i(30, 2)) == -1, 'hết hạn mức thì ô mới bị từ chối')
	var first := GraphManager.road_at(Vector2i(0, 16))
	var again := GraphManager.road_at(Vector2i(1, 16))
	_check(GraphManager.extend_road(first, Vector2i(1, 16)) == again, 'hết hạn mức vẫn đi lại được trên ô đã có')
	GraphManager.add_edge_limit(2)
	_check(GraphManager.extend_road(-1, Vector2i(30, 2)) >= 0, 'sau add_edge_limit tô thêm được')
	var id := GraphManager.road_at(Vector2i(30, 2))
	EventBus.game_started.emit()
	_check(GraphManager.get_edge_budget().used == 0 and GraphManager.get_edge_budget().limit == limit,
			'game_started đặt lại hạn mức')
	_check(GraphManager.get_map_node(id) == null and GraphManager.get_edge_ids().is_empty(),
			'game_started xóa hết ô đường và cạnh')


func _test_highway_endpoints() -> void:
	print('\n== Điểm nối highway')
	_fresh()
	var start := Vector2i(4, 11)
	var end := Vector2i(10, 11)
	var a := GraphManager.extend_road(-1, start)
	GraphManager.extend_road(a, start + Vector2i(0, 1))
	var b := GraphManager.extend_road(-1, end)
	GraphManager.extend_road(b, end + Vector2i(0, -1))
	var geometry := GraphManager.get_highway_preview_geometry(start, end)
	var points: PackedVector2Array = geometry.get("points", PackedVector2Array())
	var short_ramp_length := 0.0
	_check(points.size() >= 2, 'preview highway hợp lệ có các điểm đường cong')
	if points.size() >= 2:
		_check(points[0].is_equal_approx(GraphManager.get_map_node(a).pos)
				and points[-1].is_equal_approx(GraphManager.get_map_node(b).pos),
				'hai đầu preview highway khớp chính xác với nút đường')
		short_ramp_length = geometry.ramp_start_length
		_check(absf(points[1].distance_to(points[0]) - short_ramp_length) < 0.1
				and absf(points[-1].distance_to(points[-2]) - geometry.ramp_end_length) < 0.1,
				"ramp hai đầu nằm cố định trên cùng đoạn thẳng nối vào đường")
		_check(short_ramp_length > 0.0 and short_ramp_length < 54.0,
				"highway ngắn tự rút ngắn ramp để chừa thân cầu")
		var endpoint_arms: Array = [
			{node_id = a, points = PackedVector2Array([Vector2.ZERO, Vector2(10.0, 0.0)]), state = Types.EdgeState.DRY},
			{node_id = b, points = PackedVector2Array([Vector2.ZERO, Vector2(0.0, 10.0)]), state = Types.EdgeState.DRY}
		]
		var selected_arms: Array = EDGE_LAYER_SCRIPT._highway_endpoint_arms(endpoint_arms, a)
		_check(selected_arms.size() == 1 and selected_arms[0].node_id == a,
				"điểm nhập highway chỉ vẽ các nhánh gắn đúng node đầu")
		_check(selected_arms[0].points.size() == 2
				and selected_arms[0].points[0].is_equal_approx(Vector2.ZERO)
				and selected_arms[0].points[-1].is_equal_approx(Vector2(10.0, 0.0)),
				"nhánh cầu sông tại đầu highway được vẽ trọn tới mép ô")
		_check((points[1] - points[0]).normalized().dot(Vector2.UP) > 0.95
				and (points[-1] - points[-2]).normalized().dot(Vector2.DOWN) > 0.95,
				'hai đầu highway tiếp tuyến trơn với đường đang nối')
		var reverse_single_arm := GraphManager.get_highway_preview_points(end, start)
		var single_arm_symmetric := points.size() == reverse_single_arm.size()
		if single_arm_symmetric:
			for i in points.size():
				if points[i].distance_to(reverse_single_arm[reverse_single_arm.size() - i - 1]) > 0.1:
					single_arm_symmetric = false
					break
		_check(single_arm_symmetric, "đảo chiều highway giữa hai đường cụt không làm đổi đường cong")
	var short_deviation := _highway_deviation(points)
	_fresh()
	start = Vector2i(4, 11)
	end = Vector2i(26, 11)
	a = GraphManager.extend_road(-1, start)
	GraphManager.extend_road(a, start + Vector2i(0, 1))
	b = GraphManager.extend_road(-1, end)
	GraphManager.extend_road(b, end + Vector2i(0, -1))
	geometry = GraphManager.get_highway_preview_geometry(start, end)
	points = geometry.points
	_check(geometry.ramp_start_length > short_ramp_length
			and _highway_deviation(points) > short_deviation * 2.0,
			"độ cong mở rộng theo chiều dài, không dùng cùng một độ cong cố định")

	_fresh()
	start = Vector2i(0, 8)
	end = Vector2i(5, 8)
	a = GraphManager.extend_road(-1, start)
	GraphManager.extend_road(a, start + Vector2i(1, 0))
	b = GraphManager.extend_road(-1, end)
	GraphManager.extend_road(b, end + Vector2i(0, -1))
	points = GraphManager.get_highway_preview_points(start, end)
	var map_size := Vector2(Config.GRID_COLS, Config.GRID_ROWS) * Config.CELL_SIZE
	var in_bounds := not points.is_empty()
	for point in points:
		in_bounds = in_bounds and point.x >= 0.0 and point.y >= 0.0 \
				and point.x <= map_size.x and point.y <= map_size.y
	_check(in_bounds, 'curve highway gần mép bản đồ không đi ra ngoài map')

	_fresh()
	start = Vector2i(4, 11)
	end = Vector2i(10, 11)
	a = GraphManager.extend_road(-1, start)
	GraphManager.extend_road(a, start + Vector2i(-1, 0))
	GraphManager.extend_road(a, start + Vector2i(1, 0))
	b = GraphManager.extend_road(-1, end)
	GraphManager.extend_road(b, end + Vector2i(-1, 0))
	GraphManager.extend_road(b, end + Vector2i(1, 0))
	points = GraphManager.get_highway_preview_points(start, end)
	if points.size() >= 2:
		var start_tangent := (points[1] - points[0]).normalized()
		var end_tangent := (points[-1] - points[-2]).normalized()
		_check(absf(start_tangent.dot(Vector2.RIGHT)) < 0.1
				and absf(end_tangent.dot(Vector2.RIGHT)) < 0.1,
				"ramp highway nhập từ bên hông, không chạy thẳng theo đường thông suốt")
		if points.size() >= 4:
			var start_join := start_tangent.dot((points[2] - points[1]).normalized())
			var end_join := end_tangent.dot((points[-2] - points[-3]).normalized())
			_check(start_join > 0.5 and end_join > 0.5,
					"hai ramp tiếp tục cùng chiều, không lồi ra rồi bẻ ngược")
		var reverse_points := GraphManager.get_highway_preview_points(end, start)
		var direction_symmetric := points.size() == reverse_points.size()
		if direction_symmetric:
			for i in points.size():
				if points[i].distance_to(reverse_points[reverse_points.size() - i - 1]) > 0.1:
					direction_symmetric = false
					break
		_check(direction_symmetric, "đảo chiều đặt highway giữ nguyên đường cong")
	else:
		_check(false, 'ramp highway hợp lệ trên đường thông suốt')


func _test_highway_anchors() -> void:
	print('\n== Điểm neo highway')
	_fresh()
	var start := Vector2i(12, 10)
	var end := Vector2i(22, 10)
	var roads_before: int = GraphManager.get_edge_budget().used
	_check(GraphManager.can_start_highway(start) and GraphManager.can_place_highway(start, end),
			'hai đầu highway có thể đặt trên ô đất trống')
	var highway_id: int = GraphManager._commit_highway(start, end)
	var start_id := GraphManager.road_at(start)
	_check(highway_id >= 0 and start_id >= 0 and GraphManager.road_at(end) >= 0,
			'đặt highway tạo node neo trên các ô chưa có đường')
	_check(GraphManager.get_edge_budget().used == roads_before,
			'node neo highway không tiêu hao hạn mức đường thường')
	var promoted_id := GraphManager.extend_road(-1, start)
	var linked_road := GraphManager.extend_road(promoted_id, start + Vector2i(1, 0))
	_check(promoted_id == start_id and linked_road >= 0
			and GraphManager.get_highway_route(highway_id).node_a == start_id,
			'vẽ đường vào ô neo sau đó giữ nguyên node đầu highway')

	_fresh()
	start = Vector2i(12, 10)
	end = Vector2i(22, 10)
	start_id = GraphManager.extend_road(-1, start)
	GraphManager.extend_road(start_id, start + Vector2i(-1, 0))
	GraphManager.extend_road(start_id, start + Vector2i(1, 0))
	GraphManager.extend_road(start_id, start + Vector2i(0, -1))
	var road_edges_before := GraphManager.get_edges_of(start_id)
	highway_id = GraphManager._commit_highway(start, end)
	_check(highway_id >= 0 and GraphManager.get_edges_of(start_id) == road_edges_before,
			'đặt highway lên junction không thay các cạnh hay hình dạng graph đường')
	_check(GraphManager.remove_road(start)
			and GraphManager.get_highway_route(highway_id).node_a == start_id
			and GraphManager.road_at(start) == start_id,
			'xóa đường thường tại đầu highway vẫn giữ anchor và tuyến highway')


func _test_highway_occlusion() -> void:
	print('\n== Xe đi dưới highway')
	var road_start := Vector2(0.0, 0.0)
	var road_end := Vector2(100.0, 0.0)
	var crossing := PackedVector2Array([Vector2(50.0, -100.0), Vector2(50.0, 100.0)])
	_check(RescueManager._under_highway_crossing(Vector2(50.0, 5.0), road_start, road_end,
			crossing, 24.0, 54.0), 'xe trong vùng giao cắt được hạ xuống dưới highway')
	_check(not RescueManager._under_highway_crossing(Vector2(50.0, 26.0), road_start, road_end,
			crossing, 24.0, 54.0), 'xe hiện lại sau khi ra khỏi vùng cầu')
	var parallel := PackedVector2Array([Vector2(0.0, -10.0), Vector2(100.0, -10.0)])
	_check(not RescueManager._under_highway_crossing(Vector2(50.0, -10.0), road_start, road_end,
			parallel, 24.0, 54.0), 'đường chạy song song không bị coi là chui dưới cầu')
	var ramp := PackedVector2Array([Vector2(50.0, 0.0), Vector2(50.0, 100.0)])
	_check(not RescueManager._under_highway_crossing(Vector2(50.0, 0.0), road_start, road_end,
			ramp, 24.0, 54.0), 'đoạn dốc nối highway không che nhầm xe')

	_fresh()
	var start := Vector2i(4, 11)
	var end := Vector2i(24, 11)
	var start_id := GraphManager.extend_road(-1, start)
	var end_id := GraphManager.extend_road(-1, end)
	GraphManager.extend_road(start_id, start + Vector2i(-1, 0))
	GraphManager.extend_road(end_id, end + Vector2i(-1, 0))
	var highway_id: int = GraphManager._commit_highway(start, end)
	var route := GraphManager.get_highway_route(highway_id)
	var highway_points: PackedVector2Array = route.get("points", PackedVector2Array())
	_check(highway_id >= 0 and highway_points.size() >= 3, 'tạo được tuyến highway dùng để kiểm tra ca-nô')
	if highway_points.size() >= 3:
		var middle := highway_points.size() / 2
		var occupied_cell := GraphManager.cell_of(highway_points[middle])
		_check(GraphManager._highway_occupies_cell(occupied_cell),
				'ô có hình học highway không được dùng để spawn nhà mới')
		var boat_crossing := highway_points[middle]
		var normal := highway_points[middle - 1].direction_to(highway_points[middle + 1]).orthogonal()
		var water_a := MapNode.new()
		water_a.id = GraphManager.WATER_VIA_BASE + 100
		water_a.kind = Types.NodeKind.WATER
		water_a.pos = boat_crossing - normal * 45.0
		var water_b := MapNode.new()
		water_b.id = GraphManager.WATER_VIA_BASE + 101
		water_b.kind = Types.NodeKind.WATER
		water_b.pos = boat_crossing + normal * 45.0
		GraphManager._water[water_a.id] = water_a
		GraphManager._water[water_b.id] = water_b
		var boat_edge_id: int = GraphManager._add_boat_edge(water_a.id, water_b.id, [], false, false)
		var boat := RescueManager.Vehicle.new()
		boat.type = Types.VehicleType.BOAT
		boat.state_id = Types.VehicleState.EN_ROUTE
		boat.position = boat_crossing
		boat.heading = water_a.pos.direction_to(water_b.pos)
		boat.current_node = water_a.id
		boat.path = PathResult.new()
		boat.path.found = true
		boat.path.node_ids.append_array([water_a.id, water_b.id])
		boat.path.edge_ids.append(boat_edge_id)
		_check(RescueManager.under_highway(boat), 'ca-nô trên cạnh boat_only được nhận diện khi cắt qua thân highway')
		boat._update_occlusion_z()
		_check(boat.z_index == RescueManager.HIGHWAY_UNDER_Z
				and boat.z_index + 2 < 1,
				'ca-nô được vẽ dưới highway (VehicleLayer z=2, highway z=1)')
		boat.free()


func _highway_deviation(points: PackedVector2Array) -> float:
	if points.is_empty():
		return 0.0
	var axis := points[0].direction_to(points[-1])
	var normal := axis.orthogonal()
	var midpoint := (points[0] + points[-1]) * 0.5
	var deviation := 0.0
	for point in points:
		deviation = maxf(deviation, absf((point - midpoint).dot(normal)))
	return deviation


func _test_vehicle_turn() -> void:
	print('\n== Xe ôm cua ở nút giao')
	_fresh()
	var center := Vector2i(20, 8)
	var from_id := GraphManager.extend_road(-1, center + Vector2i(-1, 0))
	var junction_id := GraphManager.extend_road(from_id, center)
	var north_id := GraphManager.extend_road(junction_id, center + Vector2i(0, -1))
	var goal_id := GraphManager.extend_road(north_id, center + Vector2i(0, -2))
	GraphManager.extend_road(junction_id, center + Vector2i(1, 0))
	GraphManager.extend_road(junction_id, center + Vector2i(0, 1))
	if from_id < 0 or junction_id < 0 or north_id < 0 or goal_id < 0:
		_check(false, 'tạo được đường thử góc 90 độ')
		return
	var path := GraphManager.find_path(from_id, goal_id, Types.VehicleType.TRUCK)
	_check(path.found and path.node_ids.size() == 4 and RescueManager.junction_kind(junction_id) == RescueManager.JUNCTION_YIELD,
			'lộ trình đi qua nút giao bốn nhánh')
	if not path.found or path.node_ids.size() != 4:
		return
	var truck := RescueManager.Vehicle.new()
	truck.type = Types.VehicleType.TRUCK
	truck.state_id = Types.VehicleState.EN_ROUTE
	truck.current_node = from_id
	truck.position = GraphManager.get_map_node(from_id).pos
	truck.heading = Vector2.RIGHT
	truck.current_speed = Config.base_speed(truck.type)
	truck.path = path
	var incoming: Edge = GraphManager.get_edge(path.edge_ids[0])
	var outgoing: Edge = GraphManager.get_edge(path.edge_ids[1])
	var turn_profile: Dictionary = truck._road_turn_profile(incoming, junction_id, outgoing)
	_check(not turn_profile.is_empty()
			and float(turn_profile.speed_limit) < Config.base_speed(truck.type)
			and float(turn_profile.speed_limit) > Config.base_speed(truck.type) * 0.8,
			"cua 90 độ đặt giới hạn tốc độ vừa phải theo độ cong")
	var max_heading_step := 0.0
	var completed_turn := false
	var entry_speed := -1.0
	var min_turn_speed := INF
	var max_deceleration := 0.0
	for _frame in 360:
		var previous_heading := truck.heading
		var previous_speed := truck.current_speed
		truck.advance(1.0 / 60.0)
		max_deceleration = maxf(max_deceleration, previous_speed - truck.current_speed)
		if truck.path_index >= 1:
			max_heading_step = maxf(max_heading_step,
					absf(wrapf(truck.heading.angle() - previous_heading.angle(), -PI, PI)))
			if truck._turning:
				if entry_speed < 0.0:
					entry_speed = truck.current_speed
				min_turn_speed = minf(min_turn_speed, truck.current_speed)
			if truck.waypoints.is_empty():
				completed_turn = true
				break
	_check(completed_turn and truck.current_node == junction_id and truck.path_index == 1,
			'xe hoàn tất cua bằng các điểm trung gian mà không bỏ route tại nút')
	_check(completed_turn and truck.heading.dot(Vector2.UP) > 0.95 and max_heading_step < deg_to_rad(30.0),
			'hướng xe đổi dần qua góc 90 độ, không bẻ gấp')
	_check(entry_speed > Config.base_speed(truck.type) * 0.8
			and min_turn_speed > Config.base_speed(truck.type) * 0.8,
			'xe giữ tốc độ hợp lý xuyên suốt cua, không tụt xuống tốc độ maneuver')
	_check(max_deceleration <= Config.BRAKING[truck.type] / 60.0 + 0.1,
			'gia tốc phanh tuân theo giới hạn, không giảm tốc đột ngột')
	truck.free()


func _test_segments() -> void:
	print('\n== Đoạn')
	_fresh()
	var ids := _chain()
	var edges := GraphManager.get_edge_ids()
	_check(edges.size() == 5, 'chuỗi 4 ô giữa hai điểm có 5 cạnh')
	var seg: int = GraphManager.get_edge(edges[0]).segment
	var elev: float = GraphManager.get_edge(edges[0]).elevation
	var same := true
	for e in edges:
		same = same and GraphManager.get_edge(e).segment == seg and GraphManager.get_edge(e).elevation == elev
	_check(same, 'cả chuỗi cùng một đoạn, cùng độ cao')
	var sum := GraphManager.get_map_node(HUB).elevation + GraphManager.get_map_node(MARKET).elevation
	for id in ids:
		sum += GraphManager.get_map_node(id).elevation
	_check(absf(elev - sum / 6.0) < 0.01, 'độ cao đoạn là trung bình các nút (%.1f)' % elev)
	_check(GraphManager.get_segment_edges(edges[2]).size() == 5, 'get_segment_edges trả cả đoạn')

	var fork := GraphManager.extend_road(ids[1], Vector2i(7, 5))
	_check(fork >= 0, 'thêm ngã rẽ giữa chuỗi')
	var near: int = GraphManager.get_edges_of(HUB)[0]
	var far: int = GraphManager.get_edges_of(MARKET)[0]
	_check(GraphManager.get_edge(near).segment != GraphManager.get_edge(far).segment, 'ngã rẽ tách chuỗi thành hai đoạn')
	_check(GraphManager.get_segment_edges(near).size() == 2 and GraphManager.get_segment_edges(far).size() == 3,
			'hai đoạn có 2 và 3 cạnh')
	_check(GraphManager.get_edge(near).elevation > GraphManager.get_edge(far).elevation,
			'đoạn gần kho (cao) có độ cao lớn hơn đoạn gần chợ')

	_fresh()
	var ring := [Vector2i(20, 8), Vector2i(21, 8), Vector2i(21, 9), Vector2i(20, 9)]
	var prev := -1
	for c in ring:
		prev = GraphManager.extend_road(prev, c)
	var start := GraphManager.road_at(ring[0])
	GraphManager.extend_road(prev, ring[0])
	var all := GraphManager.get_edge_ids()
	_check(all.size() == 4 and GraphManager.get_segment_edges(all[0]).size() == 4 and start >= 0,
			'vòng kín không có đầu mút vẫn là một đoạn')

	_fresh()
	var before := _road_changed
	GraphManager.extend_road(-1, Vector2i(20, 8))
	_check(_road_changed > before, 'tô ô phát road_changed')
	before = _road_changed
	GraphManager.remove_road(Vector2i(20, 8))
	_check(_road_changed > before, 'xóa ô phát road_changed')


func _test_remove() -> void:
	print('\n== Xóa ô')
	_fresh()
	var ids := _chain()
	var used: int = GraphManager.get_edge_budget().used
	_check(GraphManager.remove_road(CHAIN[1]), 'remove_road trả true khi có ô')
	_check(GraphManager.get_map_node(ids[1]) == null, 'nút ô đã xóa biến mất')
	_check(GraphManager.get_edge_budget().used == used - 1, 'xóa ô hoàn 1 hạn mức')
	_check(GraphManager.get_edge_ids().size() == 3, 'các cạnh nối vào ô đã xóa cũng mất')
	_check(not GraphManager.find_path(HUB, MARKET, Types.VehicleType.TRUCK).found, 'đường bị cắt thì không còn đường đi')
	_check(not GraphManager.remove_road(Vector2i(30, 2)), 'xóa ô trống trả false')
	_check(not GraphManager.remove_road(_cell(HUB)), 'không xóa được ô của một điểm')
	_check(GraphManager.extend_road(ids[0], CHAIN[1]) == ids[1], 'tô lại ô cho đúng mã nút cũ')


func _test_flood() -> void:
	print('\n== Lũ theo đoạn (lũ lan theo ô)')
	_fresh()
	var ids := _chain()
	var edges := GraphManager.get_edge_ids()
	var wet: Vector2i = CHAIN[3]
	FloodManager.set_cell_level(wet, GraphManager.cell_elevation(wet) + 2.0)  # chỉ một ô ngập 2
	FloodManager._update_edges()
	var touching := edges.filter(func(e: int) -> bool:
		var ed = GraphManager.get_edge(e)
		return GraphManager.cell_of(GraphManager.get_map_node(ed.node_a).pos) == wet or GraphManager.cell_of(GraphManager.get_map_node(ed.node_b).pos) == wet)
	_check(touching.size() == 2 and touching.all(func(e: int) -> bool: return GraphManager.get_edge(e).state == Types.EdgeState.SHALLOW),
			'hai cạnh chạm ô ngập thì ngập nhẹ')
	_check(edges.filter(func(e: int) -> bool: return not touching.has(e)).all(func(e: int) -> bool: return GraphManager.get_edge(e).state == Types.EdgeState.DRY),
			'các cạnh còn lại trong đoạn vẫn khô')

	_fresh()
	ids = _chain()
	var seg_cells: Array[Vector2i] = [_cell(HUB), _cell(MARKET)]
	seg_cells.append_array(CHAIN)
	for c in seg_cells:  # cả đoạn sâu 14: SHALLOW
		FloodManager.set_cell_level(c, GraphManager.cell_elevation(c) + Config.SHALLOW_MAX - 1.0)
	FloodManager._update_edges()
	_warnings.clear()
	for k in 3:  # mọi ô dâng 0,25 mỗi 0,25 giây: còn chưa tới 5 giây là trung bình tới 15
		FloodManager._prev = FloodManager._level.duplicate()
		for c in seg_cells:
			FloodManager.set_cell_level(c, GraphManager.cell_elevation(c) + Config.SHALLOW_MAX - 1.0 + 0.25 * (k + 1))
		FloodManager._last_dt = 0.25
		FloodManager._update_edges()
	var warning_edges := {}
	for edge_id in _warnings:
		warning_edges[edge_id] = true
	_check(_warnings.size() == warning_edges.size(),
			"mỗi cạnh chỉ nhận một cảnh báo cho cùng mức ngập (%d)" % _warnings.size())
	_check(warning_edges.size() == GraphManager.get_edge_ids().size(),
			"các cạnh sắp ngập được cảnh báo riêng (%d)" % warning_edges.size())

	_fresh()
	ids = _chain()
	var branch := Vector2i(7, 5)
	FloodManager.set_cell_level(branch, GraphManager.cell_elevation(branch) + 20.0)  # ô sắp tô đang ngập sâu 20
	var bid := GraphManager.extend_road(ids[1], branch)
	var new_edge: int = GraphManager.get_edges_of(bid)[0]
	_check(GraphManager.get_edge(new_edge).state == Types.EdgeState.SHALLOW,
			'tô ô ngập lúc nước đứng yên: cạnh mới nhận trạng thái ngay (trung bình hai ô 10, ngập nhẹ)')

	_fresh()
	_chain()
	var overlay: Node2D = load('res://ui/flood_warning_overlay.gd').new()
	add_child(overlay)
	edges = GraphManager.get_edge_ids()
	EventBus.flood_warning.emit(edges[2], 3.0)
	var item: Dictionary = overlay.active.get(edges[2], {})
	_check(item.has('a') and item.has('b') and not item.has('links'),
			"cảnh báo chỉ lưu hai đầu của cạnh sắp ngập, không lấy cả đoạn")
	overlay.free()


func _test_vehicle_lane() -> void:
	print('\n== Xe hai làn')
	_fresh()
	_chain()
	var truck := _truck()
	_sos(100)
	await _wait(func() -> bool: return truck.state_id == Types.VehicleState.EN_ROUTE and truck.path_index >= 1)
	# Chờ làn xe ổn định (ở chỗ rẽ làn đổi dần trong LANE_SWITCH) trong lúc xe vẫn chạy, không phụ thuộc tốc độ xe.
	var in_lane := func() -> bool: return truck.lane_offset().distance_to(truck.heading.rotated(PI / 2.0) * RescueManager.Vehicle.LANE_OFFSET) < 0.5
	await _wait(func() -> bool: return truck.state_id != Types.VehicleState.EN_ROUTE or (truck.path_index >= 1 and in_lane.call()))
	_check(truck.state_id == Types.VehicleState.EN_ROUTE, 'xe tải nhận SOS và chạy trên đường ô')
	_check(in_lane.call(), 'xe chạy lệch sang bên phải hướng đi')
	_check(_on_road(truck.position), 'vị trí tính đường của xe vẫn nằm giữa đường')
	await _wait(func() -> bool: return _rescued > 0)
	_check(_rescued == 1, 'xe giao hàng tới nơi')
	await _wait(func() -> bool: return truck.state_id == Types.VehicleState.IDLE)
	_check(truck.state_id == Types.VehicleState.IDLE and truck.lane_offset() == Vector2.ZERO, 'về kho thì đứng yên, hết lệch làn')


func _test_erase_under_vehicle() -> void:
	print('\n== Đường đã xóa mờ dần sau khi xe đi hết lộ trình')
	_fresh()
	_chain()
	var truck := _truck()
	_rescued = 0
	var req := _sos(101)
	await _wait(func() -> bool:
		return truck.state_id == Types.VehicleState.EN_ROUTE and truck.path != null
				and truck.path_index >= 2 and truck.path_index < truck.path.edge_ids.size())
	var left: int = truck.path.node_ids[truck.path_index]
	var edge_id: int = truck.path.edge_ids[truck.path_index]
	var cell := GraphManager.cell_of(GraphManager.get_map_node(left).pos)
	var used_before: int = GraphManager.get_edge_budget().used
	_check(GraphManager.remove_road(cell), 'xóa được ô đang nằm trên lộ trình xe')
	await _frames(2)
	var retiring_edge := GraphManager.get_edge(edge_id)
	_check(truck.state_id == Types.VehicleState.EN_ROUTE and retiring_edge != null
			and retiring_edge.pending_removal, 'đường trên lộ trình được giữ lại ở trạng thái mờ')
	_check(GraphManager.get_edge_budget().used == used_before - 1,
			"xóa đường hoàn hạn mức ngay, dù phần đường mờ còn chờ xe")
	_check(not GraphManager.find_path(HUB, MARKET, Types.VehicleType.TRUCK).found,
			"xe mới không được chọn đoạn đường đang chờ xóa")
	await _wait(func() -> bool: return _rescued > 0)
	_check(req.state == Types.SosState.RESCUED, "xe tiếp tục đi và hoàn thành SOS")
	await _wait(func() -> bool:
		return truck.state_id == Types.VehicleState.RETURNING and truck.path != null
				and truck.path.edge_ids.has(edge_id))
	_check(GraphManager.get_edge(edge_id) != null
			and GraphManager.get_edge(edge_id).pending_removal,
			"xe được dùng lại đường mờ để quay về kho")
	await _wait(func() -> bool: return truck.state_id == Types.VehicleState.IDLE)
	await _wait(func() -> bool: return not GraphManager._retiring_roads.has(left))
	_check(GraphManager.get_map_node(left) == null, "đoạn mờ biến mất khi không còn xe dùng")


func _test_finish_segment() -> void:
	print('\n== Xe đi hết đoạn')
	_fresh()
	_chain()
	var truck := _truck()
	_rescued = 0
	_sos(102)
	await _wait(func() -> bool: return truck.state_id == Types.VehicleState.EN_ROUTE and truck.path_index >= 1)
	for e in GraphManager.get_edge_ids():
		GraphManager.set_edge_state(e, Types.EdgeState.DEEP)
	await _wait(func() -> bool: return _rescued > 0 or truck.state_id == Types.VehicleState.STRANDED)
	_check(_rescued == 1, 'đoạn ngập sâu khi xe đang đi: xe đi hết đoạn rồi mới tính lại')


# Bản đồ thật của game: kiểm tra dữ liệu, không phụ thuộc bản đồ cố định dùng cho các test trên.
func _test_saigon_map() -> void:
	print('\n== Bản đồ Sài Gòn')
	GraphManager.load_map(Config.MAP_PATH)
	var ids := GraphManager.get_node_ids()
	_check(ids.size() == 17, 'có 17 điểm')
	var hubs := ids.filter(func(i: int) -> bool: return GraphManager.get_map_node(i).kind == Types.NodeKind.HUB)
	_check(hubs.size() == 2, 'có 2 kho')
	_check(GraphManager.get_map_node(RescueManager.HOSPITAL_ID).icon == 'hospital', 'HOSPITAL_ID trỏ đúng bệnh viện')
	var cells := {}
	var centered := true
	var icons := true
	for i in ids:
		var n := GraphManager.get_map_node(i)
		var c := GraphManager.cell_of(n.pos)
		cells[c] = true
		centered = centered and n.pos == GraphManager.cell_center(c)
		icons = icons and ResourceLoader.exists('res://assets/icons/%s.svg' % n.icon)
	_check(cells.size() == ids.size(), 'không có hai điểm chung một ô')
	_check(centered, 'mọi điểm nằm đúng tâm ô')
	_check(icons, 'mọi điểm có icon thật')
	_check(GraphManager._cell_elevation.size() == Config.GRID_COLS * Config.GRID_ROWS, 'có đủ độ cao cho mọi ô lưới')
	EventBus.game_started.emit()
	var trucks := RescueManager.START_TRUCKS
	var boats := RescueManager.START_BOATS
	# Bản đồ có cổng: mỗi kho có bãi đỗ, xe tải chia đều hai kho; ca-nô ở kho có bến (ven sông).
	var half := trucks / 2
	_check(_count(Types.VehicleType.TRUCK, 0) == trucks - half and _count(Types.VehicleType.TRUCK, 1) == half and _count(Types.VehicleType.BOAT, 1) == boats,
			'lúc đầu ván: %d xe tải chia đều hai kho, %d ca-nô ở kho ven sông' % [trucks, boats])
	RescueManager.add_vehicle(Types.VehicleType.BOAT)
	RescueManager.add_vehicle(Types.VehicleType.TRUCK)
	var fewer := 1 if half < trucks - half else 0  # xe tải mới về kho đang ít xe hơn (bằng nhau thì kho cao)
	_check(_count(Types.VehicleType.TRUCK, 0) + _count(Types.VehicleType.TRUCK, 1) == trucks + 1 and _count(Types.VehicleType.TRUCK, fewer) == (half if fewer == 1 else trucks - half) + 1
			and _count(Types.VehicleType.BOAT, 1) == boats + 1, 'xe thưởng về đúng kho hợp với loại xe')


func _count(type: int, hub: int) -> int:
	var n := 0
	for id in RescueManager.get_vehicle_ids():
		var v: RescueManager.Vehicle = RescueManager._vehicles[id]
		if v.type == type and v.hub_id == hub:
			n += 1
	return n


# SOS lớn cần nhiều phần hàng: mỗi xe chở 1 phần, nhiều xe cùng chạy tới (tạo đoàn xe, dễ kẹt).
func _test_multi_unit() -> void:
	print('
== SOS cần nhiều xe')
	_fresh()
	_chain()
	var food := Types.SupplyType.FOOD
	var stock0 := RescueManager.get_stock(HUB, food)
	_rescued = 0
	_points.clear()
	var req := _sos(200)
	req.units = 3
	await _frames(3)
	_check(req.assigned == 3 and req.vehicle_ids.size() == 3 and req.state == Types.SosState.ASSIGNED,
			'SOS cần 3 phần: 3 xe cùng nhận (%d)' % req.assigned)
	_check(RescueManager.get_stock(HUB, food) == stock0 - 3, 'kho trừ 3 phần')
	_check(RescueManager.get_units_left(200) == 3, 'bong bóng hiện còn thiếu 3 phần')
	await _wait(func() -> bool: return _rescued > 0)
	_check(req.delivered == 3 and _rescued == 1, 'giao đủ 3 phần mới được cứu, chỉ tính 1 lần')
	var expect := roundi(Config.POINTS[food] * 3 * Config.BONUS_RATIO)
	_check(_points.size() == 1 and _points[0] == expect, 'điểm nhân theo số phần (%d)' % expect)

	_fresh()
	_chain()
	stock0 = RescueManager.get_stock(HUB, food)
	_failed_sos = 0
	var req2 := _sos(201)
	req2.units = 2
	await _frames(3)
	var carriers: Array = req2.vehicle_ids.duplicate()
	_check(carriers.size() == 2, 'SOS cần 2 phần: 2 xe nhận')
	req2.time_left = 0.01
	await _frames(3)
	_check(_failed_sos == 1 and RescueManager.get_stock(HUB, food) == stock0, 'hết giờ: SOS thất bại, hoàn đủ 2 phần về kho')
	_check(carriers.all(func(vid: int) -> bool:
			var v = RescueManager._vehicles[vid]
			return v.request == null and v.state_id != Types.VehicleState.EN_ROUTE), 'các xe đang chở đều bỏ nhiệm vụ, quay về')

	_fresh()
	_chain()
	var can_send := mini(RescueManager.START_TRUCKS, RescueManager.get_stock(HUB, food))  # giới hạn bởi số xe và hàng trong kho
	var req3 := _sos(202)
	req3.units = can_send + 2
	await _frames(3)
	_check(req3.assigned == can_send and req3.state == Types.SosState.PENDING,
			'cần nhiều phần hơn số xe, số hàng: giao hết những gì có (%d), SOS vẫn chờ thêm' % can_send)

	# SOS sinh ra theo đợt có thời hạn cố định; đồng hồ bắt đầu đầy.
	var made = RescueManager.SosFactory.create(300, 0, [3])
	var w: Dictionary = Config.WAVES[0]
	_check(made.units == int(w.sos_units) and is_equal_approx(made.time_total, Config.SOS_DEADLINE),
			'SOS mới có hạn cố định %.0f giây' % Config.SOS_DEADLINE)
	_check(is_equal_approx(made.time_left, Config.SOS_DEADLINE), 'SOS mới bắt đầu với đủ 50 giây')


func _test_highway_retirement() -> void:
	print('\n== Highway đã xóa còn mờ cho xe đang có chuyến')
	_fresh()
	var start := Vector2i(4, 11)
	var end := Vector2i(24, 11)
	var a := GraphManager.extend_road(-1, start)
	var b := GraphManager.extend_road(-1, end)
	GraphManager.extend_road(a, start + Vector2i(-1, 0))
	GraphManager.extend_road(b, end + Vector2i(-1, 0))
	var highway_id: int = GraphManager._commit_highway(start, end)
	var truck := _truck()
	var trip := PathResult.new()
	trip.found = true
	trip.node_ids.append_array([a, b])
	trip.edge_ids.append(highway_id)
	truck.state_id = Types.VehicleState.EN_ROUTE
	truck.path = trip

	_check(GraphManager.remove_highway(highway_id), 'xóa highway khi xe đang sử dụng')
	var retiring_route := GraphManager.get_highway_route(highway_id)
	_check(not retiring_route.is_empty() and retiring_route.retiring
			and GraphManager.get_highway_ids().is_empty()
			and GraphManager.get_highway_ids(true).has(highway_id),
			'highway còn được hiển thị mờ nhưng bị loại khỏi mạng mới')
	_check(not GraphManager.find_path(a, b, Types.VehicleType.TRUCK).found,
			'xe mới không được chọn highway đã xóa')
	var return_path := RescueManager.find_path(b, a, truck.type, truck)
	_check(return_path.found and return_path.edge_ids.has(highway_id),
			'xe đang chạy vẫn được tính lại đường qua highway để về')
	_check(not GraphManager.remove_highway(highway_id), 'xóa lặp không hoàn thêm vật phẩm')

	truck.state_id = Types.VehicleState.IDLE
	GraphManager._cleanup_retiring_roads()
	_check(GraphManager.get_highway_route(highway_id).is_empty(),
			'highway được dọn sau khi chuyến xe kết thúc')


func _fresh() -> void:
	GraphManager.load_map(FIXTURE_MAP)
	EventBus.game_started.emit()  # FloodManager.reset() đọc lại độ cao các ô


# Kho Bắc → 4 ô → Chợ Cũ, trả về mã nút của 4 ô.
func _chain() -> Array[int]:
	var ids: Array[int] = []
	var last := HUB
	for c in CHAIN:
		last = GraphManager.extend_road(last, c)
		ids.append(last)
	GraphManager.extend_road(last, _cell(MARKET))
	return ids


func _cell(point: int) -> Vector2i:
	return GraphManager.cell_of(GraphManager.get_map_node(point).pos)


func _truck() -> RescueManager.Vehicle:
	for id in RescueManager.get_vehicle_ids():
		var v: RescueManager.Vehicle = RescueManager._vehicles[id]
		if v.type == Types.VehicleType.TRUCK and v.hub_id == HUB:
			return v
	return null


func _sos(id: int) -> RescueManager.SosRequest:
	var req := RescueManager.SosRequest.new()
	req.id = id
	req.node_id = MARKET
	req.supply = Types.SupplyType.FOOD
	req.time_total = 600.0
	req.time_left = 600.0
	RescueManager._requests[id] = req
	RescueManager.mark_dirty()
	return req


func _on_road(p: Vector2) -> bool:
	for e in GraphManager.get_edge_ids():
		var edge := GraphManager.get_edge(e)
		var a := GraphManager.get_map_node(edge.node_a).pos
		var b := GraphManager.get_map_node(edge.node_b).pos
		if Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p) < 0.5:
			return true
	return false


func _wait(done: Callable) -> void:
	for i in 1800:
		if done.call():
			return
		await get_tree().process_frame


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
		print('  [ĐẠT]   ', label)
	else:
		_failed += 1
		print('  [TRƯỢT] ', label)
