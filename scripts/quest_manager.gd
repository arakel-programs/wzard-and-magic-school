extends Node
# Autoload singleton named "Quests". Holds quest definitions and their progress.
#
# Quest types:
#   "fetch": the player must carry "count" of an item (pickups with that Item ID)
#   "kill":  the player must defeat "count" enemies whose Quest Tag equals "tag"
#            (only kills made AFTER accepting the quest count)
# Optional rewards: "reward_health" (max health), "reward_item" (an item id), "reward_spell" (scene path)
# Text may use {n} (current progress) and {total} (required amount).
# To add a quest: add an entry here and put an NPC in the level with the same quest_id.

signal changed

enum State { UNKNOWN, ACTIVE, READY, COMPLETE }

const QUESTS := {
	"lost_locket": {
		"title": "The Lost Locket",
		"type": "fetch",
		"item": "silver_locket",
		"count": 1,
		"active": "Find the silver locket in the crypt beneath the Old Library.",
		"ready": "Bring the silver locket back to the Archivist.",
		"reward_health": 25,
	},
	"restless_dead": {
		"title": "The Restless Dead",
		"type": "kill",
		"tag": "catacomb_skeleton",
		"count": 5,
		"active": "Defeat the skeletons in the catacombs: {n} / {total}",
		"ready": "Report back to the Captain.",
		"reward_item": "tower_key",
	},
	"moonpetals": {
		"title": "Moonpetals",
		"type": "fetch",
		"item": "moonpetal",
		"count": 3,
		"active": "Collect moonpetals for the Gardener: {n} / {total}",
		"ready": "Bring the moonpetals to the Gardener.",
		"reward_health": 25,
		"reward_spell": "res://scenes/thorn_spell.tscn",
	},
}

var _states := {}
var _progress := {}


# Called when a level starts, so a restart begins with a clean slate
func reset() -> void:
	_states.clear()
	_progress.clear()
	changed.emit()


func get_state(id: String) -> State:
	return _states.get(id, State.UNKNOWN)


func get_progress(id: String) -> int:
	return _progress.get(id, 0)


func start(id: String, player: Node) -> void:
	if not QUESTS.has(id) or get_state(id) != State.UNKNOWN:
		return
	_states[id] = State.ACTIVE
	_progress[id] = 0
	Audio.play("quest_start")
	refresh(player)  # the player may already be carrying the required items
	changed.emit()


# Called whenever the player picks up an item
func refresh(player: Node) -> void:
	var any_change := false
	for id in _states:
		if _states[id] != State.ACTIVE:
			continue
		var quest: Dictionary = QUESTS[id]
		if quest["type"] != "fetch":
			continue
		var have: int = mini(player.count_item(quest["item"]), quest["count"])
		if have != get_progress(id):
			_progress[id] = have
			any_change = true
		if have >= quest["count"]:
			_states[id] = State.READY
			Audio.play("quest_update")
			any_change = true
	if any_change:
		changed.emit()


# Called by enemies that have a Quest Tag when they die
func report_kill(tag: String) -> void:
	var any_change := false
	for id in _states:
		if _states[id] != State.ACTIVE:
			continue
		var quest: Dictionary = QUESTS[id]
		if quest["type"] != "kill" or quest["tag"] != tag:
			continue
		_progress[id] = get_progress(id) + 1
		any_change = true
		if _progress[id] >= quest["count"]:
			_states[id] = State.READY
			Audio.play("quest_update")
	if any_change:
		changed.emit()


func complete(id: String, player: Node) -> void:
	if get_state(id) != State.READY:
		return
	_states[id] = State.COMPLETE
	var quest: Dictionary = QUESTS[id]
	if quest["type"] == "fetch":
		player.remove_item(quest["item"], quest["count"])
	if quest.has("reward_health"):
		player.increase_max_health(quest["reward_health"])
	if quest.has("reward_item"):
		player.add_item(quest["reward_item"])
	if quest.has("reward_spell"):
		var path: String = quest["reward_spell"]
		if ResourceLoader.exists(path):
			player.unlock_spell(load(path))
		else:
			push_warning("Quests: spell scene not found: " + path)
	Audio.play("quest_complete")
	changed.emit()


# Text for the on-screen quest tracker: one block per quest in progress
func get_hud_text() -> String:
	var blocks := PackedStringArray()
	for id in _states:
		var state: int = _states[id]
		if state != State.ACTIVE and state != State.READY:
			continue
		var quest: Dictionary = QUESTS[id]
		var objective: String = quest["active"] if state == State.ACTIVE else quest["ready"]
		objective = objective.replace("{n}", str(get_progress(id))).replace("{total}", str(quest["count"]))
		blocks.append("Quest: %s\n%s" % [quest["title"], objective])
	return "\n\n".join(blocks)


# ---------- Saving ----------

func get_save_data() -> Dictionary:
	return {"states": _states, "progress": _progress}


func load_save_data(data: Dictionary) -> void:
	_states.clear()
	_progress.clear()
	var saved_states: Dictionary = data.get("states", {})
	for id in saved_states:
		if QUESTS.has(id):
			_states[id] = int(saved_states[id])
	var saved_progress: Dictionary = data.get("progress", {})
	for id in saved_progress:
		_progress[id] = int(saved_progress[id])
	changed.emit()
