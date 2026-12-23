# Connect AxoWorld sign-in

The page now uses Supabase Auth for email and password accounts. The connection is not active until a Supabase project is configured.

1. Create a Supabase project and open its **Connect** or **API Keys** settings.
2. Copy the project URL and its **publishable** key (or legacy **anon** key).
3. Put those two values in `auth-config.js` as `supabaseUrl` and `supabaseAnonKey`.
4. In Supabase Auth settings, set the site URL and allowed redirect URLs to the address where AxoWorld will run. For local development, open the page through VS Code Live Server instead of opening the HTML file directly.

Do not put a `service_role` key or any secret key in `auth-config.js`. The browser uses only the publishable/anon key.

## Access by shared link

For the first version, the AxoWorld website link is the invitation. Anyone who has the link can open the site and create an account, including someone who receives a forwarded link.

After successful sign-up or sign-in, the page opens a placeholder **Customize your profile** screen. We can build the profile editor next.
