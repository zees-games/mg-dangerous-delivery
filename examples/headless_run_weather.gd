extends "res://examples/headless_run_cloud.gd"

## The weather and the ice of the headless run: what the sky is, and what a truck holds under it.


func _test_weather() -> void:
	_section("the weather")
	var zone := {"snow": 0.5, "rain": 0.5, "wind": 0.5}
	var a := DdWeather.at(9, "r|z", zone, 12345, 60)
	var b := DdWeather.at(9, "r|z", zone, 12345, 60)
	_check(a == b, "the same seed, zone and tick give the same sky")

	var skies := {}
	for period in 40:
		skies[int(DdWeather.at(9, "r|z", zone, int(period * DdWeather.PERIOD_SECONDS * 60.0), 60)["sky"])] = true
	_check(skies.size() == 3, "over forty periods a mixed zone is clear, wet and snowy", str(skies.keys()))
	_check(int(DdWeather.at(9, "r|z", zone, 0, 60, 0.0)["sky"]) == DdWeather.CLEAR, "a frequency of 0 is a clear sky")
	var conditions: RefCounted = ClassDB.instantiate(&"GSSimRoadConditions")
	var widest := 0.0
	var steady := true
	for t in 600:
		var gust := float(conditions.call(&"gust", 9, "r|z", t * 10, 60))
		widest = maxf(widest, absf(gust))
		steady = steady and gust == float(conditions.call(&"gust", 9, "r|z", t * 10, 60))
	_check(steady and widest > 0.3 and widest <= 1.0, "a gust is a pure function of the tick, within 1", "%.2f" % widest)

	var drawer: RefCounted = ClassDB.instantiate(&"GSSimZoneWeather")
	var drawn_ok := (drawer.call(&"document", {"sky": DdWeather.CLEAR}, 0.018) as Dictionary).is_empty()
	for w: Dictionary in [{"sky": DdWeather.RAIN}, {"sky": DdWeather.SNOW, "wind": true}, {"sky": DdWeather.RAIN, "storm": true, "wind": true}, {"sky": DdWeather.CLEAR, "fog": true}]:
		drawn_ok = drawn_ok and GSWeatherDoc.parse(drawer.call(&"document", w, 0.018)).ok
	_check(drawn_ok, "every sky is drawn from a GSWeatherDoc that parses, and a clear one from none")
	# Extreme weather: a storm is rain that came up again, so it is always wet and windy.
	var wet := {"snow": 0.0, "rain": 1.0, "wind": 0.0}
	var storms := 0
	var fogs := 0
	var every_storm_wet := true
	for period in 60:
		var t := int(period * DdWeather.PERIOD_SECONDS * 60.0)
		var sky := DdWeather.at(4, "r|wet", wet, t, 60, 1.0, 0.5, 0.5)
		storms += int(bool(sky["storm"]))
		fogs += int(bool(sky["fog"]))
		if bool(sky["storm"]) and not (int(sky["sky"]) == DdWeather.RAIN and bool(sky["wind"])):
			every_storm_wet = false
	_check(storms > 10 and storms < 50 and every_storm_wet, "half the rain periods are storms, and every storm is wet and windy", "%d of 60" % storms)
	_check(fogs > 10 and fogs < 50, "and about half the periods are fog", "%d of 60" % fogs)
	_check(DdWeather.at(4, "r|wet", wet, 0, 60, 1.0) == DdWeather.at(4, "r|wet", wet, 0, 60, 1.0, 0.0, 0.0) and not bool(DdWeather.at(4, "r|wet", wet, 0, 60, 1.0)["storm"]),
		"with no chance given there are no storms and no fog, so an old caller's sky is unchanged")
	var none := DdWeather.at(4, "r|wet", wet, 0, 60, 0.0, 1.0, 1.0)
	_check(not bool(none["storm"]) and not bool(none["fog"]), "a frequency of 0 clears storms and fog too")
	var trip := DdTrip.new()
	var storm := DdWeather.forced_from("storm")
	_check(trip.meet("z", storm, 0.5, 0.25, 0.3, 0.4, 0.2) and trip.chaos_units > 0.9 and not trip.meet("z", storm, 0.5, 0.25, 0.3, 0.4, 0.2),
		"a storm is paid once, rain, wind and its own chaos", "%.2f" % trip.chaos_units)
	_check(DdWeather.forced_from("fog")["fog"] and DdWeather.forced_from("hail").is_empty(), "an operator can ask for fog and storm, not hail")
	_finished_section()


