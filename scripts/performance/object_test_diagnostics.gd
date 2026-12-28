class_name ObjectTestDiagnostics
extends RefCounted

## Diagnostico y seleccion del grupo repetido para OBJECT_TEST en e02.
## Selecciona unicamente "VegetacionYRocas" (10 arboles + 8 rocas): son nodos
## exclusivamente visuales sin colisiones, scripts ni pertenencia a interactables.
## "ArbustosMultiMesh" y "MontanasEstilizadas" se contabilizan pero no se ocultan.
##
## Soporta tanto la linea base (38 MeshInstance3D) como la version agrupada en
## MultiMeshInstance3D (4 lotes, 38 instancias logicas). La instrumentacion
## contabiliza instancias reales de MultiMesh, no solo nodos.

const TARGET_NODE_NAME := "VegetacionYRocas"
const TARGET_PATH := "ScenarioGenerator/VegetacionYRocas"
const DIAGNOSED_GROUPS: Array[String] = [
	"VegetacionYRocas", "ArbustosMultiMesh", "MontanasEstilizadas",
]


static func get_target_node(scenario_generator: Node) -> Node3D:
	if scenario_generator == null or not is_instance_valid(scenario_generator):
		return null
	return scenario_generator.get_node_or_null(TARGET_NODE_NAME) as Node3D


static func get_group_stats(group: Node) -> Dictionary:
	if group == null or not is_instance_valid(group):
		return {"present": false}
	var stats: Dictionary = _collect_group_stats(group)
	stats["present"] = true
	stats["node_path"] = str(group.get_path())
	return stats


static func diagnose(scenario_generator: Node) -> Dictionary:
	var groups: Dictionary = {}
	var selected: Dictionary = {}
	for group_name in DIAGNOSED_GROUPS:
		var node: Node = scenario_generator.get_node_or_null(group_name) if scenario_generator != null else null
		if node == null:
			groups[group_name] = {"present": false}
			continue
		var stats: Dictionary = _collect_group_stats(node)
		stats["present"] = true
		stats["node_path"] = str(scenario_generator.get_path_to(node))
		groups[group_name] = stats
		if group_name == TARGET_NODE_NAME:
			selected = stats.duplicate(true)
	return {
		"selected_group": TARGET_NODE_NAME,
		"selected_path": TARGET_PATH,
		"groups": groups,
		"selected": selected,
	}


static func get_selection_summary(scenario_generator: Node) -> Dictionary:
	var target: Node3D = get_target_node(scenario_generator)
	if target == null:
		return {
			"ok": false,
			"target": TARGET_NODE_NAME,
			"target_path": TARGET_PATH,
			"hidden_props": 0,
			"hidden_meshes": 0,
			"reason": "grupo_no_encontrado",
		}
	var stats: Dictionary = _collect_group_stats(target)
	return {
		"ok": true,
		"target": TARGET_NODE_NAME,
		"target_path": TARGET_PATH,
		"node_path": str(scenario_generator.get_path_to(target)),
		"hidden_props": int(stats.get("prop_count", 0)),
		"hidden_meshes": int(stats.get("mesh_instance_count", 0)),
		"tree_count": int(stats.get("tree_count", 0)),
		"rock_count": int(stats.get("rock_count", 0)),
		"material_count": int(stats.get("material_count", 0)),
		"mesh_resources": stats.get("mesh_resources", []),
		"materials": stats.get("materials", []),
		"generation_mode": str(stats.get("generation_mode", "legacy")),
		"mesh_instance_nodes": int(stats.get("mesh_instance_nodes", 0)),
		"multimesh_nodes": int(stats.get("multimesh_node_count", 0)),
		"multimesh_instances": int(stats.get("multimesh_instance_count", 0)),
		"cast_shadow_on_meshes": int(stats.get("cast_shadow_on_meshes", 0)),
		"shadow_disabled_meshes": int(stats.get("shadow_disabled_meshes", 0)),
		"cast_shadow_batches": int(stats.get("cast_shadow_batches", 0)),
		"shadow_disabled_batches": int(stats.get("shadow_disabled_batches", 0)),
		"collision_nodes": int(stats.get("collision_nodes", 0)),
		"script_nodes": int(stats.get("script_nodes", 0)),
		"interactable_nodes": int(stats.get("interactable_nodes", 0)),
		"reason": "ok",
	}


