extends Area2D

@onready var anim: AnimatedSprite2D = $AnimatedSprite2D
@onready var respawn_point: Marker2D = get_node_or_null("RespawnPoint")

var is_active := false

func _ready() -> void:
	_play_if_exists("idle")
	body_entered.connect(_on_body_entered)
	if anim:
		anim.animation_finished.connect(_on_animation_finished)

func _on_body_entered(body: Node2D) -> void:
	if is_active:
		return
	if body.is_in_group("player") or body.name == "player":
		activate(body)

func activate(player: Node2D) -> void:
	is_active = true
	_play_if_exists("activation")
	var target_pos := respawn_point.global_position if respawn_point else global_position
	if player.has_method("set_checkpoint"):
		player.set_checkpoint(target_pos)
	else:
		player.set_meta("spawn_position", target_pos)

func trigger_respawn_fx() -> void:
	_play_if_exists("respawn")

func _on_animation_finished() -> void:
	if anim and (anim.animation == "activation" or anim.animation == "respawn"):
		_play_if_exists("activated")

func _play_if_exists(anim_name: StringName) -> void:
	if anim and anim.sprite_frames and anim.sprite_frames.has_animation(anim_name):
		anim.play(anim_name)
