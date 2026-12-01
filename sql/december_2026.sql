-- Ravine Creator Games · December 2026 setup
-- Safe to run before Dec 1: every December row is dated Dec 1 00:00 CT (06:00Z) onward,
-- and every function change keeps November working exactly as it does now.
-- Safe to run twice. All or nothing.
begin;

-- 1. December campaign + the two halves -------------------------------------------------------
insert into app.campaigns
select * from json_populate_record(null::app.campaigns, (
  select (row_to_json(c)::jsonb || jsonb_build_object(
    'key', '2026-12', 'name', 'December 2026',
    'starts_at', '2026-12-01T06:00:00+00:00', 'ends_at', '2027-01-01T06:00:00+00:00',
    'prize_total_cents', 0, 'prizes', '[]'::jsonb, 'created_at', now(),
    'payout_terms', 'December cash rewards are calculated January 1 from Trybe sales on videos posted in December. Rewards do not stack: you get the highest tier you reach. Paid out to your Trybe account. Ravine Elite only.'))::json
  from app.campaigns c where c.key = '2026-11'))
on conflict (key) do update set name = excluded.name, starts_at = excluded.starts_at, ends_at = excluded.ends_at,
  payout_terms = excluded.payout_terms, eligible_funnels = excluded.eligible_funnels, status = excluded.status;

insert into app.reward_periods (campaign_key, period_key, label, starts_at, ends_at) values
  ('2026-12', '2026-12-P1', 'Dec 1–15',  '2026-12-01T06:00:00+00:00', '2026-12-16T06:00:00+00:00'),
  ('2026-12', '2026-12-P2', 'Dec 16–31', '2026-12-16T06:00:00+00:00', '2027-01-01T06:00:00+00:00')
on conflict (campaign_key, period_key) do update set label = excluded.label, starts_at = excluded.starts_at, ends_at = excluded.ends_at;

-- 2. Quest cash tiers: both December halves use the Nov 16-30 (harder, sales-gated) ladder ----------
insert into app.milestones
select (json_populate_record(null::app.milestones, (row_to_json(m)::jsonb || jsonb_build_object(
          'id', replace(m.id, '2026-11-P2', h.pk), 'period_key', h.pk, 'campaign_key', '2026-12'))::json)).*
from app.milestones m cross join (values ('2026-12-P1'), ('2026-12-P2')) h(pk)
where m.period_key = '2026-11-P2'
on conflict (id) do nothing;

-- 3. December quests: the November set renamed for December -------------------------------------
--    November-only events are left out: Blaze Orange drop, Veterans Day, the gifting-skit weekend,
--    the 48-hour gifting sprint and BOGO.
insert into app.quest_catalog
select (json_populate_record(null::app.quest_catalog,
  replace(replace(replace(replace(replace(replace(replace(
    (row_to_json(q)::jsonb || jsonb_build_object('quest_key', 'dec_' || substr(q.quest_key, 5), 'campaign_key', '2026-12',
       'opens_at', null, 'closes_at', null))::text,
    ' A video used here cannot also count for the BOGO quest.', ''),
    'A video used here cannot also count for the BOGO quest', ''),
    'Gift guides are what people search in November and December', 'Gift guides are what people search all December'),
    'posted in November', 'posted in December'),
    'November', 'December'),
    '"nov_', '"dec_'),
    '2026-11', '2026-12')::json)).*
from app.quest_catalog q
where q.campaign_key = '2026-11'
  and q.quest_key not in ('nov_blaze3', 'nov_vets24', 'nov_gift_skit', 'nov_gift48', 'nov_bogo3')
on conflict (quest_key) do nothing;

-- 4. Team goal: $3M with the $25,000 pool ---------------------------------------------------------
insert into app.team_goals (month_key, label, goal, checkpoints, bonus_pool, starts_at, ends_at)
values ('2026-12', 'December', 3000000, array[750000, 1500000, 2250000]::numeric[], 25000,
        '2026-12-01T06:00:00+00:00', '2027-01-01T06:00:00+00:00')
on conflict (month_key) do update set goal = excluded.goal, checkpoints = excluded.checkpoints,
  bonus_pool = excluded.bonus_pool, starts_at = excluded.starts_at, ends_at = excluded.ends_at, label = excluded.label;