static func verify_optimization_state(scenario_generator: Node, expected_profile: String) -> Dictionary:
	var target: Node3D = get_target_node(scenario_generator)
	if target == null:
		return {"ok": false, "reason": "grupo_no_encontrado", "profile": expected_profile}
	var stats: Dictionary = _collect_group_stats(target)
	var errors: Array[String] = []
	if str(stats.get("generation_mode", "legacy")) != "multimesh":
		errors.append("modo_no_multimesh")
	if int(stats.get("mesh_instance_nodes", 0)) != 0:
		errors.append("quedan_meshinstance3d")
	if int(stats.get("multimesh_node_count", 0)) != 4:
		errors.append("numero_lotes_multimesh=%d" % int(stats.get("multimesh_node_count", 0)))
	if int(stats.get("multimesh_instance_count", 0)) != 38:
		errors.append("instancias_multimesh=%d" % int(stats.get("multimesh_instance_count", 0)))
	if int(stats.get("mesh_instance_count", 0)) != 38:
		errors.append("mallas_logicas=%d" % int(stats.get("mesh_instance_count", 0)))
	if int(stats.get("prop_count", 0)) != 18:
		errors.append("props=%d" % int(stats.get("prop_count", 0)))
	if int(stats.get("tree_count", 0)) != 10 or int(stats.get("rock_count", 0)) != 8:
		errors.append("arboles_rocas=%d/%d" % [
			int(stats.get("tree_count", 0)), int(stats.get("rock_count", 0)),
		])
	if int(stats.get("material_count", 0)) != 4:
		errors.append("materiales=%d" % int(stats.get("material_count", 0)))
	for child in target.get_children():
		if not (child is MultiMeshInstance3D):
			continue
		var mmi := child as MultiMeshInstance3D
		if mmi.multimesh == null or mmi.multimesh.mesh == null:
			errors.append("lote_sin_malla:%s" % str(mmi.name))
			continue
		if mmi.multimesh.instance_count <= 0:
			errors.append("lote_vacio:%s" % str(mmi.name))
		var batch_aabb: AABB = mmi.multimesh.custom_aabb
		if batch_aabb.size.length() <= 0.0001:
			errors.append("aabb_vacia:%s" % str(mmi.name))
		if not batch_aabb.position.is_finite() or not batch_aabb.size.is_finite():
			errors.append("aabb_no_finita:%s" % str(mmi.name))
		var mesh_aabb: AABB = mmi.multimesh.mesh.get_aabb()
		var grown_batch_aabb: AABB = batch_aabb.grow(0.001)
		var instance_transforms: Array = _resolve_batch_transforms(mmi)
		if instance_transforms.size() != mmi.multimesh.instance_count:
			errors.append("transformadas_incompletas:%s:%d/%d" % [
				str(mmi.name), instance_transforms.size(), mmi.multimesh.instance_count,
			])
			continue
		var union_min := Vector3(INF, INF, INF)
		var union_max := Vector3(-INF, -INF, -INF)
		var batch_ok: bool = true
		for instance_index in range(instance_transforms.size()):
			var xform: Transform3D = instance_transforms[instance_index]
			if not xform.origin.is_finite() or not xform.basis.x.is_finite() or not xform.basis.y.is_finite() or not xform.basis.z.is_finite():
				errors.append("transformada_no_finita:%s:%d" % [str(mmi.name), instance_index])
				batch_ok = false
				break
			for corner_index in range(8):
				var corner: Vector3 = _aabb_corner(mesh_aabb, corner_index)
				var transformed_corner: Vector3 = xform * corner
				union_min = union_min.min(transformed_corner)
				union_max = union_max.max(transformed_corner)
				if not grown_batch_aabb.has_point(transformed_corner):
					errors.append("aabb_no_cubre:%s:%d" % [str(mmi.name), instance_index])
					batch_ok = false
					break
			if not batch_ok:
				break
		if batch_ok:
			var expected_aabb := AABB(union_min, union_max - union_min)
			if batch_aabb.position.distance_to(expected_aabb.position) > 0.001 or batch_aabb.size.distance_to(expected_aabb.size) > 0.001:
				errors.append("aabb_no_ajustada:%s" % str(mmi.name))
	if expected_profile == "OPT_1":
		if int(stats.get("cast_shadow_on_meshes", 0)) != 38 or int(stats.get("shadow_disabled_meshes", 0)) != 0:
			errors.append("sombras_opt1=%d/%d" % [
				int(stats.get("cast_shadow_on_meshes", 0)),
				int(stats.get("shadow_disabled_meshes", 0)),
			])
		if int(stats.get("cast_shadow_batches", 0)) != 4 or int(stats.get("shadow_disabled_batches", 0)) != 0:
			errors.append("lotes_sombra_opt1=%d/%d" % [
				int(stats.get("cast_shadow_batches", 0)),
				int(stats.get("shadow_disabled_batches", 0)),
			])
	elif expected_profile == "OPT_2":
		if int(stats.get("cast_shadow_on_meshes", 0)) != 20 or int(stats.get("shadow_disabled_meshes", 0)) != 18:
			errors.append("sombras_opt2=%d/%d" % [
				int(stats.get("cast_shadow_on_meshes", 0)),
				int(stats.get("shadow_disabled_meshes", 0)),
			])
		if int(stats.get("cast_shadow_batches", 0)) != 2 or int(stats.get("shadow_disabled_batches", 0)) != 2:
			errors.append("lotes_sombra_opt2=%d/%d" % [
				int(stats.get("cast_shadow_batches", 0)),
				int(stats.get("shadow_disabled_batches", 0)),
			])
		for child in target.get_children():
			if not (child is MultiMeshInstance3D):
				continue
			var mmi_shadow := child as MultiMeshInstance3D
			var part_label: String = str(mmi_shadow.get_meta("gta_part", ""))
			var should_disable: bool = part_label == "CopaAlta" or part_label == "Roca"
			var expected_shadow: int = (
				GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if should_disable
				else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			)
			if mmi_shadow.cast_shadow != expected_shadow:
				errors.append("sombra_selectiva_%s=%s" % [part_label, str(mmi_shadow.cast_shadow)])
	else:
		errors.append("perfil_desconocido:%s" % expected_profile)
	var ok: bool = errors.is_empty()
	return {
		"ok": ok,
		"reason": "ok" if ok else ",".join(errors),
		"errors": errors,
		"profile": expected_profile,
		"generation_mode": str(stats.get("generation_mode", "legacy")),
		"multimesh_batches": int(stats.get("multimesh_node_count", 0)),
		"multimesh_instances": int(stats.get("multimesh_instance_count", 0)),
		"logical_meshes": int(stats.get("mesh_instance_count", 0)),
		"hidden_props": int(stats.get("prop_count", 0)),
		"material_count": int(stats.get("material_count", 0)),
		"shadow_casting_meshes": int(stats.get("cast_shadow_on_meshes", 0)),
		"shadow_disabled_meshes": int(stats.get("shadow_disabled_meshes", 0)),
		"shadow_casting_batches": int(stats.get("cast_shadow_batches", 0)),
		"shadow_disabled_batches": int(stats.get("shadow_disabled_batches", 0)),
	}


