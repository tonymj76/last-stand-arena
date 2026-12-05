extends RefCounted

## Replays a list of scenario events (see tests/data/matches.json) against a
## MatchSession, calling it the same way the game scripts do.
##
## This file is the single place that mirrors the client/server protocol.
## If game_manager.gd or net/network.gd change how they call MatchSession,
## update the matching branch here so the scenarios keep reflecting the game.

var session: MatchSession

# What each connected client believes its own totals are.
# Mirrors the `score` and `kills` counters in game_manager.gd.
var client_totals: Dictionary = {}   # peer_id -> { "score": int, "kills": int }

var _next_enemy_id: int = 1


func _init(target: MatchSession = null) -> void:
	session = target if target != null else MatchSession.new()
	session.room_code = "TEST"


func play(events: Array) -> void:
	for event in events:
		apply(event)


func apply(event: Dictionary) -> void:
	var peer := int(event.get("peer", 0))
	match event["type"]:
		"join":
			var reason := session.add_member(peer, event["player_id"], event.get("name", "Tester"))
			if reason == "":
				client_totals[peer] = {"score": 0, "kills": 0}
		"disconnect":
			session.remove_member(peer)
			client_totals.erase(peer)
		"start":
			session.start_match(event["match_id"])
			for member in client_totals:
				client_totals[member] = {"score": 0, "kills": 0}
		"wave_start":
			session.begin_next_wave()
		"kill":
			# Server: the shooter's bullet kills an enemy.
			var enemy_id := _next_enemy_id
			_next_enemy_id += 1
			session.register_enemy(enemy_id, 10)
			session.damage_enemy(enemy_id, 10)
			# Client: adds the points to its own total and reports it.
			if client_totals.has(peer):
				client_totals[peer]["kills"] += 1
				client_totals[peer]["score"] += ScoreRules.KILL_POINTS
				session.submit_score(peer, client_totals[peer]["score"], client_totals[peer]["kills"])
		"wave_cleared":
			session.wave_cleared()
			# Clients: every connected client adds the bonus and reports it.
			for member in client_totals:
				client_totals[member]["score"] += ScoreRules.WAVE_CLEAR_BONUS
				session.submit_score(
					member, client_totals[member]["score"], client_totals[member]["kills"]
				)
		"damage_player":
			session.damage_player(peer, int(event["amount"]))
		"spawn_enemy":
			session.register_enemy(int(event["enemy_id"]), int(event["health"]))
		"damage_enemy":
			session.damage_enemy(int(event["enemy_id"]), int(event["amount"]))
		"submit":
			# A raw score message from a client, with whatever numbers it chose.
			session.submit_score(peer, int(event["score"]), int(event["kills"]))
		"end":
			session.end_match(bool(event["victory"]))
		"claim":
			session.claim_reward(peer)
		_:
			push_error("Unknown scenario event type: %s" % event["type"])
