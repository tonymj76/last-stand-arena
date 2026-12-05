# Recording notes — intro script and fix guide

This folder is ignored by git on this machine (`.git/info/exclude`), so it cannot
be committed with the starting materials by accident.

`fixes.patch` in this folder is the complete, tested set of changes described
below. Use it as a reference while you type, or as a fallback.

---

## 1. Opening script (about 90 seconds)

> Hi, in this session I'm working on Last Stand Arena, a top-down wave survival
> shooter for one to four players, built with Godot 4 and GDScript.
>
> The starting point is a working prototype. Players can move and shoot, enemies
> spawn in five waves and chase the nearest player, and there are multiplayer
> rooms: one player hosts, shares a four-letter code, and the others join. The
> game tracks score and pays a coin reward at the end of a match.
>
> The prototype has four known problems, which are described in the technical
> requirements document:
>
> One — if a player disconnects and comes back, they lose their score and health
> and are treated as a new player.
>
> Two — a player who joins a match that is already running doesn't receive the
> current match state, so they see the wrong wave and can't see enemies that
> already exist.
>
> Three — each client counts its own score and the server simply trusts it, so a
> modified client can report any score it likes.
>
> Four — the end-of-match reward can be claimed more than once.
>
> I have two test suites. The unit suite covers what works today and passes,
> nineteen out of nineteen. The known-issues suite reproduces the four problems
> and currently fails twelve out of thirteen.
>
> My plan is to reproduce each issue, look at where it comes from in the code,
> weigh the options, implement a fix, and then verify it — first with the
> automated tests, then by playing a multiplayer match. I'll go from the smallest
> fix to the largest: duplicate rewards, then scoring, then reconnection, then
> state synchronisation. The order matters, because reconnection relies on the
> server owning the score.
>
> I'm working in Cursor and running Godot from the terminal. Let's start by
> running the tests to see where we are.

Then run:

```bash
godot --headless --path . -s tests/run_tests.gd -- --suite=all
```

---

## 2. Progress you should see

| After fixing | Known-issue tests passing |
|---|---|
| Nothing (start) | 1 of 13 |
| KI-4 duplicate rewards | 5 of 13 |
| KI-3 scoring | 7 of 13 |
| KI-1 reconnection | 9 of 13 |
| KI-2 state sync | 13 of 13 |

The unit suite must stay at 19 of 19 throughout.

The final row was run and confirmed. The three middle rows are what the tests
should show at each step; they were not run separately, so treat a small
difference there as something to look at, not as a failure of the fix.

---

## 3. KI-4 — Duplicate rewards

**Why it happens.** `RewardService.grant` appends to the ledger and adds to the
balance every time it is called. Nothing checks whether this player was already
paid for this match.

**Options to mention.**
- Disable the button after one click. Not enough: the server would still pay a
  repeated or replayed request.
- Remember "claimed" in memory on the session. Lost if the host restarts.
- Make the grant itself idempotent, keyed by player id + match id, using the
  ledger that is already saved to disk. **Chosen**: it is enforced where the money
  moves, and it survives reconnects and restarts.

**`core/reward_service.gd`** — add `find_grant`, and make `grant` return early:

```gdscript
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
		# ... unchanged from here
```

**`core/match_session.gd`** — in `claim_reward`, after `var player_id := ...`:

```gdscript
	# Already paid for this match: answer with the original result.
	var existing := rewards.find_grant(player_id, match_id)
	if not existing.is_empty():
		return {
			"amount": int(existing["amount"]),
			"balance": rewards.balance_of(player_id),
			"already_claimed": true,
		}
```

**`hud.gd`** — at the top of `show_reward`, so the screen matches the rule:

```gdscript
	claim_button.disabled = true
	claim_button.text = "Reward Claimed"
```

**Verify.** Known-issue suite: 5 of 13. Manually: `godot --path . -- --solo --bot`,
wait for the result screen, click Claim Reward — the button locks and the ledger
file has one entry.

---

## 4. KI-3 — Server-authoritative scoring

**Why it happens.** `game_manager.gd` keeps `score` and `kills` on each client and
sends the totals with `Net.submit_score`. The server stores them unchanged in
`ScoreBoard.submit`. The reward is computed from that number.

**Options to mention.**
- Validate the client's number (for example, cap the increase per second). Still
  trusts the client, and the limits are guesswork.
- Compute the score on the server from things the server already decides. The
  server already owns enemy health and wave progression, so it knows exactly who
  killed what and when a wave was cleared. **Chosen.**

