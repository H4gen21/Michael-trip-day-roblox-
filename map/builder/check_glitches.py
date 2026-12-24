"""Looks for glitches in a map: things that float, stand in the road, lie under the ground, flicker because two faces share a plane,
hang over stairs and walkways, cover a sign, and lane lines that sink into the road.
usage: check_glitches.py FILE [float] [road] [sunk] [flicker] [head] [sign] [marks]   (all of them without a name)
FILE has everything as real parts (build_section.py --all-parts, or a map of the line or the buses alone). What Street.client.lua draws is added here.
Prints a list, no pass or fail: many finds are meant to be so (a gate over a road, a lamp over a stair). Compare it with the list of the map before.
A line: how many, how many within 70 m of a ride, track or bus, what, then places (metres east and north, height, size of the problem).
Needs about 6 GB of memory. Each check takes up to a minute, reading the file two more."""
import sys,os,re,html,time,collections
import numpy as np,shapely,lupa.lua54 as lupa
np.set_printoptions(legacy='1.25');HERE=os.path.dirname(os.path.abspath(__file__));M=1/.28;CX,CY=8535,-2046
def read(f):
    s=open(f,encoding='utf-8').read()
    f,out=sys.argv[1:3];t=time.time();s=open(f,encoding='utf-8').read()
    it=re.compile(r'<Item class="(Folder|Part|WedgePart|SpawnLocation|ModuleScript|Script|LocalScript)"[^>]*>\s*<Properties>(.*?)</Properties>',re.S)
    nm=re.compile(r'<string name="Name">([^<]*)<');num=re.compile(r'<(?:X|Y|Z|R\d\d)>([^<]*)<');G={k:re.compile(rf'name="{k}">([^<]*)<') for k in('Color3uint8','Material','Transparency','CanCollide','shape')}
    N=[];F=[];V=[];K=[];src={};fo='?'
    g=lambda k,b,d:(m[1] if (m:=G[k].search(b)) else d)
    for m in it.finditer(s):
        c,b=m[1],m[2];n=html.unescape(nm.search(b)[1])
        if c=='Folder': fo=n
        elif c.endswith('Script'):
            q=re.search(r'<ProtectedString name="Source">(.*)</ProtectedString>',b,re.S);q=q[1] if q else '';q=q[9:-3] if q.startswith('<![CDATA[') else html.unescape(q);src[('' if c=='ModuleScript' else 'run ')+n]=q
        else:
            v=[float(x) for x in num.findall(b)]
            if len(v)<15: continue
            N.append(n);F.append(fo);V.append(v[:15]);K.append((3 if c=='WedgePart' else {'0':1,'2':2}.get(g('shape',b,'1'),0),int(g('Color3uint8',b,'0'))&0xffffff,int(g('Material',b,'272')),float(g('Transparency',b,'0')),g('CanCollide',b,'true')=='true'))
    k=list(zip(*K));return dict(N=np.array(N),F=np.array(F),V=np.array(V),shape=np.array(k[0]),col=np.array(k[1]),mat=np.array(k[2]),tr=np.array(k[3]),solid=np.array(k[4]),src=src)
