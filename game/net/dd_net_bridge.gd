extends "dd_net_bridge_who.gd"

## The only file that names both the world and the netcode, both ends. Nothing is predicted: a
## client sends what it presses (four bytes a tick, unreliably), the server drives its truck, and
## poses come back in snapshots drawn interpolated. See docs/netcode.md.


func _exit_tree() -> void:
	# The link and the runtime hold each other through broadcast; left, both outlive the process's exit.
	if profile_link != null:
		profile_link.release()
		profile_link = null


func attach(p_game: Object, p_net: GSNetManager) -> GSResult:
	var world := p_game as DdGame

	if world == null or p_net == null:
		return GSResult.fail(GSError.CODE_INVALID, "A bridge needs a world and a manager.")

	if world.authoritative != p_net.is_server:
		return GSResult.fail(GSError.CODE_STATE, "The world and the manager disagree about who is authoritative.")

	game = world
	net = p_net
	net.send_fn = _send

	if world.disasters != null and net.is_server:
		world.disasters.send_fn = Callable(world._native_tick, "send_disaster").bind(self)

	var event := net.messages.register(DdEvent.NAME, DdEvent, GSNetMessage.Delivery.RELIABLE, GSNetMessage.Direction.TO_CLIENT)

	if not event.ok:
		return event

	var request := net.messages.register(DdRequest.NAME, DdRequest, GSNetMessage.Delivery.RELIABLE, GSNetMessage.Direction.TO_SERVER)

	if not request.ok:
		return request

	net.messages.on(DdEvent.NAME, _on_event)
	net.messages.on(DdRequest.NAME, _on_request)

	# Edited profiles reach every client, so a remote admin's panel shows what the server holds; edits go through the remote workbench.
	profile_link = GSNetProfileLink.attach(net, world.ensure_runtime())

	# The bridge ticks the world on both ends; a world also ticking itself would step twice.
	game.self_tick = false
	game.set_physics_process(false)

	# The lot's toys: the server's leave the registry before their nodes go and the new ones are
	# named; a client's mirrors stay registered and are handed this end's toys when its lot is
	# built.
	if net.is_server:
		game.toys_clearing.connect(_release_toys)
		game.toys_built.connect(_register_toys)
		if game.toys != null:
			_register_toys()
	else:
		game.toys_clearing.connect(_unpair_toys)
		game.toys_built.connect(_pair_pending_toys)

	if net.is_server:
		_connect_server_signals()

	return GSResult.success(true)


## What the server tells clients when the world changes.
func _connect_server_signals() -> void:
	GSSimDeliveryTick.connect_server(self)


func open_link(parent: Node) -> void:
	if parent == null or link != null:
		return

	link = DdNetLink.attached_to(self, net != null and net.is_server)
	# Not parent.add_child: the link must sit under the server node (RPCs route by path) but die
	# with this bridge. A bare add_child left a second link after every module reload, Godot
	# renamed the live one `@Node@n`, and RPCs to real clients were lost without an error.
	GSGameLink.attach(link, parent, self, DdNetLink.NODE_NAME)


static func session_key(session_id: int) -> StringName:
	return StringName("s%d" % session_id)



func add_player(peer_id: int, session_id: int, display_name: String) -> GSResult:
	if net == null or not net.is_server:
		return GSResult.fail(GSError.CODE_FORBIDDEN, "Only the server adds players.")

	var key: StringName = key_fn.call(peer_id, session_id) if key_fn.is_valid() else session_key(session_id)

	if key == &"":
		key = session_key(session_id)

				# The same account again on another connection: the newest wins. The old peer leaves as a
				# disconnect does, BEFORE the newcomer is seated, so no second walker is replicated onto the
				# first's driver. Money stays under the key; the module disconnects that peer with a reason.
	var held_by: int = int(_peer_of_key.get(key, 0))

	if held_by != 0 and held_by != peer_id:
		GSLog.info(CHANNEL, "a newer connection of the same account takes the driver", {"key": String(key), "old_peer": held_by, "new_peer": peer_id})
		remove_peer(held_by)
		superseded.emit(held_by, key)

	_player_of_peer[peer_id] = key
	_peer_of_key[key] = peer_id
	_key_of_session[session_id] = key
	var driver := game.join(key, display_name)
	_replicate_walker(driver)
	# Everybody already here learns they arrived, on foot, with the walker to draw them by.
	var _dressed := dress(session_id)
	_broadcast_driver(key)

	if _ready_unseated.has(peer_id):
		_ready_unseated.erase(peer_id)
		_admit(peer_id)

	return GSResult.success(key)


