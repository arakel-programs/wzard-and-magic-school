extends ProgressBar


func _ready() -> void:
	# Wait one frame so the player has joined the "player" group
	await get_tree().process_frame
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		push_warning("HealthBar: no node in group 'player' found.")
		return
	player.health_changed.connect(_on_health_changed)
	_on_health_changed(player.health, player.max_health)


func _on_health_changed(current: int, maximum: int) -> void:
	max_value = maximum
	value = current
