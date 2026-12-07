-- Fight Review settings page.
WarlockHudOptionsReview = {}

function WarlockHudOptionsReview.Build(context)
    local Panel, Profile, MarkChanged = context.Panel, context.Profile, context.MarkChanged
    local UI = WarlockHudUI

    local panel = Panel("Grimoire - Fight Review")
    local b = UI.Builder(panel, -50)
    b:Note("After each fight Grimoire can grade how you played and list the top things to fix: DoT uptime, idle time, mana errors, interrupted and failed casts, cut channels, lower ranks, shards, your demon and deaths, plus the spells you cast. Forever doesn't let addons read the combat log, so it works from your own casts; uptime and clips are estimates.")

    b:Section("Fight review", nil, {
        { text = "Open last review", width = 140, onClick = function()
            if WarlockHudFightReview then WarlockHudFightReview.Open(1) end
        end, tooltip = "Also from the shard orb's right-click menu, or /whud review." },
        { text = "Show the guide", width = 130, onClick = function()
            if WarlockHudFightReview and WarlockHudFightReview.OpenGuide then WarlockHudFightReview.OpenGuide() end
        end, tooltip = "A short walkthrough of each part of a review and what to do about it. Also the ? button in the review window." },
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
    b:Row({ type = "toggle", text = "Chat summary after each fight", rebuild = false,
            tooltip = "Prints the review's one-line summary and the DoT and mana summary (DoTs cast, cut short, clipped, mana wasted) in your chat window after each fight. Only you see it.",
            get = function() return Profile().reviewChatLine == true end,
            set = function(value)
                local p = Profile()
                p.reviewChatLine = value and true or false
                p.tapwiseFightSummary = value and true or false
            end },
        { type = "button", text = "Saved fights", button = "Clear", width = 90,
            tooltip = "Deletes this character's saved reviews.",
            onClick = function()
                if WarlockHudFightReview then WarlockHudFightReview.Clear() end
                print("|cff9482c9Grimoire:|r Fight reviews cleared.")
            end })

    b:Section("How it is graded")
    b:Note("The score starts at 100. DoT uptime (est.) costs up to 40 points, time not casting up to 25, early re-casts, mana errors and interrupted casts up to 10 each, failed casts (range, line of sight, facing) up to 8, channels cut short up to 6, lower-rank casts up to 5, losing your demon 10, and dying 15. A+ is 95 or more, A 90, B 80, C 70, D 60.")
    b:Note("Idle time counts gaps of half a second or more between casts, channels, global cooldowns and wand shots. Moving or waiting for a boss phase counts as idle too, so compare fights on the same boss.")

    b:Space(6)
    b:Buttons({ UI.ResetButton("Fight Review", function()
        local p = Profile()
        p.reviewEnabled, p.reviewOpen, p.reviewMinSeconds = true, "MANUAL", 20
        p.reviewShowGrade, p.reviewChatLine, p.tapwiseFightSummary = true, false, false
        MarkChanged(false)
    end) })
    return panel
end
