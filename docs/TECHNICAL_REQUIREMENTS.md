# Last Stand Arena — Technical Requirements and Known Issues

Status: prototype. Single-player and the multiplayer happy path work. Four known
issues (KI-1 to KI-4) are open; this document describes them and what "fixed" means.

All player names, ids, matches and amounts in this document and in `tests/data/`
are synthetic.

## 1. Architecture

Engine: Godot 4.7, GDScript. Networking: Godot high-level multiplayer over ENet.

The host runs the server and also plays ("listen server"). A room is one hosted
server, identified by a 4-letter room code, with up to 4 players. Single-player
uses the same code path with an offline peer and a room of one.

| Area | Files | Role |
|---|---|---|
| Match logic | `core/match_session.gd`, `core/score_board.gd`, `core/reward_service.gd`, `core/wave_config.gd`, `core/score_rules.gd`, `core/arena.gd` | Plain classes with no scene nodes. `MatchSession` is the server's model of the room and the match. |
| Networking | `net/network.gd` (autoload `Net`) | Connection, room membership and every network message. Messages are re-emitted as signals. |
| Game scene | `main.tscn`, `game_manager.gd`, `enemy_spawner.gd`, `enemy.gd`, `player_character.gd`, `bullet.gd`, `hud.gd` | Runs on every peer. Server-only parts are marked in the code. |
| Menus | `main_menu.tscn`, `lobby.tscn` and their scripts | Entry screen, host/join, room lobby. |
| Tests | `tests/` | Runner, unit suite, known-issue suite, synthetic data. |

### Who decides what today

| State | Decided by | How other peers learn it |
|---|---|---|
| Room membership | Server | Full roster sent on every change |
| Wave number, intermission | Server | One event when it changes |
| Enemy spawns, movement, health, death | Server | Spawn/health/death events; positions 15 times per second |
| Player position and aim | The owning client | Relayed by the server 30 times per second |
| Bullets | Server copy deals damage | Other peers show a visual copy |
| Player health | Server | One event per change |
| **Score and kills** | **Each client, for itself** | Client sends its totals; server stores and rebroadcasts them |
| **Rewards** | Server, on each claim request | Reply to the claiming client |

### Messages (`net/network.gd`)

Client to server: `_c_request_join`, `_c_scene_ready`, `_c_player_state`, `_c_fire`,
`_c_submit_score`, `_c_claim_reward`.

Server to clients: `_s_join_accepted`, `_s_join_rejected`, `_s_roster`, `_s_start_match`,
`_s_wave_started`, `_s_wave_cleared`, `_s_status`, `_s_enemy_spawned`, `_s_enemy_states`,
`_s_enemy_health`, `_s_enemy_died`, `_s_player_state`, `_s_player_fired`,
`_s_player_health`, `_s_scores`, `_s_match_ended`, `_s_reward_granted`.

### Identity

Each client has a `player_id` (stable string, set with `--player-id`, otherwise random
per launch) and a display name. Each connection has a `peer_id` assigned by ENet,
which is different every time a client connects. The server keys room members,
scores and health by `peer_id`. The reward ledger is keyed by `player_id`.

### Scoring and reward rules

- Kill: 100 points to the player whose bullet killed the enemy.
- Wave cleared: 500 points to every player in the match.
- Reward: `score / 10` coins, plus 100 if the match was won.
- The ledger is stored on the host in `user://reward_ledger.json`.

## 2. Running

Add an alias for the engine binary (macOS):

```bash
alias godot="/Applications/Godot.app/Contents/MacOS/Godot"
```

Build the import cache once after cloning, and again after adding or renaming
scripts, scenes or assets:

```bash
godot --headless --path . --import
```

The cache lives in `.godot/`, which is not in git. Without it Godot does not know the
project's class names, so the game fails to start and the test runner reports
`0 passed, 0 failed` with "not declared in the current scope" parse errors.

Options go after `--`:

