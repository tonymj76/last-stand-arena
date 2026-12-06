extends CharacterBody2D

## The server moves enemies and decides their attacks; other peers only
## display them at the positions the server sends.

@export var speed: float = 100.0
@export var stopping_distance: float = 45.0
@export var max_health: int = 30
@export var attack_damage: int = 10
@export var attack_range: float = 55.0
@export var attack_interval: float = 1.0
@export var death_effect_scene: PackedScene

@onready var health_bar: ProgressBar = $HealthBar

var enemy_id: int = 0
var health: int
var is_dead: bool = false
var attack_cooldown: float = 0.0
var net_position: Vector2

func _ready() -> void:
	health = max_health
	health_bar.max_value = max_health
	health_bar.value = health
	net_position = global_position

func _physics_process(delta: float) -> void:
	if is_dead:
		return

	if not Net.is_server():
		_follow_server_position(delta)
		return

	attack_cooldown = maxf(
		attack_cooldown - delta, 0.0
	)

	var target := find_target()
	if target == null:
		velocity = Vector2.ZERO
		return

	chase(target)
	move_and_slide()
	handle_attack(target)

func _follow_server_position(delta: float) -> void:
	var offset := net_position - global_position
	if offset.length() > 1.0:
		$EnemySprite.rotation = offset.angle()
	global_position = global_position.lerp(net_position, minf(delta * 12.0, 1.0))

## The nearest living player, or null if there is none.
func find_target() -> Node2D:
	var nearest: Node2D = null
	var nearest_distance := INF
	for candidate in get_tree().get_nodes_in_group("player"):
		if candidate.get("is_dead") == true:
			continue
		var distance := global_position.distance_squared_to(candidate.global_position)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = candidate
	return nearest

func chase(target: Node2D) -> void:
	var distance = global_position.distance_to(
		target.global_position
	)
	
	if distance <= stopping_distance:
		velocity = Vector2.ZERO
		return
	
	var direction = global_position.direction_to(
		target.global_position
	)
	$EnemySprite.rotation = direction.angle()
	velocity = direction * speed

## Server only: called by a bullet that hit this enemy.
func take_damage(amount: int, shooter_peer: int) -> void:
	if is_dead or amount <= 0 or not Net.is_server():
		return

	# The session credits the kill to the shooter if this hit is fatal.
	var remaining := Net.session.damage_enemy(enemy_id, amount, shooter_peer)
	if remaining < 0:
		return
	if remaining == 0:
		is_dead = true
		Net.broadcast_enemy_died(enemy_id, shooter_peer)
		Net.broadcast_scores()
	else:
		Net.broadcast_enemy_health(enemy_id, remaining)

## Every peer: shows the health the server reported.
func apply_health(value: int) -> void:
	health = value
	health_bar.value = health
	flash_damage()

## Every peer: plays the death effect and removes the enemy.
func die() -> void:
	is_dead = true
	spawn_death_effect()
	queue_free()

func handle_attack(target: Node2D) -> void:
	var distance = global_position.distance_to(
		target.global_position
	)
	
	if distance > attack_range:
		return
	
	if attack_cooldown > 0.0:
		return

	var manager = get_tree().current_scene.get_node_or_null("GameManager")
	if manager != null:
		manager.server_damage_player(target.peer_id, attack_damage)
		attack_cooldown = attack_interval

func flash_damage() -> void:
	var sprite: Sprite2D = $EnemySprite
	
	sprite.modulate = Color(1.0, 0.4, 0.4)
	
	var tween = create_tween()
	
	tween.tween_property(
		sprite, "modulate", Color.WHITE, 0.3
	)

func spawn_death_effect() -> void:
	if death_effect_scene == null:
		return
		
	var world := get_tree().current_scene as Node2D
	var effect = death_effect_scene.instantiate()
	
	effect.position = world.to_local(global_position)
	world.add_child(effect)
