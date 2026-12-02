extends VehicleBody3D

## One truck: a VehicleBody3D built in code from a catalogue entry and a Kenney model, driven by
## gs-vehicle's wheeled chassis bound without the spawner (a player is their truck from lot to
## depot). The box and wheels are measured off the model's named nodes.

const DdPaths := preload("dd_paths.gd")
const DdTrucks := preload("dd_trucks.gd")
const DdDrivetrain := preload("dd_drivetrain.gd")

const CHANNEL := "delivery.truck"

## The model's own forward is +Z and the family's is -Z, so it is turned round once, here.
const MODEL_TURN := PI

## The slate texel of the windshield pane (the colormap's second glass tint); in the cab view it was an opaque triangle over the road.
const WINDSHIELD_TINT := Color(0.482, 0.494, 0.58)

var truck_id: StringName = &""
var def: Dictionary = {}

## The player driving it, by id.
var owner_key: StringName = &""

var instance: GSVehicleInstance = null
var chassis: GSVehicleWheeled = null

## The tunables as bought, before weather. Weather scales a copy's grip from these.
var base_friction: float = 3.0

## What the road under it lets it hold, 1 for dry. Set by the game from the weather.
var grip: float = 1.0

## How much more the wind moves it than the standard truck: a flatbed's load is a sail.
var wind_scale: float = 1.0

## Half the truck's length, for where the camera and the boulder checks look.
var half_length: float = 2.8

## What it carries ([DdCargo]'s definition) and the liquid part of it, which moves on its own.
var cargo_def: Dictionary = {}
var slosh_mass: float = 0.0

## The liquid's offset from where it rests in the tank, in the truck's own horizontal plane
## (x right, y forward, metres), and its speed.
var _slosh := Vector2.ZERO
var _slosh_v := Vector2.ZERO
var _last_v := Vector3.ZERO

## How a tank of liquid swings: its natural frequency (Hz), its damping (baffled tanks are lightly
## damped), and how far it can go before it hits the tank's end.
const SLOSH_HZ := 0.55
const SLOSH_DAMPING := 0.14
const SLOSH_REACH := 0.9

var _model: Node3D = null
var _wheels: Array[VehicleWheel3D] = []

## What comes off it and what it has lost (gs-vehicle's), and the node that makes it physical.
## Built in [method configure] from [constant DdTrucks.PARTS] (or the truck's own `parts`) on
## every machine, so a part's id means the same piece on the server and on every client.
var damage: GSVehicleDamage = null
var breakage: GSVehicleBreakage = null
var wreck: GSVehicleWreck = null

var _mask_before: int = 1

## The body's box in its own frame (x right, y up, z back): what part regions are fractions of.
var body_box: AABB = AABB()

## A part came off, a tyre burst, a wheel went, or it was all put right ([param event] empty).
signal damaged(event: Dictionary)


