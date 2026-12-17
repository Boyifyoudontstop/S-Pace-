extends Control
## Multiplayer lobby on the title card: Host on Steam, invite friends, Host LAN, Join IP.
## Enter / Space still launches (solo or with whoever is in the lobby).

const CREAM := Color(0.97, 0.92, 0.78)
const TEAL := Color(0.25, 0.8, 0.75)

var font: Font
var box: VBoxContainer
var status: Label
var roster: Label
var ip_edit: LineEdit
var b_steam: Button
var b_invite: Button
var b_leave: Button

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	box = VBoxContainer.new()
	box.position = Vector2(36, 250)
	box.custom_minimum_size = Vector2(250, 0)
	box.add_theme_constant_override("separation", 6)
	add_child(box)
	var head := _label("MULTIPLAYER", 20, TEAL)
	box.add_child(head)
	b_steam = _button("HOST ON STEAM", _on_steam)
	b_invite = _button("INVITE FRIENDS", func(): Net.steam_invite())
	_button("HOST LAN", _on_lan)
	ip_edit = LineEdit.new()
	ip_edit.placeholder_text = "host ip[:port]"
	ip_edit.text_submitted.connect(func(_t): _on_join())
	box.add_child(ip_edit)
	_button("JOIN IP", _on_join)
	b_leave = _button("LEAVE LOBBY", _on_leave)
	status = _label("", 14, Color(CREAM, 0.8))
	status.custom_minimum_size = Vector2(250, 0)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(status)
	roster = _label("", 15, CREAM)
	box.add_child(roster)
	Net.lobby_changed.connect(_refresh)
	Net.status_msg.connect(func(t): status.text = t)
	Net.join_failed.connect(func(t): status.text = t; _refresh())
	Net.joined.connect(func(): status.text = "Connected. Press ENTER to launch."; _refresh())
	Net.server_lost.connect(func(): status.text = "Lost connection to the host."; _refresh())
	_refresh()

func _label(t: String, sz: int, col: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _button(t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE   # keep ENTER / SPACE for launching
	b.add_theme_font_override("font", font)
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_color_override("font_color", CREAM)
	b.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	b.add_theme_color_override("font_disabled_color", Color(CREAM, 0.35))
	for st in ["normal", "hover", "pressed", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = {"normal": Color(0.05, 0.16, 0.2, 0.8), "hover": Color(0.1, 0.32, 0.36, 0.9),
			"pressed": Color(0.7, 0.1, 0.14, 0.9), "disabled": Color(0.05, 0.1, 0.12, 0.5)}[st]
		sb.border_color = Color(CREAM, 0.6)
		sb.set_border_width_all(2)
		sb.set_content_margin_all(6)
		b.add_theme_stylebox_override(st, sb)
	b.pressed.connect(cb)
	box.add_child(b)
	return b

func _on_steam() -> void:
	if Net.steam_host() != OK:
		status.text = "Steam is not running (or GodotSteam is not installed). Use LAN."

func _on_lan() -> void:
	if Net.host() == OK:
		var ips := Net.lan_addresses()
		status.text = "Hosting on LAN. Friends join: %s" % (", ".join(ips) if not ips.is_empty() else "your LAN IP") + " port %d" % Net.DEFAULT_PORT
	else:
		status.text = "Could not open port %d." % Net.DEFAULT_PORT

func _on_join() -> void:
	var t := ip_edit.text.strip_edges()
	if t.is_empty():
		t = "127.0.0.1"
	var port := Net.DEFAULT_PORT
	if ":" in t:
		var parts := t.split(":")
		t = parts[0]
		port = int(parts[1])
	ip_edit.release_focus()
	status.text = "Connecting to %s..." % t
	if Net.join(t, port) != OK:
		status.text = "Could not connect."

func _on_leave() -> void:
	Net.leave()
	status.text = ""
	Net.lobby_changed.emit()

func _refresh() -> void:
	b_steam.disabled = not Net.steam_ok or Net.online
	b_steam.text = "HOST ON STEAM" if Net.steam_ok else "STEAM UNAVAILABLE"
	b_invite.disabled = Net.steam_lobby_id == 0
	b_leave.disabled = not Net.online
	var lines := PackedStringArray()
	var ids: Array = Net.players.keys()
	ids.sort()
	for id in ids:
		lines.append("%s%s" % [Net.players[id], "  (you)" if id == Net.local_id() else ""])
	roster.text = ("PILOTS\n" + "\n".join(lines)) if not lines.is_empty() else ""
