extends Node
# Add as a child of a CharacterBody3D (Player or an enemy).
# Plays idle / walk / run / jump from the body's movement, and one-shot cast / hurt / death
# animations when the parent emits the signals cast_started / hurt / died (if it has them).
# Animation names are matched loosely: "Idle" also finds "CharacterArmature|Idle_Loop".

@export var idle_anim := "Idle"
@export var walk_anim := "Walk"
@export var run_anim := "Run"
@export var jump_anim := "Jump"
@export var cast_anim := "Cast"
@export var hurt_anim := "Hurt"
@export var death_anim := "Death"
@export var pickup_anim := "Pickup"

@export var moving_speed := 0.5  ## above this speed: walk
@export var run_speed := 6.5     ## above this speed: run
@export var blend_time := 0.15
@export var cast_lock := 0.45    ## seconds the cast animation blocks walking/idle
@export var hurt_lock := 0.3
@export var pickup_lock := 0.9
@export var attack_lock := 0.7
@export var engaged_lock := 1.5  ## used only if the parent has no engage_pause
## Tick this on ONE animator to print its full animation list to the Output panel at startup
@export var print_animations := false
@export var roll_anim := "Roll"
@export var attack_anim := "Attack"
@export var engaged_anim := "Taunt"
## Dormant enemies: the pose held while lying down, and the animation that plays when they rise
@export var dormant_anim := ""
@export var awaken_anim := "Awaken"
@export var awaken_lock := 2.0  ## used only if the parent has no awaken_time
@export var roll_lock := 0.5  ## used only if the parent has no roll_duration

var _body: CharacterBody3D
var _anim: AnimationPlayer
var _resolved := {}
var _lock_time := 0.0
var _dead := false


func _ready() -> void:
	_body = get_parent() as CharacterBody3D
	if _body == null:
		push_warning("CharacterAnimator must be a child of a CharacterBody3D.")
		return
	_anim = _body.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _anim == null:
		push_warning("CharacterAnimator: no AnimationPlayer found under '%s'. Add your model first." % _body.name)
		return

	if OS.is_debug_build() and print_animations:
		print("Animations found on '%s': %s" % [_body.name, _anim.get_animation_list()])

	# Imported animations often do not loop by default
	for looping_name in [idle_anim, walk_anim, run_anim]:
		var looping := _resolve(looping_name)
		if looping != "":
			_anim.get_animation(looping).loop_mode = Animation.LOOP_LINEAR
	var dying := _resolve(death_anim)
	if dying != "":
		_anim.get_animation(dying).loop_mode = Animation.LOOP_NONE

	if _body.has_signal("cast_started"):
		_body.connect("cast_started", _on_cast_started)
	if _body.has_signal("pickup_started"):
		_body.connect("pickup_started", _on_pickup_started)
	if _body.has_signal("awakened"):
		_body.connect("awakened", _on_awakened)
	if _body.has_signal("engaged"):
		_body.connect("engaged", _on_engaged)
	if _body.has_signal("attack_started"):
		_body.connect("attack_started", _on_attack_started)
	if _body.has_signal("roll_started"):
		_body.connect("roll_started", _on_roll_started)
	if _body.has_signal("hurt"):
		_body.connect("hurt", _on_hurt)
	if _body.has_signal("died"):
		_body.connect("died", _on_died)


func _physics_process(delta: float) -> void:
	if _anim == null or _dead:
		return
	# A dormant enemy holds its lying-down pose
	if "is_dormant" in _body and _body.is_dormant:
		var pose := _resolve(dormant_anim)
		if pose != "" and _anim.current_animation != pose:
			_anim.play(pose, 0.0)
		return

	if _lock_time > 0.0:
		_lock_time -= delta
		return

	var speed := Vector2(_body.velocity.x, _body.velocity.z).length()
	var target := idle_anim
	if not _body.is_on_floor():
		# No jump animation: just keep whatever is playing while in the air
		if _resolve(jump_anim) == "":
			return
		target = jump_anim
	elif speed > run_speed:
		target = run_anim
	elif speed > moving_speed:
		target = walk_anim
	_play(target)


func _play(anim_name: String) -> void:
	var resolved := _resolve(anim_name)
	if resolved == "":
		resolved = _resolve(idle_anim)  # fall back to idle
	if resolved == "":
		return
	if _anim.current_animation != resolved:
		_anim.play(resolved, blend_time)


func _play_once(anim_name: String, lock: float, speed := 1.0) -> void:
	var resolved := _resolve(anim_name)
	if resolved == "":
		return
	_anim.play(resolved, 0.05, speed)
	_anim.seek(0.0, true)  # restart even if it was already playing
	_lock_time = minf(lock, _anim.get_animation(resolved).length / speed)


# The spell can name its own animation; otherwise the default Cast Anim is used
func _on_cast_started(animation_name: String = "") -> void:
	_play_once(animation_name if animation_name != "" else cast_anim, cast_lock)


func _on_awakened() -> void:
	var duration := awaken_lock
	if "awaken_time" in _body:
		duration = float(_body.get("awaken_time"))
	_play_once(awaken_anim, duration)


func _on_engaged() -> void:
	var duration := engaged_lock
	if "engage_pause" in _body:
		duration = float(_body.get("engage_pause"))
	_play_once(engaged_anim, duration)


func _on_attack_started() -> void:
	_play_once(attack_anim, attack_lock)


func _on_pickup_started() -> void:
	_play_once(pickup_anim, pickup_lock)


# The roll animation is sped up or slowed down to last exactly as long as the roll
func _on_roll_started() -> void:
	var duration := roll_lock
	if "roll_duration" in _body:
		duration = float(_body.get("roll_duration"))
	var resolved := _resolve(roll_anim)
	var speed := 1.0
	if resolved != "" and duration > 0.0:
		speed = _anim.get_animation(resolved).length / duration
	_play_once(roll_anim, duration, speed)


func _on_hurt() -> void:
	_play_once(hurt_anim, hurt_lock)


func _on_died() -> void:
	_dead = true
	_play_once(death_anim, 0.0)


# Finds an animation by exact name first, then by the shortest name containing the text
func _resolve(anim_name: String) -> String:
	if anim_name == "":
		return ""
	if _resolved.has(anim_name):
		return _resolved[anim_name]
	var found := ""
	if _anim.has_animation(anim_name):
		found = anim_name
	else:
		var needle := anim_name.to_lower()
		for candidate in _anim.get_animation_list():
			if candidate.to_lower().contains(needle):
				if found == "" or candidate.length() < found.length():
					found = candidate
	if found == "" and OS.is_debug_build():
		print("CharacterAnimator: no animation matching '%s'" % anim_name)
	_resolved[anim_name] = found
	return found
