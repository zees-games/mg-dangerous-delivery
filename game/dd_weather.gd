extends RefCounted

## What the sky is doing over each zone, as a pure function of the seed, the zone and the tick.
## The world's weather, not a trip's: trucks share a mountain, so snow on the pass is snow for everybody, and nothing is sent after the seed.
## It holds for [constant PERIOD_SECONDS] and is drawn again per zone from a hash, not a random stream, whose answer depends on how often it was asked.

## How long one draw of a zone's weather lasts.
const PERIOD_SECONDS := 150.0

const CLEAR := 0
const RAIN := 1
const SNOW := 2


## The weather over [param zone_id] at [param tick]: `{"sky": CLEAR/RAIN/SNOW, "wind": bool, "storm": bool, "fog": bool}`.
## Storm and fog are the same draw one roll deeper, hashed from their own salts so older draws did not move; snow is drawn before rain.
## [param zone] is the document's zone chances; [param frequency] multiplies every chance.
static func at(seed_value: int, zone_id: String, zone: Dictionary, tick: int, tick_rate: int, frequency: float = 1.0, storm_chance: float = 0.0, fog_chance: float = 0.0, period_sec: float = PERIOD_SECONDS) -> Dictionary:
	return GSSimDeliveryTick.zone_weather(seed_value, zone_id, zone, tick, tick_rate, frequency, storm_chance, fog_chance, period_sec)


## A number in [0, 1) from [param text], well mixed.
## Not `hash()`: Godot's djb2 differs only in the low bits for strings that differ in their last character, so a zone was snowy every time or never.
## MD5 is the same on every platform.
static func unit(text: String) -> float:  # hot-script: rules runs once at load or setup: load/event rolls. Per-tick work here: WRITE IT IN RUST.
	return float(text.md5_text().substr(0, 8).hex_to_int()) / 4294967296.0


## One word for a sky as an operator types it: clear, rain, snow, storm, fog.
static func forced_from(name: String, wind: bool = false) -> Dictionary:
	match name:
		"storm":
			return {"sky": RAIN, "wind": true, "storm": true, "fog": false}
		"fog":
			return {"sky": CLEAR, "wind": wind, "storm": false, "fog": true}
		"clear":
			return {"sky": CLEAR, "wind": wind, "storm": false, "fog": false}
		"rain":
			return {"sky": RAIN, "wind": wind, "storm": false, "fog": false}
		"snow":
			return {"sky": SNOW, "wind": wind, "storm": false, "fog": false}
	return {}


static func sky_name(sky: int) -> String:
	return ["clear", "rain", "snow"][clampi(sky, 0, 2)]
