-- ============================================================================
-- Migración 01: Núcleo Geoespacial (PostGIS) y Catálogo Real GPX Catamayo–Loja
-- Proyecto Integrador: Ruta Segura El Cisne (Tema 7 — UIDE Semestre 6)
-- ============================================================================

-- 1. Esquemas y extensión PostGIS en esquema `extensions` (buena práctica Supabase)
CREATE SCHEMA IF NOT EXISTS extensions;
CREATE SCHEMA IF NOT EXISTS private;

REVOKE ALL ON SCHEMA private FROM PUBLIC;
GRANT USAGE ON SCHEMA extensions TO anon, authenticated, service_role;

CREATE EXTENSION IF NOT EXISTS postgis WITH SCHEMA extensions;

-- 2. Función genérica de auditoría temporal (`updated_at`)
CREATE OR REPLACE FUNCTION private.set_updated_at()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$;

-- 3. Tabla maestra de rutas (3NF: evita repetir metadatos de corredor en tramos/estaciones)
CREATE TABLE IF NOT EXISTS public.rutas (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  codigo text NOT NULL UNIQUE,
  nombre text NOT NULL,
  via_referencia text NOT NULL,
  distancia_total_m numeric(10,3) NOT NULL CHECK (distancia_total_m > 0),
  altitud_min_m numeric(8,2) NOT NULL,
  altitud_max_m numeric(8,2) NOT NULL,
  ganancia_bruta_m numeric(8,2) NOT NULL,
  gpx_fuente text NOT NULL,
  disclaimer_academico text NOT NULL,
  activa boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT rutas_altitud_chk CHECK (altitud_max_m >= altitud_min_m)
);

CREATE TRIGGER trg_rutas_updated_at
  BEFORE UPDATE ON public.rutas
  FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

-- 4. Tabla de tramos reales del corredor (13 segmentos GPX procesados)
CREATE TABLE IF NOT EXISTS public.tramos_ruta (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  ruta_id bigint NOT NULL REFERENCES public.rutas(id) ON DELETE RESTRICT,
  codigo text NOT NULL UNIQUE,
  orden smallint NOT NULL CHECK (orden >= 0),
  desde_nombre text NOT NULL,
  hasta_nombre text NOT NULL,
  km_inicio numeric(6,3) NOT NULL CHECK (km_inicio >= 0),
  km_fin numeric(6,3) NOT NULL,
  longitud_m numeric(9,3) NOT NULL CHECK (longitud_m > 0),
  elevacion_inicio_m numeric(7,2) NOT NULL,
  elevacion_fin_m numeric(7,2) NOT NULL,
  pendiente_media_pct numeric(6,3) NOT NULL,
  pendiente_max_pct numeric(6,3) NOT NULL,
  dificultad text NOT NULL CHECK (dificultad IN ('baja', 'media', 'alta', 'critica')),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT tramos_km_chk CHECK (km_fin > km_inicio),
  CONSTRAINT tramos_ruta_orden_uq UNIQUE (ruta_id, orden)
);

CREATE INDEX IF NOT EXISTS tramos_ruta_ruta_id_idx ON public.tramos_ruta (ruta_id);
CREATE INDEX IF NOT EXISTS tramos_ruta_km_idx ON public.tramos_ruta (ruta_id, km_inicio, km_fin);

CREATE TRIGGER trg_tramos_ruta_updated_at
  BEFORE UPDATE ON public.tramos_ruta
  FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