**`core/score_board.gd`** — replace `submit` with:

```gdscript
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
```

**`core/match_session.gd`**

Delete `submit_score` (the whole "Scoring" section).

`damage_enemy` takes the shooter and credits the kill:

```gdscript
func damage_enemy(enemy_id: int, amount: int, shooter_peer: int = 0) -> int:
	if not enemies.has(enemy_id) or amount <= 0:
		return -1
	var remaining := maxi(int(enemies[enemy_id]) - amount, 0)
	if remaining == 0:
		enemies.erase(enemy_id)
		scores.add_kill(shooter_peer)
	else:
		enemies[enemy_id] = remaining
	return remaining
```

`wave_cleared` pays the bonus, right after the phase check:

```gdscript
	for peer_id in members:
		scores.add_points(peer_id, ScoreRules.WAVE_CLEAR_BONUS)
```

**`enemy.gd`** — in `take_damage`, pass the shooter and broadcast the new scores:

```gdscript
	var remaining := Net.session.damage_enemy(enemy_id, amount, shooter_peer)
	if remaining < 0:
		return
	if remaining == 0:
		is_dead = true
		Net.broadcast_enemy_died(enemy_id, shooter_peer)
		Net.broadcast_scores()
```

**`net/network.gd`**

Add next to `_s_scores`:

```gdscript
## Server: sends the current scores to every peer.
func broadcast_scores() -> void:
	if session != null:
		_s_scores.rpc(session.scores.to_dict())
```

Replace `submit_score`, `_c_submit_score` and `_handle_submit_score` with a
handler that ignores the message (kept so `--forge-score` can demonstrate it):

```gdscript
func submit_score(score: int, kills: int) -> void:
	if not is_server():
		_c_submit_score.rpc_id(1, score, kills)

@rpc("any_peer", "call_remote", "reliable")
func _c_submit_score(score: int, kills: int) -> void:
	if is_server():
		print("[net] ignored client score report from peer %d (score=%d kills=%d)" % [
			multiplayer.get_remote_sender_id(), score, kills
		])
```

**`game_manager.gd`**

- Delete the `score` and `kills` variables, `_on_enemy_died`, `_on_wave_cleared`,
  and their two `Net....connect` lines in `_ready`.
- Change the scores connection to `Net.scores_changed.connect(_on_scores_changed)` and add:

```gdscript
## Scores come from the server; this peer only displays them.
func _on_scores_changed(scores: Dictionary) -> void:
	scoreboard_changed.emit(scores)
	var mine: Dictionary = scores.get(Net.my_id(), {})
	score_changed.emit(int(mine.get("score", 0)))
	kills_changed.emit(int(mine.get("kills", 0)))
```

- In `_server_on_wave_cleared`, add `Net.broadcast_scores()` after
  `Net.broadcast_wave_cleared(wave)`, and remove the 0.5 second wait before
  `_server_end_match(true)` (there are no client reports to wait for any more).
- The `--forge-score` block becomes just
  `Net.submit_score(int(Net.args["forge-score"]), 0)`.

**`tests/support/session_driver.gd`** — it mirrors the protocol, so update it:

- Remove `client_totals` and every line that uses it.
- `"kill"` becomes `session.damage_enemy(enemy_id, 10, peer)`.
- `"wave_cleared"` becomes just `session.wave_cleared()`.
- `"submit"` becomes `pass` (the server no longer acts on that message).

**Verify.** Known-issue suite: 7 of 13. Manually: join with `--forge-score=999999`;
the host console prints "ignored client score report" and the scoreboard is unchanged.

---

## 5. KI-1 — Reconnection

**Why it happens.** The server keys members, scores and health by `peer_id`, which
is new on every connection, and `remove_member` deletes all three immediately.

**Options to mention.**
- Re-key everything by `player_id`. Cleanest in the long run, but it touches every
  message and every test, because peers are what the network layer addresses.
- Keep the peer-keyed tables, and when a player drops during a match, set their
  state aside under their `player_id` for a grace period; hand it back when the
  same `player_id` joins again. **Chosen**: a small, contained change.

**`core/score_board.gd`** — add:

```gdscript
## A copy of one player's totals, or {} if they have none.
func get_entry(peer_id: int) -> Dictionary:
	return _entries.get(peer_id, {}).duplicate()


## Puts saved totals back under a (possibly new) peer id.
func restore(peer_id: int, entry: Dictionary) -> void:
	_entries[peer_id] = {
		"score": int(entry.get("score", 0)),
		"kills": int(entry.get("kills", 0)),
	}
```

