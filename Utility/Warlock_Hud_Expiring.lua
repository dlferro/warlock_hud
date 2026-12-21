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
local info = {}      -- key -> { name, icon, duration } of the aura last read
local renewed = {}   -- key -> { at, ends }: your own recast, until an aura read confirms it
-- Full durations when the aura's own wasn't read yet (seconds).
local DEFAULT_DURATION = { armor = 1800, flask = 7200, wellfed = 900 }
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

-- The aura's own name and icon (for the expiry warning), when readable.
local function NameOf(aura)
    local ok, name, icon, duration = pcall(function() return aura.name, aura.icon, aura.duration end)
    if not ok or Secret(name) or Secret(icon) then return nil end
    if Secret(duration) or type(duration) ~= "number" or duration <= 0 then duration = nil end
    return name, icon, duration
end

local function ByIDs(ids)
    if not ids or not C_UnitAuras.GetPlayerAuraBySpellID then return nil end
    for spellID in pairs(ids) do
        local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, spellID)
        if ok and aura then return EndOf(aura), aura end
    end
end

local function ByNames(names)
    if not names or not C_UnitAuras.GetAuraDataBySpellName then return nil end
    for _, name in ipairs(names) do
        local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", name, "HELPFUL")
        if ok and aura then return EndOf(aura), aura end
    end
end

-- Main-hand coating (oil, Firestone, Spellstone): weapon enchant data, not
-- an aura. timeLeft is in milliseconds.
-- Out of combat: note when each tracked buff ends.
function expiring.Scan()
    if not Readable() then return end
    for key in pairs(ends) do ends[key] = nil end
    local function Note(key, at, aura)
        -- A recast in the last few seconds wins over an aura read that may
        -- still show the old one (the game updates auras a moment later).
        local recast = renewed[key]
        if recast and GetTime() - recast.at < 3 and (not at or at < recast.ends - 5) then
            at = recast.ends
        end
        ends[key] = at
        if at and aura then
            local name, icon, duration = NameOf(aura)
            if name then
                info[key] = { name = name, icon = icon,
                    duration = duration or (info[key] and info[key].duration) }
            end
        end
    end
    Note("armor", ByNames(ARMOR_NAMES))
    local at, aura = ByIDs(effects.WellFedIDs)
    if not at then at, aura = ByNames(WELL_FED_NAMES) end
    Note("wellfed", at, aura)
    for _, effect in ipairs(effects.Consumables or {}) do
        at, aura = ByIDs(effect.ids)
        if not at then at, aura = ByNames(effect.names) end
        Note(effect.key, at, aura)
    end
    -- Each coating's own time: a stone and an oil can be on at once, so
    -- the stone never gets the oil's time (or the other way round). A
    -- coating we can't name gets no warning rather than the wrong one.
    local api = WarlockHudAPI
    if api and api.ReadWeaponCoating then
        local _, _, _, left = api.ReadWeaponCoating()
        if type(left) == "table" then
            local icon = GetInventoryItemTexture and GetInventoryItemTexture("player", 16) or nil
            if left.stone and left.stone > 0 then
                ends.wizardoil = GetTime() + left.stone / 1000
                info.wizardoil = info.wizardoil or { name = "Firestone / Spellstone", icon = icon }
            end
            if left.oil and left.oil > 0 then
                ends.weaponoil = GetTime() + left.oil / 1000
                info.weaponoil = info.weaponoil or { name = "Wizard Oil", icon = icon }
            end
        end
    end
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

-- Name and icon of a tracked buff, for the expiry warning.
function expiring.Info(key)
    local entry = info[key]
    if entry then return entry.name, entry.icon end
    local api = WarlockHudAPI
    local names = api and api.MissingNames
    local name = type(names) == "table" and names[key] or nil
    local icon = WarlockHudOptionsIconForKey and WarlockHudOptionsIconForKey(key) or nil
    return name, icon
end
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
    -- Something new in the window: the expiry warning shows its icon and
    -- name. A renewed one (end time moved) takes its warning down.
    local alert = WarlockHudExpiryAlert
    for _, key in ipairs(keys) do
        local before = ("," .. lastSignature):match("," .. key:gsub("%p", "%%%0") .. ":(%d+)")
        if not before then
            if alert and alert.BuffEntered then pcall(alert.BuffEntered, key, list[key]) end
        elseif tonumber(before) ~= math.floor(ends[key] or 0) then
            if alert and alert.BuffRenewed then pcall(alert.BuffRenewed, key) end
        end
    end
    for key in lastSignature:gmatch("([^,:]+):") do
        if not list[key] and alert and alert.BuffRenewed then pcall(alert.BuffRenewed, key) end
    end
    -- A sound when something new enters the window.
    local p = Profile()
    if p and p.expirySound and #keys > 0 then
        for _, key in ipairs(keys) do
            if not (("," .. lastSignature):find("," .. key .. ":", 1, true)) then
                if WarlockHudAlertSound then
                    WarlockHudAlertSound.RaidWarning()
                elseif PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then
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

-- Your own cast of a tracked buff renews it at once, also in combat and
-- where the game hides aura timers (some instances): its end moves to now
-- plus its full duration, and the next readable aura read confirms it.
local function KeysForSpell(name)
    local keys = {}
    for _, armor in ipairs(ARMOR_NAMES) do
        if armor == name then keys[#keys + 1] = "armor" end
    end
    for _, effect in ipairs(effects.Consumables or {}) do
        for _, effectName in ipairs(effect.names or {}) do
            if effectName == name then keys[#keys + 1] = effect.key break end
        end
    end
    for key, entry in pairs(info) do
        if entry.name == name then
            local listed = false
            for _, k in ipairs(keys) do if k == key then listed = true end end
            if not listed then keys[#keys + 1] = key end
        end
    end
    return keys
end

function expiring.Renewed(name)
    if type(name) ~= "string" or Secret(name) then return end
    local now = GetTime()
    local changed = false
    for _, key in ipairs(KeysForSpell(name)) do
        local duration = info[key] and info[key].duration or DEFAULT_DURATION[key] or 3600
        ends[key] = now + duration
        renewed[key] = { at = now, ends = now + duration }
        changed = true
    end
    if changed then Check() end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterUnitEvent("UNIT_AURA", "player")
events:RegisterEvent("UNIT_INVENTORY_CHANGED")
events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
local pendingAura = false
events:SetScript("OnEvent", function(_, event, ...)
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        local _, _, spellID = ...
        if Secret(spellID) or type(spellID) ~= "number" or not C_Spell or not C_Spell.GetSpellName then return end
        local ok, name = pcall(C_Spell.GetSpellName, spellID)
        if ok then expiring.Renewed(name) end
        return
    end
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
