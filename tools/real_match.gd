extends GSGameRealMatch

## Dangerous-Delivery's real-match capture on gs-game's shared GSGameRealMatch (docs/real-match.md there): the shipped client offline with bots, one stretch of play.
## The game has no map picker, so it plays the map it boots into.

## The game has no player node: the local driver with a trip under way and its truck in the world is "in a live match".
func _driver() -> Variant:
	var g: Variant = client.get("game")
	return g.drivers.get(client.local_key) if g != null else null


var _started_for: Object = null


## The client boots into the garage: the first poll starts the first route, then the trip with its truck in the world is "live".
func _is_live() -> bool:
	var d: Variant = _driver()
	if d == null:
		return false
	if d.trip == null and _started_for != d:
		_started_for = d
		client.game.config.quick_start = true
		client._act("start", {"route": "dd_foothills"})
		return false
	return d.trip != null and is_instance_valid(d.truck)


func _arm(_clip: String) -> Node:
	if not await _live(LIVE_WAIT):
		return null
	# The window is the driver's own view: the cab, not the chase camera that stands in for it.
	client.set("camera_mode", 1)  # CameraMode.CAB (dd_client_state.gd)
	# The client moves its camera to the cab on its next frames: filming at once opened the clip on one chase-camera frame.
	for _k in 3:
		await process_frame
	var d: Variant = _driver()
	return d.truck as Node if d != null else null


## The truck takes the arrow actions (the client reads them next to its own bindings): throttle held and the wheel turned toward the route's
## next point (a blind drive ran the truck into the rail), so the clip shows a truck going down its road.
func _drive(me: Node, _i: int) -> void:
	_hold(&"ui_up", true)
	var steer := 0.0
	var route: Variant = client.game.routes.get(&"dd_foothills") if client.game != null else null
	if route != null and me is Node3D:
		var truck := me as Node3D
		var pts: PackedVector3Array = route.points
		var best := 0
		var best_d := INF
		for k in pts.size():
			var d := truck.global_position.distance_squared_to(route.to_global(pts[k]))
			if d < best_d:
				best_d = d
				best = k
		var ahead := best
		while ahead < pts.size() - 1 and truck.global_position.distance_to(route.to_global(pts[ahead])) < 14.0:
			ahead += 1
		steer = truck.to_local(route.to_global(pts[ahead])).x
	_hold(&"ui_right", steer > 1.0)
	_hold(&"ui_left", steer < -1.0)


## Trucks and planes are bigger than a person: the cameras stand further out.
func _body_scale() -> float:
	return 4.0


func _release_inputs() -> void:
	for a: StringName in [&"ui_up", &"ui_left", &"ui_right"]:
		Input.action_release(a)


func _armed(me: Node, _clip: String) -> bool:
	return me != null and is_instance_valid(me) and _is_live()
