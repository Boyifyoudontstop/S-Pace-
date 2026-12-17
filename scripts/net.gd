extends Node
## Multiplayer seam (stub). A later agent adds Steam + ENet here the way CHAZM does
## (C:/Users/jack/Documents/GitHub/CHAZM/scripts/globals/net.gd): SteamMultiplayerPeer behind a
## friends-only lobby, host-authoritative star topology, optional GodotSteam GDExtension.
##
## Game contract already in place:
##   * one player ship scene/script (scripts/ship.gd), built via Game.spawn_ship(peer_id, is_local)
##   * input is separate from simulation: ShipInput.get_state() -> Dictionary, Ship.simulate(dt, state)
##   * Ship.get_net_state() / apply_net_state() carry the syncable ship state
## Remote ships should be spawned with is_local=false and driven by apply_net_state (interpolated).

signal peer_joined(id: int)
signal peer_left(id: int)

var online := false
var players := {}   # peer id -> name

func local_id() -> int:
	return 1

func is_authority() -> bool:
	return true
