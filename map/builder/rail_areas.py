"""What stands around the stations of the commuter line: landmark buildings, trees, parking, stalls, bus stops, and the fittings inside each station.
Called by rail.py. Outlines and positions come from the map data. Colours and shapes near Palmerah, Kebayoran, Tanah Abang and Sudimara were
checked by eye against KartaView street photos; the rest are guesses. (x, y) is metres east and north, b.at_(name, dx, dy) counts from a station."""
import math,random
import shapely,shapely.affinity
from shapely.geometry import LineString,Point,Polygon
from shapely.strtree import STRtree
PLASTIC,CONCRETE,GLASS,METAL,NEON,BRICK,GRASS,WOOD=272,816,1568,1088,288,848,1280,512
BALL,CYL=0,2
WHITE,DARK,PANE=(238,238,234),(58,60,64),(104,134,152)

FULL=('Cisauk','Palmerah')   # drawn in full for 400 m around
EXTRA={'Cisauk':[(170,390,190)],'Palmerah':[(318,-282,130)],'Tanah Abang':[(25,175,135)]}   # and round these spots: the BSD terminal and market, the parliament hall
CITY={'Palmerah':460,'Kebayoran':300,'Tanah Abang':350}   # paved ground instead of grass

# ---- building pieces
def face(r,i):
    # middle, direction and length of side i of a rectangle, and the direction out of it
    c=list(r.exterior.coords);a,z=c[i%4],c[i%4+1];L=math.dist(a,z) or 1;u=((z[0]-a[0])/L,(z[1]-a[1])/L);m=((a[0]+z[0])/2,(a[1]+z[1])/2);o=r.centroid;n=(-u[1],u[0])
    if (m[0]-o.x)*n[0]+(m[1]-o.y)*n[1]<0: n=(-n[0],-n[1])
    return m,u,L,n
def boxes(b,q):
    import rail
    o=[z for z in(rail.trim(z,b.nogo,3) for z in rail.blocks(q)) if z is not None and not z.intersects(b.allrun)];return sorted((z for z in o if min(face(z,0)[2],face(z,1)[2])>=3),key=lambda z:-z.area)[:8]
def dims(z): m,u,L,_=face(z,0);W=face(z,1)[2];return z.centroid,u,L,W
def slab(b,name,z,h0,h1,grow=0,**k):
    c,u,L,W=dims(z);b.part('Rail buildings',name,c.x,c.y,(h0+h1)/2,(L+2*grow,h1-h0,W+2*grow),u,**{'mat':CONCRETE,**k})
def foot(b,z): return min(b.high(*p) for p in list(z.exterior.coords)[:4])-.4
def words(b,z,text,h,high,back,col=(255,255,255),sides=2,wide=None):
    # a name board on the longest faces
    for i in sorted(range(4),key=lambda i:-face(z,i)[2])[:sides]:
        m,u,L,n=face(z,i);b.part('Rail buildings','Sign',m[0]+n[0]*.25,m[1]+n[1]*.25,h,(min(L*.8,wide or high*len(text)*.62),high,.2),u,col=back,kids=b.both(text,col=col))
