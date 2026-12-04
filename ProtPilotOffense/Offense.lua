-- SPDX-License-Identifier: GPL-3.0-or-later
-- Rotation Pilot 0.9.6. All recommendations require a manual player action.
local addonName, NS = ...
NS = NS or {}
local spells, class, profile = {}, nil, nil
local needsScan, elapsed, dirty = true, 0, false
local casts, effects, targetEffects, observedCooldowns = {}, {}, {}, {}
local playerAuraCache = {}
local survival = NS.Survival
local lastReason = "Waiting for player data"
local settings
local catalog = NS.Profiles
local options = NS.Options
local targets = NS.Targets
if not (catalog and catalog.Extend and catalog.ValidHolyTarget and NS.Catalog and NS.Catalog.trees) then
    print("Rotation Pilot could not load its profile catalog. Reinstall the complete ProtPilotOffense folder and reload.")
    return
end
local profileKey,isTank,enemyCount="protection",true,1
local byID={}
local byIDWrap={byID=byID}
local bookEntries={}
local cachedBaseCooldowns={}
local profiles = {
    WARRIOR = {label="Protection Warrior", families={
        slam={23922}, revenge={6572}, thunder={6343}, sunder={7386},
        rend={772}, shout={6673}, demo={1160}, block={2565},
        stance={71}, taunt={355}, lastStand={12975}, wall={871},
        victoryRush={402927}, bloodrage={2687}, recklessSwings={1329555}, heroic={78}, cleave={845},
    }},
    PALADIN = {label="Protection Paladin", families={
        holyStrike={679,678,1866,680,2495,5569,10332,10333},
        holyShock={1311606,20473,20929,20930}, holyShield={20925}, consecration={26573}, judgement={20271}, swiftJudgement={1310994}, hammerWrath={24275}, holyWrath={2812},
        righteousness={20154,21084,20287,20288,20289,20290,20291,20292,20293},
        crusader={21082,20162,20305,20306,20307,20308}, justice={20164},
        fury={1311649}, righteousFury={25780}, devotion={465}, retribution={7294},
        kings={20217}, might={19740}, protection={498,5573}, bulwark={1311015}, layHands={633},
        exorcism={879,5614,5615,10312,10313,10314},
    }},
    DRUID = {label="Bear Druid", families={
        primalBite={407995,1238069,1238070},
        lacerate={414644,1328617,1328616,1235826,1235827},
        enrage={5229}, swipe={779}, maul={6807}, faerie={16857}, roar={99},
        mark={1126}, thorns={467}, bear={5487}, direBear={9634},
        barkskin={22812}, regeneration={22842}, growl={6795},
    }},
}
for _,p in pairs(profiles) do
    p.families.willSurvive={1259718}; p.families.forsaken={7744}
    p.families.escapeArtist={20589}
end
profiles.WARRIOR.families.berserkerRage={18499}
profiles.PALADIN.families.purify={1152}
profiles.PALADIN.families.cleanse={4987}
profiles.PALADIN.families.freedom={1044}
profiles.PALADIN.families.holyLight={635}
profiles.PALADIN.families.flashLight={19750}
profiles.SHAMAN=profiles.SHAMAN or {families={}}
profiles.PRIEST=profiles.PRIEST or {families={}}
profiles.SHAMAN.families.lesserWave={8004,8008,8010,10466,10467,10468}
profiles.SHAMAN.families.healingWave={331,332,547,913,939,959,8005,10395,10396}
profiles.PRIEST.families.flashHeal={2061,9472,9473,9474,10915,10916,10917}
profiles.PRIEST.families.lesserHeal={2050,2052,2053}
profiles.DRUID.families.healingTouch={5185,5186,5187,5188,5189,6778,8903,9758,9888,9889}
catalog.Extend(profiles)
local function plain(v)
    if issecretvalue and issecretvalue(v) then return nil end
    if type(v)=="table" and issecrettable and issecrettable(v) then return nil end
    return v
end
local function read(fn, ...)
    if type(fn)~="function" then return nil end
    local ok, a, b = pcall(fn, ...)
    if ok then return plain(a), plain(b) end
end
local function number(v)
    v=plain(v)
    if type(v)=="number" and v==v then return v end
end
local function say(msg) print("Rotation Pilot: "..msg) end
local function init()
    if type(ProtPilotOffenseDB)~="table" then ProtPilotOffenseDB={} end
    if type(ProtPilotCharacterDB)~="table" then ProtPilotCharacterDB={} end
    settings=ProtPilotOffenseDB
    if settings.sealPolicyVersion~=1 then
        if settings.seal==nil or settings.seal=="righteousness" then settings.seal="auto" end
        settings.sealPolicyVersion=1
    end
    local defaults={targetMode="auto", cooldowns=true, cooldownMode="all", aoe=false, seal="auto", aura="auto", blessing="auto", offgcd=true,
        locked=true, scale=1, showNames=true, showReason=true, showTitle=true, controlHints=true, health=true, dispelcue=true, potions=true, breaks=true, selfheal=true, visibility="auto", boss=true, reserve=30, mana=20, demo=false, rend=true}
    for k,v in pairs(defaults) do if settings[k]==nil then settings[k]=v end end
    if settings.cooldownMode~="all" and settings.cooldownMode~="boss" and settings.cooldownMode~="off" then
        settings.cooldownMode=settings.cooldowns and "all" or "off"
    end
    if not settings.cooldowns and settings.cooldownMode~="off" then settings.cooldownMode="off" end
    if type(settings.thresholds)~="table" then settings.thresholds={} end
    if type(settings.bossSpells)~="table" then settings.bossSpells={} end
    if type(ProtPilotOffenseBleedImmune)~="table" then ProtPilotOffenseBleedImmune={} end
end
local sealFamilies={fury=true,righteousness=true,crusader=true,justice=true,spell20375=true,spell20165=true,spell20166=true}
local sealRanks={}
local lastSeal,sealCastAt,sealConfirmed
local function scan()
    sealRanks={}
    spells = {}
    bookEntries={}
    local _, token = read(UnitClass, "player")
    class, profile = token, profiles[token]
    if not profile then return end
    if type(ProtPilotCharacterDB)~="table" then ProtPilotCharacterDB={} end
    profileKey=catalog and catalog.Select(class,ProtPilotCharacterDB.profile or "auto") or "protection"
    isTank=not catalog or catalog.IsTank(class,profileKey)
    if catalog then profile.label=catalog.Label(class,profileKey) end
    byID={}
    byIDWrap.byID=byID
    local book = C_SpellBook
    local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
    if not book or bank == nil or not C_Spell then return end
    local names = {}
    local direct, rankOrder = {}, {}
    for family, ids in pairs(profile.families) do
        for rank, id in ipairs(ids) do
            direct[id] = family
            if class=="PALADIN" and sealFamilies[family] then sealRanks[id]=family end
            if #ids > 1 then rankOrder[id] = rank end
            local name = read(C_Spell.GetSpellName, id)
            if not name then
                local info = read(C_Spell.GetSpellInfo, id)
                name = info and plain(info.name)
            end
            if name then names[name] = family end
        end
    end
    local count = read(book.GetNumSpellBookSkillLines) or 0
    for line = 1, count do
        local info = read(book.GetSpellBookSkillLineInfo, line)
        local offset = info and plain(info.itemIndexOffset)
        local slots = info and plain(info.numSpellBookItems)
        if offset and slots then
            for slot = offset + 1, offset + slots do
                local item = read(book.GetSpellBookItemInfo, slot, bank)
                local id = item and plain(item.spellID)
                if id then
                    local spellInfo = read(C_Spell.GetSpellInfo, id)
                    local name = spellInfo and plain(spellInfo.name)
                    local family = direct[id] or (name and names[name])
                    if read(book.IsSpellInSpellBook,id,bank,false)==true or read(IsPlayerSpell,id)==true then
                        bookEntries[id]=name or tostring(id)
                    end
                    if class=="PALADIN" and sealFamilies[family] then sealRanks[id]=family end
                    if family then
                        -- When available, the book's known-spell check excludes unlearned entries.
                        local known = read(book.IsSpellInSpellBook, id, bank, false)
                        if known == nil then known = read(IsPlayerSpell, id) end
                        if known ~= false then
                            local previous = spells[family]
                            local rank = #profile.families[family] > 1 and (rankOrder[id] or 0) or id
                            if not previous or rank > previous.rank then
                                spells[family] = {id = id, rank = rank, name = name or family,
                                    icon = spellInfo and plain(spellInfo.iconID), family = family}
                            end
                        end
                    end
                end
            end
        end
    end
    if class=="PALADIN" then
        local ranks=profile.families.exorcism
        for i=#ranks,1,-1 do
            local id=ranks[i]
            if read(IsPlayerSpell,id)==true then
                local info=read(C_Spell.GetSpellInfo,id)
                if info and (not spells.exorcism or i>spells.exorcism.rank) then
                    spells.exorcism={id=id,rank=i,name=plain(info.name),icon=plain(info.iconID),family="exorcism"}
                end
                break
            end
        end
    end
    for _,spell in pairs(spells) do
        byID[spell.id]=spell
        local ms=number(read(GetSpellBaseCooldown,spell.id))
        if ms then cachedBaseCooldowns[spell.id]=ms/1000 end
    end
end


-- Read aura existence separately from expiry. Unknown never means missing.
local function readAura(spell, unit)
    if not spell or not C_UnitAuras then return nil end
    if InCombatLockdown() and
        read(C_Secrets and C_Secrets.ShouldSpellAuraBeSecret, spell.id)~=false then return nil end
    local fn=C_UnitAuras.GetAuraDataBySpellName
    if unit=="player" and type(C_UnitAuras.GetPlayerAuraBySpellID)=="function" then fn=C_UnitAuras.GetPlayerAuraBySpellID end
    if type(fn)~="function" then return nil end
    local ok, value
    if unit=="player" and fn==C_UnitAuras.GetPlayerAuraBySpellID then ok,value=pcall(fn,spell.id)
    else ok,value=pcall(fn,unit,spell.name,unit=="player" and "HELPFUL" or "HARMFUL") end
    if not ok then return nil end
    if issecretvalue and issecretvalue(value) then return nil end
    if type(value)=="table" and issecrettable and issecrettable(value) then return nil end
    if value==nil and unit=="player" and fn~=C_UnitAuras.GetAuraDataBySpellName and type(C_UnitAuras.GetAuraDataBySpellName)=="function" then
        ok,value=pcall(C_UnitAuras.GetAuraDataBySpellName,"player",spell.name,"HELPFUL")
        if not ok then return nil end
        if issecretvalue and issecretvalue(value) then return nil end
        if type(value)=="table" and issecrettable and issecrettable(value) then return nil end
    end
    if value==nil then return false end
    return true, number(value.expirationTime), number(value.applications)
end
local function aura(spell, unit)
    if not spell then return nil end
    local present,expiration,stacks=readAura(spell,unit)
    if unit~="player" then return present,expiration,stacks end
    if sealCastAt and sealFamilies[spell.family] and GetTime()<sealCastAt+30 then
        if spell.family~=lastSeal then return false end
        if present then sealConfirmed=true
        elseif not sealConfirmed or present==nil then
            return true,sealCastAt+30
        else
            sealCastAt=nil
            effects[spell.family]=nil
        end
    end
    if present~=nil then
        local cached=playerAuraCache[spell.id] or {}
        cached.present,cached.expiration,cached.stacks=present,expiration,stacks
        playerAuraCache[spell.id]=cached
        return present,expiration,stacks
    end
    local cached=playerAuraCache[spell.id]
    if cached and cached.present and cached.expiration~=nil then
        if cached.expiration==0 or cached.expiration>GetTime() then
            return true,cached.expiration,cached.stacks
        end
    end
    -- A prior absence does not establish absence during restricted combat.
    return nil
