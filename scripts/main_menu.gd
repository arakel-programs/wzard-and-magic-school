extends Control

@export_file("*.tscn") var game_scene := "res://scenes/Main.tscn"

@onready var play_button: Button = $Center/VBox/PlayButton
@onready var quit_button: Button = $Center/VBox/QuitButton
# Optional: add a Button named ContinueButton to the VBox to load the last save
@onready var continue_button: Button = get_node_or_null("Center/VBox/ContinueButton")

var options_button: Button


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Audio.play_music("menu")
	play_button.pressed.connect(_on_play_pressed)
	quit_button.pressed.connect(_on_quit_pressed)
	SaveGame.leave_level()
	# The Options button is created here, so the scene needs no extra node
	options_button = get_node_or_null("Center/VBox/OptionsButton") as Button
	if options_button == null:
		options_button = Settings.make_menu_button("Options", play_button)
		quit_button.get_parent().add_child(options_button)
		quit_button.get_parent().move_child(options_button, quit_button.get_index())
	options_button.pressed.connect(_on_options_pressed)
	if continue_button:
		continue_button.visible = SaveGame.has_save()
		continue_button.pressed.connect(_on_continue_pressed)
	# Focus lets a controller navigate the menu right away
	if continue_button and continue_button.visible:
		continue_button.grab_focus()
	else:
		play_button.grab_focus()


func _on_continue_pressed() -> void:
	Audio.play("ui_click")
	SaveGame.continue_game()
	get_tree().change_scene_to_file(game_scene)


func _on_play_pressed() -> void:
	Audio.play("ui_click")
	SaveGame.new_game()
	get_tree().change_scene_to_file(game_scene)


func _on_options_pressed() -> void:
	Audio.play("ui_click")
	Settings.open_options(self, $Center, options_button)


func _on_quit_pressed() -> void:
	Audio.play("ui_click")
	get_tree().quit()
