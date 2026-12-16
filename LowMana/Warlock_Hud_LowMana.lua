-- Low mana warning: a sound and/or a pulsing red mana bar once your mana
-- drops under a line you pick (TapWise page).
--
-- Forever hides your mana in combat (secret values), so the two halves
-- work differently:
--   flash  The game compares your hidden mana % to the line through a step
--          curve and hands back a hidden 0/1, which only goes to SetAlpha
--          on our own frame. Exact, in and out of combat.
--   sound  A sound needs a yes/no that Lua can read, which the game won't
--          give in combat. So in combat Grimoire keeps an estimate: your
--          last readable mana, minus the cost of each spell you cast, plus
--          Life Tap and your casting regen. Exact whenever mana is readable.
-- The flash lives on Grimoire's own mana bar only (no Blizzard frames).
WarlockHudLowMana = {}
local low = WarlockHudLowMana

local SOUNDS = {
    { key = "raidwarning", label = "Raid warning", kit = "RAID_WARNING", id = 8959 },
    { key = "alarm", label = "Alarm clock", kit = "ALARM_CLOCK_WARNING_3", id = 12889 },
    { key = "readycheck", label = "Ready check", kit = "READY_CHECK", id = 8960 },
    { key = "whisper", label = "Whisper", kit = "TELL_MESSAGE", id = 3081 },
}
low.SOUNDS = SOUNDS
local REARM = 5        -- mana % above the line before the sound can play again
local TICK = 0.1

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

local function ManaType() return Enum and Enum.PowerType and Enum.PowerType.Mana or 0 end

function low.Enabled(p)
    p = p or Profile()
    return p and p.lowManaWarn ~= false and true or false
end

function low.Line(p)
    p = p or Profile()
    return (p and tonumber(p.lowManaPercent)) or 20
end

function low.PlaySound(key)
    if not PlaySound then return end
    local p = Profile()
    key = key or (p and p.lowManaSoundKey) or "raidwarning"
    local entry = SOUNDS[1]
    for _, s in ipairs(SOUNDS) do if s.key == key then entry = s break end end
    local kit = SOUNDKIT and SOUNDKIT[entry.kit] or entry.id
    if WarlockHudAlertSound then WarlockHudAlertSound.Play(kit) else pcall(PlaySound, kit, "Master") end
end

---------------------------------------------------------------------------
-- Mana estimate for the sound
---------------------------------------------------------------------------
local maxMana              -- last readable maximum
local estimate             -- mana %, exact when `exact`
local exact = false
local costs = {}           -- spellID -> mana cost, cached while readable

local function ReadPercent()
    local mana, maximum = Read(UnitPower, "player", ManaType()), Read(UnitPowerMax, "player", ManaType())
    if type(maximum) == "number" and maximum > 0 then maxMana = maximum end
    if type(mana) == "number" and type(maximum) == "number" and maximum > 0 then
        return mana / maximum * 100
    end
end

local function Cost(spellID)
    if costs[spellID] == nil then
        local cost = WarlockHudTiming and WarlockHudTiming.ManaCost and WarlockHudTiming.ManaCost(spellID)
        if type(cost) == "number" then costs[spellID] = cost end
    end
    return costs[spellID]
end

local function SpellName(spellID)
    if C_Spell and C_Spell.GetSpellName then return Read(C_Spell.GetSpellName, spellID) end
    return GetSpellInfo and Read(GetSpellInfo, spellID)
end

local function OnCast(spellID)
    if exact or not estimate or not maxMana then return end
    if SpellName(spellID) == "Life Tap" then
        local gain = WarlockHudTapWise and WarlockHudTapWise.TapMana and WarlockHudTapWise.TapMana()
        if gain then estimate = math.min(100, estimate + gain / maxMana * 100) end
        return
    end
    local cost = Cost(spellID)
    if cost and cost > 0 then estimate = math.max(0, estimate - cost / maxMana * 100) end
end

local function Regen(dt)
    if exact or not estimate or not maxMana then return end
    local _, casting = Read(GetManaRegen)
    if type(casting) == "number" and casting > 0 then
        estimate = math.min(100, estimate + casting * dt / maxMana * 100)
    end
end

function low.Estimate() return estimate, exact end

---------------------------------------------------------------------------
-- The flash on the mana bar: holder (shown or not) > gate (hidden 0/1:
-- mana under the line) > pulse (looping alpha animation) > red textures.
---------------------------------------------------------------------------
local flash, curve, curveLine

local function ManaFrame()
    local mana = WarlockHudBars and WarlockHudBars.ManaFrame and WarlockHudBars.ManaFrame()
    if mana and mana.bar and mana.overlay then return mana end
end

