-- SPDX-License-Identifier: GPL-3.0-or-later
-- Pilot adjustments to the supplied baseline, researched November 14, 2026.
-- See README for sources and limitations. Conditions still require readable evidence.
local _, NS = ...
if not (NS and NS.Catalog and NS.Catalog.trees) then return end
local T = NS.Catalog.trees
local function e(id,gates) return {id=id,gates=gates or {}} end
local function missing(id) return {t='debuff',id=id,neg=true,refresh=true} end
local function mana(n) return {t='power',res='mana',op='>=',n=n,ispct=true} end
local function targets(n) return {t='targets',op='>=',n=n} end
local function buffMissing(id) return {t='buff',id=id,neg=true} end
local function removeIDs(list,drop)
    if type(list)~='table' then return end
    for i=#list,1,-1 do
        if drop[list[i].id] then table.remove(list,i) end
    end
end
-- Source preset had Bloodthirst before Whirlwind. Forever's updated guide reverses them.
-- Remove tank Thunder Clap/Demo Shout and conflicting Battle Stance dance from Fury DPS.
for _,list in pairs(T.WARRIOR_F.fury) do
    if type(list)=='table' then
        removeIDs(list,{[6343]=true,[1160]=true,[2457]=true})
        local insertAt
        for i=#list,1,-1 do if list[i].id==1680 then table.remove(list,i) end end
        for i,item in ipairs(list) do if item.id==5308 or item.id==23881 then insertAt=i;break end end
        if insertAt then table.insert(list,insertAt,e(1680)) end
    end
end
-- Arms: fix impossible Heroic Strike rage >= 101 gate, remove tank Thunder Clap/Demo Shout
-- and conflicting Berserker Stance dance from DPS lists.
for _,key in ipairs({'st','cleave','aoe'}) do
    local list=T.WARRIOR_F.arms and T.WARRIOR_F.arms[key]
    if type(list)=='table' then
        removeIDs(list,{[6343]=true,[1160]=true,[2458]=true})
        for _,item in ipairs(list) do
            if item.id==78 then
                for _,g in ipairs(item.gates or {}) do
                    if g.t=='power' and g.res=='rage' and type(g.n)=='number' and g.n>100 then g.n=80 end
                end
            end
        end
    end
end
-- Ret keeps a damage seal. No Seal of Fury or Righteous Fury in a DPS profile.
-- Echo swapping needs readable stacks/swing timing and is left manual in this build.
local pal={e(20375,{buffMissing(20375),{t='known',id=20375}}),
    e(20154,{buffMissing(20154),{t='known',id=20375,neg=true}}),
    e(24275),e(26573,{mana(20)}),e(20271),e(679),e(879)}
T.PALADIN_F.retribution.st=pal
T.PALADIN_F.retribution.aoe={e(20375,{buffMissing(20375)}),
    e(20154,{buffMissing(20154),{t='known',id=20375,neg=true}}),
    e(24275),e(2812,{targets(2)}),e(26573,{mana(20)}),e(20271),e(679),e(879)}
-- Elemental multi-target Chain Lightning and Fire Nova do not require Clearcasting.
T.SHAMAN_F.elemental.aoe={e(8190,{{t='totem',slot=1,neg=true}}),e(421),e(408341),e(8050,{missing(8050)}),e(403)}
T.SHAMAN_F.elemental.st[1]=e(3599,{{t='totem',slot=1,neg=true},{t='targets',op='<',n=3}})
T.SHAMAN_F.elemental.cleave={e(3599,{{t='totem',slot=1,neg=true}}),e(421),e(8050,{missing(8050)}),e(403)}
-- Fire's source AoE list was identical to ST. Add actual area spells (range-gated at runtime)
-- while keeping Evocation and Shoot fallback.
T.MAGE_F.fire.aoe={e(11129),
    {id=12051,gates={{t='any',g={{t='power',res='mana',op='<',n=10,ispct=true},{t='starved'}}}},w=true},
    e(11113),e(120),e(2120),e(1449),e(401502),e(133),e(5019)}
for _,list in ipairs({T.MAGE_F.fire.st,T.MAGE_F.fire.cleave}) do
    for i,item in ipairs(list) do if item.id==133 then table.insert(list,i,e(401502));break end end
end
-- Marksmanship Summon Hawk used an unsupported swing-timer gate; make it match BM's ready check.
for _,key in ipairs({'st','cleave','aoe'}) do
    local list=T.HUNTER_F.marksmanship and T.HUNTER_F.marksmanship[key]
    if type(list)=='table' then
        for _,item in ipairs(list) do
            if item.id==1293241 then item.gates={} end
        end
    end
end
-- Subtlety Rogue: keep stealth openers before Slice and Dice, require 4+ CP for Rupture,
-- and do not gate Hemorrhage behind >=60 energy ahead of Sinister Strike.
do
    local sub=T.ROGUE_F and T.ROGUE_F.subtlety and T.ROGUE_F.subtlety.st
    if type(sub)=='table' then
        local snd
        for i=#sub,1,-1 do
            if sub[i].id==5171 then snd=table.remove(sub,i); break end
        end
        if snd then
            snd.gates={{t='resource',res='combo_points',op='>=',n=1},{t='buff',id=5171,dur=6,neg=true}}
            local afterOpeners=1
            local openers={[1833]=true,[14183]=true,[703]=true,[8676]=true}
            for i,item in ipairs(sub) do if openers[item.id] then afterOpeners=i+1 end end
            table.insert(sub,afterOpeners,snd)
        end
        for _,item in ipairs(sub) do
            if item.id==1943 then
                item.gates={{t='resource',res='combo_points',op='>=',n=4},missing(1943)}
            elseif item.id==16511 then
                item.gates={{t='resource',res='combo_points',op='<',n=5}}
            end
        end
    end
end
-- Affliction's modern filler is Wrack; keep Shadow Bolt for Nightfall or leveling.
for _,key in ipairs({'st','cleave','aoe'}) do
    local list=T.WARLOCK_F.affliction[key]
    if list then
        for i,item in ipairs(list) do if item.id==686 then
            table.insert(list,i,e(686,{{t='buff',id=17941}}))
            table.insert(list,i+1,e(1316697));break
        end end
    end
end
-- A readable long-lived boss target is required for Doom; no invented time-to-die.
-- Runtime suppresses Doom on ordinary mobs and keeps Agony available.

-- Amplify Curse follows the refresh window of the Agony it prepares.
for _,mode in ipairs({'st','cleave','aoe'}) do
    for _,action in ipairs(T.WARLOCK_F.destruction[mode]) do
        if action.id==18288 then
            for _,condition in ipairs(action.gates) do
                if condition.t=='debuff' and condition.id==980 and condition.op=='<=' and condition.n==nil then
                    condition.n=1
                end
            end
        end
    end
end
