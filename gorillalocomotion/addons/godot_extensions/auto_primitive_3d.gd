@tool
## AutoPrimitive3D
## Add this node to create a primitive mesh with a StaticBody3D and CollisionShape3D
## auto-configured to match. Change the Shape property in the Inspector to swap mesh + collision live.
extends Node3D

enum PrimitiveShape {
	BOX,
	SPHERE,
	CAPSULE,
	CYLINDER,
	PLANE,
	TORUS,
	PRISM,
}

@export var shape: PrimitiveShape = PrimitiveShape.BOX:
	set(v):
		shape = v
		if Engine.is_editor_hint() and is_inside_tree():
			_rebuild()

@export var material: StandardMaterial3D:
	set(v):
		material = v
		if is_instance_valid(_mesh_instance):
			_mesh_instance.material_override = material

## Box / Plane size
@export var size: Vector3 = Vector3(1, 1, 1):
	set(v):
		size = v
		if Engine.is_editor_hint() and is_inside_tree():
			_rebuild()

## Sphere / Capsule / Cylinder / Torus radius
@export var radius: float = 0.5:
	set(v):
		radius = v
		if Engine.is_editor_hint() and is_inside_tree():
			_rebuild()

## Capsule / Cylinder height
@export var height: float = 1.0:
	set(v):
		height = v
		if Engine.is_editor_hint() and is_inside_tree():
			_rebuild()

## Torus inner radius
@export var inner_radius: float = 0.2:
	set(v):
		inner_radius = v
		if Engine.is_editor_hint() and is_inside_tree():
			_rebuild()

@export var cast_shadow: bool = true:
	set(v):
		cast_shadow = v
		if is_instance_valid(_mesh_instance):
			_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# Internal node refs
var _static_body: StaticBody3D
var _collision: CollisionShape3D
var _mesh_instance: MeshInstance3D

func _enter_tree() -> void:
	if Engine.is_editor_hint():
		_rebuild()

func _rebuild() -> void:
	_clear()

	# StaticBody3D (physics body)
	_static_body = StaticBody3D.new()
	_static_body.name = "StaticBody3D"
	add_child(_static_body)
	_static_body.owner = _get_owner()

	# CollisionShape3D
	_collision = CollisionShape3D.new()
	_collision.name = "CollisionShape3D"
	_static_body.add_child(_collision)
	_collision.owner = _get_owner()

	# MeshInstance3D
	_mesh_instance = MeshInstance3D.new()
	_mesh_instance.name = "MeshInstance3D"
	add_child(_mesh_instance)
	_mesh_instance.owner = _get_owner()

	if material:
		_mesh_instance.material_override = material
	_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	match shape:
		PrimitiveShape.BOX:       _build_box()
		PrimitiveShape.SPHERE:    _build_sphere()
		PrimitiveShape.CAPSULE:   _build_capsule()
		PrimitiveShape.CYLINDER:  _build_cylinder()
		PrimitiveShape.PLANE:     _build_plane()
		PrimitiveShape.TORUS:     _build_torus()
		PrimitiveShape.PRISM:     _build_prism()

func _clear() -> void:
	for child in get_children():
		child.queue_free()
	_static_body = null
	_collision = null
	_mesh_instance = null

func _get_owner() -> Node:
	return get_tree().edited_scene_root if Engine.is_editor_hint() else owner

# ── Shape builders ─────────────────────────────────────────────────────────────

func _build_box() -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_mesh_instance.mesh = mesh

	var col := BoxShape3D.new()
	col.size = size
	_collision.shape = col

func _build_sphere() -> void:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	_mesh_instance.mesh = mesh

	var col := SphereShape3D.new()
	col.radius = radius
	_collision.shape = col

func _build_capsule() -> void:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	_mesh_instance.mesh = mesh

	var col := CapsuleShape3D.new()
	col.radius = radius
	col.height = height
	_collision.shape = col

func _build_cylinder() -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	_mesh_instance.mesh = mesh

	var col := CylinderShape3D.new()
	col.radius = radius
	col.height = height
	_collision.shape = col

func _build_plane() -> void:
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(size.x, size.z)
	_mesh_instance.mesh = mesh

	# Use a flat box for the plane collision
	var col := BoxShape3D.new()
	col.size = Vector3(size.x, 0.01, size.z)
	_collision.shape = col

func _build_torus() -> void:
	var mesh := TorusMesh.new()
	mesh.outer_radius = radius
	mesh.inner_radius = inner_radius
	_mesh_instance.mesh = mesh

	# Torus has no native collision shape — use a cylinder approximation
	var col := CylinderShape3D.new()
	col.radius = radius
	col.height = inner_radius * 2.0
	_collision.shape = col

func _build_prism() -> void:
	var mesh := PrismMesh.new()
	mesh.size = size
	_mesh_instance.mesh = mesh

	# Use convex collision generated from mesh
	var col := ConvexPolygonShape3D.new()
	col.points = mesh.get_faces()
	_collision.shape = col
