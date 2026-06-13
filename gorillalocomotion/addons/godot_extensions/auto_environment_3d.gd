@tool
## AutoEnvironment3D
## Add this node to any 3D scene to instantly get a fully lit environment.
## All child nodes it creates are editable — tweak to your liking.
## In-editor: runs setup automatically when added to the scene tree.
## At runtime: does nothing (editor-only setup).
extends Node3D

## Preset lighting styles
enum LightingPreset {
	OUTDOOR_DAY,     ## Sun + sky + ambient
	INDOOR_STUDIO,   ## Three-point lighting (key/fill/back)
	NIGHT,           ## Dark sky, cool moonlight
	DRAMATIC,        ## Single hard directional light, dark sky
}

@export var preset: LightingPreset = LightingPreset.OUTDOOR_DAY:
	set(v):
		preset = v
		if Engine.is_editor_hint() and is_inside_tree():
			_rebuild()

@export var sun_intensity: float = 1.0:
	set(v):
		sun_intensity = v
		_update_sun_intensity()

@export var ambient_intensity: float = 0.3:
	set(v):
		ambient_intensity = v
		_update_ambient()

# Node references
var _world_env: WorldEnvironment
var _sun: DirectionalLight3D
var _fill: DirectionalLight3D  # used by studio preset
var _back: DirectionalLight3D  # used by studio preset

func _enter_tree() -> void:
	if Engine.is_editor_hint():
		_rebuild()

func _rebuild() -> void:
	_clear_children()
	match preset:
		LightingPreset.OUTDOOR_DAY:
			_setup_outdoor_day()
		LightingPreset.INDOOR_STUDIO:
			_setup_studio()
		LightingPreset.NIGHT:
			_setup_night()
		LightingPreset.DRAMATIC:
			_setup_dramatic()

func _clear_children() -> void:
	for child in get_children():
		child.queue_free()
	_world_env = null
	_sun = null
	_fill = null
	_back = null

# ── Presets ───────────────────────────────────────────────────────────────────

func _setup_outdoor_day() -> void:
	# Sky
	_world_env = WorldEnvironment.new()
	_world_env.name = "WorldEnvironment"
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color      = Color(0.38, 0.60, 0.95)
	sky_mat.sky_horizon_color  = Color(0.85, 0.90, 1.00)
	sky_mat.ground_bottom_color = Color(0.20, 0.17, 0.14)
	sky_mat.ground_horizon_color = Color(0.65, 0.60, 0.52)
	sky_mat.sun_angle_max = 30.0
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = ambient_intensity
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.4
	_world_env.environment = env
	add_child(_world_env)
	_world_env.owner = get_tree().edited_scene_root if Engine.is_editor_hint() else owner

	# Sun
	_sun = DirectionalLight3D.new()
	_sun.name = "SunLight"
	_sun.light_color = Color(1.00, 0.95, 0.85)
	_sun.light_energy = sun_intensity * 2.0
	_sun.shadow_enabled = true
	_sun.rotation_degrees = Vector3(-45, -30, 0)
	add_child(_sun)
	_sun.owner = get_tree().edited_scene_root if Engine.is_editor_hint() else owner

func _setup_studio() -> void:
	# Neutral grey environment
	_world_env = WorldEnvironment.new()
	_world_env.name = "WorldEnvironment"
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.15, 0.15, 0.15)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = ambient_intensity
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_world_env.environment = env
	add_child(_world_env)
	_world_env.owner = get_tree().edited_scene_root if Engine.is_editor_hint() else owner

	# Key light (main)
	_sun = DirectionalLight3D.new()
	_sun.name = "KeyLight"
	_sun.light_color = Color(1.0, 0.98, 0.95)
	_sun.light_energy = sun_intensity * 3.0
	_sun.shadow_enabled = true
	_sun.rotation_degrees = Vector3(-45, -45, 0)
	add_child(_sun)
	_sun.owner = get_tree().edited_scene_root if Engine.is_editor_hint() else owner

	# Fill light (softer, opposite side)
	_fill = DirectionalLight3D.new()
	_fill.name = "FillLight"
	_fill.light_color = Color(0.8, 0.85, 1.0)
	_fill.light_energy = sun_intensity * 1.0
	_fill.shadow_enabled = false
	_fill.rotation_degrees = Vector3(-30, 135, 0)
	add_child(_fill)
	_fill.owner = get_tree().edited_scene_root if Engine.is_editor_hint() else owner

	# Back/rim light
	_back = DirectionalLight3D.new()
	_back.name = "BackLight"
	_back.light_color = Color(1.0, 0.95, 0.8)
	_back.light_energy = sun_intensity * 1.5
	_back.shadow_enabled = false
	_back.rotation_degrees = Vector3(-20, -160, 0)
	add_child(_back)
	_back.owner = get_tree().edited_scene_root if Engine.is_editor_hint() else owner

