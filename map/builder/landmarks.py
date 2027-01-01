"""Landmarks along the rides: the clock tower, the monument, gates, malls, campuses, hospitals and petrol stations.
Positions and outlines come from the open map data; shapes and colours follow open street photos (KartaView, mostly 2020)
or our own notes in words from looking at the places (nothing copied or traced). Names are plain text signs, no logos are copied."""
import json,math,os,re
import shapely
from shapely.geometry import LineString,Point,Polygon
from shapely.ops import nearest_points
SPM=1/.28
SMOOTH,CONC,BRICK,GLASSM,GRASS,MARBLE,METAL=272,816,848,1568,1280,784,1088
FLAT=((0,1,0),(-1,0,0),(0,0,1))
WHITE,CREAM,DARK,GLASS=(238,238,234),(228,220,200),(52,50,50),(58,84,108)
hexc=lambda c:c if isinstance(c,str) else '%02x%02x%02x'%c
class Kit:
    """Builds in metres in front of a facade or around a middle point: r to the right, u up from the ground, o towards the viewer."""
    def __init__(s,W,x,y,nx,ny):
        n=math.hypot(nx,ny);s.W,s.x,s.y,s.n=W,x,y,(nx/n,ny/n);s.t=(-ny/n,nx/n)
    def at(s,r,o): return s.x+s.t[0]*r+s.n[0]*o,s.y+s.t[1]*r+s.n[1]*o
    def turned(s,deg,r=0,o=0):
        a=math.radians(deg);x,y=s.at(r,o);nx,ny=s.n;return Kit(s.W,x,y,nx*math.cos(a)-ny*math.sin(a),nx*math.sin(a)+ny*math.cos(a)).same(s)
    def same(s,o): s.base=o.anchor();return s
    base=None
    def anchor(s): return s.base or (s.x,s.y)
    def _p(s,name,x,y,u,a,b,c,rot,col,mat,solid,shape,cls='Part'):
        s.W.parts.append((name,x*SPM,u*SPM,-y*SPM,a*SPM,b*SPM,c*SPM,rot,col,mat,solid,shape,cls,'',s.anchor()))
    def rot(s): c,d=s.t[0],-s.t[1];return ((c,0,-d),(0,1,0),(d,0,c))
    def box(s,name,r,u,o,w,h,d,col,mat=SMOOTH,solid=True,tilt=0):
        # u is the underside; tilt turns the box in the plane of the facade, in degrees
        x,y=s.at(r,o);R=s.rot()
        if tilt: a=math.radians(tilt);c_,s_=math.cos(a),math.sin(a);R=tuple((q[0]*c_+q[1]*s_,-q[0]*s_+q[1]*c_,q[2]) for q in R)
        s._p(name,x,y,u+h/2,w,h,d,R,col,mat,solid,1)
    def pillar(s,name,r,u,o,h,dia,col,mat=SMOOTH,solid=True): x,y=s.at(r,o);s._p(name,x,y,u+h/2,h,dia,dia,FLAT,col,mat,solid,2)
    def ball(s,name,r,u,o,dia,col,mat=SMOOTH): x,y=s.at(r,o);s._p(name,x,y,u,dia,dia,dia,((1,0,0),(0,1,0),(0,0,1)),col,mat,False,0)
    def disc(s,name,r,u,o,dia,thick,col,mat=SMOOTH):  # a round plate that faces the viewer; u is its middle
        x,y=s.at(r,o);nx,nz=s.n[0],-s.n[1];s._p(name,x,y,u,thick,dia,dia,((nx,0,-nz),(0,1,0),(nz,0,nx)),col,mat,False,2)
    def sign(s,r,u,o,w,h,text,ink=(255,255,255),back='none',far=True):
        x,y=s.at(r,o);s.W.street.put(far,'S',x,y,s.W.high(*s.anchor())+u,s.W.turn(*s.n),w,h,hexc(back),hexc(ink),text=text)
    def arch(s,name,r,u,o,span,d,ring,col,mat,n=7):  # half ring of blocks over an opening of this span
        R=span/2+ring/2
        for k in range(n):
            a=math.pi*(k+.5)/n;s.box(name,r+math.cos(a)*R,u+math.sin(a)*R-ring/2,o,math.pi*R/n*1.12,ring,d,col,mat,True,math.degrees(a)-90)
DRAWN=set()  # names of wall details without collision; world.py puts them in the lists that are drawn near the player
class World:
    def __init__(w,street,turn,high,paved,placed,roads,rides):
        w.street,w.turn,w.paved,w.placed,w.roads,w.rides=street,turn,paved,placed,roads,rides;w.high=lambda x,y:float(high(x,y)[0])
        w.parts=[];w.keepout=[];w.views=[];w.clear=[];w.colour={};w.gone=[];w.notes=[];w.own=[];w.louvred=[]
        w.boxes=[(shapely.affinity.translate(shapely.affinity.rotate(shapely.box(-p[2]/2,-p[3]/2,p[2]/2,p[3]/2),p[4],origin=(0,0),use_radians=True),p[0],p[1]),p) for p in placed]
    def road(w,x,y): return min((nearest_points(l,Point(x,y))[0] for l in w.rides),key=lambda p:p.distance(Point(x,y)))
    def view(w,x,y,back=(100,70,45,20)):
        # keeps trees out of the line between the riders who come closer and a name
        r=min(w.rides,key=lambda q:q.distance(Point(x,y)));s=r.project(Point(x,y));q=[(p.x,p.y) for p in(r.interpolate(max(s-b,0)) for b in back)]
        w.views.append(shapely.convex_hull(shapely.multipoints(q+[(x,y)])).buffer(7))
    _tree=None
    def sights(w,spots,far=170,eye=2.4):
        """For every spot (x, y, normal, height, own block): which points of the rides see it, and how large it looks there."""
        if w._tree is None:
            w._tree=shapely.STRtree([g for g,_ in w.boxes]);w._eyes=[]
            for r in w.rides:
                for s in range(20,int(r.length),12): a,b=r.interpolate(s),r.interpolate(s+6);L=a.distance(b) or 1;w._eyes.append((a.x,a.y,(b.x-a.x)/L,(b.y-a.y)/L))
            w._eyetree=shapely.STRtree([Point(e[:2]) for e in w._eyes])
        rays=[];keys=[]
        for i,(x,y,n,h,own) in enumerate(spots):
            for j in w._eyetree.query(Point(x,y),predicate='dwithin',distance=far):
                ex,ey,ux,uy=w._eyes[j];dx,dy=x-ex,y-ey;D=math.hypot(dx,dy)
                if D<14 or (dx*ux+dy*uy)/D<.6 or -(dx*n[0]+dy*n[1])/D<.3: continue
                rays.append(LineString([(ex,ey),(x,y)]));keys.append((i,int(j),D,-(dx*n[0]+dy*n[1])/D))
        hidden=set()
        if rays:
            for a,b in zip(*w._tree.query(rays,predicate='intersects')):
                g,p=w.boxes[b];i,j,D,_=keys[a];h,own=spots[i][3:]
                if g is own or a in hidden: continue
                t=g.distance(Point(w._eyes[j][:2]))/D  # the nearest point of the block on this line of sight
                if p[5]>eye+(h-eye)*t+.3: hidden.add(a)
        out=[{} for _ in spots]
        for a,(i,j,D,c) in enumerate(keys):
            if a not in hidden: out[i][j]=c/D
        return out
    def near(w,x,y,d=120): return any(l.distance(Point(x,y))<d for l in w.rides)
    def front(w,blocks,view):
        # the long side of the nearest block that looks at the viewer: a kit on its middle, its length and the height of the block
        best=None
        for g,p in blocks:
            for k in range(4):
                a=p[4]+k*math.pi/2;l,d=(p[3],p[2]) if k%2==0 else (p[2],p[3]);n=(math.cos(a),math.sin(a));m=(p[0]+n[0]*d/2,p[1]+n[1]*d/2)
                v=(view[0]-m[0],view[1]-m[1]);D=math.hypot(*v) or 1;c=(v[0]*n[0]+v[1]*n[1])/D
                if c<.25 or l<4: continue
                q=l**.7*c/(D+15)
                if best is None or q>best[0]: best=(q,m,n,l,p[5],(p[0],p[1]))
        if not best: return None
        k=Kit(w,*best[1],*best[2]);k.base=best[5];return k,best[3],best[4]
    def spot(w,x,y,r,blocks=(),room=0,eyes=()):  # the nearest place where something of this size stands clear of the roads, this far from these buildings and in sight of one of these points
        for d in range(0,30):
            for a in range(0,360,20):
                p=Point(x+d*math.cos(math.radians(a)),y+d*math.sin(math.radians(a)))
                if not w.paved.intersects(p.buffer(r)) and all(g.distance(p)>room for g in blocks) and (not eyes or any(not any(g.intersects(LineString([e,p])) for g in blocks) for e in eyes)): return p.x,p.y
        return x,y
def clock_tower(w,x,y):
    v=w.road(x,y);k=Kit(w,x,y,v.x-x,v.y-y);RED,TRIM=(134,58,44),(226,214,192);B=9.4
    k.pillar('Clock tower lawn',0,-.6,0,.9,24,(96,128,72),GRASS);k.box('Clock tower step',0,0,0,B+2.4,.7,B+2.4,TRIM,CONC)
    for sr in(-1,1):
        for so in(-1,1): k.box('Clock tower leg',sr*(B/2-1.2),.7,so*(B/2-1.2),2.4,8.3,2.4,RED,BRICK);k.box('Clock tower capital',sr*(B/2-1.2),6.1,so*(B/2-1.2),2.7,.45,2.7,TRIM,CONC,False)
    k.box('Clock tower',0,9,0,B,8.6,B,RED,BRICK);k.box('Clock tower cornice',0,17.4,0,B+.9,.6,B+.9,TRIM,CONC);k.box('Clock tower top',0,18,0,B,2.9,B,RED,BRICK);k.box('Clock tower cap',0,20.9,0,B+.3,.25,B+.3,TRIM,CONC)
    for q in range(4):
        f=k.turned(90*q);o=B/2
        f.box('Clock tower arch',0,8.6,o-1.2,4.7,.5,2.3,RED,BRICK)
        f.arch('Clock tower arch trim',0,6.4,o+.02,4.2,.25,.4,TRIM,CONC)
        f.box('Clock frame',0,12.1,o,3.9,4.4,.2,TRIM,CONC,False);f.box('Clock back',0,12.35,o+.05,3.4,3.9,.2,(40,38,38),SMOOTH,False)
        f.disc('Clock face',0,14.3,o+.2,3,.12,(246,244,236))
        for deg,l in((55,.85),(210,1.25)):  # ten past seven
            a=math.radians(deg);f.box('Clock hand',math.sin(a)*l/2,14.3+math.cos(a)*l/2-l/2,o+.3,.12,l,.06,DARK,SMOOTH,False,-deg)
        for sr in(-1,1):
            for j in range(2): f.box('Clock tower panel',sr*(2.6+j*.95),12.2,o,.6,4.1,.16,TRIM,CONC,False);f.box('Clock tower panel',sr*(2.6+j*.95),12.45,o+.03,.3,3.6,.16,(120,50,40),SMOOTH,False)
        f.sign(0,19.45,o+.1,8.4,2.2,'Alam Sutera',(240,232,214))
    w.keepout.append(Point(x,y).buffer(13));w.view(x,y,(130,100,70,40,15))
def sutera_gate(w,x,y):
    x,y=w.spot(x,y,2.6);v=(2466,-548) if False else None;k=Kit(w,x,y,w.tower[0]-x,w.tower[1]-y);W_=(240,240,236)
    for sr in(-1,1):
        k.box('Gate pillar',sr*4.2,0,0,2.3,10.2,2.3,W_,CONC);k.box('Gate pillar cap',sr*4.2,9.1,0,2.8,.4,2.8,W_,CONC);k.box('Gate pillar cap',sr*4.2,10.2,0,2.7,.5,2.7,W_,CONC);k.box('Gate side',sr*2.45,0,0,1.2,5.4,1.4,(226,226,220),CONC)
    k.box('Gate beam',0,7.4,0,6.1,2,1.4,(226,226,220),CONC);k.arch('Gate arch',0,5.2,0,3.7,1.4,.8,W_,CONC)
    for so in(1,-1): (k if so>0 else k.turned(180)).sign(0,8.9,.8,5.6,1.2,'Alam Sutera',(0,140,140))
    w.keepout.append(Point(x,y).buffer(7));w.view(x,y,(80,50,25))
def monument(w,x,y):
    k=Kit(w,x,y,1,0);SHAFT,BASE=(226,214,178),(96,84,74)
    k.pillar('Monument lawn',0,-.6,0,.8,30,(104,138,74),GRASS)
    for r,u,h in((13,.2,.6),(10,.8,.6),(7.4,1.4,.7)): k.pillar('Monument step',0,u,0,h,r,BASE,CONC)
    k.pillar('Monument foot',0,2.1,0,2.6,4.6,SHAFT,CONC);k.pillar('Monument ring',0,4.7,0,.4,5,(206,190,150),CONC)
    k.pillar('Monument',0,5.1,0,13.2,2.7,SHAFT,CONC)
    for u in(7.5,14.8): k.pillar('Monument ring',0,u,0,.3,3,(206,190,150),CONC)
    k.pillar('Monument band',0,18.3,0,.9,3.3,(150,44,36));k.pillar('Monument capital',0,19.2,0,.7,3.9,(206,190,150),CONC)
    for q in range(8):  # leaves of the crown, leaning outwards
        f=k.turned(45*q);f.box('Monument leaf',0,19.8,1.5,1.4,2,.7,(92,40,34) if q%2 else (84,84,46),SMOOTH,False)
    k.ball('Monument top',0,21.2,0,2.6,(92,40,34));w.keepout.append(Point(x,y).buffer(15));w.view(x,y)
BRANDS={'pertamina':((206,32,40),(0,92,170),'PERTAMUANI',['Pertalite','Pertamax','Pertamax Turbo','Dexlite']),'shell':((250,205,20),(214,30,36),'Shell',['Super','V-Power','V-Power Diesel']),'bp':((0,130,62),(250,220,40),'bp',['BP 90','BP 92','BP Ultimate'])}
def station(w,x,y,brand,name,roof=None):
    """A petrol station: raised canopy on columns, pumps, a price board at the road and a small shop behind."""
    col,col2,text,fuels=BRANDS[brand];v=w.road(x,y)
    if roof:
        x,y,l1,l2,a=roof;q=max(range(4),key=lambda q:math.cos(a+q*math.pi/2)*(v.x-x)+math.sin(a+q*math.pi/2)*(v.y-y));n=(math.cos(a+q*math.pi/2),math.sin(a+q*math.pi/2));L,D=(l1,l2) if q%2 else (l2,l1)
    else:
        L,D=17,10;d=math.hypot(v.x-x,v.y-y) or 1;n=((v.x-x)/d,(v.y-y)/d);x,y=w.spot(x,y,7)
        site=Point(x,y).buffer(9)
        for g,p in w.boxes:
            if g.intersects(site) and p[2]*p[3]<220: w.gone.append(id(p))
        if any(g.intersects(site) and p[2]*p[3]>=220 for g,p in w.boxes): return totem(w,x,y,n,brand,name)
    k=Kit(w,x,y,*n);H=5.2;NAVY=(24,40,78)
    k.box('Forecourt',0,-.4,0,L+7,.55,D+7,(176,176,172),CONC)
    k.box('Canopy',0,H,0,L,.9,D,WHITE,SMOOTH,False)
    for sr,so,W_,D_ in((0,D/2,L+.3,.3),(0,-D/2,L+.3,.3),(L/2,0,.3,D+.3),(-L/2,0,.3,D+.3)):
        k.box('Canopy edge',sr,H-.05,so,W_,.75,D_,col,SMOOTH,False);k.box('Canopy edge',sr,H+.7,so,W_+.06,.28,D_+.06,col2 if brand!='pertamina' else WHITE,SMOOTH,False)
    m=max(2,round(L/9))
    for i in range(m):
        r=(i-(m-1)/2)*L/m
        rows=max(1,round(D/11))
        for so in[(j-(rows-1)/2)*D/rows for j in range(rows)]:
            k.box('Canopy column',r,.1,so,.5,H,.5,WHITE);k.box('Pump island',r,.1,so,3.6,.22,1.1,(236,200,60) if brand=='pertamina' else (210,210,206),CONC)
            for sr in(-1.1,1.1): k.box('Fuel pump',r+sr,.3,so,.8,1.7,.55,col)
    inkc=(255,255,255) if brand!='shell' else (214,30,36)
    for f_,l_,o_ in((k,L,D/2),(k.turned(90),D,L/2),(k.turned(-90),D,L/2)): f_.box('Station name',0,H-.1,o_+.1,min(l_*.75,15),2.3,.35,col,SMOOTH,False);f_.sign(0,H+1.05,o_+.36,min(l_*.72,14.4),2.1,text,inkc)
    w.view(*k.at(0,D/2))
    if not roof or D>13:
        o=-D/2-4.2
        if not w.paved.intersects(Point(k.at(0,o)).buffer(4)): k.box('Station shop',0,-.3,o,min(L*.6,14),3.9,4.5,WHITE);k.box('Station shop band',0,2.8,o,min(L*.6,14)+.2,.7,4.7,col2 if brand!='bp' else col,SMOOTH,False);k.box('Station shop window',0,.2,o+2.25,min(L*.6,14)*.8,2.4,.1,GLASS,SMOOTH,False)
    w.keepout.append(Polygon([k.at(a,b) for a,b in((-L/2-4,-D/2-5),(L/2+4,-D/2-5),(L/2+4,D/2+5),(-L/2-4,D/2+5))]))
    totem(w,*k.at(L/2+2.5,D/2+3),n,brand,name)
