unpack=table.unpack
local frames,textures,handlers={}, {}, {}
local methods={}
function methods:SetScript(k,v) self[k]=v end
function methods:CreateTexture(_,layer)
    local t=setmetatable({}, {__index=methods}); textures[#textures+1]=t; if layer=="OVERLAY" then self.healthIcon=t end; return t
end
local hotkeys={}
function methods:CreateFontString(_,_,template)
 local font=setmetatable({}, {__index=methods})
 if template=="NumberFontNormal" then hotkeys[#hotkeys+1]=font end
 return font
end
function methods:SetText(v) self.text=v end
function methods:SetTexture(v) self.texture=v end
function methods:SetAlpha(v) self.alpha=v end
function methods:Show() self.shown=true end
function methods:Hide() self.shown=false end
function methods:GetPoint() return "CENTER",nil,"CENTER",0,-145 end
local registeredUnitEvents={}
function methods:RegisterUnitEvent(ev,u1,u2)
    registeredUnitEvents[ev]={u1,u2}
end
setmetatable(methods,{__index=function() return function() end end})
function CreateFrame() local f=setmetatable({}, {__index=methods}); frames[#frames+1]=f; return f end
UIParent={}; SlashCmdList={}
local combat,clock,class,power=false,0,"PALADIN",100
local learned,cd,unusable={}, {}, {}
local messages={}
print=function(t) messages[#messages+1]=t end
local marker=setmetatable({}, {__tostring=function() error("secret leaked") end})
issecretvalue=function(v) return rawequal(v,marker) end
issecrettable=function() return false end
Enum={SpellBookSpellBank={Player=0},LuaCurveType={Linear=0,Step=1}}
GetTime=function() return clock end
InCombatLockdown=function() return combat end
UnitClass=function() return class,class end
UnitPower=function() return power end
UnitPowerType=function() return class=="PALADIN" and 0 or 1 end
UnitGUID=function() return "Creature-0-0-0-0-123-0" end
UnitCanAttack=function() return true end
UnitIsDeadOrGhost=function() return false end
UnitThreatSituation=function() return 3 end
UnitIsUnit=function() return true end
IsInGroup=function() return false end
local names={[20154]="Righteousness",[20271]="Judgement",[679]="Holy Strike",
 [1311649]="Fury",[2565]="Shield Block",[498]="Divine Protection"}
local costs={[20154]=10,[20271]=10,[679]=10,[6807]=15}
C_Spell={
 GetSpellInfo=function(id) return {name=names[id] or "Spell"..id,iconID=id} end,
 IsSpellUsable=function(id) return not unusable[id],false end,
 GetSpellCooldown=function(id)
    return {isActive=cd[id] or false,isEnabled=true,startTime=marker,duration=marker}
 end,
 GetSpellPowerCost=function(id) return {{type=class=="PALADIN" and 0 or 1,cost=costs[id] or 0}} end,
 IsCurrentSpell=function() return false end,
}
C_SpellBook={
 GetNumSpellBookSkillLines=function() return 1 end,
 GetSpellBookSkillLineInfo=function() return {itemIndexOffset=0,numSpellBookItems=#learned} end,
 GetSpellBookItemInfo=function(i) return {spellID=learned[i]} end,
 IsSpellInSpellBook=function() return true end,
}
local callbacks={}
DBM={RegisterCallback=function(_,event,callback) assert(not callbacks[event]); callbacks[event]=callback end}
local hp=.2
CreateColor=function(r,g,b,a) return {GetRGBA=function() return r,g,b,a end} end
C_CurveUtil={CreateColorCurve=function()
 local curve={points={}}
 function curve:SetType(kind) self.kind=kind end
 function curve:AddPoint(x,color) self.points[#self.points+1]={x,color} end
 return curve
end}
UnitHealthPercent=function(_,_,curve)
 assert(curve.kind==Enum.LuaCurveType.Step,'health bands must switch at an exact boundary')
 local point=curve.points[1]
 for _,p in ipairs(curve.points) do if hp>=p[1] then point=p end end
 return point[2]
end
local NS={}
local function loadAddon(path)
    local chunk,err=loadfile(path)
    assert(chunk,err)
    return chunk("ProtPilotOffense",NS)
end
loadAddon("ProtPilotOffense/Survival.lua")
loadAddon("ProtPilotOffense/Diagnostics.lua")
loadAddon("ProtPilotOffense/DispelCue.lua")
loadAddon("ProtPilotOffense/Options.lua")
loadAddon("ProtPilotOffense/ForeverData.lua")
loadAddon("ProtPilotOffense/PriorityUpdates.lua")
loadAddon("ProtPilotOffense/Profiles.lua")
loadAddon("ProtPilotOffense/Targets.lua")
loadAddon("ProtPilotOffense/Offense.lua")
for _,name in ipairs({"ProtPilotSurvival","ProtPilotOptions","ProtPilotCatalog",
    "ProtPilotProfiles","ProtPilotTargets","ProtPilotSettingsAPI"}) do
    assert(_G[name]==nil,"leaked global: "..name)
end
local ProtPilotSurvival,ProtPilotOptions,ProtPilotCatalog,ProtPilotProfiles,ProtPilotTargets,ProtPilotSettingsAPI =
    NS.Survival,NS.Options,NS.Catalog,NS.Profiles,NS.Targets,NS.SettingsAPI
local driver=frames[#frames]
local function tick() driver.OnUpdate(driver,.1) end
local function event(...) driver.OnEvent(driver,...) end
tick()
assert(ProtPilotOffenseDB==nil,"OnUpdate must not initialize DB before ADDON_LOADED")
event("ADDON_LOADED","ProtPilotOffense")
assert(type(ProtPilotOffenseDB)=="table" and type(ProtPilotCharacterDB)=="table","ADDON_LOADED initializes SavedVariables")
local function fresh(c,ids)
 combat=false; class=c; learned=ids; cd={}; unusable={}; clock=clock+100
 event("PLAYER_ENTERING_WORLD"); combat=true; tick()
end
local function cast(id) event("UNIT_SPELLCAST_SUCCEEDED","player",marker,id); clock=clock+1; tick() end
local function cmd(v) SlashCmdList.PROTPILOTOFFENSE(v) end
-- Paladin level-independent seal, repeatable forecasts, cast tracking.
fresh("PALADIN",{20154,20271,679,498})
assert(textures[1].texture==20154)
cast(20154)
assert(textures[1].texture==20271)
assert(textures[2].texture==679)
assert(ProtPilotOffenseDB.health==true)
assert(textures[4].texture==498 and frames[5].shown)
assert(frames[2].alpha==0, "low health masks underlying slot")
hp=1; tick(); assert(frames[2].alpha==1)
cd[498]=true; hp=.1; tick(); assert(not frames[5].shown)
-- Known cooldown becoming secret cannot be treated as ready.
cd[498]=marker; tick(); assert(not frames[5].shown)
-- Learned Fury is maintained without a level ban, manual choice persists.
fresh("PALADIN",{1311649,20271,679})
cmd("seal fury"); assert(textures[1].texture==1311649)
cast(1311649); assert(textures[1].texture==20271)
-- Demo callback, exact label with trailing spaces, threshold and stop.
fresh("PALADIN",{20154,679,498})
cast(20154)
cmd("demo on")
callbacks.DBM_TimerBegin("DBM_TimerBegin","test","Tank Buster      ",32,nil,"next",nil)
clock=clock+29; tick(); assert(textures[1].texture~=498)
clock=clock+1.2; tick(); assert(textures[1].texture==498)
callbacks.DBM_TimerStop("DBM_TimerStop","test"); tick(); assert(textures[1].texture~=498)
callbacks.DBM_TimerBegin("DBM_TimerBegin","secret",marker,marker,nil,"next",marker)
-- Timer pause/resume and unmapped bars ignored.
callbacks.DBM_TimerBegin("DBM_TimerBegin","test","Tank Buster",2,nil,"next",nil)
callbacks.DBM_TimerPause("DBM_TimerPause","test"); tick(); assert(textures[1].texture~=498)
clock=clock+10; tick(); callbacks.DBM_TimerResume("DBM_TimerResume","test"); tick(); assert(textures[1].texture==498)
cmd("demo off")
-- Sunder can repeat and remains available with queued swings, Clap in single target.
fresh("WARRIOR",{7386})
assert(textures[1].texture==7386 and textures[2].texture==7386 and textures[3].texture==7386)
fresh("WARRIOR",{7386,6343})
assert(textures[1].texture==6343)
C_Spell.IsCurrentSpell=function() return true end
cd[6343]=true; tick(); assert(textures[1].texture==7386)
-- Bear repeated Lacerate filler, Primal Bite first, no insufficient Rage Maul.
C_Spell.IsCurrentSpell=function() return false end
fresh("DRUID",{407995,414644,6807})
power=30; tick()
assert(textures[1].texture==407995 and textures[2].texture==414644 and textures[3].texture==414644)
cmd("aoe")
fresh("DRUID",{407995,779,6807}); power=10; tick()
assert(textures[1].texture==779, "AoE Bear prioritizes Swipe")

-- Tank stance and out-of-combat buff upkeep.
GetShapeshiftFormID=function() return 1 end
fresh("WARRIOR",{71,7386})
assert(textures[1].texture==71)
GetShapeshiftFormID=function() return 18 end
tick(); assert(textures[1].texture==7386)
GetShapeshiftFormID=function() return 5 end
fresh("DRUID",{5487,779})
assert(textures[1].texture==779)
GetShapeshiftFormID=nil
fresh("PALADIN",{19740})
combat=false; tick(); assert(textures[1].texture==19740, "out-of-combat blessing")
-- Mana reserve prevents Consecration starving remaining spells.
fresh("PALADIN",{26573,679})
power=25
UnitPowerMax=function() return 100 end
costs[26573]=20
tick(); assert(textures[1].texture==679)
for _,mode in ipairs({'single','aoe'}) do
    cmd(mode)
    power=39;tick();assert(textures[1].texture==679,'preserve one unit below mana reserve')
    power=40;tick();assert(textures[1].texture==26573,'allow at exact mana reserve')
end
-- Secret aura table isn't reported as absent or accessed.
C_Secrets={ShouldSpellAuraBeSecret=function() return false end}
C_UnitAuras={GetPlayerAuraBySpellID=function() return marker end}
fresh("PALADIN",{20154,20271,498})
power=100
cast(20154)
assert(textures[1].texture==20271)
C_UnitAuras=nil
-- Real spell mapping without English label dependence.
cmd("bossmap 123 magic")
callbacks.DBM_TimerBegin("DBM_TimerBegin","mapped","Localized spell",1,nil,"next",123)
-- Group protection immunity excluded from normal health prompts.
IsInGroup=function() return true end
hp=.1; tick(); assert(not frames[5].shown)
IsInGroup=function() return false end
cmd("threshold protection 45")
assert(ProtPilotOffenseDB.thresholds.protection==.45)

-- Existing buffs are snapshotted before combat; restricted reads retain known expiry.
fresh("PALADIN",{20154,20271,465,7294,19740,20217})
combat=false
local buffExpiry=clock+300
local sealExpiry=clock+30
C_Secrets={ShouldSpellAuraBeSecret=function() return combat end}
C_UnitAuras={GetPlayerAuraBySpellID=function(id)
    if combat then return marker end
    if id==465 then return {expirationTime=0,applications=0} end
    if id==19740 then return {expirationTime=buffExpiry,applications=0} end
    if id==20154 then return {expirationTime=sealExpiry,applications=0} end
end}
tick()
assert(not frames[1].shown, "respect existing Devotion and Might in auto mode")
combat=true; tick()
assert(textures[1].texture==20271, "precombat seal snapshot supports combat Judgement")
cd[20271]=true; tick()
assert(textures[1].texture==132337, "empty combat rotation must not fall through to buffs")
-- A lower-rank aura is found by localized name instead of prompting a recast.
combat=false
C_UnitAuras.GetPlayerAuraBySpellID=function() return nil end
C_UnitAuras.GetAuraDataBySpellName=function(unit,name,filter)
    assert(unit=="player" and filter=="HELPFUL")
    if name==names[20154] then return {expirationTime=clock+30} end
    if name=="Spell465" then return {expirationTime=0} end
    if name=="Spell19740" then return {expirationTime=clock+300} end
end
tick()
assert(not frames[1].shown, "rank-independent helpful aura lookup")
C_UnitAuras=nil

-- Forecast waits through a cooldown gap and chooses the earlier ready spell.
C_UnitAuras=nil
fresh("PALADIN",{679,26573})
power=100
local originalCooldown=C_Spell.GetSpellCooldown
C_Spell.GetSpellCooldown=function(id)
    local duration=id==679 and 2 or 5
    return {isActive=true,isEnabled=true,startTime=clock,duration=duration}
end
tick()
assert(textures[1].texture==679, "earlier Holy Strike before Consecration")
assert(frames[2].shown~=false)
assert(textures[2].texture==26573, "forecast advances to next cooldown gap")
C_Spell.GetSpellCooldown=originalCooldown
-- Secret timing can be forecast after a successful cast, without calling it ready now.
fresh("PALADIN",{679})
cast(679)
cd[679]=true
tick()
assert(textures[1].texture==679, "cast-based cooldown forecast")
assert(frames[2].alpha==1)

-- Solo damage preference changes to tanking seal on joining a group.
fresh("PALADIN",{20154,1311649,20271})
cmd("seal auto")
assert(textures[1].texture==20154)
IsInGroup=function() return true end;tick()
assert(textures[1].texture==1311649)
cast(20154)
assert(ProtPilotOffenseDB.seal=="auto")
assert(textures[1].texture==1311649)
cmd("seal righteousness")
IsInGroup=function() return false end
assert(ProtPilotOffenseDB.seal=="righteousness")
-- Integrated survival: control break beats attacks even without a hostile target.
C_LossOfControl={GetActiveLossOfControlDataCount=function() return 1 end,
 GetActiveLossOfControlData=function() return {locType="STUN"} end}
fresh("PALADIN",{20154,1311649,20271,1259718})
assert(textures[1].texture==1259718,"stun racial first")
UnitCanAttack=function() return false end; tick()
assert(textures[1].texture==1259718,"racial without target")
UnitCanAttack=function() return true end
C_LossOfControl.GetActiveLossOfControlData=function() return {locType=marker} end
tick(); assert(textures[1].texture~=1259718,"secret control must not guess")
C_LossOfControl.GetActiveLossOfControlDataCount=function() return 0 end
UnitHealth=function() return 15 end; UnitHealthMax=function() return 100 end
C_Item={GetItemCount=function(id) return id==858 and 2 or 0 end,
 IsUsableItem=function() return true end,
 GetItemCooldown=function() return 0,0,1 end,
 GetItemNameByID=function() return "Lesser Healing Potion" end,
 GetItemIconByID=function(id) return id end}
fresh("PALADIN",{20154,20271,633,498})
assert(textures[1].texture==633,"critical LoH before potion")
UnitHealth=function() return marker end; hp=.12; tick()
assert(frames[5].shown and frames[5].alpha==1 and textures[4].texture==633,"visual LoH below 20 percent")
hp=.25;tick();assert(frames[5].alpha==0 and frames[2].alpha==0,"second survival band masks offense")
hp=.95;tick();assert(frames[2].alpha==1,"healthy restores offense")
do
    -- Record every visible icon and compare to the readable-health winner.
    local function checkBand(fraction,expected)
        hp=fraction
        UnitHealth=function() return marker end;tick()
        local count,chosen=0,nil
        for _,f in ipairs(frames) do
            if rawget(f,"healthIcon") and f.shown==true and f.alpha==1 then count=count+1;chosen=f.healthIcon.texture end
        end
        assert(count==1 and chosen==expected and frames[2].alpha==0,'exclusive visual band at '..fraction)
        UnitHealth=function() return fraction*100 end;tick()
        assert(textures[1].texture==expected,'readable and visual priority agree at '..fraction)
    end
    checkBand(.1999,633);checkBand(.20,858)
    cmd('threshold layhands 40');checkBand(.25,633);checkBand(.30,633)
    cmd('threshold layhands 30');checkBand(.2999,633)
    cmd('threshold layhands 20')
    UnitHealth=function() return marker end
    local curveKind=Enum.LuaCurveType
    Enum.LuaCurveType=nil;tick()
    assert(frames[2].alpha==1 and ProtPilotSurvival.healthStatus=='visual fallback unavailable')
    Enum.LuaCurveType=curveKind
    local real=UnitHealthPercent
    UnitHealthPercent=function() return {GetRGBA=function() return 1,1,1,marker end} end
    tick();assert(rawequal(frames[2].alpha,marker) and rawequal(frames[5].alpha,marker),'client alpha passes through')
    UnitHealthPercent=real
end
UnitHealth=function() return 25 end; tick()
assert(textures[1].texture==858,"potion above LoH threshold")
UnitHealth=function() return 15 end
C_Item.GetItemCooldown=function() return clock,120,1 end
tick(); assert(textures[1].texture==633,"cooling potion falls through to LoH")
cmd("health off"); assert(textures[1].texture~=633)
cmd("health on")
UnitHealth=function() return 42 end
GetUnitSpeed=function() return 0 end
UnitCastingInfo=function() return nil end
fresh("PALADIN",{20154,20271,635})
assert(textures[1].texture==635,"solo heal")
GetUnitSpeed=function() return 7 end; tick()
assert(textures[1].texture~=635,"no moving cast-time heal")
GetUnitSpeed=function() return 0 end
IsInGroup=function() return true end; tick()
assert(textures[1].texture~=635,"no unsolicited group cast-time heal")
cmd("visibility combat"); combat=false; tick(); assert(not frames[1].shown)
cmd("visibility always"); assert(frames[1].shown)
-- Restricted health is visual only.
UnitHealth=function() return marker end
assert(ProtPilotSurvival.Below(.3)==nil)
-- Missing APIs: readable cooldown no longer assumed; diagnostics remain usable.
C_Spell.GetSpellCooldown=nil
tick(); cmd("status")

-- Secret speed no longer blocks a readable movement flag or confirmed stop event.
GetUnitSpeed=function() return marker end
IsPlayerMoving=function() return false end
assert(ProtPilotSurvival.Stationary()==true)
IsPlayerMoving=function() return true end
assert(ProtPilotSurvival.Stationary()==false)
IsPlayerMoving=function() return marker end
ProtPilotSurvival.MovementEvent('PLAYER_ENTERING_WORLD')
assert(ProtPilotSurvival.Stationary()==nil)
ProtPilotSurvival.MovementEvent('PLAYER_STOPPED_MOVING')
assert(ProtPilotSurvival.Stationary()==true)
ProtPilotSurvival.MovementEvent('PLAYER_STARTED_MOVING')
assert(ProtPilotSurvival.Stationary()==false)
cmd('report')
-- Dispel container configuration, narrow filter, texture registration, and failure handling.
local oldCreate=CreateFrame
local registrations,groups=0,0
Enum.LuaCurveType.Step=1
Enum.CustomAuraButtonDispelTypeTextureStyle={PreserveAsset=1}
local capturedContainer
CreateFrame=function(kind,...)
 local f=oldCreate(kind,...)
 if kind=='AuraContainer' then
  capturedContainer=f
  function f:SetUnit(unit) assert(unit=='player') end
  function f:AddAuraGroup(name,filter,opts)
   assert(filter=='HARMFUL|RAID_PLAYER_DISPELLABLE')
   assert(opts.maxFrameCount==40)
   groups=groups+1
   local b=oldCreate('Frame')
   function b:AddDispelTypeTexture(tex,options)
    assert(options.showAlways and options.style==1)
    local p=options.customDispelColorCurve.points
    assert(select(4,p[4][2]:GetRGBA())==1,'disease visible')
    assert(select(4,p[5][2]:GetRGBA())==1,'poison visible')
    assert(select(4,p[2][2]:GetRGBA())==0,'Purify must not cue magic')
    registrations=registrations+1
   end
   opts.initializeFrame(b)
  end
 end
 return f
end
combat=false
ProtPilotSurvival.CreateDispelCue(frames[1],{id=1152,icon=1152},false)
assert(groups==1 and registrations==1)
ProtPilotSurvival.CreateDispelCue(frames[1],{id=1152,icon=1152},false)
assert(groups==1,'no rebuilding each tick')
ProtPilotSurvival.ShowDispelCue(true);assert(capturedContainer.shown)
ProtPilotSurvival.ShowDispelCue(false);assert(not capturedContainer.shown)
local realStep=Enum.LuaCurveType.Step
Enum.LuaCurveType.Step=nil
ProtPilotSurvival.CreateDispelCue(frames[1],{id=4987,icon=4987},true)
assert(not capturedContainer.shown and ProtPilotSurvival.dispelStatus=='unavailable')
Enum.LuaCurveType.Step=realStep
CreateFrame=function(kind,...)
 if kind=='AuraContainer' then error(marker) end
 return oldCreate(kind,...)
end
ProtPilotSurvival.CreateDispelCue(frames[1],{id=4987,icon=4987},true)
assert(ProtPilotSurvival.dispelStatus=='unavailable')
ProtPilotSurvival.CreateDispelCue(frames[1],nil,false)
assert(ProtPilotSurvival.dispelStatus=='no learned dispel')
-- Options UI opens and changes real saved settings through its callbacks.
local makeFrame=CreateFrame
CreateFrame=function(kind,name,parent,template)
 local f=makeFrame(kind,name,parent,template);f.kind=kind;f.template=template
 if kind=='Slider' then
  f.Low={SetText=function() end};f.High={SetText=function() end};f.Text={SetText=function() end}
  function f:SetValue(v) self.value=v;if self.OnValueChanged then self.OnValueChanged(self,v) end end
 end
 if kind=='CheckButton' then
  function f:GetChecked() return self.checked end
  function f:SetChecked(v) self.checked=v end
 end
 return f
end
local firstOptionsFrame=#frames+1
cmd('options')
local scaleSlider,lockCheck
for i=firstOptionsFrame,#frames do
 local f=frames[i]
 if f.kind=='Slider' and not scaleSlider then scaleSlider=f end
 if f.kind=='CheckButton' and not lockCheck then lockCheck=f end
end
assert(scaleSlider and lockCheck,'settings controls created')
scaleSlider.OnValueChanged(scaleSlider,125)
assert(ProtPilotOffenseDB.scale==1.25)
lockCheck.checked=false;lockCheck.OnClick(lockCheck)
assert(ProtPilotOffenseDB.locked==false)
cmd('lock');assert(ProtPilotOffenseDB.locked==true)
ProtPilotSettingsAPI.set('potionPercent',40)
assert(ProtPilotOffenseDB.thresholds.potion==.4)
ProtPilotSettingsAPI.set('showNames',false)
assert(ProtPilotOffenseDB.showNames==false)
ProtPilotSettingsAPI.resetDisplay()
assert(ProtPilotOffenseDB.scale==1 and ProtPilotOffenseDB.position==nil)
cmd('scale 500');assert(ProtPilotOffenseDB.scale==1.6)
cmd('scale 1');assert(ProtPilotOffenseDB.scale==.6)
cmd('resetposition');assert(ProtPilotOffenseDB.scale==1)
local frameCount=#frames
cmd('options');assert(#frames==frameCount,'reuse options window')

-- 0.6.0: menu registration, nameplate detection and every class/tree.
combat=false
local registeredCategory,registerCount=nil,0
Settings={RegisterCanvasLayoutCategory=function(panel,name)
 assert(name=='Rotation Pilot' and panel.name==name);return {ID=111}
end,RegisterAddOnCategory=function(cat) registeredCategory=cat;registerCount=registerCount+1 end}
ProtPilotOptions.Register(ProtPilotSettingsAPI)
ProtPilotOptions.Register(ProtPilotSettingsAPI)
assert(registeredCategory.ID==111 and registerCount==1,'register native category once')

local npCount=3
UnitExists=function(unit) return unit=='target' or unit=='pet' or (tonumber(unit:match('nameplate(%d+)')) or 99)<=npCount end
UnitCanAttack=function(_,unit) return unit~='pet' end
UnitIsUnit=function(a,b) return a==b or a=='nameplate1' and b=='target' end
UnitThreatSituation=function(_,unit) return unit=='nameplate4' and nil or 1 end
UnitAffectingCombat=function() return true end
clock=clock+10
assert(ProtPilotTargets.Update('auto')==3)
local identity=UnitIsUnit
UnitIsUnit=function() return false end;clock=clock+1
assert(ProtPilotTargets.Update('auto')==4,'engaged target missing from plates')
UnitIsUnit=function() return marker end;clock=clock+1
assert(ProtPilotTargets.Update('auto')==3,'unknown identity cannot add target')
UnitIsUnit=identity
npCount=1;clock=clock+.3;assert(ProtPilotTargets.Update('auto')==3,'short downgrade hysteresis')
clock=clock+1;assert(ProtPilotTargets.Update('auto')==1)
assert(ProtPilotTargets.Update('aoe')==4)
assert(ProtPilotTargets.Update('auto')==1,'manual count cannot leak into immediate auto refresh')
clock=clock+1;assert(ProtPilotTargets.Update('single')==1)
local threat=UnitThreatSituation
UnitThreatSituation=function() return marker end
npCount=5;clock=clock+1
assert(ProtPilotTargets.Update('auto')==1,'secret threat never compared or counted')
UnitThreatSituation=threat

C_Spell.GetSpellCooldown=originalCooldown
C_Secrets={ShouldSpellAuraBeSecret=function() return false end}
local auraMap={}
C_UnitAuras={GetPlayerAuraBySpellID=function(id) return auraMap['player:'..id] end,
 GetAuraDataBySpellName=function(unit,name,filter)
   assert(unit=='player' or unit=='target','correct GetAuraDataBySpellName order')
   for _,id in ipairs(learned) do
     if name==(names[id] or 'Spell'..id) then return auraMap[unit..':'..id] end
   end
 end}
IsPlayerSpell=function(id) for _,v in ipairs(learned) do if v==id then return true end end return false end
C_SpellBook.IsSpellInSpellBook=IsPlayerSpell
UnitPowerType=function() return (class=='WARRIOR' and 1) or (class=='ROGUE' and 3) or 0 end
local combo=0
UnitPower=function(_,id) if id==4 then return combo end return power end
UnitPowerMax=function(_,id) return id==4 and 5 or 100 end
GetComboPoints=function() return combo end
UnitHealth=function() return 100 end;UnitHealthMax=function() return 100 end
C_Spell.GetSpellPowerCost=function() return {{type=UnitPowerType(),cost=10}} end
C_Spell.GetSpellName=function(id) return names[id] or 'Spell'..id end
C_Spell.IsSpellInRange=function() return true end
GetSpellBaseCooldown=function(id)
 local base=ProtPilotProfiles.Base(id)
 return ({[1680]=10000,[23881]=6000,[3044]=6000,[20271]=10000,[679]=10000,[26573]=8000,[3045]=300000,[19574]=120000,[13750]=300000,[13877]=120000,[11129]=180000,[16166]=180000,[8092]=8000})[base] or 0
end
ProtPilotSettingsAPI.set('health',false)
ProtPilotSettingsAPI.set('cooldowns',false)
cmd('single')
local checked=0
for token,trees in pairs(ProtPilotCatalog.trees) do
 local c=token:gsub('_F$','')
 for key,tree in pairs(trees) do
  if type(tree)=='table' then
   ProtPilotCharacterDB={profile=key};auraMap={};combo=3;power=100
   local ids=ProtPilotCatalog.classSpells[token]
   fresh(c,ids)
   assert(textures[1].texture~=132337,'empty class profile: '..c..' '..key)
   local previousGroup=IsInGroup
   local knownIcons={}
   for _,id in ipairs(ids) do knownIcons[id]=true end
   for _,group in ipairs({false,true}) do
    IsInGroup=function() return group end
    for _,count in ipairs({1,2,4}) do
     npCount=count;cmd('auto');clock=clock+2;tick()
     for slot=1,3 do
      local icon=textures[slot].texture
      assert(icon==132337 or knownIcons[icon],c..' '..key..' invalid slot '..slot)
     end
    end
   end
   IsInGroup=previousGroup;npCount=1;cmd('single')
   checked=checked+1
  end
 end
end
assert(checked==28,'all 28 tank/damage tree profiles exercised')

-- Fury: Whirlwind before Bloodthirst; cooldowns sequence into second action.
ProtPilotCharacterDB={profile='fury'};combo=0;power=100
fresh('WARRIOR',{1680,23881,78})
assert(textures[1].texture==1680 and textures[2].texture==23881,'Fury priority and forecast cooldowns')
-- Ranks: resolve highest known Arcane Shot, never the level-one version.
ProtPilotCharacterDB={profile='marksmanship'}
fresh('HUNTER',{3044,14281})
assert(textures[1].texture==14281,'highest learned rank')
-- Hunter burst toggle and cooldown must appear only once in a forecast.
ProtPilotCharacterDB={profile='beast_mastery'}
fresh('HUNTER',{3045,3044})
assert(textures[1].texture==3044)
ProtPilotSettingsAPI.set('cooldowns',true);tick()
assert(textures[1].texture==3045 and textures[2].texture~=3045 and textures[3].texture~=3045)
ProtPilotSettingsAPI.set('cooldowns',false)
-- Paladin DPS must not inherit Fury seal or Righteous Fury tank maintenance.
ProtPilotCharacterDB={profile='retribution'}
fresh('PALADIN',{20154,1311649,25780,20271,679})
assert(textures[1].texture==20154 and textures[2].texture==20271,'Ret seal into Judgement')
assert(textures[1].texture~=25780 and textures[1].texture~=1311649)
-- Automatic AoE actually changes the tank priority, then returns to single.
ProtPilotCharacterDB={profile='protection'};power=100
fresh('PALADIN',{679,26573,20925})
cmd('auto');npCount=3;clock=clock+1;tick()
assert(textures[1].texture==26573 and ProtPilotOffenseDB.aoe)
npCount=1;clock=clock+2;tick()
assert(textures[1].texture==20925 and textures[2].texture==26573 and not ProtPilotOffenseDB.aoe)
cd[20925]=true;tick()
assert(textures[1].texture==26573 and textures[2].texture==679,'single-target ground damage before filler')
-- Unknown proc stacks cannot become a positive recommendation.
local ctx={byID={},targets=1,aura=function() return nil end}
assert(ProtPilotProfiles.Gate({t='stack',id=400625,op='>=',n=3},ctx,{time=0})==nil)
ProtPilotCharacterDB={profile='protection'}
ProtPilotSettingsAPI.set('cooldowns',true)
cmd('seal righteousness')
cmd('single')
IsInGroup=function() return false end
fresh('PALADIN',{20154,20271,1310994})
auraMap['player:20154']={expirationTime=clock+25}
clock=clock+1;tick()
assert(textures[1].texture==20271 and textures[2].texture==1310994,'independent Swift Judgement forecast')
assert(textures[3].texture~=1310994,'Swift cannot repeat immediately')
cd[20271]=true;tick()
assert(textures[1].texture==1310994,'Swift ready while normal Judgement cools down')
cd[1310994]=true;tick()
assert(textures[1].texture~=1310994,'Swift cooldown respected')
UnitCreatureType=function() return 'Mort-vivant',6 end
fresh('PALADIN',{879,5614,679})
assert(textures[1].texture==5614 and textures[2].texture==679,'highest Exorcism rank before melee filler')
combat=false;tick();assert(textures[1].texture==5614,'eligible pull')
UnitCreatureType=function() return 'Humanoid',7 end
tick();assert(textures[1].texture~=5614,'ineligible pull')
combat=true;tick();assert(textures[1].texture==679,'ineligible target in combat')
UnitCreatureType=function() return marker,marker end
tick();assert(textures[1].texture==679,'unreadable target type')
UnitCreatureType=function() return 'Demon',3 end
C_Spell.IsSpellInRange=function(id) return id~=5614 end
tick();assert(textures[1].texture==679,'out of range')
C_Spell.IsSpellInRange=function() return true end
combat=false; UnitCreatureType=function() return 'Undead' end
event('PLAYER_TARGET_CHANGED');tick()
combat=true;UnitCreatureType=function() return marker,marker end;tick()
assert(textures[1].texture==5614,'retain same-target observation during combat')
event('PLAYER_TARGET_CHANGED');tick()
assert(textures[1].texture==679,'clear observation before evaluating new target')
C_TooltipInfo=C_TooltipInfo or {}
local oldUnitTooltip=C_TooltipInfo.GetUnit
local tooltipLine='Level 22 Undead'
C_TooltipInfo.GetUnit=function() return {lines={{leftText='Undead Slayer'},{leftText=tooltipLine}}} end
event('PLAYER_TARGET_CHANGED');tick()
assert(textures[1].texture==5614,'recognize eligible mob from level/type tooltip')
tooltipLine='Level 22 Humanoid'
event('PLAYER_TARGET_CHANGED');tick()
assert(textures[1].texture==679,'ignore undead in unit name after target swap')
local creatureLabel='Undead'
C_TooltipInfo.GetUnit=function()
    return {lines={{leftText='Tormented Soul'},{leftText='Level 13 (Elite)'},{leftText=creatureLabel},{leftText='100% Threat'}}}
end
event('PLAYER_TARGET_CHANGED');tick()
assert(textures[1].texture==5614 and ProtPilotProfiles.HolyTargetSource()=='unit tooltip','Tormented Soul split tooltip')
assert(ProtPilotProfiles.ExorcismEvidenceReport():find('left Undead',1,true),'report standalone tooltip type')
creatureLabel=marker
assert(ProtPilotProfiles.ExorcismEvidenceReport():find('left <restricted>',1,true),'report restricted row without formatting its value')
creatureLabel='Humanoid'
event('PLAYER_TARGET_CHANGED');tick()
assert(textures[1].texture==679,'separate humanoid type')
C_TooltipInfo.GetUnit=oldUnitTooltip
do
    local oldGUID,oldName=UnitGUID,UnitName
    UnitGUID=function() return marker end
    UnitName=function() return marker end
    event('PLAYER_TARGET_CHANGED')
    cmd('exorcism learn')
    assert(not ProtPilotProfiles.ValidHolyTarget(879),'button alone must not confirm')
    event('UNIT_SPELLCAST_SUCCEEDED','player',marker,5614)
    assert(ProtPilotProfiles.ValidHolyTarget(879),'learn on restricted target with macro')
    event('PLAYER_TARGET_CHANGED')
    assert(not ProtPilotProfiles.ValidHolyTarget(879),'forget anonymous target on switch')
    cmd('exorcism learn')
    event('UNIT_SPELLCAST_FAILED','player',marker,5614)
    assert(not ProtPilotProfiles.ValidHolyTarget(879),'failed press cannot teach later cast')
    cmd('exorcism learn')
    clock=clock+2
    event('UNIT_SPELLCAST_SUCCEEDED','player',marker,5614)
    assert(ProtPilotProfiles.ValidHolyTarget(879),'successful macro cast after pairing expired')
    event('PLAYER_TARGET_CHANGED')
    fresh('PALADIN',{879,26573,679})
    clock=clock+2
    for repeatCast=1,3 do
        cd[879]=true
        event('UNIT_SPELLCAST_SUCCEEDED','player',marker,879)
        tick()
        assert(textures[1].texture~=879,'respect cooldown')
        clock=clock+15
        cd[879]=false
        tick()
        assert(textures[1].texture==879,'restricted target: rank 879 returns to Now ahead of filler')
    end
    fresh('PALADIN',{5614,679})
    cmd('exorcism learn')
    event('UNIT_SPELLCAST_SENT','player',marker,'queued',5614)
    clock=clock+2
    event('UNIT_SPELLCAST_SUCCEEDED','player','queued',5614)
    assert(ProtPilotProfiles.ValidHolyTarget(879),'delayed queued cast confirms the same anonymous target')
    event('PLAYER_TARGET_CHANGED')
    cmd('exorcism learn')
    event('UNIT_SPELLCAST_SENT','player',marker,'queued',5614)
    event('PLAYER_TARGET_CHANGED')
    event('UNIT_SPELLCAST_SUCCEEDED','player','queued',5614)
    assert(not ProtPilotProfiles.ValidHolyTarget(879),'queued cast cannot confirm a new target')
    UnitGUID,UnitName=oldGUID,oldName
end
local mobID='111'
UnitGUID=function() return 'Creature-0-0-0-0-'..mobID..'-0' end
UnitName=function() return 'Dungeon ghoul' end
event('UNIT_SPELLCAST_SENT','player','Dungeon ghoul','cast-one',5614)
event('UNIT_SPELLCAST_SUCCEEDED','player','cast-one',5614)
assert(ProtPilotProfiles.ValidHolyTarget(879),'learn from matched successful cast')
assert(not ProtPilotProfiles.ValidHolyTarget(2812),'confirmation is spell specific')
event('PLAYER_TARGET_CHANGED')
assert(ProtPilotProfiles.ValidHolyTarget(879),'same NPC type')
mobID='222';event('PLAYER_TARGET_CHANGED')
assert(not ProtPilotProfiles.ValidHolyTarget(879),'different NPC')
cmd('exorcism allow');assert(ProtPilotProfiles.ValidHolyTarget(879))
cmd('exorcism clear');assert(not ProtPilotProfiles.ValidHolyTarget(879))
-- Separate spawns can have the same visible name, or no readable identity at all.
do
    local oldInstance,oldGUID,oldID,oldName=GetInstanceInfo,UnitGUID,UnitCreatureID,UnitName
    local oldType,oldTooltip,oldPlayer=UnitCreatureType,C_TooltipInfo.GetUnit,UnitIsPlayer
    local dungeon,map,kind='Test dungeon',90001,'party'
    local name,id,creature,tipType=marker,marker,marker,marker
    GetInstanceInfo=function() return dungeon,kind,1,'Normal',5,0,false,map end
    UnitGUID=function() return marker end
    UnitCreatureID=function() return id end
    UnitName=function() return name end
    UnitCreatureType=function() return creature end
    C_TooltipInfo.GetUnit=function()
        return {lines={{leftText=marker},{leftText='Level 13 (Elite)'},{leftText=tipType}}}
    end
    local function nextMob() event('PLAYER_TARGET_CHANGED');tick() end
    local function suggested() return textures[1].texture==879 end
    fresh('PALADIN',{879,679})
    assert(suggested(),'first dungeon entry automatically suggests Exorcism')
    local sawHint,originalSetText=false,methods.SetText
    methods.SetText=function(widget,value)
        if value==(names[879] or 'Spell879')..'?' then sawHint=true end
        originalSetText(widget,value)
    end
    tick()
    methods.SetText=originalSetText
    assert(sawHint,'label an unverified dungeon suggestion with a question mark')
    for spawn=1,2 do
        nextMob()
        assert(suggested(),'fresh anonymous spawn gets a recommendation without a cast')
        local _,source,uncertain=ProtPilotProfiles.ValidHolyTarget(879)
        assert(uncertain and source=='dungeon preference (creature type unknown)')
        assert(not ProtPilotProfiles.ValidHolyTarget(2812),'dungeon preference applies only to Exorcism')
    end
    local savedVisibility=ProtPilotOffenseDB.visibility
    combat=false;cmd('visibility auto');nextMob()
    assert(suggested() and frames[1].shown,'show the possible pull before the first cast')
    cmd('visibility combat');tick();assert(not frames[1].shown,'respect combat-only display')
    combat=true;cmd('visibility '..savedVisibility)
    local report,oldReport=nil,ProtPilotSurvival.Report
    ProtPilotSurvival.Report=function(text) report=text end
    cmd('report')
    assert(report:match('Now = [^\n]+ | Dungeon preference for an unidentified enemy'))
    ProtPilotSurvival.Report=oldReport
    cd[879]=true;tick();assert(not suggested(),'dungeon preference respects cooldown')
    cd[879]=nil
    tipType='Humanoid';nextMob();assert(not suggested(),'tooltip rules out a living enemy')
    tipType=marker;creature='Beast';nextMob();assert(not suggested(),'readable creature type takes precedence')
    creature=marker;UnitIsPlayer=function() return true end
    nextMob();assert(not suggested(),'skip a player of unknown type')
    UnitIsPlayer=oldPlayer

    -- Persist independently of the selection and only for the opted-in instance.
    map=90002;event('ZONE_CHANGED_NEW_AREA');assert(suggested(),'new dungeon automatically enabled')
    cmd('exorcism dungeon off')
    kind='none';event('PLAYER_ENTERING_WORLD');cmd('exorcism dungeon on')
    assert(not ProtPilotSettingsAPI.exorcismDungeonAvailable() and not suggested(),'no open-world override')
    kind,map='party',90001;event('PLAYER_ENTERING_WORLD')
    assert(ProtPilotSettingsAPI.get('exorcismDungeon') and suggested(),'return visit restores the preference')
    ProtPilotSettingsAPI.set('exorcismDungeon',false)
    assert(not suggested(),'turning it off takes effect on the same target')

    -- Confirm an identified cast and reuse only the matching name in this dungeon.
    name='Tormented Soul';nextMob()
    event('UNIT_SPELLCAST_SENT','player',name,marker,879)
    event('UNIT_SPELLCAST_SUCCEEDED','player',marker,879)
    clock=clock+15
    nextMob()
    assert(suggested() and ProtPilotProfiles.HolyTargetSource()=='learned name in this dungeon')
    name='Another enemy';nextMob();assert(not suggested(),'different name is not remembered')
    name='Tormented Soul';map=90002;event('PLAYER_ENTERING_WORLD')
    assert(not suggested(),'same name in another dungeon has no match')
    map=90001;event('PLAYER_ENTERING_WORLD')
    assert(suggested(),'verified name survives re-entry')
    cmd('exorcism clear');nextMob();assert(not suggested(),'clear removes saved named confirmation')
    -- A scoped suggestion alone is never saved to the NPC or name cache.
    name='Unconfirmed enemy';id=99123;nextMob()
    cmd('exorcism dungeon on');assert(suggested());cmd('exorcism dungeon off')
    nextMob();assert(not suggested())
    -- Direct evidence can distinguish different NPC IDs with the same name.
    creature='Undead';nextMob();assert(suggested())
    id,creature=99124,marker;nextMob();assert(not suggested(),'different visible ID overrides name match')
    id=99123;nextMob();assert(suggested() and ProtPilotProfiles.HolyTargetSource()=='learned creature type')
    assert(ProtPilotProfiles.ValidHolyTarget(2812),'verified undead type applies to Holy Wrath')
    -- Fall back to a dungeon name when its instance map ID is unavailable.
    dungeon,map='Dungeon with readable name',marker;id,name=marker,marker
    event('PLAYER_ENTERING_WORLD');cmd('exorcism dungeon on');assert(suggested())
    dungeon=marker;event('PLAYER_ENTERING_WORLD');assert(suggested(),'party dungeon without a readable key')
    kind='raid';event('PLAYER_ENTERING_WORLD');assert(not suggested());kind='party'
    dungeon='Dungeon with readable name';event('PLAYER_ENTERING_WORLD');assert(suggested())
    GetInstanceInfo,UnitGUID,UnitCreatureID,UnitName=oldInstance,oldGUID,oldID,oldName
    UnitCreatureType,C_TooltipInfo.GetUnit=oldType,oldTooltip
    event('PLAYER_ENTERING_WORLD')
end
IsInGroup=function() return false end
UnitClassification=function() return 'worldboss' end
fresh('PALADIN',{20154,21082,20271,20164})
cmd('seal auto');tick()
assert(textures[1].texture==21082 and textures[2].texture==20271 and textures[3].texture==20154,'boss seal sequence')
UnitClassification=function() return 'normal' end
event('PLAYER_TARGET_CHANGED')
event('CHAT_MSG_MONSTER_EMOTE','%s attempts to run away in fear!','Dungeon ghoul')
assert(textures[1].texture==20164 and textures[2].texture==20271 and textures[3].texture==20154,'runner seal sequence')

do
    local previousUnitIsUnit=UnitIsUnit
    UnitIsUnit=function(a,b) return a=='targettarget' and b=='player' end
    fresh('PALADIN',{679,1311015})
    UnitCastingInfo=function(unit)
        if unit=='target' then return 'Mind Blast',nil,nil,nil,(clock+1)*1000,nil,nil,false,99999 end
    end
    event('UNIT_SPELLCAST_START','target','mock',99999)
    assert(textures[1].texture==1311015,'Mind Blast cast can prompt bulwark without DBM')
    UnitIsUnit=function() return false end
    tick();assert(textures[1].texture~=1311015,'skip cast on someone else')
    UnitIsUnit=previousUnitIsUnit
    UnitCastingInfo=nil
    event('UNIT_SPELLCAST_STOP','target','mock',99999)
end
-- Interrupts need an interruptible, in-range live cast, then resume the profile.
UnitCastingInfo=function(unit)
 if unit=='target' then return 'Enemy heal',nil,nil,clock*1000,(clock+2)*1000,nil,nil,false end
end
for _,row in ipairs({{'MAGE','fire',2139,133},{'ROGUE','combat',1766,1752},
 {'SHAMAN','elemental',8042,403},{'WARRIOR','fury',6552,23881}}) do
 ProtPilotCharacterDB={profile=row[2]}
 fresh(row[1],{row[3],row[4]})
 assert(textures[1].texture==row[3] and textures[2].texture~=row[3],row[1]..' interrupt followed by rotation')
end
UnitCastingInfo=function() return 'Protected',nil,nil,nil,(clock+2)*1000,nil,nil,true end
ProtPilotCharacterDB={profile='fire'};fresh('MAGE',{2139,133})
assert(textures[1].texture==133,'protected cast skips Counterspell')
UnitCastingInfo=nil
ProtPilotCharacterDB={profile='holy'};power=25
UnitGroupRolesAssigned=function() return 'HEALER' end
IsInGroup=function() return true end
fresh('PRIEST',{585,5019})
C_Spell.GetSpellPowerCost=function(id) return {{type=0,cost=id==5019 and 0 or 10}} end
tick();assert(textures[1].texture==5019,'group healer saves mana and wands')
IsInGroup=function() return false end;tick();assert(textures[1].texture==585,'solo priest spends mana')

-- Change one encounter signal at a time; keep gear and the spellbook fixed.
UnitGroupRolesAssigned=function(unit) return unit=='targettarget' and 'TANK' or 'DAMAGER' end
UnitIsUnit=function(a,b) return a==b end
IsInGroup=function() return true end
power=100; hp=1
ProtPilotCharacterDB={profile='protection'}
fresh('PALADIN',{1311649,20154,20271})
assert(textures[1].texture==20154,'other tank owns target: use damage seal')
for _,row in ipairs({{'WARRIOR','protection',355,23922},{'DRUID','feral_bear',6795,407995}}) do
 ProtPilotCharacterDB={profile=row[2]}
 fresh(row[1],{row[3],row[4]})
 assert(textures[1].texture~=row[3],'do not taunt another tank')
 UnitGroupRolesAssigned=function() return 'DAMAGER' end;tick()
 assert(textures[1].texture==row[3] and textures[2].texture~=row[3],'recover party aggro once')
 UnitGroupRolesAssigned=function() return 'TANK' end
end
IsInGroup=function() return false end
UnitIsUnit=function(a,b) return a=='targettarget' and b=='player' or a==b end
ProtPilotCharacterDB={profile='combat'}
fresh('ROGUE',{53,1752});assert(textures[1].texture==1752,'solo frontal rogue builder')
ProtPilotCharacterDB={profile='survival'}
fresh('HUNTER',{75,2973});assert(textures[1].texture==2973,'melee survival starts melee attack')
UnitClassification=function() return 'normal' end
UnitHealth=function(unit) return unit=='target' and 10 or 100 end
ProtPilotCharacterDB={profile='affliction'}
fresh('WARLOCK',{172,686});assert(textures[1].texture==686,'do not start Corruption on dying trash')
ProtPilotCharacterDB={profile='restoration'}
fresh('DRUID',{8921,5176});assert(textures[1].texture==8921 or textures[1].texture==5176)
-- Pet-dependent cooldowns require a live pet. The cooldowns option still controls burst.
ProtPilotCharacterDB={profile='beast_mastery'};ProtPilotSettingsAPI.set('cooldowns',true)
local unitDead=UnitIsDeadOrGhost
UnitIsDeadOrGhost=function(unit) return unit=='pet' end
fresh('HUNTER',{19574,3044}); assert(textures[1].texture==3044,'dead pet suppresses Bestial Wrath')
UnitIsDeadOrGhost=unitDead
-- A protected channel must not offer Kick; an interruptible channel must.
UnitCastingInfo=function() end
local channelLocked=true
UnitChannelInfo=function(unit)
 if unit=='target' then return 'Channel',nil,nil,nil,(clock+2)*1000,nil,channelLocked end
end
ProtPilotCharacterDB={profile='combat'};fresh('ROGUE',{1766,1752})
assert(textures[1].texture==1752)
channelLocked=false;tick();assert(textures[1].texture==1766 and textures[2].texture==1752)
C_Spell.IsSpellInRange=function(id) return id~=1766 end;tick();assert(textures[1].texture==1752)
UnitChannelInfo=nil;C_Spell.IsSpellInRange=function() return true end
ProtPilotCharacterDB={profile='protection'};power=100;fresh('PALADIN',{26573})
ActionButton5={action=5}
local key='5'
GetBindingKey=function(cmd) if cmd=='ACTIONBUTTON5' then return key end end
GetBindingAction=function(k) if k==key then return 'ACTIONBUTTON5' end end
GetActionInfo=function(slot) if slot==5 then return 'spell',26573 end end
event('UPDATE_BINDINGS');assert(hotkeys[1].text=='5',tostring(textures[1].texture)..' key '..tostring(hotkeys[1].text))
key='SHIFT-5';event('UPDATE_BINDINGS');assert(hotkeys[1].text=='S-5')
ActionButton5.action=17;event('ACTIONBAR_PAGE_CHANGED');assert(hotkeys[1].text=='')

assert(SLASH_PROTPILOTOFFENSE1=="/rpilot" and SLASH_PROTPILOTOFFENSE2=="/ppoff")
do
    local original=ProtPilotSurvival.Report
    local report
    ProtPilotSurvival.Report=function(text) report=text end
    cmd("why 26573");assert(report:find("Queue slot 1",1,true))
    local fn=C_Spell.IsSpellUsable
    C_Spell.IsSpellUsable=function() return marker end
    tick();cmd("why 26573");assert(report:find("Spell usability unreadable",1,true))
    C_Spell.IsSpellUsable=fn
    ProtPilotSurvival.Report=original
end
cmd("report")

-- A lower rank cast replaces the previous seal even if the aura query lags.
ProtPilotCharacterDB={profile="protection"}
auraMap={}
fresh("PALADIN",{20154,20287,1311649,20271})
cmd("seal righteousness")
cast(1311649)
assert(textures[1].texture==20287)
cast(20154)
assert(textures[1].texture==20271,"downranked replacement recognized despite missing aura")
clock=clock+10;tick();assert(textures[1].texture==20271)
cast(1311649)
assert(textures[1].texture==20287,"switching away invalidates previous seal")
cast(20287)
assert(textures[1].texture==20271,"highest rank replacement recognized")
clock=clock+31;tick();assert(textures[1].texture==20287,"expired seal returns to queue")

-- Dungeon fallbacks remain target-specific even when every hostile GUID is hidden.
do
    local P=ProtPilotProfiles
    GetInstanceInfo=function() return 'Test','party',1,'Normal',5,0,false,99101 end
    UnitGUID=function() return marker end
    UnitName=function() return 'Current target' end
    UnitCreatureType=function() return marker,marker end
    UnitCanAttack=function() return true end
    UnitIsDeadOrGhost=function() return false end
    UnitClassification=function() return 'normal' end
    UnitIsPlayer=function() return false end
    UnitAffectingCombat=function() return false end
    IsStealthed=function() return true end
    C_TooltipInfo.GetUnit=function() return {lines={}} end
    ProtPilotCharacterDB={profile='discipline'}
    C_Secrets={ShouldSpellAuraBeSecret=function() return true end}
    C_Spell.IsSpellInRange=function() return true end
    hp,power=1,100
    UnitHealth=function() return 100 end;UnitHealthMax=function() return 100 end
    fresh('PRIEST',{589,585,9484});cmd('single')
    assert(textures[1].texture==589,'hidden SW:P can enter queue')
    cast(589);assert(textures[1].texture==585,'own cast suppresses repeat')
    clock=clock+19;tick();assert(textures[1].texture==589,'estimated expiry allows refresh')
    cast(589);event('PLAYER_TARGET_CHANGED');assert(textures[1].texture==589,'anonymous swap resets timer')
    event('UNIT_SPELLCAST_SENT','player','Focus target','cast-focus',589)
    event('UNIT_SPELLCAST_SUCCEEDED','player','cast-focus',589)
    clock=clock+2;tick();assert(textures[1].texture==589,'focus cast does not mark selected mob')
    local always=function() return true end
    for _,rule in ipairs({{'PRIEST',9484,6},{'DRUID',2637,2},{'HUNTER',1513,1},{'MAGE',118,8},
        {'ROGUE',6770,7},{'WARLOCK',710,4},{'WARLOCK',1098,3},{'PALADIN',2878,6}}) do
        local c,id,kind=table.unpack(rule)
        local book={[id]='Control'}
        UnitCreatureType=function() return nil,kind end
        P.ClearTarget();assert(P.ControlHint(c,book,always)=='Control · Control')
        UnitCreatureType=function() return marker,marker end
        assert(P.ControlHint(c,book,always)=='Control · Control','retain observed type for same mob')
        P.ClearTarget();assert(P.ControlHint(c,book,always)=='Control · Control?')
        UnitCreatureType=function() return nil,9 end
        assert(not P.ControlHint(c,book,always),'wrong creature type excluded')
    end
    ProtPilotCharacterDB={profile='arms'}
    UnitHealth=function() return marker end
    UnitHealthMax=function() return marker end
    fresh('WARRIOR',{5308});tick();assert(textures[1].texture==5308,'Execute ready despite unreadable target health')
    unusable[5308]=true;tick();assert(textures[1].texture~=5308,'Execute requires real spell usability')
end

do
    local P=ProtPilotProfiles
    local id=99128
    UnitCreatureID=function() return id end
    UnitCreatureType=function() return nil,6 end
    P.ClearTarget()
    local book={[9484]='Shackle'}
    local ready=function() return true end
    assert(P.ControlHint('PRIEST',book,ready)=='Control · Shackle')
    UnitCreatureType=function() return marker,marker end
    P.ClearTarget()
    assert(P.ControlHint('PRIEST',book,ready)=='Control · Shackle','recognized NPC type is reused')
    id=99129;P.ClearTarget()
    assert(P.ControlHint('PRIEST',book,ready)=='Control · Shackle?','no learned type leaks to another NPC')
    assert(not P.ControlHint('PRIEST',book,function() return false end),'unusable control is suppressed')
    UnitCreatureID=function() return marker end
    ProtPilotCharacterDB={profile='protection'}
    fresh('WARRIOR',{772})
    cmd('bleed immune');tick();assert(textures[1].texture~=772,'ignore immune selection with hidden ID')
    event('PLAYER_TARGET_CHANGED');assert(textures[1].texture==772,'next anonymous enemy can bleed')
    cast(772);assert(textures[1].texture~=772,'Rend is not repeated immediately')
    local unknownAura=function() return nil end
    local ctx={byID={},aura=unknownAura}
    for _,spellID in ipairs({1978,8921,1822,1943,8050,589,172,348}) do
        local action={t='debuff',id=spellID,neg=true,refresh=true}
        P.ClearTarget()
        assert(P.Gate(action,ctx,{time=0},spellID)==true,'unknown own upkeep fallback')
        P.RecordCast(spellID)
        assert(P.Gate(action,ctx,{time=0},spellID)==false,'already applied estimate')
        assert(P.Gate({t='stack',id=spellID,op='>=',n=2,tgt=true},ctx,{time=0},spellID)==nil,'no invented stacks')
    end
end

do
    local P=ProtPilotProfiles
    local ctx={byID={},aura=function() return false end}
    local m={time=0}
    assert(P.Gate({t='debuff',id=980,op='<='},ctx,m)==nil,'incomplete comparison is unknown')
    for _,mode in ipairs({'st','cleave','aoe'}) do
        local seen=false
        for _,entry in ipairs(ProtPilotCatalog.trees.WARLOCK_F.destruction[mode]) do
            if entry.id==18288 then
                seen=true
                local g=entry.gates[2]
                ctx.aura=function() return false end
                assert(P.Gate(g,ctx,m)==true)
                ctx.aura=function() return true,clock+1 end
                assert(P.Gate(g,ctx,m)==true)
                ctx.aura=function() return true,clock+1.01 end
                assert(P.Gate(g,ctx,m)==false)
            end
        end
        assert(seen)
    end
    local function checkGates(list)
        for _,g in ipairs(list or {}) do
            if g.op then
                assert(type(g.n)=='number' or type(g.pct)=='number','missing operand for '..g.t)
            end
            if g.g then checkGates(g.g) end
        end
    end
    for _,classTrees in pairs(ProtPilotCatalog.trees) do
        for _,tree in pairs(classTrees) do
            if type(tree)=='table' then
                for _,mode in ipairs({'st','cleave','aoe'}) do
                    for _,entry in ipairs(tree[mode] or {}) do checkGates(entry.gates) end
                end
            end
        end
    end
    C_Spell.IsSpellInRange=function() return false end
    assert(P.Gate({t='near'},{class='MAGE'},m)==false)
    C_Spell.IsSpellInRange=function() return marker end
    assert(P.Gate({t='near'},{class='MAGE'},m)==nil)
    ProtPilotSurvival.Log('restricted test',marker)
    ProtPilotSurvival.Log('arbitrary error object',setmetatable({}, {__tostring=function() error('unsafe conversion') end}))
end

do
    local emptyNS={}
    for _,file in ipairs({'PriorityUpdates','Profiles','Offense'}) do
        assert(loadfile('ProtPilotOffense/'..file..'.lua'))('ProtPilotOffense',emptyNS)
    end
    assert(messages[#messages]:find('profile catalog',1,true))
    ProtPilotCharacterDB={profile='protection'}
    C_Spell.IsSpellInRange=function() return true end
    UnitHealth=function() return 100 end;UnitHealthMax=function() return 100 end
    power=100
    fresh('PALADIN',{20924,20116,26573,20923,20922});cmd('single')
    assert(textures[1].texture==20924,'highest Consecration rank from shuffled IDs')
    local old=C_Spell.GetSpellPowerCost
    C_Spell.GetSpellPowerCost=function() return {marker} end
    tick();cmd('why 20924')
    C_Spell.GetSpellPowerCost=old
end

do
    C_Secrets={ShouldSpellAuraBeSecret=function() return true end}
    C_UnitAuras=nil
    for _,seal in ipairs({20349,20357}) do
        fresh('PALADIN',{20154,seal,20271});cmd('seal manual')
        assert(textures[1].texture==132337,'manual mode waits for a player-selected seal')
        cast(seal)
        assert(textures[1].texture==20271,'Judgement recognizes manually chosen Light or Wisdom')
    end
end

do
    fresh('PALADIN',{20154,679})
    local attack,exists=UnitCanAttack,UnitExists
    local nameplateReads=0
    UnitExists=function(unit)
        if unit:match('^nameplate') then nameplateReads=nameplateReads+1 end
        return exists(unit)
    end
    combat=false
    UnitCanAttack=function() return false end
    cmd('auto')
    for _=1,50 do tick() end
    assert(nameplateReads==0,'idle automatic mode skips all nameplate scans')
    combat=true
    UnitCanAttack=attack
    event('PLAYER_REGEN_DISABLED')
    assert(nameplateReads>0,'combat event resumes nameplate scans immediately')
    UnitExists=exists
end

-- 0.9.3 regressions: raid event scoping, leak pruning, DBM timer guards, and Exorcism fail suppression.
do
    assert(registeredUnitEvents.UNIT_AURA and registeredUnitEvents.UNIT_AURA[1]=="player" and registeredUnitEvents.UNIT_AURA[2]=="target",
        "UNIT_AURA must use RegisterUnitEvent for player/target")
    assert(registeredUnitEvents.UNIT_SPELLCAST_SUCCEEDED and registeredUnitEvents.UNIT_SPELLCAST_SUCCEEDED[1]=="player",
        "UNIT_SPELLCAST_SUCCEEDED must use RegisterUnitEvent")
    fresh('WARRIOR',{772,7386})
    local before=NS.TargetEffectCount()
    UnitGUID=function() return "Creature-0-0-0-0-999-1" end
    event("UNIT_SPELLCAST_SUCCEEDED","raid17","c-raid",772)
    assert(NS.TargetEffectCount()==before,"non-player/target unit events must be ignored")

    for i=1,10 do
        UnitGUID=function() return "Creature-0-0-0-0-500-"..i end
        cast(772)
    end
    assert(NS.TargetEffectCount()==10 and ProtPilotProfiles.RecentEffectCount()>=10,"target debuffs tracked during combat")
    event("PLAYER_REGEN_ENABLED")
    assert(NS.TargetEffectCount()==0,"targetEffects cleared on leaving combat")
    assert(ProtPilotProfiles.RecentEffectCount()==0,"target entries in recentEffects pruned on leaving combat")

    cmd("boss off")
    cmd("demo on")
    callbacks.DBM_TimerBegin("DBM_TimerBegin","ignored-bar","Tank Buster",10,nil,"next",nil)
    assert(NS.TimerCount()==0,"DBM timers must not accumulate when boss warnings are off")
    cmd("boss on")
    callbacks.DBM_TimerBegin("DBM_TimerBegin","active-bar","Tank Buster",10,nil,"next",nil)
    assert(NS.TimerCount()==1,"DBM timer tracked when boss warnings are on")
    cmd("health off")
    assert(NS.TimerCount()==1,"toggling health must not wipe active DBM timers")
    event("PLAYER_ENTERING_WORLD")
    assert(NS.TimerCount()==0,"DBM timers cleared on world entry")
    cmd("demo off")

    -- Dungeon Exorcism? suppresses on the current target after an Invalid target cast error.
    local oldInstance,oldGUID,oldType=GetInstanceInfo,UnitGUID,UnitCreatureType
    GetInstanceInfo=function() return 'Scholomance','party',1,'Normal',5,0,false,289 end
    UnitGUID=function() return marker end
    UnitCreatureType=function() return marker,marker end
    ProtPilotCharacterDB={profile='protection'}
    fresh('PALADIN',{879,679})
    cmd('exorcism dungeon on')
    assert(textures[1].texture==879,'dungeon preference suggests Exorcism? on unknown target')
    event('UNIT_SPELLCAST_FAILED','player','cast-bad',879)
    event('UI_ERROR_MESSAGE',1,'Invalid target')
    tick()
    assert(textures[1].texture==679,'invalid-target error suppresses Exorcism? on current target')
    event('PLAYER_TARGET_CHANGED');tick()
    assert(textures[1].texture==879,'target change clears suppression')
    GetInstanceInfo,UnitGUID,UnitCreatureType=oldInstance,oldGUID,oldType
    event('PLAYER_ENTERING_WORLD')
end

-- 0.9.4 regressions: Forever priority list fixes.
do
    -- 1. Arms Warrior: Heroic Strike gate is reachable (<= 100) and tank Thunder Clap/Demo Shout removed from DPS lists.
    for _,item in ipairs(ProtPilotCatalog.trees.WARRIOR_F.arms.st) do
        if item.id==78 then
            for _,g in ipairs(item.gates or {}) do
                if g.t=='power' and g.res=='rage' then assert(g.n<=100,'Arms Heroic Strike rage gate must be reachable') end
            end
        end
    end
    for _,list in ipairs({ProtPilotCatalog.trees.WARRIOR_F.arms.cleave,ProtPilotCatalog.trees.WARRIOR_F.arms.aoe,ProtPilotCatalog.trees.WARRIOR_F.fury.aoe}) do
        for _,item in ipairs(list) do
            assert(item.id~=6343 and item.id~=1160,'DPS Warrior AoE/Cleave must not prioritize Thunder Clap or Demo Shout')
        end
    end
    ProtPilotCharacterDB={profile='fury'};power=100;cmd('aoe')
    fresh('WARRIOR',{6343,1160,1680,23881})
    assert(textures[1].texture==1680,'Fury AoE leads with Whirlwind, not Thunder Clap')
    cmd('single')

    -- 2. DPS Paladins (Ret/Holy) can Judge with manual Seal of Wisdom or Light active.
    local oldSecrets,oldAuras=C_Secrets,C_UnitAuras
    C_Secrets={ShouldSpellAuraBeSecret=function() return false end}
    C_UnitAuras={GetPlayerAuraBySpellID=function(id) return auraMap['player:'..id] end}
    ProtPilotCharacterDB={profile='retribution'};power=100
    cmd('seal manual')
    fresh('PALADIN',{20166,20271,679})
    auraMap={['player:20166']={expirationTime=clock+25}}
    tick()
    assert(textures[1].texture==20271,'Retribution Judgement recognizes Seal of Wisdom')
    cmd('seal auto');auraMap={};C_Secrets,C_UnitAuras=oldSecrets,oldAuras

    -- 3. Subtlety Rogue: stealth openers precede SnD, Rupture requires 4+ CP, Hemorrhage beats Sinister Strike below 60 energy.
    local sub=ProtPilotCatalog.trees.ROGUE_F.subtlety.st
    local idxCheap,idxSnD
    for i,item in ipairs(sub) do
        if item.id==1833 then idxCheap=i end
        if item.id==5171 then idxSnD=i end
    end
    assert(idxCheap and idxSnD and idxCheap<idxSnD,'Subtlety stealth openers must precede Slice and Dice')
    local oldStealth=IsStealthed
    IsStealthed=function() return false end
    ProtPilotCharacterDB={profile='subtlety'};combo=1;power=40
    fresh('ROGUE',{1943,16511,1752})
    assert(textures[1].texture==16511,'Subtlety chooses Hemorrhage over 1-CP Rupture and Sinister Strike at 40 energy')
    IsStealthed=oldStealth

    -- 4. Holy Fire (14914) and Death Mark (1316709) have effectDurations for dungeon upkeep & forecast.
    local oldInstance=GetInstanceInfo
    GetInstanceInfo=function() return 'Test','party',1,'Normal',5,0,false,99101 end
    event('PLAYER_ENTERING_WORLD')
    local ctx={byID={},aura=function() return nil end}
    for _,id in ipairs({14914,1316709}) do
        ProtPilotProfiles.ClearTarget()
        assert(ProtPilotProfiles.Gate({t='debuff',id=id,neg=true,refresh=true},ctx,{time=0},id)==true,'dungeon upkeep fallback for '..id)
        ProtPilotProfiles.RecordCast(id)
        assert(ProtPilotProfiles.Gate({t='debuff',id=id,neg=true,refresh=true},ctx,{time=0},id)==false,'recent cast suppresses repeat for '..id)
    end
    GetInstanceInfo=oldInstance
    event('PLAYER_ENTERING_WORLD')

    -- 5. Marksmanship Summon Hawk has no unsupported swing gate; Fire AoE keeps Evocation & Shoot; Ele cleave casts Chain Lightning without Clearcasting.
    ProtPilotCharacterDB={profile='marksmanship'};power=100;cmd('single')
    fresh('HUNTER',{1293241})
    assert(textures[1].texture==1293241,'Marksmanship can recommend Summon Hawk')
    local fireAoE=ProtPilotCatalog.trees.MAGE_F.fire.aoe
    local hasEvoc,hasShoot=false,false
    for _,item in ipairs(fireAoE) do
        if item.id==12051 then hasEvoc=true end
        if item.id==5019 then hasShoot=true end
    end
    assert(hasEvoc and hasShoot,'Fire AoE keeps Evocation and Shoot fallback')
    ProtPilotCharacterDB={profile='elemental'};power=100
    local oldExists,oldThreat,oldIsUnit=UnitExists,UnitThreatSituation,UnitIsUnit
    UnitExists=function(u) return u=='target' or u=='nameplate1' or u=='nameplate2' end
    UnitThreatSituation=function() return 1 end
    UnitIsUnit=function(a,b) return a==b or (a=='nameplate1' and b=='target') end
    cmd('auto');clock=clock+10
    fresh('SHAMAN',{421,403})
    assert(textures[1].texture==421,'Elemental 2-target cleave casts Chain Lightning without Clearcasting')
    UnitExists,UnitThreatSituation,UnitIsUnit=oldExists,oldThreat,oldIsUnit
    cmd('single')
end

-- 0.9.5 regressions: off-GCD tank pip, loose-mob radar, raid-buff equivalence, and tank interrupts.
do
    -- 1. Off-GCD tank pip: Warrior Shield Block / Heroic Strike, Bear Maul, Paladin off-GCD Judgement.
    local oldSecrets,oldAuras=C_Secrets,C_UnitAuras
    local oldGroup,oldThreat,oldIsUnit,oldCasting=IsInGroup,UnitThreatSituation,UnitIsUnit,UnitCastingInfo
    local oldRole,oldExists=UnitGroupRolesAssigned,UnitExists
    C_Secrets={ShouldSpellAuraBeSecret=function() return false end}
    C_UnitAuras={GetPlayerAuraBySpellID=function(id) return auraMap['player:'..id] end}
    IsInGroup=function() return false end
    UnitThreatSituation=function() return 3 end
    UnitIsUnit=function(a,b) return a=='targettarget' and b=='player' or a==b end
    UnitCastingInfo=nil
    auraMap={}
    ProtPilotCharacterDB={profile='protection'};power=80;cmd('single');cmd('offgcd on')
    fresh('WARRIOR',{2565,23922,78})
    assert(textures[1].texture==23922,'Warrior NOW stays on Shield Slam while Shield Block moves to off-GCD pip')
    assert(NS.OffGCDSlot.holder.shown and NS.OffGCDSlot.icon.texture==2565,'off-GCD pip shows Shield Block')
    cd[2565]=true;tick()
    assert(textures[1].texture==23922 and NS.OffGCDSlot.holder.shown and NS.OffGCDSlot.icon.texture==78,'off-GCD pip falls through to Heroic Strike dump')
    cd[2565]=nil;cmd('offgcd off')
    assert(not NS.OffGCDSlot.holder.shown and textures[1].texture==2565,'disabling off-GCD pip restores Shield Block in NOW')
    cmd('offgcd on')

    ProtPilotCharacterDB={profile='feral_bear'};power=80
    fresh('DRUID',{407995,6807})
    assert(textures[1].texture==407995 and NS.OffGCDSlot.holder.shown and NS.OffGCDSlot.icon.texture==6807,'Bear shows Primal Bite in NOW and Maul in off-GCD pip')
    power=20;tick()
    assert(not NS.OffGCDSlot.holder.shown,'low rage hides Bear Maul pip')

    ProtPilotCharacterDB={profile='protection'};power=100;cmd('seal righteousness')
    fresh('PALADIN',{20154,20925,20271,679})
    auraMap={['player:20154']={expirationTime=clock+25}}
    tick()
    assert(textures[1].texture==20925 and NS.OffGCDSlot.holder.shown and NS.OffGCDSlot.icon.texture==20271,'Paladin shows Holy Shield in NOW and Judgement in off-GCD pip')
    cd[20925]=true;tick()
    assert(textures[1].texture==20271 and not NS.OffGCDSlot.holder.shown,'Judgement in NOW does not duplicate into off-GCD pip')
    cmd('seal auto')

    -- 2. Loose-mob threat radar counts engaged mobs with lost threat not held by another tank.
    IsInGroup=function() return true end
    UnitExists=function(u) return u=='target' or u=='nameplate1' or u=='nameplate2' or u=='nameplate3' end
    UnitIsUnit=function(a,b) return a==b or (a=='nameplate1' and b=='target') end
    UnitThreatSituation=function(_,u) return u=='nameplate1' and 3 or 0 end
    UnitGroupRolesAssigned=function(u) return u=='nameplate3target' and 'TANK' or 'DAMAGER' end
    clock=clock+10
    assert(ProtPilotTargets.Update('auto')==3)
    assert(ProtPilotTargets.loose==1 and ProtPilotTargets.looseUntargeted==1,'detect 1 untargeted loose mob while ignoring other tank target')
    IsInGroup=function() return false end
    clock=clock+1
    assert(ProtPilotTargets.Update('auto')==3 and ProtPilotTargets.loose==0,'solo play never flags loose group mobs')

    -- 3. Raid-buff equivalence: Greater Blessings and Gift of the Wild satisfy out-of-combat buff checks.
    combat=false;power=100
    ProtPilotCharacterDB={profile='protection'};cmd('blessing auto');cmd('aura manual')
    fresh('PALADIN',{20217,19740});combat=false
    auraMap={['player:25898']={expirationTime=clock+900}}
    tick()
    assert(textures[1].texture~=20217 and textures[1].texture~=19740,'Greater Blessing of Kings prevents overwriting with 5-min blessing')
    auraMap={['player:25899']={expirationTime=clock+900}}
    tick()
    assert(textures[1].texture~=20217 and textures[1].texture~=19740,'Greater Blessing of Sanctuary respected in auto blessing mode')
    cmd('aura auto')

    ProtPilotCharacterDB={profile='feral_bear'}
    fresh('DRUID',{1126});combat=false
    auraMap={['player:21849']={expirationTime=clock+1800}}
    tick()
    assert(textures[1].texture~=1126,'Gift of the Wild satisfies Mark of the Wild check')

    -- 4. Tank interrupts: Paladin Rebuke (425609) and Bear Druid Skull Bash (410176).
    auraMap={}
    UnitCastingInfo=function(u) if u=='target' then return 'Dark Bolt',nil,nil,clock*1000,(clock+2)*1000,nil,nil,false end end
    ProtPilotCharacterDB={profile='protection'};power=100
    fresh('PALADIN',{425609,679})
    assert(textures[1].texture==425609 and textures[2].texture==679,'Paladin Rebuke interrupts and queues Holy Strike')
    ProtPilotCharacterDB={profile='feral_bear'};power=100
    fresh('DRUID',{410176,407995})
    assert(textures[1].texture==410176 and textures[2].texture==407995,'Druid Skull Bash interrupts and queues Primal Bite')

    C_Secrets,C_UnitAuras=oldSecrets,oldAuras
    IsInGroup,UnitThreatSituation,UnitIsUnit,UnitCastingInfo=oldGroup,oldThreat,oldIsUnit,oldCasting
    UnitGroupRolesAssigned,UnitExists=oldRole,oldExists
end

-- 0.9.6 regressions: keybind toggles, boss-only & dying-trash burst CDs, proc overlay fallback,
-- category borders, base-ID/addon-bar keybinds, and out-of-range visual cue.
do
    local oldClassif,oldHP,oldHPMax=UnitClassification,UnitHealth,UnitHealthMax
    local oldSecrets,oldAuras,oldRange=C_Secrets,C_UnitAuras,C_Spell.IsSpellInRange
    local oldOverlay,oldCast=C_SpellActivationOverlay,UnitCastingInfo
    local oldKey,oldAct,oldInfo=GetBindingKey,GetBindingAction,GetActionInfo

    -- 1. Keybind toggle helpers cycle cooldownMode and targetMode cleanly.
    cmd('cooldowns all');cmd('auto')
    assert(ProtPilotOffenseDB.cooldownMode=='all' and ProtPilotOffenseDB.cooldowns==true)
    RotationPilot_ToggleCooldowns()
    assert(ProtPilotOffenseDB.cooldownMode=='boss' and ProtPilotOffenseDB.cooldowns==true,'toggle all -> boss')
    RotationPilot_ToggleCooldowns()
    assert(ProtPilotOffenseDB.cooldownMode=='off' and ProtPilotOffenseDB.cooldowns==false,'toggle boss -> off')
    RotationPilot_ToggleCooldowns()
    assert(ProtPilotOffenseDB.cooldownMode=='all' and ProtPilotOffenseDB.cooldowns==true,'toggle off -> all')
    RotationPilot_CycleTargetMode();assert(ProtPilotOffenseDB.targetMode=='single')
    RotationPilot_CycleTargetMode();assert(ProtPilotOffenseDB.targetMode=='aoe')
    RotationPilot_CycleTargetMode();assert(ProtPilotOffenseDB.targetMode=='auto')

    -- 2. Bosses-only cooldown mode & dying-trash suppression for burst CDs.
    UnitCastingInfo=nil
    C_Spell.IsSpellInRange=function() return true end
    UnitClassification=function() return 'normal' end
    UnitHealth=function() return 100 end; UnitHealthMax=function() return 100 end
    ProtPilotCharacterDB={profile='beast_mastery'};power=100;cmd('single');cmd('cooldowns boss')
    fresh('HUNTER',{3045,3044})
    assert(textures[1].texture==3044,'boss-only cooldown mode holds Rapid Fire on normal mobs')
    UnitClassification=function() return 'worldboss' end; tick()
    assert(textures[1].texture==3045 and NS.NowBorderCategory()=='burst','boss-only cooldown mode fires Rapid Fire on bosses with burst border')
    UnitClassification=function() return 'normal' end
    UnitHealth=function(u) return u=='target' and 15 or 100 end
    cmd('cooldowns all'); tick()
    assert(textures[1].texture==3044,'dying normal trash suppresses 5-min burst cooldown even in all mode')
    cmd('cooldowns off')

    -- 3. Secret-safe proc fallback via C_SpellActivationOverlay.IsSpellOverlayed.
    C_Secrets={ShouldSpellAuraBeSecret=function() return true end}
    C_UnitAuras=nil
    UnitHealth=function() return 100 end
    local overlayOn=false
    C_SpellActivationOverlay={IsSpellOverlayed=function(id) return overlayOn and id==1312002 end}
    ProtPilotCharacterDB={profile='frost'};power=100
    fresh('MAGE',{1312002,116})
    assert(textures[1].texture==116 and NS.NowBorderCategory()=='normal','secret proc stays skipped when not overlayed')
    overlayOn=true; tick()
    assert(textures[1].texture==1312002 and NS.NowBorderCategory()=='burst','overlay proc glow surfaces Ice Lance with burst border')
    C_SpellActivationOverlay=oldOverlay

    -- 4. Smarter keybind discovery: base-ID fallback for downranked/macro bars + Bartender4 bar scan.
    ActionButton5={action=5}
    BT4Button1={action=73}
    GetBindingKey=function(c)
        if c=='ACTIONBUTTON5' then return 'SHIFT-MOUSEWHEELDOWN' end
        if c=='CLICK BT4Button1:LeftButton' then return 'CTRL-SPACE' end
    end
    GetBindingAction=function(k) if k=='SHIFT-MOUSEWHEELDOWN' then return 'ACTIONBUTTON5' end end
    GetActionInfo=function(slot)
        if slot==5 then return 'spell',3044 end -- rank 1 Arcane Shot on Blizzard bar
        if slot==73 then return 'spell',23922 end -- Shield Slam on BT4 bar
    end
    ProtPilotCharacterDB={profile='marksmanship'};power=100
    fresh('HUNTER',{3044,14281}) -- rank 2 Arcane Shot selected
    event('UPDATE_BINDINGS')
    assert(hotkeys[1].text=='S-MWD','base spell ID fallback matches rank 1 bar slot for rank 2 spell: '..tostring(hotkeys[1].text))
    ProtPilotCharacterDB={profile='protection'};power=100
    fresh('WARRIOR',{23922})
    event('UPDATE_BINDINGS')
    assert(hotkeys[1].text=='C-Spc','Bartender4 bar button keybind discovered: '..tostring(hotkeys[1].text))
    BT4Button1=nil

    -- 5. Out-of-range cue tints ready melee spell instead of blank Wait, and interrupt border uses cyan.
    C_Spell.IsSpellInRange=function() return false end
    tick()
    assert(textures[1].texture==23922 and NS.NowBorderCategory()=='range','out-of-range fallback surfaces ready melee spell with range border')
    C_Spell.IsSpellInRange=function() return true end
    UnitCastingInfo=function(u) if u=='target' then return 'Heal',nil,nil,clock*1000,(clock+2)*1000,nil,nil,false end end
    fresh('WARRIOR',{6552,23922})
    assert(textures[1].texture==6552 and NS.NowBorderCategory()=='interrupt','interrupt surfaces with cyan interrupt border')

    UnitClassification,UnitHealth,UnitHealthMax=oldClassif,oldHP,oldHPMax
    C_Secrets,C_UnitAuras,C_Spell.IsSpellInRange=oldSecrets,oldAuras,oldRange
    UnitCastingInfo=oldCast
    GetBindingKey,GetBindingAction,GetActionInfo=oldKey,oldAct,oldInfo
end
