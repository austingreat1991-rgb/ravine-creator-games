-- Dec 15 2026 (Austin): Accountability Team Sprint Round 2. Same groups, everyone back at zero.
-- Window: Dec 16 12:01 a.m. CT (06:01Z) to Dec 31 11:59 p.m. CT (closes 2027-01-01 06:00Z).
-- Round 1 keeps its own table (app.acc_sprint_dec_snapshot) and functions, untouched, so its final can still be saved.
-- Round 2 gets its own snapshot table and import/get functions. Visibility reuses the acc_sprint_dec_visible setting.
begin;

create table if not exists app.acc_sprint_r2_snapshot (like app.acc_sprint_dec_snapshot including all);
alter table app.acc_sprint_r2_snapshot enable row level security;
revoke all on app.acc_sprint_r2_snapshot from anon, authenticated;

create or replace function app.acc_sprint_r2_get()
returns jsonb language plpgsql stable security definer set search_path to 'app','public' as $function$
declare adm boolean := coalesce(app.is_admin(),false);
cid uuid := app.my_creator_id();
vis boolean := coalesce((select value::text from app.settings where key='acc_sprint_dec_visible'),'false') in ('true','"true"');
groups_visible boolean := coalesce((select value::text from app.settings where key='acc_visible'),'false') in ('true','"true"');
snap app.acc_sprint_r2_snapshot;
member_board jsonb;
begin
if not adm and (not vis or not groups_visible or not exists (
select 1 from app.acc_groups g join app.acc_members m on m.group_id=g.id where g.archived_at is null and m.creator_id=cid
)) then return jsonb_build_object('visible',false); end if;
select * into snap from app.acc_sprint_r2_snapshot where rule_version=2;
select jsonb_agg(r-'member_stats' order by ord) into member_board
from jsonb_array_elements(snap.standings) with ordinality as t(r,ord)
where adm or exists(select 1 from jsonb_array_elements(snap.roster) f
join app.acc_members m on m.creator_id=cid and m.group_id::text=f->>'gid'
join app.acc_groups g on g.id=m.group_id and g.archived_at is null
where f->>'id'=cid::text and f->>'gid'=r->>'group_id');
return jsonb_build_object('visible',vis,'round',2,'sales_through',snap.sales_through,'recorded_at',snap.recorded_at,
'final',coalesce(snap.final,false),'standings',coalesce(member_board,'[]'::jsonb));
end $function$;

