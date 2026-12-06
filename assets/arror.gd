extends Area2D

@export var speed := 380.0
@export var damage := 15.0
@export var reflected_speed_multiplier := 1.45
@export var reflected_damage := 25.0
@export var lifetime := 3.5

var direction := Vector2.LEFT
var velocity := Vector2.ZERO
var shooter: Node2D = null
var reflected := false
var _life_timer := 0.0

@onready var sprite: Sprite2D = $Sprite2D

func _ready() -> void:
	if not is_in_group("enemy_projectile"):
		add_to_group("enemy_projectile")
	monitoring = true
	monitorable = true

	if direction.length_squared() < 0.001:
		direction = Vector2.LEFT
	else:
		direction = direction.normalized()

	if velocity.length_squared() < 0.001:
		velocity = direction * speed

	rotation = direction.angle()

	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	if not area_entered.is_connected(_on_area_entered):
		area_entered.connect(_on_area_entered)

func _physics_process(delta: float) -> void:
	if velocity.length_squared() > 0.001:
		direction = velocity.normalized()
	elif direction.length_squared() > 0.001:
		direction = direction.normalized()
		velocity = direction * speed

	rotation = direction.angle()
	global_position += velocity * delta
	_life_timer += delta

	if _life_timer >= lifetime:
		queue_free()
		return

	if reflected:
		for body in get_overlapping_bodies():
			_try_hit_target(body)
		for area in get_overlapping_areas():
			_try_hit_target(area.get_parent())

func reflect(target_pos: Vector2 = Vector2.ZERO, has_target := false) -> void:
	if reflected:
		return
	reflected = true
	_life_timer = 0.0

	var current_spd := maxf(velocity.length(), speed) * reflected_speed_multiplier
	speed = current_spd

	if has_target and target_pos != Vector2.ZERO:
		direction = (target_pos - global_position).normalized()
	elif shooter != null and is_instance_valid(shooter):
		direction = (shooter.global_position + Vector2(0.0, -12.0) - global_position).normalized()
	else:
		direction = -direction

	if direction.length_squared() < 0.001:
		direction = Vector2.RIGHT

	velocity = direction * current_spd
	rotation = direction.angle()

	if sprite != null:
		sprite.modulate = Color(0.25, 1.0, 0.95, 1.0)

func _on_body_entered(body: Node) -> void:
	if body == null or not is_instance_valid(body):
		return

	if not reflected:
		if body == shooter or body.is_in_group("enemy"):
			return
		if body.is_in_group("player") and body.has_method("take_damage"):
			body.take_damage(damage, direction * 260.0)
			queue_free()
			return
		if body is StaticBody2D or body is AnimatableBody2D or body is TileMapLayer:
			queue_free()
		return

	_try_hit_target(body)

func _on_area_entered(area: Area2D) -> void:
	if area == null or not is_instance_valid(area):
		return
	if area.name == "ParryBox" or area.is_in_group("parry_box"):
		return
	if reflected and not area.is_in_group("enemy_projectile"):
		_try_hit_target(area.get_parent())

func _try_hit_target(target: Node) -> void:
	if target == null or not is_instance_valid(target) or target == self:
		return
	if target.is_in_group("player") or target.has_method("_fire_quick_attack"):
		return
	if target.has_method("take_damage"):
		_flash_target(target)
		target.take_damage(reflected_damage, direction * 320.0)
		queue_free()
	elif target is StaticBody2D or target is AnimatableBody2D or target is TileMapLayer:
		queue_free()

func _flash_target(target: Node) -> void:
	var target_visual: CanvasItem = null
	if target.has_node("AnimatedSprite2D"):
		target_visual = target.get_node("AnimatedSprite2D") as CanvasItem
	elif target.has_node("Sprite2D"):
		target_visual = target.get_node("Sprite2D") as CanvasItem
	elif target.has_node("ColorRect"):
		target_visual = target.get_node("ColorRect") as CanvasItem

	if target_visual == null:
		return

	var orig_modulate := target_visual.modulate
	target_visual.modulate = Color(2.5, 2.5, 2.5, 1.0)

	var tree := get_tree()
	if tree != null:
		await tree.create_timer(0.08).timeout
		if is_instance_valid(target_visual):
			target_visual.modulate = orig_modulate
