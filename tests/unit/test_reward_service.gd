extends "res://tests/support/test_case.gd"


func test_amount_is_a_tenth_of_score_plus_victory_bonus() -> void:
	assert_eq(RewardService.compute_amount(1300, false), 130)
	assert_eq(RewardService.compute_amount(1300, true), 230)
	assert_eq(RewardService.compute_amount(0, false), 0)


func test_grant_adds_to_balance_and_ledger() -> void:
	var rewards := RewardService.new()
	var balance := rewards.grant("p_test_001", "m_test_0001", 150)
	assert_eq(balance, 150)
	assert_eq(rewards.balance_of("p_test_001"), 150)
	assert_eq(rewards.grant_count("p_test_001", "m_test_0001"), 1)


func test_different_matches_pay_separately() -> void:
	var rewards := RewardService.new()
	rewards.grant("p_test_001", "m_test_0001", 100)
	rewards.grant("p_test_001", "m_test_0002", 50)
	assert_eq(rewards.balance_of("p_test_001"), 150)


func test_players_have_separate_balances() -> void:
	var rewards := RewardService.new()
	rewards.grant("p_test_001", "m_test_0001", 100)
	rewards.grant("p_test_002", "m_test_0001", 70)
	assert_eq(rewards.balance_of("p_test_001"), 100)
	assert_eq(rewards.balance_of("p_test_002"), 70)
	assert_eq(rewards.balance_of("p_test_003"), 0)


func test_ledger_survives_save_and_load() -> void:
	var path := "user://test_reward_ledger.json"
	var first := RewardService.new(path)
	first.ledger.clear()
	first.balances.clear()
	first.grant("p_test_001", "m_test_0001", 120)

	var second := RewardService.new(path)
	assert_eq(second.balance_of("p_test_001"), 120)
	assert_eq(second.grant_count("p_test_001", "m_test_0001"), 1)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
