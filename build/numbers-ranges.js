// Dec 2 2026: Creator Games analytics windows. Run in a logged-in jointrybe.com tab (Trybe token stays in the page).
// Pulls Trybe per-video numbers for last 7 days, last 30 days, this month and all time (Aug 1 to today, Central),
// then the per-video stat sheet (impressions, link clicks, CTR, CPM, CPC, 3s views, watch time, retention) for every
// video with spend in each window. Then eval numbers-ranges-sql.js and run __RSQL(k) for k in 7d, 30d, 2026-12, all.
window.__RVTK=window.__RVTK||(()=>{const ks=Object.keys(localStorage).filter(k=>/^sb-.*-auth-token/.test(k));let best=null;for(const k of ks){try{const v=JSON.parse(localStorage.getItem(k));if(!best||v.expires_at>best.expires_at)best=v}catch(e){}}return best.access_token});
window.__P={phase:'start',n:{},done:0,todo:0,fail:[],codes:{}};
window.__OUT={V:{},S:{}};
(async()=>{ const P=window.__P, out=window.__OUT; try{
const B='bf4a614a-2ec2-43fa-83f6-e19e08f57c24', MONTH='2026-12', M0='2026-12-01';
const H=()=>({headers:{Authorization:'Bearer '+__RVTK(),'x-timezone':'America/Chicago'}});
const get=async u=>{ for(let t=0;t<8;t++){ let st=0; try{ const r=await fetch(u,H()); st=r.status; if(r.ok) return r.json(); if(r.status===404) return null; }catch(e){ st='x'; } P.codes[st]=(P.codes[st]||0)+1; await new Promise(z=>setTimeout(z,(st===429?4000:1000)*(t+1))); } return undefined; };
const today=new Date(Date.now()-6*3600e3).toISOString().slice(0,10);
const dm=(d,n)=>{ const x=new Date(d+'T12:00:00Z'); x.setUTCDate(x.getUTCDate()-n); return x.toISOString().slice(0,10); };
const W={'7d':[dm(today,6),today],'30d':[dm(today,29),today],[MONTH]:[M0,today],'all':['2026-08-01',today]};
out.W=W; out.today=today; out.at=new Date().toISOString();
for(const [k,[f,t]] of Object.entries(W)){ P.phase='list'; let page=1,tp=1,vids=[]; do{ const j=await get(`/backend/api/brand/${B}/analytics/dashboard/videos?limit=500&page=${page}&attribution=trybe&dateFrom=${f}&dateTo=${t}`); if(!j) throw new Error('list'); tp=j.data.pagination?.totalPages||1; vids=vids.concat(j.data.videos); page++; }while(page<=tp);
  out.V[k]=vids.map(v=>[v.submissionId,v.sales||0,v.spend||0,v.metaPurchaseValue||0,v.thumbstopRate,v.activeAdsCount||0]); P.n[k]=vids.length; out.S[k]=[];
  const sn=await get(`/backend/api/brand/${B}/analytics/snapshot?attribution=trybe&dateFrom=${f}&dateTo=${t}`); (out.SNAP=out.SNAP||{})[k]=sn&&sn.data.snapshot.sales.value; }
// per-video sales from the creators' submissions-analytics (matches the Trybe creators export; the dashboard's per-video sales run high)
P.phase='creator sales'; let cr=[],cp=1,ctp=1; do{ const j=await get(`/backend/api/brand/${B}/creators?limit=100&page=${cp}`); ctp=j.pagination?.totalPages||1; cr=cr.concat(j.data.filter(Boolean)); cp++; }while(cp<=ctp);
out.D={}; for(const [k,[f,t]] of Object.entries(W)){ const D=[]; let ci=0; const cw=async()=>{ while(true){ const i=ci++; if(i>=cr.length) return; let p=1,tp=1; do{ const j=await get(`/backend/api/brand/${B}/creators/${cr[i].id}/submissions-analytics?limit=100&page=${p}&dateFrom=${f}&dateTo=${t}`); tp=j.pagination?.totalPages||1; for(const s of j.data){ const fa=s.dateFilteredAnalytics; if(fa&&(fa.gmv||fa.orders||fa.earnings)) D.push([s.id,Math.round((fa.gmv||0)*100)/100,fa.orders||0]); } p++; }while(p<=tp); } }; await Promise.all([0,1,2].map(cw)); out.D[k]=D; }
const jobs=[]; for(const [k,[f,t]] of Object.entries(W)) for(const r of out.V[k]) if(r[2]>0) jobs.push([k,r[0],f,t]);
window.__JOBS=jobs; P.todo=jobs.length; P.phase='details'; let nx=0;
const w=async()=>{ while(true){ const i=nx++; if(i>=jobs.length) return; const [k,id,f,t]=jobs[i]; const j=await get(`/backend/api/brand/${B}/analytics/videos/${id}?dateFrom=${f}&dateTo=${t}&attribution=trybe`); if(j===undefined) P.fail.push(i); else if(j&&j.data){ const a=j.data.aggregatedMetrics||{}, r=j.data.retentionData||{}; out.S[k].push([id,a.impressions||0,a.linkClicks||0,a.ctr,a.cpm,a.cpcLink,a.video3SecViews||0,a.avgWatchSeconds,a.avgWatchPercent,a.conversions||0,a.cpa,a.aov,a.thumbstopRate,a.spend||0,r.p25,r.p50,r.p75,r.p95,r.p100,r.videoDuration]); } P.done++; } };
await Promise.all([0,1,2,3,4].map(w));
P.phase='done';
}catch(e){ P.phase='error'; P.errm=String(e.message||e).slice(0,40); } })(); 'started'
