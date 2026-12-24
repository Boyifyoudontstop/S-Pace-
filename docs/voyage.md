# The Voyage Home

The plan for S-Pace-. It replaces the station game as the main mode (the station and the rocket flight stay reachable
for reference until the user says otherwise). This file is the contract: read all of it before writing code.

## What the user decided (2026-12-24)
- You wake in a tiny capsule with barely any life support, at the far edge of the solar system.
- You modify the capsule and build **fixed habs** in space. The capsule is the small ship you fly between things.
- You travel the solar system **back to Earth**, resupplying and learning along the way.
- You unlock things by **experimenting**, never by scanning wrecks for blueprints.
- Out there: vacuum animals, leftover 1950s machines, a few big frightening creatures, and long empty stretches.
- Tone: **wonder with real fear.** Mostly beautiful and quiet. Predators are rare, belong to certain places and are
  announced by signs you learn to read. You avoid, distract or outsmart them. There is never a gun.
- Co-op: everyone wakes alone in their own failing capsule, finds the others by radio, and docks to join. Solo is the
  same start with one capsule. Steam co-op must keep working.
- 1950s atomic-age look: chrome, teal, cream, cherry, Googie curves, starbursts, bakelite, dials, a fussy cheerful computer.

## What makes it its own game
1. **The Sun is the difficulty curve.** Far out it is a bright star: solar cells are useless and everything freezes, so you
   live on warmth. Each stop is nearer, brighter and hotter. By the end the problem has turned inside out: too much
   light, too much heat, radiation. Habs and capsule must be rethought at every stop. (`sun` in regions.json.)
2. **You leave.** Each stop is a place you settle, understand and then sail away from. What fits in the capsule comes along;
   habs stay behind. Packing (mass against propellant) is a real decision.
3. **You learn how things work.** Watching animals and machines gives *observations*. Observations and materials
   go on the bench together, and a sound idea becomes an invention. Two players can solve the same problem differently.
4. **Seamless and physical.** No menus for places: hab rooms are real rooms in the same space, with real air. A hatch
   left open empties the room. Everything floats.

### Not in this game (too close to Subnautica or other games)
Blueprint fragments or scanner tool, a wrist PDA with a voice, depth or pressure tiers, a wall fabricator that prints items
from a tree menu, infection plots, giant roaming map-edge monsters, seabases with glass corridors, a mini-sub/mech-suit
vehicle ladder, oxygen plants or bubbles to breathe from, survival knife, stasis or gravity guns. Don't copy names,
creatures, sounds or story beats from any existing game.

## The route
| id | Stop | Light | Character |
|---|---|---|---|
| triton | Neptune, off Triton | 0.02 | The start. Blue-black, nitrogen geysers, frost. Cold is the enemy. |
| miranda | Uranus, Miranda's cliffs | 0.05 | A shattered moon, vast ice cliffs, green light, echoes. |
| saturn | Saturn, inside the ring | 0.12 | Rivers of ice boulders, herds, long shadows. |
| jupiter | Jupiter, between Io and Europa | 0.3 | Radiation belts, lightning, auroras, heavy machines. |
| ceres | The Belt, Ceres | 0.55 | Abandoned mining country, dust, dead stations. |
| mars | Mars, Phobos | 0.8 | Red light, old supply dumps, a radio that answers. |
| earth | Earth | 1.0 | Arrival and ending. |

Legs between stops are played inside the capsule: days pass quickly, supplies run down, and one or two things happen.

## Architecture
Everything new is under `scripts/voyage/` and `data/voyage/`. `Voyage` (autoload, `scripts/voyage/voyage.gd`) owns one JSON-safe
state Dictionary, runs on the host at 4 Hz, and is the only thing that changes shared state. `world.gd` is the scene.

**System** (rules, no nodes): `extends RefCounted`, in your folder as `system.gd`. Listed in `voyage.gd` SYSTEMS and loaded if the file exists.
- `func new_state(s: Dictionary) -> Dictionary` : your part, kept at `s["sys"][<name>]`.
- `func tick(s: Dictionary, dt: float, out: Array) -> void`
- `func act(s: Dictionary, action: String, args: Dictionary, who: String, out: Array) -> Dictionary` : returns `{"ok": bool, "msg": String, ...}`.
  Called for actions named `<name>.<action>`, from `Voyage.request("habs.place", {...})`.
- `func region_changed(s: Dictionary, region: String, out: Array) -> void`
- Append `{"type": "...", ...}` to `out` to tell the views (`Voyage.event` signal). `{"type":"log","who":"COMPUTER","text":"..."}` is a spoken line.
- After a load every number is a float and every dictionary key a String: write `int(x)` where you need a whole number, and never use number keys.
- Randomness only through `Voyage.roll(s, salt) -> float` (0..1), so state stays reproducible and syncable.

