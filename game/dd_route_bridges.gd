extends "dd_route_scenery.gd"
const DdFord := preload("dd_ford.gd")

## A route's bridges and fords: the decks laid over each gap, what a truck puts on them, and what the server and the mirrors say of them.

## gs-sim's `GSSimBridgeDecks` over [member bridges]: what a truck puts on a deck, the sag, the fall and what
## changed. Null on a road with none.
var decks: Node = null


func _build_bridges() -> void:
	for entry: Dictionary in bridges:
		var a: Vector3 = points[int(entry["a"])]
		var b: Vector3 = points[int(entry["b"])]
		var width := _width_at_sample(int(entry["a"]))
		add_child(DdFord.make(a, b, width, _rock_material() if draws else null, 1 | CAMERA_LAYER))
		if draws:
			DdFord.crumble(self, a, b, width, _rock_material())
	set_notify_transform(true)
	_lay_bridges()
	_attach_decks()


func _attach_decks() -> void:
	if bridges.is_empty():
		return

	if not GSSim.has(&"bridge_decks"):
		push_error("dangerous-delivery: gs-sim has no bridge_decks module; the bridges do not give way")
		return

	decks = ClassDB.instantiate(GSSim.MODULES[&"bridge_decks"])
	decks.name = "BridgeDecks"
	decks.call(&"configure", load("res://addons/gs_props/runtime/gs_prop_bridge.gd"), bridges, points, SAG_STEP)
	add_child(decks)


## The decks work in world space, so they are laid again whenever the route is moved.
func _lay_bridges() -> void:
	var Bridge: GDScript = load("res://addons/gs_props/runtime/gs_prop_bridge.gd")
	var planks := StandardMaterial3D.new()
	planks.albedo_color = Color(0.42, 0.3, 0.18)
	planks.roughness = 0.95
	for entry: Dictionary in bridges:
		var old: Node3D = entry.get("node")
		if old != null:
			old.queue_free()
		var deck: Node3D = Bridge.new()
		deck.name = "Bridge"
		deck.rating = float(entry["rating"])
		add_child(deck)
		var a: Vector3 = points[int(entry["a"])]
		var b: Vector3 = points[int(entry["b"])]
		var width := _width_at_sample(int(entry["a"]))
		deck.build(to_global(a), to_global(b), width, planks, 1 | CAMERA_LAYER)
		if draws:
			DdFord.rail(deck.get_node("Deck"), a.distance_to(b), width)
			DdFord.splinter(deck.get_node("Deck"), a.distance_to(b), width)
		entry["node"] = deck


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED and not bridges.is_empty() and is_inside_tree():
		_lay_bridges()


func _width_at_sample(i: int) -> float:
	return float(doc["segments"][segment_of[i]]["width"])


## Sag steps on the wire (a step is this many metres): a deck that is still sends nothing.
const SAG_STEP := 0.05


## Every deck that has sagged or fallen, as `[index, down, sag steps]`: what a joiner is told.
func describe_bridges() -> Array[Variant]:
	var out: Array[Variant] = []

	for i in bridges.size():
		var node: Node3D = bridges[i].get("node")

		if node == null:
			continue

		var sag := int(round(node.sag / SAG_STEP))

		if not node.is_standing() or sag > 0:
			out.append([i, not node.is_standing(), sag])

	return out


## A mirror's deck as the server reports it ([method bridge_changes]).
func apply_bridge(index: int, down: bool, sag_steps: int) -> void:
	if index < 0 or index >= bridges.size() or bridges[index].get("node") == null:
		return

	(bridges[index]["node"] as Node3D).apply_remote(down, float(sag_steps) * SAG_STEP)


## The speed a truck of [param mass] may hold on the bridge [param lookahead] metres ahead of
## route distance [param d] (or on it) and not bring it down; INF when none is near or in the way.
## Strain is [code]mass / (mass + 8000) * (1 + (v / 7)^2)[/code] (gs-props), held to 70% of the rating.
func bridge_safe_speed(d: float, mass: float, lookahead: float) -> float:
	return INF if decks == null else float(decks.safe_speed(d, mass, lookahead))