-- 5. Tabla de estaciones / escenarios GPX reales (e00..e13)
CREATE TABLE IF NOT EXISTS public.estaciones_ruta (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  ruta_id bigint NOT NULL REFERENCES public.rutas(id) ON DELETE RESTRICT,
  tramo_id bigint NOT NULL REFERENCES public.tramos_ruta(id) ON DELETE RESTRICT,
  codigo text NOT NULL UNIQUE,
  nombre text NOT NULL,
  tipo text NOT NULL CHECK (tipo IN ('tutorial', 'descanso', 'hidratacion', 'donacion', 'emergencia', 'meta')),
  km_ruta numeric(6,3) NOT NULL CHECK (km_ruta >= 0),
  lat numeric(9,6) NOT NULL CHECK (lat BETWEEN -90 AND 90),
  lon numeric(9,6) NOT NULL CHECK (lon BETWEEN -180 AND 180),
  geom extensions.geography(Point, 4326) NOT NULL,
  altitud_m numeric(7,2) NOT NULL,
  pendiente_pct numeric(6,3) NOT NULL,
  capacidad_litros integer NOT NULL DEFAULT 0 CHECK (capacidad_litros >= 0),
  stock_actual_litros integer NOT NULL DEFAULT 0 CHECK (stock_actual_litros >= 0),
  estado_saturacion text NOT NULL DEFAULT 'disponible'
    CHECK (estado_saturacion IN ('disponible', 'moderada', 'saturada', 'sin_agua', 'informativa')),
  espera_estimada_min smallint NOT NULL DEFAULT 0 CHECK (espera_estimada_min >= 0),
  es_escenario_simulado boolean NOT NULL DEFAULT true,
  activa boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT estaciones_stock_cap_chk CHECK (stock_actual_litros <= capacidad_litros)
);

CREATE INDEX IF NOT EXISTS estaciones_ruta_ruta_id_idx ON public.estaciones_ruta (ruta_id);
CREATE INDEX IF NOT EXISTS estaciones_ruta_tramo_id_idx ON public.estaciones_ruta (tramo_id);
CREATE INDEX IF NOT EXISTS estaciones_ruta_tipo_idx ON public.estaciones_ruta (tipo);
CREATE INDEX IF NOT EXISTS estaciones_ruta_geom_gix ON public.estaciones_ruta USING gist (geom);

CREATE TRIGGER trg_estaciones_ruta_updated_at
  BEFORE UPDATE ON public.estaciones_ruta
  FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

-- 6. Seguridad RLS (Catálogo público solo lectura para descarga Offline-First)
ALTER TABLE public.rutas ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tramos_ruta ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.estaciones_ruta ENABLE ROW LEVEL SECURITY;

CREATE POLICY rutas_select_public ON public.rutas
  FOR SELECT TO anon, authenticated
  USING (activa = true);

CREATE POLICY tramos_ruta_select_public ON public.tramos_ruta
  FOR SELECT TO anon, authenticated
  USING (true);

CREATE POLICY estaciones_ruta_select_public ON public.estaciones_ruta
  FOR SELECT TO anon, authenticated
  USING (activa = true);

-- 7. RPC geoespacial SECURITY INVOKER: estaciones más cercanas al peregrino
CREATE OR REPLACE FUNCTION public.estaciones_cercanas(
  p_lat double precision,
  p_lon double precision,
  p_tipo text DEFAULT NULL,
  p_limite integer DEFAULT 5
)
RETURNS TABLE (
  id bigint,
  codigo text,
  nombre text,
  tipo text,
  km_ruta numeric,
  altitud_m numeric,
  pendiente_pct numeric,
  estado_saturacion text,
  stock_actual_litros integer,
  capacidad_litros integer,
  espera_estimada_min smallint,
  distancia_m numeric
)
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = public, extensions
AS $$
  SELECT
    e.id,
    e.codigo,
    e.nombre,
    e.tipo,
    e.km_ruta,
    e.altitud_m,
    e.pendiente_pct,
    e.estado_saturacion,
    e.stock_actual_litros,
    e.capacidad_litros,
    e.espera_estimada_min,
    ROUND(
      extensions.ST_Distance(
        e.geom,
        extensions.ST_SetSRID(extensions.ST_MakePoint(p_lon, p_lat), 4326)::extensions.geography
      )::numeric,
      1
    ) AS distancia_m
  FROM public.estaciones_ruta e
  WHERE e.activa = true
    AND (p_tipo IS NULL OR e.tipo = p_tipo)
  ORDER BY e.geom <-> extensions.ST_SetSRID(extensions.ST_MakePoint(p_lon, p_lat), 4326)::extensions.geography
  LIMIT LEAST(GREATEST(p_limite, 1), 20);
$$;

