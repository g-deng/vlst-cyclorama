class_name Terminal
extends OrbHolder
## The central terminal: a gimbal cradle and projector. Idle, its rings tumble slowly around the
## empty anchor. Dock an orb and the rings spin up, snap into alignment, and a beam fires.
##
## Your model: rings named ring_outer, ring_mid and ring_inner (origins at the ring center, modeled
## in their aligned rest pose), plus empties OrbAnchor and BeamOrigin. Without a model, a
## placeholder plinth and three torus rings are built. Give your rings glow_* materials so they
## light up when they lock.

signal locked
signal unlocked

const BEAM_SHADER := preload("res://scripts/beam.gdshader")
const RING_NAMES := ["ring_outer", "ring_mid", "ring_inner"]

@export var beam_height := 5.0
@export var spin_up_time := 0.9
@export var align_time := 0.35
## Idle tumble speed in radians per second.
@export var idle_spin := 0.6
@export var spin_up_multiplier := 8.0
## Ring glow while idle and once locked (the lock itself flashes brighter).
@export var ring_idle_intensity := 0.2
@export var ring_locked_intensity := 1.4
## Bringing another orb (in hand) within this distance of the terminal sends the docked orb home.
@export var swap_radius := 0.45

var rings: Array[Node3D] = []
var spin_mult := 1.0
var _rest: Array[Quaternion] = []
var _axes: Array[Vector3] = []
var _speeds: Array[float] = []
var _locked := false
var _beam_pivot: Node3D
var _beam_mat: ShaderMaterial
var _beam_origin := Vector3.ZERO
var _color := Color.WHITE
var _ring_mats: Array[ShaderMaterial] = []


func _ready() -> void:
	super()
	spin_speed = 0.8
	for r in rings:
		_rest.append(r.quaternion)
		_axes.append(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized())
		_speeds.append(idle_spin * randf_range(0.6, 1.4) * (1.0 if randf() > 0.5 else -1.0))
	_build_beam()
	# Rings get their own glow: dim while tumbling, lit in the scene's color once locked.
	for r in rings:
		for n in [r] + r.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if mi == null or mi.mesh == null:
				continue
			for i in mi.mesh.get_surface_count():
				var m := mi.get_active_material(i) as ShaderMaterial
				if m and m in _glow_mats and not m in _ring_mats:
					_ring_mats.append(m)
	_glow_skip = _ring_mats
	_set_rings(empty_color, ring_idle_intensity, 0.0)
	# Held objects sit on physics layer 17; watch for one coming close.
	var swap_zone := Area3D.new()
	swap_zone.name = "SwapZone"
	swap_zone.collision_layer = 0
	swap_zone.collision_mask = 1 << 16
	var shape := SphereShape3D.new()
	shape.radius = swap_radius
	var cs := CollisionShape3D.new()
	cs.shape = shape
	swap_zone.add_child(cs)
	swap_zone.position = _anchor
	add_child(swap_zone)
	swap_zone.body_entered.connect(_on_body_near)


## Bringing a second orb (in hand) over the terminal sends the docked one home, freeing the slot.
func _on_body_near(body: Node3D) -> void:
	var orb := body as CycloramaOrb
	if orb == null or held == null or orb == held or not orb.is_held_by_hand():
		return
	held.vanish_home()


func _group() -> StringName:
	return &"terminal"


func _process(delta: float) -> void:
	super(delta)
	if _locked:
		return
	for i in rings.size():
		rings[i].rotate_object_local(_axes[i], _speeds[i] * spin_mult * delta)


## Spin up, align the rings, fire the beam. Await it to time what follows.
func lock(color: Color) -> void:
	_color = color
	_beam_mat.set_shader_parameter("beam_color", color)
	var t := create_tween()
	t.tween_property(self, "spin_mult", spin_up_multiplier, spin_up_time).set_ease(Tween.EASE_IN)
	await t.finished
	_locked = true
	t = create_tween().set_parallel()
	for i in rings.size():
		t.tween_property(rings[i], "quaternion", _rest[i], align_time) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await t.finished
	spin_mult = 1.0
	flash(3.0, 0.8)
	_light_rings(color)
	_fire_beam()
	locked.emit()


