class_name WebXRManager
extends Node

## Gestor de WebXRInterface para Godot 4.
## Funciona de forma independiente al modo ventana y maneja ausencia o error de WebXR.

signal vr_support_checked(supported: bool, message: String)
signal vr_session_changed(active: bool, message: String)

var _webxr_interface: WebXRInterface = null
var _vr_supported: bool = false
var _vr_active: bool = false


func _ready() -> void:
	_detect_webxr()


func is_vr_supported() -> bool:
	return _vr_supported


func is_vr_active() -> bool:
	return _vr_active


func _detect_webxr() -> void:
	if not OS.has_feature("web"):
		vr_support_checked.emit(false, "Modo ventana activo (escritorio). WebXR disponible en exportacion Web HTTPS.")
		return

	var xr_iface: XRInterface = XRServer.find_interface("WebXR")
	if xr_iface == null or not (xr_iface is WebXRInterface):
		vr_support_checked.emit(false, "WebXR no disponible en este navegador. Modo ventana activo.")
		return

	_webxr_interface = xr_iface as WebXRInterface
	_webxr_interface.session_supported.connect(_on_session_supported)
	_webxr_interface.session_started.connect(_on_session_started)
	_webxr_interface.session_ended.connect(_on_session_ended)
	_webxr_interface.session_failed.connect(_on_session_failed)
	_webxr_interface.is_session_supported("immersive-vr")


func enter_vr() -> void:
	if _webxr_interface == null or not _vr_supported:
		vr_session_changed.emit(false, "RV inmersiva no soportada en este dispositivo/contexto.")
		return

	_webxr_interface.session_mode = "immersive-vr"
	_webxr_interface.requested_reference_space_types = "local-floor, bounded-floor, local"
	_webxr_interface.required_features = "local-floor"
	_webxr_interface.optional_features = "bounded-floor"

	if not _webxr_interface.initialize():
		_restore_window_mode("No se pudo iniciar la sesion WebXR (verifique HTTPS y permisos del visor).")


func exit_vr() -> void:
	if _webxr_interface and _vr_active:
		_webxr_interface.uninitialize()
	_restore_window_mode("Modo ventana restaurado.")


func _on_session_supported(session_mode: String, supported: bool) -> void:
	if session_mode != "immersive-vr":
		return
	_vr_supported = supported
	if supported:
		vr_support_checked.emit(true, "WebXR immersive-vr disponible. Pulse 'Entrar en RV'.")
	else:
		vr_support_checked.emit(false, "Navegador sin soporte immersive-vr. Modo ventana activo.")


func _on_session_started() -> void:
	_vr_active = true
	get_viewport().use_xr = true
	vr_session_changed.emit(true, "Sesion WebXR iniciada.")


func _on_session_ended() -> void:
	_restore_window_mode("Sesion WebXR finalizada. Modo ventana restaurado.")


func _on_session_failed(message: String) -> void:
	_restore_window_mode("Error WebXR: %s. Modo ventana restaurado." % message)


func _restore_window_mode(msg: String) -> void:
	_vr_active = false
	if get_viewport():
		get_viewport().use_xr = false
	vr_session_changed.emit(false, msg)
