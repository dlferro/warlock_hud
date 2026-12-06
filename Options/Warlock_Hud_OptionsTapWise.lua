-- TapWise settings page: the Life Tap signal on the mana bar.
WarlockHudOptionsTapWise = {}

function WarlockHudOptionsTapWise.Build(context)
    local Panel, Profile, MarkChanged = context.Panel, context.Profile, context.MarkChanged
    local refreshers = context.refreshers
    local UI = WarlockHudUI
    local panel = Panel("Warlock HUD - TapWise", false)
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

    b:Note("Shown on the HUD's mana bar. The white tick is your tap line. When your mana is under it, a block after your mana shows what one Life Tap gives, and the Life Tap icon appears at the end of the bar: green to tap, red when your health is too low. Nothing shows while your mana is fine. It never casts. Needs the mana bar (HUD Block page).")

    b:Section("Signal")
    b:Row(Toggle("Show TapWise", "tapwiseEnabled", "Turn the Life Tap signal on the mana bar on or off."),
        { type = "slider", text = "Life Tap icon size", key = "tapwiseIconSize", default = 22, min = 14, max = 48,
          onChange = Refresh })
    b:Row({ type = "slider", text = "Text size", key = "tapwiseFontSize", default = 10,
            min = 8, max = 20, onChange = Refresh },
        { type = "font", text = "Font", key = "tapwiseFontFace", global = true, onChange = Refresh,
          tooltip = "Global follows the font on the General page." })

    b:Section("In combat")
    b:Row(Percent("Tap below mana %", "tapwiseCombatManaBelow", 10, 100, 5,
            "While you stand and cast, the signal shows once your mana drops under this. It never asks for a tap that would overfill your mana."),
        Percent("Keep health above %", "tapwiseCombatHealthFloor", 10, 95, 5,
            "Never suggest a tap that would leave you under this health. Raise it on fights with heavy raid damage."))
    b:Row(Toggle("Tap while moving", "tapwiseMoveTap",
            "Moving stops your casts, so a tap then costs no casting time: the signal shows as soon as a whole tap fits in your mana bar."),
        Percent("Tap cost if unreadable (% HP)", "tapwiseTapMargin", 1, 40, 1,
            "TapWise reads the health cost from your Life Tap rank. This value is used only when it can't."))

    b:Section("Between pulls")
    b:Row(Toggle("Advice out of combat", "tapwiseRestAdvice",
            "Out of combat: Life Tap to top up mana, or \"Eat first\" when your health is too low to tap."),
        Percent("Tap health down to %", "tapwiseRestHealthFloor", 5, 95, 5,
            "Out of combat, tap until about this health, then eat it back."))
    b:Row(Percent("Top up below mana %", "tapwiseRestManaBelow", 10, 100, 5,
            "Out of combat, the signal shows when your mana is under this."),
        { type = "spacer" })

    b:Section("Extras")
    b:Row(Toggle("Fight summary in chat", "tapwiseFightSummary",
            "Prints DoTs cast, cut short, clipped and mana wasted to chat when combat ends."),
        { type = "spacer" })
    local statsText = b:Note(" ")
    b:Buttons({ { text = "Reset stats", width = 120, onClick = function()
        if WarlockHudTapWise then WarlockHudTapWise.ResetStats() end
        statsText:SetText(WarlockHudTapWise and WarlockHudTapWise.StatsText() or "")
    end } })
    refreshers[#refreshers + 1] = function()
        statsText:SetText(WarlockHudTapWise and WarlockHudTapWise.StatsText() or "")
    end
    return panel
end
