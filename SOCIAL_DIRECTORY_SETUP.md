# AxoWorld people search setup

The site code uses Supabase for the shared member directory and friend requests. Apply the SQL migration once before people search can work:

1. Open the AxoWorld project in Supabase.
2. Choose **SQL Editor** and create a new query.
3. Copy the complete contents of `supabase/migrations/202612230001_social_directory.sql` into the query.
4. Select **Run**.

The migration stores each signed-in member's username, display name, short bio, and profile visibility. Authenticated AxoWorld members can search usernames and display names. Private profiles return only their username and display name; bios are returned only for public profiles or accepted friends. Friend requests are stored in Supabase so they can be seen from another device.

The browser uses only the Supabase publishable key and the signed-in user's access token. It does not need a service role key.
