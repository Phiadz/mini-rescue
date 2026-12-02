extends Node2D
# Chủ sở hữu: E. Chỉ vẽ hạ tầng đã được đặt: roundabout trong GraphManager.get_rings() và đèn do
# RescueManager.junction_kind() nhận diện từ GraphManager.has_traffic_light().

const ISLAND_COLOR := Color('#cfe3b4')
const ISLAND_EDGE := Color('#a9c78c')
const ISLAND_RADIUS := {2: 8.0}
const ARROW_COLOR := Color('#9fb3bd')
const SHALLOW_ARROW_COLOR := Color('#b9862b')
const DEEP_ARROW_COLOR := Color('#d8f0fb')
const ARROW_SIZE := 4.0
const ISLAND_EDGE_WIDTH := 1.5
const GREEN := Color('#34c759')
const RED := Color('#ff3b30')
const POLE_COLOR := Color('#33485a')
const POLE_OFFSET := Vector2(15, -15)  # góc trên bên phải của ô
const POLE_SIZE := Vector2(8, 15)
const DOT_RADIUS := 2.6
const BAR_DIST := 15.0      # vạch dừng cách tâm nút (px), ngay trước vùng nút giao
const BAR_HALF := 4.0       # nửa chiều dài vạch, vừa một làn
const BAR_WIDTH := 3.0
const LANE := 5.5           # làn vào lệch phải hướng đi, như Vehicle.LANE_OFFSET

var _rings: Array = []
var _lights: Array[int] = []
var _phases := {}  # nút đèn -> trục ngang đang xanh không (lúc vẽ lần trước)


func _ready() -> void:
	EventBus.road_changed.connect(_rebuild)
	EventBus.game_started.connect(_rebuild)
	EventBus.edge_state_changed.connect(_on_edge_state_changed)
	_rebuild()


func _rebuild() -> void:
	_rings = GraphManager.get_rings().duplicate()
	_rings.append_array(GraphManager.get_retiring_rings())
	_lights.clear()
	for id in GraphManager.get_road_ids():
		if RescueManager.junction_kind(id) == RescueManager.JUNCTION_LIGHT:
			_lights.append(id)
	set_process(not _lights.is_empty())
	queue_redraw()


func _process(_delta: float) -> void:
	for id in _lights:
		if not _phases.has(id) or _phases[id] != RescueManager.light_green(id, Vector2.RIGHT):
			queue_redraw()
			return


func _on_edge_state_changed(edge_id: int, _state: int) -> void:
	for ring in _rings:
		if not ring.get("retiring", false) and ring.edges.has(edge_id):
			queue_redraw()
			return


func _draw() -> void:
	_phases.clear()
	for r in _rings:
		var radius: float = ISLAND_RADIUS[r.size]
		var retiring: bool = r.get("retiring", false)
		draw_circle(r.center, radius + ISLAND_EDGE_WIDTH, _ring_color(ISLAND_EDGE, retiring))
		draw_circle(r.center, radius, _ring_color(ISLAND_COLOR, retiring))
		var positions: Array[Vector2] = []
		if retiring:
			for i in r.node_positions.size():
				var position: Vector2 = r.node_positions[i]
				positions.append(position)
		else:
			for id in r.nodes:
				var node := GraphManager.get_map_node(id)
				if node != null:
					positions.append(node.pos)
		for k in positions.size():  # mũi tên chiều chạy ở giữa mỗi cạnh vòng
			var a: Vector2 = positions[k]
			var b: Vector2 = positions[(k + 1) % positions.size()]
			var corner: Vector2 = a + b - r.center
			var d := a.direction_to(corner)
			var p := d.rotated(PI / 2.0)
			var m := a.lerp(corner, 0.5)
			var arrow_color := ARROW_COLOR
			if not retiring:
				var edge_id: int = r.arrow_edges[k] if r.has("arrow_edges") else r.edges[k]
				var edge = GraphManager.get_edge(edge_id)
				if edge != null:
					match edge.state:
						Types.EdgeState.SHALLOW:
							arrow_color = SHALLOW_ARROW_COLOR
						Types.EdgeState.DEEP:
							arrow_color = DEEP_ARROW_COLOR
			draw_colored_polygon(PackedVector2Array([m + d * ARROW_SIZE, m - d * ARROW_SIZE + p * ARROW_SIZE, m - d * ARROW_SIZE - p * ARROW_SIZE]),
					_ring_color(arrow_color, retiring))
	for id in _lights:
		var n := GraphManager.get_map_node(id)
		if n == null:
			continue
		var h_green := RescueManager.light_green(id, Vector2.RIGHT)
		var v_green := RescueManager.light_green(id, Vector2.DOWN)
		_phases[id] = h_green
		for eid in GraphManager.get_edges_of(id):
			var e := GraphManager.get_edge(eid)
			var other: MapNode = GraphManager.get_map_node(e.other_end(id)) if e != null else null
			if other == null:
				continue
			var d := n.pos.direction_to(other.pos)  # hướng ra nhánh; xe vào đi theo -d
			var into := -d
			var center := n.pos + d * BAR_DIST + into.rotated(PI / 2.0) * LANE
			var across := d.rotated(PI / 2.0) * BAR_HALF
			var green := RescueManager.light_green(id, into)
			draw_line(center - across, center + across, GREEN if green else RED, BAR_WIDTH, true)
		var pole := Rect2(n.pos + POLE_OFFSET - POLE_SIZE / 2.0, POLE_SIZE)
		draw_rect(pole, POLE_COLOR)
		draw_circle(pole.position + Vector2(POLE_SIZE.x / 2.0, POLE_SIZE.y * 0.28), DOT_RADIUS, GREEN if h_green else RED)
		draw_circle(pole.position + Vector2(POLE_SIZE.x / 2.0, POLE_SIZE.y * 0.72), DOT_RADIUS, GREEN if v_green else RED)


static func _ring_color(color: Color, retiring: bool) -> Color:
	if retiring:
		color.a *= 0.38
	return color
