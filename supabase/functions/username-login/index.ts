import { createClient } from "npm:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const failure = () => new Response(
  JSON.stringify({ error: "Sign-in didn’t work. Check your username and password, or try your email address." }),
  { status: 401, headers: { ...corsHeaders, "Content-Type": "application/json" } },
);

Deno.serve(async (request) => {
  if (request.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (request.method !== "POST") return new Response("Method not allowed", { status: 405, headers: corsHeaders });

  try {
    const projectUrl = Deno.env.get("SUPABASE_URL");
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    const publicKey = Deno.env.get("SUPABASE_ANON_KEY");
    if (!projectUrl || !serviceKey || !publicKey) return failure();

    const body = await request.json();
    const username = String(body.username ?? "").trim().toLocaleLowerCase();
    const password = String(body.password ?? "");
    if (!username || username.length > 40 || !password || password.length > 128) return failure();

    const admin = createClient(projectUrl, serviceKey, {
      auth: { autoRefreshToken: false, persistSession: false },
    });
    const { data, error } = await admin.auth.admin.listUsers({ page: 1, perPage: 1000 });
    if (error) return failure();

    const matches = data.users.filter((user) =>
      String(user.user_metadata?.username ?? "").trim().toLocaleLowerCase() === username && user.email
    );
    if (matches.length !== 1) return failure();

    const response = await fetch(`${projectUrl.replace(/\/$/, "")}/auth/v1/token?grant_type=password`, {
      method: "POST",
      headers: { "Content-Type": "application/json", apikey: publicKey },
      body: JSON.stringify({ email: matches[0].email, password }),
    });
    if (!response.ok) return failure();
    const session = await response.json();
    return new Response(JSON.stringify({ access_token: session.access_token, user: session.user }), {
      status: 200,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  } catch {
    return failure();
  }
});
