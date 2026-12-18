class_name SafeSpawnResolver
extends RefCounted

## Resuelve una posicion de aparicion segura mediante consulta fisica vertical,
## validando normal caminable y dimensiones de la capsula del jugador.


func resolve_and_place(
	tree: SceneTree,
	player: HybridPlayer,
	target_pos: Vector3,
	min_normal_y: float = 0.7
) -> Dictionary:
	player.set_locomotion_enabled(false)
	player.velocity = Vector3.ZERO

	# Esperar a que las colisiones del escenario esten registradas en el mundo fisico
	await tree.physics_frame
	await tree.physics_frame

	var world_3d: World3D = player.get_world_3d()
	if world_3d == null:
		push_error("SafeSpawnResolver: World3D no disponible para consulta fisica.")
		return {"ok": false, "reason": "world_3d_null", "hit_point": Vector3.ZERO, "hit_normal": Vector3.ZERO}

	var space_state: PhysicsDirectSpaceState3D = world_3d.direct_space_state
	var ray_from := Vector3(target_pos.x, target_pos.y + 12.0, target_pos.z)
	var ray_to := Vector3(target_pos.x, target_pos.y - 12.0, target_pos.z)

	var query := PhysicsRayQueryParameters3D.create(ray_from, ray_to, 1, [player.get_rid()])
	query.hit_from_inside = false
	query.hit_back_faces = false

	var result: Dictionary = space_state.intersect_ray(query)
	if result.is_empty():
		push_error("SafeSpawnResolver: no se encontro superficie caminable bajo %s" % str(target_pos))
		return {"ok": false, "reason": "no_surface_hit", "hit_point": Vector3.ZERO, "hit_normal": Vector3.ZERO}

	var hit_point: Vector3 = result["position"]
	var hit_normal: Vector3 = result["normal"]
	if hit_normal.y < min_normal_y:
		push_error("SafeSpawnResolver: normal invalida (%s) en %s" % [str(hit_normal), str(hit_point)])
		return {"ok": false, "reason": "invalid_normal", "hit_point": hit_point, "hit_normal": hit_normal}

	var bottom_offset: float = player.get_capsule_bottom_offset()
	var safe_pos := Vector3(hit_point.x, hit_point.y + 0.05 - bottom_offset, hit_point.z)

	player.global_position = safe_pos
	player.velocity = Vector3.ZERO
	player.set_last_safe_position(safe_pos)
	player.set_locomotion_enabled(true)

	return {
		"ok": true,
		"reason": "ok",
		"hit_point": hit_point,
		"hit_normal": hit_normal,
		"spawn_pos": safe_pos,
	}
