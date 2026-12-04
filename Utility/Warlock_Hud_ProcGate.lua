-- Proc gates: some procs only matter while their spell is ready. Decimation
-- (instant Soul Fire) shows only when Soul Fire is off cooldown. The proc
-- lives in its own aura container so the gate can fade just that one; the
-- container is the addon's own frame, so its alpha may change in combat
-- (the native aura buttons inside it may not be touched).
WarlockHudProcGate = {}
local gate = WarlockHudProcGate

local GATED = { decimation = "Soul Fire" }
local containers = {}

-- Spell cooldown state: true on cooldown, false ready, nil unknown. The
-- global cooldown alone does not count.
local function OnCooldown(spellName)
    if not C_Spell or not C_Spell.GetSpellCooldown then return nil end
    local ok, info = pcall(C_Spell.GetSpellCooldown, spellName)
    if not ok or type(info) ~= "table" then return nil end
    local start, duration = info.startTime, info.duration
    if issecretvalue and (issecretvalue(start) or issecretvalue(duration)) then return nil end
    if type(start) ~= "number" or type(duration) ~= "number" then return nil end
    if duration <= 1.5 then return false end
    return start > 0 and start + duration > GetTime()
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
        -- Unknown cooldown state keeps the proc visible.
        local onCooldown = OnCooldown(entry.spell)
        pcall(entry.frame.SetAlpha, entry.frame, onCooldown == true and 0 or 1)
    end
end)

-- Rebuilds make new containers; forget the old ones.
function gate.Reset() containers = {} end
