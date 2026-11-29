extends Node2D


@export var enemy_scene: PackedScene = preload("res://enemy.tscn")
@export var max_enemies: int = 20
@export var spawn_margin: float = 30.0

@onready var spawn_timer: Timer = $SpawnTimer

func _ready() -> void:
	spawn_timer.timeout.connect(spawn_enemy)
	
func spawn_enemy() -> void:
	if enemy_scene == null:
		push_warning("Enemy scene is not assigned")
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
	
	get_tree().current_scene.add_child(enemy)
	
	enemy.global_position = get_spawn_position()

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
