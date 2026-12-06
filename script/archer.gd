extends CharacterBody2D

const ARROR_SCENE := preload("res://scenes/arror.tscn")

@export var max_hp := 80.0
@export var walk_speed := 70.0
@export var patrol_range := 140.0
@export var shoot_range := 900.0
@export var min_shoot_range := 90.0
@export var attack_cooldown := 2.0
@export var arrow_speed := 380.0
@export var arrow_damage := 15.0
@export var gravity := 1150.0
@export var base_faces_left := false

@onready var anim_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D

var hp := 80.0
var spawn_x := 0.0
var patrol_dir := 1.0
var facing_dir := 1.0
var player: Node2D = null
var is_dead := false
var is_attacking := false
var is_hurt := false

func _ready() -> void:
	if not is_in_group("enemy"):
		add_to_group("enemy")
	hp = max_hp
	spawn_x = global_position.x
	player = _find_player()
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

	if not is_attacking and not is_hurt:
		_update_movement()
	else:
		velocity.x = move_toward(velocity.x, 0.0, 950.0 * delta)

	move_and_slide()
	_update_facing()
	_update_anim()

func _update_movement() -> void:
	if player == null or not is_instance_valid(player):
		player = _find_player()

	if player == null or not is_instance_valid(player):
		_patrol_step()
		return

	var dx := player.global_position.x - global_position.x
	var dist := absf(dx)

	if dist > shoot_range:
		_patrol_step()
	elif dist > shoot_range * 0.85:
		patrol_dir = signf(dx) if dx != 0.0 else 1.0
		velocity.x = patrol_dir * walk_speed
	elif dist < min_shoot_range:
		var away_dir := -signf(dx) if dx != 0.0 else -1.0
		velocity.x = away_dir * (walk_speed * 0.75)
	else:
		velocity.x = move_toward(velocity.x, 0.0, 900.0 * get_physics_process_delta_time())

func _patrol_step() -> void:
	if global_position.x > spawn_x + patrol_range:
		patrol_dir = -1.0
	elif global_position.x < spawn_x - patrol_range:
		patrol_dir = 1.0
	velocity.x = patrol_dir * walk_speed

func _update_facing() -> void:
	if is_dead or anim_sprite == null:
		return

	if is_attacking and player != null and is_instance_valid(player):
		var dx := player.global_position.x - global_position.x
		if absf(dx) > 4.0:
			facing_dir = signf(dx)
	elif absf(velocity.x) > 8.0:
		facing_dir = signf(velocity.x)
	elif player != null and is_instance_valid(player) and absf(player.global_position.x - global_position.x) <= shoot_range:
		var dx := player.global_position.x - global_position.x
		if absf(dx) > 4.0:
			facing_dir = signf(dx)

	var wants_left := facing_dir < 0.0
	anim_sprite.flip_h = (not wants_left) if base_faces_left else wants_left

func _update_anim() -> void:
	if is_dead or is_attacking or is_hurt:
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
		if is_hurt or is_attacking:
			continue

		if player == null or not is_instance_valid(player):
			player = _find_player()

		if player != null and is_instance_valid(player) and global_position.distance_to(player.global_position) <= shoot_range:
			await _do_shoot_attack()

func _do_shoot_attack() -> void:
	if is_dead or is_attacking:
		return
	is_attacking = true
	velocity.x = 0.0
	_update_facing()
	_play_anim("attk", true)

	await get_tree().create_timer(0.36).timeout
	if not is_inside_tree() or is_dead:
		is_attacking = false
		return

	_spawn_arror()

	await get_tree().create_timer(0.45).timeout
	is_attacking = false
	if not is_dead and not is_hurt:
		_play_anim("idle")

func _spawn_arror() -> void:
	if ARROR_SCENE == null:
		return

	var parent_node: Node = get_parent()
	if get_tree().current_scene != null:
		parent_node = get_tree().current_scene
	if parent_node == null:
		return

	var arror := ARROR_SCENE.instantiate() as Area2D
	if arror == null:
		return

	var spawn_pos := global_position + Vector2(facing_dir * 24.0, -12.0)
	var aim_dir := Vector2(facing_dir, 0.0)

	if player == null or not is_instance_valid(player):
		player = _find_player()

	if player != null and is_instance_valid(player):
		var target_pos := player.global_position + Vector2(0.0, -12.0)
		var to_target := target_pos - spawn_pos
		if to_target.length_squared() > 0.001:
			aim_dir = to_target.normalized()

	parent_node.add_child(arror)
	arror.global_position = spawn_pos
	arror.rotation = aim_dir.angle()
	if "shooter" in arror:
		arror.shooter = self
	if "damage" in arror:
		arror.damage = arrow_damage
	if "speed" in arror:
		arror.speed = arrow_speed
	if "direction" in arror:
		arror.direction = aim_dir
	if "velocity" in arror:
		arror.velocity = aim_dir * arrow_speed

	print("ARROR SPAWNED -> archer_pos=", global_position, " spawn_pos=", spawn_pos, " dir=", aim_dir)

func take_damage(amount: float, knockback := Vector2.ZERO) -> void:
	if is_dead:
		return
	hp -= amount
	velocity = knockback

	if hp <= 0.0:
		is_dead = true
		is_attacking = false
		is_hurt = false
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
	_play_anim("dmg", true)
	modulate = Color(2.0, 2.0, 2.0)
	await get_tree().create_timer(0.12).timeout
	if is_instance_valid(self) and not is_dead:
		modulate = Color.WHITE
	await get_tree().create_timer(0.14).timeout
	if is_instance_valid(self) and not is_dead:
		is_hurt = false

func _play_anim(anim_name: String, restart := false) -> void:
	if anim_sprite == null or anim_sprite.sprite_frames == null:
		return
	if not anim_sprite.sprite_frames.has_animation(anim_name):
		return
	if restart or anim_sprite.animation != anim_name or not anim_sprite.is_playing():
		anim_sprite.play(anim_name)
