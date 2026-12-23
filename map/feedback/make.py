"""Data for the feedback map: a flat drawing, seen from above, of what is really in places/world.rbxlx.
python3 map/feedback/make.py [--world places/world.rbxlx] [--out map/feedback/data]
Everything is in studs, the game's own X and Z, so a pin on the page is a position in Studio.
  shapes.json   roads, buildings, water and other parts: rows of [colour, kind, x, z, dx, dz, ...], lowest first
  names.json    rides, streets, landmarks, shop signs, stations and bus stops
Run it again after a new build of the world and publish both files with index.html. Pins are kept: they hold studs."""
import argparse,collections,html,json,math,os,re,subprocess
import numpy as np,pyarrow.parquet as pq,shapely
from shapely.geometry import LineString,MultiPoint,Point
from shapely.ops import linemerge
HERE=os.path.dirname(os.path.abspath(__file__));ROOT=HERE+'/../..'
A=argparse.ArgumentParser();A.add_argument('--world',default=ROOT+'/places/world.rbxlx');A.add_argument('--out',default=HERE+'/data');a=A.parse_args()
SPM=1/.28;CENTRE=(8535,-2046)  # as in map/builder/world.py
R=json.load(open(ROOT+'/map/route.json',encoding='utf-8'));LON,LAT=R['origin_lonlat'];CX=math.cos(math.radians(6.22));K=111320
stud=lambda x,y:((x-CENTRE[0])*SPM,-(y-CENTRE[1])*SPM)
ROAD,BUILDING,OTHER,THIN=0,1,2,3
s=open(a.world,encoding='utf-8').read();M={}
for m in re.finditer(r'<Item class="ModuleScript"[^>]*>\s*<Properties>\s*<string name="Name">([^<]*)</string>\s*<ProtectedString name="Source">(.*?)</ProtectedString>',s,re.S): M[m[1]]=m[2][9:-3] if m[2].startswith('<![CDATA[') else html.unescape(m[2])

# ---- parts, seen from above
TAR={0x3e3f44,0x44454a};LINES={0xebebeb,0xe1e1e1,0xececE6,0x4285f4,0x965adc};shapes=[];count=collections.Counter()
def turn(ry,rx=0,rz=0):
    c,t=math.cos,math.sin;Y=np.array([[c(ry),0,t(ry)],[0,1,0],[-t(ry),0,c(ry)]]);X=np.array([[1,0,0],[0,c(rx),-t(rx)],[0,t(rx),c(rx)]]);Z=np.array([[c(rz),-t(rz),0],[t(rz),c(rz),0],[0,0,1]]);return Y@X@Z
BOX=np.array([(x,y,z) for x in(-.5,.5) for y in(-.5,.5) for z in(-.5,.5)]);WEDGE=np.array([(x,y,z) for x in(-.5,.5) for y,z in((-.5,-.5),(-.5,.5),(.5,.5))])
RING=np.array([(x,math.cos(t)/2,math.sin(t)/2) for x in(-.5,.5) for t in np.arange(12)*math.pi/6]);BALL=np.array([(math.cos(t)/2,0,math.sin(t)/2) for t in np.arange(8)*math.pi/4])
CORNERS={'B':BOX,'W':WEDGE,'C':RING,'S':BALL}
def add(shape,col,see,pos,size,rot,name=''):
    if see>=.95 or col in LINES: return
    q=CORNERS[shape]*size@rot.T;xz=q[:,[0,2]]+[pos[0],pos[2]];g=MultiPoint(xz).convex_hull
    if g.geom_type!='Polygon': return
    r=g.minimum_rotated_rectangle.exterior.coords;d=sorted((math.dist(r[0],r[1]),math.dist(r[1],r[2])));high=np.ptp(q[:,1]);top=pos[1]+q[:,1].max()
    if d[0]<2.2:
        if d[1]<8 or high>15 or d[0]<.25: return
        kind=THIN
    elif g.area<20: return
    else: kind=ROAD if col in TAR and high<12 else BUILDING if high>7 and d[0]>7 else OTHER
    p=[(round(x),round(z)) for x,z in g.exterior.coords[:-1]]
    if kind==THIN:  # a line down its middle
        i=0 if math.dist(r[0],r[1])<math.dist(r[1],r[2]) else 1;p=[tuple(round((r[i+k][j]+r[i+k+1][j])/2) for j in(0,1)) for k in(0,2)]
    p=[v for i,v in enumerate(p) if v!=p[i-1]]
    if len(p)<(2 if kind==THIN else 3): return
    shapes.append((top,col,kind,p));count[kind]+=1
