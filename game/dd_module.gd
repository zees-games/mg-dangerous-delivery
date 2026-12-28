extends "dd_module_vote.gd"

## This game, as a module a dedicated server loads, over gs-game: the netcode's numbers, cvars, commands, stand-ins, and where the money is kept.
## No `class_name`: a module delivered inside a gs-cloud pack cannot have one.

const DdSimHost := preload("dd_sim_host.gd")
const DdNetBridge := preload("net/dd_net_bridge.gd")
const DdBank := preload("dd_bank.gd")
const DdCloudBank := preload("dd_cloud_bank.gd")
const DdProgress := preload("dd_progress.gd")
const DdMountains := preload("dd_mountains.gd")
const DdAmbience := preload("dd_ambience.gd")
## The workbench kind of the ambience cvar set (saved to cfg/.../ambience/server.yml).
const AMBIENT_KIND := "ambience"

## Seconds between checks of how many stand-ins there should be.
const ROSTER_INTERVAL := 2.0

## A SQL driver for the bank (gs-moderation's shape), set by a host before the module loads.
## Null keeps the money in [member bank_file]. Static for mg-deathrun's reason: gs-server
## constructs the module from a path, so there is no instance to set a field on first.
static var bank_driver: Object = null

## Where the money is kept without a database.
static var bank_file: String = "user://delivery_accounts.json"

## Drivers' numbers and achievements, or null when the server keeps none.
var progress: DdProgress = null

## Accounts on the GameSpice site, or null before the first signed-in driver's was read.
var cloud_bank: DdCloudBank = null

## `dd_bots`, the old count, kept only as an alias that sets `bot_quota`. See [method _game_load].
var _bots: GSConVar = null
## How many stand-ins, from how many people: gs-server's one rule for every game.
var _quota: GSBotQuota = null
var _bot_keys: Array[StringName] = []
var _since_roster := 0.0


func _module_name() -> String:
	return "delivery"


func _game_service() -> StringName:
	return DdGame.SERVICE


func _game_missing_hint() -> String:
	return "load scenes/dd_server.tscn as the game scene: it builds the world this module drives"


func _net_config() -> GSNetConfig:
	var config := GSNetConfig.new()
	config.tick_rate = (game as DdGame).tick_rate
	config.snapshot_rate = DdGame.NET_SNAPSHOT_RATE
	config.world_extent = DdGame.NET_WORLD_EXTENT
	# Nothing is predicted: a truck is a rigid body (gs-vehicle's decision).
	config.enable_prediction = false
	config.enable_lag_compensation = false
	config.max_entities_per_snapshot = 0
	return config


func _make_bridge() -> Node:
	var bridge_node := DdNetBridge.new()
	# Money is kept under the account, so it survives a reconnect; a guest's account is their
	# device. The session would be a fresh wallet every time somebody pressed reconnect.
	bridge_node.key_fn = func(_peer_id: int, session_id: int) -> StringName:
		var session := server.session_by_userid(session_id) if server != null else null
		var uid := session.uid() if session != null else ""
		var key := StringName("uid:%s" % uid) if uid != "" else &""

		if key != &"" and progress != null:
			progress.note_session(key, session)
		return key
	bridge_node.look_fn = _site_look
	# One account, one driver: the newest connection wins and the older is told why it was
	# dropped (docs/design.md, "One account, one connection"). Deferred, because the bridge
	# says so from inside the roster seating the newcomer, and a kick re-enters that roster.
	bridge_node.superseded.connect(func(peer_id: int, _key: StringName) -> void:
		_drop_superseded.call_deferred(peer_id))
	return bridge_node


func _drop_superseded(peer_id: int) -> void:
	var session := server.session_of(peer_id) if server != null else null

	if session != null and session.is_active():
		var _kicked := server.kick(session, DdNetBridge.SUPERSEDED_REASON)


func _make_services() -> Node:
	return DdServices.new()


