extends CanvasLayer

# Turn ON in the Inspector only if you want to preview/test the touch buttons on PC
@export var preview_on_pc := false

func _ready() -> void:
	_update_controls_visibility()

func _update_controls_visibility() -> void:
	var is_android := OS.has_feature("android") or OS.has_feature("web_android")
	visible = is_android or preview_on_pc
	set_process_input(visible)
