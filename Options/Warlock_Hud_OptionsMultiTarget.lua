-- Multi-Target DoTs settings page. The panel is created by Options/Warlock_Hud_Options.lua.
WarlockHudOptionsMultiTarget = {}

function WarlockHudOptionsMultiTarget.Build(context)
    local multiDotPanel = context.multiDotPanel
    local Profile = context.Profile
    local UI = WarlockHudUI
    local b = UI.Builder(multiDotPanel, -50)

    local function Refresh()
        if WarlockHudMultiTarget then WarlockHudMultiTarget.Refresh() end
    end
    local function Appearance()
        if WarlockHudMultiTarget then WarlockHudMultiTarget.UpdateAppearance() end
    end
    local function NotInCombat() return InCombatLockdown() end
    local function WindowOn() return Profile().multiDotEnabled ~= false end
    -- Settings stored as 0-1 fractions, shown as percent.
    local function Percent(text, key, minimum, onChange, tooltip)
        return { type = "slider", text = text, min = minimum, max = 100, step = 5,
            tooltip = tooltip, disabled = NotInCombat,
            get = function()
                return math.floor(((Profile()[key] or 1) * 100) / 5 + 0.5) * 5
            end,
            set = function(value) Profile()[key] = value / 100 end,
            onChange = onChange }
    end

    b:Note("Track up to 16 engaged enemies from available nameplates and group targets.")

    b:Section("Window")
    b:Row({ type = "toggle", text = "Enable window", key = "multiDotEnabled", disabled = NotInCombat,
            tooltip = "Enable or disable the window outside combat. Saved immediately.", onChange = Refresh },
        { type = "toggle", text = "Hide outside combat", key = "multiDotHideOutOfCombat",
          disabled = NotInCombat, onChange = Refresh, hidden = function() return not WindowOn() end,
          tooltip = "Show the window only during combat while it is enabled. Saved immediately." })

    -- The rest applies only while the window is on.
    local on = b:Under(WindowOn)
    on:Section("Clicking rows")
    on:Row({ type = "toggle", text = "Clickable rows", key = "multiDotClickable", default = true,
            disabled = NotInCombat, onChange = Refresh,
            tooltip = "Click a row to target that enemy, right-click to focus it. Your focus gets a row at the top. In this mode the window lists enemies with a visible nameplate (unengaged ones dimmed), because the game only lets clickable rows follow simple rules in combat." },
        { type = "toggle", text = "DoT click-casts", key = "multiDotClickCasts", default = true,
          disabled = NotInCombat, hidden = function() return Profile().multiDotClickable == false end,
          onChange = Refresh,
          tooltip = "Shift-click casts Corruption and Ctrl-click casts your spec's second spread DoT (Immolate for Destruction, Bane of Agony otherwise) on that enemy, without changing your target." })

    on:Section("Combat information")
    on:Row({ type = "toggle", text = "Threat indicator", key = "multiDotThreatIndicator", default = true,
            disabled = NotInCombat, onChange = Refresh,
            tooltip = "Personal threat: LOW / MED / HIGH. A grey dash means unavailable." },
        { type = "toggle", text = "Predicted DoT damage", key = "multiDotDamageEnabled", default = true,
          onChange = Refresh, tooltip = "Approximate remaining DoT damage on each row. Damage is estimated." })
    local function Bars() return Profile().multiDotStyle ~= "icons" end
    on:Section("DoT display")
    on:Row({ type = "dropdown", text = "Style", disabled = NotInCombat, onChange = Refresh,
            values = { { key = "bars", label = "Bars" }, { key = "icons", label = "Icons" } },
            get = function() return Profile().multiDotStyle == "icons" and "icons" or "bars" end,
            set = function(value) Profile().multiDotStyle = value end,
            tooltip = "Bars: a draining bar for each of your DoTs under the enemy, with its name and time left. Icons: a small icon per DoT beside the name, as before. Rows stay clickable either way; changing it rebuilds the window out of combat." },
        { type = "toggle", text = "DoT icons", key = "multiDotShowIcons", default = true, onChange = Refresh,
          hidden = Bars,
          tooltip = "Hide or show the native DoT icons in each row. Visual changes wait until safe." })
    on:Row({ type = "slider", text = "Bar height", key = "multiDotBarHeight", default = 14, min = 10, max = 24,
            disabled = NotInCombat, onChange = Refresh, hidden = function() return not Bars() end,
            tooltip = "Height of each DoT bar. Rebuilds the window out of combat." },
        { type = "dropdown", text = "Bar order", disabled = NotInCombat, onChange = Refresh,
          hidden = function() return not Bars() end,
          values = { { key = "order", label = "Target DoTs order" }, { key = "soonest", label = "Soonest to run out first" } },
          get = function() return Profile().multiDotBarSort == "soonest" and "soonest" or "order" end,
          set = function(value) Profile().multiDotBarSort = value end,
          tooltip = "Target DoTs order: the order of your Target DoTs row, each DoT in its own colour. Soonest to run out first: the game sorts the bars by time left, so they share one colour." })

    on:Section("Appearance")
    on:Row(Percent("Window scale", "multiDotWindowScale", 50, Refresh),
        { type = "font", text = "Font", key = "multiTargetFontFace", global = true,
            tooltip = "Global follows the font on the General page." })
    on:Row({ type = "slider", text = "Label size", key = "fontMultiTargetSize", default = 10, min = 8, max = 18 },
        { type = "slider", text = "Countdown size", key = "fontMultiTargetTimerSize", default = 10, min = 8, max = 24 })
    on:Buttons({
        { text = "Reset position", width = 130, onClick = function()
            if InCombatLockdown() then return end
            Profile().multiDotX, Profile().multiDotY = nil, nil
            Refresh()
        end },
        { text = "Reset size", width = 110, onClick = function()
            if InCombatLockdown() then return end
            Profile().multiDotScale = 1
            Profile().multiDotWindowScale = 1
            Profile().multiDotWidth, Profile().multiDotHeight = 420, 420
            Refresh()
        end },
    })
    on:Note("Move or resize the window outside combat. Timers are the game's own; rows can linger briefly after an enemy dies. Damage colours: Corruption amber, Bane violet, Siphon teal, Immolate red.")

    local adv = WarlockHudOptionsAdvanced(multiDotPanel, b, nil, WindowOn)
    adv:Row(Percent("Background opacity", "multiDotBackgroundAlpha", 0, Appearance),
        Percent("Border opacity", "multiDotBorderAlpha", 0, Appearance))
end
