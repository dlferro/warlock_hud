-- Bane pick: a small badge on the Bane icon in Target DoTs that says which
-- Bane to put on the current target, Bane of Doom or Bane of Agony. Doom
-- pays off only when the target lives long enough (60 s by default), so the
-- pick comes from how long the target has left.
--
-- Forever hides target health from addons in combat, so a classic
-- time-to-die (health lost per second) works only while health is readable.
-- The pick uses, in this order:
--   1. Time to die from target health, while the game shows it.
--   2. Kill times learned from earlier fights: how long this kind of enemy
--      took to die after it entered combat, for your group size. Remaining
--      time = learned kill time - time since it entered combat. This uses
--      only plain timestamps and death checks, never hidden values.
--   3. Bosses never seen before: Doom while their health is above a cutoff
--      (25% by default). The game compares the hidden health with the
--      cutoff through a step curve, and the hidden 0/1 result sets which of
--      the two badges is visible. Lua never learns the health.
--   4. Any other enemy: Agony.
WarlockHudBanePick = {}
local pick = WarlockHudBanePick

local DOOM, AGONY = "Bane of Doom", "Bane of Agony"
local badge, anchorKey
local samples, sampleGUID = {}, nil
local engaged = {} -- GUID -> { start, key, boss }
local bossCache = {} -- GUID -> true/false
local curves = {}
local last = { source = "none" }

local function Profile()
    return WarlockHudAPI and WarlockHudAPI.GetProfile and WarlockHudAPI.GetProfile()
end

local function Plain(value)
    return value ~= nil and not (issecretvalue and issecretvalue(value))
end

local function Read(func, ...)
    if not func then return nil end
    local ok, value = pcall(func, ...)
    if ok and Plain(value) then return value end
end

local function Flag(func, ...)
    local value = Read(func, ...)
    if value == nil then return nil end
    return value and true or false
end

local function Known(name, fallbackID)
    if C_Spell and C_Spell.GetSpellIDForSpellIdentifier then
        local id = Read(C_Spell.GetSpellIDForSpellIdentifier, name)
        if type(id) == "number" then return id end
    end
    if IsPlayerSpell and Flag(IsPlayerSpell, fallbackID) then return fallbackID end
end

-- The pick only makes sense while both Banes are on the player's DoT list.
local function BothTracked(p)
    local spec = WarlockHudSpecAuras
    if not spec or not spec.Tracked then return true end
    return spec.Tracked(p, DOOM) and spec.Tracked(p, AGONY)
end

local function Texture(name, fallback)
    local texture = C_Spell and C_Spell.GetSpellTexture and Read(C_Spell.GetSpellTexture, name)
    return texture or fallback
end

---------------------------------------------------------------------------
-- What the game tells us about an enemy
---------------------------------------------------------------------------
-- "Creature-0-1-2-3-NPCID-SPAWN" -> "npc:NPCID"; players and pets are skipped.
local function EnemyKey(guid, unit)
    if type(guid) ~= "string" then return nil end
    local kind, npc = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)")
    if kind == "Creature" or kind == "Vehicle" then return "npc:" .. npc end
    if kind then return nil end
    local name = unit and Read(UnitName, unit)
    return type(name) == "string" and ("name:" .. name) or nil
end

local function GroupBucket()
    if IsInRaid and IsInRaid() then return "raid" end
    if IsInGroup and IsInGroup() then return "party" end
    return "solo"
end

local function IsBoss(unit, guid)
    if guid and bossCache[guid] ~= nil then return bossCache[guid] end
    local boss
    local classification = Read(UnitClassification, unit)
    if classification == "worldboss" then boss = true end
    local level = Read(UnitLevel, unit)
    if level == -1 then boss = true end
    if UnitIsBossMob and Flag(UnitIsBossMob, unit) then boss = true end
    if guid then
        for index = 1, 5 do
            if Read(UnitGUID, "boss" .. index) == guid then boss = true end
        end
    end
    if boss == nil and (classification ~= nil or level ~= nil) then boss = false end
    if guid and boss ~= nil then bossCache[guid] = boss end
    return boss or false
end

local function Learned()
    local db = WarlockHudDB
    if not db then return nil end
    if type(db.banePickLearned) ~= "table" then db.banePickLearned = {} end
    return db.banePickLearned
end

local function LearnedTime(key)
    local store = key and Learned()
    local entry = store and store[key]
    local seconds = type(entry) == "table" and entry[GroupBucket()]
    return type(seconds) == "number" and seconds or nil
end

local function Learn(entry, seconds)
    local store = Learned()
    if not store or not entry.key or seconds < 5 or seconds > 1800 then return end
    local byGroup = type(store[entry.key]) == "table" and store[entry.key] or {}
    store[entry.key] = byGroup
    local bucket = entry.bucket or GroupBucket()
    local old = byGroup[bucket]
    -- Recent kills count most: gear and group change.
    byGroup[bucket] = type(old) == "number" and (old * 0.5 + seconds * 0.5) or seconds
