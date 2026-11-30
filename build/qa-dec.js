// December QA (Nov 30). Fixture mode only: nothing leaves 127.0.0.1, nothing touches production.
// Visits every creator and admin page as December (?camp=2026-12), flags any October/November text,
// page errors, horizontal scroll, and saves screenshots.   usage: node build/qa-dec.js <outdir> [shots]
const {chromium}=require('playwright'); const http=require('http'); const fs=require('fs'); const path=require('path');
const ROOT=path.join(__dirname,'..'); const OUT=process.argv[2]||'/tmp/qa-dec'; const SHOTS=process.argv[3]!=='0';
const mime={'.html':'text/html','.js':'text/javascript','.json':'application/json','.png':'image/png','.jpg':'image/jpeg','.woff2':'font/woff2','.svg':'image/svg+xml','.mp4':'video/mp4','.webmanifest':'application/json'};
const srv=http.createServer((q,s)=>{ let p=decodeURIComponent(q.url.split('?')[0]); if(p.endsWith('/')) p+='index.html'; const f=path.join(ROOT,p);
  fs.readFile(f,(e,b)=>{ if(e){ s.writeHead(404); return s.end(); } if(p.endsWith('index.html')) b=Buffer.from(b.toString().replace('window.APP_MODE="live"','window.APP_MODE="fixture";window.NO_SW=1').replace('<script>/* Ravine Creator Games · October build · core','<script src="./build/fixtures.js"></script><script>/* Ravine Creator Games · October build · core')); s.writeHead(200,{'content-type':mime[path.extname(f)]||'application/octet-stream'}); s.end(b); }); });
const BAD=/\b(October|November|Oct|Nov)\b|Black Friday|Thanksgiving|Veterans Day|BOGO|Blaze Orange|Cyber Monday/;
const CREATOR=['home','quests','rewards','armory','submissions','analytics','links','leaderboard','compete','pace','profile','library','spy','broll'];
const ADMIN=['admin','admin_pace','admin_contest','admin_rewards','home','compete'];
srv.listen(0,async()=>{ const port=srv.address().port; const b=await chromium.launch(); fs.mkdirSync(OUT,{recursive:true}); const report=[];
  for(const [code,routes,vps] of [['RVFIXPOPUL',CREATOR,[[1440,900],[390,844]]],['RVFIXEMPTY',['home','compete','quests','rewards'],[[390,844]]],['RVFIXADMIN',ADMIN,[[1440,900]]]]){
    for(const [W,H] of vps){
      const ctx=await b.newContext({viewport:{width:W,height:H},deviceScaleFactor:1,reducedMotion:'reduce'}); await ctx.route(u=>!u.href.startsWith('http://127.0.0.1'),r=>r.abort());
      await ctx.addInitScript(()=>{ window.__NO_RPOP=1; });
      const pg=await ctx.newPage(); const errs=[]; pg.on('pageerror',e=>errs.push('PAGEERR '+e.message)); pg.on('console',m=>{ if(m.type()==='error'&&!/ERR_FAILED|net::|Failed to load resource/.test(m.text())) errs.push('CONSOLE '+m.text().slice(0,200)); });
      await pg.goto(`http://127.0.0.1:${port}/?camp=2026-12`); await pg.fill('#code',code); await pg.evaluate(()=>doLogin()); await pg.waitForTimeout(700);
      for(const r of routes){ await pg.evaluate(h=>{ location.hash='#/'+h; },r); await pg.waitForTimeout(1100);
        const info=await pg.evaluate((re)=>{ const t=(document.querySelector('#main')||document.body).innerText; const R=new RegExp(re,'g'); const hits=[]; let m;
            while((m=R.exec(t))&&hits.length<12){ hits.push(t.slice(Math.max(0,m.index-50),m.index+40).replace(/\s+/g,' ')); }
            const nav=document.querySelector('#nav')?document.querySelector('#nav').innerText:''; const nh=[]; const R2=new RegExp(re,'g'); while((m=R2.exec(nav))) nh.push(nav.slice(Math.max(0,m.index-20),m.index+20));
            return {hits,nav:nh,sw:document.documentElement.scrollWidth,cw:document.documentElement.clientWidth,xmas:document.documentElement.classList.contains('xmas'),snow:!!document.getElementById('snow')}; },BAD.source);
        report.push(`${code} ${W} ${r}: ${info.hits.length?'MONTH TEXT -> '+info.hits.join(' | '):'clean'}${info.nav.length?' NAV:'+info.nav.join('|'):''}${info.sw>info.cw?' HSCROLL':''}${info.xmas?'':' NO-XMAS'}`);
        if(SHOTS&&(W===390||['home','compete','quests','rewards','admin_rewards'].includes(r))) await pg.screenshot({path:path.join(OUT,`${code}-${r}-${W}.png`),fullPage:W!==390});
      }
      if(errs.length) report.push(`${code} ${W} ERRORS: `+[...new Set(errs)].join(' || '));
      await ctx.close(); } }
  console.log(report.join('\n')); await b.close(); srv.close(); });
