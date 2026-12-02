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
	return _driver().truck as Node


## The truck takes the arrow actions (the client reads them next to its own bindings): throttle held, single-frame steering taps (a held sweep ran the truck into the rail).
func _drive(_me: Node, i: int) -> void:
	_hold(&"ui_up", true)
	_hold(&"ui_left", i % 12 == 5)
	_hold(&"ui_right", i % 12 == 11)


func _release_inputs() -> void:
	for a: StringName in [&"ui_up", &"ui_left", &"ui_right"]:
		Input.action_release(a)


func _armed(me: Node, _clip: String) -> bool:
	return me != null and is_instance_valid(me) and _is_live()
