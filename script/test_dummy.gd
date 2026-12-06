extends CharacterBody2D

const DEFAULT_PROJECTILE_SCENE := preload("res://scenes/enemy_projectile.tscn")

@export var max_hp := 100.0
@export var melee_range := 115.0
@export var shoot_range := 900.0
@export var attack_cooldown := 2.0
@export var melee_damage := 15.0
@export var projectile_scene: PackedScene

@onready var visual: CanvasItem = get_node_or_null("ColorRect") if has_node("ColorRect") else get_node_or_null("Sprite2D")
@onready var attack_box: Area2D = get_node_or_null("AttackBox")

var hp := 100.0
var base_color := Color(1.0, 0.55, 0.1)
var player: Node2D = null

func _ready() -> void:
	add_to_group("enemy")
	hp = max_hp
	if projectile_scene == null:
		projectile_scene = DEFAULT_PROJECTILE_SCENE
	if visual != null and "color" in visual:
		base_color = visual.color
	if attack_box != null:
		attack_box.monitoring = false
		attack_box.monitorable = false
		attack_box.add_to_group("enemy_attack")
		attack_box.body_entered.connect(_on_attack_box_body_entered)
		attack_box.area_entered.connect(_on_attack_box_area_entered)
	player = _find_player()
	_ai_loop()

func _find_player() -> Node2D:
	var p := get_tree().get_first_node_in_group("player") as Node2D
	if p != null:
		return p
	if get_tree().current_scene != null:
		for node in get_tree().current_scene.find_children("*", "CharacterBody2D", true, false):
			if node != self and node.has_method("_fire_quick_attack"):
				return node as Node2D
	return null

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y += 1150.0 * delta
	velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
	move_and_slide()

func _ai_loop() -> void:
	while is_inside_tree():
		await get_tree().create_timer(attack_cooldown).timeout
		if not is_inside_tree():
			break
		if player == null or not is_instance_valid(player):
			player = _find_player()
			if player == null:
				continue

		var dist := global_position.distance_to(player.global_position)
		if dist <= melee_range:
			await _do_melee_attack()
		elif dist <= shoot_range:
			await _do_ranged_shot()

func _do_melee_attack() -> void:
	_set_color(Color(1.0, 0.15, 0.15))
	await get_tree().create_timer(0.35).timeout
	if not is_inside_tree():
		return

	_set_color(Color(1.0, 0.95, 0.2))
	if attack_box != null:
		attack_box.set_deferred("monitoring", true)
		attack_box.set_deferred("monitorable", true)
		await get_tree().physics_frame
		if attack_box != null and attack_box.monitoring:
			for body in attack_box.get_overlapping_bodies():
				_try_deal_melee_damage(body)
	await get_tree().create_timer(0.22).timeout
	if attack_box != null:
		attack_box.set_deferred("monitoring", false)
		attack_box.set_deferred("monitorable", false)
	_set_color(base_color)

func _do_ranged_shot() -> void:
	_set_color(Color(0.2, 0.85, 1.0))
	await get_tree().create_timer(0.40).timeout
	if not is_inside_tree() or player == null:
		return

	var scene_to_spawn := projectile_scene if projectile_scene != null else DEFAULT_PROJECTILE_SCENE
	if scene_to_spawn != null:
		var proj := scene_to_spawn.instantiate()
		proj.shooter = self
		get_parent().add_child(proj)
		proj.global_position = global_position + Vector2(0, -35)
		proj.direction = (player.global_position - proj.global_position).normalized()

	_set_color(base_color)

func take_damage(amount: float, knockback := Vector2.ZERO) -> void:
	hp -= amount
	velocity = knockback
	_set_color(Color.WHITE)
	await get_tree().create_timer(0.10).timeout
	if is_instance_valid(self):
		_set_color(base_color)
	if hp <= 0.0:
		queue_free()

func _set_color(c: Color) -> void:
	if visual == null:
		return
	if "color" in visual:
		visual.color = c
	else:
		visual.modulate = c

func _on_attack_box_body_entered(body: Node) -> void:
	_try_deal_melee_damage(body)

func _on_attack_box_area_entered(area: Area2D) -> void:
	if area.name == "ParryBox" or area.is_in_group("parry_box"):
		return
	_try_deal_melee_damage(area.get_parent())

func _try_deal_melee_damage(target: Node) -> void:
	if target == null or not is_instance_valid(target) or target == self:
		return
	if target.is_in_group("player") and target.has_method("take_damage"):
		var dir_x := signf(target.global_position.x - global_position.x)
		if dir_x == 0.0:
			dir_x = 1.0
		var knockback_vec := Vector2(dir_x * 260.0, -140.0)
		target.take_damage(melee_damage, knockback_vec)
