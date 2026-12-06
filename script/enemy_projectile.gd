extends Area2D

@export var speed := 380.0
@export var reflected_speed_multiplier := 1.45
@export var reflected_damage := 25.0
@export var lifetime := 3.5

var direction := Vector2.LEFT
var shooter: Node2D = null
var reflected := false
var _life_timer := 0.0

@onready var visual: CanvasItem = get_node_or_null("ColorRect") if has_node("ColorRect") else get_node_or_null("Sprite2D")

func _ready() -> void:
	add_to_group("enemy_projectile")
	collision_mask = collision_mask | 4 # Ensure Layer 3 (enemies/dummies) is detected
	monitoring = true
	monitorable = true
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)

func _physics_process(delta: float) -> void:
	position += direction * speed * delta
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
	speed *= reflected_speed_multiplier

	if has_target:
		direction = (target_pos - global_position).normalized()
	else:
		direction = -direction

	if visual != null:
		if "color" in visual:
			visual.color = Color(0.25, 1.0, 0.95, 1.0)
		else:
			visual.modulate = Color(0.25, 1.0, 0.95, 1.0)

func _on_body_entered(body: Node) -> void:
	if not reflected:
		if body == shooter or body.is_in_group("enemy"):
			return
		if body.is_in_group("player") and body.has_method("take_damage"):
			body.take_damage(15.0, direction * 260.0)
			queue_free()
			return
		queue_free()
		return
	_try_hit_target(body)

func _on_area_entered(area: Area2D) -> void:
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
	if target.has_node("ColorRect"):
		target_visual = target.get_node("ColorRect") as CanvasItem
	elif target.has_node("Sprite2D"):
		target_visual = target.get_node("Sprite2D") as CanvasItem
	elif target.has_node("AnimatedSprite2D"):
		target_visual = target.get_node("AnimatedSprite2D") as CanvasItem

	if target_visual == null:
		return

	var orig_color := Color.WHITE
	var has_color_prop := "color" in target_visual
	if has_color_prop:
		orig_color = target_visual.color
		target_visual.color = Color.WHITE
	else:
		orig_color = target_visual.modulate
		target_visual.modulate = Color(2.5, 2.5, 2.5, 1.0)

	var tree := get_tree()
	if tree != null:
		await tree.create_timer(0.08).timeout
		if is_instance_valid(target_visual):
			if has_color_prop:
				target_visual.color = orig_color
			else:
				target_visual.modulate = orig_color
