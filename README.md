![Dangerous Delivery banner](https://raw.githubusercontent.com/zees-games/mg-dangerous-delivery/main/docs/banner.png)

Dangerous Delivery is a 3D multiplayer driving game. You drive a loaded truck up a mountain road with no guard rails, through snow, rain, wind and falling rock, and deliver the load to a depot. The harder the haul, the more it pays, and the money buys bigger trucks and upgrades.

It is built on [Godot 4](https://godotengine.org/), the [**GameSpice**](https://gamespice.net) platform and addon collection.

Everything in this repository is open source under the MIT license. The only closed part is the website back-end it can sign in through. If you do not want to use GameSpice, you can plug in your own sign-in back-end.

Dangerous Delivery is one of [Zee's Games](https://zeesgames.com), a collection of open source multiplayer games on the GameSpice platform, running on live servers. Built with Claude Code, MIT licensed. If you hit a bug, open an issue.

## Screenshots

Offline play, captured on 2026-12-28.

| | |
| --- | --- |
| ![Truck heading up the road](https://raw.githubusercontent.com/zees-games/mg-dangerous-delivery/main/docs/shots/road.jpg)<br>Setting off with a load | ![A route gate](https://raw.githubusercontent.com/zees-games/mg-dangerous-delivery/main/docs/shots/gate.jpg)<br>A route gate: level, load and pay |
| ![Rain from the cab](https://raw.githubusercontent.com/zees-games/mg-dangerous-delivery/main/docs/shots/rain.jpg)<br>Rain and wind, the road slippery | ![A tornado by the road](https://raw.githubusercontent.com/zees-games/mg-dangerous-delivery/main/docs/shots/tornado.jpg)<br>A tornado on the route |
| ![The range from above](https://raw.githubusercontent.com/zees-games/mg-dangerous-delivery/main/docs/shots/map.jpg)<br>The whole range from above | |

## Download / Getting started

Download the bundle from the [Releases page](https://github.com/zees-games/mg-dangerous-delivery/releases). It needs nothing but Godot: every addon is already inside, copied at a pinned commit. Bundles are attached from the next release on; until the Releases page lists a `-bundle.zip`, use the developer path below.

1. Install [Godot 4.7+](https://godotengine.org/download).
2. Download `mg-dangerous-delivery-<version>-bundle.zip` and unzip it.
3. In Godot, choose Import, pick `project.godot` in the unzipped folder, and press play. The first open imports every asset, which takes a few minutes.

| File in the bundle | What it is |
| --- | --- |
| `README-FIRST.txt` | These steps |
| `REQUIRED_ADDONS.md` | Every addon the game needs: repository, ref, exact commit and licence |
| `SHA256SUMS` (beside the zip) | Checksums of every release file |

The bundle holds the game and the content it ships with. Large map, model and sound packs stay on the content server and are not in the download.

A plain `git clone` of this repository does not run on its own: the addons are separate repositories and are not in it. Started that way, the game names the missing addons and links here.

### For developers: GameSpice bootstrap

You need [Godot 4.7+](https://godotengine.org/download). The game is built from many GameSpice addons, each in its own repository, so the easiest way to get everything is [gs-bootstrap](https://github.com/gamespice-platform/bootstrap). It clones every project and links the addons into each one:

```bash
git clone https://github.com/gamespice-platform/bootstrap.git
cd bootstrap
./bootstrap.sh
cd projects/mg-dangerous-delivery
./game.sh
```

On Windows, run `bootstrap.ps1` instead and open the project in Godot.

`game.sh` does everything else:

| Command | What it does |
| --- | --- |
| `./game.sh` | Play offline |
| `./game.sh online` | Start a local server and the browser client, and print the link to open |
| `./game.sh online down` | Stop them |
| `./game.sh server` | Start a local dedicated server only |
| `./game.sh test` | Check every script and run every test suite |
| `./game.sh shot` | Save a screenshot to `screenshots/`. `./game.sh shot --help` lists the views |
| `./game.sh help` | All of the options |

`online` and `server` use [gs-server-deploy](https://github.com/gamespice-platform/server-deploy), which bootstrap clones next to this one. Run its `./setup.sh` once first.

`tools/drive.sh` has a bot drive every route to the depot.

## What works today

| Feature | State |
| --- | --- |
| Driving a loaded truck up a mountain road through snow, rain, wind and falling rock | works |
| Money for bigger trucks and upgrades | works |
| Maps from mg-dangerous-delivery-maps | partial |
| Headless test suite (`./game.sh test`) | works |

## How it plays

You start on foot in the lot, among everybody else and a truck of every model on show, each with somebody selling it. Walk up to a salesperson and press **E** to buy their truck (or have yours brought round), then drive it out of the lot: a road leaves for every route, across open country and out over the water to the route's gate. Drive up to a gate and press **E** to accept the delivery; the load is put on your truck past the barrier, and the route is yours. Nobody gets through a gate on foot. Get the load to the depot at the far end. Every route is a level, and the next level opens once you have delivered on the one below it. Routes are split into stages by checkpoints. Go over the edge and you are put back at the last checkpoint, with some of the load gone.

**The weather belongs to the mountain.** Each route is split into zones, and every couple of minutes each zone rolls its own sky: snow (the road turns white and grip drops to 40% by default), rain (70% grip by default), or gusts of wind that push the truck toward the edge. Everybody in a zone gets the same weather. There is also rock falling off the cliffs, black ice, fallen rock blocking a lane, roadworks closing one, loose gravel that shakes the load, and cars coming down the other lane (keep right). Hairpins have a rail round the outside and a sign before them; the danger is the speed you bring into one. Each route is cut into a mountain of its own, which climbs behind the cliffs and falls away to a lake under the drop, and the snow lies on it wherever it is snowing on the road.

**Pay** starts from the route's pay, goes up with its level and with the truck you drive (harder trucks pay more), and goes up again for every kind of bad weather and every rockfall you actually drove through. It is scaled by how much of the load arrived, with a bonus for a run with no falls and no skips. The HUD shows what the trip pays right now.

**The players vote for the mountain.** A server is on one mountain (a map) at a time. Every 15 minutes by default a ballot opens for the next one, and the change waits until everybody on the road has reached the depot (three minutes at most). Type `!nominate low_country` to put a mountain on the next ballot, `!rtv` to ask for a vote now, and `!vote 2` (or press the number) to vote. A change sends every truck back to the lot.

| Mountain | Id | What it is |
| --- | --- | --- |
| The whole range | `range` | Every original route (six) |
| Low Country | `low_country` | The first three levels, four routes |
| High Country | `high_country` | The last three levels |
| The Long Haul | `long_haul` | Every original route, far apart across open country, with long roads between |
| Fork, Boreas, Southside | `gm_fork`, `gm_boreas`, `rp_southside` | One road each, generated from community maps (see below). They come from the separate map pack `mg-dangerous-delivery-maps`, which a server mounts. This repository's `packs/community-maps/` is a staging copy for the tests. |

Fork and Boreas are by Blueberry_pie ([gm_fork](https://steamcommunity.com/sharedfiles/filedetails/?id=326332456), [gm_boreas](https://steamcommunity.com/sharedfiles/filedetails/?id=1572373847)). Southside is by Fishke ([page](https://steamcommunity.com/sharedfiles/filedetails/?id=2010286798)). No licence is stated on those pages. Only the road's shape is used. The maps are credited here, in `licence.json` and in each document's `author`, and each is removed on the author's request (open an issue at https://github.com/zees-games/mg-dangerous-delivery/issues).

**Money buys trucks and upgrades.** Each truck has its own engine, gearbox and weight, so each is quicker or slower off the line, up a climb and to a stop. A truck runs as fast as its engine, the road's slope and the air let it, up to a governor on the flat. Each has three levels of engine, brakes and tyres.

| Truck | Notes |
| --- | --- |
| Box Truck | Free: the one you start with |
| Flatbed | |
| Hauler | |
| Semi | An articulated trailer |
| Bulk Carrier | |

**Every route carries a load.** The load is a share of what the truck can carry, so it is heavier in a bigger truck, and it pays more the harder it is to carry.

| Load | What it does |
| --- | --- |
| Crates | The plain load |
| Timber | Tall, leans in the bends, catches the wind |
| Fuel | Keeps moving in its tank after you stop turning |
| Glass | Every bump costs money |
| Explosives | The hardest to carry |

## Controls

| Key | Action |
| --- | --- |
| **W** / **S** (or arrows) | Accelerate / brake, then reverse once stopped; on foot, walk |
| **A** / **D** | Steer; on foot, step sideways |
| **Space** | Handbrake; on foot, jump |
| **Shift** | Run, on foot |
| **E** | Buy from a salesperson, get in or out of your truck, accept the delivery at a gate |
| **Mouse** | Look round, on foot |
| **F** | Flashlight, on foot or at the wheel (on at the start of a night mountain). A lit beam is seen by everyone who can see you; in the cab it is a lamp on the dash, and the cab view is its eye |
| **R** | Back to the last checkpoint (costs what a fall costs) |
| **T** | Restart the trip |
| **N** | Skip a stage (costs part of the pay) |
| **K** | Solo: nobody sees you, nothing of yours collides, and you see nobody |
| **F5** | Camera: chase, cab or high; on foot, over the shoulder or through the eyes |
| **G** / **Esc** | The lot's panel (trucks, upgrades, routes, and DRIVE TO THE GATE); from a road, back to the lot |
| **O** | Menu: settings (every key above can be rebound), help, and leave. The lot's Settings button opens it too |
| **H** | Help: the rules and every key as you have it bound |
| **Tab** (hold) | Scoreboard |

## Running a server

Console commands:

| Command | |
| --- | --- |
| `dd_status` | What the server is doing |
| `dd_bank` | Everybody's money and deliveries |
| `dd_weather clear\|rain\|snow\|wind\|off` | Force the weather |
| `dd_give <name> <amount>` | Give somebody money |
| `dd_mountain [id]` | List the mountains, or move the server to one now |

The quick switches are cvars: `dd_solo`, `dd_skip`, `dd_rocks` and `dd_collide`. `dd_vote_minutes` is how long a mountain is played before the vote for the next one (0 leaves only `!rtv`), from the next mountain on. Stand-in drivers are the family's shared bot cvars: `bot_quota` (2 by default) is how many drivers the mountain is kept at, and each person who joins replaces a stand-in; `bot_quota_mode` is `fill` (that), `fixed`, `per_player` or `off`. `dd_bots` is a deprecated alias that sets `bot_quota`.

Everything else is a setting, also a `dd_<name>` console variable and a key in a file under `cfg/game/mg-dangerous-delivery/` (`config_trips`, `config_world`, `config_players`; each has a `game.yml`). Put it in `user://cfg/delivery.json`, or set it with a `DD_*` environment variable or a `--dd-*` argument (the later one wins). The ones you are most likely to change:

| Setting | Default | |
| --- | --- | --- |
| `snow_grip`, `rain_grip` | 0.4, 0.7 | Grip on snow and in rain |
| `wind_strength` | 2.6 | Peak side push, m/s² |
| `weather_frequency` | 1.0 | Multiplies every zone's chances; 0 is clear skies |
| `boulders_enabled`, `boulder_chance` | true, 0.7 | Falling rock |
| `ice_grip` | 0.3 | Grip on black ice |
| `fall_cargo_loss` | 0.15 | Load lost per fall |
| `level_pay_step`, `chaos_pay`, `clean_run_bonus` | 0.35, 0.6, 0.25 | The pay formula |
| `allow_solo`, `solo_hidden_from_others` | true, true | Solo mode |
| `trucks_collide` | true | Whether trucks hit each other at all |
| `allow_skip`, `skip_cost_fraction`, `allow_restart` | true, 0.25, true | The buttons |
| `levels_unlock_in_order` | true | Routes open level by level |
| `starting_money` | 0 | |
| `mountain`, `mountain_minutes` | range, 15 | The mountain a server starts on, and how long each one is played before the vote |

The mountain vote itself (how many options, how votes are counted, rock the vote, nominations) is gs-vote's settings: put them in `user://cfg/delivery_vote.json` or under `metadata: mountain_vote:` in `game.yml`. `{"enabled": false}` turns it off.

To change a truck, put its changed keys in `cfg/game/mg-dangerous-delivery/truck/<id>.yml` (a cargo likewise under `cargo/`), or in the workbench (F9), or in `user://cfg/delivery_trucks.json` by id, with the same fields as `game/dd_trucks.gd` (for example `{"hauler": {"price": 5000}}`). A new id adds a new truck.

**Where the money is kept.** By default in one JSON file, `user://delivery_accounts.json`. It can also go in SQLite, PostgreSQL or MySQL, in one table called `delivery_accounts` with money and deliveries as columns (so a web panel can sort by them).

## Making a map

A map (a mountain, on the vote and the **M** list) is one JSON file in `maps/`, or in a map pack's `routes/` beside the routes it needs. It says which routes the world holds and how it is laid out; everything but the id is optional, and a map that says nothing about its layout gets the usual one: the routes west to east, the lot south of them, a road from the lot to every route's gate.

```json
{
	"format": 1, "kind": "map", "id": "my_valley", "name": "My Valley", "author": "you",
	"blurb": "One line for the vote.", "order": 50,
	"routes": ["dd_foothills", "my_pass"],
	"layout": {
		"gap": 300,
		"place": {"my_pass": [900, -200]},
		"lot": [400, 650],
		"clearance": 170,
		"roads": {"my_pass": [[700, 450], [880, 200]]}
	},
	"land": {"hills": 30, "coast": 350}
}
```

`routes` is the route ids the world holds (none: every route loaded). `gap` is the metres between routes laid out west to east, `place` puts a route's start line at an x and z of your choosing (every route still starts facing north), `lot` puts the lot's middle (otherwise it goes under the routes, `clearance` metres south of them), and `roads` lists points a route's road passes through on the way from the lot to its gate. `land` sets the height of the plain's hills and how far its coast reaches from the lot and the roads. A layout that is too tight, off the world or names a route the map does not hold is refused with the reason, and the test suite checks every shipped map builds with every road reaching its gate and none crossing. See [docs/world.md](docs/world.md).

## Writing a route

A route is one JSON file in `routes/`, and every one in the directory is a level on the server's map. It is written the way you would describe a road out loud: a list of segments, each a length, a turn and a climb from where the last one ended:

```json
{
	"format": 1, "kind": "route", "id": "my_pass", "name": "My Pass", "author": "you",
	"blurb": "One line for the lot.", "level": 2, "pay": 400, "width": 7.5,
	"zones": {"top": {"name": "The Top", "snow": 0.8, "rain": 0.0, "wind": 0.3}},
	"segments": [
		{"length": 80},
		{"length": 140, "turn": -35, "climb": 10, "wall": "left"},
		{"length": 95, "turn": 180, "climb": 6, "wall": "right", "zone": "top", "checkpoint": true},
		{"length": 120, "climb": 12, "wall": "none", "zone": "top", "boulders": 2, "width": 6.5}
	]
}
```

Lengths are metres and angles degrees (positive turns right). `climb` is a segment's whole rise. `wall` is the side the cliff is on (`left`, `right`, `both`, `none`); the other side is the drop. `rail` puts a low barrier on a side. `checkpoint` ends a stage at the end of that segment. `boulders` is how many places along it rock can come down. `ice` lays that many patches of black ice (slippery in any weather, drawn as a pale sheet); `debris` that many piles of fallen rock, each blocking one lane; `works` that many roadworks closing one lane for 27 m; `gravel` that many 40 m stretches of loose stone; `traffic` that many cars coming down the other lane, over and over (only on a fairly straight segment at least 80 m long and 6.4 m wide). The route's `cargo` is its load (`crates`, `gravel`, `timber`, `fuel`, `glass`, `explosives`, or one of your own in `user://cfg/delivery_cargo.json`). A bend tighter than a truck can take, or a climb steeper than 18%, is refused with the reason.

The shipped routes are written by `tools/build_routes.py` (`--check` fails if a file is not what it writes).

## Testing

```bash
./game.sh test                  # every script parses, then every suite runs
./game.sh test headless_run     # one suite
tools/drive.sh                  # a bot delivers on every route
```

| Suite | What it covers |
| --- | --- |
| `headless_run` | The game itself: routes, trucks, weather, hazards, pay and the bank |
| `headless_passable` | Every route can be driven through |
| `headless_net` | A server and a client in one process, over the network code |
| `headless_config`, `headless_workbench`, `headless_mapcfg` | Settings, the workbench and per-map config |
| `headless_touch` | Phone controls |
| `headless_workshop` | The workshop (content) flow |
| `dedicated` | A real server: boots, loads the game, runs its commands, and the mountain vote from nomination to the rebuilt world |
| `handling` | How the trucks drive, measured: every truck and every load on the flat and up a climb, stopping, a tanker's slosh, glass on gravel, every route's challenges, signs, oncoming cars, every start line, hairpins in the snow |

[`CLAUDE.md`](CLAUDE.md) has the design decisions and the reasoning behind them.

## Built on

The game vendors these GameSpice addons, each in its own repository: [gs-core](https://github.com/gamespice-platform/core), [gs-input](https://github.com/gamespice-platform/input), [gs-profile](https://github.com/gamespice-platform/profile), [gs-profiler](https://github.com/gamespice-platform/profiler), [gs-lighting](https://github.com/gamespice-platform/lighting), [gs-weather](https://github.com/gamespice-platform/weather), [gs-vehicle](https://github.com/gamespice-platform/vehicle), [gs-player](https://github.com/gamespice-platform/player), [gs-player-controller](https://github.com/gamespice-platform/player-controller), [gs-player-char](https://github.com/gamespice-platform/player-char), [gs-animation](https://github.com/gamespice-platform/animation), [gs-save](https://github.com/gamespice-platform/save), [gs-camera](https://github.com/gamespice-platform/camera), [gs-props](https://github.com/gamespice-platform/props), [gs-ui](https://github.com/gamespice-platform/ui), [gs-settings](https://github.com/gamespice-platform/settings), [gs-menu](https://github.com/gamespice-platform/menu), [gs-console](https://github.com/gamespice-platform/console), [gs-stats](https://github.com/gamespice-platform/stats), [gs-achievements](https://github.com/gamespice-platform/achievements), [gs-platform](https://github.com/gamespice-platform/platform), [gs-user-avatar](https://github.com/gamespice-platform/user-avatar), [gs-user](https://github.com/gamespice-platform/user), [gs-auth](https://github.com/gamespice-platform/auth), [gs-cloud](https://github.com/gamespice-platform/cloud), [gs-moderation](https://github.com/gamespice-platform/moderation), [gs-voice](https://github.com/gamespice-platform/voice), [gs-chat](https://github.com/gamespice-platform/chat), [gs-game](https://github.com/gamespice-platform/game), [gs-workbench](https://github.com/gamespice-platform/workbench), [gs-server](https://github.com/gamespice-platform/server), [gs-net](https://github.com/gamespice-platform/net), [gs-sim](https://github.com/gamespice-platform/sim), [gs-audio](https://github.com/gamespice-platform/audio), [gs-fx](https://github.com/gamespice-platform/fx), [gs-vote](https://github.com/gamespice-platform/vote), [gs-map](https://github.com/gamespice-platform/map), [gs-bot](https://github.com/gamespice-platform/bot), [gs-spawn](https://github.com/gamespice-platform/spawn), [gs-team](https://github.com/gamespice-platform/team), [gs-flashlight](https://github.com/gamespice-platform/flashlight), [gs-bot-record](https://github.com/gamespice-platform/bot-record), [gs-combat](https://github.com/gamespice-platform/combat), [gs-player-class](https://github.com/gamespice-platform/player-class), [gs-server-query](https://github.com/gamespice-platform/server-query), [gs-spectate](https://github.com/gamespice-platform/spectate), [gs-sql](https://github.com/gamespice-platform/sql), [gs-weapon](https://github.com/gamespice-platform/weapon), [gs-loadout](https://github.com/gamespice-platform/loadout); and the shared packs [natural-disasters](https://github.com/zees-games/natural-disasters). The addon list is the manifest that [gs-bootstrap](https://github.com/gamespice-platform/bootstrap) reads to link them in.

## More from Zee's Games

These games all run on the same GameSpice addons, so they are the best place to see what the platform can do.

| Game | What it is | Source |
| --- | --- | --- |
| [Fatal Contact](https://zeesgames.com/fatal-contact) | Fast first-person deathmatch with GunGame and classic Surf Deathmatch maps. | [game-fatal-contact](https://github.com/zees-games/game-fatal-contact) |
| [Airdrift](https://zeesgames.com/airdrift) | Bunny hop and surf timer runs with Source-style movement and leaderboards. | [game-airdrift](https://github.com/zees-games/game-airdrift) |
| [Playlot](https://zeesgames.com/playlot) | A physics sandbox: spawn props, NPCs and weapons and build whatever you like. | [game-playlot](https://github.com/zees-games/game-playlot) |
| [Hungario](https://zeesgames.com/hungario) | Steer a hungry monster, eat to grow and outlast everyone else. | [game-hungario](https://github.com/zees-games/game-hungario) |
| [Buses From Hell](https://zeesgames.com/buses-from-hell) | Survive one or more crazy bus drivers trying to run you over. | [mg-buses-from-hell](https://github.com/zees-games/mg-buses-from-hell) |
| [Smash Copter](https://zeesgames.com/smash-copter) | Stay on wobbly platforms while a cannon rains props down on you. | [mg-smash-copter](https://github.com/zees-games/mg-smash-copter) |
| [Zombie Zone](https://zeesgames.com/zombie-zone) | Co-op zombie survival: escape through the city or survive waves. | [game-zombie-zone](https://github.com/zees-games/game-zombie-zone) |
| [Hide n Seek](https://zeesgames.com/hide-n-seek) | Hide as yourself; every hider caught joins the hunt. | [game-hide-n-seek](https://github.com/zees-games/game-hide-n-seek) |
| [Prop Hunt](https://zeesgames.com/prop-hunt) | Disguise as furniture and keep still while blindfolded hunters search. | [game-prop-hunt](https://github.com/zees-games/game-prop-hunt) |
| [Murder Mystery](https://zeesgames.com/murder-mystery) | Everybody looks the same. One of them has a knife. | [game-murder-mystery](https://github.com/zees-games/game-murder-mystery) |
| [Deathrun](https://zeesgames.com/deathrun) | Run a trap-filled course while the activators press every button they have. | [game-deathrun](https://github.com/zees-games/game-deathrun) |
| [Wipeout](https://zeesgames.com/wipeout) | Obstacle courses over water: sweeper arms, big balls and a fight at the finish. | [mg-wipeout](https://github.com/zees-games/mg-wipeout) |
| [Look At Me](https://zeesgames.com/look-at-me) | Two dark houses, fifty levels, and witches walking every room. | [mg-look-at-me](https://github.com/zees-games/mg-look-at-me) |

Every game, its maps and its servers: [zeesgames.com](https://zeesgames.com).

## Documentation

- [`docs/comment-notes.md`](docs/comment-notes.md): The longer reasoning that used to sit above code in the files below, kept here when the comment was cut to its summary.
- [`docs/design.md`](docs/design.md): a player in a truck is their truck; routes as levels in one world; hairpins; the drivetrain (no top-speed ceiling); loads; challenges and oncoming...
- [`docs/history.md`](docs/history.md): bugs worth recognising again.
- [`docs/netcode.md`](docs/netcode.md): nothing predicted; the four-byte drive; bodies in snapshots, the rest as JSON; HELLO and client-side weather; ACTs; names; the operator surface.
- [`docs/not-yet.md`](docs/not-yet.md): what the game does not do yet (Workshop map limits).
- [`docs/soak.md`](docs/soak.md): the bot soak: ./game.sh soak, what it measures and what it cannot see.
- [`docs/terrain.md`](docs/terrain.md): the road's mesh and trimesh, and the mountain: the heightfield, the band and why 8 m, cliff tops, drop strips, snow, what is left.
- [`docs/testing.md`](docs/testing.md): the four suites, the tools (loudness among them), rules, the delivered-pack check.
- [`docs/world.md`](docs/world.md): the lot as a place; people on foot, walked on their own machine and checked by the world; the camera on foot.

## Status

- This game is still a big work in progress and in development. A lot of it works, but it is not ready for general release or use yet.
- [GameSpice](https://gamespice.net) and the games together are now over 1.5 million lines of code as a whole. There is a lot to it, and that is a big part of why things take time.
- It is developed by one person right now, [gamemann](https://github.com/gamemann).
- Expect rough edges, crashes and breaking changes.
- Report problems on the [issue tracker](https://github.com/zees-games/mg-dangerous-delivery/issues).

## Credits

| Asset | Author / source | License | Where |
| --- | --- | --- | --- |
| Trucks, oncoming cars, cones | Kenney, Car Kit; all five trucks modified in Blender (`art-src/<truck>/`) | CC0 | `assets/kenney/`, `assets/models/CREDITS.md` |
| Roadworks barrier | Kenney, City Kit (Roads) | CC0 | `assets/kenney/` |
| Pines, rocks | Kenney, Nature Kit | CC0 | `assets/kenney/` |
| Cliff rock surface | [Cliff Side](https://polyhaven.com/a/cliff_side) by James Ray Cock, Jenelle van Heerden and Dario Barresi, Poly Haven, greyed | CC0 | `assets/polyhaven/` |
| Asphalt | [Asphalt 02](https://polyhaven.com/a/asphalt_02) by Rob Tuytel, Poly Haven | CC0 | `assets/polyhaven/` |
| Gravel | [Gravel Road](https://polyhaven.com/a/gravel_road) by Amal Kumar, Poly Haven | CC0 | `assets/polyhaven/` |
| Weather ambience | Generated by gs-audio | CC0 | `addons/gs_audio/stock/CREDITS.md` |
| Lot toys | [gs-props](https://github.com/gamespice-platform/props), drawn in code; sounds by Kenney | CC0 | `addons/gs_props/toys/sounds/CREDITS.md` |
| Everything else | Drawn in code | none | in code |
| Godot logo (boot splash) | Andrea Calabro, [godotengine.org/press](https://godotengine.org/press/) | CC BY 4.0 | `branding/splash.png` |

If you made one of these assets and want it removed, open an issue.

## License

MIT. See [LICENSE](LICENSE). The Kenney art and the Poly Haven textures are CC0, which is public domain.