## Profiles, names and avatars: gs-platform's identity with its built-in site avatar schema ([method _site_look] draws it).
## What it gives is the site's name over the session's, and admission; authentication is the host's.
func _make_identity() -> Node:
	return GSPlatformIdentity.new()


## The Tab board's columns, from the bank, which only the server has: money, deliveries and
## the truck. Keyed the way the bridge keys a driver (see [method _make_bridge]).
func _game_board_fields(session: Object) -> Dictionary:
	var world := game as DdGame
	var uid := str(session.call("uid")) if session != null and session.has_method("uid") else ""
	if world == null or uid == "":
		return {}
	var key := StringName("uid:%s" % uid)
	if not world.drivers.has(key):
		return {}
	var acct := world.bank.account(key)
	var truck := world.trucks.get_truck(StringName(str(acct.get("truck", ""))))
	return {
		"money": int(acct.get("money", 0)), "deliveries": int(acct.get("deliveries", 0)),
		"truck": str(truck.get("name", acct.get("truck", ""))),
	}


## GameSpice Game's cloud saves: each signed-in driver's account, beside this server's own store.
func _cloud_save_slot() -> String:
	return "account"


func _cloud_save_loaded(session: GSClientSession, payload: Dictionary) -> void:  # perf-lint: allow untyped_array a decoded JSON object is untyped
	var world := game as DdGame
	if world == null:
		return
	if cloud_bank == null:
		cloud_bank = DdCloudBank.new(world.bank, save_to_cloud)
		roster.unseated.connect(func(gone: GSClientSession) -> void: cloud_bank.left(_account_key(gone), gone))
	cloud_bank.arrived(_account_key(session), session, payload)


func _account_key(session: GSClientSession) -> StringName:
	return StringName("uid:%s" % session.uid())


func _game_load() -> GSResult:
	var world := game as DdGame

	if world == null:
		return GSResult.fail(GSError.CODE_STATE, "The registered game is not a DdGame.")

	world.bank.store = DdBank.SqlStore.new(bank_driver) if bank_driver != null else DdBank.JsonStore.new(bank_file)

	# Routes from the map packs cfg/content.yml names, beside routes/.
	var delivered := 0

	for root in await GSGameContent.map_dirs(server, "routes"):
		delivered += world.load_directory(root)

	if delivered > 0 and not world.take_start_mountain():
		world.build_routes()

	# gs-game's "still loading": a driver behind their cover loses no load and counts no fall
	# (DdGame.harm_gate), resolved to a peer through the bridge.
	world.harm_gate = func(driver_key: StringName) -> bool:
		if bridge == null:
			return true

		var peer := int((bridge as DdNetBridge).peer_of(driver_key))
		return peer <= 0 or can_peer_be_harmed(peer)

	_bind_commands(world)

	# Stand-ins: gs-server's GSBotQuota, defaulting to the config's `bots` in fill mode.
	_quota = GSBotQuota.install(self, world.config.bots)

	# gs-bot's `bot_difficulty` and bundled `bot_*` settings; a road reads `bot_aggression` and `bot_reaction` ([method DdGame.tune_stand_in]).
	var _bot_cvars := GSBotSettings.of(game).bind_cvars(add_cvar, GSConVar.FLAG_NOTIFY, add_command)

	_bind_view_cvars(world)

	_bind_tunables(world)

	# mp_solidplayers, REPLICATED: a client follows it with the block rules.
	var _bodies := world.body_rules.bind_cvars(
		add_cvar, GSConVar.FLAG_ARCHIVE | GSConVar.FLAG_NOTIFY | GSConVar.FLAG_REPLICATED)

	# dd_ambient*: REPLICATED (each client plays its own ambience); the directory cvar stays local.
	var _ambient := world.ambient_rules.bind_cvars(
		add_cvar, GSConVar.FLAG_ARCHIVE | GSConVar.FLAG_NOTIFY | GSConVar.FLAG_REPLICATED,
		GSConVar.FLAG_ARCHIVE | GSConVar.FLAG_NOTIFY)

	var configured := _bind_config(world)
	if not configured.ok:
		return configured

	if bridge != null:
		bridge.connect("say_requested", _on_say_requested)

	# The real name arrives after the seat (`player_admitted`), or from an operator (`player_renamed`).
	hook_post("player_admitted", _on_profile)
	hook_post("player_renamed", _on_profile)

	_build_progress(world)
	_build_vote(world)

	_wire_map(world)
	world.mountain_changed.connect(_on_mountain_changed)
	return GSResult.success(null)


