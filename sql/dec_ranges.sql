-- Dec 2 2026: stat sheet also returns last 7 days (d7) and last 30 days (d30). month = p_campaign, all = all time.
create or replace function app.my_video_stats(p_id text, p_campaign text default '2026-12')
returns jsonb language plpgsql stable security definer set search_path to 'app', 'public' as $function$
declare v_creator uuid;
begin
  select creator_id into v_creator from app.submissions where id = p_id;
  if v_creator is null or (v_creator is distinct from app.my_creator_id() and not app.is_admin()) then
    return jsonb_build_object('ok', false, 'why', 'not your video');
  end if;
  return jsonb_build_object('ok', true, 'id', p_id,
    'data_through', (select max(data_through) from app.video_stats where range_key in ('7d','30d',p_campaign,'all')),
    'd7', jsonb_build_object('video', app.vs_agg('7d', null, p_id), 'me', app.vs_agg('7d', v_creator, null), 'ravine', app.vs_agg('7d', null, null)),
    'd30', jsonb_build_object('video', app.vs_agg('30d', null, p_id), 'me', app.vs_agg('30d', v_creator, null), 'ravine', app.vs_agg('30d', null, null)),
    'month', jsonb_build_object('video', app.vs_agg(p_campaign, null, p_id), 'me', app.vs_agg(p_campaign, v_creator, null), 'ravine', app.vs_agg(p_campaign, null, null)),
    'all', jsonb_build_object('video', app.vs_agg('all', null, p_id), 'me', app.vs_agg('all', v_creator, null), 'ravine', app.vs_agg('all', null, null)));
end $function$;
