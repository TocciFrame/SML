-- Edit + delete your own wall notes  (run once, AFTER moderation.sql)
-- Safe to re-run.
create or replace function public.update_own_note(
  p_id bigint, p_to text, p_body text, p_mood text, p_color text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'Please sign in first.'; end if;
  if char_length(trim(coalesce(p_body, ''))) = 0 then raise exception 'Write something first.'; end if;
  if public.has_banned_word(p_to) or public.has_banned_word(p_body) then
    raise exception 'That note contains words that are not allowed.';
  end if;
  update public.notes n
     set to_name = left(trim(p_to), 40), body = left(trim(p_body), 280), mood = p_mood, color = p_color
    from public.note_owners o
   where o.note_id = n.id and n.id = p_id and o.author_id = auth.uid();
  if not found then raise exception 'You can only edit your own notes.'; end if;
end $$;

create or replace function public.delete_own_note(p_id bigint)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'Please sign in first.'; end if;
  delete from public.notes n
   using public.note_owners o
   where o.note_id = n.id and n.id = p_id and o.author_id = auth.uid();
  if not found then raise exception 'You can only delete your own notes.'; end if;
end $$;

revoke execute on function public.update_own_note, public.delete_own_note from public, anon;
grant execute on function public.update_own_note, public.delete_own_note to authenticated;