## The dd_* commands and the rotation file cvar.
func _bind_commands(world: DdGame) -> void:
	add_command("dd_status", _cmd_status, "Show the routes and who is driving where")
	add_command("dd_bank", _cmd_bank, "Show the accounts this server has loaded")
	add_command("dd_weather", _cmd_weather, "Force the sky everywhere: clear, rain, snow, storm, fog, wind, or off", GSAdminFlags.CHANGEMAP)
	add_command("dd_give", _cmd_give, "Give money: dd_give <name> <amount>", GSAdminFlags.ROOT)
	# maps.yml's `commands: names:` renames the map command by the role "dd_mountain".
	add_command(world.command_name("dd_mountain", "dd_mountain"), _cmd_mountain,
		"Show the mountains, or move the server to one now: dd_mountain [id] (an unlisted one too)", GSAdminFlags.CHANGEMAP)
	add_command("dd_rotation", _cmd_rotation, "dd_rotation [name]: switch to a rotation in maps.yml, or list them", GSAdminFlags.CHANGEMAP)
	add_command("dd_maps_reload", _cmd_maps_reload, "Read maps.yml again", GSAdminFlags.CHANGEMAP)
	add_cvar("sv_map_rotation_file", world.config.map_rotation_file,
		"maps.yml: the mountains that rotate, in named rotations. Unlisted mountains stay installed."
	).changed.connect(
		func(_old: String, new_value: String) -> void:
			world.config.map_rotation_file = new_value.strip_edges()
			var _read := world.load_rotation()
			if vote != null:
				vote.refresh_maps()
	)


## The lot's toys, the time of day, the camera rule and the deprecated dd_bots, all cvars.
func _bind_view_cvars(world: DdGame) -> void:
	# The lot's toys: gs-props' sv_toys* set, REPLICATED so a client hides what the server took away.
	var _toys := world.toy_rules.bind_cvars(
		add_cvar, GSConVar.FLAG_ARCHIVE | GSConVar.FLAG_NOTIFY | GSConVar.FLAG_REPLICATED
	)

	var _sky := world.sky_rules.bind_cvars(add_cvar, GSConVar.FLAG_ARCHIVE | GSConVar.FLAG_NOTIFY | GSConVar.FLAG_REPLICATED)

	# `mp_forceview` (gs-player-controller's numbering): 0 any camera, 1 cab only, 2 chase and high only. REPLICATED.
	var _view := add_cvar("mp_forceview", "0",
		"Drivers' camera: 0 their choice (the camera key cycles chase, cab and high), 1 the cab only, 2 chase and high only",
		GSConVar.FLAG_ARCHIVE | GSConVar.FLAG_NOTIFY | GSConVar.FLAG_REPLICATED)
	if _view != null:
		_view.with_range(0.0, 2.0)

	# Deprecated: every shipped config sets it, so it forwards to `bot_quota`; `dd_bots 0` is no stand-ins.
	_bots = add_cvar("dd_bots", str(world.config.bots), "Deprecated, sets bot_quota. Stand-in drivers on the mountain; people take their places.")

	if _bots != null:
		_bots.changed.connect(func(_old: String, _new: String) -> void:
			if _quota != null and _quota.quota_cvar != null:
				var _set := _quota.quota_cvar.set_value(str(maxi(_bots.get_int(), 0))))


