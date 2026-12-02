class_name DdSceneryMerge
extends RefCounted
## Bakes each route's small static scenery (rubble, stones, planks, posts, barriers) into a few chunks per material:
## the same triangles and materials, a handful of draws instead of hundreds of box nodes.


## Merges every [DdRoute] under [param world].
static func run(world: Node) -> void:
	var merger := GSMapStaticMerge.new()
	for child in world.get_children():
		if child is DdRoute:
			var _chunks := merger.merge(child as DdRoute)
	DdLoad.mark("scenery merged")
