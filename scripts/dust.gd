extends MultiMeshInstance3D
## Space motes around the ship: sparse, tiny streaks that stretch with speed and fade in as you move.

const N := 110
const BOX := 260.0
var pts := PackedVector3Array()
var mat: ShaderMaterial

func _ready() -> void:
	var arr := BoxMesh.new()
	arr.size = Vector3(0.05, 0.05, 1.0)
	mat = ShaderMaterial.new()
	mat.shader = load("res://shaders/mote.gdshader")
	arr.material = mat
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = arr
	multimesh.instance_count = N
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in N:
		pts.append(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * BOX)
	extra_cull_margin = 1000.0

func shift(off: Vector3) -> void:
	for i in N:
		pts[i] -= off

func update(ship_pos: Vector3, vel: Vector3, space: float, cam_pos := Vector3.ZERO) -> void:
	var sp := vel.length()
	var amt := clampf(space, 0.0, 1.0) * (0.04 + 0.4 * smoothstep(0.0, 250.0, sp)) * (1.0 - 0.5 * smoothstep(3000.0, 9000.0, sp))
	mat.set_shader_parameter("strength", amt)
	visible = space > 0.02
	if not visible:
		return
	var dir := vel / sp if sp > 1.0 else Vector3.FORWARD
	var len_s := clampf(0.4 + sp * 0.006, 0.4, 60.0)
	var up := Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT
	var right := dir.cross(up).normalized()
	var u2 := right.cross(dir).normalized()
	for i in N:
		var p := pts[i] - ship_pos
		p.x = fposmod(p.x + BOX, BOX * 2.0) - BOX
		p.y = fposmod(p.y + BOX, BOX * 2.0) - BOX
		p.z = fposmod(p.z + BOX, BOX * 2.0) - BOX
		pts[i] = ship_pos + p
		# mesh spans Z in [-0.5, 0.5]; scale along dir; keep the width camera-facing-ish (plane faces Y)
		var b := Basis(right, u2, dir * len_s)
		multimesh.set_instance_transform(i, Transform3D(b, pts[i]))
