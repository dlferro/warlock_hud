-- DoT Bars settings page. The panel is created by Options/Warlock_Hud_Options.lua.
WarlockHudOptionsMultiTarget = {}

function WarlockHudOptionsMultiTarget.Build(context)
    local multiDotPanel = context.multiDotPanel
    local Profile = context.Profile
    local UI = WarlockHudUI
    local b = UI.Builder(multiDotPanel, -50)

    local function Refresh()
        if WarlockHudMultiTarget then WarlockHudMultiTarget.Refresh() end
        if WarlockHudMultiTargetBars then WarlockHudMultiTargetBars.Refresh() end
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

    local function Bars() return Profile().multiDotStyle ~= "icons" end
    local function Window() return not Bars() end

    b:Note("Your DoTs on up to 16 enemies. Bars: each dotted enemy's name, health and a draining bar per DoT, stacked on screen with no window. Icons: the window with a row per engaged enemy.")

    b:Section("DoT Bars")
    b:Row({ type = "toggle", text = "Show DoT Bars", key = "multiDotEnabled", disabled = NotInCombat,
            tooltip = "Turn the DoT bars (or the window) on or off. Saved immediately.", onChange = Refresh },
        { type = "toggle", text = "Hide outside combat", key = "multiDotHideOutOfCombat",
          disabled = NotInCombat, onChange = Refresh, hidden = function() return not WindowOn() end,
          tooltip = "Show it only during combat. Saved immediately." })

    -- The rest applies only while it is on.
    local on = b:Under(WindowOn)
    on:Row({ type = "dropdown", text = "Style", disabled = NotInCombat, onChange = Refresh,
            values = { { key = "bars", label = "Bars (no window)" }, { key = "icons", label = "Icons (window)" } },
            get = function() return Profile().multiDotStyle == "icons" and "icons" or "bars" end,
            set = function(value) Profile().multiDotStyle = value end,
            tooltip = "Bars: Warlock Kit style. Every enemy with your DoTs on it gets a plate and a draining bar per DoT; the stack closes up as DoTs and enemies drop off. Move it in move mode (/grim move) or Edit Mode. Icons: the DoT Bars window, a row per engaged enemy with DoT icons, threat and predicted damage." },
        { type = "spacer" })

    on:Section("Clicking")
    on:Row({ type = "toggle", text = "Clickable", key = "multiDotClickable", default = true,
            disabled = NotInCombat, onChange = Refresh,
            tooltip = "Bars: click an enemy's bars to cast on it without changing your target (set each mouse button below); Shift-click targets it, Shift-right-click focuses it. Window: click a row to target, right-click to focus." },
        { type = "toggle", text = "DoT click-casts", key = "multiDotClickCasts", default = true,
          disabled = NotInCombat,
          hidden = function() return Profile().multiDotClickable == false or Bars() end,
          onChange = Refresh,
          tooltip = "Shift-click casts Corruption and Ctrl-click casts your spec's second spread DoT (Immolate for Destruction, Bane of Agony otherwise) on that enemy, without changing your target." })
    -- Bars: what each mouse button casts on the mob.
    local function ClickDropdown(button)
        return { type = "dropdown", text = button.label, disabled = NotInCombat, onChange = Refresh,
            hidden = function() return Profile().multiDotClickable == false or not Bars() end,
            values = WarlockHudMultiTargetBars.ClickChoices,
            get = function()
                local set = type(Profile().dotBarsClick) == "table" and Profile().dotBarsClick[button.key]
                return set or "default"
            end,
            set = function(value)
                local p = Profile()
                if type(p.dotBarsClick) ~= "table" then p.dotBarsClick = {} end
                p.dotBarsClick[button.key] = value ~= "default" and value or nil
            end,
            tooltip = "Cast on that enemy without changing your target. Default: "
                .. (button.key == "LeftButton" and "Corruption"
                    or button.key == "RightButton" and "Bane of Agony (Immolate for Destruction)"
                    or "target it") .. "." }
    end
    local clicks = WarlockHudMultiTargetBars.ClickButtons
    on:Row(ClickDropdown(clicks[1]), ClickDropdown(clicks[2]))
    on:Row(ClickDropdown(clicks[3]), { type = "spacer" })

    local bars = b:Under(function() return WindowOn() and Bars() end)
    bars:Section("Bars")
    bars:Row({ type = "slider", text = "Width", key = "dotBarsWidth", default = 220, min = 140, max = 400,
            disabled = NotInCombat, onChange = Refresh,
            tooltip = "Width of each enemy's plate and bars. Rebuilds the bars out of combat." },
        { type = "slider", text = "Bar height", key = "multiDotBarHeight", default = 14, min = 10, max = 24,
          disabled = NotInCombat, onChange = Refresh,
          tooltip = "Height of each DoT bar. Rebuilds the bars out of combat." })
    bars:Row({ type = "dropdown", text = "Bar order", disabled = NotInCombat, onChange = Refresh,
            values = { { key = "order", label = "Target DoTs order" }, { key = "soonest", label = "Soonest to run out first" } },
            get = function() return Profile().multiDotBarSort == "soonest" and "soonest" or "order" end,
            set = function(value) Profile().multiDotBarSort = value end,
            tooltip = "Target DoTs order: the order of your Target DoTs row, each DoT in its own colour. Soonest to run out first: the game sorts the bars by time left, so they share one colour." },
        { type = "slider", text = "Bar indent", key = "dotBarsIndent", default = 12, min = 0, max = 40,
          disabled = NotInCombat, onChange = Refresh,
          tooltip = "How far each enemy's DoT bars sit in from the left edge of its name strip. Rebuilds the bars out of combat." })
    bars:Buttons({
        { text = "Test", width = 90, tooltip = "Show pretend enemies with names, health and draining DoT bars, so you can see the layout and place it with no mobs around. Click again to stop; combat stops it too. Also /grimbars test. They also show in move mode.",
          onClick = function() WarlockHudMultiTargetBars.ToggleTesting() end },
        { text = "Move everything", width = 140, tooltip = "Move mode: drag the DoT Bars box (and the rest of the HUD). Also /grim move.",
          onClick = function() if WarlockHudPlace then WarlockHudPlace.SetActive(true) end end },
        { text = "Reset position", width = 130, onClick = function()
            if InCombatLockdown() then return end
            WarlockHudMultiTargetBars.ResetPosition()
        end },
    })
    bars:Note("Enemy nameplates must be on: an enemy shows once its nameplate does and your DoT is on it. Timers are the game's own.")

    local window = b:Under(function() return WindowOn() and Window() end)
    window:Section("Combat information")
    window:Row({ type = "toggle", text = "Threat indicator", key = "multiDotThreatIndicator", default = true,
            disabled = NotInCombat, onChange = Refresh,
            tooltip = "Personal threat: LOW / MED / HIGH. A grey dash means unavailable." },
        { type = "toggle", text = "Predicted DoT damage", key = "multiDotDamageEnabled", default = true,
          onChange = Refresh, tooltip = "Approximate remaining DoT damage on each row. Damage is estimated." })
    window:Row({ type = "toggle", text = "DoT icons", key = "multiDotShowIcons", default = true, onChange = Refresh,
            tooltip = "Hide or show the native DoT icons in each row. Visual changes wait until safe." },
        { type = "spacer" })

    window:Section("Appearance")
    window:Row(Percent("Window scale", "multiDotWindowScale", 50, Refresh),
        { type = "font", text = "Font", key = "multiTargetFontFace", global = true,
            tooltip = "Global follows the font on the General page." })
    window:Row({ type = "slider", text = "Label size", key = "fontMultiTargetSize", default = 10, min = 8, max = 18 },
        { type = "slider", text = "Countdown size", key = "fontMultiTargetTimerSize", default = 10, min = 8, max = 24 })
    window:Buttons({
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
    window:Note("Move or resize the window outside combat. Timers are the game's own; rows can linger briefly after an enemy dies. Damage colours: Corruption amber, Bane violet, Siphon teal, Immolate red.")

    local adv = WarlockHudOptionsAdvanced(multiDotPanel, b, nil, function() return WindowOn() and Window() end)
    adv:Row(Percent("Background opacity", "multiDotBackgroundAlpha", 0, Appearance),
        Percent("Border opacity", "multiDotBorderAlpha", 0, Appearance))
end
