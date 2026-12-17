-- Dec 17 2026 (Austin): Reddit hub. Diego runs the Reddit side.
--   reddit_communities: what a Reddit lead or an admin has recorded about a community's rules (status + note).
--     It also holds communities added after Diego's first directory of 28 (those 28 live in the app code).
--   reddit_leads: creators who may edit those notes. Only an admin can add or remove a lead. This file adds nobody.
--   reddit_hub(): one read for the Reddit page: community notes, team totals, top contributors.
--     Names and counts only. Never sales, earnings or anyone's Reddit links.
-- Additive only. UNDO at the bottom.
begin;

create table if not exists app.reddit_communities (
  name text primary key check (name ~ '^[a-z0-9_]{2,21}$'),
  display text not null,
  tier int check (tier between 1 and 4),
  opportunity text check (opportunity is null or length(opportunity) <= 80),
  status text not null default 'unchecked' check (status in ('unchecked','ok','no_links','comments_only','no_promo','unavailable')),
  note text check (note is null or length(note) <= 600),
  checked_at timestamptz,
  checked_by uuid references app.creators(id) on delete set null,
  updated_at timestamptz not null default now());
alter table app.reddit_communities enable row level security;
revoke all on app.reddit_communities from anon, authenticated;

create table if not exists app.reddit_leads (
  creator_id uuid primary key references app.creators(id) on delete cascade,
  set_at timestamptz not null default now());
alter table app.reddit_leads enable row level security;
revoke all on app.reddit_leads from anon, authenticated;

-- 'r/Shooting', 'https://www.reddit.com/r/Shooting/comments/..', 'Shooting' -> 'shooting'
create or replace function app._rd_norm(p text) returns text language sql immutable as $f$
  select nullif(lower(substring(regexp_replace(btrim(coalesce(p, '')), '^(https?://)?((www|old|new|np|m)\.)?(reddit\.com)?/?(r/)?', '', 'i') from '^[A-Za-z0-9_]{2,21}')), '') $f$;

create or replace function app._rd_can_edit() returns boolean
 language sql stable security definer set search_path to 'app', 'public' as $f$
  select coalesce(app.is_admin(), false) or exists (select 1 from app.reddit_leads l where l.creator_id = app.my_creator_id()) $f$;

create or replace function app.reddit_hub() returns jsonb
 language plpgsql stable security definer set search_path to 'app', 'public' as $f$
declare v_me uuid := app.my_creator_id(); v_adm boolean := coalesce(app.is_admin(), false);
  v_lead boolean; v_cur text; res jsonb;
begin
  if v_me is null and not v_adm then return jsonb_build_object('ok', false); end if;
  v_lead := exists (select 1 from app.reddit_leads l where l.creator_id = v_me);
  select period_key into v_cur from app.reward_periods where now() >= starts_at and now() < ends_at order by starts_at desc limit 1;
  with qi as (
    select i.creator_id, i.state, i.period_key,
           case when i.quest_key ~ '_reddit_home$' then 'ravineearprotection'
                else app._rd_norm(coalesce(i.evidence->-1->'data'->>'community', i.draft->>'community')) end comm
      from app.quest_instances i where i.quest_key ~ '^[a-z]{3}_reddit_'),
  done as (select * from qi where state = 'approved')
  select jsonb_build_object(
    'ok', true,
    'me', jsonb_build_object('admin', v_adm, 'lead', v_lead, 'can_edit', v_adm or v_lead),
    'period', v_cur,
    'leads', coalesce((select jsonb_agg(c.display_name order by c.display_name) from app.reddit_leads l join app.creators c on c.id = l.creator_id), '[]'::jsonb),
    'comms', coalesce((select jsonb_agg(jsonb_build_object('name', r.name, 'display', r.display, 'tier', r.tier, 'opportunity', r.opportunity,
                 'status', r.status, 'note', r.note, 'checked_at', r.checked_at,
                 'checked_by', (select c.display_name from app.creators c where c.id = r.checked_by)) order by r.name)
               from app.reddit_communities r where r.status <> 'unavailable' or v_adm or v_lead), '[]'::jsonb),
    'team', jsonb_build_object(
       'approved', (select count(*) from done),
       'approved_half', (select count(*) from done where period_key = v_cur),
       'pending', (select count(*) from qi where state = 'submitted'),
       'creators', (select count(distinct creator_id) from done),
       'communities', (select count(distinct comm) from done where comm is not null)),
    'by_comm', coalesce((select jsonb_object_agg(z.comm, z.n) from (select comm, count(*) n from done where comm is not null group by comm) z), '{}'::jsonb),
    'top', coalesce((select jsonb_agg(jsonb_build_object('name', t.name, 'n', t.n, 'me', t.cid = v_me) order by t.n desc, t.name)
               from (select d.creator_id cid, c.display_name as name, count(*) n from done d join app.creators c on c.id = d.creator_id
                      where d.period_key = v_cur group by d.creator_id, c.display_name order by count(*) desc, c.display_name limit 5) t), '[]'::jsonb),
    'roster', case when v_adm then (select jsonb_agg(jsonb_build_object('id', c.id, 'name', c.display_name,
                 'lead', exists (select 1 from app.reddit_leads l where l.creator_id = c.id)) order by c.display_name)
               from app.creators c where app.on_roster(c.id)) end
  ) into res;
  return res;