## The dd_* cvars that edit one config field or one weather number.
func _bind_tunables(world: DdGame) -> void:
	_tunable_bool("dd_solo", world.config.allow_solo, "Whether players may drive solo (B)", func(v: bool) -> void: world.config.allow_solo = v)
	_tunable_bool("dd_skip", world.config.allow_skip, "Whether players may skip a stage (N)", func(v: bool) -> void: world.config.allow_skip = v)
	_tunable_bool("dd_rocks", world.config.boulders_enabled, "Whether rock falls", func(v: bool) -> void: world.config.boulders_enabled = v)
	_tunable_bool("dd_stage_hazards", world.config.stage_hazards, "Whether stages bring a tornado, gusts or a quake (stage_hazards.yml says which)", func(v: bool) -> void: world.config.stage_hazards = v)
	# Weather by cvar: a change reaches every client at once, because they compute the same sky
	# from the same numbers (and the sky is the server's only through them).
	_tunable_weather("dd_weather_frequency", "weather_frequency", 0.0, INF, "How often any weather comes, 0 for clear skies always, 1 as the routes are written")
	_tunable_weather("dd_weather_storms", "storm_chance", 0.0, 1.0, "Share of rain periods that are storms (harder wind, less grip), 0 for none")
	_tunable_weather("dd_weather_fog", "fog_chance", 0.0, 1.0, "Share of periods that are fog, 0 for none")
	_tunable_weather("dd_weather_disasters", "weather_disasters", 0.0, 1.0, "1: storms bring natural-disasters' lightning when it is linked; 0: weather only")
	_tunable_bool("dd_collide", world.config.trucks_collide, "Whether trucks hit each other", func(v: bool) -> void:
		world.config.trucks_collide = v
		world._refresh_exceptions())


## gs-workbench over the config, the truck and cargo kinds and the block rules; the F9 panel off a dedicated server, the HTTP page only with `workbench.enabled`.
var workbench: GSGameWorkbench = null

## Config fields whose hand-written cvar is not `dd_<field>`; the binder makes no second cvar for them and a workbench edit is pushed through the hand one.
const HAND_RENAMES := {
	"allow_solo": "dd_solo", "allow_skip": "dd_skip", "boulders_enabled": "dd_rocks", "trucks_collide": "dd_collide",
	"mountain_minutes": "dd_vote_minutes", "weather_frequency": "dd_weather_frequency", "storm_chance": "dd_weather_storms",
	"fog_chance": "dd_weather_fog", "weather_disasters": "dd_weather_disasters", "map_rotation_file": "sv_map_rotation_file",
}

## The config groups a mountain's yml may tune (by the field's cvar), beside the hand-written keys of [method _map_config_keys].
const MAP_GROUPS := ["Weather", "Hazards", "Pay", "Cargo", "Trips"]


## The hand-written cvar of a config field, or "" when the binder makes its own.
func _hand_cvar(key: String) -> String:
	var name: String = HAND_RENAMES.get(key, "dd_%s" % key)
	return name if console.has_name(name) else ""


