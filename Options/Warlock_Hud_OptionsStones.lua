-- Soulstone and Healthstone settings page.
WarlockHudOptionsStones = {}

function WarlockHudOptionsStones.Build(context)
    local Panel, Text, Check, Button = context.Panel, context.Text, context.Check, context.Button
    local Profile, RefreshAll = context.Profile, context.RefreshAll
    local refreshers = context.refreshers

    local stones = Panel("Warlock HUD - Stones", false)
    Text(stones, "Soulstone", 20, -55, "GameFontNormal")
    local soulstoneStatus = Text(stones, "", 330, -55, "GameFontHighlightSmall")
    refreshers[#refreshers + 1] = function()
        local status = WarlockHudSoulstoneText and WarlockHudSoulstoneText()
        soulstoneStatus:SetText(status and ("Applied: " .. status) or "")
    end
    local function Stones()
        local profile = Profile()
        profile.stones = profile.stones or {}
        return profile.stones
    end
    -- Name, countdown and flash draw on the Soulstone row icon, which the
    -- combined bar replaces.
    local rowIconOnly = WarlockHudOptionsShowWhen(stones, function()
        return not WarlockHudOptionsModes.Combined()
    end)
    local function StoneCheck(y, label, key, defaultOn, tooltip, onChange, parent)
        Check(parent or stones, 20, y, label,
            function()
                local value = Stones()[key]
                return value == nil and defaultOn or value == true
            end,
            function(value)
                Stones()[key] = value
                if onChange then onChange() end
            end,
            tooltip, false)
    end
    StoneCheck(-80, "Enable Soulstone tracker", "soulstoneTracker", true)
    StoneCheck(-115, "Show recipient name", "showSoulstoneName", true,
        nil, nil, rowIconOnly)
    StoneCheck(-150, "Show estimated countdown", "showSoulstoneCountdown", true,
        "Uses a safe out-of-combat aura observation. It may be stale during combat.",
        nil, rowIconOnly)
    StoneCheck(-185, "Notify on expiry or uncertain loss", "notifySoulstoneLoss", false)
    StoneCheck(-220, "Flash Soulstone when available and off cooldown",
        "soulstoneReadyFlash", true,
        "Flashes whenever Soulstone is off cooldown, including when you need to create or carry one.",
        function()
            if WarlockHudRefreshSoulstoneWarning then
                WarlockHudRefreshSoulstoneWarning()
            end
        end, rowIconOnly)
    Text(rowIconOnly, "Details appear only while the Soulstone aura is confirmed active.",
        48, -253, "GameFontHighlightSmall")
    Text(stones, "Healthstones", 20, -285, "GameFontNormal")
    StoneCheck(-310, "Track completed Healthstone trades", "distributionTracker", true)
    StoneCheck(-345, "Auto-place one Healthstone for group members", "autoPlaceHealthstone", false,
        "Only in an empty trade with a matched group member. You must press Accept yourself.")
    StoneCheck(-380, "Notify me after a recorded distribution", "notifyDistribution", false)
    Text(stones, "Supplied means a completed trade was recorded; current possession is unknown.",
        48, -415, "GameFontHighlightSmall")
    local distributionText = Text(stones, "", 20, -445, "GameFontHighlightSmall")
    distributionText:SetWidth(610)
    distributionText:SetJustifyH("LEFT")
    refreshers[#refreshers + 1] = function()
        distributionText:SetText(WarlockHudDistributionSummary and WarlockHudDistributionSummary()
            or "Distribution list unavailable")
    end
    Button(stones, "Reset supplied list", 20, -500, 155, function()
        if WarlockHudResetDistribution then WarlockHudResetDistribution() end
        RefreshAll()
    end)
    return stones
end
