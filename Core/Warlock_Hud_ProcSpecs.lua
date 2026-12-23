-- Proc settings per dual spec. The profile's proc fields always hold the
-- active spec's settings, so the HUD, previews and Procs page read them as
-- before. profile.procSpecs keeps each spec's copy, and a spec switch stores
-- the current ones and loads the other's. Keyed to the game's spec slot
-- (1 or 2), not the talent trees, so two builds in one tree stay apart.
-- Alert sounds, the icon row's position and its order are shared.
WarlockHudProcSpecs = {}
local procSpecs = WarlockHudProcSpecs

local SINGLE = { "procStyle", "procArtTimer", "procSize", "procOverlayScale" }
local PER_PROC = { "enabled", "procArt", "procArtColor", "procArtX", "procArtY", "procArtScale" }

local function ProcKeys()
    return WarlockHudPlayerEffects and WarlockHudPlayerEffects.ProcKeys or {}
end

-- How many specs the character has, or nil when the client doesn't say.
local function SpecCount()
    local getters = {}
    if C_SpecializationInfo and C_SpecializationInfo.GetNumSpecGroups then
        getters[#getters + 1] = C_SpecializationInfo.GetNumSpecGroups
    end
    if GetNumSpecGroups then getters[#getters + 1] = GetNumSpecGroups end
    if GetNumTalentGroups then getters[#getters + 1] = GetNumTalentGroups end
    for _, getter in ipairs(getters) do
        local ok, count = pcall(getter)
        if ok and (not issecretvalue or not issecretvalue(count))
            and type(count) == "number" and count > 0 then
            return count
        end
    end
end

-- Flat keys ("2:procArt:nightfall"): duplicating a profile copies only one
-- level of tables, so nested ones would be shared between the two profiles.
local function Save(profile, store, group)
    local prefix = group .. ":"
    store[prefix .. "saved"] = true
    for _, field in ipairs(SINGLE) do store[prefix .. field] = profile[field] end
    for _, field in ipairs(PER_PROC) do
        local values = type(profile[field]) == "table" and profile[field] or {}
        for _, key in ipairs(ProcKeys()) do
            store[prefix .. field .. ":" .. key] = values[key]
        end
    end
end

local function Load(profile, store, group)
    local prefix = group .. ":"
    for _, field in ipairs(SINGLE) do
        local value = store[prefix .. field]
        if value ~= nil then profile[field] = value end
    end
    for _, field in ipairs(PER_PROC) do
        if type(profile[field]) ~= "table" then profile[field] = {} end
        for _, key in ipairs(ProcKeys()) do
            profile[field][key] = store[prefix .. field .. ":" .. key]
        end
    end
end

-- Puts the active spec's proc settings in the profile. Returns true when
-- they were switched. Does nothing while the active spec is unknown.
function procSpecs.Apply(profile)
    if type(profile) ~= "table" then return false end
    local group = WarlockHudSpecAuras.ActiveGroup()
    if not group then return false end
    if type(profile.procSpecs) ~= "table" then profile.procSpecs = {} end
    local store, current = profile.procSpecs, profile.procSpecActive
    if current ~= 1 and current ~= 2 then
        -- First run: both specs start from the settings in use now. With one
        -- spec so far, the second copies them when it is first used.
        profile.procSpecActive = group
        if SpecCount() ~= 1 then Save(profile, store, 3 - group) end
        return false
    end
    if current == group then return false end
    Save(profile, store, current)
    if store[group .. ":saved"] then Load(profile, store, group) end
    profile.procSpecActive = group
    return true
end

-- The Procs page's line about which spec is being edited.
function procSpecs.StatusText()
    local group = WarlockHudSpecAuras.ActiveGroup()
    if not group or SpecCount() == 1 then return "" end
    return "Editing procs for |cffffd100dual spec " .. group .. "|r (active). Dual spec " .. (3 - group)
        .. " keeps its own; switch to it to change them. Sounds are shared by both."
end
