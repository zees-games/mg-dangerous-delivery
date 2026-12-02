class_name DdSceneryMerge
extends RefCounted
## Bakes each route's small static scenery (rubble, stones, planks, posts, barriers) into a few chunks per material:
## the same triangles and materials, a handful of draws instead of hundreds of box nodes.


## Merges every route in [param order] (ids into [param routes]).
static func run(routes: Dictionary, order: Array[StringName]) -> void:
	var merger := GSMapStaticMerge.new()
	for id: StringName in order:
		var _chunks := merger.merge(routes[id] as Node3D)
	DdLoad.mark("scenery merged")
