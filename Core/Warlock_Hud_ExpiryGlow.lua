-- DoT refresh sweep: a gold wash sweeps over a Target DoT icon as it
-- nears its end. Forever hides aura timers from addons in combat, so the
-- addon never reads the remaining time. Instead it gives the native aura
-- button a duration bar, which the engine fills on its own, and shows only
-- the final stretch of that bar through a clipped window on the icon.
--
-- The window is sized so it covers the refresh window: your hasted cast
-- time (or the hasted global cooldown for instants) plus a small buffer,
-- as a share of the DoT's full duration. Cast time and haste are ordinary
-- spell data, not aura data. The full duration comes from the aura while
-- it is readable out of combat, else from the defaults below.
WarlockHudExpiryGlow = { status = "not started", buffer = 0.3 }
local glowState = WarlockHudExpiryGlow

-- Classic base durations in seconds; replaced by what the game reports.
local DEFAULT_DURATIONS = {
    ["Corruption"] = 18, ["Immolate"] = 15, ["Bane of Agony"] = 24,
    ["Bane of Doom"] = 60, ["Bane of Havoc"] = 12, ["Siphon Life"] = 30,
    ["Curse of the Elements"] = 300, ["Curse of Weakness"] = 120,
    ["Curse of Recklessness"] = 120, ["Curse of Tongues"] = 30,
    ["Curse of Exhaustion"] = 12,
    -- Brand lasts 10 s (or ends sooner after the pet's branded attacks).
    ["Demonic Brand"] = 10,
}
-- Effects refreshed by casting a different spell.
local REFRESH_SPELL = { ["Demonic Brand"] = "Searing Pain" }
local learnedDurations = {}
local glows = {}

local function Secret(value) return issecretvalue and issecretvalue(value) end

local function HastedGCD()
    local haste = GetHaste and GetHaste() or 0
    if Secret(haste) or type(haste) ~= "number" then haste = 0 end
    return math.max(1, 1.5 / (1 + haste / 100))
end

-- Seconds before expiry when a refresh cast should start.
local function RefreshWindow(spellName)
    local castSeconds = 0
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, REFRESH_SPELL[spellName] or spellName)
        if ok and type(info) == "table" and type(info.castTime) == "number"
            and not Secret(info.castTime) then
            castSeconds = info.castTime / 1000
        end
    end
    return math.max(castSeconds, HastedGCD()) + glowState.buffer
end

local function FullDuration(spellName)
    return learnedDurations[spellName] or DEFAULT_DURATIONS[spellName]
end

-- Sizes the bar so the clipped window shows its last `share` of travel.
local function Layout(glow)
    local full = FullDuration(glow.spellName)
    local width = glow.button:GetWidth() or 32
    if not full or full <= 0 then glow.clip:Hide() return end
    local share = math.max(0.01, math.min(0.5, RefreshWindow(glow.spellName) / full))
    if glow.vertical then
        glow.bar:SetHeight((glow.button:GetHeight() or width) / share)
    else
        glow.bar:SetWidth(width / share)
    end
    glow.clip:Show()
end

-- Style trial: one look per aura so they can be compared side by side.
local STYLE_BY_SPELL = {
    ["Corruption"] = "spark", ["Immolate"] = "heat", ["Siphon Life"] = "outline",
    ["Bane of Agony"] = "rising", ["Bane of Doom"] = "rising", ["Bane of Havoc"] = "rising",
}

local function Pulse(frame, low)
    local group = frame:CreateAnimationGroup()
    group:SetLooping("BOUNCE")
    local fade = group:CreateAnimation("Alpha")
    fade:SetFromAlpha(low)
    fade:SetToAlpha(1)
    fade:SetDuration(0.35)
    group:Play()
end

