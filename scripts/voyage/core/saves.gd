extends RefCounted
## Saves on disk: one autosave and three slots. Written to a temporary file, read back, then moved into place with the
## previous file kept as .bak. A damaged file is reported as damaged and never loaded; its .bak is tried instead.
const AUTO := "auto"
const SLOTS := ["auto", "slot1", "slot2", "slot3"]
const MAX_BYTES := 32 * 1024 * 1024

static var dir := "user://voyage"      ## tests point this elsewhere

static func path(slot: String) -> String:
	return "%s/%s.json" % [dir, slot]

static func write(slot: String, voyage: Node) -> bool:
	if not slot in SLOTS or voyage.s.is_empty():
		return false
	if DirAccess.make_dir_recursive_absolute(dir) != OK:
		return false
	var state: String = voyage.save_json()
	var here: Dictionary = voyage.table("regions").get(str(voyage.s["region"]), {})
	var core: Dictionary = voyage.s["sys"].get("core", {})
	var leg: Dictionary = voyage.s["leg"]
	var place := str(here.get("short", voyage.s["region"]))
	if not leg.is_empty():
		place = "Between %s and %s" % [place, voyage.table("regions")[str(leg["to"])]["short"]]
	var text := JSON.stringify({"voyage": 1, "sum": state.md5_text(), "place": place, "day": int(core.get("days", 0.0)),
		"when": Time.get_datetime_string_from_system(false, true), "ended": bool(core.get("ended", false)), "state": state})
	var p := path(slot)
	var f := FileAccess.open(p + ".tmp", FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	var bad := f.get_error() != OK
	f.close()
	if bad or _open(p + ".tmp").is_empty():
		DirAccess.remove_absolute(p + ".tmp")
		return false
	if not _open(p).is_empty():   # only a good file is worth keeping as the spare
		if FileAccess.file_exists(p + ".bak"):
			DirAccess.remove_absolute(p + ".bak")
		DirAccess.rename_absolute(p, p + ".bak")
	elif FileAccess.file_exists(p):
		DirAccess.remove_absolute(p)
	return DirAccess.rename_absolute(p + ".tmp", p) == OK

## The envelope of a sound file, else {}.
static func _open(p: String) -> Dictionary:
	if not FileAccess.file_exists(p):
		return {}
	var f := FileAccess.open(p, FileAccess.READ)
	if f == null or f.get_length() == 0 or f.get_length() > MAX_BYTES:
		return {}
	var bytes := f.get_buffer(f.get_length())
	if bytes.has(0):   # never in our text: a torn write
		return {}
	var j := JSON.new()   # the instance reports errors quietly
	if j.parse(bytes.get_string_from_utf8()) != OK or not j.data is Dictionary:
		return {}
	var d: Dictionary = j.data
	if not d.get("state") is String or str(d["state"]).md5_text() != str(d.get("sum", "")):
		return {}
	return d

## What a slot holds, for a menu: {} when empty, {"broken": true} when nothing in it can be read.
static func info(slot: String) -> Dictionary:
	var d := _open(path(slot))
	if d.is_empty():
		d = _open(path(slot) + ".bak")
	if d.is_empty():
		return {"broken": true} if FileAccess.file_exists(path(slot)) else {}
	d.erase("state")
	return d

static func read(slot: String, voyage: Node) -> bool:
	for p in [path(slot), path(slot) + ".bak"]:
		var d := _open(p)
		if not d.is_empty() and voyage.load_json(str(d["state"])):
			return true
	return false
