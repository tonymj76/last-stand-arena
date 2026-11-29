extends CharacterBody2D

@export var speed: float = 100.0
@export var stopping_distance: float = 45.0

var player: Node2D

func _ready() -> void:
	player = get_tree().get_first_node_in_group(
		"player"
	) as Node2D
	



func _physics_process(_delta: float) -> void:
	if not is_instance_valid(player):
		velocity = Vector2.ZERO
		return
	chase_player()
	
	move_and_slide()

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