end
local function effectKey(family, unit)
    if unit=="player" then return family end
    local guid=read(UnitGUID,"target")
    return family..":"..(guid or "selected")
end
-- Raid-buff equivalents so setup() never nags to overwrite Greater Blessings or Gift of the Wild.
local buffEquivalents={
    kings={25898}, -- Greater Blessing of Kings
    might={25782,25916}, -- Greater Blessing of Might
    mark={21849,21850}, -- Gift of the Wild
}
local paladinAnyBlessingIDs={25898,25782,25916,25899,20911,25894,25918,19742}
local equivProbe={id=0,name=nil}
local function hasAuraByIDList(list)
    if not list then return false end
    for _,id in ipairs(list) do
        equivProbe.id=id
        equivProbe.name=read(C_Spell and C_Spell.GetSpellName,id)
        if aura(equivProbe,"player")==true then return true end
    end
    return false
end
local function hasEquivalentBuff(family)
    return hasAuraByIDList(buffEquivalents[family])
end
local function due(family, unit, duration, model)
    local spell=spells[family]
    if not spell then return false end
    if unit=="player" and hasEquivalentBuff(family) then return false end
    local key=effectKey(family,unit)
    local simulated=key and model and model.effects[key]
    if model and model.seal and unit=="player" and family~=model.seal and (family=="fury" or family=="righteousness") then return true end
    if simulated then return simulated<=model.time+1 end
    local at=GetTime()+(model and model.time or 0)
    local present, expiration=aura(spell,unit)
    if present==false then return true end
    if present then return expiration and expiration>0 and expiration<=at+1 or false end
    local applied=key and (unit=="player" and effects[key] or targetEffects[key])
    return not applied or at>=applied+duration-1
end
local function active(family)
    if hasEquivalentBuff(family) then return true end
    local present=aura(spells[family],"player")
    return present==true
end
local function cost(spell)
    local list=read(C_Spell and C_Spell.GetSpellPowerCost,spell.id)
    if type(list)~="table" then return nil end
    local power=read(UnitPowerType,"player")
    if power==nil then return nil end
    local unknown=false
    for _,raw in ipairs(list) do
        local entry=plain(raw)
        local kind=type(entry)=="table" and plain(entry.type) or nil
        if kind==power then return number(entry.cost) end
        if kind==nil then unknown=true end
    end
    if not unknown then return 0 end
end
local baseCooldowns={taunt=10,growl=10,block=5,slam=6,revenge=5,thunder=6,
    holyStrike=10,holyShield=10,consecration=8,judgement=10,primalBite=6,faerie=6}
local function expectedCooldown(spell)
    local milliseconds=number(read(GetSpellBaseCooldown,spell.id))
    return observedCooldowns[spell.id] or cachedBaseCooldowns[spell.id] or (milliseconds and milliseconds/1000)
        or baseCooldowns[spell.family]
end
local function cooldown(spell)
    local cd=read(C_Spell and C_Spell.GetSpellCooldown,spell.id)
    if not cd or plain(cd.isEnabled)==false then return nil end
    local activeCD=plain(cd.isActive)
    if activeCD==false or plain(cd.isOnGCD)==true then return 0 end
    local start,duration=number(cd.startTime),number(cd.duration)
    if start and duration then return math.max(0,start+duration-GetTime()) end
    if activeCD==true and casts[spell.id] then
        local expected=expectedCooldown(spell)
        if expected then
            -- A ready flag is still required for "now"; elapsed estimates stay forecasts.
            return math.max(.1,casts[spell.id]+expected-GetTime())
        end
    end
end
local function usable(spell, model, selfSpell)
    if not spell then return false end
    local t=model and model.time or 0
    local castAt=casts[spell.id]
    if castAt and GetTime()-castAt<0.35 and t==0 then return false end
    local available=read(C_Spell and C_Spell.IsSpellUsable,spell.id)
    if available~=true then return false end
    local remaining=cooldown(spell)
    if remaining==nil or remaining>t then return false end
    if model and (model.cooldowns[spell.id] or 0)>t then return false end
    local amount=cost(spell)
    if model and amount and model.power and amount>model.power then return false end
    if not selfSpell and read(C_Spell and C_Spell.IsSpellInRange,spell.id,"target")==false then return false end
    return true
end
local function queued(spell)
    return spell and read((C_Spell and C_Spell.IsCurrentSpell) or IsCurrentSpell,spell.id)==true
end
local function creatureID()
    local id=number(read(UnitCreatureID,"target"))
    if id and id>0 then return tostring(id) end
    local guid=read(UnitGUID,"target")
    return type(guid)=="string" and guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
end
local selectedBleedImmune=false
local function bleedAllowed()
    local id=creatureID()
    return settings.rend and not selectedBleedImmune and not (id and ProtPilotOffenseBleedImmune[id])
end
local function anotherTankHasTarget()
    return read(IsInGroup)==true and read(UnitIsUnit,"targettarget","player")==false
        and read(UnitGroupRolesAssigned,"targettarget")=="TANK"
end
local function selectedSeal()
    if settings.seal=="manual" then return nil end
    if settings.seal=="auto" then
        if spells.righteousness and anotherTankHasTarget() then return "righteousness" end
        if isTank and spells.fury and (not spells.righteousness or read(IsInGroup)~=false) then
            return "fury"
        end
        return "righteousness"
    end
    return settings.seal
end
local function selectedBuff(setting, preferred, fallback)
    if setting=="manual" then return nil end
    if setting~="auto" then return setting end
    if active(preferred) then return preferred end
    if active(fallback) then return fallback end
    return spells[preferred] and preferred or fallback
end
local durations={shout=120, demo=30, rend=21, righteousness=30, fury=30, crusader=30, justice=30,
    righteousFury=1800, devotion=3600, retribution=3600, kings=300, might=300,
    mark=1800, thorns=600, faerie=40, roar=30, lacerate=15, block=5}
local function entry(family, reason)
    return spells[family] and {spell=spells[family], family=family, reason=reason}
end
local function upkeep(family, unit, model)
    if family and due(family,unit,durations[family] or 30,model)
        and usable(spells[family],model,unit=="player") then
        return entry(family,"Maintain "..spells[family].name)
    end
end
local judgedUtility, fleeingUntil
local judgedTargets={}
local function utilitySeal(model)
    if settings.seal~="auto" or model.judgedUtility then return end
    if read(UnitCanAttack,"player","target")~=true then return end
    if read(IsInGroup)~=false and read(UnitThreatSituation,"player","target")~=3 then return end
    if not usable(spells.judgement,model) then return end
    local family,reason
    if fleeingUntil and GetTime()+model.time<fleeingUntil then
        family,reason="justice","Stop the runner"
    elseif read(UnitClassification,"target")=="worldboss" or
        (read(UnitExists,"boss1")==true and read(UnitIsUnit,"boss1","target")==true) then
        family,reason="crusader","Increase Holy damage on the boss"
    end
    if not family or not spells[family] then return end
    local guid=read(UnitGUID,"target")
    local memo=judgedUtility
    if guid then memo=judgedTargets[guid] end
    local debuffID=family=="justice" and 20184 or 21183
    local name=read(C_Spell.GetSpellName,debuffID)
    local present,expiry
    if name then present,expiry=readAura({id=debuffID,name=name},"target") end
    if present and (not expiry or expiry==0 or expiry>GetTime()+model.time+1) then return end
    if memo and memo.family==family and memo.expires>GetTime()+model.time and
        (present==nil or GetTime()-memo.cast<1) then return end
    if model.seal==family or (not model.seal and not due(family,"player",30,model)) then
        local action=entry("judgement",reason)
        action.utility=family
        return action
    end
    if usable(spells[family],model,true) then return entry(family,reason) end
end
local function setup(model, combat)
    if class=="PALADIN" then
        local seal=selectedSeal()
        local result=(isTank and upkeep("righteousFury","player",model)) or (isTank and combat and utilitySeal(model)) or (isTank and upkeep(seal,"player",model))
        if result then return result end
        if not combat then
            local auraUpkeep=upkeep(selectedBuff(settings.aura,"retribution","devotion"),"player",model)
            if auraUpkeep then return auraUpkeep end
            if settings.blessing=="auto" and hasAuraByIDList(paladinAnyBlessingIDs) then return nil end
            return upkeep(selectedBuff(settings.blessing,"kings","might"),"player",model)
        end
    elseif class=="WARRIOR" then
        return upkeep("shout","player",model)
    elseif class=="DRUID" and not combat then
        return upkeep("mark","player",model) or upkeep("thorns","player",model)
    end
end
local function formNeeded()
    if not isTank then
        local id,wanted
        if class=="WARRIOR" then id=profileKey=="fury" and 2458 or 2457; wanted=profileKey=="fury" and 19 or 17
        elseif class=="DRUID" and profileKey=="feral" then id=768;wanted=1 end
        local spell=id and byID[id];local form=read(GetShapeshiftFormID)
        if spell and form~=nil and form~=wanted then return spell.family end
        return nil
    end
    if class=="WARRIOR" and spells.stance then
        local form=read(GetShapeshiftFormID)
        if type(form)=="number" and form~=18 then return "stance" end
    elseif class=="DRUID" then
        local form=read(GetShapeshiftFormID)
        local bearSpell=spells.direBear and "direBear" or (spells.bear and "bear" or nil)
        if not bearSpell then return nil end
        if type(form)=="number" then
            if form~=5 and form~=8 then return bearSpell end
        elseif read(UnitPowerType,"player")~=1 then
            return bearSpell
        end
    end
end
local function dumpReady(family, model)
    local spell=spells[family]
    if not spell or queued(spell) or model.swingQueued then return false end
    -- A minimum reserve protects main attacks and mitigation; no assumed Rage income.
    if not model.power then return false end
    local reserve=settings.reserve
    if class=="DRUID" then reserve=settings.aoe and 50 or 35 end
    local amount=cost(spell) or 15
    return model.power>=reserve+amount and usable(spell,model)
end
local function interruptible(fn,flag)
    if type(fn)~="function" then return false end
    local ok,name,_,_,_,ends,_,a,b=pcall(fn,"target")
    ends=number(ends)
    local locked
    if flag==7 then locked=plain(a) else locked=plain(b) end
    return ok and plain(name)~=nil and locked==false and ends and ends>GetTime()*1000
end
local function interrupt(model)
    if model.time~=0 or model.interrupted or not catalog.interrupts[class] then return end
    if not interruptible(UnitCastingInfo,8) and not interruptible(UnitChannelInfo,7) then return end
    for _,id in ipairs(catalog.interrupts[class]) do
        local spell=catalog.Resolve(byIDWrap,id)
        if spell and usable(spell,model) and read(C_Spell.IsSpellInRange,spell.id,"target")==true then
            return {spell=spell,family=spell.family,baseID=id,interrupt=true,reason="Interrupt target cast"}
        end
    end
