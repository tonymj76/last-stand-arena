class_name WaveConfig
extends RefCounted

const WAVE_COUNTS: Array[int] = [5, 8, 12, 16, 20]
const INTERMISSION_SECONDS := 3


static func wave_total() -> int:
	return WAVE_COUNTS.size()


## Parameters for a 1-based wave number.
static func params(wave: int) -> Dictionary:
	var level := clampi(wave, 1, WAVE_COUNTS.size()) - 1
	return {
		"count": WAVE_COUNTS[level],
		"health": 30 + level * 5,
		"speed": 100.0 + level * 15.0,
		"interval": 1.5 - level * 0.2,
	}
