extends RefCounted
## Loads and caches the JSON data tables in res://data/.
static var _cache: Dictionary = {}

static func table(name: String) -> Dictionary:
	if _cache.has(name):
		return _cache[name]
	var path := "res://data/%s.json" % name
	var f := FileAccess.open(path, FileAccess.READ)
	var d: Dictionary = {}
	if f == null:
		push_error("sim data missing: " + path)
	else:
		var parsed: Variant = JSON.parse_string(f.get_as_text())
		if parsed is Dictionary:
			d = parsed
		else:
			push_error("sim data bad json: " + path)
	_cache[name] = d
	return d

static func modules() -> Dictionary: return table("modules")
static func debris() -> Dictionary: return table("debris")
static func crops() -> Dictionary: return table("crops")
static func recipes_table() -> Dictionary: return table("recipes")
static func events_table() -> Dictionary: return table("events")
static func eva() -> Dictionary: return table("eva")
static func story() -> Dictionary: return table("story")
