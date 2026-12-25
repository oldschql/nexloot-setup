// NexLoot – Mitteilungen aufs Handy und Anmelden in der App (Supabase Edge Function "nexloot-app")
//
// a = "push":  verschlüsselt Mitteilungen und gibt sie dem Versanddienst des Browsers (Apple, Google, Mozilla, Microsoft). Empfänger, Text und
//              Schlüssel gibt die Datenbank für genau diesen Aufruf mit (nexloot_notify_flush). Gespeichert wird nichts.
// a = "keys":  neues Schlüsselpaar für den Versand (nur beim Einrichten, nexloot_notify_init).
// a = "login": tauscht den Code aus der Webapp gegen eine Anmeldung (App auf dem Home-Bildschirm). Der Code gilt einmal, 30 Minuten.
//
// „Verify JWT“ ist aus: Zum Verschicken braucht man den privaten Schlüssel aus der Datenbank, zum Anmelden einen gültigen Code.

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const DIENSTE = /^https:\/\/([a-z0-9-]+\.)*(push\.apple\.com|fcm\.googleapis\.com|push\.services\.mozilla\.com|notify\.windows\.com)\//;
const enc = new TextEncoder();
const roh = (b: Uint8Array) => b as unknown as BufferSource;

function antwort(daten: unknown, status = 200): Response {
  return new Response(JSON.stringify(daten), { status, headers: { ...CORS, "Content-Type": "application/json", "Cache-Control": "no-store" } });
}
function zu64(b: Uint8Array): string {
  let s = "";
  for (const x of b) s += String.fromCharCode(x);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}
function von64(s: string): Uint8Array {
  const t = atob(s.replace(/-/g, "+").replace(/_/g, "/"));
  const b = new Uint8Array(t.length);
  for (let i = 0; i < t.length; i++) b[i] = t.charCodeAt(i);
  return b;
}
function kette(...l: Uint8Array[]): Uint8Array {
  const b = new Uint8Array(l.reduce((n, x) => n + x.length, 0));
  let i = 0;
  for (const x of l) {
    b.set(x, i);
    i += x.length;
  }
  return b;
}
async function hkdf(salt: Uint8Array, ikm: Uint8Array, info: Uint8Array, len: number): Promise<Uint8Array> {
  const k = await crypto.subtle.importKey("raw", roh(ikm), "HKDF", false, ["deriveBits"]);
  return new Uint8Array(await crypto.subtle.deriveBits({ name: "HKDF", hash: "SHA-256", salt: roh(salt), info: roh(info) }, k, len * 8));
}
// Inhalt verschlüsseln (RFC 8291, aes128gcm): lesen kann ihn nur der Browser des Empfängers
async function packen(p256dh: string, auth: string, text: string): Promise<Uint8Array> {
  const ua = von64(p256dh);
  const uaKey = await crypto.subtle.importKey("raw", roh(ua), { name: "ECDH", namedCurve: "P-256" }, false, []);
  const eigen = await crypto.subtle.generateKey({ name: "ECDH", namedCurve: "P-256" }, true, ["deriveBits"]) as CryptoKeyPair;
  const as = new Uint8Array(await crypto.subtle.exportKey("raw", eigen.publicKey));
  const geheim = new Uint8Array(await crypto.subtle.deriveBits({ name: "ECDH", public: uaKey }, eigen.privateKey, 256));
  const ikm = await hkdf(von64(auth), geheim, kette(enc.encode("WebPush: info\0"), ua, as), 32);
  const salt = crypto.getRandomValues(new Uint8Array(16));
  const cek = await hkdf(salt, ikm, enc.encode("Content-Encoding: aes128gcm\0"), 16);
  const nonce = await hkdf(salt, ikm, enc.encode("Content-Encoding: nonce\0"), 12);
  const key = await crypto.subtle.importKey("raw", roh(cek), "AES-GCM", false, ["encrypt"]);
  const inhalt = new Uint8Array(await crypto.subtle.encrypt({ name: "AES-GCM", iv: roh(nonce) }, key, roh(kette(enc.encode(text), new Uint8Array([2])))));
  return kette(salt, new Uint8Array([0, 0, 16, 0, as.length]), as, inhalt);
}
// Ausweis des Absenders (RFC 8292), je Versanddienst einer
async function ausweis(ziel: string, v: { pub: string; priv: string; sub: string }): Promise<string> {
  const pub = von64(v.pub);
  const key = await crypto.subtle.importKey(
    "jwk",
    { kty: "EC", crv: "P-256", d: v.priv, x: zu64(pub.slice(1, 33)), y: zu64(pub.slice(33, 65)), ext: true },
    { name: "ECDSA", namedCurve: "P-256" },
    false,
    ["sign"],
  );
  const kopf = zu64(enc.encode(JSON.stringify({ typ: "JWT", alg: "ES256" })));
  const teil = zu64(enc.encode(JSON.stringify({ aud: ziel, exp: Math.floor(Date.now() / 1000) + 12 * 3600, sub: v.sub })));
  const sig = new Uint8Array(await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key, enc.encode(kopf + "." + teil)));
  return `vapid t=${kopf}.${teil}.${zu64(sig)}, k=${v.pub}`;
}
// deno-lint-ignore no-explicit-any
async function push(a: any): Promise<Response> {
  const v = a?.vapid, m = Array.isArray(a?.m) ? a.m : [];
  if (typeof v?.pub !== "string" || typeof v?.priv !== "string" || typeof v?.sub !== "string") return antwort({ error: "Schlüssel fehlt" }, 400);
  if (m.length > 100) return antwort({ error: "zu viele auf einmal" }, 400);
  const pass = new Map<string, Promise<string>>();
  // deno-lint-ignore no-explicit-any
  const r = await Promise.all(m.map(async (x: any) => {
    try {
      const e = String(x?.e ?? "");
      if (!DIENSTE.test(e)) return { id: x?.id, s: 400 };
      const ziel = new URL(e).origin;
      if (!pass.has(ziel)) pass.set(ziel, ausweis(ziel, v));
      const text = JSON.stringify(x.d ?? {});
      if (enc.encode(text).length > 3000) return { id: x.id, s: 413 };
      const tag = String(x?.d?.notification?.tag ?? "");
      const h: Record<string, string> = {
        Authorization: await pass.get(ziel)!,
        "Content-Encoding": "aes128gcm",
        "Content-Type": "application/octet-stream",
        TTL: String(Math.max(0, Math.min(2419200, Math.floor(Number(x.ttl) || 3600)))),
        Urgency: "high",
      };
      if (/^[A-Za-z0-9_-]{1,32}$/.test(tag)) h.Topic = tag; // (ersetzt eine noch nicht zugestellte Mitteilung zum selben Setup)
      const res = await fetch(e, { method: "POST", headers: h, body: roh(await packen(String(x.p), String(x.k), text)) as BodyInit, signal: AbortSignal.timeout(9000) });
      const why = res.ok ? "" : (await res.text().catch(() => "")).slice(0, 120);
      if (res.ok) await res.body?.cancel().catch(() => {});
      return { id: x.id, s: res.status, ...(why ? { why } : {}) };
    } catch (err) {
      return { id: x?.id, s: 0, why: String((err as Error)?.message ?? err).slice(0, 120) };
    }
  }));
  return antwort({ r });
}

