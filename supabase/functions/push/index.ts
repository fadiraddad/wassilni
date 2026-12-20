// «push»: sends one row of public.notifications to the user's phones through
// Firebase Cloud Messaging (HTTP v1). Called by the notifications_push trigger.
//
// Secrets (set by the «Connect real backend» workflow, never in the code):
//   FIREBASE_SERVICE_ACCOUNT  the Firebase service-account JSON
//   PUSH_SECRET               shared with the database trigger
// SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY are provided by Supabase.

const SB_URL = Deno.env.get("SUPABASE_URL")!;
const SB_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const PUSH_SECRET = Deno.env.get("PUSH_SECRET") ?? "";

type ServiceAccount = { project_id: string; client_email: string; private_key: string };

// Android notification channels made by the apps (see MainActivity.kt).
// The channel decides the sound when the app is closed.
const CHANNELS: Record<string, string> = { new_order: "new_orders", dispatch: "dispatch_offers" };
// Recorded sounds in the apps (res/raw): the store's new-order alert and the captain's new task.
const SOUNDS: Record<string, string> = { new_order: "new_order", dispatch: "dispatch" };
const TITLES: Record<string, string> = { new_order: "هناك طلب من وصّللي قيد الانتظار" };

let cachedToken: { value: string; expires: number } | null = null;

function b64url(data: ArrayBuffer | string): string {
  const bytes = typeof data === "string" ? new TextEncoder().encode(data) : new Uint8Array(data);
  let s = "";
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

async function googleToken(sa: ServiceAccount): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  if (cachedToken && cachedToken.expires > now + 60) return cachedToken.value;
  const header = b64url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claims = b64url(JSON.stringify({
    iss: sa.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  }));
  const pem = sa.private_key.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey(
    "pkcs8", der, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"],
  );
  const sig = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(`${header}.${claims}`));
  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: `${header}.${claims}.${b64url(sig)}`,
    }),
  });
  const json = await res.json();
  if (!res.ok) throw new Error(`google token: ${res.status} ${JSON.stringify(json)}`);
  cachedToken = { value: json.access_token, expires: now + (json.expires_in ?? 3600) };
  return cachedToken.value;
}

async function db(path: string, init: RequestInit = {}) {
  const res = await fetch(`${SB_URL}/rest/v1/${path}`, {
    ...init,
    headers: { apikey: SB_KEY, Authorization: `Bearer ${SB_KEY}`, "Content-Type": "application/json", ...init.headers },
  });
  if (!res.ok) throw new Error(`db ${path}: ${res.status} ${await res.text()}`);
  return res.status === 204 ? null : res.json();
}

async function handle(req: Request): Promise<Response> {
  if (!PUSH_SECRET || req.headers.get("x-push-secret") !== PUSH_SECRET) {
    return new Response("forbidden", { status: 403 });
  }
  const saRaw = Deno.env.get("FIREBASE_SERVICE_ACCOUNT");
  if (!saRaw) return new Response("firebase not configured", { status: 503 });
  const sa: ServiceAccount = JSON.parse(saRaw);

  type Note = { id: string; user_id: string; title: string; body: string; data: Record<string, unknown> };
  const payload = await req.json();
  let n: Note | undefined;
  if (payload.direct) {
    // a reminder sent straight from the database (not saved in the inbox),
    // e.g. «the order is still waiting» every 30 seconds
    n = { id: "", ...payload.direct };
  } else {
    const rows = await db(`notifications?id=eq.${encodeURIComponent(payload.notification_id)}&select=id,user_id,title,body,data`);
    n = rows?.[0];
  }
  if (!n) return new Response("no such notification", { status: 404 });
  const tokens: { token: string }[] = await db(`device_tokens?user_id=eq.${n.user_id}&select=token`);
  if (!tokens.length) return Response.json({ sent: 0 });

  const data: Record<string, string> = n.id ? { notification_id: n.id } : {};
  for (const [k, v] of Object.entries(n.data ?? {})) data[k] = typeof v === "string" ? v : JSON.stringify(v);
  const sound = data.sound ?? "";
  let title = TITLES[data.type ?? ""] ?? n.title;
  let body = n.body;
  if (data.type === "dispatch_offer" && data.order_id) {
    // «في مهمة توصيل جديدة» + where to pick it up
    title = "في مهمة توصيل جديدة";
    try {
      const o = (await db(`orders?id=eq.${encodeURIComponent(data.order_id)}&select=kind,stores(name,service_areas(name))`))?.[0];
      const store = o?.stores?.name;
      const area = o?.stores?.service_areas?.name;
      const from = store ? `من ${store}${area ? ` - ${area}` : ""}` : o?.kind === "personal_parcel" ? "طرد شخصي" : "";
      if (from) body = `${from} · ${n.body}`;
    } catch (e) {
      console.error("store name", e);
    }
  }
  const channel = CHANNELS[sound] ?? "general";

  const access = await googleToken(sa);
  let sent = 0;
  for (const { token } of tokens) {
    const res = await fetch(`https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`, {
      method: "POST",
      headers: { Authorization: `Bearer ${access}`, "Content-Type": "application/json" },
      body: JSON.stringify({
        message: {
          token,
          notification: { title, body },
          data,
          android: {
            priority: "HIGH",
            ttl: "600s",
            notification: {
              channel_id: channel,
              ...(SOUNDS[sound] ? { sound: SOUNDS[sound] } : { default_sound: true }),
              notification_priority: "PRIORITY_MAX",
              visibility: "PUBLIC",
              // reminders for the same order replace the earlier alert (and ring again)
              ...(data.order_id ? { tag: `order-${data.order_id}` } : {}),
            },
          },
          apns: { payload: { aps: { sound: "default" } } },
        },
      }),
    });
    if (res.ok) {
      sent++;
    } else {
      const err = await res.text();
      // the app was removed or the address expired: forget it
      if (res.status === 404 || err.includes("UNREGISTERED")) {
        await db(`device_tokens?token=eq.${encodeURIComponent(token)}`, { method: "DELETE" });
      } else {
        console.error("fcm", res.status, err);
      }
    }
  }
  return Response.json({ sent });
}

Deno.serve(async (req) => {
  try {
    return await handle(req);
  } catch (e) {
    // the answer is kept by pg_net (net._http_response), so the reason shows in
    // the workflow's «Push notifications status» step
    console.error("push failed", e);
    return Response.json({ error: String(e instanceof Error ? e.message : e).slice(0, 500) }, { status: 500 });
  }
});
