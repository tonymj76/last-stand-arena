extends Node2D

## Creates and tracks enemies.
## The server decides when and where enemies spawn and announces each one;
## every peer (the server included) then creates the enemy node locally.

signal wave_cleared

@export var enemy_scene: PackedScene = preload("res://enemy.tscn")
@export var max_enemies: int = 20
@export var spawn_margin: float = 30.0
@export var state_send_rate: float = 15.0

@onready var spawn_timer: Timer = $SpawnTimer

var enemies: Dictionary = {}   # enemy_id -> enemy node (every peer)

# Server-side wave bookkeeping
var total_to_spawn: int = 0
var spawned_count: int = 0
var alive_count: int = 0
var enemy_health: int = 30
var enemy_speed: float = 100.0
var wave_active: bool = false
var next_enemy_id: int = 1
var _state_timer: float = 0.0

func _ready() -> void:
	spawn_timer.timeout.connect(_server_spawn_tick)
	Net.enemy_spawned.connect(_on_enemy_spawned)
	Net.enemy_states.connect(_on_enemy_states)
	Net.enemy_health_changed.connect(_on_enemy_health_changed)
	Net.enemy_died.connect(_on_enemy_died)

func _physics_process(delta: float) -> void:
	if not Net.is_server() or enemies.is_empty() or not Net.is_online():
		return
	_state_timer += delta
	if _state_timer < 1.0 / state_send_rate:
		return
	_state_timer = 0.0

	var ids := PackedInt32Array()
	var positions := PackedVector2Array()
	for enemy_id in enemies:
		var enemy = enemies[enemy_id]
		if is_instance_valid(enemy):
			ids.append(enemy_id)
			positions.append(enemy.global_position)
	Net.broadcast_enemy_states(ids, positions)

# --- Server ------------------------------------------------------------------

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

func _server_spawn_tick() -> void:
	if not wave_active or not Net.is_server():
		return
	
	if spawned_count >= total_to_spawn:
		spawn_timer.stop()
		return
	
	if alive_count >= max_enemies:
		return
	
	var enemy_id := next_enemy_id
	next_enemy_id += 1
	spawned_count += 1
	alive_count += 1
	
	Net.session.register_enemy(enemy_id, enemy_health)
	Net.broadcast_enemy_spawned(
		enemy_id, get_spawn_position(), enemy_health, enemy_speed
	)
	
	if spawned_count >= total_to_spawn:
		spawn_timer.stop()

func stop_spawning() -> void:
	wave_active = false
	spawn_timer.stop()
	
func get_spawn_position() -> Vector2:
	var arena := Arena.SIZE
	var edge = randi_range(0, 3)
	
	match edge:
		0:
			return Vector2(
				randf_range(spawn_margin, arena.x - spawn_margin), 
				spawn_margin
			)
		1:
			return Vector2(
				randf_range(spawn_margin, arena.x - spawn_margin),
				arena.y - spawn_margin
			)
		2:
			return Vector2(
				spawn_margin,
				randf_range(spawn_margin, arena.y - spawn_margin)
			)
		_:
			return Vector2(
				arena.x - spawn_margin,
				randf_range(spawn_margin, arena.y - spawn_margin)
			)

# --- Every peer --------------------------------------------------------------

func _on_enemy_spawned(enemy_id: int, spawn_position: Vector2, health: int, speed: float) -> void:
	if enemy_scene == null or enemies.has(enemy_id):
		return
	var enemy = enemy_scene.instantiate()
	enemy.enemy_id = enemy_id
	enemy.max_health = health
	enemy.speed = speed
	enemy.position = spawn_position
	add_child(enemy)
	enemies[enemy_id] = enemy

## Recreates an enemy that was already alive when this client joined.
func restore_enemy(enemy_id: int, at_position: Vector2, health: int, max_health: int) -> void:
	_on_enemy_spawned(enemy_id, at_position, max_health, 0.0)
	var enemy = enemies.get(enemy_id)
	if enemy != null and health < max_health:
		enemy.apply_health(health)

func _on_enemy_states(ids: PackedInt32Array, positions: PackedVector2Array) -> void:
	for i in ids.size():
		var enemy = enemies.get(ids[i])
		if enemy != null and is_instance_valid(enemy):
			enemy.net_position = positions[i]

func _on_enemy_health_changed(enemy_id: int, health: int) -> void:
	var enemy = enemies.get(enemy_id)
	if enemy != null and is_instance_valid(enemy):
		enemy.apply_health(health)

func _on_enemy_died(enemy_id: int, _killer_peer: int) -> void:
	var enemy = enemies.get(enemy_id)
	enemies.erase(enemy_id)
	if enemy != null and is_instance_valid(enemy):
		enemy.die()

	if not Net.is_server() or not wave_active:
		return
	alive_count -= 1
	if spawned_count == total_to_spawn and alive_count == 0:
		wave_active = false
		wave_cleared.emit()
