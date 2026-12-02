-- Dec 2 2026 speed fix: contest_slot_rows / contest_standings were plain views recomputed on every
-- my_home / my_leaderboard / my_submissions call (~250 ms each on the Micro instance), which piled up into
-- 8 s statement timeouts when many creators opened the app at once.
-- Now: the live views are renamed *_live, and materialized copies with the old names are refreshed every 2 minutes.
begin;
create extension if not exists pg_cron;
alter view app.contest_slot_rows rename to contest_slot_rows_live;
alter view app.contest_standings rename to contest_standings_live;
create materialized view app.contest_slot_rows as select * from app.contest_slot_rows_live;
create materialized view app.contest_standings as select * from app.contest_standings_live;
create index on app.contest_slot_rows (campaign_key, creator_id);
create index on app.contest_standings (campaign_key, creator_id);
revoke all on app.contest_slot_rows, app.contest_standings from anon, authenticated;
select cron.schedule('rcg-contest-cache', '*/2 * * * *',
  $c$refresh materialized view app.contest_slot_rows; refresh materialized view app.contest_standings;$c$);
commit;

-- UNDO (if ever needed):
-- begin;
-- select cron.unschedule('rcg-contest-cache');
-- drop materialized view app.contest_slot_rows; drop materialized view app.contest_standings;
-- alter view app.contest_slot_rows_live rename to contest_slot_rows;
-- alter view app.contest_standings_live rename to contest_standings;
-- commit;
