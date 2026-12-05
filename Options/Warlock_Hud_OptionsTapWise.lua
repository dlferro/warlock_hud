-- TapWise settings page: Life Tap and DoT advice window.
WarlockHudOptionsTapWise = {}

function WarlockHudOptionsTapWise.Build(context)
    local Panel, Text, Button = context.Panel, context.Text, context.Button
    local Profile, MarkChanged = context.Profile, context.MarkChanged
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

    b:Note("Advice only: it never casts. Shows whether your target lives long enough for each DoT, when Life Tap is safe, and how much mana went into DoTs that were clipped or cut short.")

    b:Section("Window")
    b:Row(Toggle("Show TapWise", "tapwiseEnabled", "Turn the whole advice window on or off."),
        Toggle("Lock position", "tapwiseLocked", "When unlocked, drag the window to move it (out of combat)."))
    b:Row(Toggle("Hide when idle", "tapwiseHideWhenIdle",
            "Hide out of combat when you have no hostile target and are ready to pull."),
        { type = "button", text = "Position", button = "Reset", width = 90, onClick = function()
            if WarlockHudTapWise then WarlockHudTapWise.ResetPosition() end
        end })
    b:Row({ type = "slider", text = "Text size", key = "tapwiseFontSize", default = 10,
            min = 8, max = 20, onChange = Refresh },
        { type = "font", text = "Font", key = "tapwiseFontFace", global = true, onChange = Refresh,
          tooltip = "Global follows the font on the General page." })

    b:Section("Lines")
    b:Row(Toggle("DoT line (time to die)", "tapwiseShowDots",
            "Estimates how long your target lives and colors each DoT green if it will finish, red if not. Also picks a Bane: Doom when the target outlives it, otherwise Agony. Uses the DoTs your spec tracks."),
        Toggle("Life Tap line", "tapwiseShowTap", "Says when a Life Tap is safe, in combat and while resting."))
    b:Row(Toggle("Wasted mana line", "tapwiseShowWaste",
            "Mana spent on DoT time that never ticked: clipped by a recast or cut short by a death."),
        Toggle("Fight summary in chat", "tapwiseFightSummary",
            "Prints DoTs cast, cut short, clipped and mana wasted to chat when combat ends."))

    b:Section("Life Tap thresholds")
    b:Row(Percent("Combat: tap below mana %", "tapwiseCombatManaBelow", 10, 100, 5,
            "In combat, suggest Life Tap once your mana drops under this."),
        Percent("Combat: keep health %", "tapwiseCombatHealthFloor", 10, 95, 5,
            "In combat, never suggest a tap that would take you below this health."))
    b:Row(Percent("Resting: top up below mana %", "tapwiseRestManaBelow", 10, 100, 5,
            "Out of combat, suggest tapping to full when mana is under this."),
        Percent("Resting: tap health to %", "tapwiseRestHealthFloor", 5, 95, 5,
            "Out of combat, tap down to about this health, then eat it back."))
    b:Row(Percent("Tap cost if unreadable (% HP)", "tapwiseTapMargin", 1, 40, 1,
            "TapWise reads the health cost from your Life Tap rank. This value is used only when it can't."),
        { type = "spacer" })

    b:Section("Wasted DoT mana")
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
