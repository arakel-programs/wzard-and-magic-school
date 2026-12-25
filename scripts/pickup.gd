extends Area3D
# Root of the pickup scene. By default a placeholder MeshInstance3D spins above the floor;
# set "Model Scene" in the Inspector to show a real item model instead.

enum ItemType { KEY, HEALTH, SPELL }

@export var item_type: ItemType = ItemType.KEY
@export var display_name := "Key"
## KEY: the key's id (a door's Required Key must match it)
@export var item_id := "red_key"
## HEALTH: how much health it restores
@export var amount := 25
## SPELL: the spell scene to unlock
@export var spell_scene: PackedScene
@export var spin_speed := 1.5

@export_group("Visual")
## Optional: an imported model (.gltf / .glb / .fbx) shown instead of the placeholder shape
@export var model_scene: PackedScene
@export var model_scale := 1.0
## How high above the pickup's position the model floats
@export var model_height := 0.8
## Multiplies the model's colors. White keeps the original. Also colors the glow and sparkles.
@export var tint := Color.WHITE
@export var bob_height := 0.08
@export var bob_speed := 2.0

@onready var mesh: Node3D = get_node_or_null("MeshInstance3D")

var _base_y := 0.0
var _time := 0.0


func _ready() -> void:
	if model_scene:
		if mesh:
			mesh.queue_free()
		var pivot := Node3D.new()
		pivot.position = Vector3(0.0, model_height, 0.0)
		pivot.scale = Vector3.ONE * model_scale
		add_child(pivot)
		var model := model_scene.instantiate()
		pivot.add_child(model)
		if tint != Color.WHITE:
			_apply_tint(model)
		mesh = pivot
	if mesh:
		_base_y = mesh.position.y
	_time = randf() * TAU  # so neighbouring items don't bob in sync

	# Sparkles and a soft light make items easy to spot in dark rooms:
	# gold for keys, red for health, violet for spells (or the tint, if one is set)
	var color := Color(1.0, 0.85, 0.3)
	if item_type == ItemType.HEALTH:
		color = Color(1.0, 0.35, 0.45)
	elif item_type == ItemType.SPELL:
		color = Color(0.6, 0.45, 1.0)
	if tint != Color.WHITE:
		color = tint

	var sparkles := Fx.make_sparkles(color)
	sparkles.position = Vector3(0.0, model_height, 0.0)
	add_child(sparkles)
	sparkles.emitting = true

	var glow := OmniLight3D.new()
	glow.light_color = color
	glow.light_energy = 0.6
	glow.omni_range = 2.5
	glow.position = Vector3(0.0, model_height, 0.0)
	add_child(glow)


func _process(delta: float) -> void:
	if mesh:
		_time += delta * bob_speed
		mesh.rotate_y(spin_speed * delta)
		mesh.position.y = _base_y + sin(_time) * bob_height


# Colors every mesh in the model by multiplying its material's color with the tint
func _apply_tint(root: Node) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		for surface in mesh_instance.mesh.get_surface_count():
			var material := mesh_instance.get_active_material(surface)
			if material is StandardMaterial3D:
				var tinted := material.duplicate() as StandardMaterial3D
				tinted.albedo_color = tint
				mesh_instance.set_surface_override_material(surface, tinted)


func can_interact() -> bool:
	return true


func get_prompt() -> String:
	return "Pick up " + display_name


func interact(player: Node) -> void:
	match item_type:
		ItemType.KEY:
			player.add_item(item_id)
			Audio.play("pickup")
			player.show_message("Picked up: " + display_name)
		ItemType.HEALTH:
			player.heal(amount)
			Audio.play("pickup")
			player.show_message("Restored " + str(amount) + " health")
		ItemType.SPELL:
			if spell_scene == null:
				push_warning("Pickup: spell_scene is not assigned.")
				return
			player.unlock_spell(spell_scene)
			Audio.play("spell_unlock")
			player.show_message("New spell: " + display_name)
	player.notify_pickup()
	SaveGame.mark_removed(self)
	SaveGame.autosave()
	queue_free()
