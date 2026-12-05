extends "res://tests/support/test_case.gd"

const Driver := preload("res://tests/support/session_driver.gd")


func _session_with_players(count: int) -> MatchSession:
	var session := MatchSession.new()
	session.room_code = "TEST"
	for i in count:
		session.add_member(i + 1, "p_test_%03d" % (i + 1), "Tester%d" % (i + 1))
	return session


func test_room_accepts_up_to_four_players() -> void:
	var session := _session_with_players(4)
	assert_eq(session.members.size(), 4)
	assert_eq(session.add_member(5, "p_test_005", "Tester_Echo"), "Room is full")
	assert_eq(session.members.size(), 4)


func test_same_connection_cannot_join_twice() -> void:
	var session := _session_with_players(1)
	assert_eq(session.add_member(1, "p_test_001", "Tester_Alpha"), "Already in room")


func test_roster_lists_ids_and_names() -> void:
	var session := _session_with_players(2)
	var roster := session.roster()
	assert_eq(roster[2]["player_id"], "p_test_002")
	assert_eq(session.peer_of_player("p_test_002"), 2)
	assert_eq(session.peer_of_player("p_unknown"), 0)


func test_match_runs_through_five_waves_to_victory() -> void:
	var session := _session_with_players(2)
	session.start_match("m_test_0001")
	for wave in range(1, 6):
		var params := session.begin_next_wave()
		assert_eq(params["count"], WaveConfig.WAVE_COUNTS[wave - 1], "wave %d size" % wave)
		assert_eq(session.current_wave, wave)
		var was_final := session.wave_cleared()
		assert_eq(was_final, wave == 5, "wave %d final flag" % wave)
	assert_eq(session.phase, MatchSession.Phase.VICTORY)
	assert_true(session.begin_next_wave().is_empty(), "no sixth wave")


func test_next_wave_cannot_start_while_one_is_running() -> void:
	var session := _session_with_players(1)
	session.start_match("m_test_0001")
	session.begin_next_wave()
	assert_true(session.begin_next_wave().is_empty())
	assert_eq(session.current_wave, 1)


func test_enemy_dies_when_health_reaches_zero() -> void:
	var session := _session_with_players(1)
	session.register_enemy(1, 30)
	assert_eq(session.damage_enemy(1, 10), 20)
	assert_eq(session.damage_enemy(1, 50), 0)
	assert_eq(session.damage_enemy(1, 10), -1, "dead enemy cannot be hit again")
	assert_eq(session.damage_enemy(99, 10), -1, "unknown enemy")


func test_match_is_lost_when_every_player_is_dead() -> void:
	var session := _session_with_players(2)
	session.start_match("m_test_0001")
	session.damage_player(1, 100)
	assert_false(session.is_everyone_dead(), "one player still alive")
	session.damage_player(2, 250)
	assert_eq(session.player_health[2], 0, "health never goes below zero")
	assert_true(session.is_everyone_dead())


func test_reward_cannot_be_claimed_before_the_match_ends() -> void:
	var session := _session_with_players(1)
	session.start_match("m_test_0001")
	session.begin_next_wave()
	assert_true(session.claim_reward(1).is_empty())
	assert_eq(session.rewards.balance_of("p_test_001"), 0)


func test_reward_is_paid_after_the_match_ends() -> void:
	var driver := Driver.new()
	driver.play([
		{"type": "join", "peer": 1, "player_id": "p_test_001", "name": "Tester_Alpha"},
		{"type": "start", "match_id": "m_test_0001"},
		{"type": "wave_start"},
		{"type": "kill", "peer": 1}, {"type": "kill", "peer": 1}, {"type": "kill", "peer": 1},
		{"type": "wave_cleared"},
		{"type": "wave_start"},
		{"type": "wave_cleared"},
		{"type": "end", "victory": true},
	])
	var result := driver.session.claim_reward(1)
	assert_eq(result["amount"], 230)
	assert_eq(result["balance"], 230)


func test_starting_a_new_match_resets_scores_and_health() -> void:
	var driver := Driver.new()
	driver.play([
		{"type": "join", "peer": 1, "player_id": "p_test_001", "name": "Tester_Alpha"},
		{"type": "start", "match_id": "m_test_0001"},
		{"type": "wave_start"},
		{"type": "kill", "peer": 1}, {"type": "kill", "peer": 1},
		{"type": "damage_player", "peer": 1, "amount": 60},
		{"type": "start", "match_id": "m_test_0002"},
	])
	var session := driver.session
	assert_eq(session.scores.get_score(1), 0)
	assert_eq(session.player_health[1], 100)
	assert_eq(session.current_wave, 0)


func test_clean_match_scenario_from_sample_data() -> void:
	var scenario: Dictionary = load_json("res://tests/data/matches.json")["scenarios"]["clean_two_player_victory"]
	var driver := Driver.new()
	driver.play(scenario["events"])
	for player_id in scenario["expected"]:
		var expected: Dictionary = scenario["expected"][player_id]
		assert_eq(driver.session.score_of_player(player_id), int(expected["score"]), "%s score" % player_id)
		assert_eq(driver.session.kills_of_player(player_id), int(expected["kills"]), "%s kills" % player_id)
