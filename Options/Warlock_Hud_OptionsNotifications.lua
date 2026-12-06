-- Notification settings page.
WarlockHudOptionsNotifications = {}

function WarlockHudOptionsNotifications.Build(context)
    local Panel, Profile, MarkChanged = context.Panel, context.Profile, context.MarkChanged
    local UI = WarlockHudUI

    local notifications = Panel("Grimoire - Notifications")
    local b = UI.Builder(notifications, -50)
    b:Note("Choose which Warlock actions post a chat line. Hover a setting for an example.")

    local keys = { "notifySummon", "notifySoulstone", "notifyHealthstone" }
    local function Announce(key, text, example)
        return { type = "toggle", text = text, tooltip = "Example: " .. example, rebuild = false,
            get = function() return Profile().enabled[key] ~= false end,
            set = function(value) Profile().enabled[key] = (not value) and false or nil end }
    end

    b:Section("Announcements")
    b:Row(Announce("notifySummon", "Ritual of Summoning", "Summoning Player. Please click the portal."),
        Announce("notifySoulstone", "Soulstone cast on a player", "Soulstone cast on Player."))
    b:Row(Announce("notifyHealthstone", "Healthstone trade completed", "Healthstone trade completed with Player."),
        { type = "spacer" })

    b:Section("Delivery")
    b:Row({ type = "toggle", text = "Send to group chat", rebuild = false,
            tooltip = "Summon and Healthstone trade notices go to party, raid or instance chat. Off: they appear only in your chat window.",
            get = function() return Profile().notificationChannel == "GROUP" end,
            set = function(value) Profile().notificationChannel = value and "GROUP" or "SELF" end },
        { type = "spacer" })
    b:Note("Soulstone goes to party, raid, or instance chat when grouped regardless of this setting, unless you pick its channel below.")

    -- Custom text and channel for the summon and Soulstone lines.
    local channels = {
        { key = "AUTO", label = "Automatic" },
        { key = "PARTY", label = "Party" },
        { key = "RAID", label = "Raid" },
        { key = "RAID_WARNING", label = "Raid warning" },
        { key = "WHISPER", label = "Whisper the player" },
        { key = "SELF", label = "Only me" },
    }
    local CHANNEL_HELP = "Automatic: as set above. Party or Raid: that chat (Raid falls back to party in a "
        .. "party). Raid warning needs lead or assist; without them it goes to group chat. Whisper the "
        .. "player: to the summoned or soulstoned player. Only me: your chat window. Not in a group, "
        .. "group channels print to your chat window instead."
    local function Custom(kind, title, defaultText)
        local textKey = kind == "summon" and "announceSummonText" or "announceSoulstoneText"
        local channelKey = kind == "summon" and "announceSummonChannel" or "announceSoulstoneChannel"
        b:Section(title, nil, {
            { text = "Test", width = 70, tooltip = "Prints a sample line in your chat window only.",
              onClick = function()
                  if WarlockHudAnnouncementPreview then
                      print("|cffff7a7aGrimoire (test):|r " .. WarlockHudAnnouncementPreview(kind))
                  end
              end },
        })
        b:Row({ type = "input", text = "Text", width = 400, maxLetters = 200, rebuild = false,
                tooltip = "Starts with the built-in line: " .. defaultText
                    .. "\nEdit it to make your own; clear it (or Reset to default) to go back."
                    .. "\nTokens: {name} the player, {zone} your zone, {mark} your target's raid "
                    .. "icon, {shards} Soul Shards left.",
                -- Shows the built-in line while nothing custom is saved; the
                -- built-in text itself is never stored, so it stays the default.
                get = function() return Profile()[textKey] or defaultText end,
                set = function(text)
                    text = tostring(text or ""):sub(1, 200)
                    local custom = not text:match("^%s*$") and text ~= defaultText
                    Profile()[textKey] = custom and text or nil
                end })
        b:Row({ type = "dropdown", text = "Channel", values = channels, menuWidth = 160, rebuild = false,
                tooltip = CHANNEL_HELP,
                get = function() return Profile()[channelKey] or "AUTO" end,
                set = function(value) Profile()[channelKey] = value end },
            { type = "spacer" })
    end
    Custom("summon", "Summon announcement",
        "Summoning {name}. Please click the portal. {shards} Soul Shards left.")
    Custom("soulstone", "Soulstone announcement", "Soulstone cast on {name}.")

    b:Space(6)
    b:Buttons({ UI.ResetButton("Notifications", function()
        for _, key in ipairs(keys) do Profile().enabled[key] = nil end
        Profile().notificationChannel = "SELF"
        Profile().announceSummonText, Profile().announceSoulstoneText = nil, nil
        Profile().announceSummonChannel, Profile().announceSoulstoneChannel = "AUTO", "AUTO"
        MarkChanged(false)
    end) })
    return notifications
end