-- 5. Affiliate December: $1M goal, $10,000 pool, ten cash tiers -----------------------------------
insert into app.settings (key, value) values
  ('aff_goal_2026-12', '1000000'),
  ('aff_pool_2026-12', '10000'),
  ('aff_pool_min_2026-12', '1000'),
  ('aff_pool_max_2026-12', '2500')
on conflict (key) do update set value = excluded.value;

create or replace function app.my_affiliate_challenge(p_campaign text default null)
 returns jsonb
 language sql
 stable security definer
 set search_path to 'app', 'public'
as $function$
  with k as (select coalesce(p_campaign, app.current_campaign()) ck),
  c as (select cp.* from app.campaigns cp, k where cp.key = k.ck),
  me as (select app.my_reward_identity() rid),
  mine as (select coalesce(sum(a.amount) filter (where not a.refunded), 0) s, count(*) filter (where not a.refunded) n
           from app.affiliate_sales a join app.creators cr on cr.id = a.creator_id, c, me
           where cr.reward_identity = me.rid and a.placed_at >= c.starts_at and a.placed_at < c.ends_at),
  tot as (select t.total_sales, t.total_orders, t.data_through from app.affiliate_totals t, k where t.month_key = k.ck),
  st as (select
     coalesce((select value::numeric from app.settings, k where key = 'aff_goal_' || k.ck), 1000000) goal,
     coalesce((select value::numeric from app.settings, k where key = 'aff_pool_' || k.ck), 10000) pool,
     coalesce((select value::numeric from app.settings, k where key = 'aff_pool_min_' || k.ck), 1000) pmin,
     coalesce((select value::numeric from app.settings, k where key = 'aff_pool_max_' || k.ck), 2500) pmax)
  select jsonb_build_object(
    'campaign', (select jsonb_build_object('key', key, 'name', name, 'starts_at', starts_at, 'ends_at', ends_at) from c),
    'tiers', '[{"sales":1000,"cash":150},{"sales":2500,"cash":375},{"sales":5000,"cash":750},{"sales":10000,"cash":1500},
               {"sales":25000,"cash":3750},{"sales":50000,"cash":7500},{"sales":100000,"cash":15000},{"sales":250000,"cash":37500},
               {"sales":500000,"cash":75000},{"sales":1000000,"cash":150000}]'::jsonb,
    'sales', round((select s from mine), 2), 'orders', (select n from mine),
    'team_sales', round(coalesce((select total_sales from tot), 0), 2), 'team_orders', coalesce((select total_orders from tot), 0),
    'goal', (select goal from st), 'pool', (select pool from st), 'pool_min', (select pmin from st), 'pool_max', (select pmax from st),
    'reached', coalesce((select total_sales from tot), 0) >= (select goal from st),
    'share', case when coalesce((select total_sales from tot), 0) > 0 then round((select s from mine) / (select total_sales from tot), 6) else 0 end,
    'data_through', (select data_through from tot))
$function$;
grant execute on function app.my_affiliate_challenge(text) to authenticated, anon;

-- 6. December reward campaign: cash tiers on Trybe GMV from December-posted videos ----------------
create or replace function app.challenge_tiers(p_campaign text)
 returns jsonb language sql immutable as $function$
  select case when p_campaign >= '2026-12' then
   '[{"gmv":10000,"prize":"$500 cash","cash":500},
     {"gmv":25000,"prize":"$1,250 cash","cash":1250},
     {"gmv":50000,"prize":"$2,500 cash","cash":2500},
     {"gmv":100000,"prize":"$5,000 cash","cash":5000},
     {"gmv":300000,"prize":"$15,000 cash","cash":15000},
     {"gmv":500000,"prize":"$25,000 cash","cash":25000},
     {"gmv":1000000,"prize":"$50,000 cash","cash":50000}]'::jsonb
  else
   '[{"gmv":5000,"prize":"$500 cash","cash":500},
     {"gmv":10000,"prize":"MacBook Air","cash":1050},
     {"gmv":25000,"prize":"Pro camera kit (Sony mirrorless, lens, mic)","cash":2500},
     {"gmv":50000,"prize":"iPhone 18 Pro Max + DJI Mic Mini + gimbal","cash":5000},
     {"gmv":100000,"prize":"Rolex Submariner","cash":10000},
     {"gmv":300000,"prize":"Toyota Tundra","cash":30000},
     {"gmv":500000,"prize":"Cybertruck Cyberbeast","cash":50000},
     {"gmv":1000000,"prize":"Lamborghini Urus","cash":100000}]'::jsonb end
