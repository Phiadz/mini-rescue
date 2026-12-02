extends Control

signal back_pressed

const Style = preload("res://ui/style.gd")
const BUSES: Array[StringName] = [&"Master", &"BGM", &"SFX"]
const TITLES := ["MASTER", "NHẠC", "HIỆU ỨNG"]

var sliders: Array[HSlider] = []
var numbers: Array[Label] = []
var initial_levels: Array[float] = []
var initial_fullscreen := false
var initial_language := SettingsManager.LOCALE_VI
var title_label: Label
var subtitle_label: Label
var bus_labels: Array[Label] = []
var fullscreen_check: CheckButton
var language_label: Label
var language_option: OptionButton
var back_button: Button
var apply_button: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var dim := ColorRect.new()
	add_child(dim)
	Style.full(dim)
	dim.color = Color(0, 0.02, 0.05, 0.77)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	Style.rect(self, 165, 40, 950, 640, Color("#0c2035"), Style.CYAN, 20)
	title_label = Style.text(self, "", 220, 57, 840, 58, 42, Style.WHITE, true)
	subtitle_label = Style.text(self, "", 260, 115, 760, 32, 18, Style.MUTED, true)

	for i in range(BUSES.size()):
		var y := 164 + i * 76
		Style.rect(self, 215, y, 850, 66, Color("#12304d"), Color("#255e8c"), 13)
		bus_labels.append(Style.text(self, "", 246, y + 10, 230, 46, 22, Style.WHITE))
		var value := _get_bus_value(BUSES[i])
		initial_levels.append(value)
		var slider := HSlider.new()
		add_child(slider)
		slider.position = Vector2(478, y + 11)
		slider.size = Vector2(445, 44)
		slider.min_value = 0.0
		slider.max_value = 100.0
		slider.step = 1.0
		slider.value = roundi(value * 100.0)
		slider.add_theme_stylebox_override("slider", Style.rounded(Color("#071b2c"), Color("#1689cd"), 7, 1))
		slider.add_theme_stylebox_override("grabber_area", Style.rounded(Color("#168de6"), Color.TRANSPARENT, 7, 0))
		slider.add_theme_stylebox_override("grabber_area_highlight", Style.rounded(Style.CYAN, Color.TRANSPARENT, 7, 0))
		slider.value_changed.connect(_on_change.bind(i))
		slider.drag_ended.connect(_on_slider_drag_ended)
		sliders.append(slider)
		numbers.append(Style.text(self, "%d%%" % roundi(value * 100.0), 944, y + 10, 91, 46, 20, Style.YELLOW, true))

	Style.rect(self, 215, 403, 850, 62, Color("#12304d"), Color("#255e8c"), 13)
	fullscreen_check = CheckButton.new()
	add_child(fullscreen_check)
	fullscreen_check.position = Vector2(244, 408)
	fullscreen_check.size = Vector2(790, 52)
	fullscreen_check.add_theme_font_size_override("font_size", 22)
	fullscreen_check.add_theme_color_override("font_color", Style.WHITE)
	fullscreen_check.toggled.connect(SettingsManager.set_fullscreen)
	initial_fullscreen = SettingsManager.fullscreen
	fullscreen_check.button_pressed = initial_fullscreen

	Style.rect(self, 215, 479, 850, 62, Color("#12304d"), Color("#255e8c"), 13)
	language_label = Style.text(self, "", 246, 487, 230, 46, 22, Style.WHITE)
	language_option = OptionButton.new()
	add_child(language_option)
	language_option.position = Vector2(478, 488)
	language_option.size = Vector2(320, 44)
	language_option.add_item("")
	language_option.add_item("")
	language_option.item_selected.connect(_on_language_selected)
	initial_language = SettingsManager.language

	back_button = Style.button(self, "", 253, 576, 352, 60, Color("#27547a"), 24)
	back_button.pressed.connect(_cancel)
	apply_button = Style.button(self, "", 670, 576, 354, 60, Color("#efbf35"), 24, Color("#142235"))
	apply_button.pressed.connect(_apply)
	_refresh_text()


func _refresh_text() -> void:
	title_label.text = SettingsManager.text("CÀI ĐẶT")
	subtitle_label.text = SettingsManager.text("Điều chỉnh âm thanh, hiển thị và ngôn ngữ")
	for i in range(bus_labels.size()):
		bus_labels[i].text = SettingsManager.text(TITLES[i])
	fullscreen_check.text = SettingsManager.text("TOÀN MÀN HÌNH")
	language_label.text = SettingsManager.text("NGÔN NGỮ")
	language_option.set_item_text(0, SettingsManager.text("VIỆT NAM"))
	language_option.set_item_text(1, SettingsManager.text("TIẾNG ANH"))
	language_option.select(1 if SettingsManager.language == SettingsManager.LOCALE_EN else 0)
	back_button.text = SettingsManager.text("QUAY LẠI")
	apply_button.text = SettingsManager.text("ÁP DỤNG")


func _on_language_selected(index: int) -> void:
	SettingsManager.set_language(SettingsManager.LOCALE_EN if index == 1 else SettingsManager.LOCALE_VI)
	_refresh_text()


func _on_slider_drag_ended(_value_changed: bool) -> void:
	AudioManager.play_sfx(&"ui_click")


func _get_bus_value(name: StringName) -> float:
	var idx := AudioServer.get_bus_index(name)
	if idx < 0:
		return 1.0
	return 0.0 if AudioServer.is_bus_mute(idx) else clampf(db_to_linear(AudioServer.get_bus_volume_db(idx)), 0.0, 1.0)


func _on_change(value: float, idx: int) -> void:
	numbers[idx].text = "%d%%" % roundi(value)
	SettingsManager.set_audio_level(BUSES[idx], value / 100.0)


func _cancel() -> void:
	for i in range(BUSES.size()):
		SettingsManager.set_audio_level(BUSES[i], initial_levels[i])
		sliders[i].set_value_no_signal(roundi(initial_levels[i] * 100.0))
		numbers[i].text = "%d%%" % roundi(initial_levels[i] * 100.0)
	SettingsManager.set_fullscreen(initial_fullscreen)
	fullscreen_check.set_pressed_no_signal(initial_fullscreen)
	SettingsManager.set_language(initial_language)
	back_pressed.emit()


func _apply() -> void:
	for i in range(BUSES.size()):
		initial_levels[i] = float(sliders[i].value) / 100.0
	SettingsManager.fullscreen = fullscreen_check.button_pressed
	initial_fullscreen = SettingsManager.fullscreen
	initial_language = SettingsManager.language
	SettingsManager.save_settings()
	back_pressed.emit()
