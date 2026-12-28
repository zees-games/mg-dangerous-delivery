extends "res://addons/gs_vehicle/runtime/gs_vehicle_wheeled.gd"

## A truck's engine, gearbox and the air and road it pushes against: what decides how fast a
## truck goes, instead of a ceiling. Torque through the gear, capped by power, against rolling resistance, drag and slope.
## Extends the wheeled chassis by path (the extension point gs-vehicle names); a delivered pack cannot resolve its own `class_name`.

## The engine and the box: gs-sim's `GSSimDeliveryDrive`, which also holds their numbers. Null without gs-sim, and then
## the truck does not pull.
var line: RefCounted = GSNativeHooks.make(&"GSSimDeliveryDrive", "delivery trucks do not drive")

## The share of a trailer's mass that bears down on the drive axle through the hitch, kg: more
## weight on the driven wheels is more they can pull. Set by whoever hitches a trailer.
var hitch_mass: float = 0.0:
	set(value):
		hitch_mass = value
		if line != null:
			line.set(&"hitch_mass", value)

## This tick's drive force, already worked out when the chassis asks for it; INF outside a tick.
var _force: float = INF

## The drivetrain keys of a truck definition that are the engine's own fields, name for name.
const FIELDS: PackedStringArray = ["reverse_ratio", "final_drive", "redline_rpm", "drag_area", "rolling", "traction_g", "efficiency"]


## Takes the drivetrain fields out of a truck definition; missing ones keep the defaults.
func configure_from(def: Dictionary, radius: float, upgrade_engine: float = 1.0) -> void:
	if line == null:
		return

	line.set(&"power_w", float(def.get("power_kw", float(line.get(&"power_w")) / 1000.0)) * 1000.0 * upgrade_engine)
	line.set(&"peak_torque", float(def.get("torque_nm", line.get(&"peak_torque"))) * upgrade_engine)
	var raw: Variant = def.get("gears", null)

	if raw is Array and not (raw as Array).is_empty():
		line.set(&"gears", PackedFloat32Array(raw))

	for field in FIELDS:
		if def.has(field):
			line.set(field, float(def[field]))

	if def.has("governor_kmh"):
		line.set(&"governor", float(def["governor_kmh"]) / 3.6)

	line.set(&"wheel_radius", maxf(radius, 0.1))


## Back in first, the engine at idle: a truck put down somewhere is a truck standing still, and
## the gear it was in at 40 km/h before a respawn would have had it start a climb in fourth.
func reset() -> void:
	if line != null:
		line.call(&"reset")


## The force a throttle of [param throttle] is worth, for the chassis to share out over the driven wheels.
func engine_force_for(throttle: float) -> float:
	if is_finite(_force) or line == null:
		return _force if is_finite(_force) else 0.0

	var body := vehicle.node as RigidBody3D
	return float(line.call(&"force", throttle, vehicle.forward_speed(), body.mass if body != null else 10000.0))


func _drive(command: GSVehicleCommand, delta: float) -> void:
	var body := vehicle.node as VehicleBody3D

	if body == null or line == null:
		return

	# The box, what the tyres and the air push back, and the pull. The brakes are gs-vehicle's (super).
	_force = float(line.call(&"step", body, vehicle.forward_speed(), command.throttle, delta))
	super._drive(command, delta)
	_force = INF


## What the HUD and the engine's sound read.
func gauge() -> Dictionary:
	if line == null:
		return {"gear": 0, "rpm": 0.0, "redline": 1.0, "idle": 0.0, "shifting": false}

	return {"gear": line.get(&"gear"), "rpm": line.get(&"rpm"), "redline": line.get(&"redline_rpm"),
		"idle": line.get(&"idle_rpm"), "shifting": float(line.get(&"shifting")) > 0.0}



func describe() -> Dictionary:
	var out := super.describe()
	if line != null:
		out["gear"] = line.get(&"gear")
		out["rpm"] = "%.0f" % float(line.get(&"rpm"))
		out["power"] = "%.0f kW" % (float(line.get(&"power_w")) / 1000.0)

	return out
