extends StaticBody3D

@export var max_health := 30

@onready var mesh: MeshInstance3D = $MeshInstance3D
var health: int


func _ready() -> void:
	health = max_health


func take_damage(amount: int) -> void:
	health -= amount
	mesh.scale = Vector3.ONE * 1.25
	create_tween().tween_property(mesh, "scale", Vector3.ONE, 0.15)
	if health <= 0:
		queue_free()
