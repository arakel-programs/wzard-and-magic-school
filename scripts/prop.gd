extends Node3D
# Root of a decoration scene (barrel, crate, bookshelf...). Add the imported model as a child.
# Turns every mesh inside into something solid, so the player, enemies and spells collide with it.

enum CollisionKind { CONVEX, TRIMESH, NONE }

## CONVEX: good for barrels, crates, chests.  TRIMESH: exact shape (arches, stairs).
## NONE: purely decorative (banners, wall torches, floor clutter).
@export var collision: CollisionKind = CollisionKind.CONVEX


func _ready() -> void:
	if collision == CollisionKind.NONE:
		return
	for node in find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if collision == CollisionKind.CONVEX:
			mesh_instance.create_convex_collision()
		else:
			mesh_instance.create_trimesh_collision()
