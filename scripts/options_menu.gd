extends CanvasLayer
# The options screen, built entirely in code (no scene needed). Open it with Settings.open_options().

signal closed

const RESOLUTIONS := [
	Vector2i(1280, 720), Vector2i(1366, 768), Vector2i(1600, 900),
	Vector2i(1920, 1080), Vector2i(2560, 1440),
]

# Edit this table if you change the default bindings: [action, keyboard and mouse, controller]
const CONTROLS := [
	["Move", "W A S D", "Left stick"],
	["Camera", "Mouse", "Right stick"],
	["Cast spell", "Left mouse button", "Right trigger"],
	["Switch spell", "Mouse wheel / Q", "LB / RB"],
	["Jump", "Space", "A / Cross"],
	["Sprint", "Left Shift", "Left stick click"],
	["Dodge roll", "Left Ctrl", "B / Circle"],
	["Interact / talk", "E", "X / Square"],
	["Pause", "Esc", "Start"],
]

var _ui_root: Control
var _first_focus: Control
var _resolution_button: OptionButton
var _resolutions: Array[Vector2i] = []


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		_close()
		get_viewport().set_input_as_handled()


func _close() -> void:
	Settings.save_settings()
	closed.emit()
	queue_free()


func _reset() -> void:
	Settings.reset_defaults()
	_ui_root.visible = false
	_ui_root.queue_free()
	_build_ui()


# ---------- Building the screen ----------

func _build_ui() -> void:
	_ui_root = Control.new()
	add_child(_ui_root)
	_ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.8)
	_ui_root.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	_ui_root.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(780, 560)
	center.add_child(panel)

	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	panel.add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	margin.add_child(root)

	var title := Label.new()
	title.text = "Options"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 36)
	root.add_child(title)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 10)
	scroll.add_child(list)

	_header(list, "Audio")
	_first_focus = _add_slider(list, "Master volume", Settings.master_volume, 0.0, 1.0, 0.05,
		_fmt_percent, _on_master)
	_add_slider(list, "Music volume", Settings.music_volume, 0.0, 1.0, 0.05, _fmt_percent, _on_music)
	_add_slider(list, "Effects volume", Settings.sfx_volume, 0.0, 1.0, 0.05, _fmt_percent, _on_sfx)

	_header(list, "Camera and controller")
	_add_slider(list, "Mouse sensitivity", Settings.mouse_factor, 0.25, 3.0, 0.05, _fmt_percent, _on_mouse)
	_add_slider(list, "Stick sensitivity", Settings.stick_factor, 0.25, 3.0, 0.05, _fmt_percent, _on_stick)
	_add_slider(list, "Stick deadzone", Settings.stick_deadzone, 0.05, 0.5, 0.01, _fmt_decimal, _on_deadzone)
	_add_check(list, "Invert camera Y", Settings.invert_y, _on_invert)

	_header(list, "Video")
	_add_check(list, "Fullscreen", Settings.fullscreen, _on_fullscreen)
	_build_resolution_row(list)
	_add_check(list, "VSync", Settings.vsync, _on_vsync)
	_add_option(list, "Render quality", ["Low", "Medium", "High"], Settings.quality, _on_quality)

	_header(list, "Controls")
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 40)
	grid.add_theme_constant_override("v_separation", 6)
	list.add_child(grid)
	for heading in ["Action", "Keyboard and mouse", "Controller"]:
		var head := Label.new()
		head.text = heading
		head.modulate = Color(0.7, 0.8, 1.0)
		grid.add_child(head)
	for row in CONTROLS:
		for cell in row:
			var label := Label.new()
			label.text = cell
			grid.add_child(label)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 20)
	root.add_child(buttons)
	var reset_button := Button.new()
	reset_button.text = "Reset to defaults"
	reset_button.custom_minimum_size = Vector2(220, 44)
	reset_button.pressed.connect(_reset)
	buttons.add_child(reset_button)
	var back_button := Button.new()
	back_button.text = "Back"
	back_button.custom_minimum_size = Vector2(220, 44)
	back_button.pressed.connect(_close)
	buttons.add_child(back_button)

	_first_focus.grab_focus()