## Beam off, rings resume tumbling.
func unlock() -> void:
	_locked = false
	spin_mult = 1.0
	_set_rings(empty_color, ring_idle_intensity, 0.6)
	var t := create_tween()
	t.tween_property(_beam_mat, "shader_parameter/intensity", 0.0, 0.4)
	t.tween_callback(func(): _beam_pivot.visible = false)
	unlocked.emit()


## Rings light up one after another, inner to outer: a bright flash settling to a steady glow.
func _light_rings(color: Color) -> void:
	var n := _ring_mats.size()
	for i in n:
		var m := _ring_mats[n - 1 - i]
		m.set_shader_parameter("glow_color", color)
		var t := create_tween()
		t.tween_interval(i * 0.07)
		t.tween_property(m, "shader_parameter/intensity", 3.0, 0.06)
		t.tween_property(m, "shader_parameter/intensity", ring_locked_intensity, 0.7)


func _set_rings(color: Color, intensity: float, time: float) -> void:
	for m in _ring_mats:
		if time <= 0.0:
			m.set_shader_parameter("glow_color", color)
			m.set_shader_parameter("intensity", intensity)
		else:
			var t := create_tween().set_parallel()
			t.tween_property(m, "shader_parameter/glow_color", color, time)
			t.tween_property(m, "shader_parameter/intensity", intensity, time)


func _fire_beam() -> void:
	_beam_pivot.visible = true
	_beam_pivot.scale = Vector3(1.0, 0.01, 1.0)
	var t := create_tween().set_parallel()
	t.tween_property(_beam_pivot, "scale:y", 1.0, 0.25).set_ease(Tween.EASE_OUT)
	t.tween_property(_beam_mat, "shader_parameter/intensity", 2.5, 0.1)
	t.chain().tween_property(_beam_mat, "shader_parameter/intensity", 0.45, 1.2)


func _adopt_model(model: Node3D) -> void:
	for n in RING_NAMES:
		var r := model.find_child(n, true, false) as Node3D
		if r:
			rings.append(r)
	var b := model.find_child("BeamOrigin", true, false) as Node3D
	_beam_origin = to_local(b.global_position) if b else _anchor


func _build_placeholder() -> void:
	anchor_height = 1.15
	_anchor = Vector3(0.0, anchor_height, 0.0)
	_beam_origin = _anchor
	var dark := StandardMaterial3D.new()
	dark.albedo_color = dark_color
	dark.metallic = 0.7
	dark.roughness = 0.3
	# Hex plinth with a glowing lens collar on top.
	var plinth := CylinderMesh.new()
	plinth.radial_segments = 6
	plinth.rings = 1
	plinth.top_radius = 0.28
	plinth.bottom_radius = 0.42
	plinth.height = 0.8
	plinth.material = dark
	_add_mesh(plinth, Vector3(0.0, 0.4, 0.0))
	var collar := TorusMesh.new()
	collar.inner_radius = 0.2
	collar.outer_radius = 0.26
	collar.material = _new_glow_material()
	_add_mesh(collar, Vector3(0.0, 0.81, 0.0))
	# Gimbal: three nested rings around the orb, aligned flat at rest.
	var gimbal := Node3D.new()
	gimbal.name = "Gimbal"
	gimbal.position = _anchor
	add_child(gimbal)
	var radii := [0.3, 0.24, 0.18]
	for i in 3:
		var torus := TorusMesh.new()
		torus.outer_radius = radii[i]
		torus.inner_radius = radii[i] - 0.018
		torus.rings = 48
		torus.ring_segments = 8
		torus.material = _new_glow_material()
		var mi := _add_mesh(torus, Vector3.ZERO, gimbal)
		mi.name = RING_NAMES[i]
		rings.append(mi)


func _build_beam() -> void:
	_beam_pivot = Node3D.new()
	_beam_pivot.name = "Beam"
	_beam_pivot.position = _beam_origin
	_beam_pivot.visible = false
	add_child(_beam_pivot)
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.18
	cyl.bottom_radius = 0.05
	cyl.height = beam_height
	cyl.cap_top = false
	cyl.cap_bottom = false
	_beam_mat = ShaderMaterial.new()
	_beam_mat.shader = BEAM_SHADER
	_beam_mat.set_shader_parameter("intensity", 0.0)
	_beam_mat.set_shader_parameter("beam_color", Color.WHITE)
	var mi := _add_mesh(cyl, Vector3(0.0, beam_height * 0.5, 0.0), _beam_pivot)
	mi.material_override = _beam_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
