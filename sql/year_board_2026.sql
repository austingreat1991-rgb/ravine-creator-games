-- Dec 16 2026 (Austin): 2026 leaderboard for the Colorado trip (top 10 Ravine creators by 2026 sales).
-- Only creators Austin marks trip-eligible (face in content + a 1:1 call with him) are listed.
-- Everyone sees names and ranks only. A creator sees their own 2026 sales and how far they are from #10.
-- Sales: Trybe attribution per video, range 'all' in app.video_metrics (Aug 1 2026 to the latest refresh).
-- On Jan 1 Austin (admin) freezes the board with app.year_board_freeze(), so January sales never count.
-- Additive only. UNDO at the bottom.
begin;

create table if not exists app.trip_eligible (
  creator_id uuid primary key references app.creators(id) on delete cascade,
  set_at timestamptz not null default now());
alter table app.trip_eligible enable row level security;
revoke all on app.trip_eligible from anon, authenticated;

create table if not exists app.year_board_final (
  creator_id uuid primary key references app.creators(id) on delete cascade,
  sales numeric not null,
  frozen_at timestamptz not null default now(),
  data_through timestamptz);
alter table app.year_board_final enable row level security;
revoke all on app.year_board_final from anon, authenticated;

-- every roster creator's 2026 sales (frozen copy once it exists)
create or replace function app._year_sales() returns table (creator_id uuid, name text, sales numeric, eligible boolean)
 language sql stable security definer set search_path to 'app', 'public' as $f$
  with live as (
    select s.creator_id, sum(coalesce(vm.sales, 0)) sales
      from app.video_metrics vm join app.submissions s on s.id = vm.submission_id
     where vm.range_key = 'all' group by s.creator_id),
  src as (
    select f.creator_id, f.sales from app.year_board_final f where exists (select 1 from app.year_board_final)
    union all
    select l.creator_id, l.sales from live l where not exists (select 1 from app.year_board_final))
  select c.id, c.display_name, coalesce(src.sales, 0), exists (select 1 from app.trip_eligible t where t.creator_id = c.id)
    from app.creators c left join src on src.creator_id = c.id
   where app.on_roster(c.id) $f$;

create or replace function app.my_year_board() returns jsonb
 language plpgsql stable security definer set search_path to 'app', 'public' as $f$
declare me uuid := app.my_creator_id(); frozen boolean := exists (select 1 from app.year_board_final);
  dt timestamptz; yall jsonb; my_s numeric; my_el boolean; my_rk int; tenth numeric; nxt numeric; elig_n int;
begin
  dt := case when frozen then (select max(data_through) from app.year_board_final)
             else (select max(data_through) from app.video_metrics where range_key = 'all') end;
  select coalesce(jsonb_agg(to_jsonb(y)), '[]'::jsonb) into yall from app._year_sales() y;
  select (e->>'sales')::numeric, (e->>'eligible')::boolean into my_s, my_el
    from jsonb_array_elements(yall) e where (e->>'creator_id')::uuid = me;
  select count(*) into elig_n from jsonb_array_elements(yall) e where (e->>'eligible')::boolean and (e->>'sales')::numeric > 0;
  select (e->>'sales')::numeric into tenth from jsonb_array_elements(yall) e
   where (e->>'eligible')::boolean and (e->>'sales')::numeric > 0 order by (e->>'sales')::numeric desc offset 9 limit 1;
  -- where you are (or would be) among trip-eligible creators
  if coalesce(my_s, 0) > 0 then
    select count(*) + 1, min((e->>'sales')::numeric) into my_rk, nxt from jsonb_array_elements(yall) e
     where (e->>'eligible')::boolean and (e->>'sales')::numeric > my_s and (e->>'creator_id')::uuid <> me;
  end if;
  return jsonb_build_object(
    'year', 2026, 'frozen', frozen, 'data_through', dt, 'ranked', elig_n, 'spots', 10,
    'rows', coalesce((select jsonb_agg(jsonb_build_object('rank', x.rk, 'name', x.name, 'me', x.cid = me,
                       'tied', x.n > 1, 'lvl', app._lb_lvl(x.cid), 'trip', x.rk <= 10) order by x.rk, x.name)
       from (select (e->>'creator_id')::uuid cid, e->>'name' name, rank() over (order by (e->>'sales')::numeric desc) rk,
                    count(*) over (partition by (e->>'sales')::numeric) n
               from jsonb_array_elements(yall) e where (e->>'eligible')::boolean and (e->>'sales')::numeric > 0) x), '[]'::jsonb),
    -- Dec 16 (Austin): everyone with 2026 sales, sales rank, eligible or not, and their trip place. Names only, never amounts.
    'everyone', coalesce((select jsonb_agg(jsonb_build_object('rank', x.rk, 'name', x.name, 'me', x.cid = me, 'tied', x.n > 1,
                       'lvl', app._lb_lvl(x.cid), 'eligible', x.el, 'trip_rank', x.trk) order by x.rk, x.name)
       from (select (e->>'creator_id')::uuid cid, e->>'name' name, (e->>'eligible')::boolean el,
                    rank() over (order by (e->>'sales')::numeric desc) rk,
                    count(*) over (partition by (e->>'sales')::numeric) n,
                    case when (e->>'eligible')::boolean then
                      (select count(*) + 1 from jsonb_array_elements(yall) f where (f->>'eligible')::boolean and (f->>'sales')::numeric > (e->>'sales')::numeric) end trk
               from jsonb_array_elements(yall) e where (e->>'sales')::numeric > 0) x), '[]'::jsonb),
    'me', case when me is null then null else jsonb_build_object(
       'overall', (select count(*) + 1 from jsonb_array_elements(yall) e where (e->>'sales')::numeric > coalesce(my_s, 0) and (e->>'creator_id')::uuid <> me),
       'eligible', coalesce(my_el, false), 'sales', coalesce(my_s, 0),
       'rank', case when coalesce(my_s, 0) > 0 then my_rk end,
       'gap_next', case when nxt is not null then round(nxt - my_s + 0.01, 2) end,
       'gap_trip', case when tenth is not null and coalesce(my_rk, 99) > 10
                        then round(tenth - coalesce(my_s, 0) + 0.01, 2) end) end);
