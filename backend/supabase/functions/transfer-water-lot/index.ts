import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const VALID_ENTITIES = new Set(["GAD_LOJA", "GAD_CATAMAYO", "CRUZ_ROJA", "ECU_911", "ESTACION"]);

async function sha256Hex(input: string): Promise<string> {
  const bytes = new TextEncoder().encode(input);
  const digest = await crypto.subtle.digest("SHA-256", bytes);
  return Array.from(new Uint8Array(digest))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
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
      return new Response(JSON.stringify({ error: "Sesión inválida." }), {
        status: 401,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const userId = userData.user.id;
    const actorHash = await sha256Hex(userId);
    const appRole = userData.user.app_metadata?.app_role;

    // Autorización estricta desde app_metadata (NUNCA user_metadata)
    if (appRole !== "operador" && appRole !== "auditor") {
      await adminClient.from("auditoria_seguridad").insert({
        evento_tipo: "rls_violation",
        severidad: "alta",
        actor_hash: actorHash,
        recurso: "transfer-water-lot",
        detalle_json: { motivo: "rol_no_autorizado", app_role: appRole ?? "peregrino" },
      });
      return new Response(
        JSON.stringify({ error: "Acceso denegado: requiere rol operador institucional." }),
        { status: 403, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    const body = await req.json();
    const loteCodigo = String(body?.lote_codigo ?? "").trim().toUpperCase();
    const entidadDestino = String(body?.entidad_destino ?? "").trim().toUpperCase();
    const estacionDestinoCodigo = body?.estacion_destino_codigo ? String(body.estacion_destino_codigo).trim() : null;
    const litrosTransferidos = Number(body?.litros_transferidos ?? 0);
    const firmaEcdsa = String(body?.firma_ecdsa ?? "").trim();

    if (!loteCodigo || !VALID_ENTITIES.has(entidadDestino) || !Number.isInteger(litrosTransferidos) || litrosTransferidos <= 0 || !firmaEcdsa) {
      return new Response(
        JSON.stringify({ error: "Datos inválidos para transferencia de lote de agua." }),
        { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    const { data: lote, error: loteErr } = await adminClient
      .from("lotes_agua")
      .select("*")
      .eq("lote_codigo", loteCodigo)
      .maybeSingle();

    if (loteErr || !lote) {
      return new Response(JSON.stringify({ error: "Lote de agua no encontrado." }), {
        status: 404,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    // Prevención de Doble Gasto / Doble Asignación de Lote
    if (lote.estado === "agotado" || lote.estado === "anulado" || lote.litros_disponibles < litrosTransferidos) {
      await adminClient.from("auditoria_seguridad").insert({
        evento_tipo: "double_spend_lot_blocked",
        severidad: "critica",
        actor_hash: actorHash,
        recurso: "transfer-water-lot",
        detalle_json: {
          lote_codigo: loteCodigo,
          estado: lote.estado,
          litros_disponibles: lote.litros_disponibles,
          litros_solicitados: litrosTransferidos,
        },
      });
      return new Response(
        JSON.stringify({
          error: "Operación bloqueada: posible doble asignación o saldo insuficiente en el lote.",
          litros_disponibles: lote.litros_disponibles,
          estado: lote.estado,
        }),
        { status: 409, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    let estacionDestino = null;
    if (estacionDestinoCodigo) {
      const { data: est } = await adminClient
        .from("estaciones_ruta")
        .select("id, codigo, nombre, capacidad_litros, stock_actual_litros")
        .eq("codigo", estacionDestinoCodigo)
        .maybeSingle();
      if (!est) {
        return new Response(JSON.stringify({ error: "Estación destino no encontrada." }), {
          status: 404,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }
      estacionDestino = est;
    }

    // Encadenar hash previo del ledger del lote (cadena inmutable PoA)
    const { data: prevTx } = await adminClient
      .from("lotes_agua_transferencias")
      .select("tx_hash_sha256")
      .eq("lote_id", lote.id)
      .order("id", { ascending: false })
      .limit(1)
      .maybeSingle();

    const prevHash = prevTx?.tx_hash_sha256 ?? null;
    const nowIso = new Date().toISOString();
    const txHashSha256 = await sha256Hex(
      `${loteCodigo}|${lote.custodio_actual}|${entidadDestino}|${estacionDestinoCodigo ?? "NONE"}|${litrosTransferidos}|${prevHash ?? "GENESIS"}|${nowIso}`
    );

    const nuevosLitrosLote = lote.litros_disponibles - litrosTransferidos;
    const nuevoEstadoLote =
      nuevosLitrosLote === 0
        ? "agotado"
        : entidadDestino === "ESTACION"
        ? "asignado_estacion"
        : "en_transito";

    const { data: txRow, error: txErr } = await adminClient
      .from("lotes_agua_transferencias")
      .insert({
        lote_id: lote.id,
        entidad_origen: lote.custodio_actual,
        entidad_destino: entidadDestino,
        estacion_destino_id: estacionDestino?.id ?? null,
        litros_transferidos: litrosTransferidos,
        operador_id: userId,
        firma_ecdsa: firmaEcdsa,
        prev_tx_hash: prevHash,
        tx_hash_sha256: txHashSha256,
      })
      .select("*")
      .single();

    if (txErr) throw new Error(txErr.message);

    await adminClient
      .from("lotes_agua")
      .update({
        litros_disponibles: nuevosLitrosLote,
        custodio_actual: entidadDestino,
        estacion_actual_id: estacionDestino?.id ?? lote.estacion_actual_id,
        estado: nuevoEstadoLote,
      })
      .eq("id", lote.id);

    let alertaStockMinimo = nuevosLitrosLote / lote.litros_iniciales < 0.2;
    if (estacionDestino) {
      const nuevoStockEst = Math.min(
        estacionDestino.capacidad_litros,
        estacionDestino.stock_actual_litros + litrosTransferidos
      );
      await adminClient
        .from("estaciones_ruta")
        .update({
          stock_actual_litros: nuevoStockEst,
          estado_saturacion: nuevoStockEst > 0 ? "disponible" : "sin_agua",
        })
        .eq("id", estacionDestino.id);
    }

    return new Response(
      JSON.stringify({
        ok: true,
        transferencia: txRow,
        lote_actualizado: {
          lote_codigo: loteCodigo,
          litros_disponibles: nuevosLitrosLote,
          estado: nuevoEstadoLote,
        },
        alerta_stock_minimo: alertaStockMinimo,
      }),
      { status: 201, headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  } catch (err) {
    const message = err instanceof Error ? err.message : "Error interno en transfer-water-lot";
    return new Response(JSON.stringify({ error: message }), {
      status: 500,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
});
