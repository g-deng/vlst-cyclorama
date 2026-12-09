class_name OrbHolder
extends Node3D
## A place an orb rests: a pedestal (this script) or the terminal (terminal.gd extends it).
## Wraps an XR Tools snap zone. The held orb floats and spins slowly above the anchor, and the
## holder's glow takes the held orb's color.
##
## Your model: set `model_scene` to the imported .glb. The script looks inside it for an empty
## named OrbAnchor (where the orb floats) and replaces every material whose name starts with
## "glow_" with the glow shader. Without a model, a placeholder hex pedestal is built.

signal orb_placed(orb: CycloramaOrb)
signal orb_removed(orb: CycloramaOrb)

const SNAP_ZONE := preload("res://addons/godot-xr-tools/objects/snap_zone.tscn")
const GLOW_SHADER := preload("res://scripts/energy_glow.gdshader")

@export var model_scene: PackedScene
## The orb that starts here. It also treats this holder as its home.
@export var initial_orb: CycloramaOrb
## Placeholder only: height of the floating orb above this node.
@export var anchor_height := 1.0
## How close (m) an orb must be when let go to snap in.
@export var snap_radius := 0.25
@export var empty_color := Color(0.35, 0.45, 0.6)
@export var empty_intensity := 0.35
@export var held_intensity := 1.1
@export var hover_amplitude := 0.015
@export var spin_speed := 0.4
@export var dark_color := Color(0.06, 0.065, 0.08)

var snap: XRToolsSnapZone
var hover: Node3D
var held: CycloramaOrb
var _glow_mats: Array[ShaderMaterial] = []
## Glow materials a subclass animates itself; _set_glow and flash leave them alone.
var _glow_skip: Array[ShaderMaterial] = []
var _anchor := Vector3.ZERO
var _t := randf() * 10.0


func _ready() -> void:
	add_to_group(_group())
	_anchor = Vector3(0.0, anchor_height, 0.0)
	if model_scene:
		var model := model_scene.instantiate() as Node3D
		add_child(model)
		var a := model.find_child("OrbAnchor", true, false) as Node3D
		if a:
			_anchor = to_local(a.global_position)
		_adopt_model(model)
	else:
		_build_placeholder()
	_add_glow_materials()
	_set_glow(empty_color, empty_intensity, 0.0)

	hover = Node3D.new()
	hover.name = "Hover"
	hover.position = _anchor
	add_child(hover)
	snap = SNAP_ZONE.instantiate() as XRToolsSnapZone
	snap.snap_require = "orb"
	hover.add_child(snap)
	snap.grab_distance = snap_radius
	snap.has_picked_up.connect(_on_snap_picked_up)
	snap.has_dropped.connect(_on_snap_dropped)

	if initial_orb:
		initial_orb.home = self
		_place_initial.call_deferred()


func _process(delta: float) -> void:
	_t += delta
	hover.position = _anchor + Vector3(0.0, sin(_t * 1.6) * hover_amplitude, 0.0)
	hover.rotate_y(spin_speed * delta)


func get_anchor_position() -> Vector3:
	return hover.global_position


func has_snapped_object() -> bool:
	return snap.has_snapped_object()


## Snaps `orb` into this holder.
func accept(orb: CycloramaOrb) -> void:
	snap.pick_up_object(orb)
	flash()


func _group() -> StringName:
	return &"pedestal"


func _place_initial() -> void:
	initial_orb.global_position = get_anchor_position()
	accept(initial_orb)


func _on_snap_picked_up(what) -> void:
	held = what as CycloramaOrb
	var c := held.target.color if held and held.target else empty_color
	_set_glow(c, held_intensity)
	orb_placed.emit(held)


func _on_snap_dropped() -> void:
	var was := held
	held = null
	_set_glow(empty_color, empty_intensity)
	orb_removed.emit(was)


## Override in subclasses to pick out named parts of the model.
func _adopt_model(_model: Node3D) -> void:
	pass


func _build_placeholder() -> void:
	var dark := StandardMaterial3D.new()
	dark.albedo_color = dark_color
	dark.metallic = 0.7
	dark.roughness = 0.3
	var column := CylinderMesh.new()
	column.radial_segments = 6
	column.rings = 1
	column.top_radius = 0.14
	column.bottom_radius = 0.2
	column.height = anchor_height - 0.2
	column.material = dark
	_add_mesh(column, Vector3(0.0, column.height * 0.5, 0.0))
	# Glowing hex cap the orb floats over, and a glowing ring at the foot.
	var cap := CylinderMesh.new()
	cap.radial_segments = 6
	cap.rings = 1
	cap.top_radius = 0.17
	cap.bottom_radius = 0.17
	cap.height = 0.025
	cap.material = _new_glow_material()
	_add_mesh(cap, Vector3(0.0, column.height, 0.0))
	var foot := TorusMesh.new()
	foot.inner_radius = 0.22
	foot.outer_radius = 0.24
	foot.rings = 6
	foot.ring_segments = 6
	foot.material = _new_glow_material()
	_add_mesh(foot, Vector3(0.0, 0.01, 0.0))


func _add_mesh(mesh: Mesh, pos: Vector3, parent: Node3D = self) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	parent.add_child(mi)
	return mi


func _new_glow_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = GLOW_SHADER
	_glow_mats.append(m)
	return m


## Replaces glow_* materials found anywhere under this node with the glow shader.
func _add_glow_materials() -> void:
	var stack: Array[Node] = [self]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var m := mi.get_active_material(i)
			if m and m.resource_name.to_lower().begins_with("glow_"):
				mi.set_surface_override_material(i, _new_glow_material())


func _set_glow(color: Color, intensity: float, time := 0.5) -> void:
	for m in _glow_mats:
		if m in _glow_skip:
			continue
		if time <= 0.0:
			m.set_shader_parameter("glow_color", color)
			m.set_shader_parameter("intensity", intensity)
		else:
			var t := create_tween().set_parallel()
			t.tween_property(m, "shader_parameter/glow_color", color, time)
			t.tween_property(m, "shader_parameter/intensity", intensity, time)


## Brief bright flash of the glow, e.g. when an orb rematerializes or docks.
func flash(strength := 2.5, time := 0.5) -> void:
	for m in _glow_mats:
		if m in _glow_skip:
			continue
		var base: float = m.get_shader_parameter("intensity")
		var t := create_tween()
		t.tween_property(m, "shader_parameter/intensity", strength, 0.06)
		t.tween_property(m, "shader_parameter/intensity", base, time)
