extends "dd_client_state.gd"

## The flashlight's presentation, split out of `dd_client.gd`: the light on the eye and the others' beams (gs-flashlight); the server owns on/off. No `class_name`; the client extends this.

## The flashlight on the eye (first person on foot, or the cab view) and everybody else's beam.
var flash: GSFlashlight = null
var flash_crowd: GSFlashlightCrowd = null
## gs-sim's `GSSimDeliveryView`: the per-driver pass of a frame (who is drawn, seats, walkers, engines, footsteps, beams). Null without gs-sim.
var _view: RefCounted = GSNativeHooks.make(&"GSSimDeliveryView", "other drivers are not drawn or heard")
## The game's own rule a frame would ask if a script overrides it.
const SIGHT_HOOKS: PackedStringArray = ["sees"]
var _flash_msec := -100000
## gs-sim's `GSSimEyeLight`: our own light follows the server, and players who left lose theirs.
var _eye_light: RefCounted = GSNativeHooks.make(&"GSSimEyeLight", "the flashlight does not follow the server")


## Whether the camera is this player's own eye (first person on foot, or the cab view); the client says.
func _flash_own_eye() -> bool:
	return false


## Whether the game's script has its own `sees`, which [member _view] then asks.
var _sees_scripted: bool = false


## An action asked of the world (the client's own, `dd_client.gd`).
func _act(_action: String, _args: Dictionary = {}) -> void:
	pass


## The key: through the light when the camera is the eye (its click and its optimistic state), else straight to the server.
func _flash_pressed() -> void:
	if _flash_own_eye() and flash != null:
		var _asked := flash.toggle()
	else:
		_on_flash_switch(true)


## The sound manager the flashlight clicks play through, or null before audio is up.
func _flash_audio_ref() -> GSNodeRef:
	if audio == null or audio.manager == null or not audio.manager.is_inside_tree():
		return null
	return GSNodeRef.of_path(audio.manager.get_path())


## The light on the eye follows the server's state (but not for 0.4 s after our own switch, which is shown at once); everybody else's beam, and ours when the camera is not our eye, comes from the crowd.
func _present_flashlights(me: DdGame.Driver) -> void:
	if camera == null or me == null:
		return
	if flash == null or not is_instance_valid(flash) or flash_crowd == null:
		_make_flashlights()

	var own_eye := _flash_own_eye()
	var allowed: bool = _eye_light != null and _eye_light.step(flash, flash_crowd, me, game.drivers, camera, own_eye, String(game.mountain_id), _flash_msec)
	if _view != null:
		_view.lights(game, me, walker, own_eye, allowed, _sees_scripted, flash_crowd)


## The light on the eye and the crowd that draws everybody else's, whichever is missing.
func _make_flashlights() -> void:
	if flash == null or not is_instance_valid(flash):
		flash = GSFlashlight.new()
		flash.name = "Flashlight"
		flash.config = game.flashlight_conf()
		flash.handle_input = false
		flash.authoritative = false
		flash.audio = _flash_audio_ref()
		flash.switch_requested.connect(_on_flash_switch)
		camera.add_child(flash)
	if flash_crowd == null:
		flash_crowd = GSFlashlightCrowd.new()
		flash_crowd.name = "Flashlights"
		flash_crowd.config = game.flashlight_conf()
		flash_crowd.audio = _flash_audio_ref()
		add_child(flash_crowd)


## Our own switch: shown at once, asked of the server (or done here, offline).
func _on_flash_switch(_want: bool) -> void:
	_flash_msec = Time.get_ticks_msec()
	_act("flashlight")
