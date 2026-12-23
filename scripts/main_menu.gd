extends Control

@export_file("*.tscn") var game_scene := "res://scenes/Main.tscn"

@onready var play_button: Button = $Center/VBox/PlayButton
@onready var quit_button: Button = $Center/VBox/QuitButton


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Audio.play_music("menu")
	play_button.pressed.connect(_on_play_pressed)
	quit_button.pressed.connect(_on_quit_pressed)
	# Focus lets a controller navigate the menu right away
	play_button.grab_focus()


func _on_play_pressed() -> void:
	Audio.play("ui_click")
	get_tree().change_scene_to_file(game_scene)


func _on_quit_pressed() -> void:
	Audio.play("ui_click")
	get_tree().quit()
