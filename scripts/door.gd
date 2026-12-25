extends Area3D
# Root of the door scene. Needs a child StaticBody3D named "Body".

@export var required_key := ""
@export var open_offset := Vector3(0.0, 3.2, 0.0)
@export var open_time := 0.8

@onready var door_body: StaticBody3D = $Body

var is_open := false


func can_interact() -> bool:
	return not is_open


func get_prompt() -> String:
	return "Open door"


func interact(player: Node) -> void:
	if is_open:
		return
	if required_key != "" and not player.has_item(required_key):
		player.show_message("The door is locked. You need: " + required_key)
		Audio.play("door_locked")
		return
	is_open = true
	Audio.play_at("door_open", global_position)
	SaveGame.mark_opened(self)
	SaveGame.autosave()
	if required_key != "":
		player.show_message("Door unlocked")
	var tween := create_tween()
	tween.tween_property(door_body, "position", door_body.position + open_offset, open_time) \
		.set_trans(Tween.TRANS_SINE)


# Used when loading a save: the door is already open, with no animation
func set_open_instant() -> void:
	if is_open:
		return
	is_open = true
	door_body.position += open_offset
