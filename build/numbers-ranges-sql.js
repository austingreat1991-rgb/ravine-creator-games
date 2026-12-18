// Dec 2 2026: after the ranges pull (window.__OUT from numbers-ranges.js), build one SQL per window.
// video_metrics + video_stats for range keys 7d, 30d, 2026-12, all. Only rows for videos already in app.submissions.
// Dec 18 2026: a video whose only activity in the window is a refund (negative sales, no spend) is kept, so each window sums to Trybe's own total.
window.__RSQL=(k)=>{ const O=window.__OUT; const q=s=>"'"+String(s).replace(/'/g,"''")+"'";
  const n=x=>x===null||x===undefined||!isFinite(+x)?null:Math.round(+x*100)/100;
  // Trybe attribution only: Meta purchase value, Meta conversions, CPA and AOV are never stored.
  // sales = Trybe creator-attributed GMV per video (submissions-analytics, same source as the creators export), never the dashboard's per-video sales
  const dmap=new Map((O.D[k]||[]).map(r=>[r[0],r[1]])); const vm=new Map(O.V[k].map(r=>[r[0],r]));
  const ids=new Set([...vm.keys(),...dmap.keys()]);
  const V=JSON.stringify([...ids].map(id=>{ const r=vm.get(id)||[id,0,0,0,null,0]; return [id,n(dmap.get(id)||0),n(r[2]),n(r[3]),n(r[4]),r[5]|0]; }).filter(r=>r[1]!==0||r[2]>0));
  const sd=new Set(); const S=JSON.stringify((O.S[k]||[]).filter(r=>!sd.has(r[0])&&sd.add(r[0])).map(r=>[r[0],r[1]|0,r[2]|0,n(r[3]),n(r[4]),n(r[5]),r[6]|0,n(r[7]),n(r[8]),r[9]|0,n(r[10]),n(r[11]),n(r[12]),n(r[13]),n(r[14]),n(r[15]),n(r[16]),n(r[17]),n(r[18]),r[19]==null?null:Math.round(+r[19])]));
  return `-- Creator Games ranges · ${k} (${O.W[k][0]} to ${O.W[k][1]}) · Trybe pull ${O.at}
begin;
delete from app.video_metrics where range_key = ${q(k)};
insert into app.video_metrics (submission_id, range_key, sales, spend, ad_sales, cpa, thumbstop, active_ads, data_through, synced_at)
select e->>0, ${q(k)}, (e->>1)::numeric, (e->>2)::numeric, null, null, (e->>4)::numeric, (e->>5)::int, ${q(O.at)}, now()
  from jsonb_array_elements(${q(V)}::jsonb) e where exists (select 1 from app.submissions s where s.id = e->>0)
on conflict do nothing;
delete from app.video_stats where range_key = ${q(k)};
insert into app.video_stats (submission_id, range_key, impressions, link_clicks, ctr, cpm, cpc_link, v3s, avg_watch_s, avg_watch_pct, conversions, cpa, aov, thumbstop, spend, ret25, ret50, ret75, ret95, ret100, duration, data_through, synced_at)
select e->>0, ${q(k)}, (e->>1)::bigint, (e->>2)::bigint, round((e->>3)::numeric,2), round((e->>4)::numeric,2), round((e->>5)::numeric,2), (e->>6)::bigint, round((e->>7)::numeric,1), round((e->>8)::numeric,1), null, null, null, round((e->>12)::numeric,1), (e->>13)::numeric, round((e->>14)::numeric,1), round((e->>15)::numeric,1), round((e->>16)::numeric,1), round((e->>17)::numeric,1), round((e->>18)::numeric,1), (e->>19)::int, ${q(O.at)}, now()
  from jsonb_array_elements(${q(S)}::jsonb) e where exists (select 1 from app.submissions s where s.id = e->>0)
on conflict do nothing;
select ${q(k)} rk, (select count(*) from app.video_metrics where range_key=${q(k)}) vm_rows, (select sum(sales) from app.video_metrics where range_key=${q(k)}) vm_sales, (select sum(spend) from app.video_metrics where range_key=${q(k)}) vm_spend, (select count(*) from app.video_stats where range_key=${q(k)}) vs_rows;
commit;`; };
'ok'
