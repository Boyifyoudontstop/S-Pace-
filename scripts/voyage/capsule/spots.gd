extends RefCounted
## The things on the capsule a crew member can put a hand on (group "interact").

class Spot extends Node3D:
	var ship: Node3D
	var interact_range := 3.0
	func _enter_tree() -> void:
		add_to_group("interact")
	func prompt(_player: Node) -> String:
		return ""
	func interact(_player: Node) -> void:
		pass

class Seat extends Spot:
	func prompt(_player: Node) -> String:
		return "Take the seat" if ship.pilot == null and not ship.leaning() else ""
	func interact(player: Node) -> void:
		ship.board(player)

class Door extends Spot:
	var port := "0"
	func prompt(_player: Node) -> String:
		var st: Dictionary = ship.st()
		if not st.get("hatch", {}).has(port):
			return ""
		if st["hatch"][port]:
			return "Shut the hatch"
		if not st["joined"].has(port) and float(st["air"]) > 20.0:
			return "Open the hatch (the air will go)"
		return "Open the hatch"
	func interact(_player: Node) -> void:
		ship.tell(ship.ask("hatch", {"port": port}))

class Latch extends Spot:
	var port := "0"
	func prompt(_player: Node) -> String:
		var st: Dictionary = ship.st()
		return "Pull the latch and cast off" if st.get("joined", {}).has(port) else ""
	func interact(_player: Node) -> void:
		ship.tell(ship.ask("undock", {"port": port}))

class Patch extends Spot:
	func prompt(_player: Node) -> String:
		return "Hammer a plate over the dents (1 scrap)" if float(ship.st().get("hull", 100.0)) < 99.0 else ""
	func interact(_player: Node) -> void:
		ship.tell(ship.ask("patch"))

## A bolt circle on the hull: fits its one thing, and takes it off again if you ask twice.
class Mount extends Spot:
	const FT = preload("res://scripts/voyage/capsule/fits.gd")
	const SY = preload("res://scripts/voyage/capsule/system.gd")
	var id := ""
	var _sure := -10.0
	func _now() -> float:
		return Time.get_ticks_msec() / 1000.0
	func prompt(_player: Node) -> String:
		var st: Dictionary = ship.st()
		if st.get("fit", []).has(id):
			return ("Really unbolt the %s?" if _now() - _sure < 4.0 else "Unbolt the %s") % FT.ALL[id]["name"]
		if Voyage.s.get("known", []).has(FT.ALL[id]["known"]):
			return "Fit the %s (%s)" % [FT.ALL[id]["name"], SY.costs_text(FT.ALL[id]["costs"])]
		return ""
	func interact(_player: Node) -> void:
		if not ship.st().get("fit", []).has(id):
			ship.tell(ship.ask("fit", {"id": id}))
		elif _now() - _sure < 4.0:
			_sure = -10.0
			ship.tell(ship.ask("unfit", {"id": id}))
		else:
			_sure = _now()
