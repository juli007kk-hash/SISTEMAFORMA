// SOMOS FORMA - Administración de usuarios independiente del proveedor de hosting.
// Esta función se ejecuta en Supabase; nunca expone credenciales administrativas al navegador.
const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
  "Access-Control-Allow-Methods": "GET, POST, PATCH, DELETE, OPTIONS",
  "Cache-Control": "no-store",
};
const reply = (data: unknown, status = 200) =>
  new Response(JSON.stringify(data), { status, headers: { ...cors, "Content-Type": "application/json" } });
const roles = new Set(["admin", "seller", "representative", "production", "delivery", "cashier"]);
const uuid = (v: unknown) => typeof v === "string" && /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
const env = (name: string) => Deno.env.get(name)?.trim() || "";
function secretKey() {
  if (env("SUPABASE_SERVICE_ROLE_KEY")) return env("SUPABASE_SERVICE_ROLE_KEY");
  const keys = JSON.parse(env("SUPABASE_SECRET_KEYS") || "{}");
  return keys.default || Object.values(keys)[0] || "";
}
Deno.serve(async (request: Request) => {
  if (request.method === "OPTIONS") return new Response(null, { status: 204, headers: cors });
  if (!["GET", "POST", "PATCH", "DELETE"].includes(request.method)) return reply({ error: "Método no permitido" }, 405);
  const base = env("SUPABASE_URL").replace(/\/$/, "");
  const secret = String(secretKey());
  if (!base.startsWith("https://") || !secret) return reply({ error: "Servicio sin configurar" }, 503);
  const token = (request.headers.get("Authorization") || "").replace(/^Bearer\s+/i, "").trim();
  if (!token) return reply({ error: "Iniciá sesión" }, 401);
  async function api(path: string, options: RequestInit = {}, userToken?: string) {
    const response = await fetch(base + path, {
      ...options,
      headers: {
        apikey: secret,
        Authorization: "Bearer " + (userToken || secret),
        ...(options.headers || {}),
      },
    });
    const body = await response.text();
    let data: any;
    try { data = body ? JSON.parse(body) : null; } catch { data = body; }
    if (!response.ok) throw Object.assign(new Error("Error del servicio"), { status: response.status, details: data });
    return data;
  }
  try {
    const user = await api("/auth/v1/user", {}, token);
    if (!uuid(user?.id)) return reply({ error: "Sesión inválida" }, 401);
    const actorRows = await api("/rest/v1/profiles?id=eq." + user.id + "&select=id,role,active");
    if (actorRows?.[0]?.active !== true || actorRows[0].role !== "admin")
      return reply({ error: "Sin permiso de administrador" }, 403);
    if (request.method === "GET") {
      const rows = await api("/rest/v1/profiles?select=id,email,display_name,role,active,created_at&order=created_at.asc");
      return reply(rows);
    }
    const body: any = await request.json().catch(() => null);
    if (!body || typeof body !== "object" || Array.isArray(body)) return reply({ error: "Solicitud inválida" }, 400);
    if (request.method === "POST") {
      const email = String(body.email || "").trim().toLowerCase();
      const password = String(body.password || "");
      const role = String(body.role || "seller");
      const name = String(body.display_name || "").trim().slice(0, 120) || email.split("@")[0];
      if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email) || password.length < 12 || !roles.has(role))
        return reply({ error: "Revisá correo, rol y contraseña (mínimo 12 caracteres)" }, 400);
      const created = await api("/auth/v1/admin/users", {
        method: "POST", headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ email, password, email_confirm: true, user_metadata: { display_name: name } }),
      });
      if (!uuid(created?.id)) throw Error("No se creó el usuario");
      // El disparador de Auth crea el perfil. Si no existe, se crea mediante UPSERT.
      const rows = await api("/rest/v1/profiles?on_conflict=id", {
        method: "POST",
        headers: { "Content-Type": "application/json", Prefer: "resolution=merge-duplicates,return=representation" },
        body: JSON.stringify({ id: created.id, email, display_name: name, role, active: true }),
      });
      if (!Array.isArray(rows) || rows.length !== 1) throw Error("No se pudo configurar el perfil");
      return reply({ id: created.id, email, role }, 201);
    }
    const target = String(body.user_id || "");
    if (!uuid(target)) return reply({ error: "Identificador inválido" }, 400);
    const patch: Record<string, unknown> = {};
    if (request.method === "DELETE") {
      // Desactivación reversible; conserva trazabilidad histórica de pedidos y cobros.
      patch.active = false;
    } else {
      if (typeof body.active === "boolean") patch.active = body.active;
      if (body.role !== undefined) {
        if (!roles.has(body.role)) return reply({ error: "Rol inválido" }, 400);
        patch.role = body.role;
      }
      if (body.display_name !== undefined) patch.display_name = String(body.display_name || "").trim().slice(0, 120);
    }
    if (!Object.keys(patch).length) return reply({ error: "Sin cambios" }, 400);
    if (target === user.id && (patch.active === false || (patch.role && patch.role !== "admin")))
      return reply({ error: "No podés desactivar tu cuenta ni quitarte el rol administrador" }, 409);
    const updated = await api("/rest/v1/rpc/forma_admin_update_profile", {
      method: "POST", headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ p_actor: user.id, p_target: target, p_patch: patch }),
    });
    return reply({ ok: true, profile: updated });
  } catch (error: any) {
    const status = error?.status === 401 ? 401 : 500;
    return reply({ error: status === 401 ? "Sesión vencida" : "No se pudo completar la operación" }, status);
  }
});