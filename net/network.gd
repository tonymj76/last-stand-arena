extends Node

## Autoload "Net". Owns the connection, the room, and every network message.
##
## The host runs the server and also plays. All messages go through this node
## (it exists on every peer at the same path), and are re-emitted as signals
## that the lobby and game scenes listen to.
##
## Naming: _c_* is sent client -> server, _s_* is sent server -> clients.

const DEFAULT_PORT := 7777
const GAME_SCENE := "res://main.tscn"
const LOBBY_SCENE := "res://lobby.tscn"
const MENU_SCENE := "res://main_menu.tscn"
const LEDGER_PATH := "user://reward_ledger.json"

# Room / connection
signal joined_room
signal join_failed(reason: String)
signal left_room(reason: String)
signal roster_changed(roster: Dictionary)
signal player_joined(peer_id: int)
signal player_left(peer_id: int)
signal all_peers_ready
signal snapshot_received(snapshot: Dictionary)

# Game events (emitted on every peer unless noted)
signal wave_started(wave: int, total: int)
signal wave_cleared(wave: int)
signal status_changed(message: String)
signal enemy_spawned(enemy_id: int, position: Vector2, health: int, speed: float)
signal enemy_states(ids: PackedInt32Array, positions: PackedVector2Array)
signal enemy_health_changed(enemy_id: int, health: int)
signal enemy_died(enemy_id: int, killer_peer: int)
signal player_state(peer_id: int, position: Vector2, aim: float)
signal player_fired(peer_id: int, position: Vector2, rotation: float)
signal player_health_changed(peer_id: int, health: int)
signal scores_changed(scores: Dictionary)
signal match_ended(victory: bool)
signal reward_granted(amount: int, balance: int)

var session: MatchSession      # server only
var roster: Dictionary = {}    # peer_id -> { player_id, name }, mirrored on every peer
var room_code: String = ""
var match_id: String = ""
var in_match: bool = false

var local_player_id: String = ""
var local_name: String = ""
var args: Dictionary = {}      # command-line options passed after "--"

var _pending_room_code: String = ""
var _ready_peers: Dictionary = {}
var _cli_consumed: bool = false


func _ready() -> void:
	args = _parse_cli_args()
	local_player_id = str(args.get("player-id", "p_%08x" % (randi() & 0x7fffffff)))
	local_name = str(args.get("name", "Player%d" % (randi() % 900 + 100)))

	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

	# Server: release the slots of players who stayed away too long.
	var expiry_timer := Timer.new()
	expiry_timer.wait_time = 1.0
	expiry_timer.autostart = true
	expiry_timer.timeout.connect(func():
		if session != null and is_server():
			session.expire_disconnected()
	)
	add_child(expiry_timer)


static func _parse_cli_args() -> Dictionary:
	var result := {}
	for raw in OS.get_cmdline_user_args():
		var arg := raw.trim_prefix("--")
		var eq := arg.find("=")
		if eq == -1:
			result[arg] = "true"
		else:
			result[arg.substr(0, eq)] = arg.substr(eq + 1)
	return result


# =============================================================================
# Connection and rooms
# =============================================================================

func is_server() -> bool:
	return multiplayer.is_server()


func my_id() -> int:
	return multiplayer.get_unique_id()


func is_in_room() -> bool:
	return room_code != ""


func is_online() -> bool:
	return multiplayer.multiplayer_peer is ENetMultiplayerPeer


func display_name_of(peer_id: int) -> String:
	return roster.get(peer_id, {}).get("name", "Player")


## Starts a server on this machine and opens a room in it.
func host_room(port: int = DEFAULT_PORT) -> String:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, Arena.MAX_PLAYERS - 1)
	if err != OK:
		return "Could not host on port %d (is it already in use?)" % port
	multiplayer.multiplayer_peer = peer

	_open_room(str(args.get("room", _generate_room_code())))
	print("[net] hosting room %s on port %d" % [room_code, port])
	joined_room.emit()
	return ""


## Single-player: same code path as hosting, without opening a port.
func start_solo() -> void:
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_open_room("SOLO")
	start_match()


func _open_room(code: String) -> void:
	session = MatchSession.new(RewardService.new(LEDGER_PATH))
	session.room_code = code
	session.add_member(1, local_player_id, local_name)
	room_code = code
	roster = session.roster()
	in_match = false


