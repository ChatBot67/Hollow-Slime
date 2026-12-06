extends Area2D

@export var speed := 360.0
@export var reflected_speed := 650.0
@export var turn_speed := 5.0
@export var tracking_duration := 2.0
@export var stop_tracking_dist := 28.0
@export var damage := 20.0
@export var reflected_damage := 35.0
@export var lifetime := 4.0

var direction := Vector2.LEFT
var velocity := Vector2.ZERO
var target: Node2D = null
var shooter: Node = null
var reflected := false

var _elapsed := 0.0
var _locked := false
var _hit_done := false

@onready var anim: AnimatedSprite2D = $fly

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

	if not reflected and (target == null or not is_instance_valid(target)):
		target = _find_player()

	if anim != null and anim.sprite_frames != null and anim.sprite_frames.has_animation("default"):
		anim.play("default")

	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	if not area_entered.is_connected(_on_area_entered):
		area_entered.connect(_on_area_entered)

	get_tree().create_timer(lifetime).timeout.connect(func() -> void:
		if is_inside_tree():
			queue_free()
	)

func _find_player() -> Node2D:
	var p := get_tree().get_first_node_in_group("player") as Node2D
	if p != null and is_instance_valid(p):
		return p
	var scene := get_tree().current_scene
	if scene != null:
		for node in scene.find_children("*", "CharacterBody2D", true, false):
			if node is Node2D and node != shooter and node.has_method("take_damage"):
				return node as Node2D
	return null

func _find_boss() -> Node2D:
	if shooter != null and is_instance_valid(shooter) and shooter is Node2D:
		return shooter as Node2D
	for grp in ["boss", "enemy"]:
		for node in get_tree().get_nodes_in_group(grp):
			if node is Node2D and is_instance_valid(node):
				shooter = node
				return node as Node2D
	return null

func _physics_process(delta: float) -> void:
	if _hit_done:
		return
	_elapsed += delta

	if not reflected:
		if _elapsed <= tracking_duration and not _locked:
			if target == null or not is_instance_valid(target):
				target = _find_player()
			if target != null and is_instance_valid(target):
				var aim_pos := target.global_position + Vector2(0.0, -12.0)
				var to_target := aim_pos - global_position
				var dist := to_target.length()
				if dist <= stop_tracking_dist:
					_locked = true
				elif dist > 0.001:
					var desired_angle := (to_target / dist).angle()
					var new_angle := rotate_toward(direction.angle(), desired_angle, turn_speed * delta)
					direction = Vector2.from_angle(new_angle)
					rotation = new_angle

		velocity = direction * speed
		global_position += velocity * delta
	else:
		var boss_node := _find_boss()
		if boss_node != null and not _locked:
			var boss_pos := boss_node.global_position + Vector2(0.0, -16.0)
			var to_boss := boss_pos - global_position
			var dist := to_boss.length()
			if dist <= stop_tracking_dist:
				_locked = true
			elif dist > 0.001:
				var desired_angle := (to_boss / dist).angle()
				var new_angle := rotate_toward(direction.angle(), desired_angle, turn_speed * 2.5 * delta)
				direction = Vector2.from_angle(new_angle)
				rotation = new_angle

		velocity = direction * reflected_speed
		global_position += velocity * delta

		for body in get_overlapping_bodies():
			if body != null and is_instance_valid(body) and not body.is_in_group("player"):
				_try_hit_target(body, reflected_damage, 340.0)
				if _hit_done:
					return
		for area in get_overlapping_areas():
			if area != null and is_instance_valid(area) and not area.is_in_group("player") and not area.is_in_group("parry_box") and area.name != "ParryBox":
				_try_hit_target(area.get_parent(), reflected_damage, 340.0)
				if _hit_done:
					return

func parry(from_pos := Vector2.ZERO) -> void:
	reflect(from_pos)

func reflect(from_pos := Vector2.ZERO) -> void:
	if reflected or _hit_done:
		return
	reflected = true
	_elapsed = 0.0
	_locked = false

	var boss_node := _find_boss()
	if boss_node != null:
		target = boss_node
		var to_boss := (boss_node.global_position + Vector2(0.0, -16.0)) - global_position
		if to_boss.length_squared() > 0.001:
			direction = to_boss.normalized()
		else:
			direction = -direction
	elif from_pos != Vector2.ZERO:
		var away := global_position - from_pos
		direction = away.normalized() if away.length_squared() > 0.001 else -direction
	else:
		direction = -direction

	velocity = direction * reflected_speed
	rotation = direction.angle()
	if anim != null:
		anim.modulate = Color(0.25, 1.0, 0.95, 1.0)

func _try_hit_target(hit_node: Node, amount: float, kb_speed: float) -> void:
	if _hit_done or hit_node == null or not is_instance_valid(hit_node) or hit_node == self:
		return
	var candidate := hit_node
	if not candidate.has_method("take_damage") and candidate.get_parent() != null and candidate.get_parent().has_method("take_damage"):
		candidate = candidate.get_parent()
	if candidate.has_method("take_damage"):
		_hit_done = true
		if anim != null:
			anim.modulate = Color.WHITE
		var kb := direction * kb_speed
		if candidate.get_script() != null:
			candidate.call("take_damage", amount, kb)
		else:
			candidate.call("take_damage", amount)
		queue_free()

func _on_body_entered(body: Node) -> void:
	if _hit_done or body == null or not is_instance_valid(body) or body == self:
		return

	if not reflected:
		if body == shooter or body.is_in_group("enemy"):
			return
		var is_player := body.is_in_group("player") or (body is CharacterBody2D and body.has_method("take_damage"))
		if is_player:
			_try_hit_target(body, damage, 260.0)
			return
		if body is StaticBody2D or body is AnimatableBody2D or body is TileMapLayer:
			_hit_done = true
			queue_free()
	else:
		if body.is_in_group("player"):
			return
		_try_hit_target(body, reflected_damage, 340.0)
		if not _hit_done and (body is StaticBody2D or body is AnimatableBody2D or body is TileMapLayer):
			_hit_done = true
			queue_free()

func _on_area_entered(area: Area2D) -> void:
	if _hit_done or area == null or not is_instance_valid(area):
		return
	if area.name == "ParryBox" or area.is_in_group("parry_box"):
		return
	if reflected and not area.is_in_group("enemy_projectile") and not area.is_in_group("player"):
		_try_hit_target(area.get_parent(), reflected_damage, 340.0)
