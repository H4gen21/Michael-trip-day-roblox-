import pyarrow.parquet as pq,shapely,networkx as nx,math,pickle,json
from shapely.ops import substring
from roadnet import roadnet,m,K,CX
big,pos=roadnet()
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
