import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const POINTS_BY_STATION_TYPE: Record<string, number> = {
  tutorial: 25,
  descanso: 50,
  donacion: 50,
  hidratacion: 75,
  emergencia: 75,
  meta: 100,
};

async function sha256Hex(input: string): Promise<string> {
  const bytes = new TextEncoder().encode(input);
  const digest = await crypto.subtle.digest("SHA-256", bytes);
  return Array.from(new Uint8Array(digest))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

async function hmacSha256Hex(secret: string, message: string): Promise<string> {
  const enc = new TextEncoder();
  const key = await crypto.subtle.importKey(
    "raw",
    enc.encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"]
  );
  const sig = await crypto.subtle.sign("HMAC", key, enc.encode(message));
  return Array.from(new Uint8Array(sig))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

function timingSafeEqualHex(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) {
    diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  }
  return diff === 0;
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

    const qrSecret = Deno.env.get("QR_SIGNING_SECRET");
    if (!qrSecret) {
      return new Response(
        JSON.stringify({ error: "Servicio QR sin secreto configurado (QR_SIGNING_SECRET)." }),
        { status: 503, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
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
      return new Response(JSON.stringify({ error: "Sesión inválida." }), {
        status: 401,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const userId = userData.user.id;
    const actorHash = await sha256Hex(userId);
    const body = await req.json();

    const estacionCodigo = String(body?.estacion_codigo ?? "").trim();
    const keyId = String(body?.key_id ?? "").trim();
    const ventanaIso = String(body?.ventana_iso ?? "").trim();
    const qrNonce = String(body?.qr_nonce ?? "").trim();
    const firmaHex = String(body?.firma_hex ?? "").trim().toLowerCase();
    const emitidoOfflineAt = String(body?.emitido_offline_at ?? new Date().toISOString());

    if (!estacionCodigo || !keyId || !ventanaIso || !qrNonce || !firmaHex) {
      return new Response(
        JSON.stringify({ error: "Payload QR incompleto (requiere estacion_codigo, key_id, ventana_iso, qr_nonce, firma_hex)." }),
        { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    // 1. Verificar clave institucional activa y estación existente
    const [claveRes, estRes] = await Promise.all([
      adminClient
        .from("estacion_qr_claves")
        .select("key_id, activa, revoked_at")
        .eq("key_id", keyId)
        .maybeSingle(),
      adminClient
        .from("estaciones_ruta")
        .select("id, codigo, nombre, tipo")
        .eq("codigo", estacionCodigo)
        .eq("activa", true)
        .maybeSingle(),
    ]);

    if (!claveRes.data || !claveRes.data.activa || claveRes.data.revoked_at) {
      await adminClient.from("auditoria_seguridad").insert({
        evento_tipo: "qr_firma_invalida",
        severidad: "alta",
        actor_hash: actorHash,
        recurso: "verify-qr-stamp",
        detalle_json: { motivo: "key_id_inactiva_o_inexistente", key_id: keyId },
      });
      return new Response(JSON.stringify({ error: "Clave QR inactiva o no reconocida." }), {
        status: 401,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    if (!estRes.data) {
      return new Response(JSON.stringify({ error: "Estación no encontrada." }), {
        status: 404,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    // 2. Verificar firma criptográfica HMAC-SHA256 en tiempo constante (anti-Quishing / anti-tampering)
    const canonicalMsg = `${estacionCodigo}|${keyId}|${ventanaIso}|${qrNonce}`;
    const expectedSig = await hmacSha256Hex(qrSecret, canonicalMsg);

    if (!timingSafeEqualHex(firmaHex, expectedSig)) {
      await adminClient.from("auditoria_seguridad").insert({
        evento_tipo: "qr_firma_invalida",
        severidad: "alta",
        actor_hash: actorHash,
        recurso: "verify-qr-stamp",
        detalle_json: { estacion_codigo: estacionCodigo, key_id: keyId, qr_nonce: qrNonce },
      });
      return new Response(JSON.stringify({ error: "Firma criptográfica de QR inválida." }), {
        status: 401,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    // 3. Emitir sello + acreditar RUTA-PTS (anti-replay en BD por qr_nonce y unicidad diaria)
    const puntos = POINTS_BY_STATION_TYPE[estRes.data.tipo] ?? 50;
    const payloadSha256 = await sha256Hex(`${userId}|${canonicalMsg}|${puntos}`);

    const { data: sello, error: selloErr } = await adminClient
      .from("pasaporte_sellos")
      .insert({
        user_id: userId,
        estacion_id: estRes.data.id,
        key_id: keyId,
        qr_nonce: qrNonce,
        puntos_ruta_pts: puntos,
        payload_sha256: payloadSha256,
        emitido_offline_at: emitidoOfflineAt,
      })
      .select("id, jornada_fecha, puntos_ruta_pts, payload_sha256, verificado_at")
      .single();

    if (selloErr) {
      if (selloErr.code === "23505") {
        await adminClient.from("auditoria_seguridad").insert({
          evento_tipo: "qr_replay",
          severidad: "alta",
          actor_hash: actorHash,
          recurso: "verify-qr-stamp",
          detalle_json: { estacion_codigo: estacionCodigo, qr_nonce: qrNonce },
        });
        return new Response(
          JSON.stringify({ error: "Sello ya reclamado o QR reutilizado (anti-replay activo)." }),
          { status: 409, headers: { ...corsHeaders, "Content-Type": "application/json" } }
        );
      }
      throw new Error(selloErr.message);
    }

    const { data: resumen } = await userClient
      .from("v_resumen_pasaporte")
      .select("*")
      .eq("user_id", userId)
      .maybeSingle();

    return new Response(
      JSON.stringify({
        ok: true,
        estacion: estRes.data,
        sello,
        resumen_pasaporte: resumen,
      }),
      { status: 201, headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  } catch (err) {
    const message = err instanceof Error ? err.message : "Error interno en verify-qr-stamp";
    return new Response(JSON.stringify({ error: message }), {
      status: 500,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
});
