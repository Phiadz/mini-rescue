extends Node

var _passed := 0
var _failed := 0


func _ready() -> void:
	var original_language := SettingsManager.language
	SettingsManager.set_language(SettingsManager.LOCALE_EN)
	_check(SettingsManager.text("CÀI ĐẶT") == "SETTINGS",
			"cài đặt được dịch sang tiếng Anh")
	_check(SettingsManager.text("Cài đặt") == "Settings",
			"nhãn Cài đặt trên menu được dịch sang tiếng Anh")
	var dynamic_label := Label.new()
	dynamic_label.text = SettingsManager.text("SẮP NGẬP")
	SettingsManager.localize_tree(dynamic_label)
	SettingsManager.set_language(SettingsManager.LOCALE_VI)
	SettingsManager.localize_tree(dynamic_label)
	_check(dynamic_label.text == "SẮP NGẬP",
			"nhãn đã dịch có thể chuyển ngược về tiếng Việt")
	SettingsManager.set_language(original_language)
	dynamic_label.free()

	print("\nKết quả settings manager: %d đạt, %d trượt" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error("  [TRƯỢT] " + label)
		return
	print("  [ĐẠT] ", label)
