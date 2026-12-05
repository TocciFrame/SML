-- ---------- new tables ----------
-- who sent each inbox message, as a one-way hash (never the real identity)
create table if not exists public.inbox_senders (
  message_id   bigint primary key references public.inbox_messages(id) on delete cascade,
  recipient_id uuid   not null references auth.users(id) on delete cascade,
  sender_hash  text   not null
);
create index if not exists inbox_senders_lookup on public.inbox_senders (recipient_id, sender_hash);

create table if not exists public.blocked_senders (
  recipient_id uuid not null references auth.users(id) on delete cascade,
  sender_hash  text not null,
  created_at   timestamptz not null default now(),
  primary key (recipient_id, sender_hash)
);

create table if not exists public.banned_words (
  word text primary key check (word = lower(word) and char_length(word) between 2 and 40)
);

create table if not exists public.rate_events (
  id         bigint generated always as identity primary key,
  actor      text not null,
  kind       text not null,
  created_at timestamptz not null default now()
);
create index if not exists rate_events_lookup on public.rate_events (actor, kind, created_at);

-- one report per user per note
delete from public.reports a using public.reports b
  where a.id > b.id and a.note_id = b.note_id and a.reporter_id = b.reporter_id;
create unique index if not exists reports_one_per_user on public.reports (note_id, reporter_id);

-- ---------- helpers (not callable from the app directly) ----------
create or replace function public.hit_rate_limit(p_actor text, p_kind text, p_max int, p_seconds int)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if random() < 0.05 then
    delete from public.rate_events where created_at < now() - interval '1 day';
  end if;
  if (select count(*) from public.rate_events
        where actor = p_actor and kind = p_kind
          and created_at > now() - make_interval(secs => p_seconds)) >= p_max then
    raise exception 'Slow down a little. Try again in a moment.';
  end if;
  insert into public.rate_events (actor, kind) values (p_actor, p_kind);
end $$;

create or replace function public.has_banned_word(p_text text)
returns boolean language sql security definer set search_path = '' stable as $$
  select exists (select 1 from public.banned_words w
                 where position(w.word in lower(coalesce(p_text, ''))) > 0);
$$;

revoke execute on function public.hit_rate_limit, public.has_banned_word from public, anon, authenticated;

-- ---------- wall notes: banned words check ----------
create or replace function public.create_note(
  p_to text, p_body text, p_mood text, p_color text, p_x int, p_y int, p_z int, p_rot int)
returns bigint language plpgsql security definer set search_path = '' as $$
declare new_id bigint;
begin
  if auth.uid() is null then raise exception 'Please sign in first.'; end if;
  if public.has_banned_word(p_to) or public.has_banned_word(p_body) then
    raise exception 'That note contains words that are not allowed.';
  end if;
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

-- ---------- likes: rate limited (40 per minute) ----------
create or replace function public.toggle_like(p_note_id bigint)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'Please sign in first.'; end if;
  perform public.hit_rate_limit(auth.uid()::text, 'like', 40, 60);
  if exists (select 1 from public.note_likes where note_id = p_note_id and user_id = auth.uid()) then
    delete from public.note_likes where note_id = p_note_id and user_id = auth.uid();
  else
    insert into public.note_likes (note_id, user_id) values (p_note_id, auth.uid());
  end if;
end $$;

