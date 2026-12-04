-- Proc gates: some procs only matter while their spell is ready. Decimation
-- (instant Soul Fire) shows only when Soul Fire is off cooldown. The proc
-- lives in its own aura container so the gate can fade just that one; the
-- container is the addon's own frame, so its alpha may change in combat
-- (the native aura buttons inside it may not be touched).
WarlockHudProcGate = {}
local gate = WarlockHudProcGate

local GATED = { decimation = "Soul Fire" }
local containers = {}

local function Secret(value) return issecretvalue and issecretvalue(value) end

-- The known rank's spell ID; cooldown lookups by name can miss ranks.
local function SpellID(spellName)
    if not C_Spell or not C_Spell.GetSpellIDForSpellIdentifier then return spellName end
    local ok, id = pcall(C_Spell.GetSpellIDForSpellIdentifier, spellName)
    if ok and type(id) == "number" and not Secret(id) then return id end
    return spellName
end

-- Spell cooldown state: true on cooldown, false ready, nil unknown. The
-- global cooldown alone does not count. Also reports how it was read.
local function OnCooldown(spellName)
    if not C_Spell or not C_Spell.GetSpellCooldown then return nil, "no API" end
    local spell = SpellID(spellName)
    local ok, info = pcall(C_Spell.GetSpellCooldown, spell)
    if not ok or type(info) ~= "table" then return nil, "no data" end
    local start, duration = info.startTime, info.duration
    if not Secret(start) and not Secret(duration)
        and type(start) == "number" and type(duration) == "number" then
        if duration <= 1.5 then return false, "ready (or GCD)" end
        return start > 0 and start + duration > GetTime(), "times"
    end
    -- isActive is also true during the global cooldown, so casting anything
    -- would hide the proc; with secret times, leave it to the curve, which
    -- ignores the last 1.6 s.
    return nil, "secret"
end
gate.OnCooldown = OnCooldown

-- When the cooldown is secret, let the game evaluate it: a curve turns the
-- remaining cooldown into an alpha (0 while more than 1.6 s remain, so the
-- GCD is ignored), applied without the addon reading it.
local alphaCurve
local function CurveAlpha(frame, spellName)
    if not C_Spell or not C_Spell.GetSpellCooldownDuration or not C_CurveUtil then return false end
    if alphaCurve == nil then
        alphaCurve = false
        local ok, curve = pcall(function()
            local created = C_CurveUtil.CreateCurve()
            created:AddPoint(0, 1)
            created:AddPoint(1.6, 1)
            created:AddPoint(1.65, 0)
            created:AddPoint(86400, 0)
            return created
        end)
        if ok then alphaCurve = curve end
    end
    if not alphaCurve then return false end
    return pcall(function()
        local duration = C_Spell.GetSpellCooldownDuration(SpellID(spellName))
        frame:SetAlpha(duration:EvaluateRemainingDuration(alphaCurve))
    end)
end

-- The container a proc's slot goes into.
function gate.ContainerFor(key, procAuras)
    local spellName = GATED[key]
    if not spellName or not procAuras then return procAuras end
    local container = CreateFrame("AuraContainer", nil, procAuras:GetParent(),
        "CustomAuraContainerTemplate")
    if not container or type(container.AddAuraSlot) ~= "function" then return procAuras end
    container:SetFrameStrata(procAuras:GetFrameStrata())
    container:SetFrameLevel(procAuras:GetFrameLevel())
    container:SetPoint("CENTER", procAuras, "CENTER")
    container:SetSize(1, 1)
    container:SetUnit("player")
    container:Show()
    containers[#containers + 1] = { frame = container, spell = spellName }
    if C_Timer and C_Timer.After then
        C_Timer.After(0, function() pcall(container.UpdateAllAuras, container) end)
    end
    return container
end

local ticker = CreateFrame("Frame")
local since = 0
ticker:RegisterUnitEvent("UNIT_AURA", "player")
ticker:SetScript("OnEvent", function()
    for _, entry in ipairs(containers) do
        if entry.frame:IsShown() then pcall(entry.frame.UpdateAllAuras, entry.frame) end
    end
end)
ticker:SetScript("OnUpdate", function(_, elapsed)
    since = since + elapsed
    if since < 0.1 or #containers == 0 then return end
    since = 0
    for _, entry in ipairs(containers) do
        local onCooldown, how = OnCooldown(entry.spell)
        entry.how = how
        if onCooldown == nil then
            -- Secret: try the game-evaluated alpha; failing that, stay visible.
            if CurveAlpha(entry.frame, entry.spell) then
                entry.how = "curve"
            else
                pcall(entry.frame.SetAlpha, entry.frame, 1)
            end
        else
            pcall(entry.frame.SetAlpha, entry.frame, onCooldown and 0 or 1)
        end
    end
end)

-- /whud procgate: how each gate reads its spell right now.
function gate.Debug()
    if #containers == 0 then
        print("|cffff7a7aWarlock HUD:|r no gated procs built (Decimation not tracked?)")
    end
    for _, entry in ipairs(containers) do
        local state, how = OnCooldown(entry.spell)
        print("|cffff7a7aWarlock HUD:|r " .. entry.spell .. " on cooldown: " .. tostring(state)
            .. " (" .. tostring(how) .. "), last used: " .. tostring(entry.how)
            .. ", proc alpha: " .. tostring(entry.frame:GetAlpha()))
    end
end

-- Rebuilds make new containers; forget the old ones.
function gate.Reset() containers = {} end
