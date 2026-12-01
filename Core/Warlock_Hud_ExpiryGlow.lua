-- Expiry glow: a pulsing gold border on a native aura button during its last
-- few seconds. The addon never reads the remaining time. Blizzard hands the
-- aura's duration object to the button's cooldown; the game evaluates a
-- colour curve against it, and the result only feeds the texture colour, so
-- this keeps working while aura data is secret in combat.
WarlockHudExpiryGlow = { seconds = 3, status = "not started" }
local glowState = WarlockHudExpiryGlow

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

local function Apply(texture, duration, curveObject)
    local ok, err = pcall(function()
        local color = duration:EvaluateRemainingDuration(curveObject)
        texture:SetVertexColor(color:GetRGBA())
    end)
    if not ok then
        texture:SetVertexColor(1, 0.82, 0.1, 0)
        glowState.status = "evaluate failed: " .. tostring(err)
        return false
    end
    glowState.status = "working"
    return true
end

-- Adds the glow to a native aura button that uses `cooldown` for its swipe.
function WarlockHudExpiryGlow.Attach(button, cooldown)
    local curveObject = Curve()
    if not curveObject or not cooldown or not hooksecurefunc then return end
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

    local duration
    pcall(hooksecurefunc, cooldown, "SetCooldownFromDurationObject", function(_, object)
        duration = object
    end)
    pcall(hooksecurefunc, cooldown, "SetCooldown", function(_, start, length)
        if not C_DurationUtil or not C_DurationUtil.CreateDuration then return end
        local ok, object = pcall(function()
            local created = C_DurationUtil.CreateDuration()
            created:SetTimeFromStart(start, length)
            return created
        end)
        duration = ok and object or nil
    end)
    pcall(hooksecurefunc, cooldown, "SetCooldownFromExpirationTime", function(_, expiration, length)
        if not C_DurationUtil or not C_DurationUtil.CreateDuration then return end
        local ok, object = pcall(function()
            local created = C_DurationUtil.CreateDuration()
            created:SetTimeFromEnd(expiration, length)
            return created
        end)
        duration = ok and object or nil
    end)
    pcall(hooksecurefunc, cooldown, "Clear", function() duration = nil end)
    -- Diagnostics for /whud auraprobe: which cooldown setters Blizzard calls.
    glowState.calls = glowState.calls or {}
    for name in pairs(getmetatable(cooldown) and getmetatable(cooldown).__index or {}) do
        if type(name) == "string" and (name:find("^SetCooldown") or name:find("Duration")
            or name == "Clear") then
            pcall(hooksecurefunc, cooldown, name, function()
                glowState.calls[name] = (glowState.calls[name] or 0) + 1
            end)
        end
    end

    local elapsedSince = 0
    glow:SetScript("OnUpdate", function(_, elapsed)
        elapsedSince = elapsedSince + elapsed
        if elapsedSince < 0.1 then return end
        elapsedSince = 0
        local profile = WarlockHudAPI and WarlockHudAPI.GetProfile
            and WarlockHudAPI.GetProfile()
        if not duration or (profile and profile.expiryGlow == false) then
            texture:SetVertexColor(1, 0.82, 0.1, 0)
            return
        end
        if not Apply(texture, duration, curveObject) then duration = nil end
    end)
end
