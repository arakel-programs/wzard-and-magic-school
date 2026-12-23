extends CharacterBody3D

signal attack_started
signal hurt
signal died

@export var max_health := 30
## Kill quests count this enemy when its tag matches the quest's tag (empty = not part of any quest)
@export var quest_tag := ""
@export var move_speed := 3.5
@export var detect_range := 20.0
@export var attack_range := 1.8
@export var attack_damage := 10
@export var attack_cooldown := 1.0
## Seconds between the attack animation starting and the hit landing
@export var attack_windup := 0.4
@export var turn_speed := 8.0
@export var repath_interval := 0.2
## Seconds the body stays after dying, so the death animation can play
@export var death_delay := 1.8

@onready var visual: Node3D = _find_visual()
@onready var nav_agent: NavigationAgent3D = $NavigationAgent3D

var health: int
var player: Node3D
var _base_scale := Vector3.ONE
var _can_attack := true
var _attacking := false
var _dying := false
var _nav_ready := false
var _repath_timer := 0.0
var _stun_time := 0.0
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")


func _ready() -> void:
	health = max_health
	if visual:
		_base_scale = visual.scale
	nav_agent.path_desired_distance = 0.5
	nav_agent.target_desired_distance = attack_range * 0.7
	# The navigation map needs one physics frame to sync before it can be queried
	await get_tree().physics_frame
	# Look up the player only now: the Player node may be below this enemy in the
	# scene tree, so it has not joined the "player" group yet during our own _ready
	player = get_tree().get_first_node_in_group("player")
	_nav_ready = true


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta

	# Dead: stand still while the death animation plays
	if _dying:
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		return

	# Stunned: frozen in place and unable to attack
	if _stun_time > 0.0:
		_stun_time -= delta
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		if _stun_time <= 0.0:
			_set_transparency(0.0)
		return

	var direction := Vector3.ZERO

	if player and _nav_ready:
		var to_player := player.global_position - global_position
		to_player.y = 0.0
		var dist := to_player.length()

		if dist < detect_range:
			# Refresh the path to the player a few times per second
			_repath_timer -= delta
			if _repath_timer <= 0.0:
				nav_agent.target_position = player.global_position
				_repath_timer = repath_interval

			# Follow the path around obstacles (but stand still while attacking)
			if dist > attack_range * 0.9 and not _attacking and not nav_agent.is_navigation_finished():
				var to_next := nav_agent.get_next_path_position() - global_position
				to_next.y = 0.0
				if to_next.length() > 0.05:
					direction = to_next.normalized()

			# Face the way we are moving, or the player when standing still
			var look_dir := direction if direction != Vector3.ZERO else to_player
			if look_dir.length() > 0.1:
				rotation.y = lerp_angle(rotation.y, atan2(-look_dir.x, -look_dir.z), turn_speed * delta)

			if dist <= attack_range and _can_attack:
				_attack()

	velocity.x = direction.x * move_speed
	velocity.z = direction.z * move_speed
	move_and_slide()


func _attack() -> void:
	_can_attack = false
	_attacking = true
	var tree := get_tree()
	attack_started.emit()
	Audio.play_at("enemy_attack", global_position)

	# The damage lands when the swing connects, not when it starts
	await tree.create_timer(attack_windup).timeout
	_attacking = false
	if not _dying and _stun_time <= 0.0 and is_instance_valid(player):
		var flat := player.global_position - global_position
		flat.y = 0.0
		if flat.length() <= attack_range * 1.3:
			player.take_damage(attack_damage)

	await tree.create_timer(maxf(attack_cooldown - attack_windup, 0.0)).timeout
	_can_attack = true


func take_damage(amount: int) -> void:
	if _dying:
		return
	health -= amount
	_pop_visual(1.15)
	if health <= 0:
		_die()
	else:
		Audio.play_at("enemy_hurt", global_position)
		hurt.emit()


func stun(duration: float) -> void:
	if _dying:
		return
	_stun_time = duration
	_set_transparency(0.5)
	Fx.aura(self, Color(0.5, 0.8, 1.0), duration, 1.0, 0.6)


func _die() -> void:
	_dying = true
	Audio.play_at("enemy_die", global_position)
	Fx.burst(global_position + Vector3.UP, Color(0.7, 0.85, 1.0), 30, 3.5)
	set_deferred("collision_layer", 0)  # spells and the player no longer touch the body
	died.emit()
	if quest_tag != "":
		Quests.report_kill(quest_tag)
	await get_tree().create_timer(death_delay).timeout
	queue_free()


# The visual is the child named "Model" (your character scene); a plain "MeshInstance3D"
# also works. If neither exists the game still runs, just without hit flashes.
func _find_visual() -> Node3D:
	if has_node("Model"):
		return get_node("Model") as Node3D
	return get_node_or_null("MeshInstance3D") as Node3D


func _pop_visual(amount: float) -> void:
	if visual == null:
		return
	visual.scale = _base_scale * amount
	create_tween().tween_property(visual, "scale", _base_scale, 0.15)


func _set_transparency(value: float) -> void:
	if visual == null:
		return
	if visual is GeometryInstance3D:
		visual.transparency = value
	for node in visual.find_children("*", "GeometryInstance3D", true, false):
		node.transparency = value
