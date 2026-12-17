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

## Habitat pivot (branch claude/space-habitat)
Direction: story survival on "Station Tomorrow", an orbital habitat in Saturnia's ring plane (see docs/design.md).
Done: headless simulation layer in `scripts/sim/` (state, life support, hydroponics, shields, mining, crafting with
experimental discovery, event director, story manager) driven by JSON tables in `data/`. Autoload `Sim` ticks at 4 Hz
and emits UI signals. Tests: `bash harness/sim_test.sh` (27 checks, all pass); `harness/verify.sh --no-shots` still passes.
Decisions: single resource dict; deterministic hash-based RNG (serialisable, co-op safe); 1 sim second = 1 real second
by default (`Sim.time_scale`); `Sim.running` is false until the game scene starts it (`Sim.new_game()` also starts).
Next: 3D habitat interior/exterior, EVA and mining visuals, HUD and crafting UI, Net sync of `Sim.request` and `get_net_state`.
