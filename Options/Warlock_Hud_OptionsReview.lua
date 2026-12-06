-- Fight Review settings page.
WarlockHudOptionsReview = {}

function WarlockHudOptionsReview.Build(context)
    local Panel, Profile, MarkChanged = context.Panel, context.Profile, context.MarkChanged
    local UI = WarlockHudUI

    local panel = Panel("Warlock HUD - Fight Review")
    local b = UI.Builder(panel, -50)
    b:Note("After each fight Warlock HUD can grade how you played and list the top things to fix: DoT uptime, idle time, mana errors, casts cut short, lower ranks, shards and your demon. Forever doesn't let addons read the combat log, so it works from your own casts; uptime and clips are estimates.")

    b:Section("Fight review", nil, {
        { text = "Open last review", width = 140, onClick = function()
            if WarlockHudFightReview then WarlockHudFightReview.Open(1) end
        end, tooltip = "Also from the shard orb's right-click menu, or /whud review." },
    })
    b:Row({ type = "toggle", text = "Record fights", key = "reviewEnabled", default = true, rebuild = false,
            tooltip = "Off: nothing is recorded. Saved reviews stay until you clear them." },
        { type = "dropdown", text = "Open after a fight", menuWidth = 180, rebuild = false,
            values = {
                { key = "MANUAL", label = "Only when I open it" },
                { key = "BOSS", label = "After boss fights" },
                { key = "ALL", label = "After every fight" },
            },
            tooltip = "Only when I open it (default): open it from the shard orb's right-click menu, /whud review, or the button above. Boss fights are encounters the game reports, or a target shown as a boss (skull level).",
            get = function() return Profile().reviewOpen or "MANUAL" end,
            set = function(value) Profile().reviewOpen = value end })
    b:Row({ type = "slider", text = "Keep fights longer than (s)", key = "reviewMinSeconds", default = 20,
            min = 10, max = 120, step = 5, rebuild = false,
            tooltip = "Shorter fights are not saved. The last 10 fights are kept for each character." },
        { type = "toggle", text = "Show a grade", key = "reviewShowGrade", default = true, rebuild = false,
            tooltip = "A letter grade (A+ to F) with a score and a trend for fights with the same name. Off: only the tips and numbers." })
    b:Row({ type = "toggle", text = "Chat line after each fight", key = "reviewChatLine", default = false,
            rebuild = false,
            tooltip = "Prints a one-line summary in your chat window (only you see it) after each saved fight." },
        { type = "button", text = "Saved fights", button = "Clear", width = 90,
            tooltip = "Deletes this character's saved reviews.",
            onClick = function()
                if WarlockHudFightReview then WarlockHudFightReview.Clear() end
                print("|cff9482c9Warlock HUD:|r Fight reviews cleared.")
            end })

    b:Section("How it is graded")
    b:Note("The score starts at 100. DoT uptime (est.) costs up to 40 points, time not casting up to 25, early re-casts, mana errors and casts cut short up to 10 each, lower-rank casts up to 5, and losing your demon 10. A+ is 95 or more, A 90, B 80, C 70, D 60.")
    b:Note("Idle time counts gaps of half a second or more between casts, channels, global cooldowns and wand shots. Moving or waiting for a boss phase counts as idle too, so compare fights on the same boss.")

    b:Space(6)
    b:Buttons({ UI.ResetButton("Fight Review", function()
        local p = Profile()
        p.reviewEnabled, p.reviewOpen, p.reviewMinSeconds = true, "MANUAL", 20
        p.reviewShowGrade, p.reviewChatLine = true, false
        MarkChanged(false)
    end) })
    return panel
end
