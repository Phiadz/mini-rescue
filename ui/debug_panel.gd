extends Control

const PANEL_SIZE := Vector2(310.0, 410.0)
const PANEL_BG := Color("#121e2b")
const PANEL_BORDER := Color("#426078")
const INK := Color("#f2f8ff")
const MUTED := Color("#a9bdcc")

var _expanded := false
var _game_active := false
var _refresh_left := 0.0
var _status: Label
var _stats: Label
var _panel: PanelContainer
var _toggle: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_toggle()
	_build_panel()
	_update_visibility()


func set_game_active(active: bool) -> void:
	_game_active = active
	if not active:
		_expanded = false
	_update_visibility()


func toggle_open() -> void:
	if not _game_active:
		return
	_expanded = not _expanded
	_update_visibility()


func _build_toggle() -> void:
	_toggle = Button.new()
	_toggle.text = "Debug [F3]"
	_toggle.anchor_left = 0.0
	_toggle.anchor_right = 0.0
	_toggle.anchor_top = 1.0
	_toggle.anchor_bottom = 1.0
	_toggle.offset_left = 12.0
	_toggle.offset_top = -46.0
	_toggle.offset_right = 154.0
	_toggle.offset_bottom = -12.0
	_toggle.pressed.connect(toggle_open)
	add_child(_toggle)


func _build_panel() -> void:
	_panel = PanelContainer.new()
	_panel.anchor_left = 0.0
	_panel.anchor_right = 0.0
	_panel.anchor_top = 1.0
	_panel.anchor_bottom = 1.0
	_panel.offset_left = 12.0
	_panel.offset_right = 12.0 + PANEL_SIZE.x
	_panel.offset_bottom = -54.0
	_panel.offset_top = -54.0 - PANEL_SIZE.y
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL_BG
	style.border_color = PANEL_BORDER
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	_panel.add_child(margin)

	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 8)
	margin.add_child(rows)

	var heading := HBoxContainer.new()
	rows.add_child(heading)
	var title := Label.new()
	title.text = "Cân bằng nhanh"
	title.add_theme_color_override("font_color", INK)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	var close := Button.new()
	close.text = "Đóng"
	close.pressed.connect(toggle_open)
	heading.add_child(close)

	_stats = Label.new()
	_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_stats.add_theme_color_override("font_color", MUTED)
	rows.add_child(_stats)
	_add_action_row(rows, "Thêm nhà", 1, _on_add_houses)
	_add_action_row(rows, "Gọi SOS", 1, _on_add_sos)
	_add_action_row(rows, "SOS cùng tuyến", 8, _on_add_congestion)
	_add_action_row(rows, "Thêm xe tải", 1, _on_add_trucks)
	_add_action_row(rows, "Thêm ca-nô", 1, _on_add_boats)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_color_override("font_color", INK)
	rows.add_child(_status)


func _add_action_row(parent: VBoxContainer, title: String, initial: int, handler: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	var label := Label.new()
	label.text = title
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var amount := SpinBox.new()
	amount.min_value = 1
	amount.max_value = 20
	amount.step = 1
	amount.value = initial
	amount.custom_minimum_size.x = 72.0
	row.add_child(amount)
	var button := Button.new()
	button.text = "Thêm"
	button.pressed.connect(handler.bind(amount))
	row.add_child(button)


func _on_add_houses(amount: SpinBox) -> void:
	var requested := int(amount.value)
	var added: int = RescueManager.debug_spawn_houses(requested)
	_set_status(SettingsManager.text("Đã thêm %d/%d nhà.") % [added, requested])


func _on_add_sos(amount: SpinBox) -> void:
	var requested := int(amount.value)
	var added: int = RescueManager.debug_spawn_sos(requested)
	_set_status(SettingsManager.text("Đã gọi %d/%d SOS có tuyến cứu hộ.") % [added, requested])


func _on_add_congestion(amount: SpinBox) -> void:
	var requested := int(amount.value)
	var added: int = RescueManager.debug_spawn_congestion(requested)
	_set_status(SettingsManager.text("Đã tạo %d/%d SOS cùng điểm xa nhất để thử ùn tắc.") % [added, requested])


func _on_add_trucks(amount: SpinBox) -> void:
	var requested := int(amount.value)
	var added: int = RescueManager.debug_add_vehicles(Types.VehicleType.TRUCK, requested)
	_set_status(SettingsManager.text("Đã thêm %d/%d xe tải.") % [added, requested])


func _on_add_boats(amount: SpinBox) -> void:
	var requested := int(amount.value)
	var added: int = RescueManager.debug_add_vehicles(Types.VehicleType.BOAT, requested)
	_set_status(SettingsManager.text("Đã thêm %d/%d ca-nô.") % [added, requested])


func _set_status(message: String) -> void:
	_status.text = message
	_refresh_stats()


func _process(delta: float) -> void:
	if not _game_active or not _expanded:
		return
	_refresh_left -= delta
	if _refresh_left <= 0.0:
		_refresh_left = 0.5
		_refresh_stats()


func _refresh_stats() -> void:
	if _stats == null:
		return
	var houses := 0
	for id in GraphManager.get_node_ids():
		var node := GraphManager.get_map_node(id)
		if node != null and node.kind == Types.NodeKind.DISTRICT and node.name.is_empty():
			houses += 1
	var wave := GameManager.get_current_wave() + 1
	var active_sos: int = RescueManager.get_pending_requests().size()
	var traffic: Dictionary = RescueManager.debug_traffic_stats()
	_stats.text = SettingsManager.text("Đợt %d | Nước %.0f | Nhà %d | SOS chờ %d\nXe chạy %d | Ùn %d") % [
		wave, FloodManager.get_water_level(), houses, active_sos,
		int(traffic.moving), int(traffic.jammed)]


func _update_visibility() -> void:
	if _toggle == null:
		return
	visible = _game_active
	_toggle.visible = _game_active
	_panel.visible = _game_active and _expanded
