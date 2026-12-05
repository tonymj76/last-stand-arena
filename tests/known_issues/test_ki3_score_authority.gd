extends "res://tests/support/test_case.gd"

## KI-3: the server stores whatever score a client reports.
## These tests fail on the starting codebase and must pass once KI-3 is fixed.

const Driver := preload("res://tests/support/session_driver.gd")


## Plays one case from scores.json: the real kills and wave clears happen first,
## then the client sends its extra score messages.
func _play_case(case: Dictionary) -> MatchSession:
	var driver := Driver.new()
	driver.apply({"type": "join", "peer": 1, "player_id": "p_test_001", "name": "Tester_Alpha"})
	driver.apply({"type": "join", "peer": 2, "player_id": "p_test_002", "name": "Tester_Bravo"})
	driver.apply({"type": "start", "match_id": "m_test_0201"})
	driver.apply({"type": "wave_start"})
	for i in int(case["kills"]):
		driver.apply({"type": "kill", "peer": 2})
	for i in int(case["waves_cleared"]):
		driver.apply({"type": "wave_cleared"})
		driver.apply({"type": "wave_start"})
	for submission in case["client_submissions"]:
		driver.apply({
			"type": "submit", "peer": 2,
			"score": submission["score"], "kills": submission["kills"],
		})
	return driver.session


func test_scores_match_what_happened_on_the_server() -> void:
	for case in load_json("res://tests/data/scores.json")["cases"]:
		var session := _play_case(case)
		assert_eq(
			session.score_of_player("p_test_002"), int(case["expected_score"]),
			"case '%s' score" % case["name"]
		)
		assert_eq(
			session.kills_of_player("p_test_002"), int(case["expected_kills"]),
			"case '%s' kills" % case["name"]
		)


func test_forged_score_does_not_increase_the_reward() -> void:
	var session := _play_case({
		"kills": 2, "waves_cleared": 0,
		"client_submissions": [{"score": 999999, "kills": 2}],
	})
	session.end_match(false)
	var result := session.claim_reward(2)
	assert_eq(int(result.get("amount", -1)), 20, "reward must be based on the real score of 200")