local function BuildFlash(mana)
    if flash and flash.mana == mana then return flash end
    local holder = CreateFrame("Frame", nil, mana)
    holder:SetAllPoints(mana)
    holder:SetFrameLevel(mana.overlay:GetFrameLevel() + 1)
    local gate = CreateFrame("Frame", nil, holder)
    gate:SetAllPoints(holder)
    local pulse = CreateFrame("Frame", nil, gate)
    pulse:SetAllPoints(gate)
    local tint = pulse:CreateTexture(nil, "ARTWORK")
    tint:SetPoint("TOPLEFT", mana.bar, "TOPLEFT")
    tint:SetPoint("BOTTOMRIGHT", mana.bar, "BOTTOMRIGHT")
    tint:SetColorTexture(1, 0.1, 0.05, 0.55)
    for _, spec in ipairs({
        { "TOPLEFT", -2, 2, "TOPRIGHT", 2, 0 }, { "BOTTOMLEFT", -2, 0, "BOTTOMRIGHT", 2, -2 },
        { "TOPLEFT", -2, 0, "BOTTOMLEFT", 0, 0 }, { "TOPRIGHT", 0, 0, "BOTTOMRIGHT", 2, 0 },
    }) do
        local edge = pulse:CreateTexture(nil, "OVERLAY")
        edge:SetColorTexture(1, 0.15, 0.1, 1)
        edge:SetPoint("TOPLEFT", mana, spec[1], spec[2], spec[3])
        edge:SetPoint("BOTTOMRIGHT", mana, spec[4], spec[5], spec[6])
    end
    local anim = pulse:CreateAnimationGroup()
    anim:SetLooping("BOUNCE")
    local fade = anim:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0.2)
    fade:SetDuration(0.45)
    holder:SetScript("OnShow", function() anim:Play() end)
    holder:SetScript("OnHide", function() anim:Stop() end)
    holder:Hide()
    flash = { holder = holder, gate = gate, pulse = pulse, anim = anim, mana = mana }
    return flash
end

local function Curve(line)
    if curve and curveLine == line then return curve end
    if not (C_CurveUtil and C_CurveUtil.CreateCurve and Enum and Enum.LuaCurveType) then return nil end
    local ok, made = pcall(function()
        local c = C_CurveUtil.CreateCurve()
        c:SetType(Enum.LuaCurveType.Step)
        c:AddPoint(0, 1)
        c:AddPoint(math.max(0.0001, math.min(1, line / 100)), 0)
        return c
    end)
    curve, curveLine = ok and made or nil, line
    return curve
end

-- Feeds the gate: plain 0/1 when mana is readable, else the curve's hidden 0/1.
local function ApplyGate(f, line, percent)
    if percent then
        f.gate:SetAlpha(percent < line and 1 or 0)
        return true
    end
    local c = Curve(line)
    if not c or not UnitPowerPercent then return false end
    local ok, value = pcall(UnitPowerPercent, "player", ManaType(), false, c)
    if not ok or value == nil then return false end
    return pcall(f.gate.SetAlpha, f.gate, value) and true or false
end

---------------------------------------------------------------------------
-- Driver
---------------------------------------------------------------------------
local armed = true
local testUntil = 0

local function Update(dt)
    local p = Profile()
    local percent = ReadPercent()
    if percent then
        estimate, exact = percent, true
    else
        exact = false
        Regen(dt)
    end
    local inCombat = InCombatLockdown and InCombatLockdown()
    local on = low.Enabled(p)
    local line = low.Line(p)
    local active = on and (inCombat or not p.lowManaCombatOnly)

    -- Sound: once per dip under the line, again after climbing REARM above it.
    if estimate then
        if estimate >= line + REARM then armed = true end
        if active and armed and estimate < line and p.lowManaSound ~= false then
            armed = false
            low.PlaySound()
        elseif active and estimate < line then
            armed = false
        end
    end

    -- Flash.
    local mana = ManaFrame()
    if not mana then return end
    local f = BuildFlash(mana)
    local testing = GetTime() < testUntil
    if testing then
        f.gate:SetAlpha(1)
        f.holder:Show()
    elseif active and p.lowManaFlash ~= false and mana:IsShown() and ApplyGate(f, line, percent) then
        f.holder:Show()
    else
        f.holder:Hide()
    end
end

function low.Test()
    testUntil = GetTime() + 3
    local p = Profile()
    if not p or p.lowManaSound ~= false then low.PlaySound() end
    Update(0)
end

function low.Refresh()
    armed = true
    Update(0)
end

local driver = CreateFrame("Frame")
local elapsed = 0
driver:SetScript("OnUpdate", function(_, dt)
    elapsed = elapsed + dt
    if elapsed < TICK then return end
    local step = elapsed
    elapsed = 0
    Update(step)
end)
driver:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
driver:RegisterEvent("PLAYER_REGEN_DISABLED")
driver:RegisterEvent("PLAYER_REGEN_ENABLED")
driver:SetScript("OnEvent", function(_, event, ...)
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        local _, _, spellID = ...
        if Plain(spellID) and type(spellID) == "number" then OnCast(spellID) end
    elseif event == "PLAYER_REGEN_DISABLED" then
        -- Already under the line as the pull starts: warn now if combat-only
        -- kept it quiet before.
        local p = Profile()
        if p and p.lowManaCombatOnly then armed = true end
    end
    Update(0)
end)

function low.Debug()
    local p = Profile()
    print(string.format("|cff9482c9Grimoire low mana:|r on=%s line=%d%% est=%s exact=%s armed=%s flash=%s sound=%s combatOnly=%s",
        tostring(low.Enabled(p)), low.Line(p), estimate and string.format("%.1f", estimate) or "?",
        tostring(exact), tostring(armed), tostring(p and p.lowManaFlash ~= false),
        tostring(p and p.lowManaSound ~= false), tostring(p and p.lowManaCombatOnly == true)))
end
