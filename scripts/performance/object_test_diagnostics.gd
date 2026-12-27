class_name ObjectTestDiagnostics
extends RefCounted

## Diagnostico y seleccion del grupo repetido para OBJECT_TEST en e02.
## Selecciona unicamente "VegetacionYRocas" (10 arboles + 8 rocas): son nodos
## exclusivamente visuales sin colisiones, scripts ni pertenencia a interactables.
## "ArbustosMultiMesh" y "MontanasEstilizadas" se contabilizan pero no se ocultan.

const TARGET_NODE_NAME := "VegetacionYRocas"
const TARGET_PATH := "ScenarioGenerator/VegetacionYRocas"
const DIAGNOSED_GROUPS: Array[String] = [
	"VegetacionYRocas", "ArbustosMultiMesh", "MontanasEstilizadas",
]


static func get_target_node(scenario_generator: Node) -> Node3D:
	if scenario_generator == null or not is_instance_valid(scenario_generator):
		return null
	return scenario_generator.get_node_or_null(TARGET_NODE_NAME) as Node3D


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
		"cast_shadow_on_meshes": int(stats.get("cast_shadow_on_meshes", 0)),
		"collision_nodes": int(stats.get("collision_nodes", 0)),
		"script_nodes": int(stats.get("script_nodes", 0)),
		"interactable_nodes": int(stats.get("interactable_nodes", 0)),
		"reason": "ok",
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


static func _collect_group_stats(group: Node) -> Dictionary:
	var stats := {
		"prop_count": group.get_child_count(),
		"tree_count": 0,
		"rock_count": 0,
		"mesh_instance_count": 0,
		"multimesh_instance_count": 0,
		"visible_mesh_instances": 0,
		"cast_shadow_on_meshes": 0,
		"collision_nodes": 0,
		"script_nodes": 0,
		"interactable_nodes": 0,
		"materials": [],
		"mesh_resources": [],
	}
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
		stats["mesh_instance_count"] = int(stats["mesh_instance_count"]) + 1
		if mi.visible:
			stats["visible_mesh_instances"] = int(stats["visible_mesh_instances"]) + 1
		if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			stats["cast_shadow_on_meshes"] = int(stats["cast_shadow_on_meshes"]) + 1
		_collect_mesh(mi.mesh, meshes_seen, materials_seen)
	elif node is MultiMeshInstance3D:
		var mmi := node as MultiMeshInstance3D
		if mmi.multimesh != null:
			stats["multimesh_instance_count"] = int(stats["multimesh_instance_count"]) + int(mmi.multimesh.instance_count)
			stats["mesh_instance_count"] = int(stats["mesh_instance_count"]) + 1
			if mmi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				stats["cast_shadow_on_meshes"] = int(stats["cast_shadow_on_meshes"]) + 1
			_collect_mesh(mmi.multimesh.mesh, meshes_seen, materials_seen)
	for child in node.get_children():
		_scan_node(child, stats, materials_seen, meshes_seen)


static func _collect_mesh(mesh: Mesh, meshes_seen: Dictionary, materials_seen: Dictionary) -> void:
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
			"instance_count": 1,
		}
	else:
		var record: Dictionary = meshes_seen[mesh_key]
		record["instance_count"] = int(record.get("instance_count", 1)) + 1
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
