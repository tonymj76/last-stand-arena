extends Area2D

@export var speed: float = 600.0
@export var lifetime: float = 2.0

	
func _physics_process(delta: float) -> void:
	position += transform.x.normalized() * speed * delta
	
	lifetime -= delta
	
	if lifetime <= 0.0:
		queue_free()
