-- General addon behavior settings page.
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
        { type = "spacer" })

    b:Section("Font")
    b:Row({ type = "font", text = "Global font", key = "fontFace",
            tooltip = "Used by all addon text. Each section with text can pick its own font instead; those default to this one." },
        { type = "spacer" })

    b:Section("Display behavior", "Hidden rows still appear during combat and Edit Mode.")
    local rows = {
        { "main", "Target DoTs" }, { "utility", "Utility" },
        { "consumes", "Consumes", function() return WarlockHudOptionsModes.Combined() end },
        { "buffs", "Buffs / missing bar" },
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
    b:Row(EnabledFlag("Channel tick markers", "channelTicks",
            "Shows timing markers on the castbar for supported channels, including Rain of Fire and Drain spells."),
        { type = "toggle", text = "DoT refresh pulse",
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
            "Warns when an action-bar spell is below your highest known rank and after casting a lower rank.",
            function()
                if WarlockHudRefreshDownrankWarnings then WarlockHudRefreshDownrankWarnings() end
            end),
        { type = "spacer" })

    b:Section("Bane pick", "Doom or Agony for the current target.")
    b:Row({ type = "toggle", text = "Show Bane pick", key = "banePickEnabled", default = true,
            tooltip = "A small Doom or Agony icon on the Bane icon in Target DoTs: which Bane to use on your target. Doom when the target has enough time left, Agony otherwise. It learns how long each kind of enemy takes to die in your group, since Forever hides target health in combat.",
            onChange = function() MarkChanged(false) end },
        { type = "slider", text = "Doom needs (seconds left)", key = "banePickSeconds",
          default = 60, min = 15, max = 180, step = 5,
          tooltip = "Pick Doom only when the target should live at least this long.",
          onChange = function() MarkChanged(false) end })
    b:Row({ type = "slider", text = "New boss: Doom above health %", key = "banePickBossHealth",
            default = 25, min = 5, max = 90, step = 5,
            tooltip = "For a boss you haven't killed yet in this group size, pick Doom while its health is above this. The game makes the comparison, so it works while health is hidden.",
            onChange = function() MarkChanged(false) end },
        { type = "button", text = "Learned kill times", button = "Forget", width = 90,
          tooltip = "Clear the kill times Bane pick has learned.",
          onClick = function()
              if WarlockHudBanePick then WarlockHudBanePick.ForgetLearned() end
          end })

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

    b:Section("HUD recovery")
    b:Note("If you reload during combat, protected HUD elements may appear after combat ends.")
end
