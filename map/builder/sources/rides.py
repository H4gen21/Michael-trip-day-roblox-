"""Writes the extra rides into route.json: the rides a player can pick next to the commute.
usage: rides.py   (needs /tmp/data/segment.parquet)"""
import json,math
import networkx as nx
from roadnet import roadnet
from common import R,ROUTE,O,K,CX
big,pos=roadnet();COST={'trunk':1,'primary':1,'secondary':1,'tertiary':1.15,'unclassified':1.6,'residential':2.2,'living_street':3,'service':3.5}
for *_,d in big.edges(data=True): d['w']=d['len']*COST[d['cls']]
ox,oy=O[0]*K*CX,O[1]*K;P={k:(p[0]-ox,p[1]-oy) for k,p in pos.items() if k in big}
def near(x,y,road=None): return min((k for k in P if abs(P[k][0]-x)<500 and abs(P[k][1]-y)<500 and (not road or any(road in (d['name'] or '') for *_,d in big.out_edges(k,data=True)))),key=lambda k:math.dist(P[k],(x,y)))
def ride(stops):
    o=[]
    for a,b in zip(stops,stops[1:]):
        q=nx.shortest_path(big,a,b,weight='w')
        for u,v in zip(q,q[1:]):
            d=min(big[u][v].values(),key=lambda d:d['w']);two=any(e['name']==d['name'] and abs(e['len']-d['len'])<.5 for e in big[v].get(u,{}).values()) if u in big[v] else False;pts=[[round(x-ox,2),round(y-oy,2)] for x,y in d['g']]
            if o and (o[-1]['name'],o[-1]['road_class'],o[-1]['two_way'])==(d['name'],d['cls'],two): o[-1]['points']+=pts[1:]
            else: o.append(dict(name=d['name'],road_class=d['cls'],two_way=two,points=pts))
    return o
mall,station=near(0,0),near(1570,-9357);palmerah,binus=near(18793,3570,'Tentara Pelajar'),near(*R['sections'][-1]['roads'][-1]['points'][-1]);alsut=near(2469,1770)
def along(km):
    # the crossing nearest to this point of the commute
    left=km*1000
    for d in (d for q in R['sections'] for d in q['roads']):
        for p,q in zip(d['points'],d['points'][1:]):
            left-=math.dist(p,q)
            if left<=0: return min((k for k in P if math.dist(P[k],q)<200 and big.in_degree(k)),key=lambda k:math.dist(P[k],q))
commute=[along(k) for k in(1.2,2.2,3.0,3.8,4.6,5.4,6.0)];kino=near(3347,1198,'Jalur Sutera')
# the way back from BINUS Alam Sutera meets the commute's way back on Alam Sutera Boulevard
bp=min((tuple(p) for q in R['sections'][:1] for d in q['oncoming'] for p in d['points']),key=lambda p:math.dist(p,(3400,190)));back=min((k for k in P if big.in_degree(k)),key=lambda k:math.dist(P[k],bp))
S=[('cisauk','Summarecon Mall Serpong','Stasiun Cisauk',[mall,station],'the last street, north of the tracks, is a guess'),('palmerah','Stasiun Palmerah','BINUS Anggrek',[palmerah,binus],''),
 ('alsut','Summarecon Mall Serpong','BINUS Alam Sutera',[mall,*commute,kino,alsut],'past the clock tower and up Jalan Jalur Sutera, as ran asked'),
 ('alsut2','Summarecon Mall Serpong','BINUS Alam Sutera by the small road',[mall,alsut],'by Jalan Kyai Maja; ran asked for a second way with a U-turn into a small road, this one is a guess')]
R['rides']=[dict(id=i,start=a,end=b,roads=ride(v),oncoming=ride([v[-1],back if i=='alsut' else v[0]]),**({'note':n} if n else {})) for i,a,b,v,n in S]
json.dump(R,open(ROUTE,'w',encoding='utf-8',newline='\n'),ensure_ascii=False,separators=(',',':'))
for r in R['rides']: print(r['id'],[(round(sum(math.dist(*q) for d in r[k] for q in zip(d['points'],d['points'][1:]))),len(r[k]),r[k][0]['points'][0],r[k][-1]['points'][-1]) for k in('roads','oncoming')],[d['name'] for d in r['roads']])
