# Survival loop: Subnautica in space

Branch `claude/space-survival`. The habitat sim (`scripts/sim/`) already owned the station's air, power, food and water.
This pass makes the *outside* a place you live in: you float out of the airlock in a suit, and every trip is a bet
between what you can carry, what the ring holds, and how much air you have left.

## The loop

1. **Inside**: keep the station alive (O2, CO2, power, food, water; unchanged sim). Craft at the fabricator/refinery.
2. **Suit up** at the airlock. The lock cycle fills the suit from the *station*: 0.5 station O2 per suit O2 unit and
   0.08 station power per propellant unit (`suit_refill`). A low station means a partly filled suit. Up to 2 oxygen
   and 2 propellant canisters from the stores ride along.
3. **Fly** (full 6DOF, inertia): shallows -> mid ring -> the deep. Oxygen drains the whole time outside.
4. **Gather**: cut rocks and wrecks into cargo (limited slots), tap floating O2 caches, scan wrecks for blueprint
   fragments.
5. **Come home** before the margin runs out: dock (G) deposits cargo into the stores through the existing `mine` sim
   action. Unused canisters go back to the stores.
6. **Craft** upgrades from what you found (and from blueprints you scanned), which push the safe radius outward.
7. Storms and the deep punish greed. Blackout (O2 gone, or suit breach) wakes you in the airlock **without your cargo**
   and loses the carried canisters.

## Controls (EVA)

| Input | Action |
|---|---|
| Mouse | look (pitch/yaw, direct) |
| W / S, A / D | thrust forward/back, strafe |
| Space / Ctrl | up / down |
| Q / E | roll |
| Shift | boost (x2.4 thrust, 3x propellant) |
| X | brake (strong damping, costs a little propellant) |
| LMB or F (hold) | cut the target in the crosshair |
| RMB or Z (hold) | scan a wreck for a blueprint fragment |
| R / T | oxygen canister / propellant canister |
| G | dock (within 26 m of the airlock) |
| V | toggle first / third person |
| F9 | debug toggle |

Gamepad: left stick thrust, right stick look, A/B up/down, RT cut, LT or X scan, RB boost, LB brake, Y dock,
D-pad up/down canisters (written, unverified on hardware).

## Movement model (`scripts/eva/eva.gd`)

Thrust is local-axis acceleration (9 m/s2, cap 13 m/s, boost x2.4). Damping: tiny always (0.12/s), more when no
thrust key is held (+0.35/s: gentle auto-damping, a drift takes ~10 s to stop), strong with brake. Attitude is direct
mouse look plus smoothed roll. With propellant at zero the pack falls back to reserve cold gas (20% thrust, 45% top
speed) so you can always crawl home (and pay for it in oxygen). The station hull (drum, wheel torus, solar wings) and
rocks are solid; hitting anything faster than 5 m/s damages the suit.

## Survival meters

* **Suit O2** (base 100, about 200 s): drains 0.5/s, x1.0/1.15/1.45 by zone, +25% while thrusting, x1.6 with a damaged suit
  (integrity < 50). Warning at 25%. A **return margin** readout shows seconds of air left after a straight-line trip
  home, and a "TURN BACK" warning fires when it goes negative.
* **Propellant** (base 100): burns only while thrusting. Refills only at the airlock or from canisters.
* **Suit integrity**: impacts and collisions. Zero = suit breach = blackout.
* **Hypoxia**: at 0 O2 you have 6 s of darkening vision to pop a canister (R) before blacking out.
* **Station** meters (O2, power, food, water, hull, shield) are the existing Sim. EVA is a real cost on them
  (suit refill) and the station keeps running while you are out.
* **Blackout**: `blackout` sim action: -15 crew health, log line, `stats.blackouts`. Cargo and carried canisters lost.

## The ring (`scripts/eva/debris_field.gd`, `data/eva.json`)

Zones by distance from the station (all numbers in `data/eva.json`):

| Zone | Range | O2 | What is there |
|---|---|---|---|
| The Shallows | 0-320 m | x1.0 | ice, iron, silicate, plain hull wrecks. Safe. |
| The Mid Ring | 320-650 m | x1.15 | carbon, control-bay wrecks, comet fragments, light dust, derelict satellite (a blueprint) |
| The Deep | 650 m+ | x1.45 | comet cores, control bays, **sealed vaults** (circuits, exotic crystal, need the plasma cutter), constant fast dust, flickering beacon distance |

