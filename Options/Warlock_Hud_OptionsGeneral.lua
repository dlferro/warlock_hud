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

    b:Section("Addon")
    b:Row({ type = "toggle", text = "Enable on this character",
            tooltip = "Settings remain available while the HUD is off. The visual rebuild waits until combat and aura protection allow it safely.",
            get = function() return api.IsAddonEnabled() end,
            set = function(value) api.SetAddonEnabled(value) end },
        { type = "font", text = "Global font", key = "fontFace",
            tooltip = "Used by all addon text. Each section with text can pick its own font instead; those default to this one." })
    b:Row({ type = "toggle", text = "Show advanced options", rebuild = false,
            tooltip = "Adds an Advanced section to some pages with fine-tuning most players never need: Target DoTs idle images and Bane pick timings, HUD Block icon heights, the DoT Bars window's opacity, proc overlay placement, Demon alert flashing, raid curse conditions, summon request sources and TapWise's fallback tap cost.",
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

    b:Section("Display behavior", "Rows turned off here still show in combat, in move mode (/grim move) and in Edit Mode.")
    local rows = {
        { "main", "Target DoTs" }, { "utility", "Cooldowns" },
        { "procs", "Procs" },
        { "shards", "Soul Shards", function() return WarlockHudOptionsModes.UtilityShards() end },
    }
    local cfgs = {}
    for _, option in ipairs(rows) do
        local key, label, hiddenWhen = option[1], option[2], option[3]
        cfgs[#cfgs + 1] = { type = "toggle", text = label .. " out of combat",
            tooltip = "Show this HUD row outside combat. Off: it shows only in combat, in move mode and in Edit Mode.",
            hidden = hiddenWhen,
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
    b:Row({ type = "toggle", text = "Show borders",
            tooltip = "The thin black edge round the HUD icons (Target DoTs, Cooldowns, Procs, buffs and consumes, the shard orb's pop-outs) and the mana bar. Saved immediately; the HUD redraws when it is safe.",
            get = function() return Profile().showBorders ~= false end,
            set = function(value) Profile().showBorders = (not value) and false or nil end,
            onChange = function() MarkChanged() end },
        { type = "spacer" })

    b:Section("Warnings")
    local function Marker(text, key)
        return { type = "toggle", text = text,
            tooltip = "On attackable nameplates, the target health bar and DoT Bars rows.",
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

    -- Lower ranks kept on purpose. Each menu's first entry is a prompt that
    -- stays shown, so picking a spell acts on it and the menu resets.
    local Ranks = function() return WarlockHudDownranks end
    local function WarningsOn() return Profile().enabled.downrankWarnings ~= false end
    local function RankMenu(text, tooltip, prompt, list, ignore)
        return { type = "dropdown", text = text, tooltip = tooltip, menuWidth = 190, rebuild = false,
            values = function()
                local values = { { key = "", label = prompt } }
                for _, item in ipairs(Ranks() and list() or {}) do
                    values[#values + 1] = { key = item.key, label = item.label,
                        name = item.name, rank = item.rank }
                end
                return values
            end,
            get = function() return "" end,
            set = function(value)
                if value == "" or not Ranks() then return end
                local name, rank = value:match("^(.+):(%d+)$")
                if name then Ranks().SetIgnored(name, rank, ignore) end
            end,
            -- After the menu writes the picked label, so the prompt comes back.
            onChange = function()
                if C_Timer and C_Timer.After then C_Timer.After(0, function() MarkChanged(false) end)
                else MarkChanged(false) end
            end }
    end
    local ranks = b:Under(WarningsOn)
    ranks:Row(RankMenu("Ignore a rank",
            "Stops warnings for a lower rank you keep on purpose, such as a cheaper rank for mana. Lists the lower ranks on your bars right now. You can also click [Ignore this rank] in the chat warning.",
            "Choose a spell", function() return Ranks().Current() end, true),
        RankMenu("Stop ignoring",
            "Warns about this rank again.",
            "Choose a spell", function() return Ranks().IgnoredList() end, false))
    ranks:Status(function()
        local list = Ranks() and Ranks().IgnoredList() or {}
        if #list == 0 then return "Ignored ranks: none." end
        local names = {}
        for _, item in ipairs(list) do names[#names + 1] = item.label end
        return "Ignored ranks: " .. table.concat(names, ", ") .. "."
    end, 2)
end

-- The shard orb, its fix-it pop-outs and Expiring soon, built with the
-- Shard Orb & Utility Bar page's builder b.
function WarlockHudOptionsGeneral.BuildOrb(context, b)
    local Profile, MarkChanged = context.Profile, context.MarkChanged
    local refreshers = context.refreshers

    b:Section("Shard orb", "A round Soul Shard button you can put anywhere. Its glowing border shows your shard count's state (red when low, amber when too many), with the count and a trim badge. Left-click: open or close the tool ring. Right-click: a menu of Grimoire's windows. Shift+right-click: settings. Drag: move (out of combat, unless locked).",
        { { text = "Reset position", width = 120, onClick = function()
            if WarlockHudLauncher then WarlockHudLauncher.ResetPosition() end
        end } })
    local function Launcher() if WarlockHudLauncher then WarlockHudLauncher.Refresh() end end
    local function OrbOn() return Profile().launcherEnabled ~= false end
    local function OrbOff() return not OrbOn() end
    local function ExpiryOff() return Profile().expiryEnabled == false end
    b:Row({ type = "toggle", text = "Show shard orb", key = "launcherEnabled", default = true,
            onChange = function() MarkChanged(); Launcher() end,
            tooltip = "Off: the Utility Bar shows as a row and the HUD keeps its own shard icon." },
        { type = "toggle", text = "Lock position", key = "launcherLocked", default = false, rebuild = false,
            tooltip = "Stops dragging from moving the orb.", hidden = OrbOff })
    -- With the orb off, say what stands in for it (the settings below that
    -- only fit the orb hide).
    b:Under(OrbOff):Note("The orb is off: the tools show as a row (Utility Bar, below), the HUD keeps its own shard icon, and missing or running-out buffs show in the missing buffs bar. Move them with Move everything or /grim move.")
    local orb = b:Under(OrbOn)
    orb:Row({ type = "slider", text = "Orb size", key = "orbSize", default = 42, min = 28, max = 72, step = 2,
            rebuild = false, onChange = function() Launcher() end },
        { type = "toggle", text = "Show count on the orb", key = "orbShowCount", default = true,
            rebuild = false, onChange = function() Launcher() end })
    orb:Row({ type = "toggle", text = "Fix-it pop-outs", key = "orbFixits", default = true, rebuild = false,
            onChange = function() Launcher() end,
            tooltip = "A row of buttons under the orb and its ring; one click fixes each: missing armor, demon, Healthstone, Soulstone, Soul Link or weapon stone, Unending Breath while you swim, Ritual of Summoning while someone waits, and missing consumes you carry (pick them on Buffs & Consumes). Missing ones breathe a soft violet glow; buffs about to run out show in the same row with a violet ring that drains (Remind before buffs run out, below). Other players' buffs are left out. Quiet while you're dead, mounted or on a flight. Pop-outs change out of combat only." },
        { type = "spacer" })
    local fixitsOn = b:Under(function() return WarlockHudOptionsModes.OrbFixits() end)
    fixitsOn:Row({ type = "toggle", text = "Mute in inns and cities", key = "orbFixitsMuteResting", default = false,
            rebuild = false, onChange = function() Launcher() end,
            tooltip = "No pop-outs while you're resting (in an inn or a city, where you gain rested XP). They come back as you leave. A summon request still shows." },
        { type = "toggle", text = "Unending Breath while swimming", key = "orbFixitBreath", default = true,
            rebuild = false, onChange = function() Launcher() end,
            tooltip = "While you swim without Unending Breath, a pop-out casts it on you." })

    -- Remind before buffs run out, the Warlock Kit way: one time for all of
    -- them, and each kind can have its own (or be off). They pop out under
    -- the orb, or with the orb's pop-outs off, in the missing buffs bar.
    local soon = b:Under(function() return WarlockHudOptionsModes.Combined() end)
    soon:Card("Remind before buffs run out", "A few minutes before your own buffs and consumes run out, they show with the missing ones: under the shard orb with a violet ring that drains, or with the orb's pop-outs off, in the missing buffs bar marked Renew. One click renews it. Shown only when you can renew it: spell known, or the item in your bags.")
    local function Expiry() if WarlockHudExpiring then WarlockHudExpiring.Check() end end
    local MINUTES = { 1, 2, 3, 5, 10, 15, 20, 30 }
    local function MinuteLabel(m) return m .. " min" end
    local function PageValues()
        local list = { { key = "off", label = "Off" } }
        local current = tonumber(Profile().expiryMinutes) or 5
        local listed = false
        for _, m in ipairs(MINUTES) do
            list[#list + 1] = { key = tostring(m), label = MinuteLabel(m) }
            if m == current then listed = true end
        end
        if not listed then list[#list + 1] = { key = tostring(current), label = MinuteLabel(current) } end
        return list
    end
    soon:Row({ type = "dropdown", text = "Remind before they run out", rebuild = false, menuWidth = 110,
            tooltip = "How long before they run out your buffs and consumes remind you. Off: only once they're gone (a kind with its own time below still reminds you). To give one kind its own time, use its menu below.",
            values = PageValues,
            get = function()
                if Profile().expiryEnabled == false then return "off" end
                return tostring(tonumber(Profile().expiryMinutes) or 5)
            end,
            set = function(value)
                if value == "off" then
                    Profile().expiryEnabled = false
                else
                    Profile().expiryEnabled = true
                    Profile().expiryMinutes = tonumber(value) or 5
                end
            end,
            onChange = function() Expiry(); Launcher() end },
        { type = "toggle", text = "Play a sound", key = "expirySound", default = false, rebuild = false,
            tooltip = "A short alert when something enters its warning time." })
    -- Each kind: As above (the time at the top), Off, or its own time.
    local function ItemSetting(group)
        local function Values()
            local p = Profile()
            local page = p.expiryEnabled == false and "Off" or MinuteLabel(tonumber(p.expiryMinutes) or 5)
            local list = { { key = "page", label = "As above (" .. page .. ")" }, { key = "off", label = "Off" } }
            for _, m in ipairs(MINUTES) do list[#list + 1] = { key = tostring(m), label = MinuteLabel(m) } end
            return list
        end
        return { type = "dropdown", text = group.label, rebuild = false, menuWidth = 130,
            tooltip = "How long before " .. group.label:lower() .. " runs out it reminds you. As above: the time at the top. Off: only once it's gone.",
            values = Values,
            get = function()
                local own = WarlockHudExpiring.OwnMinutes(Profile(), group.key)
                if own == nil then return "page" end
                if own == 0 then return "off" end
                return tostring(own)
            end,
            set = function(value)
                local p = Profile()
                if type(p.expiryItemMinutes) ~= "table" then p.expiryItemMinutes = {} end
                if type(p.expiryItems) == "table" then p.expiryItems[group.key] = nil end
                if value == "page" then
                    p.expiryItemMinutes[group.key] = nil
                elseif value == "off" then
                    p.expiryItemMinutes[group.key] = 0
                else
                    p.expiryItemMinutes[group.key] = tonumber(value)
                end
            end,
            onChange = function() Expiry(); Launcher() end }
    end
    local groups = WarlockHudExpiring and WarlockHudExpiring.GROUPS or {}
    for index = 1, #groups, 2 do
        soon:Row(ItemSetting(groups[index]), groups[index + 1] and ItemSetting(groups[index + 1]) or { type = "spacer" })
    end
    soon:EndCard()
    refreshers[#refreshers + 1] = function() pcall(Launcher) end
end
