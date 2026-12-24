extends Node3D
## Builds and runs the whole game. World = Node3D "world" holding everything that floats-origin shifts.

const ShipScript = preload("res://scripts/ship.gd")
const ShipInput = preload("res://scripts/ship_input.gd")
const CamScript = preload("res://scripts/chase_camera.gd")
const Celestial = preload("res://scripts/celestial.gd")
const Hud = preload("res://scripts/hud.gd")
const Dust = preload("res://scripts/dust.gd")
const Ambience = preload("res://scripts/ambience.gd")
const Wonders = preload("res://scripts/wonders.gd")
const RemoteShips = preload("res://scripts/remote_ships.gd")
const NetOverlay = preload("res://scripts/net_overlay.gd")
const Habitat = preload("res://scripts/habitat/habitat.gd")
const Eva = preload("res://scripts/eva/eva.gd")   # EVA mining (space-eva)
const VoyageLaunch = preload("res://scripts/voyage/core/launch.gd")   # the voyage home: what Begin starts

const PLANET_R := 60000.0
const PLANET_C0 := Vector3(0, -60000.0, 0)
const SUN_DIR := Vector3(0.55, 0.30, 0.78)  # normalized in use; toward the sun
const GIANT_POS0 := Vector3(260000, 150000, -620000)
const GIANT_R := 120000.0
const FLOAT_LIMIT := 12000.0

var autostart := false      # tests/capture skip the title card
var started := false
var world: Node3D
var ship: Node3D
var ship_input: Node
var cam: Camera3D
var celestial: Node3D
var hud: CanvasLayer
var dust: Node
var ambience: Node
var wonders: Node3D
var env: Environment
var sky_mat: ShaderMaterial
var sun_light: DirectionalLight3D
var altitude := 0.0
var atmosphere := 1.0
var origin_shifts := 0
var origin_abs := PackedFloat64Array([0.0, 0.0, 0.0])   # float64 sum of every re-centring shift
var remote_ships: Node
var habitat: Node = null     # the station interior (the default game); flight is the F5 debug path
var eva: Node   # EVA mining controller (space-eva)
var _cloud_t := 0.0
var _milestones := {}

var _sun := Vector3(0.55, 0.30, 0.78).normalized()

func sun_dir() -> Vector3:
	return _sun

func planet_center() -> Vector3:
	return celestial.home.global_position

func altitude_at(p: Vector3) -> float:
	return (p - planet_center()).length() - PLANET_R

func up_at(p: Vector3) -> Vector3:
	return (p - planet_center()).normalized()

func giant_center() -> Vector3:
	return celestial.giant_root.global_position

func _ready() -> void:
	world = Node3D.new()
	world.name = "World"
	add_child(world)
	_build_environment()
	celestial = Celestial.new()
	celestial.name = "Celestial"
	world.add_child(celestial)
	celestial.build(self)
	wonders = Wonders.new()
	wonders.name = "Wonders"
	world.add_child(wonders)
	wonders.build(self)

	ship = spawn_ship(Net.local_id(), true)
	cam = CamScript.new()
	cam.name = "ChaseCam"
	cam.far = 6.0e6
	cam.near = 0.4
	cam.ship = ship
	cam.game = self
	world.add_child(cam)
	cam.current = true
	cam.snap()

	dust = Dust.new()
	add_child(dust)
	hud = Hud.new()
	add_child(hud)
	remote_ships = RemoteShips.new()
	remote_ships.name = "RemoteShips"
	remote_ships.game = self
	add_child(remote_ships)
	var overlay := NetOverlay.new()
	overlay.game = self
	overlay.remote_ships = remote_ships
	overlay.font = hud.font
	hud.add_child(overlay)
	eva = Eva.new()   # EVA mining (space-eva)
	eva.name = "Eva"
	add_child(eva)
	eva.setup(self)
	eva.eva_ended.connect(_on_eva_ended)
	ambience = Ambience.new()
	add_child(ambience)

	if autostart:
		start_flight()
	else:
		ship.frozen = true
		ship_input.enabled = false
		hud.show_title(true)

## EVA entry points (the station airlock calls these). From the habitat, the interior is parked
## (hidden, input off) while the pod flies; the eva_ended signal brings the player back to the airlock room.
func start_eva() -> void:
	if eva.active:
		return
	if habitat != null:
		habitat.process_mode = Node.PROCESS_MODE_DISABLED
		habitat.visible = false
		habitat.hud.visible = false
		habitat.panels.visible = false
		habitat.audio.stream_paused = true
		world.visible = true
		sun_light.visible = true
		cam.current = true
	eva.start_eva()

func end_eva() -> Dictionary:
	return eva.end_eva()

