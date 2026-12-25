local Rules = {}
local Run = {}
Run.__index = Run

local W = 390
local snapRadius = 34
Rules.snapRadius = snapRadius
local min, max, abs = math.min, math.max, math.abs
local function basket(kind,x,width)
  return {kind=kind,x=x,y=-230,width=width,height=54}
end

local stages = {
  {name='单篮练手', baskets={basket(nil,0,134)}, waves={
    {kind='apple', duration=5.0, spread=92},
    {kind='apple', block='pear', duration=4.9, spread=98},
    {kind='apple', block='pear', duration=4.4, spread=104, drift=24, offset=24},
  }},
  {name='双篮分果', deliveryTime=5.5, baskets={basket('apple',-92,120),basket('pear',92,120)}, waves={
    {kind='apple', duration=4.2, spread=96},
    {kind='pear', duration=3.95, spread=98, offset=-14},
    {kind='apple', block='pear', duration=3.65, spread=104, drift=28, offset=-26},
    {kind='pear', block='orange', duration=3.4, spread=100, drift=-23, offset=30},
    {kind='apple', block='orange', duration=3.2, spread=103, drift=30, offset=22},
  }},
  {name='三篮冲刺', deliveryTime=3.6, baskets={basket('apple',-125,100),basket('orange',0,100),basket('pear',125,100)}, waves={
    {kind='orange', duration=3.25, spread=95, offset=-16},
    {kind='pear', block='apple', duration=3.1, spread=103, drift=-36, offset=-22},
    {kind='apple', block='orange', duration=3.0, spread=104, drift=36, offset=12},
    {kind='orange', block='pear', duration=2.9, spread=96, drift=-37, offset=28},
    {kind='pear', block='orange', duration=2.85, spread=98, drift=33, offset=13},
    {kind='apple', block='pear', duration=2.8, spread=98, drift=-35, offset=-14},
  }},
}
Rules.stages = stages
Rules.sewTime = 0.19
Rules.scoreTime = 0.40

local function clamp(v, lo, hi)
  return max(lo, min(v, hi))
end

local function makeFruit(kind, side, x, y, rotation)
  return {kind=kind, side=side, x=x, y=y, rotation=rotation, radius=side == 0 and 22 or 23}
end

local function distanceSquared(x,y,fruit)
  return (x-fruit.x)^2+(y-fruit.y)^2
end

local function alongSegment(x0,y0,x1,y1,fruit)
  local dx,dy=x1-x0,y1-y0
  local a=dx*dx+dy*dy
  local t=a>0 and clamp(((fruit.x-x0)*dx+(fruit.y-y0)*dy)/a,0,1) or 0
  return distanceSquared(x0+t*dx,y0+t*dy,fruit)
end

function Rules.new()
  return setmetatable({stage=1, wave=1, score=0, combo=0, bestCombo=0, mistakes=0,
    time=0, age=0, revision=0, events={}, phase='ready', wait=0.46}, Run)
end

function Run:spec()
  return stages[self.stage].waves[self.wave]
end

function Run:items()
  local spec = self:spec()
  if not spec or self.phase ~= 'flight' then return {} end
  local u = clamp(self.age/spec.duration, 0, 1)
  local rise = 4*u*(1-u)
  local x = (spec.offset or 0)+(spec.drift or 0)*(u-0.5)*1.9
  local y = -241+322*rise
  local span = spec.spread+34*(1-rise)
  local tilt = 15*(u-0.5)
  local items = {
    makeFruit(spec.kind, -1, x-span, y+7+tilt, -9+18*u),
    makeFruit(spec.kind, 1, x+span, y-5-tilt, 12-22*u),
  }
  if spec.block then
    local v = (u-0.15)/0.58
    if v > 0 and v < 1 then
      items[3] = makeFruit(spec.block, 0, x+((self.stage-1)*16*math.sin(v*math.pi*2)),
        -225+310*4*v*(1-v), (v-0.5)*37)
    end
  end
  return items
end

function Run:baskets()
  return stages[self.stage].baskets
end

function Run:basketAt(x,y)
  for _,box in ipairs(self:baskets()) do
    if abs(x-box.x)<=box.width/2+3 and abs(y-box.y)<=box.height/2 then return box end
  end
end

function Run:matches(box)
  return box and (not box.kind or box.kind==self.seam.fruit)
end