| Option | Effect |
|---|---|
| `--solo` | Skip the menu and start a single-player match |
| `--host` | Host a room and open the lobby |
| `--join=ADDRESS` | Join the room at that address |
| `--room=CODE` | Room code to host with, or to join |
| `--port=N` | Port (default 7777) |
| `--name=NAME` | Display name |
| `--player-id=ID` | Stable player id |
| `--auto-start=N` | Host starts the match once N players are in the room |
| `--bot` | This player stands still, shoots the nearest enemy and claims its reward once |
| `--forge-score=N` | Debug aid for KI-3: after 3 seconds this client reports N as its score |

Two players on one machine:

```bash
godot --path . -- --host --room=DEMO --name=Alpha --player-id=p_test_001
```

```bash
godot --path . -- --join=127.0.0.1 --room=DEMO --name=Bravo --player-id=p_test_002
```

Tests:

```bash
godot --headless --path . -s tests/run_tests.gd
```

```bash
godot --headless --path . -s tests/run_tests.gd -- --suite=known_issues
```

The exit code is the number of failed tests.

## 3. Known issues

### KI-1 — A player who reconnects loses their place in the match

When a connection drops, the server removes the member, their score and their
health (`MatchSession.remove_member`). A returning client is given a new `peer_id`
and is treated as a new player.

Reproduce:
1. Start the host and Bravo with the two commands above and start the match.
2. As Bravo, kill a few enemies and take a hit.
3. As Bravo, press Esc (or close the window).
4. On the host, Bravo's avatar and scoreboard row disappear immediately.
5. Run Bravo's command again.

Observed: Bravo is back at a spawn point with 100 health, 0 score and 0 kills.
Expected: Bravo continues with the score, kills and health they had.

Automated: `tests/known_issues/test_ki1_reconnection.gd`, scenario
`reconnect_mid_match` in `tests/data/matches.json`.

### KI-2 — A client joining a running match does not get the current match state

`MatchSession.build_join_payload` contains only the room code, roster and match id.
Everything else reaches clients as one-off events, so a client that was not
connected when an event was sent never learns about it.

Reproduce:
1. Start a match with the host and Bravo. Let it reach wave 2 and take some damage as the host.
2. While enemies are on screen, join with a third client:
   `godot --path . -- --join=127.0.0.1 --room=DEMO --name=Charlie --player-id=p_test_003`

Observed on Charlie's screen:
- The wave label shows the default `Wave: 1/5` until the next wave starts.
- Enemies that spawned before Charlie joined are invisible, but still attack Charlie.
- Other players are shown with full health; a dead player is shown as alive.

Expected: Charlie sees the same wave, enemies, health and scores as everyone else.

Automated: `tests/known_issues/test_ki2_state_sync.gd`, scenario
`late_join_in_wave_two`.

### KI-3 — The server trusts the score each client reports

Each client keeps its own `score` and `kills` counters (`game_manager.gd`) and
sends the totals with `_c_submit_score`. The server stores them unchanged
(`ScoreBoard.submit`). Rewards are computed from that stored score.

Reproduce:
1. Start the host as above.
2. Join with `godot --path . -- --join=127.0.0.1 --room=DEMO --name=Bravo --player-id=p_test_002 --forge-score=999999`
3. Start the match and wait 3 seconds.

Observed: the scoreboard on every screen shows Bravo with 999999 without any
kills, and Bravo's reward at the end of the match is about 100000 coins.
Expected: Bravo's score reflects only kills and wave clears the server saw.

Automated: `tests/known_issues/test_ki3_score_authority.gd`, cases in
`tests/data/scores.json`.

### KI-4 — The same reward can be paid more than once

Every claim request appends a new ledger entry and adds to the balance
(`RewardService.grant`). Nothing records that a player has already been paid
for a match.

Reproduce:
1. Finish a match (solo is enough: `godot --path . -- --solo --bot`).
2. Click **Claim Reward** several times.