**`core/match_session.gd`**

New constant and state:

```gdscript
## How long a dropped player's slot is kept, in seconds.
const RECONNECT_GRACE_SECONDS := 30.0

## Players who dropped out of a running match and may still come back.
## player_id -> { "name", "score", "kills", "health", "left_at" }
var disconnected: Dictionary = {}
```

`add_member`:

```gdscript
func add_member(peer_id: int, player_id: String, display_name: String) -> String:
	if members.has(peer_id):
		return "Already in room"

	# The same player on a second connection means the first one is stale
	# (for example the client crashed and the server has not noticed yet).
	var stale_peer := peer_of_player(player_id)
	if stale_peer != 0:
		remove_member(stale_peer)

	expire_disconnected()
	var returning: bool = disconnected.has(player_id)
	# A held slot still counts towards the room size, except the one being resumed.
	var held_slots := disconnected.size() - (1 if returning else 0)
	if members.size() + held_slots >= Arena.MAX_PLAYERS:
		return "Room is full"

	members[peer_id] = {"player_id": player_id, "name": display_name}

	if returning:
		# Same player on a new connection: give them back what they had.
		var saved: Dictionary = disconnected[player_id]
		disconnected.erase(player_id)
		scores.restore(peer_id, saved)
		player_health[peer_id] = int(saved["health"])
	else:
		scores.add_player(peer_id)
		player_health[peer_id] = PLAYER_MAX_HEALTH
	return ""
```

`remove_member`, plus two helpers:

```gdscript
func remove_member(peer_id: int) -> void:
	if not members.has(peer_id):
		return
	if is_in_match():
		var entry := scores.get_entry(peer_id)
		disconnected[members[peer_id]["player_id"]] = {
			"name": members[peer_id]["name"],
			"score": int(entry.get("score", 0)),
			"kills": int(entry.get("kills", 0)),
			"health": int(player_health.get(peer_id, PLAYER_MAX_HEALTH)),
			"left_at": _now(),
		}
	members.erase(peer_id)
	scores.remove_player(peer_id)
	player_health.erase(peer_id)


## Releases the slots of players who have been gone longer than the grace period.
func expire_disconnected() -> void:
	var now := _now()
	for player_id in disconnected.keys():
		if now - float(disconnected[player_id]["left_at"]) > RECONNECT_GRACE_SECONDS:
			disconnected.erase(player_id)


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0
```

Smaller edits in the same file:

- `score_of_player` / `kills_of_player`: if `disconnected.has(player_id)`, return
  the saved value.
- `start_match`: add `disconnected.clear()`.
- `wave_cleared`: also pay the bonus to held slots:

```gdscript
	for player_id in disconnected:
		disconnected[player_id]["score"] += ScoreRules.WAVE_CLEAR_BONUS
```

**`net/network.gd`**

In `_ready`, a one-second timer that releases expired slots:

```gdscript
	var expiry_timer := Timer.new()
	expiry_timer.wait_time = 1.0
	expiry_timer.autostart = true
	expiry_timer.timeout.connect(func():
		if session != null and is_server():
			session.expire_disconnected()
	)
	add_child(expiry_timer)
```

In `_c_request_join`, around the `add_member` call:

```gdscript
		var stale_peer := session.peer_of_player(player_id)
		reason = session.add_member(peer_id, player_id, display_name.left(16))
		if reason == "" and stale_peer > 1:
			# If the old client is still alive it is told to leave; a dead one times out.
			_ready_peers.erase(stale_peer)
			if stale_peer in multiplayer.get_peers():
				_s_join_rejected.rpc_id(stale_peer, "Signed in from another connection")
```

And after the roster and scores are sent in the same function:

```gdscript
	if session.is_in_match():
		# A returning player may not be at full health; tell everyone.
		_s_player_health.rpc(peer_id, session.player_health[peer_id])
```

**Verify.** Known-issue suite: 9 of 13. Manually: follow the KI-1 steps in the
requirements document; Bravo's row reappears on the host's scoreboard with the old
score. Bravo's own screen is completed by the KI-2 fix.

**Worth saying on camera.** `player_id` now acts like a key to a slot, so in a real
product it would need to be a secret issued by the server, not a value the client
chooses.

---

## 6. KI-2 — Match-state synchronisation

**Why it happens.** `build_join_payload` contains only the room code, roster and
match id. Everything else is sent once, as an event, when it changes.

