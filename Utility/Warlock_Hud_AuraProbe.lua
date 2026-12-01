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
        Line("expiry glow: " .. tostring(WarlockHudExpiryGlow.status))
    end
    Line("done. Please paste these lines into the thread.")
end
