extends Node
## Runs the room. Watches where the viewer's head is and what the terminal holds.
##
## Zones (horizontal distance from the room center):
##   dais        d < dais_radius                    stepping here heals a broken wall
##   walkway     between                            nothing changes (stops flicker at a boundary)
##   shatter     d > wall radius at head height - shatter_distance: breaks the wall (scene loaded)
##
## Docking an orb: terminal spins up and fires its beam, an energy wave runs out across the floor
## in the scene's color, and the sky switches. Removing it drains the room back to blank.
## Room-wide glow is driven through global shader uniforms (see project settings > shader globals).

enum WallState { INTACT, SHATTERED, BUSY }

@export var scene_manager: Node
@export var wall: HexWall
@export var terminal: Terminal
@export var sfx: Sfx
@export var dais_radius := 1.5
## Distance from the wall at which it shatters.
@export var shatter_distance := 1.4
## Cracks start growing this many meters before the shatter point.
@export var warn_distance := 2.2
@export var wave_time := 2.0
@export var neutral_color := Color(0.45, 0.55, 0.75)
@export var idle_level := 0.25
@export var loaded_level := 0.7
@export var drained_level := 0.12
@export var rumble := true
@export var debug_print := false

const HANDS := [&"left_hand", &"right_hand"]
const SceneManagerScript := preload("res://scripts/scene_manager.gd")

var state := WallState.INTACT
var energy_radius := 0.0:
	set(v):
		energy_radius = v
		RenderingServer.global_shader_parameter_set(&"energy_radius", v)
var energy_level := 0.25:
	set(v):
		energy_level = v
		RenderingServer.global_shader_parameter_set(&"energy_level", v)
var energy_color := Color.WHITE:
	set(v):
		energy_color = v
		RenderingServer.global_shader_parameter_set(&"energy_color", v)
var beacon := 0.0:
	set(v):
		beacon = v
		RenderingServer.global_shader_parameter_set(&"room_beacon", v)

var _center := Vector2.ZERO
var _seq := 0  # bumps on every dock/undock, so a stale sequence stops after its next await
var _docking := false
var _energy_tween: Tween
var _rumble_near := XRToolsRumbleEvent.new()
var _rumble_hit := XRToolsRumbleEvent.new()


func _ready() -> void:
	_rumble_near.indefinite = true
	_rumble_near.magnitude = 0.0
	_rumble_hit.magnitude = 1.0
	_rumble_hit.duration_ms = 450
	_center = Vector2(wall.global_position.x, wall.global_position.z)
	RenderingServer.global_shader_parameter_set(&"room_center", wall.global_position)
	energy_color = neutral_color
	energy_level = idle_level
	energy_radius = 0.0
	beacon = 0.0
	wall.set_cracks_enabled(false)
	terminal.orb_placed.connect(_on_docked)
	terminal.orb_removed.connect(_on_undocked)


func _physics_process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var head := cam.global_position
	var flat := Vector2(head.x, head.z) - _center
	var d := flat.length()
	var loaded: bool = not scene_manager.is_blank()
	match state:
		WallState.INTACT:
			var shatter_r := wall.radius_at(head.y) - shatter_distance
			var prox := 0.0
			if loaded and not _docking:
				prox = clampf(inverse_lerp(shatter_r - warn_distance, shatter_r, d), 0.0, 1.0)
			wall.set_proximity(prox, head)
			var wall_point := wall.point_toward(flat, head.y)
			if sfx:
				sfx.set_creak(prox * prox, wall_point)
			_rumble_proximity(prox)
			if loaded and not _docking and d > shatter_r:
				_shatter(head, flat)
		WallState.SHATTERED:
			if d < dais_radius:
				_heal()


