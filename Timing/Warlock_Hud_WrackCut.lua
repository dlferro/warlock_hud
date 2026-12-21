-- Wrack cut early: a short red cue (in the expiry warning stack) when you
-- stop a Wrack channel well before its end with no reason to.
--
-- Reasons that count, checked over the 1.6 s after Wrack stops:
--   moving        you were moving (or started within half a second)
--   redot         your next cast was a DoT or curse that was due (under 3 s
--                 left on your target, or not up), so you broke it to recast
--   window        Wrack stopped inside one of its free windows (no bonus
--                 tick lost; the Wrack page explains windows)
--   Shadow Trance an instant Shadow Bolt right after
--   target        your target died or you changed targets
-- Anything else with at least the set seconds left gets the cue. Fight
-- Review counts every cut channel separately.
WarlockHudWrackCut = {}
local W = WarlockHudWrackCut

local DECIDE_AFTER = 1.6
local DOTS = { ["Corruption"] = true, ["Bane of Agony"] = true, ["Bane of Doom"] = true,
    ["Immolate"] = true, ["Siphon Life"] = true, ["Curse of the Elements"] = true,
    ["Curse of Weakness"] = true, ["Curse of Recklessness"] = true, ["Curse of Tongues"] = true }

local wrack        -- { ends, state, target }
local pending      -- { at, left, reason, target, dueAtStop }
local started = { name = nil, at = 0 } -- your last cast with a cast time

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

local function SpellNameOf(spellID)
    return C_Spell and Read(C_Spell.GetSpellName, spellID) or (GetSpellInfo and Read(GetSpellInfo, spellID))
end

local function Moving()
    local speed = GetUnitSpeed and Read(GetUnitSpeed, "player")
    if type(speed) == "number" and speed > 0 then return true end
    return IsFalling and Read(IsFalling) == true or false
end

local function ChannelEnd()
    if not UnitChannelInfo then return nil end
    local ok, name, _, _, _, endMS, _, _, spellID = pcall(UnitChannelInfo, "player")
    if not ok then return nil end
    local isWrack = (Plain(spellID) and WarlockHudCastTicks and spellID == WarlockHudCastTicks.WrackID)
        or (Plain(name) and name == "Wrack")
    if not isWrack then return nil end
    if Plain(endMS) and type(endMS) == "number" then return endMS / 1000 end
    return GetTime() + 6
end

-- Seconds left on each of your DoTs on your target, from your casts.
local function DotsLeft()
    local left = {}
    local T = WarlockHudTiming
    if T and T.TargetDots then
        for _, dot in ipairs(T.TargetDots()) do left[dot.name] = dot.left end
    end
    return left
end

local function InWindow(state, now)
    local M = WarlockHudCastTicks
    if not (state and M and M.Gaps and M.BonusTicks) then return false end
    local ok, gaps = pcall(function() return M.Gaps(state, M.BonusTicks(state)) end)
    if not ok or type(gaps) ~= "table" then return false end
    for _, gap in ipairs(gaps) do
        if now >= gap[1] and now <= gap[2] then return true end
    end
    return false
end

local function Enabled(p)
    p = p or Profile()
    return p ~= nil and p.pullWrackCut ~= false and WarlockHudScopeOK(p.pullWrackCutScope or "raid")
end

local function Cue(left)
    local alert = WarlockHudExpiryAlert
    if not (alert and alert.Push) then return end
    local icon = C_Spell and Read(C_Spell.GetSpellTexture, "Wrack") or 136243
    alert.Push("wrackcut", icon, "Wrack cut early: let it finish", 3, "warn",
        string.format("%.1fs lost", left))
end
W.Cue = Cue

local function Decide()
    local cut = pending
    pending = nil
    if not cut or cut.reason then return end
    if Moving() then return end
    Cue(cut.left)
end

local function OnStop()
    local state = wrack
    wrack = nil
    if not state or not Enabled() then return end
    local now = GetTime()
    local left = (state.ends or now) - now
    local p = Profile()
    local minimum = math.max(0.5, math.min(4, tonumber(p and p.pullWrackCutSeconds) or 1))
    if left < minimum then return end
    local reason
    if Moving() then reason = "moving" end
    local guid = Read(UnitGUID, "target")
    if Read(UnitIsDead, "target") == true or Read(UnitExists, "target") ~= true
        or (state.target and guid and guid ~= state.target) then
        reason = reason or "target"
    end
    local M = WarlockHudCastTicks
    local ticks = state.ticks or (M and M.Channel and M.Channel()) or nil
    if not reason and InWindow(ticks, now) then reason = "window" end
    pending = { at = now, left = left, reason = reason, dots = DotsLeft() }
    C_Timer.After(DECIDE_AFTER, Decide)
    C_Timer.After(0.5, function()
        if pending and not pending.reason and Moving() then pending.reason = "moving" end
    end)
end

-- A cast after the stop: a due DoT or an instant Shadow Bolt is a reason.
local function OnCast(name, instant)
    if not pending or pending.reason or type(name) ~= "string" then return end
    if DOTS[name] then
        local left = pending.dots[name]
        if left == nil or left < 3 + 1.5 then pending.reason = "redot" end
    elseif name == "Shadow Bolt" and instant then
        pending.reason = "trance"
    elseif name == "Life Tap" then
        -- Tapping mid-Wrack is never a reason; the cue stays.
    end
end

local events = CreateFrame("Frame")
events:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_START", "player")
events:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_UPDATE", "player")
events:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player")
events:RegisterUnitEvent("UNIT_SPELLCAST_START", "player")
events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
events:SetScript("OnEvent", function(_, event, ...)
    if event == "UNIT_SPELLCAST_CHANNEL_START" then
        local ends = ChannelEnd()
        if ends then
            local M = WarlockHudCastTicks
            wrack = { ends = ends, target = Read(UnitGUID, "target"),
                ticks = M and M.Channel and M.Channel() or nil }
        else
            wrack = nil
        end
    elseif event == "UNIT_SPELLCAST_CHANNEL_UPDATE" then
        if wrack then
            wrack.ends = ChannelEnd() or wrack.ends
            local M = WarlockHudCastTicks
            wrack.ticks = M and M.Channel and M.Channel() or wrack.ticks
        end
    elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        OnStop()
    elseif event == "UNIT_SPELLCAST_START" then
        local _, _, spellID = ...
        if Plain(spellID) and type(spellID) == "number" then
            local name = SpellNameOf(spellID)
            started.name, started.at = name, GetTime()
            OnCast(name, false)
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local _, _, spellID = ...
        if Plain(spellID) and type(spellID) == "number" then
            local name = SpellNameOf(spellID)
            local hardCast = started.name == name and GetTime() - started.at < 5
            OnCast(name, not hardCast)
            started.name = nil
        end
    end
end)
