declare const Netlify: { env: { get(name: string): string | undefined } };
const getEnv = (key: string) => Netlify.env.get(key)?.trim() || "";
const error = (message: string, status = 400) => Response.json({ error: message }, { status });
const ROLES = new Set(["admin", "seller", "representative", "production", "delivery", "cashier"]);
async function api(base: string, path: string, key: string, init: RequestInit = {}) {
  const res = await fetch(base + path, {
    ...init,
    headers: { apikey: key, authorization: "Bearer " + key, ...(init.headers || {}) }
  });
  const raw = await res.text();
  let body: any;
  try { body = raw ? JSON.parse(raw) : null; } catch { body = raw; }
  if (!res.ok) {
    const err: any = new Error("BACKEND_ERROR");
    err.status = res.status;
    throw err;
  }
  return body;
}
export default async (req: Request) => {
  if (!["GET", "POST", "PATCH"].includes(req.method)) return error("Método no permitido", 405);
  const base = getEnv("SUPABASE_URL").replace(/\/$/, "");
  const publishable = getEnv("SUPABASE_PUBLISHABLE_KEY");
  const secret = getEnv("SUPABASE_SECRET_KEY") || getEnv("SUPABASE_SERVICE_ROLE_KEY");
  if (!/^https:\/\//.test(base) || !publishable || !secret) return error("Servidor sin configurar", 503);
  const authorization = req.headers.get("authorization") || "";
  if (!/^Bearer \S+$/.test(authorization)) return error("Iniciá sesión", 401);
  try {
    const user = await api(base, "/auth/v1/user", publishable, { headers: { authorization } });
    if (!user?.id) return error("Sesión inválida", 401);
    const profiles = await api(base, "/rest/v1/profiles?id=eq." + encodeURIComponent(user.id) + "&select=id,role,active", secret);
    if (!profiles?.[0]?.active || profiles[0].role !== "admin") return error("Sin permiso de administrador", 403);
    if (req.method === "GET") {
      const rows = await api(base, "/rest/v1/profiles?select=id,display_name,role,active,created_at&order=created_at.asc", secret);
      return Response.json(rows, { headers: { "Cache-Control": "no-store" } });
    }
    const body = await req.json().catch(() => null);
    if (!body || typeof body !== "object") return error("Solicitud inválida");
    if (req.method === "POST") {
      const email = String(body.email || "").trim().toLowerCase();
      const password = String(body.password || "");
      const role = String(body.role || "seller");
      const display_name = String(body.display_name || "").trim().slice(0, 120);
      if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email) || password.length < 12 || !ROLES.has(role))
        return error("Revisá correo, rol y contraseña de al menos 12 caracteres");
      const created = await api(base, "/auth/v1/admin/users", secret, {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({ email, password, email_confirm: true, user_metadata: { display_name: display_name || email.split("@")[0] } })
      });
      if (!created?.id) throw Error("USER_CREATE_FAILED");
      const changed = await api(base, "/rest/v1/profiles?id=eq." + encodeURIComponent(created.id), secret, {
        method: "PATCH",
        headers: { "content-type": "application/json", Prefer: "return=representation" },
        body: JSON.stringify({ role, display_name: display_name || email.split("@")[0], active: true })
      });
      if (!Array.isArray(changed) || changed.length !== 1) throw Error("PROFILE_NOT_CREATED");
      return Response.json({ id: created.id, email: created.email, role }, { status: 201 });
    }
    const user_id = String(body.user_id || "");
    if (!/^[0-9a-f-]{36}$/i.test(user_id)) return error("Identificador inválido");
    const patch: Record<string, unknown> = {};
    if (typeof body.active === "boolean") patch.active = body.active;
    if (body.role !== undefined) {
      if (!ROLES.has(body.role)) return error("Rol inválido");
      patch.role = body.role;
    }
    if (body.display_name !== undefined) patch.display_name = String(body.display_name || "").trim().slice(0, 120);
    if (!Object.keys(patch).length) return error("Sin cambios");
    if (user_id === user.id && (patch.active === false || (patch.role && patch.role !== "admin")))
      return error("No podés desactivarte ni quitarte el rol de administrador", 409);
    // RPC exclusiva de service_role, protege al último administrador bajo bloqueo transaccional.
    const updated = await api(base, "/rest/v1/rpc/forma_admin_update_profile", secret, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ p_actor: user.id, p_target: user_id, p_patch: patch })
    });
    return Response.json({ ok: true, profile: updated }, { headers: { "Cache-Control": "no-store" } });
  } catch (e: any) {
    return error(e?.status === 401 ? "Sesión vencida" : "No se pudo completar la operación", e?.status === 401 ? 401 : 500);
  }
};
export const config = { path: "/api/admin-users" };
