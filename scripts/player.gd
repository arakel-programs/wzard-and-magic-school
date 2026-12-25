extends CharacterBody3D

signal health_changed(current: int, maximum: int)
signal spell_changed(spell_name: String)
signal prompt_changed(text: String)
signal died
signal cast_started(animation_name: String)
signal pickup_started
signal hurt
signal roll_started
signal message_shown(text: String, duration: float)

@export var walk_speed := 5.0
@export var sprint_speed := 8.0
@export var jump_velocity := 5.0
@export var acceleration := 40.0
@export var turn_speed := 12.0

@export_group("Dodge roll")
@export var roll_speed := 10.0
## How long the roll lasts (seconds)
@export var roll_duration := 0.5
## Minimum time between roll starts (seconds)
@export var roll_cooldown := 0.9
## Invulnerable for this long at the start of a roll (seconds)
@export var roll_invulnerable_time := 0.3
@export_group("")

@export var mouse_sensitivity := 0.002
@export var stick_sensitivity := 3.0

@export var spells: Array[PackedScene] = []

@export var max_health := 100

@onready var camera_pivot: Node3D = $CameraPivot
@onready var spring_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var camera: Camera3D = $CameraPivot/SpringArm3D/Camera3D
@onready var model: Node3D = $Model
@onready var cast_point: Marker3D = $Model/CastPoint
@onready var interact_area: Area3D = $InteractArea

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _can_cast := true
var health: int
var _dead := false
var _step_timer := 0.0
var _roll_left := 0.0
var _roll_cooldown_left := 0.0
var _invulnerable_left := 0.0
var _roll_dir := Vector3.ZERO
var _spell_index := 0
var _spell_names: Array[String] = []
var _spells: Array[PackedScene] = []
var _items: Array[String] = []
var _nearby: Array = []
var _current: Area3D = null


func _ready() -> void:
	add_to_group("player")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	spring_arm.add_excluded_object(get_rid())
	camera_pivot.rotation.x = deg_to_rad(-10.0)
	health = max_health

	interact_area.area_entered.connect(_on_interact_area_entered)
	interact_area.area_exited.connect(_on_interact_area_exited)

	# Work on a runtime copy so unlocked spells never change the saved scene
	_spells.assign(spells)
	# Read each spell's display name once
	for scene in _spells:
		var sample := scene.instantiate()
		_spell_names.append(sample.spell_name)
		sample.free()


func _unhandled_input(event: InputEvent) -> void:
	if _dead:
		return

	if event.is_action_pressed("interact") and is_instance_valid(_current) and _roll_left <= 0.0:
		_current.interact(self)

	if event.is_action_pressed("next_spell"):
		_switch_spell(1)
	elif event.is_action_pressed("prev_spell"):
		_switch_spell(-1)

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_rotate_camera(event.relative * Settings.get_mouse_sensitivity())


func _physics_process(delta: float) -> void:
	if _dead:
		# Dead: no input, just settle on the ground
		if not is_on_floor():
			velocity.y -= gravity * delta
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		return

	var look := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	_rotate_camera(look * Settings.get_stick_sensitivity() * delta)

	# Dodge roll in progress: fixed direction and speed, no other control
	_roll_cooldown_left -= delta
	_invulnerable_left -= delta
	if _roll_left > 0.0:
		_roll_left -= delta
		if not is_on_floor():
			velocity.y -= gravity * delta
		velocity.x = _roll_dir.x * roll_speed
		velocity.z = _roll_dir.z * roll_speed
		model.rotation.y = atan2(-_roll_dir.x, -_roll_dir.z)
		move_and_slide()
		return

	if not is_on_floor():
		velocity.y -= gravity * delta
	elif Input.is_action_just_pressed("jump"):
		velocity.y = jump_velocity
		Audio.play("jump")

	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var yaw_basis := Basis(Vector3.UP, camera_pivot.rotation.y)
	var direction := yaw_basis * Vector3(input_dir.x, 0.0, input_dir.y)

	if Input.is_action_just_pressed("dodge") and is_on_floor() and _roll_cooldown_left <= 0.0:
		_start_roll(direction)
		return

	var speed := sprint_speed if Input.is_action_pressed("sprint") else walk_speed
	velocity.x = move_toward(velocity.x, direction.x * speed, acceleration * delta)
	velocity.z = move_toward(velocity.z, direction.z * speed, acceleration * delta)

	if direction.length() > 0.1:
		var target_angle := atan2(-direction.x, -direction.z)
		model.rotation.y = lerp_angle(model.rotation.y, target_angle, turn_speed * delta)

	move_and_slide()
	_update_interaction_target()

	# Footsteps
	_step_timer -= delta
	if is_on_floor() and Vector2(velocity.x, velocity.z).length() > 1.0 and _step_timer <= 0.0:
		Audio.play("footstep", -6.0, 0.12)
		_step_timer = 0.3 if Input.is_action_pressed("sprint") else 0.45

	if Input.is_action_pressed("cast_spell") and _can_cast:
		_cast_spell()


func _rotate_camera(amount: Vector2) -> void:
	camera_pivot.rotation.y -= amount.x
	camera_pivot.rotation.x = clamp(
		camera_pivot.rotation.x - amount.y * Settings.y_sign(),
		deg_to_rad(-35.0),
		deg_to_rad(30.0)
	)