end
local manualSealIDs={1311649,20154,20375,21082,20164,20165,20166}
local paladinReserveFamilies={"holyShield","holyStrike","judgement"}
local function stationaryCheck() return survival and survival.Stationary() end
local function chooseSpell(family, reason, model, selfSpell)
    if usable(spells[family],model,selfSpell) then return entry(family,reason) end
end
local function rotation(model)
    local stop=interrupt(model)
    if stop then return stop end
    if not isTank and catalog then
        if not model.context then model.context=catalog.Context({cost=cost,class=class,key=profileKey,tank=false,byID=byID,targets=enemyCount,
            settings=settings,aura=aura,cooldown=cooldown,expectedCooldown=expectedCooldown,usable=usable,bleedAllowed=bleedAllowed,
            stationary=stationaryCheck}) end
        return catalog.Choose(model.context,model)
    end
    local result=setup(model,true)
    if result then return result end
    if class=="WARRIOR" and not settings.offgcd and not active("block") then
        local tanking=read(UnitThreatSituation,"player","target")==3
            or read(UnitIsUnit,"targettarget","player")==true
        if tanking then
            result=chooseSpell("block","Block incoming melee",model,true)
            if result then return result end
        end
    end
    local lostThreat=read(UnitThreatSituation,"player","target")
    if read(IsInGroup)==true and not anotherTankHasTarget() and not model.recovered and (lostThreat==0 or lostThreat==1) then
        local taunt=class=="WARRIOR" and "taunt" or class=="DRUID" and "growl"
        if taunt then
            result=chooseSpell(taunt,"Recover lost threat",model)
            if result then result.recoversThreat=true;return result end
        end
    end
    local rageLow=model.power and model.power<10 and model.time==0
    if class=="WARRIOR" or class=="DRUID" then
        if rageLow and settings.cooldowns then
            local hp=number(read(UnitHealth,"player"))
            local maximum=number(read(UnitHealthMax,"player"))
            if hp and maximum and maximum>0 and hp/maximum>=.8 then
                if class=="WARRIOR" then
                    result=chooseSpell("bloodrage","Generate Rage",model,true) or chooseSpell("recklessSwings","Generate Rage from swings",model,true)
                else
                    result=chooseSpell("enrage","Generate Rage",model,true)
                end
                if result then return result end
            end
        end
    end
    if class=="WARRIOR" then
        if settings.aoe then
            result=chooseSpell("thunder","Area threat",model)
            if result then return result end
        end
        if model.time==0 then
            result=chooseSpell("victoryRush","Use available Victory Rush",model)
            if result then return result end
        end
        result=chooseSpell("slam","Primary threat",model) or chooseSpell("revenge","Reactive threat",model)
        if result then return result end
        result=upkeep("demo","target",model)
        if result then return result end
        -- Sunder builds armor reduction before lower-priority damage fillers.
        local present,_,stacks=aura(spells.sunder,"target")
        if present==false then stacks=0 end
        stacks=model.sunder or stacks
        if stacks and stacks<5 then
            result=chooseSpell("sunder","Build armor reduction",model)
            if result then return result end
        end
        result=chooseSpell("thunder","Damage and attack-speed reduction",model)
        if result then return result end
        if bleedAllowed() then
            result=upkeep("rend","target",model)
            if result then return result end
        end
        -- Dumping is independent of Sunder and of the GCD.
        local dump=settings.aoe and spells.cleave and "cleave" or "heroic"
        if dumpReady(dump,model) then return entry(dump,"Spend surplus Rage") end
        return chooseSpell("sunder","Threat filler",model)
    elseif class=="PALADIN" then
        local seal=selectedSeal()
        local sealActive=seal and not due(seal,"player",30,model)
        if settings.seal=="manual" then
            for _,id in ipairs(manualSealIDs) do
                local learned=catalog.Resolve(byIDWrap,id)
                if learned and active(learned.family) then
                    seal=id==1311649 and "fury" or learned.family
                    sealActive=true
                    break
                end
            end
        end
        if seal=="fury" and anotherTankHasTarget() then sealActive=false end
        local recover=read(IsInGroup)==true and seal=="fury" and (lostThreat==0 or lostThreat==1)
        if recover and sealActive and model.time==0 and not model.recovered then
            result=chooseSpell("judgement","Recover threat with Fury",model) or chooseSpell("swiftJudgement","Recover threat with Swift Judgement",model)
            if result then result.recoversThreat=true;return result end
        end
        local consecration=spells.consecration
        local maximum=number(read(UnitPowerMax,"player"))
        local consecrationCost=consecration and cost(consecration)
        local manaAllows=true
        if model.power and maximum and consecrationCost then
            local needed=maximum*settings.mana/100
            for _,family in ipairs(paladinReserveFamilies) do
                if spells[family] then needed=math.max(needed,cost(spells[family]) or 0) end
            end
            manaAllows=model.power-consecrationCost>=needed
        end
        if manaAllows and settings.aoe then
            result=chooseSpell("consecration","Damage and area threat",model,true)
            if result then return result end
        end
        result=chooseSpell("holyShield","Block mitigation",model,true)
        if result then return result end
        if not settings.aoe and catalog.ValidHolyTarget(879) then
            result=chooseSpell("exorcism","Exorcism damage and threat",model)
            if result then return result end
        end
        if manaAllows and not settings.aoe then
            result=chooseSpell("consecration","Start ground damage while mana allows",model,true)
            if result then return result end
        end
        if sealActive then
            result=chooseSpell("judgement",seal=="fury" and "Threat and taunt (Fury)" or "Seal damage",model)
            if result then return result end
        end
        if settings.cooldowns and sealActive and (seal~="fury" or read(IsInGroup)==false) then
            result=chooseSpell("swiftJudgement","Additional Judgement from active seal",model)
            if result then return result end
        end
        result=chooseSpell("holyShock","Holy Shock damage and threat",model)
        if result then return result end
        local offTank=read(UnitIsUnit,"targettarget","player")==false and (lostThreat==0 or lostThreat==1)
        if offTank and survival.Stationary()==true then
            result=chooseSpell("hammerWrath","Execute while off-tanking",model)
            if not result and settings.aoe and catalog.ValidHolyTarget(2812) then
                result=chooseSpell("holyWrath","Off-tank area damage",model)
            end
            if result then return result end
        end
        if settings.aoe and catalog.ValidHolyTarget(879) then
            result=chooseSpell("exorcism","Exorcism damage and threat",model)
            if result then return result end
        end
        result=chooseSpell("holyStrike","Holy damage and threat",model)
        if result then return result end

    elseif class=="DRUID" then
        if settings.aoe then
            result=chooseSpell("swipe","Area damage and threat",model)
            if result then return result end
        end
        result=upkeep("faerie","target",model) or upkeep("roar","target",model)
        if result then return result end
        if bleedAllowed() then
            local present,expiration=aura(spells.lacerate,"target")
            local key=effectKey("lacerate","target")
            if not (key and model.effects[key]) and present and expiration and expiration>0 and expiration<GetTime()+3 then
                result=chooseSpell("lacerate","Refresh expiring bleed",model)
                if result then return result end
            end
        end
        result=chooseSpell("primalBite","Primary damage and threat",model)
        if result then return result end
        if dumpReady("maul",model) then return entry("maul","Spend surplus Rage") end
        if bleedAllowed() then
            result=chooseSpell("lacerate","Build bleed stacks and threat",model)
            if result then return result end
        end
        return chooseSpell("swipe","Damage filler",model)
    end
end

-- Simulate successive decisions using only readable costs and cooldowns.
-- Unreadable resource income and future reactive procs are never invented.
local channels={[15407]=3,[5143]=5,[12051]=8,[1949]=15,[10]=8,[5740]=8,[1120]=15,[689]=5}
local function advance(model, action)
    local spell,family=action.spell,action.family
    if sealFamilies[family] then model.seal=family end
    if action.utility then model.judgedUtility=action.utility end
    if action.interrupt then
        model.interrupted=true
        if action.baseID==8042 then model.shockUntil=model.time+6 end
    end
    if action.recoversThreat then model.recovered=true end
    if spell.item then return end
    if catalog then catalog.Advance(model,action) end
    local amount=cost(spell)
    if model.power and amount then model.power=math.max(0,model.power-amount) end
    if durations[family] then
        local unit=(family=="rend" or family=="demo" or family=="faerie" or family=="roar"
            or family=="lacerate") and "target" or "player"
        local key=effectKey(family,unit)
        if key then model.effects[key]=model.time+durations[family] end
    end
    if family=="sunder" then
        local _,_,current=aura(spells.sunder,"target")
        model.sunder=math.min(5,(model.sunder or current or 0)+1)
    end
    local cd=expectedCooldown(spell) or 0
    if cd<=0 and (family=="consecration" or family=="holyShield") then cd=baseCooldowns[family] end
    if family=="exorcism" and cd<=0 then cd=15 end
    if family=="swiftJudgement" and cd<=0 then cd=60 end
    model.cooldowns[spell.id]=model.time+cd
    if family=="revenge" or family=="victoryRush" then model.cooldowns[spell.id]=math.huge end
    if family=="heroic" or family=="cleave" or family=="maul" then
        model.swingQueued=true
    elseif family~="judgement" and family~="swiftJudgement" and family~="block" and
        not (action.interrupt and (action.baseID==1766 or action.baseID==2139 or action.baseID==6552
            or action.baseID==425609 or action.baseID==96231 or action.baseID==410176 or action.baseID==106839)) then
        local info=read(C_Spell and C_Spell.GetSpellInfo,spell.id)
        local castTime=info and number(info.castTime)
        model.time=model.time+math.max(1.5,(castTime or 0)/1000,channels[catalog.Base(spell.id)] or 0)
    end
end
local cdSnapshot={}
local function buildQueue(combat, firstAction, pullTarget)
    local model={time=0,power=number(read(UnitPower,"player")),cooldowns={},effects={}}
    local queue={}
    for k in pairs(cdSnapshot) do cdSnapshot[k]=nil end
    local snapshotted=false
    for i=1,3 do
        local action
        if i==1 and firstAction then action=firstAction
        elseif combat then action=rotation(model)
        else
            action=setup(model,false)
            if not action and i==1 and pullTarget and class=="PALADIN" and isTank
                and catalog.ValidHolyTarget(879) and usable(spells.exorcism,model) then
                action=entry("exorcism","Ranged pull on eligible target")
            end
        end
        if not action and combat then
            if not snapshotted then
                snapshotted=true
                for _,spell in pairs(spells) do
                    local rem=cooldown(spell)
                    if rem then cdSnapshot[spell.id]=rem end
                end
            end
            for attempt=1,12 do
                local nextTime
                for id,remaining in pairs(cdSnapshot) do
                    local readyAt=math.max(remaining,model.cooldowns[id] or 0)
                    if readyAt>model.time+.001 and readyAt<=30
                        and (not nextTime or readyAt<nextTime) then nextTime=readyAt end
                end
                if not nextTime then break end
                model.time=nextTime
                action=rotation(model)
                if action then break end
            end
        end
        if not action then break end
        if action.family=="exorcism" or action.baseID==879 then
            local _,_,uncertain=catalog.ValidHolyTarget(879)
            if uncertain then
                action.uncertainTarget=true
                action.reason="Dungeon preference for an unidentified enemy"
            end
        end
        action.delay=model.time
        queue[i]=action
        advance(model,action)
    end
    return queue
end

