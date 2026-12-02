extends Node
# Test tự động cho Feature D: Multi-Modal Logistics (Hệ thống Phao / Phà vượt sông chở xe tải).

const SAIGON_MAP := "res://data/map_saigon.json"

var _passed := 0
var _failed := 0

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	print("==========================================")
	print("BẮT ĐẦU TEST FEATURE D: HỆ THỐNG PHÀ PHAO")
	print("==========================================")
	
	_test_ferry_creation()
	_test_ferry_dock_footprint()
	_test_ferry_placement_on_flooded_bank()
	_test_ferry_shuttle()
	_test_ferry_flooded_dock_unloads_small_vehicles()
	_test_truck_pathfinding()
	_test_suspended_ferry_manual_removal()
	_test_ferry_removal_on_access_road_deleted()
	_test_ferry_dock_reservation()

	print("\n==========================================")
	print("KẾT QUẢ TEST FEATURE D: %d đạt, %d trượt" % [_passed, _failed])
	print("==========================================")
	get_tree().quit(1 if _failed > 0 else 0)

func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  [PASS] " + msg)
	else:
		_failed += 1
		push_error("  [FAIL] " + msg)

func _fresh_saigon() -> void:
	GameManager._reset_counters()
	GraphManager.load_map(SAIGON_MAP)
	EventBus.game_started.emit()


func _dock_candidates(road_cell: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for direction in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]:
		var cell: Vector2i = road_cell + direction
		if GraphManager.can_start_ferry(cell):
			result.append(cell)
	return result


func _dock_pair_for_roads(road_a: Vector2i, road_b: Vector2i) -> Array[Vector2i]:
	for dock_a in _dock_candidates(road_a):
		for dock_b in _dock_candidates(road_b):
			if GraphManager.can_place_ferry(dock_a, dock_b):
				return [dock_a, dock_b]
	return []

func _queued_vehicle(id: int, vehicle_type: int, dock: int, path: PathResult) -> RescueManager.Vehicle:
	var vehicle := RescueManager.Vehicle.new()
	vehicle.id = id
	vehicle.type = vehicle_type
	vehicle.current_node = dock
	vehicle.path = path
	vehicle.waiting_at_ferry = true
	return vehicle


