-- TapWise settings page: the Life Tap signal on the mana bar.
WarlockHudOptionsTapWise = {}

function WarlockHudOptionsTapWise.Build(context)
    local Panel, Profile, MarkChanged = context.Panel, context.Profile, context.MarkChanged
    local refreshers = context.refreshers
    local UI = WarlockHudUI
    local panel = Panel("Grimoire - TapWise", false)
    local b = UI.Builder(panel, -50)

    local function Refresh()
        MarkChanged(false)
        if WarlockHudTapWise and WarlockHudTapWise.Refresh then WarlockHudTapWise.Refresh() end
    end
    local function Toggle(text, key, tooltip)
        return { type = "toggle", text = text, key = key, tooltip = tooltip, onChange = Refresh }
    end
    local function Percent(text, key, minimum, maximum, step, tooltip)
        return { type = "slider", text = text, key = key, min = minimum, max = maximum,
            step = step, tooltip = tooltip, onChange = Refresh }
    end

    b:Note("Shown on the HUD's mana bar. The white tick is your tap line. When your mana is under it, a block after your mana shows what one Life Tap gives, and the Life Tap icon appears at the end of the bar: green to tap, red when your health is too low. Nothing shows while your mana is fine. It never casts. Needs the mana bar (HUD Block page). Smart Life Tap and the other timing cues are on the Advanced features page.")

    -- Everything below needs TapWise on and the mana bar it draws on.
    local function On() return Profile().tapwiseEnabled ~= false and Profile().manaBarEnabled ~= false end
    local function Off() return not On() end
    local on = b:Under(On)
    b:Section("Signal")
    b:Row(Toggle("Show TapWise", "tapwiseEnabled", "Turn the Life Tap signal on the mana bar on or off."),
        { type = "slider", text = "Life Tap icon size", key = "tapwiseIconSize", default = 22, min = 14, max = 48,
          onChange = Refresh, hidden = Off })
    b:Under(function() return Profile().manaBarEnabled == false end)
        :Note("|cffff7a7aThe mana bar is off (HUD Block page), so TapWise has nowhere to show.|r")
    on:Row({ type = "slider", text = "Text size", key = "tapwiseFontSize", default = 10,
            min = 8, max = 20, onChange = Refresh },
        { type = "font", text = "Font", key = "tapwiseFontFace", global = true, onChange = Refresh,
          tooltip = "Global follows the font on the General page." })

    on:Section("In combat")
    on:Row(Percent("Tap below mana %", "tapwiseCombatManaBelow", 10, 100, 5,
            "While you stand and cast, the signal shows once your mana drops under this. It never asks for a tap that would overfill your mana."),
        Percent("Keep health above %", "tapwiseCombatHealthFloor", 10, 95, 5,
            "Never suggest a tap that would leave you under this health. Raise it on fights with heavy raid damage."))
    on:Row(Toggle("Tap while moving", "tapwiseMoveTap",
            "Moving stops your casts, so a tap then costs no casting time: the signal shows as soon as a whole tap fits in your mana bar."),
        { type = "spacer" })

    local function RestOff() return Profile().tapwiseRestAdvice == false end
    local function RestPercent(...)
        local cfg = Percent(...)
        cfg.hidden = RestOff
        return cfg
    end
    on:Section("Between pulls")
    on:Row(Toggle("Advice out of combat", "tapwiseRestAdvice",
            "Out of combat: Life Tap to top up mana, or \"Eat first\" when your health is too low to tap."),
        RestPercent("Tap health down to %", "tapwiseRestHealthFloor", 5, 95, 5,
            "Out of combat, tap until about this health, then eat it back."))
    on:Row(RestPercent("Top up below mana %", "tapwiseRestManaBelow", 10, 100, 5,
            "Out of combat, the signal shows when your mana is under this."),
        { type = "spacer" })

    b:Section("Lifetime stats", "The chat summary after each fight is on the Fight Review page.")
    local statsText = b:Note(" ")
    b:Buttons({ { text = "Reset stats", width = 120, onClick = function()
        if WarlockHudTapWise then WarlockHudTapWise.ResetStats() end
        statsText:SetText(WarlockHudTapWise and WarlockHudTapWise.StatsText() or "")
    end } })
    local adv = WarlockHudOptionsAdvanced(panel, b, nil, On)
    adv:Row(Percent("Tap cost if unreadable (% HP)", "tapwiseTapMargin", 1, 40, 1,
            "TapWise reads the health cost from your Life Tap rank. This value is used only when it can't."),
        { type = "spacer" })
    refreshers[#refreshers + 1] = function()
        statsText:SetText(WarlockHudTapWise and WarlockHudTapWise.StatsText() or "")
    end
    return panel
end
