class_name XrSurvivalPanel
extends Node3D

## Panel 3D de estado e inventario para WebXR. Se abre bajo demanda y queda anclado
## en el mundo (no es hijo de XRCamera3D ni sigue cada movimiento de la cabeza).

const PANEL_DISTANCE_M: float = 1.2
const PANEL_DROP_M: float = 0.3

var _label: Label3D = null
var _panel_open: bool = false
var _xr_active: bool = false
var _camera: XRCamera3D = null
var _last_text: String = ""


func _ready() -> void:
	visible = false
	_build_panel()


func _build_panel() -> void:
	var background_mesh := QuadMesh.new()
	background_mesh.size = Vector2(0.78, 0.56)

	var background_material := StandardMaterial3D.new()
	background_material.albedo_color = Color(0.035, 0.085, 0.13, 0.95)
	background_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	background_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	background_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	background_mesh.material = background_material

	var background := MeshInstance3D.new()
	background.name = "Fondo"
	background.mesh = background_mesh
	add_child(background)

	_label = Label3D.new()
	_label.name = "Texto"
	_label.position = Vector3(0.0, 0.0, 0.006)
	_label.pixel_size = 0.00105
	_label.font_size = 23
	_label.outline_size = 4
	_label.modulate = Color(0.94, 0.97, 1.0, 1.0)
	_label.outline_modulate = Color(0.01, 0.02, 0.04, 1.0)
	_label.width = 700.0
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.text = "RUTA SEGURA EL CISNE\nEstado fisico e inventario\n[Panel cerrado]"
	add_child(_label)


func set_xr_active(active: bool, camera: XRCamera3D) -> void:
	_xr_active = active
	_camera = camera
	_close_panel()


func is_panel_open() -> bool:
	return _panel_open


func toggle_panel(camera: XRCamera3D = null) -> bool:
	if not _xr_active:
		return false
	if _panel_open:
		_close_panel()
		return false
	return _open_panel(camera if camera != null else _camera)


func _open_panel(camera: XRCamera3D) -> bool:
	if camera == null or not is_instance_valid(camera):
		return false
	var camera_pos: Vector3 = camera.global_position
	var forward: Vector3 = -camera.global_transform.basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.0001:
		forward = Vector3.FORWARD
	forward = forward.normalized()
	var panel_pos: Vector3 = camera_pos + forward * PANEL_DISTANCE_M + Vector3.DOWN * PANEL_DROP_M
	global_position = panel_pos
	# +Z del panel mira hacia la camara; el panel no se reparenta ni se mueve con la cabeza.
	look_at(panel_pos + forward, Vector3.UP)
	_panel_open = true
	visible = true
	return true


func _close_panel() -> void:
	_panel_open = false
	visible = false


func get_display_text() -> String:
	return _last_text


func update_panel(cond: PlayerCondition, scenario_name: String, _desktop_inventory_open: bool = true) -> void:
	if _label == null or cond == null:
		return
	var inv: InventoryModel = cond.inventory
	var max_stat: float = cond.config.max_stat_value
	var lines: PackedStringArray = PackedStringArray()
	lines.append("RUTA SEGURA EL CISNE  v0.3.0-dev")
	var scenario_line := "Escenario: %s (%s)" % [scenario_name, cond.current_scenario_id]
	if cond.is_resting:
		scenario_line += "  [DESCANSO ACTIVO]"
	lines.append(scenario_line)
	lines.append("Resistencia %.0f/%.0f | Hidratacion %.0f/%.0f" % [cond.stamina, max_stat, cond.hydration, max_stat])
	lines.append("Energia %.0f/%.0f | Fatiga %.0f/%.0f" % [cond.energy, max_stat, cond.fatigue, max_stat])
	lines.append("Peso %.2f / %.2f kg (carga %.0f%%)" % [
		cond.carried_weight_kg,
		cond.config.max_carried_weight_kg,
		cond.get_load_ratio() * 100.0,
	])
	var warnings: PackedStringArray = PackedStringArray()
	if cond.hydration <= cond.config.low_hydration_warning:
		warnings.append("! HIDRATACION BAJA")
	if cond.energy <= cond.config.low_energy_warning:
		warnings.append("! ENERGIA BAJA")
	if not warnings.is_empty():
		lines.append("  ".join(warnings))
	lines.append("Inventario %d/%d | Espacio seleccionado: %d" % [inv.get_occupied_count(), inv.slot_count, inv.selected_index + 1])
	for i in range(inv.slot_count):
		var slot: Dictionary = inv.get_slot(i)
		var marker := ">" if i == inv.selected_index else " "
		if slot.is_empty():
			lines.append("%s %d: [vacio]" % [marker, i + 1])
		else:
			var definition: ItemDefinition = inv.get_definition_for_slot(i)
			var item_name: String = definition.display_name if definition != null else str(slot.get("item_id", "?"))
			var weight: float = definition.unit_weight_kg if definition != null else 0.0
			lines.append("%s %d: %s (%.2f kg)%s" % [marker, i + 1, item_name, weight, " [SEL]" if i == inv.selected_index else ""])
	lines.append("FPS: %d" % Engine.get_frames_per_second())
	_last_text = "\n".join(lines)
	_label.text = _last_text
