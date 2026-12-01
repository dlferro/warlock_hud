-- Expiry glow: a pulsing gold border on a Target DoT icon during its last
-- few seconds. The addon never reads the remaining time. It asks the game
-- for the DoT's duration object (by aura instance ID) and lets the game
-- evaluate a colour curve against it; the result only feeds the texture
-- colour. Native aura buttons set their countdown inside the engine, so the
-- duration is looked up on the target rather than hooked from the button.
WarlockHudExpiryGlow = { seconds = 3, status = "not started" }
local glowState = WarlockHudExpiryGlow

local glows = {}
local curve
local function Curve()
    if curve ~= nil then return curve or nil end
    curve = false
    if not C_CurveUtil or not C_CurveUtil.CreateColorCurve or not CreateColor then
        glowState.status = "no colour curve API"
        return nil
    end
    local ok, result = pcall(function()
        local colorCurve = C_CurveUtil.CreateColorCurve()
        local seconds = glowState.seconds
        -- Remaining seconds to colour: visible gold up to the threshold,
        -- transparent just above it.
        colorCurve:AddPoint(0, CreateColor(1, 0.82, 0.1, 1))
        colorCurve:AddPoint(seconds, CreateColor(1, 0.82, 0.1, 1))
        colorCurve:AddPoint(seconds + 0.05, CreateColor(1, 0.82, 0.1, 0))
        colorCurve:AddPoint(86400, CreateColor(1, 0.82, 0.1, 0))
        return colorCurve
    end)
    if ok and result then
        curve = result
        glowState.status = "curve ready"
    else
        glowState.status = "curve failed: " .. tostring(result)
    end
    return curve or nil
end

local function Secret(value) return issecretvalue and issecretvalue(value) end

-- Adds the glow to a native Target DoT button. spellIDs: the ranks that
-- button shows.
function WarlockHudExpiryGlow.Attach(button, cooldown, spellIDs)
    if not Curve() or type(spellIDs) ~= "table" then return end
    local glow = CreateFrame("Frame", nil, button)
    glow:SetPoint("CENTER", button, "CENTER")
    local size = (button:GetWidth() or 32) * 1.7
    glow:SetSize(size, size)
    glow:SetFrameLevel(button:GetFrameLevel() + 5)
    local texture = glow:CreateTexture(nil, "OVERLAY")
    texture:SetAllPoints(glow)
    texture:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    texture:SetBlendMode("ADD")
    texture:SetVertexColor(1, 0.82, 0.1, 0)
    local pulse = glow:CreateAnimationGroup()
    pulse:SetLooping("BOUNCE")
    local fade = pulse:CreateAnimation("Alpha")
    fade:SetFromAlpha(0.35)
    fade:SetToAlpha(1)
    fade:SetDuration(0.4)
    pulse:Play()
    local ids = {}
    for _, id in ipairs(spellIDs) do ids[id] = true end
    glows[#glows + 1] = { button = button, texture = texture, ids = ids }
end

-- Finds each tracked DoT of yours on the target and its duration object.
local function MatchDurations()
    for _, glow in ipairs(glows) do glow.duration = nil end
    if not C_UnitAuras or not C_UnitAuras.GetUnitAuraInstanceIDs
        or not C_UnitAuras.GetAuraDuration then
        glowState.status = "no instance ID API"
        return
    end
    local ok, instanceIDs = pcall(C_UnitAuras.GetUnitAuraInstanceIDs, "target", "HARMFUL|PLAYER")
    if not ok or type(instanceIDs) ~= "table" then
        glowState.status = "instance IDs unavailable: " .. tostring(instanceIDs)
        return
    end
    local secretSpell = false
    for _, instanceID in ipairs(instanceIDs) do
        local okSpell, spellID = pcall(function()
            local aura = C_UnitAuras.GetAuraDataByAuraInstanceID("target", instanceID)
            return aura and aura.spellId
        end)
        if okSpell and spellID ~= nil and Secret(spellID) then
            secretSpell = true
        elseif okSpell and spellID then
            for _, glow in ipairs(glows) do
                if glow.ids[spellID] then
                    local okDuration, duration = pcall(C_UnitAuras.GetAuraDuration,
                        "target", instanceID)
                    if okDuration and duration then glow.duration = duration end
                end
            end
        end
    end
    glowState.lastCount = #instanceIDs
    glowState.secretSpell = secretSpell
end

local function Paint(glow, curveObject)
    local ok, err = pcall(function()
        local color = glow.duration:EvaluateRemainingDuration(curveObject)
        glow.texture:SetVertexColor(color:GetRGBA())
    end)
    if ok then
        glowState.status = "working"
    else
        glow.texture:SetVertexColor(1, 0.82, 0.1, 0)
        glowState.status = "evaluate failed: " .. tostring(err)
    end
end

local updater = CreateFrame("Frame")
local since = 0
updater:SetScript("OnUpdate", function(_, elapsed)
    since = since + elapsed
    if since < 0.15 or #glows == 0 then return end
    since = 0
    local profile = WarlockHudAPI and WarlockHudAPI.GetProfile
        and WarlockHudAPI.GetProfile()
    -- While auras are secret the game refuses these lookups (and flags the
    -- addon as tainted), so stay idle until they are readable again.
    local secret = C_Secrets and C_Secrets.ShouldAurasBeSecret
        and C_Secrets.ShouldAurasBeSecret()
    local enabled = not (profile and profile.expiryGlow == false) and not secret
    if enabled then MatchDurations() end
    local curveObject = Curve()
    for _, glow in ipairs(glows) do
        if enabled and glow.duration and curveObject and glow.button:IsVisible() then
            Paint(glow, curveObject)
        else
            glow.texture:SetVertexColor(1, 0.82, 0.1, 0)
        end
    end
    if glowState.secretSpell and glowState.status ~= "working" then
        glowState.status = "your DoT spell IDs are secret; cannot match icons"
    end
end)

-- Rebuilds recreate the buttons; drop glows whose buttons are gone.
function WarlockHudExpiryGlow.Reset() glows = {} end
