extends CanvasLayer

@onready var health_bar: ProgressBar = $HealthBar
@onready var health_label: Label = $HealthLabel

@onready var game_over_label: Label = $GameOverLabel
@onready var restart_button: Button = $RestartButton

@onready var wave_label: Label = $WaveLabel
@onready var score_label: Label = $ScoreLabel
@onready var kills_label: Label = $KillsLabel
@onready var status_label: Label = $StatusLabel

func _ready() -> void:
	game_over_label.hide()
	restart_button.hide()
	
	restart_button.pressed.connect(restart_game)
	var player = get_tree().get_first_node_in_group(
		"player"
	)
	
	if player == null:
		push_error("HUD could not find player")
		return
	player.health_change.connect(update_health)
	player.died.connect(show_game_over)
	
	update_health(player.health, player.max_health)
	
	var manager = $"../GameManager"
	
	manager.score_changed.connect(update_score)
	manager.kills_changed.connect(update_kills)
	manager.status_changed.connect(update_status)
	manager.wave_changed.connect(update_wave)
	manager.victory.connect(show_victory)
	
	update_score(0)
	update_kills(0)
	update_status("")

func update_health(current: int, maximum: int) -> void:
	health_bar.max_value = maximum
	health_bar.value = current
	
	health_label.text = "Health: %d / %d" % [current, maximum]

func show_game_over() -> void:
	game_over_label.text = "GAME OVER"
	game_over_label.show()
	restart_button.show()
	
	get_tree().paused = true

func show_victory() -> void:
	game_over_label.text = "ViCTORY!"
	game_over_label.show()
	restart_button.show()
	
	get_tree().paused = true
	
func restart_game() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()

func update_score(value: int) ->void:
	score_label.text = "Score: %d" % value

func update_kills(value: int) ->void:
	kills_label.text = "Kills: %d" % value

func update_wave(current: int, maximum: int) -> void:
	wave_label.text = "Wave: %d / %d" % [current, maximum]

func update_status(message: String) -> void:
	status_label.text = message
