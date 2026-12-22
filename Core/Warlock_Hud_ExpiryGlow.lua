-- DoT refresh pulse: a pulsing gold glow on a Target DoT icon during its
-- refresh window. Forever hides aura timers from addons in combat, so the
-- addon never reads the remaining time. It gives the native aura button a
-- duration bar, which the engine fills on its own, and masks the glow to
-- that fill. The bar is placed so the fill crosses the icon in a moment
-- exactly when the refresh window opens, then keeps covering it.
--
-- The refresh window is your hasted cast time (or the hasted global
-- cooldown for instants) plus a small buffer. Cast time and haste are
-- ordinary spell data, not aura data. The full duration comes from the
-- aura while it is readable out of combat, else from the defaults below.
WarlockHudExpiryGlow = { status = "not started", buffer = 0.3, minimum = 2.5 }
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
    -- At least 2.5 s, so there is time to react; longer when a hasted cast
    -- needs it.
    return math.max(glowState.minimum, math.max(castSeconds, HastedGCD()) + glowState.buffer)
end

WarlockHudExpiryGlow.RefreshSeconds = RefreshWindow

-- The spell's own tooltip states its duration ("over 18 sec", "for 10
-- sec", "lasts 2 min"), including Forever's values. It is spell data, not
-- aura data, so it is readable in combat.
local describedDurations = {}
local function DescribedDuration(spellName)
    if describedDurations[spellName] ~= nil then
        return describedDurations[spellName] or nil
    end
    describedDurations[spellName] = false
    if not C_Spell or not C_Spell.GetSpellDescription then return nil end
    local ok, text = pcall(C_Spell.GetSpellDescription, spellName)
    if not ok or type(text) ~= "string" or Secret(text) then return nil end
    -- First "over/for/lasts N sec|min" in the text; amounts like "for 10
    -- Fire damage" are skipped because their unit is not a time.
    for _, lead in ipairs({ "over", "for", "lasts" }) do
        for number, unit in text:gmatch(lead .. " (%d+%.?%d*) (%a+)") do
            local value, word = tonumber(number), unit:lower()
            if value and (word:find("^sec") or word:find("^min")) then
                if word:find("^min") then value = value * 60 end
                describedDurations[spellName] = value
                return value
            end
        end
    end
    return nil
end

local function FullDuration(spellName)
    return learnedDurations[spellName] or DescribedDuration(spellName)
        or DEFAULT_DURATIONS[spellName]
end
-- Advanced timing cues (Timing/Warlock_Hud_Timing.lua) use the same durations.
WarlockHudExpiryGlow.Duration = FullDuration

-- /grim glowdebug: what each DoT glow is using. "/grim glowdebug bar"
-- toggles showing the engine's raw duration bar across each DoT icon.
function WarlockHudExpiryGlow.Debug(option)
    if option == "bar" then
        if InCombatLockdown() then
            print("|cffff7a7aGrimoire glow:|r toggle the raw bar out of combat.")
            return
        end
        glowState.rawBar = not glowState.rawBar
        for _, glow in ipairs(glows) do pcall(WarlockHudExpiryGlow.Layout, glow, true) end
        print("|cffff7a7aGrimoire glow:|r raw duration bar "
            .. (glowState.rawBar and "shown (red fill across each DoT icon)" or "hidden"))
        return
    end
    local lines = {}
    for _, glow in ipairs(glows) do
        local name = glow.spellName
        local source = learnedDurations[name] and "aura"
            or DescribedDuration(name) and "tooltip" or "default"
        lines[#lines + 1] = string.format("%s: full %.1fs (%s), window %.2fs, layout %s",
            name, FullDuration(name) or -1, source, RefreshWindow(name),
            glow.needsLayout and "pending" or "done")
    end
    if #lines == 0 then lines[1] = "no DoT icons created yet; cast a DoT first" end
    for _, line in ipairs(lines) do print("|cffff7a7aGrimoire glow:|r " .. line) end
end

-- How long the glow takes to appear once the refresh window starts.
local FADE_IN = 0.15

-- Places the bar so its filling edge crosses the icon in FADE_IN seconds,
-- starting exactly when the refresh window opens. Past that point the fill
-- covers the whole icon, so the masked glow stays fully visible until the
-- DoT ends.
-- Native aura buttons and their children become forbidden to addon code
-- in combat, so layout only runs out of combat and never reads sizes back.
-- The game can lock a native aura button (and the bar given to it) out of
-- combat too, e.g. when it recycles the button: every call on it then
-- throws. Such a glow is dropped and never touched again.
local function Forbidden(glow)
    for _, frame in ipairs({ glow.bar, glow.clip, glow.button }) do
        if frame and frame.IsForbidden and frame:IsForbidden() then return true end
    end
    return false
end

