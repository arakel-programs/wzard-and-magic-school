extends Node
# Autoload singleton named "Settings". Holds every player setting, applies it, and keeps it in
# user://settings.cfg between sessions. The options screen (options_menu.gd) edits these values.

const PATH := "user://settings.cfg"
const DEFAULT_MOUSE_SENSITIVITY := 0.002
const DEFAULT_STICK_SENSITIVITY := 3.0
const QUALITY_SCALES := [0.67, 0.85, 1.0]  # Low, Medium, High (3D render resolution)
const LOOK_ACTIONS := ["look_left", "look_right", "look_up", "look_down"]

# Audio (0.0 to 1.0)
var master_volume := 1.0
var music_volume := 1.0
var sfx_volume := 1.0
# Camera: 1.0 = the default speed
var mouse_factor := 1.0
var stick_factor := 1.0
var stick_deadzone := 0.2
var invert_y := false
# Video
var fullscreen := false
var vsync := true
var quality := 2
## Window size when not fullscreen. (0, 0) = leave the window as it is.
var window_size := Vector2i.ZERO


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_settings()
	# Deferred, so every autoload (Audio creates the buses) is ready first
	apply_all.call_deferred()


# ---------- Values used by the game ----------

func get_mouse_sensitivity() -> float:
	return DEFAULT_MOUSE_SENSITIVITY * mouse_factor


func get_stick_sensitivity() -> float:
	return DEFAULT_STICK_SENSITIVITY * stick_factor


func y_sign() -> float:
	return -1.0 if invert_y else 1.0


# ---------- Applying ----------

func apply_all() -> void:
	apply_audio()
	apply_input()
	apply_video()


func apply_audio() -> void:
	Audio.set_volume("Master", master_volume)
	Audio.set_volume("Music", music_volume)
	Audio.set_volume("SFX", sfx_volume)


func apply_input() -> void:
	for action in LOOK_ACTIONS:
		if InputMap.has_action(action):
			InputMap.action_set_deadzone(action, stick_deadzone)


func apply_video() -> void:
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	get_tree().root.scaling_3d_scale = QUALITY_SCALES[clampi(quality, 0, QUALITY_SCALES.size() - 1)]

	if fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		return
	if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		await get_tree().process_frame  # let the window leave fullscreen before resizing
	if window_size.x > 0:
		DisplayServer.window_set_size(window_size)
		_center_window()


func _center_window() -> void:
	var screen := DisplayServer.window_get_current_screen()
	var screen_pos := DisplayServer.screen_get_position(screen)
	var screen_size := DisplayServer.screen_get_size(screen)
	var window := DisplayServer.window_get_size()
	DisplayServer.window_set_position(screen_pos + (screen_size - window) / 2)


func reset_defaults() -> void:
	master_volume = 1.0
	music_volume = 1.0
	sfx_volume = 1.0
	mouse_factor = 1.0
	stick_factor = 1.0
	stick_deadzone = 0.2
	invert_y = false
	fullscreen = false
	vsync = true
	quality = 2
	window_size = Vector2i.ZERO
	apply_all()
	save_settings()


# ---------- Saving ----------

func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master", master_volume)
	cfg.set_value("audio", "music", music_volume)
	cfg.set_value("audio", "sfx", sfx_volume)
	cfg.set_value("input", "mouse_factor", mouse_factor)
	cfg.set_value("input", "stick_factor", stick_factor)
	cfg.set_value("input", "stick_deadzone", stick_deadzone)
	cfg.set_value("input", "invert_y", invert_y)
	cfg.set_value("video", "fullscreen", fullscreen)
	cfg.set_value("video", "vsync", vsync)
	cfg.set_value("video", "quality", quality)
	cfg.set_value("video", "window_size", window_size)
	cfg.save(PATH)


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return  # first run: keep the defaults
	master_volume = cfg.get_value("audio", "master", 1.0)
	music_volume = cfg.get_value("audio", "music", 1.0)
	sfx_volume = cfg.get_value("audio", "sfx", 1.0)
	mouse_factor = cfg.get_value("input", "mouse_factor", 1.0)
	stick_factor = cfg.get_value("input", "stick_factor", 1.0)
	stick_deadzone = cfg.get_value("input", "stick_deadzone", 0.2)
	invert_y = cfg.get_value("input", "invert_y", false)
	fullscreen = cfg.get_value("video", "fullscreen", false)
	vsync = cfg.get_value("video", "vsync", true)
	quality = cfg.get_value("video", "quality", 2)
	window_size = cfg.get_value("video", "window_size", Vector2i.ZERO)


# ---------- Helpers for the menus ----------

## A button that looks like the other menu buttons (same minimum size)
func make_menu_button(text: String, template: Button) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = template.custom_minimum_size
	return button


## Opens the options screen on top of a menu. hide_node (the menu's buttons) is hidden meanwhile,
## and focus_after gets the keyboard/controller focus back when the options close.
func open_options(parent: Node, hide_node: Control, focus_after: Control) -> void:
	var options_script := load("res://scripts/options_menu.gd")
	var menu = options_script.new()
	hide_node.visible = false
	menu.closed.connect(func() -> void:
		hide_node.visible = true
		if is_instance_valid(focus_after):
			focus_after.grab_focus())
	parent.add_child(menu)
