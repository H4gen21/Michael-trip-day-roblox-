"""The road network around the rides, with one-way streets, as a graph."""
import pyarrow.parquet as pq,shapely,networkx as nx,math
from shapely.ops import substring
K=111320;CX=math.cos(math.radians(6.22))
def m(p): return (p[0]*K*CX,p[1]*K)
F={'trunk':1,'primary':1,'secondary':1.05,'tertiary':1.15,'unclassified':1.4,'residential':1.6,'living_street':2,'service':2.2}
def roadnet(path='/tmp/data/segment.parquet'):
    t=pq.read_table(path,columns=['id','names','class','connectors','access_restrictions','geometry','level_rules','road_flags']).to_pylist()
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
    return big,pos
