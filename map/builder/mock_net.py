"""What the checks need on top of their stand-in for the Roblox API since the traffic runs on the server: binary buffers, remote events
that go both ways, seeded random numbers. LUA runs right after the stand-in; it uses its Obj and signal, and the clock NOW."""
LUA=r'''
table.clone=table.clone or function(t) local c={} for k,v in pairs(t) do c[k]=v end return c end;table.clear=table.clear or function(t) for k in pairs(t) do t[k]=nil end end
table.find=table.find or function(t,v,from) for i=from or 1,#t do if t[i]==v then return i end end end
math.clamp=function(x,a,b) assert(x==x and a<=b,"bad clamp") return math.max(a,math.min(b,x)) end
typeof=typeof or function(v) return type(v)=="table" and rawget(v,"X") and rawget(v,"Z") and "Vector3" or type(v) end
do local function put(f,size,lo,hi) return function(b,at,v) assert(at>=0 and at+size<=b.size,"outside the buffer") if lo then assert(v==v and v>=lo and v<=hi,"does not fit: "..tostring(v)) v=math.floor(v) end
  local s=string.pack(f,v) for i=1,size do b[at+i]=s:byte(i) end end end
 local function get(f,size) return function(b,at) assert(at>=0 and at+size<=b.size,"outside the buffer") return (string.unpack(f,string.char(table.unpack(b,at+1,at+size)))) end end
 buffer={create=function(n) local b={size=n} for i=1,n do b[i]=0 end return b end,len=function(b) return b.size end,writef64=put("<d",8),readf64=get("<d",8),writef32=put("<f",4),readf32=get("<f",4),
  writeu8=put("<I1",1,0,255),readu8=get("<I1",1),writeu16=put("<I2",2,0,65535),readu16=get("<I2",2),writei16=put("<i2",2,-32768,32767),readi16=get("<i2",2)} end
Random={new=function(seed) local n=seed or 1 return {NextNumber=function(_,a,b) n=(n*48271)%2147483647 return a+(b-a)*(n/2147483647) end} end}
do local M=getmetatable(workspace).__index;local I=getmetatable(workspace);local old=I.__index
 local N={GetServerTimeNow=function() return NOW end,GetNetworkPing=function() return PING or 0 end,SetNetworkOwner=function(_,p) if p then owner=p end end}
 -- LOSE: the share of the unreliable messages that never arrive. SENT: bytes and the largest message of that kind
 SENT={bytes=0,most=0,count=0,reliable=0}
 function N:FireClient(p,...) assert(p,"to nobody") if rawget(self,"_p").ClassName=="UnreliableRemoteEvent" then local d=... local n=d.size+16;SENT.bytes=SENT.bytes+n;SENT.count=SENT.count+1;SENT.most=math.max(SENT.most,n);assert(n<=1000,"message too long")
   if math.random()<(LOSE or 0) then return end else SENT.reliable=SENT.reliable+1 end self.OnClientEvent:fire(...) end
 I.__index=function(o,k) if N[k] then return N[k] end return old(o,k) end end
'''
# Threads that wait, and attributes that tell when they change: for the timetables. TICK() lets those go on whose time has come.
TASKS=r'''
table.clone=table.clone or function(t) local c={} for k,v in pairs(t) do c[k]=v end return c end
do local waiting={}
 local function go(co,...) local ok,w=coroutine.resume(co,...) if not ok then error(debug.traceback(co,w),0) end if coroutine.status(co)=="suspended" then waiting[#waiting+1]={NOW+w,co} end end
 task.spawn=function(f,...) go(coroutine.create(f),...) end;task.wait=function(n) coroutine.yield(math.max(n or 0,1/60)) end
 function TICK() local due={} for i=#waiting,1,-1 do if waiting[i][1]<=NOW then due[#due+1]=table.remove(waiting,i)[2] end end for _,co in ipairs(due) do go(co) end end
 local I=getmetatable(player);local old=I.__index
 local function told(o) local s=rawget(o,"_s");s.AttributeChanged=s.AttributeChanged or signal() return s.AttributeChanged end
 local N={IsServer=function() return true end,SetAttribute=function(self,k,v) local p=rawget(self,"_p");if p["attr_"..k]==v then return end p["attr_"..k]=v;told(self):fire(k);local s=rawget(self,"_s")["attr_"..k] if s then s:fire() end end,
  GetAttribute=function(self,k) return rawget(self,"_p")["attr_"..k] end,GetAttributes=function(self) local o={} for k,v in pairs(rawget(self,"_p")) do if type(k)=="string" and k:sub(1,5)=="attr_" then o[k:sub(6)]=v end end return o end,
  GetAttributeChangedSignal=function(self,n) local s=rawget(self,"_s");s["attr_"..n]=s["attr_"..n] or signal() return s["attr_"..n] end}
 I.__index=function(o,k) if N[k] then return N[k] end if k=="AttributeChanged" then return told(o) end return old(o,k) end end
'''