## Builds it from [param p_def] with [param tunables] (from [method DdTrucks.tunables_for]).
## Returns the body, ready to add to the tree; [method bind_chassis] once it is in. [param
## p_cargo] is the load ([DdCargo]); its mass is already in [param tunables].
func configure(p_id: StringName, p_def: Dictionary, tunables: GSVehicleTunables, draws: bool = true, p_cargo: Dictionary = {}) -> GSResult:
	truck_id = p_id
	def = p_def
	cargo_def = p_cargo
	name = "Truck_%s" % String(p_id)
	wind_scale = float(def.get("wind_scale", 1.0)) + float(cargo_def.get("wind", 0.0))
	continuous_cd = true
	can_sleep = false
	# No damping proportional to speed: the project's default (0.1 a second) was a drag of
	# 8.5 kN at 19 m/s on the Box Truck, more than the air. [DdDrivetrain] pushes back with the
	# air and the tyres instead, which is what lets a truck have a top speed of its own.
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0

	var scale_f := float(def.get("scale", 1.8))
	var model_path := DdTrucks.model_path(str(def.get("model", "truck.glb")))
	var packed: PackedScene = load(model_path) if ResourceLoader.exists(model_path) else null
	var wheel_spots: Array[Vector3] = []
	var bounds := AABB(Vector3(-0.75, 0.0, -1.6), Vector3(1.5, 1.6, 3.2))

	if packed != null:
		_model = packed.instantiate() as Node3D
		_model.name = "Model"
		_model.rotation.y = MODEL_TURN
		_model.scale = Vector3.ONE * scale_f
		bounds = _measure(_model)
		if draws:
			_open_glass(_model)

		for child in _model.get_children():
			if String(child.name).begins_with("wheel"):
				wheel_spots.append((child as Node3D).position)
	else:
		GSLog.warn(CHANNEL, "no model; drawing a box", {"truck": String(p_id), "path": model_path})

	if wheel_spots.size() < 4:
		wheel_spots = [Vector3(0.6, 0.3, 1.0), Vector3(-0.6, 0.3, 1.0), Vector3(0.6, 0.3, -1.0), Vector3(-0.6, 0.3, -1.0)]

	# The box is the body's, in the body's frame: the model's bounds, turned and scaled, with
	# the bottom lifted off the road so the box never drags — the wheels hold it up.
	var size := bounds.size * scale_f
	var centre := bounds.get_center() * scale_f
	centre = Vector3(-centre.x, centre.y, -centre.z)
	var clearance := 0.45 * scale_f * 0.5
	var shape := BoxShape3D.new()
	shape.size = Vector3(size.x, maxf(size.y - clearance, 0.5), size.z)
	var collider := CollisionShape3D.new()
	collider.name = "Hull"
	collider.shape = shape
	collider.position = centre + Vector3(0.0, clearance * 0.5, 0.0)
	add_child(collider)
	half_length = size.z * 0.5
	body_box = AABB(centre - size * 0.5, size)

	if _model != null and draws:
		add_child(_model)

	for spot in wheel_spots:
		_add_wheel(spot, scale_f, tunables)

	if _model != null and not draws:
		_model.free()
		_model = null

	return _bind_chassis(tunables, scale_f, draws)


func _bind_chassis(tunables: GSVehicleTunables, scale_f: float, draws: bool) -> GSResult:
	instance = GSVehicleInstance.new()
	instance.node = self
	instance.alive = true
	instance.health = 100.0
	instance.owner_id = owner_key
	var drivetrain := DdDrivetrain.new()
	drivetrain.configure_from(def, 0.3 * scale_f)
	chassis = drivetrain
	base_friction = tunables.friction_slip

	if not def.has("trailer") and not cargo_def.is_empty():
		slosh_mass = float(def.get("capacity_kg", 3000.0)) * float(cargo_def.get("fill", 0.5)) * float(cargo_def.get("slosh", 0.0))

	var bound := chassis.bind(instance, tunables)

	if bound.ok:
		_build_damage(draws)

	return bound


## The parts, carved off the drawn body where it is drawn, and the breakage that feels the hits.
## A part whose region holds no triangle of this model is still a part (the server draws
## nothing and must agree with every client on what the ids are); it just has nothing to throw.
func _build_damage(draws: bool) -> void:
	damage = GSVehicleDamage.new()
	var tough := float(def.get("toughness", 1.0))
	var list: Variant = def.get("parts", DdTrucks.PARTS)

	for raw: Variant in (list if list is Array else []):
		if not (raw is Dictionary):
			continue

		var p: Dictionary = raw
		var region := part_region(p)
		var id := StringName(str(p.get("id", "")))
		var node_path := NodePath("")

		if draws and _model != null:
			var node := _part_node(p, id, region)
			if node != null:
				node_path = NodePath("Model/%s" % node.name)

		var added := damage.add_part(id, StringName(str(p.get("kind", "panel"))), region.get_center(),
			float(p.get("strength", 6.0)) * tough, float(p.get("reach", 1.2)), float(p.get("mass", 0.0)), node_path)
		GSLog.result(CHANNEL, "a truck part", added)

	if not def.has("trailer") and not cargo_def.is_empty() and float(cargo_def.get("slosh", 0.0)) <= 0.0:
		var units := maxi(int(def.get("cargo_units", DdTrucks.CARGO_UNITS)), 1)
		var each := DdTrucks.load_mass(def, cargo_def) / float(units)
		var strength := float(def.get("cargo_strength", DdTrucks.CARGO_STRENGTH)) * tough / sqrt(maxf(float(cargo_def.get("fragile", 1.0)), 0.25))

		for k in units:
			var along := lerpf(0.55, 0.95, float(k) / float(maxi(units - 1, 1)))
			var at := body_box.position + body_box.size * Vector3(0.5, 0.85, along)
			var crate := _draw_crate(k, units) if draws else null
			var _c := damage.add_part(StringName("cargo_%d" % k), &"cargo", at, strength, 1.4, each,
				NodePath(crate.name) if crate != null else NodePath(""))

	breakage = GSVehicleBreakage.new()
	breakage.name = "Breakage"
	add_child(breakage)
	var made := breakage.setup(self, damage, chassis as GSVehicleWheeled,
		float(def.get("tyre_strength", 10.0)) * tough, float(def.get("hub_strength", 16.0)) * tough)
	GSLog.result(CHANNEL, "the truck's breakage", made)
	breakage.broke.connect(func(e: Dictionary) -> void: damaged.emit(e))

	wreck = GSVehicleWreck.new()
	wreck.name = "Wreck"
	wreck.draws = draws
	add_child(wreck)
	GSLog.result(CHANNEL, "the truck's wreck", wreck.setup(self, breakage))


