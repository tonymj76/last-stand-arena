class_name ScoreRules
extends RefCounted

const KILL_POINTS := 100
const WAVE_CLEAR_BONUS := 500


## The score a player should have for a given number of kills and cleared waves.
static func expected_score(kills: int, waves_cleared: int) -> int:
	return kills * KILL_POINTS + waves_cleared * WAVE_CLEAR_BONUS
