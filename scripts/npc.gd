extends Area3D
# A character the player can talk to. Put a character scene (with an AnimationPlayer)
# under a child Node3D, add a CollisionShape3D to make the talking range, and attach this script.

@export var npc_name := "Archivist"
@export var quest_id := "lost_locket"
@export var idle_animation := "Rig_Medium_General/Idle_B"
@export var message_time := 6.0
@export var turn_to_player := true
## Rotation added when turning toward the player. KayKit models face +Z, so 180 is right for them.
## If the NPC turns its back to you, try 0. If it faces sideways, try 90 or -90.
@export var facing_offset_degrees := 180.0
## Multiplies the model's colors so several NPCs sharing one model look different
@export var tint := Color.WHITE

@export_group("Dialogue")
@export_multiline var intro_text := "Traveler! My silver locket was lost in the crypt below the Old Library, east of here. Bring it back and I will reward you."
@export_multiline var reminder_text := "The crypt lies past the Old Library, east of the side room. The crypt door will need a key."
@export_multiline var ready_text := "You found it? Bring it here... yes, it's my locket! Take this."
@export_multiline var complete_text := "Thank you, brave one. You are stronger now. Your health has grown!"
@export_multiline var after_text := "Safe travels, traveler."


func _ready() -> void:
	if tint != Color.WHITE:
		_apply_tint()
	var anim := find_child("AnimationPlayer", true, false) as AnimationPlayer
	if anim and anim.has_animation(idle_animation):
		anim.get_animation(idle_animation).loop_mode = Animation.LOOP_LINEAR
		anim.play(idle_animation)


func can_interact() -> bool:
	return true


func get_prompt() -> String:
	return "Talk to " + npc_name


func interact(player: Node) -> void:
	if turn_to_player:
		var to_player: Vector3 = player.global_position - global_position
		var from := rotation.y
		var target := atan2(-to_player.x, -to_player.z) + deg_to_rad(facing_offset_degrees)
		create_tween().tween_method(
			func(t: float) -> void: rotation.y = lerp_angle(from, target, t), 0.0, 1.0, 0.3)

	var state := Quests.get_state(quest_id)
	if state == Quests.State.UNKNOWN:
		Quests.start(quest_id, player)
		# If the player was already carrying the item, the quest is instantly ready
		if Quests.get_state(quest_id) == Quests.State.READY:
			player.show_message(npc_name + ": " + ready_text, message_time)
		else:
			player.show_message(npc_name + ": " + intro_text, message_time)
	elif state == Quests.State.ACTIVE:
		player.show_message(npc_name + ": " + reminder_text, message_time)
	elif state == Quests.State.READY:
		Quests.complete(quest_id, player)
		player.show_message(npc_name + ": " + complete_text, message_time)
	else:
		player.show_message(npc_name + ": " + after_text, message_time)


func _apply_tint() -> void:
	for node in find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		for surface in mesh_instance.mesh.get_surface_count():
			var material := mesh_instance.get_active_material(surface)
			if material is StandardMaterial3D:
				var tinted := material.duplicate() as StandardMaterial3D
				tinted.albedo_color = tint
				mesh_instance.set_surface_override_material(surface, tinted)
