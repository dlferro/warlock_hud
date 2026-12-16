-- Raid & Assignments settings page: Group Assignments window, curse assignment warnings and Banish/Fear timers.
WarlockHudOptionsRaidTools = {}

function WarlockHudOptionsRaidTools.Build(context)
    local Panel, Profile, MarkChanged = context.Panel, context.Profile, context.MarkChanged
    local refreshers = context.refreshers
    local UI = WarlockHudUI
    local panel = Panel("Grimoire - Raid & Assignments")
    local raid = WarlockHudRaidTools
    local b = UI.Builder(panel, -50)

    local function Refresh()
        MarkChanged(false)
        if raid and raid.Refresh then raid.Refresh() end
    end
    local function Toggle(text, key, tooltip, needsRebuild)
        return { type = "toggle", text = text, tooltip = tooltip, default = true,
            get = function() return Profile()[key] ~= false end,
            set = function(value) Profile()[key] = value end,
            onChange = needsRebuild and function()
                MarkChanged()
                if raid and raid.Refresh then raid.Refresh() end
            end or Refresh }
    end

    -- Group Assignments window ---------------------------------------------
    b:Section("Group Assignments", "The group window where Warlocks share curse, banish and summon duties.")
    b:Row({ type = "slider", text = "Window scale %", min = 50, max = 100, step = 5, rebuild = false,
            get = function() return math.floor((Profile().assignmentWindowScale or 1) * 100 + 0.5) end,
            set = function(value)
                Profile().assignmentWindowScale = value / 100
                if WarlockHudSetAssignmentWindowScale then
                    WarlockHudSetAssignmentWindowScale(Profile().assignmentWindowScale)
                end
            end },
        { type = "button", text = "Open the window", button = "Group Assignments", width = 160,
            onClick = function() if WarlockHudOpenAssignments then WarlockHudOpenAssignments() end end })

    -- Curse assignment ------------------------------------------------------
    b:Section("Curse assignment", "The same choice as the Curse column in Group Assignments, so other Warlocks using Grimoire see it too.")
    local curseValues = {}
    for _, choice in ipairs(raid and raid.Curses or {}) do
        curseValues[#curseValues + 1] = { key = choice[1], label = choice[2] }
    end
    -- With assignments off (Group Assignments window) there is no curse to
    -- pick or warn about; the status line says how to turn them on.
    local function AssignOn() return Profile().assignmentsEnabled ~= false end
    local curse = b:Under(AssignOn)
    curse:Row({ type = "dropdown", text = "My raid curse", values = curseValues,
            tooltip = "Your raid curse. Other Warlocks using Grimoire see it in Group Assignments.",
            get = function() return raid and raid.CurseKey() or "NONE" end,
            set = function(key) if raid then raid.SetCurse(key) end end,
            onChange = function() for _, refresh in ipairs(refreshers) do refresh() end end },
        Toggle("Warn when it's missing", "raidCurseWarn",
            "The HUD's Curse slot turns red and pulses while your assigned curse is not on your target. Your own curse, or another Warlock's copy, covers the warning."))
    curse:Row(Toggle("Show another Warlock's copy", "raidCurseOther",
            "When another Warlock already has your assigned curse on the target, the Curse slot shows it with a teal border and OTHER, so you know yours is not needed. Applies after the HUD rebuilds (out of combat).",
            true),
        { type = "spacer" })
    b:Status(function()
        local status = raid and raid.CurseStatus and raid.CurseStatus()
        if status then return "|cffffd200Status:|r " .. status end
        return "|cff7fff7fStatus:|r the warning is armed for your assigned curse."
    end, 2)

    -- Banish / Fear --------------------------------------------------------
    b:Section("Banish and Fear timers", "A bar for your current Banish and Fear target, with its raid marker, and a warning before it ends.")
    local function TimersOn() return Profile().ccEnabled ~= false end
    local timers = b:Under(TimersOn)
    b:Row(Toggle("Banish / Fear timers", "ccEnabled",
            "Starts a timer when your Banish or Fear lands a cast. Uses your rank's duration. Forever gives addons no combat log, so a resist or an early break isn't detected: the bar runs to its normal end."),
        { type = "toggle", text = "Lock position", key = "ccLocked", default = false, onChange = Refresh,
            hidden = function() return not TimersOn() end,
            tooltip = "When unlocked, drag the timer window to move it (out of combat)." })
    timers:Row(Toggle("Sound before it ends", "ccSound",
            "Plays the raid warning sound at the warning time. (A resist or early break can't be detected without the combat log.)"),
        Toggle("Center-screen warning", "ccScreenWarning",
            "Shows a local raid-warning style message. Nothing is sent to chat."))
    timers:Row({ type = "slider", text = "Warn before end (sec)", key = "ccWarnSeconds", min = 1, max = 15,
            onChange = Refresh,
            tooltip = "The bar turns red and pulses, and the warning plays, this many seconds before the timer runs out." },
        { type = "slider", text = "Timer window scale %", key = "ccScale", min = 50, max = 200, step = 10,
            onChange = Refresh })
    timers:Buttons({
        { text = "Test timers", width = 140, onClick = function() if raid then raid.Test() end end },
        { text = "Reset position", width = 140, onClick = function()
            if raid then raid.ResetPosition() end
        end },
    })
    timers:Status(function()
        return raid and raid.Status and ("Durations: " .. raid.Status()) or ""
    end, 2)
    timers:Note("|cff9a9aa0Fear can break early from damage. The bar shows when it should end, not when it broke.|r")

    local adv = WarlockHudOptionsAdvanced(panel, b, "Advanced: curse warning", function()
        return AssignOn() and Profile().raidCurseWarn ~= false
    end)
    adv:Row(Toggle("Only in combat", "raidCurseCombatOnly", "Warn only while you are in combat."),
        Toggle("Only in a party or raid", "raidCurseGroupOnly", "Warn only while you are grouped."))

    if raid and WarlockHudRefreshAssignmentIcons then
        -- Assignments can change from the group window or another Warlock.
        hooksecurefunc("WarlockHudRefreshAssignmentIcons", function()
            if panel:IsVisible() then
                for _, refresh in ipairs(refreshers) do refresh() end
            end
        end)
    end
    return panel
end
