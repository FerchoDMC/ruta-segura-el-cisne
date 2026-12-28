import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "GET, OPTIONS",
};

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

  if (req.method !== "GET") {
    return new Response(JSON.stringify({ error: "Método no permitido. Use GET." }), {
      status: 405,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const supabaseAnonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
    const supabase = createClient(supabaseUrl, supabaseAnonKey);

    const [rutaRes, tramosRes, estacionesRes, modeloRes, clavesRes] = await Promise.all([
      supabase.from("rutas").select("*").eq("codigo", "catamayo_loja").single(),
      supabase.from("tramos_ruta").select("*").order("orden", { ascending: true }),
      supabase.from("v_estado_estaciones_publico").select("*").order("km_ruta", { ascending: true }),
      supabase.from("modelos_ml").select("id, nombre, version, algoritmo, tipo_tarea, artifact_sha256, f1_score, roc_auc, rmse, mape").eq("activo", true).limit(1).maybeSingle(),
      supabase.from("estacion_qr_claves").select("key_id, entidad_emisora, algoritmo, pubkey_hex, created_at").eq("activa", true),
    ]);

    if (rutaRes.error || tramosRes.error || estacionesRes.error) {
      throw new Error(
        rutaRes.error?.message || tramosRes.error?.message || estacionesRes.error?.message || "Error cargando catálogo"
      );
    }

    const payload = {
      schema_version: "1.0.0",
      palette_official: "cumbre_villonaco",
      generated_at: new Date().toISOString(),
      ruta: rutaRes.data,
      tramos: tramosRes.data ?? [],
      estaciones: estacionesRes.data ?? [],
      modelo_ml: modeloRes.data ?? null,
      qr_claves_publicas: clavesRes.data ?? [],
    };

    const checksum_sha256 = await sha256Hex(JSON.stringify(payload));

    return new Response(
      JSON.stringify({
        checksum_sha256,
        ...payload,
      }),
      {
        status: 200,
        headers: {
          ...corsHeaders,
          "Content-Type": "application/json",
          "Cache-Control": "public, max-age=120",
        },
      }
    );
  } catch (err) {
    const message = err instanceof Error ? err.message : "Error interno";
    return new Response(JSON.stringify({ error: message }), {
      status: 500,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
});
