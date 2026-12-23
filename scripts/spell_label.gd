extends Label


func _ready() -> void:
	# Wait one frame so the player has joined the "player" group
	await get_tree().process_frame
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		push_warning("SpellLabel: no node in group 'player' found.")
		return
	player.spell_changed.connect(_on_spell_changed)
	_on_spell_changed(player.get_spell_name())


func _on_spell_changed(spell_name: String) -> void:
	text = "Spell: " + spell_name
