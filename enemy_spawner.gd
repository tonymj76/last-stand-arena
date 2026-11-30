extends Node2D

signal enemy_killed
signal wave_cleared

@export var enemy_scene: PackedScene = preload("res://enemy.tscn")
@export var max_enemies: int = 20
@export var spawn_margin: float = 30.0

@onready var spawn_timer: Timer = $SpawnTimer

var player: Node2D
var total_to_spawn: int = 0
var spawned_count: int = 0
var alive_count: int = 0

var enemy_health: int = 30
var enemy_speed: float = 100.0

var wave_active: bool = false

func _ready() -> void:
	spawn_timer.timeout.connect(spawn_enemy)
	player = get_tree().get_first_node_in_group(
		"player"
	) as Node2D

func start_wave(
	count: int,
	health: int,
	speed: float,
	interval: float
) -> void:
	if wave_active:
		return
	
	total_to_spawn = count
	spawned_count = 0
	alive_count = 0
	
	enemy_health = health
	enemy_speed = speed
	
	wave_active = true
	
	spawn_timer.start(interval)

func spawn_enemy() -> void:
	if not wave_active:
		return
		
	if enemy_scene == null:
		push_warning("Enemy scene is not assigned")
		return
	if player != null:
		if player.get("is_dead") == true:
			push_warning("No need to spawn enemy")
			return
	
	if spawned_count >= total_to_spawn:
		spawn_timer.stop()
		return
	
	if alive_count >= max_enemies:
		return
	
	var active_enemies = get_tree().get_nodes_in_group(
		"enemies"
	).size()
	
	if active_enemies >= max_enemies:
		return
	
	var enemy = enemy_scene.instantiate() as Node2D
	
	if enemy == null:
		push_warning("Enemy is not instantiated")
		return
	
	enemy.set("max_health", enemy_health)
	enemy.set("speed", enemy_speed)
	enemy.connect("died", _on_enemy_died)
	
	spawned_count += 1
	alive_count += 1
	
	add_child(enemy)
	# get_tree().current_scene.add_child(enemy)
	
	enemy.global_position = get_spawn_position()
	if spawned_count >= total_to_spawn:
		spawn_timer.stop()

func _on_enemy_died() -> void:
	if not wave_active:
		return
	alive_count -=1
	enemy_killed.emit()
	
	if spawned_count == total_to_spawn and alive_count == 0:
		wave_active = false
		wave_cleared.emit()

func stop_spawning() -> void:
	wave_active = false
	spawn_timer.stop()
	
func get_spawn_position() -> Vector2:
	var screen_size = get_viewport_rect().size
	var edge = randi_range(0, 3)
	
	match edge:
		0:
			return Vector2(
				randf_range(
					spawn_margin,
					screen_size.x - spawn_margin
				), 
				spawn_margin
			)
		1:
			return Vector2(
				randf_range(
					spawn_margin,
					screen_size.x - spawn_margin
				),
				screen_size.y - spawn_margin
			)
		2:
			return Vector2(
				spawn_margin,
				randf_range(
					spawn_margin,
					screen_size.y - spawn_margin
				)
			)
		_:
			return Vector2(
				screen_size.x - spawn_margin,
				randf_range(
					screen_size.x - spawn_margin,
					randf_range(
						spawn_margin,
						screen_size.y - spawn_margin
					)
				)
			)
