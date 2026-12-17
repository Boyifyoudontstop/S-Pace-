# Station Tomorrow: Habitat Design

Pivot of "Tomorrow's Future" into a story-driven survival game. Same 1950s atomic-age look
(chrome, teal/cream/cherry, Googie starbursts) and the same feeling: awe and wonder at the universe.
Tone: hopeful, wondrous, lonely. Nothing here is grim; the universe is enormous and beautiful, and you are small and capable.

## Premise
You wake as the last crew member aboard **Station Tomorrow**, a 1950s-style wheel-and-spire orbital habitat
circling a small moon inside the ring plane of the giant **Saturnia**. The station was built as a showpiece of
the future and then forgotten. Life support is failing, the radio transmitter is dead, and the rest of the crew
is gone (their fate is told through logs). The station's computer voice is cheerful and fussy, a mid-century
"electronic brain". Outside the window: pearl bands, the ring edge-on like a silver blade, and a million
glittering ice grains.

Everything you need is in the ring: ice, ore, carbon, silicate, the wrecks of earlier expeditions. Nothing is
handed to you. You work out what to make.

## Acts
| Act | Name | Goal | Ends when |
|---|---|---|---|
| 1 | Cold Start | Stabilise O2, CO2 and power. First mining runs, first crafts, first garden. | Hydroponics built, 2+ crafts, 4+ minutes. Ring crossing begins. |
| 2 | The Ring | Mine the ring and wrecks, raise shields, survive storms and showers. | Comms array built. |
| 3 | Signal | Answer the signal; salvage a Navigation Core blueprint; fabricate it. | Navigation Core in hand. |
| 4 | Tomorrow | Choose an ending. | Player picks. |

