extends CPUParticles3D
## Floating particles for a scene's modeled phase (list this node's name in the SceneDef's
## `models` so it only appears once the wall is gone). Follows the viewer so particles always
## surround them; particles themselves stay put in the world.

enum Style { SPACE_DUST, DESERT_SAND, ISLAND_MOTES }

@export var style := Style.SPACE_DUST
## Size of the box around the viewer where particles spawn.
@export var area := Vector3(24.0, 8.0, 24.0)
@export var follow_viewer := true
@export var tint := Color(1, 1, 1, 1)


func _ready() -> void:
	local_coords = false
	emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	emission_box_extents = area * 0.5
	var size := 0.05
	var color := Color.WHITE
	match style:
		Style.SPACE_DUST:
			amount = 400
			lifetime = 10.0
			gravity = Vector3.ZERO
			direction = Vector3.UP
			spread = 180.0
			initial_velocity_min = 0.03
			initial_velocity_max = 0.15
			size = 0.06
			color = Color(0.75, 0.8, 1.0, 0.9)
		Style.DESERT_SAND:
			amount = 350
			lifetime = 6.0
			gravity = Vector3(0.0, -0.04, 0.0)
			direction = Vector3(1.0, 0.05, 0.35)
			spread = 15.0
			initial_velocity_min = 0.6
			initial_velocity_max = 1.4
			size = 0.03
			color = Color(0.95, 0.78, 0.52, 0.6)
		Style.ISLAND_MOTES:
			amount = 250
			lifetime = 8.0
			gravity = Vector3(0.0, 0.02, 0.0)
			direction = Vector3.UP
			spread = 60.0
			initial_velocity_min = 0.05
			initial_velocity_max = 0.2
			size = 0.045
			color = Color(1.0, 0.95, 0.75, 0.85)
	scale_amount_min = 0.5
	scale_amount_max = 1.2
	preprocess = lifetime

	var fade := Gradient.new()
	fade.set_color(0, Color(color * tint, 0.0))
	fade.set_color(1, Color(color * tint, 0.0))
	fade.add_point(0.2, color * tint)
	fade.add_point(0.8, color * tint)
	color_ramp = fade

	var dot := Gradient.new()
	dot.set_color(0, Color(1, 1, 1, 1))
	dot.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = dot
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 32
	tex.height = 32

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = tex
	mat.disable_receive_shadows = true
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	quad.material = mat
	mesh = quad
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _process(_delta: float) -> void:
	if not follow_viewer or not visible:
		return
	var cam := get_viewport().get_camera_3d()
	if cam:
		global_position = Vector3(cam.global_position.x, cam.global_position.y, cam.global_position.z)
