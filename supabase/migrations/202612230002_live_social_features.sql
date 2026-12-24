create table if not exists public.member_status (
  user_id uuid primary key references auth.users(id) on delete cascade,
  state text not null default 'offline' check (state in ('online', 'dnd', 'offline')),
  activity text not null default 'here',
  updated_at timestamptz not null default now()
);
alter table public.member_status enable row level security;
revoke all on public.member_status from anon;
grant insert, update on public.member_status to authenticated;
drop policy if exists "Members update own status" on public.member_status;
create policy "Members update own status" on public.member_status for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

create table if not exists public.social_posts (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null references auth.users(id) on delete cascade,
  kind text not null check (kind in ('post', 'story', 'short', 'long', 'live_archive')),
  body text not null default '',
  link text not null default '',
  visibility text not null default 'friends' check (visibility in ('private', 'friends', 'public')),
  media_paths text[] not null default '{}',
  overlays jsonb not null default '[]'::jsonb,
  story_background text not null default '#326b8c',
  created_at timestamptz not null default now(),
  expires_at timestamptz
);
create index if not exists social_posts_created_idx on public.social_posts (created_at desc);
create index if not exists social_posts_author_idx on public.social_posts (author_id, created_at desc);
alter table public.social_posts enable row level security;
revoke all on public.social_posts from anon;
grant select, insert, update, delete on public.social_posts to authenticated;

create or replace function public.can_read_social_post(p_author uuid, p_visibility text)
returns boolean language sql stable security definer set search_path = '' as $$
  select auth.uid() = p_author or p_visibility = 'public' or (p_visibility = 'friends' and exists (
    select 1 from public.friend_requests f where f.status = 'accepted'
      and ((f.sender_id = auth.uid() and f.receiver_id = p_author) or (f.receiver_id = auth.uid() and f.sender_id = p_author))
  ));
$$;
revoke all on function public.can_read_social_post(uuid, text) from public, anon;
grant execute on function public.can_read_social_post(uuid, text) to authenticated;
drop policy if exists "Read visible social posts" on public.social_posts;
create policy "Read visible social posts" on public.social_posts for select to authenticated
  using (public.can_read_social_post(author_id, visibility) and (expires_at is null or expires_at > now()));
drop policy if exists "Authors create social posts" on public.social_posts;
create policy "Authors create social posts" on public.social_posts for insert to authenticated with check (author_id = auth.uid());
drop policy if exists "Authors edit social posts" on public.social_posts;
create policy "Authors edit social posts" on public.social_posts for update to authenticated using (author_id = auth.uid()) with check (author_id = auth.uid());
drop policy if exists "Authors delete social posts" on public.social_posts;
create policy "Authors delete social posts" on public.social_posts for delete to authenticated using (author_id = auth.uid());

create or replace function public.list_social_feed()
returns table (id uuid, author_id uuid, username text, display_name text, kind text, body text, link text,
  visibility text, media_paths text[], overlays jsonb, story_background text, created_at timestamptz, expires_at timestamptz)
language sql stable security definer set search_path = '' as $$
  select p.id, p.author_id, coalesce(d.username, 'member'), coalesce(d.display_name, 'AxoWorld member'),
    p.kind, p.body, p.link, p.visibility, p.media_paths, p.overlays, p.story_background, p.created_at, p.expires_at
  from public.social_posts p left join public.profiles d on d.user_id = p.author_id
  where auth.uid() is not null and public.can_read_social_post(p.author_id, p.visibility)
    and (p.expires_at is null or p.expires_at > now())
  order by p.created_at desc limit 100;
$$;
revoke all on function public.list_social_feed() from public, anon;
grant execute on function public.list_social_feed() to authenticated;

create or replace function public.list_friend_statuses()
returns table (user_id uuid, username text, display_name text, state text, activity text, updated_at timestamptz)
language sql stable security definer set search_path = '' as $$
  select d.user_id, d.username, d.display_name,
    case when s.updated_at < now() - interval '90 seconds' then 'offline' else coalesce(s.state, 'offline') end,
    coalesce(s.activity, 'here'), s.updated_at
  from public.friend_requests f
  join public.profiles d on d.user_id = case when f.sender_id = auth.uid() then f.receiver_id else f.sender_id end
  left join public.member_status s on s.user_id = d.user_id
  where auth.uid() is not null and f.status = 'accepted' and auth.uid() in (f.sender_id, f.receiver_id)
  order by case coalesce(s.state, 'offline') when 'online' then 0 when 'dnd' then 1 else 2 end, d.display_name
  limit 100;
$$;
revoke all on function public.list_friend_statuses() from public, anon;
grant execute on function public.list_friend_statuses() to authenticated;

create table if not exists public.direct_messages (
  id uuid primary key default gen_random_uuid(),
  sender_id uuid not null references auth.users(id) on delete cascade,
  receiver_id uuid not null references auth.users(id) on delete cascade,
  body text not null check (char_length(body) between 1 and 2000),
  created_at timestamptz not null default now(),
  read_at timestamptz
);
create index if not exists direct_messages_pair_time_idx on public.direct_messages (sender_id, receiver_id, created_at desc);
alter table public.direct_messages enable row level security;
revoke all on public.direct_messages from anon;
grant select, insert, update on public.direct_messages to authenticated;
create or replace function public.are_axoworld_friends(a uuid, b uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.friend_requests f where f.status = 'accepted'
    and ((f.sender_id = a and f.receiver_id = b) or (f.sender_id = b and f.receiver_id = a)));
$$;
revoke all on function public.are_axoworld_friends(uuid, uuid) from public, anon;
grant execute on function public.are_axoworld_friends(uuid, uuid) to authenticated;
drop policy if exists "Friends read direct messages" on public.direct_messages;
create policy "Friends read direct messages" on public.direct_messages for select to authenticated
  using (auth.uid() in (sender_id, receiver_id) and public.are_axoworld_friends(sender_id, receiver_id));
drop policy if exists "Friends send direct messages" on public.direct_messages;
create policy "Friends send direct messages" on public.direct_messages for insert to authenticated
  with check (sender_id = auth.uid() and public.are_axoworld_friends(sender_id, receiver_id));
drop policy if exists "Recipients mark messages read" on public.direct_messages;
create policy "Recipients mark messages read" on public.direct_messages for update to authenticated
  using (receiver_id = auth.uid()) with check (receiver_id = auth.uid());

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('axoworld-media', 'axoworld-media', false, 52428800, array['image/jpeg','image/png','image/webp','image/gif','video/mp4','video/webm','video/quicktime'])
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;
drop policy if exists "Members upload their own AxoWorld media" on storage.objects;
create policy "Members upload their own AxoWorld media" on storage.objects for insert to authenticated
  with check (bucket_id = 'axoworld-media' and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists "Members read AxoWorld media" on storage.objects;
create policy "Members read AxoWorld media" on storage.objects for select to authenticated
  using (bucket_id = 'axoworld-media' and exists (
    select 1 from public.social_posts p where storage.objects.name = any(p.media_paths)
  ));
drop policy if exists "Members delete their AxoWorld media" on storage.objects;
create policy "Members delete their AxoWorld media" on storage.objects for delete to authenticated
  using (bucket_id = 'axoworld-media' and (storage.foldername(name))[1] = auth.uid()::text);