static func hide_selected_group(scenario_generator: Node) -> Dictionary:
	var target: Node3D = get_target_node(scenario_generator)
	if target == null:
		return {"ok": false, "reason": "grupo_no_encontrado"}
	var previous_visible: bool = target.visible
	target.visible = false
	return {
		"ok": true,
		"target": TARGET_NODE_NAME,
		"node": target,
		"previous_visible": previous_visible,
		"applied_visible": target.visible,
	}


static func restore_visibility(snapshot: Dictionary) -> bool:
	if snapshot.is_empty():
		return false
	var node: Variant = snapshot.get("node", null)
	if node == null or not is_instance_valid(node):
		return false
	var target := node as Node3D
	if target == null:
		return false
	var previous_visible: bool = bool(snapshot.get("previous_visible", true))
	target.visible = previous_visible
	return target.visible == previous_visible


static func _resolve_batch_transforms(mmi: MultiMeshInstance3D) -> Array:
	# Con render activo se leen las transformadas reales del MultiMesh; si el
	# backend es dummy (headless) el buffer GPU no existe y se usa la copia
	# logica registrada al construir el lote.
	if mmi.multimesh != null and mmi.multimesh.buffer.size() > 0:
		var real_transforms: Array = []
		for instance_index in range(mmi.multimesh.instance_count):
			real_transforms.append(mmi.multimesh.get_instance_transform(instance_index))
		return real_transforms
	var stored: Variant = mmi.get_meta("gta_instance_transforms", [])
	if stored is Array:
		return stored
	return []


