#!/usr/bin/env python3
"""December 2026 build of Ravine Creator Games (Austin, Nov 30).
- The month flips by itself at Dec 1, 12:00 am CT (06:00Z). ?camp=2026-12 previews December early.
- Every month label comes from MC (month config) instead of hard-coded November/October text.
- December: cash-only reward tiers, $3M team goal, affiliate $1M goal + cash tiers, Christmas theme with snowfall.
Run once from the repo root: python3 build/patch_december.py   (refuses to run twice)
"""
import sys, re
P = 'index.html'
s = open(P, encoding='utf-8').read()
if 'RAVINE-DECEMBER-2026' in s:
    sys.exit('already applied')

def R(old, new, n=1):
    global s
    c = s.count(old)
    if c != n:
        sys.exit(f'expected {n} of {old[:90]!r}, found {c}')
    s = s.replace(old, new)

# ---------- 1. month switch: date-driven, preview with ?camp= ----------
R("<script>window.CAMP='2026-11';",
  "<script>/* RAVINE-DECEMBER-2026 */window.CAMP=(function(){ try{ var q=new URLSearchParams(location.search).get('camp'); if(q&&/^2026-1[12]$/.test(q)) return q; }catch(e){} return Date.now()>=Date.parse('2026-12-01T06:00:00Z')?'2026-12':'2026-11'; })(); if(window.CAMP>='2026-12') document.documentElement.classList.add('xmas');")

R("const CAMP=window.CAMP||'2026-10', NOV=CAMP>='2026-11', MONTH_NAME=NOV?'November':'October';",
  """const CAMP=window.CAMP||'2026-10', NOV=CAMP>='2026-11', DEC=CAMP>='2026-12';
/* Nov 30 (Austin): every month label reads from here, so nothing says an old month */
const MCFG={'2026-10':{name:'October',mon:'Oct',last:31,next:'Nov',nextName:'November',goal:1e6},'2026-11':{name:'November',mon:'Nov',last:30,next:'Dec',nextName:'December',goal:2e6},'2026-12':{name:'December',mon:'Dec',last:31,next:'Jan',nextName:'January',goal:3e6}};
const MC=MCFG[CAMP]||MCFG['2026-11'], MONTH_NAME=MC.name;
const H1=`${MC.mon} 1–15`, H2=`${MC.mon} 16–${MC.last}`, PAY1=`${MC.mon} 16`, PAY2=`${MC.next} 1`, MEND=`${MC.mon} ${MC.last}`;""")

# ---------- 2. nav + plain month labels ----------
R("['compete',NOV?'November challenge':'October competition','trophy']", "['compete',NOV?MONTH_NAME+' challenge':'October competition','trophy']")
R("`<div class=\"card\"><p>Your November challenge shows here once the first November numbers are in.</p></div>`",
  "`<div class=\"card\"><p>Your ${MONTH_NAME} challenge shows here once the first ${MONTH_NAME} numbers are in.</p></div>`")
R("${metric('This November',sub.this_campaign??0)}", "${metric('This '+MONTH_NAME,sub.this_campaign??0)}")
R("${metric('This October',sub.this_campaign??0)}", "${metric('This '+MONTH_NAME,sub.this_campaign??0)}")
R("ends ${NOV?'Nov 30':'Oct 31'}, 11:59 pm CT", "ends ${MEND}, 11:59 pm CT")
R("Your first submission opens your October board.", "Your first submission puts you on this month\\'s board.")
R("Your first video through Trybe opens your October board.", "Your first video through Trybe puts you on this month\\'s board.")
R("${metric('Approved in Oct',fmt.int(N.month_approved??0))}${metric('Sales in Oct',fmt.usd(N.month_sales))}",
  "${metric('Approved in '+MC.mon,fmt.int(N.month_approved??0))}${metric('Sales in '+MC.mon,fmt.usd(N.month_sales))}")
R("const mon=p.month_label||'October';", "const mon=p.month_label||MONTH_NAME;")

