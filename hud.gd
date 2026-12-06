extends CanvasLayer

@onready var health_bar: ProgressBar = $HealthBar
@onready var health_label: Label = $HealthLabel

@onready var game_over_label: Label = $GameOverLabel
@onready var restart_button: Button = $RestartButton

@onready var wave_label: Label = $WaveLabel
@onready var score_label: Label = $ScoreLabel
@onready var kills_label: Label = $KillsLabel
@onready var status_label: Label = $StatusLabel

@onready var manager = $"../GameManager"

var scoreboard_label: Label
var room_label: Label
var claim_button: Button
var reward_label: Label
var menu_button: Button

func _ready() -> void:
	_build_extra_widgets()

	game_over_label.hide()
	restart_button.hide()
	restart_button.text = "Play Again"
	restart_button.pressed.connect(restart_game)

	manager.score_changed.connect(update_score)
	manager.kills_changed.connect(update_kills)
	manager.status_changed.connect(update_status)
	manager.wave_changed.connect(update_wave)
	manager.scoreboard_changed.connect(update_scoreboard)
	manager.match_finished.connect(show_result)
	manager.reward_received.connect(show_reward)

	if manager.local_player != null:
		_bind_player(manager.local_player)
	else:
		manager.local_player_spawned.connect(_bind_player)

	Net.left_room.connect(_on_left_room)
	
	update_score(0)
	update_kills(0)
	update_status("")

func _build_extra_widgets() -> void:
	room_label = Label.new()
	room_label.position = Vector2(23, 56)
	room_label.add_theme_font_size_override("font_size", 12)
	room_label.modulate = Color(1, 1, 1, 0.6)
	room_label.text = "Solo" if not Net.is_online() else "Room %s" % Net.room_code
	add_child(room_label)

	scoreboard_label = Label.new()
	scoreboard_label.position = Vector2(900, 84)
	scoreboard_label.add_theme_font_size_override("font_size", 13)
	scoreboard_label.modulate = Color(1, 1, 1, 0.8)
	add_child(scoreboard_label)

	claim_button = Button.new()
	claim_button.text = "Claim Reward"
	claim_button.position = Vector2(476, 390)
	claim_button.size = Vector2(200, 44)
	claim_button.pressed.connect(func(): Net.claim_reward())
	claim_button.hide()
	add_child(claim_button)

	menu_button = Button.new()
	menu_button.text = "Main Menu"
	menu_button.position = Vector2(476, 444)
	menu_button.size = Vector2(200, 44)
	menu_button.pressed.connect(leave_to_menu)
	menu_button.hide()
	add_child(menu_button)

	reward_label = Label.new()
	reward_label.position = Vector2(326, 498)
	reward_label.size = Vector2(500, 24)
	reward_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reward_label.add_theme_color_override("font_color", Color(1, 0.85, 0.3))
	add_child(reward_label)

func _bind_player(player: Node) -> void:
	player.health_change.connect(update_health)
	update_health(player.health, player.max_health)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		leave_to_menu()

func update_health(current: int, maximum: int) -> void:
	health_bar.max_value = maximum
	health_bar.value = current
	
	health_label.text = "Health: %d / %d" % [current, maximum]

func show_result(victory: bool) -> void:
	game_over_label.text = "VICTORY!" if victory else "GAME OVER"
	game_over_label.show()
	claim_button.show()
	menu_button.show()
	# Only the host can start another match.
	restart_button.visible = Net.is_server()

func show_reward(amount: int, balance: int) -> void:
	claim_button.disabled = true
	claim_button.text = "Reward Claimed"
	reward_label.text = "+%d coins   (balance: %d)" % [amount, balance]
	
func restart_game() -> void:
	Net.start_match()

func leave_to_menu() -> void:
	Net.leave()
	get_tree().change_scene_to_file(Net.MENU_SCENE)

func _on_left_room(_reason: String) -> void:
	get_tree().change_scene_to_file(Net.MENU_SCENE)

func update_score(value: int) ->void:
	score_label.text = "Score: %d" % value

func update_kills(value: int) ->void:
	kills_label.text = "Kills: %d" % value

func update_wave(current: int, maximum: int) -> void:
	wave_label.text = "Wave: %d / %d" % [current, maximum]

func update_status(message: String) -> void:
	status_label.text = message

func update_scoreboard(scores: Dictionary) -> void:
	if not Net.is_online():
		scoreboard_label.text = ""
		return
	var lines: Array[String] = []
	for peer_id in scores:
		lines.append("%s  %d" % [Net.display_name_of(peer_id), scores[peer_id]["score"]])
	scoreboard_label.text = "\n".join(lines)
