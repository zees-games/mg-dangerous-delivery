extends "dd_net_bridge_who.gd"

## The Semi's trailer on the wire: what a joiner is told about it, and the mirror built from that.


## A wire [x, y, z] as a Vector3, or [param fallback] when it is not three numbers.
func _vec3(v: Variant, fallback: Vector3) -> Vector3:
	if v is Array and (v as Array).size() == 3:
		return Vector3(float(v[0]), float(v[1]), float(v[2]))

	return fallback


## A wire {piece: [x, y, z]} as {piece: Vector3}, dropping malformed entries.
func _vec3_map(sent: Variant) -> Dictionary:
	var out := {}

	if sent is Dictionary:
		for k: Variant in sent:
			if (sent[k] is Array) and (sent[k] as Array).size() == 3:
				out[str(k)] = _vec3(sent[k], Vector3.ZERO)

	return out
