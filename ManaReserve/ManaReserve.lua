local _, ns = ...
local frame = CreateFrame('Frame', 'ManaReserveFrame', UIParent)
frame:SetSize(100, 32)
frame:SetMovable(true)
frame:SetClampedToScreen(true)
frame:RegisterForDrag('LeftButton')
local background=frame:CreateTexture(nil,'BACKGROUND'); background:Hide()
local store
local rows, db, pending = {}, nil, false
local tip = CreateFrame('GameTooltip', 'ManaReserveScanTooltip', UIParent, 'GameTooltipTemplate')
local info = C_Item and C_Item.GetItemInfo or GetItemInfo
local icon = C_Item and C_Item.GetItemIconByID or GetItemIcon
local function discover(bag, slot, id)
  if ns.excluded[id] then return end
  if ns.known[id] then return ns.known[id], ns.conjured[id] end
  local cached = store.discovered[id]
  if type(cached)=="table" then return cached.amount,cached.conjured end
  if not info(id) then return end
  local lines = {}
  if C_TooltipInfo and C_TooltipInfo.GetBagItem then
    local data = C_TooltipInfo.GetBagItem(bag, slot)
    if data and data.lines then for _, line in ipairs(data.lines) do lines[#lines+1] = line.leftText or '' end end
  else
    tip:SetOwner(UIParent, 'ANCHOR_NONE'); tip:ClearLines(); tip:SetBagItem(bag, slot)
    for i=1,tip:NumLines() do local line = _G['ManaReserveScanTooltipTextLeft'..i]; if line then lines[#lines+1] = line:GetText() or '' end end
    tip:Hide()
  end
  local text = table.concat(lines, ' '):lower():gsub('|c%x%x%x%x%x%x%x%x',''):gsub('|r','')
  if not text:find('remain seated',1,true) or text:find('health',1,true) or text:find('well fed',1,true) or text:find('food buff',1,true) or text:find('spirit',1,true) or text:find('%%') then return end
  local amount = text:match('restores?%s+([%d,%.]+)%s+mana%s+over')
  if amount then
    local n = tonumber((amount:gsub(',','')))
    if n and n > 0 then n=math.floor(n+0.5); local conjured = text:find("conjured",1,true) ~= nil; store.discovered[id]={amount=n,conjured=conjured}; return n,conjured end
  end
end
local defaults={point='CENTER',relative='CENTER',x=0,y=0,scale=1,locked=false,orientation='vertical',verticalSide='right',horizontalSide='bottom',yellow=20,red=10,spacing=4,textGap=2,font=16,fontName="",fontOutline="OUTLINE",cyanR=0,cyanG=.85,cyanB=1,cyanAlpha=1,borderAlpha=1,borderEnabled=false,borderR=0,borderG=0,borderB=0,borderSize=1,backdropEnabled=false,backdropR=0,backdropG=0,backdropB=0,backdropAlpha=.5,backdropPadding=4}
local function normalize(p)
  local out={}; for k,v in pairs(defaults) do if type(p[k])==type(v) then out[k]=p[k] else out[k]=v end end
  local function clamp(k,a,b) out[k]=math.max(a,math.min(b,out[k])) end
  clamp('backdropAlpha',0,1); clamp('backdropPadding',0,20); clamp('borderSize',1,5); clamp('scale',.5,3); clamp('red',0,999); clamp('yellow',out.red,999); clamp('spacing',0,30); clamp('textGap',0,30); clamp('font',8,24); clamp('x',-10000,10000); clamp('y',-10000,10000)
  for _,k in ipairs({'cyanR','cyanG','cyanB','borderR','borderG','borderB','backdropR','backdropG','backdropB','cyanAlpha','borderAlpha'}) do clamp(k,0,1) end
  local points={CENTER=true,TOP=true,BOTTOM=true,LEFT=true,RIGHT=true,TOPLEFT=true,TOPRIGHT=true,BOTTOMLEFT=true,BOTTOMRIGHT=true}
  for _,k in ipairs({'point','relative'}) do if not points[out[k]] then out[k]='CENTER' end end
  if out.orientation~='horizontal' then out.orientation='vertical' end
  if out.verticalSide~='left' then out.verticalSide='right' end
  if out.horizontalSide~='top' then out.horizontalSide='bottom' end
  if not ({[" "]=true,OUTLINE=true,THICKOUTLINE=true,MONOCHROME=true})[out.fontOutline] then out.fontOutline="OUTLINE" end
  return out
end
local function media()
 return LibStub and LibStub('LibSharedMedia-3.0',true)
end
local function fontPath()
 local m=media(); local path=db.fontName~='' and m and m:Fetch('font',db.fontName,true)
 return path or select(1,GameFontNormalLarge:GetFont())
end
local options, sync
local function position()
 frame:ClearAllPoints(); frame:SetPoint(db.point,UIParent,db.relative,db.x,db.y); frame:SetScale(db.scale); frame:EnableMouse(true)
end
local function dragStart() if db and not db.locked then frame:StartMoving() end end
local function dragStop() frame:StopMovingOrSizing(); local p,_,rp,x,y=frame:GetPoint(); db.point,db.relative,db.x,db.y=p,rp,x,y end
local function rowAt(i)
 if rows[i] then return rows[i] end
 local r=CreateFrame('Button',nil,frame); r:RegisterForClicks('RightButtonUp'); r:RegisterForDrag('LeftButton'); r:SetScript('OnDragStart',dragStart); r:SetScript('OnDragStop',dragStop); r:SetScript('OnClick',function() if options then options:Show(); sync() end end)
 r.icon=r:CreateTexture(nil,'ARTWORK'); r.icon:SetSize(32,32); r.icon:SetTexCoord(.07,.93,.07,.93)
 r.edges={}; for j=1,4 do r.edges[j]=r:CreateTexture(nil,'OVERLAY') end
 r.count=r:CreateFontString(nil,'OVERLAY','GameFontNormalLarge'); r.conj=r:CreateFontString(nil,'OVERLAY','GameFontNormalLarge'); rows[i]=r; return r
end
local function refresh()
 if not db then return end
 if UnitPowerMax('player',0)==0 then frame:Hide(); return end
 frame:Show(); local level=UnitLevel('player'); local ref=159
 for _,v in ipairs(ns.reference) do if level>=v[1] then ref=v[2] end end
 local primary=ns.known[ref]; local tiers={[primary]={normal=0,conj=0,id=ref}}
 for bag=0,4 do
  local slots=C_Container and C_Container.GetContainerNumSlots(bag) or GetContainerNumSlots(bag)
  for slot=1,slots do
   local id,count
   if C_Container then local item=C_Container.GetContainerItemInfo(bag,slot); if item then id,count=item.itemID,item.stackCount end
   else local _,n,_,_,_,_,_,_,_,itemID=GetContainerItemInfo(bag,slot); id,count=itemID,n end
   if id then local amount,conj=discover(bag,slot,id); if amount then
    local t=tiers[amount] or {normal=0,conj=0,id=id}; tiers[amount]=t; local k=conj and 'conj' or 'normal'; t[k]=t[k]+(count or 1)
   end end
  end
 end
 local keys={}; for amount in pairs(tiers) do if amount~=primary then keys[#keys+1]=amount end end; table.sort(keys,function(a,b)return a>b end); table.insert(keys,1,primary)
 local vertical=db.orientation=='vertical'; local before=vertical and db.verticalSide=='left' or not vertical and db.horizontalSide=='top'; local textWidth=math.max(24,db.font*1.9); local w,h=vertical and (32+db.textGap+textWidth) or math.max(32,textWidth),vertical and 32 or (32+db.textGap+db.font+math.min(db.font,14)+4)
 for i,amount in ipairs(keys) do
  local t,r=tiers[amount],rowAt(i); r:ClearAllPoints(); r:SetSize(w,h); r:SetPoint('TOPLEFT',frame,'TOPLEFT',vertical and 0 or (i-1)*(w+db.spacing),vertical and -(i-1)*(h+db.spacing) or 0)
  r.icon:ClearAllPoints(); r.count:ClearAllPoints(); r.conj:ClearAllPoints(); r.icon:SetTexture(icon(t.id) or 134400)
  if vertical then r.icon:SetPoint(before and 'RIGHT' or 'LEFT',r,before and 'RIGHT' or 'LEFT',0,0) else r.icon:SetPoint(before and 'BOTTOM' or 'TOP',r,before and 'BOTTOM' or 'TOP',0,0) end
  local b=db.borderSize
  for j,e in ipairs(r.edges) do
   e:ClearAllPoints(); e:SetColorTexture(db.borderR,db.borderG,db.borderB,db.borderAlpha)
   if j==1 then e:SetPoint('TOPLEFT',r.icon,'TOPLEFT'); e:SetPoint('TOPRIGHT',r.icon,'TOPRIGHT'); e:SetHeight(b)
   elseif j==2 then e:SetPoint('BOTTOMLEFT',r.icon,'BOTTOMLEFT'); e:SetPoint('BOTTOMRIGHT',r.icon,'BOTTOMRIGHT'); e:SetHeight(b)
   elseif j==3 then e:SetPoint('TOPLEFT',r.icon,'TOPLEFT'); e:SetPoint('BOTTOMLEFT',r.icon,'BOTTOMLEFT'); e:SetWidth(b)
   else e:SetPoint('TOPRIGHT',r.icon,'TOPRIGHT'); e:SetPoint('BOTTOMRIGHT',r.icon,'BOTTOMRIGHT'); e:SetWidth(b) end
   e:SetShown(db.borderEnabled)
  end
  local split=t.conj>0; local font=fontPath(); local flags=db.fontOutline==' ' and '' or db.fontOutline; local fallback=select(1,GameFontNormalLarge:GetFont()); local size=split and math.min(db.font,14) or db.font; if not r.count:SetFont(font,size,flags) then r.count:SetFont(fallback,size,flags) end; if not r.conj:SetFont(font,math.min(db.font,14),flags) then r.conj:SetFont(fallback,math.min(db.font,14),flags) end
  if vertical then local b=before and 'LEFT' or 'RIGHT'; local x=(before and -1 or 1)*(db.textGap+textWidth/2); r.count:SetPoint('CENTER',r.icon,b,x,split and 8 or 0); r.conj:SetPoint('CENTER',r.icon,b,x,-8)
  elseif before then r.conj:SetPoint('BOTTOM',r.icon,'TOP',0,db.textGap); r.count:SetPoint('BOTTOM',split and r.conj or r.icon,'TOP',0,db.textGap)
  else r.count:SetPoint('TOP',r.icon,'BOTTOM',0,-db.textGap); r.conj:SetPoint('TOP',r.count,'BOTTOM',0,-1) end
  r.count:SetText(t.normal); r.conj:SetText(t.conj); r.conj:SetShown(split); r.conj:SetTextColor(db.cyanR,db.cyanG,db.cyanB,db.cyanAlpha)
  if i==1 and t.normal<=db.red then r.count:SetTextColor(1,.2,.2) elseif i==1 and t.normal<=db.yellow then r.count:SetTextColor(1,.82,0) else r.count:SetTextColor(1,1,1) end; r:Show()
 end
 for i=#keys+1,#rows do rows[i]:Hide() end
 local pad=db.backdropPadding; background:ClearAllPoints(); background:SetPoint('TOPLEFT',frame,'TOPLEFT',-pad,pad); background:SetPoint('BOTTOMRIGHT',frame,'BOTTOMRIGHT',pad,-pad); background:SetColorTexture(db.backdropR,db.backdropG,db.backdropB,db.backdropAlpha); background:SetShown(db.backdropEnabled)
 frame:SetSize(vertical and w or #keys*(w+db.spacing)-db.spacing,vertical and #keys*(h+db.spacing)-db.spacing or h)
end
local function apply() position(); refresh(); if sync then sync() end end
local function selectProfile(name) if store.profiles[name] then store.characters[UnitName('player')..'-'..GetRealmName()]=name; store.active=name; db=normalize(store.profiles[name]); store.profiles[name]=db; apply() end end
local function validName(n) return n and #n>0 and #n<=60 and not n:find('[\r\n|]') end
local function export() local parts={'MR2','name='..store.active:gsub('.',function(c) return string.format('%02X',string.byte(c)) end)}; local keys={}; for k in pairs(defaults) do keys[#keys+1]=k end; table.sort(keys); for _,k in ipairs(keys) do parts[#parts+1]=k..'='..(k=='fontName' and db[k]:gsub('.',function(c) return string.format('%02X',string.byte(c)) end) or tostring(db[k])) end; parts[1]='MR3'; return table.concat(parts,';')..';END' end
local function import(s) if s:sub(1,4)=='MR3;' then if s:sub(-4)~=';END' then return end; s='MR2|'..s:sub(5,-5):gsub(';','|') end; if #s>4096 or (s:sub(1,4)~='MR1|' and s:sub(1,4)~='MR2|') then return end; local p={}; local exportedName; local seen={}; local hex=s:match('|name=([^|]+)'); if s:sub(1,4)=='MR2|' and hex and #hex%2==0 and not hex:find('[^%x]') then exportedName=hex:gsub('(%x%x)',function(c) return string.char(tonumber(c,16)) end); if not validName(exportedName) then exportedName=nil end end; for k,v in s:gmatch('|(%w+)=([^|]+)') do seen[k]=true; local t=type(defaults[k]); if t=='number' then p[k]=tonumber(v) elseif t=='boolean' then p[k]=v=='true' elseif k=='fontName' then if #v%2==0 and not v:find('[^%x]') then p[k]=v:gsub('(%x%x)',function(c) return string.char(tonumber(c,16)) end) end elseif t=='string' then p[k]=v end end; if not (seen.scale and seen.orientation and seen.x and seen.y and seen.yellow) then return end; return normalize(p),exportedName end
local function buildOptions()
 options=CreateFrame('Frame','ManaReserveOptions',UIParent,'BackdropTemplate'); options:SetSize(540,885); options:SetPoint('CENTER'); options:SetFrameStrata('DIALOG'); options:SetClampedToScreen(true); options:SetMovable(true); options:EnableMouse(true); options:RegisterForDrag('LeftButton'); options:SetScript('OnDragStart',options.StartMoving); options:SetScript('OnDragStop',options.StopMovingOrSizing); options:SetBackdrop({bgFile='Interface\\DialogFrame\\UI-DialogBox-Background',edgeFile='Interface\\DialogFrame\\UI-DialogBox-Border',edgeSize=24,insets={left=5,right=5,top=5,bottom=5}}); options:Hide()
 local function label(s,x,y) local f=options:CreateFontString(nil,'OVERLAY','GameFontNormal'); f:SetPoint('TOPLEFT',x,y); f:SetText(s); return f end
 local function button(s,x,y,w,fn) local b=CreateFrame('Button',nil,options,'UIPanelButtonTemplate'); b:SetSize(w,24); b:SetPoint('TOPLEFT',x,y); b:SetText(s); b:SetScript('OnClick',fn); return b end
 local function edit(x,y,w) local e=CreateFrame('EditBox',nil,options,'InputBoxTemplate'); e:SetSize(w,24); e:SetPoint('TOPLEFT',x,y); e:SetAutoFocus(false); e:SetScript('OnEscapePressed',e.ClearFocus); return e end
 label('Mana Reserve 1.1.12',20,-20); button('Close',450,-12,70,function() options:Hide() end)
 local layout=options:CreateFontString(nil,'OVERLAY','GameFontNormal'); layout:SetPoint('TOP',options,'TOP',0,-44); layout:SetText('')
 label('Display',20,-70)
 label('Orientation',90,-92); label('Quantity position',295,-92)
 local orientation=CreateFrame('Frame','ManaReserveOrientationDropdown',options,'UIDropDownMenuTemplate'); orientation:SetPoint('TOPLEFT',75,-110); UIDropDownMenu_SetWidth(orientation,155)
 local side=CreateFrame('Frame','ManaReserveSideDropdown',options,'UIDropDownMenuTemplate'); side:SetPoint('TOPLEFT',280,-110); UIDropDownMenu_SetWidth(side,155)
 local names={vertical='Vertical',horizontal='Horizontal',left='Left',right='Right',top='Top',bottom='Bottom'}
 UIDropDownMenu_Initialize(orientation,function()
  for _,v in ipairs({'vertical','horizontal'}) do local value=v; local e=UIDropDownMenu_CreateInfo(); e.text=names[value]; e.checked=db.orientation==value; e.func=function() db.orientation=value; apply() end; UIDropDownMenu_AddButton(e) end
 end)
 UIDropDownMenu_Initialize(side,function()
  local key=db.orientation=='vertical' and 'verticalSide' or 'horizontalSide'
  for _,v in ipairs(key=='verticalSide' and {'left','right'} or {'top','bottom'}) do local value=v; local e=UIDropDownMenu_CreateInfo(); e.text=names[value]; e.checked=db[key]==value; e.func=function() db[key]=value; apply() end; UIDropDownMenu_AddButton(e) end
 end)
 local lock=button('',135,-150,130,function() db.locked=not db.locked; apply() end); button('Reset position',275,-150,130,function() db.point,db.relative,db.x,db.y='CENTER','CENTER',0,0; apply() end)
 local descriptions={scale='Size of the display',yellow='Chat, are we cooked?',red="Bro, I'm straight up not having a good time",spacing='How far the icons are spaced apart',font='Size of the quantity font',textGap='Gap between the icons and the quantity',borderSize="Size of the icon's border",backdropPadding='How far around the icons and quantity the backdrop goes'}
 local function settingTooltip(labelText,key,labelFrame,input)
  local function enter(self)
   GameTooltip:SetOwner(self,'ANCHOR_RIGHT'); GameTooltip:SetText(labelText); GameTooltip:AddLine(descriptions[key],1,1,1,true); GameTooltip:Show()
  end
  local function leave(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end
  input:HookScript('OnEnter',enter); input:HookScript('OnLeave',leave); input:HookScript('OnHide',leave)
  local hover=CreateFrame('Frame',nil,options); hover:SetAllPoints(labelFrame); hover:EnableMouse(true); hover:SetScript('OnEnter',enter); hover:SetScript('OnLeave',leave); hover:SetScript('OnHide',leave)
 end
 label('Appearance',20,-186); local fields={}; for i,v in ipairs({{'Scale','scale'},{'Low Drink Threshold','yellow'},{'Critical Drink Threshold','red'},{'Spacing','spacing'},{'Font size','font'},{'Text gap','textGap'}}) do local x=65+((i-1)%3)*160; local y=-212-math.floor((i-1)/3)*55; local caption=label(v[1],x,y); fields[v[2]]=edit(x+5,y-18,85); settingTooltip(v[1],v[2],caption,fields[v[2]]) end
 local borderLabel=label('Border size',205,-435); fields.borderSize=edit(210,-453,85); settingTooltip('Border size','borderSize',borderLabel,fields.borderSize)
 local paddingLabel=label('Backdrop padding',375,-435); fields.backdropPadding=edit(380,-453,85); settingTooltip('Backdrop padding','backdropPadding',paddingLabel,fields.backdropPadding)
 button('Apply values',20,-487,130,function() for k,e in pairs(fields) do db[k]=tonumber(e:GetText()) or db[k]; e:ClearFocus() end; local p=normalize(db); for k,v in pairs(p) do db[k]=v end; apply() end)
 local swatches={}
 -- Independent RGBA editor: no Blizzard ColorPickerFrame callbacks or addon dependencies.
 local picker=CreateFrame('Frame',nil,options,'BackdropTemplate')
 picker:SetSize(380,340); picker:SetPoint('CENTER'); picker:SetFrameStrata('FULLSCREEN_DIALOG'); picker:EnableMouse(true); picker:SetClampedToScreen(true)
 picker:SetBackdrop({bgFile='Interface\\DialogFrame\\UI-DialogBox-Background',edgeFile='Interface\\DialogFrame\\UI-DialogBox-Border',edgeSize=24,insets={left=5,right=5,top=5,bottom=5}}); picker:Hide()
 local function plabel(text,x,y)
  local f=picker:CreateFontString(nil,'OVERLAY','GameFontNormal'); f:SetPoint('TOPLEFT',x,y); f:SetText(text); return f
 end
 local function pedit(x,y,w)
  local e=CreateFrame('EditBox',nil,picker,'InputBoxTemplate'); e:SetSize(w,24); e:SetPoint('TOPLEFT',x,y); e:SetAutoFocus(false); e:SetScript('OnEscapePressed',function() picker:Hide() end); return e
 end
 local function pbutton(text,x,y,w,fn)
  local b=CreateFrame('Button',nil,picker,'UIPanelButtonTemplate'); b:SetSize(w,24); b:SetPoint('TOPLEFT',x,y); b:SetText(text); b:SetScript('OnClick',fn); return b
 end
 local heading=plabel('',20,-18); local sliders,edits={},{}; local values={0,0,0,1}; local busy=false; local target,prefix
 local preview=picker:CreateTexture(nil,'ARTWORK'); preview:SetPoint('TOPLEFT',24,-205); preview:SetSize(92,40)
 local base=picker:CreateTexture(nil,'BACKGROUND',nil,1); base:SetAllPoints(preview); base:SetColorTexture(.4,.4,.4,1)
 local hex=pedit(155,-220,180); plabel('Hex (RRGGBBAA)',150,-201)
 local status=plabel('',24,-258)
 local function byte(v) return math.floor(v*255+.5) end
 local function redraw()
  busy=true
  for i=1,4 do sliders[i]:SetValue(values[i]); edits[i]:SetText(tostring(i==4 and math.floor(values[i]*100+.5) or byte(values[i]))) end
  hex:SetText(string.format('%02X%02X%02X%02X',byte(values[1]),byte(values[2]),byte(values[3]),byte(values[4])))
  preview:SetColorTexture(unpack(values)); status:SetText(''); busy=false
 end
 local function readFields()
  local nextValues={}
  for i=1,4 do local n=tonumber(edits[i]:GetText()); local max=i==4 and 100 or 255; if not n or n<0 or n>max then status:SetText('Enter RGB 0-255 and opacity 0-100.'); return false end; nextValues[i]=n/max end
  values=nextValues; redraw(); return true
 end
 local function readHex()
  local h=hex:GetText():gsub('^#',''); if (#h~=6 and #h~=8) or h:find('[^%x]') then status:SetText('Enter 6 or 8 hexadecimal digits.'); return false end
  for i=1,#h/2 do values[i]=tonumber(h:sub(i*2-1,i*2),16)/255 end; redraw(); return true
 end
 local dirty=nil
 for i,name in ipairs({'Red','Green','Blue','Opacity %'}) do
  local idx=i; local y=-55-(i-1)*36; plabel(name,24,y)
  local slider=CreateFrame('Slider',nil,picker,'OptionsSliderTemplate'); slider:SetPoint('TOPLEFT',112,y+2); slider:SetSize(145,18); slider:SetMinMaxValues(0,1); slider:SetValueStep(1/255); sliders[i]=slider
  local e=pedit(280,y+4,68); edits[i]=e
  slider:SetScript('OnValueChanged',function(_,v) if not busy then values[idx]=v; dirty=nil; redraw() end end)
  e:SetScript('OnTextChanged',function(_,user) if user and not busy then dirty='fields' end end)
  e:SetScript('OnEnterPressed',function(self) if readFields() then dirty=nil; self:ClearFocus() end end)
 end
 hex:SetScript('OnTextChanged',function(_,user) if user and not busy then dirty='hex' end end)
 hex:SetScript('OnEnterPressed',function(self) if readHex() then dirty=nil; self:ClearFocus() end end)
 pbutton('Okay',190,-290,78,function()
  if dirty=='hex' and not readHex() then return end
  if dirty=='fields' and not readFields() then return end
  if db~=target then picker:Hide(); return end
  target[prefix..'R'],target[prefix..'G'],target[prefix..'B'],target[prefix..'Alpha']=unpack(values)
  picker:Hide(); refresh(); sync()
 end)
 pbutton('Cancel',278,-290,78,function() picker:Hide() end)
 local function colorControl(title,key,x,y)
  label(title,x,y)
  local sw=button('',x,y-20,48,function()
   target,prefix=db,key; values={db[key..'R'],db[key..'G'],db[key..'B'],db[key..'Alpha']}; dirty=nil
   heading:SetText(title); redraw(); picker:Show()
  end)
  local tex=sw:CreateTexture(nil,'OVERLAY'); tex:SetPoint('TOPLEFT',5,-5); tex:SetPoint('BOTTOMRIGHT',-5,5); swatches[key]=tex
 end
 options:HookScript('OnHide',function() picker:Hide() end)
 colorControl('Conjured Drink Text Color','cyan',20,-389)
 colorControl('Border color','border',205,-389)
 colorControl('Backdrop color','backdrop',375,-389)
 local borderToggle=button('',185,-487,160,function() db.borderEnabled=not db.borderEnabled; apply() end)
 local backdropToggle=button('',350,-487,165,function() db.backdropEnabled=not db.backdropEnabled; apply() end)
 label('Profiles',20,-537); local active=label('',20,-570)
 local dropdown=CreateFrame('Frame','ManaReserveProfileDropdown',options,'UIDropDownMenuTemplate'); dropdown:SetPoint('TOPLEFT',220,-560); UIDropDownMenu_SetWidth(dropdown,190)
 UIDropDownMenu_Initialize(dropdown,function()
  local names={}; for n in pairs(store.profiles) do names[#names+1]=n end; table.sort(names)
  for _,n in ipairs(names) do local entry=UIDropDownMenu_CreateInfo(); entry.text=n; entry.checked=n==store.active; entry.func=function() selectProfile(n) end; UIDropDownMenu_AddButton(entry) end
 end)
 local name=edit(25,-605,250); label('New profile name',290,-610)
 local function named() local n=name:GetText(); if validName(n) then return n end; print('Mana Reserve: enter a valid profile name.') end
 button('Clear name',20,-640,100,function() name:SetText(''); name:ClearFocus() end)
 button('Create',125,-640,100,function() local n=named(); if n and not store.profiles[n] then store.profiles[n]=normalize({}); selectProfile(n) end end)
 button('Copy current',230,-640,110,function() local n=named(); if n and not store.profiles[n] then store.profiles[n]=normalize(db); selectProfile(n) end end)
 button('Rename',345,-640,110,function() local n=named(); local old=store.active; if n and not store.profiles[n] then store.profiles[n]=db; store.profiles[old]=nil; for k,v in pairs(store.characters) do if v==old then store.characters[k]=n end end; selectProfile(n) end end)
 button('Delete current',20,-672,110,function()
  local old=store.active; local fallback; for n in pairs(store.profiles) do if n~=old and (not fallback or n<fallback) then fallback=n end end
  if not fallback then print('Mana Reserve: cannot delete the only profile.'); return end
  local key=UnitName('player')..'-'..GetRealmName(); for k,v in pairs(store.characters) do if v==old and k~=key then print('Mana Reserve: profile is used by another character.'); return end end
  selectProfile(fallback); store.profiles[old]=nil; sync()
 end)
 button('Reset current',135,-672,110,function() for k,v in pairs(defaults) do db[k]=v end; apply() end)
 label('Export / import string (includes profile name)',20,-713); local data=edit(25,-736,490); data:SetMaxLetters(4096)
 button('Export',20,-769,100,function() data:SetText(export()); data:SetFocus(); data:HighlightText(0,-1); print('Mana Reserve: export selected ('..#data:GetText()..' characters). Press Ctrl+C to copy.') end)
 button('Import',125,-769,100,function()
  local raw=data:GetText():match('^%s*(.-)%s*$'); local p,exportedName=import(raw)
  if not p then print('Mana Reserve: invalid profile string. Paste a complete MR3 export (or intact MR1/MR2).'); return end
  local n=exportedName or name:GetText():match('^%s*(.-)%s*$')
  if n=='' then n='Imported' end
  if not validName(n) then print('Mana Reserve: invalid profile name.'); return end
  local base=n; local i=1; while store.profiles[n] do i=i+1; local suffix=' '..i; n=base:sub(1,60-#suffix)..suffix end
  store.profiles[n]=p; selectProfile(n); name:SetText(''); data:ClearFocus(); print('Mana Reserve: imported profile '..n)
 end)
 label('Font',85,-322); label('Outline',295,-322)
 local fonts=CreateFrame('Frame','ManaReserveFontDropdown',options,'UIDropDownMenuTemplate'); fonts:SetPoint('TOPLEFT',70,-340); UIDropDownMenu_SetWidth(fonts,175)
 UIDropDownMenu_Initialize(fonts,function()
  local function add(n,title) local e=UIDropDownMenu_CreateInfo(); e.text=title; e.checked=db.fontName==n; e.func=function() db.fontName=n; apply() end; UIDropDownMenu_AddButton(e) end
  add('','Game default'); local m=media(); if m then for _,n in ipairs(m:List('font')) do add(n,n) end end
 end)
 local outlines=CreateFrame('Frame','ManaReserveOutlineDropdown',options,'UIDropDownMenuTemplate'); outlines:SetPoint('TOPLEFT',280,-340); UIDropDownMenu_SetWidth(outlines,155)
 local outlineNames={[' ']='None',OUTLINE='Outline',THICKOUTLINE='Thick outline',MONOCHROME='Monochrome'}
 UIDropDownMenu_Initialize(outlines,function() for _,v in ipairs({' ','OUTLINE','THICKOUTLINE','MONOCHROME'}) do local e=UIDropDownMenu_CreateInfo(); e.text=outlineNames[v]; e.checked=db.fontOutline==v; e.func=function() db.fontOutline=v; apply() end; UIDropDownMenu_AddButton(e) end end)
 label('Right-click a drink icon or /mr to open settings.',20,-852)
 sync=function() if not db then return end; layout:SetText('Layout: '..db.orientation..' / '..(db.orientation=='vertical' and db.verticalSide or db.horizontalSide)); UIDropDownMenu_SetText(orientation,names[db.orientation]); UIDropDownMenu_SetText(side,names[db.orientation=='vertical' and db.verticalSide or db.horizontalSide]); lock:SetText(db.locked and 'Unlock display' or 'Lock display'); active:SetText('Active profile:'); UIDropDownMenu_SetText(dropdown,store.active); UIDropDownMenu_SetText(fonts,db.fontName=='' and 'Game default' or db.fontName); UIDropDownMenu_SetText(outlines,outlineNames[db.fontOutline]); for k,e in pairs(fields) do e:SetText(tostring(db[k])) end; for prefix,tex in pairs(swatches) do tex:SetColorTexture(db[prefix..'R'],db[prefix..'G'],db[prefix..'B'],db[prefix..'Alpha']) end; borderToggle:SetText(db.borderEnabled and 'Disable borders' or 'Enable borders'); backdropToggle:SetText(db.backdropEnabled and 'Disable backdrop' or 'Enable backdrop') end
end
frame:SetScript('OnDragStart',dragStart); frame:SetScript('OnDragStop',dragStop)
local function schedule() if pending then return end; pending=true; C_Timer.After(.15,function() pending=false; refresh() end) end
for _,event in ipairs({'ADDON_LOADED','PLAYER_LOGIN','BAG_UPDATE_DELAYED','GET_ITEM_INFO_RECEIVED','PLAYER_LEVEL_UP','PLAYER_ENTERING_WORLD'}) do frame:RegisterEvent(event) end
frame:SetScript('OnEvent',function(_,event)
 if event=='PLAYER_LOGIN' then
  ManaReserveAccount=ManaReserveAccount or {}; store=ManaReserveAccount; store.profiles=store.profiles or {}; store.characters=store.characters or {}; store.discovered=store.discovered or {}; local key=UnitName('player')..'-'..GetRealmName(); local old=ManaReserveDB or {}
  for id,v in pairs(old.discovered or {}) do if type(v)=='table' and not store.discovered[id] then store.discovered[id]=v end end
  local name=store.characters[key]; if not name or not store.profiles[name] then name=key; local i=1; while store.profiles[name] do i=i+1; name=key..' '..i end; store.profiles[name]=normalize(old); store.characters[key]=name end
  store.active=name; db=normalize(store.profiles[name]); store.profiles[name]=db; buildOptions(); apply()
  print('|cff0000ffMana Reserve|cffffffff: Type |cff0000ff/mr|cffffffff or |cff0000ffright-click a drink icon|cffffffff for options!|r')
 end
 if db then schedule() end
end)
SLASH_MANARESERVE1='/mr'; SLASH_MANARESERVE2='/manareserve'
SlashCmdList.MANARESERVE=function(msg)
 if not db then return end; local cmd,arg=msg:lower():match('^(%S*)%s*(.-)$')
 if cmd=='lock' or cmd=='unlock' then db.locked=cmd=='lock'
 elseif cmd=='scale' and tonumber(arg) then db.scale=math.max(.5,math.min(3,tonumber(arg)))
 elseif cmd=='vertical' or cmd=='horizontal' then db.orientation=cmd
 elseif cmd=='left' or cmd=='right' then db.orientation='vertical'; db.verticalSide=cmd
 elseif cmd=='top' or cmd=='bottom' then db.orientation='horizontal'; db.horizontalSide=cmd
 elseif cmd=='reset' then db.point,db.relative,db.x,db.y,db.scale,db.locked='CENTER','CENTER',0,0,1,false
 elseif cmd=='help' then print('/mr: options; vertical, horizontal, left, right, top, bottom, lock, unlock, scale, reset')
 else options:Show() end; apply()
end
