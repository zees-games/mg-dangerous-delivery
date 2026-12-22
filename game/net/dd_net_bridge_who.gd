extends "dd_net_bridge_base.gd"

## Who a driver is on the wire after they are seated: the name and the look, which the site
## sends later than the join.

## `func(session_id) -> Dictionary`: the person their site avatar draws, empty for the key's roll.
var look_fn: Callable = Callable()


## The DRIVER to everybody; the bridge itself sends it.
func _broadcast_driver(_key: StringName) -> void:
	pass


## A name that arrived after the driver was seated (gs-platform admits AFTER the seat) or an
## operator's rename. The driver takes it and everybody is sent the DRIVER again, which a client
## already applies to a driver it knows.
func rename(session_id: int, display_name: String) -> bool:
	var key: StringName = _key_of_session.get(session_id, &"")
	var driver: DdGame.Driver = game.drivers.get(key, null) if game != null else null

	if driver == null or display_name == "" or driver.name == display_name:
		return false

	driver.name = display_name
	_broadcast_driver(key)
	return true


## [param session_id]'s driver takes the person [member look_fn] gives for them; everybody is
## sent the DRIVER again when it changed.
func dress(session_id: int) -> bool:
	var key: StringName = _key_of_session.get(session_id, &"")
	var driver: DdGame.Driver = game.drivers.get(key, null) if game != null else null

	if driver == null or not look_fn.is_valid():
		return false

	var look: Variant = look_fn.call(session_id)  # perf-lint: allow dynamic_call once per seat or profile

	if (look as Dictionary).is_empty() or driver.site_look == look:
		return false

	driver.site_look = look
	_broadcast_driver(key)
	return true


## The session driving as [param key], 0 for a stand-in or somebody gone.
func session_of_key(key: StringName) -> int:
	for session_id: int in _key_of_session:
		if _key_of_session[session_id] == key:
			return session_id
	return 0
