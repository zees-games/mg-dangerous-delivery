extends RefCounted

## A driver's account on the GameSpice site, so their money and trucks follow them between servers.
## The bank and its own store stay the authority while they drive; this only carries an account in when a driver's save is read ([method arrived]) and out when it changes. Guests and a server without cloud saves never reach it.

const DdBank := preload("dd_bank.gd")

var _bank: DdBank = null
## `func(session: Object, account: Dictionary) -> bool`: the module's save_to_cloud.
var _save_fn: Callable = Callable()
## Bank key -> the session whose save has been read.
var _seats: Dictionary[StringName, Object] = {}


func _init(bank: DdBank, save_fn: Callable) -> void:
	_bank = bank
	_save_fn = save_fn
	_bank.account_changed.connect(_on_changed)


## [param payload] is what the site holds for the driver on [param session], {} for nothing yet.
## Whichever account has earned more is the one kept, here and on the site.
func arrived(key: StringName, session: Object, payload: Dictionary) -> void:  # perf-lint: allow untyped_array a decoded JSON object is untyped
	_seats[key] = session
	if not _bank.adopt(key, payload):
		_on_changed(key)


func left(key: StringName, session: Object) -> void:
	if _seats.get(key) == session:
		_seats.erase(key)


func _on_changed(key: StringName) -> void:
	var session: Object = _seats.get(key)
	if session != null:
		_save_fn.call(session, _bank.account(key).duplicate(true))
