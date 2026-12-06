class_name RewardService
extends RefCounted

## Coin rewards paid out at the end of a match.
## Keeps a ledger of every grant and a running balance per player id.

const VICTORY_BONUS := 100
const SCORE_DIVISOR := 10

var ledger: Array = []          # [{ player_id, match_id, amount, granted_at }]
var balances: Dictionary = {}   # player_id -> int
var storage_path: String = ""   # empty = keep in memory only


func _init(path: String = "") -> void:
	storage_path = path
	if storage_path != "":
		load_from_disk()


static func compute_amount(score: int, victory: bool) -> int:
	@warning_ignore("integer_division")
	var amount := score / SCORE_DIVISOR
	if victory:
		amount += VICTORY_BONUS
	return maxi(amount, 0)


## The ledger entry for one player in one match, or {} if there is none.
func find_grant(player_id: String, match_id: String) -> Dictionary:
	for entry in ledger:
		if entry["player_id"] == player_id and entry["match_id"] == match_id:
			return entry
	return {}


## Pays a player for a match and returns their balance.
## A player is paid once per match: repeating the call changes nothing.
func grant(player_id: String, match_id: String, amount: int) -> int:
	if not find_grant(player_id, match_id).is_empty():
		return balance_of(player_id)

	ledger.append({
		"player_id": player_id,
		"match_id": match_id,
		"amount": amount,
		"granted_at": Time.get_unix_time_from_system(),
	})
	balances[player_id] = balance_of(player_id) + amount
	save_to_disk()
	return balances[player_id]


func balance_of(player_id: String) -> int:
	return int(balances.get(player_id, 0))


## Number of ledger entries for one player in one match.
func grant_count(player_id: String, match_id: String) -> int:
	var count := 0
	for entry in ledger:
		if entry["player_id"] == player_id and entry["match_id"] == match_id:
			count += 1
	return count


func save_to_disk() -> void:
	if storage_path == "":
		return
	var file := FileAccess.open(storage_path, FileAccess.WRITE)
	if file == null:
		push_warning("Could not write reward ledger: %s" % storage_path)
		return
	file.store_string(JSON.stringify({"ledger": ledger, "balances": balances}, "\t"))


func load_from_disk() -> void:
	if not FileAccess.file_exists(storage_path):
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(storage_path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	ledger = parsed.get("ledger", [])
	balances = parsed.get("balances", {})
