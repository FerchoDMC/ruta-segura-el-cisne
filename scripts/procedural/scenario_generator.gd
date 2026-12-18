class_name ScenarioGenerator
extends Node3D

## Generador procedural de escenarios basado en datos GPX y events.json.
## El relieve lateral es provisional hasta integrar un Modelo Digital de Elevacion (DEM).

const ARBOL_SCENE := preload("res://escenas/entorno/arbol_low_poly.tscn")
const ROCA_SCENE := preload("res://escenas/entorno/roca_low_poly.tscn")
const ESTACION_DESCANSO_SCENE := preload("res://escenas/entorno/estacion_descanso.tscn")
const ESTACION_HIDRATACION_SCENE := preload("res://escenas/entorno/estacion_hidratacion.tscn")

@export var generation_seed: int = 20261201
@export var road_width_m: float = 5.0
@export var road_step_m: float = 2.0

var generated_scenario_id: String = ""
var spawn_local_pos: Vector3 = Vector3.ZERO
var portal_local_pos: Vector3 = Vector3.ZERO
var scenario_bounds_min_z: float = -12.0
var scenario_bounds_max_z: float = 12.0
var current_slope_pct: float = 0.0
var instanced_props_count: int = 0


func generate_from_scenario(repo: RouteRepository, scenario_dict: Dictionary) -> void:
	_clear_children()
	instanced_props_count = 0

	generated_scenario_id = str(scenario_dict.get("id", "e01"))
	var gpx_info: Dictionary = scenario_dict.get("gpx", {})
	var anchor_dist_m: float = float(gpx_info.get("route_dist_m", 0.0))
	var anchor_ele_m: float = float(gpx_info.get("ele_m", 0.0))
	current_slope_pct = float(gpx_info.get("slope_pct", 0.0))

	var walk_before: float = float(scenario_dict.get("walk_before_m", 10.0))
	var walk_after: float = float(scenario_dict.get("walk_after_m", 10.0))

	# Extension visual mas alla del tramo caminable para evitar cortes abruptos
	var visual_before: float = walk_before + 6.0
	var visual_after: float = walk_after + 6.0

	# Convencion local del escenario: jugador avanza hacia -Z (Norte local)
	scenario_bounds_max_z = walk_before
	scenario_bounds_min_z = -walk_after

	var rng := RandomNumberGenerator.new()
	rng.seed = generation_seed + generated_scenario_id.hash()

	_build_road_and_terrain(repo, anchor_dist_m, anchor_ele_m, visual_before, visual_after, rng)
	_place_station(scenario_dict, repo, anchor_dist_m, anchor_ele_m)
	_place_reusable_vegetation_and_rocks(repo, anchor_dist_m, anchor_ele_m, visual_before, visual_after, rng)
	_place_distant_mountains(rng, str(scenario_dict.get("tipo", "descanso")))

	var spawn_z: float = walk_before - 1.5
	var spawn_y: float = _sample_rel_y(repo, anchor_dist_m, anchor_ele_m, -spawn_z) + 0.15
	spawn_local_pos = Vector3(0.0, spawn_y, spawn_z)

	var portal_z: float = -walk_after + 1.0
	var portal_y: float = _sample_rel_y(repo, anchor_dist_m, anchor_ele_m, -portal_z) + 0.03
	portal_local_pos = Vector3(0.0, portal_y, portal_z)


func _sample_rel_y(repo: RouteRepository, anchor_dist_m: float, anchor_ele_m: float, along_m: float) -> float:
	var sample: Dictionary = repo.sample_elevation_at_distance(anchor_dist_m + along_m)
	return float(sample.get("ele_smooth_m", anchor_ele_m)) - anchor_ele_m