# half labels / paydays
R("({'2026-10-P1':'Oct 1–15','2026-10-P2':'Oct 16–31','2026-10':'October'})[k]",
  "({'2026-10-P1':'Oct 1–15','2026-10-P2':'Oct 16–31','2026-10':'October','2026-11-P1':'Nov 1–15','2026-11-P2':'Nov 16–30','2026-11':'November','2026-12-P1':'Dec 1–15','2026-12-P2':'Dec 16–31','2026-12':'December'})[k]")
R("(({'2026-10-P1':'Oct 16','2026-10-P2':'Nov 1'})[key]||'the 16th')",
  "(({'2026-10-P1':'Oct 16','2026-10-P2':'Nov 1','2026-11-P1':'Nov 16','2026-11-P2':'Dec 1','2026-12-P1':'Dec 16','2026-12-P2':'Jan 1'})[key]||'the 16th')")
R("${NOV?'Nov 1–15 and Nov 16–30':'Oct 1–15 and Oct 16–31'} are separate.", "${H1} and ${H2} are separate.")
R("${NOV?'<b>Nov 1–15 is paid on Nov 16</b> and <b>Nov 16–30 is paid on Dec 1</b>':'<b>Oct 1–15 is paid on Oct 16</b> and <b>Oct 16–31 is paid on Nov 1</b>'}",
  "<b>${H1} is paid on ${PAY1}</b> and <b>${H2} is paid on ${PAY2}</b>")
R("(${NOV?'Nov 1–15 on Nov 16, Nov 16–30 on Dec 1':'Oct 1–15 on Oct 16, Oct 16–31 on Nov 1'})", "(${H1} on ${PAY1}, ${H2} on ${PAY2})")
R("${NOV?'Nov 16 for Nov 1–15, Dec 1 for Nov 16–30':'Oct 16 for Oct 1–15, Nov 1 for Oct 16–31'}", "${PAY1} for ${H1}, ${PAY2} for ${H2}")
R("From Nov 16: videos only count once they get ad spend, and every tier needs sales.", "Videos only count once they get ad spend, and every tier needs sales.")
R("From Nov 16 they do count toward your quest cash tiers:", "They do count toward your quest cash tiers:")
R("From Nov 16: videos count only once they get ad spend;", "Videos count only once they get ad spend;")
R("Camos you unlock stay unlocked. Opening Day can only be unlocked from Nov 1 to Nov 7.", "Camos you unlock stay unlocked. Opening Day can only be unlocked from ${MC.mon} 1 to ${MC.mon} 7.")

# leaderboard rules drawer
R("${NOV?'Only November videos count toward your rank, resubmits included.", "${NOV?'Only '+MONTH_NAME+' videos count toward your rank, resubmits included.")
R("${esc(c.name||'November 2026')}", "${esc(c.name||MONTH_NAME+' 2026')}")
R("Trybe sales between Nov 1, 12:00 am and Dec 1, 12:00 am Central on videos you posted in ${esc(MONTH_NAME)}.",
  "Trybe sales between ${MC.mon} 1, 12:00 am and ${PAY2}, 12:00 am Central on videos you posted in ${esc(MONTH_NAME)}.")
R("<li>Videos from October or earlier don't count, even if they're still selling. Your Home page",
  "<li>Videos from earlier months don't count, even if they're still selling. Your Home page")

# Analytics: current month + all time only
R("const AR=NOV?[[CAMP,MONTH_NAME],['2026-10','October'],['all','All time']]:", "const AR=NOV?[[CAMP,MONTH_NAME],['all','All time']]:")
# video stat sheet tab
R("const lbl=rk==='month'?'October':'All time';", "const lbl=rk==='month'?MONTH_NAME:'All time';")
R("${[['month','October'],['all','All time']].map(", "${[['month',MONTH_NAME],['all','All time']].map(")
R("No ad stats for this video ${rk==='month'?'in October':'yet'}.", "No ad stats for this video ${rk==='month'?'in '+MONTH_NAME:'yet'}.")
# Meta data note
R("older videos cover each video's ads all time, and videos added Nov 27 cover Oct 18 to Nov 26.", "older videos cover each video's ads all time, newer ones cover their ads since launch.")

