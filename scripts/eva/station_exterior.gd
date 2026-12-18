extends RefCounted
## Stand-in exterior of Station Tomorrow (drum + spinning wheel + airlock collar) so the EVA has a home to
## return to. The habitat/interior agent can replace this; EVA only needs `airlock` (zone-local position).
const Pod = preload("res://scripts/eva/pod_builder.gd")
const HT = preload("res://scripts/habitat/hab_theme.gd")

static func build(parent: Node3D) -> Dictionary:
	var cream := Pod.mat(Color(0.93, 0.89, 0.78), 0.12, 0.45)
	var cherry := Pod.mat(Color(0.86, 0.1, 0.15), 0.4, 0.4)
	var teal := Pod.mat(Color(0.2, 0.75, 0.7), 0.3, 0.3, Color(0.3, 1.0, 0.9), 1.5)
	var steel := Pod.mat(Color(0.7, 0.74, 0.78), 0.9, 0.25)
	var root := Node3D.new()
	root.name = "StationTomorrow"
	parent.add_child(root)
	Pod.part(root, Pod.cyl(10, 10, 70), Pod.mat(Color(0.93, 0.89, 0.78), 0.05, 0.5, Color(0.6, 0.54, 0.44), 0.35), Vector3.ZERO, Vector3(0, 0, 90))
	Pod.part(root, Pod.sphere(10), cream, Vector3(-35, 0, 0))
	Pod.part(root, Pod.cyl(10.2, 10.2, 6), cherry, Vector3(-18, 0, 0), Vector3(0, 0, 90))
	Pod.part(root, Pod.cyl(10.2, 10.2, 6), cherry, Vector3(18, 0, 0), Vector3(0, 0, 90))
	var rotor := Node3D.new()
	rotor.position = Vector3(-8, 0, 0)
	root.add_child(rotor)
	var tor := TorusMesh.new()
	tor.inner_radius = 33.0
	tor.outer_radius = 39.0
	Pod.part(rotor, tor, Pod.mat(Color(0.93, 0.89, 0.78), 0.0, 0.6, Color(0.6, 0.54, 0.44), 0.55), Vector3.ZERO, Vector3(0, 0, 90))
	for k in 4:
		var a := TAU * k / 4.0 + PI / 4.0
		Pod.between(rotor, Vector3.ZERO, Vector3(0, cos(a), sin(a)) * 34.0, 0.9, steel)
	for k in 28:
		var a := TAU * k / 28.0
		var bx := BoxMesh.new()
		bx.size = Vector3(3.0, 1.2, 1.6)
		Pod.part(rotor, bx, teal, Vector3(0, cos(a), sin(a)) * 36.0, Vector3(rad_to_deg(a) - 90.0 + 90.0, 0, 0)).rotation = Vector3(a, 0, 0)
	for sgn in [-1.0, 1.0]:
		var bx := BoxMesh.new()
		bx.size = Vector3(14, 0.3, 40)
		Pod.part(root, bx, HT.m("solar"), Vector3(-22, 14.0 * sgn, 0))
	var collar := TorusMesh.new()
	collar.inner_radius = 5.0
	collar.outer_radius = 7.0
	Pod.part(root, collar, cherry, Vector3(37, 0, 0), Vector3(0, 0, 90))
	Pod.part(root, Pod.cyl(5.2, 5.2, 0.6), teal, Vector3(36.2, 0, 0), Vector3(0, 0, 90))
	var l := OmniLight3D.new()
	l.position = Vector3(46, 0, 0)
	l.light_color = Color(0.5, 1.0, 0.9)
	l.light_energy = 3.0
	l.omni_range = 60.0
	root.add_child(l)
	var beacon := Pod.part(root, Pod.sphere(0.8), Pod.mat(Color(1, 0.2, 0.2), 0, 0.5, Color(1, 0.1, 0.1), 4.0), Vector3(-44, 0, 0))
	return {"root": root, "rotor": rotor, "airlock": Vector3(42, 0, 0), "beacon": beacon}