def street(src):
    """Every tree, pole, house front and sign of Street.client.lua, all at once, with the stand-ins for Roblox from check_street.py."""
    if 'run Street' in src: src['Street']=src['run Street']
    code=open(os.path.join(HERE,'check_street.py'),encoding='utf-8').read();a=code.index("L.execute(r'''")+len("L.execute(r'''");har=code[a:code.index("''')",a)]
    har=har.replace('assert(load(SRC.Street,"street"))()','assert(load(SRC.Street.."\\nEX={show=show,cells=cells,own=function(t) owner=t end}","street"))()')
    L=lupa.LuaRuntime(unpack_returned_tuples=True);G=L.globals();G.SRC=L.table_from(src);L.execute(har)
    L.execute(r'''
local old=Instance.new
Instance.new=function(c) local o={ClassName=c} return o end
ALLV={};LINES={};n=0;ID=0
local kinds={Block=0,Cylinder=1,Crown=2,Wedge=3}
function run(names) ALLV={};LINES={}
 for _,name in ipairs(names) do for level=1,2 do local text=EX.cells[name][level]
  for line in text:gmatch("[^\n]+") do ID=ID+1;LINES[#LINES+1]=line
   for close=0,(line:sub(1,2)=="B " or ROWS and line:sub(1,2)=="V ") and 1 or 0 do local own={};EX.own(own);EX.show(line,close==1)
    for _,p in ipairs(own) do local k,q=kinds[p.Name] or 0,p;local clear=0
      if p.part then q=p.part;k=4;clear=q.Transparency or 0 end
      local c=q.CFrame;local v=ALLV
      for i=1,12 do v[#v+1]=c[i] end;v[#v+1]=q.Size.X;v[#v+1]=q.Size.Y;v[#v+1]=q.Size.Z;v[#v+1]=k;v[#v+1]=type(q.Color)=="number" and q.Color or 0;v[#v+1]=ID;v[#v+1]=close;v[#v+1]=clear end end end end end
 return ALLV end
ROWS=SRC.Street:find("nearRow")~=nil  -- the rows behind the first one have details of their own
NAMES={} for k in pairs(EX.cells) do NAMES[#NAMES+1]=k end table.sort(NAMES)''')
    N=list(G.NAMES.values());out=[];lines=[]
    for i in range(0,len(N),150): out.append(np.fromiter(G.run(L.table_from(N[i:i+150])).values(),float).reshape(-1,20));lines+=list(G.LINES.values())
    return np.concatenate(out),lines
class W:
    """All parts: V (n,15: place, rotation, size in studs), shape 0 block 1 ball 2 cylinder 3 wedge 4 sign."""
    def __init__(s,V,shape):
        s.V=V;s.c=V[:,:3];s.R=V[:,3:12].reshape(-1,3,3);s.s=V[:,12:15].copy();s.shape=shape
        k=np.array([[a,b,d] for a in(-.5,.5) for b in(-.5,.5) for d in(-.5,.5)]);s.k=np.empty((len(V),8,3))
        for i in range(0,len(V),200000):
            j=slice(i,i+200000);q=k[None]*s.s[j][:,None]
            w=shape[j]==3;q[w,2]=q[w,0]  # (-,+,-) falls to (-,-,-)
            q[w,6]=q[w,4];s.k[j]=np.einsum('nij,nkj->nki',s.R[j],q)+s.c[j][:,None]
        ex=np.einsum('nij,nj->ni',np.abs(s.R),s.s/2);b=shape==1;s.lo=s.k.min(1);s.hi=s.k.max(1)
        n=len(V);xy=s.k[:,:,[0,2]].reshape(-1,2);s.fp=shapely.convex_hull(shapely.multipoints(xy,indices=np.repeat(np.arange(n),8)))
    def column(s,i,x,z):
        """Lowest and highest height of part i above the spot x, z (nan where it is not there)."""
        n=len(i);lo=np.full(n,-1e9);hi=np.full(n,1e9);R=s.R[i];S=s.s[i]/2;c=s.c[i];d=np.stack([x-c[:,0],z-c[:,2]],1)
        # local = R^T (p-c); p-c=(dx, y, dz)
        base=R[:,0,:]*d[:,:1]+R[:,2,:]*d[:,1:];up=R[:,1,:]
        def cut(a,b,lim):  # a+b*y<=lim
            f=np.abs(b)<1e-7;bad=f&(a>lim+1e-6);t=(lim-a)/np.where(f,1,b)
            np.copyto(hi,np.minimum(hi,t),where=~f&(b>0));np.copyto(lo,np.maximum(lo,t),where=~f&(b<0));hi[bad]=-1e9;lo[bad]=1e9
        for k in range(3): cut(base[:,k],up[:,k],S[:,k]);cut(-base[:,k],-up[:,k],S[:,k])
        w=s.shape[i]==3
        if w.any():
            a=base[:,1]/S[:,1]-base[:,2]/S[:,2];b=up[:,1]/S[:,1]-up[:,2]/S[:,2];a=np.where(w,a,-1);b=np.where(w,b,0);cut(a,b,np.zeros(n))
        out=lo>hi;lo[out]=np.nan;hi[out]=np.nan;return lo+c[:,1],hi+c[:,1]
