create table if not exists public.profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  username text not null,
  display_name text not null,
  bio text not null default '',
  visibility text not null default 'private' check (visibility in ('private', 'friends', 'public')),
  updated_at timestamptz not null default now(),
  constraint profiles_username_length check (char_length(username) between 1 and 40),
  constraint profiles_display_name_length check (char_length(display_name) between 1 and 80),
  constraint profiles_bio_length check (char_length(bio) <= 500)
);

create unique index if not exists profiles_username_lower_unique
  on public.profiles (lower(username));

alter table public.profiles enable row level security;
revoke all on public.profiles from anon, authenticated;

create table if not exists public.friend_requests (
  id uuid primary key default gen_random_uuid(),
  sender_id uuid not null references auth.users(id) on delete cascade,
  receiver_id uuid not null references auth.users(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending', 'accepted', 'declined')),
  created_at timestamptz not null default now(),
  responded_at timestamptz,
  constraint friend_requests_not_self check (sender_id <> receiver_id),
  constraint friend_requests_unique_pair unique (sender_id, receiver_id)
);

create index if not exists friend_requests_receiver_status
  on public.friend_requests (receiver_id, status, created_at desc);
create index if not exists friend_requests_sender_status
  on public.friend_requests (sender_id, status, created_at desc);

alter table public.friend_requests enable row level security;
revoke all on public.friend_requests from anon, authenticated;

create or replace function public.save_my_profile(
  p_display_name text,
  p_bio text default '',
  p_visibility text default 'private'
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_username text;
  v_name text := pg_catalog.btrim(coalesce(p_display_name, ''));
  v_bio text := pg_catalog.btrim(coalesce(p_bio, ''));
  v_visibility text := coalesce(p_visibility, 'private');
begin
  if auth.uid() is null then raise exception 'Sign in is required'; end if;
  if pg_catalog.char_length(v_name) not between 1 and 80 then raise exception 'Display name must be 1 to 80 characters'; end if;
  if pg_catalog.char_length(v_bio) > 500 then raise exception 'Bio is too long'; end if;
  if v_visibility not in ('private', 'friends', 'public') then raise exception 'Invalid profile visibility'; end if;

  select coalesce(nullif(pg_catalog.btrim(u.raw_user_meta_data ->> 'username'), ''), pg_catalog.split_part(u.email, '@', 1))
  into v_username
  from auth.users as u
  where u.id = auth.uid();

  if v_username is null or pg_catalog.char_length(v_username) > 40 then raise exception 'Could not read your account username'; end if;

  insert into public.profiles (user_id, username, display_name, bio, visibility, updated_at)
  values (auth.uid(), v_username, v_name, v_bio, v_visibility, pg_catalog.now())
  on conflict (user_id) do update
    set username = excluded.username,
        display_name = excluded.display_name,
        bio = excluded.bio,
        visibility = excluded.visibility,
        updated_at = pg_catalog.now();
end;
$$;

create or replace function public.search_profiles(p_query text)
returns table (
  user_id uuid,
  username text,
  display_name text,
  bio text,
  request_state text
)
language sql
stable
security definer
set search_path = ''
as $$
  select
    p.user_id,
    p.username,
    p.display_name,
    case
      when p.visibility = 'public' then p.bio
      when p.visibility = 'friends' and exists (
        select 1 from public.friend_requests f
        where f.status = 'accepted'
          and ((f.sender_id = auth.uid() and f.receiver_id = p.user_id)
            or (f.receiver_id = auth.uid() and f.sender_id = p.user_id))
      ) then p.bio
      else ''
    end as bio,
    case
      when exists (
        select 1 from public.friend_requests f
        where f.status = 'accepted'
          and ((f.sender_id = auth.uid() and f.receiver_id = p.user_id)
            or (f.receiver_id = auth.uid() and f.sender_id = p.user_id))
      ) then 'friends'
      when exists (select 1 from public.friend_requests f where f.status = 'pending' and f.sender_id = auth.uid() and f.receiver_id = p.user_id) then 'sent'
      when exists (select 1 from public.friend_requests f where f.status = 'pending' and f.receiver_id = auth.uid() and f.sender_id = p.user_id) then 'received'
      else 'none'
    end as request_state
  from public.profiles p
  where auth.uid() is not null
    and p.user_id <> auth.uid()
    and p_query is not null
    and pg_catalog.char_length(pg_catalog.btrim(p_query)) >= 2
    and (p.username ilike '%' || pg_catalog.replace(pg_catalog.replace(pg_catalog.btrim(p_query), '%', '\%'), '_', '\_') || '%' escape '\'
      or p.display_name ilike '%' || pg_catalog.replace(pg_catalog.replace(pg_catalog.btrim(p_query), '%', '\%'), '_', '\_') || '%' escape '\')
  order by p.display_name, p.username
  limit 30;
$$;

create or replace function public.send_friend_request(target_user uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := auth.uid();
  v_status text;
  v_sender uuid;
  v_receiver uuid;
begin
  if v_me is null then raise exception 'Sign in is required'; end if;
  if target_user is null or target_user = v_me then raise exception 'You cannot add yourself'; end if;
  if not exists (select 1 from public.profiles p where p.user_id = target_user) then raise exception 'That profile could not be found'; end if;

  select f.status, f.sender_id, f.receiver_id into v_status, v_sender, v_receiver
  from public.friend_requests f
  where (f.sender_id = v_me and f.receiver_id = target_user)
     or (f.sender_id = target_user and f.receiver_id = v_me)
  order by case when f.status = 'accepted' then 0 when f.status = 'pending' then 1 else 2 end
  limit 1;

  if v_status = 'accepted' then return 'friends'; end if;
  if v_status = 'pending' then return case when v_sender = v_me then 'sent' else 'received' end; end if;

  if v_status = 'declined' then
    delete from public.friend_requests f where f.sender_id = v_sender and f.receiver_id = v_receiver;
  end if;
  insert into public.friend_requests (sender_id, receiver_id, status)
  values (v_me, target_user, 'pending');
  return 'sent';
end;
$$;

create or replace function public.respond_to_friend_request(request_id uuid, accept_request boolean)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := auth.uid();
begin
  if v_me is null then raise exception 'Sign in is required'; end if;
  update public.friend_requests f
     set status = case when accept_request then 'accepted' else 'declined' end,
         responded_at = pg_catalog.now()
   where f.id = request_id and f.receiver_id = v_me and f.status = 'pending';
  return found;
end;
$$;

create or replace function public.list_my_friend_requests()
returns table (
  request_id uuid,
  other_user_id uuid,
  username text,
  display_name text,
  direction text,
  request_status text,
  created_at timestamptz
)
language sql
stable
security definer
set search_path = ''
as $$
  select f.id,
         p.user_id,
         p.username,
         p.display_name,
         case when f.receiver_id = auth.uid() then 'incoming' else 'outgoing' end,
         f.status,
         f.created_at
    from public.friend_requests f
    join public.profiles p on p.user_id = case when f.sender_id = auth.uid() then f.receiver_id else f.sender_id end
   where auth.uid() is not null
     and (f.sender_id = auth.uid() or f.receiver_id = auth.uid())
     and f.status in ('pending', 'accepted')
   order by f.created_at desc
   limit 100;
$$;

revoke all on function public.save_my_profile(text, text, text) from public, anon;
revoke all on function public.search_profiles(text) from public, anon;
revoke all on function public.send_friend_request(uuid) from public, anon;
revoke all on function public.respond_to_friend_request(uuid, boolean) from public, anon;
revoke all on function public.list_my_friend_requests() from public, anon;
grant execute on function public.save_my_profile(text, text, text) to authenticated;
grant execute on function public.search_profiles(text) to authenticated;
grant execute on function public.send_friend_request(uuid) to authenticated;
grant execute on function public.respond_to_friend_request(uuid, boolean) to authenticated;
grant execute on function public.list_my_friend_requests() to authenticated;
