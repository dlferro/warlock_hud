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
          disabled = NotInCombat, onChange = Refresh,
          tooltip = "Show the window only during combat while it is enabled. Saved immediately." })

    b:Section("Clicking rows")
    b:Row({ type = "toggle", text = "Clickable rows", key = "multiDotClickable", default = true,
            disabled = NotInCombat, onChange = Refresh,
            tooltip = "Click a row to target that enemy, right-click to focus it. Your focus gets a row at the top. In this mode the window lists enemies with a visible nameplate (unengaged ones dimmed), because the game only lets clickable rows follow simple rules in combat." },
        { type = "toggle", text = "DoT click-casts", key = "multiDotClickCasts", default = true,
          disabled = function() return NotInCombat() or Profile().multiDotClickable == false end,
          onChange = Refresh,
          tooltip = "Shift-click casts Corruption and Ctrl-click casts your spec's second spread DoT (Immolate for Destruction, Bane of Agony otherwise) on that enemy, without changing your target." })

    b:Section("Combat information")
    b:Row({ type = "toggle", text = "Threat indicator", key = "multiDotThreatIndicator", default = true,
            disabled = NotInCombat, onChange = Refresh,
            tooltip = "Personal threat: LOW / MED / HIGH. A grey dash means unavailable." },
        { type = "toggle", text = "Predicted DoT damage", key = "multiDotDamageEnabled", default = true,
          onChange = Refresh, tooltip = "Approximate remaining DoT damage on each row. Damage is estimated." })
    b:Row({ type = "toggle", text = "DoT icons", key = "multiDotShowIcons", default = true, onChange = Refresh,
            tooltip = "Hide or show the native DoT icons in each row. Visual changes wait until safe." },
        { type = "spacer" })

    b:Section("Appearance")
    b:Row(Percent("Window scale", "multiDotWindowScale", 50, Refresh),
        Percent("Background opacity", "multiDotBackgroundAlpha", 0, Appearance))
    b:Row(Percent("Border opacity", "multiDotBorderAlpha", 0, Appearance),
        { type = "spacer" })
    b:Row({ type = "slider", text = "Label size", key = "fontMultiTargetSize", default = 10, min = 8, max = 18 },
        { type = "slider", text = "Countdown size", key = "fontMultiTargetTimerSize", default = 10, min = 8, max = 24 })
    b:Row({ type = "font", text = "Font", key = "multiTargetFontFace", global = true,
            tooltip = "Global follows the font on the General page." },
        { type = "spacer" })
    b:Buttons({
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

    b:Section("Controls & limitations")
    b:Note("Move or resize outside combat. In combat, target through the world or standard controls.")
    b:Note("Available DoT timers are native. Last-seen rows may remain briefly; aura data can be protected.")
    b:Note("Brand follows Target DoTs. Rows show health and a 20% marker. Damage colors: Corruption amber, Bane violet, Siphon teal, Immolate red.")
    b:Note("Timer decimals follow Target DoTs (Timer milliseconds).")
end
