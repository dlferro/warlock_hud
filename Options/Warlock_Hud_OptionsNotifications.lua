-- Notification settings page: each announcement's switch, text and channel.
WarlockHudOptionsNotifications = {}
-- Text being typed but not yet saved, per announcement, for the preview.
WarlockHudOptionsNotifications.drafts = {}

function WarlockHudOptionsNotifications.Build(context)
    local Panel, Profile, MarkChanged = context.Panel, context.Profile, context.MarkChanged
    local UI = WarlockHudUI

    local notifications = Panel("Grimoire - Notifications")
    local b = UI.Builder(notifications, -50)
    b:Note("Choose which Warlock actions post a chat line, what it says and where it goes.")

    local channels = {
        { key = "GROUP", label = "Group chat" },
        { key = "PARTY", label = "Party" },
        { key = "RAID", label = "Raid" },
        { key = "RAID_WARNING", label = "Raid warning" },
        { key = "WHISPER", label = "Whisper the player" },
        { key = "SELF", label = "Only me" },
    }
    local CHANNEL_HELP = "Group chat: party, raid or instance chat, whichever you are in. Party or Raid: "
        .. "that chat (Raid falls back to party in a party). Raid warning needs lead or assist; without "
        .. "them it goes to group chat. Whisper the player: to the player it is about. Only me: your "
        .. "chat window. Not in a group, group channels print to your chat window instead."

    local function Announce(key, text, example)
        return { type = "toggle", text = text, tooltip = "Example: " .. example, rebuild = false,
            get = function() return Profile().enabled[key] ~= false end,
            set = function(value) Profile().enabled[key] = (not value) and false or nil end }
    end
    local function Channel(channelKey, enabledKey)
        return { type = "dropdown", text = "Channel", values = channels, menuWidth = 160, rebuild = false,
            tooltip = CHANNEL_HELP,
            hidden = function() return Profile().enabled[enabledKey] == false end,
            get = function() return Profile()[channelKey] or "SELF" end,
            set = function(value) Profile()[channelKey] = value end }
    end

    -- Summon and Soulstone lines can be reworded; the Healthstone line is fixed.
    local function Custom(kind, title, enabledKey, label, defaultText)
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
        b:Row(Announce(enabledKey, label, defaultText:gsub("{name}", "Player"):gsub("{shards}", "12")),
            Channel(channelKey, enabledKey))
        b:Row({ type = "input", text = "Text", width = 400, maxLetters = 200, rebuild = false,
                hidden = function() return Profile().enabled[enabledKey] == false end,
                onType = function(text) WarlockHudOptionsNotifications.drafts[kind] = text end,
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
    end
    Custom("summon", "Ritual of Summoning", "notifySummon", "Announce summons",
        "Summoning {name}. Please click the portal. {shards} Soul Shards left.")
    b:Row({ type = "dropdown", text = "When", menuWidth = 160, rebuild = false,
        values = { { key = "START", label = "When the cast starts" }, { key = "END", label = "When the cast ends" } },
        tooltip = "Starts: the line goes out as you begin Ritual of Summoning, so people know to click. Ends: only once the cast has gone through.",
        hidden = function() return Profile().enabled.notifySummon == false end,
        get = function() return Profile().announceSummonWhen == "END" and "END" or "START" end,
        set = function(value) Profile().announceSummonWhen = value ~= "START" and value or nil end })
    Custom("soulstone", "Soulstone", "notifySoulstone", "Announce Soulstones", "Soulstone cast on {name}.")

    b:Section("Healthstone trades")
    b:Row(Announce("notifyHealthstone", "Announce completed trades", "Healthstone trade completed with Player."),
        Channel("announceHealthstoneChannel", "notifyHealthstone"))

    b:Space(6)
    b:Buttons({ UI.ResetButton("Notifications", function()
        local p = Profile()
        for _, key in ipairs({ "notifySummon", "notifySoulstone", "notifyHealthstone" }) do
            p.enabled[key] = nil
        end
        p.notificationChannel = "SELF"
        p.announceSummonText, p.announceSoulstoneText = nil, nil
        p.announceSummonChannel, p.announceHealthstoneChannel = "GROUP", "SELF"
        p.announceSummonWhen = nil
        p.announceSoulstoneChannel = "GROUP"
        MarkChanged(false)
    end) })
    return notifications
end