## Every config field as a `dd_<field>` cvar (the hand-written ones keep their handlers and follow workbench edits), the cfg/ diff commands, the workbench and gs-team's block rules.
func _bind_config(world: DdGame) -> GSResult:
	var _fl := world.flashlight_conf()
	if world.flashlight_binder != null:
		var _flash_cvars := world.flashlight_binder.bind_cvars(add_cvar, GSConVar.FLAG_ARCHIVE,
			func(name: String) -> bool: return console.has_name(name))
		world.flashlight_binder.bind_commands(add_command)
	var binder := world.config_binder
	if binder == null:
		return GSResult.success(null)
	workbench = GSGameWorkbench.new()
	workbench.name = "Workbench"
	DdSimHost.configure_child_workbench(workbench)
	workbench.lazy_panel = true
	workbench.dedicated = DisplayServer.get_name() == "headless"
	workbench.listen_host_fn = func() -> bool: return DisplayServer.get_name() != "headless"
	workbench.permit_fn = func(actor: Variant, flag: String) -> bool:
		return server != null and server.admins != null and actor is String \
			and bool(server.admins.uid_has_permission(actor, flag))
	for set: GSProfileSet in binder.profile_sets():
		workbench.add_set(set, "Game settings: %s" % set.rel_path.trim_prefix("config_"))
	if world.flashlight_binder != null:
		for set: GSProfileSet in world.flashlight_binder.profile_sets():
			workbench.add_set(set, "Flashlight")
	var ambient_set := GSGameWorkbench.cvar_set(console, DdAmbience.cvar_types(), AMBIENT_KIND)
	if ambient_set != null:
		workbench.add_set(ambient_set, "Ambience (dd_ambient*)")
	workbench.add_set(world.truck_profiles, "Trucks")
	workbench.add_set(world.cargo_profiles, "Cargo")
	world.DdSpawnEdit.wire(world, workbench, self, false)
	var started := workbench.start(world.ensure_runtime())
	# Off until the owner sets sv_workbench_remote 1; then flagged admins edit from a client.
	if started.ok and net != null:
		var _served := workbench.serve_remote(net)
	var runtime: GSProfileRuntime = workbench.api.runtime if started.ok and workbench.api != null else null
	if not started.ok:
		log_warn("the workbench did not start", {"why": started.error.message})

	var renamed := {}
	for key: String in HAND_RENAMES:
		if console.has_name(HAND_RENAMES[key]):
			renamed["dd_%s" % key] = true
	binder.bind_cvars(add_cvar, GSConVar.FLAG_ARCHIVE | GSConVar.FLAG_NOTIFY,
		func(name: String) -> bool: return console.has_name(name) or renamed.has(name))
	binder.bind_commands(add_command)
	binder.field_changed.connect(_on_config_field)
	if runtime != null:
		binder.attach(runtime)
		if world.flashlight_binder != null:
			world.flashlight_binder.attach(runtime)
		if ambient_set != null:
			var _applied := GSGameWorkbench.bind_cvar_set(ambient_set, runtime, console)
		runtime.add_set(world.truck_profiles)
		runtime.add_set(world.cargo_profiles)
		runtime.profile_changed.connect(_on_catalogue_profile)
	return GSResult.success(null)


func _on_catalogue_profile(kind: String, _id: String, _rev: int) -> void:
	var world := game as DdGame
	if world != null and (kind == "truck" or kind == "cargo"):
		GSLog.result(CHANNEL, "the catalogues after an edit", world.reload_catalogues())


## Everybody is one side: the whole mountain is played together.
func _noblock_side(id: Variant) -> Variant:
	return game.call(&"team_of_side", id) if game != null else ""


## The workbench's runtime, so its "noblock" kind is listed beside the config.
func _noblock_runtime() -> Object:
	return workbench.api.runtime if workbench != null and workbench.api != null else null


## The block commands are keyed by the drivers' keys (`uid:<uid>`), not the session id.
func _build_noblock() -> GSResult:
	var built := super()
	if built.ok and noblock != null and noblock.commands != null:
		noblock.commands.set(&"key_fn", func(ctx: Object) -> Variant:
			var session: Variant = ctx.get("session")
			if session is Object and (session as Object).has_method("uid"):
				return StringName("uid:%s" % (session as Object).call("uid"))
			return null)
	return built


## A workbench or file edit of a field: pushed through its hand-written cvar so the handler runs, and the effects only a cvar had.
func _on_config_field(key: String, _value: Variant, source: String) -> void:
	var world := game as DdGame
	if world == null:
		return
	if key == "gravity":
		world._apply_gravity()
	if bridge != null and DdGame.WEATHER_SETTINGS.has(key) and _hand_cvar(key) == "":
		bridge.call("broadcast_weather")
	if source == "cvar":
		return
	var hand := _hand_cvar(key)
	if hand == "":
		return
	var text: Variant = world.config.get(key)
	if text is bool:
		text = "1" if text else "0"
	console.set_cvar(hand, str(text))


