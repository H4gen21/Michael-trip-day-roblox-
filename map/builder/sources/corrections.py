"""Turns that ran corrected after riding the map. Replaces those stretches of the commute in route.json; safe to run again.
usage: corrections.py   (needs /tmp/data/segment.parquet; afterwards run heights.py, slim.py, extras.py and widths.py for the new roads)"""
import json,math
import networkx as nx
from roadnet import roadnet
from common import R,ROUTE,O,K,CX
big,pos=roadnet();ox,oy=O[0]*K*CX,O[1]*K;P={k:(pos[k][0]-ox,pos[k][1]-oy) for k in big}
def path(stops):
    # stops are points on the way; every one is the start of a road in riding direction
    n=[min(P,key=lambda k:math.dist(P[k],s)) for s in stops];o=[]
    for s,k in zip(stops,n): assert math.dist(P[k],s)<4,(s,P[k])
    for a,b in zip(n,n[1:]):
        q=nx.shortest_path(big,a,b,weight='w')
        for u,v in zip(q,q[1:]):
            d=min(big[u][v].values(),key=lambda d:d['w']);two=any(e['name']==d['name'] and abs(e['len']-d['len'])<.5 for e in (big[v][u].values() if u in big[v] else ()))
            o.append(dict(name=d['name'],road_class=d['cls'],two_way=two,points=[[round(x-ox,2),round(y-oy,2)] for x,y in d['g']]))
    return o
def replace(kind,stops,n=0):
    r=R['sections'][n][kind];at=lambda p,q:math.dist(p,q)<4
    i=min(k for k,d in enumerate(r) if at(d['points'][0],stops[0]));j=max(k for k,d in enumerate(r) if at(d['points'][-1],stops[-1]))
    new=path(stops);L=lambda rs:round(sum(math.dist(*q) for d in rs for q in zip(d['points'],d['points'][1:])));print(kind,L(r[i:j+1]),'m becomes',L(new),'m by',list(dict.fromkeys(d['name'] for d in new)));r[i:j+1]=new
# Alam Sutera: right at the U-turn link beside Hachi Grill, right again onto the other side of Jalan Jalur Sutera
replace('roads',[(3512.7,437.6),(3505,736),(3591.7,536.9)])
# Right at Pusdik Lantas: Jalan Silk Town, Jalan Bhayangkara and all of Jalan Boulevard Graha Raya, not the small road straight on
replace('roads',[(4268,-17),(4790.3,-360),(5188,-349),(5553,293)])
def join(n,meet):
    # two sections used to meet on the wrong side of a divided road, which made the ride turn round twice
    a,b=R['sections'][n-1:n+1]
    a['roads']=a['roads'][:1+min(k for k,d in enumerate(a['roads']) if math.dist(d['points'][-1],meet)<4)]
    b['roads']=b['roads'][max([k for k,d in enumerate(b['roads']) if math.dist(d['points'][0],meet)<4]+[0]):]
join(1,(5553,293));join(4,(15505,2595))
# Graha Raya: straight on along the boulevard and the access road, not left to Jalan Mas Mansyur
replace('roads',[(6120.7,1214.2),(6819,1029),(7180,1931)],1)
# The commute starts in Sektor 1D, not at the mall; the way back ends there too
def start(kind,at,stops,first):
    r=R['sections'][0][kind];k=[k for k,d in enumerate(r) if math.dist(d['points'][-1 if first else 0],at)<4]
    r[:]=path(stops)+r[k[0]+1:] if first else r[:k[-1]]+path(stops)