## Unit [param k] of [param units] of the load, drawn on an open bed (the truck's `bed_floor`, a fraction of
## [member body_box]'s height, is where the bed is; a closed box or a truck without one draws none). Rows across the back
## of the bed, at the part's place along it, so the breakage hides the crate that comes off and throws a copy.
func _draw_crate(k: int, units: int) -> MeshInstance3D:
	if not def.has("bed_floor"):
		return null
	var floor_y := body_box.position.y + body_box.size.y * float(def["bed_floor"])
	var pitch := body_box.size.z * 0.4 / float(maxi(units - 1, 1))
	var size := Vector3(body_box.size.x * 0.62, minf(body_box.size.y * 0.28, 0.9), minf(pitch * 0.92, 1.2))
	var along := lerpf(0.55, 0.95, float(k) / float(maxi(units - 1, 1)))
	var crate := MeshInstance3D.new()
	crate.name = "Crate%d" % k
	var box := BoxMesh.new()
	box.size = size
	crate.mesh = box
	crate.material_override = _crate_material()
	crate.position = Vector3(body_box.get_center().x, floor_y + size.y * 0.5, body_box.position.z + body_box.size.z * along)
	add_child(crate)
	return crate


static var _crate_look: StandardMaterial3D = null


## Plain wood, the colour [method DdGameDamage.drop_crate] gives a crate in the road.
static func _crate_material() -> StandardMaterial3D:
	if _crate_look == null:
		_crate_look = StandardMaterial3D.new()
		_crate_look.albedo_color = Color(0.62, 0.45, 0.25)
		_crate_look.roughness = 0.9
	return _crate_look


## A part's region in the body's frame, from its fractions of [member body_box].
func part_region(p: Dictionary) -> AABB:
	var lo := Vector3(_frac(p, "x", 0), _frac(p, "y", 0), _frac(p, "z", 0))
	var hi := Vector3(_frac(p, "x", 1), _frac(p, "y", 1), _frac(p, "z", 1))
	return AABB(body_box.position + body_box.size * lo, body_box.size * (hi - lo))


static func _frac(p: Dictionary, axis: String, end: int) -> float:
	var pair: Variant = p.get(axis, [0.0, 1.0])
	return float((pair as Array)[end]) if pair is Array and (pair as Array).size() == 2 else float(end)


## The drawn node for a part: a named model node, or the body's triangles inside its region.
func _part_node(p: Dictionary, id: StringName, region: AABB) -> Node3D:
	var named := _model.get_node_or_null(NodePath(str(p.get("node", id)))) as Node3D
	if named != null:
		return named

	if p.has("node"):
		return null

	for child in _model.get_children():
		var mesh := child as MeshInstance3D

		if mesh == null or String(child.name).begins_with("wheel") or String(child.name).begins_with("Part_") \
				or String(child.name).begins_with("door_") or String(child.name).begins_with("mirror_") \
				or String(child.name).begins_with("bumper_"):
			continue

		var local := (_model.transform * mesh.transform).affine_inverse() * region
		var cut := GSVehicleDebris.carve(mesh, local)

		if cut != null:
			cut.name = "Part_%s" % id
			_build_glass_split(cut)
			return cut

	return null


