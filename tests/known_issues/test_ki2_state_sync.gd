extends "res://tests/support/test_case.gd"

## KI-2: a client that joins a running match is not told the current match state.
## These tests fail on the starting codebase and must pass once KI-2 is fixed.
##
## The expected snapshot format is defined in docs/TECHNICAL_REQUIREMENTS.md (FR-2).

const Driver := preload("res://tests/support/session_driver.gd")


func _late_join() -> Dictionary:
	var scenario: Dictionary = load_json("res://tests/data/matches.json")["scenarios"]["late_join_in_wave_two"]
	var driver := Driver.new()
	driver.play(scenario["events"])
	return {
		"session": driver.session,
		"payload": driver.session.build_join_payload(9),
		"expected": scenario["expected_snapshot"],
	}


func test_join_payload_reports_current_wave_and_phase() -> void:
	var run := _late_join()
	var payload: Dictionary = run["payload"]
	assert_eq(int(payload.get("wave", -1)), int(run["expected"]["wave"]), "wave")
	assert_eq(int(payload.get("phase", -1)), MatchSession.Phase.PLAYING, "phase")


func test_join_payload_lists_living_enemies_with_health() -> void:
	var run := _late_join()
	var enemies: Dictionary = run["payload"].get("enemies", {})
	assert_eq(enemies.size(), int(run["expected"]["enemy_count"]), "enemy count")
	assert_has(enemies, 102, "damaged enemy")
	if enemies.has(102):
		assert_eq(int(enemies[102]["health"]), int(run["expected"]["enemy_102_health"]), "enemy 102 health")


func test_join_payload_includes_player_health() -> void:
	var run := _late_join()
	var health: Dictionary = run["payload"].get("player_health", {})
	assert_eq(int(health.get(2, -1)), int(run["expected"]["bravo_health"]), "Bravo health")
	assert_eq(int(health.get(1, -1)), 100, "Alpha health")


func test_join_payload_includes_scores() -> void:
	var run := _late_join()
	var scores: Dictionary = run["payload"].get("scores", {})
	assert_eq(int(scores.get(1, {}).get("score", -1)), int(run["expected"]["alpha_score"]), "Alpha score")
	assert_eq(int(scores.get(2, {}).get("score", -1)), int(run["expected"]["bravo_score"]), "Bravo score")
