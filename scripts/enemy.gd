extends CharacterBody3D
# One script for every skeleton type. Which kind you get depends on the Inspector settings:
#   plain skeleton   : defaults
#   fast skeleton    : high move speed, low health
#   armored skeleton : Armored on (only the stun spell breaks its armor)
#   ranged skeleton  : Ranged on (keeps its distance and shoots orbs)
#   risen skeleton   : Dormant on (lies still until the player comes close, then rises)
# Options can be combined.

signal attack_started
signal cast_started(animation_name: String)
signal awakened
signal hurt
signal died

@export var max_health := 30
## Kill quests count this enemy when its tag matches the quest's tag (empty = not part of any quest)
@export var quest_tag := ""
@export var move_speed := 3.5
@export var detect_range := 20.0
@export var turn_speed := 8.0
@export var repath_interval := 0.2
## Seconds the body stays after dying, so the death animation can play
@export var death_delay := 1.8
## Multiplies the model's size (1.0 = as built in the scene)
@export var model_scale := 1.0
## Multiplies the model's colors (white = original)
@export var tint := Color.WHITE

@export_group("Melee")
@export var attack_range := 1.8
@export var attack_damage := 10
@export var attack_cooldown := 1.0
## Seconds between the attack animation starting and the hit landing
@export var attack_windup := 0.4

@export_group("Armor")
## An armored enemy takes reduced damage until a stun spell breaks its armor
@export var armored := false
@export var armor_multiplier := 0.25
## Seconds the armor stays broken after a stun hit
@export var armor_break_time := 4.0
@export var armor_tint := Color(0.6, 0.72, 1.0)

@export_group("Ranged")
## A ranged enemy keeps its distance and shoots orbs instead of attacking up close
@export var ranged := false
@export var orb_scene: PackedScene
@export var orb_damage := 8
@export var orb_color := Color(0.5, 1.0, 0.5)
@export var shoot_cooldown := 2.5
## Seconds between the cast animation starting and the orb leaving
@export var cast_windup := 0.5
## It backs away when closer than this...
@export var keep_distance_min := 6.0
## ...and approaches when farther than this
@export var keep_distance_max := 11.0

@export_group("Dormant")
## A dormant enemy lies still (and cannot be hit) until the player comes close, then rises
@export var dormant := false
@export var wake_range := 7.0
## Seconds the rising animation takes (the enemy is helpless meanwhile)
@export var awaken_time := 2.0

@onready var visual: Node3D = _find_visual()
@onready var nav_agent: NavigationAgent3D = $NavigationAgent3D

var health: int
var player: Node3D
var is_dormant := false  # read by the Animator to hold the lying-down pose
var _base_scale := Vector3.ONE
var _saved_layer := 1
var _can_attack := true
var _attacking := false
var _waking := false
var _dying := false
var _nav_ready := false
var _repath_timer := 0.0
var _stun_time := 0.0
var _armor_broken_left := 0.0
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")


func _ready() -> void:
	health = max_health
	if visual:
		visual.scale *= model_scale
		_base_scale = visual.scale
	_restore_tint()

	is_dormant = dormant
	if is_dormant:
		_saved_layer = collision_layer
		collision_layer = 0  # spells fly through, the player walks through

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

	# Dead, rising or dormant: stand still
	if _dying or _waking or is_dormant:
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		if is_dormant and _nav_ready and is_instance_valid(player):
			var flat := player.global_position - global_position
			flat.y = 0.0
			if flat.length() < wake_range:
				_awaken()
		return

	# Armor grows back after a while
	if _armor_broken_left > 0.0:
		_armor_broken_left -= delta
		if _armor_broken_left <= 0.0:
			_restore_tint()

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

			if ranged:
				direction = _ranged_direction(to_player, dist)
				_face(to_player, delta)
				if dist <= keep_distance_max + 3.0 and _can_attack and _can_see_player():
					_shoot()
			else:
				# Follow the path around obstacles (but stand still while attacking)
				if dist > attack_range * 0.9 and not _attacking:
					direction = _path_direction()
				# Face the way we are moving, or the player when standing still
				_face(direction if direction != Vector3.ZERO else to_player, delta)
				if dist <= attack_range and _can_attack:
					_attack()

	velocity.x = direction.x * move_speed
	velocity.z = direction.z * move_speed
	move_and_slide()


# ---------- Movement helpers ----------

func _path_direction() -> Vector3:
	if nav_agent.is_navigation_finished():
		return Vector3.ZERO
	var to_next := nav_agent.get_next_path_position() - global_position
	to_next.y = 0.0
	return to_next.normalized() if to_next.length() > 0.05 else Vector3.ZERO


