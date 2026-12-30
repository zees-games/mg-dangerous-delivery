extends GSNetBehaviour

const DdMirror := preload("dd_mirror.gd")

## A replicated rigid body: a boulder, and the base of a truck's.
## Server-authoritative and never predicted (gs-vehicle's and gs-props' decision): the server pulls the pose, a client draws it
## interpolated on a frozen body so its own physics never fights the packets.

var body: Node3D = null

var net_position: Vector3 = Vector3.ZERO
var net_rotation: Quaternion = Quaternion.IDENTITY


func _register_net_vars() -> void:
	DdMirror.bind(self, "dd_body_net.gd", "body")
	replicate(&"net_position", GSNetVar.Type.VECTOR3_POSITION).interpolated().server_driven()
	replicate(&"net_rotation", GSNetVar.Type.QUATERNION).bits(10).interpolated().server_driven()


func pull() -> void:
	DdMirror.pull(self)


func _draw() -> void:
	DdMirror.draw(self)
