"""What the checks need on top of their stand-in for the Roblox API since the traffic runs on the server: binary buffers, remote events
that go both ways, seeded random numbers. LUA runs right after the stand-in; it uses its Obj and signal, and the clock NOW."""
LUA=r'''
table.clone=table.clone or function(t) local c={} for k,v in pairs(t) do c[k]=v end return c end;table.clear=table.clear or function(t) for k in pairs(t) do t[k]=nil end end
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
