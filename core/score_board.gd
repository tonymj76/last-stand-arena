class_name ScoreBoard
extends RefCounted

## Per-player score and kill totals for one match.
## Entries are keyed by network peer id.

var _entries: Dictionary = {}  # peer_id -> { "score": int, "kills": int }


func add_player(peer_id: int) -> void:
	if not _entries.has(peer_id):
		_entries[peer_id] = {"score": 0, "kills": 0}


func remove_player(peer_id: int) -> void:
	_entries.erase(peer_id)


func has_player(peer_id: int) -> bool:
	return _entries.has(peer_id)


func reset() -> void:
	for peer_id in _entries:
		_entries[peer_id] = {"score": 0, "kills": 0}


## Credits one kill to a player.
func add_kill(peer_id: int) -> void:
	if not _entries.has(peer_id):
		return
	_entries[peer_id]["kills"] += 1
	_entries[peer_id]["score"] += ScoreRules.KILL_POINTS


## Adds points to a player without counting a kill (e.g. the wave bonus).
func add_points(peer_id: int, points: int) -> void:
	if _entries.has(peer_id) and points > 0:
		_entries[peer_id]["score"] += points


## A copy of one player's totals, or {} if they have none.
func get_entry(peer_id: int) -> Dictionary:
	return _entries.get(peer_id, {}).duplicate()


## Puts saved totals back under a (possibly new) peer id.
func restore(peer_id: int, entry: Dictionary) -> void:
	_entries[peer_id] = {
		"score": int(entry.get("score", 0)),
		"kills": int(entry.get("kills", 0)),
	}


func get_score(peer_id: int) -> int:
	return _entries.get(peer_id, {}).get("score", 0)


func get_kills(peer_id: int) -> int:
	return _entries.get(peer_id, {}).get("kills", 0)


func to_dict() -> Dictionary:
	return _entries.duplicate(true)
