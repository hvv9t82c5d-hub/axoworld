# Connect AxoWorld sign-in

The page now uses Supabase Auth for email and password accounts. The connection is not active until a Supabase project is configured.

1. Create a Supabase project and open its **Connect** or **API Keys** settings.
2. Copy the project URL and its **publishable** key (or legacy **anon** key).
3. Put those two values in `auth-config.js` as `supabaseUrl` and `supabaseAnonKey`.
4. In Supabase Auth settings, set the site URL and allowed redirect URLs to the address where AxoWorld will run. For local development, open the page through VS Code Live Server instead of opening the HTML file directly.

Do not put a `service_role` key or any secret key in `auth-config.js`. The browser uses only the publishable/anon key.

## Access by shared link

For the first version, the AxoWorld website link is the invitation. Anyone who has the link can open the site and create an account, including someone who receives a forwarded link.

After successful sign-up or sign-in, AxoWorld opens the profile setup screen. Profile details and photos are currently saved in that browser on that device.

## Username sign-in

Supabase password sign-in accepts email or phone, not a username. AxoWorld includes a small Edge Function that checks usernames without sending account email addresses to the browser. Deploy `supabase/functions/username-login/index.ts` to the same Supabase project. The included `supabase/config.toml` disables the Edge Gateway JWT check for this public sign-in endpoint; the function itself never returns email addresses and delegates password verification to Supabase Auth.

From the project folder in a terminal, run `npx supabase login`, then `npx supabase link --project-ref wovsazyjisvsriamqjgy`, then `npx supabase functions deploy username-login`. The first command opens a Supabase sign-in flow. Never paste a service-role key into AxoWorld or GitHub.

Email sign-in and password recovery work directly through Supabase Auth. Password reset emails return to the AxoWorld site URL configured in Supabase Auth.
