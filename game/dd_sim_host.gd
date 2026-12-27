extends GSGameSimHost
## Solo's server tick in a second process: what it is started with.

const ANCHOR := "DdSimServer"


# hot-script: hook launch time only, names the child script (beside this one, mounted or not)
func _server_script() -> String:
	return (get_script() as Script).resource_path.get_base_dir().path_join("dd_sim_server.gd")


# hot-script: hook launch time only, names the anchor node
func _anchor_name() -> String:
	return ANCHOR


# hot-script: hook launch time only, child process arguments
func _child_engine_args() -> PackedStringArray:
	return GSProfilerCompanion.child_args()  # -d: it times its scripts too


# hot-script: hook launch time only, child process arguments
func server_args(bots: int) -> PackedStringArray:
	var args := PackedStringArray(["--bots", str(bots)])  # perf-lint: allow all launch time only
	args.append_array(forwarded(OS.get_cmdline_user_args()))
	return args


# hot-script: hook launch time only, child process arguments
static func forwarded(args: PackedStringArray) -> PackedStringArray:
	return forwarded_args(args, ["--dd-", "--bot_difficulty"])  # perf-lint: allow all launch time only
