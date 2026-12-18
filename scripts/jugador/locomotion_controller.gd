class_name LocomotionController
extends RefCounted

## Controlador de locomocion independiente de las entradas concretas y del renderizado.

@export var base_walk_speed: float = 3.2
@export var teleport_step_m: float = 3.0
@export var gravity: float = 12.0


func compute_horizontal_velocity(
	move_input: Vector2,
	forward_dir: Vector3,
	right_dir: Vector3,
	speed_multiplier: float
) -> Vector3:
	if move_input.length_squared() < 0.001:
		return Vector3.ZERO
	var clamped_input: Vector2 = move_input.limit_length(1.0)
	var f: Vector3 = Vector3(forward_dir.x, 0.0, forward_dir.z).normalized()
	var r: Vector3 = Vector3(right_dir.x, 0.0, right_dir.z).normalized()
	var dir: Vector3 = (r * clamped_input.x + f * clamped_input.y).normalized()
	return dir * base_walk_speed * speed_multiplier


func compute_teleport_target(
	current_pos: Vector3,
	forward_dir: Vector3,
	min_x: float,
	max_x: float,
	min_z: float,
	max_z: float
) -> Vector3:
	var f: Vector3 = Vector3(forward_dir.x, 0.0, forward_dir.z).normalized()
	if f.length_squared() < 0.001:
		f = Vector3.FORWARD
	var candidate: Vector3 = current_pos + f * teleport_step_m
	candidate.x = clampf(candidate.x, min_x, max_x)
	candidate.z = clampf(candidate.z, min_z, max_z)
	return candidate
