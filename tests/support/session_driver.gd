extends RefCounted

## Replays a list of scenario events (see tests/data/matches.json) against a
## MatchSession, calling it the same way the game scripts do.
##
## This file is the single place that mirrors the client/server protocol.
## If game_manager.gd or net/network.gd change how they call MatchSession,
## update the matching branch here so the scenarios keep reflecting the game.

var session: MatchSession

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
			session.add_member(peer, event["player_id"], event.get("name", "Tester"))
		"disconnect":
			session.remove_member(peer)
		"start":
			session.start_match(event["match_id"])
		"wave_start":
			session.begin_next_wave()
		"kill":
			# Server: the shooter's bullet kills an enemy; the server credits the kill.
			var enemy_id := _next_enemy_id
			_next_enemy_id += 1
			session.register_enemy(enemy_id, 10)
			session.damage_enemy(enemy_id, 10, peer)
		"wave_cleared":
			# Server: pays the wave bonus itself.
			session.wave_cleared()
		"damage_player":
			session.damage_player(peer, int(event["amount"]))
		"spawn_enemy":
			session.register_enemy(int(event["enemy_id"]), int(event["health"]))
		"damage_enemy":
			session.damage_enemy(int(event["enemy_id"]), int(event["amount"]))
		"submit":
			# A raw score message from a client. The server no longer acts on
			# these (see Net._c_submit_score), so nothing reaches the session.
			pass
		"end":
			session.end_match(bool(event["victory"]))
		"claim":
			session.claim_reward(peer)
		_:
			push_error("Unknown scenario event type: %s" % event["type"])