-- DBM countdown adapter. Production triggers require an explicit spell mapping.
local timers, registered = {}, {}
local timerStarts,lastTimer=0,"none"
local lastEnemyCast="none"
local castingSpellID
local function dbmCallback(event,id,...)
    id=plain(id)
    if type(id)~="string" and type(id)~="number" then return end
    if event=="DBM_TimerBegin" or event=="DBM_TimerStart" then
        local label,duration,_,kind,spellID=...
        label,duration,kind,spellID=plain(label),number(duration),plain(kind),plain(spellID)
        timerStarts=timerStarts+1
        lastTimer=string.format("%s | spell %s | duration %s",type(label)=="string" and label or "unknown",tostring(spellID or "unknown"),tostring(duration or "unknown"))
        survival.Log("DBM timer",lastTimer)
        if not settings or not settings.boss then return end
        local demo=settings.demo and type(label)=="string" and label:match("^%s*Tank Buster%s*$")
        local mapped=(type(spellID)=="number" or type(spellID)=="string") and settings.bossSpells[tonumber(spellID)]
        if duration and duration>0 and (demo or mapped) then
            timers[id]={finish=GetTime()+duration, kind=mapped or "any",demo=demo}
        end
    elseif event=="DBM_TimerStop" then timers[id]=nil
    elseif timers[id] then
        local timer=timers[id]
        if event=="DBM_TimerUpdate" then
            local spent,total=...
            spent,total=number(spent),number(total)
            if spent and total then
                timer.finish=GetTime()+total-spent
                if timer.paused then timer.paused=math.max(0,total-spent) end
            end
        elseif event=="DBM_TimerPause" and not timer.paused then
            timer.paused=math.max(0,timer.finish-GetTime())
            timer.pausedAt=GetTime()
        elseif event=="DBM_TimerResume" and timer.paused then
            timer.finish=GetTime()+timer.paused
            timer.paused=nil
            timer.pausedAt=nil
        end
    end
end
local function registerDBM()
    if not DBM or type(DBM.RegisterCallback)~="function" then return end
    for _,event in ipairs({"DBM_TimerBegin","DBM_TimerStart","DBM_TimerStop",
        "DBM_TimerUpdate","DBM_TimerPause","DBM_TimerResume"}) do
        if not registered[event] then
            local ok,result=pcall(DBM.RegisterCallback,DBM,event,dbmCallback)
            registered[event]=ok and plain(result)~=false
        end
    end
end
local defensiveRules={
    WARRIOR={{"lastStand",0.40},{"wall",0.25}},
    PALADIN={{"layHands",0.20},{"bulwark",0.40},{"protection",0.35}},
    DRUID={{"barkskin",0.50},{"regeneration",0.35}},
}
local defensiveDurations={lastStand=20,wall=10,protection=8,bulwark=12,layHands=1,barkskin=15,regeneration=10}
local function defensiveActive()
    for _,rule in ipairs(defensiveRules[class] or {}) do
        local spell=spells[rule[1]]
        if spell and (active(rule[1]) or
            (casts[spell.id] and GetTime()-casts[spell.id]<defensiveDurations[rule[1]])) then return true end
    end
end
local function previewDefensive()
    local protected=defensiveActive()
    for _,rule in ipairs(defensiveRules[class] or {}) do
        local allowed=rule[1]~="protection" or read(IsInGroup)==false
        local threshold=settings.thresholds[rule[1]] or rule[2]
        if allowed and (not protected or rule[1]=="layHands") and usable(spells[rule[1]],nil,true) then
            return entry(rule[1],rule[1]=="layHands" and "Emergency self heal" or "Low health"),threshold
        end
    end
end
local warriorPhysicalDefs={"block","wall","lastStand"}
local warriorMagicDefs={"wall","lastStand"}
local druidDefs={"barkskin"}
local paladinDefs={"bulwark"}
local function planned(timer)
    if not timer or defensiveActive() then return nil end
    if class=="DRUID" and timer.kind=="magic" then return nil end
    if timer.demo and class=="PALADIN" and usable(spells.protection,nil,true) then
        return entry("protection","DBM DEMO — incoming hit")
    end
    local defs=class=="WARRIOR" and (timer.kind=="physical" and warriorPhysicalDefs or warriorMagicDefs)
        or class=="DRUID" and druidDefs
        or paladinDefs
    for _,family in ipairs(defs) do
        if not active(family) and usable(spells[family],nil,true) then return entry(family,timer.demo and "DBM DEMO — incoming hit" or "Incoming mapped boss ability") end
    end
end

local function enemyCastDetails()
    if type(UnitCastingInfo)~="function" then return end
    local ok,name,_,_,_,finish,_,_,_,id=pcall(UnitCastingInfo,"target")
    if ok then return plain(name),number(finish),number(id) end
end
local enemyCastTimer={kind="any"}
local function enemyCastPlan()
    if read(UnitCanAttack,"player","target")~=true or read(UnitIsUnit,"targettarget","player")~=true then return end
    local name,finish,id=enemyCastDetails()
    if not finish then return end
    local left=finish/1000-GetTime()
    if left<=0 or left>2 then return end
    id=id or castingSpellID
    if not name and id then name=read(C_Spell and C_Spell.GetSpellName,id) end
    local kind=settings.bossSpells[id] or (name=="Mind Blast" and "magic")
    if kind then
        enemyCastTimer.kind=kind
        local action=planned(enemyCastTimer)
        if action then action.reason="Incoming target cast: "..(name or tostring(id));return action end
    end
end
local function incoming(combat)
    if not settings.boss then return end
    local now,best,chosen,bestID=GetTime()
    for id,timer in pairs(timers) do
        local left=timer.finish-now
        if timer.paused then
            if timer.pausedAt and now-timer.pausedAt>300 then timers[id]=nil end
        else
            if left < -1 then timers[id]=nil
            elseif left>=0 and left<=2 and (combat or timer.demo) then
                local action=planned(timer)
                if action and (not best or timer.finish<best or
                    (timer.finish==best and tostring(id)<bestID)) then
                    best,chosen,bestID=timer.finish,action,tostring(id)
                end
            end
        end
    end
    return chosen or (combat and enemyCastPlan() or nil)
end
local soloHeals={PALADIN={"flashLight","holyLight"},SHAMAN={"lesserWave","healingWave"},
    PRIEST={"flashHeal","lesserHeal"},DRUID={"healingTouch"}}
local potionEntry={spell=nil,family="potion",reason="Emergency healing potion"}
local function visitHealthActions(add)
    if usable(spells.layHands,nil,true) then
        if add(entry("layHands","Emergency self heal"),settings.thresholds.layHands or .20) then return end
    end
    if settings.potions then
        local potion=survival.Potion()
        if potion then
            potionEntry.spell=potion
            if add(potionEntry,settings.thresholds.potion or .30) then return end
        end
    end
    local guardID=catalog.personalGuard[class]
    if guardID and (class=="PRIEST" or read(UnitIsUnit,"targettarget","player")==true) then
        local guard=catalog.Resolve(byIDWrap,guardID)
        if guard and usable(guard,nil,true) and not active(guard.family)
            and add(entry(guard.family,"Low health: personal defensive"),settings.thresholds[guard.family] or .35) then return end
    end
    if not defensiveActive() then
        local rules=defensiveRules[class]
        if rules then
            for _,rule in ipairs(rules) do
                local family=rule[1]
                if family~="layHands" and (family~="protection" or read(IsInGroup)==false) and usable(spells[family],nil,true) then
                    if add(entry(family,"Low health"),settings.thresholds[family] or rule[2]) then return end
                end
            end
        end
    end
    if settings.selfheal and read(IsInGroup)==false and survival.Stationary()==true
        and (class~="DRUID" or (not isTank and profileKey~="feral" and not read(GetShapeshiftFormID)))
        and (class~="PRIEST" or not active("spell15473")) and type(UnitCastingInfo)=="function" then
        local ok,cast=pcall(UnitCastingInfo,"player")
        if ok and not (issecretvalue and issecretvalue(cast)) and cast==nil then
            local heals=soloHeals[class]
            if heals then
                for _,family in ipairs(heals) do
                    if usable(spells[family],nil,true) then
                        local action=entry(family,"Solo heal")
                        action.selfHeal=true
                        add(action,settings.thresholds.selfheal or .45)
                        break
                    end
                end
            end
        end
    end
end
local function isSpellIDReady(id)
    local spell=byID[id]
    if spell and usable(spell,nil,true) then return true end
    for _,s in pairs(spells) do
        if s.id==id and usable(s,nil,true) then return true end
    end
end
local chosenHealthAction
local function evalHealthAction(action,threshold)
    if survival.Below(threshold) then chosenHealthAction=action; return true end
end
local function survivalAction(combat)
    if not combat or not survival then return nil end
    if settings.breaks then
        local chosen,kind=survival.Breaker(isSpellIDReady)
        if chosen then
            for family,spell in pairs(spells) do
                if spell.id==chosen then return entry(family,"Break "..kind),true end
            end
        end
    end
    if not settings.health then return nil end
    if survival.Below(.5)==nil then return end
    chosenHealthAction=nil
    visitHealthActions(evalHealthAction)
    local chosen=chosenHealthAction
    chosenHealthAction=nil
    return chosen,chosen~=nil
end

local frame=CreateFrame("Frame",nil,UIParent)
frame:SetSize(350,124)
frame:SetPoint("CENTER",UIParent,"CENTER",0,-145)
frame:SetFrameStrata("MEDIUM")
frame:SetClampedToScreen(true)
frame:SetMovable(true)
frame:RegisterForDrag("LeftButton")
frame:SetScript("OnDragStart",function(self) self:StartMoving() end)
frame:SetScript("OnDragStop",function(self)
    self:StopMovingOrSizing()
    local point,_,relativePoint,x,y=self:GetPoint()
    settings.position={point,relativePoint,x,y}
end)
local barButtons={"ActionButton","MultiBarBottomLeftButton","MultiBarBottomRightButton","MultiBarRightButton",
    "MultiBarLeftButton","MultiBar5Button","MultiBar6Button","MultiBar7Button"}
local bindingEvents={UPDATE_BINDINGS=true,ACTIONBAR_SLOT_CHANGED=true,ACTIONBAR_PAGE_CHANGED=true,
    UPDATE_BONUS_ACTIONBAR=true,UPDATE_OVERRIDE_ACTIONBAR=true,UPDATE_VEHICLE_ACTIONBAR=true,
    PLAYER_ENTERING_WORLD=true,UPDATE_SHAPESHIFT_FORM=true,UPDATE_MACROS=true,PLAYER_REGEN_ENABLED=true}
local spellKeys,baseSpellKeys,itemKeys
local function formatKey(key)
    return key:gsub("SHIFT%-","S-"):gsub("CTRL%-","C-"):gsub("ALT%-","A-")
        :gsub("MOUSEWHEELDOWN","MWD"):gsub("MOUSEWHEELUP","MWU")
        :gsub("NUMPAD","N"):gsub("SPACE","Spc"):gsub("BUTTON","M")
end
local function recordSlotKey(slot,key)
    if not (slot and type(key)=="string" and key~="") then return end
    local kind,id=read(GetActionInfo,slot)
    if kind=="macro" and type(id)=="number" then
        id=read(GetMacroSpell,id)
        kind="spell"
    end
    if type(id)~="number" then return end
    local text=formatKey(key)
    if kind=="item" then
        if not itemKeys[id] then itemKeys[id]=text end
    elseif kind=="spell" then
        if not spellKeys[id] then spellKeys[id]=text end
        local base=catalog and catalog.Base and catalog.Base(id) or id
        if not baseSpellKeys[base] then baseSpellKeys[base]=text end
    end