local function Layout(glow, atCreation)
    if InCombatLockdown() and not atCreation then return end
    if glow.dead or Forbidden(glow) then glow.dead = true return end
    local full = FullDuration(glow.spellName)
    local width = glow.width or 32
    if not full or full <= 0 or width <= 0 then glow.clip:Hide() return end
    local window = math.min(RefreshWindow(glow.spellName), full)
    local barWidth = width * full / FADE_IN
    local start = barWidth * (1 - window / full)
    if glowState.rawBar then
        -- Debug: show the engine's bar across the icon, unscaled, in red.
        barWidth, start = width, 0
        glow.bar:SetStatusBarColor(1, 0.1, 0.1, 0.55)
    else
        glow.bar:SetStatusBarColor(1, 1, 1, 0)
    end
    glow.bar:ClearAllPoints()
    glow.bar:SetPoint("TOPLEFT", glow.clip, "TOPLEFT", -start, 0)
    glow.bar:SetPoint("BOTTOMLEFT", glow.clip, "BOTTOMLEFT", -start, 0)
    glow.bar:SetWidth(barWidth)
    glow.clip:SetAlpha(1)
    glow.needsLayout = false
    glow.clip:Show()
end

WarlockHudExpiryGlow.Layout = Layout

-- Adds the pulse to a native Target DoT button.
function WarlockHudExpiryGlow.Attach(button, spellName)
    if not button.SetDurationBar or not spellName or not FullDuration(spellName) then
        return
    end
    -- The clip is larger than the icon so the glow's outer halo shows.
    local clip = CreateFrame("Frame", nil, button)
    -- Target DoTs icons can be shorter than wide; the glow follows their shape.
    local buttonWidth = button:GetWidth() or 32
    local buttonHeight = button:GetHeight() or buttonWidth
    local size = buttonWidth * 2.1
    clip:SetSize(size, buttonHeight * 2.1)
    clip:SetPoint("CENTER", button, "CENTER")
    clip:SetClipsChildren(true)
    clip:SetFrameLevel(button:GetFrameLevel() + 4)
    local bar = CreateFrame("StatusBar", nil, clip)
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    bar:SetStatusBarColor(1, 1, 1, 0)
    local fill = bar:GetStatusBarTexture()
    -- Same look as the proc icons: a pulsing orange button border, kept at
    -- the proc proportions (52 px around a 32 px icon).
    local glowTexture = bar:CreateTexture(nil, "OVERLAY")
    glowTexture:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    glowTexture:SetBlendMode("ADD")
    glowTexture:SetVertexColor(1, 0.72, 0.12, 1)
    -- A touch larger than the proc ratio so the ring clears the DoT icon's
    -- own border and covers the whole button.
    local glowSize = buttonWidth * 1.9
    glowTexture:SetSize(glowSize, buttonHeight * 1.9)
    glowTexture:SetPoint("CENTER", button, "CENTER")
    -- Show the glow only where the engine's fill has reached. Outside the
    -- mask must stay black (CLAMP wrapping showed the glow everywhere, so it
    -- was on for the whole DoT). The mask is the addon's own 1024 px white
    -- texture: stretched across the long fill, an 8 px texture blurred its
    -- leading edge over hundreds of pixels, which rounded and shrank the
    -- glow. It also reaches above and below the fill so the glow is not
    -- trimmed vertically.
    if not bar.CreateMaskTexture or not fill then
        glowState.status = "mask textures unavailable"
        clip:Hide()
        return
    end
    local mask = bar:CreateMaskTexture()
    mask:SetTexture("Interface\\AddOns\\Warlock_Hud\\Textures\\MaskWhite",
        "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetPoint("TOPLEFT", fill, "TOPLEFT", 0, glowSize)
    mask:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT", 0, -glowSize)
    glowTexture:AddMaskTexture(mask)
    local group = bar:CreateAnimationGroup()
    group:SetLooping("BOUNCE")
    local fade = group:CreateAnimation("Alpha")
    fade:SetFromAlpha(0.25)
    fade:SetToAlpha(1)
    fade:SetDuration(0.45)
    group:Play()
    local ok, err = pcall(button.SetDurationBar, button, bar)
    if not ok then
        glowState.status = "SetDurationBar failed: " .. tostring(err)
        clip:Hide()
        return
    end
    local glow = { button = button, clip = clip, bar = bar, spellName = spellName,
        width = size }
    glows[#glows + 1] = glow
    -- Auras often first appear in combat; the new frames can still be laid
    -- out here. If that fails, the next out-of-combat refresh fixes it.
    if not pcall(Layout, glow, true) then glow.clip:SetAlpha(0) glow.needsLayout = true end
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
                if not glow.dead and not pcall(Layout, glow) then glow.dead = true end
            end
        end
    end
end

local function Refresh()
    if InCombatLockdown() then return end
    describedDurations = {}
    local profile = WarlockHudAPI and WarlockHudAPI.GetProfile
        and WarlockHudAPI.GetProfile()
    local enabled = not (profile and profile.expiryGlow == false)
    for index = #glows, 1, -1 do
        local glow = glows[index]
        if not glow.dead then
            local ok = pcall(function()
                if enabled then Layout(glow) else glow.clip:Hide() end
            end)
            if not ok then glow.dead = true end
        end
        if glow.dead then table.remove(glows, index) end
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
