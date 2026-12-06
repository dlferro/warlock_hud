-- Soulstone and Healthstone settings page.
WarlockHudOptionsStones = {}

function WarlockHudOptionsStones.Build(context)
    local Panel, Profile, RefreshAll = context.Panel, context.Profile, context.RefreshAll
    local UI = WarlockHudUI

    local stones = Panel("Warlock HUD - Stones")
    local b = UI.Builder(stones, -50)

    local function Stones()
        local profile = Profile()
        profile.stones = profile.stones or {}
        return profile.stones
    end
    -- Name, countdown and flash draw on the Soulstone row icon, which the
    -- combined bar replaces.
    local function CombinedBar() return WarlockHudOptionsModes.Combined() end
    local function Stone(text, key, defaultOn, tooltip, onChange, rowIconOnly)
        return { type = "toggle", text = text, rebuild = false,
            tooltip = rowIconOnly and ((tooltip and (tooltip .. " ") or "")
                .. "Drawn on the Soulstone icon, so it is off while the combined missing bar is on.") or tooltip,
            disabled = rowIconOnly and CombinedBar or nil,
            get = function()
                local value = Stones()[key]
                return value == nil and defaultOn or value == true
            end,
            set = function(value)
                Stones()[key] = value
                if onChange then onChange() end
            end }
    end

    b:Section("Soulstone")
    b:Status(function()
        local status = WarlockHudSoulstoneText and WarlockHudSoulstoneText()
        return status and ("Applied: " .. status) or "No Soulstone recorded right now."
    end)
    b:Row(Stone("Soulstone tracker", "soulstoneTracker", true),
        Stone("Show recipient name", "showSoulstoneName", true, nil, nil, true))
    b:Row(Stone("Show countdown", "showSoulstoneCountdown", true,
            "Counts down from the cast. It may be stale if the Soulstone is used or removed in combat.", nil, true),
        Stone("Warn on expiry or loss", "notifySoulstoneLoss", false))
    b:Row(Stone("Flash when ready", "soulstoneReadyFlash", true,
            "Flashes whenever Soulstone is off cooldown, including when you need to create or carry one.",
            function()
                if WarlockHudRefreshSoulstoneWarning then WarlockHudRefreshSoulstoneWarning() end
            end, true),
        { type = "spacer" })

    b:Section("Healthstones")
    b:Row(Stone("Track completed trades", "distributionTracker", true,
            "Supplied means a completed trade was recorded; current possession is unknown. The chat line for a trade is on the Notifications page."),
        Stone("Auto-place one in trades", "autoPlaceHealthstone", false,
            "Only in an empty trade with a matched group member. You must press Accept yourself."))
    b:Status(function()
        return WarlockHudDistributionSummary and WarlockHudDistributionSummary()
            or "Distribution list unavailable"
    end, 3)
    b:Buttons({ { text = "Clear supplied list", width = 160, tooltip = "Starts a new round: everyone can be offered stones again.", onClick = function()
        if WarlockHudResetDistribution then WarlockHudResetDistribution() end
        RefreshAll()
    end } })
    return stones
end
