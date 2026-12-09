class_name CycloramaOrb
extends XRToolsPickable
## A hand-held orb carrying one scene, drawn as that scene's projected panorama on a sphere.
## Place it in the terminal to load the scene. Drop it anywhere that isn't a pedestal or the
## terminal and it dissolves, then rematerializes on its home pedestal (or any free one).

@export var target: SceneDef
@export var radius := 0.11
## Seconds an orb may lie loose before it goes home.
@export var return_delay := 1.0
@export var dissolve_time := 0.7
@export var halo_intensity := 1.2

const ORB_SHADER := preload("res://scripts/orb.gdshader")
const HALO_SHADER := preload("res://scripts/orb_glow.gdshader")

## Set by the pedestal that starts with this orb.
var home: OrbHolder
var _mat: ShaderMaterial
var _halo_mat: ShaderMaterial
var _hum: AudioStreamPlayer3D
var _loose_time := 0.0
var _returning := false


func _init() -> void:
	# Same physics setup as XR Tools' pickable.tscn: layer 3 (pickable objects).
	collision_layer = 4
	collision_mask = 196615
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	# Fall when let go, even though it starts frozen on its pedestal.
	release_mode = ReleaseMode.UNFROZEN


func _ready() -> void:
	super()
	add_to_group("orb")
	var color := target.color if target else Color.WHITE

	var shape := SphereShape3D.new()
	shape.radius = radius
	var cs := CollisionShape3D.new()
	cs.shape = shape
	add_child(cs)

	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 48
	sphere.rings = 24
	var mi := MeshInstance3D.new()
	mi.mesh = sphere
	_mat = ShaderMaterial.new()
	_mat.shader = ORB_SHADER
	if target and target.sky:
		_mat.set_shader_parameter("panorama", target.sky)
	_mat.set_shader_parameter("glow_color", color)
	_mat.set_shader_parameter("dissolve", 0.0)
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

	var halo_mesh := SphereMesh.new()
	halo_mesh.radius = radius * 1.3
	halo_mesh.height = radius * 2.6
	var halo := MeshInstance3D.new()
	halo.mesh = halo_mesh
	_halo_mat = ShaderMaterial.new()
	_halo_mat.shader = HALO_SHADER
	_halo_mat.set_shader_parameter("glow_color", color)
	_halo_mat.set_shader_parameter("intensity", halo_intensity)
	halo.material_override = _halo_mat
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(halo)

	_hum = AudioStreamPlayer3D.new()
	_hum.unit_size = 0.6
	_hum.volume_db = -10.0
	add_child(_hum)
	var sfx := _sfx()
	if sfx and sfx.orb_hum:
		_hum.stream = sfx.make_loop(sfx.orb_hum)
		_hum.play()

	picked_up.connect(_on_picked_up)


func _physics_process(delta: float) -> void:
	if _returning:
		return
	if is_picked_up():
		_loose_time = 0.0
		_update_hum()
		return
	_loose_time += delta
	if _loose_time > return_delay or global_position.y < -10.0:
		return_home()


## True while a hand (not a pedestal or the terminal) holds the orb.
func is_held_by_hand() -> bool:
	return is_picked_up() and not (get_picked_up_by() is XRToolsSnapZone)


## The hum rises in pitch and volume as a held orb nears the terminal.
func _update_hum() -> void:
	if _hum.stream == null:
		return
	var closeness := 0.0
	if is_held_by_hand():
		var terminal := get_tree().get_first_node_in_group("terminal") as Node3D
		if terminal:
			var d := global_position.distance_to(terminal.global_position)
			closeness = 1.0 - clampf((d - 0.3) / 2.5, 0.0, 1.0)
	_hum.pitch_scale = lerpf(_hum.pitch_scale, 0.9 + 0.7 * closeness, 0.1)
	_hum.volume_db = lerpf(_hum.volume_db, -14.0 + 10.0 * closeness, 0.1)


func _on_picked_up(_p) -> void:
	if is_held_by_hand():
		var sfx := _sfx()
		if sfx:
			sfx.play(&"pickup", self)


## Leaves whatever holder it is in, then dissolves home. Used when another orb takes its place.
func vanish_home() -> void:
	if _returning:
		return
	enabled = false  # so the holder can't snap it straight back
	var by := get_picked_up_by() as XRToolsSnapZone
	if by:
		by.drop_object()
	return_home()


## Dissolve, then reappear on the home pedestal (or the first free one).
func return_home() -> void:
	if _returning:
		return
	_returning = true
	enabled = false
	# Hang in place while dissolving.
	freeze = true
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	var sfx := _sfx()
	if sfx:
		sfx.play(&"dissolve", global_position)
	await _tween_dissolve(1.0)
	var dest := home
	if dest == null or dest.has_snapped_object():
		dest = null
		for h in get_tree().get_nodes_in_group("pedestal"):
			if not h.has_snapped_object():
				dest = h
				break
	freeze = true
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	enabled = true
	if dest:
		global_position = dest.get_anchor_position()
		dest.accept(self)
		if sfx:
			sfx.play(&"rematerialize", global_position)
	await _tween_dissolve(0.0)
	_loose_time = 0.0
	_returning = false


func _tween_dissolve(to: float) -> void:
	var t := create_tween().set_parallel()
	t.tween_property(_mat, "shader_parameter/dissolve", to, dissolve_time)
	t.tween_property(_halo_mat, "shader_parameter/intensity", halo_intensity * (1.0 - to), dissolve_time)
	await t.finished


func _sfx() -> Sfx:
	return get_tree().get_first_node_in_group("sfx") as Sfx