$function$;

CREATE OR REPLACE FUNCTION app.my_challenge_v1(p_campaign text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'app', 'public'
AS $function$
  with k as (select coalesce(p_campaign, app.current_campaign()) ck),
  c as (select cp.* from app.campaigns cp, k where cp.key = k.ck),
  me as (select app.my_creator_id() cid),
  v as (select s.id, s.creator_id, s.status, upper(coalesce(s.funnel, '')) f
        from app.submissions s, c
        where s.deleted_at is null and s.parent_id is null and coalesce(s.source, '') <> 'trybe_ads'
          and s.submitted_at >= c.starts_at and s.submitted_at < c.ends_at and app.on_roster(s.creator_id)),
  per as (select v.creator_id,
            coalesce(sum(m.sales), 0) gmv,
            count(distinct v.id) filter (where v.status = 'approved' and v.f <> 'BOF')
              + 0.5 * count(distinct v.id) filter (where v.status = 'approved' and v.f = 'BOF') vids
          from v left join app.video_metrics m on m.submission_id = v.id and m.range_key = (select ck from k)
          group by v.creator_id),
  mo as (select n.creator_id, greatest(n.month_sales, 0) s from app.creator_numbers n
         where app.on_roster(n.creator_id) and n.campaign_key = (select ck from k)),
  t as (select coalesce((select sum(gmv) from per), 0) gmv, coalesce((select sum(vids) from per), 0) vids, coalesce((select sum(s) from mo), 0) sales),
  g as (select * from app.team_goals where month_key = (select ck from k)),
  mine as (select coalesce((select gmv from per, me where per.creator_id = me.cid), 0) gmv,
                  coalesce((select vids from per, me where per.creator_id = me.cid), 0) vids,
                  coalesce((select s from mo, me where mo.creator_id = me.cid), 0) sales)
  select jsonb_build_object(
    'campaign', (select jsonb_build_object('key', key, 'name', name, 'starts_at', starts_at, 'ends_at', ends_at) from c),
    'tiers', app.challenge_tiers((select ck from k)),
    'cash_only', (select ck from k) >= '2026-12',
    'gmv', round((select gmv from mine), 2), 'videos', (select vids from mine), 'sales', round((select sales from mine), 2),
    'team', jsonb_build_object('gmv', round((select gmv from t), 2), 'videos', (select vids from t),
       'sales', round(coalesce((select tt.total_sales from app.team_goal_totals tt where tt.month_key = (select ck from k)), (select sales from t)), 2)),
    'goal', coalesce((select goal from g), 2000000), 'pool', coalesce((select bonus_pool from g), 25000),
    'share', jsonb_build_object(
       'sales_pct', case when (select sales from t) > 0 then round((select sales from mine) / (select sales from t), 6) else 0 end,
       'video_pct', case when (select vids from t) > 0 then round((select vids from mine) / (select vids from t), 6) else 0 end),
    'data_through', (select max(n.data_through) from app.creator_numbers n where n.campaign_key = (select ck from k)))
$function$;

-- 7. Weekly featured quest rotation for December --------------------------------------------------
CREATE OR REPLACE FUNCTION app.featured_rotation()
 RETURNS text[]
 LANGUAGE sql
 STABLE
 SET search_path TO 'app', 'public'
AS $function$
  select case when app.current_campaign() >= '2026-12'
    then array['dec_gift_women','dec_field','dec_versus','dec_buddy','dec_gift_men','dec_comment','dec_spanish','dec_unaware','dec_newangle3','dec_ai_kb9','dec_recreate','dec_weakspot']
    when app.current_campaign() = '2026-11'
    then array['nov_gift_women','nov_field','nov_versus','nov_buddy','nov_gift_men','nov_comment','nov_spanish','nov_unaware','nov_newangle3','nov_ai_kb9','nov_recreate','nov_weakspot']
    else array['oct_newangle3','oct_field','oct_gift','oct_buddy','oct_comment','oct_spanish','oct_objection','oct_unaware','oct_ai_kb9','oct_recreate','oct_weakspot','oct_sprint3'] end
$function$;

-- 8. Camos: unlocks carry over, and the month-based ones follow the current month -----------------
CREATE OR REPLACE FUNCTION app.armory_camos(p_identity uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'app', 'public'
AS $function$
  with ids as (select id from app.creators where reward_identity = p_identity),
  cm as (select key ck, starts_at s, ends_at e, to_char(starts_at at time zone 'America/Chicago', 'FMMonth') mname,
                to_char(starts_at at time zone 'America/Chicago', 'Mon') mon from app.campaigns where key = app.current_campaign()),
  appr as (select i.quest_key, i.campaign_key from app.quest_instances i where i.creator_id in (select id from ids) and i.state = 'approved'),
  per_half as (select period_key, count(distinct quest_instance_id) n from app.xp_transactions
               where reward_identity = p_identity and quest_instance_id is not null and xp > 0 group by period_key),
  maxlv as (select coalesce(max(app.prestige_level_for(p_identity, rp.period_key)), 0) l from app.reward_periods rp where rp.starts_at <= now()),
  win as (select cm.s ws, cm.s + interval '7 days' we from cm),
  v as (select
    (select count(*) from appr where campaign_key >= '2026-11') army,
    coalesce((select max(n) from per_half), 0) desert,
    (select count(*) from appr where quest_key in ('oct_field', 'nov_field', 'dec_field')) woodland,
    greatest(
      (select (exists (select 1 from appr where quest_key = 'nov_gift_wrap'))::int
            + (exists (select 1 from appr where quest_key in ('nov_gift_women', 'nov_gift_men')))::int),
      (select (exists (select 1 from appr where quest_key = 'dec_gift_wrap'))::int
            + (exists (select 1 from appr where quest_key in ('dec_gift_women', 'dec_gift_men')))::int)) blaze,
    greatest(
      (select count(*) from app.submissions s where s.creator_id in (select id from ids) and s.parent_id is null and s.deleted_at is null
         and coalesce(s.media_type, 'VIDEO') = 'VIDEO' and s.source <> 'trybe_ads'
         and s.submitted_at >= timestamptz '2026-11-01 00:00 America/Chicago' and s.submitted_at < timestamptz '2026-11-08 00:00 America/Chicago'),
      (select count(*) from app.submissions s, win where s.creator_id in (select id from ids) and s.parent_id is null and s.deleted_at is null
         and coalesce(s.media_type, 'VIDEO') = 'VIDEO' and s.source <> 'trybe_ads'
         and s.submitted_at >= win.ws and s.submitted_at < win.we)) opening,
    coalesce((select max(x.t) from (select n.campaign_key, sum(n.month_sales) t from app.creator_numbers n
              where n.creator_id in (select id from ids) and n.campaign_key >= '2026-11' group by n.campaign_key) x), 0) gold,
    (select l from maxlv) lvl)
  select jsonb_build_array(
    jsonb_build_object('key','carbon','how','Everyone starts with it','unlocked',true),
    jsonb_build_object('key','army','how','Get your first quest approved','unlocked',v.army >= 1,'have',least(v.army,1),'need',1,'unit','quest'),
    jsonb_build_object('key','desert','how','Get 3 quests approved in one half','unlocked',v.desert >= 3,'have',least(v.desert,3),'need',3,'unit','quests'),
    jsonb_build_object('key','woodland','how','Get 3 shoot-in-the-field videos approved','unlocked',v.woodland >= 3,'have',least(v.woodland,3),'need',3,'unit','videos'),
    jsonb_build_object('key','blaze','how','Gift-wrapped reveal + one gifting-angle quest approved','unlocked',v.blaze >= 2,'have',v.blaze,'need',2,'unit','quests'),
    jsonb_build_object('key','opening','how',format('Submit 10 videos from %s 1 to %s 7', (select mon from cm), (select mon from cm)),
      'unlocked',v.opening >= 10,'have',least(v.opening,10),'need',10,'unit','videos',
      'limited',jsonb_build_object('label',format('%s 1–7 only', (select mon from cm)),'starts_at',(select ws from win),'ends_at',(select we from win),
        'closed',now() >= (select we from win))),
    jsonb_build_object('key','gold','how',format('$5,000 in Trybe sales in %s', (select mname from cm)),'unlocked',v.gold >= 5000,'have',round(least(v.gold,5000),2),'need',5000,'unit','usd'),
    jsonb_build_object('key','nv','how','Reach Prestige III','unlocked',v.lvl >= 3,'have',v.lvl,'need',3,'unit','level'),
    jsonb_build_object('key','thermal','how','Reach Prestige Master','unlocked',v.lvl >= 4,'have',v.lvl,'need',4,'unit','level'))
  from v
$function$;

-- 9. Small generic fixes so nothing points at a fixed month ----------------------------------------
CREATE OR REPLACE FUNCTION app.admin_pace_board(p_campaign text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'app', 'public'
AS $function$
declare c text := coalesce(p_campaign, app.current_campaign()); b jsonb; pc jsonb; dt timestamptz; pdt timestamptz; pb jsonb;
begin
  if not coalesce(app.is_admin(), false) then raise exception 'admin only' using errcode = '42501'; end if;
  select coalesce(jsonb_agg(to_jsonb(e)), '[]'::jsonb) into b from app.elite_scores(p_campaign => c) e;
  select to_jsonb(x) into pc from app.my_pace(p_campaign => c) x limit 1;
  select max(n.data_through) into dt from app.creator_numbers n where n.campaign_key = c;
  if dt is not null then
    insert into app.pace_history (campaign, data_through, board) values (c, dt, b) on conflict do nothing;
  end if;
  select h.data_through, h.board into pdt, pb from app.pace_history h
   where h.campaign = c and h.data_through < coalesce(dt, 'infinity'::timestamptz) order by h.data_through desc limit 1;
  return jsonb_build_object('campaign', c, 'data_through', dt, 'board', b, 'pace', pc - 'me' - 'top', 'prev_through', pdt, 'prev', pb);
end $function$;

CREATE OR REPLACE FUNCTION app.pacing_ceiling(p_campaign text, p_join_at timestamp with time zone)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
AS $function$
  with q as (select * from app.quest_catalog where campaign_key = p_campaign and active),
  per as (select count(*) n from app.reward_periods where campaign_key = p_campaign and ends_at > p_join_at),
  days as (select greatest(0, ((select ends_at from app.campaigns where key=p_campaign) at time zone 'America/Chicago')::date - (p_join_at at time zone 'America/Chicago')::date) n)
  select jsonb_build_object(
    'join_at', p_join_at, 'periods_left', (select n from per), 'days_left', (select n from days),
    'max_xp_no_leader', (select sum(case q.period_kind when 'reward_period' then q.xp_value*q.per_period_limit*(select n from per)
          when 'day' then least(q.monthly_xp_cap, q.xp_value*q.per_period_limit*(select n from days))
          when 'campaign' then case when q.quest_key ~ '_streak7$' then q.xp_value*least(q.per_period_limit, (select n from days)/7) else q.xp_value*q.per_period_limit end
          else q.xp_value*q.per_period_limit end) from q where q.quest_key !~ '_leader$'),
    'max_xp_with_leader', (select sum(case q.period_kind when 'reward_period' then q.xp_value*q.per_period_limit*(select n from per)
          when 'day' then least(q.monthly_xp_cap, q.xp_value*q.per_period_limit*(select n from days))
          when 'campaign' then case when q.quest_key ~ '_streak7$' then q.xp_value*least(q.per_period_limit, (select n from days)/7) else q.xp_value*q.per_period_limit end
          else q.xp_value*q.per_period_limit end) from q))
$function$;

-- 10. Check: everything December is in place -------------------------------------------------------
select concat_ws(' · ',
  'campaign ' || (select count(*) from app.campaigns where key = '2026-12'),
  'halves ' || (select count(*) from app.reward_periods where campaign_key = '2026-12'),
  'cash tiers ' || (select count(*) from app.milestones where campaign_key = '2026-12'),
  'quests ' || (select count(*) from app.quest_catalog where campaign_key = '2026-12'),
  'team goal ' || (select goal from app.team_goals where month_key = '2026-12'),
  'Dec quest text still saying November: ' || (select count(*) from app.quest_catalog q where campaign_key = '2026-12' and row_to_json(q)::text ~* 'november|nov_|blaze|bogo|veterans')) decchk;

commit;