def tower(b,q,H,base,name,wall=WHITE,glass=PANE,style='flats',accent=None,crown=2.5):
    Z=boxes(b,q)
    if not Z: return False
    for i,z in enumerate(Z):
        c,u,L,W=dims(z);lo=foot(b,z);slab(b,name,z,lo,base+H,col=glass if style=='glass' else wall,solid=True)
        for k in range(1,int(H//(7 if style=='flats' else 10))+1):  # bands of windows, or floors between the glass
            h=k*(7 if style=='flats' else 10)-2
            if h+2<H: slab(b,'Window band' if style!='glass' else 'Floor band',z,base+h-(1.6 if style=='flats' else 2 if style=='office' else .4),base+h+(1.6 if style=='flats' else 2 if style=='office' else .4),grow=.12,col=glass if style!='glass' else wall,mat=GLASS if style!='glass' else CONCRETE)
        if style=='flats':  # piers that run up the long sides, as on most apartment towers here
            for j in (0,1,2,3):
                m,v,S,n=face(z,j)
                if S<12: continue
                for t in ([-.34,0,.34] if S>30 else [-.28,.28]): b.part('Rail buildings','Tower pier',m[0]+v[0]*S*t+n[0]*.35,m[1]+v[1]*S*t+n[1]*.35,base+H/2+.5,(2.2,H+1,.9),v,col=accent or wall,mat=CONCRETE)
        slab(b,'Roof edge',z,base+H,base+H+1,grow=.2,col=accent or wall)
        if i==0: b.part('Rail buildings','Roof house',c.x,c.y,base+H+1+crown/2,(L*.4,crown,W*.5),u,col=wall,mat=CONCRETE)
    return True
def low(b,q,H,base,name,wall=WHITE,roof=(134,70,54),bands=True,hip=False,glass=PANE):
    Z=boxes(b,q)
    if not Z: return False
    for z in Z:
        c,u,L,W=dims(z);slab(b,name,z,foot(b,z),base+H,col=wall,solid=True)
        if bands:
            for k in range(max(1,round(H/3.8))): h=base+k*3.8+1.9;slab(b,'Window band',z,h-.7,h+.7,grow=.1,col=glass,mat=GLASS)
        if hip: pitched(b,z,base+H,roof)
        else: slab(b,'Roof edge',z,base+H,base+H+.6,grow=.5,col=roof)
    return True
def pitched(b,z,h,col,rise=None,over=.8,mat=BRICK):
    c,u,L,W=dims(z)
    if L<W: L,W=W,L;u=(-u[1],u[0])
    r=rise or min(5,W*.28);n=(-u[1],u[0])
    for e in(-1,1): b.beam('Rail buildings','Pitched roof',(c.x,c.y,h+r),(c.x+n[0]*e*(W/2+over),c.y+n[1]*e*(W/2+over),h-over*r/W*2),L+over*2,.3,col=col,mat=mat,extend=.1)
    for e in(-1,1): b.part('Rail buildings','Gable',c.x+u[0]*e*(L/2-.2),c.y+u[1]*e*(L/2-.2),h+r*.3,(.3,r*.6,W*.55),u,col=(226,220,206),mat=CONCRETE)
def dome(b,x,y,h,r,col):
    b.part('Rail buildings','Dome',x,y,h+r*.35,(2*r,2*r,2*r),col=col,shape=BALL,mat=PLASTIC);b.part('Rail buildings','Dome tip',x,y,h+r*1.35+1,(.3,2.2,.3),col=(214,180,80),mat=METAL)
def minaret(b,x,y,h,top,col):
    b.part('Rail buildings','Minaret',x,y,h+top/2,(2.4,top,2.4),col=col,mat=CONCRETE);b.part('Rail buildings','Minaret balcony',x,y,h+top*.72,(3.4,.6,3.4),col=col,mat=CONCRETE);b.part('Rail buildings','Minaret balcony',x,y,h+top,(3.2,.6,3.2),col=col,mat=CONCRETE);dome(b,x,y,h+top,1.3,(70,140,90))
def mosque(b,q,H,base,name,wall=(232,232,220),col=(66,138,88),tall=False):
    Z=boxes(b,q)
    if not Z: return False
    z=Z[0];H=max(H,5)
    for y in Z[:3]: slab(b,name,y,foot(b,y),base+H,col=wall,solid=True);slab(b,'Window band',y,base+1.2,base+3,grow=.1,col=(70,120,90),mat=GLASS);slab(b,'Roof edge',y,base+H,base+H+.4,grow=.5,col=col)
    c,u,L,W=dims(z);dome(b,c.x,c.y,base+H+.4,min(L,W)*.26,col)
    if tall or q.area>300: p=list(z.exterior.coords)[0];o=((p[0]-c.x)*.12,(p[1]-c.y)*.12);minaret(b,p[0]-o[0],p[1]-o[1],base,24 if tall else 15,wall)
    return True
def temple(b,q,H,base,name):
    Z=boxes(b,q)
    if not Z: return False
    for z in Z[:2]: slab(b,name,z,foot(b,z),base+4.5,col=(176,44,38),solid=True);pitched(b,z,base+4.5,(196,120,44),2.2,1.4);slab(b,'Window band',z,base+3.6,base+4,grow=.1,col=(222,180,70))
    return True
def church(b,q,H,base,name):
    Z=boxes(b,q)
    if not Z: return False
    z=Z[0];slab(b,name,z,foot(b,z),base+6,col=(232,228,218),solid=True);pitched(b,z,base+6,(120,80,64));m,u,L,n=face(z,0 if face(z,0)[2]<face(z,1)[2] else 1)
    b.part('Rail buildings','Cross',m[0],m[1],base+11,(.25,2.6,.25),u,col=WHITE);b.part('Rail buildings','Cross',m[0],m[1],base+11.4,(1.5,.25,.25),u,col=WHITE);return True

# ---- landmarks, by the name on the map
def nusantara(b,q,H,base,name):
    # the parliament's plenary hall: a white drum under two green half shells that rise to a gap in the middle
    c=q.centroid;R=math.sqrt(q.area/math.pi)*.92;b.part('Rail buildings',name,c.x,c.y,base+4.5,(9.6,R*1.72,R*1.72),(0,1),math.pi/2,col=WHITE,mat=CONCRETE,solid=True,shape=CYL)
    for k in range(18): a=k*math.pi/9;b.part('Rail buildings','Drum column',c.x+math.cos(a)*R*.95,c.y+math.sin(a)*R*.95,base+4.3,(1,9,1),(math.cos(a),math.sin(a)),col=WHITE,mat=CONCRETE)
    ax=(math.cos(.7),math.sin(.7));n=(-ax[1],ax[0]);N=12;M=4
    def P(e,s,v):  # e: which half, s: along the ridge -1..1, v: 0 at the rim, 1 at the ridge
        w=math.sqrt(max(0,1-s*s));t=e*(1.5+(1-v)*w*R*1.02);h=8+(5+17*w)*math.sin(v*math.pi/2)**.9;return c.x+ax[0]*s*R*1.04+n[0]*t,c.y+ax[1]*s*R*1.04+n[1]*t,base+h
    for e in(-1,1):
        for i in range(N):
            s=-1+(i+.5)*2/N
            for j in range(M): b.beam('Rail buildings','Green shell',P(e,s,j/M),P(e,s,(j+1)/M),R*2.08/N+.5,.6,col=(74,132,104),mat=PLASTIC,extend=.35)
    return True
def pasar_palmerah(b,q,H,base,name):
    Z=boxes(b,q);H=17
    for z in Z:
        slab(b,name,z,foot(b,z),base+H,col=(236,238,238),solid=True)
        for k,(col,h) in enumerate((((70,176,86),4.6),((120,150,170),6.6),((70,176,86),8.8),((120,150,170),10.8))): slab(b,'Market band',z,base+h-(.5 if k%2==0 else .8),base+h+(.5 if k%2==0 else .8),grow=.5 if k%2==0 else .1,col=col,mat=CONCRETE)
        slab(b,'Market header',z,base+13.4,base+15.6,grow=.5,col=(44,98,190));slab(b,'Market roof',z,base+20,base+20.3,grow=1,col=(150,156,158),mat=METAL)
        for p in list(z.exterior.coords)[:4]: c=z.centroid;b.part('Rail buildings','Roof post',p[0]*.96+c.x*.04,p[1]*.96+c.y*.04,base+18.5,(.4,3,.4),col=(150,156,158),mat=METAL)
    words(b,Z[0],'PASAR PALMERAH',base+14.5,1.8,(44,98,190),sides=4);return True
def hotel(b,q,H,base,name):
    # the hotel tower beside the station, with its crane still up
    if not tower(b,q,H,base,name,style='glass',wall=(206,212,218),glass=(120,148,170)): return False
    c,u,L,W=dims(q.minimum_rotated_rectangle);x,y=c.x+u[0]*L*.3,c.y+u[1]*L*.3
    b.part('Rail buildings','Crane mast',x,y,base+H+9,(1.4,18,1.4),u,col=(226,178,40),mat=METAL);b.part('Rail buildings','Crane jib',x+u[0]*10,y+u[1]*10,base+H+17,(38,1.2,1.2),u,col=(226,178,40),mat=METAL);b.part('Rail buildings','Crane weight',x-u[0]*8,y-u[1]*8,base+H+16,(3,2.4,1.8),u,col=(120,120,118),mat=CONCRETE);return True
def canopy(b,q,H,base,name,h=4.5,col=(150,158,164),deck=False):
    # a roof on posts, or a street-high walkway under it
    for z in boxes(b,q):
        c,u,L,W=dims(z);top=base+h+(3.4 if deck else 0);slab(b,name or 'Canopy',z,top,top+.3,col=col,mat=METAL,solid=deck)
        if deck: slab(b,'Skybridge deck',z,base+h-.7,base+h,col=(196,194,188),solid=True);slab(b,'Skybridge side',z,base+h+.1,base+h+1.1,grow=.05,col=(132,178,204),mat=METAL)
        if L<W: L,W=W,L;u=(-u[1],u[0])
        n=max(2,round(L/14)+1)
        for i in range(n):
            for e in(-1,1): s=(i/(n-1)-.5)*L*.94;b.part('Rail buildings','Canopy post',c.x+u[0]*s-u[1]*e*W*.45,c.y+u[1]*s+u[0]*e*W*.45,(base+top)/2,(.35,top-base,.35),u,col=(176,180,184),mat=METAL,solid=True)
    return True
def intermoda(b,q,H,base,name):
    # an open market hall: long vaulted roof on columns, stalls below
    z=q.minimum_rotated_rectangle;c,u,L,W=dims(z)
    if L<W: L,W=W,L;u=(-u[1],u[0])
    base=max(b.high(*p) for p in list(z.exterior.coords)[:4]+[(c.x,c.y)])+.3;n=(-u[1],u[0]);P=lambda s,t,h:(c.x+u[0]*s+n[0]*t,c.y+u[1]*s+n[1]*t,base+h);b.part('Rail buildings',name,c.x,c.y,base-.8,(L,1.6,W),u,col=(196,192,184),mat=CONCRETE,solid=True)
    pts=[(-.5,6.5),(-.3,9.6),(-.1,11),(.1,11),(.3,9.6),(.5,6.5)]
    for (a,h0),(e,h1) in zip(pts,pts[1:]):
        for k in(-1,1): b.beam('Rail buildings','Market roof',P(k*L/4,a*(W+4),h0),P(k*L/4,e*(W+4),h1),L/2-1.5,.3,col=(236,236,232) if abs(a+e)<.3 else (176,132,88),mat=METAL,extend=.15)
    for i in range(9):
        for e in(-1,1): b.part('Rail buildings','Market column',*P((i/8-.5)*L*.96,e*W*.46,3.6),(.7,7,.7),u,col=(176,132,88),mat=WOOD,solid=True)
    rnd=random.Random(3)
    for i in range(12):
        for t in(-.28,0,.28): b.part('Rail buildings','Market stall',*P((i/11-.5)*L*.86,t*W,.85),(9,1.4,4),u,col=rnd.choice([(202,196,184),(120,170,120),(220,170,90),(190,90,70)]),mat=PLASTIC,solid=True)
    for e in(-1,1): x,y,h=P(0,e*(W/2+2.2),7.2);b.part('Rail buildings','Sign',x,y,h,(34,2,.3),u,col=(176,132,88),kids=b.both('PASAR MODERN INTERMODA'))
    return True
def old_house(b,q,H,base,name):
    z=q.minimum_rotated_rectangle;slab(b,name,z,foot(b,z),base+4,col=(240,236,224),solid=True);pitched(b,z,base+4,(150,78,56),4.2,2.4)
    for i in range(4):
        m,u,L,n=face(z,i)
        for t in(-.4,-.13,.13,.4): b.part('Rail buildings','Veranda post',m[0]+u[0]*L*t+n[0]*2,m[1]+u[1]*L*t+n[1]*2,base+1.6,(.2,3.2,.2),u,col=WHITE,mat=WOOD)
    return True
def office(name_,**k):
    def f(b,q,H,base,name): r=low(b,q,H,base,name,hip=True,**k);Z=boxes(b,q);words(b,Z[0],name_,base+H-.9,1.1,(30,80,60)) if r else None;return r
    return f
T=lambda **k:lambda b,q,H,base,name:tower(b,q,H,base,name,**k)
L_=lambda **k:lambda b,q,H,base,name:low(b,q,H,base,name,**k)
SG=dict(wall=(238,238,234),accent=(222,222,216))  # Serpong Garden and Cisauk Point
def board(f,text,h,high,back,col=(255,255,255)):
    def g(b,q,H,base,name): r=f(b,q,H,base,name);Z=boxes(b,q);words(b,Z[0],text,base+(H+h if h<=0 else h),high,back,col) if r and Z else None;return r
    return g
LANDMARKS={
 'Gedung Nusantara':nusantara,'Gedung Nusantara I':T(style='office',wall=(230,230,226)),'Gedung Nusantara II':L_(wall=(232,232,228),roof=(200,200,196)),'Gedung Nusantara III':T(style='office',wall=(232,232,228)),
 'Gedung Nusantara IV':L_(wall=(232,232,228),roof=(74,132,104)),'Gedung Nusantara V':L_(wall=(232,232,228),roof=(74,132,104)),'Sekretariat Jenderal DPR RI':T(style='office',wall=(232,232,228)),
 'Gedung Kompas':board(T(style='glass',wall=(214,220,226),glass=(66,104,146)),'KOMPAS',-2,3,(30,80,150)),'Gedung KOMPAS':L_(wall=(206,202,194),roof=(120,122,126)),'Kompas Gramedia':board(L_(wall=(214,206,192),roof=(120,84,66)),'KOMPAS GRAMEDIA',4.4,1.6,(30,80,150)),
 'Bentara Budaya Jakarta':L_(wall=(224,214,196),roof=(132,72,54),hip=True),'Tribunnews':board(L_(wall=(220,224,228)),'TRIBUN',4,1.3,(30,90,170)),
 'Pasar Palmerah':pasar_palmerah,'Apartemen Permata Senayan':T(wall=(232,224,206),accent=(206,190,164)),'Perkantoran Karindra':L_(wall=(224,226,228),roof=(130,134,140)),
 'Gedung II Manggala Wanabakti':L_(wall=(214,206,190),roof=(120,72,52)),'Gedung V Manggala Wanabakti':L_(wall=(214,206,190),roof=(120,72,52),hip=True),'Gedung IV Manggala Wanabakti':T(style='office',wall=(206,196,178)),'Gedung VII Manggala Wanabakti':T(style='office',wall=(206,196,178)),
 'Kementerian Lingkungan Hidup dan Kehutanan RI':T(style='office',wall=(206,196,178)),'Museum Kehutanan':office('MUSEUM KEHUTANAN',wall=(200,180,150),roof=(112,66,48)),'Auditorium Rimbawan':L_(wall=(206,196,178),roof=(112,66,48),hip=True),
 'BNI':board(L_(wall=(238,238,236),roof=(0,110,120)),'BNI',7,1.6,(0,110,120)),
 'Tower Amethyst':T(**SG),'Tower Sapphire':T(**SG),'Tower Emerald':T(**SG),'Tower Cattleya':T(**SG),'Tower Bellerosa':T(**SG),'Pasar Modern Intermoda':intermoda,'Rumah Tua Cisauk':old_house,
 'Kantor Kecamatan Cisauk':office('KANTOR KECAMATAN CISAUK',wall=(238,234,220),roof=(150,78,56)),'Gedung Serbaguna Kecamatan Cisauk':office('GEDUNG SERBAGUNA',wall=(238,234,220),roof=(150,78,56)),
 'Alfamart':board(L_(wall=(238,238,236),roof=(200,40,44)),'Alfamart',3.2,1.1,(200,40,44)),'Indomaret':board(L_(wall=(238,238,236),roof=(30,90,170)),'Indomaret',3.2,1.1,(30,90,170)),
 'Warteg Bahari Stasiun Cisauk':board(L_(wall=(236,226,200)),'WARTEG BAHARI',3.2,1,(40,130,80)),
 'Pasar Kebayoran Lama':board(L_(wall=(224,212,190),roof=(70,110,150)),'PASAR KEBAYORAN LAMA',12.6,1.8,(40,90,160)),
 'Tower Vanda':T(wall=(236,234,228),accent=(90,120,150)),'Tower Violet':T(wall=(236,234,228),accent=(90,120,150))}
def landmark(b,B,q,H,base,name,at):
    """Draws a building that has more to it than a plain box. False if there is nothing special about it."""
    if at=='Rawa Buntu' and name=='Tower Cattleya': return tower(b,q,H,base,name,wall=(236,234,228),accent=(90,120,150))
    if name in LANDMARKS: return LANDMARKS[name](b,q,H,base,name)
    c=B['class'];n=name or ''
    if c=='mosque' or n.startswith(('Masjid','Musala','Musola','Mushola')): return mosque(b,q,H,base,n or 'Masjid',tall='Al Falah' in n)
    if c=='temple' or n.startswith(('Klenteng','Vihara')): return temple(b,q,H,base,n)
    if c=='church' or n.startswith('Gereja'): return church(b,q,H,base,n)
    if at=='Palmerah' and B['num_floors']==30 and not name: return hotel(b,q,H,base,'Hotel tower')
    if n=='Tanah Abang Skybridge': return canopy(b,q,H,base,n,5.6,(132,178,204),deck=True)
    if c=='roof': return canopy(b,q,H,base,n)
    if n.startswith(('SD','SMP','SMA','TK ')): return low(b,q,max(H,7),base,n,wall=(238,232,214),roof=(160,74,54),hip=True)
    if H>40: return tower(b,q,H,base,n or 'Tower',wall=(226,222,212))
    return False

# ---- things on the ground
class Yard:
    """Places props where nothing else stands."""
    def __init__(s,b):
        s.b=b;s.t=STRtree(b.built) if b.built else None;s.used=[];s.rnd=random.Random(11)
        s.road=shapely.union_all([LineString(r['points']).buffer(b.width(r)/2+.2,quad_segs=2) for r in b.R['roads'] if not r['bridge'] and not r['tunnel']]);shapely.prepare(s.road);shapely.prepare(b.block)
    def free(s,g,roads=True): return not(s.b.block.intersects(g) or s.road.intersects(g) and (roads or s.road.intersection(g).area>.05*g.area) or (s.t is not None and len(s.t.query(g,predicate='intersects'))) or any(g.intersects(u) for u in s.used)) and s.b.zone.contains(g)
    def p(s,name,x,y,h,size,u=(1,0),**k): s.b.part('Rail props',name,x,y,h,size,u,**k)
    def spot(s,x,y,u,L,W,roads=True,keep=True):
        g=Polygon([(x+u[0]*a-u[1]*c,y+u[1]*a+u[0]*c) for a,c in((-L/2,-W/2),(L/2,-W/2),(L/2,W/2),(-L/2,W/2))])
        if not s.free(g,roads): return False
        if keep: s.used.append(g)
        return True
    def tree(s,x,y,size=1,palm=False):
        if not s.spot(x,y,(1,0),1.6,1.6): return False
        h=s.b.high(x,y);k=size*s.rnd.uniform(.85,1.2)
        if palm:
            s.p('Palm trunk',x,y,h+3.4*k,(.35,6.8*k,.35),col=(140,124,100),mat=WOOD,solid=True)
            for i in range(2): a=i*math.pi/2+k;s.p('Palm leaves',x,y,h+6.8*k,(5.4*k,.12,1),(math.cos(a),math.sin(a)),col=(70,120,60),mat=GRASS)
            return True
        if s.b.block.intersects(Point(x,y).buffer(2.4*k)) or s.b.flyspans+s.b.above and shapely.dwithin(s.b.flyspans+s.b.above,Point(x,y),2.4*k).any(): return False  # its crown would reach into a platform, a walkway or a hall
        c=max(4.9*k,3.3+2.4*k)  # high enough to walk and ride under
        s.p('Tree trunk',x,y,h+(c-1.6*k)/2,(.45,c-1.6*k,.45),col=(104,84,66),mat=WOOD,solid=True);s.p('Tree crown',x,y,h+c,(4.8*k,)*3,col=s.rnd.choice([(62,104,50),(72,116,56),(54,94,48)]),mat=GRASS,shape=BALL)
        if size>=1.2: a=s.rnd.uniform(0,6.28);s.p('Tree crown',x+1.7*math.cos(a),y+1.7*math.sin(a),h+c+1.2*k,(3.8*k,)*3,col=(66,110,52),mat=GRASS,shape=BALL)
        return True
    def lamp(s,x,y,u,twin=False):
        if not s.spot(x,y,u,.6,.6): return
        h=s.b.high(x,y);s.p('Street lamp',x,y,h+4,(.16,8,.16),u,col=(226,228,228),mat=METAL);s.p('Street lamp',x-(0 if twin else u[1]),y+(0 if twin else u[0]),h+8,(.25,.12,2.6 if not twin else 4),u,col=(226,228,228),mat=METAL)
    BIKES=[(180,36,40),(40,44,52),(230,230,228),(40,90,160),(90,94,100),(30,120,70)]
    def bikes(s,x,y,u,n,riders=0):
        # a row of parked motorbikes: u runs along the row
        v=(-u[1],u[0]);k=0
        for i in range(n):
            a=(i-(n-1)/2)*.9;X,Y=x+u[0]*a,y+u[1]*a
            if not s.spot(X,Y,v,1.9,.6): continue
            h=s.b.high(X,Y)+.1;k+=1;c=s.rnd.choice(s.BIKES);s.p('Parked bike',X,Y,h+.75,(1.2,.38,.34),v,col=c)
            s.p('Parked bike',X,Y,h+.27,(1.75,.65,.12),v,col=(34,34,36))
            if i<riders: s.p('Ojol jacket',X-v[0]*.15,Y-v[1]*.15,h+1.25,(.35,.7,.5),v,col=(34,150,70));s.p('Ojol helmet',X-v[0]*.12,Y-v[1]*.12,h+1.75,(.32,)*3,col=(34,150,70),shape=BALL)
        return k
    def van(s,x,y,u,col,roads=False,tall=1.9,length=4.1,name='Angkot'):
        if not s.spot(x,y,u,length+.4,2,roads): return False
        h=s.b.high(x,y)+.12;s.p(name,x,y,h+.75,(length,.9,1.65),u,col=col,solid=True);s.p(name,x-u[0]*.25,y-u[1]*.25,h+1.45,(length-.8,.55,1.55),u,col=(44,52,60),mat=GLASS);s.p(name,x-u[0]*.25,y-u[1]*.25,h+tall-.1,(length-.7,.16,1.6),u,col=col)
        for e in(-1,1): s.p('Wheels',x+u[0]*e*length*.31,y+u[1]*e*length*.31,h+.3,(.6,.6,1.7),u,col=(28,28,30))
        return True
    def cart(s,x,y,u,col=None):
        if not s.spot(x,y,u,2,1.2): return False
        h=s.b.high(x,y)+.1;c=col or s.rnd.choice([(200,60,50),(60,120,190),(230,180,60),(70,150,90)]);s.p('Food cart',x,y,h+.75,(1.7,.9,.8),u,col=c,mat=WOOD,solid=True);s.p('Cart wheel',x,y,h+.15,(.5,.5,.86),u,col=(34,34,36));s.p('Umbrella pole',x,y,h+1.7,(.07,1.3,.07),u,col=(220,220,220),mat=METAL)
        s.p('Umbrella',x,y,h+2.35,(2.3,.14,2.3),u,col=s.rnd.choice([(210,50,50),(60,110,190),(240,200,70),(230,120,50)]));return True
    def tent(s,x,y,u):
        if not s.spot(x,y,u,3,2): return False
        h=s.b.high(x,y)+.1;s.p('Market tent',x,y,h+2.2,(3.1,.1,2.4),u,roll=.16,col=s.rnd.choice([(40,90,190),(40,90,190),(230,120,40)]));[s.p('Market tent post',x+u[0]*e,y+u[1]*e,h+1.1,(.08,2.2,.08),u,col=(150,154,158),mat=METAL) for e in(-1.45,1.45)];s.p('Market table',x,y,h+.45,(2.8,.9,1.2),u,col=s.rnd.choice([(230,180,60),(120,170,70),(200,90,60),(160,130,100)]),solid=True);return True
    def stop(s,x,y,u,text):
        if not s.spot(x,y,u,5.4,1.8): return False
        h=s.b.high(x,y);n=(-u[1],u[0]);s.p('Bus stop',x,y,h+2.6,(5,.15,2),u,col=(60,90,140),mat=METAL);s.p('Bus stop bench',x,y,h+.5,(4.6,.12,.5),u,col=(190,194,198),mat=METAL);s.p('Bus stop back',x+n[0]*.8,y+n[1]*.8,h+1.35,(4.6,2.3,.08),u,col=(170,196,208),mat=GLASS,clear=.5)
        for e in(-1,1): s.p('Bus stop post',x+u[0]*e*2.3,y+u[1]*e*2.3,h+1.3,(.12,2.6,.12),u,col=(60,90,140),mat=METAL)
        s.p('Sign',x-n[0]*.95,y-n[1]*.95,h+2.55,(4.4,.45,.1),u,col=(24,70,130),kids=s.b.both(text));return True
    def pylon(s,x,y,h_=34):
        if not s.spot(x,y,(1,0),4,4): return False
        h=s.b.high(x,y);P=lambda e,f,z:(x+e*2.6*(1-z/h_*.85),y+f*2.6*(1-z/h_*.85),h+z)
        for e,f in((-1,-1),(1,-1),(1,1),(-1,1)): s.b.beam('Rail props','Pylon',P(e,f,0),P(e,f,h_),.3,.3,col=(168,172,176),mat=METAL)
        for i in range(3):
            for (a,c),(d,e) in zip(((-1,-1),(1,-1),(1,1),(-1,1)),((1,-1),(1,1),(-1,1),(-1,-1))): s.b.beam('Rail props','Pylon',P(a,c,i*10),P(d,e,i*10+10),.18,.18,col=(168,172,176),mat=METAL)
        for z in(22,27,32): s.p('Pylon arm',x,y,h+z,(9,.3,.3),(.55,-.83),col=(168,172,176),mat=METAL)
        return True
    def person(s,x,y,h,u):
        c=s.rnd.choice([(60,90,140),(170,60,60),(230,228,220),(70,120,90),(210,170,80),(120,90,140),(50,52,58)]);b=s.b
        b.part('Rail people','Legs',x,y,h+.4,(.26,.8,.36),u,col=s.rnd.choice([(40,44,56),(74,66,58),(50,60,90)]));b.part('Rail people','Body',x,y,h+1.1,(.28,.62,.46),u,col=c)
        if s.rnd.random()<.4: b.part('Rail people','Hijab',x,y,h+1.55,(.34,)*3,u,col=s.rnd.choice([(200,170,160),(60,60,70),(170,190,200),(150,110,120)]),shape=BALL)
        else: b.part('Rail people','Head',x,y,h+1.55,(.28,)*3,u,col=(176,130,96),shape=BALL)
def along(l,step,start=0):
    d=start
    while d<l.length: a,z=l.interpolate(max(0,d-1)),l.interpolate(min(l.length,d+1));L=a.distance(z) or 1;q=l.interpolate(d);yield d,q.x,q.y,((z.x-a.x)/L,(z.y-a.y)/L);d+=step

# ---- each station's surroundings
VANS={'Palmerah':[(126,196,214)],'Sudimara':[(236,236,232)],'Kebayoran':[(60,130,190),(200,50,46)],'Tanah Abang':[(126,196,214)],'Cisauk':[(236,236,232),(60,110,190)],'Rawa Buntu':[(60,110,190)],'Serpong':[(236,236,232),(60,130,190)]}
SHOPS={  # small businesses at their places on the map
 'Palmerah':[('Martabak Raja',-104,103),('Proking Motor',-98,130),('Sumber Jaya Motor',-118,148),('CFC',-144,125),('Abadi Bird',-102,70),('Diton Pitstop',-99,74),('Bubur Ayam Special 77',-77,68),('Pacak Pondok Pasaman',-107,54),('Optik Karina',-98,46),('Panorama Futsal',-108,-129),('JNE',-124,170)],
 'Cisauk':[('Buka Botol BSD',-140,36),('Puskesmas Cisauk',16,92),('RumahBeton',61,208),('Citra Garden Serpong',199,-30),('Sanggar Baca Alam Cisauk',-73,182)],
 'Sudimara':[('Toko Mas Laris Jaya',-54,87),('Kimmy Happy Cafe',-69,21),('DAN+DAN',-67,27),('Nasgor Bang Kumis',-21,22),('Aa Clothing',-60,-83)],
 'Kebayoran':[('Kopi Buatan Orang Rumah',14,-67),('Bakso Malang Mbah Ijo',27,-18),('Warkop Babay',-28,8)],'Rawa Buntu':[('Ji-One Motoshop',1,-17),('Bali House Serpong',-53,4)],'Tanah Abang':[('Gumarang Jaya',24,-99),('Suryamas Express',18,51),('Mira Kantin',79,-43)],'Pondok Ranji':[('Alfamart',5,32)]}
def shopfronts(b,y,st,fronts,limit):
    # awnings and shutters on the small buildings that face a street, with a name where the map has one
    n=st['name'];names=[(t,st['at'][0]+dx,st['at'][1]+dy) for t,dx,dy in SHOPS.get(n,[])];C=[]
    roads=[(LineString(r['points']),b.width(r)/2) for r in b.R['roads'] if not r['bridge'] and not r['tunnel'] and LineString(r['points']).distance(Point(st['at']))<340]
    for z,h,base in fronts:
        c=z.centroid;d=c.distance(Point(st['at']))
        if d>(320 if n in FULL else 160) or h>9 or not roads: continue
        best=None
        for i in range(4):
            m,u,L,o=face(z,i)
            if L<3.5: continue
            q=Point(m[0]+o[0]*3,m[1]+o[1]*3);g=min(l.distance(q)-w for l,w in roads)
            if best is None or g<best[0]: best=(g,m,u,L,o)
        if best and best[0]<5: C.append((d,best,z,base))
    C.sort(key=lambda c:c[0]);sg={}
    for t,x,w in names:
        k=min((c for c in C if id(c[2]) not in sg),key=lambda c:c[2].distance(Point(x,w)),default=None)
        if k and k[2].distance(Point(x,w))<30: sg[id(k[2])]=t
    for i,(d,(g,m,u,L,o),z,base) in enumerate(C):
        t=sg.get(id(z))
        if i>=limit and not t: continue
        w=min(L*.86,7);h=base+.1;x,w_=m[0]+o[0]*.12,m[1]+o[1]*.12
        b.part('Rail buildings','Shutter',x,w_,h+1.25,(w,2.4,.2),u,col=y.rnd.choice([(90,130,170),(150,154,158),(180,120,70),(80,140,110),(70,70,74)]),mat=METAL);b.part('Rail buildings','Awning',m[0]+o[0]*.8,m[1]+o[1]*.8,h+2.75,(w+.4,.1,1.6),u,col=y.rnd.choice([(190,60,50),(60,110,170),(90,140,90),(160,160,160),(220,160,60)]),mat=METAL)
        if t: b.part('Rail buildings','Sign',m[0]+o[0]*.3,m[1]+o[1]*.3,h+3.5,(min(w,5.5),1,.2),u,col=y.rnd.choice([(200,50,44),(30,90,160),(40,120,70)]),kids=b.both(t))
def streets(b,y,st):
    # trees, lamps, pavements and lane marks along the streets
    n=st['name'];big=n in FULL;R=330 if big else 165;c=Point(st['at']).buffer(R);lush={'Palmerah':11,'Rawa Buntu':12,'Jurangmangu':14,'Cisauk':20,'Kebayoran':18,'Tanah Abang':30,'Pondok Ranji':20}.get(n,26)
    for r in b.R['roads']:
        if r['bridge'] or r['tunnel'] or r['kind'] in('motorway','service','living_street') or (r['kind']=='residential' and not big): continue
        l=LineString(r['points']).intersection(c)
        for l in [g for g in getattr(l,'geoms',[l]) if g.geom_type=='LineString' and g.length>12]:
            w=b.width(r)/2;main=r['kind'] in('trunk','primary','secondary')
            if main and big and not b.mapped(l):
                other=shapely.union_all([LineString(q['points']).buffer(b.width(q)/2+.3,quad_segs=2) for q in b.R['roads'] if q is not r and LineString(q['points']).distance(l)<8]+[b.block])
                for e in(-1,1):
                    k=l.simplify(.4).parallel_offset(w+1.4,'left' if e>0 else 'right') if l.length>5 else None
                    k=k.difference(other) if k is not None else None
                    for g in getattr(k,'geoms',[k]) if k is not None else []:
                        if g.geom_type!='LineString' or g.length<4: continue
                        cs=list(g.simplify(.4).coords)
                        for a,z in zip(cs,cs[1:]): b.lay('Rail roads','Pavement',a,z,2.4,.5,.24,col=(150,92,80) if n=='Palmerah' else (168,166,160),extend=.3);b.lay('Rail roads','Guide line',a,z,.35,.1,.26,col=(224,184,60),extend=.1) if n=='Palmerah' else None
            for d,x,w_,u in along(l,lush if main or r['kind']=='tertiary' else lush*2,5):
                for e in(-1,1):
                    o=w+(3.1 if main and big else 1.3);X,Y=x-u[1]*e*o,w_+u[0]*e*o;y.tree(X,Y,1.25 if n in('Palmerah','Jurangmangu') else 1,palm=y.rnd.random()<(.12 if n=='Palmerah' else .2))
            if main:
                for d,x,w_,u in along(l,36,18): y.lamp(x-u[1]*(w+.5),w_+u[0]*(w+.5),(-u[0],-u[1]))
                if not r['one'] or w>3:
                    for d,x,w_,u in along(l,12,6): b.part('Rail roads','Lane mark',x,w_,b.high(x,w_)+.16,(3,.04,.14),u,col=(236,236,232)) if big and not b.mapped(l) else None
def parking(b,y,st):
    c=Point(st['at']);n=st['name'];big=n in FULL;left={'Palmerah':46,'Cisauk':60,'Kebayoran':34,'Sudimara':30}.get(n,26);cars=16 if big else 8
    P=sorted((q for q in b.R['spots'] if q['kind'] in('parking','motorcycle_parking') and 'area' in q and Polygon(q['area']).distance(c)<(420 if big else 150)),key=lambda q:Polygon(q['area']).distance(c))
    for q in P:
        g=Polygon(q['area']).buffer(-1)
        if g.is_empty: continue
        r=g.minimum_rotated_rectangle;m,u,L,o=face(r,0);W=face(r,1)[2]
        if L<W: L,W=W,L;u=(-u[1],u[0])
        cc=r.centroid;v=(-u[1],u[0]);bike=q['kind'].startswith('motor');step=4.4 if bike else 9;k=-W/2+1.5
        while k<W/2 and (left if bike else cars)>0:
            for a in range(-int(L//2),int(L//2),14 if bike else 6):
                x,z=cc.x+u[0]*(a+4)+v[0]*k,cc.y+u[1]*(a+4)+v[1]*k
                if not g.contains(Point(x,z)): continue
                if bike and left>0: left-=y.bikes(x,z,u,min(10,left))
                elif not bike and cars>0 and y.rnd.random()<.6: cars-=y.van(x,z,v,y.rnd.choice([(230,230,228),(40,42,46),(150,154,160),(120,30,34),(200,202,204)]),roads=True,tall=1.75,name='Parked car')
            k+=step
    return left
def forecourt(b,y,st,left):
    # angkots, ojol riders, food carts and the rest of the parked bikes on the street side of the station
    n=st['name'];d=st['d'];near=Point(st['at']).buffer(150);v=VANS.get(n,[(60,110,190)]);cnt=dict(van=5 if n in('Palmerah','Sudimara','Kebayoran','Cisauk') else 3,cart=9 if n in('Palmerah','Cisauk','Sudimara') else 5,ojol=2)
    S=[]
    for r in b.R['roads']:
        if r['bridge'] or r['tunnel'] or r['kind']=='motorway': continue
        l=LineString(r['points']).intersection(near)
        for g in getattr(l,'geoms',[l]):
            if g.geom_type=='LineString' and g.length>8:
                for a,x,z,u in along(g,7,4): S.append((Point(x,z).distance(Point(st['door'])),x,z,u,b.width(r)/2))
    S.sort(key=lambda s:s[0])
    for i,(dd,x,z,u,w) in enumerate(S):
        for e in(-1,1):
            P=lambda o:(x-u[1]*e*o,z+u[0]*e*o);k=y.rnd.random()
            if cnt['ojol'] and y.bikes(*P(w+1.5),u,6,riders=4): cnt['ojol']-=1
            elif cnt['cart'] and k<.55 and y.cart(*P(w+1),u): cnt['cart']-=1
            elif cnt['van'] and k<.8 and y.van(*P(w+1.4),(u[0]*-e,u[1]*-e),y.rnd.choice(v),roads=False): cnt['van']-=1
            elif left>0 and k>.7: left-=y.bikes(*P(w+1.4),u,min(6,left))
    # a sign by the way in
    for dd,x,z,u,w in S[:12]:
        p=(x-u[1]*(w+1.2),z+u[0]*(w+1.2))
        if y.spot(*p,u,1,1): h=b.high(*p);y.p('Station sign post',*p,h+2,(.25,4,.25),u,col=(90,94,100),mat=METAL);b.part('Rail props','Sign',*p,h+4.3,(4,1.3,.2),u,col=(236,238,240),kids=b.both('Stasiun '+n,col=(30,60,130)));break
def fittings(b,y,st,look):
    """Inside the station: boards, bins, vending machines and people waiting on every platform."""
    f='Station '+st['name'];b.hb=b.bed(*st['at']);W=b.E.side(st['d'],b.W.line) or 4;rnd=y.rnd;J=0;P=1.45
    for cs in st['pl']:
        mid=cs[len(cs)//2];span=(cs[0][0],cs[-1][0]);cut=[h for h in b.halls_s if h[0]<span[1] and h[1]>span[0] and h[2]<mid[2] and h[3]>mid[1]]
        def row(d): return min(cs,key=lambda c:abs(c[0]-d))
        def clear(d): return all(not a-15<d<e+15 for a,e,_,_ in cut)
        for face_,on,sg in((1,mid[3],1),(2,mid[4],-1)):
            if not on: continue
            J+=1;t=mid[face_]-sg*1.6;east=abs(t)<abs(t-W) if abs(t)<9 or abs(t-W)<9 else st['name']!='Tanah Abang' and t<W;to='Tanah Abang' if east else 'Rangkasbitung'
            if st['name']=='Tanah Abang': J={0:5,1:6,2:3,3:4}[min(range(4),key=lambda i:abs(t+(0,9,17,27)[i]))]
            spots=[span[0]+(span[1]-span[0])*k for k in(.22,.78,.1,.9,.04,.96,.35,.65)];good=[d for d in spots if clear(d)]
            for d in(good or spots)[:2]:
                c=row(d);x,z=b.E.on(d,c[face_]+sg*1.9);u=b.E.at(d)[2];b.part(f,'Train board',x,z,b.hb+P+2.75,(3.4,.75,.16),(-u[1],u[0]),col=(20,22,26),kids=b.both(f'Jalur {J}   {to if J not in(3,4) or st['name']!='Tanah Abang' else 'Lin Cikarang'}',col=(255,176,40)));b.part(f,'Sign rod',x,z,b.hb+P+(3.24 if look['canopy']=='flat' else 3.45),(.06,.28 if look['canopy']=='flat' else .7,.06),u,col=(120,124,128),mat=METAL)
        n=0
        for i,c in enumerate(cs[1:-1]):
            d=c[0]+4;wide=c[2]-c[1]
            if not clear(d): continue
            isl=c[3] and c[4];back=(c[1]+c[2])/2 if isl else (c[1]+.75 if c[4] else c[2]-.75);sg=1 if c[4] and not isl else -1
            if i%4==2: b.box(f,'Bin',d-.6,d-.1,back-.25,back+.25,P,P+.9,col=(60,140,80));b.box(f,'Bin',d,d+.5,back-.25,back+.25,P,P+.9,col=(230,180,50))
            if i%5==3: b.box(f,'Vending machine',d+2,d+3,back-.4,back+.4,P,P+1.9,col=rnd.choice([(200,40,44),(40,90,170)]),solid=True)
            if n<7 and rnd.random()<.8:
                for _ in range(rnd.choice([1,2])):
                    n+=1;t=back+(rnd.uniform(.8,max(.9,wide-2.6)) if not isl else rnd.uniform(-1,1))*(sg if not isl else 1);t=min(max(t,c[1]+(1.4 if c[3] else .5)),c[2]-(1.4 if c[4] else .5));x,z=b.E.on(d+rnd.uniform(-5,5),t);u=b.E.at(d)[2];y.person(x,z,b.hb+P,(-u[1]*sg,u[0]*sg))
def hall_people(b,y,st):
    for s0,s1,t0,t1 in b.halls_s:
        if s1-s0<20 or t1-t0<14 or not s0-5<st['d']+60 or not s1+5>st['d']-120: continue
        for _ in range(6): d,t=y.rnd.uniform(s0+4,s1-4),y.rnd.uniform(t0+4,t1-4);x,z=b.E.on(d,t);a=y.rnd.uniform(0,6.28);y.person(x,z,b.hb+7.2,(math.cos(a),math.sin(a))) if (d,t) and st['name'] in('Cisauk','Serpong','Kebayoran','Palmerah','Tanah Abang') else None
def cisauk(b,y,st):
    X,Y=st['at'];A=lambda dx,dy:(X+dx,Y+dy)
    # BSD's shuttle terminal below the skywalk
    for i in range(3):
        for off in(0,14): 
            x,z=A(210+i*4-off,345-i*14);h=b.high(x,z);y.p('Terminal roof',x,z,h+4.4,(12,.25,5),(.25,-.97),col=(236,238,240),mat=METAL);y.p('Terminal post',x,z,h+2.1,(.35,4.3,.35),col=(176,132,88),mat=METAL,solid=True)
        y.van(*A(203+i*4,345-i*14),(.25,-.97),(240,240,238),roads=True,tall=2.9,length=8,name='Shuttle bus')
    x,z=A(222,352);h=b.high(x,z);b.part('Rail props','Sign',x,z,h+5.2,(16,1.4,.3),(.25,-.97),col=(40,120,90),kids=b.both('TERMINAL INTERMODA BSD CITY'))
    for i in range(14): y.tree(*A(-10+18*(i%7),140+(i//7)*76),1)       # round the sports field
    import rail
    x,y_=A(-1,178);z=rail.trim(shapely.box(x-43,y_-30,x+43,y_+30),b.nogo)  # beside the streets, not across them
    if z is not None: x0,y0,x1,y1=z.bounds;b.part('Rail props','Sports field',(x0+x1)/2,(y0+y1)/2,b.high((x0+x1)/2,(y0+y1)/2)+.12,(x1-x0,.1,y1-y0),(1,0),col=(104,146,78),mat=GRASS)
    x,z=A(-56,190);h=b.high(x,z);y.p('Radio mast',x,z,h+21,(1,42,1),col=(200,70,60),mat=METAL)
def palmerah(b,y,st):
    X,Y=st['at'];A=lambda dx,dy:(X+dx,Y+dy)
    # parliament's white fence with green panels, along the street on the east side
    L=[LineString(r['points']) for r in b.R['roads'] if r['name']=='Jalan Tentara Pelajar' and not r['bridge'] and not r['tunnel']]
    for l in L:
        for d,x,z,u in along(l,8,4):
            dx,dz=x-X,z-Y
            if not -330<dz<20: continue
            v=(u[1],-u[0]) if u[1]>0 else (-u[1],u[0])   # east of the street
            p=(x+v[0]*11,z+v[1]*11)
            if y.spot(*p,u,7.6,.5): h=b.high(*p);y.p('Parliament fence',*p,h+.6,(8,1.2,.4),u,col=(232,230,222),mat=CONCRETE,solid=True);y.p('Parliament fence',*p,h+1.9,(6.8,1.5,.08),u,col=(30,120,90),mat=METAL);y.p('Parliament fence',p[0]+u[0]*3.8,p[1]+u[1]*3.8,h+1.6,(.6,3.2,.6),u,col=(236,234,226),mat=CONCRETE)
    # direction signs over the street
    for r in b.R['roads']:
        l=LineString(r['points'])
        if r['name'] in('Jalan Tentara Pelajar',) and not r['bridge'] and l.distance(Point(*A(2,-45)))<16 and l.length>20:
            d=l.project(Point(*A(2,-45)));q=l.interpolate(d);a,z=l.interpolate(max(0,d-2)),l.interpolate(min(l.length,d+2));n=a.distance(z) or 1;u=((z.x-a.x)/n,(z.y-a.y)/n);v=(-u[1],u[0]);h=b.high(q.x,q.y);w=b.width(r)/2+1
            for e in(-1,1): y.p('Gantry',q.x+v[0]*w*e,q.y+v[1]*w*e,h+3.2,(.3,6.4,.3),u,col=(170,174,178),mat=METAL)
            y.p('Gantry',q.x,q.y,h+6.3,(2*w,.3,.3),v,col=(170,174,178),mat=METAL)
            for e,t in((-1,'Kebayoran Lama'),(1,'Senayan')): b.part('Rail props','Sign',q.x+v[0]*e*w*.5,q.y+v[1]*e*w*.5,h+7.4,(w*.85,1.9,.15),v,col=(0,110,80),kids=b.both(t))
            break
    # tents of the market on the pavement
    k=0
    for r in b.R['roads']:
        if r['name'] and 'Palmerah' in r['name'] and not r['bridge']:
            for d,x,z,u in along(LineString(r['points']),4,3):
                if math.dist((x,z),A(-120,10))<75 and k<26:
                    for e in(-1,1): k+=y.tent(x-u[1]*e*(b.width(r)/2+1.3),z+u[0]*e*(b.width(r)/2+1.3),u)
    # the old steam engine by the forestry museum
    for dx,dz in((112,112),(118,60),(160,125),(175,105),(105,125),(170,130),(205,100)):
        x,z=A(dx,dz);u=(.5,.866)
        if y.spot(x,z,u,11,4):
            h=b.high(x,z);Q=lambda s,q=0:(x+u[0]*s-u[1]*q,z+u[1]*s+u[0]*q);y.p('Monument base',x,z,h+.3,(11,.8,4),u,col=(180,176,168),mat=CONCRETE,solid=True);y.p('Steam engine boiler',*Q(1),h+2.4,(5.6,1.5,1.5),u,col=(30,32,34),mat=METAL,shape=CYL);y.p('Steam engine frame',x,z,h+1.5,(8.4,.35,1.6),u,col=(150,40,36),mat=METAL)
            y.p('Steam engine cab',*Q(-3),h+2.7,(2,2.4,1.9),u,col=(30,32,34),mat=METAL);y.p('Steam engine cab roof',*Q(-3),h+4,(2.6,.15,2.3),u,col=(50,52,54),mat=METAL);y.p('Steam engine chimney',*Q(3.1),h+3.6,(.5,1.2,.5),u,col=(30,32,34),mat=METAL)
            for s in(-2.4,-.8,.8,2.4): y.p('Steam engine wheels',*Q(s),h+1.25,(1.1,1.1,1.75),u,col=(60,30,30),mat=METAL)
            b.labels.append((x,z,h+6,'Monumen Lokomotif'));break
    x,z=A(-14,34)
    if y.spot(x,z,(1,0),1,1): h=b.high(x,z);y.p('Flag pole',x,z,h+6,(.12,12,.12),col=(230,230,230),mat=METAL);y.p('Flag',x+.8,z,h+11.6,(1.5,.5,.04),col=(206,30,40));y.p('Flag',x+.8,z,h+11.1,(1.5,.5,.04),col=(245,245,245))
def spans(b):
    """The halls again, measured along the line."""
    b.halls_s=[]
    for h in b.halls:
        c=[(b.E.line.project(Point(p)),p) for p in list(h.exterior.coords)[:4]];t=[(p[0]-b.E.at(d)[0])*-b.E.at(d)[2][1]+(p[1]-b.E.at(d)[1])*b.E.at(d)[2][0] for d,p in c];b.halls_s.append((min(d for d,_ in c),max(d for d,_ in c),min(t),max(t)))
def build(b):
    y=Yard(b);spans(b)
    import rail
    for st in b.R['stations']:
        n=st['name'];big=n in FULL
        if n=='Palmerah': palmerah(b,y,st)
        if n=='Cisauk': cisauk(b,y,st)
        for q in b.R['spots']:
            if q['kind']=='bus_stop' and math.dist(q['at'],st['at'])<(400 if big else 200):
                x,z=q['at'];l,w=min(((LineString(r['points']),b.width(r)/2) for r in b.R['roads'] if not r['bridge'] and r['kind']!='motorway'),key=lambda p:p[0].distance(Point(x,z)));d=l.project(Point(x,z));p=l.interpolate(d);a,e=l.interpolate(max(0,d-1)),l.interpolate(min(l.length,d+1));k=a.distance(e) or 1;u=((e.x-a.x)/k,(e.y-a.y)/k);sg=1 if (x-p.x)*-u[1]+(z-p.y)*u[0]>0 else -1
                y.stop(p.x-u[1]*sg*(w+1.6),p.y+u[0]*sg*(w+1.6),(u[0]*sg,u[1]*sg),q['name'] or 'Bus')
            if q['kind']=='power_tower' and math.dist(q['at'],st['at'])<400: y.pylon(*q['at'])
        left=parking(b,y,st);forecourt(b,y,st,left);streets(b,y,st);shopfronts(b,y,st,b.fronts,90 if big else 26);fittings(b,y,st,rail.LOOK[n]);hall_people(b,y,st)