# affiliate page mentions
R("They don't count toward your Trybe numbers or the November challenge.", "They don't count toward your Trybe numbers or the ${MONTH_NAME} challenge.")
R("the ${NOV?'November challenge':'monthly competition'}.", "the ${NOV?MONTH_NAME+' challenge':'monthly competition'}.")

# quest key aliases: December quests reuse the November/October art, skills and links (dec_x = nov_x = oct_x)
R("""if(NOV){ for(const M of [typeof QPHOTO!=='undefined'?QPHOTO:null,typeof QRES!=='undefined'?QRES:null,typeof QBAR!=='undefined'?QBAR:null,typeof QSKILL!=='undefined'?QSKILL:null]){ if(M&&typeof M==='object'&&!Array.isArray(M)) for(const k of Object.keys(M)) if(k.startsWith('oct_')&&!(('nov_'+k.slice(4)) in M)) M['nov_'+k.slice(4)]=M[k]; }
  if(typeof REF_QUESTS!=='undefined'&&Array.isArray(REF_QUESTS)) REF_QUESTS.push(...REF_QUESTS.filter(k=>k.startsWith('oct_')).map(k=>'nov_'+k.slice(4))); }""",
"""if(NOV){ for(const M of [typeof QPHOTO!=='undefined'?QPHOTO:null,typeof QRES!=='undefined'?QRES:null,typeof QBAR!=='undefined'?QBAR:null,typeof QSKILL!=='undefined'?QSKILL:null]){ if(M&&typeof M==='object'&&!Array.isArray(M)){ for(const k of Object.keys(M)) if(k.startsWith('oct_')&&!(('nov_'+k.slice(4)) in M)) M['nov_'+k.slice(4)]=M[k];
      for(const k of Object.keys(M)) if(k.startsWith('nov_')&&!(('dec_'+k.slice(4)) in M)) M['dec_'+k.slice(4)]=M[k]; } }
  if(typeof REF_QUESTS!=='undefined'&&Array.isArray(REF_QUESTS)){ REF_QUESTS.push(...REF_QUESTS.filter(k=>k.startsWith('oct_')).map(k=>'nov_'+k.slice(4))); REF_QUESTS.push(...REF_QUESTS.filter(k=>k.startsWith('nov_')).map(k=>'dec_'+k.slice(4))); } }""")
R("openQuest('oct_win_post')", "openQuest((DEC?'dec':NOV?'nov':'oct')+'_win_post')")

# ---------- 3. challenge page: month names, cash-only December ladder ----------
R("""function chPrize(t){ return t.gmv===5000?`${fmt.usd(t.cash)} cash`:`${esc(t.prize)} or ${fmt.usd(t.cash)} cash`; }""",
  """const chCashOnly=t=>DEC||t.gmv===5000||/^\\$[\\d,]+ cash$/.test(t.prize||'');
function chPrize(t){ return chCashOnly(t)?`${fmt.usd(t.cash)} cash`:`${esc(t.prize)} or ${fmt.usd(t.cash)} cash`; }""")
R("""function chCountdown(C){ const e=new Date((C&&C.campaign&&C.campaign.ends_at)||'2026-12-01T06:00:00Z'); const ms=e-Date.now();
  if(ms<=0) return 'Challenge closed · final numbers Dec 1';""",
  """function chCountdown(C){ const e=new Date((C&&C.campaign&&C.campaign.ends_at)||(DEC?'2027-01-01T06:00:00Z':'2026-12-01T06:00:00Z')); const ms=e-Date.now();
  if(ms<=0) return `Challenge closed · final numbers ${PAY2}`;""")
