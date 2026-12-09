class_name HexWall
extends MeshInstance3D
## The glass enclosure, generated at startup: a geodesic dome (hexagons plus a few pentagons, as
## a sphere can't be tiled by hexagons alone) or a cylinder of hexagons.
## Every pane is real geometry: a solid frame (surface 1, hex_frame.gdshader) around a sheet of
## glass (surface 0, hex_glass.gdshader). Each pane stores its own center and random values, so
## the shaders can light up individual panes and fly them outward one by one (shatter) or back
## into place (heal).

enum Shape { DOME, CYLINDER }

@export var shape := Shape.DOME
## Dome: sphere radius (dome height = radius). Cylinder: ring radius.
@export var radius := 5.5
## Cylinder only.
@export var height := 6.0
## Approximate pane circumradius in meters. Adjusted so panes fit the shape evenly.
@export var cell_size := 0.35
## FRAMED: metal frame around each glass sheet. SLAB: thick glass panes with bright edges, no frame.
enum PaneStyle { FRAMED, SLAB }
@export var pane_style := PaneStyle.FRAMED
## SLAB only: glass thickness in meters.
@export var slab_depth := 0.03
@export_group("Pane frame")
## Width of each pane's frame, in meters.
@export var frame_width := 0.04
## Depth of the frame (how thick the wall is), in meters.
@export var frame_depth := 0.05
## Gap between neighboring frames, in meters.
@export var pane_gap := 0.008
@export_group("Animation")
@export var shatter_time := 2.4
@export var heal_time := 1.6
@export var random_seed := 2380

const GLASS_SHADER := preload("res://scripts/hex_glass.gdshader")
const FRAME_SHADER := preload("res://scripts/hex_frame.gdshader")

var shattered := false
var glass_mat: ShaderMaterial
var frame_mat: ShaderMaterial
var _tween: Tween
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = random_seed
	_glass = SurfaceTool.new()
	_glass.begin(Mesh.PRIMITIVE_TRIANGLES)
	_frame = SurfaceTool.new()
	_frame.begin(Mesh.PRIMITIVE_TRIANGLES)
	if shape == Shape.DOME:
		_build_dome()
	else:
		_build_cylinder()
	var m := _glass.commit()
	if pane_style == PaneStyle.FRAMED:
		_frame.index()
		_frame.commit(m)
	mesh = m
	glass_mat = ShaderMaterial.new()
	glass_mat.shader = GLASS_SHADER
	frame_mat = ShaderMaterial.new()
	frame_mat.shader = FRAME_SHADER
	set_surface_override_material(0, glass_mat)
	if m.get_surface_count() > 1:
		set_surface_override_material(1, frame_mat)
	_param("wall_radius", radius)
	_param("dome", 1.0 if shape == Shape.DOME else 0.0)
	_param("shatter_t", 0.0)
	_param("seal_flash", 0.0)
	_param("proximity", 0.0)
	_param("crack_enable", 1.0)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Flying shards leave the mesh's bounds; don't let them get culled.
	extra_cull_margin = 12.0


## Horizontal distance from the center to the glass at world height `y`.
func radius_at(y: float) -> float:
	if shape == Shape.CYLINDER:
		return radius
	var h := y - global_position.y
	return sqrt(maxf(radius * radius - h * h, 0.0))


## Point on the glass in the horizontal direction `dir` (XZ) at world height `y`.
func point_toward(dir: Vector2, y: float) -> Vector3:
	var d := dir.normalized() if dir.length() > 0.001 else Vector2(0.0, 1.0)
	var r := radius_at(y)
	return global_position + Vector3(d.x * r, y - global_position.y, d.y * r)


## How far the energy wave travels to cover the floor and the whole wall:
## across the floor to the base, then up the glass.
func wave_end() -> float:
	return radius * (1.0 + PI * 0.5) if shape == Shape.DOME else radius + height


## 0..1: how close the viewer is to breaking the wall. Grows cracks near `head`.
func set_proximity(p: float, head: Vector3) -> void:
	_param("proximity", p)
	_param("head_pos", head)


## Whether cracks show at all (off in the blank room).
func set_cracks_enabled(on: bool) -> void:
	_param("crack_enable", 1.0 if on else 0.0)


## Breaks the wall outward from world point `impact` (a point on the glass).
func shatter(impact: Vector3) -> void:
	shattered = true
	visible = true
	_param("impact_pos", to_local(impact))
	await _run(1.0, shatter_time, Tween.EASE_IN)
	if shattered:
		visible = false


## Pulls every shard back in, in reverse order, then flashes the seams.
func heal() -> void:
	shattered = false
	visible = true
	await _run(0.0, heal_time, Tween.EASE_OUT)
	var t := create_tween()
	t.tween_method(func(v): _param("seal_flash", v), 0.0, 1.0, 0.06)
	t.tween_method(func(v): _param("seal_flash", v), 1.0, 0.0, 0.7)


