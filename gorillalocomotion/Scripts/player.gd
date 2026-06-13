extends Node

@export var max_jump_speed: float = 7
@export var drag: float = 1
@export var jump_multiplier: float = 1
@export var velocity_limit: float = 0.4
@export var velocity_history_size: int = 8
@export var max_arm_length: float = 1.5
@export var unstick_distance: float = 1.0
@export var hand_radius: float = 0.1
@export var capsule_radius: float = 0.3
@export var capsule_height: float = 0.7
@export var minimum_raycast_distance: float = 0.05
@export var default_slide_factor: float = 0.01
@export var default_precision: float = 0.995

@onready var player: RigidBody3D                = $Player
@onready var player_collision: CollisionShape3D = $Player/Collision
@onready var head: Node3D                       = $Player/XROrigin3D/Head
@onready var left_hand: Node3D                  = $Player/XROrigin3D/LeftHand/Follow
@onready var right_hand: Node3D                 = $Player/XROrigin3D/RightHand/Follow
@onready var left_hand_follower: RigidBody3D  = $LeftHandFollower
@onready var right_hand_follower: RigidBody3D = $RightHandFollower
@onready var xr_origin: Node3D                  = $Player/XROrigin3D

var velocity_history: Array[Vector3] = []
var previous_position: Vector3
var velocity_average: Vector3
var velocity_index: int

var was_left_touching: bool
var was_right_touching: bool

var last_left_hand_pos: Vector3
var last_right_hand_pos: Vector3
var last_head_pos: Vector3

func _ready() -> void:
	# Use custom_integrator so the physics engine doesn't apply its own gravity/forces
	# while still keeping the collider active (unlike freeze which disables collisions)
	player.custom_integrator = true
	player.gravity_scale = 0.0
	left_hand_follower.freeze = true
	right_hand_follower.freeze = true

	player.collision_layer = 0b010
	player.collision_mask  = 0b001
	left_hand_follower.collision_layer  = 0b100
	left_hand_follower.collision_mask   = 0b001
	right_hand_follower.collision_layer = 0b100
	right_hand_follower.collision_mask  = 0b001

	for i in range(velocity_history_size):
		velocity_history.append(Vector3.ZERO)
	previous_position   = player.global_position
	last_left_hand_pos  = _cur_left()
	last_right_hand_pos = _cur_right()
	last_head_pos       = head.global_position

	var capsule := CapsuleShape3D.new()
	capsule.radius = capsule_radius
	capsule.height = capsule_height
	player_collision.shape = capsule

