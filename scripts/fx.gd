extends Node
# Autoload singleton named "Fx": reusable particle effects, all built in code (no scenes needed).
#   Fx.make_trail(color)            glowing trail for a projectile (add it as a child)
#   Fx.make_sparkles(color)         slow floating sparkles (pickups)
#   Fx.burst(position, color)       one-shot explosion of sparks plus a brief light flash
#   Fx.dust(position)               small puff of dust (dodge roll)
#   Fx.aura(target, color, seconds) sparkles around a character (stun, shield break)
# Colors are boosted above 1.0 on purpose: with Glow enabled in the WorldEnvironment they bloom.

var _additive_quad: QuadMesh
var _normal_quad: QuadMesh
var _fade_ramp: GradientTexture1D
var _shrink_curve: CurveTexture


func _ready() -> void:
	var soft := _make_soft_texture()
	_additive_quad = _make_quad(soft, true)
	_normal_quad = _make_quad(soft, false)

	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	fade.offsets = PackedFloat32Array([0.0, 1.0])
	_fade_ramp = GradientTexture1D.new()
	_fade_ramp.gradient = fade

	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 1.0))
	curve.add_point(Vector2(1.0, 0.0))
	_shrink_curve = CurveTexture.new()
	_shrink_curve.curve = curve


# ---------- Public effects ----------

func make_trail(color: Color, size := 0.3) -> GPUParticles3D:
	var particles := _particles(true)
	particles.amount = 80
	particles.lifetime = 0.45
	particles.local_coords = false  # particles stay where they were emitted, forming a trail
	var pm := _make_pm(color, 2.0, 0.0, 0.5, size * 0.6, size)
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.08
	particles.process_material = pm
	return particles


func make_sparkles(color: Color, radius := 0.5) -> GPUParticles3D:
	var particles := _particles(true)
	particles.amount = 14
	particles.lifetime = 1.4
	var pm := _make_pm(color, 2.0, 0.3, 0.7, 0.05, 0.12)
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = radius
	pm.spread = 25.0
	particles.process_material = pm
	return particles


func burst(position: Vector3, color: Color, amount := 24, speed := 5.0, flash := true) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var holder := Node3D.new()
	scene.add_child(holder)
	holder.global_position = position

	var particles := _particles(true)
	particles.amount = amount
	particles.lifetime = 0.6
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.process_material = _make_pm(color, 2.5, speed * 0.4, speed, 0.12, 0.3)
	holder.add_child(particles)
	particles.emitting = true

	if flash:
		var light := OmniLight3D.new()
		light.light_color = color
		light.light_energy = 3.0
		light.omni_range = 6.0
		holder.add_child(light)
		create_tween().tween_property(light, "light_energy", 0.0, 0.25)

	get_tree().create_timer(1.2).timeout.connect(holder.queue_free)


func dust(position: Vector3) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var holder := Node3D.new()
	scene.add_child(holder)
	holder.global_position = position

	var particles := _particles(false)
	particles.amount = 12
	particles.lifetime = 0.6
	particles.one_shot = true
	particles.explosiveness = 0.9
	var pm := _make_pm(Color(0.65, 0.6, 0.55, 0.55), 1.0, 0.6, 1.6, 0.25, 0.5)
	pm.spread = 80.0
	pm.flatness = 0.8
	pm.gravity = Vector3(0.0, 0.3, 0.0)
	particles.process_material = pm
	holder.add_child(particles)
	particles.emitting = true

	get_tree().create_timer(1.2).timeout.connect(holder.queue_free)


func aura(target: Node3D, color: Color, duration: float, height := 1.0, radius := 0.6) -> void:
	if target == null or not is_instance_valid(target):
		return
	var particles := _particles(true)
	particles.amount = 28
	particles.lifetime = 0.9
	var pm := _make_pm(color, 2.0, 0.4, 1.0, 0.08, 0.18)
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = radius
	pm.spread = 30.0
	particles.process_material = pm
	target.add_child(particles)
	particles.position = Vector3(0.0, height, 0.0)

	get_tree().create_timer(duration).timeout.connect(func() -> void:
		if is_instance_valid(particles):
			particles.emitting = false)
	get_tree().create_timer(duration + 1.2).timeout.connect(func() -> void:
		if is_instance_valid(particles):
			particles.queue_free())


# ---------- Internals ----------

func _particles(additive: bool) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.draw_pass_1 = _additive_quad if additive else _normal_quad
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.visibility_aabb = AABB(Vector3(-6, -6, -6), Vector3(12, 12, 12))
	return particles


func _make_pm(color: Color, boost: float, speed_min: float, speed_max: float,
		scale_min: float, scale_max: float) -> ParticleProcessMaterial:
	var pm := ParticleProcessMaterial.new()
	pm.color = Color(color.r * boost, color.g * boost, color.b * boost, color.a)
	pm.color_ramp = _fade_ramp
	pm.scale_curve = _shrink_curve
	pm.scale_min = scale_min
	pm.scale_max = scale_max
	pm.initial_velocity_min = speed_min
	pm.initial_velocity_max = speed_max
	pm.gravity = Vector3.ZERO
	pm.direction = Vector3.UP
	pm.spread = 180.0
	return pm


func _make_quad(texture: Texture2D, additive: bool) -> QuadMesh:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.billboard_keep_scale = true
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = texture
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	quad.material = material
	return quad


# A soft round blob: white in the middle, fading to transparent at the edge
func _make_soft_texture() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	gradient.offsets = PackedFloat32Array([0.0, 1.0])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(0.5, 0.0)
	texture.width = 64
	texture.height = 64
	return texture
