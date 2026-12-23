extends Area3D

@export var spell_name := "Bolt"
@export var speed := 30.0
@export var lifetime := 3.0
@export var damage := 10
@export var cooldown := 0.4
@export var cast_sound := "cast_bolt"
@export var hit_sound := "spell_hit"
## Animation the player plays when casting this spell (empty = the Animator's default Cast Anim)
@export var cast_animation := ""
## Seconds the target is frozen on hit (0 = no stun)
@export var stun_duration := 0.0

@export_group("Effects")
## Color of the trail, the glow light, and the impact burst
@export var effect_color := Color(1.0, 0.7, 0.25)
@export var trail_size := 0.3
@export var light_energy := 1.5

var direction := Vector3.FORWARD

var _done := false
var _trail: GPUParticles3D
var _light: OmniLight3D


func _ready() -> void:
	body_entered.connect(_on_body_entered)

	_trail = Fx.make_trail(effect_color, trail_size)
	add_child(_trail)
	_trail.emitting = true

	_light = OmniLight3D.new()
	_light.light_color = effect_color
	_light.light_energy = light_energy
	_light.omni_range = 5.0
	add_child(_light)

	await get_tree().create_timer(lifetime).timeout
	_finish()


func _physics_process(delta: float) -> void:
	global_position += direction * speed * delta


func _on_body_entered(body: Node3D) -> void:
	if _done or body.is_in_group("player"):
		return
	Audio.play_at(hit_sound, global_position)
	Fx.burst(global_position, effect_color)
	if body.has_method("take_damage"):
		body.take_damage(damage)
	if stun_duration > 0.0 and is_instance_valid(body) and body.has_method("stun"):
		body.stun(stun_duration)
	_finish()


# Hide the spell but let the trail fade out naturally before removing it
func _finish() -> void:
	if _done:
		return
	_done = true
	set_deferred("monitoring", false)
	set_physics_process(false)
	for node in find_children("*", "MeshInstance3D", true, false):
		node.visible = false
	if _trail:
		_trail.emitting = false
	if _light:
		_light.visible = false
	await get_tree().create_timer(0.6).timeout
	queue_free()