**View** (nodes, no shared state): `extends Node3D`, in your folder as `view.gd`. Listed in `world.gd` VIEWS and loaded if the file exists.
- `func setup(world: Node3D) -> void`, `func load_region(def: Dictionary, seed_: int) -> void` (free what you built before), `func update(delta: float) -> void`.
- Views read `Voyage.s` and call `Voyage.request`. They never write to `Voyage.s`.

**Shared state** `Voyage.s`: `version, seed, time (seconds), region, leg ({} or a leg under way), crew {id: {health, name, alive}}, res {id: amount} (the
capsule's hold), obs [ids], known [ids], flags {}, sys {}`. Helpers in voyage.gd: `add_res, has_res, spend(costs)->bool, observe(id), learn(id), flag(id)`.
Every resource, observation and invention id is listed in `data/voyage/*.json`; use the ids there, and add new ones in your own data file.

**World** `world.gd`: `player`, `capsule`, `region` (def), `sun_dir`, `sun` (0..1), and
- `pressurised(pos: Vector3) -> bool` : asks every view with `func pressurised(pos) -> bool`.
- `noise(pos: Vector3, loudness: float, kind: String)` : emits `noise_made`. Engines, cutters and collisions call it; life and machines listen.
- `lights() -> Array` : nodes in group `"beacon"` (lamps that things can see). `say(text)` : a line on the HUD.
- A region is a bubble of about 4 km. No floating origin is needed. The origin (0,0,0) is where the capsule starts. Keep 60 m round it clear.

**Groups** (how parts meet without knowing each other):
- `"interact"`: `func prompt(player) -> String` ("" = nothing now) and `func interact(player) -> void`; optional `interact_range` (default 3.5).
- `"cuttable"`: `func cut(player, amount: float) -> void`. `"grabbable"`: a Node3D or RigidBody3D the player can hold and throw; optional `func grabbed(player)`, `func released(player, velocity)`.
- `"observable"`: `obs_id: String`, `func watch(player, delta) -> void`. Looking at one steadily for some seconds, from close enough, calls `Voyage.request("invent.observe", {"id": obs_id})`.
- `"radio"`: `radio_name: String`, `func radio_strength(from: Vector3) -> float`.
- `"solid_static"`: collision on layer 1. Moving things use layer 2, the player layer 3, the capsule layer 4.

**Player** `world.player`: `global_position`, `velocity`, `suit {air, heat, charge, seal}` each 0..100, `held` (Node or null), `aboard` (bool: sitting in the capsule),
`hurt(amount: float, cause: String)`, `push(impulse: Vector3)`.
**Capsule** `world.capsule`: `global_position`, `velocity`, `interior_basis`, `board(player)`, `leave(player)`, `pressurised(pos)`, `lamp_on`, `engine_on`.

### Who owns what (never edit outside your row; ask for a change in your report instead)
| Part | Folder and data | Covers |
|---|---|---|
| core | `core/`, `data/voyage/regions.json, supplies.json`, `voyage.gd`, `world.gd` | clock, air/warmth/water/food/power, sunlight, legs and packing, save and load, start and arrival, title screen entry |
| capsule | `capsule/` | the capsule outside and in, its cockpit, flying it, docking ports, failing life support you repair by hand, fitted upgrades |
| player | `player/`, `data/voyage/suit.json` | moving in zero-g with hands and a small thruster, suit, grab and throw, cutter, lamp, looking |
| habs | `habs/`, `data/voyage/habs.json` | building fixed habs from frames and skins, real rooms, hatches and air, heat, power, what stands inside |
| regions | `regions/`, `data/voyage/scenery.json, materials.json` | sky, planets, sun, terrain and set pieces of all stops, wrecks, materials to collect |
| life | `life/`, `data/voyage/life.json` | vacuum animals, herds, habits, the few predators and their signs |
| machines | `machines/`, `data/voyage/machines.json` | forgotten 1950s robots and automatic stations, and their logic |
| invent | `invent/`, `data/voyage/inventions.json, observations.json` | observations, bench, experiments, notebook |
| later | `coop/`, `ui/`, `audio/` | co-op sync, HUD and chart, sound and music, whole-game review |

### Rules
- Typed GDScript, `preload` consts, no `class_name`. Meshes, materials and sounds are made in code; no asset files.
- Reuse the look: `scripts/habitat/hab_theme.gd` (materials), `hab_build.gd` (mesh helpers), `shaders/`.
- 60 fps on a mid-range PC: share meshes and materials, use MultiMesh for many of one thing, no per-frame allocations in loops.
- Keys already taken: mouse look, WASD, Space/Ctrl up/down, Q/E roll, F interact, LMB use tool, RMB grab, L lamp, B build, N notebook, Tab chart, Esc.
- Your test: `tests/voyage/<part>_test.gd` (`extends SceneTree`), printing `PASS name` / `FAIL name` lines and `HARNESS_RESULT PASS fails=0`. Run it with `bash harness/voyage_test.sh <part>`.
- Pictures: `tests/voyage/<part>_shots.gd`, run with `bash harness/voyage_shots.sh <part>`. Look at them and improve the work.
