-- Soulstone and Healthstone settings page.
WarlockHudOptionsStones = {}

function WarlockHudOptionsStones.Build(context)
    local Panel, Profile, RefreshAll = context.Panel, context.Profile, context.RefreshAll
    local UI = WarlockHudUI

    local stones = Panel("Grimoire - Stones & Reagents")
    local b = UI.Builder(stones, -50)

    local function Stones()
        local profile = Profile()
        profile.stones = profile.stones or {}
        return profile.stones
    end
    local function Stone(text, key, defaultOn, tooltip, onChange)
        return { type = "toggle", text = text, rebuild = false, tooltip = tooltip,
            get = function()
                local value = Stones()[key]
                return value == nil and defaultOn or value == true
            end,
            set = function(value)
                Stones()[key] = value
                if onChange then onChange() end
            end }
    end

    local function StoneOn(key) return function() return Stones()[key] ~= false end end
    local NAMES = { firestone = "Firestone", spellstone = "Spellstone" }
    b:Section("Weapon stone")
    b:Row({ type = "dropdown", text = "Stone to use", menuWidth = 200,
        values = { { key = "auto", label = "Automatic (from talents)" },
            { key = "firestone", label = "Firestone" }, { key = "spellstone", label = "Spellstone" } },
        tooltip = "The stone the missing-buffs reminder and the stone buttons ask for. Automatic picks Firestone when you have more Destruction than Affliction points, which can be wrong for Shadow Bolt builds that take Destruction talents.",
        get = function() return Profile().preferredStone or "auto" end,
        set = function(value) Profile().preferredStone = value ~= "auto" and value or nil end })
    b:Status(function()
        local api = WarlockHudAPI
        local auto = api and api.AutoStone and api.AutoStone()
        local used = api and api.PreferredStone and api.PreferredStone()
        if not used then return "" end
        local text = "Asking for: " .. (NAMES[used] or used)
        if not Profile().preferredStone and auto then
            text = text .. " (your talents read as a " .. (auto == "firestone" and "Fire" or "Shadow") .. " build)"
        end
        return text
    end)
    b:Section("Soulstone")
    b:Under(StoneOn("soulstoneTracker")):Status(function()
        local status = WarlockHudSoulstoneText and WarlockHudSoulstoneText()
        return status and ("Applied: " .. status) or "No Soulstone recorded right now."
    end)
    local warn = Stone("Warn on expiry or loss", "notifySoulstoneLoss", false)
    warn.hidden = function() return Stones().soulstoneTracker == false end
    b:Row(Stone("Soulstone tracker", "soulstoneTracker", true), warn)

    b:Section("Healthstones")
    b:Row(Stone("Track completed trades", "distributionTracker", true,
            "Supplied means a completed trade was recorded; current possession is unknown. The chat line for a trade is on the Notifications page."),
        Stone("Auto-place one in trades", "autoPlaceHealthstone", false,
            "Only in an empty trade with a matched group member. You must press Accept yourself."))
    b:Row(Stone("Healthstone button on the trade window", "tradeHealthstoneButton", true,
            "A Healthstone button beside your portrait in the trade window. Click it to put your biggest Healthstone in the trade; with none in your bags it makes one of your best rank (1 Soul Shard) and puts that in. You still press Accept yourself.",
            function()
                if WarlockHudTradeHealthstoneUpdate then WarlockHudTradeHealthstoneUpdate() end
            end))
    local tracked = b:Under(StoneOn("distributionTracker"))
    tracked:Status(function()
        return WarlockHudDistributionSummary and WarlockHudDistributionSummary()
            or "Distribution list unavailable"
    end, 3)
    tracked:Buttons({ { text = "Clear supplied list", width = 160, tooltip = "Starts a new round: everyone can be offered stones again.", onClick = function()
        if WarlockHudResetDistribution then WarlockHudResetDistribution() end
        RefreshAll()
    end } })
    -- Options.lua adds the reagent restock sections below.
    stones.whudBuilder = b
    return stones
end
