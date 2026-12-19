class_name HybridPlayer
extends CharacterBody3D

## Jugador en primera persona compatible con Modo Ventana (PC/Tactil) y WebXR.
## Nunca modifica artificialmente la orientacion de XRCamera3D.

signal interact_requested
signal consume_requested
signal drop_requested
signal xr_panel_toggle_requested
signal xr_slot_cycle_requested
signal teleport_performed(distance_m: float)
signal fall_recovered(reason: String, recovered_pos: Vector3)

@onready var collision_shape: CollisionShape3D = $CollisionShape3D
@onready var window_camera: Camera3D = $Camera3D
@onready var xr_origin: XROrigin3D = $XROrigin3D
@onready var xr_camera: XRCamera3D = $XROrigin3D/XRCamera3D
@onready var left_controller: XRController3D = $XROrigin3D/LeftController
@onready var right_controller: XRController3D = $XROrigin3D/RightController
@onready var fps_label_3d: Label3D = $XROrigin3D/XRCamera3D/FpsLabel3D

var locomotion := LocomotionController.new()
var player_condition: PlayerCondition = null

var xr_active: bool = false
var mouse_captured: bool = false
var mouse_sensitivity: float = 0.0025

var bounds_min_x: float = -4.5
var bounds_max_x: float = 4.5
var bounds_min_z: float = -10.5
var bounds_max_z: float = 10.5
var safe_spawn_pos: Vector3 = Vector3.ZERO
var last_safe_position: Vector3 = Vector3.ZERO
var current_slope_pct: float = 0.0
var locomotion_enabled: bool = false
var fall_recovery_count: int = 0

var _touch_move: Vector2 = Vector2.ZERO
var _pitch_rad: float = 0.0
var _xr_teleport_cooldown: float = 0.0


func _ready() -> void:
	set_xr_mode(false)
	if left_controller:
		left_controller.button_pressed.connect(_on_xr_button_pressed.bind("left"))
	if right_controller:
		right_controller.button_pressed.connect(_on_xr_button_pressed.bind("right"))


func set_xr_mode(enabled: bool) -> void:
	xr_active = enabled
	if window_camera:
		window_camera.current = not enabled
	if xr_camera:
		xr_camera.current = enabled
	if fps_label_3d:
		fps_label_3d.visible = enabled
	if enabled and mouse_captured:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		mouse_captured = false


func set_scenario_bounds(min_x: float, max_x: float, min_z: float, max_z: float, spawn_pos: Vector3, slope_pct: float) -> void:
	bounds_min_x = min_x
	bounds_max_x = max_x
	bounds_min_z = min_z
	bounds_max_z = max_z
	safe_spawn_pos = spawn_pos
	last_safe_position = spawn_pos
	current_slope_pct = slope_pct
	global_position = spawn_pos
	velocity = Vector3.ZERO


func set_locomotion_enabled(enabled: bool) -> void:
	locomotion_enabled = enabled
	if not enabled:
		velocity = Vector3.ZERO


func set_last_safe_position(pos: Vector3) -> void:
	last_safe_position = pos
	safe_spawn_pos = pos


func get_capsule_bottom_offset() -> float:
	if collision_shape and collision_shape.shape is CapsuleShape3D:
		var cap := collision_shape.shape as CapsuleShape3D
		return collision_shape.position.y - (cap.height * 0.5)
	return 0.0


func set_touch_move_input(vec: Vector2) -> void:
	_touch_move = vec


func add_touch_look_delta(delta_px: Vector2) -> void:
	if xr_active:
		return
	rotate_y(-delta_px.x * mouse_sensitivity * 1.4)
	_pitch_rad = clampf(_pitch_rad - delta_px.y * mouse_sensitivity * 1.4, -1.35, 1.35)
	if window_camera:
		window_camera.rotation.x = _pitch_rad


func request_teleport() -> void:
	if player_condition and player_condition.is_resting:
		player_condition.stop_resting()
	var forward_dir: Vector3 = _get_active_forward()
	var target: Vector3 = locomotion.compute_teleport_target(
		global_position, forward_dir, bounds_min_x, bounds_max_x, bounds_min_z, bounds_max_z
	)
	var step_dist: float = Vector2(target.x - global_position.x, target.z - global_position.z).length()
	global_position = Vector3(target.x, global_position.y + 0.1, target.z)
	if player_condition and step_dist > 0.05:
		player_condition.apply_locomotion_step(step_dist, current_slope_pct, 0.0)
	teleport_performed.emit(step_dist)


