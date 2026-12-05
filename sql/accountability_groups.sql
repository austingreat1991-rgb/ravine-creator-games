-- Dec 5 2026: Accountability groups (Creator Games tab).
-- Small private group chats with photo uploads. Austin (admin) sees and posts in every group,
-- makes the groups and picks who is in them. Hidden from creators until Austin switches it on
-- (app.settings key 'acc_visible' = 'true').
-- Sales numbers: creators see their OWN numbers plus everyone's videos submitted. Other members'
-- sales are admin only (creators never see each other's earnings).
-- Additive only: new tables, functions, one storage bucket and its policies. UNDO at the bottom.
begin;

create table if not exists app.acc_groups (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(trim(name)) between 1 and 60),
  created_at timestamptz not null default now(),
  archived_at timestamptz);

create table if not exists app.acc_members (
  group_id uuid not null references app.acc_groups(id) on delete cascade,
  creator_id uuid not null references app.creators(id) on delete cascade,
  added_at timestamptz not null default now(),
  last_read_at timestamptz,
  primary key (group_id, creator_id));
create index if not exists acc_members_creator on app.acc_members (creator_id);

create table if not exists app.acc_messages (
  id uuid primary key default gen_random_uuid(),
  group_id uuid not null references app.acc_groups(id) on delete cascade,
  creator_id uuid references app.creators(id) on delete set null,
  from_admin boolean not null default false,
  body text check (body is null or length(body) <= 2000),
  image_path text,
  request_id text,
  created_at timestamptz not null default now(),
  deleted_at timestamptz,
  check (coalesce(length(trim(body)),0) > 0 or image_path is not null));
create index if not exists acc_messages_group on app.acc_messages (group_id, created_at desc);
create unique index if not exists acc_messages_req on app.acc_messages (request_id) where request_id is not null;

alter table app.acc_groups enable row level security;
alter table app.acc_members enable row level security;
alter table app.acc_messages enable row level security;
revoke all on app.acc_groups, app.acc_members, app.acc_messages from anon, authenticated;

insert into app.settings (key, value) values ('acc_visible', 'false') on conflict (key) do nothing;

-- can the signed-in user see this group? (used by the storage policies too)
create or replace function app.acc_can(p_group text) returns boolean
 language sql stable security definer set search_path to 'app', 'public' as $f$
  select coalesce(app.is_admin(), false) or exists (
    select 1 from app.acc_members m join app.acc_groups g on g.id = m.group_id
     where m.group_id::text = p_group and g.archived_at is null and m.creator_id = app.my_creator_id()) $f$;

-- per-creator numbers for the group card (this month)
create or replace function app.acc_stats(p_creator uuid) returns jsonb
 language sql stable security definer set search_path to 'app', 'public' as $f$
  with c as (select cp.key, cp.starts_at, cp.ends_at from app.campaigns cp where cp.key = app.current_campaign())
  select jsonb_build_object(
    'videos', (select count(*) from app.submissions s, c where s.creator_id = p_creator and s.deleted_at is null and s.submitted_at >= c.starts_at and s.submitted_at < c.ends_at),
    'approved', (select count(*) from app.submissions s, c where s.creator_id = p_creator and s.deleted_at is null and s.status = 'approved' and s.submitted_at >= c.starts_at and s.submitted_at < c.ends_at),
    'trybe_sales', (select n.month_sales from app.creator_numbers n, c where n.creator_id = p_creator and n.campaign_key = c.key),
    'aff_sales', (select coalesce(sum(a.amount) filter (where not a.refunded), 0) from app.affiliate_sales a, c where a.creator_id = p_creator and a.placed_at >= c.starts_at and a.placed_at < c.ends_at)) $f$;

-- creator view: my groups (or admin: every open group)
create or replace function app.acc_my() returns jsonb
 language plpgsql stable security definer set search_path to 'app', 'public' as $f$
declare me uuid := app.my_creator_id(); adm boolean := coalesce(app.is_admin(), false); vis boolean;
begin
  select coalesce((select value::text from app.settings where key = 'acc_visible'), 'false') in ('true','"true"') into vis;
  return jsonb_build_object('visible', vis, 'admin', adm, 'me', me,
    'groups', coalesce((select jsonb_agg(x order by x->>'name') from (
      select jsonb_build_object('id', g.id, 'name', g.name,
        'members', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'name', c.display_name,
                       'stats', case when adm or c.id = me then app.acc_stats(c.id)
                                     else (app.acc_stats(c.id) - 'trybe_sales' - 'aff_sales') end) order by c.display_name), '[]'::jsonb)
                    from app.acc_members m join app.creators c on c.id = m.creator_id where m.group_id = g.id),
        'last', (select jsonb_build_object('at', x.created_at, 'text', coalesce(nullif(trim(x.body),''), 'Photo'),
                   'who', case when x.from_admin then 'Austin' else (select display_name from app.creators where id = x.creator_id) end)
                 from app.acc_messages x where x.group_id = g.id and x.deleted_at is null order by x.created_at desc limit 1),
        'unread', (select count(*) from app.acc_messages x left join app.acc_members mm on mm.group_id = g.id and mm.creator_id = me
                   where x.group_id = g.id and x.deleted_at is null and x.creator_id is distinct from me and not (adm and x.from_admin)
                     and x.created_at > coalesce(mm.last_read_at, case when adm then now() else '-infinity'::timestamptz end))) x
      from app.acc_groups g
     where g.archived_at is null and (adm or exists (select 1 from app.acc_members m where m.group_id = g.id and m.creator_id = me))) s(x)), '[]'::jsonb));