LOOKS=[(m[0],int(m[1]),float(m[2])) for m in re.findall(r'\{ "(.)", (\d+), \d+, ([\d.]+), \w+, \w+ \}',M['Scenery'])]
for n,t in M.items():
    if not re.fullmatch(r'Part\d+',n): continue
    for b in re.findall(r'= \[\[\n(.*?)\n\]\]',t,re.S):
        for l in b.split('\n'): k,*v=l.split();v=list(map(float,v));add(*LOOKS[int(k)-1],v[:3],v[3:6],turn(*v[6:]))
num=re.compile(r'<(?:X|Y|Z|R\d\d)>([^<]*)<');SKIP={'Ground','Far ground','Far land','Sign','Overhead wire','Start'}
for m in re.finditer(r'<Item class="(Part|WedgePart)"[^>]*>\s*<Properties>\s*<string name="Name">([^<]*)</string>(.*?)</Properties>',s,re.S):
    if m[2] in SKIP or m[2].endswith((' wire','brace')): continue
    v=list(map(float,num.findall(m[3])));g=lambda k,d:(re.search(rf'name="{k}">([^<]*)<',m[3]) or (0,d))[1]
    add('W' if m[1]=='WedgePart' else {'0':'S','2':'C'}.get(g('shape','1'),'B'),int(g('Color3uint8','0'))&0xffffff,float(g('Transparency','0')),v[:3],v[12:15],np.array(v[3:12]).reshape(3,3),m[2])
shapes.sort(key=lambda t:t[0]);cols={};rows=[]
for _,c,k,p in shapes:
    r=[cols.setdefault(c,len(cols)),k,*p[0]]
    for (x0,z0),(x1,z1) in zip(p,p[1:]): r+=[x1-x0,z1-z0]
    rows.append(r)

# ---- names
points=lambda t:[(float(x),float(z),html.unescape(n)) for x,z,n in re.findall(r'\{ x = ([-\d.]+), y = [-\d.]+, z = ([-\d.]+), name = "([^"]*)" \}',t)]
def ride(id,name,p,note=''):
    names_=[];line=[];last=None
    for x,z,n in p:
        if n!=last: names_.append([len(line),n]);last=n
        line+=[round(x),round(z)]
    return dict(id=id,name=name,line=line,streets=names_,note=note)
rides=[ride('commute',re.search(r'Name = "([^"]*)"',M['RouteData'])[1],points(M['Points']))]
for n,i in re.findall(r'\{ name = "([^"]*)", finish = "[^"]*", points = require\(script:WaitForChild\("Ride_(\w+)"\)\)',M['RouteData']): rides.append(ride(i,n,points(M['Ride_'+i])))
raw=lambda r:[(*stud(*p),d['name'] or 'Unnamed road') for d in r['roads'] for p in d['points']]
for r in R['rides']:  # planned in route.json, not yet in this world
    if not any(r['id']==q['id'] for q in rides): rides.append(ride(r['id'],('From BINUS Anggrek' if r.get('after') else r['start'])+' to '+r['end'],raw(r),'Not in the game file yet'))