create or replace function app.acc_sprint_r2_import(p_through timestamp with time zone, p_rows jsonb, p_verified boolean, p_final boolean default false, p_preview boolean default true, p_expected jsonb default null::jsonb)
returns jsonb language plpgsql security definer set search_path to 'app','public' as $function$
declare starts constant timestamptz := '2026-12-16 06:01:00+00'; closes constant timestamptz := '2027-01-01 06:00:00+00';
snap app.acc_sprint_r2_snapshot; roster_rows jsonb; resolved_rows jsonb; unresolved integer; board jsonb; v_tracked integer; ignored integer;
begin
if not (coalesce(app.is_admin(),false) or (session_user='postgres' and coalesce(current_setting('role',true) in ('none','postgres'),false))) then raise exception 'admin only' using errcode='42501'; end if;
if p_verified is distinct from true then return jsonb_build_object('ok',false,'why','Confirm the full Trybe attribution export, in USD, for the sprint window.'); end if;
if p_through is null or p_through <= starts or p_through > closes or p_through > now() then return jsonb_build_object('ok',false,'why','Use an elapsed coverage cutoff within Round 2, in Central Time.'); end if;
if coalesce(p_final,false) and p_through <> closes then return jsonb_build_object('ok',false,'why','A final pull must cover the full window through midnight entering Jan 1 Central.'); end if;
if coalesce(jsonb_typeof(p_rows),'') <> 'array' then return jsonb_build_object('ok',false,'why','Expected a complete list of rows.'); end if;
if jsonb_array_length(p_rows)>20000 then return jsonb_build_object('ok',false,'why','Too many rows for one snapshot.'); end if;
if exists (select 1 from jsonb_array_elements(p_rows) e where jsonb_typeof(e) <> 'array' or jsonb_array_length(case when jsonb_typeof(e)='array' then e else '[]'::jsonb end) <> 2 or coalesce(jsonb_typeof(e->0),'') <> 'string' or coalesce(length(trim(e->>0)),0) not between 1 and 200 or coalesce(jsonb_typeof(e->1),'') <> 'number' or coalesce(e->>1,'') !~ '^-?[0-9]{1,10}(\.[0-9]{1,2})?$' or e->>0 <> trim(e->>0)) then return jsonb_build_object('ok',false,'why','Each row needs one exact submission ID and a USD amount (up to two decimals).'); end if;
if exists(select 1 from jsonb_array_elements(p_rows) e group by e->>0 having count(*)>1) then return jsonb_build_object('ok',false,'why','Duplicate submission IDs were found. Export one row per video.'); end if;
with resolved as ( select hit.id,hit.matches,e->1 sales from jsonb_array_elements(p_rows) e cross join lateral ( select min(s.id) id,count(*) matches from app.submissions s where s.id=e->>0 or ((e->>0) ~ '^[0-9a-fA-F]{8}$' and lower(left(s.id,8))=lower(e->>0)) ) hit )
select coalesce(jsonb_agg(jsonb_build_array(id,sales)) filter(where matches=1),'[]'::jsonb), count(*) filter(where matches<>1) into resolved_rows,unresolved from resolved;
if unresolved>0 then return jsonb_build_object('ok',false,'why','Some Trybe IDs are missing or ambiguous in synced submissions. Refresh the Ravine submissions sync and verify the full IDs before retrying.','unresolved',unresolved); end if;
if exists(select 1 from jsonb_array_elements(resolved_rows) e group by e->>0 having count(*)>1) then return jsonb_build_object('ok',false,'why','Duplicate full and shortened IDs resolve to the same video. Use one row per video.'); end if;
perform pg_advisory_xact_lock(72121527);
select * into snap from app.acc_sprint_r2_snapshot where rule_version=2;
if snap.final then return jsonb_build_object('ok',false,'why','Final standings are locked.'); end if;
if p_through < snap.sales_through then return jsonb_build_object('ok',false,'why','Coverage cannot go backward.'); end if;
roster_rows := snap.roster;
if roster_rows is null then
 select coalesce(jsonb_agg(jsonb_build_object('id',m.creator_id,'gid',g.id,'name',g.name)), '[]'::jsonb) into roster_rows from app.acc_groups g join app.acc_members m on m.group_id=g.id where g.archived_at is null;
 if jsonb_array_length(roster_rows)=0 then return jsonb_build_object('ok',false,'why','No active group rosters found.'); end if;
 if exists(select 1 from jsonb_array_elements(roster_rows) r group by r->>'gid' having count(*)<2) then return jsonb_build_object('ok',false,'why','Every competing team needs at least two creators so individual sales stay private.'); end if;
 if exists(select 1 from jsonb_array_elements(roster_rows) r group by r->>'id' having count(*)>1) then return jsonb_build_object('ok',false,'why','A creator belongs to more than one team. Resolve duplicate memberships before publishing.'); end if;