def totem(w,x,y,n,brand,name):
    o=min(w.rides,key=lambda q:q.distance(Point(x,y)));m=o.project(Point(x,y));eyes=[(q.x,q.y) for q in(o.interpolate(max(m-b,0)) for b in(30,45))]
    x,y=w.spot(x,y,1,[g for g,p in w.boxes if id(p) not in w.gone and g.distance(Point(x,y))<70],2,eyes);col,col2,text,fuels=BRANDS[brand];v=w.road(x,y);d=l=None
    # across the road, so riders read it as they come
    r=min(w.rides,key=lambda q:q.distance(Point(x,y)));s=r.project(Point(x,y));a,b=r.interpolate(max(s-5,0)),r.interpolate(s+5);k=Kit(w,x,y,a.x-b.x,a.y-b.y)
    k.box('Price board',0,-.3,0,3.4,8.4,.6,col);k.box('Price board band',0,5.2,0,3.46,.35,.66,col2,SMOOTH,False);k.box('Price board panel',0,1.1,0,3,3.9,.68,(24,30,52) if brand!='shell' else WHITE,SMOOTH,False)
    for q in(0,180):
        f=k.turned(q);f.sign(0,6.8,.4,3.2,1.6,text,(255,255,255) if brand!='shell' else (214,30,36))
        for i,t in enumerate(fuels): f.sign(0,4.4-i*.92,.4,2.7,.7,t,(255,255,255) if brand!='shell' else (30,30,30),far=False)
    w.keepout.append(Point(x,y).buffer(2.5));w.view(x,y,(80,50,25))
def dress(w,x,y,name,wall,glass=None,ink=(255,255,255),view=None,extra=None,mat=816,top=None,size=42,text=None,back='none',end=False,reach=3,least=0,blocks=None,drop=None):
    """Colours the real footprint around this point and puts the name on the side the rider sees."""
    own=blocks or w.shape(x,y) or [p for g,p in w.boxes if g.contains(Point(x,y))][:1];B=[t for t in w.boxes if own and t[1] in own]
    if not B: w.notes.append(name+' has no building in the map data');return
    for g,p in B: w.colour[(p[0],p[1])]=(wall,mat,glass)
    w.own.append(B)
    if extra: w.street.finished.update((p[0],p[1]) for _,p in B)
    v=view or (lambda q:(q.x,q.y))(w.road(x,y));f=w.front(B,v)
    if not f: w.notes.append(name+' has no side towards the road');return
    k,L,h=f;top=top or drop and h-drop;W_=min(L*.85,size,h*2.6);tall=min(6.5,max(1.5,W_/6.5))
    if text is not False and view: k.sign(0,(top or h-.6-tall/2),.7,min(W_,max(6,len(text or name)*tall*.72)),tall,text or name,ink,back);w.view(*k.at(0,1))
    elif text is not False:
        # on the walls where riders can really read it: the best one, and a second one for the stretch that cannot see the first
        S=[]
        for g,p in sorted(B,key=lambda t:min(r.distance(t[0]) for r in w.rides)-t[1][5])[:10]:
            for i in range(4):
                a=p[4]+i*math.pi/2;l,d=(p[3],p[2]) if i%2==0 else (p[2],p[3]);H=p[5];wide=min(l*.85,size,H*2.6);high=min(6.5,max(1.5,wide/6.5));wide=min(wide,max(6,len(text or name)*high*.72))
                if l<4: continue
                q=Kit(w,p[0]+math.cos(a)*d/2,p[1]+math.sin(a)*d/2,math.cos(a),math.sin(a));q.base=(p[0],p[1]);o=max((l-wide)/2-.4,0)
                for r in({0,o,-o} if o>3 else {0}): S.append((q,r,wide,high,H,g))
        V=[w.sights([(*s[0].at(s[1]+e*s[2]*.45,1),s[0].n,s[4]-.6-s[3]/2,s[5]) for s in S]) for e in(-1,0,1)]  # both ends and the middle
        seen=[{j:c*s[2]*(1 if j in l and j in r else .25) for j,c in m.items()} for s,l,m,r in zip(S,*V)];got={}
        for _ in(0,1):
            # not a second time over or right beside the first one
            if got: seen=[{} if q.n[0]*s_[0].n[0]+q.n[1]*s_[0].n[1]>.9 and math.dist(q.at(r,0),s_[0].at(s_[1],0))<(wide+s_[2])/2+4 else m for m,s_ in zip(seen,S)]
            i=max(range(len(S)),key=lambda i:sum(max(c-got.get(j,0),0) for j,c in seen[i].items()));gain=sum(max(c-got.get(j,0),0) for j,c in seen[i].items())
            if gain<max(.12,.3*sum(got.values())): break
            q,r,wide,high,H,_g=S[i];q.sign(r,(top or H-.6-high/2),.7,wide,high,text or name,ink,back)
            for j in sorted(seen[i],key=lambda j:-seen[i][j])[:6:2]: w.views.append(LineString([w._eyes[j][:2],q.at(r,1)]).buffer(6))
            for j,c in seen[i].items(): got[j]=max(got.get(j,0),c)
        if not got: w.notes.append('no ride sees the name '+(text or name))
    n0=len(w.parts)
    if extra: extra(k,L,h)
    also=ALSO.get(name)
    DRAWN.update(p[0] for p in w.parts[n0:] if not p[10])
    if view or not also: return
    for spot,look in also:
        p=Point(w.wanted(*spot));f=w.front(B,(p.x,p.y))
        if text is False or not f or math.hypot(f[0].x-k.x,f[0].y-k.y)<=12: continue
        W_=min(f[1]*.85,size,h*2.6);tall=min(6.5,max(1.5,W_/6.5));W_=min(W_,max(6,len(text or name)*tall*.72));f[0].sign(0,(top or f[2]-.6-tall/2),.7,W_,tall,text or name,ink,back);w.views.append(shapely.LineString([(p.x,p.y),f[0].at(0,1)]).buffer(6));look(*f)
    DRAWN.update(p[0] for p in w.parts[n0:] if not p[10])
def sides(w,k,far=230,least=6):
    """Every free outer side of the building around k that looks at a ride: a kit on its middle, its length and its height.
    A landmark is made of blocks; where one block covers part of a wall, only the free part counts."""
    own=next((B for B in w.own if any((p[0],p[1])==k.anchor() for _,p in B)),[]);eyes=[(q.x,q.y) for r in w.rides for q in(r.interpolate(s) for s in range(0,int(r.length),15)) if math.dist((q.x,q.y),(k.x,k.y))<far+150];out=[]
    for g,p in own:
        rest=shapely.union_all([o for o,_ in own if o is not g]);shapely.prepare(rest)
        for i in range(4):
            a=p[4]+i*math.pi/2;l,d=(p[3],p[2]) if i%2==0 else (p[2],p[3]);q=Kit(w,p[0]+math.cos(a)*d/2,p[1]+math.sin(a)*d/2,math.cos(a),math.sin(a));q.base=(p[0],p[1]);n=max(1,round(l/2));run=[]
            for j in range(n+1):
                r=(j+.5)*l/n-l/2
                if j<n and not rest.intersects(Point(q.at(r,1.5))): run.append(r);continue
                if run:
                    m,L=(run[0]+run[-1])/2,run[-1]-run[0]+l/n;f=q.turned(0,m);x,y=f.x,f.y
                    if L>=least and any(math.dist(e,(x,y))<far and (e[0]-x)*f.n[0]+(e[1]-y)*f.n[1]>.2*math.dist(e,(x,y)) for e in eyes): out.append((f,L,p[5]))
                run=[]
    return out
def corner(w,k):  # the outer corner of the building nearest to a ride, and how far it is
    own=next(B for B in w.own if any((p[0],p[1])==k.anchor() for _,p in B));u=shapely.union_all([g.buffer(.3) for g,_ in own]).convex_hull
    return u,min(((min(r.distance(Point(c)) for r in w.rides),c) for c in u.exterior.coords),key=lambda q:q[0])