## Connects to a host and asks to join its room.
func join_room(address: String, port: int, code: String) -> String:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, port)
	if err != OK:
		return "Could not connect to %s:%d" % [address, port]
	multiplayer.multiplayer_peer = peer
	_pending_room_code = code.strip_edges().to_upper()
	return ""


## Leaves the room (or closes it, if hosting) and resets local state.
func leave() -> void:
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_reset()


func _reset() -> void:
	session = null
	roster = {}
	room_code = ""
	match_id = ""
	in_match = false
	_pending_room_code = ""
	_ready_peers.clear()


## Handles --host / --join command-line options once, at startup.
## Returns true if a connection was started.
func try_cli_autoconnect() -> bool:
	if _cli_consumed:
		return false
	_cli_consumed = true
	var port := int(args.get("port", DEFAULT_PORT))
	if args.has("host"):
		return host_room(port) == ""
	if args.has("join"):
		var address := str(args["join"])
		if address == "true":
			address = "127.0.0.1"
		return join_room(address, port, str(args.get("room", ""))) == ""
	return false


func _generate_room_code() -> String:
	const LETTERS := "ABCDEFGHJKLMNPQRSTUVWXYZ"
	var code := ""
	for i in 4:
		code += LETTERS[randi() % LETTERS.length()]
	return code


func _on_connected_to_server() -> void:
	_c_request_join.rpc_id(1, _pending_room_code, local_player_id, local_name)


func _on_connection_failed() -> void:
	leave()
	join_failed.emit("Could not reach the host")


func _on_server_disconnected() -> void:
	leave()
	left_room.emit("The host closed the room")


func _on_peer_disconnected(peer_id: int) -> void:
	if not is_server() or session == null or not session.has_member(peer_id):
		return
	print("[net] peer %d disconnected" % peer_id)
	session.remove_member(peer_id)
	_ready_peers.erase(peer_id)
	_s_roster.rpc(session.roster())
	_s_scores.rpc(session.scores.to_dict())


@rpc("any_peer", "call_remote", "reliable")
func _c_request_join(code: String, player_id: String, display_name: String) -> void:
	if not is_server() or session == null:
		return
	var peer_id := multiplayer.get_remote_sender_id()

	var reason := ""
	if code.strip_edges().to_upper() != room_code:
		reason = "Wrong room code"
	else:
		var stale_peer := session.peer_of_player(player_id)
		reason = session.add_member(peer_id, player_id, display_name.left(16))
		if reason == "" and stale_peer > 1:
			# The player's old connection was replaced. If that client is still
			# alive it is told to leave; a dead one simply times out.
			_ready_peers.erase(stale_peer)
			if stale_peer in multiplayer.get_peers():
				_s_join_rejected.rpc_id(stale_peer, "Signed in from another connection")

	if reason != "":
		_s_join_rejected.rpc_id(peer_id, reason)
		# Give the rejection a moment to arrive before dropping the connection.
		get_tree().create_timer(0.5).timeout.connect(func():
			if multiplayer.multiplayer_peer is ENetMultiplayerPeer and peer_id in multiplayer.get_peers():
				multiplayer.multiplayer_peer.disconnect_peer(peer_id)
		)
		return

	print("[net] peer %d joined as %s (%s)" % [peer_id, display_name, player_id])
	_s_join_accepted.rpc_id(peer_id, session.build_join_payload(peer_id))
	_s_roster.rpc(session.roster())
	_s_scores.rpc(session.scores.to_dict())
	if session.is_in_match():
		# A returning player may not be at full health; tell everyone.
		_s_player_health.rpc(peer_id, session.player_health[peer_id])

	var auto_start := int(args.get("auto-start", 0))
	if auto_start > 0 and not session.is_in_match() and session.members.size() >= auto_start:
		start_match()


@rpc("authority", "call_remote", "reliable")
func _s_join_accepted(payload: Dictionary) -> void:
	room_code = payload.get("room_code", "")
	roster = payload.get("roster", {})
	match_id = payload.get("match_id", "")
	in_match = payload.get("in_match", false)
	joined_room.emit()
	if in_match:
		get_tree().change_scene_to_file(GAME_SCENE)


@rpc("authority", "call_remote", "reliable")
func _s_join_rejected(reason: String) -> void:
	leave()
	join_failed.emit(reason)


