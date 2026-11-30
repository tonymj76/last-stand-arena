extends CharacterBody2D

@export var speed: float = 100.0
@export var stopping_distance: float = 45.0
@export var max_health: int = 30
@export var attack_damage: int = 10
@export var attack_range: float = 55.0
@export var attack_interval: float = 1.0

var player: Node2D
var health: int
var is_dead: bool = false
var attack_cooldown: float = 0.0

signal died

func _ready() -> void:
	health = max_health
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
	
	velocity = direction * speed

func take_damage(amount: int) -> void:
	if is_dead or amount <= 0:
		return
	
	health = maxi(health - amount, 0)
	
	print("Enemy health: ", health)
	
	if health == 0:
		die()
		
func die() -> void:
	if is_dead:
		return
	
	is_dead = true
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