## Everything back on (a put-back). The load already lost stays lost in the trip's pay.
func repair() -> void:
	if wreck != null and wreck.is_wrecked():
		wreck.reset()
		collision_mask = _mask_before
		breakage.repair()
		damaged.emit({})
		return

	if breakage != null and (not damage.lost_parts().is_empty() or _any_wheel_down() or damage.distress() > 0.0):
		breakage.repair()
		damaged.emit({})


## Over the edge: a tumble that tears it apart and ends in an explosion. [param ground] is the
## physics layer of the mountain, which this body meets only from now until it is put back.
func begin_crash(ground: int) -> void:
	if wreck == null or wreck.is_wrecked():
		return

	_mask_before = collision_mask
	collision_mask |= ground
	wreck.crash()


## Whether it has exploded (a crash that has run its course).
func has_exploded() -> bool:
	return wreck != null and wreck.phase == GSVehicleWreck.Phase.BURNING


func _any_wheel_down() -> bool:
	if damage == null:
		return false
	for i in damage.wheels.size():
		if damage.wheel_state(i) != GSVehicleDamage.Wheel.INTACT:
			return true
	return false


## The Kenney cabs are solid: their glass is a few triangles whose colormap texel is pale blue, on the same surface as the paint. Those triangles go to a second, see-through surface so the driver can be seen from outside, and the cab behind them is the inside of the shell. Pale blue is [code]b == 255, g - r >= 10, r >= 200[/code]: the lamps (yellow) and the paint do not match it. Done at load rather than baked into the .glb, so the CC0 files stay as Kenney shipped them.
static var _glass_material: StandardMaterial3D = null


## Drops the shared glass material so a process can exit without leaking it.
static func clear_cache() -> void:
	_glass_material = null
	_clear = null

static func _is_glass(c: Color) -> bool:
	return (c.b >= 0.98 and c.g - c.r >= 0.04 and c.r >= 0.78) or absf(c.r - WINDSHIELD_TINT.r) + absf(c.g - WINDSHIELD_TINT.g) + absf(c.b - WINDSHIELD_TINT.b) < 0.02


func _open_glass(model: Node3D) -> void:
	if _glass_material == null:
		_glass_material = StandardMaterial3D.new()
		_glass_material.albedo_color = Color(0.55, 0.72, 0.85, 0.28)
		_glass_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glass_material.roughness = 0.1
		_glass_material.cull_mode = BaseMaterial3D.CULL_DISABLED

	for child in model.get_children():
		_build_glass_split(child as MeshInstance3D)


## Moves one mesh's glass triangles to the see-through surface (see [method _open_glass]); a mesh already split, or with none, is left alone.
func _build_glass_split(inst: MeshInstance3D) -> void:
	if inst == null or inst.mesh == null or String(inst.name).begins_with("wheel") or inst.mesh.get_surface_count() != 1:
		return

	var paint := inst.mesh.surface_get_material(0) as BaseMaterial3D
	var tex := paint.albedo_texture if paint != null else null
	var img: Image = tex.get_image() if tex != null else null

	if img == null:
		return

	if img.is_compressed():
		img.decompress()

	var arrays := inst.mesh.surface_get_arrays(0)
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var keep := PackedInt32Array()
	var glass := PackedInt32Array()
	var w := img.get_width() - 1
	var h := img.get_height() - 1

	for k in range(0, idx.size(), 3):
		var uv := (uvs[idx[k]] + uvs[idx[k + 1]] + uvs[idx[k + 2]]) / 3.0
		var c := img.get_pixel(clampi(int(uv.x * w), 0, w), clampi(int(uv.y * h), 0, h))
		var dest := glass if _is_glass(c) else keep
		dest.append(idx[k]); dest.append(idx[k + 1]); dest.append(idx[k + 2])

	if glass.is_empty():
		return

	var out := ArrayMesh.new()
	arrays[Mesh.ARRAY_INDEX] = keep
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	out.surface_set_material(0, paint)
	arrays[Mesh.ARRAY_INDEX] = glass
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	out.surface_set_material(1, _glass_material)
	inst.mesh = out
	# The hull's far side is drawn from inside the cab, a pale sheet across the view: the cab view draws the paint without its back faces.
	var inside := paint.duplicate() as BaseMaterial3D
	inside.cull_mode = BaseMaterial3D.CULL_BACK
	inst.set_meta(&"cab_paint", inside)