R("function chPrizeName(t){ return t.gmv===5000?`${fmt.usd(t.cash)} cash`:esc(t.prize); }", "function chPrizeName(t){ return chCashOnly(t)?`${fmt.usd(t.cash)} cash`:esc(t.prize); }")
R("function chCashAlt(t){ return t.gmv===5000?'':`or ${fmt.usd(t.cash)} cash`; }", "function chCashAlt(t){ return chCashOnly(t)?'':`or ${fmt.usd(t.cash)} cash`; }")
R("""     <div class="lbl">Your November GMV</div>
     <div class="fl-big tnum">${dol(g)}</div>
     <p class="fl-sub">Trybe sales from videos you posted in November, resubmits included. BOF and gifting videos count.</p>""",
  """     <div class="lbl">Your ${MONTH_NAME} GMV</div>
     <div class="fl-big tnum">${dol(g)}</div>
     <p class="fl-sub">Trybe sales from videos you posted in ${MONTH_NAME}, resubmits included. BOF and gifting videos count.</p>""")
R("""<div class="lbl gold">Next reward</div>""", """<div class="lbl gold">${DEC?'Next cash tier':'Next reward'}</div>""")
R("""No reward unlocked yet. First one is ${dol((T[0]||{}).gmv||5000)}.""", """No reward unlocked yet. First one is at ${dol((T[0]||{}).gmv||5000)} GMV.""")
R("The team hit ${dol(goal)} in November sales. The pool pays out on the split below.", "The team hit ${dol(goal)} in ${MONTH_NAME} sales. The pool pays out on the split below.")
R("Unlocks only if the team hits ${dol(goal)} in November sales. Finish under it and nobody gets the pool.", "Unlocks only if the team hits ${dol(goal)} in ${MONTH_NAME} sales. Finish under it and nobody gets the pool.")
R("""goal=+C.goal||2e6, pool=+C.pool||25000""", """goal=+C.goal||MC.goal, pool=+C.pool||25000""")
R("""<div class="fl-eyebrow">Ravine Elite · November Creator Games</div><h1>November Challenge</h1>""",
  """<div class="fl-eyebrow">Ravine Elite · ${MONTH_NAME} Creator Games</div><h1>${DEC?'December Reward Campaign':MONTH_NAME+' Challenge'}</h1>""")
R("""<div class="card"><p>The November challenge shows here once the first November numbers are in.</p></div>`""",
  """<div class="card"><p>The ${MONTH_NAME} challenge shows here once the first ${MONTH_NAME} numbers are in.</p></div>${DEC?await affChallengeBlock():''}`""")
R("""<div class="sec"><h2>Prize ladder</h2><span class="mini">Rewards don't stack. Pick the tier you reach or any tier below it.</span></div>""",
  """<div class="sec"><h2>${DEC?'Cash tiers':'Prize ladder'}</h2><span class="mini">${DEC?"Rewards don't stack. You get the highest tier you reach.":"Rewards don't stack. Pick the tier you reach or any tier below it."}</span></div>""")
R("""    <li>Ravine Elite only.</li><li>Only Trybe GMV from videos posted in November counts toward your prize. Videos from October or earlier don't count, even if they're still selling.</li><li>A video you resubmit after a revision counts from the day you resubmit it.</li>
    <li>Rewards don't stack. Pick the tier you reach or any tier below it.</li><li>BOF and gifting videos count this month. Tag them when you upload.</li>
    <li>Final GMV is calculated December 1.</li><li>The bonus pool only pays out if the team hits ${dol(C.goal||2e6)} in November sales.</li></ul>""",
  """    <li>Ravine Elite only.</li><li>Only Trybe GMV from videos posted in ${MONTH_NAME} counts toward your ${DEC?'cash tier':'prize'}. Videos from earlier months don't count, even if they're still selling.</li><li>A video you resubmit after a revision counts from the day you resubmit it.</li>
    <li>${DEC?"Rewards don't stack. You get the highest tier you reach.":"Rewards don't stack. Pick the tier you reach or any tier below it."}</li><li>BOF and gifting videos count this month. Tag them when you upload.${DEC?' This month the mix is 60% gifting, 40% BOF.':''}</li>
    <li>Final GMV is calculated ${MC.nextName} 1.</li>${DEC?'<li>Paid out to your Trybe account.</li>':''}<li>The bonus pool only pays out if the team hits ${dol(C.goal||MC.goal)} in ${MONTH_NAME} sales.</li></ul>""")
