# adds the opposite direction (obeying one-way roads) and two-way flags to route.json
import re,json,os
src=open(os.path.dirname(os.path.abspath(__file__))+'/route.py').read().split('cand=[[')[0]
exec(src)
f=os.path.dirname(os.path.abspath(__file__))+'/../../route.json';R=json.load(open(f,encoding='utf-8'));ox,oy=pos[ns[0]]
def path(a,b):
    P=nx.shortest_path(big,a,b,weight='w');o=[]
    for u,v in zip(P,P[1:]):
        d=min(big[u][v].values(),key=lambda d:d['w']);o.append(dict(name=d['name'],road_class=d['cls'],two_way=any(abs(e['len']-d['len'])<.5 for e in (big.get_edge_data(v,u) or {}).values()),points=[[round(x-ox,2),round(y-oy,2)] for x,y in d['g']]))
    return o
for i,s in enumerate(R['sections']):
    n=path(ns[i],ns[i+1]);assert [r['points'] for r in n]==[r['points'] for r in s['roads']],i
    s['roads']=n;s['oncoming']=path(ns[i+1],ns[i])
    L=lambda rs,k=None:round(sum(math.dist(p,q) for r in rs if k is None or r['two_way']==k for p,q in zip(r['points'],r['points'][1:])))
    print(s['start'],'fwd',L(s['roads']),'two-way',L(s['roads'],True),'back',L(s['oncoming']),'two-way',L(s['oncoming'],True))
json.dump(R,open(f,'w',encoding='utf-8'),ensure_ascii=False)