func _build_road_and_terrain(
	repo: RouteRepository,
	anchor_dist_m: float,
	anchor_ele_m: float,
	visual_before: float,
	visual_after: float,
	rng: RandomNumberGenerator
) -> void:
	var st_road := SurfaceTool.new()
	st_road.begin(Mesh.PRIMITIVE_TRIANGLES)

	var st_terrain := SurfaceTool.new()
	st_terrain.begin(Mesh.PRIMITIVE_TRIANGLES)

	var half_w: float = road_width_m * 0.5
	var outer_w: float = 26.0
	var steps: int = int(ceil((visual_before + visual_after) / road_step_m))

	var prev_z: float = visual_before
	var prev_y: float = _sample_rel_y(repo, anchor_dist_m, anchor_ele_m, -prev_z)

	for i in range(1, steps + 1):
		var along: float = -visual_before + float(i) * road_step_m
		along = minf(along, visual_after)
		var cur_z: float = -along
		if absf(cur_z - prev_z) < 0.001:
			continue
		var cur_y: float = _sample_rel_y(repo, anchor_dist_m, anchor_ele_m, along)

		# Carretera asfaltada
		_add_quad(
			st_road,
			Vector3(-half_w, prev_y, prev_z),
			Vector3(half_w, prev_y, prev_z),
			Vector3(half_w, cur_y, cur_z),
			Vector3(-half_w, cur_y, cur_z)
		)

		# Bermas y laderas laterales procedurales (provisional sin DEM)
		var hill_l0: float = prev_y + 1.8 + rng.randf_range(-0.25, 0.35)
		var hill_l1: float = cur_y + 1.8 + rng.randf_range(-0.25, 0.35)
		var valley_r0: float = prev_y - 2.2 + rng.randf_range(-0.35, 0.25)
		var valley_r1: float = cur_y - 2.2 + rng.randf_range(-0.35, 0.25)

		# Lado izquierdo (talud ascendente)
		_add_quad(
			st_terrain,
			Vector3(-outer_w, hill_l0, prev_z),
			Vector3(-half_w, prev_y - 0.04, prev_z),
			Vector3(-half_w, cur_y - 0.04, cur_z),
			Vector3(-outer_w, hill_l1, cur_z)
		)
		# Lado derecho (berma amplia para estacion + caida suave)
		_add_quad(
			st_terrain,
			Vector3(half_w, prev_y - 0.04, prev_z),
			Vector3(half_w + 5.5, prev_y - 0.04, prev_z),
			Vector3(half_w + 5.5, cur_y - 0.04, cur_z),
			Vector3(half_w, cur_y - 0.04, cur_z)
		)
		_add_quad(
			st_terrain,
			Vector3(half_w + 5.5, prev_y - 0.04, prev_z),
			Vector3(outer_w, valley_r0, prev_z),
			Vector3(outer_w, valley_r1, cur_z),
			Vector3(half_w + 5.5, cur_y - 0.04, cur_z)
		)

		prev_z = cur_z
		prev_y = cur_y

	st_road.generate_normals()
	var mat_road := StandardMaterial3D.new()
	mat_road.albedo_color = Color(0.20, 0.22, 0.25, 1.0)
	mat_road.roughness = 0.88
	var road_mesh: ArrayMesh = st_road.commit()
	road_mesh.surface_set_material(0, mat_road)

	var road_mi := MeshInstance3D.new()
	road_mi.name = "CarreteraGPX"
	road_mi.mesh = road_mesh
	road_mi.create_trimesh_collision()
	add_child(road_mi)

	st_terrain.generate_normals()
	var mat_terrain := StandardMaterial3D.new()
	mat_terrain.albedo_color = Color(0.32, 0.44, 0.24, 1.0)
	mat_terrain.roughness = 0.95
	var terrain_mesh: ArrayMesh = st_terrain.commit()
	terrain_mesh.surface_set_material(0, mat_terrain)

	var terrain_mi := MeshInstance3D.new()
	terrain_mi.name = "TerrenoProceduralProvisional"
	terrain_mi.mesh = terrain_mesh
	terrain_mi.create_trimesh_collision()
	add_child(terrain_mi)


func _place_station(
	scenario_dict: Dictionary,
	repo: RouteRepository,
	anchor_dist_m: float,
	anchor_ele_m: float
) -> void:
	var tipo: String = str(scenario_dict.get("tipo", "descanso"))
	var station_y: float = _sample_rel_y(repo, anchor_dist_m, anchor_ele_m, 0.0)
	var station_node: Node3D
	if tipo == "hidratacion":
		station_node = ESTACION_HIDRATACION_SCENE.instantiate()
	else:
		station_node = ESTACION_DESCANSO_SCENE.instantiate()
	station_node.name = "Estacion_" + generated_scenario_id
	station_node.position = Vector3(4.6, station_y, 0.0)
	add_child(station_node)
	instanced_props_count += 1