end $f$;

create or replace function app.acc_messages_list(p_group uuid, p_after timestamptz default null) returns jsonb
 language plpgsql security definer set search_path to 'app', 'public' as $f$
declare me uuid := app.my_creator_id(); adm boolean := coalesce(app.is_admin(), false);
begin
  if not app.acc_can(p_group::text) then raise exception 'not in this group' using errcode = '42501'; end if;
  update app.acc_members set last_read_at = now() where group_id = p_group and creator_id = me;
  return coalesce((select jsonb_agg(x order by (x->>'at')) from (
    select jsonb_build_object('id', m.id, 'at', m.created_at, 'body', m.body, 'image', m.image_path,
      'admin', m.from_admin, 'mine', (adm and m.from_admin) or (not m.from_admin and m.creator_id = me),
      'who', case when m.from_admin then 'Austin' else c.display_name end, 'creator_id', m.creator_id) x
    from app.acc_messages m left join app.creators c on c.id = m.creator_id
   where m.group_id = p_group and m.deleted_at is null and (p_after is null or m.created_at > p_after)
   order by m.created_at desc limit 200) s), '[]'::jsonb);
end $f$;

create or replace function app.acc_send(p_group uuid, p_body text default null, p_image text default null, p_request_id text default null) returns jsonb
 language plpgsql security definer set search_path to 'app', 'public' as $f$
declare me uuid := app.my_creator_id(); adm boolean := coalesce(app.is_admin(), false); r app.acc_messages;
begin
  if not app.acc_can(p_group::text) then return jsonb_build_object('ok', false, 'why', 'You are not in this group.'); end if;
  if not adm and coalesce((select value::text from app.settings where key = 'acc_visible'), 'false') not in ('true','"true"') then
    return jsonb_build_object('ok', false, 'why', 'Accountability groups are not open yet.'); end if;
  p_body := nullif(trim(coalesce(p_body,'')), '');
  if p_body is null and p_image is null then return jsonb_build_object('ok', false, 'why', 'Type a message or add a photo.'); end if;
  if length(p_body) > 2000 then return jsonb_build_object('ok', false, 'why', 'That message is too long.'); end if;
  if p_image is not null and split_part(p_image, '/', 1) <> p_group::text then return jsonb_build_object('ok', false, 'why', 'That photo belongs to another group.'); end if;
  if p_request_id is not null and exists (select 1 from app.acc_messages where request_id = p_request_id) then
    return jsonb_build_object('ok', true, 'why', 'duplicate'); end if;
  insert into app.acc_messages (group_id, creator_id, from_admin, body, image_path, request_id)
  values (p_group, me, adm, p_body, p_image, p_request_id) returning * into r;
  update app.acc_members set last_read_at = now() where group_id = p_group and creator_id = me;
  return jsonb_build_object('ok', true, 'id', r.id, 'at', r.created_at);
end $f$;

create or replace function app.acc_delete(p_id uuid) returns jsonb
 language plpgsql security definer set search_path to 'app', 'public' as $f$
declare me uuid := app.my_creator_id(); adm boolean := coalesce(app.is_admin(), false);
begin
  update app.acc_messages set deleted_at = now()
   where id = p_id and deleted_at is null and (adm or (creator_id = me and not from_admin));
  return jsonb_build_object('ok', found);
end $f$;

-- admin: every group with members' full numbers, plus the roster to pick from
create or replace function app.acc_admin() returns jsonb
 language plpgsql stable security definer set search_path to 'app', 'public' as $f$
