-- General addon behavior settings page.
WarlockHudOptionsGeneral = {}

function WarlockHudOptionsGeneral.Build(context)
    local api, general = context.api, context.general
    local Profile, MarkChanged = context.Profile, context.MarkChanged
    local refreshers = context.refreshers
    local UI = WarlockHudUI
    local b = UI.Builder(general, -50)

    -- Settings stored in profile.enabled[key], where nil means on.
    local function EnabledFlag(text, key, tooltip, after)
        return { type = "toggle", text = text, tooltip = tooltip,
            get = function() return Profile().enabled[key] ~= false end,
            set = function(value)
                if value then Profile().enabled[key] = nil else Profile().enabled[key] = false end
            end,
            onChange = function()
                if after then after() end
                MarkChanged(false)
            end }
    end

    b:Section("Addon")
    b:Row({ type = "toggle", text = "Enable on this character",
            tooltip = "Settings remain available while the HUD is off. The visual rebuild waits until combat and aura protection allow it safely.",
            get = function() return api.IsAddonEnabled() end,
            set = function(value) api.SetAddonEnabled(value) end },
        { type = "spacer" })

    b:Section("Font")
    b:Row({ type = "font", text = "Global font", key = "fontFace",
            tooltip = "Used by all addon text. Each section with text can pick its own font instead; those default to this one." },
        { type = "spacer" })

    b:Section("Display behavior", "Hidden rows still appear during combat and Edit Mode.")
    local rows = {
        { "main", "Target DoTs" }, { "utility", "Cooldowns" },
        { "consumes", "Consumes", function() return WarlockHudOptionsModes.Combined() end },
        { "buffs", "Buffs / missing bar", function() return WarlockHudOptionsModes.OrbFixits() end },
        { "procs", "Procs" },
        { "shards", "Soul Shards", function() return WarlockHudOptionsModes.UtilityShards() end },
    }
    local cfgs = {}
    for _, option in ipairs(rows) do
        local key, label, hiddenWhen = option[1], option[2], option[3]
        cfgs[#cfgs + 1] = { type = "toggle", text = label .. " out of combat",
            tooltip = "Show this HUD row outside combat. It remains visible in combat and Edit Mode."
                .. (hiddenWhen and " Not used while it is part of another bar." or ""),
            disabled = hiddenWhen,
            get = function() return Profile().showOutOfCombat[key] ~= false end,
            set = function(value)
                if value then Profile().showOutOfCombat[key] = nil
                else Profile().showOutOfCombat[key] = false end
            end,
            onChange = function()
                if api.RefreshRowVisibility then api.RefreshRowVisibility() end
                MarkChanged(false)
            end }
    end
    for index = 1, #cfgs, 2 do b:Row(cfgs[index], cfgs[index + 1]) end

    b:Section("Spell feedback")
    b:Row({ type = "toggle", text = "DoT refresh pulse",
          tooltip = "A gold glow pulses on a Target DoT icon during its refresh window: at least 2.5 seconds before it ends, longer if your hasted cast needs it. The game drives it, so it works in combat.",
          get = function() return Profile().expiryGlow ~= false end,
          set = function(value)
              if value then Profile().expiryGlow = nil else Profile().expiryGlow = false end
          end,
          onChange = function()
              if WarlockHudExpiryGlow and WarlockHudExpiryGlow.Refresh then
                  WarlockHudExpiryGlow.Refresh()
              end
              MarkChanged(false)
          end })
    b:Row(EnabledFlag("Warn about lower-rank spells", "downrankWarnings",
            "Warns when an action-bar or pet-bar spell is below your highest known rank, and after you or your demon cast a lower rank.",
            function()
                if WarlockHudRefreshDownrankWarnings then WarlockHudRefreshDownrankWarnings() end
            end),
        { type = "spacer" })

    b:Section("Health markers", "On attackable nameplates, the target health bar and Multi-Target rows.")
    local function Marker(text, key)
        return { type = "toggle", text = text,
            get = function() return Profile().enabled[key] ~= false end,
            set = function(value)
                if value then Profile().enabled[key] = nil else Profile().enabled[key] = false end
            end,
            onChange = function() MarkChanged() end }
    end
    b:Row(Marker("20% health marker", "executeMarker"), Marker("35% health marker", "executeMarker35"))

    b:Section("Cooldown display")
    b:Row({ type = "toggle", text = "Only show cooldowns in use",
            tooltip = "Hides ready cooldown icons. Icons reappear while their cooldown is active.",
            get = function() return Profile().onlyActiveCooldowns == true end,
            set = function(value) Profile().onlyActiveCooldowns = value and true or nil end,
            onChange = function()
                if api.RefreshCooldownVisibility then api.RefreshCooldownVisibility() end
                MarkChanged(false)
            end },
        { type = "spacer" })

    b:Section("Shard orb", "A round Soul Shard button you can put anywhere. It shows your shard count (red when low, amber when too many) and a trim badge. The Utility Bar ring stays around it (Keep the ring open, on the Utility Bar page); then a click opens the windows menu. With that off, click opens or closes the ring, and it stays open until you click again, press its key or press Esc. Right-click: windows and settings. Drag: move (out of combat).",
        { { text = "Reset position", width = 120, onClick = function()
            if WarlockHudLauncher then WarlockHudLauncher.ResetPosition() end
        end } })
    local function Launcher() if WarlockHudLauncher then WarlockHudLauncher.Refresh() end end
    b:Row({ type = "toggle", text = "Show shard orb", key = "launcherEnabled", default = true,
            onChange = function() MarkChanged(); Launcher() end,
            tooltip = "Off: the Utility Bar shows as a row and the HUD keeps its own shard icon." },
        { type = "toggle", text = "Lock position", key = "launcherLocked", default = false, rebuild = false,
            tooltip = "Stops dragging from moving the orb." })
    b:Row({ type = "slider", text = "Orb size", key = "orbSize", default = 42, min = 28, max = 72, step = 2,
            rebuild = false, onChange = function() Launcher() end },
        { type = "toggle", text = "Show count on the orb", key = "orbShowCount", default = true,
            rebuild = false, onChange = function() Launcher() end })
    b:Row({ type = "toggle", text = "Fix-it pop-outs", key = "orbFixits", default = true, rebuild = false,
            onChange = function() Launcher() end,
            tooltip = "A row of buttons under the orb, below a thin divider (it stays while the ring is open), one click fixes each: missing armor, demon, Healthstone, Soulstone or Soul Link, Ritual of Summoning while someone waits, and missing consumes you carry (food, flask, elixirs, oils; pick them on Buffs & Consumes). Missing ones have a red edge; buffs about to run out show in the same row with a gold ring that drains to show the time left (Expiring soon, below). Other players' buffs are left out. While this is on, the missing buffs bar stays empty. Pop-outs change out of combat only." },
        { type = "spacer" })
    b:Section("Expiring soon", "A few minutes before your own buffs and consumes run out, they pop out in the row under the orb with the missing items, with a gold ring that drains as the time runs out. One click renews it. Pop-outs can't appear or go away in combat; rings already out keep draining.")
    local function Expiry() if WarlockHudExpiring then WarlockHudExpiring.Check() end end
    b:Row({ type = "toggle", text = "Warn before buffs run out", key = "expiryEnabled", default = true,
            rebuild = false, onChange = function() Expiry(); Launcher() end,
            tooltip = "Needs the shard orb and its fix-it pop-outs. Hover one for the time left. Shown only when you can renew it: spell known, or the item in your bags." },
        { type = "slider", text = "Minutes before", key = "expiryMinutes", default = 5, min = 1, max = 15, step = 1,
            rebuild = false, onChange = function() Expiry(); Launcher() end })
    local function ExpiryItem(group)
        return { type = "toggle", text = group.label, rebuild = false,
            disabled = function() return Profile().expiryEnabled == false end,
            get = function()
                local items = Profile().expiryItems
                return type(items) ~= "table" or items[group.key] ~= false
            end,
            set = function(value)
                local p = Profile()
                if type(p.expiryItems) ~= "table" then p.expiryItems = {} end
                if value then p.expiryItems[group.key] = nil else p.expiryItems[group.key] = false end
                Expiry(); Launcher()
            end }
    end
    local groups = WarlockHudExpiring and WarlockHudExpiring.GROUPS or {}
    if #groups >= 4 then
        b:Row(ExpiryItem(groups[1]), ExpiryItem(groups[2]))
        b:Row(ExpiryItem(groups[3]), ExpiryItem(groups[4]))
    end
    b:Row({ type = "toggle", text = "Pulse the orb gold", key = "expiryPulse", default = true, rebuild = false,
            disabled = function() return Profile().expiryEnabled == false end,
            onChange = function() Launcher() end,
            tooltip = "The orb's edge pulses gold while something is about to run out (works in combat). A red or amber shard warning takes priority." },
        { type = "toggle", text = "Play a sound", key = "expirySound", default = false, rebuild = false,
            disabled = function() return Profile().expiryEnabled == false end,
            tooltip = "A short alert when something enters the warning window." })
    refreshers[#refreshers + 1] = function() pcall(Launcher) end

    b:Section("HUD recovery")
    b:Note("If you reload during combat, protected HUD elements may appear after combat ends.")
end