func _place_reusable_vegetation_and_rocks(
	repo: RouteRepository,
	anchor_dist_m: float,
	anchor_ele_m: float,
	visual_before: float,
	visual_after: float,
	rng: RandomNumberGenerator
) -> void:
	# Arboles y rocas reutilizables
	var props_root := Node3D.new()
	props_root.name = "VegetacionYRocas"
	add_child(props_root)

	for i in range(10):
		var along: float = rng.randf_range(-visual_before + 1.0, visual_after - 1.0)
		var y_base: float = _sample_rel_y(repo, anchor_dist_m, anchor_ele_m, along)
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var x_pos: float = side * rng.randf_range(6.8, 13.5)
		var y_offset: float = 0.6 if side < 0 else -0.4

		var arbol: Node3D = ARBOL_SCENE.instantiate()
		arbol.position = Vector3(x_pos, y_base + y_offset, -along)
		var s: float = rng.randf_range(0.85, 1.35)
		arbol.scale = Vector3(s, s, s)
		arbol.rotation.y = rng.randf_range(0.0, TAU)
		props_root.add_child(arbol)
		instanced_props_count += 1

	for j in range(8):
		var along_r: float = rng.randf_range(-visual_before + 1.0, visual_after - 1.0)
		var y_r: float = _sample_rel_y(repo, anchor_dist_m, anchor_ele_m, along_r)
		var x_r: float = rng.randf_range(-11.0, -3.4)
		var roca: Node3D = ROCA_SCENE.instantiate()
		roca.position = Vector3(x_r, y_r + 0.15, -along_r)
		var sr: float = rng.randf_range(0.6, 1.4)
		roca.scale = Vector3(sr, sr, sr)
		roca.rotation.y = rng.randf_range(0.0, TAU)
		props_root.add_child(roca)
		instanced_props_count += 1

	# MultiMeshInstance3D para arbustos low-poly (optimizacion WebGL 2)
	var bush_mesh := SphereMesh.new()
	bush_mesh.radius = 0.45
	bush_mesh.height = 0.65
	bush_mesh.radial_segments = 6
	bush_mesh.rings = 3
	var mat_bush := StandardMaterial3D.new()
	mat_bush.albedo_color = Color(0.22, 0.48, 0.20, 1.0)
	mat_bush.roughness = 0.9
	bush_mesh.material = mat_bush

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = bush_mesh
	mm.instance_count = 16
	for k in range(16):
		var along_b: float = rng.randf_range(-visual_before + 1.0, visual_after - 1.0)
		var y_b: float = _sample_rel_y(repo, anchor_dist_m, anchor_ele_m, along_b)
		var side_b: float = -1.0 if k % 2 == 0 else 1.0
		var x_b: float = side_b * rng.randf_range(3.2, 9.5)
		var t := Transform3D(Basis(), Vector3(x_b, y_b + 0.2, -along_b))
		mm.set_instance_transform(k, t)

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "ArbustosMultiMesh"
	mmi.multimesh = mm
	add_child(mmi)


func _place_distant_mountains(rng: RandomNumberGenerator, tipo: String) -> void:
	var bg := Node3D.new()
	bg.name = "MontanasEstilizadas"
	add_child(bg)

	var mat_mtn := StandardMaterial3D.new()
	mat_mtn.albedo_color = Color(0.26, 0.36, 0.34, 1.0) if tipo == "descanso" else Color(0.23, 0.33, 0.40, 1.0)
	mat_mtn.roughness = 0.95

	for i in range(6):
		var cone := CylinderMesh.new()
		cone.top_radius = 1.2
		cone.bottom_radius = rng.randf_range(16.0, 26.0)
		cone.height = rng.randf_range(18.0, 32.0)
		cone.radial_segments = 6
		cone.material = mat_mtn

		var mi := MeshInstance3D.new()
		mi.mesh = cone
		var angle: float = (float(i) / 6.0) * TAU + 0.35
		var dist: float = rng.randf_range(44.0, 62.0)
		mi.position = Vector3(cos(angle) * dist, cone.height * 0.35 - 4.0, sin(angle) * dist)
		bg.add_child(mi)


func _add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	# Winding horario (CW) visto desde +Y para front-face y normales hacia arriba (+Y) en Godot 4
	st.add_vertex(a)
	st.add_vertex(d)
	st.add_vertex(c)
	st.add_vertex(a)
	st.add_vertex(c)
	st.add_vertex(b)


func _clear_children() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
