extends Label

var _prompt := ""
var _message_time := 0.0


func _ready() -> void:
	text = ""
	# Wait one frame so the player has joined the "player" group
	await get_tree().process_frame
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		push_warning("InteractLabel: no node in group 'player' found.")
		return
	player.prompt_changed.connect(_on_prompt_changed)
	player.message_shown.connect(_on_message_shown)


func _process(delta: float) -> void:
	if _message_time > 0.0:
		_message_time -= delta
		if _message_time <= 0.0:
			_show_prompt()


func _on_prompt_changed(new_prompt: String) -> void:
	_prompt = new_prompt
	if _message_time <= 0.0:
		_show_prompt()


func _on_message_shown(message: String, duration: float) -> void:
	text = message
	_message_time = duration


func _show_prompt() -> void:
	text = "[E / X]  " + _prompt if _prompt != "" else ""
