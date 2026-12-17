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
