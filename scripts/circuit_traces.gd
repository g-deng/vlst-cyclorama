class_name CircuitTraces
extends MeshInstance3D
## Circuit-board traces on the floor: many single traces leave the terminal and the pedestals and
## run outward, turning only in 45 degree steps and steering around each other on a grid, each
## starting at a square pad and ending at a via (a small ring). Generated at startup as flat
## ribbons that follow the dais, its ramp and the floor. Each ribbon stores its length along the
## trace, so the energy wave flows outward through them (branch_wires.gdshader).
## Change `random_seed` for a new layout.

const SHADER := preload("res://scripts/branch_wires.gdshader")
const DIRS := [Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1),
	Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1)]

@export var random_seed := 3
## Traces leaving the terminal, and leaving each pedestal.
@export var terminal_traces := 36
@export var pedestal_traces := 6
@export var terminal_radius := 0.55
@export var pedestal_radius := 0.27
## Pedestal positions on the floor (x, z), matching the scene.
@export var pedestals: Array[Vector2] = [Vector2(0.779, 0.45), Vector2(-0.779, 0.45), Vector2(0.0, -0.9)]
## Traces stop between these distances from the center.
@export var min_end_radius := 3.4
@export var max_end_radius := 5.2
@export var trace_width := 0.02
## Routing grid cell and how many empty cells to keep between traces.
@export var grid := 0.05
@export var clearance := 1
## Chance per step of an extra 45 degree jog once a straight run is long enough.
@export var jog := 0.08
@export var via_radius := 0.035
@export var pad_size := 0.022
@export_group("Floor shape")
@export var dais_radius := 1.5
@export var dais_height := 0.15
@export var ramp_width := 0.6
## Height above the floor, to avoid z-fighting.
@export var lift := 0.004

var _st: SurfaceTool
var _rng := RandomNumberGenerator.new()
var _occ := {}


func _ready() -> void:
	_rng.seed = random_seed
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_layout()
	_st.index()
	mesh = _st.commit()
	var m := ShaderMaterial.new()
	m.shader = SHADER
	material_override = m
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _layout() -> void:
	_block_disc(Vector2.ZERO, terminal_radius - 0.1)
	for p in pedestals:
		_block_disc(p, pedestal_radius - 0.03)
	var starts: Array = []
	for i in terminal_traces:
		var a := TAU * i / terminal_traces
		starts.append([Vector2(cos(a), sin(a)) * terminal_radius, a])
	for p in pedestals:
		for i in pedestal_traces:
			var a := TAU * i / pedestal_traces + 0.3
			var out := p.angle()
			starts.append([p + Vector2(cos(a), sin(a)) * pedestal_radius, out + (a - out) * 0.3])
	_shuffle(starts)
	for s in starts:
		var end_r := _rng.randf_range(min_end_radius, max_end_radius)
		var res := _route(s[0], _dir_toward(s[1]), end_r, _rng.randi_range(4, 12))
		var pts: PackedVector2Array = res[0]
		if pts.size() < 2 or res[1] < 4:
			continue
		var s0: float = pts[0].length()
		var lens := _trace(pts, s0)
		_pad(pts[0], pts[1] - pts[0], s0)
		_via(pts[pts.size() - 1], lens)


func _shuffle(a: Array) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var t = a[i]
		a[i] = a[j]
		a[j] = t


func _dir_toward(angle: float) -> int:
	return posmod(roundi(angle / (PI / 4.0)), 8)


func _key(p: Vector2) -> Vector2i:
	return Vector2i(roundi(p.x / grid), roundi(p.y / grid))


func _block_disc(c: Vector2, r: float) -> void:
	var n := int(r / grid) + 1
	var k0 := _key(c)
	for dx in range(-n, n + 1):
		for dy in range(-n, n + 1):
			if (dx * dx + dy * dy) * grid * grid <= r * r:
				_occ[k0 + Vector2i(dx, dy)] = true


func _free(k: Vector2i, own: Array) -> bool:
	for dx in range(-clearance, clearance + 1):
		for dy in range(-clearance, clearance + 1):
			var kk := k + Vector2i(dx, dy)
			if _occ.has(kk) and not own.has(kk):
				return false
	return true


