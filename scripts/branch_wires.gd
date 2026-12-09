class_name BranchWires
extends MeshInstance3D
## Glowing wires on the floor that branch as they run outward from the terminal, like roots or
## lightning. Generated at startup as flat ribbons that follow the dais, its ramp and the floor.
## Each ribbon stores its length along the wire from the terminal, so the energy wave flows
## outward through the branches (branch_wires.gdshader). Change `random_seed` for a new pattern.

const SHADER := preload("res://scripts/branch_wires.gdshader")

@export var random_seed := 5050
@export var trunks := 7
## Where wires start (just outside the terminal) and stop (just inside the glass), in meters.
@export var start_radius := 0.5
@export var end_radius := 5.3
@export var step := 0.07
@export var trunk_width := 0.04
@export var min_width := 0.008
## Chance per step that a wire forks.
@export var branch_chance := 0.05
@export var max_depth := 4
@export var max_wires := 220
## How much wires wander side to side, and how strongly they are pulled back outward.
@export var wander := 0.22
@export var straighten := 0.12
## Round nodes where wires fork and end, as a multiple of the wire width.
@export var node_size := 1.6
@export_group("Floor shape")
@export var dais_radius := 1.5
@export var dais_height := 0.15
@export var ramp_width := 0.6
## Height above the floor, to avoid z-fighting.
@export var lift := 0.004

var _st: SurfaceTool
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = random_seed
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_grow()
	_st.index()
	mesh = _st.commit()
	var m := ShaderMaterial.new()
	m.shader = SHADER
	material_override = m
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _grow() -> void:
	var queue: Array[Dictionary] = []
	var offset := _rng.randf() * TAU
	for i in trunks:
		var a := offset + TAU * i / trunks + _rng.randf_range(-0.2, 0.2)
		var p := Vector2(cos(a), sin(a)) * start_radius
		queue.append({pos = p, heading = a, width = trunk_width, depth = 0, s = start_radius})
	var count := 0
	while not queue.is_empty() and count < max_wires:
		var b: Dictionary = queue.pop_front()
		count += 1
		var pos: Vector2 = b.pos
		var heading: float = b.heading
		var width: float = b.width
		var depth: int = b.depth
		var s: float = b.s
		var pts := PackedVector2Array([pos])
		var lens := PackedFloat32Array([s])
		var widths := PackedFloat32Array([width])
		while pos.length() < end_radius:
			var radial := pos.angle()
			heading += _rng.randfn(0.0, wander)
			heading = lerp_angle(heading, radial, straighten)
			pos += Vector2(cos(heading), sin(heading)) * step
			s += step
			width = maxf(width * 0.997, min_width)
			pts.append(pos)
			lens.append(s)
			widths.append(width)
			var can_fork := depth < max_depth and width * 0.65 >= min_width and pos.length() > start_radius + 0.3
			if can_fork and _rng.randf() < branch_chance:
				var turn := _rng.randf_range(0.35, 0.8) * (1.0 if _rng.randf() < 0.5 else -1.0)
				queue.append({pos = pos, heading = heading + turn, width = width * 0.65, depth = depth + 1, s = s})
				_node(pos, s, width)
		_ribbon(pts, lens, widths)
		_node(pos, s, width)


func _height(p: Vector2) -> float:
	var r := p.length()
	var h := 0.0
	if r < dais_radius:
		h = dais_height
	elif r < dais_radius + ramp_width:
		h = dais_height * (1.0 - (r - dais_radius) / ramp_width)
	return h + lift


func _at(p: Vector2) -> Vector3:
	return Vector3(p.x, _height(p), p.y)


## One wire. UV.x = distance along the wire from the terminal; UV.y = -1..1 across it.
func _ribbon(pts: PackedVector2Array, lens: PackedFloat32Array, widths: PackedFloat32Array) -> void:
	if pts.size() < 2:
		return
	var left: Array[Vector3] = []
	var right: Array[Vector3] = []
	for i in pts.size():
		var t := pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]
		var perp := Vector2(-t.y, t.x).normalized() * widths[i] * 0.5
		left.append(_at(pts[i] + perp))
		right.append(_at(pts[i] - perp))
	for i in pts.size() - 1:
		var a := Vector2(lens[i], -1.0)
		var b := Vector2(lens[i + 1], -1.0)
		var c := Vector2(lens[i + 1], 1.0)
		var d := Vector2(lens[i], 1.0)
		_v(left[i], a); _v(left[i + 1], b); _v(right[i + 1], c)
		_v(left[i], a); _v(right[i + 1], c); _v(right[i], d)


## A round node where a wire forks or ends.
func _node(p: Vector2, s: float, width: float) -> void:
	var r := width * node_size
	var segs := 10
	for i in segs:
		var a0 := TAU * i / segs
		var a1 := TAU * (i + 1) / segs
		_v(_at(p), Vector2(s, 0.0))
		_v(_at(p + Vector2(cos(a0), sin(a0)) * r), Vector2(s, 1.0))
		_v(_at(p + Vector2(cos(a1), sin(a1)) * r), Vector2(s, 1.0))


func _v(p: Vector3, uv: Vector2) -> void:
	_st.set_normal(Vector3.UP)
	_st.set_uv(uv)
	_st.add_vertex(p)