def xy(p): return round(p[0]*.28+CX,1),round(-p[-1]*.28+CY,1)
class Tree:
    def __init__(s,w,idx): s.w=w;s.idx=np.asarray(idx);s.t=shapely.STRtree(w.fp[s.idx])
    def at(s,x,z):
        """(which point, which part, low, high) for every part over or under the points"""
        a,b=s.t.query(shapely.points(x,z));b=s.idx[b];lo,hi=s.w.column(b,x[a],z[a]);k=~np.isnan(lo);return a[k],b[k],lo[k],hi[k]
def load(f):
    D=read(f);S,L=street(D['src']) if 'run Street' in D['src'] else (np.zeros((0,20)),[]);V=D['V'];n=len(V);k=np.array([0,2,1,3,4])[S[:,15].astype(int)];code=np.array([l[0] for l in L],dtype='U1');m=len(S);o=S[:,17].astype(int)-1
    r=dict(N=np.r_[D['N'],np.char.add('~',code[o])],F=np.r_[D['F'],np.full(m,'~street')],col=np.r_[D['col'],S[:,16].astype(int)],mat=np.r_[D['mat'],np.zeros(m,int)],tr=np.r_[D['tr'],S[:,19]],solid=np.r_[D['solid'],np.zeros(m,bool)],shape=np.r_[D['shape'],np.where(k==4,0,k)],obj=np.r_[np.full(n,-1),o],src=D['src'])
    return W(np.r_[V,S[:,:15]],r['shape']),r
CHECKS=['float','road','sunk','flicker','head','sign','marks'];what=sys.argv[2:] or CHECKS;T0=time.time()
if set(what)-set(CHECKS): sys.exit(f'choose from {" ".join(CHECKS)}')
w,r=load(sys.argv[1]);N,F=r['N'],r['F'];print(len(N),'parts read',round(time.time()-T0),'s')
def ways():
    o=[]
    for n,t in r['src'].items():
        if n=='Points' or n.startswith('Ride_'): v=[(float(a),float(b)) for a,b in re.findall(r'x = ([-\d.]+), y = [-\d.]+, z = ([-\d.]+)',t)]
        elif n.startswith('Track_'): q=[float(q) for q in re.findall(r'-?[\d.]+',t.split('return',1)[1])];k=6 if n[6:] in('s61e','s61w','9ep','9ek') else 3;v=[(q[i],q[i+2]) for i in range(0,len(q)-k+1,k)]
        else: continue
        if len(v)>1: o.append(shapely.LineString(v))
    return shapely.union_all(o)
WAY=ways();shapely.prepare(WAY)
def show(title,keys,pts,size=None,n=45,ex=4):
    d=collections.defaultdict(list);pts=np.asarray(pts).reshape(-1,3);cl=shapely.dwithin(WAY,shapely.points(pts[:,0],pts[:,2]),70*M)
    for j,(k,p) in enumerate(zip(keys,pts)): d[k].append(((size[j] if size is not None else 0)+1e6*cl[j],p))
    print('==',title,len(keys),'in',len(d),'kinds')
    for k,v in sorted(d.items(),key=lambda q:(-sum(a>5e5 for a,_ in q[1]),-len(q[1])))[:n]: v.sort(key=lambda q:-q[0]);print('  ',len(v),sum(q[0]>5e5 for q in v),k,[(*xy(p),round(float(p[1])*.28,1),round(float(a%1e6),2)) for a,p in v[:ex]])
G=np.nonzero(np.isin(N,['Ground','Bridge']))[0]
def ground(x,z):
    T=ground.T;h=np.full(len(x),-1e9)
    for i in range(0,len(x),200000): j=slice(i,i+200000);a,b,lo,hi=T.at(x[j],z[j]);np.maximum.at(h[j],a,hi)
    return h
