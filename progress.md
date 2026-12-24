# Progress

## State
Playable vertical slice: title card -> pad -> liftoff -> atmosphere fade -> space -> ringed gas giant ("Saturnia"), moon,
procedural nebula/galaxies/sun-starburst sky, procedural ambient audio, milestone captions, floating origin.
Smoke test passes headless (reaches 160 km, 9 km/s cruise, origin shifts). 13 screenshots in capture set.

## Decisions
- Scale: planet R=60 km, atmosphere 10 km, giant R=90 km at ~650 km, cruise 700 m/s (SHIFT = x14 "cruise").
- Hybrid flight model: physical (gravity/drag/thrust) in atmosphere, velocity-assist "newtonian-lite" in space, so quiet drifting is easy.
- Rocket starts nose-up on the pad; camera low-angle hero shot clamped above ground.
- Sun is in the sky shader (disc, 8/16 ray starburst, corona) + DirectionalLight, low golden angle at launch.
- No volumetric fog (risk/perf); aerial fog + atmosphere shell + sky shader instead.
- Multiplayer: Net autoload ported from CHAZM/Beach (Steam via GodotSteam singleton lookup, friends-only lobby, SteamMultiplayerPeer server_relay, ENet LAN/IP fallback; app id 480). Poses: unreliable-ordered ch.1 at 20 Hz, carrying origin_abs (float64) + local pos so remote ships land correctly across floating-origin shifts. Each player gets a pad slot (slot_z) along the deck; remote ships are smoothed with dead reckoning; name tags + faint edge markers in net_overlay.gd. Lobby UI (host Steam / invite / host LAN / join IP) is on the title card. `harness/net_test.sh` = two-instance ENet test (client crosses an origin shift, host checks absolute error). Real Steam is untested (needs the client). Shared milestone captions not done (Net.send_note exists).

## Backlog
- Ship reads dark in space (chrome reflects black sky): add reflection probe / rim light / emissive trim.
- Landing: soft-landing check, crash feedback, re-launch; pad lights.
- Clouds: lit volume feel, cloud-top shadows; city lights on night side; ring shadows on the giant.
- More wonders: asteroid field, derelict Googie space station, second moon, comet; warp-style cruise FX.
- Gamepad, settings, quality options; audio polish (theremin envelope, engine rumble).

## Polish pass (claude/space-core)
- Fixed: lathe winding (ship was black), camera roll on pad (world-up near ground), sun blowout on gantry (matte legs, fog_disabled additive shaders).
- Reusable visual pieces: shaders/atmosphere.gdshader (analytic scattering, any planet), ring.gdshader + ring.gdshaderinc (luminous gapped rings, planet shadow on rings),
  gasgiant.gdshader (ring shadow on planet, rim scatter), planet.gdshader (city lights), sky.gdshader, scripts/celestial.gd (planet+rings+update_sun),
  scripts/wonders.gd (comet, shooting stars), scripts/dust.gd (streak motes), ambience.swell() (milestone chords), chase_camera.gd (offset chase, idle/C photo orbit).
- Staged sun in game._update_sun: golden pad -> orbital sunrise at limb -> side-lit giant (rings shadow).
- Spaceport (scripts/spaceport.gd) is deprioritised: mesas, Googie skyline exist but won't carry into the habitat game.
- Capture: tests/capture.gd supports --only=01,06 and debug flags --nogiant/--nocloud/--noshell.
- Next: thin blue limb in daylight orbit, ship chrome still dim in deep space, hide HUD in photo mode.

## Merge: claude/space-steam into space-core
- Only conflict: const preloads in game.gd (Wonders + RemoteShips/NetOverlay), kept both. net.gd = steam version.
- Remote ships use ship.gd via spawn_ship, so they get the polished visuals.
- HUD panel hidden while photo orbit blend > 0.5 (chase_camera.gd).
- verify.sh (merge-1, merge-2) and net_test.sh pass. Lobby buttons on title card checked: layout OK (harness/runs/merge-1/shots/00_title.png).