static func _aabb_corner(aabb: AABB, corner_index: int) -> Vector3:
	var offset := Vector3.ZERO
	if (corner_index & 1) != 0:
		offset.x = aabb.size.x
	if (corner_index & 2) != 0:
		offset.y = aabb.size.y
	if (corner_index & 4) != 0:
		offset.z = aabb.size.z
	return aabb.position + offset


static func _collect_group_stats(group: Node) -> Dictionary:
	var stats := {
		"prop_count": int(group.get_meta("gta_prop_count")) if group.has_meta("gta_prop_count") else group.get_child_count(),
		"tree_count": 0,
		"rock_count": 0,
		"mesh_instance_count": 0,
		"mesh_instance_nodes": 0,
		"multimesh_node_count": 0,
		"multimesh_instance_count": 0,
		"visible_mesh_instances": 0,
		"cast_shadow_on_meshes": 0,
		"shadow_disabled_meshes": 0,
		"cast_shadow_batches": 0,
		"shadow_disabled_batches": 0,
		"collision_nodes": 0,
		"script_nodes": 0,
		"interactable_nodes": 0,
		"generation_mode": str(group.get_meta("gta_generation_mode")) if group.has_meta("gta_generation_mode") else "legacy",
		"materials": [],
		"mesh_resources": [],
	}
	if group.has_meta("gta_tree_count") and group.has_meta("gta_rock_count"):
		stats["tree_count"] = int(group.get_meta("gta_tree_count"))
		stats["rock_count"] = int(group.get_meta("gta_rock_count"))
	else:
		for child in group.get_children():
			if child.get_node_or_null("Tronco") != null:
				stats["tree_count"] = int(stats["tree_count"]) + 1
			elif child.get_node_or_null("Malla") != null:
				stats["rock_count"] = int(stats["rock_count"]) + 1
	var materials_seen: Dictionary = {}
	var meshes_seen: Dictionary = {}
	_scan_node(group, stats, materials_seen, meshes_seen)
	stats["material_count"] = materials_seen.size()
	stats["materials"] = materials_seen.values()
	stats["mesh_resources"] = meshes_seen.values()
	return stats


