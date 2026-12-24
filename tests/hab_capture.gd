extends Node
## Windowed habitat capture (needs a GPU; do not run while someone else is using the machine):
##   godot --path . --resolution 1280x720 res://tests/hab_capture.tscn -- --out=C:/dir [--only=02,05]
const Habitat = preload("res://scripts/habitat/habitat.gd")
var hab: Node
var out := "user://hab_shots"
var only: PackedStringArray = []

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		if a.begins_with("--only="):
			only = a.substr(7).split(",")
	DirAccess.make_dir_recursive_absolute(out)
	hab = Habitat.new()
	hab.seed_value = 7
	hab.skip_intro = true
	add_child(hab)
	await hab.start()
	await _run()
	get_tree().quit(0)

func _wait(n := 10) -> void:
	for i in n:
		await get_tree().process_frame

func _shot(name: String, k: int, local: Vector3, yaw: float, pitch := 0.0, cupola := false, hide_ui := false) -> void:
	if only.size() > 0 and not name.substr(0, 2) in only:
		return
	if cupola:
		hab.player.teleport(local, yaw, true)
	else:
		hab.player.teleport(hab.station.room_xf[k] * local if k >= 0 else local, yaw, false)
	hab.player.pitch = pitch
	hab.hud.visible = not hide_ui
	await _wait(14)
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("SHOT ", name)

func _run() -> void:
	var sim: Node = Sim
	await _wait(20)
	# 01 dark cold open in the quarters
	await _shot("01_dark_quarters", 0, Vector3(-1.4, 0, 3.2), PI / 2.0 + 0.4, 0.0)
	# power on
	sim.request("toggle", {"module": "solar_array", "on": true})
	sim.request("toggle", {"module": "co2_scrubber", "on": true})
	sim.request("toggle", {"module": "electrolysis", "on": true})
	sim.core.s["res"]["metal"] = 60.0
	sim.core.s["res"]["circuits"] = 10.0
	sim.core.s["res"]["glass"] = 10.0
	await _wait(260)
	var yaw_in := PI / 2.0   # facing the room interior from the door: world -x radial for room 0 -> use per-room local yaw
	await _shot("02_corridor", -1, Vector3(15.0, 0, 0.0), -PI / 2.0 + 0.2, 0.0)
	await _shot("03_quarters_lit", 0, Vector3(0, 0, 0.8), PI, 0.0)
	await _shot("04_command", 1, Vector3(0.3, 0, 1.0), PI, 0.0)
	sim.request("build", {"module": "hydroponics"})
	sim.request("plant", {"plot": 0, "crop": "lettuce"})
	sim.request("plant", {"plot": 1, "crop": "algae"})
	sim.request("plant", {"plot": 2, "crop": "potato"})
	sim.core.s["modules"]["hydroponics"]["plots"][0]["progress"] = 400.0
	sim.core.s["modules"]["hydroponics"]["plots"][1]["progress"] = 100.0
	sim.core.s["modules"]["hydroponics"]["plots"][2]["progress"] = 150.0
	await _wait(30)
	await _shot("05_hydroponics", 2, Vector3(0.0, 0, 0.6), PI, 0.0)
	await _shot("06_fab", 3, Vector3(0, 0, 0.8), PI, 0.0)
	await _shot("07_airlock", 4, Vector3(0, 0, 1.0), PI, 0.0)
	await _shot("08_power", 5, Vector3(0.5, 0, 1.0), PI, 0.0)
	await _shot("09_shield", 6, Vector3(0, 0, 1.0), PI, 0.0)
	await _shot("10_life", 7, Vector3(0, 0, 1.0), PI, 0.0)
	# the awe moment: cupola, Saturnia rising over the moon
	hab.time_offset = 0.0
	await _shot("11_cupola_saturnia", 0, Vector3(0, 5.0, 2.0), 0.0, 0.12, true, true)
	hab.time_offset = 60.0
	await _shot("12_cupola_rings", 0, Vector3(0, 5.0, 2.0), -0.35, 0.05, true, true)
	hab.time_offset = 0.0
	hab.time_offset = -100.0
	await _shot("13_cupola_sunrise", 0, Vector3(-0.6, 5.0, -0.4), PI + 0.67, 0.08, true, true)
	hab.time_offset = 300.0
	await _shot("14_cupola_overhead", 0, Vector3(0, 5.0, 2.0), 0.0, 0.9, true, true)
	hab.time_offset = 0.0
	# HUD and UI
	await _shot("15_hud", 1, Vector3(0.3, 0, 1.0), PI, 0.0)
	hab.interact_id("fab")
	hab.panels.exp_sel = ["metal", "glass"]
	await _wait(10)
	get_viewport().get_texture().get_image().save_png("%s/16_crafting_ui.png" % out)
	hab.panels.tab = "experiment"
	hab.panels.refresh(true)
	await _wait(10)
	get_viewport().get_texture().get_image().save_png("%s/17_experiment_ui.png" % out)
	hab.panels.open("hydro")
	await _wait(10)
	get_viewport().get_texture().get_image().save_png("%s/18_hydro_ui.png" % out)
	hab.panels.open("modules", {"title": "STATION COMPUTER"})
	await _wait(10)
	get_viewport().get_texture().get_image().save_png("%s/19_modules_ui.png" % out)
	hab.panels.close()
	# alarm event
	sim.core.trigger_event("micrometeoroid_storm", true)
	sim.core.trigger_event("hull_breach", true)
	await _wait(40)
	hab.player.shake = 0.8
	await _shot("20_alarm_breach", -1, Vector3(14.9, 0, 6.0), 0.0, 0.0)
	# visual-pass extras: thresholds, spoke, lift chamber, floors (z-fight / clipping hunt)
	sim.core.s["events"] = []
	hab.hud.alarm = false
	await _wait(60)
	await _shot("21_threshold_down", 1, Vector3(0.0, 0, 0.9), PI, 0.0)
	hab.player.pitch = -1.1
	await _wait(10)
	get_viewport().get_texture().get_image().save_png("%s/21b_threshold_floor.png" % out)
	await _shot("22_ring_ceiling", -1, Vector3(15.0, 0, 2.0), -PI / 2.0, 0.9)
	var sa: float = 0.3926991
	await _shot("23_chamber_to_spoke", -1, Vector3(cos(sa) * 2.4, 0, sin(sa) * 2.4), atan2(-cos(sa), -sin(sa)), 0.05)
	await _shot("24_spoke_inward", -1, Vector3(cos(sa) * 9.0, 0, sin(sa) * 9.0), atan2(cos(sa), sin(sa)), 0.1)
	await _shot("25_spoke_outward", -1, Vector3(cos(sa) * 8.0, 0, sin(sa) * 8.0), atan2(-cos(sa), -sin(sa)), 0.0)
	await _shot("26_cupola_floor", 0, Vector3(0, 5.0, 2.0), 0.0, -0.9, true, true)