func _shatter(head: Vector3, flat: Vector2) -> void:
	state = WallState.BUSY
	_rumble_proximity(0.0)
	if sfx:
		sfx.set_creak(0.0, head)
		sfx.play(&"shatter", head)
	var rm := _rumble_manager()
	if rm:
		rm.add(&"wall_hit", _rumble_hit, HANDS)
	if debug_print:
		print("[RoomDirector] shatter")
	wall.shatter(wall.point_toward(flat, head.y))
	_tween_energy(energy_radius, drained_level, energy_color, 0.8)
	beacon = 1.0
	await scene_manager.set_phase(SceneManagerScript.Phase.MODELED, 0.08, energy_color.lightened(0.6))
	if state == WallState.BUSY:
		state = WallState.SHATTERED


func _heal() -> void:
	state = WallState.BUSY
	beacon = 0.0
	if sfx:
		sfx.play(&"heal")
	if debug_print:
		print("[RoomDirector] heal")
	# Wave runs from the dais out to the wall while the shards fly home.
	energy_radius = 0.0
	_tween_energy(wall.wave_end() + 0.5, loaded_level, energy_color, wall.heal_time)
	await wall.heal()
	await scene_manager.set_phase(SceneManagerScript.Phase.PROJECTED, 0.08, energy_color.lightened(0.6))
	if state == WallState.BUSY:
		state = WallState.INTACT


func _on_docked(orb: CycloramaOrb) -> void:
	if orb == null or orb.target == null:
		return
	_seq += 1
	var my := _seq
	_docking = true
	var def := orb.target
	if sfx:
		sfx.play(&"dock", terminal)
		sfx.play(&"ring_spin", terminal)
	await terminal.lock(def.color)
	if my != _seq:
		return
	if sfx:
		sfx.play(&"beam", terminal)
		sfx.play(&"wave")
	energy_radius = 0.0
	_tween_energy(wall.wave_end() + 0.5, 1.0, def.color, wave_time)
	await get_tree().create_timer(wave_time * 0.75).timeout
	if my != _seq:
		return
	await scene_manager.go_to(def, 0.2, def.color.lightened(0.5))
	if my != _seq:
		return
	if sfx:
		sfx.set_ambient(def.ambient)
	wall.set_cracks_enabled(true)
	_tween_energy(energy_radius, loaded_level, def.color, 0.8)
	_docking = false


func _on_undocked(_orb: CycloramaOrb) -> void:
	_seq += 1
	var my := _seq
	_docking = true
	terminal.unlock()
	if sfx:
		sfx.play(&"undock", terminal)
		sfx.set_ambient(null)
	wall.set_cracks_enabled(false)
	if state != WallState.INTACT:
		wall.reset_intact()
		beacon = 0.0
		state = WallState.INTACT
	_tween_energy(0.0, idle_level, neutral_color, 1.0)
	await scene_manager.go_to(null, 0.3, Color.BLACK)
	if my == _seq:
		_docking = false


func _tween_energy(radius: float, level: float, color: Color, time: float) -> void:
	if _energy_tween:
		_energy_tween.kill()
	_energy_tween = create_tween().set_parallel()
	_energy_tween.tween_property(self, "energy_radius", radius, time).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
	_energy_tween.tween_property(self, "energy_level", level, time)
	_energy_tween.tween_property(self, "energy_color", color, time * 0.5)


func _rumble_proximity(p: float) -> void:
	var rm := _rumble_manager()
	if rm == null:
		return
	if p < 0.05:
		if _rumble_near.magnitude > 0.0:
			_rumble_near.magnitude = 0.0
			rm.clear(&"wall_near", HANDS)
		return
	var first := _rumble_near.magnitude <= 0.0
	_rumble_near.magnitude = 0.15 + 0.5 * p * p
	if first:
		rm.add(&"wall_near", _rumble_near, HANDS)


## XR Tools' rumble autoload, or null if rumble is off or the autoload is missing.
func _rumble_manager() -> Node:
	if not rumble:
		return null
	var xr := XRServer.primary_interface
	if xr == null or not xr.is_initialized():
		return null  # desktop / simulator: no controllers to rumble
	return get_node_or_null(^"/root/XRToolsRumbleManager")
