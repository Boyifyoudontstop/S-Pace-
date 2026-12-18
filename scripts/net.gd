extends Node
## Connection + lobby management + ship pose relay. Game-side sync lives in remote_ships.gd.
##
## Two transports, same topology (a star: the host is authoritative and relays to everyone):
##   * ENet: direct UDP to the host's IP:port (LAN / port-forwarded).
##   * Steam: GodotSteam's SteamMultiplayerPeer over Steam Networking Sockets. Steam does the NAT
##     punch-through and falls back to Valve's relays, so no IPs or port forwarding. A friends-only
##     Steam lobby is only used to find the host and invite friends; once you're in it, clients open
##     one connection to the lobby owner (create_client) exactly like an ENet client would.
## Steam is optional: it switches on only when the GodotSteam GDExtension is installed (addons/godotsteam)
## and the Steam client is running. Nothing here names a GodotSteam class directly, so the project still
## parses and runs (ENet only) without the addon.

signal lobby_changed
signal join_failed(reason: String)
signal server_lost
signal joined
signal peer_left(id: int)
signal status_msg(text: String)   # progress text for the menu (Steam lobby create / join)

const DEFAULT_PORT := 7777
const MAX_PLAYERS := 8
## Lobby traffic is reliable on RPC channel 0; ship poses are unreliable-ordered on channel 1.

## ---- Steam ----
## 480 is Valve's public "Spacewar" test app: fine for development (lobbies, P2P, overlay), but every
## Steam game in testing shares it. Swap in this game's own app id once it has one on Steamworks.
const STEAM_APP_ID := 480
## Steam lanes = Godot RPC channels. GodotSteam's default is 4; we only use channel 0.
## (Also set in project.godot under [steam], mirroring Chazm.)
const STEAM_MAX_CHANNELS := 4
const STEAM_LOBBY_FRIENDS_ONLY := 1          # Steam.LOBBY_TYPE_FRIENDS_ONLY
const STEAM_RESULT_OK := 1                   # Steam.RESULT_OK (k_EResultOK)
const STEAM_ENTER_SUCCESS := 1               # Steam.CHAT_ROOM_ENTER_RESPONSE_SUCCESS
const STEAM_ENTER_REASONS := {
	2: "That lobby no longer exists.", 3: "You're not allowed in that lobby.",
	4: "That lobby is full.", 5: "Steam couldn't join the lobby.", 6: "You're banned from that lobby.",
	7: "Limited Steam accounts can't join lobbies.", 10: "A lobby member has blocked you.",
	11: "You've blocked a lobby member.",
}

var player_name := "Pilot"
var players := {}        # peer id -> name
var in_game := false
var online := false
var transport := "offline"   # "offline" | "enet" | "steam"

var steam: Object = null     # the GodotSteam "Steam" singleton, when it's installed and initialised
var steam_ok := false
var steam_lobby_id := 0
var _steam_pending := ""     # "host" while createLobby is in flight, "join" while joinLobby is
var _ping_cache := 0.0
var _ping_at := -1.0

func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(func(): join_failed.emit("Could not reach host."); leave())
	multiplayer.server_disconnected.connect(func(): leave(); server_lost.emit())
	(func(): Sim.sim_event.connect(_fwd_sim_event)).call_deferred()   # Sim autoload loads after Net
	_init_steam()

func _process(delta: float) -> void:
	if steam_ok:
		steam.run_callbacks()   # lobby signals and SteamMultiplayerPeer's connection callbacks
	_sim_sync(delta)

func solo() -> void:
	leave()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	players = {1: player_name}
	online = false
	transport = "offline"
	lobby_changed.emit()

func host(port := DEFAULT_PORT) -> int:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_PLAYERS)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	players = {1: player_name}
	online = true
	transport = "enet"
	lobby_changed.emit()
	return OK

func join(ip: String, port := DEFAULT_PORT) -> int:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, port)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	online = true
	transport = "enet"
	return OK

func leave() -> void:
	Sim.is_authority = true
	if multiplayer.multiplayer_peer and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if steam_ok and steam_lobby_id != 0:
		steam.leaveLobby(steam_lobby_id)
	steam_lobby_id = 0
	_steam_pending = ""
	players = {}
	in_game = false
	online = false
	transport = "offline"

# ================================================================== Steam

