extends CharacterBody2D

signal parried_hit(attacker: Node, energy_total: float)
signal energy_updated(current_energy: float, max_energy: float)
signal hp_updated(current_hp: float, max_hp: float)
signal player_died
var sprint_toggled := false
@export var move_speed := 280.0
@export var jump_velocity := -460.0
@export var gravity := 1100.0
@export var wall_bounce_x := 420.0
@export var wall_bounce_y := -260.0
@export var bounce_lock_time := 0.14
@export var max_hp := 100.0
@export var hurt_invuln_time := 0.75
@export var bad_parry_window := 0.22
@export var bad_parry_damage := 25.0
@export var bad_parry_knockback_mult := 1.4
@export var boss_spawn_path: NodePath
@export var heal_on_boss_teleport := true
@export var walk_speed := 260.0
@export var min_jump_power := -280.0
@export var max_jump_power := -520.0
@export var jump_charge_time := 0.28
@export var fall_gravity := 1150.0
@export var fast_fall_gravity := 1550.0
@export var squish_speed_boost := 1.25
@export var squish_shape := Vector2(1.3, 0.75)
@export var jump_coil_shape := Vector2(1.28, 0.72)

@export var dash_speed := 720.0
@export var dash_duration := 0.16
@export var dash_cooldown := 0.50
@export var dash_damage := 8.0
@export var dash_knockback := 220.0

@export var max_energy := 100.0
@export var charge_speed := 65.0
@export var quick_attack_threshold := 0.18
@export var quick_attack_cooldown := 0.28
@export var quick_attack_snap := 75.0
@export var quick_attack_damage := 15.0
@export var quick_attack_knockback := 300.0

@export var launch_power := 780.0
@export var launch_up_bias := -0.82
@export var charged_attack_damage := 40.0
@export var charged_attack_knockback := 520.0
@export var parry_duration := 0.18
@export var parry_wait := 0.35
@export var parry_bonus_energy := 35.0

@onready var sprite: AnimatedSprite2D = get_node_or_null("Sprite") if has_node("Sprite") else get_node_or_null("AnimatedSprite2D")
@onready var parry_box: Area2D = get_node_or_null("ParryBox")
@onready var burst_box: Area2D = get_node_or_null("BurstBox")

var current_hp := 100.0
var hurt_invuln_timer := 0.0
var bad_parry_timer := 0.0
var parry_grace_time := 0.0
var is_dead := false
var _announced_full_charge := false
var respawn_position: Vector2
var current_energy := 0.0
var charging := false
var was_charging := false
var compress_hold_time := 0.0
var quick_attack_cd_timer := 0.0

var dash_active_timer := 0.0
var dash_cd_timer := 0.0
var dash_dir := 1.0

var jump_coiling := false
var jump_hold_time := 0.0

var squished := false
var active_parry_time := 0.0
var parry_cooldown_time := 0.0
var grounded_last_frame := true
var look_dir := 1

var current_attack_damage := 0.0
var current_attack_knockback := Vector2.ZERO
var hit_targets: Array[Node] = []


func _ready() -> void:
	respawn_position = global_position
	if not is_in_group("player"):
		add_to_group("player")
	current_hp = max_hp
	hp_updated.emit(current_hp, max_hp)

	if parry_box != null:
		parry_box.monitoring = false
		parry_box.area_entered.connect(_on_parry_hit_area)
		parry_box.body_entered.connect(_on_parry_hit_body)

	if burst_box != null:
		burst_box.monitoring = false
		burst_box.body_entered.connect(_on_burst_hit_body)
		burst_box.area_entered.connect(_on_burst_hit_area)


func set_checkpoint(new_pos: Vector2) -> void:
	respawn_position = new_pos


func die_and_respawn() -> void:
	velocity = Vector2.ZERO
	global_position = respawn_position
	current_hp = max_hp
	hp_updated.emit(current_hp, max_hp)
	current_energy = 0.0
	energy_updated.emit(current_energy, max_energy)
	if sprite != null:
		sprite.modulate = Color.WHITE
	sprint_toggled = false
	is_dead = false
	_play_state("idle", true)


