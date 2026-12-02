extends Node2D
## Visual-only feedback for the single road edge that is about to flood.
const WARNING_COLOR := Color("#f18b91")
const WARNING_LIFETIME := 2.0
var active: Dictionary = {} # edge id -> {a, b, seconds, ttl}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	EventBus.flood_warning.connect(_on_flood_warning)
	EventBus.game_started.connect(clear_warnings)

func _position_for(node_id: int) -> Vector2:
	var node_data: Variant = GraphManager.get_map_node(node_id)
	if node_data == null:
		return Vector2(-1000.0, -1000.0)
	if node_data is Dictionary:
		return node_data.get("pos", Vector2(-1000.0, -1000.0))
	return node_data.get("pos")

func _on_flood_warning(edge_id: int, seconds_left: float) -> void:
	var edge := GraphManager.get_edge(edge_id)
	if edge == null:
		return
	var pa := _position_for(edge.node_a)
	var pb := _position_for(edge.node_b)
	if pa.x < 0.0 or pb.x < 0.0:
		return
	active[edge_id] = {"a": pa, "b": pb, "seconds": seconds_left, "ttl": WARNING_LIFETIME}
	queue_redraw()

func clear_warnings() -> void:
	active.clear()
	queue_redraw()

func _process(delta: float) -> void:
	if active.is_empty():
		return
	for key in active.keys():
		var item: Dictionary = active[key]
		item["ttl"] = float(item["ttl"]) - delta
		if float(item["ttl"]) <= 0.0:
			active.erase(key)
		else:
			active[key] = item
	queue_redraw()

func _draw() -> void:
	var flash: float = 0.22 + 0.28 * absf(sin(Time.get_ticks_msec() * 0.013))
	for item in active.values():
		draw_line(item.a, item.b, Color(WARNING_COLOR, flash), 20.0, true)
