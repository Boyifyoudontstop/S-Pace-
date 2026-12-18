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
