class_name Arena
extends RefCounted

## Fixed play-field size shared by every peer, so spawn points and bounds
## do not depend on each player's window size.
const SIZE := Vector2(1152, 648)
const MAX_PLAYERS := 4

const PLAYER_SPAWNS: Array[Vector2] = [
	Vector2(516, 284),
	Vector2(636, 284),
	Vector2(516, 364),
	Vector2(636, 364),
]