end
local function scanAddonBar(prefix,maxButtons)
    if not _G[prefix.."1"] then return end
    for i=1,maxButtons do
        local button=_G[prefix..i]
        if button then
            local slot=number(button.action) or number(button._state_action)
            local cmd=button.bindName or (type(button.config)=="table" and plain(button.config.keyBoundTarget)) or ("CLICK "..prefix..i..":LeftButton")
            local key=slot and type(cmd)=="string" and read(GetBindingKey,cmd)
            if type(key)=="string" then recordSlotKey(slot,key) end
        end
    end
end
local function bindingFor(spell)
    if not spell then return "" end
    if not spellKeys then
        spellKeys,baseSpellKeys,itemKeys={},{},{}
        for bar,prefix in ipairs(barButtons) do
            local command=bar==1 and "ACTIONBUTTON" or "MULTIACTIONBAR"..(bar-1).."BUTTON"
            for index=1,12 do
                local button=_G[prefix..index]
                local slot=button and number(button.action)
                local key=slot and read(GetBindingKey,command..index)
                if type(key)=="string" and read(GetBindingAction,key,true)==command..index then
                    recordSlotKey(slot,key)
                end
            end
        end
        if _G.ElvUI_Bar1Button1 then
            for bar=1,6 do scanAddonBar("ElvUI_Bar"..bar.."Button",12) end
        end
        scanAddonBar("BT4Button",120)
        scanAddonBar("DominosActionButton",120)
    end
    if spell.item then return itemKeys[spell.id] or "" end
    local direct=spellKeys[spell.id]
    if direct then return direct end
    local base=catalog and catalog.Base and catalog.Base(spell.id) or spell.id
    return baseSpellKeys[base] or ""
end
local function keyOverlay(holder)
    local text=holder:CreateFontString(nil,"OVERLAY","NumberFontNormal")
    text:SetPoint("TOPRIGHT",holder,"TOPRIGHT",-2,-2)
    text:SetTextColor(1,1,1)
    text:SetShadowColor(0,0,0,1)
    text:SetShadowOffset(1,-1)
    return text
end
local slots={}
for i=1,3 do
    local holder=CreateFrame("Frame",nil,frame)
    holder:SetSize(i==1 and 60 or 48,i==1 and 60 or 48)
    holder:SetPoint("TOPLEFT",frame,"TOPLEFT",(i-1)*95,0)
    local icon=holder:CreateTexture(nil,"ARTWORK")
    icon:SetAllPoints(holder)
    icon:SetTexCoord(.08,.92,.08,.92)
    local label=holder:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
    label:SetPoint("TOP",holder,"BOTTOM",0,-4)
    label:SetWidth(90)
    label:SetHeight(44)
    label:SetJustifyV("TOP")
    slots[i]={holder=holder,icon=icon,label=label,key=keyOverlay(holder)}
end
local function makeHealthSlot()
    local holder=CreateFrame("Frame",nil,frame)
    holder:SetAllPoints(slots[1].holder)
    local icon=holder:CreateTexture(nil,"OVERLAY")
    icon:SetAllPoints(holder)
    icon:SetTexCoord(.08,.92,.08,.92)
    local label=holder:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
    label:SetPoint("TOP",holder,"BOTTOM",0,-4)
    label:SetWidth(90)
    label:SetHeight(44)
    label:SetJustifyV("TOP")
    return {holder=holder,icon=icon,label=label,key=keyOverlay(holder)}
end
local healthSlots={makeHealthSlot()}
local emergency=healthSlots[1].holder
local emergencyIcon,emergencyLabel,emergencyKey=healthSlots[1].icon,healthSlots[1].label,healthSlots[1].key
local offGCDHolder=CreateFrame("Frame",nil,frame)
offGCDHolder:SetSize(44,44)
offGCDHolder:SetPoint("TOPRIGHT",slots[1].holder,"TOPLEFT",-12,0)
local offGCDIcon=offGCDHolder:CreateTexture(nil,"ARTWORK")
offGCDIcon:SetAllPoints(offGCDHolder)
offGCDIcon:SetTexCoord(.08,.92,.08,.92)
local offGCDLabel=offGCDHolder:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
offGCDLabel:SetPoint("TOP",offGCDHolder,"BOTTOM",0,-4)
offGCDLabel:SetWidth(76)
offGCDLabel:SetHeight(32)
offGCDLabel:SetJustifyV("TOP")
local offGCDHeading=offGCDHolder:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
offGCDHeading:SetPoint("BOTTOMLEFT",offGCDHolder,"TOPLEFT",0,7)
offGCDHeading:SetText("OFF-GCD")
local offGCDSlot={holder=offGCDHolder,icon=offGCDIcon,label=offGCDLabel,key=keyOverlay(offGCDHolder),heading=offGCDHeading}
offGCDHolder:Hide()
NS.OffGCDSlot=offGCDSlot
-- Category border + cooldown sweep on NOW (created after healthSlots & offGCDSlot so core indices stay fixed).
local nowBorders={}
local function makeEdge(point1,point2,w,h)
    local t=slots[1].holder:CreateTexture(nil,"OVERLAY")
    t:SetColorTexture(.35,.35,.4,.65)
    t:SetPoint(point1,slots[1].holder,point1,0,0)
    t:SetPoint(point2,slots[1].holder,point2,0,0)
    if w then t:SetWidth(w) end
    if h then t:SetHeight(h) end
    return t
end
nowBorders[1]=makeEdge("TOPLEFT","TOPRIGHT",nil,2)
nowBorders[2]=makeEdge("BOTTOMLEFT","BOTTOMRIGHT",nil,2)
nowBorders[3]=makeEdge("TOPLEFT","BOTTOMLEFT",2,nil)
nowBorders[4]=makeEdge("TOPRIGHT","BOTTOMRIGHT",2,nil)
local lastBorderCategory
local borderColors={
    survival={1,.2,.2,1},
    interrupt={.2,.85,1,1},
    burst={1,.82,.15,1},
    range={.95,.35,.2,.9},
    normal={.35,.35,.4,.65},
}
local function setNowBorder(category)
    if lastBorderCategory==category then return end
    lastBorderCategory=category
    local c=borderColors[category] or borderColors.normal
    for i=1,4 do nowBorders[i]:SetColorTexture(c[1],c[2],c[3],c[4]) end
end
NS.NowBorderCategory=function() return lastBorderCategory end
local nowCooldown
do
    local ok,cdFrame=pcall(CreateFrame,"Cooldown",nil,slots[1].holder,"CooldownFrameTemplate")
    if ok and cdFrame then
        cdFrame:SetAllPoints(slots[1].holder)
        if cdFrame.SetDrawEdge then cdFrame:SetDrawEdge(false) end
        nowCooldown=cdFrame
    end
end
local function updateNowCooldown(action)
    if not nowCooldown or not nowCooldown.SetCooldown then return end
    if not action or not action.spell or action.spell.item or action.outOfRange then
        if nowCooldown.Clear then pcall(nowCooldown.Clear,nowCooldown) else pcall(nowCooldown.SetCooldown,nowCooldown,0,0) end
        return
    end
    local cd=read(C_Spell and C_Spell.GetSpellCooldown,action.spell.id)
    local start,duration=cd and number(cd.startTime),cd and number(cd.duration)
    if not (start and duration and duration>0) then
        local gcd=read(C_Spell and C_Spell.GetSpellCooldown,61304)
        start,duration=gcd and number(gcd.startTime),gcd and number(gcd.duration)
    end
    if start and duration and duration>0 then
        pcall(nowCooldown.SetCooldown,nowCooldown,start,duration)
    elseif nowCooldown.Clear then
        pcall(nowCooldown.Clear,nowCooldown)
    else
        pcall(nowCooldown.SetCooldown,nowCooldown,0,0)
    end
end
local meleeRangeProbes={
    WARRIOR={"slam","revenge","sunder","thunder","spell23881","spell12294","spell1680"},
    PALADIN={"holyStrike","judgement","exorcism"},
    DRUID={"primalBite","lacerate","swipe","spell5221","spell1082"},
    ROGUE={"spell399956","spell16511","spell1752","spell53"},
    SHAMAN={"spell17364","spell8050","spell8042"},
    HUNTER={"spell2973","spell3044","spell19434"},
}
local function outOfRangeFallback()
    local list=meleeRangeProbes[class]
    if not list then return nil end
    for _,family in ipairs(list) do
        local spell=spells[family]
        if spell and read(C_Spell and C_Spell.IsSpellInRange,spell.id,"target")==false
            and read(C_Spell and C_Spell.IsSpellUsable,spell.id)==true then
            local rem=cooldown(spell)
            if rem and rem<=0 then
                return {spell=spell,family=family,outOfRange=true,reason="Move into range for "..spell.name}
            end
        end
    end
end
local offGCDModel={time=0,power=nil,cooldowns={},effects={}}
local function offGCDAction(combat,target,urgent,queue)
    if not (isTank and settings.offgcd and combat and target and not urgent) then return nil end
    local nowFamily=queue[1] and queue[1].family
    offGCDModel.power=number(read(UnitPower,"player"))
    offGCDModel.swingQueued=false
    if class=="WARRIOR" then
        if not active("block") and nowFamily~="block" then
            local tanking=read(UnitThreatSituation,"player","target")==3
                or read(UnitIsUnit,"targettarget","player")==true
            if tanking and usable(spells.block,offGCDModel,true) then
                return entry("block","Block incoming melee (off-GCD)")
            end
        end
        local dump=settings.aoe and spells.cleave and "cleave" or "heroic"
        if nowFamily~=dump and dumpReady(dump,offGCDModel) then
            return entry(dump,"Spend surplus Rage (off-GCD)")
        end
    elseif class=="DRUID" then
        if nowFamily~="maul" and dumpReady("maul",offGCDModel) then
            return entry("maul","Spend surplus Rage (off-GCD)")
        end
    elseif class=="PALADIN" then
        if nowFamily and nowFamily~="judgement" and nowFamily~="swiftJudgement" and not sealFamilies[nowFamily] then
            local seal=selectedSeal()
            local sealActive=seal and not due(seal,"player",30,offGCDModel)
            if settings.seal=="manual" then
                for _,id in ipairs(manualSealIDs) do
                    local learned=catalog.Resolve(byIDWrap,id)
                    if learned and active(learned.family) then seal=id==1311649 and "fury" or learned.family; sealActive=true; break end
                end
            end
            if seal=="fury" and anotherTankHasTarget() then sealActive=false end
            if sealActive and usable(spells.judgement,offGCDModel) then
                return entry("judgement","Judgement (off-GCD)")
            end
        end
    end
end
local title=frame:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
title:SetPoint("BOTTOMLEFT",frame,"TOPLEFT",0,30)
local reason=frame:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
reason:SetPoint("TOPLEFT",frame,"BOTTOMLEFT",0,-2)
reason:SetWidth(280)
reason:SetHeight(36)
reason:SetJustifyH("LEFT")
reason:SetJustifyV("TOP")
local controlHint=frame:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
controlHint:SetPoint("BOTTOMLEFT",title,"TOPLEFT",0,3)
local controlProbe={id=0}
local function controlReady(id) controlProbe.id=id; return usable(controlProbe) end
local headers={}
for i,slot in ipairs(slots) do
    local heading=slot.holder:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
    heading:SetPoint("BOTTOMLEFT",slot.holder,"TOPLEFT",0,7)
    heading:SetText(({"NOW","NEXT","THEN"})[i]);headers[i]=heading
