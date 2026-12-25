local Dora = require('Dora')
local Vec2, Color, Color3, Node = Dora.Vec2, Dora.Color, Dora.Color3, Dora.Node
local abs, min, max, floor = math.abs, math.min, math.max, math.floor
local W = 390
local FONT = 'Font/FruitMarket.ttf'
local ink, paper, muted = 0xFF293426, 0xFFFFEFC6, 0xFFD5BE8A
local lime, melon, yellow = 0xFFDAE68C, 0xFFF58B70, 0xFFFFC76E
local bark, wood, straw = 0xFF492F27, 0xFFA96C48, 0xFFE6A967
local names = {apple='苹果',pear='梨',orange='橙子'}
local colors = {apple=melon,pear=lime,orange=yellow}
local reasons = {cut='果片撞上整果了',late='果片掉下去了',deliveryLate='入篮超时，准备重抛'}

local function clamp(v,a,b) return max(a,min(b,v)) end
local function mix(a,b,t) return a+(b-a)*t end
local function fade(c,a) return Color((floor(clamp(a,0,1)*((c>>24)&255))<<24)|(c&0xFFFFFF)) end
local function rect(draw,x,y,w,h,c)
  draw:drawRect(Dora.Rect(x-w/2,y-h/2,w,h),Color(c))
end
local function line(draw,x1,y1,x2,y2,r,c)
  if x1==x2 and y1==y2 then return end
  draw:drawSegment(Vec2(x1,y1),Vec2(x2,y2),r,c)
end
local function frame(draw,x,y,w,h,outer,inner)
  rect(draw,x,y,w,h-8,outer)
  rect(draw,x,y,w-8,h,outer)
  rect(draw,x,y,w-6,h-12,inner)
  rect(draw,x,y,w-12,h-6,inner)
end

