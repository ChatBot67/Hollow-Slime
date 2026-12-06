extends Sprite2D

@export var max_hp := 100.0
var current_hp := 100.0
var current_energy := 0.0
var max_energy := 100.0

func _ready() -> void:
	hframes = 21
	vframes = 11
	_refresh_frame()

	var player := get_tree().get_first_node_in_group("player")
	if player == null and get_parent() != null and get_parent().get_parent() != null:
		player = get_parent().get_parent().get_node_or_null("player")

	if player != null:
		if player.has_signal("hp_updated"):
			player.hp_updated.connect(_on_hp_updated)
		if "max_hp" in player:
			max_hp = player.max_hp
		if "current_hp" in player:
			current_hp = player.current_hp
		if player.has_signal("energy_updated"):
			player.energy_updated.connect(_on_energy_updated)
		if "max_energy" in player:
			max_energy = player.max_energy
		if "current_energy" in player:
			current_energy = player.current_energy
	_refresh_frame()

func _on_energy_updated(new_energy: float, new_max_energy: float) -> void:
	current_energy = new_energy
	max_energy = maxf(new_max_energy, 1.0)
	_refresh_frame()

func _on_hp_updated(new_hp: float, new_max_hp: float) -> void:
	current_hp = new_hp
	max_hp = maxf(new_max_hp, 1.0)
	_refresh_frame()

func _refresh_frame() -> void:
	var col := roundi(clampf(current_hp / max_hp, 0.0, 1.0) * float(hframes - 1))
	var row := roundi(clampf(current_energy / max_energy, 0.0, 1.0) * float(vframes - 1))
	frame_coords = Vector2i(col, row)