ground.T=Tree(w,G)
label=lambda i:F[i]+'|'+(N[i] if F[i]!='Buildings' or N[i] in('Wall','Wall pillar','Garden wall','Open roof','Sign','Tiled roof','Window band') else 'Building')+('' if r['obj'][i]<0 else {0:'',1:' ball',2:' cyl',3:' wedge'}[int(w.shape[i])])
if 'road' in what:
    R=np.nonzero(np.isin(N,['Road','Bridge deck','Flyover','Deck'])&~np.isin(F,['Track']))[0]
    # spots on the road surface, 1.2 m apart
    X=[];O=[]
    for i in R:
        L,_,B=w.s[i]
        ax=np.arange(-L/2+.5,L/2,4.5);b=B/2-1.2;bz=np.linspace(-b,b,max(2,int(2*b/4)+1)) if b>0 else np.array([0.])
        q=np.stack(np.meshgrid(ax,bz,indexing='ij'),-1).reshape(-1,2);p=np.c_[q[:,0],np.full(len(q),w.s[i][1]/2),q[:,1]]@w.R[i].T+w.c[i];X.append(p);O.append(np.full(len(p),i))
    X=np.concatenate(X);O=np.concatenate(O);print(len(R),'road parts',len(X),'spots',round(time.time()-T0))
    T2=ground.T;ground.T=Tree(w,np.nonzero(N=='Ground')[0]);g=ground(X[:,0],X[:,2]);ground.T=T2;bur=g>X[:,1]+.03;show('ground over road',[(F[i],N[i]) for i in O[bur]],X[bur],(g-X[:,1])[bur]*.28)
    A=np.setdiff1d(np.arange(len(N)),np.r_[G,R]);A=A[~np.isin(N[A],['Far ground'])];T=Tree(w,A);seen={}
    for i in range(0,len(X),100000):
        a,b,lo,hi=T.at(X[i:i+100000,0],X[i:i+100000,2]);y=X[i:i+100000,1][a];k=(hi>y+1.4)&(lo<y+9)&(w.s[b].max(1)<1500)
        for p,q,l,h in zip(a[k]+i,b[k],lo[k],y[k]): seen.setdefault(q,[p,0,l-h]);seen[q][1]+=1
    q=np.array(list(seen));show('in the road',[label(i)+' @ '+F[O[seen[i][0]]] for i in q],X[[seen[i][0] for i in q]],[seen[i][1] for i in q],80)
    

def pairs(A,B,grow=.12):
    """parts of A and B whose boxes touch"""
    t=shapely.STRtree(w.fp[B]);out=[]
    for i in range(0,len(A),60000):
        j=A[i:i+60000];a,b=t.query(shapely.buffer(w.fp[j],grow,quad_segs=1,cap_style='square') if grow else w.fp[j],predicate='intersects');a=j[a];b=B[b];k=(w.lo[a,1]<w.hi[b,1]+grow)&(w.lo[b,1]<w.hi[a,1]+grow)&(a!=b);out.append(np.stack([a[k],b[k]],1))
    return np.concatenate(out)