func _init_steam() -> void:
	if DisplayServer.get_name() == "headless" or OS.get_environment("SPACE_NO_STEAM") != "":
		return   # never touch the Steam session from headless/test runs
	if not Engine.has_singleton("Steam"):
		return   # GodotSteam not installed: ENet only
	steam = Engine.get_singleton("Steam")
	# steamInitEx sets SteamAppId/SteamGameId itself, so no steam_appid.txt is needed.
	# Callbacks are pumped in _process rather than embedded.
	var r: Dictionary = steam.steamInitEx(STEAM_APP_ID, false)
	if int(r.get("status", -1)) != 0:   # 0 = STEAM_API_INIT_RESULT_OK
		push_warning("Steam unavailable (%s): %s. Multiplayer falls back to LAN." % [r.get("status"), r.get("verbal", "")])
		steam = null
		return
	steam_ok = true
	if int(ProjectSettings.get_setting("steam/multiplayer_peer/max_channels", 4)) < STEAM_MAX_CHANNELS:
		ProjectSettings.set_setting("steam/multiplayer_peer/max_channels", STEAM_MAX_CHANNELS)
	player_name = String(steam.getPersonaName()).substr(0, 16)
	steam.connect("lobby_created", _on_steam_lobby_created)
	steam.connect("lobby_joined", _on_steam_lobby_joined)
	steam.connect("join_requested", _on_steam_join_requested)
	# Accepting an invite while the game isn't running makes Steam launch it with "+connect_lobby <id>".
	var args := OS.get_cmdline_args()
	var i := args.find("+connect_lobby")
	if i >= 0 and i + 1 < args.size() and args[i + 1].is_valid_int():
		steam_join.call_deferred(int(args[i + 1]))

## Host a Steam lobby: a friends-only lobby your Steam friends can join from the invite dialog or
## "Join game" in their friends list. The peer is created once Steam confirms the lobby.
func steam_host() -> int:
	if not steam_ok:
		return ERR_UNAVAILABLE
	leave()
	_steam_pending = "host"
	steam.createLobby(STEAM_LOBBY_FRIENDS_ONLY, MAX_PLAYERS)
	status_msg.emit("Creating a Steam lobby...")
	return OK

func steam_join(lobby_id: int) -> void:
	if not steam_ok:
		return
	leave()
	_steam_pending = "join"
	steam.joinLobby(lobby_id)
	status_msg.emit("Joining your friend's lobby over Steam...")

## Opens the Steam overlay's invite dialog. (The overlay often won't show when run from the editor:
## friends can still right-click you in their Steam friends list and pick "Join game".)
func steam_invite() -> void:
	if steam_ok and steam_lobby_id != 0:
		steam.activateGameOverlayInviteDialog(steam_lobby_id)

## Steam friends who are online, for the invite picker: [{id, name, status, in_game_app}], friends
## already playing Beach first, then Online, then Away / Busy / Snooze. Offline ones are left out.
const STEAM_FRIEND_FLAG_IMMEDIATE := 4            # Steam.FRIEND_FLAG_IMMEDIATE: your actual friends list
const STEAM_PERSONA_NAMES := {1: "Online", 2: "Busy", 3: "Away", 4: "Snooze", 5: "Online", 6: "Online"}

func steam_online_friends() -> Array:
	var out: Array = []
	if not steam_ok:
		return out
	for i in int(steam.getFriendCount(STEAM_FRIEND_FLAG_IMMEDIATE)):
		var id: int = steam.getFriendByIndex(i, STEAM_FRIEND_FLAG_IMMEDIATE)
		var state: int = steam.getFriendPersonaState(id)
		if not STEAM_PERSONA_NAMES.has(state):
			continue                              # offline or invisible
		var game: Dictionary = steam.getFriendGamePlayed(id)
		var in_game_app: bool = int(game.get("id", 0)) == STEAM_APP_ID
		out.append({"id": id, "name": String(steam.getFriendPersonaName(id)),
			"status": "In Tomorrow's Future" if in_game_app else ("In a game" if int(game.get("id", 0)) != 0 else STEAM_PERSONA_NAMES[state]),
			"rank": 0 if in_game_app else (1 if state in [1, 5, 6] else 2)})
	out.sort_custom(func(a, b): return a.rank < b.rank or (a.rank == b.rank and a.name.naturalnocasecmp_to(b.name) < 0))
	return out

## Invite one friend straight into our lobby (they get a Steam notification: "Join game").
func steam_invite_friend(id: int) -> bool:
	if not steam_ok or steam_lobby_id == 0:
		return false
	return bool(steam.inviteUserToLobby(steam_lobby_id, id))

