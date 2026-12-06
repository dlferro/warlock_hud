-- Warn once per changed action-bar spell when a higher learned rank exists.
-- Covers your own spells and your demon's (pet bar, pet spellbook, pet casts).
local frame = CreateFrame("Frame")
local warned = {}
local queued = false
local highestRanks = {}

local function Enabled()
    local profile = WarlockHudAPI and WarlockHudAPI.GetProfile()
    return profile and profile.enabled and profile.enabled.downrankWarnings ~= false
end

local function Rank(text)
    return type(text) == "string"
        and tonumber(text:match("[Rr]ank%s*(%d+)")) or nil
end

local function SpellDetails(spellID)
    if not spellID or not C_Spell then return nil end
    local name = C_Spell.GetSpellName and C_Spell.GetSpellName(spellID)
    local subtext = C_Spell.GetSpellSubtext and C_Spell.GetSpellSubtext(spellID)
    return name, Rank(subtext)
end

local function Keep(highest, name, rank)
    if name and rank and rank > (highest[name] or 0) then highest[name] = rank end
end

-- Your demon's spellbook: its ranks join the same table (pet and player
-- spell names do not overlap).
local function AddPetRanks(highest)
    local petBank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Pet
    if petBank == nil or not C_SpellBook or not C_SpellBook.HasPetSpells
        or not C_SpellBook.GetSpellBookItemInfo then return end
    local ok, count = pcall(C_SpellBook.HasPetSpells)
    if not ok or type(count) ~= "number" then return end
    for slot = 1, count do
        local okInfo, info = pcall(C_SpellBook.GetSpellBookItemInfo, slot, petBank)
        if okInfo and info and info.name then
            local rank = Rank(info.subName)
            if not rank then
                local _, resolvedRank = SpellDetails(info.spellID or info.actionID)
                rank = resolvedRank
            end
            Keep(highest, info.name, rank)
        end
    end
end

local function HighestKnownRanks()
    local highest = {}
    AddPetRanks(highest)
    if not C_SpellBook or not C_SpellBook.GetNumSpellBookSkillLines
        or not C_SpellBook.GetSpellBookSkillLineInfo
        or not C_SpellBook.GetSpellBookItemInfo then return highest end
    local playerBank = Enum and Enum.SpellBookSpellBank
        and Enum.SpellBookSpellBank.Player
    local spellType = Enum and Enum.SpellBookItemType
        and Enum.SpellBookItemType.Spell
    if playerBank == nil or spellType == nil then return highest end
    for tab = 1, C_SpellBook.GetNumSpellBookSkillLines() do
        local line = C_SpellBook.GetSpellBookSkillLineInfo(tab)
        if line and line.itemIndexOffset and line.numSpellBookItems then
            for slot = line.itemIndexOffset + 1,
                line.itemIndexOffset + line.numSpellBookItems do
                local info = C_SpellBook.GetSpellBookItemInfo(slot, playerBank)
                if info and info.itemType == spellType then
                    local name = info.name
                    local rank = Rank(info.subName)
                    if not rank then
                        local resolvedName, resolvedRank = SpellDetails(
                            info.spellID or info.actionID)
                        name = name or resolvedName
                        rank = resolvedRank
                    end
                    Keep(highest, name, rank)
                end
            end
        end
    end
    return highest
end

local function CheckActionBars()
    queued = false
    if not WarlockHudAPI or not WarlockHudAPI.IsAddonEnabled() or not Enabled()
        or not GetActionInfo then return end
    local highest = HighestKnownRanks()
    highestRanks = highest
    local found = {}
    for slot = 1, 180 do
        local kind, spellID = GetActionInfo(slot)
        if kind == "spell" and type(spellID) == "number" then
            local name, rank = SpellDetails(spellID)
            local best = name and highest[name]
            if rank and best and rank < best then
                local key = name .. ":" .. rank .. ":" .. best
                local entry = found[key]
                if not entry then
                    entry = { name = name, rank = rank, best = best, slots = {} }
                    found[key] = entry
                end
                entry.slots[#entry.slots + 1] = slot
            end
        end
    end
    -- The demon's own bar (slots 1-10 of the pet bar).
    if GetPetActionInfo then
        for slot = 1, 10 do
            local ok, _, _, _, _, _, _, spellID = pcall(GetPetActionInfo, slot)
            if ok and type(spellID) == "number" and spellID > 0 then
                local name, rank = SpellDetails(spellID)
                local best = name and highest[name]
                if rank and best and rank < best then
                    local key = "pet:" .. name .. ":" .. rank .. ":" .. best
                    found[key] = found[key] or { name = name, rank = rank, best = best,
                        slots = {}, pet = true }
                    found[key].slots[#found[key].slots + 1] = slot
                end
            end
        end
    end
    local current = {}
    for key, entry in pairs(found) do
        current[key] = true
        if not warned[key] and entry.pet then
            print("|cffffaa33Warlock HUD:|r Your demon's " .. entry.name .. " Rank "
                .. entry.rank .. " is on its pet bar (slot "
                .. table.concat(entry.slots, ", ") .. "); Rank " .. entry.best
                .. " is known. Drag the newer rank from the pet spellbook.")
        elseif not warned[key] then
            print("|cffffaa33Warlock HUD:|r " .. entry.name .. " Rank "
                .. entry.rank .. " is on your action bar (slot "
                .. table.concat(entry.slots, ", ") .. "); Rank " .. entry.best
                .. " is known. Replace the button if you want the newer rank.")
        end
    end
    warned = current
end

local function CheckCast(unit, _, spellID)
    if (unit ~= "player" and unit ~= "pet") or not WarlockHudAPI
        or not WarlockHudAPI.IsAddonEnabled() then return end
    if not Enabled() then return end
    if issecretvalue and issecretvalue(spellID) then return end
    if type(spellID) ~= "number" then return end
    local name, rank = SpellDetails(spellID)
    if (issecretvalue and (issecretvalue(name) or issecretvalue(rank)))
        or not name or not rank then return end
    local best = highestRanks[name]
    if not best or rank >= best then return end
    print("|cffffaa33Warlock HUD:|r " .. (unit == "pet" and "Your demon cast " or "You cast ")
        .. name .. " Rank "
        .. rank .. ", but Rank " .. best .. " is known.")
    if WarlockHudFightReviewNote then
        WarlockHudFightReviewNote("downrank", (unit == "pet" and "your demon's " or "") .. name
            .. " Rank " .. rank .. " (Rank " .. best .. " known)")
    end
end

local function QueueCheck()
    if queued then return end
    queued = true
    if C_Timer and C_Timer.After then
        C_Timer.After(0.5, CheckActionBars)
    else
        CheckActionBars()
    end
end

function WarlockHudRefreshDownrankWarnings()
    warned = {}
    QueueCheck()
end

frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("SPELLS_CHANGED")
frame:RegisterEvent("SPELL_TEXT_UPDATE")
frame:RegisterEvent("ACTIONBAR_SLOT_CHANGED")
frame:RegisterEvent("TRAINER_CLOSED")
frame:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
frame:RegisterEvent("UNIT_PET")
frame:RegisterEvent("PET_BAR_UPDATE")
frame:SetScript("OnEvent", function(_, event, ...)
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        CheckCast(...)
    else
        QueueCheck()
    end
end)
