"""Everything in one place: the road map (all rides), the commuter line and the Transjakarta buses.
build_section.py --section all --world calls this file; the hooks there use WD, the World.
The land is one net for all of them, so nothing has to be fitted together afterwards:
    WD=World(cx,cy)      lays out the line and the buses and hands over their corners of the land
    WD.level(corners)     keeps the ground under the tracks level
    WD.settle(land,...)   every height now comes from the shared land; the buses get their course
    WD.draw(...)          draws the line and the buses, without what the road map already drew
Positions are metres east and north of the start of route.json; build_section.py's own are measured from (cx,cy)."""
import collections,math,re
import numpy as np,shapely,shapely.ops
from shapely.affinity import translate
from shapely.geometry import LineString,Point,Polygon
from landmarks import DRAWN
import rail,rail_areas,bus,flavor_bliss,hills,terrain
from rail import HERE,SPM,parts_of
HUBS=('Cisauk','Palmerah')   # around these stations the commuter line's own streets and buildings are used
CENTRE=(8535,-2046)

class Line(rail.Builder):
    ground_=()
    def __init__(s,cx,cy): super().__init__(cx,cy);s.sun=True
class Buses(bus.Bus):
    """The buses, on the tracks and the land of the line."""
    def __init__(s,line):
        s.cx,s.cy=line.cx,line.cy;s.prefix='B';s.span=None;s.n=0;s.f={};s.labels=[];s.avoid=None;s.solid=[];s.gates=[];s.halls=[];s.stairwells=[]
        import json
        for k in('P','E','W','rows','rowh','flat','over','grown','zone','corners','strip','slabs','flatland','lakes','pits','dug','under'): setattr(s,k,getattr(line,k))
        s.R=dict(line.R,stations=[q for q in line.R['stations'] if q['name']=='Palmerah']);s.B=json.load(open(HERE+'/data/bus.json',encoding='utf-8'));s.hub=Point(s.R['stations'][0]['at']).buffer(415);shapely.prepare(s.hub)
        s.loop();s.network();s.join_land();old={(round(c[0],2),round(c[1],2)) for c in s.corners};near=line.zone.buffer(6);shapely.prepare(near)
        q=dict(((round(x,2),round(y,2)),h) for t,hh in zip(s.land.co,s.land.h) for (x,y),h in zip(t,hh));s.own=[(x,y,float(h)) for (x,y),h in q.items() if (x,y) not in old and not near.contains(Point(x,y))]
    def part(s,f,name,x,y,h,size,u=(1,0),*a,**k):
        if name=='Flyover pillar' and s.on_track.contains(Point(x,y)): return
        super().part(f,name,x,y,h,size,u,*a,**k)