Story delivery: station-computer announcements, personal log lines, radio static that resolves into a
signal, recovered recorder logs from wrecks (Captain Hale's "We heard something sing"), and discoveries in the
debris field (a derelict, the four-note signal). Beats are data-driven (`data/story.json`).

Endings (act 4 choice after the Navigation Core is installed):
- **Home**: lay in a return course to Earth, carrying what you learned.
- **Signal**: follow the coordinates beyond Saturnia toward whatever is patient and bright out there.

## Core loop
1. **Survive**: watch O2, CO2, power, food, water, hull, heat.
2. **Gather**: EVA or pod trips into the ring to mine ice, ore, carbon, silicate; salvage wrecks and comets.
   Each trip costs suit O2 from the station supply. Better tools (mining laser) raise yield and unlock rare debris.
3. **Process and craft**: refinery smelts and melts; fabricator makes parts. Experiment freely to find new recipes.
4. **Build and upgrade modules**: more power, more air, a garden, shields, the comms array.
5. **Push the story**: modules and discoveries unlock beats, which unlock acts.

Pressure comes from decay (the starting plant is damaged, O2 is 22 percent), eclipses, and random events. The player
should always feel they can win with a clever plan, never that they are doomed.

## Systems
All numbers live in `data/*.json`; code is in `scripts/sim/`.

### Resources
Life: `o2`, `co2`, `power` (battery), `food`, `water`. Materials: `ice`, `iron_ore`, `carbon`, `silicate`,
`scrap`, `salvage`, `metal`, `glass`, `circuits`, `exotic_crystal`, `plant_fibre`, `fuel_cell`.
Capacities are a base plus module bonuses (battery, storage tanks).
Per crew per second: O2 0.05, CO2 +0.04, food 0.004, water 0.006. Power budget: sum of generation vs draw;
battery covers deficit; at 0 battery everything runs at gen/demand. Eclipse: 25 percent of a 30 minute orbit
(solar = 0). Temperature drifts to -40 without power and is warmed by power use.

### Crew vitals
Health 0..100. O2 zero (2/s), CO2 over 80 (1.5/s) or over 50 (0.3/s), starvation, dehydration, cold or heat,
and radiation drain health; health regenerates when all is well. All crew dead = failure state with a cause
(suffocation, CO2 poisoning, radiation, hull failure...). Hull 0 is also failure.

### Modules (`modules.json`)
Solar Array, Atomic Pile (reactor, burns fuel cells), Battery Bank, CO2 Scrubber, Electrolysis Plant (water to O2),
Hydroponics Lab, Storage Tanks, Refinery, Fabricator, Shield Generator, Comms Array. Each has cost, power draw or
generation, max level, and prerequisites (tech tree through `requires`). Upgrades multiply cost. Modules have a
condition 0..1 (damage from surges) that scales efficiency; repair costs metal. The start station has a half-dead
solar array, scrubber and electrolysis plant.

### Hydroponics
Plots (4 per lab level). Crops: algae (fast, O2 heavy), lettuce, atomic potato (slow, big food). Four growth
stages (seedling, vegetative, mature, ready) with rising O2 output and CO2 uptake; water and lab power are needed
or plants wilt and die after 5 minutes. Harvest ready plots for food and plant fibre.

### Mining
Per debris type (`debris.json`): yield ranges, rare drops, EVA O2 cost, and tool requirement. Mining laser gives
+35 percent yield and unlocks wrecks and comets. A ring shower doubles yields; a derelict sighting improves salvage
rare drops. Wreck salvage counts toward story beats.

### Crafting and "player invents"
Recipes are data (`recipes.json`): inputs, outputs, station (hand, refinery, fabricator), time. Known recipes are
the starter set; others are hidden. **Experiments**: pick two to four different items from the inventory and
combine them. Hidden combinations discover a recipe (and give a prototype); misses give slag and a "close" hint if
an ingredient belongs to a real combo. Every attempt is written to the **blueprint journal**. Story also unlocks
recipes (Captain Hale's recorder, the decoded signal). Some inventions have systemic effects: hull plating
repairs, shield capacitors raise shield max, fuel cells feed the reactor.

### Shields and hull
Shield generator: bubble with capacity (40 per level) and recharge (2/s per level), drawing 4 power per level.
Impacts hit the shield first; if it breaks there is a 10 s cooldown. Leaked damage reduces hull, scaled by armour.
Shields also halve radiation. Below 25 percent hull the station leaks O2.

### Events (`events.json`)
Director picks weighted random events after a grace period, every few minutes, scaled by act (hazards get more
likely later) and difficulty. Each event is telegraphed (warning with lead time), then active, then resolved.

| Event | Warning | Effect | Counterplay |
|---|---|---|---|
| Micrometeoroid storm | 60 s | Impacts on shield or hull | Shields up, brace in core |
| Solar flare | 90 s | Radiation; solar output x2 | Brace (90 percent less), shields (50 percent) |
| Hull breach | 12 s | O2 leak, hull loss if ignored | Patch breach (3 metal) |
| Power surge | 20 s | Lose battery, module damage | Throw breaker during warning |
| Ring debris shower | 120 s | Light impacts; mining x2 | Shields; exploit by mining |
| Derelict sighting | 30 s | A wreck drifts past; salvage bonus | Opportunity, one time |
| Mysterious signal | 10 s | Four notes; story flag | Forced by act 3 start |

### Story manager
Beats fire once from conditions: flags, time, time in act, resource thresholds, module built, stat counters, event
resolved, recipe known. Effects: log lines, set flags, give resources, unlock a recipe, change act, trigger an
event, set an ending.

## Co-op
Host-authoritative: one `Sim` runs on the host (`is_authority`). Clients call `Sim.request(action, args, who)`
which Net forwards to the host; the host applies it via `SimCore.do_action` and broadcasts `Sim.get_net_state()`
(a plain Dictionary: JSON safe). Clients call `apply_net_state` and render. Crew are keyed by peer id; O2 and food
use scale with living crew; radiation shelter is per player. The station is shared: one resource pool, any player
can build, mine, craft and repair. Randomness is `hash(seed, counter)`, so there is no generator state to sync.

## Code map
`scripts/sim/`: `sim_data` (JSON loader), `station_state` (state and helpers), `life_support`, `hydroponics`,
`shields`, `mining`, `crafting`, `event_director`, `story_manager`, `sim_core` (orchestrator, actions),
`sim` (autoload `Sim`, fixed 4 Hz tick, signals). Tests: `tests/sim_test.gd`, run `bash harness/sim_test.sh`.

## Not built yet (next rounds)
3D habitat interior and exterior, EVA flight and mining visuals, HUD panels and the crafting UI, audio for alarms
and the computer voice, Net wiring of `request` and state broadcast, difficulty menu, save slots on disk.