func _test_ice_and_debris() -> void:
	_section("black ice and fallen rock")
	var road: DdRoute = game.routes[&"dd_snowline"]
	_check(road.ice.size() == 3 and road.debris.size() == 1, "the document's patches and piles are laid", "%d ice, %d debris" % [road.ice.size(), road.debris.size()])
	var patch: Dictionary = road.ice[0]
	var on := road.transform_at(float(patch["d"]), 0.5).origin + road.transform_at(float(patch["d"]), 0.0).basis.x * float(patch["lateral"])
	_ice_under_a_truck(road, patch, on)
	var pile: Dictionary = road.debris[0]
	var lane := 0.0
	var waypoints := road.route_points(0.0, 8.0)
	for p in waypoints:
		var d := road.distance_at(p)
		if absf(d - float(pile["d"])) < 8.0:
			lane = road.lateral_at(p)
	_check(lane != 0.0 and signf(lane) != signf(float(pile["lateral"])), "a stand-in's route goes round a pile, in the other lane", "%.1f vs %.1f" % [lane, float(pile["lateral"])])
	var fresh := DdRoute.new()
	add_child(fresh)
	var _b := fresh.build(road.doc)
	_check(fresh.ice == road.ice and fresh.debris == road.debris, "and every machine lays them in the same places")
	fresh.queue_free()
	_finished_section()


## One truck's tick on a patch of ice and past it, under each sky an operator can ask for.
func _ice_under_a_truck(road: DdRoute, patch: Dictionary, on: Vector3) -> void:
	var was := game.forced_weather
	var _in := game.join(&"ice", "Ice")
	game.config.levels_unlock_in_order = false
	var started := game.start_trip(&"ice", &"dd_snowline")
	game.config.levels_unlock_in_order = true
	var driver: DdGame.Driver = game.drivers[&"ice"]
	var trip: DdTrip = driver.trip
	var truck: DdTruck = driver.truck
	var c := game.config
	var at := float(patch["d"])
	var past := road.transform_at(at + 40.0, 0.5).origin
	var held := {}
	var conditions: RefCounted = ClassDB.instantiate(&"GSSimRoadConditions")
	conditions.call(&"configure", game)
	trip.met.clear()
	trip.chaos_units = 0.0
	for sky: String in ["clear", "rain", "storm", "snow"]:
		game.forced_weather = DdWeather.forced_from(sky)
		trip.distance = at + 40.0
		trip.hint = road.nearest_index(past, road.index_at_distance(trip.distance))
		conditions.call(&"step", driver, road, past, 0.016)
		held[sky] = truck.grip
	_check(started.ok and is_equal_approx(held["clear"], 1.0) and is_equal_approx(held["snow"], c.snow_grip)
		and is_equal_approx(held["rain"], c.rain_grip) and is_equal_approx(held["storm"], c.rain_grip * c.storm_grip),
		"past the ice a truck holds as its sky allows, and least of the wet ones in a storm", str(held))
	_check(not trip.met.has("ice"), "and has met no ice")
	var zone := road.zone_at(at + 40.0)
	var paid := c.rain_chaos + c.wind_chaos + c.storm_chaos + c.snow_chaos
	_check(zone != "" and is_equal_approx(trip.chaos_units, paid), "each sky it drove into is paid once", "%.2f vs %.2f in %s" % [trip.chaos_units, paid, zone])

	trip.met.clear()
	trip.chaos_units = 0.0
	game.forced_weather = DdWeather.forced_from("snow")
	trip.distance = at
	trip.hint = road.nearest_index(on, road.index_at_distance(at))
	for i in 3:
		conditions.call(&"step", driver, road, on, 0.016)
	_check(is_equal_approx(truck.grip, minf(c.snow_grip, c.ice_grip)), "on a patch it holds as ice does", "%.2f" % truck.grip)
	_check(trip.met.has("ice") and trip.met.has("%s|%d" % [road.zone_at(at), DdWeather.SNOW]) and is_equal_approx(trip.chaos_units, c.ice_chaos + c.snow_chaos),
		"and a trip that starts over is paid again for the ice and the snow, once in three ticks", "%.2f" % trip.chaos_units)
	game.forced_weather = was
	game.leave(&"ice")