## Habitat pivot (branch claude/space-habitat)
Direction: story survival on "Station Tomorrow", an orbital habitat in Saturnia's ring plane (see docs/design.md).
Done: headless simulation layer in `scripts/sim/` (state, life support, hydroponics, shields, mining, crafting with
experimental discovery, event director, story manager) driven by JSON tables in `data/`. Autoload `Sim` ticks at 4 Hz
and emits UI signals. Tests: `bash harness/sim_test.sh` (27 checks, all pass); `harness/verify.sh --no-shots` still passes.
Decisions: single resource dict; deterministic hash-based RNG (serialisable, co-op safe); 1 sim second = 1 real second
by default (`Sim.time_scale`); `Sim.running` is false until the game scene starts it (`Sim.new_game()` also starts).
Next: 3D habitat interior/exterior, EVA and mining visuals, HUD and crafting UI, Net sync of `Sim.request` and `get_net_state`.

## Habitat interior (claude/space-core): the game now starts inside Station Tomorrow
Code: `scripts/habitat/` (habitat.gd orchestrator, hab_station.gd shell + walking, hab_rooms.gd room contents, hab_space.gd the
view outside, hab_theme/hab_build procedural materials and mesh helpers, hab_player.gd, hab_audio.gd), `scripts/ui/` (hab_hud.gd dial
dashboard/banner/typewriter/ticker, hab_panels.gd modal UIs, hab_ui.gd styling), `shaders/hab_moon.gdshader`.
- Title "Begin" -> `Game.begin_habitat()`. F5 (title or in-station) = old rocket flight via `Game.debug_flight()`. Lobby buttons untouched.
- Layout: ring corridor (8 module rooms: quarters, command, hydroponics, fabrication, airlock, power, shield, life support), a spoke to the
  spire base with a lift up to the glass cupola (y=5). Round portholes, riveted cream/teal panels (procedural textures), chrome, bakelite.
- Outside: the station orbits a moon in the ring plane. The sky (stars, sun, Saturnia + rings) turns once per `ORBIT_PERIOD` about the X axis,
  so Saturnia and the sun rise over the moon limb; the eclipse (sim `sun`=0) matches the sun going behind the moon. Derelict drifts by on that event.
- Controls: WASD walk, mouse look, Shift run, E use (look at things), B brace, J log, Esc closes UI / frees mouse, H hide UI, F1-F4 debug
  events (storm, breach, surge, flare), F5 flight. Telescope in the cupola zooms.
- Interactables: breaker levers (toggle modules), power/life/shield consoles, station computer (build/upgrade/repair), fabricator and
  refinery (recipes, EXPERIMENT slots, blueprint journal), hydroponics troughs/console (plant/harvest, 3D plants grow with Sim), radio (act goal,
  ending choice), airlock (EVA hook + tethered scoop stand-in using `mine`), bunk (log), breach (patch), lift, telescope, orbit chart.
- Events: red alarm beacons + vignette + banner with countdown; camera shake and sparks on hull hits; surge = flicker then blackout, E on breakers throws it;
  breach = sparks, hiss that grows near it, patch with E; flare = orange vignette; signal = four notes.
- Act 1 opening: dark start, emergency lights, directive chain (solar breaker -> scrubber+electrolysis -> repair -> O2 stable -> haul -> refinery -> craft -> hydroponics)
  with computer voice typewriter. The cold open switches solar/scrubber/electrolysis off and adds a spare-parts locker (+8 metal, 3 circuits, 2 glass),
  because the sim table has no way to get the first circuits otherwise.
- EVA hook: airlock panel calls `game.start_eva()` if it exists; `station.airlock` (Node3D outside the hatch) is the EVA start point;
  `habitat.return_from_eva()` puts the player back at the airlock. Merge with claude/space-eva still to do.
- Tests: `tests/hab_smoke.gd` (headless: build, walk, levers, panels, build/plant, breach, surge, cupola), `tests/game_begin_smoke.gd` (Begin then F5),
  both in verify.sh. `tests/hab_capture.tscn` is the windowed capture (interior rooms, cupola views, HUD, crafting UI, alarm) and is wired into verify.sh.
- Harness scripts now export `SPACE_NO_STEAM=1`. net.gd is untouched here: the EVA branch carries the headless/no-Steam guard.
- NOT YET DONE / UNVERIFIED: no windowed screenshot has been taken (user was using the machine) so every visual is unreviewed: expect to tune
  Saturnia framing and brightness, ring tilt, moon look, light levels (lots of omni lights), textures, label orientations, the dome ribs,
  hydroponics plant look, door plaque orientation. The lift-down yaw and plot interactables need a hands-on check. No footsteps, no volumetric fog.
  Not built: saving, difficulty menu, co-op sync of the habitat view, a real EVA integration, shield bubble visual outside, comms/shield dish exteriors beyond ghosts.
