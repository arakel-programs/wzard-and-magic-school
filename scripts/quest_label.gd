extends Label
# Shows the current quest and its objective in the corner of the screen.


func _ready() -> void:
	Quests.changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	text = Quests.get_hud_text()
