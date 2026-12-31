extends GSGameServices

## Chat, voice and moderation over gs-game's base: what this game decides about them.
## Solo does not touch any of it: solo is about trucks, not people.

const DdGame := preload("dd_game.gd")

const CH_ALL := &"all"
const CH_ADMIN := &"admin"
const CH_WHISPER := &"whisper"

## The longest line, here once: the client's box refuses past it rather than the server cutting it.
const MAX_LINE := 160

## Voice from a truck reaches this far, for the proximity channel. Long, because a road is long
## and two trucks a bend apart are a conversation.
const PROXIMITY_RANGE := 60.0


func _services_name() -> String:
	return "delivery"


func _chat_rules() -> Object:
	var rules := GSChatRules.new()
	rules.max_length = MAX_LINE
	rules.refuse_over_length = false
	rules.allow_newlines = false
	rules.escape_markup = true
	rules.strip_invisible = true
	rules.collapse_whitespace = true
	rules.rate_per_minute = 20
	rules.burst = 4.0
	rules.flood_penalty_sec = 10.0
	rules.command_prefixes = PackedStringArray(["!", "/"])
	rules.broadcast_unknown_commands = false
	rules.history_limit = 300
	return rules


func _chat_channels() -> Array:
	var out: Array[GSChatChannel] = []
	var everyone := GSChatChannel.make(CH_ALL, "All", GSChatChannel.Scope.EVERYONE)
	everyone.colour = Color(0.93, 0.94, 0.96)
	# Longer than a round game's: there are no rounds, and somebody arriving mid-conversation
	# on a server people drive on for an hour wants the last few lines.
	everyone.backlog = 20
	everyone.history_limit = 300
	out.append(everyone)
	var admin := GSChatChannel.make(CH_ADMIN, "Admin", GSChatChannel.Scope.EVERYONE)
	admin.prefix = "[ADMIN]"
	admin.colour = Color(0.98, 0.72, 0.35)
	admin.admin_only = true
	admin.ignores_gag = true
	admin.backlog = 0
	out.append(admin)
	var whisper := GSChatChannel.make(CH_WHISPER, "Whisper", GSChatChannel.Scope.DIRECT)
	whisper.prefix = "[w]"
	whisper.colour = Color(0.78, 0.71, 0.93)
	whisper.backlog = 0
	out.append(whisper)
	return out


func _voice_config() -> Object:
	return voice_format()


## The voice format both ends must agree on exactly: the client's voice manager reads this too.
static func voice_format() -> GSVoiceConfig:
	var config := GSVoiceConfig.new()
	config.sample_rate = 16000
	config.frame_ms = 20.0
	config.codec_id = &"adpcm"
	config.push_to_talk = true
	config.activation_rms = 0.02
	config.hangover_ms = 250.0
	config.jitter_ms = 60.0
	config.jitter_max_ms = 400.0
	config.proximity_range = PROXIMITY_RANGE
	config.max_bytes_per_second = 6144
	return config


## Where a peer's truck is, or the origin for somebody in the lot.
@warning_ignore("native_method_override")
func _position_of(peer_id: int) -> Vector3:
	var world := game as DdGame
	var key: StringName = bridge_key(peer_id)

	if world == null or key == &"":
		return Vector3.ZERO

	var driver: DdGame.Driver = world.drivers.get(key, null)
	return (driver.truck as Node3D).global_position if driver != null and driver.truck != null else Vector3.ZERO


func bridge_key(peer_id: int) -> StringName:
	return link.get("bridge").call("key_of_peer", peer_id) if link != null and link.get("bridge") != null else &""
