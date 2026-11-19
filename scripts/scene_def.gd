class_name SceneDef
extends Resource
## One "wallpaper" state. Leave `sky` empty for the blank starting room.

@export var id: StringName
@export var sky: Texture2D
## Yaw/pitch/roll correction in degrees, from your Blender-to-Godot calibration test.
@export var sky_rotation_deg := Vector3.ZERO
@export var show_asteroid := false
@export var show_tree := false
## Copy from the Blender sun, converted to Godot axes.
@export var sun_rotation_deg := Vector3(-45.0, 0.0, 0.0)
@export var sun_color := Color.WHITE
@export var sun_energy := 1.0
@export var ambient_energy := 1.0