func _unhandled_input(event: InputEvent) -> void:
	if xr_active:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if not mouse_captured:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			mouse_captured = true
	elif event.is_action_pressed("ui_cancel") and mouse_captured:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		mouse_captured = false
	elif event is InputEventMouseMotion and mouse_captured:
		rotate_y(-event.relative.x * mouse_sensitivity)
		_pitch_rad = clampf(_pitch_rad - event.relative.y * mouse_sensitivity, -1.35, 1.35)
		if window_camera:
			window_camera.rotation.x = _pitch_rad
	elif event.is_action_pressed("interact"):
		interact_requested.emit()
	elif event.is_action_pressed("teleport"):
		request_teleport()


func _physics_process(delta: float) -> void:
	if _xr_teleport_cooldown > 0.0:
		_xr_teleport_cooldown -= delta

	if xr_active and fps_label_3d:
		fps_label_3d.text = "FPS: %d" % Engine.get_frames_per_second()

	if not locomotion_enabled:
		return

	var move_input: Vector2 = _gather_move_input()
	if player_condition and player_condition.is_resting:
		move_input = Vector2.ZERO
	var speed_mult: float = player_condition.get_speed_multiplier() if player_condition else 1.0

	var active_basis: Basis = xr_camera.global_transform.basis if (xr_active and xr_camera) else global_transform.basis
	var horiz_vel: Vector3 = locomotion.compute_horizontal_velocity(
		move_input,
		-active_basis.z,
		active_basis.x,
		speed_mult
	)

	velocity.x = horiz_vel.x
	velocity.z = horiz_vel.z
	if not is_on_floor():
		velocity.y -= locomotion.gravity * delta
	else:
		velocity.y = 0.0

	var prev_xz := Vector2(global_position.x, global_position.z)
	move_and_slide()

	# Limites del escenario caminable
	global_position.x = clampf(global_position.x, bounds_min_x, bounds_max_x)
	global_position.z = clampf(global_position.z, bounds_min_z, bounds_max_z)

	# Deteccion y recuperacion controlada ante caidas fuera del escenario
	var fall_limit_y: float = safe_spawn_pos.y - 12.0
	if global_position.y < fall_limit_y:
		var reason := "Caida fuera de limites (y=%.2f < %.2f)" % [global_position.y, fall_limit_y]
		push_warning("HybridPlayer: recuperacion automatica - %s" % reason)
		var recover_target: Vector3 = last_safe_position if last_safe_position.y >= fall_limit_y + 2.0 else safe_spawn_pos
		global_position = recover_target
		velocity = Vector3.ZERO
		fall_recovery_count += 1
		fall_recovered.emit(reason, recover_target)
		return

	if is_on_floor() and global_position.y >= fall_limit_y + 2.0:
		last_safe_position = global_position

	var cur_xz := Vector2(global_position.x, global_position.z)
	var step_meters: float = prev_xz.distance_to(cur_xz)
	if player_condition:
		player_condition.apply_locomotion_step(step_meters, current_slope_pct, delta)


func has_movement_input() -> bool:
	return _gather_move_input().length_squared() > 0.04


func _gather_move_input() -> Vector2:
	var kb := Vector2(
		Input.get_axis("move_left", "move_right"),
		Input.get_axis("move_backward", "move_forward")
	)
	var xr_vec := Vector2.ZERO
	if xr_active and left_controller and left_controller.get_is_active():
		xr_vec = left_controller.get_vector2("primary")
	var combined: Vector2 = kb + _touch_move + xr_vec
	return combined.limit_length(1.0)


func _get_active_forward() -> Vector3:
	if xr_active and xr_camera:
		return -xr_camera.global_transform.basis.z
	return -global_transform.basis.z


func _on_xr_button_pressed(action_name: String, hand: String) -> void:
	if not xr_active:
		return
	if hand == "right":
		# Bindings existentes del controlador derecho.
		if action_name == "trigger_click" or action_name == "ax_button":
			interact_requested.emit()
		elif action_name == "by_button" and _xr_teleport_cooldown <= 0.0:
			_xr_teleport_cooldown = 0.35
			request_teleport()
	elif hand == "left":
		# Acciones de supervivencia en el controlador izquierdo, sin colisionar con las del derecho.
		if action_name == "trigger_click":
			consume_requested.emit()
		elif action_name == "ax_button":
			xr_panel_toggle_requested.emit()
		elif action_name == "by_button":
			xr_slot_cycle_requested.emit()
		elif action_name == "grip_click":
			drop_requested.emit()
