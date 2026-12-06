import { runDriverPhotoCleanup } from "./cleanup.mjs";

// A dedicated secret, never the public anon key, authorizes the scheduler.
// Deploy only with the secret configured in both Edge Functions and Vault.
async function equalSecret(a: string, b: string): Promise<boolean> {
  const encoder = new TextEncoder();
  const [left, right] = await Promise.all([
    crypto.subtle.digest("SHA-256", encoder.encode(a)),
    crypto.subtle.digest("SHA-256", encoder.encode(b)),
  ]);
  const x = new Uint8Array(left), y = new Uint8Array(right);
  let diff = 0;
  for (let i = 0; i < x.length; i++) diff |= x[i] ^ y[i];
  return diff === 0;
}

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return Response.json({ ok: false }, { status: 405 });
  const secret = Deno.env.get("TUKTUK_DRIVER_PHOTO_CLEANUP_SECRET") ?? "";
  const supplied = req.headers.get("x-tuktuk-photo-cleanup-secret") ?? "";
  if (secret.length < 32 || !supplied || !(await equalSecret(secret, supplied))) {
    return Response.json({ ok: false }, { status: 403 });
  }
  const url = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !serviceKey) return Response.json({ ok: false }, { status: 503 });
  try {
    const result = await runDriverPhotoCleanup({ url, serviceKey });
    // Counts only: never log credentials, asset IDs or private paths.
    return Response.json(result, { status: result.ok ? 200 : 503 });
  } catch {
    return Response.json({ ok: false, error: "CLEANUP_RETRY_REQUIRED" }, { status: 503 });
  }
});
