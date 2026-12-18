class_name HudBasico
extends CanvasLayer

## HUD 2D basico para Modo Ventana (PC/Movil), estado de simulacion, FPS y controles tactiles.

signal enter_vr_pressed
signal touch_move_changed(vec: Vector2)
signal touch_interact_pressed
signal touch_teleport_pressed

@onready var title_label: Label = $PanelSuperior/VBox/TituloLabel
@onready var scenario_label: Label = $PanelSuperior/VBox/EscenarioLabel
@onready var distance_label: Label = $PanelSuperior/VBox/DistanciaLabel
@onready var stamina_bar: ProgressBar = $PanelSuperior/VBox/ResistenciaBar
@onready var fps_label: Label = $PanelSuperior/VBox/FpsLabel
@onready var status_label: Label = $PanelSuperior/VBox/EstadoLabel
@onready var vr_button: Button = $PanelSuperior/VBox/EntrarRvButton
@onready var interact_label: Label = $PromptInteraccion
@onready var inventory_label: Label = $PanelInventario/InventarioLabel
@onready var debug_physics_label: Label = $DebugPhysicsLabel
@onready var fade_rect: ColorRect = $FadeOverlay
@onready var touch_controls: Control = $ControlesTactiles


func _ready() -> void:
	vr_button.pressed.connect(func(): enter_vr_pressed.emit())
	$ControlesTactiles/BtnAdelante.button_down.connect(func(): touch_move_changed.emit(Vector2(0, 1)))
	$ControlesTactiles/BtnAdelante.button_up.connect(func(): touch_move_changed.emit(Vector2.ZERO))
	$ControlesTactiles/BtnAtras.button_down.connect(func(): touch_move_changed.emit(Vector2(0, -1)))
	$ControlesTactiles/BtnAtras.button_up.connect(func(): touch_move_changed.emit(Vector2.ZERO))
	$ControlesTactiles/BtnIzq.button_down.connect(func(): touch_move_changed.emit(Vector2(-1, 0)))
	$ControlesTactiles/BtnIzq.button_up.connect(func(): touch_move_changed.emit(Vector2.ZERO))
	$ControlesTactiles/BtnDer.button_down.connect(func(): touch_move_changed.emit(Vector2(1, 0)))
	$ControlesTactiles/BtnDer.button_up.connect(func(): touch_move_changed.emit(Vector2.ZERO))
	$ControlesTactiles/BtnInteractuar.pressed.connect(func(): touch_interact_pressed.emit())
	$ControlesTactiles/BtnTeletransporte.pressed.connect(func(): touch_teleport_pressed.emit())

	touch_controls.visible = DisplayServer.is_touchscreen_available()
	interact_label.visible = false
	fade_rect.color = Color(0, 0, 0, 0)


func _process(_delta: float) -> void:
	fps_label.text = "FPS: %d" % Engine.get_frames_per_second()


func update_condition(cond: PlayerCondition, scenario_name: String) -> void:
	scenario_label.text = "Escenario: %s (%s) | km %.3f" % [
		scenario_name,
		cond.current_scenario_id,
		cond.current_geo_km
	]
	distance_label.text = "Caminado: %.1f m | Representado: %.1f m" % [
		cond.walked_distance_m,
		cond.virtual_distance_m
	]
	stamina_bar.value = cond.stamina
	inventory_label.text = "Inventario (%d): Botella de agua x1 (preparado)" % cond.inventory_slots.size()


func set_vr_status(supported: bool, message: String) -> void:
	vr_button.disabled = not supported
	vr_button.text = "Entrar en RV" if supported else "RV no disponible"
	status_label.text = message


func set_interaction_prompt(visible_flag: bool, text_str: String) -> void:
	interact_label.visible = visible_flag
	interact_label.text = text_str


func set_physics_debug_text(visible_flag: bool, text_str: String) -> void:
	if debug_physics_label:
		debug_physics_label.visible = visible_flag
		debug_physics_label.text = text_str


func play_fade_transition(on_midpoint: Callable) -> void:
	var tw := create_tween()
	tw.tween_property(fade_rect, "color:a", 1.0, 0.25)
	tw.tween_callback(on_midpoint)
	tw.tween_property(fade_rect, "color:a", 0.0, 0.30)
