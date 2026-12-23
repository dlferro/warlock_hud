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

    -- Which demon Demonic Sacrifice uses. Only shown once it is learned.
    local function NoSacrifice()
        local checker = C_SpellBook and C_SpellBook.IsSpellKnown or IsPlayerSpell
        local ok, known = pcall(checker or function() return false end, 18788)
        return not (ok and known)
    end
    local sacrifice = b:Under(function() return not NoSacrifice() end)
    sacrifice:Section("Demonic Sacrifice", "Sacrificing the Imp gives +15% Shadow damage; sacrificing the Sayaad gives +15% Fire damage.")
    sacrifice:Row({ type = "dropdown", text = "Sacrifice", menuWidth = 260,
        values = { { key = "auto", label = "Automatic (from talents)" },
            { key = "shadow", label = "Imp (Shadow build, keep the Sayaad)" },
            { key = "fire", label = "Sayaad (Fire build, keep the Imp)" } },
        tooltip = "Which demon the missing-demon steps summon to sacrifice, and which they summon afterwards. Automatic treats more Destruction than Affliction points as Fire, which Demonology builds often fool.",
        get = function() return Profile().sacrificeBuild or "auto" end,
        set = function(value) Profile().sacrificeBuild = value ~= "auto" and value or nil end },
        { type = "spacer" })
    sacrifice:Status(function()
        local api = WarlockHudAPI
        if not (api and api.FireBuild) then return "" end
        local fire = api.FireBuild()
        local text = "Sacrificing the " .. (fire and "Sayaad" or "Imp") .. ", then keeping the "
            .. (fire and "Imp" or "Sayaad") .. " out."
        if not Profile().sacrificeBuild and api.AutoFireBuild then
            text = text .. " Your talents read as a " .. (api.AutoFireBuild() and "Fire" or "Shadow") .. " build."
        end
        return text
    end)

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
