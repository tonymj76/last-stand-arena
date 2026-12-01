extends CharacterBody2D

@export var speed: float = 100.0
@export var stopping_distance: float = 45.0
@export var max_health: int = 30
@export var attack_damage: int = 10
@export var attack_range: float = 55.0
@export var attack_interval: float = 1.0
@export var death_effect_scene: PackedScene

@onready var health_bar: ProgressBar = $HealthBar

var player: Node2D
var health: int
var is_dead: bool = false
var attack_cooldown: float = 0.0

signal died

func _ready() -> void:
	health = max_health
	health_bar.max_value = max_health
	health_bar.value = health
	player = get_tree().get_first_node_in_group(
		"player"
	) as Node2D
	

func _physics_process(delta: float) -> void:
	if is_dead:
		return
		
	if not is_instance_valid(player):
		velocity = Vector2.ZERO
		return
	
	if player.get("is_dead") == true:
		velocity = Vector2.ZERO
		return
	
	attack_cooldown = maxf(
		attack_cooldown - delta, 0.0
	)
	if not is_instance_valid(player):
		velocity = Vector2.ZERO
		return
	chase_player()
	
	move_and_slide()
	handle_attack()

func chase_player() -> void:
	var distance = global_position.distance_to(
		player.global_position
	)
	
	if distance <= stopping_distance:
		velocity = Vector2.ZERO
		return
	
	var direction = global_position.direction_to(
		player.global_position
	)
	$EnemySprite.rotation = direction.angle()
	velocity = direction * speed

func take_damage(amount: int) -> void:
	if is_dead or amount <= 0:
		return
	
	health = maxi(health - amount, 0)
	
	flash_damage()
	health_bar.value = health
	print("Enemy health: ", health)
	
	if health == 0:
		die()
		
func die() -> void:
	if is_dead:
		return
	
	is_dead = true
	spawn_death_effect()
	died.emit()
	queue_free()

func handle_attack() -> void:
	var distance = global_position.distance_to(
		player.global_position
	)
	
	if distance > attack_range:
		return
	
	if attack_cooldown > 0.0:
		return
	
	if player.has_method("take_damage"):
		player.take_damage(attack_damage)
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
