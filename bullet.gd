extends Area2D

@export var speed: float = 600.0
@export var lifetime: float = 2.0
@export var damage: int = 10

var shooter_peer: int = 0
## True only on the server; other peers show the bullet but do not apply damage.
var deals_damage: bool = true
var has_hit: bool = false

func _ready() -> void:
	body_entered.connect(_on_body_entered)

func _physics_process(delta: float) -> void:
	if has_hit:
		return
		
	position += transform.x.normalized() * speed * delta
	
	lifetime -= delta
	
	if lifetime <= 0.0:
		queue_free()

func _on_body_entered(body: Node2D) -> void:
	if has_hit:
		return
	
	if body.is_in_group("enemies"):
		has_hit = true
		
		if deals_damage and body.has_method("take_damage"):
			body.take_damage(damage, shooter_peer)
		queue_free()