func _header(parent: Control, text: String) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 24)
	label.modulate = Color(1.0, 0.85, 0.5)
	parent.add_child(label)
	parent.add_child(HSeparator.new())


func _make_row(parent: Control, label_text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	var label := Label.new()
	label.text = label_text
	label.custom_minimum_size = Vector2(240, 0)
	row.add_child(label)
	return row


func _add_slider(parent: Control, label_text: String, value: float, min_v: float, max_v: float,
		step: float, format: Callable, on_change: Callable) -> HSlider:
	var row := _make_row(parent, label_text)
	var slider := HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step
	slider.value = value
	slider.custom_minimum_size = Vector2(300, 28)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	var value_label := Label.new()
	value_label.custom_minimum_size = Vector2(70, 0)
	value_label.text = format.call(value)
	row.add_child(value_label)
	slider.value_changed.connect(func(v: float) -> void:
		value_label.text = format.call(v)
		on_change.call(v))
	return slider


func _add_check(parent: Control, label_text: String, value: bool, on_toggle: Callable) -> CheckButton:
	var row := _make_row(parent, label_text)
	var check := CheckButton.new()
	check.button_pressed = value
	check.toggled.connect(on_toggle)
	row.add_child(check)
	return check


func _add_option(parent: Control, label_text: String, items: Array, selected: int,
		on_select: Callable) -> OptionButton:
	var row := _make_row(parent, label_text)
	var option := OptionButton.new()
	option.custom_minimum_size = Vector2(220, 0)
	for item in items:
		option.add_item(str(item))
	option.select(selected)
	option.item_selected.connect(on_select)
	row.add_child(option)
	return option


func _build_resolution_row(parent: Control) -> void:
	# Only offer sizes that fit on this screen, plus the current window size
	var screen_size := DisplayServer.screen_get_size()
	_resolutions.clear()
	for candidate in RESOLUTIONS:
		if candidate.x <= screen_size.x and candidate.y <= screen_size.y:
			_resolutions.append(candidate)
	var current := Settings.window_size
	if current.x <= 0:
		current = DisplayServer.window_get_size()
	if not _resolutions.has(current):
		_resolutions.append(current)
	_resolutions.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x)

	var names: Array = []
	for size in _resolutions:
		names.append("%d x %d" % [size.x, size.y])
	_resolution_button = _add_option(parent, "Window resolution", names,
		_resolutions.find(current), _on_resolution)
	_resolution_button.disabled = Settings.fullscreen


# ---------- Callbacks ----------

func _fmt_percent(value: float) -> String:
	return "%d%%" % roundi(value * 100.0)


func _fmt_decimal(value: float) -> String:
	return "%.2f" % value


func _on_master(value: float) -> void:
	Settings.master_volume = value
	Settings.apply_audio()


func _on_music(value: float) -> void:
	Settings.music_volume = value
	Settings.apply_audio()


func _on_sfx(value: float) -> void:
	Settings.sfx_volume = value
	Settings.apply_audio()


func _on_mouse(value: float) -> void:
	Settings.mouse_factor = value


func _on_stick(value: float) -> void:
	Settings.stick_factor = value


func _on_deadzone(value: float) -> void:
	Settings.stick_deadzone = value
	Settings.apply_input()


func _on_invert(pressed: bool) -> void:
	Settings.invert_y = pressed


func _on_fullscreen(pressed: bool) -> void:
	Settings.fullscreen = pressed
	_resolution_button.disabled = pressed
	Settings.apply_video()


func _on_resolution(index: int) -> void:
	Settings.window_size = _resolutions[index]
	Settings.apply_video()


func _on_vsync(pressed: bool) -> void:
	Settings.vsync = pressed
	Settings.apply_video()


func _on_quality(index: int) -> void:
	Settings.quality = index
	Settings.apply_video()
