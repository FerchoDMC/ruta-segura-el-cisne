# Backend Supabase — Ruta Segura El Cisne

Backend desplegado en **Supabase** (`PostgreSQL 17.12` + `PostGIS` + `RLS` + `Edge Functions`) para el proyecto integrador **Ruta Segura El Cisne (Tema 7, UIDE Campus Loja)**.

- **Organización:** `Ruta segura`
- **Project Ref:** `unlerugkbhdrsfrkalxa`
- **API URL:** `https://unlerugkbhdrsfrkalxa.supabase.co`
- **Publishable Key (cliente Flutter vía `--dart-define`, nunca en `assets/.env`):** `sb_publishable_eK_ISGXAwg-mX4FXekPqHQ_OFENUjSw`

## Arquitectura 3NF (13 tablas + 2 vistas `SECURITY INVOKER` + 1 RPC PostGIS)

| Capa | Tablas / Vistas | Normalización 3NF y Reglas |
| :--- | :--- | :--- |
| **Geoespacial GPX** (`migrations/20261226201500_01_geoespacial_corredor.sql`) | `rutas` (1), `tramos_ruta` (13), `estaciones_ruta` (14), RPC `estaciones_cercanas()` | PostGIS instalado en esquema `extensions`; índice espacial `GIST` en `estaciones_ruta.geom`; datos cargados desde `catamayo-loja.gpx` (`segments.json` + `scenarios.json`). |
| **Identidad LOPDP, ML y Auditoría** (`migrations/20261226202000_02_identidad_ml_auditoria.sql`) | `perfiles_seudonimos`, `modelos_ml` (1), `predicciones_tramo` (13), `estacion_qr_claves` (1), `auditoria_seguridad` | Cero PII; auto-creación de alias seudónimo vía trigger `on_auth_user_created`; roles autorizados únicamente en `app_metadata` (`private.has_app_role()`); catálogo `modelos_ml` separado en 3NF de `predicciones_tramo`. |
| **Operaciones, Anti-Poisoning, Pasaporte y Blockchain** (`migrations/20261226202800_03_operaciones_antipoisoning_blockchain.sql`) | `reportes_estacion`, `telemetria_tramo`, `pasaporte_sellos`, `lotes_agua` (3), `lotes_agua_transferencias`, vistas `v_resumen_pasaporte` y `v_estado_estaciones_publico` | Cero columnas redundantes (totales del Pasaporte derivados por vista `SECURITY INVOKER`); `lotes_agua` separado del ledger inmutable `lotes_agua_transferencias`; `telemetria_tramo` 100% anónima sin `user_id` ni GPS personal. |

## Edge Functions Desplegadas (`ACTIVE`)

1. **`GET /functions/v1/sync-bundle`** (`verify_jwt: false`): Descarga paquete Offline-First (`ruta`, `tramos`, `estaciones` + predicciones ML, `modelo_ml`, `qr_claves_publicas`) con `checksum_sha256` verificable.
2. **`POST /functions/v1/sync-batch`** (`verify_jwt: true`): Ingesta *Store-and-Forward* con validación anti-`Mock GPS`, detección cinemática de *Impossible Travel* (`> 12 km/h`), verificación de *Hash Chain* local, **cuarentena Anti-Data Poisoning** (consenso `≥ 3` usuarios en 15 min) y telemetría anónima LOPDP.
3. **`POST /functions/v1/verify-qr-stamp`** (`verify_jwt: true`): Verificación criptográfica HMAC-SHA256 en tiempo constante contra *Quishing*, control *anti-replay* (`qr_nonce` + unicidad diaria) y acreditación de `RUTA-PTS`.
   - **Requisito único de configuración:** Definir el secreto `QR_SIGNING_SECRET` en **Supabase Dashboard → Edge Functions → Secrets** antes de firmar códigos QR reales.
4. **`POST /functions/v1/transfer-water-lot`** (`verify_jwt: true`): Solo rol institucional (`app_metadata.app_role = 'operador'` o `'auditor'`), bloqueo de doble asignación (*double-spend*), encadenamiento `prev_tx_hash -> tx_hash_sha256` y alerta automática cuando el stock cae por debajo del 20%.

## Auditoría Verificada (2026-12-27)
- **Supabase Security Advisors (`get_advisors`):** `0` alertas.
- **RLS habilitado:** `13 / 13` tablas en `public`.
- **Foreign Keys sin índice:** `0`.
- **Pruebas HTTP en vivo:** `sync-bundle` (`200 OK` + SHA-256), `sync-batch` sin JWT (`401`), `auditoria_seguridad` y `telemetria_tramo` vía `anon` (`[]`).
