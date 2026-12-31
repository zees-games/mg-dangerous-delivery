extends "dd_body_net.gd"

## A truck: its pose, plus the steering and speed nothing else replicated can give a watcher.
## The steering makes a mirrored truck look driven (else every front wheel points straight round a hairpin); the speed is for the client's HUD.

var net_steering: int = 0
var net_speed: int = 0

func speed_ms() -> float:
	return float(net_speed) / 3.6
