-- Chooses Tracked Auras from the player's talent spec. The spec is the tree
-- with the most spent points. Presets never overwrite profile.enabled: with
-- automatic tracking off, the saved manual choices apply exactly as before.
WarlockHudSpecAuras = {}
local specAuras = WarlockHudSpecAuras

specAuras.Trees = { "affliction", "demonology", "destruction" }
specAuras.Labels = {
    affliction = "Affliction", demonology = "Demonology", destruction = "Destruction",
}

-- Spells missing from every preset (Curses, Fear, Banish) always follow the
-- manual checkboxes. Talent-only effects still appear only when learned.
-- A spec tracks an effect only when its PvE rotation uses it (Warcraft
-- Tavern's Forever guides, November 2026):
--   Affliction (Wrack or SM/Ruin): Bane of Agony, Corruption, Siphon Life;
--     Bane of Doom on long fights in the SM/Ruin build. Drains are utility.
--   Demonology (Fire or Shadow): Demonic Brand from Searing Pain, Bane of
--     Doom (Agony on short fights), Immolate, Corruption.
--   Destruction (Sayaad or Demonic Sacrifice): Bane of Doom (Agony on short
--     fights), Immolate, Corruption, Bane of Havoc on a second target.
-- Hybrid builds (Demo/Destro, SM/Ruin) follow the tree with the most points.
specAuras.Presets = {
    affliction = {
        ["Corruption"] = true, ["Immolate"] = false, ["Siphon Life"] = true,
        ["Bane of Agony"] = true, ["Bane of Doom"] = true, ["Bane of Havoc"] = false,
        ["Drain Soul"] = false, ["Drain Life"] = false, ["Drain Mana"] = false,
        ["Demonic Brand"] = false,
    },
    demonology = {
        ["Corruption"] = true, ["Immolate"] = true, ["Siphon Life"] = false,
        ["Bane of Agony"] = true, ["Bane of Doom"] = true, ["Bane of Havoc"] = false,
        ["Drain Soul"] = false, ["Drain Life"] = false, ["Drain Mana"] = false,
        ["Demonic Brand"] = true,
    },
    destruction = {
        ["Corruption"] = true, ["Immolate"] = true, ["Siphon Life"] = false,
        ["Bane of Agony"] = true, ["Bane of Doom"] = true, ["Bane of Havoc"] = true,
        ["Drain Soul"] = false, ["Drain Life"] = false, ["Drain Mana"] = false,
        ["Demonic Brand"] = false,
    },
}

local cachedSpec, cachedPoints, cacheValid, cachedGroup

-- Dual spec: the active talent group (1 or 2), or nil on clients without it.
local function ActiveGroup()
    local getters = {}
    if C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup then
        getters[#getters + 1] = C_SpecializationInfo.GetActiveSpecGroup
    end
    if GetActiveTalentGroup then getters[#getters + 1] = GetActiveTalentGroup end
    for _, getter in ipairs(getters) do
        local ok, group = pcall(getter)
        if ok and (not issecretvalue or not issecretvalue(group))
            and (group == 1 or group == 2) then
            return group
        end
    end
end

specAuras.ActiveGroup = ActiveGroup

local function TreePoints(tab, group)
    if not GetNumTalents or not GetTalentInfo then return nil end
    local ok, count = pcall(GetNumTalents, tab)
    if not ok or type(count) ~= "number" then return nil end
    local total = 0
    for index = 1, count do
        -- Ask for the active group explicitly so a dual-spec switch never
        -- reads the inactive spec's talents; fall back to the plain call.
        local found, _, _, _, _, rank
        if group then
            found, _, _, _, _, rank = pcall(GetTalentInfo, tab, index, false, false, group)
        end
        if not found or type(rank) ~= "number" then
            found, _, _, _, _, rank = pcall(GetTalentInfo, tab, index)
        end
        if found and type(rank) == "number"
            and (not issecretvalue or not issecretvalue(rank)) then
            total = total + rank
        end
    end
    return total
end

-- Points per tree. Forever keeps talents in a C_Traits tree and reports 0
-- through the classic talent APIs, so the HUD's reader (Warlock_Hud.lua,
-- WarlockHudTalentPoints) goes first; the classic APIs are the fallback.
local function ReadPoints(group)
    local reader = WarlockHudTalentPoints
    if type(reader) == "function" then
        local points, total = {}, 0
        for tab, key in ipairs(specAuras.Trees) do
            local ok, spent = pcall(reader, tab)
            if not ok or type(spent) ~= "number" then
                points = nil
                break
            end
            points[key] = spent
            total = total + spent
        end
        if points and total > 0 then return points, total end
    end
    local points, total = {}, 0
    for tab, key in ipairs(specAuras.Trees) do
        local spent = TreePoints(tab, group)
        if spent == nil then return nil end
        points[key] = spent
        total = total + spent
    end
    return points, total
end

-- Returns the spec key and a points table, or nil before any talent is spent
-- and when two trees tie for the most points. The cache is keyed to the
-- active talent group, so a dual-spec switch recomputes even before the
-- invalidating event reaches this module.
function specAuras.Spec()
    local group = ActiveGroup()
    if cacheValid and group == cachedGroup then return cachedSpec, cachedPoints end
    local points, total = ReadPoints(group)
    -- Talent data is not ready. Do not cache a missing answer.
    if not points then return nil, nil end
    local best, bestPoints, tied = nil, 0, false
    for _, key in ipairs(specAuras.Trees) do
        local spent = points[key]
        if spent > bestPoints then
            best, bestPoints, tied = key, spent, false
        elseif spent == bestPoints and spent > 0 then
            tied = true
        end
    end
    -- Zero points can mean the trait tree has not loaded yet: answer, but
    -- read again next time instead of caching "no spec".
    if total > 0 then
        cachedGroup = group
        cachedSpec = not tied and best or nil
        cachedPoints = points
        cacheValid = true
    end
    return not tied and best or nil, points
end

-- The spec whose DoT defaults apply: the player's forced choice on Tracked
-- Auras (profile.dotSpec), otherwise the detected talent spec.
function specAuras.ActiveSpec(profile)
    local forced = type(profile) == "table" and profile.dotSpec
    if forced and specAuras.Presets[forced] then return forced end
    return (specAuras.Spec())
end

function specAuras.IsForced(profile)
    return type(profile) == "table" and profile.dotSpec ~= nil
        and specAuras.Presets[profile.dotSpec] ~= nil
end

function specAuras.Invalidate() cacheValid = false end

function specAuras.IsAuto(profile)
    return type(profile) == "table" and profile.autoTrackedAuras ~= false
end

-- The spec default for this spell, or nil when the manual choice applies.
function specAuras.PresetValue(profile, spellName)
    if not specAuras.IsAuto(profile) then return nil end
    local spec = specAuras.ActiveSpec(profile)
    local preset = spec and specAuras.Presets[spec]
    if not preset then return nil end
    return preset[spellName]
end

-- Per-spec player changes on top of the defaults, stored as a flat boolmap
-- ("affliction:Drain Life" = true) so share codes can carry it.
local function OverrideKey(profile, spellName)
    local spec = specAuras.ActiveSpec(profile)
    return spec and (spec .. ":" .. spellName)
end

function specAuras.Override(profile, spellName)
    local key = OverrideKey(profile, spellName)
    local overrides = type(profile) == "table" and profile.specAuraOverrides
    if not key or type(overrides) ~= "table" then return nil end
    return overrides[key]
end

-- Records a checkbox click. Under a detected spec it changes only that spec's
-- choice; a click back to the default clears the override.
function specAuras.SetTracked(profile, spellName, value)
    local preset = specAuras.PresetValue(profile, spellName)
    if preset == nil then
        if value then profile.enabled[spellName] = nil
        else profile.enabled[spellName] = false end
        return
    end
    if type(profile.specAuraOverrides) ~= "table" then profile.specAuraOverrides = {} end
    local key = OverrideKey(profile, spellName)
    if value == preset then
        profile.specAuraOverrides[key] = nil
    else
        profile.specAuraOverrides[key] = value and true or false
    end
end

function specAuras.ClearOverrides(profile) profile.specAuraOverrides = {} end

-- The player's changes to the active spec's defaults: names added, names
-- removed (catalog order). Both empty in Manual or without a spec.
function specAuras.Changes(profile)
    local added, removed = {}, {}
    for _, spell in ipairs(WarlockHudEffects and WarlockHudEffects.Spells or {}) do
        local preset = specAuras.PresetValue(profile, spell.name)
        local override = specAuras.Override(profile, spell.name)
        if preset ~= nil and override ~= nil and override ~= preset then
            local list = override and added or removed
            list[#list + 1] = spell.name
        end
    end
    return added, removed
end

-- Back to the active spec's defaults; other specs keep their changes.
function specAuras.ClearSpecOverrides(profile)
    if type(profile) ~= "table" or type(profile.specAuraOverrides) ~= "table" then return end
    for _, spell in ipairs(WarlockHudEffects and WarlockHudEffects.Spells or {}) do
        local key = OverrideKey(profile, spell.name)
        if key then profile.specAuraOverrides[key] = nil end
    end
end

-- Rows & Layout works with HUD slots (corruption, bane, drain, ...). A slot
-- is "in use" when any of its effects is tracked; Fear and Banish are not
-- target slots and are never affected.
local function SlotSpells(slotKey)
    local result = {}
    local effects = WarlockHudEffects
    if not effects then return result end
    for slot, key in ipairs(effects.MainKeys) do
        if key == slotKey then
            for _, spell in ipairs(effects.Spells) do
                if spell.slot == slot and spell.group ~= 2 then
                    result[#result + 1] = spell.name
                end
            end
        end
    end
    return result
end

function specAuras.IsTargetSlot(slotKey) return #SlotSpells(slotKey) > 0 end

function specAuras.SlotTracked(profile, slotKey)
    for _, name in ipairs(SlotSpells(slotKey)) do
        if specAuras.Tracked(profile, name) then return true end
    end
    return false
end

-- Checking a slot whose effects the spec left out adds that slot's first
-- effect for this spec (Drain Soul, Bane of Agony, ...).
function specAuras.EnableSlot(profile, slotKey)
    if specAuras.SlotTracked(profile, slotKey) then return end
    local first = SlotSpells(slotKey)[1]
    if first then specAuras.SetTracked(profile, first, true) end
end

-- Target DoTs order, left to right, following each spec's rotation priority.
-- Slots a spec does not use go last. Utility keys moved into the Target
-- DoTs row keep their positions; only target slots are reordered.
specAuras.RotationOrders = {
    affliction = { "bane", "corruption", "siphonlife", "curse", "drain",
        "immolate", "demonicbrand" },
    demonology = { "demonicbrand", "bane", "immolate", "corruption", "curse",
        "drain", "siphonlife" },
    destruction = { "bane", "immolate", "corruption", "curse", "drain",
        "siphonlife", "demonicbrand" },
}

local function SplitOrder(text)
    local result = {}
    if type(text) ~= "string" then return result end
    for key in text:gmatch("[^,]+") do result[#result + 1] = key end
    return result
end

local function TargetKeysIn(order)
    local keys = {}
    for _, key in ipairs(order) do
        if specAuras.IsTargetSlot(key) then keys[#keys + 1] = key end
    end
    return keys
end

-- Rewrites the target-slot positions of profile.mainOrder in `sequence`
-- order. Keys in mainOrder but missing from sequence keep their old order
-- after the ones that are listed.
local function ReorderTargets(profile, sequence)
    local order = profile.mainOrder
    if type(order) ~= "table" then return end
    local present, rank = {}, {}
    for index, key in ipairs(order) do
        if specAuras.IsTargetSlot(key) then present[key] = index end
    end
    for index, key in ipairs(sequence) do
        if present[key] and not rank[key] then rank[key] = index end
    end
    local targets = TargetKeysIn(order)
    table.sort(targets, function(a, b)
        local ra, rb = rank[a] or (1000 + present[a]), rank[b] or (1000 + present[b])
        return ra < rb
    end)
    local position = 1
    for index, key in ipairs(order) do
        if specAuras.IsTargetSlot(key) then
            order[index] = targets[position]
            position = position + 1
        end
    end
end

-- Keeps profile.mainOrder in step with the spec. profile.orderSpec says
-- whose order mainOrder currently holds ("manual" when spec mode is off).
-- A spec without a saved order gets its rotation order; a drag on Rows &
-- Layout saves the order for that spec (SaveOrder).
function specAuras.ApplyOrder(profile)
    if type(profile) ~= "table" or type(profile.mainOrder) ~= "table" then return end
    if type(profile.specMainOrder) ~= "table" then profile.specMainOrder = {} end
    local spec = specAuras.IsAuto(profile) and specAuras.ActiveSpec(profile) or nil
    local wanted = spec or (specAuras.IsAuto(profile) and profile.orderSpec) or "manual"
    if profile.orderSpec == wanted then return end
    if profile.orderSpec == nil or profile.orderSpec == "manual" then
        -- Leaving the manual layout: remember it for when spec mode is off.
        profile.specMainOrder.manual = table.concat(TargetKeysIn(profile.mainOrder), ",")
    end
    local saved = profile.specMainOrder[wanted]
    if saved then
        ReorderTargets(profile, SplitOrder(saved))
    elseif specAuras.RotationOrders[wanted] then
        ReorderTargets(profile, specAuras.RotationOrders[wanted])
    end
    profile.orderSpec = wanted
end

-- Called after the player reorders the rows: the current order becomes this
-- spec's (or the manual) order.
function specAuras.SaveOrder(profile)
    if type(profile) ~= "table" or type(profile.mainOrder) ~= "table" then return end
    if type(profile.specMainOrder) ~= "table" then profile.specMainOrder = {} end
    local owner = profile.orderSpec or "manual"
    profile.specMainOrder[owner] = table.concat(TargetKeysIn(profile.mainOrder), ",")
end

-- Reset Rows: forget this spec's saved order and use its rotation again.
function specAuras.ResetOrder(profile)
    if type(profile) ~= "table" then return end
    if type(profile.specMainOrder) ~= "table" then profile.specMainOrder = {} end
    local owner = profile.orderSpec
    if owner and owner ~= "manual" then
        profile.specMainOrder[owner] = nil
        if specAuras.RotationOrders[owner] then
            ReorderTargets(profile, specAuras.RotationOrders[owner])
        end
    else
        profile.specMainOrder.manual = nil
    end
end

-- Single source of truth for whether a target effect is tracked.
function specAuras.Tracked(profile, spellName)
    if type(profile) ~= "table" then return true end
    local preset = specAuras.PresetValue(profile, spellName)
    -- Your talents (or the chosen tree) set the starting list; the player's
    -- own changes for that spec win.
    if preset ~= nil then
        local override = specAuras.Override(profile, spellName)
        if override ~= nil then return override end
        return preset
    end
    return type(profile.enabled) ~= "table" or profile.enabled[spellName] ~= false
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_LOGIN", "PLAYER_TALENT_UPDATE",
    "ACTIVE_TALENT_GROUP_CHANGED", "CHARACTER_POINTS_CHANGED", "SPELLS_CHANGED",
    "TRAIT_CONFIG_UPDATED" }) do
    pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", specAuras.Invalidate)
