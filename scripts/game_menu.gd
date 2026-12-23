extends CanvasLayer
# One overlay used for three things: the pause menu, the death screen, and the victory screen.
# It also drives the level's music.

@export_file("*.tscn") var main_menu_scene := "res://scenes/MainMenu.tscn"

@onready var title: Label = $Center/VBox/Title
@onready var resume_button: Button = $Center/VBox/ResumeButton
@onready var restart_button: Button = $Center/VBox/RestartButton
@onready var menu_button: Button = $Center/VBox/QuitToMenuButton
# Optional volume sliders (the menu works without them)
@onready var music_slider: HSlider = get_node_or_null("Center/VBox/MusicSlider")
@onready var sfx_slider: HSlider = get_node_or_null("Center/VBox/SfxSlider")

var _finished := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # keep working while the game is paused
	visible = false
	Quests.reset()  # every level start (including restarts) begins with no quests
	resume_button.pressed.connect(_resume)
	restart_button.pressed.connect(_restart)
	menu_button.pressed.connect(_to_main_menu)

	if music_slider:
		_setup_slider(music_slider, "Music")
	if sfx_slider:
		_setup_slider(sfx_slider, "SFX")
		sfx_slider.drag_ended.connect(func(_changed: bool) -> void: Audio.play("ui_click"))

	Audio.play_music("explore")

	# Wait one frame so the player and boss have joined their groups
	await get_tree().process_frame
	var player := get_tree().get_first_node_in_group("player")
	if player:
		player.died.connect(_on_player_died)
	var boss := get_tree().get_first_node_in_group("boss")
	if boss:
		boss.engaged.connect(_on_boss_engaged)
		boss.defeated.connect(_on_boss_defeated)


func _setup_slider(slider: HSlider, bus_name: String) -> void:
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = Audio.get_volume(bus_name)
	slider.value_changed.connect(func(value: float) -> void: Audio.set_volume(bus_name, value))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and not _finished:
		if get_tree().paused:
			_resume()
		else:
			_open("Paused", true)
		get_viewport().set_input_as_handled()


func _open(title_text: String, can_resume: bool) -> void:
	title.text = title_text
	resume_button.visible = can_resume
	visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if can_resume:
		resume_button.grab_focus()
	else:
		restart_button.grab_focus()


func _resume() -> void:
	Audio.play("ui_click")
	visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _restart() -> void:
	Audio.play("ui_click")
	get_tree().paused = false
	get_tree().reload_current_scene()


func _to_main_menu() -> void:
	Audio.play("ui_click")
	get_tree().paused = false
	get_tree().change_scene_to_file(main_menu_scene)


func _on_player_died() -> void:
	_finished = true
	Audio.play_music("gameover")
	# Let the death animation play before the screen appears
	await get_tree().create_timer(1.8).timeout
	_open("You Died", false)


func _on_boss_engaged() -> void:
	Audio.play_music("boss")


func _on_boss_defeated() -> void:
	if _finished:
		return  # the player already died
	_finished = true
	Audio.play_music("victory")
	# Give the player a moment to see the victory message first
	await get_tree().create_timer(2.5).timeout
	if visible:
		return  # the player died in the meantime
	_open("Victory!", false)
