-- Expiring soon: your own buffs and consumes that run out within a few
-- minutes (armor, food, flask and elixirs, weapon oil or stone). Out of
-- combat, when the game lets addons read your own auras, it notes when each
-- one ends. The shard orb then pops it out in the row under the orb, with
-- the missing items, with a gold ring that drains as the time runs
-- out, and can play a sound.
--
-- Auras are read only out of combat and only while they are not secret.
-- In combat nothing is read: the rings keep draining from the end time
-- noted before the fight. Pop-outs are secure buttons, so they can't appear
-- or go away mid-fight; those changes wait for the end of combat.
WarlockHudExpiring = {}
local expiring = WarlockHudExpiring
local effects = WarlockHudPlayerEffects

-- Item groups on the settings page, and the missing-bar keys in each.
expiring.GROUPS = {
    { key = "armor", label = "Armor", keys = { "armor" } },
    { key = "food", label = "Food", keys = { "wellfed" } },
    { key = "elixirs", label = "Flask and elixirs", keys = {} },
    { key = "weapon", label = "Weapon oil or stone", keys = { "wizardoil", "weaponoil" } },
}
for _, effect in ipairs(effects.Consumables or {}) do
    local keys = expiring.GROUPS[3].keys
    keys[#keys + 1] = effect.key
end

local ARMOR_NAMES = { "Fel Armor", "Demon Armor", "Demon Skin" }
local WELL_FED_NAMES = { "Well Fed" }
local ends = {}      -- key -> GetTime() when it runs out
local lastSignature = ""

local function Profile()
    return WarlockHudAPI and WarlockHudAPI.GetProfile and WarlockHudAPI.GetProfile() or nil
end

local function Secret(value) return issecretvalue and issecretvalue(value) end

local function Readable()
    return not InCombatLockdown() and C_UnitAuras ~= nil
        and not (C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret())
end

local function EndOf(aura)
    if aura == nil or Secret(aura) then return nil end
    local ok, at = pcall(function() return aura.expirationTime end)
    if not ok or Secret(at) or type(at) ~= "number" or at <= 0 then return nil end
    return at
end

local function ByIDs(ids)
    if not ids or not C_UnitAuras.GetPlayerAuraBySpellID then return nil end
    for spellID in pairs(ids) do
        local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, spellID)
        if ok and aura then return EndOf(aura) end
    end
end

local function ByNames(names)
    if not names or not C_UnitAuras.GetAuraDataBySpellName then return nil end
    for _, name in ipairs(names) do
        local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", name, "HELPFUL")
        if ok and aura then return EndOf(aura) end
    end
end

-- Main-hand coating (oil, Firestone, Spellstone): weapon enchant data, not
-- an aura. timeLeft is in milliseconds.
local function WeaponEnd()
    if not C_Item or not C_Item.GetWeaponEnchantInfo then return nil end
    local ok, at = pcall(function()
        local enchants = C_Item.GetWeaponEnchantInfo(0)
        if Secret(enchants) or type(enchants) ~= "table" then return nil end
        local soonest
        for _, enchant in ipairs(enchants) do
            if type(enchant) == "table" and not Secret(enchant) then
                local present, left = enchant.hasEnchant, enchant.timeLeft
                if not Secret(present) and present and not Secret(left)
                    and type(left) == "number" and left > 0 then
                    soonest = math.min(soonest or left, left)
                end
            end
        end
        return soonest and GetTime() + soonest / 1000
    end)
    return ok and at or nil
end

-- Out of combat: note when each tracked buff ends.
function expiring.Scan()
    if not Readable() then return end
    for key in pairs(ends) do ends[key] = nil end
    ends.armor = ByNames(ARMOR_NAMES)
    ends.wellfed = ByIDs(effects.WellFedIDs) or ByNames(WELL_FED_NAMES)
    for _, effect in ipairs(effects.Consumables or {}) do
        ends[effect.key] = ByIDs(effect.ids) or ByNames(effect.names)
    end
    local weapon = WeaponEnd()
    -- Pin the time to the coating actually on the weapon, so an expiring
    -- Firestone or Spellstone isn't offered as Wizard Oil (or the other way
    -- round). A coating we can't name gets no warning rather than the
    -- wrong one.
    local api = WarlockHudAPI
    local coating, _, oilOn = nil, nil, nil
    if weapon and api and api.ReadWeaponCoating then coating, _, oilOn = api.ReadWeaponCoating() end
    if coating == "firestone" or coating == "spellstone" then
        ends.wizardoil = weapon
    elseif coating == "oil" then
        ends.weaponoil = weapon
    end
    if oilOn == true and coating ~= "oil" then ends.weaponoil = weapon end