func _on_steam_lobby_created(result: int, lobby_id: int) -> void:
	if _steam_pending != "host":
		if result == STEAM_RESULT_OK:
			steam.leaveLobby(lobby_id)   # we gave up on hosting before Steam answered
		return
	_steam_pending = ""
	if result != STEAM_RESULT_OK:
		join_failed.emit("Steam couldn't create a lobby (result %d)." % result)
		leave()
		return
	steam_lobby_id = lobby_id
	steam.setLobbyJoinable(lobby_id, true)
	steam.setLobbyData(lobby_id, "game", "tomorrows-future")
	steam.setLobbyData(lobby_id, "name", "%s's rocket" % player_name)
	var peer: MultiplayerPeer = ClassDB.instantiate("SteamMultiplayerPeer")
	# The game is a star: clients only talk to the host, and the host relays (as with ENet).
	peer.set("server_relay", true)
	var err: int = peer.call("create_host", 0)
	if err != OK:
		join_failed.emit("Steam couldn't open a listen socket (error %d)." % err)
		leave()
		return
	multiplayer.multiplayer_peer = peer
	players = {1: player_name}
	online = true
	transport = "steam"
	lobby_changed.emit()
	status_msg.emit("Hosting on Steam. Invite friends, or they can pick \"Join game\" on you in their Steam friends list.")

func _on_steam_lobby_joined(lobby_id: int, _permissions: int, _locked: bool, response: int) -> void:
	# Steam also sends this to the lobby's creator; _steam_pending is "host" then, so it's ignored.
	if _steam_pending != "join":
		return
	_steam_pending = ""
	if response != STEAM_ENTER_SUCCESS:
		join_failed.emit(STEAM_ENTER_REASONS.get(response, "Couldn't join that lobby (Steam response %d)." % response))
		leave()
		return
	steam_lobby_id = lobby_id
	var owner_id: int = steam.getLobbyOwner(lobby_id)
	if owner_id == 0 or owner_id == steam.getSteamID():
		join_failed.emit("That lobby's host has left.")
		leave()
		return
	var peer: MultiplayerPeer = ClassDB.instantiate("SteamMultiplayerPeer")
	peer.set("server_relay", true)
	# Connect to the host only (not every lobby member): same star as ENet. The rest of the
	# handshake is the normal path: connected_to_server -> _on_connected -> srv_register.
	var err: int = peer.call("create_client", owner_id, 0)
	if err != OK:
		join_failed.emit("Steam couldn't connect to the host (error %d)." % err)
		leave()
		return
	multiplayer.multiplayer_peer = peer
	online = true
	transport = "steam"
	status_msg.emit("Connecting to the host over Steam...")

## A friend accepted our invite or clicked "Join game" while we are already running: switch lobbies.
func _on_steam_join_requested(lobby_id: int, _friend_id: int) -> void:
	steam_join(lobby_id)

func my_id() -> int:
	return multiplayer.get_unique_id()

## This machine's LAN (private IPv4) addresses, for friends on the same network to type into JOIN.
func lan_addresses() -> Array:
	var out: Array = []
	for a in IP.get_local_addresses():
		if not a.is_valid_ip_address() or ":" in a:
			continue
		if a.begins_with("192.168.") or a.begins_with("10."):
			out.append(a)
		elif a.begins_with("172."):
			var second := int(a.split(".")[1])
			if second >= 16 and second <= 31:
				out.append(a)
	return out

func _on_connected() -> void:
	Sim.is_authority = false   # the host runs the simulation now; we mirror it
	_tune(1)
	rpc_id(1, "srv_register", player_name)
	joined.emit()

func _on_peer_connected(id: int) -> void:
	_tune(id)

## ENet's packet throttle drops unreliable packets whenever ping wobbles. On a LAN that just
## throws snapshots away, so keep it wide open.
func _tune(id: int) -> void:
	var mp := multiplayer.multiplayer_peer
	if not (mp is ENetMultiplayerPeer):
		return
	var pp: ENetPacketPeer = (mp as ENetMultiplayerPeer).get_peer(id)
	if pp:
		pp.throttle_configure(1000, ENetPacketPeer.PACKET_THROTTLE_SCALE, 0)

## One-way trip to the host in seconds (half the smoothed round trip); 0 for the host itself.
## The client's dead reckoning pushes each snapshot forward by this much.
func latency() -> float:
	var mp := multiplayer.multiplayer_peer
	if multiplayer.is_server():
		return 0.0
	if mp is ENetMultiplayerPeer:
		var pp: ENetPacketPeer = (mp as ENetMultiplayerPeer).get_peer(1)
		if pp == null:
			return 0.0
		return pp.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME) / 2000.0
	if transport == "steam" and steam_ok:
		# Steam's ping is already smoothed; still, only ask twice a second (this runs per snapshot).
		var now := Time.get_ticks_msec() / 1000.0
		if now - _ping_at > 0.5:
			_ping_at = now
			var host_peer: Object = mp.call("get_peer", 1)
			if host_peer:
				var st: Dictionary = steam.getConnectionRealTimeStatus(host_peer.call("get_connection_handle"), 0, true)
				_ping_cache = float(st.get("connection_status", {}).get("ping", 0)) / 2000.0
		return _ping_cache
	return 0.0

