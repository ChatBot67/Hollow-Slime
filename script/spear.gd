extends CharacterBody2D

signal parried

@export var max_hp := 90.0
@export var walk_speed := 95.0
@export var patrol_range := 150.0
@export var aggro_range := 650.0
@export var thrust_range := 145.0
@export var preferred_min_range := 85.0
@export var attack_cooldown := 1.85
@export var windup_time := 0.34
@export var active_time := 0.28
@export var thrust_damage := 18.0
@export var knockback_force := Vector2(300.0, -130.0)
@export var gravity := 1150.0
@export var base_faces_left := false

@onready var anim_sprite: AnimatedSprite2D = get_node_or_null("AnimatedSprite2D")
@onready var collision_shape: CollisionShape2D = get_node_or_null("CollisionShape2D")
@onready var spear_hitbox: Area2D = get_node_or_null("spearhit")

var hp := 90.0
var spawn_x := 0.0
var patrol_dir := 1.0
var facing_dir := 1.0
var player: Node2D = null
var is_dead := false
var is_attacking := false
var is_parryable := false
var is_hurt := false
var is_parried := false
var _hit_landed := false

func _ready() -> void:
	if not is_in_group("enemy"):
		add_to_group("enemy")
	hp = max_hp
	spawn_x = global_position.x
	player = _find_player()

	if spear_hitbox != null:
		if not spear_hitbox.is_in_group("enemy_attack"):
			spear_hitbox.add_to_group("enemy_attack")
		spear_hitbox.monitoring = false
		spear_hitbox.monitorable = false
		if not spear_hitbox.body_entered.is_connected(_on_spear_body_entered):
			spear_hitbox.body_entered.connect(_on_spear_body_entered)
		if not spear_hitbox.area_entered.is_connected(_on_spear_area_entered):
			spear_hitbox.area_entered.connect(_on_spear_area_entered)

	_play_anim("idle")
	_ai_loop()

func _find_player() -> Node2D:
	var p := get_tree().get_first_node_in_group("player") as Node2D
	if p != null and is_instance_valid(p):
		return p
	var scene := get_tree().current_scene
	if scene != null:
		for node in scene.find_children("*", "CharacterBody2D", true, false):
			if node != self and node is Node2D and (node.is_in_group("player") or node.has_method("_fire_quick_attack")):
				return node as Node2D
	return null

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y += gravity * delta

	if is_dead:
		velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
		move_and_slide()
		return

	if not is_attacking and not is_hurt and not is_parried:
		_update_movement(delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, 950.0 * delta)

	move_and_slide()
	_update_facing()
	_update_anim()
	_poll_active_hits()

func _update_movement(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		player = _find_player()
	if player == null or not is_instance_valid(player):
		_patrol_step()
		return

	var dx := player.global_position.x - global_position.x
	var dist := absf(dx)
	if dist > aggro_range:
		_patrol_step()
	elif dist > thrust_range * 0.9:
		var move_dir := signf(dx) if dx != 0.0 else 1.0
		facing_dir = move_dir
		velocity.x = move_dir * walk_speed
	elif dist < preferred_min_range:
		var back_dir := -signf(dx) if dx != 0.0 else -1.0
		facing_dir = signf(dx) if dx != 0.0 else facing_dir
		velocity.x = back_dir * (walk_speed * 0.65)
	else:
		velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)

func _patrol_step() -> void:
	if global_position.x > spawn_x + patrol_range:
		patrol_dir = -1.0
	elif global_position.x < spawn_x - patrol_range:
		patrol_dir = 1.0
	facing_dir = patrol_dir
	velocity.x = patrol_dir * (walk_speed * 0.65)

func _update_facing() -> void:
	if is_dead or anim_sprite == null:
		return
	if not is_attacking and not is_parried and absf(velocity.x) > 8.0:
		facing_dir = signf(velocity.x)
	elif player != null and is_instance_valid(player):
		var dx := player.global_position.x - global_position.x
		if absf(dx) > 4.0 and absf(dx) <= aggro_range:
			facing_dir = signf(dx)

	var wants_left := facing_dir < 0.0
	anim_sprite.flip_h = (not wants_left) if base_faces_left else wants_left

	if spear_hitbox != null:
		spear_hitbox.scale.x = -1.0 if wants_left else 1.0

func _update_anim() -> void:
	if is_dead or is_attacking or is_hurt or is_parried:
		return
	if absf(velocity.x) > 12.0:
		_play_anim("walk")
	else:
		_play_anim("idle")

