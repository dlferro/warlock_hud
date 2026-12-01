-- /whud auraprobe: status of the DoT refresh sweep experiment. Read-only.
-- Remove with the experiment once it is validated or dropped.
local function Line(text) print("|cffff7a7aWarlock HUD probe:|r " .. text) end

function WarlockHudAuraProbe()
    local glow = WarlockHudExpiryGlow
    if not glow then
        Line("refresh sweep is not loaded")
        return
    end
    Line("refresh sweep: " .. tostring(glow.status))
    Line("duration bar (out of combat, with your DoT on the target): "
        .. tostring(glow.barReading or "no reading yet"))
end
