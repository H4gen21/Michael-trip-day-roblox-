import pyarrow.parquet as pq,shapely,networkx as nx,math,pickle,json
from shapely.ops import substring
K=111320;CX=math.cos(math.radians(6.22))
def m(p): return (p[0]*K*CX,p[1]*K)
F={'trunk':1,'primary':1,'secondary':1.05,'tertiary':1.15,'unclassified':1.4,'residential':1.6,'living_street':2,'service':2.2}
t=pq.read_table('/tmp/data/segment.parquet',columns=['id','names','class','connectors','access_restrictions','geometry','level_rules','road_flags']).to_pylist()
G=nx.MultiDiGraph();pos={}
for s in t:
    if s['class'] not in F: continue
    g=shapely.from_wkb(s['geometry']);L=shapely.LineString([m(p) for p in g.coords])
    fw=bw=True
    for r in s['access_restrictions'] or []:
        w=r['when'] or {}
        if r['access_type']!='denied' or r['between']: continue
        if w.get('mode') and not set(w['mode'])&{'vehicle','motor_vehicle','motorcycle'}: continue
        if w.get('during') or w.get('vehicle') or w.get('using') or w.get('recognized'): continue
        if w.get('heading')=='backward': bw=False
        elif w.get('heading')=='forward': fw=False
        else: fw=bw=False
    cs=sorted(s['connectors'],key=lambda c:c['at']);n=(s['names'] or {}).get('primary')
    for a,b in zip(cs,cs[1:]):
        if b['at']<=a['at']: continue
        e=substring(L,a['at'],b['at'],normalized=True);u,v=a['connector_id'],b['connector_id']
        pos[u]=e.coords[0];pos[v]=e.coords[-1]
        d=dict(name=n,cls=s['class'],len=e.length,w=e.length*F[s['class']])
        if fw:G.add_edge(u,v,g=list(e.coords),**d)
        if bw:G.add_edge(v,u,g=list(e.coords)[::-1],**d)
big=G.subgraph(max(nx.strongly_connected_components(G),key=len))
W=[('Summarecon Mall Serpong',-6.2402,106.6284),('Graha Raya',-6.2380,106.6775),('Ciledug',-6.2245,106.7080),('Joglo',-6.2190,106.7310),('Pos Pengumben',-6.2166,106.7680),('BINUS Anggrek',-6.2017,106.7822)]
ok=[n for n in big if any(d['cls'] in('primary','secondary','tertiary','trunk') for _,_,d in big.edges(n,data=True))]
ns=[]
for n,la,lo in W:
    p=m((lo,la));q=min(ok,key=lambda k:math.dist(pos[k],p));ns.append(q);print(n,'snap m',round(math.dist(pos[q],p)))
cand=[[k for k in ok if math.dist(pos[k],m((lo,la)))<120] or [n0] for (n,la,lo),n0 in zip(W,ns)]
cand[0]=[ns[0]];cand[-1]=[ns[-1]];best={ns[0]:(0,[ns[0]])}
for c in cand[1:]:
    nb={}
    for a,(d0,path) in best.items():
        D=nx.single_source_dijkstra_path_length(big,a,weight='w')
        for k in c:
            if k in D and (k not in nb or d0+D[k]<nb[k][0]): nb[k]=(d0+D[k],path+[k])
    best=nb if len(nb)<12 else dict(sorted(nb.items(),key=lambda t:t[1][0])[:12])
ns=min(best.values(),key=lambda t:t[0])[1]
out=[];tot=0
for i,(a,b) in enumerate(zip(ns,ns[1:])):
    P=nx.shortest_path(big,a,b,weight='w');leg=[]
    for u,v in zip(P,P[1:]): leg.append(min(big[u][v].values(),key=lambda d:d['w']))
    L=sum(d['len'] for d in leg);tot+=L;print('\n==',W[i][0],'->',W[i+1][0],round(L/1000,2),'km')
    c=None;acc=0
    for d in leg+[dict(name='END',cls='',len=0)]:
        k=(d['name'],d['cls'])
        if k!=c:
            if c and acc>60:print('  ',c,round(acc))
            c=k;acc=0
        acc+=d['len']
    out.append(leg)
print('total',tot/1000)
pickle.dump((W,ns,[pos[n] for n in ns],out),open('/tmp/work/route.pkl','wb'))