return function(Rules, sound, manual)
  local stage = Node():addTo(Dora.Director.ui)
  local stencil = Dora.DrawNode()
  local clip = Dora.ClipNode(stencil):addTo(stage)
  local backdrop = Dora.DrawNode():addTo(clip,-1)
  local bg = Dora.DrawNode():addTo(clip,0)
  local sprites = Node():addTo(clip,1)
  local effects = Dora.DrawNode():addTo(clip,2)
  local panels = Dora.DrawNode():addTo(clip,3)
  local chrome = Node():addTo(clip,4)
  local hud = Dora.DrawNode():addTo(clip,5)
  local words = Node():addTo(clip,6)
  local masks = {}
  for _,key in ipairs({'wood-card','wood-card-large','wood-header','wood-button','wood-button-small','wood-quiet','wood-pause'}) do
    local sprite=assert(Dora.Sprite('Art/'..key..'.png')):addTo(chrome)
    sprite.filter='Point'
    masks[key]=sprite
  end

  local function woodPanel(key,x,y,pressed)
    local sprite=masks[key]
    sprite.position=Vec2(x,y-(pressed and 2 or 0))
    sprite.color3=Color3(pressed and 0xFFE0AE or 0xFFFFFF)
    sprite.visible=true
  end
  local input = Node():addTo(stage)
  local labels, pool, counts, particles = {}, {}, {}, {}
  local H, vw0, vh0, topInset, bottomInset = 780,0,0,0,0
  local screen, run, captured, tail, notice, noticeX, noticeY = 'home',nil,nil,nil,nil,0,0
  local clock, tailLife, noticeLife, noticeColor = 0,0,0,paper
  local returnHalf, boardStyle

  local function text(key, value, x,y,size,color)
    local label = labels[key]
    if not label then
      label = assert(Dora.Label(FONT,size)):addTo(words)
      labels[key] = label
    end
    label.position = Vec2(x,y)
    if label.text ~= value then label.text = value end
    label.color3 = Color3(color&0xFFFFFF)
    label.visible = true
  end

  local function fruit(kind,side,x,y,size,angle,alpha)
    local suffix = side==-1 and '-left' or side==1 and '-right' or ''
    local key = kind..suffix
    local index = (counts[key] or 0)+1
    counts[key] = index
    pool[key] = pool[key] or {}
    local sprite = pool[key][index]
    if not sprite then
      sprite = assert(Dora.Sprite('Art/'..key..'.png')):addTo(sprites)
      sprite.filter='Point'
      pool[key][index] = sprite
    end
    sprite.visible = true
    sprite.x,sprite.y = x-(side or 0)*size/4,y
    sprite.scaleX,sprite.scaleY = size/sprite.width,size/sprite.width
    sprite.angle,sprite.opacity = angle or 0,alpha or 1
  end

  local function layout()
    local size = Dora.View.size
    vw0,vh0=size.width,size.height
    H=clamp(W*vh0/max(1,vw0),640,920)
    local scale=min(vw0/W,vh0/H)
    stage.scaleX,stage.scaleY=scale,scale
    input.size=Dora.Size(W,H)
    topInset,bottomInset=0,0
    local safe,visual=Dora.App.safeArea,Dora.App.visualSize
    if safe and visual and safe.height>0 and visual.height>0 and scale>0 and Dora.App.platform~='macOS' then
      local pad=max(0,(vh0-H*scale)/2)
      topInset=max(0,((visual.height-safe.top)*vh0/visual.height-pad)/scale)
      bottomInset=max(0,(safe.bottom*vh0/visual.height-pad)/scale)
    end
    boardStyle=nil
    stencil:clear()
    rect(stencil,0,0,W,H,0xFFFFFFFF)
  end

  local function buttons()
    if screen=='home' then return {start={x=0,y=-H/2+128+bottomInset,w=242,h=60,label='开始缝果'}} end
    if screen=='pause' then return {resume={x=0,y=-21,w=228,h=57,label='继续'},home={x=0,y=-91,w=228,h=50,label='回到首页',quiet=true}} end
    if screen=='between' then return {next={x=0,y=-55,w=228,h=57,label='下一关'}} end
    if screen=='done' then return {again={x=0,y=-73,w=228,h=57,label='再来一局'},home={x=0,y=-143,w=228,h=50,label='回到首页',quiet=true}} end
    if screen=='game' then return {pause={x=151,y=H/2-43-topInset,w=54,h=52,label='Ⅱ',quiet=true}} end
    return {}
  end

  local function hit(x,y)
    for key,b in pairs(buttons()) do
      if abs(x-b.x)<=b.w/2 and abs(y-b.y)<=b.h/2 then return key end
    end
  end

  local function cancel() captured,tail,tailLife=nil,nil,0 end

  local function press(key)
    sound('pick')
    if key=='start' or key=='again' then
      run,screen,particles,notice=Rules.new(),'game',{},nil
    elseif key=='home' then
      run,screen,particles,notice=nil,'home',{},nil
    elseif key=='pause' then
      screen='pause'
    elseif key=='resume' then
      screen='game'
    elseif key=='next' and run:nextStage() then
      screen,notice='game',nil
    end
    returnHalf=nil
    cancel()
  end

  local function down(x,y,id)
    if captured or abs(x)>W/2 or abs(y)>H/2 then return false end
    local button=hit(x,y)
    if button then captured={id=id,button=button}; return true end
    if screen~='game' then return false end
    local stroke=run:begin(x,y)
    if not stroke then return false end
    captured,tail,tailLife,returnHalf={id=id,stroke=stroke},nil,0,nil
    return true
  end

  local function move(x,y,id)
    if captured and captured.id==id and captured.stroke and screen=='game' then
      run:trace(captured.stroke,x,y)
    end
  end

  local function up(x,y,id)
    if not captured or captured.id~=id then return end
    local old=captured
    captured=nil
    if old.button then
      if hit(x,y)==old.button then press(old.button) end
    elseif screen=='game' then
      run:finish(old.stroke,x,y)
      if old.stroke.revision==run.revision then
        tail,tailLife=old.stroke.points,0.20
        if run.phase=='flight' then returnHalf={drag=old.stroke,life=0.18} end
      end
    end
  end

  local function pop(x,y,color,count)
    for i=1,count do
      if #particles>=96 then table.remove(particles,1) end
      local angle = 6.283*i/count+clock
      local speed=50+(i*31)%132
      particles[#particles+1]={x=x,y=y,vx=math.cos(angle)*speed,vy=math.sin(angle)*speed,
        life=0.28+(i%5)*0.073,color=color,size=2+i%4}
    end
  end

  local function announce(value,x,y,color,time)
    notice,noticeX,noticeY,noticeColor,noticeLife=value,x,y,color,time
  end

  local function consume()
    for _,e in ipairs(run.events) do
      if e.kind=='pick' then
        sound('pick')
        pop(e.x,e.y,yellow,6)
      elseif e.kind=='sew' then
        sound('sew')
        pop(e.x,e.y,yellow,17)
      elseif e.kind=='miss' then
        sound('miss')
        pop(e.x,e.y,melon,19)
        announce(reasons[e.reason],0,161,melon,1.12)
        if e.fruit then run.cut=e.fruit end
        if captured and captured.stroke then
          tail,tailLife=captured.stroke.points,0.2
          captured=nil
        end
      elseif e.kind=='wrong' then
        sound('miss')
        pop(e.x,e.y,melon,12)
        announce('篮子不对，再拖一次',0,161,melon,0.95)
      elseif e.kind=='readyToDeliver' then
        tail,tailLife=nil,0
      elseif e.kind=='short' then
        announce('贴近另一半再松手',0,161,muted,0.85)
      elseif e.kind=='score' then
        sound('basket')
        pop(e.x,e.y,lime,21)
        announce((e.perfect and '漂亮！  +' or '+')..e.value,0,161,lime,0.95)
      elseif e.kind=='clear' then
        sound('clear')
        cancel()
        screen=run.phase=='done' and 'done' or 'between'
      end
    end
    run.events={}
  end

  local function drawBoard()
    local style=screen=='home' and 'home' or 'game'
    if boardStyle==style then return end
    boardStyle=style
    backdrop:clear()
    rect(backdrop,0,0,W,H,ink)
    rect(backdrop,0,0,370,H,0xFF364731)
    for _,x in ipairs({-183,183}) do
      rect(backdrop,x,0,16,H,bark)
      rect(backdrop,x,0,8,H,wood)
      rect(backdrop,x-2,0,2,H,straw)
    end
    for row=-5,6 do
      for column=-4,4 do
        local x=column*39+(row%2)*10
        local y=row*79
        rect(backdrop,x,y,3,3,0xFF526345)
        rect(backdrop,x+5,y+5,7,2,0xFF46573D)
      end
    end
    if style=='game' then
      frame(backdrop,0,-38,350,476,bark,wood)
      rect(backdrop,0,-32,332,446,0xFF30402D)
      rect(backdrop,0,-28,328,435,0xFF3B5037)
      for row=-3,2 do
        local y=row*59
        rect(backdrop,0,y,324,2,0xFF40573C)
        for column=-4,4 do
          local x=column*34+(row%2)*12
          rect(backdrop,x,y+18,3,3,0xFF506648)
        end
      end
      rect(backdrop,0,-243,338,48,bark)
      rect(backdrop,0,-224,338,28,0xFF9E6C49)
      rect(backdrop,0,-211,338,4,straw)
      rect(backdrop,0,-260,338,4,0xFF6E4A35)
      for x=-137,137,34 do
        rect(backdrop,x,-221,14,2,0xFFC58B5B)
        rect(backdrop,x+13,-229,16,2,0xFF86583E)
      end
    end
  end

  local function drawBasket(index,box)
    local x,y=box.x,box.y
    local tint=box.kind and colors[box.kind] or yellow
    local stroke=captured and captured.stroke
    local hover=stroke and stroke.whole and run:basketAt(stroke.x,stroke.y)==box
    local matched=run.phase=='deliver' and run:matches(box)
    local scored=run.phase=='scored' and run.delivery.box==box
    local badge=hover and (matched and lime or melon) or scored and lime or tint
    local w=box.width
    rect(bg,x,y-23,w-10,8,0xFF65422F)
    frame(bg,x,y,w,51,bark,0xFF734933)
    rect(bg,x,y+12,w-14,20,0xFF302D22)
    rect(bg,x,y+18,w-12,10,0xFF533927)
    rect(bg,x,y+23,w+3,6,hover and badge or straw)
    rect(bg,x,y-10,w-8,21,wood)
    rect(bg,x,y-2,w-8,4,straw)
    rect(bg,x,y-14,w-10,3,0xFF855537)
    for _,side in ipairs({-1,1}) do
      rect(bg,x+side*(w/2-10),y-7,7,27,straw)
      rect(bg,x+side*(w/2-10),y-14,3,3,bark)
    end
    rect(bg,x,y-13,box.kind and 51 or 38,23,bark)
    rect(bg,x,y-13,box.kind and 47 or 34,19,badge)
    if box.kind then fruit(box.kind,0,x,y-12,20,0,1) end
    text('basket'..index,box.kind and names[box.kind]..'篮' or '收果篮',x,y-40,16,paper)
  end

  local function renderFlight()
    local stroke=captured and captured.stroke
    if run.phase=='flight' then
      local mate=run:dragged(stroke)
      local close=mate and run:closeEnough(stroke,mate)
      if mate then
        local sx,sy=run:snapPoint(stroke,mate)
        local c=close and lime or yellow
        for _,direction in ipairs({-1,1}) do
          rect(effects,sx+direction*22,sy,2,31,c)
          rect(effects,sx,sy+direction*22,28,2,c)
        end
        if close then text('lock','松手合拢',mate.x,mate.y+51,16,lime) end
      end
      for _,item in ipairs(run:items()) do
        local held=mate and item.side==stroke.side
        local marked=mate and item.side~=0 and (held or close)
        local tint=colors[item.kind]
        local x,y=item.x,item.y
        if held then
          x,y=stroke.x,stroke.y
        elseif returnHalf and returnHalf.drag.revision==run.revision and returnHalf.drag.side==item.side then
          local t=1-returnHalf.life/0.18
          x,y=mix(returnHalf.drag.x,x,t),mix(returnHalf.drag.y,y,t)
        end
        if item.side==0 then
          local y=item.y-38
          rect(bg,item.x,y,16,2,melon)
          text('whole','整果',item.x,item.y+43,14,melon)
        end
        fruit(item.kind,item.side,x,y,item.side==0 and 58 or 75,held and 0 or item.rotation,1)
        if item.side~=0 then
          for i=-2,2 do rect(effects,x-item.side*17,y+i*7,3,3,marked and yellow or tint) end
        end
      end
    elseif run.phase=='sew' then
      local s=run.seam
      local t=clamp(1-run.wait/Rules.sewTime,0,1)
      local k=1-(1-t)^3
      fruit(s.fruit,-1,mix(s.left.x,s.x-16,k),mix(s.left.y,s.y,k),75,mix(s.left.rotation,0,k))
      fruit(s.fruit,1,mix(s.right.x,s.x+16,k),mix(s.right.y,s.y,k),75,mix(s.right.rotation,0,k))
      for offset=-15,15,6 do
        line(effects,mix(s.left.x,s.x+5,k),mix(s.left.y,s.y,k)+offset,
          mix(s.right.x,s.x-5,k),mix(s.right.y,s.y,k)+offset,1.4,fade(yellow,k))
      end
    elseif run.phase=='deliver' then
      local x,y=run:wholePosition()
      local held=stroke and stroke.whole
      if held then x,y=stroke.x,stroke.y end
      local tint=colors[run.seam.fruit]
      fruit(run.seam.fruit,0,x,y,held and 66 or 78,0,1)
      if not held then
        local gap=39+3*math.sin(clock*7)
        for _,dx in ipairs({-1,1}) do
          for _,dy in ipairs({-1,1}) do
            rect(effects,x+dx*gap,y+dy*(gap-4),2,12,tint)
            rect(effects,x+dx*(gap-5),y+dy*gap,12,2,tint)
          end
        end
      end
      if run.deliveryLeft then
        local full=Rules.stages[run.stage].deliveryTime
        local w=84*clamp(run.deliveryLeft/full,0,1)
        rect(effects,x,y+51,84,5,0xFF514167)
        rect(effects,x-42+w/2,y+51,w,5,run.deliveryLeft<1.2 and melon or lime)
      end
    elseif run.phase=='scored' then
      local delivery=run.delivery
      local t=clamp((1-run.wait/Rules.scoreTime)*2,0,1)
      fruit(run.seam.fruit,0,mix(delivery.x,delivery.box.x,t),mix(delivery.y,delivery.box.y-5,t),66*(1-t)+18,t*25,1-t)
    elseif run.phase=='retry' and run.cut then
      local f=run.cut
      local dt=0.78-run.wait
      for _,dir in ipairs({-1,1}) do
        fruit(f.kind,dir,f.x+dir*(15+dt*82),f.y+dt*110-dt*dt*335,62,dir*dt*150,clamp(1-dt/0.70,0,1))
      end
    end
  end

  local function drawTrail()
    local list=captured and captured.stroke and captured.stroke.points or tail
    if list and #list>=2 then
      for i=2,#list do
        local a,b=list[i-1],list[i]
        local weight=(captured and 1 or tailLife/0.20)*(0.40+0.60*i/#list)
        line(effects,a.x,a.y,b.x,b.y,4,fade(bark,weight*0.75))
        line(effects,a.x,a.y,b.x,b.y,1.8,fade(yellow,weight))
        if i%2==0 then rect(effects,b.x,b.y,4,4,(floor(weight*255)<<24)|0xFFE5A2) end
      end
    end
  end

  local function drawGame()
    local top=H/2-topInset
    woodPanel('wood-header',0,top-43)
    text('stage',Rules.stages[run.stage].name,-101,top-33,24,paper)
    text('score',string.format('%05d',run.score),51,top-33,28,paper)
    local waves=#Rules.stages[run.stage].waves
    for i=1,waves do
      local c=i<run.wave and lime or i==run.wave and paper or 0xFF68442F
      rect(hud,-151+(i-1)*18,top-64,11,6,c)
    end
    if run.combo>1 then text('combo',run.combo..' 连击',72,top-66,15,lime) end
    for index,box in ipairs(run:baskets()) do drawBasket(index,box) end
    renderFlight()
    local spec=run:spec()
    local hint=spec.block and '拖半片绕过整果' or '拖住一半，贴到另一半'
    if run.phase=='deliver' then
      hint=run.stage==1 and '拖起整颗水果，放进收果篮' or ('拖起整颗水果，送到'..names[spec.kind]..'篮')
    elseif run.phase=='retry' then
      hint='下一抛马上来'
    elseif run.phase=='scored' then
      hint='入篮成功'
    end
    local hintY=-H/2+36+bottomInset
    frame(panels,0,hintY,350,39,bark,0xFF593D2E)
    text('hint',hint,0,hintY,18,paper)
    if notice and noticeLife>0 and screen=='game' then
      text('notice',notice,noticeX,noticeY,23,noticeColor)
    end
    drawTrail()
  end

  local function drawHome()
    local center=H*0.017
    frame(bg,0,center,330,238,bark,wood)
    rect(bg,0,center+3,312,222,0xFF354631)
    rect(bg,0,center-95,312,22,0xFF8A5B40)
    rect(bg,0,center-84,312,4,straw)
    local top=center+118
    rect(bg,0,top+8,340,40,bark)
    for i=0,9 do
      local x=-148+i*33
      local tint=i%2==0 and 0xFFD97859 or paper
      rect(bg,x,top+7,32,35,tint)
      rect(bg,x,top-10,23,9,tint)
      rect(bg,x,top-15,13,5,tint)
    end
    local wave=math.sin(clock*2.5)
    fruit('apple',-1,-55-wave*6,center-3+wave*6,144,-12+wave*3,1)
    fruit('apple',1,60+wave*6,center-6-wave*6,144,10+wave*3,1)
    fruit('pear',0,122,center+49-wave*4,50,-13,1)
    fruit('orange',0,-119,center-69+wave*4,48,14,1)
    for i=-2,2 do
      local y=center+i*12-5
      line(effects,-22,y,0,y+4,2,Color(yellow))
      line(effects,0,y+4,22,y-3,2,Color(yellow))
    end
    frame(bg,0,center+180,310,64,bark,0xFF704B35)
    text('titleShade','一笔缝果',2,center+177,48,bark)
    text('title','一笔缝果',0,center+181,48,paper)
    text('subtitle','拖半片拼好，再拖进篮子',0,center-143,19,muted)
  end

  local function overlay()
    rect(panels,0,0,W,H,0xC21A251B)
    woodPanel(screen=='done' and 'wood-card-large' or 'wood-card',0,-5)
    if screen=='pause' then
      text('overlayTitle','暂停',0,80,36,ink)
    elseif screen=='between' then
      local nextStage=Rules.stages[run.stage+1]
      text('overlayTitle',Rules.stages[run.stage].name..'完成',0,86,32,ink)
      text('overlayLine',nextStage.name,0,38,24,bark)
      text('overlayHelp',run.stage==1 and '拖进同种水果的篮子' or '加入橙子，抛果和入篮都更快',0,3,17,bark)
    else
      text('overlayTitle','收摊！',0,105,48,ink)
      text('overlayLine','得分  '..run.score,0,47,28,bark)
      text('overlayHelp','最长连击  '..run.bestCombo..'   失误  '..run.mistakes,0,7,18,bark)
    end
  end

  local function render()
    bg:clear(); effects:clear(); panels:clear(); hud:clear()
    for _,sprite in pairs(masks) do sprite.visible=false end
    for _,label in pairs(labels) do label.visible=false end
    for key,n in pairs(counts) do
      for i=1,n do pool[key][i].visible=false end
    end
    counts={}
    drawBoard()
    if screen=='home' then drawHome() else drawGame() end
    for _,p in ipairs(particles) do
      rect(effects,p.x,p.y,p.size,p.size,(floor(clamp(p.life*3,0,1)*255)<<24)|(p.color&0xFFFFFF))
    end
    if screen=='pause' or screen=='between' or screen=='done' then
      for _,label in pairs(labels) do label.visible=false end
      masks['wood-header'].visible=false
      hud:clear()
      overlay()
    end
    for key,b in pairs(buttons()) do
      local pressed=captured and captured.button==key
      local panel=key=='pause' and 'wood-pause' or key=='start' and 'wood-button' or b.quiet and 'wood-quiet' or 'wood-button-small'
      if not b.quiet and key~='start' then
        rect(panels,b.x,b.y-1,b.w+4,b.h+5,bark)
      end
      woodPanel(panel,b.x,b.y,pressed)
      text('button'..key,b.label,b.x,b.y-(pressed and 2 or 0),b.quiet and 18 or 24,b.quiet and paper or ink)
    end
  end

  local function step(dt)
    dt=min(dt or 0,0.05)
    clock=clock+dt
    local size=Dora.View.size
    if size.width~=vw0 or size.height~=vh0 then cancel(); layout() end
    if screen=='game' then
      local revision=run.revision
      run:step(dt)
      if captured and captured.stroke then run:checkHeld(captured.stroke) end
      consume()
      if returnHalf then
        returnHalf.life=returnHalf.life-dt
        if returnHalf.life<=0 then returnHalf=nil end
      end
      if revision~=run.revision then run.cut=nil; cancel() end
      for i=#particles,1,-1 do
        local p=particles[i]
        p.life=p.life-dt
        if p.life<=0 then table.remove(particles,i)
        else
          p.x,p.y,p.vy=p.x+p.vx*dt,p.y+p.vy*dt,p.vy-230*dt
        end
      end
      tailLife,noticeLife=max(0,tailLife-dt),max(0,noticeLife-dt)
      if tailLife==0 then tail=nil end
    end
    render()
  end

  local function loc(tc)
    local p=stage:convertToNodeSpace(tc.worldLocation)
    return p.x,p.y
  end
  input.touchEnabled,input.swallowTouches=true,true
  input:onTapBegan(function(tc)
    if not tc.first or (tc.fromMouse and tc.mouseButton~=1) then tc.enabled=false; return end
    local x,y=loc(tc)
    if not down(x,y,tc.id) then tc.enabled=false end
  end)
  input:onTapMoved(function(tc) local x,y=loc(tc); move(x,y,tc.id) end)
  input:onTapEnded(function(tc) local x,y=loc(tc); up(x,y,tc.id) end)
  stage:onAppEvent(function(ev)
    if ev=='WillEnterBackground' or ev=='WindowHidden' or ev=='WindowFocusLost' or ev=='BackButton' then
      cancel()
      if screen=='game' then screen='pause' end
    end
  end)
  local previousClear,previousIdle=Dora.Director.clearColor,Dora.App.idled
  Dora.Director.clearColor,Dora.App.idled=Color(0xFF293426),false
  stage:onCleanup(function()
    cancel()
    Dora.Director.clearColor,Dora.App.idled=previousClear,previousIdle
  end)
  layout()
  render()
  if not manual then stage:schedule(function(dt) step(dt); return false end) end
  return {
    down=down,move=move,up=up,step=step,cancel=cancel,
    snapshot=function() return {screen=screen,run=run,buttons=buttons(),height=H} end,
  }
end
