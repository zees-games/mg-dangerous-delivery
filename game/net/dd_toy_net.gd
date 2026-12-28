extends GSNetBehaviour

const DdMirror := preload("dd_mirror.gd")

## One of the map's toys on the wire (gs-props' [GSPropBody]): where its moving part is, how it is turned, whether it is on, and how often it was used.
## The server's physics, never predicted; the client's toy is frozen and posed from these. Paired by index: both ends build the same toys in the same order.
## A use count, not an event: a client plays the sound when [member net_count] (eight bits, wraps) moves, so a lost packet costs only a late sound.

var toy: GSPropBody = null

var net_position: Vector3 = Vector3.ZERO
var net_rotation: Quaternion = Quaternion.IDENTITY
var net_on: bool = false
var net_count: int = 0


func _register_net_vars() -> void:
	DdMirror.bind(self, "dd_toy_net.gd", "toy")
	replicate(&"net_position", GSNetVar.Type.VECTOR3_POSITION).interpolated().server_driven()
	# Nine bits an element, under a degree: nobody lines a ball up to a degree.
	replicate(&"net_rotation", GSNetVar.Type.QUATERNION).bits(9).interpolated().server_driven()
	replicate(&"net_on", GSNetVar.Type.BOOL).server_driven()
	replicate(&"net_count", GSNetVar.Type.UINT).bits(8).server_driven()


## Whether a state has arrived: before one the fields are zero, and a toy posed from them would
## jump to the world's origin.
var _seen: bool = false


func pull() -> void:
	DdMirror.pull(self)


func _draw() -> void:
	DdMirror.draw(self)
