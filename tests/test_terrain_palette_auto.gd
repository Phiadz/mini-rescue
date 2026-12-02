extends Node

const TerrainPaletteScript := preload("res://game/terrain_palette.gd")
const GroundTexture := preload("res://assets/icons/terrain/saigon_grid_base.png")

var _passed := 0
var _failed := 0


func _ready() -> void:
	GraphManager.load_map(Config.MAP_PATH)
	_check(TerrainPaletteScript.biome_color(50.0, true)
			.is_equal_approx(TerrainPaletteScript.COLOR_SAND),
			"bờ sông dùng màu cát")
	_check(not TerrainPaletteScript.biome_color(20.0, false).is_equal_approx(
			TerrainPaletteScript.biome_color(55.0, false))
			and not TerrainPaletteScript.biome_color(55.0, false).is_equal_approx(
			TerrainPaletteScript.biome_color(86.0, false)),
			"địa hình thấp, rừng và núi có màu riêng")
	_check(TerrainPaletteScript.biome_color(35.0, false).is_equal_approx(
			TerrainPaletteScript.COLOR_GRASSLAND)
			and TerrainPaletteScript.biome_color(60.0, false).is_equal_approx(
			TerrainPaletteScript.COLOR_FOREST),
			"màu biome giữ rõ vùng chính, không pha nhòa qua cả dải cao độ")
	var biome_transition := TerrainPaletteScript.biome_color(27.0, false)
	_check(not biome_transition.is_equal_approx(TerrainPaletteScript.COLOR_LOWLAND)
			and not biome_transition.is_equal_approx(TerrainPaletteScript.COLOR_GRASSLAND),
			"ranh giới biome có dải chuyển tiếp mượt thay vì đổi màu gắt theo ô")
	var forest := TerrainPaletteScript.biome_color(55.0, false)
	var mountain := TerrainPaletteScript.biome_color(90.0, false)
	var sand := TerrainPaletteScript.biome_color(50.0, true)
	_check(forest.g > forest.r * 1.35 and sand.r > sand.g and mountain.r > mountain.g,
			"màu rừng, cát và núi có tương phản sắc độ rõ")
	var elevations := PackedFloat32Array()
	elevations.resize(Config.GRID_COLS * Config.GRID_ROWS)
	elevations.fill(50.0)
	elevations[9 * Config.GRID_COLS + 16] = 100.0
	var smoothed_peak := TerrainPaletteScript._sample_smoothed_grid(elevations, 16.0, 9.0)
	_check(smoothed_peak > 50.0 and smoothed_peak < 100.0,
			"làm mềm cao độ hình ảnh để địa hình thành các vùng liền mạch")
	var curve := PackedFloat32Array()
	curve.resize(Config.GRID_COLS * Config.GRID_ROWS)
	for y in Config.GRID_ROWS:
		for x in Config.GRID_COLS:
			curve[y * Config.GRID_COLS + x] = float(x * x)
	var left_slope := (
			TerrainPaletteScript._sample_cubic_grid(curve, 14.99, 8.0)
			- TerrainPaletteScript._sample_cubic_grid(curve, 14.98, 8.0)) * 100.0
	var right_slope := (
			TerrainPaletteScript._sample_cubic_grid(curve, 15.02, 8.0)
			- TerrainPaletteScript._sample_cubic_grid(curve, 15.01, 8.0)) * 100.0
	_check(absf(left_slope - right_slope) < 1.0,
			"nội suy địa hình giữ độ dốc liên tục qua ranh giới ô")

	var ground := Sprite2D.new()
	ground.texture = GroundTexture
	ground.set_script(TerrainPaletteScript)
	add_child(ground)
	ground.call("_apply_terrain_palette")
	await get_tree().process_frame
	var shader_material := ground.material as ShaderMaterial
	var palette_texture: Texture2D = null
	if shader_material != null:
		palette_texture = shader_material.get_shader_parameter("biome_texture") as Texture2D
	_check(palette_texture != null
			and palette_texture.get_size() == Vector2(
					Config.GRID_COLS * TerrainPaletteScript.PALETTE_SCALE,
					Config.GRID_ROWS * TerrainPaletteScript.PALETTE_SCALE)
			and palette_texture.get_width() / Config.GRID_COLS >= 16,
			"bảng màu có ít nhất 16 mẫu mỗi ô để giảm răng cưa")

	if palette_texture != null:
		var palette := palette_texture.get_image()
		var bank_checked := false
		var mountain_checked := false
		for y in Config.GRID_ROWS:
			for x in Config.GRID_COLS:
				var cell := Vector2i(x, y)
				if not bank_checked and GraphManager.cell_is_bank(cell):
					var bank_color := palette.get_pixel(
							x * TerrainPaletteScript.PALETTE_SCALE + 2,
							y * TerrainPaletteScript.PALETTE_SCALE + 2)
					bank_checked = bank_color.r > bank_color.g
				if not mountain_checked and GraphManager.cell_elevation(cell) >= 82.0:
					var mountain_color := palette.get_pixel(
							x * TerrainPaletteScript.PALETTE_SCALE + 2,
							y * TerrainPaletteScript.PALETTE_SCALE + 2)
					mountain_checked = mountain_color.r > mountain_color.g \
							and mountain_color.g > mountain_color.b
		_check(bank_checked, "ô bờ sông trong map dùng đúng màu cát")
		_check(mountain_checked, "ô cao độ núi trong map dùng đúng màu núi")

	print("\nKết quả terrain palette: %d đạt, %d trượt" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
		print("  [ĐẠT] ", label)
	else:
		_failed += 1
		push_error("  [TRƯỢT] " + label)