end $f$;

-- admin: every roster creator with 2026 sales and the trip switch
create or replace function app.year_board_admin() returns jsonb
 language plpgsql stable security definer set search_path to 'app', 'public' as $f$
begin
  if not coalesce(app.is_admin(), false) then raise exception 'admin only' using errcode = '42501'; end if;
  return jsonb_build_object('frozen', exists (select 1 from app.year_board_final),
    'data_through', (select max(data_through) from app.video_metrics where range_key = 'all'),
    'rows', coalesce((select jsonb_agg(jsonb_build_object('id', y.creator_id, 'name', y.name, 'sales', y.sales, 'eligible', y.eligible,
              'rank', y.rk) order by y.sales desc, y.name)
       from (select z.*, rank() over (order by z.sales desc) rk from app._year_sales() z) y), '[]'::jsonb));
end $f$;

create or replace function app.trip_eligible_set(p_creator uuid, p_on boolean) returns jsonb
 language plpgsql security definer set search_path to 'app', 'public' as $f$
begin
  if not coalesce(app.is_admin(), false) then raise exception 'admin only' using errcode = '42501'; end if;
  if p_on then insert into app.trip_eligible (creator_id) select p_creator where app.on_roster(p_creator) on conflict do nothing;
  else delete from app.trip_eligible where creator_id = p_creator; end if;
  return jsonb_build_object('ok', true, 'eligible', exists (select 1 from app.trip_eligible where creator_id = p_creator));
end $f$;

-- admin, on Jan 1: lock 2026 so January sales never count
create or replace function app.year_board_freeze() returns jsonb
 language plpgsql security definer set search_path to 'app', 'public' as $f$
declare dt timestamptz := (select max(data_through) from app.video_metrics where range_key = 'all');
begin
  if not coalesce(app.is_admin(), false) then raise exception 'admin only' using errcode = '42501'; end if;
  if exists (select 1 from app.year_board_final) then return jsonb_build_object('ok', false, 'why', 'Already frozen.'); end if;
  insert into app.year_board_final (creator_id, sales, data_through) select creator_id, sales, dt from app._year_sales() where sales > 0;
  return jsonb_build_object('ok', true, 'rows', (select count(*) from app.year_board_final), 'data_through', dt);
end $f$;

revoke all on function app._year_sales(), app.my_year_board(), app.year_board_admin(), app.trip_eligible_set(uuid, boolean), app.year_board_freeze() from public, anon;
grant execute on function app.my_year_board(), app.year_board_admin(), app.trip_eligible_set(uuid, boolean), app.year_board_freeze() to authenticated;

-- the 10 creators in Austin's Dec 16 trip post
insert into app.trip_eligible (creator_id)
select c.id from app.creators c
 where app.on_roster(c.id) and lower(trim(c.display_name)) in ('katherine gil','alli gamble','jaime schutt','ty hill','david johnson',
   'veronica ruggiero','april hernandez','khristian honeyfur','hustyn wheeler','john ingle')
on conflict do nothing;

select 'yb' k, (select count(*) from app.trip_eligible) eligible,
  (select string_agg(name, ', ' order by sales desc) from app._year_sales() where eligible) eligible_names;
commit;

-- UNDO:
-- begin;
-- drop function app.year_board_freeze(), app.trip_eligible_set(uuid, boolean), app.year_board_admin(), app.my_year_board(), app._year_sales();
-- drop table app.year_board_final, app.trip_eligible;
-- commit;
