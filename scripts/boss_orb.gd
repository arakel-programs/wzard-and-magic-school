extends Area3D

@export var speed := 9.0
@export var lifetime := 6.0

@export_group("Effects")
@export var effect_color := Color(1.0, 0.3, 0.55)
@export var trail_size := 0.35
@export var light_energy := 1.2

var damage := 10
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
	_light.omni_range = 4.0
	add_child(_light)

	await get_tree().create_timer(lifetime).timeout
	_finish()


func _physics_process(delta: float) -> void:
	global_position += direction * speed * delta


func _on_body_entered(body: Node3D) -> void:
	if _done or body.is_in_group("boss"):
		return
	Fx.burst(global_position, effect_color, 20, 4.0)
	if body.is_in_group("player"):
		body.take_damage(damage)
	_finish()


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
