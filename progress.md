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

## EVA mining + co-op Sim sync (branch claude/space-eva)
- EVA: `game.start_eva()` / `game.end_eva()` (debug key F9). The local ship node becomes a bubble-canopy mining pod (scripts/eva/pod_builder.gd) flown by scripts/eva/eva.gd in a ring debris field (debris_field.gd: ~110 minable tumbling chunks per data/debris.json types, MultiMesh far field, moonlets, a derelict Sputnik-style satellite) beside a stand-in Station Tomorrow exterior (station_exterior.gd; replace with the real one, EVA only needs `station["airlock"]`). Zone sits in Saturnia's ring plane (child of giant_root, so the floating origin handles it).
- Controls: mouse steer, W/S, A/D strafe, Space/Ctrl up/down, Q/E roll, Shift boost, X brake, hold LMB or F to mine, G dock at airlock (deposits cargo via Sim.request("mine", ...) per cargo unit). Pod O2/fuel/hull with warnings; cargo cap 8; Sim "ring_shower" event spawns fast rocks with red incoming markers and hull damage. Wrecks needing tool_min 1 require the mining_laser resource.
- Co-op: net.gd host-authoritative Sim sync: clients' Sim.request -> RPC to host, result back via Sim.request_done; host broadcasts get_net_state at 3 Hz (reliable), forwards all sim events, adds crew on join. Ship pose carries "e" (in EVA) so remote pods render as pods; mined chunks sync via Net notes.
- Net/headless: Steam init is skipped when headless or SPACE_NO_STEAM is set (harness scripts set it).
- Tests: harness/eva_test.sh (new), net_test.sh (extended: client mine -> host resources; host change + event -> client), sim_test.sh, verify.sh --no-shots all pass.
- Screenshots: tests/eva_capture.tscn (windowed) was run once early (harness/runs/eva3/*.png: awe confirmed, HUD OK); a final re-run is pending (user is gaming; no windowed runs). Beam is thin at range; wheel shading is dark on the shadow side.
- Merge notes: game.gd edits are small and marked (space-eva); ship.gd get_net_state adds "e"; Sim.request forwards when not authority; the game scene must set Sim.running = true.
