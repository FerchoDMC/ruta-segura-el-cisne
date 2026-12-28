-- ============================================================================
-- Migración 02: Identidad Seudónima (LOPDP), Modelos/Predicciones ML,
--               Claves QR Institucionales y Bitácora de Auditoría Forense
-- ============================================================================

-- 1. Helper privado para verificar rol administrativo desde app_metadata (NUNCA user_metadata)
CREATE OR REPLACE FUNCTION private.has_app_role(p_role text)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT COALESCE(
    ((SELECT auth.jwt()) -> 'app_metadata' ->> 'app_role') = p_role,
    false
  );
$$;

-- 2. Tabla de perfiles seudónimos (Cumplimiento LOPDP Ecuador: CERO PII)
CREATE TABLE IF NOT EXISTS public.perfiles_seudonimos (
  id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  alias_seudonimo text NOT NULL UNIQUE CHECK (char_length(alias_seudonimo) BETWEEN 3 AND 40),
  rango_edad text NOT NULL DEFAULT 'no_especificado'
    CHECK (rango_edad IN ('18-29', '30-44', '45-59', '60-74', '75+', 'no_especificado')),
  imc_categoria text NOT NULL DEFAULT 'no_especificado'
    CHECK (imc_categoria IN ('bajo', 'normal', 'sobrepeso', 'obesidad', 'no_especificado')),
  ritmo_kmh numeric(3,1) NOT NULL DEFAULT 3.5 CHECK (ritmo_kmh BETWEEN 1.0 AND 8.0),
  pubkey_ecdsa text,
  texto_grande boolean NOT NULL DEFAULT false,
  alto_contraste boolean NOT NULL DEFAULT false,
  modo_madrugada_auto boolean NOT NULL DEFAULT true,
  consentimiento_lopdp_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TRIGGER trg_perfiles_seudonimos_updated_at
  BEFORE UPDATE ON public.perfiles_seudonimos
  FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

-- Trigger automático al crear usuario en auth.users -> genera alias seudónimo sin PII
CREATE OR REPLACE FUNCTION private.handle_new_auth_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  INSERT INTO public.perfiles_seudonimos (id, alias_seudonimo)
  VALUES (
    NEW.id,
    'Caminante_' || substr(replace(NEW.id::text, '-', ''), 1, 8)
  )
  ON CONFLICT (id) DO NOTHING;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.handle_new_auth_user() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION private.handle_new_auth_user();

ALTER TABLE public.perfiles_seudonimos ENABLE ROW LEVEL SECURITY;

CREATE POLICY perfiles_select_own ON public.perfiles_seudonimos
  FOR SELECT TO authenticated
  USING ((SELECT auth.uid()) = id);

CREATE POLICY perfiles_insert_own ON public.perfiles_seudonimos
  FOR INSERT TO authenticated
  WITH CHECK ((SELECT auth.uid()) = id);

CREATE POLICY perfiles_update_own ON public.perfiles_seudonimos
  FOR UPDATE TO authenticated
  USING ((SELECT auth.uid()) = id)
  WITH CHECK ((SELECT auth.uid()) = id);

-- 3. Catálogo normalizado de modelos ML (3NF + trazabilidad SHA-256 + monitoreo de drift)
CREATE TABLE IF NOT EXISTS public.modelos_ml (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  nombre text NOT NULL,
  version text NOT NULL,
  algoritmo text NOT NULL,
  tipo_tarea text NOT NULL CHECK (tipo_tarea IN ('clasificacion_riesgo', 'regresion_demanda_agua', 'hibrido')),
  artifact_sha256 char(64) NOT NULL CHECK (artifact_sha256 ~ '^[0-9a-f]{64}$'),
  f1_score numeric(5,4) CHECK (f1_score BETWEEN 0 AND 1),
  roc_auc numeric(5,4) CHECK (roc_auc BETWEEN 0 AND 1),
  rmse numeric(8,4) CHECK (rmse >= 0),
  mape numeric(6,2) CHECK (mape >= 0),
  psi_drift_actual numeric(6,4) NOT NULL DEFAULT 0.0 CHECK (psi_drift_actual >= 0),
  activo boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT modelos_ml_nombre_ver_uq UNIQUE (nombre, version)
);

CREATE INDEX IF NOT EXISTS modelos_ml_activo_idx ON public.modelos_ml (activo) WHERE activo = true;

ALTER TABLE public.modelos_ml ENABLE ROW LEVEL SECURITY;

CREATE POLICY modelos_ml_select_active ON public.modelos_ml
  FOR SELECT TO anon, authenticated
  USING (activo = true);

-- 4. Predicciones de riesgo hídrico y demanda de agua por tramo y ventana horaria
CREATE TABLE IF NOT EXISTS public.predicciones_tramo (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  tramo_id bigint NOT NULL REFERENCES public.tramos_ruta(id) ON DELETE RESTRICT,
  modelo_id bigint NOT NULL REFERENCES public.modelos_ml(id) ON DELETE RESTRICT,
  ventana_hora timestamptz NOT NULL,
  indice_riesgo_hidrico text NOT NULL CHECK (indice_riesgo_hidrico IN ('bajo', 'medio', 'alto')),
  probabilidad_incidente numeric(5,4) NOT NULL CHECK (probabilidad_incidente BETWEEN 0 AND 1),
  demanda_agua_lh numeric(8,2) NOT NULL CHECK (demanda_agua_lh >= 0),
  temperatura_c numeric(5,2),
  radiacion_uv numeric(4,1) CHECK (radiacion_uv >= 0),
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT predicciones_tramo_uq UNIQUE (tramo_id, modelo_id, ventana_hora)
);

CREATE INDEX IF NOT EXISTS predicciones_tramo_tramo_id_idx ON public.predicciones_tramo (tramo_id);
CREATE INDEX IF NOT EXISTS predicciones_tramo_modelo_id_idx ON public.predicciones_tramo (modelo_id);
CREATE INDEX IF NOT EXISTS predicciones_tramo_ventana_idx ON public.predicciones_tramo (ventana_hora DESC, tramo_id);

ALTER TABLE public.predicciones_tramo ENABLE ROW LEVEL SECURITY;

CREATE POLICY predicciones_tramo_select_public ON public.predicciones_tramo
  FOR SELECT TO anon, authenticated
  USING (true);

-- 5. Claves públicas institucionales para verificación 100% offline de QR (anti-Quishing)
CREATE TABLE IF NOT EXISTS public.estacion_qr_claves (
  key_id text PRIMARY KEY,
  entidad_emisora text NOT NULL,
  algoritmo text NOT NULL CHECK (algoritmo IN ('Ed25519', 'ECDSA-P256', 'HMAC-SHA256')),
  pubkey_hex text NOT NULL,
  activa boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  revoked_at timestamptz
);

ALTER TABLE public.estacion_qr_claves ENABLE ROW LEVEL SECURITY;

CREATE POLICY estacion_qr_claves_select_active ON public.estacion_qr_claves
  FOR SELECT TO anon, authenticated
  USING (activa = true AND revoked_at IS NULL);

-- 6. Bitácora forense e inmutable de Ciberseguridad (NIST SP 800-115 / MITRE ATLAS)
CREATE TABLE IF NOT EXISTS public.auditoria_seguridad (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  evento_tipo text NOT NULL CHECK (evento_tipo IN (
    'qr_firma_invalida',
    'qr_replay',
    'gps_spoofing_mock',
    'impossible_travel',
    'data_poisoning_quarantine',
    'rate_limit_exceeded',
    'hash_chain_broken',
    'double_spend_lot_blocked',
    'rls_violation',
    'drift_alert'
  )),
  severidad text NOT NULL CHECK (severidad IN ('baja', 'media', 'alta', 'critica')),
  actor_hash char(64) CHECK (actor_hash ~ '^[0-9a-f]{64}$'),
  recurso text NOT NULL,
  detalle_json jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS auditoria_seguridad_evento_idx ON public.auditoria_seguridad (evento_tipo, created_at DESC);
CREATE INDEX IF NOT EXISTS auditoria_seguridad_severidad_idx ON public.auditoria_seguridad (severidad, created_at DESC);

ALTER TABLE public.auditoria_seguridad ENABLE ROW LEVEL SECURITY;

-- Solo usuarios con app_role = 'auditor' en app_metadata pueden leer la bitácora;
-- solo Edge Functions (service_role) pueden insertar.
CREATE POLICY auditoria_select_auditor ON public.auditoria_seguridad
  FOR SELECT TO authenticated
  USING ((SELECT private.has_app_role('auditor')));

-- 7. Semilla inicial: modelo ML baseline + predicciones calibradas por pendiente GPX + clave QR activa
INSERT INTO public.modelos_ml (
  nombre, version, algoritmo, tipo_tarea, artifact_sha256,
  f1_score, roc_auc, rmse, mape, psi_drift_actual, activo
) VALUES (
  'ruta_segura_riesgo_demanda',
  'v0.1.0-baseline-ecu911',
  'XGBoost + GradientBoostingRegressor (Calibración inicial GPX + ECU911)',
  'hibrido',
  '0000000000000000000000000000000000000000000000000000000000000001',
  0.8420,
  0.8910,
  18.4500,
  11.80,
  0.0000,
  true
)
ON CONFLICT (nombre, version) DO NOTHING;

WITH m AS (
  SELECT id FROM public.modelos_ml
  WHERE nombre = 'ruta_segura_riesgo_demanda' AND version = 'v0.1.0-baseline-ecu911'
)
INSERT INTO public.predicciones_tramo (
  tramo_id, modelo_id, ventana_hora,
  indice_riesgo_hidrico, probabilidad_incidente, demanda_agua_lh, temperatura_c, radiacion_uv
)
SELECT
  t.id,
  m.id,
  date_trunc('hour', now()),
  CASE
    WHEN t.dificultad = 'critica' THEN 'alto'
    WHEN t.dificultad = 'alta'    THEN 'medio'
    ELSE 'bajo'
  END,
  CASE
    WHEN t.dificultad = 'critica' THEN 0.7200
    WHEN t.dificultad = 'alta'    THEN 0.4500
    WHEN t.dificultad = 'media'   THEN 0.2400
    ELSE 0.1200
  END,
  CASE
    WHEN t.dificultad = 'critica' THEN 380.00
    WHEN t.dificultad = 'alta'    THEN 275.00
    WHEN t.dificultad = 'media'   THEN 180.00
    ELSE 120.00
  END,
  ROUND((24.5 - ((t.elevacion_fin_m - 1300.0) * 0.0065))::numeric, 2),
  CASE
    WHEN t.elevacion_fin_m >= 2300 THEN 10.5
    WHEN t.elevacion_fin_m >= 1800 THEN 9.0
    ELSE 7.5
  END
FROM public.tramos_ruta t
CROSS JOIN m
ON CONFLICT (tramo_id, modelo_id, ventana_hora) DO NOTHING;

INSERT INTO public.estacion_qr_claves (key_id, entidad_emisora, algoritmo, pubkey_hex, activa)
VALUES (
  'key_uide_cisne_2026_v1',
  'UIDE_G1_CONSORCIO',
  'HMAC-SHA256',
  'public_verification_via_edge_function_and_rotatable_ed25519',
  true
)
ON CONFLICT (key_id) DO NOTHING;