end if;
with roster as ( select (r->>'id')::uuid cid,r->>'gid' gid,r->>'name' name from jsonb_array_elements(roster_rows) r ),
reported as (select e->>0 id,(e->>1)::numeric sales from jsonb_array_elements(resolved_rows) e),
eligible as ( select s.id,s.creator_id from app.submissions s join roster r on r.cid=s.creator_id where s.deleted_at is null and s.status='approved' and coalesce(s.media_type,'VIDEO')='VIDEO' and s.source is distinct from 'trybe_ads' and s.submitted_at>=starts and s.submitted_at<p_through and s.approved_at>=s.submitted_at and s.approved_at<p_through ),
per_member as ( select r.gid,r.name,r.cid,coalesce(sum(p.sales),0) sales,count(e.id) videos,count(p.id) tracked from roster r left join eligible e on e.creator_id=r.cid left join reported p on p.id=e.id group by r.gid,r.name,r.cid ),
totals as ( select gid,max(name) name,count(*) headcount,sum(sales) sales,sum(tracked) tracked,sum(videos) videos, jsonb_agg(jsonb_build_object('creator_id',cid,'videos',videos,'sales',sales) order by cid) member_stats from per_member group by gid ),
ranked as ( select *,case when sales>0 then rank() over (order by sales desc) end pos, count(*) over (partition by sales)>1 and sales>0 tied from totals )
select coalesce(jsonb_agg(jsonb_build_object('group_id',gid,'name',name,'members',headcount,'sales',sales,'videos',videos,'member_stats',member_stats,'rank',pos,'tied',tied) order by sales desc,name,gid),'[]'::jsonb),coalesce(sum(ranked.tracked),0) into board,v_tracked from ranked;
ignored := jsonb_array_length(p_rows)-v_tracked;
if not coalesce(p_preview,true) then
 if p_expected is distinct from board then return jsonb_build_object('ok',false,'why','The roster or data changed since preview. Preview the current standings again.'); end if;
 insert into app.acc_sprint_r2_snapshot(singleton,sales_through,recorded_at,final,rule_version,roster,standings) values(true,p_through,now(),coalesce(p_final,false),2,roster_rows,board)
 on conflict(singleton) do update set sales_through=excluded.sales_through,recorded_at=excluded.recorded_at,final=excluded.final,rule_version=excluded.rule_version,roster=excluded.roster,standings=excluded.standings;
end if;
return jsonb_build_object('ok',true,'tracked',v_tracked,'excluded',ignored,'standings',board,'preview',coalesce(p_preview,true));
end $function$;

-- Member cards: count sprint videos for whichever round is live. Round 2 starts at zero.
create or replace function app.acc_stats(p_creator uuid)
returns jsonb language sql stable security definer set search_path to 'app','public' as $function$
with win as (
select case when now() >= '2026-12-16 06:00:00+00'::timestamptz then '2026-12-16 06:01:00+00'::timestamptz else '2026-12-07 06:01:00+00'::timestamptz end as starts,
       least(now(), case when now() >= '2026-12-16 06:00:00+00'::timestamptz then '2027-01-01 06:00:00+00'::timestamptz else '2026-12-16 06:00:00+00'::timestamptz end) as cutoff
)
select jsonb_build_object('videos',count(*),'approved',count(*) filter(where s.status='approved' and s.approved_at>=s.submitted_at and s.approved_at<w.cutoff))
from app.submissions s cross join win w
where s.creator_id=p_creator and s.deleted_at is null and coalesce(s.media_type,'VIDEO')='VIDEO' and s.source is distinct from 'trybe_ads'
and s.submitted_at>=w.starts and s.submitted_at<w.cutoff;
$function$;

revoke all on function app.acc_sprint_r2_import(timestamptz, jsonb, boolean, boolean, boolean, jsonb) from public, anon;
grant execute on function app.acc_sprint_r2_import(timestamptz, jsonb, boolean, boolean, boolean, jsonb) to authenticated;
revoke all on function app.acc_sprint_r2_get() from public, anon;
grant execute on function app.acc_sprint_r2_get() to authenticated;

commit;
select (select count(*) from app.acc_sprint_r2_snapshot) r2_rows,
       (select final||' '||sales_through from app.acc_sprint_dec_snapshot) r1_untouched,
       app.acc_stats((select creator_id from app.acc_members limit 1)) sample_stats;
