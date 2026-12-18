# 02 — Arquitectura Inicial del Proyecto

**Motor:** Godot 4.8 (`GDScript`)  
**Renderizador objetivo:** `Compatibility` (OpenGL ES 3 / WebGL 2)  
**Plataformas:** WebXR (Meta Quest), Escritorio ventana (PC) y Web móvil (controles táctiles)  

---

## 1. Estructura modular de directorios

```text
Simulacion/
├── escenas/
│   ├── nucleo/         # Orquestador principal, gestor de sesiones y transiciones
│   ├── escenarios/     # Escenas de estaciones (Escenario A, Escenario B, etc.)
│   ├── jugador/        # Rig híbrido (primera persona ventana + XROrigin3D)
│   ├── ui/             # HUD 2D, botón Entrar en RV, contador FPS 2D y controles táctiles
│   └── entorno/        # Prefabs reutilizables (portal azul, señalética, mobiliario)
├── scripts/
│   ├── simulacion/     # Lógica pura de estado, resistencia, hidratación, inventario y telemetría
│   ├── geoespacial/    # Carga de JSON procesados, consultas de distancia/pendiente y proveedor de relieve
│   ├── xr/             # Inicialización WebXRInterface, manejo de errores y cambio de modo
│   ├── ui/             # Controladores de HUD, FPS 2D/3D y controles virtuales táctiles
│   └── procedural/     # Generadores de malla de carretera, bermas y terreno local
├── modelos/            # Activos 3D low-poly (.glb/.gltf desde Blender 5.3.1)
├── texturas/           # Texturas ligeras / paletas estilizadas para WebGL 2
├── audio/              # Efectos y ambiente
├── recursos/
│   ├── estaciones/     # Resources (.tres) configurables por estación
│   └── ruta/           # Configuraciones de segmentos y parámetros fisiológicos
├── geodata/
│   ├── raw/            # GPX original inmutable (catamayo-loja.gpx)
│   ├── config/         # Configuración de jugabilidad desacoplada (events.json)
│   └── processed/      # route.json, waypoints.json, elevation_profile.json, segments.json, scenarios.json
├── tools/              # Scripts Python reproducibles (process_gpx.py, build_scenarios.py)
├── tests/              # Pruebas unitarias Python y pruebas de lógica GDScript
├── documentacion/      # Documentos técnicos de fase
├── build/web/          # Salida intermedia de exportación Web
└── docs/               # Publicación estática para GitHub Pages (HTTPS)
```

---

## 2. Separación de responsabilidades (Desacoplamiento estricto)

La arquitectura separa el proyecto en cuatro capas independientes para que la lógica de simulación sea testeable sin escenas 3D ni visor XR:

1. **Capa de Simulación (`scripts/simulacion/`):**
   - `PlayerState` (Resource / RefCounted): almacena `route_distance_m`, `hydration`, `stamina`, `fatigue`, `inventory`, y estadísticas de caminata real (`walked_meters_real`, `skipped_meters_portal`).
   - `SurvivalModel`: calcula el gasto de resistencia e hidratación en función de la **pendiente suavizada** (`slope_pct`), altitud (`ele_m`) y velocidad real de caminata del jugador (nunca de los tiempos del GPX en vehículo).
   - No referencia nodos de UI, cámara ni `WebXRInterface`.
2. **Capa Geoespacial (`scripts/geoespacial/`):**
   - `RouteRepository`: carga `route.json`, `waypoints.json`, `elevation_profile.json` y `segments.json`.
   - `ElevationProvider` (interfaz abstracta): en Fase 1 devuelve la elevación longitudinal interpolada del GPX; en fases futuras permitirá enchufar un proveedor DEM raster sin cambiar la generación procedural ni la simulación.
3. **Capa Procedural (`scripts/procedural/`):**
   - Genera geometría `ArrayMesh` / `SurfaceTool` con colisiones (`ConcavePolygonShape3D` o segmentos convexos) para:
     - **Calzada / carretera:** ancho configurable, peralte/bermas low-poly y pendiente extraída del tramo local.
     - **Terreno lateral:** faldón procedural con ruido determinista suave que evita bordes flotantes, documentado como aproximación mientras no exista DEM.
     - **Estaciones de interés:** plataforma caminable de `10 m` antes y `10 m` después del hito geográfico.
4. **Capa de Presentación y Entrada (`scripts/xr/`, `scripts/ui/`, `escenas/jugador/`):**
   - Traduce entradas de teclado/ratón, controles táctiles o controladores WebXR (`XROrigin3D` / `XRCamera3D`) hacia un vector de intención de movimiento (`MoveIntent`: caminar o teletransportar).
   - Consume señales emitidas por `PlayerState` para actualizar HUD 2D, panel 3D en VR y contadores FPS.

---

## 3. Sistema Basado en Datos y Primera Versión (`e01` <-> `e02`)

### Separación de datos geográficos y jugabilidad
- La configuración de eventos reside en [`geodata/config/events.json`](file:///C:/Users/ferch/Desktop/Simulacion/geodata/config/events.json) (`walk_before_m: 10`, `walk_after_m: 10`, `portal_color: "#38BDF8"`, `14` eventos `e00..e13`).
- El generador [`tools/build_scenarios.py`](file:///C:/Users/ferch/Desktop/Simulacion/tools/build_scenarios.py) cruza esa configuración con los datos exactos del GPX y produce [`geodata/processed/scenarios.json`](file:///C:/Users/ferch/Desktop/Simulacion/geodata/processed/scenarios.json) con **14 escenarios** y **13 enlaces lógicos** (`lnk_00`..`lnk_12`).
- Una única escena plantilla de estación (`EstacionBase.tscn`) instanciará cualquier evento leyendo su entrada en `scenarios.json`, evitando codificar manualmente cada estación.
- **Aviso obligatorio:** Los eventos configurados (`hidratacion`, `donacion`, `emergencia`, `descanso`) son elementos simulados de jugabilidad y **no representan estaciones de asistencia oficiales**.

### Escenarios priorizados para GPE S8 (`v0.2.0`)
- **`e01` — `Descanso 1` (`descanso`):** Anclado a `wpt_00` en `2,870.32 m` (`km 2.8703`, altitud `1,413.1 m`), tramo caminable configurable `±10 m` (`2,860.32 m` a `2,880.32 m`).
- **`e02` — `Punto 2` (`hidratacion`):** Anclado a `wpt_01` en `4,486.411 m` (`km 4.4864`, altitud `1,518.9 m`), tramo caminable configurable `±10 m` (`4,476.411 m` a `4,496.411 m`).
- Los eventos `e00` y `e03`–`e13` quedan preparados en `scenarios.json` (`priority: "deferred"`) sin exigir implementación inmediata.

### Transición mediante Portal Azul (`lnk_01`, `#38BDF8`)
- Distancia geográfica exacta entre `e01` y `e02`: `1,616.091 m`.
- Descontando los segmentos caminables nominales (`10 m` después de `e01` + `10 m` antes de `e02`), la distancia omitida nominal es `1,596.091 m`.
- En tiempo de ejecución, al cruzar el portal azul tras caminar $w$ metros más allá del ancla de origen, se aplica:
  $$\text{distancia\_omitida} = \max(0,\ \text{geographic\_distance\_m} - w - \text{walk\_before\_target\_m})$$
- El `PlayerState` se conserva íntegro durante la transición (hidratación, resistencia, inventario y progreso acumulado en ruta).
