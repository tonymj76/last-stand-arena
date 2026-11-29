extends CharacterBody2D

@export var speed: float = 250.0
@export var boundary_margin: float = 25.0
@export var bullet_scene: PackedScene
@export var fire_interval: float = 0.2

@onready var aim_pivot: Node2D = $AimPivot
@onready var muzzle: Marker2D = $AimPivot/Muzzle

var fire_cooldown: float = 0.0

func _physics_process(delta: float) -> void:
	handle_movement()
	handle_aiming()
	move_and_slide()
	keep_inside_arena()
	handle_shooting(delta)


func handle_movement() -> void:
	var direction = Input.get_vector(
		"move_left",
		"move_right",
		"move_up",
		"move_down"
	)
	
	velocity = direction * speed

func handle_aiming() -> void:
	aim_pivot.look_at(get_global_mouse_position())

func keep_inside_arena() -> void:
	var screen_size = get_viewport_rect().size
	
	position = position.clamp(
		Vector2(boundary_margin, boundary_margin),
		screen_size - Vector2(boundary_margin, boundary_margin)
	)

func handle_shooting(delta: float) -> void:
	fire_cooldown = maxf(
		fire_cooldown - delta,  0.0
	)
	
	if Input.is_action_pressed("shoot"):
		if fire_cooldown <= 0.0:
			shoot()
			fire_cooldown = fire_interval

func shoot() -> void:
	if bullet_scene == null:
		push_warning("Bullet scene is not assigned")
		return
	var bullet = bullet_scene.instantiate()
	get_tree().current_scene.add_child(bullet)
	
	bullet.global_position = muzzle.global_position
	bullet.global_rotation = muzzle.global_rotation
	
	
	
	