end
local dispelHeading=frame:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
dispelHeading:SetPoint("BOTTOMLEFT",frame,"TOPLEFT",290,7);dispelHeading:SetText("DISPEL")
local moveHint=frame:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
moveHint:SetPoint("TOPLEFT",frame,"BOTTOMLEFT",0,-44)
moveHint:SetText("Drag to move. Lock in /rpilot options.")
-- Visit actions in the same priority order as the readable-health path.
-- A higher priority action owns its full interval, including overlaps.
local bandCache={}
local function clearBandCache()
    for k in pairs(bandCache) do bandCache[k]=nil end
end
local function healthCurve(lower,upper)
    local key=lower.."/"..(upper or "normal")
    if bandCache[key] then return bandCache[key] end
    local curve=C_CurveUtil.CreateColorCurve()
    curve:SetType(Enum.LuaCurveType.Step)
    if lower>0 then curve:AddPoint(0,CreateColor(1,1,1,0)) end
    curve:AddPoint(lower,CreateColor(1,1,1,1))
    if upper then curve:AddPoint(upper,CreateColor(1,1,1,0)) end
    bandCache[key]=curve
    return curve
end
local bandUsed,bandLower=0,0
local function paintBandItem(action,upper)
    if not action or upper<=bandLower then return end
    bandUsed=bandUsed+1
    local slot=healthSlots[bandUsed] or makeHealthSlot()
    healthSlots[bandUsed]=slot
    local color=UnitHealthPercent("player",true,healthCurve(bandLower,upper))
    slot.key:SetText(bindingFor(action.spell))
    slot.icon:SetTexture(action.spell.icon)
    slot.label:SetText(action.spell.name..((action.family=="layHands" or action.selfHeal) and " (self)" or ""))
    slot.label:SetShown(settings.showNames)
    slot.holder:SetAlpha(select(4,color:GetRGBA()))
    slot.holder:Show()
    bandLower=upper
end
local function paintHealthBands()
    if not (Enum and Enum.LuaCurveType and Enum.LuaCurveType.Step~=nil and C_CurveUtil and
        C_CurveUtil.CreateColorCurve and CreateColor and UnitHealthPercent) then return false end
    bandUsed,bandLower=0,0
    visitHealthActions(paintBandItem)
    if bandUsed>0 then
        local color=UnitHealthPercent("player",true,healthCurve(bandLower))
        slots[1].holder:SetAlpha(select(4,color:GetRGBA()))
    end
    return true
end
local unlocked,preview=false,false
local lastQueue={}
local idle=false
local nextAuraSnapshot=0
local SettingsAPI
local function update()
    if not settings then init() end
    if needsScan and not InCombatLockdown() then
        scan(); needsScan=false; registerDBM()
        if options and options.Register and SettingsAPI then options.Register(SettingsAPI) end
    end
    if not profile then frame:Hide(); return end
    local combat=InCombatLockdown()
    local target=read(UnitCanAttack,"player","target")==true
        and read(UnitIsDeadOrGhost,"target")~=true
    local targetMode=settings.targetMode
    if targetMode=="auto" and not (combat or target) then targetMode="single" end
    enemyCount=targets and targets.Update(targetMode) or (settings.aoe and 4 or 1)
    if targets then
        local aoeNow=enemyCount>=2
        if settings.aoe~=aoeNow then settings.aoe=aoeNow end
    end
    if survival then survival.Log('targets',tostring(enemyCount)..' | '..(targets and targets.source or 'manual')) end
    unlocked=not settings.locked
    frame:EnableMouse(unlocked)
    local size=tonumber(settings.scale) or 1
    frame:SetScale(math.max(.6,math.min(1.6,size)))
    moveHint:SetShown(unlocked)
    title:SetShown(settings.showTitle)
    reason:SetShown(settings.showReason)
    for _,slot in ipairs(slots) do slot.label:SetShown(settings.showNames) end
    emergencyLabel:SetShown(settings.showNames)
    offGCDSlot.label:SetShown(settings.showNames)
    dispelHeading:SetShown(settings.dispelcue and (spells.purify~=nil or spells.cleanse~=nil))
    idle=not (combat or target or preview or unlocked or settings.demo)
    catalog.ExpireEffects()
    if survival then
        survival.ProbeAuraAccess()
        survival.Stationary()
        if not combat then survival.CreateDispelCue(frame,spells.cleanse or spells.purify,spells.cleanse~=nil) end
    end
    if not combat and (not idle or GetTime()>=nextAuraSnapshot) then
        nextAuraSnapshot=GetTime()+1
        for _,spell in pairs(spells) do aura(spell,"player") end
    end
    if class=="PALADIN" and target then catalog.ObserveHolyTarget() end
    if read(UnitIsDeadOrGhost,"player")==true then offGCDSlot.holder:Hide(); frame:Hide(); return end
    local control=settings.controlHints and target and catalog.ControlHint(class,bookEntries,controlReady)
    controlHint:SetText(control or "")
    local form=formNeeded()
    local plan=not form and incoming(combat)
    local urgent=survivalAction(combat)
    if survival then
        local dispel=spells.cleanse or spells.purify
        survival.ShowDispelCue(settings.dispelcue and combat and not urgent and usable(dispel,nil,true))
    end
    local queue=buildQueue(combat and target,urgent or plan,not combat and target)
    if combat and not target and not plan and not urgent then queue={} end
    if form and spells[form] and not urgent and (combat or not queue[1]) then
        local change=entry(form,"Required stance / form")
        if combat and target and class=="WARRIOR" and read(UnitPowerType,"player")==1 then
            queue=buildQueue(true,change,false)
            for i=2,#queue do
                if queue[i].family==form or (cost(queue[i].spell) or 1)>0 then
                    for j=#queue,i,-1 do queue[j]=nil end
                    break
                end
            end
        else queue={change} end
    end
    if not queue[1] and combat and target and not urgent and not plan and not form then
        local oor=outOfRangeFallback()
        if oor then queue={oor} end
    end
    lastQueue=queue
    if not queue[1] and combat and target then
        lastReason="Pool resources / wait for a readable usable ability"
    elseif queue[1] then lastReason=queue[1].reason
    else lastReason="Ready to pull" end
    for i,slot in ipairs(slots) do
        local action=queue[i]
        slot.key:SetText(bindingFor(action and action.spell))
        slot.icon:SetTexture(action and action.spell.icon or 132337)
        local label=action and action.spell.name or (i==1 and "Wait" or "")
        if action and action.outOfRange then label=label.."\n(range)" end
        if action and action.uncertainTarget then label=label.."?" end
        if action and (action.selfHeal or action.family=="layHands" or action.family=="holyLight" or action.family=="flashLight") then label=label.." (self)" end
        if action and action.delay and action.delay>.05 then
            label=label..string.format("\n~%.1fs",action.delay)
        end
        slot.label:SetText(label)
        slot.holder:SetAlpha(i==1 and 1 or (action and .75 or .25))
        if i==1 then
            if action and action.outOfRange then
                slot.icon:SetVertexColor(1,.35,.35)
                if slot.icon.SetDesaturated then slot.icon:SetDesaturated(false) end
            elseif action and action.delay and action.delay>.05 then
                slot.icon:SetVertexColor(.72,.72,.72)
                if slot.icon.SetDesaturated then slot.icon:SetDesaturated(true) end
            else
                slot.icon:SetVertexColor(1,1,1)
                if slot.icon.SetDesaturated then slot.icon:SetDesaturated(false) end
            end
        end
    end
    local first=queue[1]
    local firstBase=first and first.spell and not first.spell.item and catalog.Base(first.spell.id)
    local borderCat="normal"
    if urgent or plan or preview then borderCat="survival"
    elseif first and first.interrupt then borderCat="interrupt"
    elseif first and first.outOfRange then borderCat="range"
    elseif first and (first.procOverlay or first.family=="revenge" or first.family=="victoryRush" or (firstBase and catalog.burst[firstBase])) then borderCat="burst" end
    setNowBorder(borderCat)
    updateNowCooldown(first)
    local offAction=not form and offGCDAction(combat,target,urgent,queue)
    if offAction then
        offGCDSlot.key:SetText(bindingFor(offAction.spell))
        offGCDSlot.icon:SetTexture(offAction.spell.icon)
        offGCDSlot.label:SetText(offAction.spell.name)
        offGCDSlot.holder:Show()
    else
        offGCDSlot.holder:Hide()
    end
    for _,slot in ipairs(healthSlots) do slot.holder:Hide() end
    if preview then
        local action=previewDefensive()
        if action then
            emergencyKey:SetText(bindingFor(action.spell))
            emergencyIcon:SetTexture(action.spell.icon)
            emergencyLabel:SetText(action.spell.name..(action.family=="layHands" and " (self)" or ""))
            emergency:SetAlpha(1); emergency:Show(); slots[1].holder:SetAlpha(0)
        end
    elseif combat and not urgent and settings.health and survival.Below(.5)==nil then
        local ok,painted=pcall(paintHealthBands)
        if not ok or not painted then
            for _,slot in ipairs(healthSlots) do slot.holder:Hide() end
            slots[1].holder:SetAlpha(1)
            survival.healthStatus="visual fallback unavailable"
        end
    end
    if survival then
        survival.Log('health source',survival.healthStatus or 'not evaluated')
        survival.Log('movement source',survival.movementStatus or 'unknown')
        survival.Log('next action',queue[1] and queue[1].spell.name or 'Wait')
    end
    local looseCount=(isTank and combat and targets and targets.loose) or 0
    if survival and looseCount>0 then survival.Log('loose mobs',tostring(looseCount)) end
    local looseSuffix=looseCount>0 and (" |cffff5555· "..looseCount.." LOOSE|r") or ""
    local cdSuffix=settings.cooldownMode=="boss" and " · CD:Boss" or settings.cooldownMode=="off" and " · CD:Off" or ""
    title:SetText(profile.label..(settings.aoe and " · AoE" or " · Single").." ("..enemyCount..")"..cdSuffix..looseSuffix.." · Now / Forecast")
    reason:SetText(lastReason)
    if urgent then reason:SetText(lastReason.."; forecast assumes this action succeeds") end
    if settings.visibility=="combat" and not combat and not unlocked and not preview then frame:Hide()
    elseif settings.visibility=="always" or combat and target or queue[1] or unlocked or preview or plan then frame:Show() else frame:Hide() end
end