* 12 O2 caches float through the field (one near the start): +40 O2, any overflow is bottled as a canister.
* The beacon (AIRLOCK marker, edge arrow, distance) degrades with distance: the readout jitters and drops out in the deep.
* Rocks, wrecks and caches are deterministic from a seed, so co-op players see the same field. A removed chunk is
  broadcast via `Net.send_note({"eva_gone"})`; scanned wrecks live in `Sim.state()["scanned"]` and sync with the Sim.

## Scanner and blueprints

Each wreck carries one blueprint (`bp`), chosen when the field is built: tier follows the zone (shallows tier 1, mid
tier <= 2, deep tier <= 3). Recipes opt in with `"bp": {"tier": N, "fragments": M}` in `data/recipes.json` and start
`known:false`. Holding the scan key on a wreck within 50 m for 3 s sends the sim action `scan {wreck, bp}`:
the host records the wreck index (each wreck only once, for all crew), adds a fragment, and learns the recipe when it has
M fragments. HUD: `BLUEPRINT SIGNAL` on unscanned wrecks, fragment progress text after a scan.

## Crafting progression (`data/recipes.json`, `data/eva.json -> upgrades`)

Upgrades are items in the stores; the suit reads them from `Sim.state()["res"]` at suit-up, so they sync in co-op for
free. No code per upgrade: edit the JSON.

| Item | Source | Effect |
|---|---|---|
| Oxygen / Propellant Canister | known from the start | +45 O2 / +50 propellant, carry 2 each |
| Mining Laser (existing) | known | cutter x1.4 speed, opens control bays and comet fragments |
| Cargo Pouch | blueprint tier 1 | +6 cargo slots |
| Reinforced Suit Tank | blueprint tier 1 (2 frags) | +50 O2 |
| Ion Thruster Pack | blueprint tier 1 (2 frags) | +30% thrust, +25% speed, +40 propellant |
| Plasma Cutter | blueprint tier 2 | cutter x1.8, +8 m reach, opens sealed vaults |
| Deep-Dive Suit Tank | blueprint tier 2 (3 frags) | +100 O2 |
| Twin-Ion Thruster Pack | blueprint tier 3 (3 frags) | +35% thrust, +25% speed, +60 propellant |

The habitat modules (hydroponics bay, electrolysis O2 generator, shield generator, comms array) already exist in
`data/modules.json` and are built from the station computer; exotic crystal and circuits from the deep feed them
(shield capacitors, navigation core).

## Hazards

* **Micrometeoroid storm** (existing sim event): the sim damages the station hull/shield as before. In EVA the HUD
  shows a countdown from the warning, then fast pebbles with red incoming markers rain on the player (3-9+ suit damage
  each). Get to the airlock; docking ends exposure.
* **Ring debris shower**: lighter version with the same markers.
* **The deep**: constant fast dust, the highest oxygen burn, and a beacon you cannot trust.
* **Collisions** at speed.

## Co-op

Host-authoritative Sim stays the single source of truth. New sim actions (`scan`, `suit_refill`, `suit_take`, `suit_give`,
`blackout`, `eva_flag`) go through `Sim.request`, so clients forward them to the host. Remote players in EVA render as
the suit (`EvaPod` visual, same pose flag `e`). Known gap: a client's `suit_refill`/canisters are not booked (the client
gets a free full suit; the host books nothing) until the request result is awaited.

## Tests

`harness/survival_test.sh` (`tests/survival_test.gd`): pure-sim blueprint/crafting/refill/blackout/save-load, then in
a real habitat session: suit-up costs station O2, thrust/inertia/damping/boost/brake/6DOF, O2 drain, cutter harvest,
tool gating, O2 cache, scanner, upgrade stats, canisters, storm projectiles and suit damage, blackout respawn at the
airlock with cargo lost. `harness/eva_test.sh` and `eva_integration_test.sh` cover the full dive/dock round trip.

## What is left

Persistence of suit upgrades is via stores (saved with the Sim). No audio for EVA (breathing, alarm). Gamepad untested on
hardware. A tether line mesh, an airlock-side suit rack visual, deeper "scary" set pieces (a derelict that answers), and a
second ring zone beyond the deep are open ideas.