func _cast_spell() -> void:
	if _spells.is_empty():
		push_warning("Player: the Spells array is empty in the Inspector.")
		return
	_can_cast = false

	# Find what the crosshair (screen center) is pointing at
	var center := get_viewport().get_visible_rect().size / 2.0
	var ray_origin := camera.project_ray_origin(center)
	var ray_end := ray_origin + camera.project_ray_normal(center) * 100.0
	var query := PhysicsRayQueryParameters3D.create(ray_origin, ray_end)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var target: Vector3 = hit.position if hit else ray_end

	# Face the aim direction and launch the spell from the cast point
	model.rotation.y = camera_pivot.rotation.y
	var spell := _spells[_spell_index].instantiate()
	Audio.play(spell.cast_sound)
	cast_started.emit(spell.cast_animation)
	get_tree().current_scene.add_child(spell)
	spell.global_position = cast_point.global_position
	spell.direction = (target - cast_point.global_position).normalized()
	Fx.burst(cast_point.global_position, spell.effect_color, 10, 2.5, false)

	await get_tree().create_timer(spell.cooldown).timeout
	_can_cast = true


func take_damage(amount: int) -> void:
	if _dead or _invulnerable_left > 0.0:
		return
	health = maxi(health - amount, 0)
	health_changed.emit(health, max_health)
	if health == 0:
		_dead = true
		Audio.play("player_die")
		died.emit()
	else:
		Audio.play("player_hurt")
		hurt.emit()


func _switch_spell(step: int) -> void:
	if _spells.size() < 2:
		return
	_spell_index = posmod(_spell_index + step, _spells.size())
	spell_changed.emit(get_spell_name())


func get_spell_name() -> String:
	if _spell_names.is_empty():
		return ""
	return _spell_names[_spell_index]


# ---------- Interaction ----------

func _on_interact_area_entered(area: Area3D) -> void:
	# Anything with an interact() method counts as interactive
	if area.has_method("interact") and not _nearby.has(area):
		_nearby.append(area)


func _on_interact_area_exited(area: Area3D) -> void:
	_nearby.erase(area)


func _update_interaction_target() -> void:
	var best: Area3D = null
	var best_dist := INF
	for area in _nearby:
		if not is_instance_valid(area) or not area.can_interact():
			continue
		var d := global_position.distance_to(area.global_position)
		if d < best_dist:
			best = area
			best_dist = d
	if best != _current:
		_current = best
		prompt_changed.emit(best.get_prompt() if best else "")


# ---------- Items, healing, spell unlocks (called by pickups and doors) ----------

func add_item(id: String) -> void:
	_items.append(id)
	Quests.refresh(self)


func remove_item(id: String, count := 1) -> void:
	for i in count:
		_items.erase(id)


func count_item(id: String) -> int:
	return _items.count(id)


func increase_max_health(amount: int) -> void:
	max_health += amount
	health = max_health
	health_changed.emit(health, max_health)


func has_item(id: String) -> bool:
	return id in _items


func heal(amount: int) -> void:
	health = mini(health + amount, max_health)
	health_changed.emit(health, max_health)


func unlock_spell(scene: PackedScene) -> void:
	var sample := scene.instantiate()
	var new_name: String = sample.spell_name
	sample.free()
	if new_name in _spell_names:
		return
	_spells.append(scene)
	_spell_names.append(new_name)
	_spell_index = _spells.size() - 1
	spell_changed.emit(new_name)


func show_message(text: String, duration := 2.5) -> void:
	message_shown.emit(text, duration)


# Called by pickups so the character can play its pick-up animation
func notify_pickup() -> void:
	pickup_started.emit()


# ---------- Dodge roll ----------

func _start_roll(direction: Vector3) -> void:
	# Roll where the player is steering, or straight ahead if standing still
	_roll_dir = direction if direction.length() > 0.1 else -model.global_transform.basis.z
	_roll_dir.y = 0.0
	_roll_dir = _roll_dir.normalized()
	_roll_left = roll_duration
	_roll_cooldown_left = roll_cooldown
	_invulnerable_left = roll_invulnerable_time
	Fx.dust(global_position)
	Audio.play("roll")
	roll_started.emit()


# ---------- Saving ----------

func get_save_data() -> Dictionary:
	var spell_paths: Array = []
	for scene in _spells:
		spell_paths.append(scene.resource_path)
	return {
		"position": [global_position.x, global_position.y, global_position.z],
		"yaw": camera_pivot.rotation.y,
		"health": health,
		"max_health": max_health,
		"items": _items,
		"spells": spell_paths,
		"spell_index": _spell_index,
	}


func apply_save_data(data: Dictionary) -> void:
	var pos: Array = data.get("position", [])
	if pos.size() == 3:
		global_position = Vector3(pos[0], pos[1], pos[2])
		velocity = Vector3.ZERO
	camera_pivot.rotation.y = float(data.get("yaw", camera_pivot.rotation.y))

	max_health = int(data.get("max_health", max_health))
	health = clampi(int(data.get("health", max_health)), 1, max_health)
	health_changed.emit(health, max_health)

	_items.assign(data.get("items", []))

	var paths: Array = data.get("spells", [])
	if not paths.is_empty():
		_spells.clear()
		_spell_names.clear()
		for path in paths:
			if ResourceLoader.exists(path):
				var scene := load(path) as PackedScene
				_spells.append(scene)
				var sample := scene.instantiate()
				_spell_names.append(sample.spell_name)
				sample.free()
	_spell_index = clampi(int(data.get("spell_index", 0)), 0, maxi(_spells.size() - 1, 0))
	spell_changed.emit(get_spell_name())
