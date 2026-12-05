extends "res://tests/support/test_case.gd"

## KI-1: a player who disconnects and comes back loses their place in the match.
## These tests fail on the starting codebase and must pass once KI-1 is fixed.

const Driver := preload("res://tests/support/session_driver.gd")


func _play_reconnect_scenario() -> Dictionary:
	var scenario: Dictionary = load_json("res://tests/data/matches.json")["scenarios"]["reconnect_mid_match"]
	var driver := Driver.new()
	driver.play(scenario["events"])
	return {"session": driver.session, "expected": scenario["expected"]}


func test_score_and_kills_survive_a_reconnect() -> void:
	var run := _play_reconnect_scenario()
	var session: MatchSession = run["session"]
	var expected: Dictionary = run["expected"]["p_test_002"]
	assert_eq(session.score_of_player("p_test_002"), int(expected["score"]), "score after reconnect")
	assert_eq(session.kills_of_player("p_test_002"), int(expected["kills"]), "kills after reconnect")


func test_health_survives_a_reconnect() -> void:
	var run := _play_reconnect_scenario()
	var session: MatchSession = run["session"]
	var peer := session.peer_of_player("p_test_002")
	assert_eq(
		int(session.player_health.get(peer, -1)),
		int(run["expected"]["p_test_002"]["health"]),
		"health after reconnect"
	)


func test_other_players_are_unaffected_by_a_reconnect() -> void:
	var run := _play_reconnect_scenario()
	var session: MatchSession = run["session"]
	assert_eq(session.score_of_player("p_test_001"), int(run["expected"]["p_test_001"]["score"]))
	assert_eq(session.members.size(), 2, "the returning player must not take a second slot")