func _ranged_direction(to_player: Vector3, dist: float) -> Vector3:
	if _attacking:
		return Vector3.ZERO
	if dist < keep_distance_min:
		return -to_player.normalized()  # back away
	if dist > keep_distance_max:
		return _path_direction()
	return Vector3.ZERO  # in the sweet spot: stand and shoot


func _face(direction: Vector3, delta: float) -> void:
	if direction.length() > 0.1:
		rotation.y = lerp_angle(rotation.y, atan2(-direction.x, -direction.z), turn_speed * delta)


func _can_see_player() -> bool:
	var from := global_position + Vector3.UP * 1.5
	var to := player.global_position + Vector3.UP * 1.0
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty() or hit.collider == player


# ---------- Attacks ----------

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


func _shoot() -> void:
	if orb_scene == null:
		push_warning("Enemy '%s' is Ranged but has no Orb Scene assigned." % name)
		return
	_can_attack = false
	_attacking = true
	var tree := get_tree()
	cast_started.emit("")

	await tree.create_timer(cast_windup).timeout
	_attacking = false
	if not _dying and _stun_time <= 0.0 and is_instance_valid(player):
		var origin := global_position + Vector3.UP * 1.5
		var target := player.global_position + Vector3.UP * 1.0
		var orb := orb_scene.instantiate()
		orb.effect_color = orb_color
		orb.damage = orb_damage
		orb.direction = (target - origin).normalized()
		tree.current_scene.add_child(orb)
		orb.global_position = origin
		Audio.play_at("enemy_cast", origin)

	await tree.create_timer(maxf(shoot_cooldown - cast_windup, 0.0)).timeout
	_can_attack = true


# ---------- Being hit ----------

func take_damage(amount: int) -> void:
	if _dying or is_dormant or _waking:
		return
	var dealt := amount
	if armored and _armor_broken_left <= 0.0:
		dealt = maxi(int(ceil(amount * armor_multiplier)), 1)
		Audio.play_at("enemy_armor", global_position)
		Fx.burst(global_position + Vector3.UP * 1.2, Color(0.8, 0.9, 1.0), 8, 3.0, false)
	health -= dealt
	_pop_visual(1.15)
	if health <= 0:
		_die()
	else:
		Audio.play_at("enemy_hurt", global_position)
		hurt.emit()


func stun(duration: float) -> void:
	if _dying or is_dormant or _waking:
		return
	_stun_time = duration
	_set_transparency(0.5)
	Fx.aura(self, Color(0.5, 0.8, 1.0), duration, 1.0, 0.6)
	if armored and _armor_broken_left <= 0.0:
		_armor_broken_left = armor_break_time
		_restore_tint()  # the armor tint disappears while the armor is broken
		Fx.burst(global_position + Vector3.UP * 1.2, armor_tint, 24, 4.0)


func _awaken() -> void:
	is_dormant = false
	_waking = true
	awakened.emit()
	Audio.play_at("enemy_awaken", global_position)
	Fx.dust(global_position)
	await get_tree().create_timer(awaken_time).timeout
	collision_layer = _saved_layer
	_waking = false


func _die() -> void:
	_dying = true
	Audio.play_at("enemy_die", global_position)
	Fx.burst(global_position + Vector3.UP, Color(0.7, 0.85, 1.0), 30, 3.5)
	set_deferred("collision_layer", 0)  # spells and the player no longer touch the body
	died.emit()
	SaveGame.mark_removed(self)
	if quest_tag != "":
		Quests.report_kill(quest_tag)
	await get_tree().create_timer(death_delay).timeout
	queue_free()


# ---------- Visuals ----------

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


# Shows the armor color while the armor is up, the normal tint otherwise
func _restore_tint() -> void:
	_clear_tint()
	if armored and _armor_broken_left <= 0.0:
		_apply_tint(armor_tint)
	elif tint != Color.WHITE:
		_apply_tint(tint)


func _apply_tint(color: Color) -> void:
	if visual == null:
		return
	for node in visual.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		for surface in mesh_instance.mesh.get_surface_count():
			var material := mesh_instance.get_active_material(surface)
			if material is StandardMaterial3D:
				var tinted := material.duplicate() as StandardMaterial3D
				tinted.albedo_color = color
				mesh_instance.set_surface_override_material(surface, tinted)


func _clear_tint() -> void:
	if visual == null:
		return
	for node in visual.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		for surface in mesh_instance.mesh.get_surface_count():
			mesh_instance.set_surface_override_material(surface, null)
