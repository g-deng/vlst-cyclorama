extends Node
## Swaps sky, sun, ambient light and real 3D objects behind a fade.
## A SceneDef with no sky restores the world environment and sun exactly as authored in the scene.

@export var world_environment: WorldEnvironment
@export var sun: DirectionalLight3D
@export var asteroid: Node3D
@export var tree: Node3D
@export var fade_color := Color.BLACK
@export var fade_time := 0.5
## Optional. Leave empty to start in the default (authored) environment with no asteroid or tree.
@export var start_def: SceneDef

var current: SceneDef
var _busy := false

# Authored defaults, captured at startup.
var _orig_bg_mode: Environment.BGMode
var _orig_sky: Sky
var _orig_sky_rotation: Vector3
var _orig_ambient_source: Environment.AmbientSource
var _orig_reflect_source: Environment.ReflectionSource
var _orig_ambient_energy: float
var _orig_ambient_color: Color
var _orig_sun_basis: Basis
var _orig_sun_color: Color
var _orig_sun_energy: float
var _pano_sky: Sky


func _ready() -> void:
	add_to_group("scene_manager")
	var env := world_environment.environment
	_orig_bg_mode = env.background_mode
	_orig_sky = env.sky
	_orig_sky_rotation = env.sky_rotation
	_orig_ambient_source = env.ambient_light_source
	_orig_reflect_source = env.reflected_light_source
	_orig_ambient_energy = env.ambient_light_energy
	_orig_ambient_color = env.ambient_light_color
	if sun:
		_orig_sun_basis = sun.basis
		_orig_sun_color = sun.light_color
		_orig_sun_energy = sun.light_energy
	_pano_sky = Sky.new()
	_pano_sky.sky_material = PanoramaSkyMaterial.new()
	current = start_def if start_def else SceneDef.new()
	_apply(current)


func go_to(def: SceneDef) -> void:
	if _busy or def == null or def == current:
		return
	_busy = true
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		_apply(def)
	else:
		var fade := _make_fade(cam)
		var mat := fade.material_override as StandardMaterial3D
		var t := create_tween()
		t.tween_property(mat, "albedo_color:a", 1.0, fade_time)
		await t.finished
		_apply(def)
		t = create_tween()
		t.tween_property(mat, "albedo_color:a", 0.0, fade_time)
		await t.finished
		fade.queue_free()
	current = def
	_busy = false


func _apply(def: SceneDef) -> void:
	var env := world_environment.environment
	if def.sky:
		(_pano_sky.sky_material as PanoramaSkyMaterial).panorama = def.sky
		env.sky = _pano_sky
		env.background_mode = Environment.BG_SKY
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
		env.sky_rotation = Vector3(
			deg_to_rad(def.sky_rotation_deg.x),
			deg_to_rad(def.sky_rotation_deg.y),
			deg_to_rad(def.sky_rotation_deg.z))
		env.ambient_light_energy = def.ambient_energy
		if sun:
			sun.rotation_degrees = def.sun_rotation_deg
			sun.light_color = def.sun_color
			sun.light_energy = def.sun_energy
	else:
		env.sky = _orig_sky
		env.background_mode = _orig_bg_mode
		env.sky_rotation = _orig_sky_rotation
		env.ambient_light_source = _orig_ambient_source
		env.reflected_light_source = _orig_reflect_source
		env.ambient_light_energy = _orig_ambient_energy
		env.ambient_light_color = _orig_ambient_color
		if sun:
			sun.basis = _orig_sun_basis
			sun.light_color = _orig_sun_color
			sun.light_energy = _orig_sun_energy
	if asteroid:
		asteroid.visible = def.show_asteroid
	if tree:
		tree.visible = def.show_tree


func _make_fade(cam: Camera3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.4
	sphere.height = 0.8
	mi.mesh = sphere
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = true
	m.render_priority = 127
	m.albedo_color = Color(fade_color, 0.0)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cam.add_child(mi)
	return mi
