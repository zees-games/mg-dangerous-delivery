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
	if zone.is_empty():
		return {"sky": CLEAR, "wind": false, "storm": false, "fog": false}

	var period := int(floor(float(tick) / (period_sec * float(maxi(tick_rate, 1)))))
	var sky := CLEAR

	if _roll(seed_value, zone_id, period, 1) < float(zone.get("snow", 0.0)) * frequency:
		sky = SNOW
	elif _roll(seed_value, zone_id, period, 2) < float(zone.get("rain", 0.0)) * frequency:
		sky = RAIN

	var windy := _roll(seed_value, zone_id, period, 3) < float(zone.get("wind", 0.0)) * frequency
	var storm := sky == RAIN and _roll(seed_value, zone_id, period, 6) < storm_chance * frequency
	var fog := sky != SNOW and _roll(seed_value, zone_id, period, 7) < fog_chance * frequency
	return {"sky": sky, "wind": windy or storm, "storm": storm, "fog": fog}


## A number in [0, 1) from the inputs alone. The same on every machine and every run.
static func _roll(seed_value: int, zone_id: String, period: int, salt: int) -> float:
	return unit("%d|%s|%d|%d" % [seed_value, zone_id, period, salt])


## A number in [0, 1) from [param text], well mixed.
## Not `hash()`: Godot's djb2 differs only in the low bits for strings that differ in their last character, so a zone was snowy every time or never.
## MD5 is the same on every platform.
static func unit(text: String) -> float:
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
