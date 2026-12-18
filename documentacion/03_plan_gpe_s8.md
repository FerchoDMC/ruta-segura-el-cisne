# 03 — Plan Técnico GPE S8 y Despliegue WebXR

**Objetivo:** Construir una base reproducible y verificable en web (PC, móvil y Meta Quest vía HTTPS en GitHub Pages) antes de escalar el contenido completo de los 36 km.

---

## 1. Arquitectura de entrada y renderizado dual (Ventana + WebXR)

### Rig unificado del jugador (`escenas/jugador/JugadorHibrido.tscn`)
- **Modo Ventana (PC / Celular):**
  - `CharacterBody3D` con `Camera3D` en primera persona.
  - **PC:** `WASD` / flechas para caminar, ratón (captura opcional al hacer clic) para rotar vista, tecla `T` o clic derecho para teletransporte sobre malla válida.
  - **Celular:** Joystick virtual táctil en pantalla (movimiento) + zona táctil derecha para rotación de cámara + botón táctil de teletransporte/interacción.
- **Modo WebXR (Meta Quest):**
  - `XROrigin3D` + `XRCamera3D` + `XRController3D` izquierdo y derecho.
  - Movimiento híbrido: locomoción continua por thumbstick + raycast parabólico de teletransporte sobre superficie caminable.
  - Al activar la sesión WebXR, se desactiva la `Camera3D` de escritorio y toma control `XRCamera3D`, manteniendo el mismo `PlayerState`.

---

## 2. Integración de `WebXRInterface` y manejo de errores

1. **Detección inicial:** Al arrancar en web (`OS.has_feature("web")`), consultar `XRServer.find_interface("WebXR")`.
2. **Verificación de soporte VR inmersivo:** Llamar a `webxr_interface.is_session_supported("immersive-vr")` y conectar la señal `session_supported(session_mode, supported)`.
3. **Botón `Entrar en RV`:**
   - Visible y habilitado únicamente cuando `supported == true`.
   - En navegadores sin soporte WebXR o contextos no seguros (`http://` distinto de `localhost`), mostrar estado informativo claro sin bloquear el modo ventana.
4. **Ciclo de sesión y errores:**
   - Conectar `session_started`, `session_ended` y `session_failed`.
   - Ante `session_failed` o rechazo de `initialize()`, restaurar automáticamente la cámara de modo ventana y mostrar mensaje diagnóstico en UI.

---

## 3. Telemetría de rendimiento (FPS 2D y FPS 3D)

- **Contador FPS 2D:** `Label` en `CanvasLayer` (esquina superior) visible en modo ventana PC/celular usando `Engine.get_frames_per_second()`.
- **Contador FPS 3D:** `Label3D` (o `SubViewport` ligero) anclado al HUD espacial del visor o muñeca de `XRController3D`, visible únicamente durante sesión WebXR activa para medir rendimiento real dentro de Meta Quest sin depender de herramientas externas.

---

## 4. Configuración de exportación Web y GitHub Pages

| Parámetro de exportación Godot 4 | Valor requerido | Justificación |
| :--- | :--- | :--- |
| **Renderizador** | `Compatibility` (OpenGL ES 3 / WebGL 2) | Máxima compatibilidad en navegadores móviles y Meta Quest Browser. |
| **Thread Support** | **Desactivado (`false`)** | Evita dependencia de `SharedArrayBuffer` y cabeceras COOP/COEP que GitHub Pages no permite configurar nativamente. |
| **VRAM Texture Compression** | `ETC2 / ASTC` (o `S3TC` + fallback) | Reducir consumo de memoria en visor standalone. |
| **Directorio de publicación** | `docs/` (copiado desde `build/web/`) | GitHub Pages sirve `docs/index.html` directamente sobre **HTTPS** en rama `main`. |

---

## 5. Estrategia de versiones y plan priorizado

| Versión | Alcance principal | Estado |
| :--- | :--- | :--- |
| **v0.1.0** | Arquitectura modular, diagnóstico, procesamiento GPX y manifiesto de 14 eventos / 13 enlaces | **Completado (Fase 0)** |
| **v0.2.0** | GPE S8: Prueba WebXR (`Compatibility`, sin Thread Support), publicación HTTPS GitHub Pages, `e01` <-> `e02` y Portal Azul (`#38BDF8`) | **Siguiente hito** |
| **v0.3.0** | Mecánicas de supervivencia (resistencia, hidratación, fatiga e inventario) | Planificado |
| **v0.4.0** | Recorrido completo (`e00`–`e13`, 13 enlaces activos) | Planificado |
| **v0.5.0** | Eventos de emergencia y seguridad (`e04`, `e09`) | Planificado |
| **v0.6.0** | Mejoras visuales low-poly (Blender 5.3.1) y diseño sonoro | Planificado |
| **v1.0.0** | Producto final validado en PC, móvil y Meta Quest | Planificado |

### Pasos inmediatos para v0.2.0 (desarrollador único)
1. **Infraestructura:** Instalar plantillas de exportación `4.8.stable` e inicializar repositorio GitHub con Pages sobre `/docs`.
2. **Prueba de humo WebXR:** Crear `project.godot` (`Compatibility`), rig dual (`Camera3D` + `XROrigin3D`/`XRCamera3D`), botón `Entrar en RV`, FPS 2D/3D y validar en Meta Quest vía HTTPS.
3. **Generación basada en datos (`e01` y `e02`):** Instanciar `e01` (`Descanso 1`) y `e02` (`Punto 2`) desde `geodata/processed/scenarios.json` conectados por `lnk_01`, conservando `PlayerState`.
