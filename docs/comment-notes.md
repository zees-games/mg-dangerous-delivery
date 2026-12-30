<p align="right"><a href="../README.md">← Back to docs</a></p>

# Design notes moved out of the code

The longer reasoning that used to sit above code in the files below, kept here when the comment was cut to its summary. Each entry starts with the line that stayed in the code.

## `game/dd_trucks.gd`

- Where the cab camera sits for a truck id, in the truck's own frame. At the seated driver's eye height ([constant CAB_EYE] of the drawn height above the hips), so the view is through the windscreen over the bonnet, not from the roof. It is moved [constant CAB_EYE_IN] of the way to the middle of the cab and [constant CAB_EYE_FORWARD] ahead of the hips, because at the seat itself the Kenney cabs' thick left pillar fills half the view.

## `tools/visual_qa.gd`

- Items: truck_<id>, walker, prop_<id>. `truck_<id>`: a truck from DdTrucks (the semi with its trailer), crates on board and the driver seated, in clips idle, drive, turn, brake and crash (into a wall). f is the game's cab camera; t sits where the chase camera would be, off to one side; o is a driver on the road ahead. `walker`: the player on foot (GSHumanoidFigure, as DdWalker draws it): idle, walk, run. f is the eye. `prop_<id>`: a road prop, or a traffic car, on a turntable: one full turn in the clip, at the game's own scale. The outside views and frame saving are gs-game's GSGameVisualQaViews, through GSGameVisualQaCapture.