func _physics_process(delta: float) -> void:
	var left_colliding  := false
	var right_colliding := false
	var first_iter_left  := Vector3.ZERO
	var first_iter_right := Vector3.ZERO

	var dist_left := (_cur_left() - last_left_hand_pos) + Vector3.DOWN * 2.0 * 9.8 * delta * delta
	var res_left  := _iterative_sphere_cast(last_left_hand_pos, minimum_raycast_distance, dist_left, default_precision, true)
	if res_left.hit:
		if was_left_touching:
			first_iter_left = last_left_hand_pos - _cur_left()
		else:
			first_iter_left = res_left.pos - _cur_left()
		player.linear_velocity = Vector3.ZERO
		left_colliding = true

	var dist_right := (_cur_right() - last_right_hand_pos) + Vector3.DOWN * 2.0 * 9.8 * delta * delta
	var res_right  := _iterative_sphere_cast(last_right_hand_pos, minimum_raycast_distance, dist_right, default_precision, true)
	if res_right.hit:
		if was_right_touching:
			first_iter_right = last_right_hand_pos - _cur_right()
		else:
			first_iter_right = res_right.pos - _cur_right()
		player.linear_velocity = Vector3.ZERO
		right_colliding = true

	var rigid_body_movement := Vector3.ZERO
	if (left_colliding or was_left_touching) and (right_colliding or was_right_touching):
		rigid_body_movement = (first_iter_left + first_iter_right) / 2.0
	else:
		rigid_body_movement = first_iter_left + first_iter_right

	# GT line 173: travel = headPos + rigidBodyMovement - lastHeadPosition
	var head_travel := head.global_position + rigid_body_movement - last_head_pos
	var head_res := _iterative_sphere_cast(last_head_pos, capsule_radius, head_travel, default_precision, false)
	if head_res.hit:
		rigid_body_movement = head_res.pos - last_head_pos
		# GT line 177: bonus raycast to catch any remaining clip
		var bonus_dir := head.global_position - last_head_pos + rigid_body_movement
		if bonus_dir.length() > 0.0001:
			var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
			var exclude := [player.get_rid(), left_hand_follower.get_rid(), right_hand_follower.get_rid()]
			var ray := PhysicsRayQueryParameters3D.new()
			ray.from = last_head_pos
			ray.to   = last_head_pos + bonus_dir.normalized() * (bonus_dir.length() + capsule_radius * default_precision * 0.999)
			ray.collision_mask = 0b001
			ray.exclude = exclude
			if not space.intersect_ray(ray).is_empty():
				rigid_body_movement = last_head_pos - head.global_position

	if rigid_body_movement != Vector3.ZERO:
		player.global_position += rigid_body_movement
		PhysicsServer3D.body_set_state(
			player.get_rid(),
			PhysicsServer3D.BODY_STATE_TRANSFORM,
			player.global_transform)

	# GT line 188: update lastHeadPosition AFTER movement is applied
	last_head_pos = head.global_position

	var h_error := Vector3(
		player.global_position.x - head.global_position.x,
		0.0,
		player.global_position.z - head.global_position.z)
	xr_origin.global_position += h_error

	var capsule_local_target := player.to_local(head.global_position) - Vector3(0, 0.25, 0)
	player_collision.position = capsule_local_target

	var both_now := (left_colliding or was_left_touching) and (right_colliding or was_right_touching)

	var dist_left2 := _cur_left() - last_left_hand_pos
	var res_left2  := _iterative_sphere_cast(last_left_hand_pos, minimum_raycast_distance, dist_left2, default_precision, not both_now)
	if res_left2.hit:
		last_left_hand_pos = res_left2.pos
		left_colliding = true
	else:
		last_left_hand_pos = _cur_left()

	var dist_right2 := _cur_right() - last_right_hand_pos
	var res_right2  := _iterative_sphere_cast(last_right_hand_pos, minimum_raycast_distance, dist_right2, default_precision, not both_now)
	if res_right2.hit:
		last_right_hand_pos = res_right2.pos
		right_colliding = true
	else:
		last_right_hand_pos = _cur_right()

	_store_velocities(delta)

	var launch_velocity := Vector3.ZERO
	if (right_colliding or left_colliding):
		if velocity_average.length() > velocity_limit:
			var launch_speed := velocity_average.length() * jump_multiplier
			if launch_speed > max_jump_speed:
				launch_velocity = velocity_average.normalized() * max_jump_speed
			else:
				launch_velocity = velocity_average * jump_multiplier

	if left_colliding or right_colliding:
		player.linear_velocity = Vector3.ZERO
	else:
		player.linear_velocity += Vector3.DOWN * 4.9 * delta
		#player.linear_velocity += Vector3.UP * 13.8 * delta

	if launch_velocity != Vector3.ZERO:
		player.linear_velocity = launch_velocity

	player.global_position += player.linear_velocity * delta
	PhysicsServer3D.body_set_state(
		player.get_rid(),
		PhysicsServer3D.BODY_STATE_TRANSFORM,
		player.global_transform)

	if left_colliding and (_cur_left() - last_left_hand_pos).length() > unstick_distance:
		var los := _line_of_sight(head.global_position, _cur_left())
		if los:
			last_left_hand_pos = _cur_left()
			left_colliding = false
	if right_colliding and (_cur_right() - last_right_hand_pos).length() > unstick_distance:
		var los := _line_of_sight(head.global_position, _cur_right())
		if los:
			last_right_hand_pos = _cur_right()
			right_colliding = false

	left_hand_follower.global_position  = last_left_hand_pos
	right_hand_follower.global_position = last_right_hand_pos

	was_left_touching  = left_colliding
	was_right_touching = right_colliding

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	# Zero out any velocity the physics engine added (collision responses, etc.)
	# Our _physics_process manages all movement manually
	state.linear_velocity = Vector3.ZERO
	state.angular_velocity = Vector3.ZERO

func _cur_left() -> Vector3:
	var to_hand := left_hand.global_position - head.global_position
	if to_hand.length() > max_arm_length:
		return head.global_position + to_hand.normalized() * max_arm_length
	return left_hand.global_position

func _cur_right() -> Vector3:
	var to_hand := right_hand.global_position - head.global_position
	if to_hand.length() > max_arm_length:
		return head.global_position + to_hand.normalized() * max_arm_length
	return right_hand.global_position

func _line_of_sight(from: Vector3, to: Vector3) -> bool:
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var exclude := [player.get_rid(), left_hand_follower.get_rid(), right_hand_follower.get_rid()]
	var dir := to - from
	var dist := dir.length() - minimum_raycast_distance
	if dist <= 0.0:
		return true
	var probe := SphereShape3D.new()
	probe.radius = minimum_raycast_distance * default_precision
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = probe
	params.transform = Transform3D(Basis.IDENTITY, from)
	params.motion = dir.normalized() * dist
	params.collision_mask = 0b001
	params.exclude = exclude
	var result: Array = space.cast_motion(params)
	return result[0] >= 1.0

