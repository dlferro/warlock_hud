-- /whud auraprobe: reports which secret-safe duration APIs this client has,
-- to decide how an "about to expire" animation can be built without reading
-- protected aura timers in Lua. Read-only; prints to chat.
local function Line(text) print("|cffff7a7aWarlock HUD probe:|r " .. text) end

local function Has(path)
    local value = _G
    for part in path:gmatch("[^%.]+") do
        if type(value) ~= "table" then return false end
        value = value[part]
    end
    return value ~= nil
end

local function Methods(object, names)
    local found = {}
    for _, name in ipairs(names) do
        local ok, value = pcall(function() return object[name] end)
        if ok and value ~= nil then found[#found + 1] = name end
    end
    return #found > 0 and table.concat(found, ", ") or "none"
end

function WarlockHudAuraProbe()
    for _, path in ipairs({
        "C_UnitAuras.GetAuraDuration", "C_UnitAuras.GetAuraDataByIndex",
        "C_UnitAuras.GetPlayerAuraBySpellID", "C_CurveUtil.CreateCurve",
        "C_CurveUtil.CreateColorCurve", "C_Secrets.ShouldAurasBeSecret",
        "C_DurationUtil.CreateDuration",
    }) do
        Line(path .. ": " .. (Has(path) and "yes" or "no"))
    end
    local secret = C_Secrets and C_Secrets.ShouldAurasBeSecret
        and C_Secrets.ShouldAurasBeSecret()
    Line("auras secret right now: " .. tostring(secret))

    -- A player buff's duration object, if the API exists.
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", 1, "HELPFUL")
        if ok and type(aura) == "table" then
            local id = aura.auraInstanceID
            Line("first buff instance id readable: "
                .. tostring(not (issecretvalue and issecretvalue(id))))
            if C_UnitAuras.GetAuraDuration and id then
                local okDuration, duration = pcall(C_UnitAuras.GetAuraDuration, "player", id)
                Line("GetAuraDuration: " .. (okDuration and type(duration) or "error"))
                if okDuration and duration then
                    Line("duration methods: " .. Methods(duration, {
                        "EvaluateRemainingDuration", "EvaluateRemainingPercent",
                        "GetRemainingDuration", "IsZero", "HasSecretValues",
                    }))
                end
            end
        else
            Line("no readable player buff to test")
        end
    end

    -- What a native HUD aura button exposes.
    local containers = WarlockHudRowVisibility and WarlockHudRowVisibility.containers or {}
    for _, key in ipairs({ "utility", "procs", "pet" }) do
        local container = containers[key]
        if container and container.GetChildren then
            local child = select(1, container:GetChildren())
            if child then
                Line(key .. " aura button: " .. Methods(child, {
                    "GetAuraInstanceID", "auraInstanceID", "GetAuraData", "GetUnit",
                    "SetDurationCooldown", "GetDurationCooldown", "durationCooldown",
                }))
                break
            end
        end
    end
    if WarlockHudExpiryGlow then
        Line("expiry glow: " .. tostring(WarlockHudExpiryGlow.status)
            .. " (your auras on target: " .. tostring(WarlockHudExpiryGlow.lastCount)
            .. ", spell IDs secret: " .. tostring(WarlockHudExpiryGlow.secretSpell) .. ")")
        local calls = {}
        for name, count in pairs(WarlockHudExpiryGlow.calls or {}) do
            calls[#calls + 1] = name .. "=" .. count
        end
        Line("cooldown calls: " .. (#calls > 0 and table.concat(calls, ", ") or "none"))
    end
    -- Every method a native target aura button offers about auras or time.
    local utility = containers.utility
    local child = utility and utility.GetChildren and select(1, utility:GetChildren())
    if child then
        local names = {}
        local index = getmetatable(child) and getmetatable(child).__index
        for _, source in ipairs({ child, type(index) == "table" and index or {} }) do
            for name in pairs(source) do
                if type(name) == "string" and (name:find("Aura") or name:find("Duration")
                    or name:find("Expir") or name:find("Unit") or name:find("Instance")) then
                    names[#names + 1] = name
                end
            end
        end
        table.sort(names)
        Line("aura button members: " .. (#names > 0 and table.concat(names, ", ") or "none"))
    end
    -- C_UnitAuras functions that deal with durations or instance IDs.
    local names = {}
    for name in pairs(C_UnitAuras or {}) do
        if type(name) == "string" and (name:find("Duration") or name:find("Instance")
            or name:find("Expir")) then names[#names + 1] = name end
    end
    table.sort(names)
    Line("C_UnitAuras time APIs: " .. (#names > 0 and table.concat(names, ", ") or "none"))

    -- Can a secret target DoT still reach a duration object and a curve?
    local tested = false
    for _, spell in ipairs(WarlockHudEffects and WarlockHudEffects.Spells or {}) do
        if tested then break end
        local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, "target", spell.name,
            "HARMFUL|PLAYER")
        if ok and aura ~= nil then
            tested = true
            Line("target " .. spell.name .. ": aura table secret "
                .. tostring(issecretvalue and issecretvalue(aura) or false))
            local okID, id = pcall(function() return aura.auraInstanceID end)
            Line("  instance id: " .. (okID and (issecretvalue and issecretvalue(id)
                and "secret" or tostring(id)) or ("error " .. tostring(id))))
            if okID and id ~= nil and C_UnitAuras.GetAuraDuration then
                local okD, duration = pcall(C_UnitAuras.GetAuraDuration, "target", id)
                Line("  GetAuraDuration: " .. (okD and type(duration) or ("error " .. tostring(duration))))
                if okD and duration and C_CurveUtil and C_CurveUtil.CreateColorCurve then
                    local okE, result = pcall(function()
                        local curve = C_CurveUtil.CreateColorCurve()
                        curve:AddPoint(0, CreateColor(1, 0, 0, 1))
                        curve:AddPoint(60, CreateColor(0, 1, 0, 1))
                        local color = duration:EvaluateRemainingDuration(curve)
                        local texture = UIParent:CreateTexture()
                        texture:SetVertexColor(color:GetRGBA())
                        texture:Hide()
                        return "curve applied to a texture"
                    end)
                    Line("  curve test: " .. (okE and result or ("error " .. tostring(result))))
                end
            end
        end
    end
    if not tested then Line("no DoT of yours on the target to test") end
    Line("done. Please paste these lines into the thread.")
end