## What a mountain's `cfg/game/mg-dangerous-delivery/gs_map/map/<id>.yml` may set: weather, the view rule and the stand-ins' skill, never a command.
func _map_config_keys() -> Dictionary:
	var keys := {
		"dd_weather_frequency": {"type": "float", "min": 0.0},
		"dd_weather_storms": {"type": "float", "min": 0.0, "max": 1.0},
		"dd_weather_fog": {"type": "float", "min": 0.0, "max": 1.0},
		"dd_weather_disasters": {"type": "float", "min": 0.0, "max": 1.0},
		"mp_forceview": {"type": "int", "min": 0, "max": 2},
		"bot_difficulty": {"type": "string"},
	}
	var world := game as DdGame
	if world != null and world.config_binder != null:
		for entry: Dictionary in world.config_binder.schema():
			var name := "dd_%s" % entry["key"]
			if MAP_GROUPS.has(entry["group"]) and not HAND_RENAMES.has(entry["key"]) and not keys.has(name) and ["float", "int", "bool"].has(entry["type"]):
				var spec := {"type": entry["type"]}
				for bound in ["min", "max"]:
					if entry.has(bound):
						spec[bound] = entry[bound]
				keys[name] = spec
	return keys


func _map_config_game() -> String:
	return "mg-dangerous-delivery"


func _on_mountain_changed(_id: StringName) -> void:
	_wire_map(game as DdGame)


## The world outlives the module (`module reload`), so what this module connected to it goes.
func _game_unload() -> void:
	# Checked before the cast: on a game change the server frees the world before it unloads
	# the module, and casting a freed object is a script error that skipped the rest of this.
	var world: DdGame = game as DdGame if is_instance_valid(game) else null

	if world != null and world.mountain_changed.is_connected(_on_mountain_changed):
		world.mountain_changed.disconnect(_on_mountain_changed)

	if vote != null:
		vote.queue_free()
		vote = null

	if workbench != null:
		workbench.queue_free()
		workbench = null

	if world != null and "block_rules" in world:
		world.set(&"block_rules", null)

	noblock = null


## gs-stats and gs-achievements over the world's own signals; told to the driver who earned it.
func _build_progress(world: DdGame) -> void:
	if not world.config.keep_progress:
		return

	if not world.delivered.is_connected(_report_delivery_points):
		var _points := world.delivered.connect(_report_delivery_points)

	progress = DdProgress.new()
	progress.name = "Progress"
	add_child(progress)
	var made := progress.setup(world, world.config.progress_directory, world.config.report_progress)

	if not made.ok:
		GSLog.result(CHANNEL, "progress is off", made)
		progress.queue_free()
		progress = null
		return

	progress.earned.connect(func(key: StringName, title: String, points: int) -> void:
		var peer: int = bridge.call("peer_of", key) if bridge != null else 0

		if peer > 0:
			bridge.call("notice", peer, "Achievement: %s (+%d)" % [title, points]))

	if progress == null:
		return

	var report := bind_stats_report(progress.set_reporting)
	if world.config.report_progress and report.get_string() != "1":
		var _on := report.set_value("1")


func _tunable_weather(cvar_name: String, setting: String, low: float, high: float, description: String) -> void:
	var world := game as DdGame
	var current: Variant = world.config.get(setting)
	var cvar := add_cvar(cvar_name, ("1" if current else "0") if current is bool else str(current), description)

	if cvar == null:
		return

	if is_inf(high):
		var _floor := cvar.with_min(low)
	else:
		var _ranged := cvar.with_range(low, high)
	cvar.changed.connect(func(_old: String, new_value: String) -> void:
		world.config.set(setting, _truthy(new_value) if current is bool else new_value.to_float())

		if bridge != null:
			bridge.call("broadcast_weather")

		log_info("a setting changed", {"cvar": cvar_name, "now": new_value}))