-- 8. Carga inicial de datos reales GPX (catamayo-loja.gpx -> segments.json & scenarios.json)
INSERT INTO public.rutas (
  codigo, nombre, via_referencia, distancia_total_m,
  altitud_min_m, altitud_max_m, ganancia_bruta_m,
  gpx_fuente, disclaimer_academico
) VALUES (
  'catamayo_loja',
  'Corredor Catamayo – Loja (Romería de El Cisne)',
  'Vía E50 · Ascenso Cerro Villonaco',
  36003.041,
  1270.11,
  2572.68,
  1365.90,
  'catamayo-loja.gpx (UTM 17S)',
  'Estudio académico de escenarios y jugabilidad (UIDE Grupo 1). Los puntos configurados no representan estaciones oficiales del operativo.'
)
ON CONFLICT (codigo) DO NOTHING;

WITH r AS (SELECT id FROM public.rutas WHERE codigo = 'catamayo_loja')
INSERT INTO public.tramos_ruta (
  ruta_id, codigo, orden, desde_nombre, hasta_nombre,
  km_inicio, km_fin, longitud_m,
  elevacion_inicio_m, elevacion_fin_m,
  pendiente_media_pct, pendiente_max_pct, dificultad
)
SELECT r.id, v.codigo, v.orden, v.desde_nombre, v.hasta_nombre,
       v.km_inicio, v.km_fin, v.longitud_m,
       v.elevacion_inicio_m, v.elevacion_fin_m,
       v.pendiente_media_pct, v.pendiente_max_pct, v.dificultad
FROM r
CROSS JOIN (VALUES
  ('seg_00',  0, 'Inicio (Catamayo)',                 'Descanso 1',                       0.000,  2.869, 2868.736, 1364.54, 1403.22,  1.348, 14.061, 'media'),
  ('seg_01',  1, 'Descanso 1',                        'Punto 2',                          2.869,  4.484, 1614.897, 1403.22, 1508.17,  6.499, 13.652, 'alta'),
  ('seg_02',  2, 'Punto 2',                           'Punto 3',                          4.484,  9.626, 5142.551, 1508.17, 1874.01,  7.114, 14.017, 'critica'),
  ('seg_03',  3, 'Punto 3',                           'Punto 4',                          9.626, 12.818, 3191.300, 1874.01, 2110.20,  7.400, 19.510, 'critica'),
  ('seg_04',  4, 'Punto 4',                           'Punto 5',                         12.818, 16.757, 3939.600, 2110.20, 2355.40,  6.220, 17.030, 'critica'),
  ('seg_05',  5, 'Punto 5',                           'Descanso general - misa',         16.757, 18.619, 1862.300, 2355.40, 2437.70,  4.420, 25.410, 'critica'),
  ('seg_06',  6, 'Descanso general - misa',           'Punto 7',                         18.619, 22.342, 3723.000, 2437.70, 2517.00,  2.130,  9.560, 'alta'),
  ('seg_07',  7, 'Punto 7',                           'Punto descanso',                  22.342, 23.318,  975.600, 2517.00, 2506.00, -1.130,  9.780, 'media'),
  ('seg_08',  8, 'Punto descanso',                    'Punto 8',                         23.318, 27.017, 3699.100, 2506.00, 2432.70, -1.980, 13.860, 'media'),
  ('seg_09',  9, 'Punto 8',                           'Punto descanso 2',                27.017, 28.406, 1389.300, 2432.70, 2398.60, -2.450,  0.030, 'baja'),
  ('seg_10', 10, 'Punto descanso 2',                  'Punto descanso 3',                28.406, 31.343, 2936.400, 2398.60, 2244.90, -5.240,  9.230, 'media'),
  ('seg_11', 11, 'Punto descanso 3',                  'Punto 9',                         31.343, 31.676,  333.100, 2244.90, 2245.90,  0.310,  3.840, 'baja'),
  ('seg_12', 12, 'Punto 9',                           'Llegada (Loja)',                  31.676, 36.003, 4327.300, 2245.90, 2042.60, -4.700,  4.180, 'baja')
) AS v(codigo, orden, desde_nombre, hasta_nombre, km_inicio, km_fin, longitud_m, elevacion_inicio_m, elevacion_fin_m, pendiente_media_pct, pendiente_max_pct, dificultad)
ON CONFLICT (codigo) DO NOTHING;

