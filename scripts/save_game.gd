extends Node
# Autoload singleton named "SaveGame". Saves to user://savegame.json (a readable text file).
#
# What is saved: player (position, health, items, spells), quest progress, and the world
# (which enemies/pickups are gone and which doors are open). World objects are identified by
# their path in the scene tree, so renaming or moving them in Main invalidates old saves.
#
# Autosaves happen whenever a quest changes, an item is picked up, or a door is opened.

const SAVE_PATH := "user://savegame.json"
const VERSION := 1

## True when the next level start should restore the save file
var pending_load := false

var _removed: Array[String] = []
var _opened: Array[String] = []
var _level_ready := false
var _autosave_queued := false


# ---------- Called by menus ----------

func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


## Main menu "New Game"
func new_game() -> void:
	pending_load = false
	_level_ready = false
	_removed.clear()
	_opened.clear()


## Main menu "Continue"
func continue_game() -> void:
	pending_load = true
	_level_ready = false


## Death screen: back to the last save, or to the very start if there is none
func restart_level() -> void:
	if has_save():
		continue_game()
	else:
		new_game()


func leave_level() -> void:
	_level_ready = false


func delete_save() -> void:
	if has_save():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))


# ---------- Called by the level ----------

## Called once by GameMenu, shortly after the level has loaded
func on_level_started() -> void:
	if not Quests.changed.is_connected(_on_quests_changed):
		Quests.changed.connect(_on_quests_changed)
	if pending_load:
		_load_from_file()
	pending_load = false
	_level_ready = true


## Called by enemies, pickups and the boss when they are gone for good
func mark_removed(node: Node) -> void:
	var path := str(node.get_path())
	if not _removed.has(path):
		_removed.append(path)


## Called by doors when they open
func mark_opened(node: Node) -> void:
	var path := str(node.get_path())
	if not _opened.has(path):
		_opened.append(path)


## Save at the end of this frame (many events in one frame produce one save)
func autosave() -> void:
	if not _level_ready or _autosave_queued:
		return
	_autosave_queued = true
	await get_tree().process_frame
	_autosave_queued = false
	if _level_ready:
		save()


func save() -> bool:
	var player := get_tree().get_first_node_in_group("player")
	if player == null or player.health <= 0:
		return false
	var data := {
		"version": VERSION,
		"player": player.get_save_data(),
		"quests": Quests.get_save_data(),
		"removed": _removed,
		"opened": _opened,
	}
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_warning("SaveGame: could not write " + SAVE_PATH)
		return false
	file.store_string(JSON.stringify(data, "\t"))
	return true


# ---------- Internals ----------

func _on_quests_changed() -> void:
	autosave()


func _load_from_file() -> void:
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("SaveGame: the save file is damaged and was ignored.")
		return
	var data: Dictionary = parsed

	_removed.assign(data.get("removed", []))
	_opened.assign(data.get("opened", []))
	Quests.load_save_data(data.get("quests", {}))

	# World first: remove what is gone, open what was opened
	for path in _removed:
		var node := get_node_or_null(path)
		if node:
			node.queue_free()
	for path in _opened:
		var node := get_node_or_null(path)
		if node and node.has_method("set_open_instant"):
			node.set_open_instant()

	var player := get_tree().get_first_node_in_group("player")
	if player:
		player.apply_save_data(data.get("player", {}))
