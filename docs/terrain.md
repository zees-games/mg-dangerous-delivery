<p align="right"><a href="README.md">← Back to docs</a></p>

# The road and the mountain

## The road

`DdRoute` builds a document: sampled every 2 m, with road, slab, cliff, cliff-top and drop-strip meshes, **one trimesh** (the only thing a truck stands on), gates and pads, and every query (`height_at` and friends). Two Godot traps it hit:

- **`PackedVector3Array` is copy-on-write.** Faces appended in a helper went into a copy and the road had no collision. Return the array, or append in the owner.
- **Godot's front face is clockwise.** Counter-clockwise quads were culled and showed the slab's underside through the road.

## The mountain is a heightfield held under the road by a band

`DdTerrain` is one grid per route (5 m cells, 110 m past the road), computed from the road samples alone, so every client raises the same mountain and a server raises none (`draws`). **Nothing collides with it**; the road's trimesh stays the only floor.

- Each vertex finds its nearest sample by two chamfer sweeps, and the nearest sample on another stretch of road (more than 40 samples away) by two more, asks each what it wants (cliff side: the wall top plus a ridge climbing 55 m and coming down past 45 m; drop side: the drop's slope, 1 m under the drop strip, to the water), and blends the two by inverse distance cubed.
- Then three blurs, hashed value noise (`DdWeather.unit`, never `hash()`) away from the road, a fall to the water at the grid's edge, a bank under the lot and the depot, and **last, the band**: every vertex within `BAND` (8 m) of any sample's road edge, or of a pad, is held under that slab.
- **Why 8 m**: it is more than a cell's diagonal, so a triangle with any vertex outside the band has no point over the road. That is the whole argument; `headless_run`'s "the mountain" asks it of the drawn triangles at every half metre across every road on every route.
- **Taper inside the wall's own stretch** (eroded, then smoothed). Dilating the wall before smoothing started the mountain 20 m early on the drop side: a hillside with no collision under it, which a truck going over would fall through.

**Cliff tops and drop strips.** The band leaves a trench behind each wall, so the wall gets a cliff top (`DdRoute._cap`): a strip 13 m back from its top edge, climbing, with a face down its far side and closed ends (an open end is a thin fin against the sky); the mountain rises through it. The drop's rock strip runs 13 m out (`DROP_STRIP`) with the terrain carrying the same slope on, 1 m under its plane; at 38 m it ended in a visible lip.

**Snow** is a shader: per-vertex zones blended over 40 m of road; `paint_zone` sets each zone's snow and wet; ground above 112 m keeps its snow. **Pines and rocks** are one hashed candidate per 3x3 cells, standing at `height_at` of their own spot.

**The mountain gives way** over 45 m past either end of the road (otherwise it stood behind the lot as a block), and banks under the lot and depot keep them from floating. Neighbouring routes' grids may overlap but never reach another road.

**Shadows**: the mountain casting shadows cost a fifth of a software-rendered frame; it does not cast them.

## Bridges, fords and lanes

A plank bridge is a `GSPropBridge` deck with rails, laid in world space (`DdRoute._lay_bridges`, redone when the route moves: the addon builds in world coordinates, and route-local points left the deck far from the road). Under it `DdFord` holds a shallow dip with trestle posts, so a fallen span slows a truck instead of ending the road. The doc validator allows only one of works, washout and ledge per segment, because each closes a side of the road and two leave no lane; a segment of `SHARE_LENGTH` or more may hold one washout and one ledge, a quarter and three quarters along it, which is how a route with few wide straights keeps both (Snowline Pass's last straight is two such segments for that reason). Wind Ridge and Devil's Spine are 5.8 to 6.8 m on purpose, so only their lower stretches carry any: Wind Ridge's two saddle segments and Devil's Spine's gate segment are 7.0 m, and the ridge and spine proper stay narrow and bare of washouts and ledges (a ledge or a washout there would leave no lane). Devil's Spine therefore realises one of each, not two, and that is final: its other straights are checkpoint segments (the overlay keeps hazards off them) at the route's 6.5 m or narrower, its remaining 7.7 and 8 m stretches are 180 degree hairpins, and widening another stretch to 7 m would take away the narrowest-road character the route is paid for. Low Country stays free of bridges, washouts and ledges on purpose (`headless_run` checks it): it is the gentle mountain. Edges are never clean cuts: `DdFord.crumble` strews rock at a collapsed deck's lip and on its ramps, `DdFord.splinter` leaves broken planks at a deck's ends, and ledges and washouts are frayed with chunks of rock. All of it is drawn only, with no collision. `headless_passable` drives every stage and seed with a 3 m wide lane probe and fails on a gap or a step a truck cannot take.

## Not done

From above each route is still its own island with a steep face to the water; the land ([world.md](world.md)) now reaches every island's start by a road, but the islands' mountains are not joined to it or to each other. One terrain under the whole world would join them at the cost of the per-route build, which has not been timed in a browser. Grid lines show on the steepest faces at 5 m cells. A dark arch beside one route's depot, seen from above, is the massif's edge steepening into the lake and was left.