WITH r AS (SELECT id FROM public.rutas WHERE codigo = 'catamayo_loja')
INSERT INTO public.estaciones_ruta (
  ruta_id, tramo_id, codigo, nombre, tipo, km_ruta,
  lat, lon, geom, altitud_m, pendiente_pct,
  capacidad_litros, stock_actual_litros, estado_saturacion, espera_estimada_min
)
SELECT
  r.id,
  t.id,
  v.codigo, v.nombre, v.tipo, v.km_ruta,
  v.lat, v.lon,
  extensions.ST_SetSRID(extensions.ST_MakePoint(v.lon, v.lat), 4326)::extensions.geography,
  v.altitud_m, v.pendiente_pct,
  v.capacidad_litros, v.stock_actual_litros, v.estado_saturacion, v.espera_estimada_min
FROM r
CROSS JOIN (VALUES
  ('seg_00', 'e00', 'Inicio (Catamayo)',       'tutorial',    0.000, -3.986592, -79.358935, 1364.54, -0.57,   0,   0, 'informativa', 0),
  ('seg_00', 'e01', 'Descanso 1',              'descanso',    2.870, -3.981030, -79.345107, 1404.57, 13.65, 150, 150, 'disponible',  2),
  ('seg_01', 'e02', 'Punto 2 · Hidratación',   'hidratacion', 4.486, -3.982125, -79.334738, 1511.07, 12.05, 450, 420, 'disponible',  3),
  ('seg_02', 'e03', 'Punto 3 · Donación',      'donacion',    9.629, -4.004655, -79.312115, 1874.54,  7.10, 450, 380, 'disponible',  4),
  ('seg_03', 'e04', 'Punto 4 · Socorro',       'emergencia', 12.816, -3.994648, -79.306908, 2110.60,  3.33, 300, 290, 'disponible',  2),
  ('seg_04', 'e05', 'Punto 5 · Hidratación',   'hidratacion',16.758, -3.989657, -79.279615, 2355.52,  0.06, 450, 310, 'moderada',    6),
  ('seg_05', 'e06', 'Descanso General · Misa', 'descanso',   18.619, -3.981898, -79.279855, 2442.40,  9.56, 300, 260, 'moderada',    5),
  ('seg_06', 'e07', 'Punto 7 · Donación',      'donacion',   22.342, -3.958335, -79.274848, 2514.47, -3.73, 450, 400, 'disponible',  3),
  ('seg_07', 'e08', 'Punto Descanso Cumbre',   'descanso',   23.318, -3.952588, -79.272055, 2506.50,  9.78, 150, 140, 'disponible',  2),
  ('seg_08', 'e09', 'Punto 8 · Socorro',       'emergencia', 27.019, -3.970635, -79.259368, 2431.72, -7.24, 300, 280, 'disponible',  2),
  ('seg_09', 'e10', 'Punto Descanso 2',        'descanso',   28.406, -3.965182, -79.249840, 2398.93, -1.47, 150, 150, 'disponible',  1),
  ('seg_10', 'e11', 'Punto Descanso 3',        'descanso',   31.343, -3.983302, -79.239293, 2244.61,  3.84, 150, 150, 'disponible',  1),
  ('seg_11', 'e12', 'Punto 9 · Hidratación',   'hidratacion',31.677, -3.982887, -79.236337, 2245.98, -0.32, 450, 410, 'disponible',  3),
  ('seg_12', 'e13', 'Llegada (Loja)',          'meta',       36.003, -3.978087, -79.204358, 2042.52, -0.84,   0,   0, 'informativa', 0)
) AS v(tramo_cod, codigo, nombre, tipo, km_ruta, lat, lon, altitud_m, pendiente_pct, capacidad_litros, stock_actual_litros, estado_saturacion, espera_estimada_min)
JOIN public.tramos_ruta t ON t.codigo = v.tramo_cod
ON CONFLICT (codigo) DO NOTHING;