end $f$;

-- a Reddit lead or an admin records what a community's rules allow
create or replace function app.reddit_comm_set(p_name text, p_status text, p_note text default null, p_tier int default null, p_opportunity text default null) returns jsonb
 language plpgsql security definer set search_path to 'app', 'public' as $f$
declare k text := app._rd_norm(p_name);
  v_disp text := substring(regexp_replace(btrim(coalesce(p_name, '')), '^(https?://)?((www|old|new|np|m)\.)?(reddit\.com)?/?(r/)?', '', 'i') from '^[A-Za-z0-9_]{2,21}');
begin
  if not app._rd_can_edit() then raise exception 'not allowed' using errcode = '42501'; end if;
  if k is null then return jsonb_build_object('ok', false, 'why', 'That is not a community name. Use something like r/Hunting.'); end if;
  if p_status is null or p_status not in ('unchecked','ok','no_links','comments_only','no_promo','unavailable') then return jsonb_build_object('ok', false, 'why', 'Pick a status.'); end if;
  if length(coalesce(p_note, '')) > 600 then return jsonb_build_object('ok', false, 'why', 'Keep the note under 600 characters.'); end if;
  if length(coalesce(p_opportunity, '')) > 80 then return jsonb_build_object('ok', false, 'why', 'Keep the content idea under 80 characters.'); end if;
  insert into app.reddit_communities as r (name, display, tier, opportunity, status, note, checked_at, checked_by, updated_at)
  values (k, v_disp, case when p_tier between 1 and 4 then p_tier end, nullif(btrim(p_opportunity), ''), p_status, nullif(btrim(p_note), ''),
          case when p_status <> 'unchecked' then now() end, app.my_creator_id(), now())
  on conflict (name) do update set status = excluded.status, note = excluded.note,
     tier = coalesce(excluded.tier, r.tier), opportunity = coalesce(excluded.opportunity, r.opportunity),
     checked_at = excluded.checked_at, checked_by = excluded.checked_by, updated_at = now();
  return jsonb_build_object('ok', true, 'name', k);
end $f$;

-- admin only: who may edit community notes
create or replace function app.reddit_lead_set(p_creator uuid, p_on boolean) returns jsonb
 language plpgsql security definer set search_path to 'app', 'public' as $f$
begin
  if not coalesce(app.is_admin(), false) then raise exception 'admin only' using errcode = '42501'; end if;
  if p_on then insert into app.reddit_leads (creator_id) select p_creator where app.on_roster(p_creator) on conflict do nothing;
  else delete from app.reddit_leads where creator_id = p_creator; end if;
  return jsonb_build_object('ok', true, 'lead', exists (select 1 from app.reddit_leads where creator_id = p_creator));
end $f$;

revoke all on function app._rd_norm(text), app._rd_can_edit(), app.reddit_hub(), app.reddit_comm_set(text, text, text, int, text), app.reddit_lead_set(uuid, boolean) from public, anon;
grant execute on function app.reddit_hub(), app.reddit_comm_set(text, text, text, int, text), app.reddit_lead_set(uuid, boolean) to authenticated;

