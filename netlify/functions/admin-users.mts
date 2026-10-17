declare const Netlify: { env: { get(name: string): string | undefined } };

const SUPABASE_URL = Netlify.env.get("SUPABASE_URL") || "";
const SUPABASE_PUBLISHABLE_KEY = Netlify.env.get("SUPABASE_PUBLISHABLE_KEY") || "";

async function jsonReq(url: string, init: RequestInit = {}) {
  const res = await fetch(url, init);
  const text = await res.text();
  let data: any = null;
  try { data = text ? JSON.parse(text) : null; } catch { data = text; }
  if (!res.ok) throw new Error(typeof data === "string" ? data : JSON.stringify(data));
  return data;
}

async function requireAdmin(req: Request, serviceKey: string) {
  const auth = req.headers.get("authorization") || "";
  if (!auth.startsWith("Bearer ")) throw new Error("UNAUTHORIZED");
  const user = await jsonReq(`${SUPABASE_URL}/auth/v1/user`, {
    headers: { apikey: SUPABASE_PUBLISHABLE_KEY, authorization: auth }
  });
  const rows = await jsonReq(`${SUPABASE_URL}/rest/v1/profiles?id=eq.${encodeURIComponent(user.id)}&select=role,active`, {
    headers: { apikey: serviceKey }
  });
  if (!rows?.[0]?.active || rows?.[0]?.role !== "admin") throw new Error("FORBIDDEN");
  return user;
}

export default async (req: Request) => {
  const serviceKey = Netlify.env.get("SUPABASE_SECRET_KEY") || Netlify.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!serviceKey || !SUPABASE_URL || !SUPABASE_PUBLISHABLE_KEY) return Response.json({ error: "Falta configurar las variables del entorno de pruebas en Netlify" }, { status: 500 });
  try {
    await requireAdmin(req, serviceKey);

    if (req.method === "GET") {
      const profiles = await jsonReq(`${SUPABASE_URL}/rest/v1/profiles?select=*&order=created_at.asc`, {
        headers: { apikey: serviceKey }
      });
      return Response.json(profiles);
    }

    if (req.method === "POST") {
      const body = await req.json();
      if (!body.email || !body.password) return Response.json({ error: "Email y contraseña son obligatorios" }, { status: 400 });
      let created;
      try {
        created = await jsonReq(`${SUPABASE_URL}/auth/v1/admin/users`, {
        method: "POST",
        headers: {
          apikey: serviceKey,
          authorization: `Bearer ${serviceKey}`,
          "content-type": "application/json"
        },
        body: JSON.stringify({
          email: body.email,
          password: body.password,
          email_confirm: true,
          user_metadata: { display_name: body.display_name || body.email.split("@")[0] }
        })
        });
      } catch (e: any) {
        throw new Error(`CREATE_USER_AUTH_FAILED: ${String(e?.message || e)}`);
      }
      await jsonReq(`${SUPABASE_URL}/rest/v1/profiles?id=eq.${encodeURIComponent(created.id)}`, {
        method: "PATCH",
        headers: { apikey: serviceKey, "content-type": "application/json", Prefer: "return=minimal" },
        body: JSON.stringify({ role: body.role === "admin" ? "admin" : "seller", display_name: body.display_name || null, active: true })
      });
      return Response.json({ id: created.id, email: created.email });
    }

    if (req.method === "DELETE") {
      const body = await req.json();
      if (!body.user_id) return Response.json({ error: "user_id requerido" }, { status: 400 });
      await jsonReq(`${SUPABASE_URL}/auth/v1/admin/users/${encodeURIComponent(body.user_id)}`, {
        method: "DELETE",
        headers: {
          apikey: serviceKey,
          authorization: `Bearer ${serviceKey}`
        }
      });
      return Response.json({ ok: true });
    }

    return new Response("Method not allowed", { status: 405 });
  } catch (e: any) {
    const m = String(e?.message || e);
    const status = m === "UNAUTHORIZED" ? 401 : m === "FORBIDDEN" ? 403 : 500;
    return Response.json({ error: m }, { status });
  }
};

export const config = { path: "/api/admin-users" };