@rpc("authority", "call_local", "reliable")
func _s_roster(new_roster: Dictionary) -> void:
	var old_roster := roster
	roster = new_roster
	roster_changed.emit(roster)
	for peer_id in new_roster:
		if not old_roster.has(peer_id):
			player_joined.emit(peer_id)
	for peer_id in old_roster:
		if not new_roster.has(peer_id):
			player_left.emit(peer_id)


# =============================================================================
# Match start
# =============================================================================

## Host only: starts (or restarts) the match for everyone in the room.
func start_match() -> void:
	if not is_server() or session == null:
		return
	var new_id := "m_%d_%04d" % [int(Time.get_unix_time_from_system()), randi() % 10000]
	session.start_match(new_id)
	_ready_peers.clear()
	print("[net] starting match %s with %d player(s)" % [new_id, session.members.size()])
	_s_start_match.rpc(new_id)
	_s_scores.rpc(session.scores.to_dict())


@rpc("authority", "call_local", "reliable")
func _s_start_match(new_match_id: String) -> void:
	match_id = new_match_id
	in_match = true
	get_tree().change_scene_to_file(GAME_SCENE)


## Called by the game scene once it has loaded on this peer.
func notify_scene_ready() -> void:
	if is_server():
		_mark_ready(1)
	else:
		_c_scene_ready.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func _c_scene_ready() -> void:
	if is_server():
		_mark_ready(multiplayer.get_remote_sender_id())


func _mark_ready(peer_id: int) -> void:
	if session == null:
		return
	_ready_peers[peer_id] = true

	# The match is already running: this client joined late or reconnected.
	# Its scene is loaded now, so send the full state; every event sent after
	# this point will be handled by that scene as normal.
	if peer_id != 1 and session.current_wave > 0:
		_s_snapshot.rpc_id(peer_id, _build_snapshot(peer_id))
	for member in session.members:
		if not _ready_peers.has(member):
			return
	all_peers_ready.emit()


## Server: the session's state plus where things are in the scene right now.
func _build_snapshot(peer_id: int) -> Dictionary:
	var snapshot := session.build_join_payload(peer_id)
	var enemy_positions := {}
	for enemy in get_tree().get_nodes_in_group("enemies"):
		enemy_positions[enemy.enemy_id] = enemy.global_position
	snapshot["enemy_positions"] = enemy_positions
	return snapshot

@rpc("authority", "call_remote", "reliable")
func _s_snapshot(snapshot: Dictionary) -> void:
	snapshot_received.emit(snapshot)


# =============================================================================
# Game messages: server -> everyone
# =============================================================================

func broadcast_wave_started(wave: int, total: int) -> void:
	_s_wave_started.rpc(wave, total)

@rpc("authority", "call_local", "reliable")
func _s_wave_started(wave: int, total: int) -> void:
	wave_started.emit(wave, total)


func broadcast_wave_cleared(wave: int) -> void:
	_s_wave_cleared.rpc(wave)

@rpc("authority", "call_local", "reliable")
func _s_wave_cleared(wave: int) -> void:
	wave_cleared.emit(wave)


func broadcast_status(message: String) -> void:
	_s_status.rpc(message)

@rpc("authority", "call_local", "reliable")
func _s_status(message: String) -> void:
	status_changed.emit(message)


func broadcast_enemy_spawned(enemy_id: int, position: Vector2, health: int, speed: float) -> void:
	_s_enemy_spawned.rpc(enemy_id, position, health, speed)

@rpc("authority", "call_local", "reliable")
func _s_enemy_spawned(enemy_id: int, position: Vector2, health: int, speed: float) -> void:
	enemy_spawned.emit(enemy_id, position, health, speed)


## Position updates are sent often and can be dropped, so they are unreliable.
func broadcast_enemy_states(ids: PackedInt32Array, positions: PackedVector2Array) -> void:
	_s_enemy_states.rpc(ids, positions)

@rpc("authority", "call_remote", "unreliable_ordered")
func _s_enemy_states(ids: PackedInt32Array, positions: PackedVector2Array) -> void:
	enemy_states.emit(ids, positions)


func broadcast_enemy_health(enemy_id: int, health: int) -> void:
	_s_enemy_health.rpc(enemy_id, health)

@rpc("authority", "call_local", "reliable")
func _s_enemy_health(enemy_id: int, health: int) -> void:
	enemy_health_changed.emit(enemy_id, health)


