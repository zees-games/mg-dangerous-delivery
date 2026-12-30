extends RefCounted

## The one `GSSimBodyMirror` of this process: it reads the bodies of a server into their net behaviours, a whole table
## a call, and poses a client's bodies from what arrived. A script that extends one of the behaviours here and has a
## `pull`, `_draw`, `_net_state_applied` or `_net_interpolated` of its own keeps it.

static var _native: RefCounted = GSNativeHooks.make(&"GSSimBodyMirror", "trucks, walkers and toys do not reach the wire")


static func bind(behaviour: GSNetBehaviour, stock: String, shape: String) -> void:
	if _native != null:
		_native.bind(behaviour, stock, shape)


## Reads one body now, for its spawn; the bridge reads all of them once a tick.
# native-twin: GSSimBodyMirror.pull
static func pull(behaviour: GSNetBehaviour) -> void:
	if _native != null:
		_native.pull(behaviour)


## What an override's `super._draw()` gets.
# native-twin: GSSimBodyMirror.draw
static func draw(behaviour: GSNetBehaviour) -> void:
	if _native != null:
		_native.draw(behaviour)


## Every body of a server, after the game has stepped and before the snapshot is written.
# native-twin: GSSimBodyMirror.pull_all
static func pull_all(bodies: Dictionary[Variant, Variant], toys: Array[Variant]) -> void:
	if _native != null:
		_native.pull_all(bodies)
		_native.pull_list(toys)
