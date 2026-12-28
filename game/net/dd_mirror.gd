extends RefCounted

## The one `GSSimBodyMirror` of this process: it reads the bodies of a server into their net behaviours, a whole table
## a call, and poses a client's bodies from what arrived. A script that extends one of the behaviours here and has a
## `pull`, `_draw`, `_net_state_applied` or `_net_interpolated` of its own keeps it.

static var _native: RefCounted = null


static func native() -> RefCounted:
	if _native == null:
		_native = GSNativeHooks.make(&"GSSimBodyMirror", "trucks, walkers and toys do not reach the wire")

	return _native


static func bind(behaviour: GSNetBehaviour, stock: String, shape: String) -> void:
	var mirror := native()

	if mirror != null:
		mirror.bind(behaviour, stock, shape)


## Reads one body now, for its spawn; the bridge reads all of them once a tick.
static func pull(behaviour: GSNetBehaviour) -> void:
	var mirror := native()

	if mirror != null:
		mirror.pull(behaviour)


## What an override's `super._draw()` gets.
static func draw(behaviour: GSNetBehaviour) -> void:
	var mirror := native()

	if mirror != null:
		mirror.draw(behaviour)


## Every body of a server, after the game has stepped and before the snapshot is written.
static func pull_all(bodies: Dictionary, toys: Array) -> void:
	var mirror := native()

	if mirror != null:
		mirror.pull_all(bodies)
		mirror.pull_list(toys)
