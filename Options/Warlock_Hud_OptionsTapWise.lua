-- TapWise settings page: Life Tap and DoT advice window.
WarlockHudOptionsTapWise = {}

function WarlockHudOptionsTapWise.Build(context)
    local Panel, Text, Check, Button = context.Panel, context.Text,
        context.Check, context.Button
    local Profile, MarkChanged = context.Profile, context.MarkChanged
    local refreshers = context.refreshers
    local panel = Panel("Warlock HUD - TapWise", false)

    Text(panel, "Advice only: it never casts. Shows whether your target lives long enough for each DoT,",
        20, -55, "GameFontHighlightSmall")
    Text(panel, "when Life Tap is safe, and how much mana went into DoTs that were clipped or cut short.",
        20, -71, "GameFontHighlightSmall")

    local function Refresh()
        if WarlockHudTapWise and WarlockHudTapWise.Refresh then WarlockHudTapWise.Refresh() end
    end
    local function Toggle(x, y, label, key, tooltip)
        Check(panel, x, y, label,
            function() return Profile()[key] == true end,
            function(value)
                Profile()[key] = value
                Refresh()
            end, tooltip, false)
    end

    Toggle(20, -100, "Show the TapWise window", "tapwiseEnabled",
        "Turn the whole advice window on or off.")
    Toggle(370, -100, "Lock position", "tapwiseLocked",
        "When unlocked, drag the window to move it (out of combat).")
    Toggle(20, -128, "DoT line (time to die)", "tapwiseShowDots",
        "Estimates how long your target lives and colors each DoT green if it will finish, red if not. Also picks a Bane: Doom when the target outlives it, otherwise Agony. Uses the DoTs your spec tracks.")
    Toggle(370, -128, "Life Tap line", "tapwiseShowTap",
        "Says when a Life Tap is safe, in combat and while resting.")
    Toggle(20, -156, "Wasted mana line", "tapwiseShowWaste",
        "Mana spent on DoT time that never ticked: clipped by a recast or cut short by a death.")
    Toggle(370, -156, "Print a summary after each fight", "tapwiseFightSummary",
        "Prints DoTs cast, cut short, clipped and mana wasted to chat when combat ends.")
    Toggle(20, -184, "Hide when idle", "tapwiseHideWhenIdle",
        "Hide out of combat when you have no hostile target and are ready to pull.")
    Button(panel, "Reset position", 370, -182, 140, function()
        if WarlockHudTapWise then WarlockHudTapWise.ResetPosition() end
    end)

    local function AddSlider(label, key, minimum, maximum, step, y, suffix, tooltip)
        local labelText = Text(panel, label, 20, y, "GameFontHighlight")
        local slider = CreateFrame("Slider", nil, panel, "OptionsSliderTemplate")
        slider:SetSize(200, 17)
        slider:SetPoint("TOPLEFT", panel, "TOPLEFT", 290, y + 2)
        slider:SetMinMaxValues(minimum, maximum)
        slider:SetValueStep(step)
        local valueText = Text(panel, "", 535, y, "GameFontHighlight")
        local function Round(value)
            return math.max(minimum, math.min(maximum,
                math.floor(value / step + 0.5) * step))
        end
        slider:SetScript("OnValueChanged", function(_, value)
            valueText:SetText(Round(value) .. suffix)
        end)
        local function Commit(value)
            value = Round(value)
            if Profile()[key] ~= value then
                Profile()[key] = value
                MarkChanged(false)
                Refresh()
            end
            slider:SetValue(value)
        end
        slider:SetScript("OnMouseUp", function(self) Commit(self:GetValue()) end)
        Button(panel, "-", 258, y + 4, 24, function() Commit(Profile()[key] - step) end)
        Button(panel, "+", 500, y + 4, 24, function() Commit(Profile()[key] + step) end)
        if tooltip then
            local hover = CreateFrame("Frame", nil, panel)
            hover:SetAllPoints(labelText)
            hover:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(label)
                GameTooltip:AddLine(tooltip, 1, 1, 1, true)
                GameTooltip:Show()
            end)
            hover:SetScript("OnLeave", function() GameTooltip:Hide() end)
        end
        refreshers[#refreshers + 1] = function()
            local value = Profile()[key]
            slider:SetValue(value)
            valueText:SetText(value .. suffix)
        end
    end

    Text(panel, "Life Tap thresholds (hover a label for details)", 20, -220, "GameFontNormal")
    AddSlider("In combat: tap when mana below", "tapwiseCombatManaBelow", 10, 100, 5,
        -250, "%", "In combat, suggest Life Tap once your mana drops under this.")
    AddSlider("In combat: keep health above", "tapwiseCombatHealthFloor", 10, 95, 5,
        -285, "%", "In combat, never suggest a tap that would take you below this health.")
    AddSlider("Resting: top up mana below", "tapwiseRestManaBelow", 10, 100, 5,
        -320, "%", "Out of combat, suggest tapping to full when mana is under this.")
    AddSlider("Resting: tap health down to", "tapwiseRestHealthFloor", 5, 95, 5,
        -355, "%", "Out of combat, tap down to about this health, then eat it back.")
    AddSlider("Life Tap cost if unreadable", "tapwiseTapMargin", 1, 40, 1,
        -390, "% HP", "TapWise reads the health cost from your Life Tap rank. This value is used only when it can't.")
    Text(panel, "Window", 20, -425, "GameFontNormal")
    AddSlider("Text size", "tapwiseFontSize", 8, 20, 1, -455, " px")

    Text(panel, "Wasted DoT mana", 20, -490, "GameFontNormal")
    local statsText = Text(panel, "", 20, -512, "GameFontHighlightSmall")
    Button(panel, "Reset stats", 560, -505, 120, function()
        if WarlockHudTapWise then WarlockHudTapWise.ResetStats() end
        statsText:SetText(WarlockHudTapWise and WarlockHudTapWise.StatsText() or "")
    end)
    refreshers[#refreshers + 1] = function()
        statsText:SetText(WarlockHudTapWise and WarlockHudTapWise.StatsText() or "")
    end
    return panel
end
