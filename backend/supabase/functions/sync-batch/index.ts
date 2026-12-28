import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const MAX_BATCH_ITEMS = 50;
const MAX_WALKING_SPEED_KMH = 12.0;
const CONSENSUS_MIN_USERS = 3;
const CONSENSUS_WINDOW_MIN = 15;

interface ReporteOffline {
  client_event_id: string;
  estacion_codigo?: string;
  tramo_codigo: string;
  tipo_reporte: string;
  severidad?: number;
  velocidad_estimada_kmh?: number;
  es_gps_simulado?: boolean;
  prev_event_hash?: string | null;
  payload_sha256: string;
  firma_ecdsa: string;
  created_offline_at: string;
}

interface TelemetriaOffline {
  tramo_codigo: string;
  ventana_10min: string;
  velocidad_promedio_kmh?: number;
  fatiga_nivel?: number;
}

async function sha256Hex(input: string): Promise<string> {
  const bytes = new TextEncoder().encode(input);
  const digest = await crypto.subtle.digest("SHA-256", bytes);
  return Array.from(new Uint8Array(digest))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

function roundTo10MinIso(isoStr: string): string {
  const ms = Date.parse(isoStr);
  const safeMs = Number.isNaN(ms) ? Date.now() : ms;
  const bucket = Math.floor(safeMs / (10 * 60 * 1000)) * (10 * 60 * 1000);
  return new Date(bucket).toISOString();
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (req.method !== "POST") {
    return new Response(JSON.stringify({ error: "Método no permitido. Use POST." }), {
      status: 405,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }

  try {
    const authHeader = req.headers.get("Authorization");
    if (!authHeader) {
      return new Response(JSON.stringify({ error: "Token JWT requerido." }), {
        status: 401,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const supabaseAnonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

    const userClient = createClient(supabaseUrl, supabaseAnonKey, {
      global: { headers: { Authorization: authHeader } },
    });
    const adminClient = createClient(supabaseUrl, serviceRoleKey);

    const { data: userData, error: userErr } = await userClient.auth.getUser();
    if (userErr || !userData.user) {
      return new Response(JSON.stringify({ error: "Sesión inválida o expirada." }), {
        status: 401,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const userId = userData.user.id;
    const actorHash = await sha256Hex(userId);
    const body = await req.json();
    const reportes: ReporteOffline[] = Array.isArray(body?.reportes) ? body.reportes : [];
    const telemetria: TelemetriaOffline[] = Array.isArray(body?.telemetria) ? body.telemetria : [];

    if (reportes.length + telemetria.length === 0) {
      return new Response(JSON.stringify({ error: "Lote vacío: envíe reportes y/o telemetria." }), {
        status: 400,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    if (reportes.length + telemetria.length > MAX_BATCH_ITEMS) {
      await adminClient.from("auditoria_seguridad").insert({
        evento_tipo: "rate_limit_exceeded",
        severidad: "alta",
        actor_hash: actorHash,
        recurso: "sync-batch",
        detalle_json: { total_enviados: reportes.length + telemetria.length, limite: MAX_BATCH_ITEMS },
      });
      return new Response(
        JSON.stringify({ error: `Lote excede el máximo de ${MAX_BATCH_ITEMS} eventos por sincronización.` }),
        { status: 429, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    // Cargar catálogos para mapear códigos y verificar cinemática
    const [tramosRes, estRes, perfilRes, lastRepRes] = await Promise.all([
      adminClient.from("tramos_ruta").select("id, codigo, km_inicio, km_fin"),
      adminClient.from("estaciones_ruta").select("id, codigo, tramo_id, km_ruta"),
      adminClient.from("perfiles_seudonimos").select("rango_edad").eq("id", userId).maybeSingle(),
      adminClient
        .from("reportes_estacion")
        .select("tramo_id, created_offline_at, payload_sha256")
        .eq("user_id", userId)
        .in("estado_validacion", ["cuarentena", "validado"])
        .order("created_offline_at", { ascending: false })
        .limit(1)
        .maybeSingle(),
    ]);

    const tramoMap = new Map((tramosRes.data ?? []).map((t) => [t.codigo, t]));
    const tramoById = new Map((tramosRes.data ?? []).map((t) => [t.id, t]));
    const estMap = new Map((estRes.data ?? []).map((e) => [e.codigo, e]));
    const rangoEdad = perfilRes.data?.rango_edad ?? "no_especificado";

    let prevKm: number | null = lastRepRes.data
      ? Number(tramoById.get(lastRepRes.data.tramo_id)?.km_inicio ?? 0)
      : null;
    let prevTimeMs: number | null = lastRepRes.data
      ? Date.parse(lastRepRes.data.created_offline_at)
      : null;
    let expectedPrevHash: string | null = lastRepRes.data?.payload_sha256 ?? null;

    const resultadosReportes: Array<Record<string, unknown>> = [];
    const batchSyncHash = await sha256Hex(JSON.stringify({ actorHash, count: telemetria.length, ts: Date.now() }));

    for (const rep of reportes) {
      const tramo = tramoMap.get(rep.tramo_codigo);
      if (!tramo || !rep.client_event_id || !rep.payload_sha256 || !rep.firma_ecdsa) {
        resultadosReportes.push({
          client_event_id: rep.client_event_id ?? null,
          status: "rechazado_esquema",
        });
        continue;
      }

      const est = rep.estacion_codigo ? estMap.get(rep.estacion_codigo) : null;
      const curKm = est ? Number(est.km_ruta) : Number(tramo.km_inicio);
      const curTimeMs = Date.parse(rep.created_offline_at);

      let estadoValidacion = "cuarentena";
      let motivoRechazo: string | null = null;

      // 1. Defensa Anti-GPS Spoofing (Position.isMocked)
      if (rep.es_gps_simulado === true) {
        estadoValidacion = "rechazado_mock_gps";
        motivoRechazo = "GPS simulado (Mock Location) detectado en dispositivo";
        await adminClient.from("auditoria_seguridad").insert({
          evento_tipo: "gps_spoofing_mock",
          severidad: "alta",
          actor_hash: actorHash,
          recurso: "sync-batch",
          detalle_json: { client_event_id: rep.client_event_id, tramo_codigo: rep.tramo_codigo },
        });
      }

      // 2. Defensa Cinemática Anti-Impossible Travel
      let velCalculada = rep.velocidad_estimada_kmh ?? null;
      if (estadoValidacion === "cuarentena" && prevKm !== null && prevTimeMs !== null && !Number.isNaN(curTimeMs)) {
        const dtHours = Math.abs(curTimeMs - prevTimeMs) / 3_600_000;
        const distKm = Math.abs(curKm - prevKm);
        if (dtHours > 0.001) {
          velCalculada = Number((distKm / dtHours).toFixed(2));
        }
        if ((velCalculada !== null && velCalculada > MAX_WALKING_SPEED_KMH) || (rep.velocidad_estimada_kmh ?? 0) > MAX_WALKING_SPEED_KMH) {
          estadoValidacion = "rechazado_cinematica";
          motivoRechazo = `Velocidad imposible (${velCalculada ?? rep.velocidad_estimada_kmh} km/h > ${MAX_WALKING_SPEED_KMH} km/h)`;
          await adminClient.from("auditoria_seguridad").insert({
            evento_tipo: "impossible_travel",
            severidad: "alta",
            actor_hash: actorHash,
            recurso: "sync-batch",
            detalle_json: {
              client_event_id: rep.client_event_id,
              vel_kmh: velCalculada ?? rep.velocidad_estimada_kmh,
              prev_km: prevKm,
              cur_km: curKm,
            },
          });
        }
      }

      // 3. Verificación de continuidad Hash Chain local (detecta tampering en cola SQLite/Hive)
      if (
        estadoValidacion === "cuarentena" &&
        expectedPrevHash !== null &&
        rep.prev_event_hash &&
        rep.prev_event_hash !== expectedPrevHash
      ) {
        estadoValidacion = "rechazado_firma";
        motivoRechazo = "Ruptura de Hash Chain local (posible manipulación offline)";
        await adminClient.from("auditoria_seguridad").insert({
          evento_tipo: "hash_chain_broken",
          severidad: "critica",
          actor_hash: actorHash,
          recurso: "sync-batch",
          detalle_json: { client_event_id: rep.client_event_id },
        });
      }

      // Inserción idempotente por client_event_id
      const { error: insErr } = await adminClient.from("reportes_estacion").insert({
        client_event_id: rep.client_event_id,
        user_id: userId,
        estacion_id: est?.id ?? null,
        tramo_id: tramo.id,
        tipo_reporte: rep.tipo_reporte,
        severidad: rep.severidad ?? 1,
        velocidad_estimada_kmh: velCalculada,
        es_gps_simulado: Boolean(rep.es_gps_simulado),
        prev_event_hash: rep.prev_event_hash ?? null,
        payload_sha256: rep.payload_sha256.toLowerCase(),
        firma_ecdsa: rep.firma_ecdsa,
        estado_validacion: estadoValidacion,
        created_offline_at: rep.created_offline_at,
      });

      if (insErr) {
        if (insErr.code === "23505") {
          resultadosReportes.push({ client_event_id: rep.client_event_id, status: "duplicado_idempotente" });
          continue;
        }
        resultadosReportes.push({ client_event_id: rep.client_event_id, status: "error", detail: insErr.message });
        continue;
      }

      // 4. Módulo Guardián Anti-Data Poisoning: Consenso >= 3 usuarios distintos en ventana de 15 min
      if (estadoValidacion === "cuarentena") {
        prevKm = curKm;
        prevTimeMs = Number.isNaN(curTimeMs) ? prevTimeMs : curTimeMs;
        expectedPrevHash = rep.payload_sha256.toLowerCase();

        const windowStart = new Date(Date.now() - CONSENSUS_WINDOW_MIN * 60 * 1000).toISOString();
        const { data: corroboraciones } = await adminClient
          .from("reportes_estacion")
          .select("id, user_id")
          .eq("tramo_id", tramo.id)
          .eq("tipo_reporte", rep.tipo_reporte)
          .in("estado_validacion", ["cuarentena", "validado"])
          .gte("created_offline_at", windowStart);

        const distinctUsers = new Set((corroboraciones ?? []).map((r) => r.user_id));
        if (distinctUsers.size >= CONSENSUS_MIN_USERS) {
          const idsToPromote = (corroboraciones ?? []).map((r) => r.id);
          await adminClient
            .from("reportes_estacion")
            .update({ estado_validacion: "validado" })
            .in("id", idsToPromote);
          estadoValidacion = "validado";
        } else {
          await adminClient.from("auditoria_seguridad").insert({
            evento_tipo: "data_poisoning_quarantine",
            severidad: "baja",
            actor_hash: actorHash,
            recurso: "sync-batch",
            detalle_json: {
              tramo_codigo: rep.tramo_codigo,
              tipo_reporte: rep.tipo_reporte,
              corroboradores_actuales: distinctUsers.size,
              umbral_consenso: CONSENSUS_MIN_USERS,
            },
          });
        }
      }

      resultadosReportes.push({
        client_event_id: rep.client_event_id,
        estado_validacion: estadoValidacion,
        motivo: motivoRechazo,
      });
    }

    // Ingesta de telemetría agregada LOPDP (cero PII, cero user_id, cero lat/lon personal)
    const telemetriaRows = telemetria
      .map((item) => {
        const tramo = tramoMap.get(item.tramo_codigo);
        if (!tramo) return null;
        const vel = item.velocidad_promedio_kmh;
        if (vel !== undefined && (vel < 0 || vel > MAX_WALKING_SPEED_KMH)) return null;
        return {
          tramo_id: tramo.id,
          ventana_10min: roundTo10MinIso(item.ventana_10min),
          rango_edad: rangoEdad,
          velocidad_promedio_kmh: vel ?? null,
          fatiga_nivel: item.fatiga_nivel ?? null,
          origen: "app_telemetria",
          lote_sync_hash: batchSyncHash,
        };
      })
      .filter((r) => r !== null);

    let telemetriaInsertada = 0;
    if (telemetriaRows.length > 0) {
      const { error: telErr } = await adminClient.from("telemetria_tramo").insert(telemetriaRows);
      if (!telErr) telemetriaInsertada = telemetriaRows.length;
    }

    return new Response(
      JSON.stringify({
        ok: true,
        reportes_procesados: resultadosReportes.length,
        resultados_reportes: resultadosReportes,
        telemetria_anonima_insertada: telemetriaInsertada,
        lote_sync_hash: batchSyncHash,
      }),
      { status: 200, headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  } catch (err) {
    const message = err instanceof Error ? err.message : "Error interno en sync-batch";
    return new Response(JSON.stringify({ error: message }), {
      status: 500,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
});