end

local SCAN_UNITS = { "target", "focus", "mouseover" }
for index = 1, 5 do SCAN_UNITS[#SCAN_UNITS + 1] = "boss" .. index end
for index = 1, 40 do SCAN_UNITS[#SCAN_UNITS + 1] = "nameplate" .. index end

-- Notes when each enemy enters combat and learns its kill time when it dies.
local function Scan(now)
    for _, unit in ipairs(SCAN_UNITS) do
        local guid = Read(UnitGUID, unit)
        if guid then
            local entry = engaged[guid]
            if Flag(UnitIsDead, unit) then
                if entry and not entry.done then
                    entry.done = true
                    Learn(entry, now - entry.start)
                end
            elseif not entry and Flag(UnitAffectingCombat, unit)
                and Flag(UnitCanAttack, "player", unit) then
                local key = EnemyKey(guid, unit)
                if key then
                    engaged[guid] = { start = now, key = key, bucket = GroupBucket() }
                end
            end
        end
    end
end

---------------------------------------------------------------------------
-- Time to die from readable health: least-squares slope over 8 s
---------------------------------------------------------------------------
local function HealthPercent(unit)
    local health, maximum = Read(UnitHealth, unit), Read(UnitHealthMax, unit)
    if type(health) == "number" and type(maximum) == "number" and maximum > 0 then
        return health / maximum * 100
    end
end

local function Sample(now, guid)
    if guid ~= sampleGUID then wipe(samples); sampleGUID = guid end
    local percent = guid and HealthPercent("target")
    if not percent then wipe(samples) return end
    samples[#samples + 1] = { now, percent }
    while #samples > 0 and now - samples[1][1] > 8 do table.remove(samples, 1) end
end

local function SlopeTimeToDie()
    local n = #samples
    if n < 6 or samples[n][1] - samples[1][1] < 2 then return nil end
    local t0 = samples[1][1]
    local st, sp, stt, stp = 0, 0, 0, 0
    for i = 1, n do
        local t, p = samples[i][1] - t0, samples[i][2]
        st, sp, stt, stp = st + t, sp + p, stt + t * t, stp + t * p
    end
    local denom = n * stt - st * st
    if denom == 0 then return nil end
    local slope = (n * stp - st * sp) / denom
    if slope >= 0 then return nil end
    return samples[n][2] / -slope
end

---------------------------------------------------------------------------
-- The pick
---------------------------------------------------------------------------
local function CurvesAvailable()
    return C_CurveUtil and C_CurveUtil.CreateCurve and UnitHealthPercent
        and Enum and Enum.LuaCurveType and Enum.LuaCurveType.Step and true or false
end

local function Curve(threshold, low, high)
    local key = string.format("%.3f:%d:%d", threshold, low, high)
    if curves[key] == nil then
        local ok, curve = pcall(function()
            local c = C_CurveUtil.CreateCurve()
            c:SetType(Enum.LuaCurveType.Step)
            c:AddPoint(0, low)
            c:AddPoint(math.max(0.0001, math.min(1, threshold)), high)
            return c
        end)
        curves[key] = ok and curve or false
    end
    return curves[key] or nil
end

local function Show(doomAlpha, agonyAlpha)
    badge.doom:SetAlpha(doomAlpha)
    badge.agony:SetAlpha(agonyAlpha)
end

-- Decides and shows the pick. Returns false to hide the badge.
local function Decide(p, now)
    local guid = Read(UnitGUID, "target")
    Sample(now, guid)
    local need = p.banePickSeconds or 60
    local ttd = SlopeTimeToDie()
    if ttd then
        last = { source = "health trend", seconds = ttd }
        if ttd >= need then Show(1, 0) else Show(0, 1) end
        return true
    end
    local entry = guid and engaged[guid]
    local key = (entry and entry.key) or EnemyKey(guid, "target")
    local learned = LearnedTime(key)
    if learned then
        local elapsed = entry and (now - entry.start) or 0
        local remaining = learned - elapsed
        last = { source = "learned kill time", seconds = remaining, learned = learned }
        if remaining >= need then Show(1, 0) else Show(0, 1) end
        return true
    end
    if IsBoss("target", guid) then
        local cutoff = (p.banePickBossHealth or 25) / 100
        local readable = HealthPercent("target")
        last = { source = "boss, health cutoff", cutoff = cutoff * 100 }
        if readable then
            if readable / 100 >= cutoff then Show(1, 0) else Show(0, 1) end
            return true
        end
        if CurvesAvailable() then
            local doomCurve, agonyCurve = Curve(cutoff, 0, 1), Curve(cutoff, 1, 0)
            if doomCurve and agonyCurve then
                local okDoom, doom = pcall(UnitHealthPercent, "target", false, doomCurve)
                local okAgony, agony = pcall(UnitHealthPercent, "target", false, agonyCurve)
                if okDoom and okAgony and doom ~= nil and agony ~= nil
                    and pcall(Show, doom, agony) then
                    return true
                end
            end
        end
        last = { source = "boss, health unreadable" }
        Show(1, 0)
        return true
    end
    last = { source = "unknown enemy" }
    Show(0, 1)
    return true
end

local function Update()
    if not badge then return end
    local p = Profile()
    local now = GetTime()
    if InCombatLockdown() or Flag(UnitAffectingCombat, "player") then Scan(now) end
    local show = p and p.banePickEnabled ~= false and anchorKey
        and BothTracked(p) and Known(DOOM, 603) and Known(AGONY, 980)
        and Flag(UnitExists, "target") and Flag(UnitCanAttack, "player", "target")
        and not Flag(UnitIsDead, "target")
    if show then show = Decide(p, now) end
    badge:SetShown(show and true or false)
end

---------------------------------------------------------------------------
-- Badge
---------------------------------------------------------------------------
local function Layer(parent, spellName, fallback, r, g, b)
    local layer = CreateFrame("Frame", nil, parent)
    layer:SetAllPoints(parent)
    local edge = layer:CreateTexture(nil, "BACKGROUND")
    edge:SetAllPoints(layer)
    edge:SetColorTexture(r, g, b, 1)
    local icon = layer:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", layer, "TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", layer, "BOTTOMRIGHT", -1, 1)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    layer.icon, layer.spellName, layer.fallback = icon, spellName, fallback
    return layer
end

-- Called while Target DoTs are built, with the Bane slot's place in the row.
function pick.Attach(anchor, x, iconSize, iconHeight)
    anchorKey = nil
    if not badge then
        badge = CreateFrame("Frame", "WarlockHudBanePickBadge", UIParent)
        badge.doom = Layer(badge, DOOM, 136122, 0.75, 0.1, 0.9)
        badge.agony = Layer(badge, AGONY, 136139, 0.35, 0.85, 0.2)
        badge:Hide()
        local driver, elapsed = CreateFrame("Frame"), 0
        driver:SetScript("OnUpdate", function(_, dt)
            elapsed = elapsed + dt
            if elapsed < 0.25 then return end
            elapsed = 0
            Update()
        end)
        driver:RegisterEvent("PLAYER_REGEN_ENABLED")
        driver:SetScript("OnEvent", function()
            -- Enemies that are still alive left the fight (reset, fled).
            wipe(engaged)
            wipe(bossCache)
        end)
    end
    badge:Hide()
    if not anchor or not x then return end
    iconHeight = iconHeight or iconSize
    local size = math.max(10, math.floor(math.min(iconSize, iconHeight) * 0.5))
    badge:SetParent(anchor)
    badge:SetFrameStrata(anchor:GetFrameStrata())
    badge:SetFrameLevel((tonumber(anchor:GetFrameLevel()) or 1) + 60)
    badge:SetSize(size, size)
    badge:ClearAllPoints()
    -- Top-right corner of the Bane icon, half outside it, clear of the timer.
    badge:SetPoint("CENTER", anchor, "CENTER",
        x + iconSize / 2 - size * 0.2, iconHeight / 2 - size * 0.2)
    for _, layer in ipairs({ badge.doom, badge.agony }) do
        layer.icon:SetTexture(Texture(layer.spellName, layer.fallback))
    end
    anchorKey = true
end

-- /grim banedebug
function pick.Debug()
    local function Show(value)
        if value == nil then return "nil" end
        if not Plain(value) then return "SECRET" end
        return tostring(value)
    end
    local guid = Read(UnitGUID, "target")
    local key = EnemyKey(guid, "target")
    local entry = guid and engaged[guid]
    local lines = {
        "badge=" .. tostring(anchorKey and "placed" or "no Bane slot in Target DoTs")
            .. " doomKnown=" .. tostring(Known(DOOM, 603) ~= nil)
            .. " agonyKnown=" .. tostring(Known(AGONY, 980) ~= nil),
        "target guid=" .. Show(select(2, pcall(UnitGUID, "target")))
            .. " key=" .. tostring(key) .. " group=" .. GroupBucket(),
        "classification=" .. Show(select(2, pcall(UnitClassification, "target")))
            .. " level=" .. Show(select(2, pcall(UnitLevel, "target")))
            .. " boss=" .. tostring(IsBoss("target", guid)),
        "health=" .. Show(select(2, pcall(UnitHealth, "target")))
            .. " curves=" .. tostring(CurvesAvailable()),
        "inCombatFor=" .. (entry and string.format("%.0fs", GetTime() - entry.start) or "not seen")
            .. " learned=" .. (LearnedTime(key) and string.format("%.0fs", LearnedTime(key)) or "none"),
        "pick source=" .. tostring(last.source)
            .. (last.seconds and string.format(" seconds left=%.0f", last.seconds) or "")
            .. (last.cutoff and string.format(" cutoff=%d%%", last.cutoff) or ""),
    }
    return lines
end

function pick.ForgetLearned()
    if WarlockHudDB then WarlockHudDB.banePickLearned = {} end
end