if 'float' in what:
    import scipy.sparse as sp
    big=~np.isin(N,['Far ground']);A=np.nonzero(big&~np.isin(F,['Markings']))[0]
    # a street object holds together by itself: one node for it
    node=np.arange(len(N));o=r['obj'];k=o>=0;first=np.full(o.max()+2,-1);first[o[k][::-1]]=np.nonzero(k)[0][::-1];node[k]=first[o[k]]
    B=A[~np.isin(A,G)];q=pairs(B,B,.3);print(len(q),'pairs',round(time.time()-T0))
    # roots: parts that reach the ground
    c=w.k[B].reshape(-1,3);h=ground(c[:,0],c[:,2]).reshape(-1,8).max(1);on=w.lo[B,1]<h+.35
    n=len(N)+1;gz=B[on];m=sp.coo_matrix((np.ones(len(q)+len(gz)),(np.r_[node[q[:,0]],node[gz]],np.r_[node[q[:,1]],np.full(len(gz),n-1)])),(n,n));_,lab=sp.csgraph.connected_components(m,directed=False)
    f=B[lab[node[B]]!=lab[n-1]];cl=lab[node[f]];u,fi,ct=np.unique(cl,return_index=True,return_counts=True)
    gh=ground(w.c[f,0],w.c[f,2]);low={};
    for i,l,g in zip(f,cl,gh):
        v=(w.lo[i,1]-g)*.28
        if l not in low or v<low[l][0]: low[l]=(v,i)
    names=collections.defaultdict(set)
    for i,l in zip(f,cl): names[l].add(label(i))
    show('floating',[' + '.join(sorted(names[l]))[:160] for l in u],[w.c[low[l][1]] for l in u],[low[l][0] for l in u],90,5)
if 'sunk' in what:
    A=np.nonzero(~np.isin(N,['Ground','Bridge','Far ground'])&~np.isin(F,['Track','Water','Rail water']))[0];h=ground(w.c[A,0],w.c[A,2]);d=(h-w.hi[A,1])*.28;k=(d>.02)&(h>-1e8);show('wholly under the ground',[(F[i],N[i]) for i in A[k]],w.c[A[k]],d[k],70)
