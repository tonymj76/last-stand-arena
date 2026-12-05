class_name MatchSession
extends RefCounted

## Server-side model of one room and the match played in it.
## Holds no scene nodes, so it can be driven directly from tests.

enum Phase { LOBBY, STARTING, PLAYING, INTERMISSION, GAME_OVER, VICTORY }

const PLAYER_MAX_HEALTH := 100

var room_code: String = ""
var match_id: String = ""
var phase: Phase = Phase.LOBBY
var current_wave: int = 0

var members: Dictionary = {}        # peer_id -> { "player_id": String, "name": String }
var player_health: Dictionary = {}  # peer_id -> int
var enemies: Dictionary = {}        # enemy_id -> int (health)

var scores := ScoreBoard.new()
var rewards: RewardService


func _init(reward_service: RewardService = null) -> void:
	rewards = reward_service if reward_service != null else RewardService.new()


# --- Room membership ---------------------------------------------------------

## Adds a connection to the room. Returns "" on success or a reason on failure.
func add_member(peer_id: int, player_id: String, display_name: String) -> String:
	if members.has(peer_id):
		return "Already in room"
	if members.size() >= Arena.MAX_PLAYERS:
		return "Room is full"

	members[peer_id] = {"player_id": player_id, "name": display_name}
	scores.add_player(peer_id)
	player_health[peer_id] = PLAYER_MAX_HEALTH
	return ""


## Called when a connection drops or leaves.
# TODO: everything about the player is dropped here; a player who comes back
# is treated as a brand new member.
func remove_member(peer_id: int) -> void:
	members.erase(peer_id)
	scores.remove_player(peer_id)
	player_health.erase(peer_id)


func has_member(peer_id: int) -> bool:
	return members.has(peer_id)


func roster() -> Dictionary:
	return members.duplicate(true)


func player_id_of(peer_id: int) -> String:
	return members.get(peer_id, {}).get("player_id", "")


## The peer currently connected for a player id, or 0 if there is none.
func peer_of_player(player_id: String) -> int:
	for peer_id in members:
		if members[peer_id]["player_id"] == player_id:
			return peer_id
	return 0


func score_of_player(player_id: String) -> int:
	return scores.get_score(peer_of_player(player_id))


func kills_of_player(player_id: String) -> int:
	return scores.get_kills(peer_of_player(player_id))


## Sent to a client when its join request is accepted.
# TODO: only room info is sent; a client joining a running match gets no
# wave, enemy, health or score state.
func build_join_payload(_peer_id: int) -> Dictionary:
	return {
		"room_code": room_code,
		"roster": roster(),
		"in_match": is_in_match(),
		"match_id": match_id,
	}


# --- Match flow --------------------------------------------------------------

func is_in_match() -> bool:
	return phase != Phase.LOBBY


func is_finished() -> bool:
	return phase == Phase.GAME_OVER or phase == Phase.VICTORY


func start_match(new_match_id: String) -> void:
	match_id = new_match_id
	phase = Phase.STARTING
	current_wave = 0
	enemies.clear()
	scores.reset()
	for peer_id in members:
		player_health[peer_id] = PLAYER_MAX_HEALTH


## Advances to the next wave and returns its parameters ({} if not allowed).
func begin_next_wave() -> Dictionary:
	if phase != Phase.STARTING and phase != Phase.INTERMISSION:
		return {}
	if current_wave >= WaveConfig.wave_total():
		return {}
	current_wave += 1
	phase = Phase.PLAYING
	return WaveConfig.params(current_wave)


## Marks the current wave as cleared. Returns true if it was the final wave.
func wave_cleared() -> bool:
	if phase != Phase.PLAYING:
		return false
	if current_wave >= WaveConfig.wave_total():
		phase = Phase.VICTORY
		return true
	phase = Phase.INTERMISSION
	return false


func end_match(victory: bool) -> void:
	if is_finished():
		return
	phase = Phase.VICTORY if victory else Phase.GAME_OVER


# --- Enemies -----------------------------------------------------------------

func register_enemy(enemy_id: int, health: int) -> void:
	enemies[enemy_id] = health


## Applies damage and returns the remaining health (-1 if the enemy is unknown).
func damage_enemy(enemy_id: int, amount: int) -> int:
	if not enemies.has(enemy_id) or amount <= 0:
		return -1
	var remaining := maxi(int(enemies[enemy_id]) - amount, 0)
	if remaining == 0:
		enemies.erase(enemy_id)
	else:
		enemies[enemy_id] = remaining
	return remaining


# --- Players -----------------------------------------------------------------

## Applies damage to a player and returns the remaining health.
func damage_player(peer_id: int, amount: int) -> int:
	if not player_health.has(peer_id) or amount <= 0:
		return int(player_health.get(peer_id, 0))
	player_health[peer_id] = maxi(int(player_health[peer_id]) - amount, 0)
	return player_health[peer_id]


func is_everyone_dead() -> bool:
	if player_health.is_empty():
		return true
	for peer_id in player_health:
		if int(player_health[peer_id]) > 0:
			return false
	return true


# --- Scoring -----------------------------------------------------------------

## Handles a score report from a client.
func submit_score(peer_id: int, score: int, kills: int) -> void:
	if not is_in_match():
		return
	scores.submit(peer_id, score, kills)


# --- Rewards -----------------------------------------------------------------

## Pays the end-of-match reward to a player.
## Returns { "amount": int, "balance": int }, or {} if the claim is not valid.
func claim_reward(peer_id: int) -> Dictionary:
	if not is_finished() or not members.has(peer_id):
		return {}
	var player_id := player_id_of(peer_id)
	var amount := RewardService.compute_amount(
		scores.get_score(peer_id), phase == Phase.VICTORY
	)
	var balance := rewards.grant(player_id, match_id, amount)
	return {"amount": amount, "balance": balance}