func _on_peer_disconnected(id: int) -> void:
	if multiplayer.is_server():
		players.erase(id)
		rpc("cl_lobby", players, in_game)
		lobby_changed.emit()
		peer_left.emit(id)

@rpc("any_peer", "reliable")
func srv_register(pname: String) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	players[id] = pname.substr(0, 16)
	Sim.add_crew(id)
	rpc("cl_lobby", players, in_game)
	lobby_changed.emit()

@rpc("authority", "reliable")
func cl_lobby(p: Dictionary, ig: bool) -> void:
	players = p
	in_game = ig
	lobby_changed.emit()


@rpc("authority", "reliable")
func cl_refused(reason: String) -> void:
	join_failed.emit(reason)
	leave()

# ================================================================== ship poses

signal pose_received(id: int, state: Dictionary)

func local_id() -> int:
	return multiplayer.get_unique_id()

func is_authority() -> bool:
	return multiplayer.is_server()

## True when there is somebody to send poses to.
func has_peers() -> bool:
	return online and not multiplayer.get_peers().is_empty()

## Ship pose snapshot, ~20 Hz, unreliable-ordered on its own channel so a lost packet is never
## re-sent late. Clients send to the host, which relays to the other clients (server_relay).
func send_pose(state: Dictionary) -> void:
	if has_peers():
		rpc("rx_pose", state)

@rpc("any_peer", "unreliable_ordered", "call_remote", 1)
func rx_pose(state: Dictionary) -> void:
	pose_received.emit(multiplayer.get_remote_sender_id(), state)

## Small reliable one-off message to everyone (milestone captions, test handshakes).
signal note_received(id: int, note: Dictionary)

func send_note(note: Dictionary) -> void:
	if has_peers():
		rpc("rx_note", note)

@rpc("any_peer", "reliable")
func rx_note(note: Dictionary) -> void:
	note_received.emit(multiplayer.get_remote_sender_id(), note)

# ================================================================== Sim sync (host authoritative)
## The host owns the simulation (and its event director). Clients forward Sim.request() to the host,
## the host answers with the result, broadcasts Sim.get_net_state() ~3 Hz (reliable) and forwards every
## sim event (warnings, beats...) so the same banners fire everywhere.
const SIM_SYNC_HZ := 3.0
var _sim_acc := 0.0
var _sim_dirty := false
var _req_n := 0

## Client side (called by Sim.request when Sim.is_authority is false).
func sim_remote_request(action: String, args: Dictionary, who: String) -> Dictionary:
	if not online or multiplayer.is_server():
		return {"ok": false, "msg": "no host"}
	_req_n += 1
	rpc_id(1, "srv_sim_request", _req_n, action, args, who)
	return {"ok": true, "pending": true, "req": _req_n, "msg": "sent to host"}

@rpc("any_peer", "reliable")
func srv_sim_request(req: int, action: String, args: Dictionary, who: String) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	Sim.add_crew(sender)
	if who == "" or who == "1":
		who = str(sender)   # clients can't speak as the host
	var r: Dictionary = Sim.request(action, args, who)
	_sim_dirty = true
	rpc_id(sender, "cl_sim_result", req, action, args, r)

@rpc("authority", "reliable")
func cl_sim_result(req: int, action: String, args: Dictionary, result: Dictionary) -> void:
	Sim.request_done.emit(req, action, args, result)

@rpc("authority", "reliable")
func cl_sim_state(d: Dictionary) -> void:
	if multiplayer.is_server():
		return
	Sim.apply_net_state(d)
	Sim.ticked.emit(Sim.core.hud_summary())

@rpc("authority", "reliable")
func cl_sim_event(e: Dictionary) -> void:
	if multiplayer.is_server():
		return
	Sim.dispatch_remote([e])

func _fwd_sim_event(e: Dictionary) -> void:
	if online and multiplayer.is_server() and has_peers():
		rpc("cl_sim_event", e)

func _sim_sync(delta: float) -> void:
	if not online or not multiplayer.is_server() or not has_peers():
		return
	_sim_acc += delta
	if _sim_acc >= 1.0 / SIM_SYNC_HZ or (_sim_dirty and _sim_acc >= 0.1):
		_sim_acc = 0.0
		_sim_dirty = false
		rpc("cl_sim_state", Sim.get_net_state())
