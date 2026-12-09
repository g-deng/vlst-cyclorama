class_name SceneDef
extends Resource
## One "wallpaper" state. Leave `sky` empty for the blank starting room.
## Each scene has two phases: PROJECTED (wall intact) and MODELED (after the wall shatters).

@export var id: StringName
## Signature color: the orb's glow, the pedestal it sits on, the energy wave and the wall tint.
@export var color := Color(0.6, 0.8, 1.0)
## Panorama for the projected phase: objects are baked into the image.
@export var sky: Texture2D
## Yaw/pitch/roll correction in degrees, from your Blender-to-Godot calibration test.
@export var sky_rotation_deg := Vector3.ZERO
## Looping ambience while this scene is loaded. Optional. Use .ogg or .mp3.
@export var ambient: AudioStream
@export_group("Modeled phase")
## Same panorama rendered WITHOUT the objects that become 3D. Empty = reuse `sky`.
@export var sky_modeled: Texture2D
## Node names (from SceneManager.models) shown only in the modeled phase.
## Particle nodes go here too, so they only appear once the wall is gone.
@export var models: Array[StringName] = []
@export_group("Lighting")
## Copy from the Blender sun, converted to Godot axes.
@export var sun_rotation_deg := Vector3(-45.0, 0.0, 0.0)
@export var sun_color := Color.WHITE
@export var sun_energy := 1.0
@export var ambient_energy := 1.0