-- ---------- reports: once per user, rate limited, auto-hide at 3 open reports ----------
create or replace function public.report_note(p_note_id bigint, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare open_count int;
begin
  if auth.uid() is null then raise exception 'Please sign in first.'; end if;
  perform public.hit_rate_limit(auth.uid()::text, 'report', 20, 3600);
  insert into public.reports (note_id, reporter_id, reason)
  values (p_note_id, auth.uid(), left(coalesce(p_reason, 'inappropriate'), 200))
  on conflict (note_id, reporter_id) do nothing;

  select count(*) into open_count from public.reports where note_id = p_note_id and status = 'open';
  if open_count >= 3 then
    update public.notes set hidden = true where id = p_note_id;   -- an admin can restore it
  end if;
end $$;

-- ---------- anonymous sending: banned words, blocked senders, per-sender limits ----------
drop function if exists public.send_anonymous_message(text, text);

create or replace function public.send_anonymous_message(p_username text, p_body text, p_token text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare target uuid; h text; new_id bigint;
begin
  select id into target from public.profiles where username = lower(trim(p_username));
  if target is null then raise exception 'That page does not exist.'; end if;
  if char_length(trim(coalesce(p_body, ''))) = 0 then raise exception 'Write something first.'; end if;
  if public.has_banned_word(p_body) then
    raise exception 'That message contains words that are not allowed.';
  end if;

  if p_token is not null and char_length(p_token) between 8 and 100 then
    -- one-way hash, different for every inbox, so nobody can be tracked across inboxes
    h := encode(sha256(convert_to(p_token || ':' || target::text, 'utf8')), 'hex');
    -- blocked senders get a normal "sent" screen, but nothing reaches the inbox
    if exists (select 1 from public.blocked_senders where recipient_id = target and sender_hash = h) then
      return;
    end if;
    perform public.hit_rate_limit(h, 'send', 5, 60);   -- 5 messages per minute per sender
  end if;

  -- spam limit: 30 messages per minute per inbox
  if (select count(*) from public.inbox_messages
        where recipient_id = target and created_at > now() - interval '1 minute') >= 30 then
    raise exception 'This inbox is getting a lot of notes. Try again soon.';
  end if;

  insert into public.inbox_messages (recipient_id, body) values (target, left(trim(p_body), 500))
  returning id into new_id;
  if h is not null then
    insert into public.inbox_senders (message_id, recipient_id, sender_hash) values (new_id, target, h);
  end if;
end $$;

-- ---------- owner: block a sender ----------
create or replace function public.block_sender(p_message_id bigint)
returns void language plpgsql security definer set search_path = '' as $$
declare h text;
begin
  if auth.uid() is null then raise exception 'Please sign in first.'; end if;
  select s.sender_hash into h
    from public.inbox_senders s join public.inbox_messages m on m.id = s.message_id
   where s.message_id = p_message_id and m.recipient_id = auth.uid();

  if h is not null then
    insert into public.blocked_senders (recipient_id, sender_hash) values (auth.uid(), h)
    on conflict do nothing;
    -- remove everything that sender already left in this inbox
    delete from public.inbox_messages
     where recipient_id = auth.uid()
       and id in (select message_id from public.inbox_senders
                   where recipient_id = auth.uid() and sender_hash = h);
  else
    -- older message with no sender info: it can only be deleted
    delete from public.inbox_messages where id = p_message_id and recipient_id = auth.uid();
  end if;
end $$;

-- ---------- admin actions (each checks is_admin) ----------
create or replace function public.admin_set_note_hidden(p_id bigint, p_hidden boolean)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'Admins only.'; end if;
  update public.notes set hidden = p_hidden where id = p_id;
  update public.reports set status = 'resolved' where note_id = p_id and status = 'open';
end $$;

create or replace function public.admin_delete_note(p_id bigint)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'Admins only.'; end if;
  delete from public.notes where id = p_id;
end $$;

create or replace function public.admin_resolve_reports(p_note_id bigint)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'Admins only.'; end if;
  update public.reports set status = 'resolved' where note_id = p_note_id and status = 'open';
end $$;

create or replace function public.admin_add_banned_word(p_word text)
returns void language plpgsql security definer set search_path = '' as $$
declare w text := lower(trim(coalesce(p_word, '')));
begin
  if not public.is_admin() then raise exception 'Admins only.'; end if;
  if char_length(w) not between 2 and 40 then raise exception 'A banned word needs 2 to 40 characters.'; end if;
  insert into public.banned_words (word) values (w) on conflict do nothing;
end $$;

create or replace function public.admin_remove_banned_word(p_word text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'Admins only.'; end if;
  delete from public.banned_words where word = lower(trim(p_word));
end $$;

-- ---------- row level security + permissions ----------
alter table public.inbox_senders   enable row level security;
alter table public.blocked_senders enable row level security;
alter table public.banned_words    enable row level security;
alter table public.rate_events     enable row level security;

drop policy if exists "admin reads banned words" on public.banned_words;
create policy "admin reads banned words" on public.banned_words for select using (public.is_admin());

-- these tables are only touched by the functions above, never directly from the app
revoke all on public.inbox_senders, public.blocked_senders, public.rate_events from anon, authenticated;
revoke all on public.banned_words from anon, authenticated;
grant select on public.banned_words to authenticated;      -- admins only, enforced by RLS

revoke execute on function
  public.block_sender, public.admin_set_note_hidden, public.admin_delete_note,
  public.admin_resolve_reports, public.admin_add_banned_word, public.admin_remove_banned_word
  from public, anon;
grant execute on function
  public.block_sender, public.admin_set_note_hidden, public.admin_delete_note,
  public.admin_resolve_reports, public.admin_add_banned_word, public.admin_remove_banned_word
  to authenticated;

grant execute on function public.send_anonymous_message(text, text, text) to anon, authenticated;