if 'flicker' in what:
    apart=lambda p,q:np.max([np.abs((p.astype(int)>>s&255)-(q.astype(int)>>s&255)) for s in(0,8,16)],0)  # shades that nearly match do not show
    A=np.nonzero((w.shape!=1)&(r['tr']<.95))[0]
    # faces: the six of a block, five of a wedge. keyed by direction and distance from the origin
    fa=[]
    for ax in range(3):
        for sg in(1,-1):
            i=A
            if ax==1 and sg==1: i=i[w.shape[i]!=3]
            if ax==2 and sg==-1: i=i[w.shape[i]!=3]
            i=i[(w.shape[i]!=2)|(ax==0)]
            nn=w.R[i][:,:,ax]*sg;pt=w.c[i]+nn*(w.s[i][:,ax]/2)[:,None];e=[(1,2),(0,2),(0,1)][ax];area=w.s[i][:,e[0]]*w.s[i][:,e[1]]
            k=(area>.3/.0784)&(np.minimum(w.s[i][:,e[0]],w.s[i][:,e[1]])>.28);k&=nn[:,1]>-.5
            fa.append((i[k],nn[k],pt[k],np.full(k.sum(),ax),np.full(k.sum(),sg)))
    I=np.concatenate([q[0] for q in fa]);NN=np.concatenate([q[1] for q in fa]);PT=np.concatenate([q[2] for q in fa]);AX=np.concatenate([q[3] for q in fa]);SG=np.concatenate([q[4] for q in fa]);print(len(I),'faces',round(time.time()-T0))
    K=np.zeros((len(I),4,3))
    for ax in range(3):
        k=AX==ax;e=[(1,2),(0,2),(0,1)][ax];i=I[k];u=w.R[i][:,:,e[0]]*(w.s[i][:,e[0]]/2)[:,None];v=w.R[i][:,:,e[1]]*(w.s[i][:,e[1]]/2)[:,None]
        for j,(a,b) in enumerate(((1,1),(1,-1),(-1,-1),(-1,1))): K[k,j]=PT[k]+u*(np.where(w.shape[i]==3,-1,a)[:,None] if ax==0 and (a,b)==(1,-1) else a)+v*b
    lo,hi=K.min(1),K.max(1);res=[]
    # near-by faces with the same direction
    up=np.abs(NN[:,1])>.5
    for grp,(x,y) in((up,(0,2)),(~up,(0,2))):
        j=np.nonzero(grp)[0];bx=shapely.box(lo[j,0],lo[j,2],hi[j,0],hi[j,2]);t=shapely.STRtree(bx)
        for s0 in range(0,len(j),80000):
            a,b=t.query(bx[s0:s0+80000]);a=j[a+s0];b=j[b];k=(a<b)&(I[a]!=I[b])&(lo[a,1]<hi[b,1]+.01)&(lo[b,1]<hi[a,1]+.01);a,b=a[k],b[k]
            k=(NN[a]*NN[b]).sum(1)>.99995;a,b=a[k],b[k];k=np.abs(((PT[b]-PT[a])*NN[a]).sum(1))<.03;a,b=a[k],b[k];k=apart(r['col'][I[a]],r['col'][I[b]])>=12;res.append(np.stack([a[k],b[k]],1))
    q=np.concatenate(res);print(len(q),'pairs in one plane',round(time.time()-T0))
    # overlap within the plane
    a,b=q.T;n_=NN[a];t1=np.cross(n_,np.where(np.abs(n_[:,1:2])>.5,[[1.,0,0]],[[0,1.,0]]));t1/=np.linalg.norm(t1,axis=1)[:,None];t2=np.cross(n_,t1);o=PT[a]
    pg=lambda f:shapely.polygons(np.stack([((K[f]-o[:,None])*t1[:,None]).sum(2),((K[f]-o[:,None])*t2[:,None]).sum(2)],2))
    pi=shapely.intersection(pg(a),pg(b));ar=shapely.area(pi)*.0784;k=ar>.3;a,b,ar,pi,n_,t1,t2,o=a[k],b[k],ar[k],pi[k],n_[k],t1[k],t2[k],o[k]
    print(len(a),'overlaps',round(time.time()-T0))
    # seen: a spot of it that no third part covers
    rng=np.random.default_rng(1);bb=shapely.bounds(pi);see=np.zeros(len(a),bool);at=np.zeros((len(a),3));T=Tree(w,A)
    for t_ in range(7):
        u=shapely.get_coordinates(shapely.point_on_surface(pi)) if t_==0 else bb[:,:2]+rng.random((len(a),2))*(bb[:,2:]-bb[:,:2]);ok=shapely.contains_xy(pi,u[:,0],u[:,1])&~see;j=np.nonzero(ok)[0]
        for s0 in range(0,len(j),20000):
            q=j[s0:s0+20000];p=o[q]+t1[q]*u[q,:1]+t2[q]*u[q,1:]+n_[q]*.07;x_,y_,lo_,hi_=T.at(p[:,0],p[:,2]);c=np.zeros(len(q),bool);c[x_[(lo_<p[x_,1])&(hi_>p[x_,1])]]=True;see[q[~c]]=True;at[q[~c]]=p[~c]
    a,b,ar,at=a[see],b[see],ar[see],at[see]
    lab=label
    show('flicker',[tuple(sorted((lab(I[x]),lab(I[y])))) for x,y in zip(a,b)],at,ar,90,4)
if 'head' in what:
    # over every stair, ramp, floor and walkway: at least 2.1 m free, whatever the part, solid or not
    WALK=['Stairs','Escalator','Station ramp','Walkway','Skywalk','Footbridge','Platform','Hall floor','Stop pavement','Skybridge deck'];S=np.nonzero(np.isin(N,WALK))[0];X=[];O=[]
    for i in S:
        a=np.arange(-w.s[i][0]/2+.6,w.s[i][0]/2,1.2);bb=w.s[i][2]/2-.7;b=np.arange(-bb,bb+.01,max(1.2,bb/6)) if bb>0 else np.array([0.])
        q=np.stack(np.meshgrid(a,b,indexing='ij'),-1).reshape(-1,2);X.append(np.c_[q[:,0],np.full(len(q),w.s[i][1]/2),q[:,1]]@w.R[i].T+w.c[i]);O.append(np.full(len(q),i))
    X=np.concatenate(X);O=np.concatenate(O);A=np.setdiff1d(np.arange(len(N)),G);T=Tree(w,A);seen={};print(len(X),'spots')
    for i in range(0,len(X),60000):
        a,b,lo,hi=T.at(X[i:i+60000,0],X[i:i+60000,2]);y=X[i:i+60000,1][a];k=(lo<y+7.4)&(hi>y+1.8)&(b!=O[i:i+60000][a])
        for p,q,l,h,yy in zip(a[k]+i,b[k],lo[k],hi[k],y[k]): e=seen.setdefault((N[O[p]],F[q],N[q],bool(r['solid'][q]),q),[p,0,0]);e[1]+=1;e[2]=min(e[2] or 9e9,l-yy)
    show('in the way of someone walking',[k[:4] for k in seen],X[[v[0] for v in seen.values()]],[v[1] for v in seen.values()],140,3)