def mall_sms(k,L,h):
    # the side along the ride is the white car park with louvres and a ramp
    W_=min(L,150);n=int(W_//9);rows=max(2,int((h-9)//4.4))
    for i in range(n):
        for u in range(rows): k.box('Louvres',(i-(n-1)/2)*9,3+u*4.4,.05,7,2.4,.3,(104,84,70),SMOOTH,False)
    k.box('Ramp',0,2.2,2.4,W_*.6,1.1,4,WHITE,CONC,True,5);k.W.louvred.append((k,W_))
def mall_sms_walls(k):
    # the other walls, drawn once, after both walls with louvres: cream bands, a line of glass and a dark ground floor
    def louvred(f,l): return any(f.n[0]*q.n[0]+f.n[1]*q.n[1]>.9 and abs((f.x-q.x)*q.n[0]+(f.y-q.y)*q.n[1])<1 and abs((f.x-q.x)*q.t[0]+(f.y-q.y)*q.t[1])<(l+W_)/2 for q,W_ in k.W.louvred)
    for f,l,H in sides(k.W,k,least=12):
        if louvred(f,l): continue
        if f.n[0]<-.6:  # the west side is an open car park: cream-yellow bands with dark gaps, white posts, an orange stair tower
            m=max(2,int(H//4.2));s_=(H-1)/m
            for u in range(m): f.box('Parking gap',0,u*s_+1.3,.05,l,s_-1.3,.2,(50,48,46),SMOOTH,False);f.box('Parking wall',0,u*s_+(.2 if u else 0),.15,l+.3,1.3,.5,(232,206,146),SMOOTH,False)
            for i in range(int(l//12)+1): f.box('Parking post',(i-int(l//12)/2)*12*.97,0,.2,.6,H-1,.6,WHITE,SMOOTH,False)
            if l>25: f.box('Stair tower',l*.3,0,.4,6,H-7.5,1.6,(206,130,76),SMOOTH,False)
            continue
        f.box('Mall ground floor',0,0,.05,l,3.4,.3,(70,72,76),SMOOTH,False);f.box('Mall glass band',0,H*.42,.05,l*.9,H*.16,.3,(74,104,128),SMOOTH,False)
        for u in(.3,.66): f.box('Mall band',0,H*u,.1,l+.3,1.1,.5,(206,196,176),SMOOTH,False)
        f.box('Mall edge',0,H-1.4,.15,l+.4,1.5,.6,(214,72,34),SMOOTH,False)
ORANGE,TEAL_=(236,122,32),(0,140,150)
def mall_sms_entrance(k,L,h):
    # dark glass that bows out between higher orange-red slabs, and a tan tent roof on white columns that branch
    mall_sms_walls(k);W_=min(L*.9,46);FLAME=(214,72,34);n=5;w_=(W_-7)/n
    for i in range(n): k.box('Mall glass',(i-(n-1)/2)*w_,0,.3+1.6*math.cos((i-(n-1)/2)*.75),w_*1.06,h-7,.5,(40,50,60),SMOOTH,False)
    for i in(-1,1): k.box('Mall slab',i*(W_/2-1.2),0,1,3.4,h+2.5,3,FLAME,SMOOTH,False)
    k.box('Mall slab',0,h-7,.35,W_-5,7,.6,FLAME,SMOOTH,False);k.box('Drop-off',0,-.1,4.5,W_*.9,.35,8,(190,44,36),SMOOTH,False)
    for i in(-1,1):
        c=i*W_*.2;k.pillar('Tent column',c,0,5.4,5.6,.45,WHITE,METAL,False)
        for e in(-1,1): k.box('Tent roof',c+e*W_*.095,6.2,5.2,W_*.2,.25,6,(206,178,136),SMOOTH,False,-e*24);k.box('Tent branch',c+e*1.1,5,5.4,.25,2.6,.25,WHITE,METAL,False,-e*42)
def triangle(k,name,r,u,o,w,h,d,col,flip):
    # half of a rectangle in the plane of the facade, cut from corner to corner
    a,b=k.t[0],-k.t[1];f=-1 if flip else 1;x,y=k.at(r,o);k._p(name,x,y,u+h/2,d,h,w,((-b*f,0,-a*f),(0,1,0),(a*f,0,-b*f)),col,SMOOTH,False,1,'WedgePart')
GOLD=[(206,164,88),(190,146,72),(216,178,106),(198,156,84)]
def mall_alsut(k,L,h):
    # since the renovation: a long gold-ochre wall in broad bands with dark grooves, a high round drum at the end, dark glass at the foot, tan tents over the gates
    w=k.W
    for f,l,H in sides(w,k):
        f.box('Mall ground floor',0,0,.1,l,3.6,.4,(46,46,50),SMOOTH,False);b=(H-4.2)/4
        for i,c in enumerate(GOLD): f.box('Gold band',0,4.2+i*b,.25+.09*(i%2),l+.5,b-.35,.5+.18*(i%2),c,SMOOTH,False)
        f.box('Mall glass band',0,4.2+b*.35,.55,l*.7,b*.4,.3,(66,86,104),SMOOTH,False);n=int(l//14)
        for i in range(n): f.box('Mall column',(i-(n-1)/2)*14,0,.6,.7,3.7,.7,WHITE,CONC,False)
    u,(_,c)=corner(w,k);m=u.centroid;D=math.dist(c,(m.x,m.y));x,y=c[0]+(m.x-c[0])*13/D,c[1]+(m.y-c[1])*13/D;v=w.road(x,y);d=Kit(w,x,y,v.x-x,v.y-y).same(k)
    d.pillar('Drum',0,0,0,h+4,26,(202,160,86),SMOOTH);d.pillar('Drum foot',0,0,0,4,26.4,(46,46,50),SMOOTH,False);d.pillar('Drum edge',0,h+3.4,0,.8,26.8,(222,188,120),SMOOTH,False)
    for i in range(1,5): d.pillar('Drum groove',0,4+i*h/5,0,.22,26.25,(120,88,44),SMOOTH,False)
    for a in range(-80,81,20): q=d.turned(a);q.box('Drum groove',0,4,13.02,.2,h-.6,.16,(120,88,44),SMOOTH,False)
    d.sign(0,h-1.5,13.6,15,2.6,'MALL @ ALAM SUTERA',WHITE,(112,48,30));d.box('Mall entrance',0,0,13.3,9,4.6,1,(30,32,36),SMOOTH,False)
    w.views.append(LineString([(v.x,v.y),d.at(0,14)]).buffer(7))
    for i in(-1,1):
        x_,y_=d.at(i*8,21)
        if w.paved.intersects(Point(x_,y_).buffer(4)): continue
        q=Kit(w,x_,y_,*d.n).same(k);q.pillar('Tent column',0,0,0,4.6,.35,WHITE,METAL,False)
        for e in(-1,1): q.box('Tent roof',e*1.9,4.7,0,4.2,.2,5,(214,186,142),SMOOTH,False,-e*22);q.box('Tent branch',e*.7,3.5,0,.2,2,.2,WHITE,METAL,False,-e*40)
def binus_alsut(k,L,h,D=31.1):
    # a slim grey tower with a stepped top, the high part on the left; at its foot parking floors with plants and a white block with dark slots
    for u in range(4): k.box('Parking band',0,1.8+u*3.4,-D/2,L+1,1.1,D+1,(150,146,142),CONC,False);k.box('Parking plants',0,2.9+u*3.4,-D/2,L+1.3,.55,D+1.3,(74,122,58),GRASS,False)
    k.box('White block',L*.27,0,1.4,L*.4,15,3.4,WHITE,CONC)
    for i in range(7): k.box('Slot',L*.27+((i*5)%7-3)*L*.052,2+(i*3)%8,3.15,.9+(i%3)*.5,2+(i%2)*2.6,.1,(44,50,58),SMOOTH,False)
    a,b,t=L*.5,D*.72,13;c=k.turned(0,-L*.2,-D/2);c.box('Tower top',0,h,0,a,t,b,(162,168,174),SMOOTH);k.box('Tower step',L*.24,h,-D/2,L*.34,4.5,D*.6,(182,186,190),SMOOTH)
    for q,l,d in((0,a,b),(90,b,a),(180,a,b),(270,b,a)): f=c.turned(q);f.sign(0,h+t-3.2,d/2+.15,l*.86,4.4,'BINUS',(244,246,248),(98,104,112));f.box('Tower glass',0,h+.8,d/2,l*.8,t-7.4,.2,(74,96,116),SMOOTH,False)
    for q,l,d in((0,L,D),(90,D,L),(180,L,D),(270,D,L)):  # pale edges and one wide strip run up the tower
        f=k.turned(q,0,-D/2)
        for r in(-l/2+.9,-l*.12,l/2-.9): f.box('Tower strip',r,16,d/2,1.6,h-16,.5,(206,208,210),SMOOTH,False)
    k.box('Campus entrance',-L*.2,0,3,min(L*.4,16),.35,6,WHITE,CONC);k.box('Campus entrance roof',-L*.2,5,3,min(L*.4,16),.5,6.5,(240,130,40),SMOOTH)
def binus_anggrek(k,L,h,D=19.8):
    # dark grey panels, a wide orange-red band with the name, an orange frame around the glass below it, a paler stepped top
    RED_=(226,92,34);k.box('Orange band',0,h-10.2,-D/2,L+.9,4.6,D+.9,RED_,SMOOTH,False);g=min(L*.5,16)
    k.box('Campus glass',0,1,.1,g,h-13,.4,(70,92,112),SMOOTH,False);k.box('Orange frame',0,h-12.6,.4,g+1.6,.9,1.2,RED_,SMOOTH,False)
    for i in(-1,1): k.box('Orange frame',i*(g/2+.4),0,.4,.9,h-12,1.2,RED_,SMOOTH,False);k.box('Dark panel',i*L*.39,0,.15,L*.16,h-10.4,.4,(78,82,88),CONC,False)
    for u in(h-4.6,h-2.4): k.box('Campus window',0,u,-D/2,L*.86,1,D+.3,(60,68,78),SMOOTH,False)
    k.box('Stepped top',-L*.12,h,-D/2,L*.6,2.8,D*.8,(190,192,194),CONC);k.box('Stepped top',-L*.2,h+2.8,-D/2,L*.3,2.4,D*.6,(204,206,208),CONC)
def anggrek_slab(k,L,h):
    # the grey slab beside it: small windows in white frames, not in line, and a terrace cut out of the top under a brown roof
    for f,l,H in sorted(sides(k.W,k,140),key=lambda q:min(r.distance(Point(q[0].x,q[0].y)) for r in k.W.rides))[:2]:
        rows=max(3,int((H-6)//3.6));n=max(3,int(l//7));s=l/n
        for u in range(rows):
            for i in range(n):
                if (i*7+u*5)%4: f.box('Campus window',(i-(n-1)/2)*s+((u*3+i)%3-1)*.8,3.6+u*3.6,.05,1.7,1.7,.26,(214,222,224) if (i+u)%3 else (150,176,190),SMOOTH,False)
        f.box('Campus glass',0,0,.05,l*.8,2.8,.3,(52,60,70),SMOOTH,False)
    k.box('Roof terrace',L*.2,h-4.6,.1,L*.34,3.8,.4,(46,44,44),SMOOTH,False);k.box('Terrace roof',L*.2,h+.2,-3,L*.4,.5,9,(124,76,48),SMOOTH,False)
    for i in(-1,0,1): k.box('Terrace post',L*.2+i*L*.13,h-4.6,.35,.35,4.8,.35,(214,214,210),SMOOTH,False)
def hospital(k,L,h):
    # white, long strips of pale aqua glass, small blue squares along the top, a wide white portal over the entrance
    for f,l,H in sides(k.W,k):
        n=max(2,int((H-6)//3.7))
        for u in range(n): f.box('Aqua glass',0,4.6+u*3.7,.05,l*.86,1.5,.24,(150,204,208),SMOOTH,False)
        m=int(l//4)
        for i in range(m): f.box('Blue window',(i-(m-1)/2)*4,H-1.7,.05,1,1,.26,(44,96,170),SMOOTH,False)
        f.box('Hospital glass',0,.2,.05,l*.8,3.2,.26,(84,122,140),SMOOTH,False)
    P=min(L*.6,22);k.box('Hospital portal',0,6.4,3.4,P,1.6,7.4,WHITE,CONC)
    for i in(-1,1): k.box('Hospital portal',i*(P/2-.7),0,6,1.4,6.6,1.6,WHITE,CONC)
    k.sign(0,7.2,7.3,P*.6,1.1,'UGD  EMERGENCY',(255,255,255),(200,30,36));c=min(L*.38,24);k.box('Cross',c,h-5.4,.5,3,.9,.3,TEAL_,SMOOTH,False);k.box('Cross',c,h-6.45,.5,.9,3,.3,TEAL_,SMOOTH,False)
SHOPS=[(176,34,40),(24,92,168),(236,170,40),(38,120,84),(232,232,228),(214,96,36)]
def living_world(k,L,h):
    # pale panels with tall grids of blue glass and coloured shop boards; two round glass halls under flat round roofs, a lower hall with a small tiled roof between them
    w=k.W;j=0
    for f,l,H in sides(w,k):
        f.box('Shop glass',0,0,.1,l,4.2,.4,(84,104,112),SMOOTH,False);f.box('Shop awning',0,4.3,1.1,l,.3,2.6,WHITE,SMOOTH,False);n=max(1,int(l//13));s=l/n
        for i in range(n):
            r=(i-(n-1)/2)*s;j+=1
            if j%2: 
                f.box('Mall glass',r,6,.1,s*.66,H-9,.3,(62,112,164),SMOOTH,False)
                for e in(-.33,-.11,.11,.33): f.box('White frame',r+e*s,6,.25,.3,H-9,.3,WHITE,SMOOTH,False)
                for u in(.33,.66): f.box('White frame',r,6+(H-9)*u,.25,s*.66,.3,.3,WHITE,SMOOTH,False)
            else: f.box('Shop board',r,6.4,.15,s*.62,3.4,.4,SHOPS[j%6],SMOOTH,False);f.box('Shop board',r+s*.1,10.6,.15,s*.46,2.8,.4,SHOPS[(j*2+1)%6],SMOOTH,False)
        f.box('Mall edge',0,H-1.6,.1,l+.4,1.7,.5,(196,198,198),SMOOTH,False)
    W_=min(L,90);D=min(26,W_*.36)
    for i in(-1,1):
        c=k.turned(0,i*(W_/2-D/2),2);t=13 if i<0 else 15
        if w.paved.intersects(Point(c.x,c.y).buffer(D/2+1)): c=k.turned(0,i*(W_/2-D/2),-D/4)
        c.pillar('Round glass hall',0,0,0,t,D,(104,148,176),SMOOTH,True);c.pillar('Round roof',0,t,0,.9,D*1.32,WHITE,SMOOTH,False);c.pillar('Round roof',0,t+.9,0,.7,D*.9,(206,210,210),SMOOTH,False)
        for a in range(-75,76,30): c.turned(a).box('White frame',0,0,D/2+.05,.35,t,.3,WHITE,SMOOTH,False)
        for u in(4.4,t*.68): c.pillar('White frame',0,u,0,.35,D+.2,WHITE,SMOOTH,False)
    k.box('Middle hall',0,0,1,W_-2*D+3,8,3,(222,224,222),SMOOTH,False);k.box('Middle hall glass',0,.4,2.6,W_-2*D-2,6,.3,(70,92,108),SMOOTH,False);k.box('Pavilion roof',0,8,2.4,9,.8,5,(150,84,56),SMOOTH,False);k.box('Pavilion roof',0,8.8,2.4,5.6,1.2,3,(150,84,56),SMOOTH,False)
    k.sign(0,11.6,4.2,min(W_-2*D+6,30),3.6,'LIVING WORLD',(255,255,255),(24,92,168));w.views.append(LineString([k.at(0,5),(lambda q:(q.x,q.y))(w.road(k.x,k.y))]).buffer(7))
    for i in(-2,-1,1,2):
        x,y=k.at(i*7,9)
        if not w.paved.intersects(Point(x,y).buffer(2)): q=Kit(w,x,y,*k.n).same(k);q.pillar('Umbrella post',0,0,0,4.4,.3,WHITE,METAL,False);q.pillar('Umbrella',0,4.4,0,.3,3.6,WHITE,SMOOTH,False)
def cbd_ciledug(k,L,h):
    # from the left: a grey round hall, three leaning sails in cream, blue and pink-red, a pink wall, a pink corner tower with a pointed glass roof; food stalls under a white roof in front
    W_=min(L,64);r0=-W_/2;PINK=(226,120,132);D=W_*.22;b=W_*.15;w=k.W
    k.box('Pink wall',W_*.24,0,.2,W_*.3,h-3,.6,PINK,SMOOTH,False);k.box('Mall ground floor',0,0,.3,W_,3.6,.5,(66,70,76),SMOOTH,False)
    q=k.turned(0,r0+D/2,-D*.2);q.pillar('Round hall',0,0,0,h-1,D,(150,164,172),SMOOTH);q.ball('Round hall roof',0,h-1,0,D*.98,(120,130,136))
    for u in(.3,.55,.8): q.pillar('Round hall line',0,h*u,0,.4,D+.2,(214,218,218),SMOOTH,False)
    for i,(c,e) in enumerate((((236,222,186),5),((40,104,176),4),((214,72,92),3))):
        r=r0+D+b*(i+.55);k.box('Sail',r,2,.8+i*.25,b*.98,h+e+2,.7,c,SMOOTH,False,7)
        for u in(.35,.65): k.box('Sail line',r+(u-.5)*b*-.5,2+(h+e)*u,1.2+i*.25,b*1.02,.25,.1,(250,246,236),SMOOTH,False,24)
    d=W_*.17;q=k.turned(0,W_/2-d/2,-d*.15);q.pillar('Corner tower',0,0,0,h+3,d,PINK,SMOOTH);q.pillar('Corner tower glass',0,h*.45,0,h*.35,d+.2,(120,156,170),SMOOTH,False)
    for i in range(5): q.pillar('Pointed roof',0,h+3+i*1.3,0,1.35,d*(1.08-i*.2),(176,200,196),SMOOTH,False)
    q.pillar('Pointed roof',0,h+9.4,0,3,.3,WHITE,METAL,False)
    cbd_sides(k,L,h);k.box('Name board',W_*.2,h-7.1,1.4,W_*.25,3.4,2,WHITE,SMOOTH,False);k.sign(W_*.2,h-5.4,2.5,W_*.24,3,'CBD CILEDUG',(200,24,34),WHITE);w.views.append(LineString([k.at(0,2),(lambda q:(q.x,q.y))(w.road(k.x,k.y))]).buffer(7))
    if not w.paved.intersects(LineString([k.at(-W_*.35,7),k.at(W_*.35,7)]).buffer(2.5)):
        k.box('Food court roof',0,3.4,7,W_*.7,.25,4.6,WHITE,SMOOTH,False)
        for i in range(6): r=(i-2.5)*W_*.12;k.pillar('Food court post',r+W_*.06,0,9,3.4,.16,WHITE,METAL,False);k.box('Food stall',r,0,7,W_*.08,1.1,1.6,SHOPS[i],SMOOTH,False)
def cbd_sides(k,L,h):
    for f,l,H in sides(k.W,k):  # the long halls behind it: a glass foot, a pink band and a row of tall windows
        if math.dist((f.x,f.y),(k.x,k.y))<L*.5: continue
        f.box('Mall ground floor',0,0,.05,l,3.4,.3,(92,96,102),SMOOTH,False);f.box('Mall band',0,H*.62,.1,l+.3,2.6,.5,(226,120,132),SMOOTH,False);n=max(1,int(l//9))
        for i in range(n): f.box('Mall glass',(i-(n-1)/2)*9,5,.05,4.6,H*.62-7,.3,(96,132,156),SMOOTH,False)
def ramayana(k,L,h):
    # a long low white hall; over the entrance a band of large coloured triangles, a curved grey roof and wide steps
    W_=min(L*.9,74);n=14;w_=W_/n;C=[(34,92,176),(238,238,234),(212,58,92),(56,150,84),(244,200,56)];u=4.6;H_=min(h-5.2,5.4)
    k.box('Mall ground floor',0,0,.1,W_,3.9,.4,(50,54,60),SMOOTH,False)
    for i in range(n): r=(i-(n-1)/2)*w_;c=C[(i*3)%5];k.box('Colour field',r,u,.2,w_,H_,.4,c,SMOOTH,False);triangle(k,'Colour triangle',r,u,.45,w_,H_,.2,C[(i*3+1+i%3)%5] if C[(i*3+1+i%3)%5]!=c else C[(i*3+2)%5],i%2)
    for i in range(5): t=i-2;k.box('Curved roof',t*4,4.5-abs(t)**1.6*.35,4,4.2,.3,7.5,(150,156,160),METAL,False,-t*8)
    for i in(-1,1): k.pillar('Roof post',i*8,0,7,3.6,.35,(200,202,202),METAL,False)
    for i in range(3): k.box('Mall steps',0,0,4.5-i*.8,22-i,.2+i*.2,6-i*1.4,(150,148,144),CONC,False)
    for f,l,H in sides(k.W,k):
        if f.n[0]*k.n[0]+f.n[1]*k.n[1]>.9: continue
        f.box('Mall ground floor',0,0,.05,l*.9,3,.3,(96,100,104),SMOOTH,False);f.box('Mall band',0,H-3,.05,l+.2,1.2,.4,(200,40,48),SMOOTH,False)
def sari_asih(k,L,h):
    # pale tiles with aqua lines, blue glass at the left corner, a round window high up, a slim stair tower with a pointed cap at the right
    AQUA=(70,176,176)
    for f,l,H in sides(k.W,k):
        n=max(2,int(H//3.8))
        for u in range(1,n): f.box('Aqua line',0,u*3.8-.2,.05,l+.3,.35,.3,AQUA,SMOOTH,False);f.box('Hospital window',0,u*3.8+.9,.03,l*.78,1.4,.22,(92,130,150),SMOOTH,False)
        f.box('Hospital glass',0,.2,.05,l*.8,2.8,.3,(74,96,112),SMOOTH,False)
    k.box('Blue glass corner',-L/2+1.8,3,-1.4,4,h-3.4,4,(44,100,164),SMOOTH,False);k.disc('Round window',L*.12,h-3,.3,3.4,.3,(58,110,156));k.disc('Round window',L*.12,h-3,.24,4.2,.3,AQUA)
    k.box('Stair tower',L/2-1.5,0,.2,3.2,h+4,3.2,(228,228,220),SMOOTH);k.box('Stair tower glass',L/2-1.5,3,1.75,1.2,h-1,.2,(74,120,150),SMOOTH,False)
    for i in range(3): k.pillar('Stair tower cap',L/2-1.5,h+4+i*1.1,.2,1.15,3.6-i*1.1,AQUA,SMOOTH,False)
    k.pillar('Stair tower tip',L/2-1.5,h+7.3,.2,2.4,.2,WHITE,METAL,False);k.box('Hospital entrance roof',0,3.6,2.6,min(L*.5,12),.5,5.2,WHITE,CONC,False)
def springwood(k,L,h):
    # rows of balconies inside white frames; in front low shops under a folded roof of grey ribs
    n=max(2,int(L//17));s=L/n
    for i in range(n):
        r=(i-(n-1)/2)*s
        for e in(-1,1): k.box('White frame',r+e*(s/2-1),14,.6,1.1,h-16,1.4,WHITE,SMOOTH,False)
        for u in(14,h-2.6): k.box('White frame',r,u,.6,s-1.4,1.1,1.4,WHITE,SMOOTH,False)
        m=int((h-20)//6.4)
        for u in range(m): k.box('Balcony',r,17+u*6.4,.7,s*.7,1,1.2,(206,206,202),SMOOTH,False)
    k.box('Parking band',0,5.4,.2,L,1.2,.8,(120,122,126),CONC,False);k.box('Parking band',0,9.4,.2,L,1.2,.8,(120,122,126),CONC,False)
    P=min(L*.6,44);m=8;w_=P/m
    if not k.W.paved.intersects(LineString([k.at(-P/2,4),k.at(P/2,4)]).buffer(3.4)):
        k.box('Shop row',0,0,4,P,3.6,6,(74,86,94),SMOOTH,False)
        for i in range(m): k.box('Folded roof',(i-(m-1)/2)*w_,3.9+(1.4 if i in(3,4) else .5),4,w_*1.2,.4,7.4,(150,156,160) if i%2 else (176,180,182),METAL,False,34 if i%2 else -34)
        k.sign(0,2.9,7.3,min(P*.6,11),1.6,'Springwood Residence',WHITE,(34,48,84))  # low, for who stands right in front
    else: k.sign(0,7.6,.9,min(L*.6,11),1.7,'Springwood Residence',WHITE,(34,48,84))  # no room for the shops: between the parking bands
    for u in(-L*.2,L*.2): k.W.view(*k.at(u,8),(60,45,30,15))  # no trees before the names
def transmart(w,x,y):
    # not in the open map data: the place is known, the size is a guess. A long grey-white box, a red block with the name at its right end, rows of red and white stripes under it
    W_,D,H_=62,40,17;v=w.road(x,y);n=(v.x-x,v.y-y);l_=math.hypot(*n);n=(n[0]/l_,n[1]/l_);RED_=(204,24,40)
    for d in range(0,40,2):
        k=Kit(w,x-n[0]*d,y-n[1]*d,*n);site=Polygon([k.at(a*W_/2,b) for a,b in((-1,1),(1,1),(1,-D),(-1,-D))])
        if not w.paved.intersects(site) and not any(g.intersects(site) for g,_ in w.boxes): break
    else: w.notes.append('no room for Transmart');return
    n0=len(w.parts);k.box('Hall',0,0,-D/2,W_,H_,D,(206,208,212),CONC);k.box('Red block',W_*.3,H_-5.5,-D/2+1,W_*.34,9,D,RED_,SMOOTH)
    k.box('Mall ground floor',0,0,.1,W_,3.6,.4,(236,236,234),SMOOTH,False);k.box('Mall glass',0,.2,.35,W_*.86,2.8,.2,(70,86,98),SMOOTH,False)
    for u in range(2):
        for i in range(17): k.box('Stripe',(i-8)*W_/17.4,3.9+u*4,.2,W_/17.4*(.95 if i%2 else .5),3.4,.4,RED_ if i%2 else WHITE,SMOOTH,False)
    k.box('Entrance frame',-W_*.05,0,.9,13,8,1.4,(214,64,34),SMOOTH,False);k.box('Entrance glass',-W_*.05,0,1.7,11,6.8,.2,(52,66,78),SMOOTH,False);k.box('Drop-off roof',-W_*.05,4.4,4.6,16,.5,7,WHITE,SMOOTH,False)
    k.sign(W_*.3,H_-.8,1.4,W_*.3,3.4,'TRANSMART',WHITE);w.view(*k.at(W_*.3,1));w.keepout.append(site.buffer(2));DRAWN.update(p[0] for p in w.parts[n0:] if not p[10])
def tentrem(k,L,h):
    # a dark blue glass grid between white fins, on a white portal four floors high; one end is a plain white slab
    for f,l,H in sides(k.W,k,300):
        n=max(2,round(l/7));c=max(2,round(l/14))
        for i in range(n+1): f.box('Hotel fin',(i/n-.5)*(l-1),14,.05,1.1,H-14,.8,WHITE,SMOOTH,False)
        f.box('Hotel beam',0,12.6,.1,l+.4,1.8,1.4,WHITE,SMOOTH,False);f.box('Hotel edge',0,H-1.2,.1,l+.4,1.4,1.2,WHITE,SMOOTH,False);f.box('Hotel glass',0,.2,.05,l*.96,12.2,.3,(38,44,54),SMOOTH,False);f.box('Hotel floor line',0,6.2,.2,l,.5,.5,(120,124,130),SMOOTH,False)
        for i in range(c+1): f.box('Hotel portal',(i/c-.5)*(l-1.8),0,.3,1.8,12.6,1.4,WHITE,SMOOTH,False)
        if l>40: f.box('Hotel slab',-l/2+4,14,.3,8,H-14,1.2,(244,244,242),SMOOTH,False)
def timber_shops(k,L,h):
    # low shops beside the hotel in a wide frame of brown timber
    for f,l,H in sides(k.W,k,120):
        f.box('Shop glass',0,.2,.05,l*.94,3,.2,(56,68,78),SMOOTH,False);f.box('Shop back band',0,4.6,.05,l*.9,H-5.6,.3,(60,58,58),SMOOTH,False);f.box('Timber frame',0,H-1.1,.2,l+.4,1.3,1.2,(158,98,58),SMOOTH,False)
        for e in(-1,1): f.box('Timber frame',e*(l/2-.6),0,.2,1.2,H-1,1.2,(158,98,58),SMOOTH,False)
def pole_sign(k,x,y,text="McDonald's",line='buka 24 jam',col=(196,30,36),edge=(250,196,40),col2=(34,60,140)):
    # a tall board on a dark pole at the road; plain words, no logo
    w=k.W;x,y=w.spot(x,y,1.4);r=min(w.rides,key=lambda q:q.distance(Point(x,y)));s=r.project(Point(x,y));a,b=r.interpolate(max(s-5,0)),r.interpolate(s+5);q=Kit(w,x,y,a.x-b.x,a.y-b.y)
    q.pillar('Sign pole',0,0,0,9.4,.55,(48,48,52),METAL);q.box('Sign board',0,10.6,0,5.6,1.8,.5,col,SMOOTH,False);q.box('Sign board edge',0,12.4,0,5.7,.3,.55,edge,SMOOTH,False);q.box('Sign board',0,9.4,0,4.6,1,.5,col2,SMOOTH,False)
    for t in(0,180): f=q.turned(t);f.sign(0,11.5,.3,5.2,1.4,text,WHITE);f.sign(0,9.9,.3,4.2,.8,line,WHITE,far=False)
    w.keepout.append(Point(x,y).buffer(2));w.view(x,y,(80,50,25))
def burger(red,at):
    """A low restaurant with a flat white canopy: a dark one with red boxes, or one of brown wood with white letters. at: where its pole stands."""
    def look(k,L,h):
        for f,l,H in sides(k.W,k,150):
            f.box('Burger glass',0,.3,.05,l*.94,2.9,.2,(48,58,66),SMOOTH,False);f.box('Burger canopy',0,3.5,1,l+1,.45,2.4,WHITE,SMOOTH,False)
            if red: f.box('Burger wall',0,4,.05,l+.1,H-4,.3,(66,66,70),SMOOTH,False);f.box('Burger box',l*.28,3.9,.2,l*.26,H-2.6,.9,(204,36,38),SMOOTH,False)
            else:
                f.box('Burger wall',0,4,.05,l+.1,H-4,.3,(58,54,52),SMOOTH,False);f.box('Burger box',l*.18,3.9,.2,l*.5,H-3,.9,(134,72,44),SMOOTH,False);f.box('Burger fin',-l*.3,0,.6,.7,H+1.2,1.4,(204,36,38),SMOOTH,False)
        k.sign(L*(.28 if red else .18),h-.9,1.2,min(L*.44,9),1.7,"McDonald's",(255,200,40) if red else WHITE);k.W.view(*k.at(0,1));pole_sign(k,*k.W.wanted(*at))
    return look
def manor_row(k,L,h):
    # Joglo: two floors of shophouses in pale blue-grey, small balconies, a dark sloping roof with little chimneys, a pavilion with a pointed roof
    own=next(B for B in k.W.own if any((p[0],p[1])==k.anchor() for _,p in B));p=own[0][1];D=min(p[2],p[3]);n=max(2,round(L/6));s=L/n;TONE,ROOF=(222,226,232),(70,72,80);g=k.turned(90,0,-D/2)
    for e in(-1,1): triangle(g,'Row roof',e*(D/4+.3),h,0,D/2+.6,2.6,L+1,ROOF,e<0)
    for i in range(n):
        r=(i+.5)*s-L/2;k.box('Row shop',r,.1,.05,s*.72,2.8,.2,(60,70,80) if i%3 else (150,154,158),SMOOTH,False);k.box('Row window',r,4.1,.05,1.8,2.1,.2,(64,78,92),SMOOTH,False);k.box('Row balcony',r,3.6,.5,s*.6,.9,.9,(52,54,60),SMOOTH,False)
        if i%2: k.box('Row awning',r,6.2,.6,s*.6,.25,1.2,(176,72,52),SMOOTH,False)
        if i%4==1: k.box('Row chimney',r,h+1.2,-D/2+1,.9,2.2,.9,TONE,CONC,False)
    for i in range(n+1): k.box('Row pillar',i*s-L/2,0,.1,.5,h,.5,TONE,SMOOTH,False)
    k.box('Row ledge',0,3.2,.1,L,.35,.7,WHITE,SMOOTH,False);k.box('Row edge',0,h-.3,.1,L+1,.45,1,WHITE,SMOOTH,False)
    for r in(-L*.3,L*.3):
        k.box('Row pavilion',r,0,.5,8,h+.8,1.6,TONE,SMOOTH,False);k.box('Row pavilion glass',r,.2,1.35,5,2.8,.2,(60,70,80),SMOOTH,False);k.box('Row pavilion window',r,4.2,1.35,1.8,2.4,.2,(64,78,92),SMOOTH,False)
        for e in(-1,1): triangle(k,'Row pavilion roof',r+e*2.3,h+.8,.4,4.6,2.6,2.4,ROOF,e<0)
def arched_row(k,L,h):
    # Joglo: three floors of white shophouses, bands of green glass, round arches on the roof edge, tan brick bays
    n=max(2,round(L/6.5));s=L/n
    k.box('Row shop',0,.1,.05,L*.97,2.9,.2,(62,72,80),SMOOTH,False)
    for i in range(n+1): k.box('Row pillar',i*s-L/2,0,.1,.45,h,.6,WHITE,SMOOTH,False)
    for u in(3.2,6.6): k.box('Row ledge',0,u,.2,L,.7,1.1,WHITE,SMOOTH,False)
    for u in(4.4,7.7): k.box('Row window',0,u,.05,L*.96,1.6,.2,(84,116,116),SMOOTH,False)
    for i in range(1,n-1,4):
        r=(i+.5)*s-L/2;brick=i%8==1
        k.box('Row bay',r,3.2,.4,s*.8,h-3,1.2,(170,122,94) if brick else (120,106,92),BRICK if brick else SMOOTH,False);k.disc('Row arch',r,h-.2,.2,s*1.1,.6,WHITE);k.disc('Row arch window',r,h-.2,.3,s*.8,.6,(170,122,94) if brick else (84,116,116))
def flats(tone,trim,crane=False):
    """A tower of flats: upright strips between the windows, stacks of balconies, a parking podium and a raised roof edge. crane: still being built."""
    def look(k,L,h):
        for f,l,H in sides(k.W,k,300,8):
            if H<30: f.box('Flats podium gap',0,3.4,.1,l*.94,1.8,.4,(58,60,64),SMOOTH,False);continue  # a low block at the foot of the towers
            n=max(2,round(l/6.5));s_=l/n;m=int((H-16)//7)
            for i in range(n+1): f.box('Flats strip',i*s_-l/2,13,.05,.9,H-13,.7,trim,SMOOTH,False)
            if not crane:
                for i in range(0,n,2):
                    for u in range(m): f.box('Flats balcony',(i+.5)*s_-l/2,16+u*7,.4,s_-1.4,1.1,1.1,tone,SMOOTH,False)
                f.box('Flats edge',0,H-1.6,.1,l+.4,2.4,1,WHITE,SMOOTH,False)
            f.box('Flats podium',0,0,.1,l+.4,13,.9,(150,152,156),CONC,False)
            for u in(3.4,7.6): f.box('Flats podium gap',0,u,.4,l*.94,1.8,.6,(58,60,64),SMOOTH,False)
        if crane:
            Y=(222,178,60);k.box('Crane',0,h,-6,1.4,16,1.4,Y,METAL,False);k.box('Crane',8,h+13,-6,38,1.1,1.1,Y,METAL,False);k.box('Crane',-13,h+11.6,-6,4,2,2,(120,122,126),CONC,False)
    return look
def factory_office(k,L,h):
    # the long pale office of the factory beside the road: a blue roof edge, one tilted-looking band of glass, white floors below
    for f,l,H in sides(k.W,k,least=10):
        f.box('Office glass',0,H*.55,.05,l*.94,H*.22,.3,(92,122,142),SMOOTH,False);f.box('Office glass',0,.4,.05,l*.9,H*.24,.3,(72,90,104),SMOOTH,False);f.box('Office ledge',0,H*.42,.1,l+.3,.6,.9,WHITE,SMOOTH,False);f.box('Office edge',0,H-.9,.1,l+.5,1,1,(52,112,168),SMOOTH,False)
        for i in range(int(l//9)+1): f.box('Office fin',(i-int(l//9)/2)*9*.98,0,.1,.5,H-.9,.6,(214,218,222),SMOOTH,False)
def aqua_hotel(k,L,h):
    # white, with one tall field of aqua glass and rows of windows beside it
    for f,l,H in sides(k.W,k,300):
        f.box('Aqua glass',-l*.24,4.6,.1,l*.42,H-6.4,.6,(104,176,190),SMOOTH,False);f.box('Hotel edge',0,H-1.2,.1,l+.4,1.4,1,WHITE,SMOOTH,False);f.box('Hotel foot glass',0,.2,.05,l*.92,3.6,.3,(60,74,84),SMOOTH,False);f.box('Hotel canopy',0,4,.8,l+.4,.5,2,WHITE,SMOOTH,False)
        for i in range(1,4): f.box('Aqua line',-l*.24,4.6+i*(H-6.4)/4,.45,l*.42,.25,.2,WHITE,SMOOTH,False)
def seafood_market(k,L,h):
    # two floors of dark glass behind bright red columns, a grey roof edge, a brick-red gable over the door
    for f,l,H in sides(k.W,k,150):
        n=max(2,round(l/6));f.box('Market glass',0,.3,.05,l*.96,2.9,.2,(56,70,78),SMOOTH,False);f.box('Market glass',0,4,.05,l*.96,H-5.2,.2,(74,94,102),SMOOTH,False);f.box('Market ledge',0,3.2,.1,l+.3,.7,.8,(96,100,104),SMOOTH,False);f.box('Market edge',0,H-1,.1,l+.5,1.1,1.2,(120,124,128),SMOOTH,False)
        for i in range(n+1): f.box('Market column',(i/n-.5)*(l-1.1),0,.2,.9,H-.6,.9,(204,36,40),SMOOTH,False)
    k.box('Market porch',L*.3,0,1,9,h-1,2.4,(150,62,50),BRICK,False);k.box('Market door',L*.3,.1,2.25,5,3,.2,(48,56,62),SMOOTH,False)
    for e in(-1,1): triangle(k,'Market gable',L*.3+e*2.4,h-1,1,4.8,2.2,2.6,(150,62,50),e<0)
def supermarket(k,L,h):
    # low and white with a red roof edge; its board stands on a pole at the road
    for f,l,H in sides(k.W,k,150):
        f.box('Shop edge',0,H-1.1,.1,l+.4,1.2,.9,(206,28,36),SMOOTH,False);f.box('Shop glass',0,.3,.05,l*.7,3,.2,(66,82,92),SMOOTH,False);f.box('Shop canopy',0,3.5,.8,l*.8,.4,2.2,WHITE,SMOOTH,False)
    pole_sign(k,*k.W.wanted(4322,-196),'SUPER INDO','supermarket',(206,28,36),WHITE,(40,44,52))
def slab_strips(tone,every,low=0,high_=0):  # strips that run up a tower, on every side the riders see
    def look(k,L,h):
        for f,l,H in sides(k.W,k,300):
            n=max(2,round(l/every))
            for i in range(n+1): f.box('Tower strip',(i/n-.5)*(l-1.1),low,.05,.8,H-low-high_,.6,tone,SMOOTH,False)
    return look
def alexandria(k,L,h):
    slab_strips((146,118,92),8,9)(k,L,h);k.box('Sky opening',L*.12,h*.72,.2,L*.3,7,.5,(48,50,54),SMOOTH,False);k.box('Podium',0,0,.2,L,8,.6,(60,64,70),SMOOTH,False);k.box('Podium edge',0,8,.6,L+1,1.2,2,WHITE,CONC,False)
    for i in range(6): k.box('Podium column',(i-2.5)*L/5.4,0,.8,1,8,1,(146,118,92),SMOOTH,False)
    if not k.W.paved.intersects(LineString([k.at(-12,7),k.at(8,7)]).buffer(4)): k.box('Drive roof',-2,4.6,6.5,22,.6,8,WHITE,CONC,False);k.pillar('Drive post',-10,0,9,4.6,.5,(70,70,72),METAL,False);k.pillar('Drive post',6,0,9,4.6,.5,(70,70,72),METAL,False)
def brooklyn(k,L,h):
    for f,l,H in sides(k.W,k,300):
        for e in(-1,1): f.pillar('Round corner',e*(l/2-1.4),14,-1.2,H-13.8,3.4,(176,204,214),SMOOTH,False)
        f.box('White frame',0,14,.1,1.6,H-14,.5,WHITE,SMOOTH,False);f.box('Podium',0,0,.3,l,12,1,(232,232,228),CONC,False);f.box('Shop glass',0,.2,.85,l*.9,3.4,.2,(64,76,84),SMOOTH,False);f.box('Wood slats',0,4.4,.9,l*.5,1.6,.3,(150,104,70),SMOOTH,False)
def permata(k,L,h):
    # cream towers: columns of tan balconies, a stack of half round balconies at one corner, a tan foot
    for f,l,H in sides(k.W,k):
        n=max(1,round(l/22));s=l/n
        for i in range(n):
            r=(i-(n-1)/2)*s;f.box('Balcony shadow',r,8,.05,6.6,H-10,.2,(86,74,64),SMOOTH,False)
            for u in range(int((H-10)//3.6)): f.box('Balcony',r,8.4+u*3.6,.5,6.8,1.3,1.2,(200,150,104),SMOOTH,False)
        f.box('Tan foot',0,0,.3,l+.4,6.2,1,(206,164,110),SMOOTH,False);f.box('Tan foot edge',0,6.2,.5,l+1,.6,1.6,(112,76,56),SMOOTH,False)
    for u in range(int((h-10)//3.6)): k.pillar('Round balcony',L/2-1.2,8.4+u*3.6,0,1.2,3.6,(232,216,184),SMOOTH,False)
def graha_pena(k,L,h):
    # pale tiles at both edges and one blue glass front that bows out from top to bottom
    n=7;W_=L*.68;w_=W_/n
    for i in range(n): t=(i-(n-1)/2)/(n/2);k.box('Blue glass',(i-(n-1)/2)*w_,5,.3+2*(1-t*t),w_*1.05,h-3.6,1.2,(34,92,180) if i%2 else (40,102,190),SMOOTH,False)
    for e in(-1,1):
        for u in range(1,int(h//3.6)): k.box('Tile line',e*L*.43,u*3.6,.05,L*.14,.18,.2,(176,180,184),SMOOTH,False)
    k.box('Dark porch',0,3.8,3.4,W_*.7,1.5,6,(42,42,46),SMOOTH,False);k.sign(0,4.55,6.5,W_*.6,1.2,'GRAHA PENA');k.W.views.append(LineString([k.at(0,7),(lambda q:(q.x,q.y))(k.W.road(k.x,k.y))]).buffer(6))
    for e in(-1,1): k.box('Dark porch',e*W_*.32,0,5.8,.7,3.9,.7,(42,42,46),SMOOTH,False)
def tangsel_gate(w,x,y):
    # stands across Jalan Raya Serpong
    r=min(w.rides,key=lambda q:q.distance(Point(x,y)));s=r.project(Point(x,y));a,b=r.interpolate(s-6),r.interpolate(s+6);p=r.interpolate(s);k=Kit(w,p.x,p.y,a.x-b.x,a.y-b.y);TEAL,GREY=(64,160,170),(132,138,140)
    free=[o for o in[i*.5 for i in range(-80,81)] if not w.roadway.intersects(Point(k.at(o,0)).buffer(1.5))]
    left,right=max(o for o in free if o<0),min(o for o in free if o>4)
    far=[o for o in free if o>right+7];right2=far[0] if far and far[0]<34 else right
    for o in(left,right2):
        k.box('Gate tower',o,0,0,2.6,6.6,2.6,(222,232,232),CONC)
        for u in range(5): k.box('Gate tile',o,.4+u*1.25,0,2.7,.55,2.7,TEAL,SMOOTH,False)
        k.box('Gate tower top',o,6.6,0,3,2.6,3,(96,140,150),CONC);k.box('Gate tower cap',o,9.2,0,3.4,.4,3.4,WHITE,CONC)
    m=(left+right2)/2;k.box('Gate beam',m,6.9,0,right2-left,1.6,1.4,GREY,METAL);sm=min(right2-left-6,24)
    k.box('Gate screen',m-sm*.27,5.9,.3,sm*.42,4,1.6,(20,20,24),SMOOTH);k.box('Gate name board',m+sm*.24,6,.3,sm*.5,3.4,1.5,(206,208,204),CONC);k.box('Gate roof',m+sm*.24,9.4,.3,sm*.54,.5,2,WHITE,CONC);k.box('Gate roof',m+sm*.24,9.9,.3,sm*.12,1.3,1.6,WHITE,CONC)
    w.keepout.append(shapely.ops.substring(r,max(s-70,0),s+8).buffer(16))  # no trees in front of the name
    k.sign(m+sm*.24,8.5,1.1,sm*.46,1.2,'SELAMAT DATANG',(40,60,66));k.sign(m+sm*.24,7.1,1.1,sm*.46,.9,'KOTA TANGERANG SELATAN',(0,120,130))
def bronze_columns(w,x,y):
    # rows of bronze columns that step down along an orange wall, and a billboard over the road (km 4.1)
    r=min(w.rides,key=lambda q:q.distance(Point(x,y)));s0=r.project(Point(x,y));Z=[9,8,7,6,5.2,4.6,4.2,4,4.2,4.6,5.2,6,6.6,7]
    for i,h in enumerate(Z):
        for sd in(1,-1):
            p,q=r.interpolate(s0+i*2.6),r.interpolate(s0+i*2.6+1);k=Kit(w,p.x,p.y,p.x-q.x,p.y-q.y)
            o=next((v*.5*-sd for v in range(4,70) if not w.paved.intersects(Point(k.at(v*.5*-sd,0)).buffer(.8))),None)
            if o is None or abs(o)>30: continue
            k.box('Bronze column',o,0,0,1.1,h,1.1,(128,98,56),METAL);k.box('Orange wall',o+(.9 if o>0 else -.9)*0,0,0,1.5,1,2.7,(176,84,44),CONC)
    w.keepout.append(shapely.ops.substring(r,s0-3,s0+38).buffer(26,cap_style='flat'))
def anggrek_gate(w,x,y):
    # a grey bar fence on a low wall with a hedge, the guard post and the flag in front of the campus
    r=min(w.rides,key=lambda q:Point(q.coords[-1]).distance(Point(x,y)));s=r.length;n=0
    for d in range(12,64,4):
        p,q=r.interpolate(s-d),r.interpolate(s-d+1);k=Kit(w,p.x,p.y,p.x-q.x,p.y-q.y)
        for v in range(8,30):
            c=Point(k.at(-v*.5,0))
            if not w.paved.intersects(c.buffer(.3)):
                k.box('Fence wall',-v*.5-.3,0,0,.4,.7,4.05,(196,196,192),CONC);seen=any(g.distance(c)<2.5 for g in w.clear)  # only the low wall where the name board stands behind it
                if not seen: k.box('Campus fence',-v*.5-.3,.7,0,.15,1.5,4.05,(132,136,140),METAL)
                if n%3!=1 and not seen: k.box('Campus hedge',-v*.5-1.1,0,0,.9,1.7,4.05,(62,104,50),GRASS,False)
                n+=1;break
    p=r.interpolate(s-10);q=r.interpolate(s-9);k=Kit(w,p.x,p.y,p.x-q.x,p.y-q.y);x_,y_=w.spot(*k.at(-7,0),1.8);g=Kit(w,x_,y_,p.x-x_,p.y-y_)
    g.box('Guard post',0,0,0,2.6,2.8,2.4,(74,58,48),CONC);g.box('Guard post window',0,1,.05,2,1.1,2.5,GLASS,SMOOTH,False);g.box('Guard post roof',0,2.8,0,4.6,.35,4.2,WHITE,CONC)
    for i in(-1,1): g.pillar('Guard post column',i*1.9,0,1.7,2.8,.25,WHITE,METAL,False)
    for i in range(6): g.box('Wood slat',(i-2.5)*.45,0,1.22,.14,1,.08,(124,88,62),SMOOTH,False)
    g.sign(0,3.75,1.6,6,1.1,'BINUS UNIVERSITY',(255,255,255),ORANGE)
    w.keepout.append(Point(x_,y_).buffer(4));g.pillar('Flag pole',2.6,0,-1,8.5,.14,(210,210,210),METAL,False);g.box('Flag',3.5,7.5,-1,1.7,.55,.06,(206,28,36),SMOOTH,False);g.box('Flag',3.5,6.95,-1,1.7,.55,.06,WHITE,SMOOTH,False)
def kampung_gate(w,x,y):
    # the red and yellow gateway over the lane before the petrol station
    k=Kit(w,x,y,43,-17)
    for i in(-1,1): k.box('Gateway post',i*4.4,0,0,.8,4.6,.8,(200,36,36),CONC);k.box('Gateway cap',i*4.4,4.6,0,1.1,.4,1.1,(240,196,40),CONC)
    k.box('Gateway beam',0,4.7,0,9.6,1.7,.5,(240,196,40),CONC);k.sign(0,5.95,.3,8.4,.7,'SELAMAT DATANG',(180,24,28));k.sign(0,5.2,.3,8.4,.7,'KP. KALIPATEN',(180,24,28));w.view(x,y)
def syahdan(w,wanted):
    """BINUS Syahdan: joined white-grey blocks of three floors with orange-red tiles above every floor, behind a wire fence with a hedge."""
    TILE,WALL_,LINE=(188,84,48),(232,231,225),(224,120,44);plot=Polygon([wanted(*p) for p in((17428,4384),(17547,4391),(17544,4461),(17530,4476),(17428,4458))])
    for g,p in w.boxes:
        if not plot.contains(Point(p[0],p[1])) or p[2]*p[3]<60: continue
        w.colour[(p[0],p[1])]=(WALL_,816,None);w.street.tiled.add((p[0],p[1]));k=Kit(w,p[0],p[1],-math.sin(p[4]),math.cos(p[4]));l,d,h=p[2:4]+(p[5],);n=max(1,round(h/3.6));f=h/n
        for i in range(n):
            k.box('Campus window',0,i*f+1,0,l*.9,1.3,d+.24,(58,66,78),SMOOTH,False);k.box('Campus window',0,i*f+1,0,l+.24,1.3,d*.9,(58,66,78),SMOOTH,False)
            if i: k.box('Campus tiles',0,i*f-.15,0,l+1.7,.3,d+1.7,TILE,SMOOTH,False)
        k.box('Campus line',0,h-.5,0,l+.25,.25,d+.25,LINE,SMOOTH,False)
    a,b=wanted(17429.4,4379.6),wanted(17547.2,4389.7);L=math.dist(a,b);tx,ty=(b[0]-a[0])/L,(b[1]-a[1])/L;n=ty,-tx;at=lambda s,o=0:Kit(w,a[0]+tx*s+n[0]*o,a[1]+ty*s+n[1]*o,*n)
    for i in range(int(L//4)):
        s=i*4+2;k=at(s)
        if 9<s<L-15 and not 28<s<40 and not w.paved.intersects(LineString([at(s-2).at(0,0),at(s+2).at(0,0)])):  # open at the west and the east gate
            k.box('Campus fence',0,0,0,4,.35,.3,(186,186,180),CONC);k.box('Campus fence',0,1.5,0,4,.06,.06,(188,192,164),METAL,False);k.box('Campus fence',2,.35,0,.07,1.2,.07,(188,192,164),METAL,False)
            k.box('Campus hedge',0,0,-.9,4.05,1.25,.8,(66,106,52),GRASS,False)
    def booth(s,o,name,ink,sheet,trim):
        k=at(s,o);x,y=k.at(0,0)
        if w.paved.intersects(Point(x,y).buffer(1.3)): x,y=w.spot(x,y,1.4);k=Kit(w,x,y,*n)
        k.box('Guard post',0,0,0,2.2,2.6,2,(158,160,162),CONC);k.box('Guard post window',0,1,0,1.6,1,2.1,GLASS,SMOOTH,False);k.box('Guard post roof',0,2.6,0,3,.3,3,trim,SMOOTH,False);k.sign(0,3.3,1.1,1+.6*len(name),.9,name,ink,sheet);w.keepout.append(Point(x,y).buffer(3))
    booth(10.5,-5,'P',WHITE,(30,84,170),(150,152,154));booth(L-17,-4,'OUT',(236,120,30),(150,152,154),(236,120,30))
    k=at(34,-.6)  # the dark stone wall beside the flag
    k.box('Sign wall',0,0,0,9,2.3,.5,(66,64,66),CONC);k.sign(0,1.35,.32,8.2,1.1,'BINUS UNIVERSITY',WHITE);w.keepout.append(LineString([k.at(-5,0),k.at(5,0)]).buffer(2.5));w.views.append(LineString([k.at(0,1),k.at(0,9)]).buffer(5))
    k=at(41.5,-.6);k.pillar('Flag pole',0,0,0,9,.14,(210,210,210),METAL,False);k.box('Flag',.9,8.2,0,1.7,.55,.06,(206,28,36),SMOOTH,False);k.box('Flag',.9,7.65,0,1.7,.55,.06,WHITE,SMOOTH,False)
    q=wanted(17445,4387);B=[t for t in w.boxes if t[0].distance(Point(q))<6 and plot.contains(Point(t[1][:2]))]
    if B:  # the black mural on the west wing
        k,l,h=w.front(B,wanted(17447,4372));k.box('Mural',0,.3,.2,l*.9,2.9,.1,(28,28,32),SMOOTH,False)
        for i,c in enumerate([(226,64,58),(246,188,48),(52,150,196),(98,178,86),(232,120,170),(240,240,236)]): k.box('Mural colour',(i-2.5)*l*.14,.8+(i%3)*.4,.27,l*.09,1.2,.06,c,SMOOTH,False,(-24,14,-8,30,-16,8)[i])
def mast(w,x,y,high_):
    """A red and white lattice mast on four legs, such as the TV mast at Joglo."""
    RED,WHITE_=(196,44,38),(236,236,232);k=Kit(w,x,y,0,-1);n=max(4,round(high_/15));step=high_/n;half=lambda u:.6+(high_*.04)*(1-u/high_)
    for i in range(n):
        u=i*step;h=half(u+step/2);c=RED if i%2==0 else WHITE_
        for a_ in(-1,1):
            for b_ in(-1,1): k.box('Mast',a_*h,u,b_*h,.35,step,.35,c,METAL,i==0)
        for q in range(4):
            f=k.turned(90*q);f.box('Mast brace',0,u+step/2,h,math.hypot(2*h,step),.16,.16,c,METAL,False,math.degrees(math.atan2(step,2*h))*(1 if i%2 else -1));f.box('Mast brace',0,u+step-.1,h,2*h,.16,.16,c,METAL,False)
    k.box('Mast house',9,0,0,6,3,4,(214,210,200),CONC)
    w.keepout.append(Point(x,y).buffer(10))
def mosque(w,blocks):
    # a dome over the largest block and one minaret; real outline, the look is a guess
    if not blocks: return
    x,y,l1,l2,an,h,_=max(blocks,key=lambda p:p[2]*p[3]);small=min(l1,l2)
    for p in blocks: w.colour[(p[0],p[1])]=((236,238,228),816,None)
    v=w.road(x,y);k=Kit(w,x,y,math.cos(an),math.sin(an));tone=[(40,130,84),(204,166,60),(60,140,150),(210,214,214)][int(abs(x)+abs(y))%4];d=max(3,min(small*.55,12))
    k.pillar('Dome ring',0,h,0,d*.16,d*1.05,WHITE,CONC);k.ball('Dome',0,h+d*.3,0,d,tone);k.pillar('Dome tip',0,h+d*.78,0,1.2,.15,(204,166,60),SMOOTH,False)
    r,o=max(((a*(l2/2+1),b*(l1/2+1)) for a in(-1,1) for b in(-1,1)),key=lambda q:-Point(k.at(*q)).distance(v))
    if w.paved.intersects(Point(k.at(r,o)).buffer(1)): r,o=r*.8,o*.8
    t=h+7+d*.4;k.pillar('Minaret',r,0,o,t,1.7,WHITE,CONC);k.pillar('Minaret balcony',r,t-2.6,o,.4,2.6,tone);k.ball('Minaret dome',r,t+.3,o,2,tone)
# name, spot in the building, wall colour, glass colour, letters
# Colours by what people know the place for: words in the name, wall, glass, letters. The names come from the open map data.
RED,BLUE,GREEN,NAVY=(206,28,36),(16,84,168),(0,122,72),(34,48,84);PALE=(230,230,226)
STYLES=[('mcdonald',(150,32,30),None,(255,200,40)),('pizza hut',(198,40,36),None,WHITE),('aeon|æon',(236,232,234),None,(170,20,110)),('hypermart',PALE,None,RED),('lotte',PALE,None,RED),('super indo|superindo',PALE,None,RED),
 ('farmers market',(232,236,226),None,GREEN),('transmart',PALE,None,RED),('ramayana|borobudur',(226,214,190),None,RED),('hari hari',PALE,None,RED),('giant',PALE,None,GREEN),('mitra ?10|depo bangunan|ace hardware|electronic city',PALE,None,RED),
 ('bca|bank central asia',(224,232,240),(44,92,150),BLUE),('toyota|honda|nissan|suzuki',(238,238,238),(70,84,96),RED),('byd|denza|bmw|xpeng',(238,238,238),(60,72,84),NAVY),('gramedia|kompas',(226,230,234),(60,100,140),BLUE),
 ('duta buah',(240,232,206),None,GREEN),('sinpasa|intermoda|pasar',(232,206,160),None,(150,60,20)),('atria',(214,200,180),(74,84,92),(120,70,30)),('mercure',(222,218,212),(70,70,96),(96,40,110)),('tentrem',(214,198,170),(76,72,66),(120,84,40)),
 ('hotel|episode|solitaire',(222,212,196),(74,84,92),(130,84,36)),('rs |rsu|hospital|rumah sakit',WHITE,(86,132,150),GREEN),('living plaza|living world',PALE,None,BLUE),('manggala|museum',(206,184,152),None,(90,56,30)),
 ('smp|sma|sd |tk|sekolah|school|universitas|gedung',(236,230,212),None,NAVY),('permata hijau|melrose|icon residences|apartemen|tower|residence|springwood|brooklyn',(226,220,208),(84,100,116),NAVY)]
CHAINS=re.compile("mcdonald|pizza hut|permata hijau suites|atria|super ?indo|bca$|kompas|ace hardware",re.I)
def known(name): return bool(CHAINS.search(name))
def name_buildings(w,named):
    """Large letters on every larger building with a name in the open map data, on the side the rider sees."""
    n=0  # the names say where they stand, so a building behind others gets none
    for name,g,blocks,kind in sorted(named,key=lambda t:-t[1].area):
        blocks=[p for p in blocks if (p[0],p[1]) not in w.colour]
        if not blocks or name.lower() in('ruko','rusun','permata hijau suites') or len(name)>60 or 'pertamina' in name.lower() or min(r.distance(g) for r in w.rides)>130: continue
        wall,glass,ink=next(((a,b,c) for t,a,b,c in STYLES if re.search(r'(?:^|\b)(?:%s)'%t,name,re.I)),(PALE,None,NAVY))
        text=re.split(r' - | \(',re.sub(r'(\w)\s*-\s+(?=\w{2,3}\b)',r'\1 ',name))[-1 if name.startswith('Yayasan') else 0].strip(' )');c=g.representative_point();dress(w,c.x,c.y,name,wall,glass,WHITE if sum(ink)<560 else ink,size=max(26,min(60,g.area**.5*.35)),back=ink if sum(ink)<560 else wall,text=text.upper() if len(text)<4 else text,blocks=blocks);n+=1
    print('buildings with large names',n)
def curtain(glass,post,every,foot=4,lines=0,line=WHITE,blind=True,more=None):
    """A front of glass over a shop floor, with upright posts and level lines. blind: the walls at the sides stay plain. more(k,L,h): extra parts."""
    def look(k,L,h):
        for f,l,H in sides(k.W,k,150,4):
            if blind and f.n[0]*k.n[0]+f.n[1]*k.n[1]<.9: continue
            n=max(1,round(l/every));f.box('Front glass',0,foot,.05,l-.5,H-foot-.4,.2,glass,SMOOTH,False);f.box('Front shop',0,.1,.05,l*.94,foot-1,.24,(52,60,66),SMOOTH,False);f.box('Front ledge',0,foot-.8,.15,l+.2,.8,.9,line,SMOOTH,False)
            for i in range(n+1): f.box('Front post',(i/n-.5)*(l-.5),foot,.05,.4,H-foot+.15,.7,post,SMOOTH,False)
            for i in range(1,lines+1): f.box('Front line',0,foot+i*(H-foot)/(lines+1),.1,l-.4,.35,.44,line,SMOOTH,False)
        if more: more(k,L,h)
    return look
def windmill(k,L,h):  # the small white mill on the roof of the bakery
    k.pillar('Mill',L*.28,h,-3,2.6,2.4,WHITE,CONC,False);k.pillar('Mill cap',L*.28,h+2.6,-3,.7,1.7,(150,60,50),SMOOTH,False)
    for q in(45,-45): k.box('Mill sail',L*.28,h+.2,-1.65,.35,4.4,.12,(226,222,214),SMOOTH,False,q)
def house_row(k,L,h):
    # five narrow shophouses of four floors, each in a colour of its own, with pale window frames and one front of white louvres
    C=((70,72,76),(84,132,176),(232,232,228),(150,122,98),(96,98,102));n=max(3,round(L/8));s=L/n
    for i in range(n):
        r=(i+.5)*s-L/2;k.box('Row front',r,3.4,.05,s-.3,h-3.2+(i*3%5)*.25,.3,C[i%5],SMOOTH,False);k.box('Row shop',r,.1,.05,s*.86,2.8,.24,(54,60,66),SMOOTH,False);k.box('Row ledge',r,2.95,.4,s-.2,.45,1.3,(58,56,54),SMOOTH,False)
        if i%5==1:
            for u in range(int((h-6)//.8)): k.box('Row louvre',r,5+u*.8,.25,s*.6,.35,.3,WHITE,SMOOTH,False)
            continue
        for u in range(1,max(2,int(h//3.5))): k.box('Row frame',r,u*3.5+.8,.2,s*.66,1.9,.24,WHITE if i%5!=2 else (70,74,80),SMOOTH,False);k.box('Row window',r,u*3.5+1,.25,s*.6,1.5,.24,(76,96,108),SMOOTH,False)
def frame_row(k,L,h):
    # grey shophouses with long windows, inside a frame of brick red at the end (beige in the pictures of 2026)
    for f,l,H in sides(k.W,k,150,4):
        for u in range(1,max(2,int(H//3.6))): f.box('Row window',0,u*3.6+.9,.05,l*.86,1.7,.24,(104,72,58),SMOOTH,False)
        f.box('Row shop',0,.1,.05,l*.9,2.9,.24,(54,60,66),SMOOTH,False)
        if f.n[0]*k.n[0]+f.n[1]*k.n[1]>.9:
            for e in(-1,1): f.box('Row frame',e*(l/2-.35),3.3,.3,.8,H-3,.9,(172,82,62),SMOOTH,False)
            f.box('Row frame',0,H-.6,.3,l+.1,.9,.9,(172,82,62),SMOOTH,False);f.box('Row frame',0,3.2,.3,l+.1,.6,.9,(172,82,62),SMOOTH,False)
def bank_row(k,L,h):
    # two bank branches beside each other, a high blue one with a yellow stripe and a white one with an orange corner; then a white house with louvres
    a,b=L*.3,L*.3;r=-L/2+a/2;k.box('Bank front',r+.1,3.2,.05,a-.2,h-1.6,.5,(36,84,156),SMOOTH,False);k.box('Bank stripe',r+a/2-1,3.2,.25,.6,h-1.6,.2,(240,186,50),SMOOTH,False);r+=(a+b)/2;k.box('Bank front',r,h-4,.05,b-.3,4.4,.5,WHITE,SMOOTH,False);k.box('Bank corner',r+b*.32,h-1.65,.25,b*.3,2,.2,(232,112,44),SMOOTH,False);k.box('Bank glass',r,3.4,.05,b*.9,h-7.8,.24,(52,64,76),SMOOTH,False)
    k.box('Bank shop',-L*.2,.1,.05,L*.57,2.9,.24,(60,76,90),SMOOTH,False);c=L*.4;r=L/2-c/2;k.box('Row shop',r,.1,.05,c*.9,2.8,.24,(70,72,74),SMOOTH,False)
    for i in range(4):
        for u in range(1,max(2,int(h//3.4))): k.box('Row louvre',r+(i-1.5)*c/4,u*3.4+.8,.05,c*.17,1.7,.24,(150,156,158) if (i+u)%2 else (76,92,104),SMOOTH,False)
def crown_house(k,L,h):  # one grey shophouse: a dark sloping crown, a band of brick above the shop
    k.box('Row shop',0,.1,.05,L*.9,2.8,.24,(54,58,62),SMOOTH,False);k.box('Brick band',0,3.4,.2,L+.1,2.4,.6,(150,84,62),BRICK,False);k.box('Row window',0,h*.55,.05,L*.7,1.8,.24,(84,112,138),SMOOTH,False);k.box('Row crown',0,h-2.6,.35,L+.3,3,.9,(74,76,80),SMOOTH,False)
def blue_panels(k,L,h):
    # blue panels with tall windows in red frames
    for f,l,H in sides(k.W,k,150,6):
        n=max(1,round(l/6));s=l/n;f.box('Row shop',0,.1,.05,l*.9,2.9,.24,(60,64,68),SMOOTH,False)
        for i in range(n): r=(i-(n-1)/2)*s;f.box('Red frame',r,4.4,.05,s*.62,H-6.2,.3,(196,44,44),SMOOTH,False);f.box('Blue window',r,4.8,.1,s*.62-.8,H-7,.34,(86,140,190),SMOOTH,False)
def red_top(k,L,h):
    # white with dark windows between upright strips, red blocks along the roof edge
    for f,l,H in sides(k.W,k,150,5):
        n=max(2,round(l/3.4));f.box('Front glass',0,4,.05,l-.6,H-7,.2,(74,90,102),SMOOTH,False)
        for i in range(n+1): f.box('Front post',(i/n-.5)*(l-.5),0,.05,.7,H-3,.7,WHITE,SMOOTH,False)
        for i in range(n): f.box('Red block',(i-(n-1)/2)*l/n,H-2.4,.1,l/n*.62,1.5,.5,(204,48,44),SMOOTH,False)
def main(k,f): return f.n[0]*k.n[0]+f.n[1]*k.n[1]>.9  # the side with the name, or one parallel to it
def slab_office(k,L,h):
    # a dark office of upright stone slabs, each a little higher or lower than the next, with blue-grey glass between them
    for f,l,H in sides(k.W,k,220,6):
        n=max(2,round(l/7));f.box('Front glass',0,4,.1,l-.6,H-5,.3,(92,120,146),SMOOTH,False)
        for i in range(n): f.box('Front slab',(i-(n-1)/2)*l/n,0,.25,l/n*.46,H+(i*5%4)*.9-.8,1.1,(66,70,78) if i%3 else (104,110,118),SMOOTH,False)
def fin_row(k,L,h):
    # grey shophouses, each with a tall upright board in orange or yellow and a slanted grey cap
    n=max(3,round(L/7));s=L/n;k.box('Row window',0,4.4,.05,L*.96,h-6,.24,(84,98,110),SMOOTH,False);k.box('Row shop',0,.1,.05,L*.96,2.8,.24,(150,152,150),SMOOTH,False);k.box('Row ledge',0,3.1,.3,L,.5,1.2,(120,122,124),SMOOTH,False)
    for i in range(n):
        r=(i+.5)*s-L/2;k.box('Row fin',r-s*.28,3.8,.25,s*.3,h-4.2,.6,(222,128,48) if i%2 else (232,178,60),SMOOTH,False);k.box('Row cap',r+s*.2,h-1.3,.3,s*.6,2,1,(112,116,122),SMOOTH,False)
def panel_shops(k,L,h):
    # grey metal panels with strips of blue windows, a red board along the whole front over the shops, a white lattice on the roof
    for f,l,H in sides(k.W,k,150,5):
        for u in(6.6,9.8):
            if u+1.6<H: f.box('Front glass',0,u,.05,l*.94,1.5,.24,(74,108,156),SMOOTH,False)
        n=max(2,round(l/5))
        for i in range(n+1): f.box('Front seam',(i/n-.5)*(l-.4),3.4,.1,.25,H-3.5,.5,(150,154,160),SMOOTH,False)
        if not main(k,f): continue
        f.box('Shop glass',0,.1,.05,l*.95,2.9,.24,(72,92,100),SMOOTH,False);f.box('Red board',0,3.5,.35,l*.98,2.3,.8,(204,44,52),SMOOTH,False);f.sign(l*.2,4.65,.8,9,1.6,'Alfamarket',WHITE)
        f.box('Roof lattice',0,H+1.5,.4,l,.3,.35,WHITE,SMOOTH,False);f.box('Roof lattice',0,H+.2,.4,l,.3,.35,WHITE,SMOOTH,False)
        for i in range(n*2+1): f.box('Roof lattice',(i/n/2-.5)*(l-.4),H+.1,.4,.3,1.6,.25,WHITE,SMOOTH,False)
def clinic(k,L,h):
    # a front of grey louvres in a red frame with a blue strip, a yellow band over the doors
    for f,l,H in sides(k.W,k,150,5):
        if not main(k,f): continue
        f.box('Shop glass',0,.1,.05,l*.9,2.7,.24,(80,98,106),SMOOTH,False);f.box('Yellow band',0,2.9,.2,l,.9,.6,(238,196,60),SMOOTH,False)
        for u in range(int((H-4.4)/.7)): f.box('Front louvre',-l*.1,4+u*.7,.05,l*.74,.45,.3,(176,180,184),SMOOTH,False)
        f.box('Red frame',l*.36,2.8,.4,l*.22,H-2.2,.8,(204,48,40),SMOOTH,False);f.box('Blue strip',l*.36,3.4,.75,l*.1,H-3.6,.2,(48,92,170),SMOOTH,False);f.sign(-l*.1,H-1.1,.35,l*.6,.8,'Klinik Sitra',(204,48,40))
def tyre_shop(k,L,h):
    # white corrugated metal with a slanting blue field and orange strips, the shop open below
    for f,l,H in sides(k.W,k,150,8):
        f.box('Shop floor',0,.1,.05,l*.95,3.2,.24,(54,56,60),SMOOTH,False);f.box('Shop band',0,3.4,.2,l,.9,.7,(176,44,40),SMOOTH,False)
        for i in range(int(l//1.6)): f.box('Metal rib',(i-(l//1.6-1)/2)*1.6,4.4,.05,.25,H-4.6,.26,(206,208,208),SMOOTH,False)
        f.box('Blue field',-l*.16,5.4,.25,l*.56,H-6.4,.3,(40,78,156),SMOOTH,False);f.box('Orange strip',-l*.16,4.5,.25,l*.56,.6,.3,(238,160,50),SMOOTH,False);f.box('Orange strip',l*.32,5.4,.25,l*.2,1.3,.3,(238,160,50),SMOOTH,False)
        if main(k,f): f.sign(-l*.16,H-2.7,.5,min(l*.5,13),2.2,'MICHELEN',WHITE)
def blue_hall(k,L,h):
    # a long blue hall with small windows in white frames
    for f,l,H in sides(k.W,k,170,8):
        n=max(2,round(l/7));f.box('Hall edge',0,H-.6,.1,l+.3,.7,.7,(206,210,214),SMOOTH,False)
        for i in range(n): r=(i-(n-1)/2)*l/n;f.box('Hall frame',r,H-4,.05,2.6,1.9,.24,WHITE,SMOOTH,False);f.box('Hall window',r,H-3.75,.1,2.1,1.4,.3,(74,94,112),SMOOTH,False)
def folded_bank(k,L,h):
    # white concrete: a deep crown of upright folds, one strip of dark glass, a blue door
    for f,l,H in sides(k.W,k,150,5):
        n=max(3,round(l/1.6));f.box('Bank glass',0,H*.38,.05,l*.95,2,.24,(66,86,102),SMOOTH,False);f.box('Bank ledge',0,H*.38+2.1,.3,l+.3,.4,1.1,WHITE,SMOOTH,False)
        for i in range(n): f.box('Bank fold',(i-(n-1)/2)*l/n,H*.38+2.5,.3,l/n*.55,H*.62-2.3,.9,(244,244,240) if i%2 else (222,222,216),SMOOTH,False)
        if main(k,f): f.box('Bank door',l*.2,.1,.05,2.6,3,.24,(36,72,140),SMOOTH,False);f.box('Bank gap',-l*.22,.1,.05,l*.42,3.2,.24,(70,72,74),SMOOTH,False)
def boards(tones,every=6,cream=False,gables=False):
    """Old rows of two floors behind bright boards, every shop its own. cream: some fronts keep their curved pediment; gables: pointed roofs over some."""
    def look(k,L,h):
        for f,l,H in sides(k.W,k,150,8):
            if not main(k,f): continue
            n=max(3,round(l/every));s=l/n;f.box('Row shop',0,.1,.05,l*.97,2.9,.24,(70,76,80),SMOOTH,False);f.box('Row awning',0,3,.5,l,.25,1.6,(120,122,124),SMOOTH,False)
            for i in range(n):
                r=(i-(n-1)/2)*s;C=tones[i%len(tones)]
                if cream and i%4==2:
                    f.box('Row front',r,3.4,.15,s*.94,H-3,.5,(228,216,190),SMOOTH,False);f.disc('Row pediment',r,H+.4,.15,s*.6,.5,(228,216,190))
                    for e in(-1,1): f.box('Row window',r+e*s*.2,4.4,.35,s*.22,H-6,.24,(74,84,92),SMOOTH,False)
                elif gables and i%3!=1:
                    f.box('Row front',r,3.4,.15,s*.92,H-3.2,.5,C,SMOOTH,False);f.box('Row window',r,4.4,.4,s*.5,H-6,.24,(230,232,228),SMOOTH,False)
                    for e in(-1,1): triangle(f,'Row gable',r+e*s*.23,H+.2,.15,s*.46,1.9,.5,C,e<0)
                else: f.box('Row board',r,3.7+(i%3)*.3,.15,s*.9,H-4.4-(i%2)*.8,.5,C,SMOOTH,False)
    return look
def orange_block(k,L,h):
    # an orange block of five floors: bays of pale glass, a red awning over the shop
    for f,l,H in sides(k.W,k,170,5):
        n=max(1,round(l/7));f.box('Shop glass',0,.1,.05,l*.9,2.7,.24,(60,64,68),SMOOTH,False);f.box('Red awning',0,3,.7,l+.2,.6,2,(206,48,36),SMOOTH,False)
        for u in range(1,int((H-1)//2.8)):
            for i in range(n): f.box('Bay window',(i-(n-1)/2)*l/n,u*2.8+1.1,.35,l/n*.55,1.7,.9,(188,208,212),SMOOTH,False)
def framed(win,frame,every=4,shop=True):
    """A plain house of three or four floors with separate windows in frames."""
    def look(k,L,h):
        for f,l,H in sides(k.W,k,150,4):
            n=max(1,round(l/every))
            if shop and main(k,f): f.box('Row shop',0,.1,.05,l*.9,2.7,.24,(66,70,74),SMOOTH,False);f.box('Row ledge',0,2.9,.3,l,.35,1,frame,SMOOTH,False)
            for u in range(1,max(2,int((H-.5)//3.4))):
                for i in range(n): r=(i-(n-1)/2)*l/n;f.box('House frame',r,u*3.4+.7,.05,2.1,1.9,.24,frame,SMOOTH,False);f.box('House window',r,u*3.4+.95,.1,1.6,1.4,.3,win,SMOOTH,False)
    return look
def grey_yellow_row(k,L,h):
    # three floors of grey shophouses; the last one has a yellow band and a pale blue top
    framed((70,86,98),(206,210,210),3.6)(k,L,h);k.box('Yellow band',L*.4,3.4,.35,L*.19,2.6,.6,(226,190,70),SMOOTH,False);k.box('Blue top',L*.4,h-2,.35,L*.19,2.1,.6,(150,196,206),SMOOTH,False)
def villa_row(k,L,h):
    # white town houses with shops below, small balconies and red-brown pointed roofs
    n=max(4,round(L/7));s=L/n;k.box('Row shop',0,.1,.05,L*.96,2.9,.24,(78,88,94),SMOOTH,False);k.box('Row ledge',0,3.1,.2,L,.4,.9,WHITE,SMOOTH,False)
    for i in range(n):
        r=(i+.5)*s-L/2;k.box('Row balcony',r,3.6,.5,s*.62,.9,1.1,(206,206,202),SMOOTH,False)
        for u in range(1,max(2,int((h-1)//3.6))): k.box('Row window',r,u*3.6+1.1,.05,s*.5,1.8,.24,(70,84,94),SMOOTH,False)
        if i%2==0:
            for e in(-1,1): triangle(k,'Row gable',r+e*s*.25,h+.05,.2,s*.5,2,1.2,(150,84,66),e<0)
def black_screens(k,L,h):
    # bare concrete with tall black screens, folded like a paper fan, in front of the floors
    for f,l,H in sides(k.W,k,170,6):
        n=max(2,round(l/4.5));s=l*.72/n;f.box('Concrete edge',0,H-.5,.1,l+.2,.6,.6,(150,150,146),CONC,False)
        for i in range(n):
            f.box('Black screen',-l*.12+(i-(n-1)/2)*s,2.6,.2+(i%2)*.35,s*.92,H-3.6,.5,(40,42,46) if i%2 else (54,57,62),SMOOTH,False)
def stone_tower(k,L,h):
    # a narrow tower of pale grey stone with a dark shaft of glass and slits of windows
    for f,l,H in sides(k.W,k,300,4):
        f.box('Glass shaft',l*.18,5,.1,l*.24,H-8,.4,(48,58,66),SMOOTH,False);f.box('Stone slab',-l*.24,0,.3,l*.42,H+1.6,1.1,(170,174,176),SMOOTH,False)
        for u in range(int(H//4)): f.box('Stone line',l*.18,5+u*4,.25,l*.26,.5,.5,(150,154,158),SMOOTH,False) if 5+u*4<H-3.5 else None
    k.box('Porch',0,4.4,4.2,L+2,.7,8,(96,92,90),SMOOTH,False)
    for e in(-1,1): k.box('Porch post',e*(L/2+.2),0,7,.8,4.4,.8,(190,190,188),SMOOTH,False)
def classic_front(k,L,h):
    # a white front with tall arched windows between pilasters, a deep cornice, wooden doors below; plain grey sides
    a=L/3
    for i in range(4): k.box('Pilaster',(i-1.5)*(L-.7)/3,4.6,.25,.8,h-5.4,.7,(246,246,242),SMOOTH,False)
    k.box('White front',0,.05,.02,L-.1,h-.1,.2,(232,232,228),SMOOTH,False);k.box('Cornice',0,h-1,.4,L+.5,1.1,1.3,(246,246,242),SMOOTH,False);k.box('Cornice',0,4,.3,L+.2,.7,1,(246,246,242),SMOOTH,False)
    for i in(-1,0,1):
        k.box('Wooden door',i*a,.1,.1,a*.6,2.6,.3,(132,96,56),SMOOTH,False)
        for u,H in((5.6,3),(11,2.4)):
            if u+H+a*.3<h-1.2: k.box('Tall window',i*a,u,.1,a*.56,H,.3,(78,94,106),SMOOTH,False);k.disc('Window arch',i*a,u+H,.1,a*.56,.3,(78,94,106))
    k.sign(0,3.4,.4,min(L*.6,8),1,'Elizabet',(60,60,64))
def two_glass_fronts(k,L,h):
    # flat blue glass over a yellow bank band on the left, and dark glass behind close white fins on the right
    a=L*.46;r=-L/2+a/2;k.box('Blue glass',r,4.4,.05,a-.3,h-4.7,.24,(72,118,164),SMOOTH,False);k.box('Stair front',r+a*.12,3.6,.25,a*.16,h-2.6,.6,(206,222,232),SMOOTH,False);k.box('Bank band',r,3.3,.3,a-.2,1,.8,(240,196,60),SMOOTH,False);k.box('Shop glass',r,.1,.05,a*.94,2.9,.24,(70,82,90),SMOOTH,False);k.sign(r-a*.2,3.8,.8,5,.8,'Bank Muamala',(40,60,110))
    for i in range(1,4): k.box('Glass line',r,4.4+i*(h-4.7)/4,.1,a-.3,.18,.3,(150,176,200),SMOOTH,False)
    b=L-a;q=L/2-b/2;n=round(b/1.3);k.box('Dark glass',q,3.8,.05,b-.3,h-4.2,.24,(56,76,98),SMOOTH,False);k.box('Front ledge',q,3.1,.3,b,.6,1.1,(214,216,216),SMOOTH,False);k.box('Shop glass',q,.1,.05,b*.94,2.8,.24,(56,64,70),SMOOTH,False)
    for i in range(n+1): k.box('White fin',q+(i/n-.5)*(b-.4),3.7,.3,.22,h-3.2,.8,(198,206,212),SMOOTH,False)
def dark_row(k,L,h):
    # three narrow fronts: pale blue, dark grey with an orange strip, black with tall white windows
    s=L/3
    for i,C in enumerate(((172,198,214),(66,68,74),(38,40,44))): r=(i-1)*s;k.box('Row front',r,3.3,.12,s-.2,h-3+i*.4,.4,C,SMOOTH,False);k.box('Row shop',r,.1,.05,s*.9,2.9,.24,(66,70,76),SMOOTH,False)
    k.box('Orange strip',s*.36,3.6,.3,.7,h-3.6,.3,(228,112,44),SMOOTH,False)
    for i in range(3): k.box('White window',s+(i-1)*s*.27,4.2,.25,s*.15,h-5.6,.24,(222,226,226),SMOOTH,False)
def lime_glass(k,L,h):
    # white walls with red blocks along the roof edge; low on the left the front steps out in blue glass between lime green bands
    red_top(k,L,h);k,L,h=min(sides(k.W,k,150,5),key=lambda q:q[0].n[0])  # the side on Jalan Raya Serpong, west
    for i in range(3):
        a=L*(.74-i*.13);u=3.2+i*3.1;k.box('Lime floor glass',-L/2+a/2,u,1-i*.2,a,2.5,2,(58,116,158),SMOOTH,False);k.box('Lime band',-L/2+a/2,u-.6,1.05-i*.2,a+.3,.65,2.4,(164,200,70),SMOOTH,False)
def bethsaida(k,L,h):
    # white floor bands with blue glass between them; the corner at the road is a tall wall of blue glass between white edges, with the name at its top
    u,(_,c)=corner(k.W,k);BLUE,DEEP=(44,112,170),(34,82,156)
    for f,l,H in sides(k.W,k,300,8):
        e=1 if (c[0]-f.x)*f.t[0]+(c[1]-f.y)*f.t[1]>0 else -1;own=main(k,f);s=l*.3 if l>46 else l*.62;a=l-s;m=-e*s/2;n=max(3,round((H-5.5)/4.3));g=(H-5.5)/n
        if math.dist(c,f.at(e*l/2,0))>4: a,m,s=l,0,0  # this side does not reach the corner
        f.box('Ward glass',m,5,.05,a-.4,H-5.8,.3,BLUE,SMOOTH,False)
        for i in range(n): f.box('Ward band',m,5.5+i*g+g*.55,.25,a,g*.45,.7,WHITE,SMOOTH,False)
        f.box('Ward foot',m,0,.1,a-.6,4.2,.4,(226,228,230),SMOOTH,False);f.box('Ward foot glass',m,.5,.25,a*.8,2.7,.3,(70,92,112),SMOOTH,False);f.box('Red canopy',m,3.7,1.2,a*.5,.6,2.6,(196,40,44),SMOOTH,False)
        if s:
            r=e*(l-s)/2;f.box('Blue corner',r+e*.3,4.4,.35,s+.4,H-1.4,1,DEEP,SMOOTH,False);f.box('Corner edge',r-e*s/2,0,.5,1.5,H+3.4,1.5,WHITE,SMOOTH,False);f.box('Corner top',r,H+3,.4,s,.5,1.3,WHITE,SMOOTH,False)
            for i in range(1,n+1): f.box('Corner line',r,4.4+i*(H-1.4)/(n+1),.8,s-.4,.14,.2,(96,142,196),SMOOTH,False)
            f.box('Entrance glass',r,.1,.2,s*.9,3.8,.4,(70,92,112),SMOOTH,False);f.box('Drop-off roof',r,4,2.6,s*.8,.5,5.4,(52,96,170),SMOOTH,False)
            w_=min(s*.95,16);f.sign(r,H-1.2,1.1,w_,w_/6.2,'BETHSAIDA HOSPITAL',WHITE);k.W.view(*f.at(r,1))
BUILDINGS=[('SUMMARECON MALL SERPONG',99,-71,WHITE,None,WHITE,mall_sms,dict(back=(206,66,34))),('Mall @ Alam Sutera',2882,1987,(200,158,84),None,WHITE,mall_alsut,dict(text=False)),('BINUS UNIVERSITY',2406,1796,(168,174,180),(84,104,122),WHITE,binus_alsut,dict(text=False)),
 ('BINUS UNIVERSITY',17137,4286,(104,108,114),(62,68,76),WHITE,binus_anggrek,dict(back=(226,92,34),size=25,drop=7.9)),('BINUS UNIVERSITY',17044,4238,(122,126,130),None,WHITE,anggrek_slab,dict(back=ORANGE,size=25,drop=7.4)),('RS EMC ALAM SUTERA',2626,-555,WHITE,None,TEAL_,hospital,dict(text='emc healthcare')),
 ('LIVING WORLD',2890,-508,(222,222,218),None,(24,92,168),living_world,dict(text=False)),('BETHSAIDA HOSPITAL',-547,-1644,(226,232,238),None,(255,255,255),bethsaida,dict(text=False)),('CBD CILEDUG',8947,1798,(222,196,150),None,(200,30,36),cbd_ciledug,dict(text=False)),
 # the tower at the turn into Jalan Kyai Maja: its name low enough to read from the turn
 ('Springwood Residence',1186,1670,(226,220,208),(84,100,116),WHITE,springwood,dict(top=12.4,size=30,back=(34,48,84))),
 ('RAMAYANA',9997,1449,(232,232,228),None,(200,30,36),ramayana,dict(top=13.2)),('RS SARI ASIH',10096,1291,WHITE,None,(0,130,80),sari_asih),
 ('BROOKLYN',3324,159,(222,232,234),(146,190,206),WHITE,brooklyn,dict(back=(34,34,38),top=9)),('Dark tower',3395,189,(40,40,44),(26,28,32),WHITE,slab_strips((78,78,84),3,8),dict(text=False)),('ALEXANDRIA',4355,-408,(238,238,234),(120,134,142),WHITE,alexandria,dict(back=(176,104,52),top=5)),
 ('Permata Eksekutif',15202,2617,(232,216,184),(112,84,70),(150,30,34),permata),('Permata Eksekutif B',15251,2617,(232,216,184),(112,84,70),(150,30,34),permata,dict(text=False)),('GRAHA PENA',16662,2734,(212,216,220),(120,150,180),WHITE,graha_pena,dict(text=False)),
 ('HOTEL TENTREM',3205,-341,(66,80,104),(40,52,76),WHITE,tentrem,dict(back=(34,38,46),size=30)),('Shops beside the hotel',3162,-357,(70,66,64),None,WHITE,timber_shops,dict(text=False)),
 ("McDonald's by the monument",817,1225,(66,66,70),None,WHITE,burger(True,(826,1246)),dict(text=False)),("McDonald's Graha Raya",5368,-19,(96,62,46),None,WHITE,burger(False,(5392,-30)),dict(text=False)),
 ('Flats MH Thamrin',1425,1326,(206,208,210),(96,106,118),WHITE,flats((222,222,220),(232,232,230)),dict(text=False)),('Flats MH Thamrin B',1481,1301,(206,208,210),(96,106,118),WHITE,flats((222,222,220),(232,232,230)),dict(text=False)),
 ('Flats Raya Serpong',2417,-253,(196,190,176),(74,74,72),WHITE,flats((196,190,176),(208,202,188),True),dict(text=False)),('Flats Raya Serpong B',2444,-257,(214,222,232),(84,108,140),WHITE,flats((226,230,236),WHITE),dict(text=False)),
 ('TOTO',1348,1201,(228,230,230),None,WHITE,factory_office,dict(back=(74,92,112),size=16)),('MERCURE',2705,-507,(234,236,236),(92,112,126),WHITE,aqua_hotel,dict(back=(96,40,110),size=22)),('Pink building',3272,-273,(206,136,126),(92,100,112),WHITE,slab_strips((190,116,108),9),dict(text=False)),
 ('PULAU SENTOSA',3545,685,(112,116,120),None,WHITE,seafood_market,dict(back=(196,34,40),size=20)),('SUPER INDO',4338,-156,(238,238,234),None,WHITE,supermarket,dict(back=(206,28,36),size=22)),
 ('Shophouses Joglo, two floors',12282,2245,(222,226,232),None,WHITE,manor_row,dict(text=False)),('Shophouses Joglo, three floors',13248,2440,WHITE,None,WHITE,arched_row,dict(text=False)),
 ('Bakery, km 26.1',16916,2981,(92,94,98),None,WHITE,curtain((112,148,146),(132,50,56),4.4,4.4,2,(150,152,152),True,windmill),dict(text=False)),
 ('Green glass, km 25.1',16162,2647,(196,198,192),None,WHITE,curtain((92,134,132),(214,218,216),3.2,4.2,4,(70,92,92)),dict(text=False)),
 ('Blue glass, km 23.6',14628,2531,(112,118,124),None,WHITE,two_glass_fronts,dict(text=False)),
 ('Orange frame, km 23.65',14675,2526,(204,190,154),None,WHITE,frame_row,dict(text=False)),
 ('Shophouses Pos Pengumben',15807,2633,(196,196,192),None,WHITE,house_row,dict(text=False)),
 ('Bank tower Ciledug',9372,1611,(226,226,206),None,WHITE,curtain((96,142,140),(206,200,186),4.5,5.2,4,(190,196,190),False),dict(text=False)),
 ('Banks, km 23.35',14388,2479,(226,226,222),None,WHITE,bank_row,dict(text=False)),
 ('House with a crown',15931,2640,(158,160,162),None,WHITE,crown_house,dict(text=False)),
 ('Blue panels, km 25.9',16655,2971,(70,112,164),None,WHITE,blue_panels,dict(text=False)),
 ('Red top, km 5.4',2252,-104,(224,226,226),None,WHITE,lime_glass,dict(text=False)),
 # sixth round, looked up in the street pictures of 2025 and 2026
 ('Dark slabs, km 26.9',17311,3465,(84,88,96),None,WHITE,slab_office,dict(text=False)),
 ('Shophouses Graha Raya, orange',6189,1134,(164,166,168),None,WHITE,fin_row,dict(text=False)),
 ('Grey panels, km 26',16794,2972,(190,194,198),None,WHITE,panel_shops,dict(text=False)),
 ('Clinic, km 26',16775,2978,(196,198,200),None,WHITE,clinic,dict(text=False)),
 ('Tyre shop, Raya Serpong',1307,1359,(224,226,226),None,WHITE,tyre_shop,dict(text=False)),
 ('Blue hall, Graha Raya',5903,895,(56,98,176),None,WHITE,blue_hall,dict(text=False)),
 ('Folded bank, km 23.6',14603,2528,(232,232,228),None,WHITE,folded_bank,dict(text=False)),
 ('Row beside the glass, km 23.6',14656,2534,(150,154,158),None,WHITE,dark_row,dict(text=False)),
 ('Phone market, Ciledug',7777,2012,(196,186,170),None,WHITE,boards(((166,58,46),(226,222,210),(52,92,160),(228,184,70),(206,196,172)),6,True),dict(text=False)),
 ('Shops Graha Raya, long row',6637,1003,(198,200,198),None,WHITE,boards(((60,110,176),(188,62,52),(222,214,196),(58,60,66),(214,176,84),(96,150,120)),6.4),dict(text=False)),
 ('Shops Graha Raya, gables',5569,252,(222,214,198),None,WHITE,boards(((214,96,48),(232,190,84),(206,72,56)),6.4,False,True),dict(text=False)),
 ('Orange block, Raya Serpong',2306,-213,(222,116,70),None,WHITE,orange_block,dict(text=False)),
 ('Grey house, km 26.4',17038,2984,(146,148,150),None,WHITE,framed((84,96,106),(214,216,214)),dict(text=False)),
 ('Grey house, km 26.4 B',17027,2984,(128,130,134),None,WHITE,framed((84,96,106),(214,216,214)),dict(text=False)),
 ('Blue-grey cladding, Ciledug',10221,1331,(124,136,152),None,WHITE,framed((196,204,210),(96,106,120),4.5),dict(text=False)),
 ('White house, km 26.8',17250,3230,(222,222,216),None,WHITE,framed((78,90,100),(196,196,190),3.4,False),dict(text=False)),
 ('Grey row, Ciledug',8349,1782,(168,172,174),None,WHITE,grey_yellow_row,dict(text=False)),
 ('White town houses, Joglo',12541,2230,(232,232,228),None,WHITE,villa_row,dict(text=False)),
 ('Black screens, km 22.7',13735,2395,(158,158,154),None,WHITE,black_screens,dict(text=False)),
 ('Stone tower, Raya Serpong',1934,418,(154,158,162),None,WHITE,stone_tower,dict(text=False)),
 ('Classic front, Ciledug',10145,1367,(150,152,158),None,WHITE,classic_front,dict(text=False))]
ALSO={'SUMMARECON MALL SERPONG':(((14,55),mall_sms),((330,0),mall_sms_entrance))}  # more spots from which the name must be readable: here the car park side at the start of the ride, and the front on the boulevard
# footbridges as the street photos show them: position, billboard, side panels, handrail. Billboards carry no real advert.
BRIDGES=[(1438,1218,(214,212,206),(120,120,116),(150,152,154)),(1547,1051,(236,138,178),(60,130,130),(44,58,96)),(1680,771,(238,240,242),(226,228,230),(44,58,96)),(2006,348,(244,244,242),(96,160,72),(44,58,96)),
 (2200,-57,(250,212,40),(54,62,90),(44,58,96)),(2385,-447,(246,206,60),(104,176,66),(44,58,96)),(1149,1580,(150,196,232),(236,236,236),(58,56,92)),(15092,2546,None,(222,224,222),(222,224,222))]
def bridge_style(fb): return min(BRIDGES,key=lambda b:math.dist(b[:2],fb[len(fb)//2]))
def rail_colour(fb): return bridge_style(fb)[4]
def footbridge(w,l,fb,at,clear):
    _,_,board,side,rail=bridge_style(fb);mx,my=at;r=min(w.rides,key=lambda q:q.distance(Point(mx,my)));s=r.project(Point(mx,my));a,b=r.interpolate(max(s-4,0)),r.interpolate(s+4)
    (x0,y0),(x1,y1)=l.coords[0],l.coords[-1];nx,ny=-(y1-y0),x1-x0
    if nx*(b.x-a.x)+ny*(b.y-a.y)>0: nx,ny=-nx,-ny
    k=Kit(w,mx,my,nx,ny);k.base=(mx,my);e=sorted((q[0]-mx)*k.t[0]+(q[1]-my)*k.t[1] for q in((x0,y0),(x1,y1)));lo,hi=e[0]-3.4,e[1]+3.4;m,L=(lo+hi)/2,hi-lo
    if board:
        W_=min(L*.62,17);k.box('Billboard',m,6.7,1.45,W_,4.7,.5,board,SMOOTH,False);k.box('Billboard frame',m,11.4,1.45,W_+.3,.25,.7,(70,72,76),SMOOTH,False)
        for sd in(-1,1): k.box('Bridge panel',m+sd*(L+W_)/4,6.5,1.35,(L-W_)/2,2.3,.25,side,SMOOTH,False)
        ink=(38,40,46);k.sign(m,9,1.75,W_*.7,2.2,'RUANG IKLAN',ink);k.turned(180,0,0).sign(-m,9,-1.15,W_*.7,2.2,'RUANG IKLAN',ink)
    else:
        k.box('Bridge roof',m,8.9,0,L+1,.25,3.2,(236,236,232),SMOOTH,False)
        for i in range(4): k.box('Bridge roof post',lo+.5+(L-1)*i/3,6,1.1,.18,2.9,.18,rail,SMOOTH,False)
    # stairs at both ends, along the road
    solid=[g for g,p in w.boxes if g.distance(Point(mx,my))<L]
    for q in(lo,hi):
        for sd in(1,-1):
            f=Kit(w,*k.at(q,0),*k.t);f.base=(mx,my);site=Polygon([f.at(u,v) for u,v in((sd*1.3,-1),(sd*10.4,-1),(sd*10.4,1),(sd*1.3,1))])
            if clear.intersects(site) or w.paved.intersects(site) or any(g.intersects(site) for g in solid): continue
            f.box('Bridge stairs',sd*5.8,2.6,0,10.6,.4,1.9,(150,152,156),CONC,False,-sd*32);f.box('Bridge stairs rail',sd*5.8,3.5,.95,10.6,.9,.1,rail,SMOOTH,False,-sd*32);w.keepout.append(site.buffer(1));break
    free=[v*.5 for v in range(int(lo*2)+8,int(hi*2)-7) if not clear.intersects(Point(k.at(v*.5,0)).buffer(.75))]
    if free: k.box('Bridge pillar',min(free,key=lambda v:abs(v-m)),0,0,1,5.6,1.1,(168,168,164),CONC)
    for u in(lo+2,m,hi-2): w.view(*k.at(u,0),(110,80,50,20))
def spans(w,x,y,far=34):
    """Where the road runs at this spot, seen by the rider: a kit on the ride, and the free strips to the left, in the middle and to the right."""
    r=min(w.rides,key=lambda q:q.distance(Point(x,y)));s=r.project(Point(x,y));a,b,p=r.interpolate(max(s-6,0)),r.interpolate(s+6),r.interpolate(s);k=Kit(w,p.x,p.y,a.x-b.x,a.y-b.y)
    free=[o for o in[i*.5 for i in range(-far*2,far*2+1)] if not w.roadway.intersects(Point(k.at(o,0)).buffer(.6))];left=max(o for o in free if o<0);mid=min(o for o in free if o>1);end=mid
    while end+.5 in free: end+=.5
    return k,left,mid,end,min((o for o in free if o>end+4),default=end)
def paramount_gate(w,x,y):
    # the white gate with two arches and a golden dome over Boulevard Gading Serpong
    k,l,m0,m1,rr=spans(w,x,y);WALL,GOLD,NIGHT=(238,234,222),(206,160,40),(70,80,96);l-=.3;print('paramount gate',l,m0,m1,rr)
    if rr==m1: rr=m1+(m0-l)
    top=max(m0-l,rr-m1)/2+3.2
    for a,b,n in((l-3.4,l,'Gate pier'),(m0,max(m1,m0+1.6),'Gate pier'),(rr,rr+3.4,'Gate pier')): k.box(n,(a+b)/2,0,0,b-a,top+.4,4,WALL,CONC)
    for a,b in((l,m0),(m1,rr)): k.arch('Gate arch',(a+b)/2,top-(b-a)/2-2.4,0,b-a,3.8,2.3,WALL,CONC,9)
    c=(l+rr)/2;W_=rr-l+6.8;k.box('Gate wall',c,top,0,W_,3.6,4,WALL,CONC);k.box('Gate cornice',c,top+3.6,0,W_+.8,.5,4.8,WHITE,CONC,False)
    for i in(0,1,6,7): k.box('Gate window',c+(i-3.5)*W_/8.6,top+1,2.02,1.1,1.6,.1,NIGHT,SMOOTH,False)
    for i in(-3,-2,2,3): k.ball('Gate ball',c+i*W_/7,top+4.6,0,1.1,GOLD)
    k.pillar('Gate drum',c,top+4.1,0,2,7,WALL,CONC,False);k.ball('Gate dome',c,top+6,0,7,GOLD);k.pillar('Gate spire',c,top+9,0,4,.3,GOLD,SMOOTH,False)
    wings=[(g,p) for g,p in w.boxes if g.distance(LineString([k.at(l-22,0),k.at(rr+22,0)]))<3]  # the open data has the wings of the gate
    for g,p in wings: w.colour[(p[0],p[1])]=(WALL,CONC,None)
    print('gate wings',len(wings))
    for sd,e in((-1,l-3.4),(1,rr+3.4)):
        n=next((n for n in(18,12,6) if not w.paved.intersects(Polygon([k.at(e+sd*u,v) for u,v in((.6,-1.6),(n,-1.6),(n,1.6),(.6,1.6))])) and not any(g.distance(Point(k.at(e+sd*n/2,0)))<n/2 for g,_ in wings)),0)
        if n:
            k.box('Gate wing',e+sd*n/2,0,0,n,7,3.2,WALL,CONC);k.box('Gate wing top',e+sd*n/2,7,0,n+.4,.4,3.8,WHITE,CONC,False)
            for i in range(n//6):
                for u,h in((.4,3),(4.4,1.6)): k.box('Gate window',e+sd*(3+i*6),u,1.62,2.6,h,.1,NIGHT,SMOOTH,False)
    n=min(16,W_*.48);k.box('Gate name wall',c,top-1.2,2.1,n,4.6,.3,(26,40,84),SMOOTH,False);k.sign(c,top,2.35,n-.8,2,'PARAMOUNT LAND',WHITE);k.sign(c,top+2.2,2.35,n*.55,2,'IL LAGO',(244,206,90))
    r=min(w.rides,key=lambda q:q.distance(Point(x,y)));s=r.project(Point(x,y));w.keepout.append(LineString([k.at(l-22,0),k.at(rr+22,0)]).buffer(4));w.views.append(shapely.ops.substring(r,max(s-120,0),s).buffer(9))
def gantry(w,x,y):
    k,l,m0,m1,rr=spans(w,x,y);rr=rr if rr>m1 else m1
    for u in(6.6,8): k.box('Gantry beam',(l+rr)/2,u,0,rr-l+1,.25,.9,(214,216,216),METAL,False)
    for o in(l-.2,rr+.2): k.box('Gantry post',o,0,0,.45,8.2,.6,(200,202,204),METAL)
def market_fence(w,x,y,length=110):
    # the red, yellow and green railing on the median at Pasar Palmerah
    r=min(w.rides,key=lambda q:q.distance(Point(x,y)));s=r.project(Point(x,y));C=[(204,40,40),(236,184,40),(40,140,70)]
    for i in range(length//8):
        a,b=r.interpolate(s+i*8),r.interpolate(s+i*8+8);p=r.interpolate(s+i*8+4);k=Kit(w,p.x,p.y,(b.y-a.y),-(b.x-a.x))  # faces across the road
        o=next((v*.25 for sg in(1,) for v in range(6,60) if not w.roadway.intersects(Point(k.at(0,v*.25)).buffer(.05))),None)
        if o is not None and o<8:
            for j in(-1,1): k.box('Market fence',j*2,.95,o,3.7,1.1,.15,C[(i*2+(j>0))%3],METAL,False)
def build(w,places,roofs,landmarks,shape,roadway,wanted):
    w.shape,w.roadway,w.wanted=shape,roadway,wanted
    for l in landmarks:
        if not w.near(l['x'],l['y'],60): continue
        if l['kind']=='clock_tower': w.tower=(l['x'],l['y']);clock_tower(w,l['x'],l['y']);sutera_gate(w,*wanted(2508,-553))
        else: monument(w,l['x'],l['y'])
    for x,y,f in((1486,1151,tangsel_gate),(1428,1246,bronze_columns)):
        x,y=wanted(x,y)
        if w.near(x,y,25): f(w,x,y)
    for name,x,y,wall,glass,ink,extra,*more in BUILDINGS:
        x,y=wanted(x,y)
        if any((p[0],p[1]) in w.colour and g.contains(Point(x,y)) for g,p in w.boxes): continue  # part of a building that already has its look
        if w.near(x,y,200): dress(w,x,y,name,wall,glass,ink,extra=extra,**(more[0] if more else {}))
    for x,y,near,f in((-496,-1955,25,paramount_gate),(2625,1800,25,gantry),(18590,3599,25,market_fence),(5324.7,-46,150,transmart)):
        x,y=wanted(x,y)
        if w.near(x,y,near): f(w,x,y)
    if w.near(*wanted(4312,-33),15):
        x,y=w.spot(*wanted(4320,-44),6);k=Kit(w,x,y,-1,.35);k.box('Letter hedge',0,0,0,13,.7,1.6,(66,100,48),GRASS);k.sign(0,1.75,0,12,2.1,'GRAHA RAYA',WHITE)
        for r_ in(-5,0,5): k.pillar('Letter tree trunk',r_,0,-5,3.2,.35,(96,76,56));k.ball('Letter tree',r_,4.6,-5,4.6,(58,98,46),GRASS);w.keepout.append(Point(x,y).buffer(8))
    x,y=wanted(17178,4269)
    if w.near(x,y,5): anggrek_gate(w,x,y)
    if w.near(*wanted(17431,4384),5): syahdan(w,wanted)
    for r in w.rides: w.views.append(shapely.ops.substring(r,max(r.length-110,0),r.length).buffer(9))  # the finish arch stays in sight
    done=[];x,y=wanted(701,1209)
    if w.near(x,y,60): import gading_serpong;gading_serpong.station(w);done.append((x,y))
    for nm,x,y,kind,cat in places:
        x,y=wanted(x,y);t=nm.lower()
        if kind!='fuel' or 'hotdog' in t or not w.near(x,y,60) or any(math.dist((x,y),q)<75 for q in done): continue
        roof=min((q for q in roofs if math.dist(q[:2],(x,y))<48),key=lambda q:math.dist(q[:2],(x,y)),default=None)
        if not roof and w.paved.intersects(Point(x,y).buffer(3)): continue  # a loose point on a road, with no station roof near it, is not a station
        done.append((x,y))
        brand='shell' if 'shell' in t else 'bp' if 'bp' in t.split() or 'bp-akr' in t else 'pertamina';station(w,x,y,brand,nm,roof)
    x,y=wanted(669,1078)
    if w.near(x,y,40): kampung_gate(w,x,y)
    return w
