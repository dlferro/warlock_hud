-- Raid Tools settings page: curse assignment warnings and Banish/Fear timers.
WarlockHudOptionsRaidTools = {}

function WarlockHudOptionsRaidTools.Build(context)
    local Panel, Text, Check, Button = context.Panel, context.Text,
        context.Check, context.Button
    local Profile, MarkChanged = context.Profile, context.MarkChanged
    local refreshers = context.refreshers
    local panel = Panel("Warlock HUD - Raid Tools", true)
    local raid = WarlockHudRaidTools

    local function Refresh()
        if raid and raid.Refresh then raid.Refresh() end
    end
    local function Toggle(x, y, label, key, tooltip, needsRebuild)
        Check(panel, x, y, label,
            function() return Profile()[key] ~= false end,
            function(value)
                Profile()[key] = value
                Refresh()
            end, tooltip, needsRebuild or false)
    end

    -- Curse assignment ------------------------------------------------------
    Text(panel, "Curse assignment", 20, -55, "GameFontNormal")
    Text(panel, "Your raid curse. This is the same choice as the Curse column in Group Assignments,",
        20, -77, "GameFontHighlightSmall")
    Text(panel, "so other Warlocks using Warlock HUD see it too.",
        20, -91, "GameFontHighlightSmall")
    local choices = raid and raid.Curses or {}
    local curseChecks = {}
    for index, choice in ipairs(choices) do
        local x = 20 + (index - 1) * 112
        local ok, check = pcall(CreateFrame, "CheckButton", nil, panel, "UIRadioButtonTemplate")
        if not ok or not check then
            check = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
        end
        check:SetPoint("TOPLEFT", panel, "TOPLEFT", x, -112)
        check:SetSize(20, 20)
        Text(panel, choice[2], x + 24, -115, "GameFontHighlight")
        check:SetScript("OnClick", function()
            if raid then raid.SetCurse(choice[1]) end
            for _, refresh in ipairs(refreshers) do refresh() end
        end)
        curseChecks[#curseChecks + 1] = { check = check, key = choice[1] }
    end
    refreshers[#refreshers + 1] = function()
        local current = raid and raid.CurseKey() or "NONE"
        local enabled = Profile().assignmentsEnabled ~= false
        for _, entry in ipairs(curseChecks) do
            entry.check:SetChecked(entry.key == current)
            entry.check:SetEnabled(enabled)
        end
    end

    Toggle(20, -142, "Warn when my curse is missing on my target", "raidCurseWarn",
        "The HUD's Curse slot turns red and pulses while your assigned curse is not on your target. Your own curse, or another Warlock's copy, covers the warning.")
    Toggle(370, -142, "Show another Warlock's copy", "raidCurseOther",
        "When another Warlock already has your assigned curse on the target, the Curse slot shows it with a teal border and OTHER, so you know yours is not needed. Applies after the HUD rebuilds (out of combat).",
        true)
    Toggle(20, -170, "Only in combat", "raidCurseCombatOnly",
        "Warn only while you are in combat.")
    Toggle(370, -170, "Only in a party or raid", "raidCurseGroupOnly",
        "Warn only while you are grouped.")
    local curseStatus = Text(panel, "", 20, -202, "GameFontHighlightSmall")
    curseStatus:SetWidth(680)
    curseStatus:SetJustifyH("LEFT")
    refreshers[#refreshers + 1] = function()
        local status = raid and raid.CurseStatus and raid.CurseStatus()
        if status then
            curseStatus:SetText("|cffffd200Status:|r " .. status)
        else
            curseStatus:SetText("|cff7fff7fStatus:|r the warning is armed for your assigned curse.")
        end
    end

    -- Banish / Fear --------------------------------------------------------
    Text(panel, "Banish, Fear and Soulstone timers", 20, -240, "GameFontNormal")
    Text(panel, "A bar for your current Banish and Fear target, with its raid marker, and a warning before it ends.",
        20, -262, "GameFontHighlightSmall")
    Toggle(20, -284, "Show Banish / Fear timers", "ccEnabled",
        "Starts a timer when your Banish or Fear lands a cast. Uses your rank's duration. If the client lets addons read the combat log, resists and early breaks are shown too.")
    Check(panel, 370, -284, "Lock position",
        function() return Profile().ccLocked == true end,
        function(value)
            Profile().ccLocked = value
            Refresh()
        end, "When unlocked, drag the timer window to move it (out of combat).", false)
    Toggle(20, -312, "Play a sound before it ends", "ccSound",
        "Plays the raid warning sound at the warning time, and when a cast is resisted or breaks early.")
    Toggle(370, -312, "Center-screen warning", "ccScreenWarning",
        "Shows a local raid-warning style message. Nothing is sent to chat.")
    Toggle(20, -340, "Soulstone timer (30 min)", "ccSoulstone",
        "Adds a bar with the name of the player you put a Soulstone on and the time left on it. It is kept across /reload.")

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
    AddSlider("Warn before it ends", "ccWarnSeconds", 1, 15, 1, -378, " sec",
        "The bar turns red and pulses, and the warning plays, this many seconds before the timer runs out.")
    AddSlider("Timer window scale", "ccScale", 50, 200, 10, -413, "%")

    Button(panel, "Test timers", 20, -448, 140, function()
        if raid then raid.Test() end
    end)
    Button(panel, "Reset position", 170, -446, 140, function()
        if raid then raid.ResetPosition() end
    end)
    local ccStatus = Text(panel, "", 20, -483, "GameFontHighlightSmall")
    ccStatus:SetWidth(680)
    ccStatus:SetJustifyH("LEFT")
    refreshers[#refreshers + 1] = function()
        ccStatus:SetText(raid and raid.Status and ("Durations: " .. raid.Status()) or "")
    end
    Text(panel, "Fear can break early from damage. Without combat log access the bar shows when it should end, not when it broke.",
        20, -503, "GameFontDisableSmall")
    if raid then
        -- Assignments can change from the group window or another Warlock.
        local previous = WarlockHudRefreshAssignmentIcons
        if previous then
            hooksecurefunc("WarlockHudRefreshAssignmentIcons", function()
                if panel:IsVisible() then
                    for _, refresh in ipairs(refreshers) do refresh() end
                end
            end)
        end
    end
    return panel
end
