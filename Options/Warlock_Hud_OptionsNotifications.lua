-- Notification settings page.
WarlockHudOptionsNotifications = {}

function WarlockHudOptionsNotifications.Build(context)
    local Panel, Profile, MarkChanged = context.Panel, context.Profile, context.MarkChanged
    local UI = WarlockHudUI

    local notifications = Panel("Warlock HUD - Notifications")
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
    b:Note("Soulstone goes to party, raid, or instance chat when grouped regardless of this setting.")

    b:Space(6)
    b:Buttons({ UI.ResetButton("Notifications", function()
        for _, key in ipairs(keys) do Profile().enabled[key] = nil end
        Profile().notificationChannel = "SELF"
        MarkChanged(false)
    end) })
    return notifications
end