## Same truthiness as [method GSConVar.get_bool], from a signal's value string.
static func _truthy(value: String) -> bool:
	var s := value.strip_edges().to_lower()
	if s.is_valid_float():
		return s.to_float() != 0.0
	return ["true", "yes", "on", "enabled"].has(s)


func _tunable_bool(cvar_name: String, current: bool, description: String, apply: Callable) -> void:
	var cvar := add_cvar(cvar_name, "1" if current else "0", description)

	if cvar != null:
		cvar.changed.connect(func(_old: String, new_value: String) -> void:
			apply.call(_truthy(new_value))
			log_info("a setting changed", {"cvar": cvar_name, "now": new_value}))


## The browser's map is the mountain the server is on: its id, the name `nominate` takes.
func _wire_map(world: DdGame) -> void:
	var _reported := report_map(String(world.mountain_id))


func _game_tick(_tick: int, delta: float) -> void:
	if vote != null:
		vote.advance(delta)

		if vote.is_waiting_for_road() and not _anyone_hauling():
			vote.note_road_clear()

	_since_roster += delta

	if _since_roster < ROSTER_INTERVAL:
		return

	_since_roster = 0.0
	_keep_bots()


## Stand-ins by [GSBotQuota]: in its default fill mode, `bot_quota` less one for each person.
## They are there so the mountain is not empty, and a person who arrives takes one's place.
func _keep_bots() -> void:
	var world := game as DdGame

	if world == null or bridge == null or _quota == null:
		return

	# People only. A stand-in put in by hand through the bridge is never in `_bot_keys`, so it
	# is left alone and outside the count. A leaver is gone from `drivers` the moment the
	# bridge lets them go, so nobody half-disconnected is counted.
	var humans := 0

	for key: StringName in world.drivers:
		if not (world.drivers[key] as DdGame.Driver).is_bot:
			humans += 1

	for i in range(_bot_keys.size() - 1, -1, -1):
		if not world.drivers.has(_bot_keys[i]):
			_bot_keys.remove_at(i)

	var slots: int = server.config.max_players if server != null and server.config != null else -1
	var wanted := _quota.wanted(humans, slots)

	while _bot_keys.size() < wanted:
		_bot_keys.append(bridge.call("add_bot", _bot_name(world)))

	# Newest first, so the stand-ins that have been driving longest keep driving.
	while _bot_keys.size() > wanted:
		bridge.call("remove_bot", _bot_keys.pop_back())


## A name for a stand-in from gs-bot's pool that nobody on the mountain has, so the board
## and the feed read like people ("Hauler 2" read like a placeholder in the first play test).
static func _bot_name(world: DdGame) -> String:
	var taken: Array = []
	for key: StringName in world.drivers:
		taken.append((world.drivers[key] as DdGame.Driver).name)
	return GSBotNames.pick(taken, world.drivers.size())


func _on_say_requested(peer_id: int, channel_id: StringName, text: String) -> void:
	if services == null:
		return

	var said: GSResult = services.call("say", peer_id, channel_id, text)

	if not said.ok:
		bridge.call("notice", peer_id, said.error.message)


func _cmd_status(ctx: GSCmdContext) -> void:
	ctx.reply_lines((game as DdGame).describe_lines())

	if bridge != null:
		ctx.reply_lines(bridge.call("describe_lines"))


func _cmd_bank(ctx: GSCmdContext) -> void:
	ctx.reply_lines((game as DdGame).bank.describe_lines())


