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
- Net is a stub autoload; Ship.get_net_state/apply_net_state is the sync seam.

## Backlog
- Ship reads dark in space (chrome reflects black sky): add reflection probe / rim light / emissive trim.
- Landing: soft-landing check, crash feedback, re-launch; pad lights.
- Clouds: lit volume feel, cloud-top shadows; city lights on night side; ring shadows on the giant.
- More wonders: asteroid field, derelict Googie space station, second moon, comet; warp-style cruise FX.
- Steam multiplayer (Net + remote ships interpolated from get_net_state).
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
