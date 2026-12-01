extends CharacterBody2D

@export var speed: float = 250.0
@export var boundary_margin: float = 25.0
@export var bullet_scene: PackedScene
@export var fire_interval: float = 0.2
@export var max_health: int = 100
@export var damage_immunity: float = 0.5

@onready var aim_pivot: Node2D = $AimPivot
@onready var muzzle: Marker2D = $AimPivot/Muzzle
@onready var shoot_sound: AudioStreamPlayer2D = $ShootSound
@onready var muzzle_flash: Polygon2D = $AimPivot/MuzzleFlash

var fire_cooldown: float = 0.0
var health: int
var damage_cooldown: float = 0.0
var is_dead:bool = false
var flash_tween: Tween

signal health_change(current: int, maximum: int)
signal died

func _ready() -> void:
	health = max_health
	health_change.emit(health, max_health)

func _physics_process(delta: float) -> void:
	if is_dead:
		return
	
	damage_cooldown = maxf(
		damage_cooldown - delta, 0.0
	)
	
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
	show_muzzle_flash()
	shoot_sound.pitch_scale = randf_range(0.95, 1.05)
	shoot_sound.play()
	
func take_damage(amount: int) -> void:
	if is_dead or damage_cooldown > 0.0:
		return
	
	if amount <= 0:
		return
	
	health = maxi(health - amount, 0)
	
	flash_damage()
	
	damage_cooldown = damage_immunity
	
	health_change.emit(health, max_health)
	
	print("player health: ", health)
	
	if health == 0:
		die()

func die() -> void:
	if is_dead:
		return
	
	is_dead = true
	velocity = Vector2.ZERO
	died.emit()
	
	print("GAME OVER")
	
func flash_damage() -> void:
	var sprite: Sprite2D = $AimPivot/Sprite2D
	
	sprite.modulate = Color(1.0, 0.3, 0.3)
	
	var tween = create_tween()
	
	tween.tween_property(
		sprite,
		"modulate",
		Color.WHITE,
		0.2
	)
	
func show_muzzle_flash() -> void:
	if flash_tween and flash_tween.is_valid():
		flash_tween.kill()
	muzzle_flash.show()
	
	flash_tween = create_tween()
	flash_tween.tween_interval(0.05)
	flash_tween.tween_callback(muzzle_flash.hide)