## From the cab view the driver looks out through the glass triangles from inside; drawn, they are a pale-blue sheet across the corner of the view. Hidden there, shown again from outside.
func set_glass_hidden(hidden: bool) -> void:
	if _model == null:
		return

	for child in _model.get_children():
		var inst := child as MeshInstance3D

		if inst != null and inst.mesh != null and inst.mesh.get_surface_count() == 2 and inst.mesh.surface_get_material(1) == _glass_material:
			inst.set_surface_override_material(1, _clear_material() if hidden else null)
			inst.set_surface_override_material(0, inst.get_meta(&"cab_paint", null) if hidden else null)


static var _clear: StandardMaterial3D = null


static func _clear_material() -> StandardMaterial3D:
	if _clear == null:
		_clear = StandardMaterial3D.new()
		_clear.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_clear.albedo_color = Color(1, 1, 1, 0)
		_clear.cull_mode = BaseMaterial3D.CULL_DISABLED

	return _clear


## The model's bounds in its own frame (before the turn and the scale).
static func _measure(model: Node3D) -> AABB:
	var out := AABB()
	var first := true

	for child in model.get_children():
		var mesh := child as MeshInstance3D

		if mesh == null or mesh.mesh == null or String(child.name).begins_with("wheel"):
			continue

		var box := mesh.transform * mesh.mesh.get_aabb()
		out = box if first else out.merge(box)
		first = false

	return out if not first else AABB(Vector3(-0.75, 0.0, -1.6), Vector3(1.5, 1.6, 3.2))


func _add_wheel(spot: Vector3, scale_f: float, tunables: GSVehicleTunables) -> void:
	var wheel := VehicleWheel3D.new()
	var radius := 0.3 * scale_f
	# Turned like the model: +Z in the model is -Z here, and its left is our right.
	var at := Vector3(-spot.x, spot.y, -spot.z) * scale_f
	var front := at.z < 0.0
	wheel.name = "Wheel_%s_%s" % ["F" if front else "R", "L" if at.x < 0.0 else "R"]
	wheel.wheel_radius = radius
	wheel.wheel_rest_length = tunables.suspension_travel
	wheel.suspension_travel = tunables.suspension_travel
	wheel.suspension_max_force = tunables.mass * 9.8 * 2.0
	# The hardpoint sits the rest length above where the wheel's centre is drawn, so at rest
	# the wheel is where the model put it.
	wheel.position = at + Vector3(0.0, tunables.suspension_travel, 0.0)
	wheel.use_as_steering = front
	wheel.use_as_traction = not front
	add_child(wheel)
	_wheels.append(wheel)

	# The model's own wheel goes under the VehicleWheel3D, which spins and steers it.
	if _model != null:
		for child in _model.get_children():
			if String(child.name).begins_with("wheel") and (child as Node3D).position.is_equal_approx(spot):
				var drawn := child as Node3D
				_model.remove_child(drawn)
				drawn.owner = null
				drawn.position = Vector3.ZERO
				drawn.rotation = Vector3(0.0, MODEL_TURN, 0.0)
				drawn.scale = Vector3.ONE * scale_f
				wheel.add_child(drawn)
				break


## Sets the grip the road gives, 1 for dry; re-applied onto the wheels only when it changes.
func set_grip(value: float) -> void:
	if is_equal_approx(value, grip) or chassis == null:
		return

	grip = value
	chassis.tunables.friction_slip = base_friction * grip
	chassis._apply_wheel_tunables()