func broadcast_enemy_died(enemy_id: int, killer_peer: int) -> void:
	_s_enemy_died.rpc(enemy_id, killer_peer)

@rpc("authority", "call_local", "reliable")
func _s_enemy_died(enemy_id: int, killer_peer: int) -> void:
	enemy_died.emit(enemy_id, killer_peer)


func broadcast_player_health(peer_id: int, health: int) -> void:
	_s_player_health.rpc(peer_id, health)

@rpc("authority", "call_local", "reliable")
func _s_player_health(peer_id: int, health: int) -> void:
	player_health_changed.emit(peer_id, health)


## Server: sends the current scores to every peer.
func broadcast_scores() -> void:
	if session != null:
		_s_scores.rpc(session.scores.to_dict())

@rpc("authority", "call_local", "reliable")
func _s_scores(scores: Dictionary) -> void:
	scores_changed.emit(scores)


func broadcast_match_ended(victory: bool) -> void:
	_s_match_ended.rpc(victory)

@rpc("authority", "call_local", "reliable")
func _s_match_ended(victory: bool) -> void:
	match_ended.emit(victory)


# =============================================================================
# Game messages: client -> server
# =============================================================================

## Sends this player's position and aim. Relayed to the other players.
func send_player_state(position: Vector2, aim: float) -> void:
	if is_server():
		_s_player_state.rpc(1, position, aim)
	else:
		_c_player_state.rpc_id(1, position, aim)

@rpc("any_peer", "call_remote", "unreliable_ordered")
func _c_player_state(position: Vector2, aim: float) -> void:
	if not is_server():
		return
	var peer_id := multiplayer.get_remote_sender_id()
	player_state.emit(peer_id, position, aim)
	_s_player_state.rpc(peer_id, position, aim)

@rpc("authority", "call_remote", "unreliable_ordered")
func _s_player_state(peer_id: int, position: Vector2, aim: float) -> void:
	if peer_id != my_id():
		player_state.emit(peer_id, position, aim)


## Tells the server this player fired. The server spawns the bullet that counts.
func send_fire(position: Vector2, rotation: float) -> void:
	if is_server():
		_s_player_fired.rpc(1, position, rotation)
	else:
		_c_fire.rpc_id(1, position, rotation)

@rpc("any_peer", "call_remote", "reliable")
func _c_fire(position: Vector2, rotation: float) -> void:
	if not is_server():
		return
	var peer_id := multiplayer.get_remote_sender_id()
	player_fired.emit(peer_id, position, rotation)
	_s_player_fired.rpc(peer_id, position, rotation)

@rpc("authority", "call_remote", "reliable")
func _s_player_fired(peer_id: int, position: Vector2, rotation: float) -> void:
	if peer_id != my_id():
		player_fired.emit(peer_id, position, rotation)


## Scores are computed on the server (MatchSession.damage_enemy and
## MatchSession.wave_cleared). A score sent by a client is logged and ignored.
## The message is kept only so the --forge-score debug option can show that.
func submit_score(score: int, kills: int) -> void:
	if not is_server():
		_c_submit_score.rpc_id(1, score, kills)

@rpc("any_peer", "call_remote", "reliable")
func _c_submit_score(score: int, kills: int) -> void:
	if is_server():
		print("[net] ignored client score report from peer %d (score=%d kills=%d)" % [
			multiplayer.get_remote_sender_id(), score, kills
		])


## Asks the server for this player's end-of-match reward.
func claim_reward() -> void:
	if is_server():
		_handle_claim_reward(1)
	else:
		_c_claim_reward.rpc_id(1)

@rpc("any_peer", "call_remote", "reliable")
func _c_claim_reward() -> void:
	if is_server():
		_handle_claim_reward(multiplayer.get_remote_sender_id())

func _handle_claim_reward(peer_id: int) -> void:
	if session == null:
		return
	var result := session.claim_reward(peer_id)
	if result.is_empty():
		return
	print("[net] reward: %s +%d (balance %d)" % [
		session.player_id_of(peer_id), result["amount"], result["balance"]
	])
	if peer_id == my_id():
		_s_reward_granted(result["amount"], result["balance"])
	else:
		_s_reward_granted.rpc_id(peer_id, result["amount"], result["balance"])

@rpc("authority", "call_remote", "reliable")
func _s_reward_granted(amount: int, balance: int) -> void:
	reward_granted.emit(amount, balance)