R("""   <div class="sec"><h2>Team bonus</h2><span class="mini">Split 60% by sales, 40% by approved videos</span></div>${chPool(C)}""",
  """   <div class="sec"><h2>Team bonus</h2><span class="mini">Split 60% by sales, 40% by approved videos</span></div>${chPool(C)}
   ${DEC?await affChallengeBlock():''}""")
R("""function fxChallenge(){ return {campaign:{key:'2026-11',name:'November 2026'},gmv:12450,videos:9,sales:15800,team:{gmv:410000,videos:640,sales:520000},goal:2000000,pool:25000,""",
  """function fxChallenge(){ if(DEC) return {campaign:{key:'2026-12',name:'December 2026',ends_at:'2027-01-01T06:00:00Z'},gmv:31800,videos:11,sales:36400,team:{gmv:610000,videos:700,sales:840000},goal:3000000,pool:25000,cash_only:true,
  share:{sales_pct:36400/840000,video_pct:11/700},data_through:new Date().toISOString(),
  tiers:[[10000,500],[25000,1250],[50000,2500],[100000,5000],[300000,15000],[500000,25000],[1000000,50000]].map(([gmv,cash])=>({gmv,cash,prize:'$'+cash.toLocaleString('en-US')+' cash'}))};
  return {campaign:{key:'2026-11',name:'November 2026'},gmv:12450,videos:9,sales:15800,team:{gmv:410000,videos:640,sales:520000},goal:2000000,pool:25000,""")