func drive(command: GSVehicleCommand, delta: float) -> void:
	if chassis != null:
		chassis.drive(command, delta)

	_slosh_step(delta)


## The liquid in a tank, as a mass on a spring in the truck's horizontal plane: it pushes back a
## beat late and above the axles, so it rolls the truck as well as shoving it. Its mass is part
## of the body's, so only the difference from moving rigidly with the truck is applied.
func _slosh_step(delta: float) -> void:
	if slosh_mass <= 0.0 or delta <= 0.0:
		return

	var v := linear_velocity
	var accel := (v - _last_v) / delta
	_last_v = v
	var right := global_basis.x
	var forward := -global_basis.z
	var a := Vector2(accel.dot(right), accel.dot(forward))
	var w := TAU * SLOSH_HZ
	# The liquid's acceleration relative to the tank: left behind by the truck's own, pulled back
	# by the spring, slowed by the baffles.
	var rel := -a - _slosh * w * w - _slosh_v * 2.0 * SLOSH_DAMPING * w
	_slosh_v += rel * delta
	_slosh += _slosh_v * delta

	if _slosh.length() > SLOSH_REACH:
		_slosh = _slosh.limit_length(SLOSH_REACH)
		_slosh_v *= 0.5

	# On the truck: the tank's push on the liquid, reversed (the liquid pulls the truck toward
	# where it has gone), plus the m·a the rigid body already spent moving that mass with the
	# truck. Steady in a bend the two cancel; only the lag is left.
	var reaction := (_slosh * w * w + _slosh_v * 2.0 * SLOSH_DAMPING * w) * slosh_mass
	var extra := reaction + a * slosh_mass
	var force := right * extra.x + forward * extra.y
	apply_force(force, Vector3.UP * 1.2)


## The liquid's offset in the tank, metres (x right, y forward): for a check and the describe.
func slosh_offset() -> Vector2:
	return _slosh


## Pushes the truck sideways at [param accel] m/s² (signed: + is the road's right).
func push(direction: Vector3, accel: float) -> void:
	apply_central_force(direction * accel * mass * wind_scale)


func forward_speed() -> float:
	return -global_basis.z.dot(linear_velocity)


## Whether it is on its side or its back: the body's up more than 70 degrees off the world's.
func is_flipped() -> bool:
	return global_basis.y.dot(Vector3.UP) < 0.34


## Put down at [param where], stopped.
func place(where: Transform3D) -> void:
	global_transform = where
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, where)
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
	_slosh = Vector2.ZERO
	_slosh_v = Vector2.ZERO
	_last_v = Vector3.ZERO

	if chassis is DdDrivetrain:
		(chassis as DdDrivetrain).reset()

	repair()


## How far above the road this truck's origin is when it stands on its wheels at rest: the
## lowest wheel's tyre bottom, measured from the origin. Placing a truck at this height puts it
## down on the road instead of dropping it.
func ride_height() -> float:
	var lowest := 0.0

	for wheel in _wheels:
		var bottom := wheel.position.y - wheel.wheel_rest_length - wheel.wheel_radius
		lowest = minf(lowest, bottom)

	return -lowest


## Where the rear axle is, in the truck's own frame (+Z back): where a trailer's hitch goes.
func rear_axle_z() -> float:
	var z := 0.0
	for wheel in _wheels:
		z = maxf(z, wheel.position.z)
	return z


func wheel_count() -> int:
	return _wheels.size()


func wheels_on_ground() -> int:
	var n := 0

	for wheel in _wheels:
		if wheel.is_in_contact():
			n += 1

	return n


func describe() -> Dictionary:
	return {
		"truck": String(truck_id), "speed": "%.1f m/s" % linear_velocity.length(),
		"grip": "%.2f" % grip, "mass": "%.0f kg" % mass, "wheels": "%d/%d" % [wheels_on_ground(), _wheels.size()],
		"cargo": str(cargo_def.get("id", "none")), "gear": gauge().get("gear", 0),
		"damage": damage.describe() if damage != null else {},
	}


## The gearbox and the engine: {gear, rpm, redline, shifting}.
func gauge() -> Dictionary:
	return (chassis as DdDrivetrain).gauge() if chassis is DdDrivetrain else {}
