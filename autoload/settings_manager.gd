extends Node

signal language_changed

const SETTINGS_PATH := "user://settings.cfg"
const LOCALE_VI := "vi"
const LOCALE_EN := "en"
const AUDIO_BUSES: Array[StringName] = [&"Master", &"BGM", &"SFX"]
const ENGLISH: Dictionary = {
	"CÀI ĐẶT": "SETTINGS",
	"Cài đặt": "Settings",
	"Điều chỉnh âm thanh, hiển thị và ngôn ngữ": "Adjust audio, display, and language settings",
	"ÂM THANH": "AUDIO",
	"TOÀN MÀN HÌNH": "FULLSCREEN",
	"NGÔN NGỮ": "LANGUAGE",
	"VIỆT NAM": "Vietnamese",
	"TIẾNG ANH": "English",
	"ÁP DỤNG": "APPLY",
	"Vòng xoay": "Roundabout",
	"Đèn giao thông": "Traffic light",
	"Đường": "Road",
	"Phà vượt sông": "Ferry",
	"Đường cao tốc": "Highway",
	"Ô đường": "Road tiles",
	"Xe tải": "Truck",
	"Ca-nô": "Rescue boat",
	"Tải 2 ngăn": "Truck capacity upgrade",
	"Ca-nô 2 ngăn": "Rescue boat capacity upgrade",
	"THẺ LỖI DỮ LIỆU": "INVALID CARD DATA",
	"ĐÃ TỐI ĐA": "MAXED OUT",
	"KHÔNG KHẢ DỤNG": "UNAVAILABLE",
	"+20 Ô đường": "+20 Road Tiles",
	"+2 Xe tải": "+2 Trucks",
	"+2 Ca-nô & +1 Phà": "+2 Boats & +1 Ferry",
	"Bộ nút giao": "Junction Kit",
	"Cao tốc & Phà": "Highway & Ferry",
	"Ca-nô 2 ngăn & Đường": "Boat Upgrade & Roads",
	"Xe tải 2 ngăn & Đường": "Truck Upgrade & Roads",
	"Đường & Cao tốc": "Roads & Highway",
	"CHƠI NGAY": "PLAY NOW",
	"HƯỚNG DẪN": "HOW TO PLAY",
	"ÂM LƯỢNG": "SETTINGS",
	"LẬP KẾ HOẠCH  •  CỨU HỘ  •  CHẠY ĐUA VỚI LŨ": "PLAN  •  RESCUE  •  RACE THE FLOOD",
	"QUAY LẠI": "BACK",
	"Chơi lại": "Restart",
	"Menu chính": "Main menu",
	"VỀ MENU": "MAIN MENU",
	"Tùy chọn ván chơi": "Game options",
	"Debug [F3]": "Debug [F3]",
	"Cân bằng nhanh": "Quick balance",
	"Đóng": "Close",
	"Thêm": "Add",
	"Thêm nhà": "Add houses",
	"Gọi SOS": "Call SOS",
	"Thêm xe tải": "Add trucks",
	"Thêm ca-nô": "Add boats",
	"SOS cùng tuyến": "Route stress",
	"TẠM DỪNG": "PAUSED",
	"Trò chơi đang tạm dừng": "The game is paused",
	"TIẾP TỤC": "RESUME",
	"CHƠI LẠI": "RESTART",
	"HƯỚNG DẪN NHANH": "QUICK GUIDE",
	"C Ứ U   H Ộ   0   G I Ờ": "24-HOUR RESCUE",
	"Bạn đã vượt qua %d đợt lũ!": "You survived %d flood waves!",
	"Đã có %d yêu cầu SOS quá hạn.": "%d SOS requests expired.",
	"TIẾP THEO   ›": "NEXT   ›",
	"‹   QUAY LẠI": "‹   BACK",
	"CHIẾN THẮNG": "VICTORY",
	"THẤT BẠI": "DEFEAT",
	"Điểm": "Score",
	"Số sao": "Stars",
	"SOS đã cứu": "SOS rescued",
	"SOS thất bại": "SOS failed",
	"Thời gian": "Time",
	"Đợt đạt tới": "Wave reached",
	"KHẢO SÁT": "SURVEY",
	"ĐỢT MỚI": "NEW WAVE",
	"CHỌN 1 THẺ NÂNG CẤP": "CHOOSE AN UPGRADE",
	"C H I   V I Ệ N   Đ Ợ T   M Ớ I": "PICK YOUR NEXT WAVE",
	"Chọn 1 thẻ duy nhất để nhận toàn bộ gói và bắt đầu đợt tiếp theo": "Choose one card to claim its rewards and start the next wave",
	"CHỌN": "SELECT",
	"KHÔNG HỢP LỆ": "INVALID",
	"Chế độ Vẽ (Chuột trái)": "Draw mode (left mouse)",
	"Chế độ Xóa (Click/kéo hoặc giữ Chuột phải)": "Erase mode (click/drag or hold right mouse)",
	"Tạm dừng / Tiếp tục (Space)": "Pause / Resume (Space)",
	"Tốc độ x%d (F)": "Speed x%d (F)",
	"Đã thêm %d/%d nhà.": "Added %d/%d houses.",
	"Đã gọi %d/%d SOS có tuyến cứu hộ.": "Called %d/%d SOS requests with a rescue route.",
	"Đã tạo %d/%d SOS cùng điểm xa nhất để thử ùn tắc.": "Created %d/%d SOS at the farthest point to test congestion.",
	"Đã thêm %d/%d xe tải.": "Added %d/%d trucks.",
	"Đã thêm %d/%d ca-nô.": "Added %d/%d boats.",
	"Đợt %d | Nước %.0f | Nhà %d | SOS chờ %d\nXe chạy %d | Ùn %d": "Wave %d | Water %.0f | Houses %d | Pending SOS %d\nMoving %d | Congested %d",
	"SẮP NGẬP": "FLOOD WARNING",
	"NƯỚC RÚT": "WATER RECEDING",
	"PHÀ MỚI": "NEW FERRY",
	"Kéo để xây đường": "Drag to build roads",
	"Giữ chuột trái và kéo qua từng ô để tô đường; chuột phải để xóa ô.": "Hold and drag the left mouse button across tiles to build roads; right-click to erase.",
	"SOS (yêu cầu cứu hộ)": "SOS (rescue request)",
	"Lương thực: hình tròn. Y tế: dấu cộng trắng.": "Food uses a circle. Medical aid uses a white cross.",
	"Nước lũ làm ngập đường": "Floodwater covers roads",
	"Đường khô chuyển sang ngập nhẹ, rồi ngập sâu khi nước dâng.": "Dry roads become shallow, then deeply flooded as water rises.",
	"Ca-nô đi đường ngập sâu": "Boats travel on flooded roads",
	"Ca-nô đi được đường ngập nhẹ và sâu; không đi đường khô.": "Boats can travel on shallow and deep floodwater, but not on dry roads.",
	"Ưu tiên yêu cầu SOS": "Prioritize an SOS",
	"Bấm vào SOS đang chờ để ưu tiên, tối đa 2 yêu cầu cùng lúc.": "Click a pending SOS to prioritize it. Up to 2 can be prioritized at once.",
	"Lũ dâng theo 3 đợt": "Flood rises in 3 waves",
	"Lũ tăng qua 3 đợt. Nếu đường bị chặn, hãy xây đường khác.": "Floodwater rises over 3 waves. Build another route if a road is blocked.",
	"Cứu hộ tự tìm đường": "Rescue vehicles find routes",
	"Xe và ca-nô tự tìm đường trên các đường đã xây; không lái trực tiếp.": "Trucks and boats automatically find routes on your roads; you do not drive them directly.",
	"Thắng và thua": "Win and lose",
	"Thắng: qua đợt 3. Thua: tích lũy 3 SOS thất bại.": "Survive wave 3 to win. Lose when 3 SOS requests fail.",
	"KHÔ": "DRY",
	"NGẬP NHẸ": "SHALLOW",
	"NGẬP SÂU": "DEEP",
	"LƯƠNG THỰC": "FOOD",
	"Y TẾ": "MEDICAL",
	"CHẠM SOS ĐỂ ƯU TIÊN": "CLICK SOS TO PRIORITIZE",
	"THẮNG: QUA 3 ĐỢT": "WIN: SURVIVE 3 WAVES",
	"THUA: 3 SOS THẤT BẠI": "LOSE: 3 FAILED SOS",
	"MASTER": "MASTER",
	"NHẠC": "MUSIC",
	"HIỆU ỨNG": "SOUND EFFECTS",
}

