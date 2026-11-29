extends CharacterBody2D

@export var speed: float = 250.0

func _physics_process(_delta: float) -> void:
	handle_movement()
	move_and_slide()


func handle_movement() -> void:
	var direction = Input.get_vector(
		"move_left",
		"move_right",
		"move_up",
		"move_down"
	)
	
	velocity = direction * speed