end

-- Only what the Buffs & Consumes page tracks: the checks on its icons
-- (the same list the missing items come from) and Show consumes.
local function Tracked(p, key)
    if key == "armor" then return true end
    local states = WarlockHudAPI and WarlockHudAPI.MissingStates and WarlockHudAPI.MissingStates()
    if states then return states[key] ~= nil and p.consumesEnabled ~= false end
    local reminders = type(p.consumeReminders) == "table" and p.consumeReminders or {}
    if key == "wellfed" then return reminders.wellfed ~= false end
    return reminders[key] and true or false
end

local function GroupOf(key)
    for _, group in ipairs(expiring.GROUPS) do
        for _, member in ipairs(group.keys) do
            if member == key then return group end
        end
    end
end

-- How long before it runs out a group reminds you, in minutes (as Warlock
-- Kit does it): its own time (expiryItemMinutes), Off (0, or the older
-- expiryItems switch off), or nil for the page's time (expiryMinutes).
function expiring.OwnMinutes(p, groupKey)
    if type(p.expiryItems) == "table" and p.expiryItems[groupKey] == false then return 0 end
    local own = type(p.expiryItemMinutes) == "table" and tonumber(p.expiryItemMinutes[groupKey]) or nil
    return own
end

-- The warning window for one key, in seconds (0: this one is off).
function expiring.WindowFor(key)
    local p = Profile()
    if not p then return 0 end
    -- The page's time Off leaves only the ones with a time of their own.
    local page = p.expiryEnabled == false and 0 or (tonumber(p.expiryMinutes) or 5) * 60
    local group = GroupOf(key)
    if not group then return 0 end
    local own = expiring.OwnMinutes(p, group.key)
    if own == nil then return page end
    return own * 60
end

-- { key = seconds left } for tracked buffs inside the warning window.
function expiring.List()
    local p = Profile()
    local list = {}
    if not p then return list end
    local now = GetTime()
    for key, at in pairs(ends) do
        local left = at - now
        local window = expiring.WindowFor(key)
        if left > 0 and left <= window and Tracked(p, key) then list[key] = left end
    end
    return list
end

function expiring.EndTime(key) return ends[key] end
function expiring.Window()
    local p = Profile()
    return (p and tonumber(p.expiryMinutes) or 5) * 60
end

-- Seconds as "4m" or "0:42".
function expiring.Format(left)
    if left >= 60 then return math.ceil(left / 60) .. "m" end
    return string.format("0:%02d", math.max(0, math.floor(left)))
end

local function Check()
    if not InCombatLockdown() then expiring.Scan() end
    local list = expiring.List()
    local keys, parts = {}, {}
    for key in pairs(list) do keys[#keys + 1] = key end
    table.sort(keys)
    -- End times are part of the signature, so a renewed buff redraws.
    for _, key in ipairs(keys) do parts[#parts + 1] = key .. ":" .. math.floor(ends[key] or 0) end
    local signature = table.concat(parts, ",")
    if signature == lastSignature then return end
    -- A sound when something new enters the window.
    local p = Profile()
    if p and p.expirySound and #keys > 0 then
        for _, key in ipairs(keys) do
            if not (("," .. lastSignature):find("," .. key .. ":", 1, true)) then
                if PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then
                    PlaySound(SOUNDKIT.RAID_WARNING, "Master")
                end
                break
            end
        end
    end
    lastSignature = signature
    if WarlockHudLauncher and WarlockHudLauncher.ExpiringChanged then
        WarlockHudLauncher.ExpiringChanged(#keys > 0)
    end
    -- Pop-outs change only out of combat; the orb re-checks after combat.
    if WarlockHudFixitsChanged then WarlockHudFixitsChanged() end
    -- With the orb off they show in the missing buffs bar instead.
    if not InCombatLockdown() and WarlockHudAPI and WarlockHudAPI.LayoutMissingBar then
        WarlockHudAPI.LayoutMissingBar()
    end
end
expiring.Check = Check

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterUnitEvent("UNIT_AURA", "player")
events:RegisterEvent("UNIT_INVENTORY_CHANGED")
local pendingAura = false
events:SetScript("OnEvent", function(_, event)
    if event == "UNIT_AURA" or event == "UNIT_INVENTORY_CHANGED" then
        -- Bursts of aura events are folded into one check.
        if pendingAura or InCombatLockdown() then return end
        pendingAura = true
        C_Timer.After(0.5, function() pendingAura = false; Check() end)
        return
    end
    Check()
end)
-- Every few seconds something can cross into the window without an event.
C_Timer.NewTicker(5, Check)