var language := LOCALE_VI
var fullscreen := false
var audio_levels: Dictionary = {&"Master": 1.0, &"BGM": 1.0, &"SFX": 1.0}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var file := ConfigFile.new()
	if file.load(SETTINGS_PATH) == OK:
		language = LOCALE_EN if file.get_value("display", "language", LOCALE_VI) == LOCALE_EN else LOCALE_VI
		fullscreen = bool(file.get_value("display", "fullscreen", false))
		for bus: StringName in AUDIO_BUSES:
			audio_levels[bus] = clampf(float(file.get_value("audio", String(bus), 1.0)), 0.0, 1.0)
	if OS.has_feature("web"):
		fullscreen = DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	elif fullscreen and DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	_apply_audio_levels()


func text(source: String) -> String:
	if language == LOCALE_EN:
		return String(ENGLISH.get(source, source))
	return source


func localize_tree(root: Node) -> void:
	_localize_node(root)


func _localize_node(node: Node) -> void:
	if node is Label or node is Button:
		var source := String(node.get_meta("localization_source", _source_text(node.text)))
		if not node.has_meta("localization_source"):
			node.set_meta("localization_source", source)
		node.text = text(source)
		if node is Button:
			var button := node as Button
			var tooltip_source := String(button.get_meta(
					"localization_tooltip", _source_text(button.tooltip_text)))
			if not button.has_meta("localization_tooltip"):
				button.set_meta("localization_tooltip", tooltip_source)
			button.tooltip_text = text(tooltip_source)
	for child in node.get_children():
		_localize_node(child)


func _source_text(value: String) -> String:
	for source in ENGLISH:
		if String(ENGLISH[source]) == value:
			return String(source)
	return value


func set_language(value: String) -> void:
	var next := LOCALE_EN if value == LOCALE_EN else LOCALE_VI
	if language == next:
		return
	language = next
	language_changed.emit()


func set_fullscreen(enabled: bool) -> void:
	fullscreen = enabled
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_mode(
			DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)


func save_settings() -> void:
	var file := ConfigFile.new()
	file.set_value("display", "language", language)
	file.set_value("display", "fullscreen", fullscreen)
	for bus: StringName in AUDIO_BUSES:
		file.set_value("audio", String(bus), float(audio_levels.get(bus, 1.0)))
	var error := file.save(SETTINGS_PATH)
	if error != OK:
		push_error("Could not save settings: %s" % error_string(error))


func set_audio_level(bus: StringName, level: float) -> void:
	audio_levels[bus] = clampf(level, 0.0, 1.0)
	AudioManager.set_volume(bus, float(audio_levels[bus]))


func _apply_audio_levels() -> void:
	for bus: StringName in AUDIO_BUSES:
		AudioManager.set_volume(bus, float(audio_levels.get(bus, 1.0)))