// Schlüssel des Projekts (stellt Supabase bereit, verlassen diese Funktion nie)
function projekt(): Record<string, string>[] {
  const l: Record<string, string>[] = [];
  const alt = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  let neu = "";
  try {
    const j = JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS") ?? "{}");
    neu = String(j.default ?? Object.values(j)[0] ?? "");
  } catch { /* gibt es nicht */ }
  if (neu) l.push({ apikey: neu });
  if (alt) l.push(alt.startsWith("ey") ? { apikey: alt, Authorization: "Bearer " + alt } : { apikey: alt });
  return l;
}
// deno-lint-ignore no-explicit-any
async function intern(pfad: string, body: unknown): Promise<any> {
  let letzter = 0;
  for (const h of projekt()) {
    const r = await fetch((Deno.env.get("SUPABASE_URL") ?? "") + pfad, {
      method: "POST",
      headers: { ...h, "Content-Type": "application/json" },
      body: JSON.stringify(body),
      signal: AbortSignal.timeout(9000),
    });
    if (r.ok) return await r.json();
    letzter = r.status;
    await r.body?.cancel().catch(() => {});
    if (r.status !== 401 && r.status !== 403) break;
  }
  throw new Error("intern " + letzter);
}
async function anmelden(code: unknown): Promise<Response> {
  if (typeof code !== "string" || code.length > 40) return antwort({ ok: false });
  const c = await intern("/rest/v1/rpc/nexloot_app_code_use", { p_code: code });
  if (!c?.ok) return antwort({ ok: false, ...(c?.wait ? { wait: true } : {}) });
  const g = await intern("/auth/v1/admin/generate_link", { type: "magiclink", email: c.email });
  const hash = g?.hashed_token ?? g?.properties?.hashed_token;
  if (!hash) throw new Error("kein Link");
  return antwort({ ok: true, token_hash: hash, type: g?.verification_type ?? g?.properties?.verification_type ?? "magiclink" });
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (req.method !== "POST") return antwort({ error: "nur POST" }, 405);
  // deno-lint-ignore no-explicit-any
  let a: any;
  try {
    a = await req.json();
  } catch {
    return antwort({ error: "kein JSON" }, 400);
  }
  try {
    if (a?.a === "push") return await push(a);
    if (a?.a === "login") return await anmelden(a.code);
    if (a?.a === "keys") {
      const k = await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign"]) as CryptoKeyPair;
      const j = await crypto.subtle.exportKey("jwk", k.privateKey);
      return antwort({ pub: zu64(new Uint8Array(await crypto.subtle.exportKey("raw", k.publicKey))), priv: j.d });
    }
    return antwort({ error: "unbekannt" }, 400);
  } catch (e) {
    console.error("nexloot-app:", String((e as Error)?.message ?? e));
    return antwort({ error: "gerade nicht erreichbar" }, 502);
  }
});
