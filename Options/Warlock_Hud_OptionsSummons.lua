-- Summon queue settings page.
WarlockHudOptionsSummons = {}

function WarlockHudOptionsSummons.Build(context)
    local api = context.api
    local Panel, Profile, MarkChanged = context.Panel, context.Profile, context.MarkChanged
    local UI = WarlockHudUI

    local summons = Panel("Grimoire - Summons")
    local b = UI.Builder(summons, -50)
    b:Note("Players who type a request word in group chat join the summon queue. Open it from the shard orb, the Utility Bar, or /grim summons.")

    local function QueueOn() return Profile().summonQueueEnabled ~= false end
    local on = b:Under(QueueOn)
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
            rebuild = false, hidden = function() return not QueueOn() end,
            tooltip = "Uses a readable group-distance check, or interaction range when permitted. Unavailable results leave requests queued." })
    on:Row({ type = "input", text = "Request words", width = 220, maxLetters = 142,
            -- The preview's chat line shows the first word as you type.
            onType = function(text) WarlockHudOptionsSummons.draftWords = text end,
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
                    print("|cffff7a7aGrimoire:|r Enter 1-8 comma-separated words, each 1-16 letters or digits.")
                end
            end, rebuild = false })

    on:Row({ type = "toggle", text = "Pulse Ritual of Summoning", key = "summonGlow", default = true,
            rebuild = false,
            tooltip = "Ritual of Summoning on the Utility Bar pulses green and shows how many players are waiting.",
            onChange = function()
                if WarlockHudUtilityBar and WarlockHudUtilityBar.UpdateSummonGlow then
                    WarlockHudUtilityBar.UpdateSummonGlow()
                end
            end },
        { type = "toggle", text = "Open when someone asks", key = "summonAutoOpen", default = true,
            rebuild = false,
            tooltip = "On: a new request opens the queue window. Off: the queue fills quietly; Ritual of Summoning pulses and the orb shows a summon pop-out instead." })

    on:Section("Window")
    on:Row({ type = "slider", text = "Window scale %", min = 50, max = 100, step = 5, rebuild = false,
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
    on:Buttons({
        { text = "Open summon queue", width = 170, onClick = function()
            if WarlockHudOpenSummonQueue then WarlockHudOpenSummonQueue() end
        end },
        { text = "Test requests", width = 170, onClick = function()
            if WarlockHudOpenSummonQueueDemo then WarlockHudOpenSummonQueueDemo() end
        end, tooltip = "Sample names; its buttons do not cast or announce." },
        UI.ResetButton("Summons", function()
            Profile().summonKeywords = api.DefaultSummonKeywords
            Profile().summonQueueEnabled = true
            Profile().summonAutoRemoveNearby = true
            Profile().summonExpireMinutes = 10
            Profile().summonAutoOpen = true
            Profile().summonGlow = true
            Profile().summonSources = {}
            Profile().summonQueueWindow.scale = 1
            if WarlockHudSetSummonQueueWindowScale then
                WarlockHudSetSummonQueueWindowScale(1)
            end
            MarkChanged(false)
        end),
    })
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
    local adv = WarlockHudOptionsAdvanced(summons, b, nil, QueueOn)
    adv:Row({ type = "slider", text = "Drop requests after (minutes)", key = "summonExpireMinutes",
            default = 10, min = 0, max = 30, step = 1, rebuild = false,
            tooltip = "A request older than this leaves the queue, unless a summon to that player is already pending. 0 keeps requests until you remove them." },
        { type = "spacer" })
    adv:Section("Accept requests from")
    adv:Row(Source("PARTY", "Party chat"), Source("RAID", "Raid chat"))
    adv:Row(Source("INSTANCE_CHAT", "Instance chat"),
        Source("WHISPER", "Whispers", "Whispers from players in your group."))

    return summons
end
