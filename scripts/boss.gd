extends CharacterBody3D

signal health_changed(current: int, maximum: int)
signal engaged
signal defeated
signal attack_started
signal cast_started(animation_name: String)
signal hurt
signal died

@export var max_health := 200
@export var move_speed := 2.5
@export var detect_range := 25.0
@export var turn_speed := 5.0
@export var repath_interval := 0.25

@export_group("Melee")
@export var melee_range := 3.0
@export var melee_damage := 20
@export var melee_cooldown := 1.5
## Seconds between the swing animation starting and the hit landing
@export var melee_windup := 0.5

@export_group("Orbs")
@export var orb_scene: PackedScene
@export var orb_damage := 10
@export var orb_cooldown := 3.0

@export_group("Shield")
## Damage multiplier while the shield is up (0.2 = 20% damage)
@export var shield_damage_multiplier := 0.2
## Seconds the shield stays broken after a stun hit
@export var vulnerable_time := 4.0
## Seconds the boss is staggered (frozen) after a stun hit
@export var stagger_time := 1.0

@export_group("Intro")
## Seconds the boss stands still, taunting, when the fight starts
@export var engage_pause := 1.5

@export_group("Death")
## Seconds the body stays after dying, so the death animation can play
@export var death_delay := 2.5

@onready var visual: Node3D = _find_visual()
var _base_scale := Vector3.ONE
@onready var nav_agent: NavigationAgent3D = $NavigationAgent3D

var health: int
var player: Node3D
var _phase := 1
var _engaged := false
var _dying := false
var _nav_ready := false
var _melee_ready := true
var _orb_timer := 2.0
var _repath_timer := 0.0
var _vulnerable_left := 0.0
var _stagger_left := 0.0
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")


func _ready() -> void:
	add_to_group("boss")
	if visual:
		_base_scale = visual.scale
	health = max_health
	nav_agent.path_desired_distance = 0.8
	nav_agent.target_desired_distance = melee_range * 0.7
	# Wait one physics frame so the navigation map is synced and the Player exists
	await get_tree().physics_frame
	player = get_tree().get_first_node_in_group("player")
	_nav_ready = true


func is_engaged() -> bool:
	return _engaged


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta

	# Dead: stand still while the death animation plays
	if _dying:
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		return

	# Shield timer
	if _vulnerable_left > 0.0:
		_vulnerable_left -= delta
		if _vulnerable_left <= 0.0:
			_set_transparency(0.0)

	# Staggered: frozen in place
	if _stagger_left > 0.0:
		_stagger_left -= delta
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		return

	var direction := Vector3.ZERO

	if _nav_ready and is_instance_valid(player):
		var to_player := player.global_position - global_position
		to_player.y = 0.0
		var dist := to_player.length()

		# The fight starts the first time the boss can actually see the player
		if not _engaged and dist < detect_range and _can_see_player():
			_engaged = true
			_stagger_left = engage_pause
			Audio.play("boss_roar")
			engaged.emit()
			health_changed.emit(health, max_health)

		if _engaged:
			_repath_timer -= delta
			if _repath_timer <= 0.0:
				nav_agent.target_position = player.global_position
				_repath_timer = repath_interval

			if dist > melee_range * 0.9 and not nav_agent.is_navigation_finished():
				var to_next := nav_agent.get_next_path_position() - global_position
				to_next.y = 0.0
				if to_next.length() > 0.05:
					direction = to_next.normalized()

			var look_dir := direction if direction != Vector3.ZERO else to_player
			if look_dir.length() > 0.1:
				rotation.y = lerp_angle(rotation.y, atan2(-look_dir.x, -look_dir.z), turn_speed * delta)

			if dist <= melee_range:
				if _melee_ready:
					_melee()
			else:
				_orb_timer -= delta
				if _orb_timer <= 0.0:
					_fire_orbs()
					_orb_timer = orb_cooldown

	velocity.x = direction.x * move_speed
	velocity.z = direction.z * move_speed
	move_and_slide()


func _can_see_player() -> bool:
	var from := global_position + Vector3.UP * 1.5
	var to := player.global_position + Vector3.UP * 1.0
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty() or hit.collider == player


func _melee() -> void:
	_melee_ready = false
	var tree := get_tree()
	attack_started.emit()
	Audio.play_at("boss_attack", global_position)

	# The damage lands when the swing connects, not when it starts
	await tree.create_timer(melee_windup).timeout
	if not _dying and _stagger_left <= 0.0 and is_instance_valid(player):
		var flat := player.global_position - global_position
		flat.y = 0.0
		if flat.length() <= melee_range * 1.3:
			player.take_damage(melee_damage)

	await tree.create_timer(maxf(melee_cooldown - melee_windup, 0.0)).timeout
	_melee_ready = true


func _fire_orbs() -> void:
	if orb_scene == null:
		push_warning("Boss: orb_scene is not assigned in the Inspector.")
		return
	cast_started.emit("")
	var count := 1 if _phase == 1 else 3
	var origin := global_position + Vector3.UP * 2.0
	Audio.play_at("boss_orb", origin)
	var target := player.global_position + Vector3.UP * 1.0
	var base_dir := (target - origin).normalized()
	for i in count:
		var angle := 0.0 if count == 1 else (i - 1) * deg_to_rad(18.0)
		var orb := orb_scene.instantiate()
		get_tree().current_scene.add_child(orb)
		orb.global_position = origin
		orb.direction = base_dir.rotated(Vector3.UP, angle)
		orb.damage = orb_damage


func take_damage(amount: int) -> void:
	if _dying:
		return
	var dealt := amount
	if _vulnerable_left <= 0.0:
		dealt = int(ceil(amount * shield_damage_multiplier))
		Audio.play_at("boss_shield", global_position)
	else:
		Audio.play_at("boss_hit", global_position)
	health = maxi(health - dealt, 0)
	health_changed.emit(health, max_health)

	_pop_visual(1.05)

	if _phase == 1 and health > 0 and health <= max_health * 0.5:
		_enter_phase_two()
	if health == 0:
		_die()


# Called by stun spells: breaks the shield for a while
func stun(_duration: float) -> void:
	if _dying:
		return
	hurt.emit()
	Audio.play_at("boss_stun", global_position)
	_vulnerable_left = vulnerable_time
	Fx.aura(self, Color(1.0, 0.45, 0.3), vulnerable_time, 2.0, 1.4)
	_stagger_left = stagger_time
	_set_transparency(0.4)


func _enter_phase_two() -> void:
	_phase = 2
	Audio.play("boss_roar")
	move_speed *= 1.4
	orb_cooldown *= 0.6
	if is_instance_valid(player):
		player.show_message("The Guardian is enraged!")


func _die() -> void:
	_dying = true
	Audio.play_at("boss_die", global_position)
	Fx.burst(global_position + Vector3.UP * 2.0, Color(1.0, 0.5, 0.4), 90, 7.0)
	set_deferred("collision_layer", 0)  # spells and the player no longer touch the body
	died.emit()
	SaveGame.mark_removed(self)
	defeated.emit()
	if is_instance_valid(player):
		player.show_message("The Guardian is defeated! You win!")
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
