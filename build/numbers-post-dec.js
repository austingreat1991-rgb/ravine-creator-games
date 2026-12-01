// Post-processing for the November numbers run (after numbers-inject-nov.js reports phase 'done').
// Builds P, runs __GEN, swaps the _ts insert for a compact _ts0 staging block, and leaves the SQL in a textarea.
(()=>{
const R=JSON.parse(window.__RVTXT); const O=Date.parse('2026-11-15T06:00:00Z')/1000;
const m5=r=>[r[0],r[1],r[2],r[5],r[6]];
const P={at:R.at,metrics_at:R.metrics_at,progs:R.progs,C:R.C,S:R.S.filter(s=>s[4]!=='A'||s[2]>=O),
  MO:R.MO.map(m5),MO1:(R.MO1||[]).map(m5),D1:R.D1||[],MO2:(R.MO2||[]).map(m5),D2:R.D2||[],CR:R.CR,SNAP:R.SNAP,D:R.D};
const TSI='insert into _ts values\n@@TS@@;';
if(window.__SK.indexOf(TSI)<0) throw new Error('skeleton _ts insert not found');
let sql=window.__GEN(P,window.__SK.replace(TSI,'@@TS0@@'),window.__RN);
const q=s=>s===null||s===undefined?'null':"'"+String(s).replace(/'/g,"''")+"'";
const n=x=>x===null||x===undefined?'null':String(Math.trunc(Number(x)));
const SC={A:'a',P:'p',D:'r',RR:'c',SUPERSEDED:'s'};
const rows=P.S.map(s=>'('+[q(s[0]),n(s[1]),n(s[2]),n(s[3]),q(SC[s[4]]||s[4]),n(s[5]||1),n(s[6]),s[7]?1:0,s[8]?1:0,q(s[10])].join(',')+')');
const ARR='array['+P.progs.map(q).join(',')+']::text[]';
const block='create temp table _ts0 (i text, t int, c bigint, a bigint, s text, vn int, p int, iv int, dl int, pa text) on commit drop;\n'+
  'insert into _ts0 values\n'+rows.join(',\n')+';\n'+
  "insert into _ts select i, t, to_timestamp(c), to_timestamp(a), case s when 'a' then 'approved' when 'p' then 'pending' when 'r' then 'rejected' when 'c' then 'changes_requested' when 's' then 'superseded' else s end, vn, ("+ARR+")[p+1], iv = 1, dl = 1, pa from _ts0;";
sql=sql.replace('@@TS0@@',block);
const bad=['NaN','undefined','Infinity','@@'].filter(k=>sql.indexOf(k)>=0);
window.__SQL=sql;
const nS=P.S.length, sumMO=Math.round(P.MO.reduce((a,r)=>a+r[1],0)*100)/100, sumD=Math.round(P.D.reduce((a,r)=>a+r[2],0)*100)/100;
document.body.innerHTML='<div style="background:#111;color:#eee;padding:20px;font:14px sans-serif"><h2 style="color:#ff6e20">Ravine numbers SQL · ready to paste</h2>'+
  '<p>Team (Trybe snapshot): $'+R.SNAP.nov_sales+' · creators '+R.C.length+' · videos '+nS+'</p>'+
  '<textarea id="rvsql" readonly style="width:95%;height:300px">'+sql.replace(/&/g,'&amp;').replace(/</g,'&lt;')+'</textarea></div>';
document.title='Ravine numbers SQL · ready to paste';
window.__POSTINFO={len:sql.length,hash:window.__fh(sql),bad,nS,nC:R.C.length,snap:R.SNAP,sumMO,sumD,sumD2:Math.round((P.D2).reduce((a,r)=>a+r[2],0)*100)/100,nMO2:P.MO2.length};
})();
JSON.stringify(window.__POSTINFO)