begin
  if not coalesce(app.is_admin(), false) then raise exception 'admin only' using errcode = '42501'; end if;
  return jsonb_build_object(
    'visible', coalesce((select value::text from app.settings where key = 'acc_visible'), 'false') in ('true','"true"'),
    'groups', coalesce((select jsonb_agg(jsonb_build_object('id', g.id, 'name', g.name, 'created_at', g.created_at,
        'messages', (select count(*) from app.acc_messages x where x.group_id = g.id and x.deleted_at is null),
        'members', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'name', c.display_name, 'stats', app.acc_stats(c.id)) order by c.display_name), '[]'::jsonb)
                      from app.acc_members m join app.creators c on c.id = m.creator_id where m.group_id = g.id)) order by g.name)
      from app.acc_groups g where g.archived_at is null), '[]'::jsonb),
    'roster', coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'name', c.display_name,
        'group', (select m.group_id from app.acc_members m join app.acc_groups g on g.id = m.group_id where m.creator_id = c.id and g.archived_at is null limit 1)) order by c.display_name)
      from app.creators c where app.on_roster(c.id)), '[]'::jsonb));
end $f$;

create or replace function app.acc_admin_save(p_id uuid, p_name text, p_members uuid[]) returns jsonb
 language plpgsql security definer set search_path to 'app', 'public' as $f$
declare gid uuid := p_id;
begin
  if not coalesce(app.is_admin(), false) then raise exception 'admin only' using errcode = '42501'; end if;
  if coalesce(length(trim(p_name)),0) = 0 then return jsonb_build_object('ok', false, 'why', 'Give the group a name.'); end if;
  if gid is null then insert into app.acc_groups (name) values (trim(p_name)) returning id into gid;
  else update app.acc_groups set name = trim(p_name) where id = gid and archived_at is null;
       if not found then return jsonb_build_object('ok', false, 'why', 'That group no longer exists.'); end if; end if;
  delete from app.acc_members where group_id = gid and not (creator_id = any(coalesce(p_members, '{}')));
  insert into app.acc_members (group_id, creator_id)
  select gid, x from unnest(coalesce(p_members, '{}')) x where exists (select 1 from app.creators c where c.id = x)
  on conflict do nothing;
  return jsonb_build_object('ok', true, 'id', gid);
end $f$;

create or replace function app.acc_admin_archive(p_id uuid) returns jsonb
 language plpgsql security definer set search_path to 'app', 'public' as $f$
begin
  if not coalesce(app.is_admin(), false) then raise exception 'admin only' using errcode = '42501'; end if;
  update app.acc_groups set archived_at = now() where id = p_id and archived_at is null;
  return jsonb_build_object('ok', found);
end $f$;

create or replace function app.acc_admin_visible(p_on boolean) returns jsonb
 language plpgsql security definer set search_path to 'app', 'public' as $f$
begin
  if not coalesce(app.is_admin(), false) then raise exception 'admin only' using errcode = '42501'; end if;
  update app.settings set value = case when p_on then 'true' else 'false' end where key = 'acc_visible';
  return jsonb_build_object('ok', true, 'visible', p_on);
end $f$;

revoke all on function app.acc_can(text), app.acc_stats(uuid), app.acc_my(), app.acc_messages_list(uuid, timestamptz),
  app.acc_send(uuid, text, text, text), app.acc_delete(uuid), app.acc_admin(), app.acc_admin_save(uuid, text, uuid[]),
  app.acc_admin_archive(uuid), app.acc_admin_visible(boolean) from public, anon;
grant execute on function app.acc_can(text), app.acc_my(), app.acc_messages_list(uuid, timestamptz),
  app.acc_send(uuid, text, text, text), app.acc_delete(uuid), app.acc_admin(), app.acc_admin_save(uuid, text, uuid[]),
  app.acc_admin_archive(uuid), app.acc_admin_visible(boolean) to authenticated;

-- photos: private bucket, one folder per group
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('acc-chat', 'acc-chat', false, 5242880, array['image/jpeg','image/png','image/webp'])
on conflict (id) do nothing;
create policy "acc chat: group members upload" on storage.objects for insert to authenticated
  with check (bucket_id = 'acc-chat' and app.acc_can((storage.foldername(name))[1]));
create policy "acc chat: group members view" on storage.objects for select to authenticated
  using (bucket_id = 'acc-chat' and app.acc_can((storage.foldername(name))[1]));

select 'Accountability groups installed' result,
  (select value from app.settings where key = 'acc_visible') visible_to_creators;
commit;

-- UNDO:
-- begin;
-- drop policy "acc chat: group members upload" on storage.objects; drop policy "acc chat: group members view" on storage.objects;
-- drop function app.acc_admin_visible(boolean), app.acc_admin_archive(uuid), app.acc_admin_save(uuid,text,uuid[]), app.acc_admin(),
--   app.acc_delete(uuid), app.acc_send(uuid,text,text,text), app.acc_messages_list(uuid,timestamptz), app.acc_my(), app.acc_stats(uuid), app.acc_can(text);
-- drop table app.acc_messages, app.acc_members, app.acc_groups; delete from app.settings where key = 'acc_visible';
-- commit;   (empty the acc-chat bucket in Storage, then delete it)
