# Tomorrow's Future (S-Pace-)

3D Godot 4.7 (GDScript) space game. 1950s atomic-age retrofuturism: chrome rocket, Googie, teal/cream/cherry, starbursts.
Core feeling: awe and wonder. Take off from a planet pad, climb through atmosphere into space, meet a ringed gas giant.

## Conventions
- Everything is built in code (meshes, materials, scene graph); no art assets. Scenes: `main.tscn`, `tests/capture.tscn`.
- `scripts/game.gd` owns the world (`World` node), environment, floating origin (shift at 12 km), milestones.
- Ship: `ship.gd` (sim, `simulate(delta, input_dict)`), `ship_input.gd` (produces the dict), `ship_builder.gd` (visual).
  Keep input separate from simulation and ship state in `get_net_state()` shape: needed for Steam multiplayer later.
- Multiplayer seam: `scripts/net.gd` (autoload `Net`, stub). Add Steam the CHAZM way (CHAZM/scripts/globals/net.gd).
- Constants (planet 60 km radius, atmosphere ~10 km, giant at ~650 km) live in `game.gd`; shaders in `shaders/`.
- Never use `class_name` registration-dependent preloads without importing first; use `preload` consts.
- Typed GDScript: `game`/`ship` refs are untyped, so annotate (`var x: float = ...`) or parse errors occur.

## Verify
`bash harness/verify.sh --label NAME` (import/parse check, headless smoke test, windowed screenshots to
`harness/runs/NAME/shots/*.png`). Add `--no-shots` for headless only. LOOK at the screenshots and iterate on beauty.
Godot console exe: `C:/Users/jack/Downloads/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe`.
