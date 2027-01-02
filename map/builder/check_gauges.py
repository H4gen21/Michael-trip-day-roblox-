"""Checks the speed and revs on the screen (src/shared/Gauges.lua) and the round meter of the XSR 155, without Roblox.
usage: check_gauges.py [--dump FILE]   (the dump holds the dials as boxes and texts, for a preview)"""
import sys,re,os,glob,json,math,lupa.lua54 as lupa
HERE=os.path.dirname(os.path.abspath(__file__));ok=True
def say(good,*a):
    global ok
    ok&=bool(good);print('OK  ' if good else 'FAIL',*a,flush=True)
src={re.sub(r'(\.client|\.server)?\.lua$','',os.path.basename(f)):open(f,encoding='utf-8').read() for f in glob.glob(HERE+'/../../src/*/*.lua')}
L=lupa.LuaRuntime(unpack_returned_tuples=True);G=L.globals()
block=lambda f:re.findall(r"L\.execute\(r'''(.*?)'''\)",open(f'{HERE}/{f}',encoding='utf-8').read(),re.S)
L.execute(block('check.py')[0]);G.SRC=L.table_from(src);L.execute(block('check_view.py')[0])  # the same stand-in for Roblox as check_view.py
L.execute(r'''
Gauges=require("Gauges");Gearbox=require("Gearbox");Engines=require("Engines");Graphics=require("Graphics");Specs=require("VehicleSpecs")
DIALS=nil;for _,c in ipairs(player.PlayerGui.Gauges._c) do if c.Name=="Dials" then DIALS=c end end
function dial(n) for _,c in ipairs(DIALS._c) do if c.Name==n then return c end end end
SENT={};rawset(S.ReplicatedStorage,"BikeEvent",nil);local e=Obj("BikeEvent");e.Parent=S.ReplicatedStorage;rawset(e,"FireServer",function(_,...) SENT[#SENT+1]={...} end)
function go(...) NOW=NOW+1;Gauges.run(...) end''')
def look(n):
    texts=[e.Text for e in G.dial(n)._c.values() if e._p.ClassName=='TextLabel' and e._p.Name!='Mark'];marks=[e.Text for e in G.dial(n)._c.values() if e._p.Name=='Mark' and e._p.Parent is not None]
    ticks=[e for e in G.dial(n)._c.values() if e._p.Name=='Tick'];return texts,marks,sum(e.BackgroundTransparency==0 for e in ticks),sum(e.BackgroundColor3.G<.5 for e in ticks),len(ticks)
for id,best in [(i,None) for i in G.Bikes.Order.values()]+[('Bus',102),('BusElectric',102)]:
    most,red=G.Engines.dial(id);top=best or G.Specs.of(id).top
    G.go(id,top,(red or most)*1000,3,False,0,best);s,sm,sl,_,n=look('Speed');r,rm,rl,hot,_=look('Revs')
    gear='3' if G.Gearbox.has(id) else 'D'
    say(str(math.floor(top+.5)) in s and float(sm[-1])>=top*.98-20 and sl<n and .75*n<sl and gear in r and 'AUTO' in r and (red is None or 0<hot<n*.35),f'{id}: {top} km/h on a dial to {sm}, revs to {rm}, red from {red}')
def letter(*a): G.go(*a);r=look('Revs')[0];return r[0],r[2]
say(letter('XSR155',0,1400,1,False,0)==('N','AUTO') and letter('XSR155',30,4000,2,True,0)==('2','MANUAL') and letter('XSR155',40,9000,2,True,1)==('2','MANUAL ▲') and letter('Brio',-5,1500,1,True,0)==('R','MANUAL') and letter('Brio',60,1500,4,False,0)==('4','AUTO') and letter('Scoopy2017',0,1700,1,False,0)==('N','AUTO') and letter('Scoopy2017',20,5000,1,False,0)==('D','AUTO'),'N, R, D and the gear, automatic and manual, and an arrow when it is time to change')
say(letter('XSR155',0,1400,1,True,0)==('1','MANUAL'),'manual and standing still: the gear it is in')
say(look('Revs')[2]>0,'the revs of an engine that idles show');G.go(None,0,0,1,False,0);say(not G.DIALS.Visible,'nothing to drive: no dials')
G.go('Brio',10,1000,1,False,0);seen=G.DIALS.Visible;G.Gauges.set(False);G.go('Brio',10,1000,1,False,0)
say(seen and not G.DIALS.Visible and list(G.SENT[1].values())==['gauges',False],'hidden in the menu: gone, and the server is told')
L.execute('for _,bad in ipairs({1,"no"}) do Graphics.gauges(player,bad) end;KEPT=player:GetAttribute("Gauges");Graphics.gauges(player,true)');say(G.KEPT is False and G.Gauges.shown(),'the server takes only on and off')
if '--dump' in sys.argv:
    G.go('XSR155',57,7900,4,True,0);o=[]
    num=lambda v:[float(q) for q in (v.values() if lupa.lua_type(v)=='table' else v)]
    for x,n in((0,'Speed'),(212,'Revs')):
        for e in G.dial(n)._c.values():
            p=e._p
            if p.Parent is None and p.Name=='Mark': continue
            if p.ClassName in('Frame','TextLabel'): o.append(dict(x=x,c=p.ClassName,pos=num(p.Position),size=num(p.Size),turn=p.Rotation or 0,bg=[p.BackgroundColor3.R,p.BackgroundColor3.G,p.BackgroundColor3.B],see=p.BackgroundTransparency,text=p.Text,px=p.TextSize,ink=p.TextColor3 and [p.TextColor3.R,p.TextColor3.G,p.TextColor3.B]))
    json.dump(o,open(sys.argv[sys.argv.index('--dump')+1],'w'))
print('ALL OK' if ok else 'SOMETHING FAILED');sys.exit(not ok)