func _physics_process(delta: float) -> void:
	_tick_timers(delta)
	if is_dead:
		_apply_gravity(delta)
		move_and_slide()
		return
	_read_controls(delta)
	_apply_gravity(delta)
	move_and_slide()
	_update_visuals(delta)
	grounded_last_frame = is_on_floor()


func _tick_timers(delta: float) -> void:
	if hurt_invuln_timer > 0.0:
		hurt_invuln_timer -= delta
	if bad_parry_timer > 0.0:
		bad_parry_timer -= delta
	if parry_grace_time > 0.0:
		parry_grace_time -= delta

	if active_parry_time > 0.0:
		active_parry_time -= delta
		if active_parry_time <= 0.0 and parry_box != null:
			parry_box.monitoring = false

	if parry_cooldown_time > 0.0:
		parry_cooldown_time -= delta

	if quick_attack_cd_timer > 0.0:
		quick_attack_cd_timer -= delta

	if dash_cd_timer > 0.0:
		dash_cd_timer -= delta

	if dash_active_timer > 0.0:
		dash_active_timer -= delta
		if dash_active_timer <= 0.0 and burst_box != null and not charging:
			burst_box.monitoring = false


func _read_controls(delta: float) -> void:
	var move_dir := Input.get_axis("move_left", "move_right")
	if move_dir != 0.0 and dash_active_timer <= 0.0:
		look_dir = int(sign(move_dir))
		if sprite != null:
			sprite.flip_h = (look_dir < 0)

	if Input.is_action_just_pressed("dash") and dash_cd_timer <= 0.0 and dash_active_timer <= 0.0:
		dash_active_timer = dash_duration
		dash_cd_timer = dash_cooldown
		dash_dir = signf(move_dir) if move_dir != 0.0 else float(look_dir)
		jump_coiling = false
		_play_state("release_dash", true)
		_start_hitbox(0.95, dash_damage, Vector2(dash_dir * dash_knockback, -80.0), dash_duration)

	if Input.is_action_just_pressed("flatten"):
		sprint_toggled = not sprint_toggled

	squished = sprint_toggled
	var speed_bonus := squish_speed_boost if squished else 1.0

	if dash_active_timer > 0.0:
		velocity = Vector2(dash_dir * dash_speed, 0.0)
	elif charging or jump_coiling:
		velocity.x = move_toward(velocity.x, move_dir * walk_speed * 0.45, 1800.0 * delta)
	else:
		velocity.x = move_toward(velocity.x, move_dir * walk_speed * speed_bonus, 2200.0 * delta)

	if dash_active_timer <= 0.0:
		if Input.is_action_just_pressed("jump") and is_on_floor():
			jump_coiling = true
			jump_hold_time = 0.0
			_play_state("compress_start", true)

		if jump_coiling:
			if Input.is_action_pressed("jump") and is_on_floor():
				jump_hold_time += delta
			else:
				var charge_t := clampf(jump_hold_time / jump_charge_time, 0.0, 1.0)
				velocity.y = lerpf(min_jump_power, max_jump_power, charge_t)
				jump_coiling = false
				jump_hold_time = 0.0
				_play_state("jump_start", true)

	if Input.is_action_just_pressed("parry") and parry_cooldown_time <= 0.0:
		active_parry_time = maxf(parry_duration, 0.22)
		parry_grace_time = 0.08
		bad_parry_timer = active_parry_time + bad_parry_window
		parry_cooldown_time = parry_wait
		if parry_box != null:
			parry_box.monitoring = true
			_check_instant_parry()
		_play_state("parry", true)

	if Input.is_action_pressed("attack"):
		if not charging:
			charging = true
			compress_hold_time = 0.0
			_announced_full_charge = false
			if quick_attack_cd_timer <= 0.0:
				_play_state("compress_start", true)
		compress_hold_time += delta
		_gain_energy(charge_speed * delta)
		if current_energy >= max_energy and not _announced_full_charge:
			_announced_full_charge = true
			print("CHARGE READY! Energy: ", current_energy)
		was_charging = true
	else:
		if was_charging:
			if compress_hold_time < quick_attack_threshold:
				if quick_attack_cd_timer <= 0.0:
					_fire_quick_attack()
				else:
					current_energy = 0.0
					energy_updated.emit(current_energy, max_energy)
			else:
				_fire_charged_release(move_dir)
		charging = false
		was_charging = false
		compress_hold_time = 0.0
		_announced_full_charge = false


