extends Node

## Runs one match inside the game scene.
## Every peer runs this script; the parts marked "server" only act on the host.

signal score_changed(value: int)
signal kills_changed(value: int)
signal wave_changed(current: int, maximum: int)
signal status_changed(message: String)
signal scoreboard_changed(scores: Dictionary)
signal match_finished(victory: bool)
signal reward_received(amount: int, balance: int)
signal local_player_spawned(player: Node)

const PLAYER_SCENE := preload("res://player.tscn")
const BULLET_SCENE := preload("res://Bullet.tscn")
const READY_TIMEOUT := 5.0

@onready var spawner = $"../EnemySpawner"
@onready var players_root: Node2D = $"../Players"
@onready var bullets_root: Node2D = $"../Bullets"

var players: Dictionary = {}   # peer_id -> player node
var local_player: Node = null
var finished: bool = false

var _server_started: bool = false


func _ready() -> void:
	Net.player_joined.connect(_on_player_joined)
	Net.player_left.connect(_on_player_left)
	Net.wave_started.connect(_on_wave_started)
	Net.status_changed.connect(func(message): status_changed.emit(message))
	Net.player_state.connect(_on_player_state)
	Net.player_fired.connect(_on_player_fired)
	Net.player_health_changed.connect(_on_player_health_changed)
	Net.scores_changed.connect(_on_scores_changed)
	Net.snapshot_received.connect(_on_snapshot_received)
	Net.match_ended.connect(_on_match_ended)
	Net.reward_granted.connect(func(amount, balance): reward_received.emit(amount, balance))

	var peer_ids := Net.roster.keys()
	peer_ids.sort()
	for peer_id in peer_ids:
		_spawn_player(peer_id)

	if Net.is_server():
		spawner.wave_cleared.connect(_server_on_wave_cleared)
		Net.all_peers_ready.connect(_server_begin)
		get_tree().create_timer(READY_TIMEOUT).timeout.connect(_server_begin)

	Net.notify_scene_ready()

	if Net.args.has("forge-score"):
		# Debug aid for reproducing KI-3 (see docs/TECHNICAL_REQUIREMENTS.md).
		get_tree().create_timer(3.0).timeout.connect(func():
			Net.submit_score(int(Net.args["forge-score"]), 0)
		)


# --- Players -----------------------------------------------------------------

func _spawn_player(peer_id: int) -> void:
	if players.has(peer_id):
		return
	var player = PLAYER_SCENE.instantiate()
	player.name = "Player_%d" % peer_id
	player.peer_id = peer_id
	player.display_name = Net.display_name_of(peer_id)
	player.position = Arena.PLAYER_SPAWNS[players.size() % Arena.PLAYER_SPAWNS.size()]
	players_root.add_child(player)
	players[peer_id] = player

	if peer_id == Net.my_id():
		local_player = player
		player.fired.connect(_on_local_fired)
		local_player_spawned.emit(player)


func _on_player_joined(peer_id: int) -> void:
	_spawn_player(peer_id)


func _on_player_left(peer_id: int) -> void:
	if players.has(peer_id):
		players[peer_id].queue_free()
		players.erase(peer_id)
	if Net.is_server():
		_server_check_all_dead()


func _on_player_state(peer_id: int, position: Vector2, aim: float) -> void:
	if players.has(peer_id):
		players[peer_id].set_remote_state(position, aim)


func _on_player_health_changed(peer_id: int, health: int) -> void:
	if players.has(peer_id):
		players[peer_id].apply_health(health)


# --- Shooting ----------------------------------------------------------------

func _on_local_fired(position: Vector2, rotation: float) -> void:
	_spawn_bullet(Net.my_id(), position, rotation)
	Net.send_fire(position, rotation)


func _on_player_fired(peer_id: int, position: Vector2, rotation: float) -> void:
	_spawn_bullet(peer_id, position, rotation)
	if players.has(peer_id):
		players[peer_id].play_fire_effects()


