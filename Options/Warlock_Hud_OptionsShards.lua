-- Soul Shards settings page. Shard deletion remains in the core addon.
WarlockHudOptionsShards = {}

function WarlockHudOptionsShards.Build(context)
    local api = context.api
    local Panel = context.Panel
    local Profile, DefaultProfile, MarkChanged = context.Profile, context.DefaultProfile, context.MarkChanged
    local UI = WarlockHudUI

    local shards = Panel("Grimoire - Soul Shards")
    local b = UI.Builder(shards, -50)
    local function RefreshShardWarning()
        MarkChanged(false)
        if api.RefreshShardWarning then api.RefreshShardWarning() end
    end
    -- A slider is greyed out while a Soul Bag option overrides it.
    local function BagOverrides(optionKey)
        return Profile()[optionKey] ~= false and api.LargestSoulBag
            and api.LargestSoulBag() ~= nil
    end

    local onUtilityBar = function() return WarlockHudOptionsModes.UtilityShards() end
    local function KeepBag() return Profile().shardKeepFromBag ~= false end

    -- Laid out as Warlock Kit lays out a page: related settings in titled
    -- cards, the fine-tuning folded away, longer explanations in tooltips.
    -- The deletion warning stays in plain sight.
    b:Card("Keeping shards", "Trimming (the shard orb's red badge, the shard icon, its key binding or the macro under Trim while you cast) deletes one shard above what you keep, regular bags first.")
    b:Row({ type = "dropdown", text = "Keep", rebuild = false, menuWidth = 170,
            values = { { key = "bag", label = "A full soul bag" }, { key = "count", label = "This many" } },
            tooltip = "A full soul bag: keep as many shards as your largest equipped soul bag holds. This many: keep the number you set.",
            get = function() return KeepBag() and "bag" or "count" end,
            set = function(value) Profile().shardKeepFromBag = value == "bag" end,
            onChange = RefreshShardWarning },
        { type = "either", options = {
            { type = "slider", text = "Without a soul bag", key = "shardKeepCount", min = 0, max = 64,
                rebuild = false, hidden = function() return not KeepBag() end,
                tooltip = "Shards to keep while no soul bag is equipped. Default 8." },
            { type = "slider", text = "How many", key = "shardKeepCount", min = 0, max = 64,
                rebuild = false, hidden = KeepBag, tooltip = "Default 8." },
        } })
    local warning = b:Note("Trimming permanently deletes one shard per press. It stops at what you keep and also works in combat.")
    warning:SetTextColor(1, 0.65, 0.25)

    local function Colouring() return Profile().shardWarningsEnabled ~= false end
    b:Card("Shard count colours", "Red when you are low on shards, yellow when you have more than your soul bag holds or shards sit in regular bags.")
    b:Row({ type = "toggle", text = "Colour the shard count", key = "shardWarningsEnabled", onChange = RefreshShardWarning,
            tooltip = "Red when you are low on shards, yellow when you have more than your soul bag holds or shards sit in regular bags. The exact counts are under Warning counts." },
        { type = "toggle", text = "Yellow when the bag overflows", key = "shardHighFromBag", default = true,
            onChange = RefreshShardWarning, hidden = function() return not Colouring() end,
            tooltip = "Yellow when you have more shards than your largest soul bag holds, or shards sit in regular bags while a soul bag is equipped. Off, or without a soul bag, the Yellow at or above count applies." })

    -- The exact counts matter only while the count is coloured.
    b:Under(Colouring):Card("Warning counts", "The exact counts for the red and yellow shard count.", { fold = true })
    b:Under(Colouring):Row({ type = "slider", text = "Red at or below", key = "shardLowThreshold", onChange = RefreshShardWarning,
            limits = function() return 0, math.max(0, ((Profile() or {}).shardHighThreshold or 1) - 1) end },
        { type = "slider", text = "Yellow at or above", key = "shardHighThreshold", onChange = RefreshShardWarning,
            limits = function() return ((Profile() or {}).shardLowThreshold or 0) + 1, 64 end,
            hidden = function() return BagOverrides("shardHighFromBag") end })

    -- Trim while casting: a macro line or key binding is the press the game
    -- requires for each delete.
    b:Card("Trim while you cast", "Life Tap works in the macro too. Or bind a key: Key Bindings > Grimoire > Trim one Soul Shard.", { fold = true })
    local box = b:Custom(52)
    local label = box:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    label:SetPoint("TOPLEFT", box, "TOPLEFT", 14, -8)
    label:SetText("Copy into a macro")
    local hint = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -6)
    hint:SetText("or bind Key Bindings > Grimoire > Trim one Soul Shard")
    local macroFrame = CreateFrame("Frame", nil, box)
    macroFrame:SetSize(220, 44)
    macroFrame:SetPoint("TOPRIGHT", box, "TOPRIGHT", -12, -4)
    local macroBackground = macroFrame:CreateTexture(nil, "BACKGROUND")
    macroBackground:SetAllPoints(macroFrame)
    macroBackground:SetColorTexture(0, 0, 0, 0.6)
    local macroBox = CreateFrame("EditBox", nil, macroFrame)
    macroBox:SetMultiLine(true)
    macroBox:SetAutoFocus(false)
    macroBox:SetPoint("TOPLEFT", macroFrame, "TOPLEFT", 6, -5)
    macroBox:SetPoint("BOTTOMRIGHT", macroFrame, "BOTTOMRIGHT", -6, 5)
    macroBox:SetFontObject("ChatFontNormal")
    local macroText = "/grim trimshard\n/cast Drain Soul"
    macroBox:SetText(macroText)
    macroBox:SetScript("OnTextChanged", function(self, userInput)
        if userInput then self:SetText(macroText) end
    end)
    macroBox:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    macroBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

    -- The standalone icon matters only while neither the orb nor the
    -- Utility Bar row stands in for it.
    local function IconShown()
        local enabled = Profile().enabled.soulshards
        if enabled ~= nil then return enabled == true end
        return api.FeatureSpellLearned and api.FeatureSpellLearned("soulshards") == true
    end
    local ib = b:Under(function() return not onUtilityBar() end)
    ib:Card("Shard icon", "Used while the shard orb is off and the Utility Bar is not a row with its Shards button. Hidden until Drain Soul is learned by default; turn it on early to place it with /grim move or Edit Mode.")
    ib:Row({ type = "toggle", text = "Show the shard icon", get = IconShown,
            set = function(value) Profile().enabled.soulshards = value and true or false end },
        { type = "slider", text = "Icon size", key = "shardSize", min = 16, max = 64,
            hidden = function() return not IconShown() end })
    b:EndCard()

    b:Buttons({
        UI.ResetButton("Soul Shards", function()
            local defaults = DefaultProfile()
            Profile().enabled.soulshards = nil
            Profile().shardSize = defaults.shardSize
            Profile().shardKeepCount = defaults.shardKeepCount
            Profile().shardWarningsEnabled = defaults.shardWarningsEnabled
            Profile().shardLowThreshold = defaults.shardLowThreshold
            Profile().shardHighThreshold = defaults.shardHighThreshold
            Profile().shardWarnOverflow = defaults.shardWarnOverflow
            Profile().shardHighFromBag = defaults.shardHighFromBag
            Profile().shardKeepFromBag = defaults.shardKeepFromBag
            RefreshShardWarning()
            MarkChanged()
        end),
    })
    return shards
end
