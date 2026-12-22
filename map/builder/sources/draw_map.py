import json,math,os,shapely,pyarrow.parquet as pq,matplotlib;matplotlib.use('Agg')
import matplotlib.pyplot as plt,matplotlib.patheffects as pe
from matplotlib.collections import LineCollection
D=os.path.dirname(os.path.abspath(__file__))+'/../../';R=json.load(open(D+'route.json',encoding='utf-8'));O=R['origin_lonlat'];cx=math.cos(math.radians(6.22));f=lambda c:((c[0]-O[0])*111320*cx,(c[1]-O[1])*111320)
S=R['sections'];P=[[p for r in s['roads'] for p in r['points']] for s in S];C=[p for r in R['shortcuts'][0]['roads'] for p in r['points']]
xs=[p[0] for l in P for p in l];ys=[p[1] for l in P for p in l];X0,X1,Y0,Y1=min(xs)-1300,max(xs)+1300,min(ys)-2600,max(ys)+3800
seg=pq.read_table(D+'builder/data/segment.parquet',columns=['class','bbox','geometry']).to_pylist()
B={'small':[],'mid':[],'big':[]}
for a in seg:
    k={'trunk':'big','primary':'big','secondary':'mid','tertiary':'mid','residential':'small','living_street':'small','unclassified':'small'}.get(a['class'])
    b=a['bbox'];p,q=f((b['xmin'],b['ymin'])),f((b['xmax'],b['ymax']))
    if k and q[0]>X0 and p[0]<X1 and q[1]>Y0 and p[1]<Y1:B[k].append([f(c) for c in shapely.from_wkb(a['geometry']).coords])
def base(ax):
    ax.set_facecolor('#f7f5f0')
    for k,c,w in(('small','#e3dfd6',.35),('mid','#cbc5b8',.8),('big','#b3ab9b',1.3)):ax.add_collection(LineCollection(B[k],colors=c,linewidths=w*(1 if ax is A else 2.2)))
    for l,c in zip(P,col):ax.plot(*zip(*l),color='white',lw=8,zorder=4,solid_capstyle='round');ax.plot(*zip(*l),color=c,lw=5,zorder=5,solid_capstyle='round')
    ax.plot(*zip(*C),color='white',lw=7,zorder=5.5);ax.plot(*zip(*C),color=SC,lw=3.5,zorder=6,ls=(0,(2.2,1)))
    ax.set_xticks([]);ax.set_yticks([]);ax.set_aspect('equal')
col=['#2a9d8f','#e9a820','#e76f51','#c1121f','#3a5a9b'];SC='#7b2cbf'
fig,A=plt.subplots(figsize=(16,9),dpi=130);fig.subplots_adjust(0,0,1,1);base(A);A.set_xlim(X0,X1);A.set_ylim(Y0,Y1);h=lambda w=4:[pe.withStroke(linewidth=w,foreground='#f7f5f0')]
for n,p,o in zip([s['start'] for s in S]+[S[-1]['end']],[l[0] for l in P]+[P[-1][-1]],[(30,-34),(0,20),(-10,20),(10,20),(0,-34),(-10,26)]):
    A.plot(*p,'o',ms=12,mfc='white',mec='#222',mew=2.5,zorder=7);A.annotate(n,p,xytext=o,textcoords='offset points',ha='center',fontsize=14,weight='bold',color='#222',zorder=8,path_effects=h())
for l in R.get('landmarks',[]):
    A.plot(*l['at'],marker='*',ms=17,mfc='#ffd166',mec='#222',mew=1.5,zorder=8);A.annotate(l['name'],l['at'],xytext=(0,-26),textcoords='offset points',ha='center',fontsize=12,weight='bold',color='#222',zorder=9,path_effects=h())
ln=lambda l:sum(math.dist(p,q) for p,q in zip(l,l[1:]))/1000
for i,(s,l,c) in enumerate(zip(S,P,col)):A.text(.02,.97-.045*i,f"{i+1}. {s['start']} to {s['end']}: {ln(l):.1f} km",transform=A.transAxes,va='top',fontsize=13,weight='bold',color=c,path_effects=h(5),zorder=9)
A.text(.02,.97-.045*5,f"Jalan tikus: Jalan Basoka Raya, {ln(C):.1f} km",transform=A.transAxes,va='top',fontsize=13,weight='bold',color=SC,path_effects=h(5),zorder=9)
A.plot([X0+300,X0+2300],[Y0+700]*2,color='#222',lw=3);A.text(X0+1300,Y0+820,'2 km',ha='center',fontsize=11)
I=fig.add_axes([.60,.05,.385,.33]);base(I);I.set_xlim(9700,12900);cy=1950;w_=3200*(.33*9)/(.385*16)/2;I.set_ylim(cy-w_,cy+w_)
for n,p in(('Jalan Basoka Raya',(10850,1610)),('Jalan Joglo Raya',(11250,2480)),('Joglo',(P[3][0][0],P[3][0][1]-160))):I.text(*p,n,ha='center',fontsize=11,weight='bold',color=SC if 'Bas' in n else '#222',path_effects=h(),zorder=9)
for s_ in I.spines.values():s_.set_color('#222')
A.text(.985,.395,'Close-up around Joglo',transform=A.transAxes,ha='right',fontsize=12,weight='bold',color='#222',path_effects=h())
fig.text(.99,.012,'Road data © OpenStreetMap contributors (ODbL), via Overture Maps',ha='right',fontsize=9,color='#666')
fig.savefig(D+'commute-route.png')
