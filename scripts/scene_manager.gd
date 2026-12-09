extends Node
## Swaps sky, sun, ambient light and real 3D objects behind a fade.
## A SceneDef with no sky restores the world environment and sun exactly as authored in the scene.
##
## Phases: every scene starts PROJECTED (objects baked into the panorama).
## RoomDirector switches to MODELED when the glass wall shatters, and back to PROJECTED when it heals.
## Entering a new scene resets to PROJECTED.

enum Phase { PROJECTED, MODELED }
signal phase_changed(phase: Phase)
signal scene_changed(def: SceneDef)

@export var world_environment: WorldEnvironment
@export var sun: DirectionalLight3D
## Every node that can appear in a modeled phase. SceneDef.models picks from these by node name.
@export var models: Array[Node3D] = []
@export var fade_color := Color.BLACK
@export var fade_time := 0.5
## Optional. Leave empty to start in the blank room.
@export var start_def: SceneDef
## Default fade for phase switches, in seconds per half. 0 = instant switch.
@export var phase_fade_time := 0.15
@export_group("Room")
## The circular room. Its center and radius are measured from its meshes.
@export var room: Node3D
## Horizontal room radius in meters. 0 = measure from the room's meshes.
@export var room_radius := 0.0
@export var debug_print := false

var current: SceneDef
var phase := Phase.PROJECTED
## The empty room: no sky, no models.
var blank := SceneDef.new()
var _busy := false
var _room_measured := false
var _room_center := Vector2.ZERO
var _radius := 0.0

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
	blank.id = &"blank"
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
	current = start_def if start_def else blank
	_apply(current)


func is_blank() -> bool:
	return current == null or current.sky == null


## Switches to `def` (null = blank room) behind a fade of `time` seconds per half
## (negative = fade_time) in `color`. Waits for any switch already in progress.
func go_to(def: SceneDef, time := -1.0, color := fade_color) -> void:
	if def == null:
		def = blank
	while _busy:
		await get_tree().process_frame
	if def == current:
		return
	_busy = true
	await _fade_swap(func(): _apply(def), fade_time if time < 0.0 else time, color)
	current = def
	_busy = false
	if debug_print:
		print("[SceneManager] scene -> ", def.id)
	scene_changed.emit(def)


## Switches phase behind a short fade, which also hides the mismatch between the panorama
## and the models when the viewer is off the capture point.
func set_phase(p: Phase, time := -1.0, color := fade_color) -> void:
	while _busy:
		await get_tree().process_frame
	if p == phase:
		return
	_busy = true
	phase = p
	await _fade_swap(func(): _apply_phase(current), phase_fade_time if time < 0.0 else time, color)
	_busy = false
	if debug_print:
		print("[SceneManager] ", current.id, " -> ", Phase.keys()[p])
	phase_changed.emit(p)


func _apply(def: SceneDef) -> void:
	phase = Phase.PROJECTED
	var env := world_environment.environment
	if def.sky:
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
	_apply_phase(def)


## The parts that differ between phases: which panorama, which models.
func _apply_phase(def: SceneDef) -> void:
	if def.sky:
		var tex := def.sky
		if phase == Phase.MODELED and def.sky_modeled:
			tex = def.sky_modeled
		(_pano_sky.sky_material as PanoramaSkyMaterial).panorama = tex
	var modeled := phase == Phase.MODELED
	for m in models:
		if m:
			m.visible = modeled and def.models.has(StringName(m.name))


## Room center on the XZ plane (x, z). Zero if no room is set.
func get_room_center() -> Vector2:
	if room and not _room_measured:
		_measure_room()
	return _room_center


## Room radius in meters (measured or set). Zero if no room is set.
func get_room_radius() -> float:
	if room and not _room_measured:
		_measure_room()
	return _radius


func _measure_room() -> void:
	_room_measured = true
	var box := AABB()
	var first := true
	var stack: Array[Node] = [room]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		var mi := n as MeshInstance3D
		if mi:
			var b: AABB = mi.global_transform * mi.get_aabb()
			box = b if first else box.merge(b)
			first = false
	if first:  # no meshes: fall back to the room node's origin
		_room_center = Vector2(room.global_position.x, room.global_position.z)
	else:
		var c := box.get_center()
		_room_center = Vector2(c.x, c.z)
	_radius = room_radius if room_radius > 0.0 else (0.0 if first else minf(box.size.x, box.size.z) * 0.5)
	if debug_print:
		print("[SceneManager] room center ", _room_center, " radius ", _radius)


## Fades to `color`, runs `swap`, fades back. Instant if `time` <= 0 or there is no camera.
func _fade_swap(swap: Callable, time: float, color: Color) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or time <= 0.0:
		swap.call()
		return
	var fade := _make_fade(cam, color)
	var mat := fade.material_override as StandardMaterial3D
	var t := create_tween()
	t.tween_property(mat, "albedo_color:a", 1.0, time)
	await t.finished
	swap.call()
	t = create_tween()
	t.tween_property(mat, "albedo_color:a", 0.0, time)
	await t.finished
	fade.queue_free()


func _make_fade(cam: Camera3D, color: Color) -> MeshInstance3D:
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
	m.albedo_color = Color(color, 0.0)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cam.add_child(mi)
	return mi
