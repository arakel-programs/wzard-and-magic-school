extends OmniLight3D
# Attach to an OmniLight3D to make it flicker like a flame.

@export var flicker_amount := 0.25
@export var flicker_speed := 8.0

var _base_energy := 1.0
var _time := 0.0


func _ready() -> void:
	_base_energy = light_energy
	_time = randf() * 100.0  # so neighbouring torches don't flicker in sync


func _process(delta: float) -> void:
	_time += delta * flicker_speed
	var noise := sin(_time) * 0.5 + sin(_time * 2.3) * 0.3 + randf_range(-0.2, 0.2)
	light_energy = _base_energy * (1.0 + flicker_amount * noise)
