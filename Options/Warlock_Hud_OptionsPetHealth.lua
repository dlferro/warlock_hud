-- Pet health warning settings page.
WarlockHudOptionsPetHealth = {}

function WarlockHudOptionsPetHealth.Build(context)
    local Panel, Profile, MarkChanged = context.Panel, context.Profile, context.MarkChanged
    local UI = WarlockHudUI
    local panel = Panel("Warlock HUD - Pet Health Alert")
    local b = UI.Builder(panel, -50)

    local function Changed()
        MarkChanged(false)
        if WarlockHudPetHealthWarning and WarlockHudPetHealthWarning.Update then
            WarlockHudPetHealthWarning.Update()
        end
    end

    b:Note("Flashes the pet frame when your demon is at or below 35% health.")
    b:Section("Alert")
    b:Row({ type = "toggle", text = "Low-health pet alert", key = "petHealthAlertEnabled", default = true,
            tooltip = "Show the flashing warning around the pet name and health/mana bars.",
            onChange = Changed },
        { type = "color", text = "Alert colour", onChange = Changed,
            getColor = function()
                local p = Profile()
                return p.petHealthAlertColorR or 1, p.petHealthAlertColorG or 0.015,
                    p.petHealthAlertColorB or 0.015
            end,
            setColor = function(r, g, b2)
                local p = Profile()
                p.petHealthAlertColorR, p.petHealthAlertColorG, p.petHealthAlertColorB = r, g, b2
            end,
            resetColor = function()
                local p = Profile()
                p.petHealthAlertColorR, p.petHealthAlertColorG, p.petHealthAlertColorB = nil, nil, nil
            end })

    b:Section("Flash", "Flash cycle is the time for one fade direction. Opacity stays between the minimum and maximum.")
    b:Row({ type = "slider", text = "Flash cycle (sec)", key = "petHealthAlertFrequency", default = 0.5,
            min = 0.15, max = 1, step = 0.05, onChange = Changed,
            tooltip = "Time for one fade direction." },
        { type = "spacer" })
    b:Row({ type = "slider", text = "Minimum opacity %", key = "petHealthAlertMinAlpha", default = 30,
            min = 5, max = 100, onChange = function()
                local p = Profile()
                if p.petHealthAlertMinAlpha > p.petHealthAlertMaxAlpha then
                    p.petHealthAlertMaxAlpha = p.petHealthAlertMinAlpha
                end
                Changed()
            end },
        { type = "slider", text = "Maximum opacity %", key = "petHealthAlertMaxAlpha", default = 100,
            min = 5, max = 100, onChange = function()
                local p = Profile()
                if p.petHealthAlertMaxAlpha < p.petHealthAlertMinAlpha then
                    p.petHealthAlertMinAlpha = p.petHealthAlertMaxAlpha
                end
                Changed()
            end })
    return panel
end