## Snaps back to intact with no animation.
func reset_intact() -> void:
	if _tween:
		_tween.kill()
	shattered = false
	visible = true
	_param("shatter_t", 0.0)


## Sets a shader parameter on both the glass and the frame.
func _param(pname: StringName, value: Variant) -> void:
	glass_mat.set_shader_parameter(pname, value)
	frame_mat.set_shader_parameter(pname, value)


func _run(to: float, time: float, ease_type: Tween.EaseType) -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween()
	var from: float = glass_mat.get_shader_parameter("shatter_t")
	_tween.tween_method(func(v): _param("shatter_t", v), from, to, time) \
		.set_trans(Tween.TRANS_SINE).set_ease(ease_type)
	await _tween.finished


# --- Mesh ---------------------------------------------------------------------------------------
# Every pane: a glass fan (center, corner i, corner i+1) inset inside a frame ring with depth.
# Per vertex, on both surfaces:
#   UV2      pane center: (azimuth, elevation) on the dome, (azimuth, height) on the cylinder.
#   COLOR    r, g: random per pane.
# Glass only:
#   UV       (0,0) at the center, (1,0) and (0,1) at the corners: UV.x + UV.y is 0 at the center
#            and 1 at the frame. Slab side walls use (1,1).

var _glass: SurfaceTool
var _frame: SurfaceTool


func _pane(center: Vector3, corners: Array[Vector3], info: Vector2) -> void:
	var col := Color(_rng.randf(), _rng.randf(), 0.0, 1.0)
	var n := corners.size()
	var normal := center.normalized() if shape == Shape.DOME else Vector3(center.x, 0.0, center.z).normalized()
	if pane_style == PaneStyle.SLAB:
		_slab(center, corners, normal, info, col)
		return
	var outer: Array[Vector3] = []
	var inner: Array[Vector3] = []
	for c in corners:
		var d := c - center
		var l := maxf(d.length(), 0.001)
		outer.append(center + d * maxf(1.0 - pane_gap / l, 0.0))
		inner.append(center + d * maxf(1.0 - (pane_gap + frame_width) / l, 0.0))
	for i in n:
		var k := (i + 1) % n
		_vert(_glass, center, normal, Vector2(0.0, 0.0), info, col)
		_vert(_glass, inner[i], normal, Vector2(1.0, 0.0), info, col)
		_vert(_glass, inner[k], normal, Vector2(0.0, 1.0), info, col)

	# Frame: front face (inside the room), back face, outer and inner walls.
	var half := normal * (frame_depth * 0.5)
	for i in n:
		var k := (i + 1) % n
		var side := ((outer[i] + outer[k]) * 0.5 - center).normalized()
		_quad(outer[i] - half, outer[k] - half, inner[k] - half, inner[i] - half, -normal, info, col)
		_quad(outer[i] + half, inner[i] + half, inner[k] + half, outer[k] + half, normal, info, col)
		_quad(outer[i] - half, outer[i] + half, outer[k] + half, outer[k] - half, side, info, col)
		_quad(inner[i] - half, inner[k] - half, inner[k] + half, inner[i] + half, -side, info, col)


## A thick glass pane: inner and outer faces plus side walls, all on the glass surface.
func _slab(center: Vector3, corners: Array[Vector3], normal: Vector3, info: Vector2, col: Color) -> void:
	var n := corners.size()
	var edge: Array[Vector3] = []
	for c in corners:
		var d := c - center
		edge.append(center + d * maxf(1.0 - pane_gap / maxf(d.length(), 0.001), 0.0))
	var half := normal * (slab_depth * 0.5)
	for face in [-1.0, 1.0]:
		var o: Vector3 = half * face
		for i in n:
			var k := (i + 1) % n
			_vert(_glass, center + o, normal, Vector2(0.0, 0.0), info, col)
			_vert(_glass, edge[i] + o, normal, Vector2(1.0, 0.0), info, col)
			_vert(_glass, edge[k] + o, normal, Vector2(0.0, 1.0), info, col)
	for i in n:
		var k := (i + 1) % n
		var side := ((edge[i] + edge[k]) * 0.5 - center).normalized()
		for p in [edge[i] - half, edge[i] + half, edge[k] + half, edge[i] - half, edge[k] + half, edge[k] - half]:
			_vert(_glass, p, side, Vector2(1.0, 1.0), info, col)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3, info: Vector2, col: Color) -> void:
	for p in [a, b, c, a, c, d]:
		_vert(_frame, p, normal, Vector2.ZERO, info, col)


func _vert(st: SurfaceTool, p: Vector3, normal: Vector3, uv: Vector2, info: Vector2, col: Color) -> void:
	st.set_normal(normal)
	st.set_color(col)
	st.set_uv(uv)
	st.set_uv2(info)
	st.add_vertex(p)


