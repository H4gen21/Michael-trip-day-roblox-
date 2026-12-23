"""Land surface for the map: a net of triangles with a known height at every corner.
Positions are metres (east, north) in the map's own frame, heights are metres above sea level."""
import copy,math
import numpy as np,shapely
class Corners:
    """Collects the corners of the net and keeps them from crowding each other."""
    def __init__(s): s.p=[];s.c={}
    def near(s,x,y,d):
        n=int(d//20)+1;i,j=int(x//20),int(y//20)
        return any(math.dist(s.p[k][:2],(x,y))<d for a in range(i-n,i+n+1) for b in range(j-n,j+n+1) for k in s.c.get((a,b),()))
    def add(s,x,y,h,apart=9):
        x,y=round(x,2),round(y,2)
        if s.near(x,y,apart): return
        s.c.setdefault((int(x//20),int(y//20)),[]).append(len(s.p));s.p.append((x,y,h))
class Net:
    def __init__(s,corners,region=None):
        H={p[:2]:p[2] for p in corners};T=shapely.get_parts(shapely.delaunay_triangles(shapely.multipoints(np.array([p[:2] for p in corners]))))
        if region is not None: shapely.prepare(region);T=T[shapely.intersects(region,T)]
        s.tri=T;s.co=shapely.get_coordinates(T).reshape(-1,4,2)[:,:3];s.h=np.array([[H[round(x,2),round(y,2)] for x,y in t] for t in s.co]);s.tree=shapely.STRtree(T)
    def height(s,x,y,other=None):
        """Height at each point; other(x, y) answers for points outside the net."""
        x,y=np.atleast_1d(np.asarray(x,float)),np.atleast_1d(np.asarray(y,float));o=np.full(len(x),np.nan)
        i,k=s.tree.query(shapely.points(x,y),predicate='intersects')
        a,b,c=s.co[k,0],s.co[k,1],s.co[k,2];d=(b[:,1]-c[:,1])*(a[:,0]-c[:,0])+(c[:,0]-b[:,0])*(a[:,1]-c[:,1])
        u=((b[:,1]-c[:,1])*(x[i]-c[:,0])+(c[:,0]-b[:,0])*(y[i]-c[:,1]))/d;v=((c[:,1]-a[:,1])*(x[i]-c[:,0])+(a[:,0]-c[:,0])*(y[i]-c[:,1]))/d
        o[i]=u*s.h[k,0]+v*s.h[k,1]+(1-u-v)*s.h[k,2];m=np.isnan(o)
        if m.any(): o[m]=other(x[m],y[m]) if other else 0
        return o
def settle(corners,steep=.06,rounds=12):
    """Three corners almost in a line, the middle one a little higher or lower, make a sliver that stands up as a step across a road.
    Moves the middle one of such a sliver to the height of the line between the other two."""
    p=np.array([c[:3] for c in corners],float);T=shapely.get_parts(shapely.delaunay_triangles(shapely.multipoints(p[:,:2])));k={(round(x,2),round(y,2)):i for i,(x,y,_) in enumerate(p)}
    t=np.array([[k[round(x,2),round(y,2)] for x,y in c] for c in shapely.get_coordinates(T).reshape(-1,4,2)[:,:3]]);moved=0
    for _ in range(rounds):
        a,b,c=p[t[:,0]],p[t[:,1]],p[t[:,2]];n=np.cross(b-a,c-a);bad=np.hypot(n[:,0],n[:,1])>steep*np.abs(n[:,2])
        if not bad.any(): break
        for tri in t[bad]:
            q=p[tri];l=[np.hypot(*(q[(i+1)%3]-q[(i+2)%3])[:2]) for i in range(3)];i=int(np.argmax(l));u,v,m=q[(i+1)%3],q[(i+2)%3],q[i]
            if abs((v[0]-u[0])*(m[1]-u[1])-(v[1]-u[1])*(m[0]-u[0]))/l[i]>12: continue
            w=np.clip((m[:2]-u[:2])@(v[:2]-u[:2])/l[i]**2,0,1);p[tri[i],2]=u[2]+(v[2]-u[2])*w;moved+=1
    print('land slivers settled',moved);return [tuple(map(float,q)) for q in p]
def simplify(t,h,tol=.03):
    """Indexes of the points of a height profile that a straight line between neighbours cannot replace."""
    keep=[0,len(t)-1];todo=[(0,len(t)-1)]
    while todo:
        i,j=todo.pop()
        if j-i<2: continue
        e=np.abs(h[i]+(h[j]-h[i])*(t[i+1:j]-t[i])/(t[j]-t[i])-h[i+1:j]);k=int(e.argmax())
        if e[k]>tol: k+=i+1;keep.append(k);todo+=[(i,k),(k,j)]
    return sorted(keep)
def wedges(A,B,C,thick):
    """A triangle in Roblox space as two wedges: (centre, rotation rows, size) for each. The top face is the triangle."""
    A,B,C=(np.array(v,float) for v in (A,B,C))
    n=np.cross(B-A,C-A)
    if np.linalg.norm(n)<1e-6: return []
    if n[1]<0: B,C=C,B
    # Studio silently cuts parts to 2048 studs, which leaves holes: split long triangles until they fit
    e,a,b,c=max(((np.linalg.norm(q-p),p,q,r) for p,q,r in((A,B,C),(B,C,A),(C,A,B))),key=lambda t:t[0])
    if e>2000: return wedges(a,(a+b)/2,c,thick)+wedges((a+b)/2,b,c,thick)
    d=[((B-C)@(B-C),A,B,C),((A-C)@(A-C),B,C,A),((A-B)@(A-B),C,A,B)];_,a,b,c=max(d,key=lambda q:q[0])
    ab,ac,bc=b-a,c-a,c-b;right=np.cross(ac,ab);right/=np.linalg.norm(right);up=np.cross(bc,right);up/=np.linalg.norm(up);back=bc/np.linalg.norm(bc)
    down=right if right[1]<0 else -right;high=abs(ab@up);o=[]
    for mid,r,k,ln in(((a+b)/2,right,back,abs(ab@back)),((a+c)/2,-right,-back,abs(ac@back))):
        if ln>.02 and high>.02: o.append((mid+down*thick/2,np.array([r,up,k]).T,(thick,high,ln)))
    return o
def shift(net,dx,dy):
    """The same net with (dx, dy) added to every corner."""
    n=copy.copy(net);n.co=net.co+[dx,dy];n.tri=shapely.transform(net.tri,lambda q:q+[dx,dy]);n.tree=shapely.STRtree(n.tri);return n
