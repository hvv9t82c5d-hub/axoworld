# AxoWorld people search setup

The site code uses Supabase for the shared member directory, friend requests, posts, presence, and direct messages. Apply both SQL migrations once, in filename order:

1. Open the AxoWorld project in Supabase.
2. Choose **SQL Editor** and create a new query.
3. Copy the complete contents of `supabase/migrations/202612230001_social_directory.sql` into the query and select **Run**.
4. Create another query, copy `supabase/migrations/202612230002_live_social_features.sql`, and select **Run**.

The migration stores each signed-in member's username, display name, short bio, and profile visibility. Authenticated AxoWorld members can search usernames and display names. Private profiles return only their username and display name; bios are returned only for public profiles or accepted friends. Friend requests are stored in Supabase so they can be seen from another device.

The second migration adds shared text/media posts, 24-hour stories, archived recordings, a private direct-message table restricted to accepted friends, and shared online/DND/offline presence. Uploaded media uses a private 50 MB bucket; logged-in members can read files only when the related post is visible to them. Presence and feeds refresh while AxoWorld is open.

The browser uses only the Supabase publishable key and the signed-in user's access token. It does not need a service role key. Live streaming itself is not enabled; the Live composer saves an uploaded recording to the owner's archive.
