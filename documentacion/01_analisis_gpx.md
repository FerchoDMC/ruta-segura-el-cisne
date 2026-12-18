# 01 — Análisis Geoespacial y Procesamiento GPX

**Fuente:** `geodata/raw/catamayo-loja.gpx` (GPX 1.1, Wikiloc, `2026-12-01T16:16:41Z`)  
**Procesador reproducible:** [`tools/process_gpx.py`](file:///C:/Users/ferch/Desktop/Simulacion/tools/process_gpx.py)  
**Pruebas unitarias:** [`tests/test_process_gpx.py`](file:///C:/Users/ferch/Desktop/Simulacion/tests/test_process_gpx.py) (`3/3` OK)  

---

## 1. Métricas globales verificadas

| Métrica | Valor calculado |
| :--- | :--- |
| **Trackpoints** | `2,724` |
| **Waypoints totales** | `12` (`5` de descanso, `7` puntos de interés) |
| **Distancia horizontal geodésica (WGS84 Vincenty)** | `36,003.041 m` (`36.003 km`) |
| **Distancia 3D acumulada** | `36,145.328 m` |
| **Altitud mínima** | `1,270.109 m` |
| **Altitud máxima** | `2,572.683 m` |
| **Desnivel positivo bruto** | `1,365.895 m` |
| **Desnivel negativo bruto** | `687.807 m` |
| **Cambio neto de altitud (inicio -> fin)** | `+678.088 m` (`1,364.536 m` -> `2,042.624 m`) |
| **Anomalías detectadas** | `23` (`22` pendientes brutas > 45%, `1` salto horizontal > 150 m) |

> [!WARNING]
> **Registro en vehículo:** Los timestamps (`15:23:11Z` a `16:16:41Z`) corresponden a un desplazamiento motorizado. Se conservan en los JSON únicamente como trazabilidad histórica y **no deben utilizarse** como parámetros fisiológicos de caminata, consumo de energía ni resistencia.

---

## 2. Evaluación de proyección métrica: UTM Zona 17S (`EPSG:32717`)

- **Ubicación del trazado:** Latitud aproximada `-3.95°` a `-4.00°` (Hemisferio Sur) y longitud `-79.36°` a `-79.23°`.
- **Zona UTM:** $\lfloor (-79.36 + 180) / 6 \rfloor + 1 = 17$, Hemisferio Sur $\rightarrow$ **EPSG:32717 (WGS 84 / UTM zone 17S)**.
- **Meridiano central:** $-81.0^\circ$. La ruta se ubica a $\approx 1.64^\circ - 1.77^\circ$ al este del meridiano central, dentro del rango nominal de $\pm 3^\circ$.
- **Factor de escala en el origen:** `1.00000804` (distorsión lineal $< 0.001\%$, es decir, inferior a `1 cm` por kilómetro).
- **Conclusión:** UTM Zona 17S (`EPSG:32717`) es adecuada y precisa para convertir todas las coordenadas a metros sin requerir proyecciones locales personalizadas.

### Origen local y convención en Godot 4

Para evitar pérdida de precisión en punto flotante de 32 bits (`float` en GPU/Godot) al trabajar con coordenadas UTM de millones de metros, se establece un **origen local documentado en el `trackpoint_0`**:

- **Latitud / Longitud:** `-3.986592`, `-79.358935`
- **Altitud de referencia:** `1,364.536 m`
- **UTM 17S de referencia:** `E = 682,195.381 m`, `N = 9,559,173.230 m`
- **Mapeo en Godot 4 (`1 unidad = 1 metro`):**
  - `X = utm_easting - origin_easting` (`+X` = Este)
  - `Y = ele_m - origin_ele` (`+Y` = Arriba / Elevación)
  - `Z = -(utm_northing - origin_northing)` (`-Z` = Norte, sistema derecho de Godot)

---

## 3. Anomalías GPS detectadas y suavizado

El procesador conserva los valores originales (`lat`, `lon`, `ele_m`) y añade:
- **`ele_smooth_m`:** Elevación suavizada mediante kernel gaussiano en el dominio de la distancia ($\sigma = 35\text{ m}$, radio $105\text{ m}$) para eliminar el ruido de alta frecuencia del altímetro/GPS.
- **`slope_pct` y `slope_deg`:** Calculados sobre `ele_smooth_m`, evitando pendientes irreales en la física de caminata.
- **Anomalías registradas (`23` eventos):**
  - `22` eventos `extreme_raw_slope` ($|\Delta h / \Delta s| > 45\%$) concentrados en tramos cortos con ruido vertical (por ejemplo, índices `11`, `34`–`35`, `46`–`52` con pasos de `5–9 m` y saltos de altitud de `4–9.5 m`).
  - `1` evento `horizontal_jump` ($\Delta s > 150\text{ m}$ en un solo intervalo).

---

## 4. Waypoints asociados al trazado

Cada waypoint se proyectó ortogonalmente sobre la polilínea UTM 17S para obtener su distancia exacta sobre la ruta y desplazamiento lateral (`lateral_offset_m`):

| ID | Nombre | Categoría | Km ruta | Altitud (m) | Offset lateral (m) | Trackpoint cercano |
| :--- | :--- | :--- | :---: | :---: | :---: | :---: |
| `wpt_00` | `descanso 1` | `descanso` | `2.8703` | `1,413.1` | `0.514` | `273` |
| `wpt_01` | `punto 2` | `punto_interes` | `4.4864` | `1,518.9` | `0.766` | `395` |
| `wpt_02` | `punto 3` | `punto_interes` | `9.6290` | `1,889.5` | `2.827` | `809` |
| `wpt_03` | `punto 4` | `punto_interes` | `12.8162` | `2,123.5` | `0.006` | `1111` |
| `wpt_04` | `punto 5` | `punto_interes` | `16.7584` | `2,380.9` | `0.424` | `1400` |
| `wpt_05` | `punto 6: descanso general - misa` | `descanso` | `18.6193` | `2,454.0` | `0.808` | `1514` |
| `wpt_06` | `punto 7` | `punto_interes` | `22.3423` | `2,517.1` | `4.240` | `1724` |
| `wpt_07` | `punto descanso` | `descanso` | `23.3179` | `2,524.5` | `0.000` | `1788` |
| `wpt_08` | `punto 8` | `punto_interes` | `27.0191` | `2,424.3` | `2.765` | `1990` |
| `wpt_09` | `punto descanso 2` | `descanso` | `28.4063` | `2,370.6` | `0.000` | `2065` |
| `wpt_10` | `punto descanso 3` | `descanso` | `31.3427` | `2,246.4` | `0.000` | `2258` |
| `wpt_11` | `punto 9` | `punto_interes` | `31.6768` | `2,244.0` | `0.746` | `2294` |

---

## 5. Segmentos geográficos generados (`13` tramos)

Resumen de los primeros tramos relevantes para la Fase 1 (Escenario A y Escenario B):

- **`seg_00` (`Inicio (Catamayo)` -> `descanso 1`):** `2,868.736 m`, desnivel neto `+38.679 m`, pendiente media `1.348%`.
- **`seg_01` (`descanso 1` -> `punto 2`):** `1,614.897 m`, desnivel neto `+104.953 m`, pendiente media `6.499%` (máx. suavizada `13.652%`).
- **`seg_02` a `seg_12`:** Cubren desde `punto 2` (`km 4.4864`) hasta el final del trazado (`km 36.003`), documentados íntegramente en [`geodata/processed/segments.json`](file:///C:/Users/ferch/Desktop/Simulacion/geodata/processed/segments.json).

---

## 6. Limitación de relieve 3D y preparación para DEM

El archivo GPX proporciona únicamente una **polilínea 1D con elevación longitudinal** a lo largo de la vía. No contiene información topográfica lateral (taludes, quebradas, laderas ni ancho de calzada). Para la primera versión, el terreno circundante se generará de forma procedural a partir del perfil longitudinal; la arquitectura deja desacoplado el proveedor de altura para integrar en fases posteriores un **Modelo Digital de Elevación (DEM)** (por ejemplo, SRTM 30 m o ALOS PALSAR 12.5 m) proyectado igualmente en `EPSG:32717`.
