extends RefCounted

## F9 spawn editing for mg-dangerous-delivery: gs-game's [GSGameMapEditSpawns] over the lot's spawn line (one point, the first slot), per mountain. An edit moves the whole line with it and turns everybody who arrives. The game holds no reference: a meta entry finds the model.

const GAME_ID := "mg-dangerous-delivery"
const META := &"spawn_model"


## The model over [param game]'s lot, made on the first ask and kept across mountains.
static func model_for(game: Node) -> GSGameMapEditSpawns:
	if not game.has_meta(META):
		var id_fn := func() -> String: return String(game.mountain_id)  # hot-script: hook callback for events, setup or a script override, not on a traced tick path. Per-tick work here: WRITE IT IN RUST.
		var base_fn := func(_map_id: String) -> Array: return make_points(game)  # hot-script: hook callback for events, setup or a script override, not on a traced tick path. Per-tick work here: WRITE IT IN RUST.
		game.set_meta(META, GSGameMapEditSpawns.make(GAME_ID, id_fn, base_fn))
	return game.get_meta(META)


## One point: where the lot's first spawn slot stands.
static func make_points(game: Node) -> Array[Variant]:
	var out: Array[Variant] = []
	if game.lot == null:
		return out
	var at: Transform3D = game.lot.spawn_transform(0)
	out.append({"id": "lot", "pos": at.origin, "yaw": rad_to_deg(at.basis.get_euler().y), "team": "1"})
	return out


## Spawn number [param index]: the lot's own, carried to where an F9 edit put the first slot.
static func make_spot(game: Node, index: int) -> Transform3D:
	if game.lot == null:
		return Transform3D.IDENTITY
	var own: Transform3D = game.lot.spawn_transform(index)
	if not game.has_meta(META):
		return own
	var model: GSGameMapEditSpawns = game.get_meta(META)
	var list: Variant = model.spawn_list("1", String(game.mountain_id))
	if list.is_empty():
		return own
	var base: Vector3 = game.lot.spawn_transform(0).origin
	var turned := Basis(Vector3.UP, deg_to_rad(float(list[0]["yaw"])))
	return Transform3D(turned, own.origin + ((list[0]["pos"] as Vector3) - base))


## Registers the model's profile set on [param wb] before it starts, adds [param wb] to [param host], and attaches F9 once its api exists (with_editor).
static func wire(game: Node, wb: GSGameWorkbench, host: Node, with_editor: bool) -> void:
	var model := model_for(game)
	model.register(wb)
	host.add_child(wb)
	if with_editor:
		model.attach_when_ready(host, wb, func() -> Camera3D: return host.get_viewport().get_camera_3d(), func() -> Node: return game.lot)