func _spawn_bullet(shooter_peer: int, position: Vector2, rotation: float) -> void:
	var bullet = BULLET_SCENE.instantiate()
	bullet.shooter_peer = shooter_peer
	# Only the server's copy of a bullet deals damage.
	bullet.deals_damage = Net.is_server()
	bullets_root.add_child(bullet)
	bullet.global_position = position
	bullet.global_rotation = rotation


# --- Waves (server) ----------------------------------------------------------

func _server_begin() -> void:
	if _server_started or finished:
		return
	_server_started = true
	_server_next_wave()


func _server_next_wave() -> void:
	var params := Net.session.begin_next_wave()
	if params.is_empty():
		return
	print("[game] starting wave ", Net.session.current_wave)
	Net.broadcast_wave_started(Net.session.current_wave, WaveConfig.wave_total())
	Net.broadcast_status("")
	spawner.start_wave(params["count"], params["health"], params["speed"], params["interval"])


func _server_on_wave_cleared() -> void:
	if Net.session.phase != MatchSession.Phase.PLAYING:
		return
	var wave := Net.session.current_wave
	var was_final := Net.session.wave_cleared()  # also pays the wave bonus
	Net.broadcast_wave_cleared(wave)
	Net.broadcast_scores()

	if was_final:
		Net.broadcast_status("All waves completed!")
		_server_end_match(true)
		return

	for remaining in range(WaveConfig.INTERMISSION_SECONDS, 0, -1):
		Net.broadcast_status("Wave %d complete! Next wave in %d" % [wave, remaining])
		await get_tree().create_timer(1.0).timeout
		if Net.session == null or Net.session.phase != MatchSession.Phase.INTERMISSION:
			return
	_server_next_wave()


## Server: called by an enemy when it hits a player.
func server_damage_player(peer_id: int, amount: int) -> void:
	if finished or not players.has(peer_id):
		return
	var player = players[peer_id]
	if not player.can_take_damage():
		return
	var health := Net.session.damage_player(peer_id, amount)
	Net.broadcast_player_health(peer_id, health)
	_server_check_all_dead()


func _server_check_all_dead() -> void:
	if finished or Net.session == null or not _server_started:
		return
	if Net.session.is_everyone_dead():
		_server_end_match(false)


func _server_end_match(victory: bool) -> void:
	if Net.session == null or finished:
		return
	Net.session.end_match(victory)
	spawner.stop_spawning()
	print("[game] match ended, victory=", victory, " scores=", Net.session.scores.to_dict())
	Net.broadcast_status("")
	Net.broadcast_match_ended(victory)


# --- Events on every peer ----------------------------------------------------

func _on_wave_started(wave: int, total: int) -> void:
	wave_changed.emit(wave, total)


## Scores come from the server; this peer only displays them.
func _on_scores_changed(scores: Dictionary) -> void:
	scoreboard_changed.emit(scores)
	var mine: Dictionary = scores.get(Net.my_id(), {})
	score_changed.emit(int(mine.get("score", 0)))
	kills_changed.emit(int(mine.get("kills", 0)))


## Full match state, received when this client joined a match already running.
func _on_snapshot_received(snapshot: Dictionary) -> void:
	wave_changed.emit(int(snapshot["wave"]), int(snapshot["wave_total"]))

	var positions: Dictionary = snapshot.get("enemy_positions", {})
	for enemy_id in snapshot["enemies"]:
		var enemy: Dictionary = snapshot["enemies"][enemy_id]
		spawner.restore_enemy(
			enemy_id,
			positions.get(enemy_id, Arena.SIZE / 2.0),
			int(enemy["health"]),
			int(enemy["max_health"])
		)

	for peer_id in snapshot["player_health"]:
		if players.has(peer_id):
			players[peer_id].apply_health(int(snapshot["player_health"][peer_id]))

	_on_scores_changed(snapshot["scores"])

	var phase := int(snapshot["phase"])
	if phase == MatchSession.Phase.VICTORY or phase == MatchSession.Phase.GAME_OVER:
		_on_match_ended(phase == MatchSession.Phase.VICTORY)


func _on_match_ended(victory: bool) -> void:
	finished = true
	match_finished.emit(victory)
	if Net.args.has("bot"):
		Net.claim_reward()
