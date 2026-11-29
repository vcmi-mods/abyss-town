-- Child of the Light: fixed local spell effects instead of BATTLE_WIDE propagation.
local Base = require("core:spells/timed")
local Script = setmetatable({}, {__index = Base})
Script.__index = Script

local LEADER = "abyss-town:abyssYuanTiLeader"

function Script:isChildOfTheLight(mechanics, unit)
    if not unit or not unit:isAlive() or not unit:isValidTarget(false) then return false end
    if unit:getCreature():getJsonKey() ~= LEADER then return false end
    -- Use both the physical battle side and current control. A hypnotized stack
    -- neither passes the gift to its captor nor receives it from the old owner.
    if unit:getSide() ~= mechanics:getCasterSide() then return false end
    local battle = mechanics:getBattle()
    return unit:getOwner() == mechanics:getCasterColor()
       and battle:getUnitController(unit) == unit:getOwner()
       and self:isReceptive(mechanics, unit)
end

function Script:extendTargets(mechanics, targets)
    -- Do not turn a failed/immune primary target into a successful cast.
    if #targets == 0 then return targets end
    local seen = {}
    local validFriendlySource = false
    for _, dest in ipairs(targets) do
        local unit = dest.unit
        if unit then
            seen[unit:unitID()] = true
            if unit:isAlive() and self:isReceptive(mechanics, unit)
                and unit:getSide() == mechanics:getCasterSide()
                and unit:getOwner() == mechanics:getCasterColor()
                and mechanics:getBattle():getUnitController(unit) == unit:getOwner() then
                validFriendlySource = true
            end
        end
    end
    if not validFriendlySource then return targets end
    for _, unit in ipairs(mechanics:getBattle():getUnitsIf(function(candidate)
        return self:isChildOfTheLight(mechanics, candidate)
    end)) do
        if not seen[unit:unitID()] then
            seen[unit:unitID()] = true
            table.insert(targets, {unit = unit, hex = unit:getPosition()})
        end
    end
    return targets
end

function Script:transformTarget(mechanics, aimPoint, spellTarget)
    return self:extendTargets(mechanics, Base.transformTarget(self, mechanics, aimPoint, spellTarget))
end

function Script:filterTarget(mechanics, targets)
    return self:extendTargets(mechanics, Base.filterTarget(self, mechanics, targets))
end

function Script:apply(mechanics, server, targets)
    -- Direct applySpellEffects (e.g. enchanted) can bypass transformTarget.
    -- Copy the list: never mutate the list owned by the calling spell.
    local localTargets = {}
    for _, dest in ipairs(targets) do table.insert(localTargets, dest) end
    self:extendTargets(mechanics, localTargets)
    local ordinary = {}
    local seen = {}
    local battle = mechanics:getBattle()
    local duration = mechanics:getEffectDuration()
    local spellKey = mechanics:getSpell():getJsonKey()
    for _, dest in ipairs(localTargets) do
        local unit = dest.unit
        if unit and unit:isAlive() and not seen[unit:unitID()] then
            seen[unit:unitID()] = true
            if self:isChildOfTheLight(mechanics, unit) then
                for _, raw in pairs(self.childBonus or {}) do
                    local bonus = self:deepCopyBonus(raw)
                    bonus.turns = bonus.turns and bonus.turns > 0 and bonus.turns or duration
                    bonus.sourceType = "SPELL_EFFECT"
                    bonus.sourceID = spellKey
                    -- Gift strength is fixed; use one mastery identity across all cast modes.
                    bonus.sourceSecondaryID = 3
                    server:addUnitBonus(battle, unit, bonus, false)
                end
            else
                table.insert(ordinary, dest)
            end
        end
    end
    Base.apply(self, mechanics, server, ordinary)
end

return Script
