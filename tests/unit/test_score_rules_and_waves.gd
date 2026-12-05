extends "res://tests/support/test_case.gd"


func test_expected_score_combines_kills_and_wave_bonuses() -> void:
	assert_eq(ScoreRules.expected_score(0, 0), 0)
	assert_eq(ScoreRules.expected_score(3, 0), 300)
	assert_eq(ScoreRules.expected_score(3, 2), 1300)


func test_there_are_five_waves() -> void:
	assert_eq(WaveConfig.wave_total(), 5)


func test_waves_get_harder() -> void:
	var first := WaveConfig.params(1)
	var last := WaveConfig.params(5)
	assert_eq(first["count"], 5)
	assert_eq(last["count"], 20)
	assert_true(last["health"] > first["health"], "later enemies have more health")
	assert_true(last["speed"] > first["speed"], "later enemies are faster")
	assert_true(last["interval"] < first["interval"], "later enemies spawn faster")