for k,b in zip(R['shortcuts'],re.findall(r'^\{\n(.*?)^\}',M['Shortcuts'],re.S|re.M)): rides.append(ride(k['id'],'Shortcut: '+k['name'],points(b)))
allp=[p for _,_,k,p in shapes if k==ROAD];cells={(x//300,z//300) for p in allp for x,z in p};near=lambda x,z:any((int(x//300)+i,int(z//300)+j) in cells for i in(-1,0,1) for j in(-1,0,1))
tar=shapely.STRtree([shapely.Polygon(p) for _,_,k,p in shapes if k==ROAD]);laid=lambda l:sum(len(tar.query(l.interpolate(f,normalized=True),predicate='dwithin',distance=8))>0 for f in(.2,.5,.8))>1
seg=pq.read_table(ROOT+'/map/builder/data/segment.parquet').to_pylist();by=collections.defaultdict(list)
CLASS={'motorway':0,'trunk':0,'primary':1,'secondary':1,'tertiary':2,'residential':3,'living_street':3,'unclassified':3,'service':3,'unknown':3}
for q in seg:
    if q['class'] not in CLASS: continue
    l=LineString([stud((x-LON)*K*CX,(y-LAT)*K) for x,y in shapely.from_wkb(q['geometry']).coords])
    if near(*l.interpolate(.5,normalized=True).coords[0]): by[(q['names'] or {}).get('primary') or '',CLASS[q['class']],laid(l)].append(l)
streets=[]
for (n,c,there),ls in sorted(by.items(),key=lambda t:(t[0][1],t[0][0])):
    g=linemerge(ls) if len(ls)>1 else ls[0];o=[]
    for l in getattr(g,'geoms',[g]): o.append([round(v) for p in l.simplify(4).coords for v in p])
    streets.append([n,c,o,int(there)])  # 1: this street is really in the game
marks=[[html.unescape(t),round(float(x)),round(float(z))] for x,z,t in re.findall(r'\{ x = ([-\d.]+), y = [-\d.]+, z = ([-\d.]+), text = "([^"]*)" \}',M['Labels'])]
marks+=[[l['name'],*map(round,stud(*l['at']))] for l in R['landmarks'] if l['name'] not in {m[0] for m in marks}]
for g in R['areas']: c=shapely.Polygon(g['outline']).centroid;marks+=[[g['name'],*map(round,stud(c.x,c.y))]] if not any(m[0]==g['name'] for m in marks) else []
rail=json.load(open(ROOT+'/map/builder/data/rail.json',encoding='utf-8'));stations=[['Stasiun '+q['name'],*map(round,stud(*q['at']))] for q in rail['stations']]
bus={}
for l in json.load(open(ROOT+'/map/builder/data/bus.json',encoding='utf-8'))['lines']:
    for q in l['stops']: bus.setdefault((q['name'],*map(round,stud(*q['at']))),1)
shops=sorted({(html.unescape(t),round(float(x)),round(float(z))) for n,b in M.items() if re.fullmatch(r'Street\d+',n) for x,z,t in re.findall(r'^S ([-\d.]+) [-\d.]+ ([-\d.]+) [^|\n]*\|(.+)$',b,re.M)})
commit=subprocess.run(['git','-C',ROOT,'log','-1','--format=%h %cI','--',os.path.relpath(a.world,ROOT)],capture_output=True,text=True).stdout.split()
os.makedirs(a.out,exist_ok=True)
def rowsof(v): return '[\n'+',\n'.join(json.dumps(r,ensure_ascii=False,separators=(',',':')) for r in v)+'\n]'
open(a.out+'/shapes.json','w',encoding='utf-8').write(rowsof([['#%06x'%c for c in cols]]+rows))
open(a.out+'/names.json','w',encoding='utf-8').write('{'+',\n'.join(f'"{k}":'+(rowsof(v) if isinstance(v,list) else json.dumps(v)) for k,v in dict(build=dict(commit=commit[0],date=commit[1]),rides=rides,streets=streets,marks=marks,stations=stations,stops=[list(b) for b in bus],shops=[list(q) for q in shops]).items())+'}')
print(dict(count),'colours',len(cols),{f:os.path.getsize(f'{a.out}/{f}') for f in('shapes.json','names.json')});print([(r['id'],r['name'],len(r['line'])//2) for r in rides],'streets',len(streets),'marks',len(marks),'shops',len(shops),'stops',len(bus))
xs=[r[2] for r in rows];zs=[r[3] for r in rows];print('x',min(xs),max(xs),'z',min(zs),max(zs))