func _fire_quick_attack() -> void:
	quick_attack_cd_timer = quick_attack_cooldown
	velocity.x += float(look_dir) * quick_attack_snap
	_play_state("release", true)
	_start_hitbox(1.05, quick_attack_damage, Vector2(float(look_dir) * quick_attack_knockback, -140.0), 0.12)
	current_energy = 0.0
	energy_updated.emit(current_energy, max_energy)


func _fire_charged_release(move_dir: float) -> void:
	var charge_ratio := clampf(current_energy / max_energy, 0.0, 1.0)
	var power_scale := lerpf(0.35, 1.15, charge_ratio)

	var horiz := move_dir if move_dir != 0.0 else float(look_dir) * 0.65
	var boost_vec := Vector2(horiz, launch_up_bias).normalized()
	velocity = boost_vec * (launch_power * power_scale)

	var dmg := lerpf(quick_attack_damage, charged_attack_damage, charge_ratio)
	var kb_dir := signf(horiz) if horiz != 0.0 else float(look_dir)
	var kb := Vector2(kb_dir * charged_attack_knockback * lerpf(0.6, 1.2, charge_ratio), -240.0)

	_play_state("release", true)
	_start_hitbox(lerpf(1.1, 1.55, charge_ratio), dmg, kb, 0.18)

	current_energy = 0.0
	energy_updated.emit(current_energy, max_energy)


func _start_hitbox(box_scale: float, dmg: float, knockback: Vector2, active_time: float) -> void:
	if burst_box == null:
		return
	hit_targets.clear()
	current_attack_damage = dmg
	current_attack_knockback = knockback
	burst_box.scale = Vector2.ONE * box_scale
	burst_box.monitoring = true

	await get_tree().physics_frame
	if burst_box != null and burst_box.monitoring:
		for body in burst_box.get_overlapping_bodies():
			_on_burst_hit_body(body)

	await get_tree().create_timer(active_time).timeout
	if burst_box != null:
		burst_box.monitoring = false


func _on_burst_hit_body(body: Node2D) -> void:
	if body == self or body in hit_targets:
		return
	if body.has_method("take_damage"):
		hit_targets.append(body)
		body.take_damage(current_attack_damage, current_attack_knockback)


func _on_burst_hit_area(area: Area2D) -> void:
	var target := area.get_parent()
	if target == self or target in hit_targets:
		return
	if target != null and target.has_method("take_damage"):
		hit_targets.append(target)
		target.take_damage(current_attack_damage, current_attack_knockback)


func _apply_gravity(delta: float) -> void:
	if dash_active_timer > 0.0:
		return
	if not is_on_floor():
		var current_grav := fast_fall_gravity if velocity.y > 0.0 else fall_gravity
		velocity.y += current_grav * delta
	elif velocity.y > 0.0:
		velocity.y = 0.0


