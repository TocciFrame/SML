-- =====================================================================
-- SML database schema for Supabase  (run once in: SQL Editor -> New query)
-- Safe to re-run: uses "if not exists" / "create or replace" where possible.
-- =====================================================================

-- ---------- tables ----------
create table if not exists public.profiles (
  id           uuid primary key references auth.users(id) on delete cascade,
  username     text not null unique check (username ~ '^[a-z0-9-]{3,30}$'),
  display_name text not null check (char_length(display_name) between 1 and 60),
  role         text not null default 'user' check (role in ('user', 'admin')),
  created_at   timestamptz not null default now()
);

-- public wall notes. NOTE: there is no author column here on purpose,
-- so nobody can see who posted a note (the author lives in note_owners).
create table if not exists public.notes (
  id         bigint generated always as identity primary key,
  to_name    text not null check (char_length(to_name) between 1 and 40),
  body       text not null check (char_length(body) between 1 and 280),
  mood       text not null default 'happy',
  color      text not null default '#ffe680' check (color ~ '^#[0-9a-fA-F]{6}$'),
  x          int  not null default 0,
  y          int  not null default 0,
  z          int  not null default 1,
  rot        int  not null default 0,
  likes      int  not null default 0,
  hidden     boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists public.note_owners (
  note_id   bigint primary key references public.notes(id) on delete cascade,
  author_id uuid not null references auth.users(id) on delete cascade
);

create table if not exists public.note_likes (
  note_id bigint not null references public.notes(id) on delete cascade,
  user_id uuid   not null references auth.users(id) on delete cascade,
  primary key (note_id, user_id)
);

create table if not exists public.reports (
  id          bigint generated always as identity primary key,
  note_id     bigint not null references public.notes(id) on delete cascade,
  reporter_id uuid references auth.users(id) on delete set null,
  reason      text not null default 'inappropriate' check (char_length(reason) <= 200),
  status      text not null default 'open' check (status in ('open', 'resolved')),
  created_at  timestamptz not null default now()
);

create table if not exists public.inbox_messages (
  id           bigint generated always as identity primary key,
  recipient_id uuid not null references auth.users(id) on delete cascade,
  body         text not null check (char_length(body) between 1 and 500),
  created_at   timestamptz not null default now()
);

-- only username + display name are public (used by the "send a note" page)
create or replace view public.public_profiles as
  select username, display_name from public.profiles;

-- ---------- helpers ----------
create or replace function public.is_admin()
returns boolean language sql security definer set search_path = '' stable as $$
  select exists (select 1 from public.profiles where id = auth.uid() and role = 'admin');
$$;

-- create the profile automatically when someone registers
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles (id, username, display_name)
  values (
    new.id,
    lower(coalesce(new.raw_user_meta_data ->> 'username', 'user-' || substr(new.id::text, 1, 8))),
    coalesce(nullif(new.raw_user_meta_data ->> 'display_name', ''), 'friend')
  );
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- keep notes.likes in sync
create or replace function public.sync_like_count()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    update public.notes set likes = likes + 1 where id = new.note_id;
  else
    update public.notes set likes = greatest(likes - 1, 0) where id = old.note_id;
  end if;
  return null;
end $$;

drop trigger if exists on_like_change on public.note_likes;
create trigger on_like_change after insert or delete on public.note_likes
  for each row execute function public.sync_like_count();

-- ---------- app functions (called from C# with supabase.Rpc) ----------
create or replace function public.create_note(
  p_to text, p_body text, p_mood text, p_color text, p_x int, p_y int, p_z int, p_rot int)
returns bigint language plpgsql security definer set search_path = '' as $$
declare new_id bigint;
begin
  if auth.uid() is null then raise exception 'Please sign in first.'; end if;
  -- spam limit: 10 notes per hour per user
  if (select count(*) from public.note_owners o join public.notes n on n.id = o.note_id
        where o.author_id = auth.uid() and n.created_at > now() - interval '1 hour') >= 10 then
    raise exception 'You are posting too fast. Try again in a little while.';
  end if;
  insert into public.notes (to_name, body, mood, color, x, y, z, rot)
  values (left(trim(p_to), 40), left(trim(p_body), 280), p_mood, p_color, p_x, p_y, p_z, p_rot)
  returning id into new_id;
  insert into public.note_owners (note_id, author_id) values (new_id, auth.uid());
  return new_id;
end $$;

create or replace function public.move_note(p_id bigint, p_x int, p_y int, p_z int)
returns void language plpgsql security definer set search_path = '' as $$
begin
  update public.notes set x = p_x, y = p_y, z = p_z
  where id = p_id and exists (select 1 from public.note_owners where note_id = p_id and author_id = auth.uid());
end $$;

create or replace function public.toggle_like(p_note_id bigint)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'Please sign in first.'; end if;
  if exists (select 1 from public.note_likes where note_id = p_note_id and user_id = auth.uid()) then
    delete from public.note_likes where note_id = p_note_id and user_id = auth.uid();
  else
    insert into public.note_likes (note_id, user_id) values (p_note_id, auth.uid());
  end if;
end $$;

create or replace function public.report_note(p_note_id bigint, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'Please sign in first.'; end if;
  insert into public.reports (note_id, reporter_id, reason)
  values (p_note_id, auth.uid(), left(coalesce(p_reason, 'inappropriate'), 200));
end $$;

-- anyone (even signed out) can drop an anonymous note in someone's inbox
create or replace function public.send_anonymous_message(p_username text, p_body text)
returns void language plpgsql security definer set search_path = '' as $$
declare target uuid;
begin
  select id into target from public.profiles where username = lower(trim(p_username));
  if target is null then raise exception 'That page does not exist.'; end if;
  if char_length(trim(coalesce(p_body, ''))) = 0 then raise exception 'Write something first.'; end if;
  -- spam limit: 20 messages per minute per inbox
  if (select count(*) from public.inbox_messages
        where recipient_id = target and created_at > now() - interval '1 minute') >= 20 then
    raise exception 'This inbox is getting a lot of notes. Try again soon.';
  end if;
  insert into public.inbox_messages (recipient_id, body) values (target, left(trim(p_body), 500));
end $$;

-- ---------- row level security ----------
alter table public.profiles       enable row level security;
alter table public.notes          enable row level security;
alter table public.note_owners    enable row level security;
alter table public.note_likes     enable row level security;
alter table public.reports        enable row level security;
alter table public.inbox_messages enable row level security;

drop policy if exists "read own profile"      on public.profiles;
drop policy if exists "read visible notes"    on public.notes;
drop policy if exists "admin edits notes"     on public.notes;
drop policy if exists "read own note links"   on public.note_owners;
drop policy if exists "read own likes"        on public.note_likes;
drop policy if exists "admin reads reports"   on public.reports;
drop policy if exists "admin updates reports" on public.reports;
drop policy if exists "read own inbox"        on public.inbox_messages;
drop policy if exists "delete own inbox"      on public.inbox_messages;

create policy "read own profile"      on public.profiles for select using (id = auth.uid() or public.is_admin());
create policy "read visible notes"    on public.notes for select using (hidden = false or public.is_admin());
create policy "admin edits notes"     on public.notes for update using (public.is_admin()) with check (public.is_admin());
create policy "read own note links"   on public.note_owners for select using (author_id = auth.uid());
create policy "read own likes"        on public.note_likes for select using (user_id = auth.uid());
create policy "admin reads reports"   on public.reports for select using (public.is_admin());
create policy "admin updates reports" on public.reports for update using (public.is_admin());
create policy "read own inbox"        on public.inbox_messages for select using (recipient_id = auth.uid());
create policy "delete own inbox"      on public.inbox_messages for delete using (recipient_id = auth.uid());

-- ---------- permissions for the Data API (grants) ----------
grant usage on schema public to anon, authenticated;
grant select on public.notes, public.public_profiles to anon, authenticated;
grant select on public.profiles, public.note_owners, public.note_likes, public.reports, public.inbox_messages to authenticated;
grant update on public.notes, public.reports to authenticated;   -- admins only, enforced by RLS
grant delete on public.inbox_messages to authenticated;

revoke execute on function public.create_note, public.move_note, public.toggle_like, public.report_note from public, anon;
grant  execute on function public.create_note, public.move_note, public.toggle_like, public.report_note to authenticated;
grant  execute on function public.send_anonymous_message to anon, authenticated;

-- ---------- realtime ----------
alter publication supabase_realtime add table public.notes;
alter publication supabase_realtime add table public.inbox_messages;

-- To make yourself an admin later (replace the email):
--   update public.profiles set role = 'admin'
--   where id = (select id from auth.users where email = 'you@example.com');