-- Small interface between settings controls and the recommendation engine.
SettingsAPI={
    get=function(key)
        if not settings then init() end
        if key=="scalePercent" then return math.floor((settings.scale or 1)*100+.5) end
        if key=="potionPercent" then return math.floor((settings.thresholds.potion or .30)*100+.5) end
        if key=="selfhealPercent" then return math.floor((settings.thresholds.selfheal or .45)*100+.5) end
        if key=="profile" then return ProtPilotCharacterDB and ProtPilotCharacterDB.profile or "auto" end
        if key=="exorcismDungeon" then return (catalog.ExorcismDungeonSetting()) end
        return settings[key]
    end,
    set=function(key,value)
        if not settings then init() end
        if key=="scalePercent" then settings.scale=math.max(.6,math.min(1.6,value/100))
        elseif key=="potionPercent" then settings.thresholds.potion=math.max(.05,math.min(.95,value/100)); clearBandCache()
        elseif key=="selfhealPercent" then settings.thresholds.selfheal=math.max(.05,math.min(.95,value/100)); clearBandCache()
        elseif key=="exorcismDungeon" then say(catalog.SetExorcismDungeon(value))
        elseif key=="cooldownMode" then
            settings.cooldownMode=(value=="boss" or value=="off") and value or "all"
            settings.cooldowns=settings.cooldownMode~="off"
        elseif key=="cooldowns" then
            settings.cooldowns=value==true
            settings.cooldownMode=settings.cooldowns and "all" or "off"
        elseif key=="profile" then
            if not ProtPilotCharacterDB then ProtPilotCharacterDB={} end
            ProtPilotCharacterDB.profile=value;needsScan=true
        else settings[key]=value end
        update()
    end,
    exorcismDungeonAvailable=function()
        local _,available=catalog.ExorcismDungeonSetting()
        return available
    end,
    profileChoices=function() return catalog and catalog.Choices(class) or {{"auto","Automatic"}} end,
    resetDisplay=function()
        settings.position=nil;settings.scale=1
        frame:ClearAllPoints();frame:SetPoint("CENTER",UIParent,"CENTER",0,-145);update()
    end,
    report=function() SlashCmdList.PROTPILOTOFFENSE("report") end,
}
NS.SettingsAPI=SettingsAPI
NS.TargetEffectCount=function()
    local n=0
    for _ in pairs(targetEffects) do n=n+1 end
    return n
end
NS.TimerCount=function()
    local n=0
    for _ in pairs(timers) do n=n+1 end
    return n
end
local function recordCast(id,guid)
    local now=GetTime()
    casts[id]=now
    local onTarget=catalog.RecordCast(id,guid)~=false
    playerAuraCache[id]=nil
    local appliedSeal=sealRanks[id]
    if appliedSeal then
        lastSeal,sealCastAt,sealConfirmed=appliedSeal,now,false
        for family in pairs(sealFamilies) do
            effects[family]=nil
            if spells[family] then playerAuraCache[spells[family].id]=nil end
        end
        effects[appliedSeal]=now
    end
    for family,spell in pairs(spells) do
        if spell.id==id then
            if family=="judgement" and (lastSeal=="justice" or lastSeal=="crusader") and effects[lastSeal] and now-effects[lastSeal]<30 then
                judgedUtility={family=lastSeal,cast=now,expires=now+(lastSeal=="justice" and 10 or 40)}
                local targetGUID=read(UnitGUID,"target")
                if targetGUID then judgedTargets[targetGUID]=judgedUtility end
            end
            local targetEffect=family=="rend" or family=="demo" or family=="roar" or family=="faerie" or family=="lacerate"
            local key=(not targetEffect or onTarget) and effectKey(family,targetEffect and "target" or "player")
            if key then
                if targetEffect then targetEffects[key]=now else effects[key]=now end
            end
            local cd=cooldown(spell)
            if cd and cd>1.5 then observedCooldowns[id]=cd end
        end
    end
end
local selectedTargetFamilies={"rend","demo","roar","faerie","lacerate","sunder"}
local unitEvents={UNIT_AURA=true,UNIT_SPELLCAST_START=true,UNIT_SPELLCAST_STOP=true,
    UNIT_SPELLCAST_FAILED=true,UNIT_SPELLCAST_INTERRUPTED=true,UNIT_SPELLCAST_SENT=true,UNIT_SPELLCAST_SUCCEEDED=true}
local exorcismSentAt,exorcismFailAt=0,0
local driver=CreateFrame("Frame")
for _,event in ipairs({"ADDON_LOADED","PLAYER_ENTERING_WORLD","ZONE_CHANGED_NEW_AREA","SPELLS_CHANGED",
    "PLAYER_REGEN_DISABLED","PLAYER_REGEN_ENABLED","TRAIT_CONFIG_UPDATED","PLAYER_TALENT_UPDATE",
    "NAME_PLATE_UNIT_ADDED","NAME_PLATE_UNIT_REMOVED","PLAYER_STARTED_MOVING","PLAYER_STOPPED_MOVING",
    "LOSS_OF_CONTROL_ADDED","LOSS_OF_CONTROL_UPDATE","BAG_UPDATE_DELAYED","CHAT_MSG_MONSTER_EMOTE",
    "PLAYER_TARGET_CHANGED","UPDATE_SHAPESHIFT_FORM","UI_ERROR_MESSAGE"}) do
    pcall(driver.RegisterEvent,driver,event)
end
for event in pairs(unitEvents) do
    if type(driver.RegisterUnitEvent)=="function" then
        pcall(driver.RegisterUnitEvent,driver,event,"player","target")
    else
        pcall(driver.RegisterEvent,driver,event)
    end