## Goldberg polyhedron: the dual of a subdivided icosahedron. Each vertex of the subdivided
## icosahedron becomes a pane; its corners are the centers of the triangles around it.
func _build_dome() -> void:
	var phi := (1.0 + sqrt(5.0)) * 0.5
	var ico: Array[Vector3] = [
		Vector3(-1, phi, 0), Vector3(1, phi, 0), Vector3(-1, -phi, 0), Vector3(1, -phi, 0),
		Vector3(0, -1, phi), Vector3(0, 1, phi), Vector3(0, -1, -phi), Vector3(0, 1, -phi),
		Vector3(phi, 0, -1), Vector3(phi, 0, 1), Vector3(-phi, 0, -1), Vector3(-phi, 0, 1)]
	var faces := [
		[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11],
		[1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
		[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9],
		[4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
	# Turn the icosahedron so one vertex points straight up: a pentagon crowns the dome.
	var up := Quaternion(ico[0].normalized(), Vector3.UP)
	for i in ico.size():
		ico[i] = up * ico[i].normalized()

	# Subdivide each face into freq^2 triangles on the unit sphere, sharing vertices.
	var pane_width := sqrt(3.0) * cell_size
	var freq := maxi(2, roundi(1.0515 * radius / pane_width))
	var verts: Array[Vector3] = []
	var index := {}
	var tris: Array[PackedInt32Array] = []
	for f in faces:
		var a: Vector3 = ico[f[0]]
		var b: Vector3 = ico[f[1]]
		var c: Vector3 = ico[f[2]]
		var grid := {}
		for i in freq + 1:
			for j in freq + 1 - i:
				var p := (a + (b - a) * (float(i) / freq) + (c - a) * (float(j) / freq)).normalized()
				var key := Vector3i((p * 10000.0).round())
				if not index.has(key):
					index[key] = verts.size()
					verts.append(p)
				grid[Vector2i(i, j)] = index[key]
		for i in freq:
			for j in freq - i:
				tris.append(PackedInt32Array([grid[Vector2i(i, j)], grid[Vector2i(i + 1, j)], grid[Vector2i(i, j + 1)]]))
				if i + j < freq - 1:
					tris.append(PackedInt32Array([grid[Vector2i(i + 1, j)], grid[Vector2i(i + 1, j + 1)], grid[Vector2i(i, j + 1)]]))

	# Triangles around each vertex, and each triangle's center (a pane corner).
	var around: Array = []
	around.resize(verts.size())
	for i in verts.size():
		around[i] = []
	var tri_center: Array[Vector3] = []
	for t in tris.size():
		var tri := tris[t]
		tri_center.append(((verts[tri[0]] + verts[tri[1]] + verts[tri[2]]) / 3.0).normalized())
		for v in tri:
			around[v].append(t)

	for v in verts.size():
		var dir := verts[v]
		if dir.y < -0.02:
			continue  # lower hemisphere: under the floor
		var t1 := Vector3.UP.cross(dir)
		if t1.length() < 0.01:
			t1 = Vector3.RIGHT
		t1 = t1.normalized()
		var t2 := dir.cross(t1)
		var ring: Array = around[v].map(func(t): return tri_center[t])
		ring.sort_custom(func(p, q): return atan2(p.dot(t2), p.dot(t1)) < atan2(q.dot(t2), q.dot(t1)))
		var corners: Array[Vector3] = []
		for p in ring:
			var q: Vector3 = p * radius
			q.y = maxf(q.y, 0.0)  # flatten panes that dip below the floor
			corners.append(q)
		var center := dir * radius
		center.y = maxf(center.y, 0.0)
		var info := Vector2(atan2(dir.z, dir.x), asin(clampf(dir.y, -1.0, 1.0)))
		_pane(center, corners, info)


## Pointy-top hex grid on the unrolled cylinder (arc length s, height y), wrapped back onto it.
func _build_cylinder() -> void:
	var w := sqrt(3.0) * cell_size
	var cols := maxi(6, roundi(TAU * radius / w))
	w = TAU * radius / cols
	var size := w / sqrt(3.0)
	var row_h := 1.5 * size
	var rows := int(ceil(height / row_h)) + 1
	var offsets: Array[Vector2] = []
	for i in 6:
		var a := deg_to_rad(60.0 * i - 30.0)
		offsets.append(Vector2(cos(a), sin(a)) * size)
	for r in rows:
		var cy := r * row_h
		if cy - size > height:
			continue
		var shift := w * 0.5 if r % 2 == 1 else 0.0
		for c in cols:
			var cs := c * w + shift
			var center_y := clampf(cy, 0.0, height)
			var corners: Array[Vector3] = []
			for o in offsets:
				corners.append(_wrap(cs + o.x, clampf(cy + o.y, 0.0, height)))
			_pane(_wrap(cs, center_y), corners, Vector2(cs / radius, center_y))


func _wrap(s: float, y: float) -> Vector3:
	var a := s / radius
	return Vector3(cos(a) * radius, y, sin(a) * radius)
