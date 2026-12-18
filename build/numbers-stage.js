// Dec 18 2026: the Trybe numbers SQL passed 1 MB and the Supabase SQL editor refuses it
// ("Query is too large to be run via the SQL Editor"). This splits the SAME SQL into small parts.
//
// Run in the jointrybe.com tab after numbers-post-dec.js (window.__SQL and window.__POSTINFO are set):
//   1. eval this file. It builds window.__STAGE and puts it in window.name as 'RVSTG:' + JSON.
//   2. Go to the Supabase SQL editor in the same tab and run, one at a time and in this order:
//        STAGE.create            (staging table, locked down; safe to run again)
//        STAGE.parts[i].sql      (each returns len and sha; both must equal parts[i].len and parts[i].sha)
//        STAGE.main              (the usual one block: all of it saves, or none of it)
// Nothing in the data changes: the two big VALUES lists (_ts0 and _tm) are stored as text in
// app._numbers_stage, the main block checks each part's SHA-256 before using it, loads the rows with the
// same text, and deletes its staged rows at the end. The proof below puts the lists back and requires
// the result to equal the original SQL, character for character.
window.__STAGE = null;
(async () => {
  const sql = window.__SQL, info = window.__POSTINFO;
  if (!sql || !info) throw new Error('run numbers-post-dec.js first');
  if (info.bad && info.bad.length) throw new Error('bad tokens in SQL: ' + info.bad.join(','));
  if (window.__fh(sql) !== info.hash) throw new Error('SQL changed since it was built');
  const sha = async s => { const h = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(s)); return [...new Uint8Array(h)].map(b => b.toString(16).padStart(2, '0')).join(''); };
  const RUN = 'r' + new Date().toISOString().replace(/[^0-9]/g, '').slice(0, 14);
  const MAXPART = 280000;                                   // characters of data per part, far under the limit
  const mk = (start) => {
    if (sql.split(start).length !== 2) throw new Error('expected one "' + start.trim() + '"');
    const i = sql.indexOf(start), a = i + start.length, e = sql.indexOf(';\n', a), body = sql.slice(a, e);
    if (/\$/.test(body)) throw new Error('dollar sign in data');
    const rows = body.split(',\n');
    if (rows.some(r => !(r.startsWith('(') && r.endsWith(')')))) throw new Error('unexpected row shape');
    const n = Math.max(1, Math.ceil(body.length / MAXPART)), per = Math.ceil(rows.length / n), chunks = [];
    for (let k = 0; k < rows.length; k += per) chunks.push(rows.slice(k, k + per).join(',\n'));
    return { start, i, e, rows: rows.length, chunks };
  };
  const TS = mk('insert into _ts0 values\n'), TM = mk('insert into _tm values\n');
  if (TS.i > TM.i) throw new Error('unexpected order');
  for (const T of [TS, TM]) { T.shas = []; for (const c of T.chunks) T.shas.push(await sha(c)); }
  const loop = (kind, table, shas, nrows) => `declare r record; n int := 0;
begin
  for r in select part, payload, encode(sha256(convert_to(payload,'UTF8')),'hex') h from app._numbers_stage where run_id = '${RUN}' and kind = '${kind}' order by part loop
    if r.h is distinct from (array[${shas.map(s => "'" + s + "'").join(',')}])[r.part] then raise exception 'STOP: staged ${kind} part % does not match what was pulled', r.part; end if;
    execute 'insert into ${table} values ' || r.payload; n := n + 1;
  end loop;
  if n <> ${shas.length} then raise exception 'STOP: staged ${kind} parts missing (% of ${shas.length})', n; end if;
  if (select count(*) from ${table}) <> ${nrows} then raise exception 'STOP: staged ${kind} row count is off'; end if;
end;`;
  const L1 = loop('ts0', '_ts0', TS.shas, TS.rows), L2 = loop('tm', '_tm', TM.shas, TM.rows);
  const CLEAN = `delete from app._numbers_stage where run_id = '${RUN}';\n`, END = 'end $nov$;';
  let main = sql.slice(0, TS.i) + L1 + sql.slice(TS.e + 1, TM.i) + L2 + sql.slice(TM.e + 1);
  if (main.split(END).length !== 2) throw new Error('end tag count');
  main = main.replace(END, CLEAN + END);
  // proof: with the data put back, the text must be the original SQL
  const rebuilt = main.replace(CLEAN, '').replace(L1, () => TS.start + TS.chunks.join(',\n') + ';').replace(L2, () => TM.start + TM.chunks.join(',\n') + ';');
  if (rebuilt !== sql || window.__fh(rebuilt) !== info.hash) throw new Error('split does not rebuild to the original SQL');
  const stage = (kind, part, payload) => `insert into app._numbers_stage (run_id, kind, part, payload) values ('${RUN}', '${kind}', ${part}, $rvp$${payload}$rvp$)
on conflict (run_id, kind, part) do update set payload = excluded.payload, created_at = now();
select 'stg-${kind}-${part}' k, length(payload) len, encode(sha256(convert_to(payload,'UTF8')),'hex') sha from app._numbers_stage where run_id = '${RUN}' and kind = '${kind}' and part = ${part};`;
  const create = `create table if not exists app._numbers_stage (run_id text not null, kind text not null, part int not null, payload text not null, created_at timestamptz not null default now(), primary key (run_id, kind, part));
alter table app._numbers_stage enable row level security;
revoke all on app._numbers_stage from public, anon, authenticated;
delete from app._numbers_stage where created_at < now() - interval '2 days';
select 'stg0' k, (select count(*) from app._numbers_stage) n, (select c.relrowsecurity from pg_class c join pg_namespace n on n.oid = c.relnamespace where n.nspname = 'app' and c.relname = '_numbers_stage') rls, has_table_privilege('authenticated','app._numbers_stage','select') auth_can_read, has_table_privilege('anon','app._numbers_stage','select') anon_can_read;`;
  const parts = [];
  TS.chunks.forEach((c, k) => parts.push({ kind: 'ts0', part: k + 1, key: 'stg-ts0-' + (k + 1), len: c.length, sha: TS.shas[k], sql: stage('ts0', k + 1, c) }));
  TM.chunks.forEach((c, k) => parts.push({ kind: 'tm', part: k + 1, key: 'stg-tm-' + (k + 1), len: c.length, sha: TM.shas[k], sql: stage('tm', k + 1, c) }));
  const bad = ['NaN', 'undefined', 'Infinity', '@@'].filter(k => main.indexOf(k) >= 0);
  if (bad.length) throw new Error('bad tokens in main: ' + bad.join(','));
  window.__STAGE = { run: RUN, hash: info.hash, create, parts, main, mainHash: window.__fh(main), rows: { ts0: TS.rows, tm: TM.rows } };
  window.name = 'RVSTG:' + JSON.stringify(window.__STAGE);
  window.__STAGEINFO = { run: RUN, hash: info.hash, parts: parts.map(p => p.key + ':' + p.len), mainLen: main.length, mainHash: window.__STAGE.mainHash, rows: window.__STAGE.rows, biggest: Math.max(...parts.map(p => p.sql.length)) };
})().catch(e => { window.__STAGEINFO = { error: String(e.message || e) }; });
'building'
