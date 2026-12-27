extends GSGameSimServer
## The server child of a solo game: the same world and module as a dedicated server.

const DdGame := preload("dd_game.gd")
const DdSimHost := preload("dd_sim_host.gd")

var world: DdGame = null


func _build(server: GSServer) -> GSGameModule:
	world = DdGame.new()
	world.name = "World"
	world.draws = false
	world.self_tick = false
	world.tick_rate = Engine.physics_ticks_per_second
	add_child(world)
	await get_tree().process_frame
	var path := (get_script() as Script).resource_path.get_base_dir().path_join("dd_module.gd")
	var module_loaded: GSResult = await server.modules.load_module(path)
	if not module_loaded.ok:
		_die("module: %s" % module_loaded.error.message)
		return null
	return server.modules.get_module("delivery") as GSGameModule


func _setup(server: GSServer) -> bool:
	var bots := int(DdSimHost.arg("--bots"))
	if not _set_cvar(server, "bot_quota_mode", "fill") or not _set_cvar(server, "bot_quota", str(bots + 1)) \
			or not _set_cvar(server, "bot_quota_empty", "0"):
		return false
	var difficulty := DdSimHost.arg("--bot_difficulty")
	if difficulty != "":
		GSLog.result(CHANNEL, "bot difficulty from the command line", GSBotSettings.of(world).set_difficulty(difficulty))
	return true


# hot-script: hook boot log only, runs once
func _ready_note() -> String:
	return "bots=%d" % int(DdSimHost.arg("--bots"))  # perf-lint: allow string_build (boot log, runs once)