func _iterative_sphere_cast(start_pos: Vector3, sphere_radius: float, movement: Vector3,
		precision: float, single_hand: bool) -> Dictionary:
	var slip: float = default_slide_factor if not single_hand else 0.001
	var primary := _collisions_sphere_cast(start_pos, sphere_radius * precision, movement, precision)
	if primary.hit:
		var first_pos: Vector3 = primary.pos
		var slide_vec: Vector3 = movement.slide(primary.normal) * slip
		var slide := _collisions_sphere_cast(first_pos, sphere_radius, slide_vec, precision * precision)
		if slide.hit:
			return slide
		var slide2 := _collisions_sphere_cast(slide_vec + first_pos, sphere_radius,
				start_pos + movement - (slide_vec + first_pos), precision * precision * precision)
		if slide2.hit:
			return slide2
		return {hit = true, pos = first_pos, normal = primary.normal}

	var fallback := _collisions_sphere_cast(start_pos, sphere_radius * precision * 0.66,
			movement.normalized() * (movement.length() + sphere_radius * precision * 0.34),
			precision * 0.66)
	if fallback.hit:
		return {hit = true, pos = start_pos, normal = fallback.normal}

	return {hit = false, pos = Vector3.ZERO, normal = Vector3.ZERO}

func _collisions_sphere_cast(start_pos: Vector3, sphere_radius: float,
		movement: Vector3, precision: float) -> Dictionary:
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var exclude := [player.get_rid(), left_hand_follower.get_rid(), right_hand_follower.get_rid()]
	var no_hit := {hit = false, pos = Vector3.ZERO, normal = Vector3.ZERO}

	if movement.length() < 0.0001:
		return no_hit

	var move_dir: Vector3 = movement.normalized()
	var move_len: float   = movement.length()

	if move_len >= sphere_radius * 0.5:
		var ray_reach: float = minf(move_len + sphere_radius, max_arm_length + hand_radius * 2.0)

		var best_dist := INF
		var best_normal := Vector3.ZERO
		var best_point  := Vector3.ZERO
		var got_hit     := false

		var perp1: Vector3 = move_dir.cross(Vector3.UP)
		if perp1.length_squared() < 0.01:
			perp1 = move_dir.cross(Vector3.RIGHT)
		perp1 = perp1.normalized()
		var perp2: Vector3 = move_dir.cross(perp1).normalized()

		var offsets: Array[Vector3] = [
			Vector3.ZERO,
			perp1 * sphere_radius * precision,
			-perp1 * sphere_radius * precision,
			perp2 * sphere_radius * precision,
			-perp2 * sphere_radius * precision,
			(perp1 + perp2).normalized() * sphere_radius * precision,
			(perp1 - perp2).normalized() * sphere_radius * precision,
		]
		for offset in offsets:
			var ray := PhysicsRayQueryParameters3D.new()
			ray.from = start_pos + offset
			ray.to   = start_pos + offset + move_dir * ray_reach
			ray.collision_mask = 0b001
			ray.exclude = exclude
			var hit: Dictionary = space.intersect_ray(ray)
			if not hit.is_empty():
				var d: float = (hit.position - start_pos).dot(move_dir)
				if d < best_dist:
					best_dist   = d
					best_normal = hit.normal
					best_point  = hit.position
					got_hit     = true

		if got_hit:
			var out_pos: Vector3 = best_point + best_normal * sphere_radius
			var advance: float = (out_pos - start_pos).dot(move_dir)
			if advance < 0.0:
				out_pos = start_pos
			return {hit = true, pos = out_pos, normal = best_normal}

	var sphere := SphereShape3D.new()
	sphere.radius = sphere_radius * precision
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = sphere
	params.transform = Transform3D(Basis.IDENTITY, start_pos)
	params.motion = movement
	params.collision_mask = 0b001
	params.exclude = exclude
	var fractions: Array = space.cast_motion(params)
	if fractions[0] < 1.0:
		var hit_pos: Vector3 = start_pos + movement * fractions[0]
		var rest_sphere := SphereShape3D.new()
		rest_sphere.radius = sphere_radius * precision
		var rest_params := PhysicsShapeQueryParameters3D.new()
		rest_params.shape = rest_sphere
		rest_params.transform = Transform3D(Basis.IDENTITY, hit_pos)
		rest_params.collision_mask = 0b001
		rest_params.exclude = exclude
		var rest: Dictionary = space.get_rest_info(rest_params)
		if not rest.is_empty():
			return {hit = true, pos = rest.point + rest.normal * sphere_radius, normal = rest.normal}

	return no_hit

func _store_velocities(delta: float) -> void:
	velocity_index = (velocity_index + 1) % velocity_history_size
	var oldest_velocity  := velocity_history[velocity_index]
	var current_velocity := (player.global_position - previous_position) / delta
	if not current_velocity.is_finite():
		current_velocity = Vector3.ZERO
	velocity_average += (current_velocity - oldest_velocity) / float(velocity_history_size)
	velocity_history[velocity_index] = current_velocity
	previous_position = player.global_position
