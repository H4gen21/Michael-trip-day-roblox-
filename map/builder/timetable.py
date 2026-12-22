"""The day's trains between Jatake and Tanah Abang, from data/timetable.csv, made ready for the game.
The published times are whole minutes. Within its minute each departure is moved a little, so that a train can keep to its times without racing on one stretch and
crawling on the next. At Tanah Abang a train that comes in goes back out, or to the yard when the platforms fill up, on one of the two platforms of this line."""
import csv,math,os
HERE=os.path.dirname(os.path.abspath(__file__));END='Tanah Abang'
FAST=90/3.6  # metres per second
SHORT=240  # seconds at the platform for a train that then goes to the yard
minute=lambda v:None if v=='-' else int(v[:2])*60+int(v[3:])+(1440 if v<'03' else 0)   # trains after midnight belong to the day before
def rows():
    q=list(csv.DictReader(open(HERE+'/data/timetable.csv',encoding='utf-8')));names=[k for k in q[0] if k not in('number','from','to')]
    return names,[dict(number=r['number'],start=r['from'],end=r['to'],east=r['to']==END or int(''.join(c for c in r['number'] if c.isdigit()))%2==1,t=[minute(r[k]) for k in names]) for r in q]
def seconds(t,gaps,dwell,acc):
    """Second of arrival and departure at each stop, for whole-minute departures t and distances between the stops. The last time is an arrival."""
    def go(v):
        o=[(t[0]*60-dwell,t[0]*60)]
        for i,d in enumerate(gaps):
            need=d/v+v/acc if d>=v*v/acc else 2*math.sqrt(d/acc);last=i==len(gaps)-1;w=0 if last else dwell
            x=max(o[-1][1]+need+w,t[i+1]*60)
            if x>t[i+1]*60+58: return None
            o.append((round(x-w,1),round(x,1)))
        return o
    lo,hi=8,45
    for _ in range(30):
        m=(lo+hi)/2
        if go(m): hi=m
        else: lo=m
    return go(hi),hi  # nothing when the stops are too long for these times
def plan(pos,dwell,acc):
    """pos: metres along the line of each station, west to east. Returns runs, each a dict with its stops (station index, arrive, leave) in seconds of the day."""
    names,R=rows();out=[];top=0
    for r in R:
        i=[k for k in range(len(names)) if r['t'][k] is not None];i=i if r['east'] else i[::-1]
        for wait in(dwell,dwell-10,dwell-15,dwell-20):  # shorter stops for the few trains whose times are tight
            s,v=seconds([r['t'][k] for k in i],[abs(pos[a]-pos[b]) for a,b in zip(i,i[1:])],wait,acc)
            if s and v<FAST: break
        assert s,r['number']
        top=max(top,v);out.append(dict(r,top=v,stops=[(k,*x) for k,x in zip(i,s)]))
    # pair arrivals and departures at Tanah Abang, and give each pair a platform that is free
    last=len(names)-1;A=sorted((r for r in out if r['east'] and r['stops'][-1][0]==last),key=lambda r:r['stops'][-1][1]);D=sorted((r for r in out if not r['east'] and r['stops'][0][0]==last),key=lambda r:r['stops'][0][2])
    came=lambda a:a['stops'][-1][1]
    goes=lambda d:d['stops'][0][2]
    wait=[];trains=[];left=list(D)  # wait: trains at the platforms as [arrival, departure, platform]
    for a in A:
        now=came(a);wait=[w for w in wait if goes(w[1])+45>now]
        if len(wait)>1:  # both platforms are taken: the train with the longest wait ahead goes to the yard, and its trip back goes to a later train
            w=max((w for w in wait if came(w[0])+SHORT<now),key=lambda w:goes(w[1]));wait.remove(w);trains.remove(w);trains.append([w[0],None,w[2]]);left=sorted(left+[w[1]],key=goes)
        d=next(d for d in left if goes(d)>=now+8*60);left.remove(d);w=[a,d,next(p for p in'56' if all(p!=w[2] for w in wait))];wait.append(w);trains.append(w)
    for d in left:  # a train that comes from the yard
        busy=set()
        for a,o,p in trains:
            on=came(a) if a else goes(o)-SHORT;off=goes(o) if o else came(a)+SHORT
            if on<goes(d)+45 and off+45>goes(d)-SHORT: busy.add(p)
        trains.append([None,d,min({'5','6'}-busy)])
    for r in out:
        if r['east'] and r['stops'][-1][0]!=last: trains.append((r,None,'5'))
        if not r['east'] and r['stops'][0][0]!=last: trains.append((None,r,'5'))
    trains.sort(key=lambda q:(q[0] or q[1])['stops'][0][1]);return names,trains,top
def lua(pos,dwell,acc):
    """The timetable as a module for the trains script. A pattern holds station, arrival and departure of every stop, counted from the first arrival."""
    names,trains,_=plan(pos,dwell,acc);pats={};num=lambda v:'%g'%round(v,1)
    def run(r):
        if not r: return 'nil'
        t0=r['stops'][0][1];k=','.join(f'{i+1},{num(a-t0)},{num(d-t0)}' for i,a,d in r['stops']);n=pats.setdefault(k,len(pats)+1);return f'{{ number = "{r["number"]}", to = "{r["end"]}", from = "{r["start"]}", start = {num(t0)}, pattern = {n} }}'
    T=[f'\t{{ track = "{p}", east = {run(a)}, west = {run(d)} }},\n' for a,d,p in trains]
    return 'return {\n\tPatterns = {\n'+''.join(f'\t\t{{ {k} }},\n' for k in pats)+'\t},\n\tTrains = {\n'+''.join('\t'+l for l in T)+'\t},\n}\n'
if __name__=='__main__':
    n,T,top=plan([0,1514,4140,6889,8267,12800,14882,17054,23273,26974,30319],30,.8);print(len(T),'trains, top speed',round(top*3.6),[(q[0] and q[0]['number'],q[1] and q[1]['number'],q[2]) for q in T if (not q[0] and q[1]['stops'][0][0]==10) or q[0] and (not q[1] or q[1]['stops'][0][2]-q[0]['stops'][-1][1]>1500)])