func add_bot(display_name: String) -> StringName:
	var key := session_key(_next_bot_session)
	_next_bot_session += 1
	var driver := game.join(key, display_name, true)
	# A stand-in walks from the spawn to its truck: everybody draws it on foot like a person.
	_replicate_walker(driver)
	_broadcast_driver(key)
	return key


func remove_peer(peer_id: int) -> void:
	var key: StringName = _player_of_peer.get(peer_id, &"")
	_player_of_peer.erase(peer_id)
	_ready_peers.erase(peer_id)
	_ready_unseated.erase(peer_id)

	if key != &"":
		_peer_of_key.erase(key)
		game.leave(key)

		for session_id: int in _key_of_session.keys():
			if _key_of_session[session_id] == key:
				_key_of_session.erase(session_id)

	if net != null and net.peers().has(peer_id):
		var _gone: Array[GSNetIdentity] = net.remove_peer(peer_id)


func remove_bot(key: StringName) -> void:
	game.leave(key)


func peer_of(key: StringName) -> int:
	return int(_peer_of_key.get(key, 0))


func key_of_peer(peer_id: int) -> StringName:
	return _player_of_peer.get(peer_id, &"")



## Server: an entity for each of the lot's toys, and TOYS naming them.
func _register_toys() -> void:
	GSSimDeliveryTick.register_toys(self)


## Every toy entity out of the registry and out of the tree at once: a new identity on the same
## toy collects every behaviour under it in its `_ready`, and a freed one found there broke the
## next snapshot. The server's, on a map change or a new set.
func _release_toys() -> void:
	GSSimDeliveryTick.release_toys(self)


## Client, on TOYS: a mirror for every id at once, under the holder, whether this end's toys for
## the lot exist yet or not. A client must know every entity a snapshot carries: gs-net stops
## reading at the first unknown one. Paired with its toy by index as soon as both are here.
func _apply_toys(told: Dictionary) -> void:
	GSSimDeliveryTick.apply_toys(self, told["map_id"], told["ids"])


## Client: each mirror handed this end's toy at its index, once this end's toys are for the map
## TOYS named; none while they are not (a map change on the way, or another map).
func _pair_pending_toys() -> void:
	GSSimDeliveryTick.pair_toys(self)


## Client: the old lot's toys are about to go; the mirrors stay registered, without them.
func _unpair_toys() -> void:
	GSSimDeliveryTick.unpair_toys(self)


## How many toys this end replicates (a client: mirrors paired with a toy). For a check.
func toy_count() -> int:
	var n := 0
	for behaviour: DdToyNet in _toy_nets:
		if is_instance_valid(behaviour) and (net.is_server or behaviour.toy != null):
			n += 1
	return n


func _admit(peer_id: int) -> void:
	GSSimDeliveryTick.admit(self, peer_id)


func _driver_body(key: StringName) -> Dictionary:
	return GSSimDeliveryTick.driver_body(self, key)


func _broadcast_driver(key: StringName) -> void:
	GSSimDeliveryTick.broadcast_driver(self, key)



## A person's walker, for everybody to draw: a node the world moves when a report is accepted.
func _replicate_walker(driver: DdGame.Driver) -> void:
	GSSimDeliveryTick.replicate_walker(self, driver)


func _send_place(key: StringName) -> void:
	GSSimDeliveryTick.send_place(self, key)


## Behaviour before identity: [GSNetIdentity] collects its behaviours in `_ready`.
func _replicate(behaviour: GSNetBehaviour, body: Node3D, owner_peer: int, net_id: int = 0) -> int:
	return GSSimDeliveryTick.replicate(self, behaviour, body, owner_peer, net_id)


func _forget(body: Node) -> void:
	GSSimDeliveryTick.forget(self, body)



func server_tick(tick: int) -> void:
	GSSimDeliveryTick.server_tick(self, tick)


