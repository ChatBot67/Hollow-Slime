extends StaticBody2D

@export var base_bounce_velocity := -480.0   # 1st bounce (low)
@export var bounce_step := -150.0            # Extra boost per consecutive bounce
@export var max_bounce_velocity := -1080.0   # Fixed max height cap
@export var combo_reset_time := 2.2          # Seconds before bounce height resets

@onready var anim: AnimatedSprite2D = $AnimatedSprite2D
@onready var bounce_area: Area2D = $bouncearea
@onready var reset_timer: Timer = get_node_or_null("ResetTimer")

var bounce_count := 0

func _ready() -> void:
	if anim and anim.sprite_frames and anim.sprite_frames.has_animation("idle"):
		anim.play("idle")

	if not reset_timer:
		reset_timer = Timer.new()
		reset_timer.name = "ResetTimer"
		reset_timer.one_shot = true
		add_child(reset_timer)

	reset_timer.wait_time = combo_reset_time
	bounce_area.body_entered.connect(_on_bounce_area_body_entered)
	reset_timer.timeout.connect(_on_reset_timer_timeout)

	if anim:
		anim.animation_finished.connect(_on_animation_finished)

func _on_bounce_area_body_entered(body: Node2D) -> void:
	if not (body is CharacterBody2D):
		return
	# Only bounce when coming down onto the trampoline top
	if body.velocity.y < 0.0:
		return

	# Upward velocity is negative in Godot 2D, so maxf() clamps to the strongest upward launch
	var launch_velocity := maxf(
		base_bounce_velocity + (bounce_step * bounce_count),
		max_bounce_velocity
	)
	body.velocity.y = launch_velocity

	bounce_count += 1
	reset_timer.start()

	if anim and anim.sprite_frames and anim.sprite_frames.has_animation("bounce"):
		anim.stop()
		anim.play("bounce")

func _on_animation_finished() -> void:
	if anim and anim.animation == "bounce" and anim.sprite_frames.has_animation("idle"):
		anim.play("idle")

func _on_reset_timer_timeout() -> void:
	bounce_count = 0
