-- Dec 18 2026 (Austin, after John Ingle put a Reddit link in the wrong quest):
-- a creator can remove their own quest entry from the current half.
--   * Not reviewed yet (in progress, returned with notes, in review): the entry is deleted, so the quest opens again.
--   * Already approved: the XP is taken back the same way app.reverse_xp does it (an adjustment row plus the
--     period counters), and the entry is marked "Removed by you". Blocked if a reward claim for that half
--     already exists, because a payout may rest on that XP. Austin can still remove it.
-- Every removal is copied to app.quest_removals first, so nothing is lost.

create table if not exists app.quest_removals (
  id bigserial primary key,
  instance_id uuid not null,
  creator_id uuid not null,
  quest_key text not null,
  period_key text,
  state_before text not null,
  xp_reversed integer not null default 0,
  removed_by uuid,
  reason text,
  snapshot jsonb not null,
  created_at timestamptz not null default now()
);
alter table app.quest_removals enable row level security;
revoke all on app.quest_removals from public, anon, authenticated;

create or replace function app.withdraw_quest(p_instance uuid, p_reason text default null)
returns table(ok boolean, why text)
language plpgsql security definer set search_path to 'app', 'public' as $fn$
#variable_conflict use_column
declare
  v app.quest_instances%rowtype;
  t app.xp_transactions%rowtype;
  q app.quest_catalog%rowtype;
  c app.creators%rowtype;
  v_me uuid := app.my_creator_id();
  v_admin boolean := coalesce(app.is_admin(), false);
  v_reason text := nullif(btrim(coalesce(p_reason, '')), '');
  v_self boolean;
  v_xp integer := 0;
begin
  select * into v from app.quest_instances where id = p_instance for update;
  if not found then return query select false, 'entry not found'::text; return; end if;
  v_self := v_me is not null and v.creator_id = v_me;
  if not v_self and not v_admin then return query select false, 'not your entry'::text; return; end if;
  if v.state not in ('in_progress', 'needs_changes', 'submitted', 'approved') then
    return query select false, 'this entry can no longer be removed'::text; return;
  end if;
  if not v_admin and v.period_key is distinct from app.quest_period_key(v.quest_key, now()) then
    return query select false, 'only entries from the current half can be removed'::text; return;
  end if;
  select * into q from app.quest_catalog where quest_key = v.quest_key;
  select * into c from app.creators where id = v.creator_id;

  if v.state = 'approved' then
    if not v_admin and exists (select 1 from app.reward_claims rc
                                where rc.reward_identity = c.reward_identity and rc.period_key = v.period_key and rc.state <> 'rejected') then
      return query select false, 'you already claimed a reward for this half, so ask Austin to remove this one'::text; return;
    end if;
    perform pg_advisory_xact_lock(hashtextextended(c.reward_identity::text || ':' || v.quest_key, 0));
    select * into t from app.xp_transactions where quest_instance_id = v.id and kind = 'quest';
    if found and not exists (select 1 from app.xp_transactions
                              where kind = 'adjustment' and quest_instance_id is null and reason like 'reversal of ' || t.id::text || '%') then
      v_xp := t.xp;
      insert into app.xp_transactions (reward_identity, creator_id, quest_key, quest_instance_id, xp, month_key, kind, reason, actor, period_key)
      values (t.reward_identity, t.creator_id, t.quest_key, null, -t.xp, t.month_key, 'adjustment',
              'reversal of ' || t.id || ': entry removed by ' || case when v_self then 'the creator' else 'Austin' end || coalesce(': ' || v_reason, ''),
              auth.uid(), t.period_key);
      update app.quest_period_counters set awarded_count = awarded_count - 1, awarded_xp = awarded_xp - t.xp
       where reward_identity = t.reward_identity and quest_key = t.quest_key and period_key = v.period_key;
      if q.monthly_xp_cap is not null then
        update app.quest_period_counters set awarded_count = awarded_count - 1, awarded_xp = awarded_xp - t.xp
         where reward_identity = t.reward_identity and quest_key = t.quest_key and period_key = app.period_for(q.campaign_key, v.created_at) || ':cap';
      end if;
    end if;
    insert into app.quest_removals (instance_id, creator_id, quest_key, period_key, state_before, xp_reversed, removed_by, reason, snapshot)
    values (v.id, v.creator_id, v.quest_key, v.period_key, v.state, v_xp, auth.uid(), v_reason, to_jsonb(v));
    update app.quest_instances
       set state = 'rejected', review_note = case when v_self then 'Removed by you' else 'Removed by Austin' end || coalesce(': ' || v_reason, ''), updated_at = now()
     where id = v.id;
    perform app.qi_log(v.id, 'removed', jsonb_build_object('xp', -v_xp, 'reason', v_reason));
    return query select true, 'removed'::text; return;
  end if;

  -- not reviewed yet: delete it so the quest opens again
  if exists (select 1 from app.xp_transactions where quest_instance_id = v.id) then
    return query select false, 'this entry has XP attached, so ask Austin to remove it'::text; return;
  end if;
  insert into app.quest_removals (instance_id, creator_id, quest_key, period_key, state_before, xp_reversed, removed_by, reason, snapshot)
  values (v.id, v.creator_id, v.quest_key, v.period_key, v.state, 0, auth.uid(), v_reason, to_jsonb(v));
  delete from app.quest_instances where id = v.id;
  return query select true, 'deleted'::text;
end $fn$;

revoke all on function app.withdraw_quest(uuid, text) from public, anon;
grant execute on function app.withdraw_quest(uuid, text) to authenticated;
