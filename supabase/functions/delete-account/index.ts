// Deletes the caller's own account: profile photo first, then the user.
//
// The service role key is used only on the verified caller's own photo.
// The deletion itself runs as the caller, so the database keeps every check.

const url = Deno.env.get("SUPABASE_URL")!;
const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

const reply = (status: number, body: Record<string, unknown>) =>
  Response.json(body, { status });

Deno.serve(async (request) => {
  if (request.method !== "POST") return reply(405, { error: "method" });

  const authorization = request.headers.get("Authorization") ?? "";
  const asCaller = (path: string, body?: unknown) =>
    fetch(`${url}${path}`, {
      method: body === undefined ? "GET" : "POST",
      headers: {
        apikey: anonKey,
        Authorization: authorization,
        "Content-Type": "application/json",
      },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
  const asService = (method: string, path: string, body: unknown) =>
    fetch(`${url}${path}`, {
      method,
      headers: {
        apikey: serviceKey,
        Authorization: `Bearer ${serviceKey}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify(body),
    });

  // The Auth server decides who is calling; nothing in the body does.
  const who = await asCaller("/auth/v1/user");
  if (!who.ok) return reply(401, { error: "signed_out" });
  const id: string = (await who.json()).id;

  const input = await request.json().catch(() => null);
  if (input?.confirmation !== "DELETE") {
    return reply(400, { error: "confirmation" });
  }

  // Refuse before touching the photo, so a refusal changes nothing.
  const moderator = await asCaller("/rest/v1/rpc/rawdea_is_moderator", {});
  if (!moderator.ok) return reply(502, { error: "failed" });
  if (await moderator.json() === true) {
    return reply(409, { error: "moderator" });
  }

  // Removing a file that does not exist succeeds, so a retry is safe.
  const removed = await asService("DELETE", "/storage/v1/object/avatars", {
    prefixes: [`${id}/avatar.jpg`],
  });
  if (!removed.ok) return reply(502, { error: "photo" });

  const deleted = await asCaller("/rest/v1/rpc/rawdea_delete_my_account", {
    p_confirmation: "DELETE",
  });
  if (!deleted.ok) {
    // The account survived without its photo, so stop pointing at it.
    await asService("PATCH", `/rest/v1/profiles?id=eq.${id}`, {
      avatar_url: null,
    });
    return reply(502, { error: "failed" });
  }

  return reply(200, { deleted: true });
});
