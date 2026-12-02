extends Node
# Test tự động cho module Flood (lũ lan theo ô).
# Chạy headless (từ thư mục project):
#   Godot_v4.7.2-stable_win64_console.exe --headless --fixed-fps 60 --path . res://tests/test_flood_auto.tscn
# Thoát với mã 0 nếu mọi kiểm tra đạt, 1 nếu có kiểm tra trượt.

const TICK := 0.25
const FIXTURE_MAP := 'res://data/map_01.json'  # bản đồ cố định có vùng biển, không đổi theo bản đồ của game

var _passed := 0
var _failed := 0
var _warnings: Array = []


func _ready() -> void:
	EventBus.flood_warning.connect(func(e: int, s: float) -> void: _warnings.append([e, s]))
	_run.call_deferred()


func _run() -> void:
	_test_states()
	await _test_rise_and_stop()
	_test_sea()
	_test_spread_gradually()
	_test_blocked_basin()
	_test_schedule()
	_test_recede()
	_test_spill_from_map()
	_test_edges_follow_deepest()
	_test_warning_once()
	_test_warning_dry()
	_test_overlay()
	_test_saigon_rivers()
	FloodManager.reset()
	print('\nKết quả: %d đạt, %d trượt' % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _fresh() -> void:
	GraphManager.load_map(FIXTURE_MAP)
	FloodManager.reset()
	_warnings.clear()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _all_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in Config.GRID_ROWS:
		for x in Config.GRID_COLS:
			out.append(Vector2i(x, y))
	return out


func _wet_land() -> Array[Vector2i]:
	return _all_cells().filter(func(c: Vector2i) -> bool:
		return not FloodManager.is_sea(c) and FloodManager.depth_at(c) >= FloodManager.DRY_EPSILON)


# Chạy mô phỏng tới khi không còn ô nào đổi (tối đa `limit` bước), trả về số bước.
func _settle(limit: int = 400) -> int:
	for i in limit:
		var before := FloodManager._level.duplicate()
		FloodManager.step(TICK)
		if FloodManager._level == before:
			return i
	return limit


func _test_states() -> void:
	print('\n== Trạng thái theo độ sâu')
	_fresh()
	for c in [[0.0, Types.EdgeState.DRY], [1.0, Types.EdgeState.SHALLOW], [14.9, Types.EdgeState.SHALLOW], [15.0, Types.EdgeState.DEEP]]:
		_check(FloodManager.state_for_depth(c[0]) == c[1], 'sâu %s' % c[0])
	FloodManager.water_level = 25.0
	_check(FloodManager.compute_state(10.0) == Types.EdgeState.DEEP, 'compute_state theo mực biển vẫn dùng được')


func _test_rise_and_stop() -> void:
	print('\n== Mực biển dâng theo đợt')
	_fresh()
	FloodManager.start_wave(0)
	var rate: float = Config.WAVES[0].water_peak / Config.WAVE_RISE_TIME
	await _frames(60)
	_check(absf(FloodManager.water_level - rate) < 0.02, 'sau 1 giây mực biển dâng đúng water_peak / WAVE_RISE_TIME (%.3f)' % FloodManager.water_level)
	FloodManager.stop_rising()
	var held := FloodManager.water_level
	await _frames(30)
	_check(is_equal_approx(FloodManager.water_level, held), 'stop_rising: nước đứng yên')
	_check(is_equal_approx(FloodManager.get_water_level(), FloodManager.water_level), 'get_water_level trả mực biển')


func _test_sea() -> void:
	print('\n== Ô biển')
	_fresh()
	var sea := _all_cells().filter(func(c: Vector2i) -> bool: return FloodManager.is_sea(c)).size()
	_check(sea > 50, 'bản đồ có vùng biển (%d ô)' % sea)
	_check(_wet_land().is_empty(), 'đầu ván chưa ô đất nào ngập')


func _test_spread_gradually() -> void:
	print('\n== Nước lan dần từ biển')
	_fresh()
	FloodManager.water_level = 30.0
	var counts: Array[int] = []
	for i in 12:
		FloodManager.step(TICK)
		counts.append(_wet_land().size())
	_check(counts[0] > 0, 'sau một bước đã có ô sát biển bị ngập (%d)' % counts[0])
	_check(counts[11] > counts[0], 'số ô ngập tăng dần qua các bước (%d → %d)' % [counts[0], counts[11]])
	var steps := _settle()
	_check(steps < 400, 'mô phỏng tới trạng thái ổn định (%d bước)' % steps)
	var orphan := _wet_land().filter(func(c: Vector2i) -> bool:
		for d in FloodManager.NEIGHBORS:
			var n: Vector2i = c + d
			if FloodManager.is_sea(n) or FloodManager.depth_at(n) >= Config.FLOOD_SPILL_DEPTH:
				return false
		return true)
	_check(orphan.is_empty(), 'ô ngập nào cũng nối với biển qua ô ngập (%d ô lạc)' % orphan.size())
	var over := _wet_land().filter(func(c: Vector2i) -> bool:
		return GraphManager.cell_elevation(c) + FloodManager.depth_at(c) > 30.0 + 0.001)
	_check(over.is_empty(), 'mặt nước không cao hơn mực biển')


func _test_blocked_basin() -> void:
	print('\n== Vùng trũng có đồi chắn')
	_fresh()
	var pocket := Vector2i(-1, -1)
	for c in _all_cells():
		if c.x == 0 or c.y == 0 or c.x == Config.GRID_COLS - 1 or c.y == Config.GRID_ROWS - 1:
			continue
		var ring := FloodManager.NEIGHBORS.all(func(d: Vector2i) -> bool: return GraphManager.cell_elevation(c + d) > 60.0)
		if ring and GraphManager.cell_elevation(c) > 60.0:
			pocket = c
			break
	_check(pocket.x >= 0, 'tìm được ô giữa vùng đồi cao để thử')
	var i := pocket.y * Config.GRID_COLS + pocket.x
	FloodManager._ground[i] = 5.0  # biến ô đó thành hố trũng giữa đồi
	FloodManager._level[i] = 5.0
	FloodManager.water_level = 40.0
	_settle()
	_check(FloodManager.depth_at(pocket) < FloodManager.DRY_EPSILON, 'hố trũng (độ cao 5) giữa đồi không ngập dù mực biển 40')


# Lịch mặt nước của một đợt: dâng đều tới đỉnh trong WAVE_RISE_TIME giây, rồi rút RECEDE_RATIO phần vừa dâng tới hết đợt.
func _test_schedule() -> void:
	print('\n== Mặt nước mỗi đợt: dâng rồi rút')
	_fresh()
	FloodManager.start_wave(0)
	var peak: float = Config.WAVES[0].water_peak
	var low: float = peak - Config.RECEDE_RATIO * peak
	_check(is_equal_approx(FloodManager.level_at(Config.WAVE_RISE_TIME), peak), 'đợt 1 tới đỉnh %.0f sau %.0f giây' % [peak, Config.WAVE_RISE_TIME])
	_check(absf(FloodManager.level_at(Config.WAVE_DURATION) - low) < 0.001, 'hết đợt 1 rút còn %.2f' % low)
	_check(FloodManager.level_at(Config.WAVE_RISE_TIME / 2.0) < peak and FloodManager.level_at(Config.WAVE_RISE_TIME + 10.0) < peak \
			and FloodManager.level_at(Config.WAVE_RISE_TIME + 10.0) > low, 'nửa đầu đang dâng, nửa sau đang rút')
	FloodManager._wave_t = Config.WAVE_RISE_TIME + 1.0
	_check(FloodManager.is_receding(), 'is_receding: nửa sau đợt')
	FloodManager.stop_rising()
	FloodManager.water_level = low
	FloodManager.start_wave(1)
	var peak2: float = Config.WAVES[1].water_peak
	var low2: float = peak2 - Config.RECEDE_RATIO * (peak2 - low)
	_check(is_equal_approx(FloodManager.level_at(0.0), low) and is_equal_approx(FloodManager.level_at(Config.WAVE_RISE_TIME), peak2)
			and absf(FloodManager.level_at(Config.WAVE_DURATION) - low2) < 0.001 and low2 > low,
			'đợt 2 dâng từ %.2f lên %.0f rồi rút còn %.2f: mực nước nền tăng dần' % [low, peak2, low2])
	FloodManager.stop_rising()
	FloodManager.water_level = low2
	FloodManager.start_wave(2)
	var peak3: float = Config.WAVES[2].water_peak
	var low3: float = peak3 - Config.RECEDE_RATIO * (peak3 - low2)
	_check(peak3 > peak2 and peak3 <= 70.0, 'đợt 3 vẫn tăng áp lực nhưng đỉnh thấp hơn mức ngập gần toàn bản đồ')
	_check(low3 < 42.0 and Config.ENDLESS_WATER_PEAK <= peak3,
			'nước rút đủ sâu và endless không lập tức quay về đỉnh 90')
	FloodManager.stop_rising()
	FloodManager.water_level = low3
	FloodManager.start_wave(3)
	var end4: float = FloodManager.level_at(Config.WAVE_DURATION)
	_check(FloodManager.is_receding() and end4 < low3 and end4 > 0.0,
			'đợt 4 bắt đầu rút dần từ %.2f xuống %.2f' % [low3, end4])
	FloodManager.stop_rising()
	FloodManager.water_level = end4
	FloodManager.start_wave(4)
	var end5: float = FloodManager.level_at(Config.WAVE_DURATION)
	_check(end5 < end4 and end5 > 0.0, 'đợt 5 tiếp tục rút dần (%.2f -> %.2f)' % [end4, end5])
	FloodManager.stop_rising()
	FloodManager.water_level = end5
	FloodManager.start_wave(5)
	var end6: float = FloodManager.level_at(Config.WAVE_DURATION)
	_check(absf(end6) < 0.001, 'hết đợt 6 nước rút về 0%% (%.2f)' % end6)
	FloodManager.stop_rising()
	FloodManager.water_level = end6
	FloodManager.start_wave(6)
	var peak7: float = FloodManager.level_at(Config.WAVE_RISE_TIME)
	_check(not FloodManager.is_receding() and is_equal_approx(peak7, Config.WAVES[0].water_peak),
			'đợt 7 bắt đầu chu kỳ dâng mới (%.2f)' % peak7)
	FloodManager.stop_rising()
	FloodManager.water_level = FloodManager.level_at(Config.WAVE_DURATION)
	FloodManager.start_wave(7)
	FloodManager.stop_rising()
	FloodManager.water_level = FloodManager.level_at(Config.WAVE_DURATION)
	FloodManager.start_wave(8)
	var peak9: float = FloodManager.level_at(Config.WAVE_RISE_TIME)
	_check(is_equal_approx(peak9, Config.WAVES[2].water_peak), 'đợt 9 đạt lại đỉnh %.0f%%' % peak9)
	FloodManager.stop_rising()


func _test_recede() -> void:
	print('\n== Nước rút')
	_fresh()
	var eid := GraphManager.add_edge(2, 4)  # Bến Cảng – Trường Học
	FloodManager.water_level = 40.0
	_settle()
	var wet_high := _wet_land().size()
	_check(GraphManager.get_edge(eid).state != Types.EdgeState.DRY, 'biển 40: đường Bến Cảng – Trường Học ngập')
	FloodManager.water_level = 8.0  # biển hạ
	_settle(1200)  # nước đọng trong hố trũng thấm chậm
	var wet_low := _wet_land().size()
	_check(wet_low < wet_high, 'biển hạ từ 40 xuống 8: ô đất ngập ít đi (%d -> %d)' % [wet_high, wet_low])
	var above := 0
	for k in FloodManager._level.size():
		if FloodManager._sea[k] == 0 and FloodManager._level[k] > maxf(FloodManager._ground[k], 8.0) + 0.01:
			above += 1
	_check(above == 0, 'không ô đất nào còn mặt nước cao hơn biển mới (hố trũng cũng khô dần) (%d ô)' % above)
	FloodManager.water_level = 0.0
	_settle(1200)
	_check(GraphManager.get_edge(eid).state == Types.EdgeState.DRY, 'biển rút hết: đường khô lại, xe tải đi được')
	FloodManager.water_level = 40.0
	_settle()
	_check(GraphManager.get_edge(eid).state != Types.EdgeState.DRY and _wet_land().size() == wet_high, 'dâng lại tới 40: ngập như lần trước')
	GraphManager.remove_edge(eid)


# Ngưỡng tràn tính sẵn trong map Sài Gòn (grid.spill, build_mm.js) phải trùng với FloodManager tự tính.
func _test_spill_from_map() -> void:
	print("
== Ngưỡng tràn tính sẵn trong map")
	GraphManager.load_map("res://data/map_saigon.json")
	FloodManager.reset()
	var pre := FloodManager._spill.duplicate()
	_check(pre.size() == Config.GRID_COLS * Config.GRID_ROWS, "map Sài Gòn có grid.spill, FloodManager lấy sẵn (%d ô)" % pre.size())
	FloodManager._compute_spill()
	var off := 0
	for i in pre.size():
		if absf(pre[i] - FloodManager._spill[i]) > 0.01:
			off += 1
	_check(off == 0, "trùng với ngưỡng tràn FloodManager tự tính (%d ô lệch)" % off)
	GraphManager.load_map(FIXTURE_MAP)
	FloodManager.reset()


func _test_edges_follow_deepest() -> void:
	print('\n== Cạnh ngập theo độ sâu trung bình hai ô')
	_fresh()
	var eid := GraphManager.add_edge(2, 4)  # Bến Cảng – Trường Học
	var c2 := GraphManager.cell_of(GraphManager.get_map_node(2).pos)
	var c4 := GraphManager.cell_of(GraphManager.get_map_node(4).pos)
	var low := c2 if GraphManager.cell_elevation(c2) < GraphManager.cell_elevation(c4) else c4
	var high := c4 if low == c2 else c2
	FloodManager.set_cell_level(low, GraphManager.cell_elevation(low) + 20.0)
	FloodManager._update_edges()
	_check(GraphManager.get_edge(eid).state == Types.EdgeState.SHALLOW, 'một đầu sâu 20, đầu kia khô: trung bình 10, SHALLOW')
	FloodManager.set_cell_level(low, GraphManager.cell_elevation(low) + 30.0)
	FloodManager._update_edges()
	_check(GraphManager.get_edge(eid).state == Types.EdgeState.DEEP, 'một đầu sâu 30, đầu kia khô: trung bình 15, DEEP')
	_check(FloodManager.depth_at(high) < FloodManager.DRY_EPSILON, 'đầu kia vẫn khô')
	_fresh()
	eid = GraphManager.add_edge(2, 4)
	FloodManager.fill_all(GraphManager.cell_elevation(low) + 3.0)
	var eid2 := GraphManager.add_edge(4, 5)
	_check(GraphManager.get_edge(eid2).state == FloodManager.state_for_depth((
			FloodManager.depth_at(c4) + FloodManager.depth_at(GraphManager.cell_of(GraphManager.get_map_node(5).pos))) / 2.0),
			'cạnh mới vẽ lúc nước đứng yên nhận trạng thái ngay')


func _test_warning_once() -> void:
	print('\n== Cảnh báo trước 5 giây, một lần')
	_fresh()
	var eid := GraphManager.add_edge(2, 4)
	var c2 := GraphManager.cell_of(GraphManager.get_map_node(2).pos)
	var g := GraphManager.cell_elevation(c2)
	FloodManager.set_cell_level(c2, g + Config.SHALLOW_MAX - 1.0)  # sâu 14, trung bình 7: SHALLOW
	FloodManager._update_edges()
	_warnings.clear()
	for k in 3:  # ô c2 dâng 4 mỗi 0,25 giây: trung bình dâng 8 mỗi giây, còn chưa tới 5 giây là tới 15
		FloodManager._prev = FloodManager._level.duplicate()
		FloodManager.set_cell_level(c2, g + Config.SHALLOW_MAX - 1.0 + 1.0 * (k + 1))
		FloodManager._last_dt = TICK
		FloodManager._update_edges()
	var mine := _warnings.filter(func(w) -> bool: return GraphManager.get_segment_edges(eid).has(w[0]) or w[0] == eid)
	_check(mine.size() == 1, 'phát flood_warning đúng một lần (%d)' % mine.size())
	_check(mine.size() > 0 and mine[0][1] <= Config.WARNING_SECONDS, 'thời gian còn lại không quá WARNING_SECONDS')


# Ô còn khô chưa có mặt nước: cảnh báo dựa vào ô kề đang dâng tới nền ô này.
func _test_warning_dry() -> void:
	print('
== Cảnh báo sắp ngập nhẹ cho đoạn còn khô')
	_fresh()
	var eid := GraphManager.add_edge(2, 4)
	var c2 := GraphManager.cell_of(GraphManager.get_map_node(2).pos)
	var g := GraphManager.cell_elevation(c2)
	var n: Vector2i = c2 + Vector2i(0, 1)
	var j := n.y * Config.GRID_COLS + n.x
	FloodManager._ground[j] = g - 5.0  # ô kề thấp hơn và đang ngập
	FloodManager._prev = FloodManager._level.duplicate()
	FloodManager._prev[j] = g - 1.0
	FloodManager._level[j] = g - 0.5  # dâng 2 mỗi giây, còn 0,25 giây nữa ngang nền ô c2
	FloodManager._last_dt = TICK
	_warnings.clear()
	FloodManager._update_edges()
	_check(GraphManager.get_edge(eid).state == Types.EdgeState.DRY, 'đoạn vẫn khô')
	_check(_warnings.size() == 1 and _warnings[0][1] <= 1.0, 'đã phát cảnh báo sắp ngập (%d)' % _warnings.size())


func _test_overlay() -> void:
	print('\n== Lớp nước')
	_fresh()
	var ov := FloodOverlay.new()
	add_child(ov)
	EventBus.water_level_changed.emit(0.0)
	_check(ov.wet_cell_count() == 0, 'chưa ngập thì không vẽ ô nào')
	FloodManager.water_level = 12.0
	_settle()
	EventBus.water_level_changed.emit(12.0)
	_check(ov.wet_cell_count() == _wet_land().size() and ov.wet_cell_count() > 0, 'vẽ đúng số ô đất đang ngập (%d)' % ov.wet_cell_count())
	var ids := ov.flooded_node_ids()
	_check(not ids.has(0) and not ids.has(1), 'hai kho trên cao không ngập ở mực 12')
	remove_child(ov)
	ov.free()


# Bản đồ Sài Gòn: sông (grid.water) là nguồn nước; đường trên ô sông là cầu, chỉ ngập khi mực nước vượt mặt cầu.
func _test_saigon_rivers() -> void:
	print('
== Sông Sài Gòn và cầu')
	GraphManager.load_map('res://data/map_saigon.json')
	FloodManager.reset()
	var rivers := _all_cells().filter(func(c: Vector2i) -> bool: return GraphManager.cell_is_water(c))
	_check(rivers.size() > 50, 'bản đồ có sông (%d ô)' % rivers.size())
	_check(rivers.all(func(c: Vector2i) -> bool: return FloodManager.is_sea(c)), 'ô sông là nguồn nước')
	var deck := GraphManager.cell_elevation(rivers[0])
	FloodManager.water_level = 25.0
	_settle()
	_check(rivers.all(func(c: Vector2i) -> bool: return FloodManager.depth_at(c) < FloodManager.DRY_EPSILON),
			'mực 25: cầu (mặt cầu %.0f) chưa ngập' % deck)
	_check(_wet_land().size() > 0, 'mực 25: nước đã tràn từ sông lên ô đất thấp (%d ô)' % _wet_land().size())
	FloodManager.water_level = 40.0
	_settle()
	_check(absf(FloodManager.depth_at(rivers[0]) - (40.0 - deck)) < 0.01, 'mực 40: cầu ngập %.0f' % (40.0 - deck))
	GraphManager.load_map(FIXTURE_MAP)


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
		print('  [ĐẠT] ' + label)
	else:
		_failed += 1
		printerr('  [TRƯỢT] ' + label)