func _setup_night() -> void:
	_world_env = WorldEnvironment.new()
	_world_env.name = "WorldEnvironment"
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color      = Color(0.02, 0.02, 0.08)
	sky_mat.sky_horizon_color  = Color(0.05, 0.05, 0.15)
	sky_mat.ground_bottom_color = Color(0.01, 0.01, 0.03)
	sky_mat.ground_horizon_color = Color(0.03, 0.03, 0.08)
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.3, 0.35, 0.5)
	env.ambient_light_energy = ambient_intensity * 0.3
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_world_env.environment = env
	add_child(_world_env)
	_world_env.owner = get_tree().edited_scene_root if Engine.is_editor_hint() else owner

	# Moon
	_sun = DirectionalLight3D.new()
	_sun.name = "MoonLight"
	_sun.light_color = Color(0.7, 0.75, 1.0)
	_sun.light_energy = sun_intensity * 0.3
	_sun.shadow_enabled = true
	_sun.rotation_degrees = Vector3(-35, 60, 0)
	add_child(_sun)
	_sun.owner = get_tree().edited_scene_root if Engine.is_editor_hint() else owner

func _setup_dramatic() -> void:
	_world_env = WorldEnvironment.new()
	_world_env.name = "WorldEnvironment"
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.03, 0.05)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.4, 0.3, 0.5)
	env.ambient_light_energy = ambient_intensity * 0.15
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.8
	_world_env.environment = env
	add_child(_world_env)
	_world_env.owner = get_tree().edited_scene_root if Engine.is_editor_hint() else owner

	_sun = DirectionalLight3D.new()
	_sun.name = "DramaticLight"
	_sun.light_color = Color(1.0, 0.85, 0.6)
	_sun.light_energy = sun_intensity * 4.0
	_sun.shadow_enabled = true
	_sun.rotation_degrees = Vector3(-20, -10, 0)
	add_child(_sun)
	_sun.owner = get_tree().edited_scene_root if Engine.is_editor_hint() else owner

# ── Live update helpers (no full rebuild needed) ──────────────────────────────

func _update_sun_intensity() -> void:
	if not is_instance_valid(_sun):
		return
	match preset:
		LightingPreset.OUTDOOR_DAY:   _sun.light_energy = sun_intensity * 2.0
		LightingPreset.INDOOR_STUDIO:
			_sun.light_energy = sun_intensity * 3.0
			if is_instance_valid(_fill): _fill.light_energy = sun_intensity * 1.0
			if is_instance_valid(_back): _back.light_energy = sun_intensity * 1.5
		LightingPreset.NIGHT:         _sun.light_energy = sun_intensity * 0.3
		LightingPreset.DRAMATIC:      _sun.light_energy = sun_intensity * 4.0

func _update_ambient() -> void:
	if not is_instance_valid(_world_env) or not is_instance_valid(_world_env.environment):
		return
	match preset:
		LightingPreset.NIGHT:      _world_env.environment.ambient_light_energy = ambient_intensity * 0.3
		LightingPreset.DRAMATIC:   _world_env.environment.ambient_light_energy = ambient_intensity * 0.15
		_:                         _world_env.environment.ambient_light_energy = ambient_intensity
