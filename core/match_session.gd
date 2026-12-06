class_name MatchSession
extends RefCounted

## Server-side model of one room and the match played in it.
## Holds no scene nodes, so it can be driven directly from tests.

enum Phase { LOBBY, STARTING, PLAYING, INTERMISSION, GAME_OVER, VICTORY }

const PLAYER_MAX_HEALTH := 100
## How long a dropped player's slot is kept, in seconds.
const RECONNECT_GRACE_SECONDS := 30.0

var room_code: String = ""
var match_id: String = ""
var phase: Phase = Phase.LOBBY
var current_wave: int = 0

var members: Dictionary = {}        # peer_id -> { "player_id": String, "name": String }
var player_health: Dictionary = {}  # peer_id -> int
var enemies: Dictionary = {}        # enemy_id -> { "health": int, "max_health": int }

## Players who dropped out of a running match and may still come back.
## player_id -> { "name", "score", "kills", "health", "left_at" }
var disconnected: Dictionary = {}

var scores := ScoreBoard.new()
var rewards: RewardService


func _init(reward_service: RewardService = null) -> void:
	rewards = reward_service if reward_service != null else RewardService.new()


# --- Room membership ---------------------------------------------------------

## Adds a connection to the room. Returns "" on success or a reason on failure.
func add_member(peer_id: int, player_id: String, display_name: String) -> String:
	if members.has(peer_id):
		return "Already in room"

	# The same player on a second connection means the first one is stale
	# (for example the client crashed and the server has not noticed yet).
	# Retire the old connection so the player resumes on the new one.
	var stale_peer := peer_of_player(player_id)
	if stale_peer != 0:
		remove_member(stale_peer)

	expire_disconnected()
	var returning: bool = disconnected.has(player_id)
	# A held slot still counts towards the room size, except the one being resumed.
	var held_slots := disconnected.size() - (1 if returning else 0)
	if members.size() + held_slots >= Arena.MAX_PLAYERS:
		return "Room is full"

	members[peer_id] = {"player_id": player_id, "name": display_name}

	if returning:
		# Same player on a new connection: give them back what they had.
		var saved: Dictionary = disconnected[player_id]
		disconnected.erase(player_id)
		scores.restore(peer_id, saved)
		player_health[peer_id] = int(saved["health"])
	else:
		scores.add_player(peer_id)
		player_health[peer_id] = PLAYER_MAX_HEALTH
	return ""


## Called when a connection drops or leaves.
## During a match the player's score, kills and health are set aside for
## RECONNECT_GRACE_SECONDS so they can resume with a new connection.
func remove_member(peer_id: int) -> void:
	if not members.has(peer_id):
		return
	if is_in_match():
		var entry := scores.get_entry(peer_id)
		disconnected[members[peer_id]["player_id"]] = {
			"name": members[peer_id]["name"],
			"score": int(entry.get("score", 0)),
			"kills": int(entry.get("kills", 0)),
			"health": int(player_health.get(peer_id, PLAYER_MAX_HEALTH)),
			"left_at": _now(),
		}
	members.erase(peer_id)
	scores.remove_player(peer_id)
	player_health.erase(peer_id)


## Releases the slots of players who have been gone longer than the grace period.
func expire_disconnected() -> void:
	var now := _now()
	for player_id in disconnected.keys():
		if now - float(disconnected[player_id]["left_at"]) > RECONNECT_GRACE_SECONDS:
			disconnected.erase(player_id)


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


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
	if disconnected.has(player_id):
		return int(disconnected[player_id]["score"])
	return scores.get_score(peer_of_player(player_id))


func kills_of_player(player_id: String) -> int:
	if disconnected.has(player_id):
		return int(disconnected[player_id]["kills"])
	return scores.get_kills(peer_of_player(player_id))


## Everything a client needs to show the room and the match as they are now.
## Sent when a join is accepted, and again once the joining client's game
## scene has loaded.
func build_join_payload(_peer_id: int) -> Dictionary:
	return {
		"room_code": room_code,
		"roster": roster(),
		"in_match": is_in_match(),
		"match_id": match_id,
		"wave": current_wave,
		"wave_total": WaveConfig.wave_total(),
		"phase": phase,
		"scores": scores.to_dict(),
		"player_health": player_health.duplicate(),
		"enemies": enemies.duplicate(true),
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
	disconnected.clear()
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


## Marks the current wave as cleared and pays the wave bonus to every player
## in the match. Returns true if it was the final wave.
func wave_cleared() -> bool:
	if phase != Phase.PLAYING:
		return false
	for peer_id in members:
		scores.add_points(peer_id, ScoreRules.WAVE_CLEAR_BONUS)
	for player_id in disconnected:
		disconnected[player_id]["score"] += ScoreRules.WAVE_CLEAR_BONUS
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
	enemies[enemy_id] = {"health": health, "max_health": health}


## Applies damage and returns the remaining health (-1 if the enemy is unknown).
## If the hit kills the enemy, the kill is credited to `shooter_peer` here,
## on the server, which is the only place scores change.
func damage_enemy(enemy_id: int, amount: int, shooter_peer: int = 0) -> int:
	if not enemies.has(enemy_id) or amount <= 0:
		return -1
	var remaining := maxi(int(enemies[enemy_id]["health"]) - amount, 0)
	if remaining == 0:
		enemies.erase(enemy_id)
		scores.add_kill(shooter_peer)
	else:
		enemies[enemy_id]["health"] = remaining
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


# --- Rewards -----------------------------------------------------------------

## Pays the end-of-match reward to a player.
## Returns { "amount": int, "balance": int }, or {} if the claim is not valid.
func claim_reward(peer_id: int) -> Dictionary:
	if not is_finished() or not members.has(peer_id):
		return {}
	var player_id := player_id_of(peer_id)

	# Already paid for this match: answer with the original result.
	var existing := rewards.find_grant(player_id, match_id)
	if not existing.is_empty():
		return {
			"amount": int(existing["amount"]),
			"balance": rewards.balance_of(player_id),
			"already_claimed": true,
		}

	var amount := RewardService.compute_amount(
		scores.get_score(peer_id), phase == Phase.VICTORY
	)
	var balance := rewards.grant(player_id, match_id, amount)
	return {"amount": amount, "balance": balance}
