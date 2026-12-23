extends ProgressBar


func _ready() -> void:
	visible = false
	# Wait one frame so the boss has joined the "boss" group
	await get_tree().process_frame
	var boss := get_tree().get_first_node_in_group("boss")
	if boss == null:
		push_warning("BossBar: no node in group 'boss' found.")
		return
	boss.health_changed.connect(_on_health_changed)
	boss.engaged.connect(_on_engaged)
	boss.defeated.connect(_on_defeated)
	if boss.is_engaged():
		_on_engaged()


func _on_engaged() -> void:
	visible = true


func _on_defeated() -> void:
	visible = false


func _on_health_changed(current: int, maximum: int) -> void:
	max_value = maximum
	value = current