func _update_visuals(delta: float) -> void:
	if sprite == null:
		return

	var wanted_scale := Vector2.ONE
	if jump_coiling:
		var coil_t := clampf(jump_hold_time / jump_charge_time, 0.0, 1.0)
		wanted_scale = Vector2.ONE.lerp(jump_coil_shape, coil_t)
	elif squished:
		wanted_scale = squish_shape

	sprite.scale = sprite.scale.lerp(wanted_scale, 16.0 * delta)

	if not grounded_last_frame and is_on_floor() and dash_active_timer <= 0.0:
		_play_state("land", true)
		return

	if sprite.sprite_frames != null and not sprite.sprite_frames.get_animation_loop(sprite.animation) and sprite.is_playing():
		return

	if dash_active_timer > 0.0:
		_play_state("release_dash")
	elif active_parry_time > 0.0:
		_play_state("parry")
	elif charging or jump_coiling:
		_play_state("compress_hold")
	elif squished:
		_play_state("dodge")
	elif not is_on_floor():
		if velocity.y < -120.0:
			_play_state("jump_rise")
		elif absf(velocity.y) <= 120.0:
			_play_state("jump_apex")
		else:
			_play_state("jump_fall")
	else:
		if absf(velocity.x) > 15.0:
			_play_state("move")
		else:
			_play_state("idle")


func _play_state(anim_name: String, restart := false) -> void:
	if sprite == null or sprite.sprite_frames == null or not sprite.sprite_frames.has_animation(anim_name):
		return
	if restart or sprite.animation != anim_name or not sprite.is_playing():
		sprite.play(anim_name)


func _gain_energy(amount: float) -> void:
	current_energy = clampf(current_energy + amount, 0.0, max_energy)
	energy_updated.emit(current_energy, max_energy)


func _check_instant_parry() -> void:
	await get_tree().physics_frame
	if parry_box == null or not parry_box.monitoring or active_parry_time <= 0.0:
		return
	for area in parry_box.get_overlapping_areas():
		if active_parry_time <= 0.0:
			return
		_on_parry_hit_area(area)
	if parry_box == null or not parry_box.monitoring or active_parry_time <= 0.0:
		return
	for body in parry_box.get_overlapping_bodies():
		if active_parry_time <= 0.0:
			return
		_on_parry_hit_body(body)


func _notify_enemy_parried(attacker: Node) -> void:
	if attacker == null or not is_instance_valid(attacker):
		return
	if attacker.has_method("parry"):
		attacker.call("parry")
	elif attacker.has_method("on_parried"):
		attacker.call("on_parried")
	var parent := attacker.get_parent()
	if parent != null and is_instance_valid(parent) and parent != attacker:
		if parent.has_method("parry"):
			parent.call("parry")
		elif parent.has_method("on_parried"):
			parent.call("on_parried")


func _on_parry_hit_area(area: Area2D) -> void:
	if area == null or not is_instance_valid(area):
		return
	if active_parry_time <= 0.0 or parry_box == null or not parry_box.monitoring:
		return

	if area.is_in_group("enemy_attack") or area.name in ["meelehit", "spearhit"]:
		_notify_enemy_parried(area)
		_succeed_parry(area.get_parent())
	elif area.is_in_group("enemy_projectile"):
		if area.has_method("reflect"):
			var shooter_node := area.get("shooter") as Node2D
			if shooter_node != null and is_instance_valid(shooter_node) and shooter_node.is_inside_tree():
				var aim_point := shooter_node.global_position + Vector2(0.0, -35.0)
				area.call("reflect", aim_point, true)
			else:
				area.call("reflect", Vector2.ZERO, false)
		_succeed_parry(area)


func _on_parry_hit_body(body: Node2D) -> void:
	if body == null or not is_instance_valid(body):
		return
	if active_parry_time <= 0.0 or parry_box == null or not parry_box.monitoring:
		return
	if body.is_in_group("enemy_projectile"):
		_succeed_parry(body)


func _succeed_parry(attacker: Node) -> void:
	if active_parry_time <= 0.0:
		return

	active_parry_time = 0.0
	bad_parry_timer = 0.0
	parry_grace_time = 0.0
	hurt_invuln_timer = maxf(hurt_invuln_timer, 0.35)
	if parry_box != null:
		parry_box.set_deferred("monitoring", false)

	_gain_energy(parry_bonus_energy)
	print("PARRY SUCCESS! Energy: ", current_energy)

	Engine.time_scale = 0.05
	await get_tree().create_timer(0.045, true, false, true).timeout
	Engine.time_scale = 1.0

	parried_hit.emit(attacker, current_energy)


