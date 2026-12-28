extends GSNetBehaviour

const DdMirror := preload("dd_mirror.gd")

## A person on foot: where they stand and which way they face, for everybody else to draw.
## The owner walks on their own machine and says where they got to; the server checks the step and place (`DdGame.walk`) and this carries the accepted pose, interpolated (see docs/netcode.md).
## A plain node, not a body: the figure animates from how far the node moved, so no gait is sent.

var body: Node3D = null

var net_position: Vector3 = Vector3.ZERO
var net_yaw: float = 0.0


func _register_net_vars() -> void:
	DdMirror.bind(self, "dd_walker_net.gd", "walker")
	replicate(&"net_position", GSNetVar.Type.VECTOR3_POSITION).interpolated().server_driven()
	replicate(&"net_yaw", GSNetVar.Type.ANGLE).bits(10).interpolated().server_driven()


func pull() -> void:
	DdMirror.pull(self)


func _draw() -> void:
	DdMirror.draw(self)
