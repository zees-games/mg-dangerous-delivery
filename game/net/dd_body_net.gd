extends GSNetBehaviour

const DdMirror := preload("dd_mirror.gd")

## A replicated rigid body: a boulder, and the base of a truck's.
## Server-authoritative and never predicted (gs-vehicle's and gs-props' decision): the server pulls the pose, a client draws it
## interpolated on a frozen body so its own physics never fights the packets.

var body: Node3D = null

var net_position: Vector3 = Vector3.ZERO
var net_rotation: Quaternion = Quaternion.IDENTITY