-- Reddit quests: the link has to be a live link (no screenshot instead), the format is a pick list,
-- and the disclosure goes in the first lines with Reddit's Brand Affiliate tag on.
update app.quest_catalog set steps = '["Join r/RavineEarProtection (open Reddit under Create)", "Build your post in the Reddit hub, or write your own: review, story, meme, gear picture, video, or your link and code", "Start with your disclosure and turn on Reddit’s Brand Affiliate tag. Links and codes are welcome here", "Post it, then tap Share and Copy link", "Paste the link here and submit"]'::jsonb, criteria = '["A new, original post in r/RavineEarProtection", "Disclosure in the first lines, in plain words: your Ravine affiliation and any incentives (commission, rewards, free product). Turn on Reddit’s Brand Affiliate tag too", "Accurate, verified product claims only: earbuds, rated 31 dB NRR. No unsupported hearing protection or safety claims", "The firearm is never the hero", "Never pose as an independent customer, invent a testimonial or coordinate upvotes. No second accounts", "Approval never depends on upvotes or a positive review"]'::jsonb, proof = '[{"type": "url", "field": "post", "label": "Link to your Reddit post", "help": "Open it on Reddit, tap Share, then Copy link. Paste it here.", "required": true, "shot": false}, {"type": "choice", "field": "format", "label": "What you posted", "options": ["Review", "Testimonial or story", "Meme", "Picture or gear showcase", "Video or demo", "Link or code share"], "required": true}]'::jsonb where quest_key = 'dec_reddit_home';
update app.quest_catalog set steps = '["Open the Reddit hub and pick a community from the directory. Read its current rules first", "Use Find questions to pull up real questions about hearing protection", "Answer one you have genuine experience with. Help first", "Start with your disclosure. Add a link or code only where the rules explicitly allow it", "Tap Share on your comment, then Copy link, and paste it here"]'::jsonb, criteria = '["A genuine answer to an existing question, not one you set up", "In a relevant community whose current rules allow it", "Disclosure in the first lines, in plain words: your Ravine affiliation and any incentives (commission, rewards, free product). Turn on Reddit’s Brand Affiliate tag too", "Affiliate links only where explicitly permitted", "Accurate, verified product claims only: earbuds, rated 31 dB NRR. No unsupported hearing protection or safety claims", "Written for that question. No copy-paste answers across communities", "Never pose as an independent customer, invent a testimonial or coordinate upvotes. No second accounts", "Approval never depends on upvotes or a positive review"]'::jsonb, proof = '[{"type": "url", "field": "comment", "label": "Link to your comment", "help": "Open it on Reddit, tap Share, then Copy link. Paste it here.", "required": true, "shot": false}, {"type": "text", "field": "community", "label": "Which community", "help": "For example r/Shooting.", "min": 3, "required": true}]'::jsonb where quest_key = 'dec_reddit_answer';
update app.quest_catalog set steps = '["Pick a community from the directory in the Reddit hub. It is a list of prospects, not an approved advertising list", "Read its current rules. If promotional or incentivized content is prohibited, do not post there", "Build the post in the hub or write your own. Make memes entertaining first", "Start with your disclosure and turn on Reddit’s Brand Affiliate tag", "Tap Share on your post, then Copy link, and paste it here"]'::jsonb, criteria = '["A new, original post in a relevant community whose current rules allow it", "Disclosure in the first lines, in plain words: your Ravine affiliation and any incentives (commission, rewards, free product). Turn on Reddit’s Brand Affiliate tag too", "Affiliate links only where explicitly permitted. Removing a link does not make a promotional post acceptable", "Accurate, verified product claims only: earbuds, rated 31 dB NRR. No unsupported hearing protection or safety claims", "The firearm is never the hero", "No copy-paste reviews across communities, and no reposting content a moderator removed", "Never pose as an independent customer, invent a testimonial or coordinate upvotes. No second accounts", "Approval never depends on upvotes or a positive review"]'::jsonb, proof = '[{"type": "url", "field": "post", "label": "Link to your Reddit post", "help": "Open it on Reddit, tap Share, then Copy link. Paste it here.", "required": true, "shot": false}, {"type": "text", "field": "community", "label": "Which community", "help": "For example r/Construction.", "min": 3, "required": true}, {"type": "choice", "field": "format", "label": "Format", "options": ["Review", "Testimonial or story", "Meme", "Picture or gear showcase", "Video or demo"], "required": true}]'::jsonb where quest_key = 'dec_reddit_post';

select 'rh' k,
  (select count(*) from app.reddit_communities) comms, (select count(*) from app.reddit_leads) leads,
  app._rd_norm('https://www.reddit.com/r/Shooting/comments/abc') || ',' || app._rd_norm('r/guns') || ',' || app._rd_norm('EDC') norm,
  (select string_agg(quest_key || ':' || jsonb_array_length(proof) || 'f/' || jsonb_array_length(steps) || 's', ' ' order by sort_order) from app.quest_catalog where quest_key like 'dec_reddit_%') quests;
commit;

-- UNDO:
-- begin;
-- drop function app.reddit_lead_set(uuid, boolean), app.reddit_comm_set(text, text, text, int, text), app.reddit_hub(), app._rd_can_edit(), app._rd_norm(text);
-- drop table app.reddit_leads, app.reddit_communities;
-- commit;
