extends Node3D
## Room floor and raised dais.
##
## Placeholder (default): a floor disc and a raised dais whose edge is a ramp, both with the
## floor wire shader, plus collision so the player can walk up the ramp.
##
## Your model: set `room_model` to the room shell you imported (instanced in the scene) and turn
## off `build_placeholder`. In it, materials named floor_* get the floor wire shader and glow_*
## materials follow the room's energy wave. Give your floor its own collision in Godot
## (e.g. Mesh > Create Trimesh Static Body).

const FLOOR_SHADER := preload("res://scripts/floor_wires.gdshader")
const GLOW_SHADER := preload("res://scripts/energy_glow.gdshader")
const BRANCH_WIRES := preload("res://scripts/branch_wires.gd")
const CIRCUIT_TRACES := preload("res://scripts/circuit_traces.gd")

@export var room_model: Node3D
@export var build_placeholder := true
@export var room_radius := 5.5
@export var dais_radius := 1.5
@export var dais_height := 0.15
@export var ramp_width := 0.6
## Floor wiring, built at startup: CIRCUIT = circuit-board traces (circuit_traces.gd),
## BRANCHING = root-like wires (branch_wires.gd). To tune it in the editor, add a CircuitTraces
## or BranchWires node yourself and turn build_wires off.
enum WireStyle { CIRCUIT, BRANCHING }
@export var build_wires := true
@export var wire_style := WireStyle.CIRCUIT

var floor_material: ShaderMaterial


func _ready() -> void:
	floor_material = ShaderMaterial.new()
	floor_material.shader = FLOOR_SHADER
	floor_material.set_shader_parameter("dais_radius", dais_radius)
	floor_material.set_shader_parameter("room_radius", room_radius)
	if build_placeholder:
		_build_placeholder()
	if build_wires:
		var wires: MeshInstance3D = CIRCUIT_TRACES.new() if wire_style == WireStyle.CIRCUIT else BRANCH_WIRES.new()
		wires.name = "Wires"
		wires.dais_radius = dais_radius
		wires.dais_height = dais_height
		wires.ramp_width = ramp_width
		if wire_style == WireStyle.BRANCHING:
			wires.end_radius = room_radius - 0.2
		else:
			wires.max_end_radius = room_radius - 0.3
		add_child(wires)
	if room_model:
		_apply_materials(room_model)


func _build_placeholder() -> void:
	var disc := CylinderMesh.new()
	disc.top_radius = room_radius
	disc.bottom_radius = room_radius
	disc.height = 0.02
	disc.radial_segments = 96
	disc.rings = 1
	disc.material = floor_material
	var floor_mi := MeshInstance3D.new()
	floor_mi.name = "FloorDisc"
	floor_mi.mesh = disc
	floor_mi.position.y = -0.008
	add_child(floor_mi)

	# A frustum: flat top of dais_radius, sloping down to dais_radius + ramp_width.
	var dais := CylinderMesh.new()
	dais.top_radius = dais_radius
	dais.bottom_radius = dais_radius + ramp_width
	dais.height = dais_height
	dais.radial_segments = 96
	dais.rings = 1
	dais.material = floor_material
	var body := StaticBody3D.new()
	body.name = "Dais"
	body.position.y = dais_height * 0.5
	add_child(body)
	var dais_mi := MeshInstance3D.new()
	dais_mi.mesh = dais
	body.add_child(dais_mi)
	var shape := CollisionShape3D.new()
	shape.shape = dais.create_convex_shape()
	body.add_child(shape)


func _apply_materials(root: Node) -> void:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var m := mi.get_active_material(i)
			if m == null:
				continue
			var mname := m.resource_name.to_lower()
			if mname.begins_with("floor_"):
				mi.set_surface_override_material(i, floor_material)
			elif mname.begins_with("glow_"):
				var g := ShaderMaterial.new()
				g.shader = GLOW_SHADER
				g.set_shader_parameter("use_room_energy", 1.0)
				mi.set_surface_override_material(i, g)