# ---------- 4. December affiliate rewards (goal bar on Home + full block on the challenge page) ----------
R("""/* Confetti whenever a won team-goal card scrolls into view (at most once every 8 seconds). Skipped for reduced motion. */""",
"""/* Nov 30 (Austin): December affiliate rewards. $1M affiliate goal unlocks a $10,000 pool (split by share of affiliate sales,
   $1,000 minimum, $2,500 max each) plus ten cash tiers on your own affiliate sales. Separate from Trybe: never added to Trybe numbers. */
async function affChallenge(){ try{ return await API.page('my_affiliate_challenge'); }catch(e){ return null; } }
function affTierOf(A){ const T=A.tiers||[], g=+A.sales||0; let i=-1; T.forEach((t,j)=>{ if(g>=t.sales) i=j; }); return {T,g,i,cur:i>=0?T[i]:null,next:T[i+1]||null}; }
function affGoalBar(A){ const goal=+A.goal||1e6, cur=+A.team_sales||0; return teamBar({goal,team_sales:cur,checkpoints:[goal/4,goal/2,goal*3/4],label:MONTH_NAME+' affiliate',ends_at:(A.campaign||{}).ends_at}); }
function affHomeCard(A){ if(!A||!A.tiers) return ''; const {g,cur,next,i,T}=affTierOf(A); const prev=i>=0?T[i].sales:0; const p=next?Math.max(0,Math.min(1,(g-prev)/(next.sales-prev))):1;
  const goal=+A.goal||1e6, ts=+A.team_sales||0, hit=ts>=goal;
  return `<section class="card tg aff2"><div class="tg-head"><div><h3 class="tg-title">${esc(MONTH_NAME)} affiliate goal</h3><div class="tg-sub">Affiliate link and code sales through Social Snowball. Separate from Trybe.</div></div><div class="tg-pot"><span aria-hidden="true">🎁</span> ${esc(fmt.usd(+A.pool||10000))} pool</div></div>
    <div class="tg-hero"><span class="tg-num">${esc(fmt.usd(ts))}</span><span class="tg-of">${hit?'raised. Goal hit.':`toward ${esc(fmtK(goal))}`}</span></div>${affGoalBar(A)}
    <div class="aff2-me"><div><div class="lbl">Your ${esc(MONTH_NAME)} affiliate sales</div><div class="aff2-n tnum">${esc(fmt.usd(g))}</div></div>
      <div class="aff2-next">${next?`<div class="lbl gold">Next cash tier</div><b class="tnum">${esc(fmt.usd(next.cash))} cash</b><span class="mini">at ${esc(fmt.usd(next.sales))} in sales · ${esc(fmt.usd(next.sales-g))} to go</span>`:`<div class="lbl gold">Top tier reached</div><b class="tnum">${esc(fmt.usd(T[T.length-1].cash))} cash</b>`}</div></div>
    <div class="hbar" role="progressbar" aria-valuemin="0" aria-valuemax="100" aria-valuenow="${Math.round(p*100)}"><i style="width:${(p*100).toFixed(1)}%"></i></div>
    <div class="fl-foot">${cur?`<span class="fl-got"><i aria-hidden="true">✓</i> Unlocked: <b>${esc(fmt.usd(cur.cash))} cash</b></span>`:`<span class="mini">First tier: ${esc(fmt.usd(T[0].cash))} cash at ${esc(fmt.usd(T[0].sales))} in sales.</span>`}<a href="#/compete" onclick="go('compete');return false" class="fl-link">Affiliate tiers ${ico('arrow',14)}</a></div></section>`; }
async function affChallengeBlock(){ const A=await affChallenge(); if(!A||!A.tiers) return '';
  const {g,next}=affTierOf(A); const goal=+A.goal||1e6, ts=+A.team_sales||0, pool=+A.pool||10000, sh=+A.share||0, hit=ts>=goal, min=+A.pool_min||1000, mx=+A.pool_max||2500;
  const est=g>=min?Math.min(mx,pool*sh):0;
  const ladder=A.tiers.slice().map(t=>{ const done=g>=t.sales, isNext=next&&t.sales===next.sales;
    return `<li class="fl-step ${done?'done':''} ${isNext?'next':''}"><span class="fl-dot" aria-hidden="true">${done?'✓':''}</span>
      <div class="fl-step-b"><div class="fl-step-t"><b class="tnum">${dol(t.sales)} in sales</b>${done?'<span class="fl-tag gold">Unlocked</span>':isNext?'<span class="fl-tag o">Next</span>':''}</div>
      <div class="fl-step-p">${fmt.usd(t.cash)} cash</div></div></li>`; }).join('');
  return `<div class="sec"><h2>${esc(MONTH_NAME)} affiliate rewards</h2><span class="mini">Share your link. Hit the sales. Unlock the cash.</span></div>
   ${affHomeCard(A)}
   <section class="card fl-ladder-card"><ol class="fl-ladder">${ladder}</ol></section>
   <section class="card"><div class="row between"><div class="lbl">Affiliate bonus pool</div><span class="fl-lock ${hit?'on':''}">${hit?'Unlocked':'Locked'}</span></div>
     <div class="fl-pool-amt tnum">${dol(pool)}</div><p class="small">${hit?`Affiliates hit ${dol(goal)} in ${esc(MONTH_NAME)}. The pool is split by share of affiliate sales.`:`Unlocks if affiliates hit ${dol(goal)} in ${esc(MONTH_NAME)} sales.`}</p>
     <div class="fl-share">${hit?'Your share':'Projected share'}: <b class="tnum">${(sh*100).toFixed(sh>0&&sh<0.01?2:1)}%</b> ≈ <b class="tnum">${dol(est)}</b>${g<min?` <span>needs ${dol(min)} in sales to qualify</span>`:''}</div>
     <ul class="rules" style="margin-top:12px"><li>Rewards don't stack. You get the highest tier you reach.</li><li>Only sales from your Ravine affiliate link or code count.</li><li>Final sales are calculated after the 30-day commission hold.</li><li>Tier cash and pool bonus are paid out through Social Snowball.</li><li>The pool is split by your share of total affiliate sales. You need ${dol(min)} in sales to qualify. Max ${dol(mx)} per affiliate.</li><li>Affiliate sales are separate from Trybe and never added to your Trybe numbers.</li></ul></section>`; }
/* Confetti whenever a won team-goal card scrolls into view (at most once every 8 seconds). Skipped for reduced motion. */""")
R("""    ${affCard(AF)}
    ${C&&C.tiers?`<div class="fl-duo flpf">""", """    ${affCard(AF)}
    ${DEC?affHomeCard(await affChallenge()):''}
    ${C&&C.tiers?`<div class="fl-duo flpf">""")