func _test_ferry_creation() -> void:
	print("\n== 1. Đặt hai bến phà một ô, tách khỏi ô đường")
	_fresh_saigon()
	var diagonal_only_cells: Array[Vector2i] = []
	for y in Config.GRID_ROWS:
		for x in Config.GRID_COLS:
			var cell := Vector2i(x, y)
			if GraphManager.cell_is_water(cell) or GraphManager.is_boat_route_cell(cell):
				continue
			var has_diagonal_water := false
			for direction in [Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
				var water_cell: Vector2i = cell + direction
				if GraphManager._water_at(water_cell) != -1 and GraphManager.is_boat_route_open(water_cell):
					has_diagonal_water = true
			if has_diagonal_water and GraphManager._water_nodes_near_cell(cell).is_empty():
				diagonal_only_cells.append(cell)
	_check(not diagonal_only_cells.is_empty(), "Bản đồ có bờ chỉ kề nước chéo để kiểm tra")
	_check(diagonal_only_cells.all(func(cell: Vector2i) -> bool:
		return GraphManager._water_nodes_near_cell(cell).is_empty()),
			"Ô chỉ kề nước chéo không được xem là đầu bến phà")
	
	_check(GraphManager.get_ferries_available() == 1, "Người chơi có sẵn 1 phà trong túi đồ")

	_check(not GraphManager.can_place_ferry(Vector2i(11, 6), Vector2i(17, 6)),
			"Không đặt bến trực tiếp lên ô đường hoặc khi thiếu đường vào")
	_check(not GraphManager.place_ferry(Vector2i(11, 6), Vector2i(17, 6)),
			"place_ferry từ chối ô bến không hợp lệ")

	GraphManager.extend_road(-1, Vector2i(10, 6))
	GraphManager.extend_road(-1, Vector2i(17, 6))
	var docks := _dock_pair_for_roads(Vector2i(10, 6), Vector2i(17, 6))
	_check(docks.size() == 2, "Tìm được hai ô đất riêng kề đường và vùng nước")
	if docks.size() != 2:
		return
	var dock_a := docks[0]
	var dock_b := docks[1]
	_check(GraphManager.road_at(dock_a) == -1 and GraphManager.road_at(dock_b) == -1,
			"Ô bến không đồng thời là ô đường")
	var pts := GraphManager.get_ferry_preview_points(dock_a, dock_b)
	_check(pts.size() >= 4, "Preview đi từ bến này qua các nút nước đến bến kia")

	var ok: bool = GraphManager.place_ferry(dock_a, dock_b)
	_check(ok, "Đặt tuyến phà thành công giữa hai bến riêng")
	_check(GraphManager.get_ferries_available() == 0, "Số phà khả dụng giảm về 0 sau khi đặt")
	
	var routes := GraphManager.get_ferry_routes()
	_check(routes.size() == 1, "Đã thiết lập chính xác 1 tuyến phà nối 2 bờ sông")
	
	if not routes.is_empty():
		var r: Dictionary = routes[0]
		var e: Edge = GraphManager.get_edge(r.edge_id)
		_check(e != null and e.is_ferry, "Cạnh tạo ra có cờ is_ferry = true")
		_check(e.speed_factor(Types.VehicleType.TRUCK) > 0.0, "Xe tải được phép đi qua cạnh phà với tốc độ hợp lệ")
		_check(e.speed_factor(Types.VehicleType.BOAT) == 0.0, "Ca-nô không đi cạnh phà mà đi đường sông riêng")
		_check(r.has("route_nodes") and r.route_nodes.size() >= 4, "Tuyến phà được lập qua các nút nước trên sông")
		var dock_node = GraphManager.get_map_node(r.node_a)
		_check(dock_node != null and dock_node.kind == Types.NodeKind.FERRY_DOCK,
				"Mỗi ô bến có một nút lên xuống riêng trong đồ thị xe")
		var access: Edge = GraphManager.get_edge(r.access_edge_ids[0])
		_check(access != null and access.is_ferry_access and access.speed_factor(Types.VehicleType.TRUCK) > 0.0,
				"Xe có thể chạy từ đường kế bên vào ô bến")
		if pts.size() >= 2:
			_check(pts[0].is_equal_approx(GraphManager.cell_center(dock_a))
				and pts[-1].is_equal_approx(GraphManager.cell_center(dock_b)),
				"Preview khớp chính xác với hai ô bến riêng")

func _test_ferry_shuttle() -> void:
	print("\n== 3. Phà rời bến khi đầy và tự quay lại phía có xe chờ")
	_fresh_saigon()
	GraphManager.extend_road(-1, Vector2i(10, 6))
	GraphManager.extend_road(-1, Vector2i(17, 6))
	var docks := _dock_pair_for_roads(Vector2i(10, 6), Vector2i(17, 6))
	_check(docks.size() == 2 and GraphManager.place_ferry(docks[0], docks[1]),
			"Đặt tuyến phà cho kiểm tra vận hành")
	var routes := GraphManager.get_ferry_routes()
	if routes.is_empty():
		_check(false, "Có tuyến phà để khởi tạo FerryVessel")
		return

	var vessel := RescueManager.FerryVessel.new(routes[0])
	var outbound: PathResult = GraphManager.find_path(vessel.node_a, vessel.node_b, Types.VehicleType.TRUCK)
	_check(outbound.found, "Xe tải có đường qua tuyến phà")
	if not outbound.found:
		return
	var navigable := true
	for i in range(vessel.path_points.size() - 1):
		if not GraphManager.water_line(vessel.path_points[i], vessel.path_points[i + 1]):
			navigable = false
			break
	_check(navigable, "Toàn bộ đường đi của phà bám theo các đoạn nước thông hành")
	_check(GraphManager.extend_road(routes[0].access_road_a, routes[0].cell_a) == -1,
			"Không thể tô đường đè lên ô bến đã đặt")

	for i in 2:
		vessel.queue_a.append(_queued_vehicle(-100 - i, Types.VehicleType.TRUCK, vessel.node_a, outbound))

	vessel.tick(0.1)
	_check(vessel.carried_vehicles.size() == 2 and vessel._current_load() == vessel.capacity,
			"Phà có tải trọng đầu game 4: nhận đủ hai xe tải")
	_check(vessel.state == RescueManager.FerryVessel.VesselState.SAILING_TO_B,
			"Phà rời bến ngay khi đã đầy")
	vessel.tick(0.5)
	_check(vessel.speed == 110.0 and vessel.current_speed > 0.0
			and vessel.current_speed < vessel.speed and vessel.progress_dist > 0.0,
			"Phà tăng tốc mượt từ 0 thay vì đạt ngay tốc độ tối đa")
	vessel.tick(0.75)
	_check(vessel.current_speed == vessel.speed,
			"Phà đạt tốc độ tối đa 110 px/giây sau khi tăng tốc")

	vessel.progress_dist = vessel.total_path_len - 1.0
	vessel.position = vessel.get_point_at_dist(vessel.progress_dist).pos
	vessel.tick(0.1)
	_check(vessel.state == RescueManager.FerryVessel.VesselState.DOCKED_B,
			"Phà cập bến đối diện")
	vessel.tick(0.1)
	_check(vessel.carried_vehicles.is_empty(), "Xe được dỡ xuống bờ đối diện")
	_check(vessel.state == RescueManager.FerryVessel.VesselState.DOCKED_B,
			"Phà rỗng đứng yên khi không có nhu cầu")

	var waiting_truck := _queued_vehicle(-103, Types.VehicleType.TRUCK, vessel.node_a, outbound)
	vessel.queue_a.append(waiting_truck)
	vessel.tick(0.1)
	_check(vessel.state == RescueManager.FerryVessel.VesselState.SAILING_TO_A,
			"Phà rỗng quay lại bờ có xe đang chờ")

	var bike_vessel := RescueManager.FerryVessel.new(routes[0])
	for i in 4:
		bike_vessel.queue_a.append(_queued_vehicle(-200 - i, Types.VehicleType.MOTORBIKE,
				bike_vessel.node_a, outbound))
	bike_vessel.tick(0.1)
	_check(bike_vessel.capacity == 4 and bike_vessel.carried_vehicles.size() == 4 \
			and bike_vessel._current_load() == 4 and bike_vessel.queue_a.is_empty(),
			"Tải đầu game chở được đúng bốn xe máy")

	var mixed_vessel := RescueManager.FerryVessel.new(routes[0])
	mixed_vessel.queue_a.append(_queued_vehicle(-210, Types.VehicleType.CAR, mixed_vessel.node_a, outbound))
	mixed_vessel.queue_a.append(_queued_vehicle(-211, Types.VehicleType.TRUCK, mixed_vessel.node_a, outbound))
	mixed_vessel.tick(0.1)
	_check(mixed_vessel.carried_vehicles.size() == 2 and mixed_vessel._current_load() == 4,
			"Hai ô tô/xe tải hoặc một xe mỗi loại lấp đầy tải trọng 4")

	var queue_vessel := RescueManager.FerryVessel.new(routes[0])
	var waiting_types := [
		Types.VehicleType.MOTORBIKE,
		Types.VehicleType.MOTORBIKE,
		Types.VehicleType.CAR,
		Types.VehicleType.TRUCK,
		Types.VehicleType.MOTORBIKE,
		Types.VehicleType.TRUCK
	]
	for i in waiting_types.size():
		queue_vessel.queue_a.append(_queued_vehicle(-220 - i, waiting_types[i],
				queue_vessel.node_a, outbound))
	queue_vessel.tick(0.1)
	_check(queue_vessel.carried_vehicles.size() == 3 and queue_vessel._current_load() == 4
			and queue_vessel.queue_a.size() == 3,
			"Giữ xe còn lại trong hàng khi hai xe máy và một ô tô chiếm đủ tải")
	var queue_separated := true
	for i in range(queue_vessel.queue_a.size() - 1):
		var first: RescueManager.Vehicle = queue_vessel.queue_a[i]
		var second: RescueManager.Vehicle = queue_vessel.queue_a[i + 1]
		if first.position.distance_to(second.position) < 21.9:
			queue_separated = false
			break
	_check(queue_separated, "Xe chưa lên phà được xếp thành hàng, không chồng lên nhau")

func _test_ferry_flooded_dock_unloads_small_vehicles() -> void:
	print("\n== Phà đang chạy vẫn đưa xe máy và ô tô qua bến bị ngập")
	_fresh_saigon()
	GraphManager.extend_road(-1, Vector2i(10, 6))
	GraphManager.extend_road(-1, Vector2i(17, 6))
	var docks := _dock_pair_for_roads(Vector2i(10, 6), Vector2i(17, 6))
	_check(docks.size() == 2 and GraphManager.place_ferry(docks[0], docks[1]),
			"Đặt tuyến để kiểm tra bến ngập giữa chuyến")
	if docks.size() != 2:
		return
	var route: Dictionary = GraphManager.get_ferry_routes()[0]
	var vessel := RescueManager.FerryVessel.new(route)
	var destination_road: int = route.access_road_b
	var outbound: PathResult = GraphManager.find_path(vessel.node_a, destination_road,
			Types.VehicleType.CAR)
	_check(outbound.found, "Xe con có đường từ bến đầu tới đường bờ đối diện")
	if not outbound.found:
		return

	var motorcycle := _queued_vehicle(-301, Types.VehicleType.MOTORBIKE, vessel.node_a, outbound)
	var car := _queued_vehicle(-302, Types.VehicleType.CAR, vessel.node_a, outbound)
	vessel.queue_a.append(motorcycle)
	vessel.queue_a.append(car)
	vessel.tick(0.1)
	_check(vessel.state == RescueManager.FerryVessel.VesselState.SAILING_TO_B
			and vessel.carried_vehicles.size() == 2,
			"Phà đã rời bến chở xe máy và ô tô")

	vessel.progress_dist = vessel.total_path_len - 0.1
	vessel.current_speed = vessel.speed
	vessel.position = vessel.get_point_at_dist(vessel.progress_dist).pos
	FloodManager.set_cell_level(route.cell_b, 100.0)
	FloodManager._update_edges()
	GraphManager._update_ferry_fallbacks()
	route = GraphManager.get_ferry_routes()[0]
	_check(not route.open and GraphManager._ferry_water_open(route),
			"Bến ngập làm tuyến tạm ngưng dù đường nước vẫn thông")
	vessel.update_route(route)
	vessel.tick(0.1)
	_check(vessel.state == RescueManager.FerryVessel.VesselState.DOCKED_B
			and vessel.carried_vehicles.is_empty(),
			"Phà hoàn tất chuyến và cho xe nhỏ xuống bến đang ngập")
	_check(motorcycle.current_node == destination_road and car.current_node == destination_road
			and not motorcycle.is_boarded_on_ferry and not car.is_boarded_on_ferry
			and motorcycle.path_index == 2 and car.path_index == 2,
			"Xe nhỏ được chuyển thẳng ra đường khô, bỏ qua ô bến và lối nối ngập")

func _test_ferry_dock_footprint() -> void:
	print("\n== 2. Bến phà chiếm riêng một ô, không nằm trong đường")
	_fresh_saigon()
	var road_a := Vector2i(10, 6)
	var road_b := Vector2i(17, 6)
	GraphManager.extend_road(-1, road_a)
	GraphManager.extend_road(-1, road_b)
	var docks := _dock_pair_for_roads(road_a, road_b)
	_check(docks.size() == 2, "Tìm được hai ô trống cạnh đường và nước")
	if docks.size() != 2:
		return
	_check(not GraphManager.can_start_ferry(road_a) and not GraphManager.can_start_ferry(road_b),
			"Không cho đặt bến chồng vào ô đường")
	_check(GraphManager.place_ferry(docks[0], docks[1]), "Đặt được hai bến một ô")
	var route: Dictionary = GraphManager.get_ferry_routes()[0]
	var water_a := GraphManager._water_cell(route.route_nodes[1])
	var water_b := GraphManager._water_cell(route.route_nodes[-2])
	var delta_a: Vector2i = water_a - route.cell_a
	var delta_b: Vector2i = water_b - route.cell_b
	_check(absi(delta_a.x) + absi(delta_a.y) == 1 and absi(delta_b.x) + absi(delta_b.y) == 1,
			"Hai bến chỉ bắt vào ô nước kề cạnh, không xoay chéo tới ô nước trong vùng 3×3")
	_check(GraphManager.road_at(route.cell_a) == -1 and GraphManager.road_at(route.cell_b) == -1,
			"Hai ô bến vẫn là ô riêng, không trở thành mặt đường")
	_check(GraphManager.get_map_node(route.node_a).kind == Types.NodeKind.FERRY_DOCK,
			"Nút giao thông của xe nằm trên bến riêng")
	_check(GraphManager.extend_road(route.access_road_a, route.cell_a) == -1,
			"Không thể tô đường lên ô bến đã chiếm")
	_check(GraphManager.get_road_ids().find(route.node_a) == -1,
			"Bến không bị tính như một ô đường thông thường")

func _test_ferry_placement_on_flooded_bank() -> void:
	print("\n== Bến đặt được trên bờ ngập nếu đường tiếp cận còn đi được")
	_fresh_saigon()
	var road_a := Vector2i(10, 6)
	var road_b := Vector2i(17, 6)
	GraphManager.extend_road(-1, road_a)
	GraphManager.extend_road(-1, road_b)
	var docks := _dock_pair_for_roads(road_a, road_b)
	_check(docks.size() == 2, "Tìm được hai bến hợp lệ trước khi ngập")
	if docks.size() != 2:
		return
	var index := GraphManager._cell_index(docks[0])
	GraphManager._deep_flood_lowlands[index] = true
	FloodManager.set_cell_level(docks[0], GraphManager.cell_elevation(docks[0]) + 100.0)
	GraphManager._channel_open[docks[0]] = true
	GraphManager.refresh_boat_depth()
	_check(FloodManager.depth_at(docks[0]) >= Config.SHALLOW_MAX,
			"Ô bến thứ nhất đã ngập sâu")
	_check(GraphManager.is_boat_route_open(docks[0]), "Ô bến thứ nhất đang thông thuyền")
	_check(GraphManager.can_start_ferry(docks[0]),
			"Vẫn cho đặt bến ngập sâu khi đường kề còn khô")
	_check(GraphManager.place_ferry(docks[0], docks[1]),
			"Đặt được tuyến giữa bờ ngập và bờ khô")
	if not GraphManager.get_ferry_routes().is_empty():
		_check(not GraphManager.get_ferry_routes()[0].open,
				"Tuyến tạm ngưng an toàn cho tới khi bến ngập rút")

func _test_truck_pathfinding() -> void:
	print("\n== 4. Thuật toán tìm đường Dijkstra cho xe tải vượt sông bằng Phà Phao")
	_fresh_saigon()

	# Cổng kho Tân Sơn Nhất (kho 0)
	var gate := GraphManager.get_gate_node(0)
	var gate_pos := GraphManager.get_map_node(gate).pos
	var gate_cell := GraphManager.cell_of(gate_pos)

	# Nối đường từ cổng kho đến ô đất cạnh mép sông Tây ở (10, 6)
	var last := gate
	var cur := gate_cell
	while cur.x < 10:
		cur.x += 1
		last = GraphManager.extend_road(last, cur)
	while cur.y < 6:
		cur.y += 1
		last = GraphManager.extend_road(last, cur)

	# Đường phía Đông ở (17, 6), kề ô bến và bờ sông
	var east_road := GraphManager.extend_road(-1, Vector2i(17, 6))
	
	var docks := _dock_pair_for_roads(Vector2i(10, 6), Vector2i(17, 6))
	_check(docks.size() == 2 and GraphManager.place_ferry(docks[0], docks[1]),
			"Đặt hai bến riêng nối qua sông")
	
	# Nối từ east_road tới nhà hoặc khu bên phải sông
	var east_target := east_road

	# Tìm đường cho xe tải từ Kho (node 0) tới ô bên kia sông (east_target)
	var path: PathResult = GraphManager.find_path(0, east_target, Types.VehicleType.TRUCK)
	_check(path.found, "Xe tải đã tìm được đường từ Kho Tân Sơn Nhất vượt sông qua Phà Phao")
	
	var uses_ferry := false
	for eid in path.edge_ids:
		var edge := GraphManager.get_edge(eid)
		if edge != null and edge.is_ferry:
			uses_ferry = true
			break
	_check(uses_ferry, "Lộ trình di chuyển của xe tải thực sự đi qua Cạnh Phà Phao")

	# Đường về kho (RETURNING): tìm đường ngược lại từ bên kia sông về Kho Tân Sơn Nhất
	var return_path: PathResult = GraphManager.find_path(east_target, 0, Types.VehicleType.TRUCK)
	_check(return_path.found, "Xe tải tìm được đường về kho Tân Sơn Nhất sau khi cứu hộ")

func _test_ferry_removal_on_access_road_deleted() -> void:
	print("\n== 5. Thu hồi phà khi đường nối vào một ô bến bị xóa")
	_fresh_saigon()

	var road_a := Vector2i(10, 6)
	var road_b := Vector2i(17, 6)
	GraphManager.extend_road(-1, road_a)
	GraphManager.extend_road(-1, road_b)
	var docks := _dock_pair_for_roads(road_a, road_b)
	var placed := docks.size() == 2 and GraphManager.place_ferry(docks[0], docks[1])
	_check(placed and not GraphManager.get_ferry_routes().is_empty(), "Đã đặt tuyến phà giữa hai bến")
	if not placed:
		return
	_check(GraphManager.get_ferries_available() == 0, "Túi đồ còn 0 phà")

	var route: Dictionary = GraphManager.get_ferry_routes()[0]
	var access_cell := GraphManager.cell_of(GraphManager.get_map_node(route.access_road_a).pos)
	GraphManager.remove_road(access_cell)
	_check(GraphManager.get_ferry_routes().is_empty(), "Tuyến phà bị gỡ khi mất đường vào bến")
	_check(GraphManager.get_ferries_available() == 1, "Phà đã được hoàn trả lại vào túi đồ (số lượng = 1)")


func _test_suspended_ferry_manual_removal() -> void:
	print("\n== 6. Tuyến tạm ngưng khi bến ngập, xóa thủ công hoàn trả phà")
	_fresh_saigon()
	var road_a := Vector2i(10, 6)
	var road_b := Vector2i(17, 6)
	GraphManager.extend_road(-1, road_a)
	GraphManager.extend_road(-1, road_b)
	var docks := _dock_pair_for_roads(road_a, road_b)
	var placed := docks.size() == 2 and GraphManager.place_ferry(docks[0], docks[1])
	_check(placed, "Đặt được tuyến trước khi nước dâng")
	if not placed:
		return

	FloodManager.fill_all(100.0)
	FloodManager._update_edges()
	GraphManager._update_ferry_fallbacks()
	var route: Dictionary = GraphManager.get_ferry_routes()[0]
	_check(not route.open and GraphManager.get_ferries_available() == 0,
			"Tuyến vẫn được giữ nhưng tạm ngưng khi nước không còn phù hợp")
	_check(GraphManager.remove_ferry_at_cell(route.cell_a),
			"Người chơi xóa được tuyến phà đang tạm ngưng")
	_check(GraphManager.get_ferry_routes().is_empty() and GraphManager.get_ferries_available() == 1,
			"Xóa tuyến tạm ngưng hoàn trả phà vào túi đồ")


func _test_ferry_dock_reservation() -> void:
	print("\n== 7. Ô bến được giữ riêng và không bị tính thành đường")
	_fresh_saigon()
	var road_a := Vector2i(10, 6)
	var road_b := Vector2i(17, 6)
	GraphManager.extend_road(-1, road_a)
	GraphManager.extend_road(-1, road_b)
	var road_count := GraphManager.get_road_ids().size()
	var docks := _dock_pair_for_roads(road_a, road_b)
	_check(docks.size() == 2 and GraphManager.place_ferry(docks[0], docks[1]),
			"Đặt hai bến riêng trên đất")
	_check(GraphManager.get_road_ids().size() == road_count, "Đặt bến không làm phát sinh ô đường mới")
	if docks.size() == 2:
		_check(GraphManager._ferry_dock_cells.has(docks[0]) and GraphManager._ferry_dock_cells.has(docks[1]),
				"Mỗi bến chỉ giữ chỗ đúng ô người chơi chọn")
		_check(not GraphManager.can_place_house(docks[0]) and not GraphManager.can_place_house(docks[1]),
				"Nhà mới không được đặt lên hai ô bến phà")
	var house_cell := Vector2i(-1, -1)
	for y in Config.GRID_ROWS:
		for x in Config.GRID_COLS:
			var cell := Vector2i(x, y)
			if GraphManager.can_place_house(cell):
				house_cell = cell
				break
		if house_cell.x >= 0:
			break
	_check(house_cell.x >= 0, "Tìm được ô đất hợp lệ để kiểm tra reservation nhà")
	if house_cell.x >= 0:
		GraphManager._ferry_dock_cells[house_cell] = -999
		_check(not GraphManager.can_place_house(house_cell) and GraphManager.add_house(house_cell, 0) == -1,
				"Can_place_house và add_house từ chối ô đã được giữ cho bến")
		GraphManager._ferry_dock_cells.erase(house_cell)