## Walks the grid outward from `start`. Returns [corner points, steps taken].
func _route(start: Vector2, d: int, end_r: float, min_run: int) -> Array:
	var k := _key(start)
	var pts := PackedVector2Array([Vector2(k) * grid])
	var own: Array[Vector2i] = [k]
	var run := 0
	var steps := 0
	while steps < 600:
		steps += 1
		var here := Vector2(k) * grid
		if here.length() > end_r:
			break
		var want := _dir_toward(here.angle())
		var options: Array[int] = [d]
		if run >= min_run:
			var diff := posmod(want - d, 8)
			if diff in [1, 2, 3]:
				options = [posmod(d + 1, 8), d]
			elif diff in [5, 6, 7]:
				options = [posmod(d - 1, 8), d]
			elif _rng.randf() < jog:
				options = [posmod(d + (1 if _rng.randf() < 0.5 else -1), 8), d]
		options.append(posmod(d + 1, 8))
		options.append(posmod(d - 1, 8))
		var moved := false
		for nd in options:
			var nk: Vector2i = k + DIRS[nd]
			if Vector2(nk).length() < Vector2(k).length() - 0.3:
				continue  # never head back inward
			if _free(nk, own.slice(-3)):
				if nd != d:
					pts.append(Vector2(k) * grid)
					run = 0
				d = nd
				k = nk
				run += 1
				own.append(k)
				moved = true
				break
		if not moved:
			break
	pts.append(Vector2(k) * grid)
	for kk in own:
		_occ[kk] = true
	return [pts, steps]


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


## One trace: mitered at its corners, subdivided so it follows the ramp.
## UV.x = distance from the center along the trace; UV.y = -1..1 across it. Returns end length.
func _trace(corners: PackedVector2Array, s0: float) -> float:
	var pts := PackedVector2Array([corners[0]])
	for i in range(1, corners.size()):
		var a := corners[i - 1]
		var b := corners[i]
		var n := maxi(1, ceili(a.distance_to(b) / 0.1))
		for j in range(1, n + 1):
			pts.append(a.lerp(b, float(j) / n))
	var lens := PackedFloat32Array([s0])
	for i in range(1, pts.size()):
		lens.append(lens[i - 1] + pts[i].distance_to(pts[i - 1]))
	var half := trace_width * 0.5
	var left: Array[Vector3] = []
	var right: Array[Vector3] = []
	for i in pts.size():
		var off: Vector2
		var ta := (pts[i] - pts[maxi(i - 1, 0)]).normalized() if i > 0 else Vector2.ZERO
		var tb := (pts[mini(i + 1, pts.size() - 1)] - pts[i]).normalized() if i < pts.size() - 1 else Vector2.ZERO
		if ta == Vector2.ZERO:
			ta = tb
		if tb == Vector2.ZERO:
			tb = ta
		var na := Vector2(-ta.y, ta.x)
		var nb := Vector2(-tb.y, tb.x)
		var nm := (na + nb).normalized()
		off = nm * (half / maxf(nm.dot(na), 0.3))
		left.append(_at(pts[i] + off))
		right.append(_at(pts[i] - off))
	for i in pts.size() - 1:
		_v(left[i], Vector2(lens[i], -1.0))
		_v(left[i + 1], Vector2(lens[i + 1], -1.0))
		_v(right[i + 1], Vector2(lens[i + 1], 1.0))
		_v(left[i], Vector2(lens[i], -1.0))
		_v(right[i + 1], Vector2(lens[i + 1], 1.0))
		_v(right[i], Vector2(lens[i], 1.0))
	return lens[lens.size() - 1]


## Square pad where a trace starts, turned to match it.
func _pad(p: Vector2, dir: Vector2, s: float) -> void:
	var u := dir.normalized() * pad_size
	var w := Vector2(-u.y, u.x)
	var c := [p - u - w, p + u - w, p + u + w, p - u + w]
	for idx in [0, 1, 2, 0, 2, 3]:
		_v(_at(c[idx]), Vector2(s, 0.0))


## Ring-shaped via where a trace ends.
func _via(p: Vector2, s: float) -> void:
	var segs := 14
	var r_in := via_radius - trace_width * 0.6
	for i in segs:
		var a0 := TAU * i / segs
		var a1 := TAU * (i + 1) / segs
		var d0 := Vector2(cos(a0), sin(a0))
		var d1 := Vector2(cos(a1), sin(a1))
		var o0 := _at(p + d0 * via_radius)
		var o1 := _at(p + d1 * via_radius)
		var i0 := _at(p + d0 * r_in)
		var i1 := _at(p + d1 * r_in)
		_v(i0, Vector2(s, -1.0)); _v(o0, Vector2(s, 1.0)); _v(o1, Vector2(s, 1.0))
		_v(i0, Vector2(s, -1.0)); _v(o1, Vector2(s, 1.0)); _v(i1, Vector2(s, -1.0))


func _v(p: Vector3, uv: Vector2) -> void:
	_st.set_normal(Vector3.UP)
	_st.set_uv(uv)
	_st.add_vertex(p)