**Options to mention.**
- Re-send every event periodically. Wasteful, and still wrong between sends.
- Send one full snapshot when a client joins. **Chosen.**
- When to send it matters: if it is sent only with the join reply, events that
  arrive while the client is still loading the game scene are lost. So the server
  sends the snapshot when the client reports its scene is ready; everything after
  that is handled by the normal events.

**`core/match_session.gd`**

Store max health with each enemy so a joining client can draw the health bar:

```gdscript
func register_enemy(enemy_id: int, health: int) -> void:
	enemies[enemy_id] = {"health": health, "max_health": health}
```

and in `damage_enemy` read and write `enemies[enemy_id]["health"]` instead of
`enemies[enemy_id]`.

`build_join_payload`:

```gdscript
func build_join_payload(_peer_id: int) -> Dictionary:
	return {
		"room_code": room_code,
		"roster": roster(),
		"in_match": is_in_match(),
		"match_id": match_id,
		"wave": current_wave,
		"wave_total": WaveConfig.wave_total(),
		"phase": phase,
		"scores": scores.to_dict(),
		"player_health": player_health.duplicate(),
		"enemies": enemies.duplicate(true),
	}
```

**`net/network.gd`**

New signal: `signal snapshot_received(snapshot: Dictionary)`.

In `_mark_ready`, after `_ready_peers[peer_id] = true`:

```gdscript
	# The match is already running: this client joined late or reconnected.
	if peer_id != 1 and session.current_wave > 0:
		_s_snapshot.rpc_id(peer_id, _build_snapshot(peer_id))
```

New functions:

```gdscript
## Server: the session's state plus where things are in the scene right now.
func _build_snapshot(peer_id: int) -> Dictionary:
	var snapshot := session.build_join_payload(peer_id)
	var enemy_positions := {}
	for enemy in get_tree().get_nodes_in_group("enemies"):
		enemy_positions[enemy.enemy_id] = enemy.global_position
	snapshot["enemy_positions"] = enemy_positions
	return snapshot

@rpc("authority", "call_remote", "reliable")
func _s_snapshot(snapshot: Dictionary) -> void:
	snapshot_received.emit(snapshot)
```

**`enemy_spawner.gd`** — add:

```gdscript
## Recreates an enemy that was already alive when this client joined.
func restore_enemy(enemy_id: int, at_position: Vector2, health: int, max_health: int) -> void:
	_on_enemy_spawned(enemy_id, at_position, max_health, 0.0)
	var enemy = enemies.get(enemy_id)
	if enemy != null and health < max_health:
		enemy.apply_health(health)
```

**`game_manager.gd`** — connect `Net.snapshot_received.connect(_on_snapshot_received)`
in `_ready` and add:

```gdscript
## Full match state, received when this client joined a match already running.
func _on_snapshot_received(snapshot: Dictionary) -> void:
	wave_changed.emit(int(snapshot["wave"]), int(snapshot["wave_total"]))

	var positions: Dictionary = snapshot.get("enemy_positions", {})
	for enemy_id in snapshot["enemies"]:
		var enemy: Dictionary = snapshot["enemies"][enemy_id]
		spawner.restore_enemy(
			enemy_id,
			positions.get(enemy_id, Arena.SIZE / 2.0),
			int(enemy["health"]),
			int(enemy["max_health"])
		)

	for peer_id in snapshot["player_health"]:
		if players.has(peer_id):
			players[peer_id].apply_health(int(snapshot["player_health"][peer_id]))

	_on_scores_changed(snapshot["scores"])

	var phase := int(snapshot["phase"])
	if phase == MatchSession.Phase.VICTORY or phase == MatchSession.Phase.GAME_OVER:
		_on_match_ended(phase == MatchSession.Phase.VICTORY)
```

**Verify.** Known-issue suite: 13 of 13, unit suite 19 of 19. Manually: follow the
KI-2 steps; the late client shows the right wave, the existing enemies and the
scoreboard straight away. Then repeat the KI-1 steps: the returning player's own
screen now shows their old score and health.

---

## 7. Closing demo

1. Run both suites and show 19 of 19 and 13 of 13.
2. Start a host and one client, play a wave, close the client, rejoin: score and
   health are kept.
3. Join a third client mid-wave: it sees the same wave and enemies.
4. Start a client with `--forge-score=999999`: the host logs that it ignored it.
5. Finish the match and click Claim Reward: one payment, button locks.

## 8. Limits to state honestly

- The host is the server. If the host leaves, the room closes.
- Player position and aim are still reported by each client.
- A reconnecting player returns at a spawn point, not where they were.
- `player_id` is chosen by the client (see the note under KI-1).