static func _scan_node(
	node: Node,
	stats: Dictionary,
	materials_seen: Dictionary,
	meshes_seen: Dictionary
) -> void:
	if node is CollisionObject3D or node is CollisionShape3D:
		stats["collision_nodes"] = int(stats["collision_nodes"]) + 1
	if node.get_script() != null:
		stats["script_nodes"] = int(stats["script_nodes"]) + 1
	if node.is_in_group("interactables"):
		stats["interactable_nodes"] = int(stats["interactable_nodes"]) + 1
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		stats["mesh_instance_nodes"] = int(stats["mesh_instance_nodes"]) + 1
		stats["mesh_instance_count"] = int(stats["mesh_instance_count"]) + 1
		if mi.visible:
			stats["visible_mesh_instances"] = int(stats["visible_mesh_instances"]) + 1
		if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			stats["cast_shadow_on_meshes"] = int(stats["cast_shadow_on_meshes"]) + 1
			stats["cast_shadow_batches"] = int(stats["cast_shadow_batches"]) + 1
		else:
			stats["shadow_disabled_meshes"] = int(stats["shadow_disabled_meshes"]) + 1
			stats["shadow_disabled_batches"] = int(stats["shadow_disabled_batches"]) + 1
		_collect_mesh(mi.mesh, meshes_seen, materials_seen, 1)
	elif node is MultiMeshInstance3D:
		var mmi := node as MultiMeshInstance3D
		stats["multimesh_node_count"] = int(stats["multimesh_node_count"]) + 1
		if mmi.multimesh != null:
			var instance_count: int = int(mmi.multimesh.instance_count)
			stats["multimesh_instance_count"] = int(stats["multimesh_instance_count"]) + instance_count
			stats["mesh_instance_count"] = int(stats["mesh_instance_count"]) + instance_count
			if mmi.visible:
				stats["visible_mesh_instances"] = int(stats["visible_mesh_instances"]) + instance_count
			if mmi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				stats["cast_shadow_on_meshes"] = int(stats["cast_shadow_on_meshes"]) + instance_count
				stats["cast_shadow_batches"] = int(stats["cast_shadow_batches"]) + 1
			else:
				stats["shadow_disabled_meshes"] = int(stats["shadow_disabled_meshes"]) + instance_count
				stats["shadow_disabled_batches"] = int(stats["shadow_disabled_batches"]) + 1
			_collect_mesh(mmi.multimesh.mesh, meshes_seen, materials_seen, instance_count)
	for child in node.get_children():
		_scan_node(child, stats, materials_seen, meshes_seen)


static func _collect_mesh(
	mesh: Mesh,
	meshes_seen: Dictionary,
	materials_seen: Dictionary,
	instance_count: int = 1
) -> void:
	if mesh == null:
		return
	var mesh_key := str(mesh.get_instance_id())
	var material_names: Array[String] = []
	if mesh is PrimitiveMesh:
		var primitive := mesh as PrimitiveMesh
		if primitive.material != null:
			_collect_material(primitive.material, materials_seen, material_names)
	for surface_index in range(mesh.get_surface_count()):
		var material: Material = mesh.surface_get_material(surface_index)
		if material != null:
			_collect_material(material, materials_seen, material_names)
	if not meshes_seen.has(mesh_key):
		var faces: PackedVector3Array = mesh.get_faces()
		meshes_seen[mesh_key] = {
			"class": mesh.get_class(),
			"instance_id": mesh.get_instance_id(),
			"triangles": int(faces.size() / 3),
			"surfaces": mesh.get_surface_count(),
			"materials": material_names,
			"instance_count": instance_count,
		}
	else:
		var record: Dictionary = meshes_seen[mesh_key]
		record["instance_count"] = int(record.get("instance_count", 1)) + instance_count
		meshes_seen[mesh_key] = record


static func _collect_material(material: Material, materials_seen: Dictionary, material_names: Array[String]) -> void:
	var key := "%s_%s" % [material.get_class(), str(material.get_instance_id())]
	var label: String = material.resource_name
	if label.is_empty():
		if material is StandardMaterial3D:
			var standard := material as StandardMaterial3D
			label = "%s albedo=%s roughness=%s" % [
				material.get_class(),
				str(standard.albedo_color),
				str(snappedf(standard.roughness, 0.01)),
			]
		else:
			label = material.get_class()
	material_names.append(label)
	if not materials_seen.has(key):
		materials_seen[key] = {
			"class": material.get_class(),
			"label": label,
			"instance_id": material.get_instance_id(),
		}