function Run:emit(kind, event)
  event = event or {}
  event.kind = kind
  self.events[#self.events+1] = event
end

function Run:retry(reason, fruit)
  self.phase, self.wait = 'retry', 0.78
  self.combo = 0
  self.mistakes = self.mistakes+1
  self:emit('miss', {reason=reason, fruit=fruit, x=fruit and fruit.x or 0, y=fruit and fruit.y or 65})
end

function Run:begin(x,y)
  if abs(x)>W/2 or y < -270 or y > 205 then return nil end
  if self.phase=='deliver' then
    local sx,sy=self:wholePosition()
    if (x-sx)^2+(y-sy)^2<=42^2 then
      self.returnWhole=nil
      self:emit('pick',{x=sx,y=sy})
      return {whole=true,revision=self.revision,x=sx,y=sy,
        offsetX=sx-x,offsetY=sy-y,points={{x=sx,y=sy}}}
    end
    return nil
  end
  if self.phase~='flight' then return nil end
  for _,fruit in ipairs(self:items()) do
    if fruit.side~=0 and distanceSquared(x,y,fruit)<=29^2 then
      self:emit('pick',{x=fruit.x,y=fruit.y})
      return {side=fruit.side,revision=self.revision,fruit=fruit,x=fruit.x,y=fruit.y,
        offsetX=fruit.x-x,offsetY=fruit.y-y,points={{x=fruit.x,y=fruit.y}}}
    end
  end
end

function Run:dragged(drag)
  local items=self:items()
  if not drag or drag.whole or drag.revision~=self.revision or #items<2 then return nil end
  local index = drag.side==-1 and 1 or 2
  return items[3-index],items[3]
end

function Run:snapPoint(drag,mate)
  local x=clamp(mate.x+drag.side*31,-W/2+16,W/2-16)
  return x,mate.y
end

function Run:closeEnough(drag,mate)
  if not mate then return false end
  local x,y=self:snapPoint(drag,mate)
  return (drag.x-x)^2+(drag.y-y)^2<=snapRadius^2
end

function Run:checkHeld(drag)
  local _,block=self:dragged(drag)
  if block and distanceSquared(drag.x,drag.y,block)<(block.radius+13)^2 then
    self:retry('cut',block)
  end
end

function Run:wholePosition()
  local seam=self.seam
  local back=self.returnWhole
  if not back then return seam.x,seam.y end
  local t=clamp(back.life/0.20,0,1)
  return seam.x+(back.x-seam.x)*t,seam.y+(back.y-seam.y)*t
end

function Run:trace(drag,x,y)
  if drag.revision~=self.revision then return end
  local mate,block=self:dragged(drag)
  if drag.whole then
    if self.phase~='deliver' then return end
  elseif not mate then
    return
  end
  x,y=clamp(x+drag.offsetX,-W/2+12,W/2-12),clamp(y+drag.offsetY,-267,204)
  if (x-drag.x)^2+(y-drag.y)^2 < 0.6^2 then return end
  drag.points[#drag.points+1]={x=x,y=y}
  if #drag.points>24 then table.remove(drag.points,1) end
  if block and alongSegment(drag.x,drag.y,x,y,block)<(block.radius+13)^2 then
    self:retry('cut',block)
    return
  end
  drag.x,drag.y=x,y
end

function Run:finish(drag,x,y)
  self:trace(drag,x,y)
  if drag.whole then
    if self.phase~='deliver' or drag.revision~=self.revision then return end
    local box=self:basketAt(drag.x,drag.y)
    if self:matches(box) then
      self:scoreFruit(drag,box)
    else
      self.returnWhole={x=drag.x,y=drag.y,life=0.20}
      if box then
        self.combo=0
        self.mistakes=self.mistakes+1
        self:emit('wrong',{x=box.x,y=box.y})
      end
    end
    return
  end
  local mate=self:dragged(drag)
  if not mate then return end
  if not self:closeEnough(drag,mate) then
    self:emit('short',{x=drag.x,y=drag.y})
    return
  end
  local spec=self:spec()
  local held=makeFruit(drag.fruit.kind,drag.side,drag.x,drag.y,0)
  local left,right=held,mate
  if drag.side==1 then left,right=mate,held end
  local fx,fy=(left.x+right.x)/2,(left.y+right.y)/2
  self.seam={left=left,right=right,x=fx,y=fy,fruit=spec.kind,
    perfect=abs(self.age/spec.duration-0.5)<0.20}
  self.phase,self.wait='sew',Rules.sewTime
  self:emit('sew',{x=fx,y=fy})
end

function Run:scoreFruit(drag,box)
  local seam=self.seam
  self.combo=self.combo+1
  self.bestCombo=max(self.bestCombo,self.combo)
  local earned=100+min(self.combo-1,10)*25+(seam.perfect and 50 or 0)
  self.score=self.score+earned
  self.delivery={x=drag.x,y=drag.y,box=box}
  self:emit('score',{x=box.x,y=box.y,value=earned,perfect=seam.perfect})
  self.phase,self.wait='scored',Rules.scoreTime
end

function Run:step(dt)
  if self.phase=='cleared' or self.phase=='done' then return end
  self.time=self.time+dt
  if self.phase=='flight' then
    self.age=self.age+dt
    if self.age>=self:spec().duration then self:retry('late') end
    return
  end
  if self.phase=='deliver' then
    if self.returnWhole then
      self.returnWhole.life=self.returnWhole.life-dt
      if self.returnWhole.life<=0 then self.returnWhole=nil end
    end
    if self.deliveryLeft then
      self.deliveryLeft=self.deliveryLeft-dt
      if self.deliveryLeft<=0 then self:retry('deliveryLate') end
    end
    return
  end
  self.wait=self.wait-dt
  if self.wait>0 then return end
  if self.phase=='sew' then
    self.phase='deliver'
    self.deliveryLeft=stages[self.stage].deliveryTime
    self:emit('readyToDeliver')
    return
  end
  if self.phase == 'scored' then
    if self.wave == #stages[self.stage].waves then
      self.phase = self.stage==#stages and 'done' or 'cleared'
      self:emit('clear')
      return
    end
    self.wave = self.wave+1
  end
  self.age,self.phase,self.seam = 0,'flight',nil
  self.deliveryLeft,self.returnWhole,self.delivery=nil,nil,nil
  self.revision = self.revision+1
end

function Run:nextStage()
  if self.phase ~= 'cleared' then return false end
  self.stage,self.wave,self.phase,self.wait = self.stage+1,1,'ready',0.48
  return true
end

return Rules