end
for event in pairs(bindingEvents) do pcall(driver.RegisterEvent,driver,event) end
driver:SetScript("OnEvent",function(_,event,unit,castArg,id,sentID,...)
    if event=="ADDON_LOADED" then
        if plain(unit)==(addonName or "ProtPilotOffense") then init() end
        return
    end
    unit=plain(unit)
    if unitEvents[event] and unit~="player" and unit~="target" then return end
    if idle and (event=="NAME_PLATE_UNIT_ADDED" or event=="NAME_PLATE_UNIT_REMOVED") then return end
    if not settings then init() end
    if event=="PLAYER_ENTERING_WORLD" or event=="ZONE_CHANGED_NEW_AREA" then
        catalog.RefreshExorcismDungeon()
        if options and options.Refresh then options.Refresh() end
    end
    if event=="PLAYER_ENTERING_WORLD" or (event=="UNIT_AURA" and unit=="player" and read(UnitIsDeadOrGhost,"player")==true) then
        lastSeal,sealCastAt,sealConfirmed=nil,nil,nil
        for family in pairs(sealFamilies) do effects[family]=nil end
    end
    if event=="PLAYER_TARGET_CHANGED" or event=="PLAYER_ENTERING_WORLD" then
        castingSpellID=nil
        exorcismSentAt,exorcismFailAt=0,0
    end
    if unit=="target" then
        if event=="UNIT_SPELLCAST_START" then
            local name,_,castID=enemyCastDetails()
            castingSpellID=number(id) or castID
            if not name and castingSpellID then name=read(C_Spell and C_Spell.GetSpellName,castingSpellID) end
            lastEnemyCast=(name or "unavailable").." | spell "..tostring(castingSpellID or "unavailable")
            survival.Log("Enemy cast",lastEnemyCast)
        elseif event=="UNIT_SPELLCAST_STOP" or event=="UNIT_SPELLCAST_INTERRUPTED" or event=="UNIT_SPELLCAST_FAILED" then
            castingSpellID=nil
        end
    end
    if bindingEvents[event] then spellKeys=nil end
    if event=="PLAYER_TARGET_CHANGED" or event=="PLAYER_ENTERING_WORLD" then
        for _,family in ipairs(selectedTargetFamilies) do targetEffects[family..":selected"]=nil end
        selectedBleedImmune=false
        catalog.ClearTarget()
        judgedUtility=nil
        fleeingUntil=nil
    end
    if event=="PLAYER_REGEN_ENABLED" or event=="PLAYER_ENTERING_WORLD" then
        judgedTargets={};judgedUtility=nil;fleeingUntil=nil
        targetEffects={}
        catalog.ExpireEffects(true)
        if event=="PLAYER_ENTERING_WORLD" then timers={} end
    end
    if event=="CHAT_MSG_MONSTER_EMOTE" then
        local msg,sender=unit,plain(castArg)
        local guid=plain(select(8,...))
        if guid=="" then guid=nil end
        if type(msg)=="string" and msg:find("attempts to run away in fear",1,true) and
            ((guid and guid==read(UnitGUID,"target")) or (not guid and sender and sender==read(UnitName,"target"))) then fleeingUntil=GetTime()+8 end
    end
    if survival then survival.MovementEvent(event) end
    if event=="PLAYER_ENTERING_WORLD" or event=="SPELLS_CHANGED" or event=="TRAIT_CONFIG_UPDATED" or event=="PLAYER_TALENT_UPDATE" or event=="UPDATE_SHAPESHIFT_FORM" then needsScan=true end
    if event=="UNIT_SPELLCAST_SENT" and unit=="player" and number(sentID) then
        catalog.EffectSent(number(sentID),castArg,id)
    end
    if event=="UNIT_SPELLCAST_SENT" and unit=="player" and spells.exorcism and number(sentID)==spells.exorcism.id then
        exorcismSentAt=GetTime()
        catalog.ExorcismSent(castArg,id)
    end
    if (event=="UNIT_SPELLCAST_FAILED" or event=="UNIT_SPELLCAST_INTERRUPTED") and unit=="player" and spells.exorcism and number(id)==spells.exorcism.id then
        if event=="UNIT_SPELLCAST_FAILED" then exorcismFailAt=GetTime() end
        catalog.CancelTargetExorcism()
    end
    if event=="UI_ERROR_MESSAGE" and spells.exorcism then
        local msg=plain(castArg)
        local badTarget=type(SPELL_FAILED_BAD_TARGETS)=="string" and SPELL_FAILED_BAD_TARGETS or "Invalid target"
        if msg==badTarget and GetTime()-math.max(exorcismFailAt,exorcismSentAt)<=.5 then
            catalog.RejectExorcismTarget()
        end
    end
    if event=="UNIT_SPELLCAST_SUCCEEDED" and unit=="player" then
        id=number(id)
        if spells.exorcism and id==spells.exorcism.id then catalog.ExorcismSucceeded(castArg) end
        if id then recordCast(id,castArg); if survival then survival.Log("cast",id) end end
    end
    if event=="PLAYER_ENTERING_WORLD" and type(settings.position)=="table" then
        frame:ClearAllPoints()
        frame:SetPoint(settings.position[1],UIParent,settings.position[2],settings.position[3],settings.position[4])
    end
    if event=="UNIT_AURA" or event=="NAME_PLATE_UNIT_ADDED" or event=="NAME_PLATE_UNIT_REMOVED" or event=="BAG_UPDATE_DELAYED" then
        dirty=true
    else
        dirty=false; elapsed=0; update()
    end
end)
driver:SetScript("OnUpdate",function(_,delta)
    if not settings then return end
    elapsed=elapsed+delta
    local interval=idle and 1 or (dirty and .05 or .1)
    if elapsed>=interval then dirty=false; elapsed=0; update() end
end)
SLASH_PROTPILOTOFFENSE1="/rpilot"
SLASH_PROTPILOTOFFENSE2="/ppoff"
SlashCmdList.PROTPILOTOFFENSE=function(message)
    if not settings then init() end
    local command=(message or ""):lower():match("^%s*(.-)%s*$")
    local key,value=command:match("^(%a+)%s+(%S+)$")
    if command=="" or command=="options" then
        catalog.RefreshExorcismDungeon()
        options.Open(SettingsAPI)
    elseif key=="scale" and tonumber(value) then settings.scale=math.max(.6,math.min(1.6,tonumber(value)/100))
    elseif command=="resetposition" then
        settings.position=nil;settings.scale=1;frame:ClearAllPoints();frame:SetPoint("CENTER",UIParent,"CENTER",0,-145)
    elseif command=="single" or command=="aoe" or command=="auto" then settings.targetMode=command; settings.aoe=command=="aoe"
    elseif key=="cooldowns" and (value=="on" or value=="all" or value=="boss" or value=="bosses" or value=="off") then
        local mode=(value=="boss" or value=="bosses") and "boss" or value=="off" and "off" or "all"
        settings.cooldownMode=mode
        settings.cooldowns=mode~="off"
    elseif key=="profile" and catalog then
        for _,choice in ipairs(catalog.Choices(class)) do
            if choice[1]==value then ProtPilotCharacterDB.profile=value;needsScan=true end
        end
    elseif command=="move" or command=="lock" then
        unlocked=command=="move"; settings.locked=not unlocked; frame:EnableMouse(unlocked)
    elseif key=="seal" and (value=="righteousness" or value=="fury" or value=="auto" or value=="manual") then settings.seal=value
    elseif key=="aura" and (value=="auto" or value=="devotion" or value=="retribution" or value=="manual") then settings.aura=value
    elseif key=="blessing" and (value=="auto" or value=="kings" or value=="might" or value=="manual") then settings.blessing=value
    elseif key=="health" and (value=="on" or value=="off") then
        settings.health=value=="on"
    elseif (key=="boss" or key=="demo") and (value=="on" or value=="off") then
        settings[key]=value=="on"; timers={}
    elseif command=="healthtest on" or command=="healthtest off" then
        settings.health=command=="healthtest on"; preview=false
    elseif command=="healthtest preview" then preview=true
    elseif (key=="reserve" or key=="mana") and tonumber(value) and tonumber(value)>=0 and tonumber(value)<=100 then settings[key]=tonumber(value)
    elseif command=="bleed immune" or command=="bleed clear" then
        local id=creatureID()
        if read(UnitCanAttack,"player","target")==true then
            selectedBleedImmune=command=="bleed immune"
            if id then ProtPilotOffenseBleedImmune[id]=selectedBleedImmune or nil end
            say(id and "Bleed preference saved for this NPC." or "Bleed preference set for this target selection.")
        end
    elseif command=="bleed off" or command=="bleed on" then settings.rend=command=="bleed on"
    elseif command:match("^threshold ") then
        local family,percent=command:match("^threshold (%a+) (%d+)$")
        percent=tonumber(percent)
        local valid=family=="potion" or family=="selfheal"
        for _,rule in ipairs(defensiveRules[class] or {}) do if rule[1]:lower()==family then family=rule[1]; valid=true end end
        if valid and percent and percent>=5 and percent<=95 then
            settings.thresholds[family]=percent/100
            clearBandCache()
            say("Health threshold updated.")
        else say("Use a defensive family shown by /rpilot status and a percentage from 5 to 95.") end
    elseif command:match("^bossmap ") then
        local id,kind=command:match("^bossmap (%d+) (%a+)$")
        if id and (kind=="physical" or kind=="magic" or kind=="any" or kind=="clear") then
            settings.bossSpells[tonumber(id)]=kind~="clear" and kind or nil
            say("Boss mapping updated.")
        end
    elseif key=="dispelcue" or key=="potions" or key=="breaks" or key=="selfheal" or key=="offgcd" then
        if value=="on" or value=="off" then settings[key]=value=="on" end
    elseif key=="visibility" and (value=="always" or value=="combat" or value=="auto") then settings.visibility=value
    elseif command=="exorcism dungeon on" or command=="exorcism dungeon off" then
        say(catalog.SetExorcismDungeon(command=="exorcism dungeon on"))
        if options and options.Refresh then options.Refresh() end
    elseif command=="exorcism learn" then
        catalog.ArmTargetExorcism()
        return
    elseif command=="exorcism allow" or command=="exorcism clear" then
        say(catalog.MarkExorcism(value=="allow"))
    elseif command=="exorcism" then
        local spell=spells.exorcism
        local function field(value) return value==nil and "unknown" or tostring(value) end
        local lines={"Profile "..field(profileKey),"Learned rank ID "..field(spell and spell.id),
            "Target attackable "..field(read(UnitCanAttack,"player","target")),
            "Undead or demon (current target) "..field(catalog.ObserveHolyTarget()),
            "Exorcism target eligible "..field(catalog.ValidHolyTarget(879)),
            "Target evidence "..catalog.HolyTargetSource(),
            "Visibility "..field(settings.visibility),"Current recommendation "..lastReason}
        if spell then
            lines[#lines+1]="Spell usable "..field(read(C_Spell.IsSpellUsable,spell.id))
            lines[#lines+1]="In range "..field(read(C_Spell.IsSpellInRange,spell.id,"target"))
            local remaining=cooldown(spell)
            lines[#lines+1]="Cooldown seconds "..(remaining and string.format("%.1f",remaining) or "unknown")
            lines[#lines+1]="Cost "..field(cost(spell)).." / power "..field(read(UnitPower,"player"))
        end
        lines[#lines+1]=catalog.ExorcismEvidenceReport()
        survival.Report(table.concat(lines,"\n"))
    elseif command=="audit" then
        local rows={}
        for id,name in pairs(bookEntries) do
            rows[#rows+1]=string.format("%s (%d) | %s",name,id,byID[id] and "selected spell rank" or "other rank or outside selected spell list")
        end
        table.sort(rows)
        survival.Report("Learned spellbook from latest out-of-combat scan. Compare with TANK-ABILITIES.md for tank rules.\n"..table.concat(rows,"\n"))
    elseif command=="report" or command:match("^why%s+") then
        local lines={"Profile "..tostring(profileKey).." | targets "..enemyCount.." | "..tostring(targets and targets.source or "manual"),
            "Health "..tostring(survival.healthStatus).." | Movement "..tostring(survival.movementStatus).." | Dispel "..tostring(survival.dispelStatus)}
        lines[#lines+1]="Latest target cast="..lastEnemyCast
        lines[#lines+1]="DBM loaded="..tostring(DBM~=nil).." | timer start callbacks this session="..timerStarts.." | latest="..lastTimer
        for i,label in ipairs({"Now","Next","Then"}) do
            local a=lastQueue[i]
            lines[#lines+1]=label.." = "..(a and (a.spell.name.." | "..a.reason.." | +"..string.format("%.1f",a.delay or 0).."s") or "empty")
        end
        local query=command:match("^why%s+(.+)$")
        if query then
            local matched=false
            for family,spell in pairs(spells) do
                if query==family:lower() or query==tostring(spell.id) or query==(spell.name or ""):lower() then
                    matched=true
                    local cd=cooldown(spell)
                    local range=read(C_Spell and C_Spell.IsSpellInRange,spell.id,"target")
                    local available=read(C_Spell and C_Spell.IsSpellUsable,spell.id)
                    local amount,power=cost(spell),number(read(UnitPower,"player"))
                    local base=catalog.Base(spell.id)
                    local why
                    if base==879 or base==2812 then
                        local eligible,source=catalog.ValidHolyTarget(base)
                        if read(UnitCanAttack,"player","target")~=true or read(UnitIsDeadOrGhost,"target")==true then
                            why="No confirmed live attackable target"
                        elseif not eligible then why="Target eligibility unconfirmed or ineligible ("..source..")" end
                        lines[#lines+1]="Target evidence "..source
                    end
                    if not why then
                        if available==false then why="Spell reported unusable"
                        elseif available~=true then why="Spell usability unreadable"
                        elseif cd==nil then why="Cooldown unreadable"
                        elseif cd>0 then why=string.format("Cooldown %.1fs",cd)
                        elseif amount and power and amount>power then why="Insufficient power"
                        elseif range==false then why="Current target out of range or invalid"
                        else why="Profile conditions and higher priorities decide placement" end
                    end
                    for i,action in ipairs(lastQueue) do
                        if action.spell.id==spell.id then
                            why=why..string.format(" | Queue slot %d at +%.1fs (%s)",i,action.delay or 0,action.reason)
                            break
                        end
                    end
                    lines[#lines+1]=spell.name.." | "..why.." | cost "..tostring(amount or "unknown").." | power "..tostring(power or "unknown")
                    break
                end
            end
            if not matched then lines[#lines+1]="No selected rank matched; use the spellbook name, family, or selected rank ID." end
        end
        survival.Report(table.concat(lines,"\n"))
    elseif command=="status" or command=="healthtest status" then
        say("Profile="..tostring(profileKey).." | Targets="..enemyCount.." | "..tostring(targets and targets.source))
        say("Movement="..tostring(survival.movementStatus).." | Dispel cue="..tostring(survival.dispelStatus))
        say("Survival: health="..tostring(survival and survival.healthStatus).." control="..tostring(survival and survival.controlStatus))
        say("Potions="..tostring(settings.potions).." breaks="..tostring(settings.breaks).." selfheal="..tostring(settings.selfheal))
        say((NS.VERSION or "0.9.6").." | "..(class or "unknown").." | "..lastReason)
        say("Seal="..settings.seal.." | health="..tostring(settings.health).." | DBM="..tostring(DBM~=nil)
            .." | demo="..tostring(settings.demo))
        for family,spell in pairs(spells) do
            local ok=read(C_Spell and C_Spell.IsSpellUsable,spell.id)
            say(family.." ("..spell.id..") usable="..tostring(ok).." cooldown="..tostring(cooldown(spell)))
        end
    else
        say("/rpilot auto | single | aoe | move | lock | status | report; profile NAME; cooldowns all|boss|off")
        say("/rpilot seal righteousness|fury|auto|manual; aura auto|devotion|retribution|manual")
        say("/rpilot blessing auto|kings|might|manual; health on|off; demo on|off; boss on|off")
        say("/rpilot threshold DEFENSIVE|potion|selfheal PERCENT; potions|breaks|selfheal on|off; visibility auto|always|combat")
        say("/rpilot bossmap SPELLID physical|magic|any|clear; reserve NUMBER; mana PERCENT; bleed immune|clear|on|off")
        say("/rpilot exorcism dungeon on|off; offgcd on|off")
    end
    preview=preview and command=="healthtest preview"
    update()
end
frame:Hide()

-- Native WoW Keybindings (Bindings.xml) for mid-fight cooldown and target-mode toggles.
BINDING_HEADER_ROTATIONPILOT="Rotation Pilot"
BINDING_NAME_ROTATIONPILOT_TOGGLE_COOLDOWNS="Cycle Offensive Cooldowns (All / Bosses / Off)"
BINDING_NAME_ROTATIONPILOT_CYCLE_MODE="Cycle Combat Mode (Auto / Single / AoE)"
function RotationPilot_ToggleCooldowns()
    if not settings then init() end
    local nextMode=settings.cooldownMode=="all" and "boss" or settings.cooldownMode=="boss" and "off" or "all"
    settings.cooldownMode=nextMode
    settings.cooldowns=nextMode~="off"
    if options and options.Refresh then options.Refresh() end
    say("Offensive cooldowns: "..(nextMode=="all" and "All enemies" or nextMode=="boss" and "Bosses only" or "Off"))
    update()
end
function RotationPilot_CycleTargetMode()
    if not settings then init() end
    local nextMode=settings.targetMode=="auto" and "single" or settings.targetMode=="single" and "aoe" or "auto"
    settings.targetMode=nextMode
    settings.aoe=nextMode=="aoe"
    if options and options.Refresh then options.Refresh() end
    say("Combat mode: "..nextMode)
    update()
end