# ---------- 5. Christmas theme + snowfall (December only) ----------
XCSS = r"""
/* ================= December: Christmas theme (Austin, Nov 30) ================= */
html.xmas body{background-color:#0B1016;background-image:
  radial-gradient(ellipse 70% 40% at 75% -6%,rgba(255,196,120,.16),transparent 70%),
  radial-gradient(ellipse 60% 40% at 8% 4%,rgba(178,34,52,.14),transparent 70%),
  linear-gradient(180deg,#0B1016 0%,#0E1620 55%,#101A22 100%);background-attachment:fixed}
html.xmas body::after{content:"";position:fixed;left:0;right:0;bottom:0;height:190px;pointer-events:none;z-index:0;opacity:.55;
  background:url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='1200' height='190' viewBox='0 0 1200 190' preserveAspectRatio='none'%3E%3Cpath fill='%23142130' d='M0 120 L60 70 L110 110 L170 40 L230 105 L300 55 L360 100 L430 30 L500 95 L560 60 L630 110 L700 45 L770 100 L840 65 L900 115 L980 35 L1050 100 L1120 70 L1200 110 V190 H0Z'/%3E%3Cpath fill='%23182A3A' d='M0 150 L40 120 L60 135 L90 95 L120 140 L150 112 L190 150 L230 105 L265 145 L310 118 L350 155 L400 110 L440 150 L490 122 L540 158 L590 112 L640 150 L690 120 L740 156 L800 108 L850 150 L900 125 L960 160 L1010 115 L1060 152 L1110 124 L1160 156 L1200 130 V190 H0Z'/%3E%3Cpath fill='%23DCE7F0' fill-opacity='.10' d='M0 172 Q300 150 600 170 T1200 168 V190 H0Z'/%3E%3C/svg%3E") bottom/100% 100% no-repeat}
html.xmas .side,html.xmas .main,html.xmas .topbar,html.xmas header{position:relative;z-index:1}
html.xmas .side{background:linear-gradient(180deg,#132029,#101920)}
html.xmas .side-brand{position:relative;padding-top:26px}
html.xmas .side-brand::before{content:"";position:absolute;left:10px;right:10px;top:8px;height:12px;
  background:radial-gradient(circle,#ff5a4f 0 3px,transparent 4px) 0 50%/36px 12px repeat-x,radial-gradient(circle,#ffd36b 0 3px,transparent 4px) 12px 50%/36px 12px repeat-x,radial-gradient(circle,#5fd38d 0 3px,transparent 4px) 24px 50%/36px 12px repeat-x;
  filter:drop-shadow(0 0 4px rgba(255,210,120,.7));animation:xlights 2.4s ease-in-out infinite alternate}
html.xmas .side-brand::after{content:"";position:absolute;left:6px;right:6px;top:13px;height:2px;border-top:1px solid rgba(220,230,240,.18);border-radius:50%}
@keyframes xlights{from{opacity:.55}to{opacity:1}}
html.xmas .fl-eyebrow,html.xmas .side-brand small{color:#E9C46A}
html.xmas .card.fl-hero,html.xmas .card.tg{box-shadow:0 0 0 1px rgba(233,196,106,.10),0 10px 30px rgba(0,0,0,.25)}
html.xmas .xm-ribbon{display:inline-flex;align-items:center;gap:8px;font:700 12px/1 var(--f);letter-spacing:1.6px;text-transform:uppercase;color:#F4E3B5;background:linear-gradient(90deg,rgba(178,34,52,.55),rgba(178,34,52,.25));border:1px solid rgba(233,196,106,.35);padding:7px 12px;border-radius:999px}
#snow{position:fixed;inset:0;width:100vw;height:100vh;pointer-events:none;z-index:3}
.snowtog{position:fixed;right:max(14px,env(safe-area-inset-right,0px));bottom:calc(14px + env(safe-area-inset-bottom,0px));z-index:40;width:40px;height:40px;border-radius:50%;border:1px solid rgba(233,196,106,.35);background:rgba(16,25,32,.85);color:#F4E3B5;font-size:18px;cursor:pointer;display:none;align-items:center;justify-content:center}
html.xmas .snowtog{display:flex}
.aff2 .aff2-me{display:flex;justify-content:space-between;gap:14px;flex-wrap:wrap;margin:14px 0 8px}
.aff2 .aff2-n{font:800 28px/1.1 var(--disp,inherit);color:var(--tx)}
.aff2 .aff2-next{display:flex;flex-direction:column;align-items:flex-end;text-align:right;min-width:0}
.aff2 .aff2-next b{font-size:20px;color:var(--gold)}
@media (max-width:560px){.aff2 .aff2-next{align-items:flex-start;text-align:left}}
"""
# put the theme CSS at the end of the last <style> block
i = s.find("</style>")   # the head stylesheet; the last </style> sits inside a JS template
s = s[:i] + XCSS + s[i:]