func _cmd_weather(ctx: GSCmdContext) -> void:
	var sky := ctx.arg(0)
	var world := game as DdGame
	var forced := world.force_weather("" if sky == "off" else ("clear" if sky == "wind" else sky), sky == "wind")

	if not forced.ok:
		ctx.reply_error(forced)
		return

	bridge.call("broadcast_weather")
	ctx.reply("The sky is %s." % (sky if sky != "" and sky != "off" else "the mountain's own again"))


func _cmd_mountain(ctx: GSCmdContext) -> void:
	var world := game as DdGame
	var id := ctx.arg(0)

	if id == "":
		for mountain in DdMountains.allowed(world.library, world.maps):
			ctx.reply("%s %-14s %s%s" % ["*" if mountain["id"] == world.mountain_id else " ", String(mountain["id"]), mountain["name"],
				"" if world.in_rotation(mountain["id"]) else " (not in rotation)"])

		return

	var changed := _change_mountain(StringName(id))

	if not changed.ok:
		ctx.reply_error(changed)
		return

	ctx.reply("The mountain is %s." % world.mountain_name())


func _cmd_rotation(ctx: GSCmdContext) -> void:
	var world := game as DdGame

	if world.rotation_file == null or not world.rotation_file.has_rotations():
		ctx.reply("There is no maps.yml; every mountain rotates.")
		return

	if ctx.argc() == 0:
		ctx.reply("Rotations: %s (active: %s)" % [", ".join(world.rotation_file.rotation_names()), world.rotation_file.active_name()])
		return

	var switched := world.switch_rotation(ctx.arg(0))

	if not switched.ok:
		ctx.reply(switched.error.message)
		return

	if vote != null:
		vote.refresh_maps()

	ctx.reply("Rotation: %s" % ctx.arg(0))


func _cmd_maps_reload(ctx: GSCmdContext) -> void:
	var world := game as DdGame
	var read := world.load_rotation()

	if vote != null:
		vote.refresh_maps()

	ctx.reply("maps.yml read." if read.ok else read.error.message)


func _cmd_give(ctx: GSCmdContext) -> void:
	var world := game as DdGame
	var who := ctx.arg(0)
	var amount := ctx.arg_int(1)

	for key: StringName in world.drivers:
		if (world.drivers[key] as DdGame.Driver).name.to_lower() == who.to_lower():
			var now := world.bank.credit(key, amount, "admin")
			ctx.reply("%s has %d." % [who, now])
			return

	ctx.reply("Nobody called '%s' is here." % who)


func describe() -> Dictionary:
	var out := super.describe()

	if game != null:
		out.merge({"world": (game as DdGame).describe()}, true)

	return out


func _on_profile(event: GSEvent) -> void:
	var session := server.session_by_userid(event.get_int("userid")) if server != null else null

	if session != null and bridge != null:
		var _renamed: bool = bridge.call("rename", session.userid, session.display_name)
		var _dressed: bool = bridge.call("dress", session.userid)


## The person a member's site avatar draws. Empty for a guest, a stand-in and a member who has
## stored none (the schema's stock document is skin-a in every slot).
func _site_look(userid: int) -> Dictionary:  # perf-lint: allow untyped_array once per seat or profile
	var layer := identity as GSPlatformIdentity
	if layer == null or layer.platform == null:
		return {}  # perf-lint: allow alloc once per seat or profile
	var member := layer.platform.player(layer.platform_module().key_for_userid(userid))
	var look := GSHumanoidLook.from_site(member.avatar) if member != null else null
	if look == null or look.key() == GSHumanoidLook.from_letter("a").key():
		return {}  # perf-lint: allow alloc once per seat or profile
	return look.to_dict()


## One `delivery` app points event for the player who delivered; nothing without a points config
## or a platform key.
func _report_delivery_points(key: StringName, _route_id: StringName, _pay: int) -> void:
	var userid: int = bridge.call("session_of_key", key) if bridge != null else 0
	var session := server.session_by_userid(userid) if server != null else null
	if session != null and has_method(&"report_points"):
		var _r: Variant = call(&"report_points", session, "delivery")