## The forced weather, to everybody: an operator's `dd_weather`.
func broadcast_weather() -> void:
	GSSimDeliveryTick.broadcast_weather(self)


func _send_trip(key: StringName) -> void:
	GSSimDeliveryTick.send_trip(self, key)


## What a driver's HUD shows, from the trip the server holds.
func trip_view_of(key: StringName) -> Dictionary:
	return GSSimDeliveryTick.trip_view(self, key)


func _send_garage(key: StringName) -> void:
	GSSimDeliveryTick.send_garage(self, key)


@warning_ignore("native_method_override")
func notice(peer_id: int, text: String) -> void:
	GSSimDeliveryTick.notice(self, peer_id, text)


func _say_to(key: StringName, text: String, tone: String) -> void:
	GSSimDeliveryTick.say_to(self, key, text, tone)


@warning_ignore("native_method_override")
func _broadcast(kind: int, data: Variant) -> void:
	GSSimDeliveryTick.broadcast(self, kind, data)


## One peer, never zero: `net.send(msg, 0)` is a broadcast in gs-net.
@warning_ignore("native_method_override")
func _tell(peer_id: int, kind: int, data: Variant) -> void:
	GSSimDeliveryTick.tell(self, peer_id, kind, data)



@warning_ignore("native_method_override")
func receive_input(peer_id: int, payload: PackedByteArray) -> GSResult:
	return GSSimDeliveryTick.receive_input(self, peer_id, payload)


@warning_ignore("native_method_override")
func _on_request(message: Object) -> void:
	GSSimDeliveryTick.request(self, message)


## What a garage button or a key asks for, answered by the world. Server side, and the same
## call an offline client makes against its own world.
func act(key: StringName, args: Dictionary) -> GSResult:
	return GSSimDeliveryTick.act(self, key, args)



@warning_ignore("native_method_override")
func ask_ready() -> void:  # hot-script: rules not on a traced tick path (events, setup or a script override). Per-tick work here: WRITE IT IN RUST.
	call(&"_ask", DdEvents.Ask.READY, {})


func ask_act(action: String, args: Dictionary = {}) -> void:
	GSSimDeliveryTick.ask_act(self, action, args)


@warning_ignore("native_method_override")
func _ask(kind: int, data: Variant) -> void:
	GSSimDeliveryTick.ask(self, kind, data)


## Once a tick on a connected client: what is pressed, with the latest snapshot acknowledged.
func client_tick(tick: int, command: GSVehicleCommand) -> void:
	GSSimDeliveryTick.client_tick(self, tick, command)


@warning_ignore("native_method_override")
func _on_event(message: Object) -> void:
	GSSimDeliveryTick.event(self, message)


func _drop_mirror_walker(key: StringName) -> void:
	GSSimDeliveryTick.drop_mirror(self, key, true)


func _drop_mirror_truck(key: StringName) -> void:
	GSSimDeliveryTick.drop_mirror(self, key, false)


@warning_ignore("native_method_override")
func send_chat(peer_id: int, wire: Dictionary) -> void:
	GSSimDeliveryTick.send_chat(self, peer_id, wire)


@warning_ignore("native_method_override")
func receive_voice(peer_id: int, payload: PackedByteArray) -> GSResult:
	return GSSimDeliveryTick.receive_voice(self, peer_id, payload)


## A client's microphone frame, up to the server.
func send_voice_up(payload: PackedByteArray) -> void:
	GSSimDeliveryTick.send_voice(self, 1, payload)


## A chat line from this client. The services judge it on the server.
@warning_ignore("native_method_override")
func ask_say(channel_id: StringName, text: String) -> void:
	GSSimDeliveryTick.ask_say(self, channel_id, text)


func entity_count() -> int:
	return _entities.size()


func describe() -> Dictionary:
	return {
		"server": net != null and net.is_server, "entities": _entities.size(),
		"peers": _ready_peers.size(), "local": String(local_key),
		"link": link.describe() if link != null else {},
	}


func describe_lines() -> PackedStringArray:
	var lines := PackedStringArray(["bridge %s" % describe()])

	if link != null:
		lines.append_array(link.describe_lines())

	return lines
