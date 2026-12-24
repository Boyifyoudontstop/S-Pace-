extends RefCounted
## The 1950s EVA suit: cream pressure suit, bubble helmet with a cherry collar, a chunky thruster backpack
## with two nozzles, chrome hand cutter. Model space: facing -Z, about 1.8 m tall, origin at the chest.
const Pod = preload("res://scripts/eva/pod_builder.gd")

static func build() -> Node3D:
	var root := Node3D.new()
	root.name = "EvaPod"   # remote-pose code looks the visual up by this name
	var cream := Pod.mat(Color(0.88, 0.84, 0.74), 0.15, 0.55)
	var cherry := Pod.mat(Color(0.8, 0.1, 0.14), 0.3, 0.45)
	var steel := Pod.mat(Color(0.6, 0.64, 0.68), 0.9, 0.3)
	var dark := Pod.mat(Color(0.1, 0.12, 0.15), 0.4, 0.6)
	var teal := Pod.mat(Color(0.2, 0.75, 0.7), 0.2, 0.4, Color(0.2, 0.95, 0.85), 1.2)
	var hot := Pod.mat(Color(1, 0.6, 0.3), 0.0, 0.5, Color(1.0, 0.45, 0.2), 2.5)
	Pod.part(root, Pod.sphere(0.3), cream, Vector3(0, 0, 0), Vector3.ZERO, Vector3(1.0, 1.2, 0.75))      # torso
	Pod.part(root, Pod.sphere(0.27), cream, Vector3(0, -0.5, 0.0), Vector3.ZERO, Vector3(1.0, 1.1, 0.75)) # hips
	var belt := TorusMesh.new()
	belt.inner_radius = 0.24
	belt.outer_radius = 0.3
	Pod.part(root, belt, cherry, Vector3(0, -0.28, 0), Vector3.ZERO, Vector3(1.0, 1.0, 0.8))
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.6, 0.9, 1.0, 0.25)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.05
	glass.metallic = 0.2
	Pod.part(root, Pod.sphere(0.27), cream, Vector3(0, 0.62, 0.02), Vector3.ZERO, Vector3(1, 0.5, 1))   # collar block
	Pod.part(root, Pod.sphere(0.25), dark, Vector3(0, 0.84, -0.02), Vector3.ZERO, Vector3(0.85, 0.9, 0.85))  # head
	Pod.part(root, Pod.sphere(0.34), glass, Vector3(0, 0.84, -0.03))                                      # bubble
	var ring := TorusMesh.new()
	ring.inner_radius = 0.28
	ring.outer_radius = 0.35
	Pod.part(root, ring, cherry, Vector3(0, 0.62, -0.03))
	for sgn in [-1.0, 1.0]:
		var sh := Vector3(0.36 * sgn, 0.22, 0)
		var hand := Vector3(0.3 * sgn, -0.02, -0.5)
		Pod.part(root, Pod.sphere(0.11), cream, sh)
		Pod.between(root, sh, hand, 0.09, cream)
		Pod.part(root, Pod.sphere(0.1), cherry, hand)
		var hip := Vector3(0.14 * sgn, -0.55, 0)
		var foot := Vector3(0.16 * sgn, -1.05, 0.12)
		Pod.between(root, hip, foot, 0.12, cream)
		Pod.part(root, Pod.sphere(0.13), dark, foot, Vector3.ZERO, Vector3(1, 0.8, 1.5))
	# backpack with two thruster nozzles
	var bx := BoxMesh.new()
	bx.size = Vector3(0.5, 0.65, 0.3)
	Pod.part(root, bx, steel, Vector3(0, 0.05, 0.34))
	Pod.part(root, Pod.cyl(0.07, 0.07, 0.5), teal, Vector3(0, 0.05, 0.52), Vector3(90, 0, 0))
	for sgn in [-1.0, 1.0]:
		var n := Pod.part(root, Pod.cyl(0.05, 0.1, 0.18), dark, Vector3(0.17 * sgn, -0.2, 0.5), Vector3(90, 0, 0))
		n.name = "Nozzle" if sgn < 0 else "Nozzle2"
		Pod.part(n, Pod.sphere(0.05), hot, Vector3(0, -0.1, 0))
	# hand cutter
	Pod.part(root, Pod.cyl(0.04, 0.05, 0.4), steel, Vector3(0.3, -0.04, -0.72), Vector3(90, 0, 0))
	var tip := Pod.part(root, Pod.sphere(0.05), hot, Vector3(0.3, -0.04, -0.93))
	tip.name = "LaserTip"
	var lamp := SpotLight3D.new()
	lamp.name = "Lamp"
	lamp.position = Vector3(0, 0.84, -0.3)
	lamp.spot_range = 55.0
	lamp.spot_angle = 34.0
	lamp.light_energy = 2.0
	lamp.light_color = Color(1.0, 0.95, 0.85)
	root.add_child(lamp)
	var eng := OmniLight3D.new()
	eng.name = "EngineLight"
	eng.position = Vector3(0, -0.2, 0.9)
	eng.light_color = Color(1.0, 0.6, 0.35)
	eng.omni_range = 7.0
	eng.light_energy = 0.0
	root.add_child(eng)
	return root

## Thruster glow 0..1 (also for remote players).
static func set_thrust(suit: Node3D, f: float) -> void:
	for nm in ["Nozzle", "Nozzle2"]:
		var n := suit.get_node_or_null(nm) as MeshInstance3D
		if n and n.get_child_count() > 0:
			(n.get_child(0) as MeshInstance3D).scale = Vector3.ONE * (0.5 + 2.5 * f)
	var l := suit.get_node_or_null("EngineLight") as OmniLight3D
	if l:
		l.light_energy = 3.0 * f
