-- Demon settings page: Sayaad pick and the low-health pet alert.
WarlockHudOptionsPetHealth = {}

function WarlockHudOptionsPetHealth.Build(context)
    local Panel, Profile, MarkChanged = context.Panel, context.Profile, context.MarkChanged
    local UI = WarlockHudUI
    local panel = Panel("Grimoire - Demon")
    local b = UI.Builder(panel, -50)

    local function Changed()
        MarkChanged(false)
        if WarlockHudPetHealthWarning and WarlockHudPetHealthWarning.Update then
            WarlockHudPetHealthWarning.Update()
        end
    end

    b:Section("Sayaad")
    b:Row({ type = "dropdown", text = "Summon", key = "sayaadPick", default = "Succubus",
        tooltip = "Succubus and Incubus have separate summon spells and abilities. When you know both, every demon summon (Utility Bar, missing-demon icon, Demonic Sacrifice steps) uses this one.",
        values = { { key = "Succubus", label = "Succubus" }, { key = "Incubus", label = "Incubus" } } },
        { type = "spacer" })

    local function AlertOff() return Profile().petHealthAlertEnabled == false end
    b:Section("Low-health alert", "Flashes the pet frame when your demon is at or below 35% health.")
    b:Row({ type = "toggle", text = "Low-health pet alert", key = "petHealthAlertEnabled", default = true,
            tooltip = "Show the flashing warning around the pet name and health/mana bars.",
            onChange = Changed },
        { type = "color", text = "Alert colour", onChange = Changed, hidden = AlertOff,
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

    local adv = WarlockHudOptionsAdvanced(panel, b, "Advanced: flashing", function() return not AlertOff() end)
    adv:Row({ type = "slider", text = "Flash cycle (sec)", key = "petHealthAlertFrequency", default = 0.5,
            min = 0.15, max = 1, step = 0.05, onChange = Changed,
            tooltip = "Time for one fade direction." },
        { type = "spacer" })
    adv:Row({ type = "slider", text = "Minimum opacity %", key = "petHealthAlertMinAlpha", default = 30,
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