-- Dresses the engine-filled bar. Everything is either the bar's fill or
-- anchored to it, so it only shows once the fill reaches the icon.
local function Style(style, clip, bar, button)
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    local fill = bar:GetStatusBarTexture()
    if fill and fill.SetBlendMode then fill:SetBlendMode("ADD") end
    if style == "spark" then
        -- A cast-bar spark rides the fill's leading edge across the icon.
        bar:SetStatusBarColor(1, 0.85, 0.3, 0.15)
        local spark = bar:CreateTexture(nil, "OVERLAY")
        spark:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark")
        spark:SetBlendMode("ADD")
        spark:SetSize(16, (button:GetHeight() or 32) * 2)
        spark:SetPoint("CENTER", fill, "RIGHT")
        Pulse(clip, 0.7)
    elseif style == "heat" then
        -- Hot orange-red wash.
        bar:SetStatusBarColor(1, 0.3, 0.05, 0.8)
        Pulse(clip, 0.45)
    elseif style == "rising" then
        -- Gold rises from the bottom of the icon like liquid.
        bar:SetStatusBarColor(1, 0.78, 0.15, 0.75)
        Pulse(clip, 0.55)
    elseif style == "outline" then
        -- Only the top and bottom edges fill in; the icon stays clear.
        bar:SetStatusBarColor(1, 0.82, 0.1, 0)
        for _, edge in ipairs({ "TOP", "BOTTOM" }) do
            local line = bar:CreateTexture(nil, "OVERLAY")
            line:SetColorTexture(1, 0.82, 0.1, 1)
            line:SetBlendMode("ADD")
            line:SetPoint(edge .. "LEFT", fill, edge .. "LEFT")
            line:SetPoint(edge .. "RIGHT", fill, edge .. "RIGHT")
            line:SetHeight(3)
        end
        Pulse(clip, 0.5)
    else
        -- Pulse: the original bright gold wash.
        bar:SetStatusBarColor(1, 0.78, 0.15, 0.75)
        Pulse(clip, 0.45)
    end
end

-- Adds the sweep to a native Target DoT button.
function WarlockHudExpiryGlow.Attach(button, spellName)
    if not button.SetDurationBar or not spellName or not FullDuration(spellName) then
        return
    end
    local clip = CreateFrame("Frame", nil, button)
    clip:SetAllPoints(button)
    clip:SetClipsChildren(true)
    clip:SetFrameLevel(button:GetFrameLevel() + 4)
    local style = STYLE_BY_SPELL[spellName] or "pulse"
    local vertical = style == "rising"
    local bar = CreateFrame("StatusBar", nil, clip)
    if vertical then
        -- Fills upward; the window is the top end, so it rises from the
        -- icon's bottom edge.
        bar:SetOrientation("VERTICAL")
        bar:SetPoint("TOPLEFT", clip, "TOPLEFT")
        bar:SetPoint("TOPRIGHT", clip, "TOPRIGHT")
    else
        bar:SetPoint("TOPRIGHT", clip, "TOPRIGHT")
        bar:SetPoint("BOTTOMRIGHT", clip, "BOTTOMRIGHT")
    end
    Style(style, clip, bar, button)
    local ok, err = pcall(button.SetDurationBar, button, bar)
    if not ok then
        glowState.status = "SetDurationBar failed: " .. tostring(err)
        clip:Hide()
        return
    end
    local glow = { button = button, clip = clip, bar = bar, spellName = spellName,
        vertical = vertical, style = style }
    glows[#glows + 1] = glow
    Layout(glow)
    glowState.status = "attached"
end

-- While auras are readable, learn each DoT's real full duration.
local function Learn()
    if InCombatLockdown() or (C_Secrets and C_Secrets.ShouldAurasBeSecret
        and C_Secrets.ShouldAurasBeSecret()) then return end
    if not C_UnitAuras or not C_UnitAuras.GetAuraDataBySpellName then return end
    for _, glow in ipairs(glows) do
        local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, "target",
            glow.spellName, "HARMFUL|PLAYER")
        if ok and type(aura) == "table" and not Secret(aura)
            and type(aura.duration) == "number" and not Secret(aura.duration)
            and aura.duration > 0 then
            if learnedDurations[glow.spellName] ~= aura.duration then
                learnedDurations[glow.spellName] = aura.duration
                Layout(glow)
            end
        end
    end
end

local function Refresh()
    local profile = WarlockHudAPI and WarlockHudAPI.GetProfile
        and WarlockHudAPI.GetProfile()
    local enabled = not (profile and profile.expiryGlow == false)
    for _, glow in ipairs(glows) do
        if enabled then Layout(glow) else glow.clip:Hide() end
    end
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "UNIT_SPELL_HASTE", "SPELLS_CHANGED", "PLAYER_TARGET_CHANGED",
    "UNIT_AURA", "PLAYER_REGEN_ENABLED" }) do
    pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function(_, event, unit)
    if event == "UNIT_AURA" and unit ~= "target" then return end
    if event == "UNIT_SPELL_HASTE" and unit ~= "player" then return end
    Learn()
    Refresh()
end)

-- Rebuilds recreate the buttons; drop glows whose buttons are gone.
function WarlockHudExpiryGlow.Reset() glows = {} end
WarlockHudExpiryGlow.Refresh = Refresh