XJS = r"""<script>/* December snowfall (Austin, Nov 30). Light, behind nothing you tap, pauses in background tabs, off for reduced motion, toggle remembered per device. */
(function(){ if(!document.documentElement.classList.contains('xmas')) return;
  var KEY='rcg_snow', on=true; try{ on=localStorage.getItem(KEY)!=='off'; }catch(e){}
  var rm=window.matchMedia&&matchMedia('(prefers-reduced-motion: reduce)').matches;
  var cv, cx, flakes=[], W=0, H=0, raf=0, last=0;
  function size(){ var d=Math.min(window.devicePixelRatio||1,2); W=innerWidth; H=innerHeight; cv.width=W*d; cv.height=H*d; cx.setTransform(d,0,0,d,0,0);
    var n=Math.round(Math.min(140,Math.max(45,W*H/14000))); while(flakes.length<n) flakes.push(mk(true)); flakes.length=n; }
  function mk(any){ var r=Math.random(); return {x:Math.random()*W,y:any?Math.random()*H:-8,r:.8+r*2.4,s:.35+r*1.1,w:Math.random()*6.28,ws:.004+Math.random()*.012,o:.35+r*.5}; }
  function draw(t){ raf=requestAnimationFrame(draw); var dt=Math.min(50,t-(last||t)); last=t; cx.clearRect(0,0,W,H);
    for(var i=0;i<flakes.length;i++){ var f=flakes[i]; f.w+=f.ws*dt; f.y+=f.s*dt*.06; f.x+=Math.sin(f.w)*.35; if(f.y>H+6){ flakes[i]=mk(false); continue; }
      cx.globalAlpha=f.o; cx.beginPath(); cx.arc(f.x,f.y,f.r,0,6.283); cx.fillStyle='#F4F8FF'; cx.fill(); } }
  function start(){ if(raf||!on) return; if(!cv){ cv=document.createElement('canvas'); cv.id='snow'; cv.setAttribute('aria-hidden','true'); document.body.appendChild(cv); cx=cv.getContext('2d'); addEventListener('resize',size); }
    cv.style.display=''; size(); if(rm){ draw(0); cancelAnimationFrame(raf); raf=0; return; } last=0; raf=requestAnimationFrame(draw); }
  function stop(){ if(raf) cancelAnimationFrame(raf); raf=0; if(cv) cv.style.display='none'; }
  function btn(){ var b=document.createElement('button'); b.type='button'; b.className='snowtog'; b.setAttribute('aria-label','Turn snow off'); b.textContent='❄';
    b.onclick=function(){ on=!on; try{ localStorage.setItem(KEY,on?'on':'off'); }catch(e){} b.setAttribute('aria-label',on?'Turn snow off':'Turn snow on'); b.style.opacity=on?1:.55; on?start():stop(); };
    b.style.opacity=on?1:.55; document.body.appendChild(b); }
  function boot(){ btn(); start(); document.addEventListener('visibilitychange',function(){ document.hidden?(raf&&cancelAnimationFrame(raf),raf=0):(on&&start()); }); }
  document.readyState==='loading'?document.addEventListener('DOMContentLoaded',boot):boot(); })();
</script>"""
i = s.rfind("</body>")
s = s[:i] + XJS + "\n" + s[i:]

open(P, 'w', encoding='utf-8').write(s)
print('ok', len(s))