func _on_eva_ended(_sum: Dictionary) -> void:
	if habitat == null:
		return
	world.visible = false
	sun_light.visible = false
	ship.frozen = true
	ship_input.enabled = false
	hud.panel.visible = false
	habitat.process_mode = Node.PROCESS_MODE_INHERIT
	habitat.visible = true
	habitat.hud.visible = true
	habitat.panels.visible = true
	habitat.audio.stream_paused = false
	habitat.player.current = true
	habitat.return_from_eva()
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func spawn_ship(peer_id: int, local: bool) -> Node3D:
	var s := ShipScript.new()
	s.name = "Ship_%d" % peer_id
	s.peer_id = peer_id
	s.is_local = local
	s.game = self
	world.add_child(s)
	s.teleport(Vector3(0, 8.4, 0), Basis(Vector3.RIGHT, PI / 2.0))
	if local:
		ship_input = ShipInput.new()
		ship_input.name = "ShipInput"
		s.add_child(ship_input)
	return s


## Absolute (origin-independent) position: origin_abs + local, kept in float64.
func abs_of(local: Vector3) -> PackedFloat64Array:
	return PackedFloat64Array([origin_abs[0] + local.x, origin_abs[1] + local.y, origin_abs[2] + local.z])

func local_of(a: PackedFloat64Array) -> Vector3:
	return Vector3(a[0] - origin_abs[0], a[1] - origin_abs[1], a[2] - origin_abs[2])

## Park a ship on launch-pad slot `slot` (0 = centre; others alternate along the deck).
func place_on_pad(s: Node3D, slot: int) -> void:
	remote_ships.ensure_pad(slot)
	s.teleport(Vector3(0, 8.4, RemoteShips.slot_z(slot)), Basis(Vector3.RIGHT, PI / 2.0))

func start_flight() -> void:
	Sim.running = true
	started = true
	ship.frozen = false
	ship_input.enabled = true
	hud.show_title(false)
	if not autostart:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	hud.announce("ALL SYSTEMS NOMINAL", "Raise throttle (W) to lift off")

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		if e.physical_keycode == KEY_F5 and (habitat != null or not started):
			debug_flight()
			return
		if e.physical_keycode == KEY_F6 and not started and habitat == null:
			begin_habitat()   # the old station
			return
		if habitat != null:
			return   # the habitat owns the keyboard
		match e.physical_keycode:
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				if not started:
					VoyageLaunch.start(get_tree())
			KEY_H:
				hud.toggle_hud()
			KEY_ESCAPE:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif e is InputEventMouseButton and e.pressed and started and habitat == null:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _build_environment() -> void:
	var sky := Sky.new()
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/sky.gdshader")
	sky_mat.set_shader_parameter("sun_dir", sun_dir())
	sky.sky_material = sky_mat
	sky.process_mode = Sky.PROCESS_MODE_REALTIME
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.65, 0.8)
	env.ambient_light_energy = 0.7
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.85
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.glow_strength = 0.9
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.2
	env.glow_hdr_scale = 2.0
	env.set_glow_level(2, 1.0)
	env.set_glow_level(3, 1.0)
	env.set_glow_level(1, 1.0)
	env.fog_enabled = true
	env.fog_light_color = Color(0.78, 0.9, 0.88)
	env.fog_density = 0.00003
	env.fog_sky_affect = 0.0
	env.fog_sun_scatter = 0.25
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.05
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun_light = DirectionalLight3D.new()
	sun_light.light_color = Color(1.0, 0.93, 0.8)
	sun_light.light_energy = 2.2
	sun_light.shadow_enabled = true
	sun_light.directional_shadow_max_distance = 420.0
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(sun_light)
	sun_light.look_at_from_position(Vector3.ZERO, -sun_dir(), Vector3.UP)

func _physics_process(delta: float) -> void:
	if ship == null:
		return
	ship.simulate(delta, ship_input.get_state())
	_floating_origin()

func _floating_origin() -> void:
	if ship.position.length() < FLOAT_LIMIT:
		return
	var off := ship.position
	for c in world.get_children():
		if c is Node3D:
			c.position -= off
	origin_abs[0] += off.x
	origin_abs[1] += off.y
	origin_abs[2] += off.z
	dust.shift(off)
	origin_shifts += 1

