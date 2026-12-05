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


## Stores the totals a client reports for itself.
# TODO: the client keeps its own running total and we just store what it sends.
func submit(peer_id: int, score: int, kills: int) -> void:
	if not _entries.has(peer_id):
		return
	_entries[peer_id] = {"score": score, "kills": kills}


func get_score(peer_id: int) -> int:
	return _entries.get(peer_id, {}).get("score", 0)


func get_kills(peer_id: int) -> int:
	return _entries.get(peer_id, {}).get("kills", 0)


func to_dict() -> Dictionary:
	return _entries.duplicate(true)
