extends RefCounted

## The flashlight's config and the server's start rule (the beam, the click and the replication helpers are gs-flashlight's).

const DdAmbience := preload("dd_ambience.gd")

const GAME_ID := "mg-dangerous-delivery"

## The ambience moods whose mountains start with the light on: a mountain has no ambient energy, its mood is what says it is night.
const DARK_MOODS: PackedStringArray = ["outdoor_night"]



## A config with this game's defaults: F, on on a night mountain, off on a snow one.
static func make_config() -> GSFlashlightConfig:
	var cfg := GSFlashlightConfig.new()
	cfg.key = "F"
	cfg.dark_moods = DARK_MOODS
	return cfg


## The binder: `dd_flashlight_<field>` cvars, `cfg/game/mg-dangerous-delivery/flashlight/game.yml`, a workbench set.
static func make_binder(cfg: GSFlashlightConfig) -> GSGameConfigBinder:
	var b := GSGameConfigBinder.create(cfg, GAME_ID, "dd_flashlight")
	b.profile_kind = "flashlight"
	return b


## The ambience mood of a mountain, by the same id prefixes the sound director reads.
static func mood_of(mountain_id: String) -> String:
	for prefix: String in DdAmbience.PREFIX_MOODS:
		if mountain_id.begins_with(prefix):
			return str(DdAmbience.PREFIX_MOODS[prefix])
	return str(DdAmbience.DEFAULT_MOOD)


## Whether a person starts the mountain with the light on: its mood against the config's dark moods.
static func starts_on(cfg: GSFlashlightConfig, mountain_id: String) -> bool:
	return GSFlashlightRules.start_on(cfg, mountain_id, 1.0, mood_of(mountain_id))
