@tool
extends EditorScript
# One-click helper. Open this script in the script editor and choose File > Run (Ctrl+Shift+X).
# For every .gltf/.glb model in MODEL_DIR it creates a prop scene in SCENE_DIR:
#   Node3D (with prop.gd) > the model
# Scenes that already exist are skipped, so your own edits are never overwritten.

const MODEL_DIR := "res://models/nature/"
const SCENE_DIR := "res://scenes/nature/"
const PROP_SCRIPT := "res://scripts/prop.gd"

# Collision modes of prop.gd: 0 = convex, 1 = trimesh, 2 = none
const NO_COLLISION := ["banner", "flag", "torch", "rug", "candle", "cobweb", "chain", "poster"]
const TRIMESH := ["stair", "arch", "ramp"]


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(SCENE_DIR)
	var dir := DirAccess.open(MODEL_DIR)
	if dir == null:
		push_error("Cannot open folder " + MODEL_DIR)
		return

	var created := 0
	for file in dir.get_files():
		if not (file.ends_with(".gltf") or file.ends_with(".glb")):
			continue
		var base := file.get_basename()
		var scene_path := SCENE_DIR + base + ".tscn"
		if FileAccess.file_exists(scene_path):
			continue

		var model_scene := load(MODEL_DIR + file) as PackedScene
		if model_scene == null:
			print("Skipped (could not load): ", file)
			continue

		var root := Node3D.new()
		root.name = base.to_pascal_case()
		root.set_script(load(PROP_SCRIPT))
		root.set("collision", _collision_for(base.to_lower()))

		var model := model_scene.instantiate()
		root.add_child(model)
		model.owner = root

		var packed := PackedScene.new()
		packed.pack(root)
		ResourceSaver.save(packed, scene_path)
		root.free()
		created += 1

	EditorInterface.get_resource_filesystem().scan()
	print("make_prop_scenes: created %d prop scenes in %s" % [created, SCENE_DIR])


func _collision_for(lower_name: String) -> int:
	for word in NO_COLLISION:
		if lower_name.contains(word):
			return 2
	for word in TRIMESH:
		if lower_name.contains(word):
			return 1
	return 0
