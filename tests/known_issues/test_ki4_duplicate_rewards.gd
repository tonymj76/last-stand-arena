extends "res://tests/support/test_case.gd"

## KI-4: the same reward can be paid more than once.
## These tests fail on the starting codebase and must pass once KI-4 is fixed.

const Driver := preload("res://tests/support/session_driver.gd")


## A finished match in which peer 2 earned the kills and wave bonuses in `case`.
func _finished_session(case: Dictionary) -> MatchSession:
	var driver := Driver.new()
	driver.apply({"type": "join", "peer": 2, "player_id": case["player_id"], "name": "Tester"})
	driver.apply({"type": "start", "match_id": case["match_id"]})
	driver.apply({"type": "wave_start"})
	for i in int(case["kills"]):
		driver.apply({"type": "kill", "peer": 2})
	for i in int(case["waves_cleared"]):
		driver.apply({"type": "wave_cleared"})
		driver.apply({"type": "wave_start"})
	driver.apply({"type": "end", "victory": bool(case["victory"])})
	return driver.session


func test_each_player_is_paid_once_per_match() -> void:
	for case in load_json("res://tests/data/rewards.json")["cases"]:
		var session := _finished_session(case)
		for i in int(case["claim_requests"]):
			session.claim_reward(2)
		assert_eq(
			session.rewards.grant_count(case["player_id"], case["match_id"]),
			int(case["expected_grants"]),
			"case '%s' ledger entries" % case["name"]
		)
		assert_eq(
			session.rewards.balance_of(case["player_id"]),
			int(case["expected_balance"]),
			"case '%s' balance" % case["name"]
		)


func test_repeated_claim_returns_the_original_result() -> void:
	var session := _finished_session({
		"player_id": "p_test_001", "match_id": "m_test_0110", "kills": 10, "waves_cleared": 0, "victory": false,
	})
	var first := session.claim_reward(2)
	var second := session.claim_reward(2)
	assert_eq(int(second.get("balance", -1)), int(first["balance"]), "balance unchanged by the repeat")


func test_reward_service_ignores_a_repeated_grant() -> void:
	var rewards := RewardService.new()
	rewards.grant("p_test_001", "m_test_0111", 100)
	rewards.grant("p_test_001", "m_test_0111", 100)
	assert_eq(rewards.balance_of("p_test_001"), 100)
	assert_eq(rewards.ledger.size(), 1)


func test_claim_after_reconnect_does_not_pay_again() -> void:
	var session := _finished_session({
		"player_id": "p_test_002", "match_id": "m_test_0112", "kills": 10, "waves_cleared": 0, "victory": false,
	})
	session.claim_reward(2)
	# Same player comes back on a new connection and claims again.
	session.remove_member(2)
	session.add_member(8, "p_test_002", "Tester")
	session.claim_reward(8)
	assert_eq(session.rewards.grant_count("p_test_002", "m_test_0112"), 1)
