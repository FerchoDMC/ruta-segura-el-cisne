class_name PixelTestRenderer
extends Node

## Alternativa real para PIXEL_TEST en Compatibility.
## En Compatibility, Viewport.scaling_3d_scale no reduce el buffer 3D (se trato
## como no soportado y se verifico empiricamente). Esta clase renderiza la escena
## 3D en un SubViewport de media resolucion y lo muestra escalado bilinealmente
## en un TextureRect; el HUD 2D permanece a resolucion completa.
## No usa CSS ni cambia la ventana del navegador.

const METHOD := "subviewport_3d_half_res_bilinear"
const REQUESTED_SCALE := 0.5

var _active: bool = false
var _requested_scale: float = REQUESTED_SCALE
var _source_camera: Camera3D = null
var _source_was_current: bool = false
var _root_viewport: Viewport = null
var _root_disable_3d_before: bool = false
var _sub_viewport: SubViewport = null
var _sub_camera: Camera3D = null
var _canvas_layer: CanvasLayer = null
var _texture_rect: TextureRect = null
var _last_info: Dictionary = {}


func _ready() -> void:
	set_process(false)


func is_active() -> bool:
	return _active


func get_sub_viewport() -> SubViewport:
	return _sub_viewport


func get_display_layer() -> CanvasLayer:
	return _canvas_layer


func enable(source_camera: Camera3D, scale: float = REQUESTED_SCALE) -> Dictionary:
	if _active:
		disable()
	if source_camera == null or not is_instance_valid(source_camera):
		return _failure_info("camara_origen_no_disponible")
	_requested_scale = clampf(scale, 0.1, 1.0)
	_source_camera = source_camera
	_source_was_current = source_camera.current

	var root_viewport: Viewport = get_viewport()
	if root_viewport == null:
		return _failure_info("viewport_raiz_no_disponible")
	var viewport_size: Vector2i = _get_root_viewport_size()
	if viewport_size.x < 2 or viewport_size.y < 2:
		return _failure_info("resolucion_viewport_invalida")
	var internal_size := _compute_internal_size(viewport_size, _requested_scale)
	if internal_size.x < 1 or internal_size.y < 1:
		return _failure_info("resolucion_interna_invalida")

	_canvas_layer = CanvasLayer.new()
	_canvas_layer.name = "PixelTestDisplayLayer"
	_canvas_layer.layer = -10
	add_child(_canvas_layer)

	_sub_viewport = SubViewport.new()
	_sub_viewport.name = "PixelTestSubViewport"
	_sub_viewport.size = internal_size
	_sub_viewport.own_world_3d = false
	_sub_viewport.transparent_bg = false
	_sub_viewport.handle_input_locally = false
	_sub_viewport.gui_disable_input = true
	_sub_viewport.msaa_3d = Viewport.MSAA_DISABLED
	_sub_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	_sub_viewport.use_taa = false
	_sub_viewport.scaling_3d_scale = 1.0
	_sub_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_sub_viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	add_child(_sub_viewport)

	_sub_camera = Camera3D.new()
	_sub_camera.name = "PixelTestCamera3D"
	_sub_camera.current = true
	_sub_viewport.add_child(_sub_camera)
	_copy_camera_properties(source_camera, _sub_camera)
	_copy_camera_transform(source_camera, _sub_camera)

	_texture_rect = TextureRect.new()
	_texture_rect.name = "PixelTestUpscaleRect"
	_texture_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_texture_rect.anchor_right = 1.0
	_texture_rect.anchor_bottom = 1.0
	_texture_rect.offset_left = 0.0
	_texture_rect.offset_top = 0.0
	_texture_rect.offset_right = 0.0
	_texture_rect.offset_bottom = 0.0
	_texture_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_texture_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_texture_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_texture_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_texture_rect.texture = _sub_viewport.get_texture()
	_canvas_layer.add_child(_texture_rect)

	# Solo el SubViewport debe dibujar la escena 3D durante PIXEL_TEST.
	# Al desactivar la camara principal, Godot promueve automaticamente otra
	# Camera3D hija de la ventana (XRCamera3D) y el viewport raiz seguiria
	# renderizando la escena 3D a resolucion completa. disable_3d en el viewport
	# raiz evita ese render duplicado; el SubViewport conserva su render 3D.
	_root_viewport = root_viewport
	_root_disable_3d_before = root_viewport.disable_3d
	_source_camera.current = false
	root_viewport.disable_3d = true
	_active = true
	set_process(true)
	_last_info = verify()
	return _last_info.duplicate(true)


