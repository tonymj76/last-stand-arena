extends Node


enum GameState {
	STARTING,
	PLAYING,
	INTERMISSION,
	GAME_OVER,
	VICTORY
}

signal score_changed(value: int)
signal kills_changed(value: int)
signal wave_changed(current: int, maximum: int)
signal status_changed(message: String)
signal victory

@onready var spawner = $"../EnemySpawner"
@onready var player = $"../Player"

var state = GameState.STARTING
var current_wave: int
var score: int
var kills: int

const WAVE_COUNTS = [5, 8, 12, 16, 20]

func _ready() -> void:
	spawner.enemy_killed.connect(_on_enemy_killed)
	spawner.wave_cleared.connect(_on_wave_cleared)
	player.died.connect(_on_player_died)
	
	call_deferred("start_next_wave")
	
func start_next_wave() -> void:
	if state != GameState.STARTING and state != GameState.INTERMISSION:
		return
	
	current_wave += 1
	state = GameState.PLAYING
	
	var level = current_wave - 1
	
	var count = WAVE_COUNTS[level]
	var health = 30 + level * 5
	var speed = 100.0 + level * 15.0
	var interval = 1.5 - level * 0.2
	
	wave_changed.emit(
		current_wave,
		WAVE_COUNTS.size()
	)
	
	status_changed.emit("")
	
	spawner.start_wave(
		count,
		health,
		speed,
		interval
	)
	
	print("Starting wave: ", current_wave)
	
func _on_enemy_killed() -> void:
	if state != GameState.PLAYING:
		return
	
	kills += 1
	score += 100
	
	kills_changed.emit(kills)
	score_changed.emit(score)

func _on_wave_cleared() -> void:
	if state != GameState.PLAYING:
		return
	score += 500
	score_changed.emit(score)
	
	if current_wave >= WAVE_COUNTS.size():
		state = GameState.VICTORY
		status_changed.emit("All waves completed!")
		victory.emit()
		return
		
	state = GameState.INTERMISSION
	
	for remaining in range(3, 0, -1):
		status_changed.emit(
			"Wave %d complete! Next wave in %d" %[current_wave, remaining]
		)
		await get_tree().create_timer(1.0, false).timeout
		
		if state != GameState.INTERMISSION:
			return
	start_next_wave()
	
func _on_player_died() -> void:
	if state == GameState.GAME_OVER or state == GameState.VICTORY:
		return
	state = GameState.GAME_OVER
	spawner.stop_spawning()
	status_changed.emit("")
