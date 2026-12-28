-- ============================================================================
-- Migración 03: Store-and-Forward + Anti-Data Poisoning, Telemetría Big Data,
--               Pasaporte del Peregrino (QR + RUTA-PTS) y Lotes Blockchain PoA
-- ============================================================================

-- 1. Reportes ciudadanos offline (Store-and-Forward + Hash Chain + Cuarentena Anti-Poisoning)
CREATE TABLE IF NOT EXISTS public.reportes_estacion (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  client_event_id uuid NOT NULL UNIQUE,
  user_id uuid NOT NULL REFERENCES public.perfiles_seudonimos(id) ON DELETE CASCADE,
  estacion_id bigint REFERENCES public.estaciones_ruta(id) ON DELETE SET NULL,
  tramo_id bigint NOT NULL REFERENCES public.tramos_ruta(id) ON DELETE RESTRICT,
  tipo_reporte text NOT NULL CHECK (tipo_reporte IN (
    'disponible', 'cola_larga', 'sin_agua', 'emergencia_medica', 'deshidratacion', 'extravio'
  )),
  severidad smallint NOT NULL DEFAULT 1 CHECK (severidad BETWEEN 1 AND 3),
  velocidad_estimada_kmh numeric(5,2) CHECK (velocidad_estimada_kmh >= 0),
  es_gps_simulado boolean NOT NULL DEFAULT false,
  prev_event_hash char(64) CHECK (prev_event_hash IS NULL OR prev_event_hash ~ '^[0-9a-f]{64}$'),
  payload_sha256 char(64) NOT NULL CHECK (payload_sha256 ~ '^[0-9a-f]{64}$'),
  firma_ecdsa text NOT NULL,
  estado_validacion text NOT NULL DEFAULT 'cuarentena' CHECK (estado_validacion IN (
    'cuarentena', 'validado', 'rechazado_poisoning', 'rechazado_cinematica', 'rechazado_firma', 'rechazado_mock_gps'
  )),
  tx_hash_blockchain text,
  created_offline_at timestamptz NOT NULL,
  synced_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS reportes_estacion_user_id_idx ON public.reportes_estacion (user_id, created_offline_at DESC);
CREATE INDEX IF NOT EXISTS reportes_estacion_estacion_id_idx ON public.reportes_estacion (estacion_id);
CREATE INDEX IF NOT EXISTS reportes_estacion_tramo_id_idx ON public.reportes_estacion (tramo_id);
CREATE INDEX IF NOT EXISTS reportes_estacion_validacion_idx ON public.reportes_estacion (estado_validacion, created_offline_at DESC);

ALTER TABLE public.reportes_estacion ENABLE ROW LEVEL SECURITY;

-- Los peregrinos solo ven sus propios reportes; toda inserción pasa por Edge Function `sync-batch`
CREATE POLICY reportes_select_own ON public.reportes_estacion
  FOR SELECT TO authenticated
  USING ((SELECT auth.uid()) = user_id);

-- 2. Telemetría agregada por tramo para Big Data (Cero PII, sin user_id ni coordenadas personales)
CREATE TABLE IF NOT EXISTS public.telemetria_tramo (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  tramo_id bigint NOT NULL REFERENCES public.tramos_ruta(id) ON DELETE RESTRICT,
  ventana_10min timestamptz NOT NULL,
  rango_edad text NOT NULL DEFAULT 'no_especificado'
    CHECK (rango_edad IN ('18-29', '30-44', '45-59', '60-74', '75+', 'no_especificado')),
  velocidad_promedio_kmh numeric(5,2) CHECK (velocidad_promedio_kmh BETWEEN 0 AND 15),
  fatiga_nivel smallint CHECK (fatiga_nivel BETWEEN 1 AND 5),
  origen text NOT NULL DEFAULT 'app_telemetria'
    CHECK (origen IN ('ecu911_real', 'clima_gpx_real', 'app_telemetria', 'simulacion_abm')),
  lote_sync_hash char(64) CHECK (lote_sync_hash IS NULL OR lote_sync_hash ~ '^[0-9a-f]{64}$'),
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS telemetria_tramo_tramo_id_idx ON public.telemetria_tramo (tramo_id);
CREATE INDEX IF NOT EXISTS telemetria_tramo_origen_ventana_idx ON public.telemetria_tramo (origen, ventana_10min DESC);

ALTER TABLE public.telemetria_tramo ENABLE ROW LEVEL SECURITY;

CREATE POLICY telemetria_select_auditor ON public.telemetria_tramo
  FOR SELECT TO authenticated
  USING ((SELECT private.has_app_role('auditor')));

-- 3. Pasaporte del Peregrino (Sellos QR firmados + Anti-Replay + Intercambio de Valor RUTA-PTS)
CREATE TABLE IF NOT EXISTS public.pasaporte_sellos (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES public.perfiles_seudonimos(id) ON DELETE CASCADE,
  estacion_id bigint NOT NULL REFERENCES public.estaciones_ruta(id) ON DELETE RESTRICT,
  key_id text NOT NULL REFERENCES public.estacion_qr_claves(key_id) ON DELETE RESTRICT,
  jornada_fecha date NOT NULL DEFAULT CURRENT_DATE,
  qr_nonce text NOT NULL UNIQUE,
  puntos_ruta_pts integer NOT NULL CHECK (puntos_ruta_pts > 0 AND puntos_ruta_pts <= 500),
  payload_sha256 char(64) NOT NULL CHECK (payload_sha256 ~ '^[0-9a-f]{64}$'),
  tx_hash_blockchain text,
  emitido_offline_at timestamptz NOT NULL,
  verificado_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT pasaporte_sello_unico_diario_uq UNIQUE (user_id, estacion_id, jornada_fecha)
);

CREATE INDEX IF NOT EXISTS pasaporte_sellos_user_id_idx ON public.pasaporte_sellos (user_id, verificado_at DESC);
CREATE INDEX IF NOT EXISTS pasaporte_sellos_estacion_id_idx ON public.pasaporte_sellos (estacion_id);
CREATE INDEX IF NOT EXISTS pasaporte_sellos_key_id_idx ON public.pasaporte_sellos (key_id);

ALTER TABLE public.pasaporte_sellos ENABLE ROW LEVEL SECURITY;

CREATE POLICY pasaporte_select_own ON public.pasaporte_sellos
  FOR SELECT TO authenticated
  USING ((SELECT auth.uid()) = user_id);

-- 4. Lotes de Agua (3NF maestro) + Ledger de Transferencias (3NF inmutable PoA anti-doble-gasto)
CREATE TABLE IF NOT EXISTS public.lotes_agua (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  lote_codigo text NOT NULL UNIQUE,
  entidad_origen text NOT NULL CHECK (entidad_origen IN ('GAD_LOJA', 'GAD_CATAMAYO', 'CRUZ_ROJA', 'ECU_911')),
  litros_iniciales integer NOT NULL CHECK (litros_iniciales > 0),
  litros_disponibles integer NOT NULL CHECK (litros_disponibles >= 0),
  custodio_actual text NOT NULL CHECK (custodio_actual IN ('GAD_LOJA', 'GAD_CATAMAYO', 'CRUZ_ROJA', 'ECU_911', 'ESTACION')),
  estacion_actual_id bigint REFERENCES public.estaciones_ruta(id) ON DELETE RESTRICT,
  estado text NOT NULL DEFAULT 'en_bodega'
    CHECK (estado IN ('en_bodega', 'en_transito', 'asignado_estacion', 'agotado', 'anulado')),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT lotes_agua_litros_chk CHECK (litros_disponibles <= litros_iniciales)
);

CREATE INDEX IF NOT EXISTS lotes_agua_estacion_actual_id_idx ON public.lotes_agua (estacion_actual_id);
CREATE INDEX IF NOT EXISTS lotes_agua_estado_idx ON public.lotes_agua (estado);

CREATE TRIGGER trg_lotes_agua_updated_at
  BEFORE UPDATE ON public.lotes_agua
  FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

ALTER TABLE public.lotes_agua ENABLE ROW LEVEL SECURITY;

CREATE POLICY lotes_agua_select_authenticated ON public.lotes_agua
  FOR SELECT TO authenticated
  USING (true);

CREATE TABLE IF NOT EXISTS public.lotes_agua_transferencias (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  lote_id bigint NOT NULL REFERENCES public.lotes_agua(id) ON DELETE RESTRICT,
  entidad_origen text NOT NULL CHECK (entidad_origen IN ('GAD_LOJA', 'GAD_CATAMAYO', 'CRUZ_ROJA', 'ECU_911', 'ESTACION')),
  entidad_destino text NOT NULL CHECK (entidad_destino IN ('GAD_LOJA', 'GAD_CATAMAYO', 'CRUZ_ROJA', 'ECU_911', 'ESTACION')),
  estacion_destino_id bigint REFERENCES public.estaciones_ruta(id) ON DELETE RESTRICT,
  litros_transferidos integer NOT NULL CHECK (litros_transferidos > 0),
  operador_id uuid REFERENCES public.perfiles_seudonimos(id) ON DELETE SET NULL,
  firma_ecdsa text NOT NULL,
  prev_tx_hash char(64) CHECK (prev_tx_hash IS NULL OR prev_tx_hash ~ '^[0-9a-f]{64}$'),
  tx_hash_sha256 char(64) NOT NULL UNIQUE CHECK (tx_hash_sha256 ~ '^[0-9a-f]{64}$'),
  tx_hash_blockchain text,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS lotes_transf_lote_id_idx ON public.lotes_agua_transferencias (lote_id, created_at DESC);
CREATE INDEX IF NOT EXISTS lotes_transf_estacion_dest_idx ON public.lotes_agua_transferencias (estacion_destino_id);
CREATE INDEX IF NOT EXISTS lotes_transf_operador_id_idx ON public.lotes_agua_transferencias (operador_id);

ALTER TABLE public.lotes_agua_transferencias ENABLE ROW LEVEL SECURITY;

CREATE POLICY lotes_transf_select_authenticated ON public.lotes_agua_transferencias
  FOR SELECT TO authenticated
  USING (true);

-- 5. Vistas derivadas SECURITY INVOKER (evitan columnas redundantes -> 3NF estricto y respetan RLS)
CREATE OR REPLACE VIEW public.v_resumen_pasaporte
WITH (security_invoker = true) AS
SELECT
  p.id AS user_id,
  p.alias_seudonimo,
  COUNT(s.id)::integer AS total_sellos,
  COALESCE(SUM(s.puntos_ruta_pts), 0)::integer AS total_ruta_pts,
  MAX(s.verificado_at) AS ultimo_sello_at
FROM public.perfiles_seudonimos p
LEFT JOIN public.pasaporte_sellos s ON s.user_id = p.id
GROUP BY p.id, p.alias_seudonimo;

CREATE OR REPLACE VIEW public.v_estado_estaciones_publico
WITH (security_invoker = true) AS
SELECT
  e.id,
  e.codigo,
  e.nombre,
  e.tipo,
  e.km_ruta,
  e.lat,
  e.lon,
  e.altitud_m,
  e.pendiente_pct,
  e.capacidad_litros,
  e.stock_actual_litros,
  e.estado_saturacion,
  e.espera_estimada_min,
  e.es_escenario_simulado,
  t.codigo AS tramo_codigo,
  t.dificultad AS tramo_dificultad,
  pred.indice_riesgo_hidrico,
  pred.demanda_agua_lh,
  pred.temperatura_c,
  pred.radiacion_uv
FROM public.estaciones_ruta e
JOIN public.tramos_ruta t ON t.id = e.tramo_id
LEFT JOIN LATERAL (
  SELECT pr.indice_riesgo_hidrico, pr.demanda_agua_lh, pr.temperatura_c, pr.radiacion_uv
  FROM public.predicciones_tramo pr
  JOIN public.modelos_ml ml ON ml.id = pr.modelo_id AND ml.activo = true
  WHERE pr.tramo_id = e.tramo_id
  ORDER BY pr.ventana_hora DESC
  LIMIT 1
) pred ON true
WHERE e.activa = true;

-- 6. Semilla inicial de 3 lotes de agua para pruebas de trazabilidad PoA (anti-doble asignación)
INSERT INTO public.lotes_agua (
  lote_codigo, entidad_origen, litros_iniciales, litros_disponibles, custodio_actual, estado
) VALUES
  ('LOTE-AGUA-045', 'GAD_CATAMAYO', 500, 500, 'GAD_CATAMAYO', 'en_bodega'),
  ('LOTE-AGUA-046', 'GAD_LOJA',     450, 450, 'CRUZ_ROJA',    'en_transito'),
  ('LOTE-AGUA-047', 'CRUZ_ROJA',    600, 600, 'CRUZ_ROJA',    'en_bodega')
ON CONFLICT (lote_codigo) DO NOTHING;
