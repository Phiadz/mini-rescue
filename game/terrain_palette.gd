extends Sprite2D

const TERRAIN_SHADER := preload("res://game/terrain_palette.gdshader")

const PALETTE_SCALE := 16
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
	var smoothed_elevations := PackedFloat32Array()
	smoothed_elevations.resize(elevations.size())
	for y in Config.GRID_ROWS:
		for x in Config.GRID_COLS:
			var index := y * Config.GRID_COLS + x
			smoothed_elevations[index] = _sample_smoothed_grid(elevations, x, y)
	var palette := Image.create(
			Config.GRID_COLS * PALETTE_SCALE,
			Config.GRID_ROWS * PALETTE_SCALE,
			false, Image.FORMAT_RGBA8)
	for y in palette.get_height():
		var grid_y := (float(y) + 0.5) / PALETTE_SCALE - 0.5
		for x in palette.get_width():
			var grid_x := (float(x) + 0.5) / PALETTE_SCALE - 0.5
			var elevation := _sample_cubic_grid(smoothed_elevations, grid_x, grid_y)
			var bank_weight := _smoothstep(0.18, 0.68, _sample_grid(banks, grid_x, grid_y))
			var color := biome_color(elevation, false).lerp(COLOR_SAND, bank_weight)
			palette.set_pixel(x, y, color)
	var palette_texture := ImageTexture.create_from_image(palette)
	var shader_material := ShaderMaterial.new()
	shader_material.shader = TERRAIN_SHADER
	shader_material.set_shader_parameter("biome_texture", palette_texture)
	material = shader_material
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR


static func biome_color(elevation: float, is_bank: bool) -> Color:
	if is_bank:
		return COLOR_SAND
	if elevation < 24.0:
		return COLOR_LOWLAND
	if elevation < 30.0:
		return COLOR_LOWLAND.lerp(COLOR_GRASSLAND, _smoothstep(24.0, 30.0, elevation))
	if elevation < 42.0:
		return COLOR_GRASSLAND
	if elevation < 48.0:
		return COLOR_GRASSLAND.lerp(COLOR_FOREST, _smoothstep(42.0, 48.0, elevation))
	if elevation < 64.0:
		return COLOR_FOREST
	if elevation < 70.0:
		return COLOR_FOREST.lerp(COLOR_HIGHLAND, _smoothstep(64.0, 70.0, elevation))
	if elevation < 80.0:
		return COLOR_HIGHLAND
	if elevation < 86.0:
		return COLOR_HIGHLAND.lerp(COLOR_MOUNTAIN, _smoothstep(80.0, 86.0, elevation))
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


static func _sample_cubic_grid(values: PackedFloat32Array, x: float, y: float) -> float:
	var x0 := floori(x)
	var y0 := floori(y)
	var tx := x - float(x0)
	var ty := y - float(y0)
	var rows := PackedFloat32Array()
	rows.resize(4)
	var local_min := INF
	var local_max := -INF
	for row in range(4):
		var grid_y := clampi(y0 + row - 1, 0, Config.GRID_ROWS - 1)
		var p0 := values[grid_y * Config.GRID_COLS + clampi(x0 - 1, 0, Config.GRID_COLS - 1)]
		var p1 := values[grid_y * Config.GRID_COLS + clampi(x0, 0, Config.GRID_COLS - 1)]
		var p2 := values[grid_y * Config.GRID_COLS + clampi(x0 + 1, 0, Config.GRID_COLS - 1)]
		var p3 := values[grid_y * Config.GRID_COLS + clampi(x0 + 2, 0, Config.GRID_COLS - 1)]
		rows[row] = _catmull_rom(p0, p1, p2, p3, tx)
		for value in [p0, p1, p2, p3]:
			local_min = minf(local_min, value)
			local_max = maxf(local_max, value)
	var result := _catmull_rom(rows[0], rows[1], rows[2], rows[3], ty)
	return clampf(result, local_min, local_max)


static func _catmull_rom(p0: float, p1: float, p2: float, p3: float, weight: float) -> float:
	var weight_squared := weight * weight
	var weight_cubed := weight_squared * weight
	return 0.5 * (
			2.0 * p1
			+ (-p0 + p2) * weight
			+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * weight_squared
			+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * weight_cubed)


static func _sample_smoothed_grid(values: PackedFloat32Array, x: float, y: float) -> float:
	var total := 0.0
	for dy in range(-2, 3):
		var weight_y := 6.0 if dy == 0 else (4.0 if absi(dy) == 1 else 1.0)
		for dx in range(-2, 3):
			var weight_x := 6.0 if dx == 0 else (4.0 if absi(dx) == 1 else 1.0)
			total += _sample_grid(values, x + dx, y + dy) * weight_x * weight_y
	return total / 256.0


static func _smoothstep(edge_a: float, edge_b: float, value: float) -> float:
	var t := clampf((value - edge_a) / (edge_b - edge_a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)
