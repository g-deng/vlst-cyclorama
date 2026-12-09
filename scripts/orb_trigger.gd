extends Area3D
## Walk into this orb to switch to `target`.
## By default the orb is drawn as a sphere wrapped in the target's projected panorama, turned so the
## panorama's center (its forward view) faces the room center. Any existing mesh child (e.g. orbii.glb)
## is hidden but still sets the orb's position.

@export var target: SceneDef
@export var radius := 0.65
@export_group("Preview sphere")
@export var preview_enabled := true
## Flip the panorama left-right if landmarks read reversed from outside.
@export var preview_flip_h := false
@export_group("Glow")
@export var glow_enabled := true
@export var glow_color := Color(0.5, 0.8, 1.0)
@export var glow_intensity := 1.5
@export var glow_size := 1.15  ## halo radius as a multiple of `radius`
@export var pulse_speed := 1.5

const PLAYER_BODY_LAYER := 1 << 19  # XR Tools PlayerBody collision layer (layer 20)
const GLOW_SHADER := preload("res://scripts/orb_glow.gdshader")


func _ready() -> void:
	collision_layer = 0
	collision_mask = PLAYER_BODY_LAYER
	monitoring = true
	# The orb mesh is a child with its own offset; put the trigger and glow there.
	var orb_pos := Vector3.ZERO
	for c in get_children():
		if c is Node3D:
			orb_pos = c.position
			break
	var has_shape := false
	for c in get_children():
		if c is CollisionShape3D:
			has_shape = true
	if not has_shape:
		var cs := CollisionShape3D.new()
		var s := SphereShape3D.new()
		s.radius = radius
		cs.shape = s
		cs.position = orb_pos
		add_child(cs)
	if preview_enabled and target and target.sky:
		for c in get_children():
			if c is Node3D and not (c is CollisionShape3D):
				c.visible = false
		_add_preview(orb_pos)
	if glow_enabled:
		_add_glow(orb_pos)
	body_entered.connect(_on_body_entered)


func _add_preview(pos: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 64
	sphere.rings = 32
	mi.mesh = sphere
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = target.sky
	if preview_flip_h:
		m.uv1_scale = Vector3(-1.0, 1.0, 1.0)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	add_child(mi)
	_face_room_center.call_deferred(mi)


## SphereMesh puts the panorama's center column (u = 0.5) on its -Z side; look_at aims -Z.
func _face_room_center(mi: MeshInstance3D) -> void:
	var c := Vector2.ZERO
	var mgr := get_tree().get_first_node_in_group("scene_manager")
	if mgr and mgr.has_method("get_room_center"):
		c = mgr.get_room_center()
	var p := mi.global_position
	var aim := Vector3(c.x, p.y, c.y)
	if p.distance_to(aim) > 0.01:
		mi.look_at(aim, Vector3.UP)


func _add_glow(pos: Vector3) -> void:
	var halo := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = radius * glow_size
	sphere.height = sphere.radius * 2.0
	halo.mesh = sphere
	var m := ShaderMaterial.new()
	m.shader = GLOW_SHADER
	m.set_shader_parameter("glow_color", glow_color)
	m.set_shader_parameter("intensity", glow_intensity)
	m.set_shader_parameter("pulse_speed", pulse_speed)
	halo.material_override = m
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	halo.position = pos
	add_child(halo)


func _on_body_entered(body: Node3D) -> void:
	if not body.is_in_group("player_body"):
		return
	var mgr := get_tree().get_first_node_in_group("scene_manager")
	if mgr:
		mgr.go_to(target)
