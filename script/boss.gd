extends CharacterBody2D

@export var max_hp := 200
@export var gravity := 980.0
@export var friction := 1800.0
@export var knockback_scale := 0.25
@export var hit_flash_color := Color(2.4, 2.4, 2.4, 1.0)
@export var hit_flash_duration := 0.12

@export var melee_range := 90.0
@export var basic_atk_damage := 15
@export var basic_atk_windup := 0.35
@export var basic_atk_active_time := 0.25

@export var arm_projectile_scene: PackedScene
@export var arm_damage := 20
@export var attack_interval := 2.0

var current_hp := max_hp
var is_busy := false
var is_dead := false
var player: Node2D

var _flash_tween: Tween = null
var _attack_timer: Timer

@onready var body_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var muzzle: Marker2D = $muzzle
@onready var atk_hitbox: Area2D = get_node_or_null("atk_hitbox") as Area2D

func _ready() -> void:
	add_to_group("enemy")
	add_to_group("boss")
	current_hp = max_hp
	player = _find_player()

	_reset_visual_tint()

	if atk_hitbox != null:
		atk_hitbox.monitoring = false
		if not atk_hitbox.body_entered.is_connected(_on_atk_hitbox_body_entered):
			atk_hitbox.body_entered.connect(_on_atk_hitbox_body_entered)

	_play_anim("idle")

	_attack_timer = get_node_or_null("AttackTimer") as Timer
	if _attack_timer == null:
		_attack_timer = Timer.new()
		_attack_timer.name = "AttackTimer"
		_attack_timer.one_shot = false
		add_child(_attack_timer)

	_attack_timer.wait_time = attack_interval
	if not _attack_timer.timeout.is_connected(_on_attack_timer_timeout):
		_attack_timer.timeout.connect(_on_attack_timer_timeout)
	_attack_timer.start()

func _find_player() -> Node2D:
	var p := get_tree().get_first_node_in_group("player") as Node2D
	if p != null and is_instance_valid(p):
		return p
	var scene := get_tree().current_scene
	if scene != null:
		for node in scene.find_children("*", "CharacterBody2D", true, false):
			if node is Node2D and node != self and node.has_method("take_damage"):
				return node as Node2D
	return null

func _physics_process(delta: float) -> void:
	if is_on_floor():
		velocity.y = 0.0
		velocity.x = move_toward(velocity.x, 0.0, friction * delta)
	else:
		velocity.y += gravity * delta
		velocity.x = move_toward(velocity.x, 0.0, friction * 0.25 * delta)

	move_and_slide()

	if not is_busy and not is_dead:
		if player == null or not is_instance_valid(player):
			player = _find_player()
		if player != null:
			_face_player()

func _face_player() -> void:
	if player == null or not is_instance_valid(player):
		return
	var dx := player.global_position.x - global_position.x
	if absf(dx) < 4.0:
		return

	var facing_left := dx < 0.0
	body_sprite.flip_h = facing_left
	var dir_sign := -1.0 if facing_left else 1.0
	if muzzle != null:
		muzzle.position.x = absf(muzzle.position.x) * dir_sign
	if atk_hitbox != null:
		atk_hitbox.position.x = absf(atk_hitbox.position.x) * dir_sign

func _on_attack_timer_timeout() -> void:
	if is_busy or is_dead:
		return

	if player == null or not is_instance_valid(player):
		player = _find_player()

	if player != null and is_instance_valid(player):
		var dist_x := absf(player.global_position.x - global_position.x)
		if dist_x <= melee_range and atk_hitbox != null and _has_anim("attk"):
			await _perform_basic_attack()
			return

	await _perform_arm_attack()

func _perform_basic_attack() -> void:
	is_busy = true
	_play_anim("attk")

	await get_tree().create_timer(basic_atk_windup).timeout
	if not is_dead and atk_hitbox != null:
		atk_hitbox.monitoring = true

	await get_tree().create_timer(basic_atk_active_time).timeout
	if atk_hitbox != null:
		atk_hitbox.monitoring = false

	await get_tree().create_timer(0.25).timeout
	if atk_hitbox != null:
		atk_hitbox.monitoring = false
	is_busy = false
	if not is_dead:
		_play_anim("idle")

func _perform_arm_attack() -> void:
	is_busy = true
	_play_anim("shoot")
	await get_tree().create_timer(0.45).timeout

	if not is_dead and arm_projectile_scene != null:
		var proj := arm_projectile_scene.instantiate() as Area2D
		if proj != null:
			var parent_node: Node = get_tree().current_scene if get_tree().current_scene != null else get_parent()
			if parent_node != null and muzzle != null:
				var spawn_pos := muzzle.global_position
				var dir := Vector2.LEFT if body_sprite.flip_h else Vector2.RIGHT
				parent_node.add_child(proj)
				proj.global_position = spawn_pos
				proj.set("shooter", self)
				proj.set("damage", float(arm_damage))
				proj.set("direction", dir)
				if player != null and is_instance_valid(player):
					proj.set("target", player)
				proj.rotation = dir.angle()

	await get_tree().create_timer(0.35).timeout
	is_busy = false
	if not is_dead:
		_play_anim("idle")

func _on_atk_hitbox_body_entered(body: Node) -> void:
	if body != null and body.is_in_group("player") and body.has_method("take_damage"):
		body.take_damage(basic_atk_damage)

func take_damage(amount: float, knockback := Vector2.ZERO) -> void:
	if is_dead or amount <= 0.0:
		return

	_play_hit_flash()
	current_hp -= int(round(amount))
	if knockback != Vector2.ZERO:
		velocity += knockback * knockback_scale

	if current_hp <= 0:
		current_hp = 0
		_die()
		return

func _die() -> void:
	is_dead = true
	is_busy = true
	_reset_visual_tint()
	if _attack_timer != null:
		_attack_timer.stop()
	if atk_hitbox != null:
		atk_hitbox.monitoring = false

	_play_anim("ded")
	await get_tree().create_timer(1.4).timeout
	queue_free()

func _play_hit_flash() -> void:
	if body_sprite == null:
		return
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	body_sprite.modulate = hit_flash_color
	_flash_tween = create_tween()
	_flash_tween.tween_property(body_sprite, "modulate", Color.WHITE, hit_flash_duration)

func _reset_visual_tint() -> void:
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	modulate = Color.WHITE
	if body_sprite != null:
		body_sprite.modulate = Color.WHITE

func _has_anim(anim_name: StringName) -> bool:
	return body_sprite != null and body_sprite.sprite_frames != null and body_sprite.sprite_frames.has_animation(anim_name)

func _play_anim(anim_name: StringName) -> void:
	if _has_anim(anim_name):
		body_sprite.play(anim_name)
