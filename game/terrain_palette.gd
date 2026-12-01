extends Sprite2D

const TERRAIN_SHADER := preload("res://game/terrain_palette.gdshader")

const PALETTE_SCALE := 4
const COLOR_SAND := Color("#e9c86a")
const COLOR_LOWLAND := Color("#b5d58b")
const COLOR_GRASSLAND := Color("#8fc66b")
const COLOR_FOREST := Color("#4f995d")
const COLOR_HIGHLAND := Color("#84975c")
const COLOR_MOUNTAIN := Color("#b6aa99")


func _ready() -> void:
	EventBus.game_started.connect(_apply_terrain_palette)


func _apply_terrain_palette() -> void:
	var elevations := PackedFloat32Array()
	var banks := PackedFloat32Array()
	elevations.resize(Config.GRID_COLS * Config.GRID_ROWS)
	banks.resize(elevations.size())
	for y in Config.GRID_ROWS:
		for x in Config.GRID_COLS:
			var index := y * Config.GRID_COLS + x
			var cell := Vector2i(x, y)
			elevations[index] = GraphManager.cell_elevation(cell)
			banks[index] = 1.0 if GraphManager.cell_is_bank(cell) else 0.0
	var palette := Image.create(
			Config.GRID_COLS * PALETTE_SCALE,
			Config.GRID_ROWS * PALETTE_SCALE,
			false, Image.FORMAT_RGBA8)
	var relief := Image.create(
			Config.GRID_COLS * PALETTE_SCALE,
			Config.GRID_ROWS * PALETTE_SCALE,
			false, Image.FORMAT_RGBA8)
	for y in palette.get_height():
		var grid_y := (float(y) + 0.5) / PALETTE_SCALE - 0.5
		for x in palette.get_width():
			var grid_x := (float(x) + 0.5) / PALETTE_SCALE - 0.5
			var elevation := _sample_smoothed_grid(elevations, grid_x, grid_y)
			var bank_weight := _smoothstep(0.18, 0.68, _sample_grid(banks, grid_x, grid_y))
			var color := biome_color(elevation, false).lerp(COLOR_SAND, bank_weight)
			palette.set_pixel(x, y, color)
			var height := clampf(elevation / 100.0, 0.0, 1.0)
			relief.set_pixel(x, y, Color(height, height, height, 1.0))
	var palette_texture := ImageTexture.create_from_image(palette)
	var relief_texture := ImageTexture.create_from_image(relief)
	var shader_material := ShaderMaterial.new()
	shader_material.shader = TERRAIN_SHADER
	shader_material.set_shader_parameter("biome_texture", palette_texture)
	shader_material.set_shader_parameter("height_texture", relief_texture)
	shader_material.set_shader_parameter("height_texel_size",
			Vector2(1.0 / relief.get_width(), 1.0 / relief.get_height()))
	material = shader_material
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR


static func biome_color(elevation: float, is_bank: bool) -> Color:
	if is_bank:
		return COLOR_SAND
	if elevation < 24.0:
		return COLOR_LOWLAND
	if elevation < 34.0:
		return COLOR_LOWLAND.lerp(COLOR_GRASSLAND, _smoothstep(24.0, 34.0, elevation))
	if elevation < 44.0:
		return COLOR_GRASSLAND
	if elevation < 54.0:
		return COLOR_GRASSLAND.lerp(COLOR_FOREST, _smoothstep(44.0, 54.0, elevation))
	if elevation < 66.0:
		return COLOR_FOREST
	if elevation < 76.0:
		return COLOR_FOREST.lerp(COLOR_HIGHLAND, _smoothstep(66.0, 76.0, elevation))
	if elevation < 82.0:
		return COLOR_HIGHLAND
	if elevation < 90.0:
		return COLOR_HIGHLAND.lerp(COLOR_MOUNTAIN, _smoothstep(82.0, 90.0, elevation))
	return COLOR_MOUNTAIN


static func _sample_grid(values: PackedFloat32Array, x: float, y: float) -> float:
	var x0 := floori(x)
	var y0 := floori(y)
	var x1 := x0 + 1
	var y1 := y0 + 1
	var tx := x - float(x0)
	var ty := y - float(y0)
	x0 = clampi(x0, 0, Config.GRID_COLS - 1)
	x1 = clampi(x1, 0, Config.GRID_COLS - 1)
	y0 = clampi(y0, 0, Config.GRID_ROWS - 1)
	y1 = clampi(y1, 0, Config.GRID_ROWS - 1)
	var top := lerpf(values[y0 * Config.GRID_COLS + x0], values[y0 * Config.GRID_COLS + x1], tx)
	var bottom := lerpf(values[y1 * Config.GRID_COLS + x0], values[y1 * Config.GRID_COLS + x1], tx)
	return lerpf(top, bottom, ty)


static func _sample_smoothed_grid(values: PackedFloat32Array, x: float, y: float) -> float:
	var total := 0.0
	for dy in range(-1, 2):
		var weight_y := 2.0 if dy == 0 else 1.0
		for dx in range(-1, 2):
			var weight_x := 2.0 if dx == 0 else 1.0
			total += _sample_grid(values, x + dx, y + dy) * weight_x * weight_y
	return total / 16.0


static func _smoothstep(edge_a: float, edge_b: float, value: float) -> float:
	var t := clampf((value - edge_a) / (edge_b - edge_a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)