func _process(delta: float) -> void:
	if ship == null:
		return
	var pc := planet_center()
	var up := (ship.global_position - pc).normalized()
	altitude = (ship.global_position - pc).length() - PLANET_R - ship.CLEARANCE
	atmosphere = 1.0 - smoothstep(1500.0, 10000.0, altitude)
	var space := smoothstep(4000.0, 10000.0, altitude)
	_cloud_t += delta
	sky_mat.set_shader_parameter("planet_up", up)
	sky_mat.set_shader_parameter("atmosphere", atmosphere)
	var cm: ShaderMaterial = celestial.cloud_mat
	cm.set_shader_parameter("drift", _cloud_t * 0.004)
	celestial.shell_mat.set_shader_parameter("visibility", smoothstep(9500.0, 16000.0, altitude + 4000.0 * 0.0))
	_update_sun()
	celestial.update_sun(_sun, atmosphere)
	sun_light.look_at_from_position(Vector3.ZERO, -_sun, Vector3.UP if absf(_sun.y) < 0.95 else Vector3.RIGHT)
	sky_mat.set_shader_parameter("sun_dir", _sun)
	# environment mood: sunlit blue day -> dark, starlit space
	env.fog_density = 0.00011 * atmosphere * atmosphere
	env.fog_light_color = Color(0.95, 0.8, 0.66).lerp(Color(0.05, 0.08, 0.15), 1.0 - atmosphere)
	env.ambient_light_color = Color(0.5, 0.65, 0.8).lerp(Color(0.16, 0.2, 0.34), 1.0 - atmosphere)
	env.ambient_light_energy = lerpf(0.25, 0.7, atmosphere)
	sun_light.light_energy = lerpf(1.9, 2.5, atmosphere)
	sun_light.light_color = Color(1.0, 0.95, 0.86).lerp(Color(1.0, 0.76, 0.5), atmosphere)
	var gd := (giant_center() - ship.global_position).length() - GIANT_R
	var info := ""
	if gd < 600000.0:
		info = "SATURNIA  %s" % (("%d km" % int(gd / 1000.0)) if gd > 2000.0 else "%d m" % int(gd))
	hud.update_readout(altitude, ship.velocity.length(), ship.throttle, ship.boosting, info)
	dust.update(ship.global_position, ship.velocity, space)
	ambience.space = space
	ambience.throttle = ship.throttle
	ambience.speed_norm = clampf(ship.velocity.length() / 9000.0, 0.0, 1.0)
	_check_milestones(gd)

func _mark(key: String, cond: bool, title: String, sub: String, chord := 0.0, gain := 1.0) -> void:
	if cond and not _milestones.has(key):
		_milestones[key] = true
		hud.announce(title, sub)
		if chord > 0.0:
			ambience.swell(chord, gain)

func _check_milestones(gd: float) -> void:
	if not started:
		return
	_mark("clouds", altitude > 1500.0, "THROUGH THE CLOUDS", "the world falls away", 98.0, 0.5)
	_mark("sky", altitude > 7000.0, "THE SKY THINS", "blue gives way to black", 110.0, 0.7)
	_mark("space", altitude > 14000.0, "THE QUIET", "no sound. no wind. only stars.", 82.4, 1.2)
	_mark("giant", gd < 350000.0, "SATURNIA", "a world of storms, wrapped in rings of ice and light", 110.0, 1.3)
	_mark("ring", gd < 150000.0, "THE RINGS", "ten thousand moons, each catching the sun", 123.5, 1.4)
	_check_dawn()

## Sunrise over the planet limb: when in orbit and the sun skims the horizon in front of the ship.
func _check_dawn() -> void:
	if _milestones.has("dawn") or altitude < 14000.0:
		return
	var to_c := planet_center() - ship.global_position
	var dist := to_c.length()
	var limb_dot := -sqrt(maxf(1.0 - (PLANET_R / dist) * (PLANET_R / dist), 0.0))   # sun-direction dot(up) at the horizon
	var up := -to_c / dist
	var sd := sun_dir()
	if absf(sd.dot(up) - limb_dot) < 0.06 and (-ship.global_basis.z).dot(sd) > 0.3:
		_mark("dawn", true, "ORBITAL SUNRISE", "the thinnest blue line, and then the light", 146.8, 1.5)

## The sun is staged for wonder: warm late-afternoon at the pad, then as you climb it swings to just above
## the planet limb (orbital sunrise), then in the giant's neighbourhood it comes in from the side so the
## rings throw their shadow on the planet and glow against the dark.
func _update_sun() -> void:
	var s0 := SUN_DIR.normalized()
	var h0 := Vector3(s0.x, 0.0, s0.z).normalized()
	var e_day := asin(s0.y)
	var dist := PLANET_R + maxf(altitude, 0.0)
	var dip := acos(clampf(PLANET_R / dist, 0.0, 1.0))
	var e_limb := -dip + deg_to_rad(5.0)
	var e := lerpf(e_day, e_limb, smoothstep(14000.0, 40000.0, altitude))
	var s_dawn := h0 * cos(e) + Vector3.UP * sin(e)
	var gd := (giant_center() - ship.global_position).length() - GIANT_R
	var k2 := smoothstep(560000.0, 380000.0, gd)
	var axis: Vector3 = celestial.giant_root.global_basis.y
	var a0 := (-GIANT_POS0).normalized()
	var g := (a0.cross(axis).normalized() * 0.85 + axis * 0.45 + a0 * 0.2).normalized()
	_sun = s_dawn.slerp(g, k2).normalized()

## The real game start: wake up inside Station Tomorrow. (The old launch/flight stays on F5.)
func begin_habitat() -> void:
	if habitat != null:
		return
	started = true
	hud.show_title(false)
	hud.panel.visible = false
	world.visible = false
	sun_light.visible = false
	ship.frozen = true
	ship_input.enabled = false
	habitat = Habitat.new()
	habitat.name = "Habitat"
	habitat.game = self
	add_child(habitat)
	habitat.start()

## Debug: leave the station and fly the rocket.
func debug_flight() -> void:
	if habitat != null:
		habitat.queue_free()
		habitat = null
	world.visible = true
	sun_light.visible = true
	cam.current = true
	hud.panel.visible = hud.hud_visible
	start_flight()
