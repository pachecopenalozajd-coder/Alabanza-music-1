import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2.57.0";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (body: Record<string, unknown>, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  let admin: ReturnType<typeof createClient> | null = null;
  let analysisId: string | null = null;
  let ownerId: string | null = null;
  try {
    const url = Deno.env.get("SUPABASE_URL");
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    const providerUrl = Deno.env.get("STRA_AI_PROVIDER_URL");
    const providerKey = Deno.env.get("STRA_AI_PROVIDER_KEY");
    if (!url || !anonKey || !serviceKey) return json({ error: "Supabase server configuration is incomplete." }, 500);

    const authorization = req.headers.get("Authorization");
    if (!authorization?.startsWith("Bearer ")) return json({ error: "Authentication required." }, 401);
    const token = authorization.slice(7);
    const authClient = createClient(url, anonKey, {
      global: { headers: { Authorization: "Bearer " + token } },
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: authData, error: authError } = await authClient.auth.getUser(token);
    if (authError || !authData.user) return json({ error: "Invalid session." }, 401);

    const body = await req.json();
    analysisId = typeof body.analysis_id === "string" ? body.analysis_id : null;
    ownerId = authData.user.id;
    if (!analysisId) return json({ error: "analysis_id is required." }, 400);

    admin = createClient(url, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });
    const { data: job, error: jobError } = await admin.from("song_analyses")
      .select("id,user_id,storage_path,original_filename,mime_type,status")
      .eq("id", analysisId).eq("user_id", ownerId).maybeSingle();
    if (jobError || !job) return json({ error: "Analysis job not found." }, 404);

    if (!providerUrl || !providerKey) {
      return json({
        status: "queued",
        code: "provider_not_configured",
        message: "STRA AI is waiting for its private inference provider configuration.",
      }, 202);
    }

    await admin.from("song_analyses").update({
      status: "processing", error_message: null, updated_at: new Date().toISOString(),
    }).eq("id", analysisId).eq("user_id", ownerId);

    const { data: signed, error: signedError } = await admin.storage.from("audio-uploads")
      .createSignedUrl(job.storage_path, 3600);
    if (signedError || !signed?.signedUrl) throw new Error("Could not create a temporary audio URL.");

    const providerResponse = await fetch(providerUrl, {
      method: "POST",
      headers: { "Authorization": "Bearer " + providerKey, "Content-Type": "application/json" },
      body: JSON.stringify({
        analysis_id: analysisId,
        audio_url: signed.signedUrl,
        filename: job.original_filename,
        mime_type: job.mime_type,
        requested_outputs: [
          "key", "bpm", "time_signature", "chords", "structure",
          "instrument_stems", "guitar_tab", "bass_tab", "piano_notation", "musicxml", "midi",
        ],
      }),
    });
    if (!providerResponse.ok) {
      const providerText = (await providerResponse.text()).slice(0, 1000);
      throw new Error("Inference provider returned " + providerResponse.status + ": " + providerText);
    }
    const result = await providerResponse.json();
    if (!result || typeof result !== "object" || Array.isArray(result)) {
      throw new Error("Inference provider returned an invalid result.");
    }

    const { error: saveError } = await admin.from("song_analyses").update({
      status: "completed", analysis_result: result, error_message: null,
      updated_at: new Date().toISOString(),
    }).eq("id", analysisId).eq("user_id", ownerId);
    if (saveError) throw saveError;
    return json({ status: "completed", analysis_id: analysisId, result });
  } catch (error) {
    const message = error instanceof Error ? error.message : "Unexpected analysis error.";
    if (admin && analysisId && ownerId) {
      await admin.from("song_analyses").update({
        status: "failed", error_message: message.slice(0, 1000),
        updated_at: new Date().toISOString(),
      }).eq("id", analysisId).eq("user_id", ownerId);
    }
    return json({ error: message }, 500);
  }
});