class World:
    def __init__(s,cx,cy):
        s.cx,s.cy=cx,cy;s.line=Line(cx,cy);s.bus=Buses(s.line);L=s.line
        s.flat=shapely.union_all(L.flatland);shapely.prepare(s.flat)
        s.zone=translate(shapely.union_all([L.zone,s.bus.path_zone]),-cx,-cy)
        s.yard=translate(shapely.union_all(L.flatland+L.taken+L.halls),-cx,-cy);shapely.prepare(s.yard)
        s.hubs=translate(shapely.union_all([Point(q['at']).buffer(rail.HUB-12) for q in L.R['stations'] if q['name'] in HUBS]),-cx,-cy);shapely.prepare(s.hubs)
        s.wet=translate(shapely.union_all([L.E.line.simplify(3).buffer(150,quad_segs=2),s.bus.hub]),-cx,-cy);shapely.prepare(s.wet)
        # the land under the tracks and in the pits below its bridges belongs to the line alone
        s.mine=translate(shapely.union_all([s.flat.buffer(2),L.dug,L.pits]),-cx,-cy);shapely.prepare(s.mine)
        s.stop=dict(folders={},ground=s.yard,corners=[],labels=[])
    def corners(s):
        w=s;C=type('Corners',(hills.Corners,),dict(add=lambda c,x,y,h,apart=9:None if w.mine.contains(Point(x,y)) else hills.Corners.add(c,x,y,h,apart)))();s.fixed=[]
        for x,y,h in s.line.corners: hills.Corners.add(C,x-s.cx,y-s.cy,float(h),.3)
        s.fixed=list(C.p);return C
    def more(s,C):
        for x,y,h in s.bus.own: C.add(x-s.cx,y-s.cy,h,15)
    def level(s,p): return s.fixed+p[len(s.fixed):]
    def settle(s,land,allr,soil):
        """land: the net without the river beds. allr: (width, line, main) of the streets the road map draws."""
        L,B=s.line,s.bus;L.land=B.land=hills.shift(land,s.cx,s.cy);L.soil=B.soil=hills.shift(soil,s.cx,s.cy);L.memo=B.memo={};s.soil=soil
        s.streets=[(w,translate(g,s.cx,s.cy)) for w,g,_ in allr];s.tar=shapely.union_all([g.buffer(w/2,quad_segs=2) for w,g in s.streets]);shapely.prepare(s.tar)
        B.on_track=L.E.line.buffer(12).union(shapely.union_all([p.line.buffer(3) for p in L.P.values()]));shapely.prepare(B.on_track)
        # roads that pass over the railway clear the wires
        B.least=[]
        for i,l in enumerate(B.lines_):
            if B.edges[i]['lv']>0 and l.distance(L.E.line)<14 and not B.hub.contains(l): c=l.centroid;B.least.append((i,L.bed(c.x,c.y)+8.1-B.high(c.x,c.y)))
        B.steep={int(i):1.15 for j,_ in B.least for i in B.etree.query(B.lines_[j],predicate='dwithin',distance=110)}  # so that their ramps still end before the next junction
        s.widths();B.lifts();B.courses();B.make_stops();B.toll();s.side=translate(shapely.union_all([l.buffer(e['w']/2+.6,quad_segs=2) for l,e in zip(B.lines_,B.edges) if not B.hub.contains(l) and max(B.lift.get(e['a'],0),B.lift.get(e['b'],0))<4]),-s.cx,-s.cy);shapely.prepare(s.side)  # streets that the bus map draws
        s.stops=translate(shapely.union_all([Polygon(b).buffer(1) for b in B.stop_areas]+[LineString(q['P']).buffer(1.8) for q in B.buses]),-s.cx,-s.cy);shapely.prepare(s.stops);s.keep=shapely.union_all([s.yard,s.stops,translate(flavor_bliss.AREA.buffer(-1),-s.cx,-s.cy)]);shapely.prepare(s.keep)
    def widths(s):
        """The road map's streets can be wider than those of the bus map: a bus stops at the kerb that is really drawn."""
        B=s.bus;at=[(Point(q['at']),q['hall']) for l in B.B['lines'] for q in l['stops']]
        for l,e in zip(B.lines_,B.edges):
            m=l.interpolate(.5,normalized=True)
            if e['lv']>0 or not s.tar.contains(m) or not any(not hall and l.distance(p)<70 for p,hall in at): continue
            w=2*bus.to_kerb(s.tar,(m.x,m.y),bus.unit(e['a'],e['b']))
            if e['w']<w<17.9: e['w']=w
    def free(s,placed,shape):
        """The road map's buildings, without those that stand in a bus stop, in Flavor Bliss or where the line draws its own."""
        return [p for p in placed if not s.keep.intersects(shape(p)) and not s.hubs.contains(Point(p[:2]))]
    def cover(s,tri,h):
        """Which triangles lie under the level slabs that carry the tracks."""
        c=tri.mean(axis=0);t=Polygon(tri+[s.cx,s.cy])
        return s.under.contains(t) and all(abs(v-s.line.bed(x+s.cx,y+s.cy))<.02 for (x,y),v in zip(tri,h)) if s.flat.contains(Point(c[0]+s.cx,c[1]+s.cy)) else False
    @property
    def under(s):
        if not hasattr(s,'_u'): s._u=s.flat.buffer(-.15);shapely.prepare(s._u)
        return s._u
    def skin(s,x,y,road):
        """Colour of the ground: the road map's own near its rides, otherwise that of the line and the buses."""
        x,y=x+s.cx,y+s.cy
        if road and not s.hub_town(x,y): return None
        return ((134,134,114),272) if s.hub_town(x,y) or x>18450 else ((126,142,106),272) if x>15900 else ((118,140,98),272)
    def hub_town(s,x,y): return any(math.dist(q['at'],(x,y))<rail_areas.CITY[q['name']] for q in s.line.R['stations'] if q['name'] in rail_areas.CITY)
    def draw(s,placed,shape,rows=()):
        # rows: the houses behind the first row, which the player's computer draws
        L,B=s.line,s.bus;houses=[translate(q,s.cx,s.cy) for q in [*map(shape,placed),*rows]];net=shapely.union_all([l.buffer(e['w']/2+.5,quad_segs=2) for l,e in zip(B.lines_,B.edges) if not B.hub.contains(l)])
        track=L.E.line.buffer(22);known=s.tar.union(net).difference(track);shapely.prepare(known)
        # ---- the line: only streets that nobody else draws, and no building twice
        L.avoid=shapely.union_all(houses+[s.tar.difference(track),net,flavor_bliss.AREA]);shapely.prepare(L.avoid);R=[];shapely.prepare(net);over=net.buffer(1)
        for r in L.R['roads']:
            l=LineString(r['points'])
            if r['bridge'] and any(LineString(b).distance(L.E.line)<4 for b in r['bridge']):
                if l.intersection(over).length<.5*l.length: R.append(r)
                continue
            for q in parts_of(l.difference(known)) if known.intersects(l) else [l]:
                if q.length>3: R.append(dict(r,points=[tuple(p) for p in q.coords]))
        L.R=dict(L.R,roads=R);road=L.mapped;L.mapped=lambda l:False;L.above=[l.buffer(e['w']/2+1) for l,e in zip(B.lines_,B.edges) if max(B.lift.get(e['a'],0),B.lift.get(e['b'],0))>1];L.build();L.mapped=road
        # ---- the buses
        near=shapely.union_all([g.buffer(16) for w,g in s.streets]).buffer(0);hub=B.hub;B.allrun=L.allrun;B.crossroads=L.crossroads;B.cross=[];B.count=0
        B.hub=shapely.union_all([hub,s.tar.buffer(.05)]);shapely.prepare(B.hub);lift=[max(B.lift.get(e['a'],0),B.lift.get(e['b'],0)) for e in B.edges]
        flat=B.hub;class_=B.deck
        def deck(i,x,y,col):
            # a street of the road map on the ground below does not take the place of a flyover
            B.hub=hub;class_(i,x,y,col);B.hub=flat
        B.deck=deck;s.clash=[(round(l.length),B.edges[i]['r'].get('name'),round(lift[i],1),*[round(v) for v in l.centroid.coords[0]]) for i,l in enumerate(B.lines_) if lift[i]>.5 and flat.contains(l) and not hub.contains(l)]
        B.standing=shapely.union_all([s.tar]+[LineString(r['points']).buffer(L.width(r)/2) for r in R if not r['bridge'] and not r['tunnel']]);shapely.prepare(B.standing)  # no pillar of a flyover stands in these
        B.houses=shapely.union_all(houses);shapely.prepare(B.houses);s._roads(hub,flat);B.hub=hub;B.streets=s.tar;B.tarred=shapely.union_all([g.buffer(w/2+.1,cap_style='flat') for w,g in s.streets]);shapely.prepare(B.tarred);B.patches();B.path_zone=B.path_zone.difference(near.buffer(230));B.rivers()
        B.hub=shapely.union_all([hub,s.tar.buffer(1),*houses,*L.built]);shapely.prepare(B.hub);B.buildings2()
        B.hub=hub.union(near);shapely.prepare(B.hub);B.footbridges();B.gantries();B.lamps();B.plants();B.car_lanes();B.hub=hub;s._lanes(near)
        # ---- the ground: slabs under the tracks, and flat land out to the haze
        for a,ha,d,hb,lo,hi in L.slabs: t=(lo+hi)/2;L.beam('Ground','Ground',(*L.E.on(a,t),ha-1.02),(*L.E.on(d,t),hb-1.02),hi-lo+.2,2,col=(152,149,140) if hi-lo>40 else (118,140,98),solid=True,extend=.3)
        n=s.soil;c=n.co.mean(axis=1)+[s.cx,s.cy];done=set()
        for l in[L.E.line]+[LineString(q['path']) for q in B.B['lines']]:
            for d in np.arange(0,l.length+200,200): p=l.interpolate(d);done|={(int(p.x//500)+i,int(p.y//500)+j) for i in(-1,0,1) for j in(-1,0,1)}
        for i,j in sorted(done): x,y=i*500+250,j*500+250;m=np.hypot(c[:,0]-x,c[:,1]-y)<560;h=(float(n.h[m].min()) if m.any() else float(terrain.ground(x,y)))-3;L.part('Far land','Far ground',x,y,h-1,(502,2,502),col=(118,140,98) if x<15900 else (134,136,116))
    def _roads(s,hub,flat): s.bus.hub=flat;s.bus.draw_roads();s.bus.hub=hub
    def _lanes(s,near):
        # the road map has its own traffic: leave out cars of the bus map on the same streets
        o=[]
        for P,v in s.bus.lanes:
            run=[]
            for p in P+[None]:
                if p and not near.contains(Point(p[:2])): run.append(p)
                else:
                    if len(run)>3 and math.dist(run[0][:2],run[-1][:2])>250: o.append((run,v))
                    run=[]
        s.bus.lanes=o
    def finish(s,folders,item,st,script,all_parts):
        L,B=s.line,s.bus;F=collections.OrderedDict();real=collections.Counter()
        for b in(L,B):
            for k,v in b.f.items(): F.setdefault(k,[]).extend(v)
        folders['Ground']+=F.pop('Ground');S=Scenery()
        if not all_parts:
            for k in('Roads','Sidewalks','Markings','Water','Side streets','Buildings'): folders[k]=S.take(k,folders[k])
            for k in F: F[k]=S.take(k,F[k])
            wall=lambda t:_IT.match(t)[2] in DRAWN and re.search('name="CanCollide">false',t);keep=[t for t in folders['Landmarks'] if not wall(t)];folders['Landmarks']=keep+S.take('Landmarks',[t for t in folders['Landmarks'] if wall(t)])
        for k,v in[*folders.items(),*F.items()]: real[k]+=len(v)
        mod=s.modules()+(S.modules(script) if S.cells else '');srv,cli=s.scripts(lambda n:open(f'{HERE}/../../src/{n}',encoding='utf-8').read())
        if S.cells: cli+=script('LocalScript','Scenery',open(HERE+'/../../src/client/Scenery.client.lua',encoding='utf-8').read());print('drawn near the player',sum(S.count.values()),dict(S.count.most_common(12)),f'{S.size/1e6:.1f} MB, looks',len(S.looks))
        print('real parts',sum(real.values()),dict(real),'flyovers beside a street of the road map',s.clash[:12],len(s.clash),'bus buildings',B.done2,'line buildings',L.count)
        return ''.join(item('Folder',st('Name',k),''.join(v)) for k,v in F.items() if v),mod,srv,cli
    def modules(s):
        L,B=s.line,s.bus;a,m=L.data();b,k=B.data2();sc=rail.script
        return sc(L,'ModuleScript','RailData',a,''.join(sc(L,'ModuleScript',n,v) for n,v in m.items()))+sc(B,'ModuleScript','BusData',b,''.join(sc(B,'ModuleScript',n,v) for n,v in k.items()))
    def scripts(s,rd):
        sc=lambda c,n,f:rail.script(s.bus,c,n,rd(f))
        return sc('Script','RailServer','server/RailServer.server.lua')+sc('Script','BusServer','server/BusServer.server.lua'),sc('LocalScript','Trains','client/Trains.client.lua')+sc('LocalScript','Bus','client/Bus.client.lua')

# ---- parts that each player's computer builds near the player, from a list, instead of parts in the place
CELL=250
KEEP={'Platform','Hall floor','Stairs','Escalator','Skywalk','Walkway','Bridge deck','Station ramp','Stop pavement','Skybridge deck'}  # floors to stand on: they must be there before the player
_IT=re.compile(r'<Item class="(Part|WedgePart)" referent="[^"]*"><Properties><string name="Name">([^<]*)</string>.*?</Properties>',re.S)
_N=re.compile(r'<(?:X|Y|Z|R\d\d)>([^<]*)<')
class Scenery:
    def __init__(s): s.cells=collections.defaultdict(lambda:([],[]));s.looks={};s.count=collections.Counter()
    def take(s,folder,items):
        """Moves what can be drawn later out of a folder; returns what stays a real part."""
        stay=[]
        for t in items:
            m=_IT.match(t);name=m[2]
            if '<Item' in t[5:] or m[1]=='Part' and name in KEEP or name in('Ground','Bridge'): stay.append(t);continue
            v=[float(q) for q in _N.findall(t)];X,Y,Z=v[:3];R=np.array(v[3:12]).reshape(3,3);size=v[12:15];g=lambda k,d='':(re.search(rf'name="{k}">([^<]*)<',t) or (0,d))[1]
            if max(size)>400: stay.append(t);continue
            shape='W' if m[1]=='WedgePart' else {'0':'S','2':'C'}.get(g('shape','1'),'B');big=max(size)>=11 and sorted(size)[1]>=1.5 or max(size)>40
            look=(shape,int(g('Color3uint8'))&0xffffff,g('Material'),float(g('Transparency','0')),g('CanCollide')=='true',g('CastShadow','true')=='true');k=s.looks.setdefault(look,len(s.looks)+1)
            f=lambda v,n=2:(f'{v:.{n}f}'.rstrip('0').rstrip('.') or '0').replace('-0','0') if abs(v)<.5*10**-n else f'{v:.{n}f}'.rstrip('0').rstrip('.')
            r=[f(math.atan2(R[0,2],R[2,2]),5)]
            if abs(R[1,2])>.99999: r=[f(math.atan2(-R[2,0],R[0,0]),5),f(-math.copysign(math.pi/2,R[1,2]),5),'0']
            elif max(abs(R[1,0]),abs(R[1,2]))>1e-4: r=[f(math.atan2(R[0,2],R[2,2]),5),f(math.asin(max(-1,min(1,-R[1,2]))),5),f(math.atan2(R[1,0],R[1,1]),5)]  # turned as CFrame.fromOrientation does: Y, then X, then Z
            s.cells[math.floor(X/CELL),math.floor(Z/CELL)][0 if big else 1].append(' '.join([str(k),*map(f,(X,Y,Z)),*map(f,size),*r]));s.count[name]+=1
        return stay
    def modules(s,script):
        looks='{\n'+''.join(f'\t{{ "{a}", {b}, {c}, {d:g}, {str(e).lower()}, {str(h).lower()} }},\n' for a,b,c,d,e,h in s.looks)+'}';o=[];cur='';n=0
        for (i,j),(a,b) in sorted(s.cells.items()):
            for lv,v in((1,a),(2,b)):
                for k in range(0,len(v),2500):
                    t=f'["{i},{j}/{lv}{"+"*(k//2500)}"] = [[\n'+'\n'.join(v[k:k+2500])+'\n]],\n'
                    if len(cur)+len(t)>180000: o.append(cur);cur=''
                    cur+=t
        o.append(cur);s.size=sum(map(len,o))
        return script('ModuleScript','Scenery',f'-- Made by map/builder/world.py\nlocal cells = {{}}\nfor i = 1, {len(o)} do\n\tfor name, text in pairs(require(script:WaitForChild("Part" .. i))) do cells[name] = text end\nend\nreturn {{ Cell = {CELL}, Looks = {looks}, Cells = cells }}\n',''.join(script('ModuleScript',f'Part{i+1}','return {\n'+t+'}\n') for i,t in enumerate(o)))