start('roads',(643.2,969.3),[(-102,1337),(34,1289),(-53,1050),(643.2,969.3)],True)
start('oncoming',(680.3,998),[(680.3,998),(581.7,798.3),(-148.4,1084.7),(-102,1337)],False)
R['sections'][0]['start']='Sektor 1D Gading Serpong'
# Basoka shortcut: by the streets, not through the alley at the end of Jalan Basoka Raya. ran named the road and the right turn into it; the streets after it are a guess
S=R['shortcuts'][0];q=S['roads'];i=next(k for k,d in enumerate(q) if math.dist(d['points'][0],(11238,1753))<4);j=next(k for k,d in enumerate(q) if math.dist(d['points'][0],(12006,1886))<4)
S['roads']=q[:i]+path([(11238,1753),(11234,1816),(11528,1842),(12006,1886)])+q[j:];S['length_m']=round(sum(math.dist(*q) for d in S['roads'] for q in zip(d['points'],d['points'][1:])))
print('shortcut',S['length_m'],list(dict.fromkeys(d['name'] for d in S['roads'])))
p=[d['points'] for s in R['sections'] for d in s['roads']];print('gaps',[(x[-1],y[0]) for x,y in zip(p,p[1:]) if math.dist(x[-1],y[0])>.1],'length',round(sum(math.dist(*q) for d in p for q in zip(d,d[1:]))))
# Neighbourhoods built whole, with every street and building. Joglo: the extent ran marked, south of Jalan Joglo Raya
R['areas']=[{'id':'joglo','name':'Joglo','outline':[[10700,2098],[10833,2178],[10926,2212],[10931,2280],[11121,2296],[11388,2298],[11466,2268],[11588,2284],[11710,2246],[11876,2189],[12076,2171],[12509,2166],[12529,2053],[12509,1962],[12453,1894],[12354,1883],[12254,1814],[12165,1735],[12054,1710],[11854,1701],[11588,1690],[11432,1678],[11210,1708],[11033,1735],[10922,1776],[10833,1848],[10744,1962]]},
 {'id':'syahdan','name':'BINUS Syahdan','outline':[[17150,4225],[17800,4235],[17800,4400],[17735,4590],[17150,4590]]},
 # Gading Serpong, the part ran marked on a map: Sektor 1D is in every map, all of it only in the map with everything (only='world')
 {"id":"sektor1d","name":"Sektor 1D","outline":[[-190,1085],[-182,1240],[-105,1412],[52,1362],[72,1262],[142,1190],[112,1040],[-60,1016],[-162,1052]]},
 {"id":"gading","name":"Gading Serpong","only":"world","outline":[[-1581,-2526],[2842,-2526],[2842,941],[1560,941],[1300,1260],[1000,1440],[-200,1440],[-200,941],[-1581,941]]},
 # the block between Jalan Raya Serpong and BINUS Alam Sutera, which ran pinned: every street from the Tifico factory to Jalan Lingkar Barat
 {"id":"alsut","name":"Alam Sutera","only":"world","outline":[[1560,941],[1300,1260],[1080,1560],[1120,1625],[1500,1755],[1615,1835],[2190,2050],[2360,2040],[2560,1850],[2800,1830],[2990,1760],[3060,1560],[3060,1040],[2960,1000],[2842,941]]}]
# BINUS Syahdan, as ran asked: the whole commute and on past BINUS Anggrek, and from Stasiun Palmerah by Jalan Palmerah Barat II and IX. Both end inside the west gate. A ride with after='commute' holds only what follows on the commute; the builder puts the two together
gate=(17431.2,4383.6);corner=(17169.2,4350);station=next(r for r in R['rides'] if r['id']=='palmerah')['roads'][0]['points'][0]
corner=min(P.values(),key=lambda p:math.dist(p,corner));chain=lambda k,o:[d for s in R['sections'][::o] for d in s[k]]
end_=chain('roads',1)[-1]['points'][-1];home=chain('oncoming',-1)[0]['points'][0]
R['rides']=[r for r in R['rides'] if not r['id'].startswith('syahdan')]+[
 dict(id='syahdan',start=R['sections'][0]['start'],end='BINUS Syahdan',after='commute',roads=path([end_,corner,gate]),oncoming=path([gate,corner,home])),
 dict(id='syahdan2',start='Stasiun Palmerah',end='BINUS Syahdan',roads=path([station,gate]),oncoming=path([gate,station]))]
for r in R['rides'][-2:]: print(r['id'],list(dict.fromkeys(d['name'] for d in r['roads']))[-9:],round(sum(math.dist(*q) for d in r['roads'] for q in zip(d['points'],d['points'][1:]))))
# The second ride to BINUS Alam Sutera, as ran described it: after the U-turn on Jalan Raya Serpong left at the pinned street, by the small roads to a three-way junction, then BINUS.
# The map data stops between the Tifico factory and Kampung Kosong; the link over that gap (about 80 m) is a guess
A2=next(r for r in R['rides'] if r['id']=='alsut2');gate2=tuple(A2['roads'][-1]['points'][-1])
near_=lambda p:P[min(P,key=lambda k:math.dist(P[k],p))]
into,past=near_((1943,1333)),near_((2052.7,1336.7));link=lambda a,b:[dict(name=None,road_class='residential',two_way=True,points=[[round(v,2) for v in q] for q in (a,b)])]
def cut(o,way):  # the link meets Jalan HD Dero between two crossings, so only the part beyond it is used
    d=o[0] if way>0 else o[-1];i=min(range(len(d['points'])),key=lambda i:math.dist(d['points'][i],(2009,1374)));d['points']=d['points'][i:] if way>0 else d['points'][:i+1];return o
on,off=cut(path([past,gate2]),1),cut(path([gate2,past]),-1);out=on[0]['points'][0]
A2['roads']=path([tuple(A2['roads'][0]['points'][0]),near_((1190,1523)),near_((1501,1135)),into])+link(into,out)+on
A2['oncoming']=off+link(out,into)+path([into,tuple(A2['oncoming'][-1]['points'][-1])])
A2['note']='after the U-turn left into the small road that ran pinned, through Kampung Kosong; the link between the factory road and the kampung is a guess'
for k in('roads','oncoming'): print('alsut2',k,round(sum(math.dist(*q) for d in A2[k] for q in zip(d['points'],d['points'][1:]))),[(d['name'],d['road_class'],d['two_way'],*d['points'][-1]) for d in A2[k]])
json.dump(R,open(ROUTE,'w',encoding='utf-8',newline='\n'),ensure_ascii=False,separators=(',',':'))
for q in R['sections'][:1]: print([(d['name'],*d['points'][-1]) for d in q['oncoming'][-22:]])
