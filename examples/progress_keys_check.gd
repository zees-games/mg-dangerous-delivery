extends RefCounted

const DdGame := preload("res://game/dd_game.gd")
const DdProgress := preload("res://game/dd_progress.gd")

## Stats are filed under gs-game's stable key; the wallet, drivers and awards stay on `uid:...`.

class _Platform extends RefCounted:
	func key() -> String:
		return "plat-9001"


class _Identity extends RefCounted:
	var uid := "acct-9001"
	var is_guest := false
	var claims: Dictionary = {}


## Failure descriptions, empty when the split holds.
static func run(game: DdGame, progress: DdProgress) -> Array[String]:
	var bad: Array[String] = []
	var session := GSClientSession.new()
	session.userid = 9001
	session.identity = _Identity.new()
	session.data["platform"] = _Platform.new()
	var key := &"uid:acct-9001"
	# The server's order: the seat is noted at admission, then the driver joins.
	progress.note_session(key, session)
	var _driver := game.join(key, "Keyed")
	if progress.stats.session_info(&"plat-9001").is_empty():
		bad.append("joining did not open a stats session: a driver with no delivery or fall files no row")
	var bot_key := &"keys-check-bot"
	var _bot := game.join(bot_key, "Stand-in", true)
	if progress.stats.has_player(bot_key):
		bad.append("a stand-in opened a stats session")
	game.leave(bot_key)
	progress.record(key, DdProgress.FALLS)
	if progress.stats.has_player(key) or not progress.stats.has_player(&"plat-9001"):
		bad.append("the stats session is not under the stable key")
	if progress.session_values(key).get_value(DdProgress.FALLS) != 1.0:
		bad.append("the reading did not land")
	if progress.link.key_map.get(&"plat-9001", &"") != key:
		bad.append("the link does not map the stats key to the driver key")
	game.leave(key)
	if progress.stats.has_player(&"plat-9001") or progress.link.key_map.has(&"plat-9001"):
		bad.append("leave left the stats session behind")
	return bad