func take_damage(amount: float, knockback: Vector2 = Vector2.ZERO, force_bad_parry := false) -> void:
	if is_dead:
		return
	if active_parry_time > 0.0 and not force_bad_parry:
		return
	if parry_grace_time > 0.0 and not force_bad_parry:
		return
	if hurt_invuln_timer > 0.0 and not force_bad_parry:
		return

	var is_bad_parry := force_bad_parry or (active_parry_time <= 0.0 and bad_parry_timer > 0.0)
	var final_damage := bad_parry_damage if is_bad_parry else amount
	var final_kb := knockback * (bad_parry_knockback_mult if is_bad_parry else 1.0)
	active_parry_time = 0.0
	parry_grace_time = 0.0
	bad_parry_timer = 0.0
	hurt_invuln_timer = hurt_invuln_time
	jump_coiling = false
	charging = false
	was_charging = false
	_announced_full_charge = false

	current_hp = clampf(current_hp - final_damage, 0.0, max_hp)
	hp_updated.emit(current_hp, max_hp)

	if final_kb != Vector2.ZERO:
		velocity = final_kb

	print("BAD PARRY! HP: " if is_bad_parry else "HIT! HP: ", current_hp)

	if current_hp <= 0.0:
		is_dead = true
		velocity = Vector2.ZERO
		_play_state("death", true)
		player_died.emit()
		await get_tree().create_timer(0.6).timeout
		if is_dead and is_inside_tree():
			die_and_respawn()
		return

	_play_state("hurt", true)
	_flash_hurt()


func _flash_hurt() -> void:
	if sprite == null:
		return
	sprite.modulate = Color(2.2, 0.45, 0.45, 1.0)
	await get_tree().create_timer(0.10).timeout
	if is_instance_valid(sprite) and not is_dead:
		sprite.modulate = Color.WHITE


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("jumpboss") and boss_spawn_path != NodePath():
		var marker := get_node_or_null(boss_spawn_path) as Node2D
		if marker != null:
			velocity = Vector2.ZERO
			jump_coiling = false
			jump_hold_time = 0.0
			charging = false
			was_charging = false
			sprint_toggled = false
			squished = false
			global_position = marker.global_position
			set_checkpoint(marker.global_position)
			if heal_on_boss_teleport:
				current_hp = max_hp
				hp_updated.emit(current_hp, max_hp)

@onready var bgm_player: AudioStreamPlayer2D = get_tree().current_scene.get_node_or_null("bgmplayer")
@onready var boss_bgm_player: AudioStreamPlayer2D = get_tree().current_scene.get_node_or_null("boss1")

const BGM_BASE_DB := -6.0
var _music_tween: Tween


func set_boss_music(enabled: bool, fade_time := 0.35) -> void:
	if bgm_player == null or boss_bgm_player == null:
		return

	if _music_tween != null and _music_tween.is_valid():
		_music_tween.kill()

	var target_on: AudioStreamPlayer2D = boss_bgm_player if enabled else bgm_player
	var target_off: AudioStreamPlayer2D = bgm_player if enabled else boss_bgm_player

	if not target_on.playing:
		target_on.volume_db = -24.0
		target_on.play()

	_music_tween = create_tween()
	_music_tween.set_parallel(true)
	_music_tween.tween_property(target_on, "volume_db", BGM_BASE_DB, fade_time)
	if target_off.playing:
		_music_tween.tween_property(target_off, "volume_db", -24.0, fade_time)
		_music_tween.chain().tween_callback(target_off.stop)


func teleport_to_boss(boss_marker: Marker2D) -> void:
	if boss_marker != null:
		global_position = boss_marker.global_position
		velocity = Vector2.ZERO
	set_boss_music(true)


func teleport_to_normal(spawn_marker: Marker2D) -> void:
	if spawn_marker != null:
		global_position = spawn_marker.global_position
		velocity = Vector2.ZERO
	set_boss_music(false)