func verify() -> Dictionary:
	if not _active or _sub_viewport == null or not is_instance_valid(_sub_viewport):
		_last_info = _failure_info("pixel_test_inactivo")
		return _last_info.duplicate(true)
	var viewport_size: Vector2i = _get_root_viewport_size()
	var expected: Vector2i = _compute_internal_size(viewport_size, _requested_scale)
	var reported: Vector2i = _sub_viewport.size
	var texture_size: Vector2 = _sub_viewport.get_texture().get_size() if _sub_viewport.get_texture() != null else Vector2.ZERO
	var actual := Vector2i(int(round(texture_size.x)), int(round(texture_size.y)))
	var effective_scale: float = 0.0
	if viewport_size.x > 0 and viewport_size.y > 0:
		effective_scale = minf(float(actual.x) / float(viewport_size.x), float(actual.y) / float(viewport_size.y))
	var camera_ok: bool = _source_camera != null and is_instance_valid(_source_camera) and not _source_camera.current
	var sub_camera_ok: bool = _sub_camera != null and is_instance_valid(_sub_camera) and _sub_camera.current
	var root_3d_disabled: bool = _root_viewport != null and is_instance_valid(_root_viewport) and bool(_root_viewport.disable_3d)
	var dimensions_ok: bool = actual.x == expected.x and actual.y == expected.y and reported == expected
	var reduced_ok: bool = actual.x > 0 and actual.y > 0 and actual.x < viewport_size.x and actual.y < viewport_size.y
	var scale_ok: bool = absf(effective_scale - _requested_scale) <= 0.01
	var verified: bool = camera_ok and sub_camera_ok and root_3d_disabled and dimensions_ok and reduced_ok and scale_ok
	var detail := "ok"
	if not camera_ok:
		detail = "camara_principal_sigue_activa"
	elif not sub_camera_ok:
		detail = "camara_subviewport_inactiva"
	elif not root_3d_disabled:
		detail = "viewport_raiz_sigue_renderizando_3d"
	elif not dimensions_ok:
		detail = "tamano_textura_%dx%d_esperado_%dx%d" % [actual.x, actual.y, expected.x, expected.y]
	elif not reduced_ok:
		detail = "resolucion_interna_no_reducida"
	elif not scale_ok:
		detail = "escala_efectiva_%s_solicitada_%s" % [str(effective_scale), str(_requested_scale)]
	_last_info = {
		"ok": verified,
		"active": true,
		"method": METHOD,
		"requested_scale": _requested_scale,
		"effective_scale": snappedf(effective_scale, 0.0001),
		"viewport_width": viewport_size.x,
		"viewport_height": viewport_size.y,
		"internal_width": actual.x,
		"internal_height": actual.y,
		"expected_internal_width": expected.x,
		"expected_internal_height": expected.y,
		"pixel_reduction_verified": verified,
		"verification_detail": detail,
		"scaling_3d_scale_prop": snappedf(float(get_viewport().scaling_3d_scale), 0.01),
	}
	return _last_info.duplicate(true)


func get_info() -> Dictionary:
	return _last_info.duplicate(true)


func disable() -> void:
	set_process(false)
	if _source_camera != null and is_instance_valid(_source_camera):
		_source_camera.current = _source_was_current
	if _root_viewport != null and is_instance_valid(_root_viewport):
		_root_viewport.disable_3d = _root_disable_3d_before
	if _sub_viewport != null and is_instance_valid(_sub_viewport):
		_sub_viewport.queue_free()
	if _canvas_layer != null and is_instance_valid(_canvas_layer):
		_canvas_layer.queue_free()
	_sub_viewport = null
	_sub_camera = null
	_canvas_layer = null
	_texture_rect = null
	_source_camera = null
	_root_viewport = null
	_root_disable_3d_before = false
	_active = false
	_last_info = _failure_info("desactivado")


func _process(_delta: float) -> void:
	if not _active:
		return
	if _source_camera == null or not is_instance_valid(_source_camera) or _sub_camera == null or not is_instance_valid(_sub_camera):
		return
	_copy_camera_transform(_source_camera, _sub_camera)
	_copy_camera_properties(_source_camera, _sub_camera)


func _copy_camera_transform(source: Camera3D, target: Camera3D) -> void:
	target.global_transform = source.global_transform


func _copy_camera_properties(source: Camera3D, target: Camera3D) -> void:
	target.fov = source.fov
	target.near = source.near
	target.far = source.far
	target.projection = source.projection
	target.keep_aspect = source.keep_aspect
	target.cull_mask = source.cull_mask


func _get_root_viewport_size() -> Vector2i:
	var root_viewport: Viewport = get_viewport()
	if root_viewport == null:
		return Vector2i.ZERO
	var rect: Rect2 = root_viewport.get_visible_rect()
	return Vector2i(maxi(1, int(round(rect.size.x))), maxi(1, int(round(rect.size.y))))


func _compute_internal_size(viewport_size: Vector2i, scale: float) -> Vector2i:
	return Vector2i(
		maxi(1, int(round(float(viewport_size.x) * scale))),
		maxi(1, int(round(float(viewport_size.y) * scale)))
	)


func _failure_info(detail: String) -> Dictionary:
	return {
		"ok": false,
		"active": _active,
		"method": METHOD,
		"requested_scale": _requested_scale,
		"effective_scale": 0.0,
		"viewport_width": 0,
		"viewport_height": 0,
		"internal_width": 0,
		"internal_height": 0,
		"pixel_reduction_verified": false,
		"verification_detail": detail,
	}