## EVA mining + co-op Sim sync (branch claude/space-eva)
- EVA: `game.start_eva()` / `game.end_eva()` (debug key F9). The local ship node becomes a bubble-canopy mining pod (scripts/eva/pod_builder.gd) flown by scripts/eva/eva.gd in a ring debris field (debris_field.gd: ~110 minable tumbling chunks per data/debris.json types, MultiMesh far field, moonlets, a derelict Sputnik-style satellite) beside a stand-in Station Tomorrow exterior (station_exterior.gd; replace with the real one, EVA only needs `station["airlock"]`). Zone sits in Saturnia's ring plane (child of giant_root, so the floating origin handles it).
- Controls: mouse steer, W/S, A/D strafe, Space/Ctrl up/down, Q/E roll, Shift boost, X brake, hold LMB or F to mine, G dock at airlock (deposits cargo via Sim.request("mine", ...) per cargo unit). Pod O2/fuel/hull with warnings; cargo cap 8; Sim "ring_shower" event spawns fast rocks with red incoming markers and hull damage. Wrecks needing tool_min 1 require the mining_laser resource.
- Co-op: net.gd host-authoritative Sim sync: clients' Sim.request -> RPC to host, result back via Sim.request_done; host broadcasts get_net_state at 3 Hz (reliable), forwards all sim events, adds crew on join. Ship pose carries "e" (in EVA) so remote pods render as pods; mined chunks sync via Net notes.
- Net/headless: Steam init is skipped when headless or SPACE_NO_STEAM is set (harness scripts set it).
- Tests: harness/eva_test.sh (new), net_test.sh (extended: client mine -> host resources; host change + event -> client), sim_test.sh, verify.sh --no-shots all pass.
- Screenshots: tests/eva_capture.tscn (windowed) was run once early (harness/runs/eva3/*.png: awe confirmed, HUD OK); a final re-run is pending (user is gaming; no windowed runs). Beam is thin at range; wheel shading is dark on the shadow side.
- Merge notes: game.gd edits are small and marked (space-eva); ship.gd get_net_state adds "e"; Sim.request forwards when not authority; the game scene must set Sim.running = true.

## Merge: interior + EVA wired (claude/space-core)
- Airlock panel "SUIT UP" -> `game.start_eva()`: the interior is parked (hidden, process disabled, audio paused), the flight world shows, the pod spawns at the exterior airlock (`eva.station["airlock"]`). `eva_ended` (G dock, F9, or pod loss) brings the interior back and `habitat.return_from_eva()` puts the player in the airlock room. Dock deposits cargo through `Sim.request("mine", ..., who)`; co-op forwarding works because the habitat UIs use `Sim.request` too.
- Exterior: the interior has no exterior model (only the sky view), so EVA's `station_exterior.gd` stays as the single exterior model; the interior's `station.airlock` is just the interior marker. Replace the exterior later; EVA only needs `station["airlock"]`.
- The stand-in tethered scoop was removed from the airlock panel (real EVA replaces it). `start_flight` and `habitat.start` both set `Sim.running = true`.
- Tests: `harness/verify.sh --no-shots` now also runs sim_test, net_test, eva_test and the new `harness/eva_integration_test.sh` (Begin, E at hatch, EVA, mine, G dock, back inside, ice up). All harness scripts export SPACE_NO_STEAM=1.
- STILL UNREVIEWED: no screenshots of the interior, the cupola or EVA have been looked at (user was gaming; headless only). Also unchecked by eye: the hand-off fade between interior and EVA (there is none yet) and mouse capture on return.

## Visual review pass 2 (cupola, EVA)
- Cupola/Saturnia (hab_space.gd): Saturnia now 46000 away (R 9000), ring axis computed so the station sits RING_ELEV=21 deg above the ring plane with the ellipse rolled -24 deg (was a vertical wall: axis ~X). Sky-frame sun changed to (0.6,-0.3,-0.7) so Saturnia shows as a lit gibbous disc; rings warmer/brighter, fine-grain ring noise fades with fwidth (no moire). Cupola: 10 thinner mullions, armillary moved aside (2.1,2.6), orbit chart is now a pedestal with a glowing ringed globe (was a flat yellow disc), solar wings have cream frame, cell texture (HT.m("solar")), chrome ribs, cherry tip lamps. 13_cupola_sunrise uses time_offset -100 facing the sun.
- EVA: beam widens with range (len*0.06 up to 4.5x); wheel/drum use faint emission so the shadow side reads; exterior solar paddles use the cell texture.
- Best shots: harness/runs/review-2/shots/11_cupola_saturnia.png, 12_cupola_rings.png, 13_cupola_sunrise.png, 14_cupola_overhead.png; EVA via tests/eva_capture.tscn (e03_mining, e04_station).
- Still open: airlock lockers are plain slabs; some portholes show flat teal (exterior geometry) from certain angles; tests/hab_capture 06-10 framings are mediocre.

## Visual pass: clipping + brightness (claude/space-visuals)
- Clipping: room shell floor/ceiling boxes overlapped the ring corridor slabs and the spoke floor/ceiling overlapped the ring and spire slabs (coplanar tops/bottoms, different UVs, so checker/panels z-fought at door thresholds and where the spoke meets ring and spire). Shell and spoke floor tops now sit 5 mm below the ring floor, ceilings 5 mm above; room and spoke walls start 2 cm below floor level so no sliver shows; room/spoke chrome rails moved onto the wall plane.
- Brightness (hab_theme/hab_space/habitat): tonemap Filmic exposure 0.95 (AgX tried, pinks the emissive strips), glow threshold 0.9 -> 1.4 and intensity 0.7 -> 0.45, ambient 0.35 -> 0.2 (interior ambient 0.05+0.15*power), reflection probe 0.9 -> 0.45, SSAO intensity 2.2, saturation 1.0. Albedos: cream panels (0.93,0.88,0.74) -> (0.70,0.67,0.60), teal darker, chrome 0.66 metallic 0.9 rough 0.4, steel/white/cherry toned down. Cove/strip emission 2.2 -> 1.1, hydro grow lights 2.6 -> 0.8 (less hot magenta).
- Textures: floor is a 256 px grout/tile texture with normal map, tone drift, grime, specular 0.35, rough 0.42; panels lost the vertical streak (read as wood grain); all hab materials use anisotropic filtering. Spire body (seen through portholes) uses the riveted dark panel material instead of flat teal. Airlock suit lockers rebuilt as recessed alcoves with posts/shelf/trim and a proper suit (backpack, helmet, gold visor, arms, boots).
- Captures: tests/hab_capture.gd gained shots 21-26 (thresholds, floor close-up, ring ceiling, spoke, cupola floor). Before: harness/runs/before/shots, after: harness/runs/after/shots.

## Survival loop: Subnautica in space (branch claude/space-survival)
Design in `docs/survival-loop.md`. EVA is now a suited player with a thruster pack (no more mining pod): first-person 6DOF zero-g,
inertia + gentle auto-damping, boost on propellant, reserve cold gas at zero, V third person. Numbers in `data/eva.json`.
- Meters: suit O2 / propellant / integrity; station O2+power pay for the suit refill (`suit_refill` sim action); return-margin HUD, beacon
  marker with edge arrow that degrades in the deep; hypoxia timer then blackout -> wake in the airlock, cargo + carried canisters lost.
- Ring: zones (shallows / mid / deep) with rarer wrecks and rewards outward, 12 O2 caches, sealed vaults (plasma cutter), derelict
  satellite, constant fast dust in the deep. Storms (existing sim event) now hit EVA with a HUD countdown and incoming pebbles.
- Scanner: wrecks carry blueprint fragments (recipes with `"bp"` in data/recipes.json); sim actions `scan` (once per wreck, synced via Sim).
- Crafting: o2/prop canisters, cargo pouch, suit tanks, thruster packs, plasma cutter. Upgrades are stores items read by `Eva.calc_stats`.
- Files: scripts/eva/{eva,suit_builder,debris_field}.gd, scripts/sim/{sim_core,crafting,mining,station_state,sim_data}.gd, scripts/ui/hab_panels.gd
  (airlock panel), data/{eva,recipes,debris,story}.json, tests/{survival_test,eva_test,eva_integration_test,eva_capture}.gd, harness/survival_test.sh.
- Tests: sim_test, net_test, eva_test, eva_integration_test, survival_test (41 checks) all pass; screenshots in harness/runs/survival-*/shots/e0*.png.
- Open: EVA audio, gamepad untested on hardware, client-side suit refill is not booked by the host, tether mesh, more deep set pieces.
