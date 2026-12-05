extends CharacterBody2D

## One player's avatar. The peer that owns it reads input and moves it;
## every other peer shows it at the position that owner reports.

@export var speed: float = 250.0
@export var boundary_margin: float = 25.0
@export var bullet_scene: PackedScene
@export var fire_interval: float = 0.2
@export var max_health: int = 100
@export var damage_immunity: float = 0.5
@export var state_send_rate: float = 30.0

@onready var aim_pivot: Node2D = $AimPivot
@onready var muzzle: Marker2D = $AimPivot/Muzzle
@onready var shoot_sound: AudioStreamPlayer2D = $ShootSound
@onready var muzzle_flash: Polygon2D = $AimPivot/MuzzleFlash

var peer_id: int = 1
var display_name: String = ""
var is_local: bool = false
var is_bot: bool = false

var fire_cooldown: float = 0.0
var health: int
var last_damage_time: float = -10.0
var is_dead:bool = false
var flash_tween: Tween

var _net_position: Vector2
var _net_aim: float = 0.0
var _state_timer: float = 0.0

signal health_change(current: int, maximum: int)
signal died
signal fired(position: Vector2, rotation: float)

func _ready() -> void:
	is_local = peer_id == Net.my_id()
	is_bot = is_local and Net.args.has("bot")
	health = max_health
	_net_position = position
	shoot_sound.stop()
	_add_name_label()
	health_change.emit(health, max_health)

func _add_name_label() -> void:
	var label := Label.new()
	label.text = display_name
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override(
		"font_color", Color(0.07, 1, 1) if is_local else Color(1, 1, 1, 0.8)
	)
	label.size = Vector2(120, 18)
	label.position = Vector2(-60, -52)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)

func _physics_process(delta: float) -> void:
	if is_dead:
		return

	if not is_local:
		position = position.lerp(_net_position, minf(delta * 15.0, 1.0))
		aim_pivot.rotation = lerp_angle(aim_pivot.rotation, _net_aim, minf(delta * 20.0, 1.0))
		return

	if _match_finished():
		return
	
	handle_movement()
	handle_aiming()
	move_and_slide()
	keep_inside_arena()
	handle_shooting(delta)
	send_state(delta)

func _match_finished() -> bool:
	var manager = get_tree().current_scene.get_node_or_null("GameManager")
	return manager != null and manager.finished

func handle_movement() -> void:
	if is_bot:
		velocity = Vector2.ZERO
		return
	var direction = Input.get_vector(
		"move_left",
		"move_right",
		"move_up",
		"move_down"
	)
	
	velocity = direction * speed

func handle_aiming() -> void:
	if is_bot:
		var target := _nearest_enemy()
		if target != null:
			aim_pivot.look_at(target.global_position)
		return
	aim_pivot.look_at(get_global_mouse_position())

func _nearest_enemy() -> Node2D:
	var nearest: Node2D = null
	var nearest_distance := INF
	for enemy in get_tree().get_nodes_in_group("enemies"):
		var distance := global_position.distance_squared_to(enemy.global_position)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = enemy
	return nearest

func keep_inside_arena() -> void:
	position = position.clamp(
		Vector2(boundary_margin, boundary_margin),
		Arena.SIZE - Vector2(boundary_margin, boundary_margin)
	)

func handle_shooting(delta: float) -> void:
	fire_cooldown = maxf(
		fire_cooldown - delta,  0.0
	)

	var wants_to_shoot := Input.is_action_pressed("shoot")
	if is_bot:
		wants_to_shoot = _nearest_enemy() != null
	
	if wants_to_shoot:
		if fire_cooldown <= 0.0:
			shoot()
			fire_cooldown = fire_interval

func shoot() -> void:
	play_fire_effects()
	fired.emit(muzzle.global_position, muzzle.global_rotation)

func play_fire_effects() -> void:
	show_muzzle_flash()
	shoot_sound.pitch_scale = randf_range(0.95, 1.05)
	shoot_sound.play()

## Sends this avatar's position and aim to the other players.
func send_state(delta: float) -> void:
	if not Net.is_online():
		return
	_state_timer += delta
	if _state_timer < 1.0 / state_send_rate:
		return
	_state_timer = 0.0
	Net.send_player_state(position, aim_pivot.rotation)

## Position and aim reported by the peer that owns this avatar.
func set_remote_state(new_position: Vector2, aim: float) -> void:
	if is_local:
		return
	_net_position = new_position
	_net_aim = aim

## Server: false while the player is dead or still in the short
## immunity window after the last hit.
func can_take_damage() -> bool:
	if is_dead:
		return false
	var now := Time.get_ticks_msec() / 1000.0
	if now - last_damage_time < damage_immunity:
		return false
	last_damage_time = now
	return true

## Every peer: shows the health the server reported.
func apply_health(value: int) -> void:
	if is_dead:
		return
	var took_damage := value < health
	health = value

	if took_damage:
		flash_damage()

	health_change.emit(health, max_health)

	if health == 0:
		die()

func die() -> void:
	if is_dead:
		return
	
	is_dead = true
	velocity = Vector2.ZERO
	modulate = Color(1, 1, 1, 0.35)
	died.emit()
	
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
