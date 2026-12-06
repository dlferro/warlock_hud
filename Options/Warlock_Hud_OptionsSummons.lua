-- Summon queue settings page.
WarlockHudOptionsSummons = {}

function WarlockHudOptionsSummons.Build(context)
    local api = context.api
    local Panel, Profile, MarkChanged = context.Panel, context.Profile, context.MarkChanged
    local UI = WarlockHudUI

    local summons = Panel("Warlock HUD - Summons")
    local b = UI.Builder(summons, -50)
    b:Note("Players who type a request word in group chat join the summon queue. Open it from the floating button, the Utility Bar, or /whud summonqueue.")

    b:Section("Queue")
    b:Row({ type = "toggle", text = "Summon request queue", key = "summonQueueEnabled", default = true,
            rebuild = false, tooltip = "When off, new requests are ignored and pending requests are cleared.",
            onChange = function()
                if Profile().summonQueueEnabled == false and WarlockHudClearSummonQueue then
                    WarlockHudClearSummonQueue("DISABLED")
                end
                MarkChanged(false)
            end },
        { type = "toggle", text = "Remove players when nearby", key = "summonAutoRemoveNearby", default = true,
            rebuild = false,
            tooltip = "Uses a readable group-distance check, or interaction range when permitted. Unavailable results leave requests queued." })
    b:Row({ type = "input", text = "Request words", width = 220, maxLetters = 142,
            tooltip = "Separate with commas. Up to 8 words, 1-16 letters or digits each. A message must match a word exactly. Default: " .. api.DefaultSummonKeywords .. ".",
            get = function()
                local keyword = Profile().summonKeywords
                if type(keyword) ~= "string" or keyword == "" then keyword = api.DefaultSummonKeywords end
                return keyword
            end,
            set = function(text)
                local value = api.NormalizeSummonKeywords(text)
                if value then
                    Profile().summonKeywords = value
                else
                    print("|cffff7a7aWarlock HUD:|r Enter 1-8 comma-separated words, each 1-16 letters or digits.")
                end
            end, rebuild = false })

    local function Source(key, text, tooltip)
        return { type = "toggle", text = text, tooltip = tooltip, rebuild = false,
            get = function()
                local sources = Profile().summonSources
                return not sources or sources[key] ~= false
            end,
            set = function(value)
                Profile().summonSources = Profile().summonSources or {}
                Profile().summonSources[key] = (not value) and false or nil
            end }
    end
    b:Section("Accept requests from")
    b:Row(Source("PARTY", "Party chat"), Source("RAID", "Raid chat"))
    b:Row(Source("INSTANCE_CHAT", "Instance chat"),
        Source("WHISPER", "Whispers", "Whispers from players in your group."))

    b:Section("Window")
    b:Row({ type = "slider", text = "Window scale %", min = 50, max = 100, step = 5, rebuild = false,
            get = function()
                local settings = Profile().summonQueueWindow or {}
                return math.floor((settings.scale or 1) * 100 + 0.5)
            end,
            set = function(value)
                local settings = Profile().summonQueueWindow
                if not settings then return end
                settings.scale = value / 100
                if WarlockHudSetSummonQueueWindowScale then
                    WarlockHudSetSummonQueueWindowScale(settings.scale)
                end
            end },
        { type = "spacer" })
    b:Buttons({
        { text = "Open Summon Queue", width = 170, onClick = function()
            if WarlockHudOpenSummonQueue then WarlockHudOpenSummonQueue() end
        end },
        { text = "Preview 15 requests", width = 170, onClick = function()
            if WarlockHudOpenSummonQueueDemo then WarlockHudOpenSummonQueueDemo() end
        end, tooltip = "Sample names; its buttons do not cast or announce." },
        UI.ResetButton("Summons", function()
            Profile().summonKeywords = api.DefaultSummonKeywords
            Profile().summonQueueEnabled = true
            Profile().summonAutoRemoveNearby = true
            Profile().summonSources = {}
            Profile().summonQueueWindow.scale = 1
            if WarlockHudSetSummonQueueWindowScale then
                WarlockHudSetSummonQueueWindowScale(1)
            end
            MarkChanged(false)
        end),
    })
    return summons
end