func _ai_loop() -> void:
	while is_inside_tree() and not is_dead:
		await get_tree().create_timer(attack_cooldown).timeout
		if not is_inside_tree() or is_dead:
			break
		if is_hurt or is_attacking or is_parried:
			continue
		if player == null or not is_instance_valid(player):
			player = _find_player()
		if player != null and is_instance_valid(player):
			if global_position.distance_to(player.global_position) <= thrust_range:
				await _do_thrust()

func _set_spear_active(active: bool) -> void:
	if spear_hitbox != null:
		spear_hitbox.set_deferred("monitoring", active)
		spear_hitbox.set_deferred("monitorable", active)

func _do_thrust() -> void:
	if is_dead or is_attacking or is_parried:
		return
	is_attacking = true
	is_parryable = true
	_hit_landed = false
	velocity.x = 0.0
	_update_facing()
	_play_anim("atk1", true)

	await get_tree().create_timer(windup_time).timeout
	if not is_inside_tree() or is_dead or is_hurt or is_parried:
		is_parryable = false
		is_attacking = false
		return

	velocity.x = facing_dir * 210.0
	_set_spear_active(true)
	await get_tree().physics_frame
	if not is_inside_tree() or is_dead or is_hurt or is_parried:
		is_parryable = false
		_set_spear_active(false)
		is_attacking = false
		return
	_poll_active_hits()

	await get_tree().create_timer(active_time).timeout
	_set_spear_active(false)
	is_parryable = false
	if not is_inside_tree() or is_dead or is_hurt or is_parried:
		is_attacking = false
		return

	await get_tree().create_timer(0.18).timeout
	is_attacking = false
	if not is_dead and not is_hurt and not is_parried:
		_play_anim("idle")

func _poll_active_hits() -> void:
	if is_dead or is_parried or not is_attacking or _hit_landed:
		return
	if spear_hitbox == null or not spear_hitbox.monitoring:
		return
	for body in spear_hitbox.get_overlapping_bodies():
		_handle_body(body)

func _on_spear_body_entered(body: Node) -> void:
	if is_attacking and not is_parried and not _hit_landed:
		_handle_body(body)

func _on_spear_area_entered(area: Area2D) -> void:
	if is_attacking and not is_parried and not _hit_landed and area != null:
		var parent := area.get_parent()
		if parent != null and parent.is_in_group("player"):
			_damage_player(parent)

func _handle_body(body: Node) -> void:
	if body == null or not is_instance_valid(body) or is_parried or body == self:
		return
	if body.is_in_group("player"):
		_damage_player(body)

func apply_parry() -> void:
	parry()

func on_parried() -> void:
	parry()

func parry() -> void:
	if is_dead or is_parried:
		return
	parried.emit()
	is_attacking = false
	is_parryable = false
	is_parried = true
	_hit_landed = true
	if anim_sprite != null:
		anim_sprite.modulate = Color.WHITE
	modulate = Color.WHITE
	_set_spear_active(false)
	velocity = Vector2(-facing_dir * 260.0, -140.0)
	await get_tree().create_timer(0.32).timeout
	if is_instance_valid(self) and not is_dead:
		is_parried = false

func _damage_player(target: Node) -> void:
	if _hit_landed or is_parried or target == null or not is_instance_valid(target):
		return
	if target.is_in_group("player") and target.has_method("take_damage"):
		_hit_landed = true
		var dir_x := signf(target.global_position.x - global_position.x)
		if dir_x == 0.0:
			dir_x = facing_dir
		target.take_damage(thrust_damage, Vector2(dir_x * knockback_force.x, knockback_force.y))

func take_damage(amount: float, knockback := Vector2.ZERO) -> void:
	if is_dead:
		return
	hp -= amount
	velocity = knockback
	is_parryable = false
	_set_spear_active(false)

	if hp <= 0.0:
		is_dead = true
		is_attacking = false
		is_hurt = false
		is_parried = false
		velocity.x = 0.0
		if collision_shape != null:
			collision_shape.set_deferred("disabled", true)
		_play_anim("ded", true)
		await get_tree().create_timer(1.0).timeout
		if is_instance_valid(self):
			queue_free()
		return

	is_hurt = true
	is_attacking = false
	is_parried = false
	_play_anim("dmg", true)
	await get_tree().create_timer(0.26).timeout
	if is_instance_valid(self) and not is_dead:
		is_hurt = false

func _play_anim(anim_name: String, restart := false) -> void:
	if anim_sprite == null or anim_sprite.sprite_frames == null:
		return
	if not anim_sprite.sprite_frames.has_animation(anim_name):
		return
	if restart or anim_sprite.animation != anim_name or not anim_sprite.is_playing():
		anim_sprite.play(anim_name)