if 'sign' in what:
    # something covers the middle of a sign, right in front of it
    S=np.nonzero((np.isin(N,['Sign','~S','~N','Station name','Stop name','Stop sign','Shelter name','Train board'])|(w.shape==9))&(np.minimum(w.s[:,2],9)<1.2)&(w.s[:,0]>1))[0];Z=w.R[S][:,:,2];A=np.setdiff1d(np.arange(len(N)),S);T=Tree(w,A);cov=np.zeros(len(S),int);who=np.full(len(S),-1)
    for sd in(-1,1):
        hit=np.zeros(len(S),bool)
        for d in(.25,.6,1.2,2):
            p=w.c[S]+Z*(sd*(w.s[S][:,2]/2+d))[:,None];a,b,lo,hi=T.at(p[:,0],p[:,2]);k=(lo<p[a,1])&(hi>p[a,1])&(r['tr'][b]<.5);hit[a[k]]=True;who[a[k]]=b[k]
        cov+=hit*(1 if sd<0 else 2)
    st=np.char.startswith(N[S],'~');bad=(st&(cov%2==1))|(cov==3);show('covered signs',[(F[i],N[i],N[j]) for i,j in zip(S[bad],who[bad])],w.c[S[bad]],None,60)
# ---- lane lines that sink into the road
if 'marks' in what:
    def spots(I,step=4.5,edge=.3):
        X=[];O=[]
        for i in I:
            L,_,B=w.s[i];ax=np.arange(-L/2+.3,L/2,step);b=max(B/2-edge,0);bz=np.linspace(-b,b,max(1,int(2*b/4)+1)) if b>1 else np.array([0.])
            q=np.stack(np.meshgrid(ax,bz,indexing='ij'),-1).reshape(-1,2);X.append(np.c_[q[:,0],np.full(len(q),w.s[i][1]/2),q[:,1]]@w.R[i].T+w.c[i]);O.append(np.full(len(q),i))
        return (np.concatenate(X),np.concatenate(O)) if X else (np.zeros((0,3)),np.zeros(0,int))
    SURF=np.isin(N,['Road','Joint','Corner','Road patch','Ground','Bridge','Median','Green','Bridge deck','Flyover','Sidewalk','Pavement','River'])&~np.isin(F,['Overhead'])
    T=Tree(w,np.nonzero(SURF)[0])
    MK=np.nonzero((F=='Markings')&~np.isin(N,['Gate post','Gate beam','Speed bump','Bump stripe']))[0];X,O=spots(MK)
    top=np.full(len(X),-1e9);who=np.full(len(X),-1)
    for i in range(0,len(X),100000):
        a,b,lo,hi=T.at(X[i:i+100000,0],X[i:i+100000,2]);a=a+i;k=hi<X[a,1]+3;a,b,hi=a[k],b[k],hi[k];q=np.argsort(hi);top[a[q]]=hi[q];who[a[q]]=b[q]
    d=(X[:,1]-top)*.28
    for nm in np.unique(N[O]):
        k=N[O]==nm;print(nm,k.sum(),'above by cm pct',np.round(np.percentile(d[k],[1,5,25,50,95])*100,1),'hidden share',round(float((d[k]<0).mean()),4), collections.Counter((F[j],N[j]) for j in who[k&(d<0)]).most_common(5))
print(round(time.time()-T0),'s')
