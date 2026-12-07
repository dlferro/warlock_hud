-- General addon behavior settings page, and the shard orb sections that the
-- Shard Orb & Utility Bar page places above its own (BuildOrb).
WarlockHudOptionsGeneral = {}

function WarlockHudOptionsGeneral.Build(context)
    local api, general = context.api, context.general
    local Profile, MarkChanged = context.Profile, context.MarkChanged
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

    b:Section("Addon", nil, {
        { text = "Take the tour", width = 110, onClick = function()
            if WarlockHudTour then WarlockHudTour.Start() end
        end, tooltip = "A step-by-step look at the HUD, the shard orb, the tool ring and the windows. Also /whud tour or the shard orb's right-click menu." },
    })
    b:Row({ type = "toggle", text = "Enable on this character",
            tooltip = "Settings remain available while the HUD is off. The visual rebuild waits until combat and aura protection allow it safely.",
            get = function() return api.IsAddonEnabled() end,
            set = function(value) api.SetAddonEnabled(value) end },
        { type = "font", text = "Global font", key = "fontFace",
            tooltip = "Used by all addon text. Each section with text can pick its own font instead; those default to this one." })
    b:Row({ type = "toggle", text = "Show advanced options", rebuild = false,
            tooltip = "Adds an Advanced section to some pages with fine-tuning most players never need: proc overlay placement, pet alert flashing, Bane pick timings, raid curse conditions and TapWise's fallback tap cost.",
            get = function() return WarlockHudOptionsModes.Advanced() end,
            set = function(value)
                if type(WarlockHudDB) ~= "table" then return end
                if type(WarlockHudDB.settingsWindow) ~= "table" then WarlockHudDB.settingsWindow = {} end
                WarlockHudDB.settingsWindow.advanced = value and true or nil
            end,
            onChange = function()
                MarkChanged(false)
                if WarlockHudSettingsWindow and WarlockHudSettingsWindow.Refresh then
                    WarlockHudSettingsWindow.Refresh()
                end
            end },
        { type = "spacer" })

    b:Section("Display behavior", "Hidden rows still appear during combat and Edit Mode.")
    local rows = {
        { "main", "Target DoTs" }, { "utility", "Cooldowns" },
        { "procs", "Procs" },
        { "shards", "Soul Shards", function() return WarlockHudOptionsModes.UtilityShards() end },
    }
    local cfgs = {}
    for _, option in ipairs(rows) do
        local key, label, hiddenWhen = option[1], option[2], option[3]
        cfgs[#cfgs + 1] = { type = "toggle", text = label .. " out of combat",
            tooltip = "Show this HUD row outside combat. It remains visible in combat and Edit Mode."
                .. (hiddenWhen and " Not used while the shard orb stands in for it." or ""),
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

    b:Section("Warnings")
    local function Marker(text, key)
        return { type = "toggle", text = text,
            tooltip = "On attackable nameplates, the target health bar and Multi-Target rows.",
            get = function() return Profile().enabled[key] ~= false end,
            set = function(value)
                if value then Profile().enabled[key] = nil else Profile().enabled[key] = false end
            end,
            onChange = function() MarkChanged() end }
    end
    b:Row(Marker("20% health marker", "executeMarker"), Marker("35% health marker", "executeMarker35"))
    b:Row(EnabledFlag("Warn about lower-rank spells", "downrankWarnings",
            "Warns when an action-bar or pet-bar spell is below your highest known rank, and after you or your demon cast a lower rank.",
            function()
                if WarlockHudRefreshDownrankWarnings then WarlockHudRefreshDownrankWarnings() end
            end),
        { type = "spacer" })
end

-- The shard orb, its fix-it pop-outs and Expiring soon, built with the
-- Shard Orb & Utility Bar page's builder b.
function WarlockHudOptionsGeneral.BuildOrb(context, b)
    local Profile, MarkChanged = context.Profile, context.MarkChanged
    local refreshers = context.refreshers

    b:Section("Shard orb", "A round Soul Shard button you can put anywhere. It shows your shard count (red when low, amber when too many) and a trim badge. Left-click: open or close the ring (when Keep the ring open is off). Right-click: windows and settings. Drag: move (out of combat).",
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
            tooltip = "A row of buttons under the orb and its ring; one click fixes each: missing armor, demon, Healthstone, Soulstone or Soul Link, Ritual of Summoning while someone waits, and missing consumes you carry (pick them on Buffs & Consumes). Buffs about to run out show in the same row with a gold ring that drains (Expiring soon, below). Other players' buffs are left out. Pop-outs change out of combat only." },
        { type = "spacer" })

    b:Section("Expiring soon", "A few minutes before your own buffs and consumes run out, they pop out under the orb with a gold ring that drains as the time runs out. One click renews it.")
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
    b:Row({ type = "toggle", text = "Play a sound", key = "expirySound", default = false, rebuild = false,
            disabled = function() return Profile().expiryEnabled == false end,
            tooltip = "A short alert when something enters the warning window." },
        { type = "spacer" })
    refreshers[#refreshers + 1] = function() pcall(Launcher) end
end