Observed: the balance grows with every click, and `user://reward_ledger.json`
has one entry per click for the same `player_id` and `match_id`.
Expected: one entry and one payment per player per match.

Automated: `tests/known_issues/test_ki4_duplicate_rewards.gd`, cases in
`tests/data/rewards.json`.

## 4. Functional requirements

**FR-1 Reconnection**
- FR-1.1 A player is identified across connections by `player_id`.
- FR-1.2 When a player's connection drops during a match, their slot, score, kills and health are kept for a grace period of 30 seconds.
- FR-1.3 A client that joins with the same `player_id` within the grace period resumes that slot. It does not take a second slot.
- FR-1.4 After the grace period the slot is released and the player's avatar is removed.
- FR-1.5 A disconnected player cannot be targeted or damaged, and does not block the match from ending when every connected player is dead.

**FR-2 Match-state synchronization**
- FR-2.1 The payload returned by `MatchSession.build_join_payload` for a running match includes:
  - `wave` (int) and `phase` (`MatchSession.Phase` value)
  - `scores`: `peer_id -> { "score": int, "kills": int }`
  - `player_health`: `peer_id -> int`
  - `enemies`: `enemy_id -> { "health": int, ... }` for every living enemy
- FR-2.2 A joining client applies the snapshot before processing later events, so that it shows the correct wave, every living enemy with correct health, and every player's health and alive/dead state.
- FR-2.3 Enemy positions are included in, or sent together with, the snapshot.

**FR-3 Server-authoritative scoring**
- FR-3.1 Score and kills are computed on the server from events the server itself observed: 100 per kill to the killing player, 500 per cleared wave to each player in the match.
- FR-3.2 No message from a client can set or change a score.
- FR-3.3 Clients display the scores the server broadcasts.

**FR-4 Duplicate-reward prevention**
- FR-4.1 A player is paid at most once per `match_id`.
- FR-4.2 A repeated claim returns the original amount and balance and adds nothing to the ledger.
- FR-4.3 This holds across reconnects and across restarts of the host (the ledger file is the record).

## 5. Acceptance criteria

| ID | Criterion | Check |
|---|---|---|
| AC-1 | After a disconnect and a rejoin within 30 s, score, kills and health equal their values before the disconnect | `test_ki1_reconnection.gd`; manual KI-1 steps |
| AC-2 | The room has the same number of members before the disconnect and after the rejoin | `test_other_players_are_unaffected_by_a_reconnect` |
| AC-3 | A client joining mid-wave receives a payload with the correct wave, phase, all living enemies with health, all player health values and all scores | `test_ki2_state_sync.gd` |
| AC-4 | Within 1 second of joining, the joining client's wave label, enemy count and scoreboard match the host's | Manual KI-2 steps |
| AC-5 | For all 5 cases in `scores.json`, the stored score and kills equal the expected values | `test_scores_match_what_happened_on_the_server` |
| AC-6 | A client started with `--forge-score=999999` shows a score that equals `100 x kills + 500 x waves cleared` | Manual KI-3 steps |
| AC-7 | 100 claim requests for one player and match produce exactly 1 ledger entry and 1 payment | `test_each_player_is_paid_once_per_match` ("retry storm") |
| AC-8 | A claim after a reconnect does not add a ledger entry | `test_claim_after_reconnect_does_not_pay_again` |
| AC-9 | The unit suite still passes: 19 of 19 | `run_tests.gd` |
| AC-10 | The known-issue suite passes: 13 of 13 (12 fail on the starting codebase) | `run_tests.gd -- --suite=known_issues` |
| AC-11 | A two-player match can be played from lobby to result screen with no script errors in either console | Manual |

## 6. Test support

`tests/support/session_driver.gd` replays scenario events against `MatchSession`
the same way the game scripts call it. It is the only test file that mirrors the
client/server protocol; when that protocol changes, update the driver.
