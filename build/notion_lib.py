"""Rebuild data/angle_library.json from the Notion "Ravine Angle Library" export (rows.json).
Notion is the source of truth for which videos show and how they are tagged.
Videos already in the app keep their richer ad numbers, closes and transcripts."""
import json,sys,datetime,collections
rows=json.load(open(sys.argv[1])); old=json.load(open('data/angle_library.json'))
OV={v['id']:v for v in old['videos']}
B='https://cdn.jointrybe.com/brands/bf4a614a-2ec2-43fa-83f6-e19e08f57c24/submissions/'
J=lambda s: json.loads(s) if s else []
out=[]
for r in rows:
    (id_,c,a,s,f,fu,cp,h,co,cl,ln,d,ad,sp,ts,o,src,pl,cn,title,url)=r
    v=dict(OV.get(id_) or {})
    if not v:
        v={'id':id_,'t':title or (h or '')[:80],'w':'','sp':sp,'hr':ts,'th':B+id_+'/thumbnail_'+id_+'.jpg',
           'v':B+id_+'/preview_'+id_+'.stream.mp4','dur':round(ln) if ln else None}
        v={k:x for k,x in v.items() if x is not None}
    v.update(c=c,a=a,s=s,f=J(f),co=1 if co=='__YES__' else 0,cl=1 if cl=='__YES__' else 0,o=int(o))
    if h: v['h']=h
    if cn: v['cn']=cn
    if ln and not v.get('sec'): v['sec']=round(ln)
    if d: v['d']=d
    if ad: v['ad']=ad
    if fu: v['fu']=fu
    cps=J(cp)
    if cps: v['cp']=sorted(set(cps),key=['🎄 Christmas Gifting','🏷️ Black Friday / Deal','🟠 Blaze Orange'].index)
    out.append(v)
out.sort(key=lambda v:v['o'])
ang=collections.Counter(v['a'] for v in out)
now=datetime.datetime.utcnow().isoformat(timespec='milliseconds')+'Z'
meta=dict(old['meta']); meta.update(at=now,notion_at=now,source='Notion: Ravine Angle Library',n=len(out),creators=len({v['c'] for v in out}),
  coached=sum(v['co'] for v in out),ran=sum(1 for v in out if (v.get('sp') or 0)>=50),untagged=sum(1 for v in out if not v.get('a')),
  ctas=sum(1 for v in out if v.get('ct')),notes=sum(1 for v in out if v.get('cn')),added=sum(1 for v in out if v.get('ad')),
  angles=[{'k':k,'n':n} for k,n in ang.most_common()])
json.dump({'meta':meta,'videos':out},open('data/angle_library.json','w'),ensure_ascii=False,separators=(',',':'))
print(json.dumps({k:meta[k] for k in ('n','creators','coached','ran','notes','added')}),'kept from app:',sum(1 for v in out if v['id'] in OV))
