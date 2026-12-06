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

    b:Section("Shard icon", "Hidden until Drain Soul is learned by default. Enable it early to arrange it in Edit Mode.")
    local onUtilityBar = function() return WarlockHudOptionsModes.UtilityShards() end
    b:Row({ type = "toggle", text = "Standalone Soul Shards icon",
            tooltip = "Appears automatically after Drain Soul is learned unless disabled. Off while the shard orb (General) or the Utility Bar's Shards button stands in for it.",
            disabled = onUtilityBar,
            get = function()
                local enabled = Profile().enabled.soulshards
                if enabled ~= nil then return enabled == true end
                return api.FeatureSpellLearned and api.FeatureSpellLearned("soulshards") == true
            end,
            set = function(value) Profile().enabled.soulshards = value and true or false end },
        { type = "slider", text = "Icon size", key = "shardSize", min = 16, max = 64,
            disabled = onUtilityBar })

    b:Section("Reserve", "Clicking the shard icon, or the shard orb's red trim badge, destroys one shard above your reserve, regular bags first.")
    b:Row({ type = "toggle", text = "Keep a full Soul Bag", key = "shardKeepFromBag", default = true, rebuild = false,
            tooltip = "Clicking the shard icon destroys shards above your largest equipped soul bag's size. Without a soul bag, the minimum applies." },
        { type = "slider", text = "Minimum to keep", key = "shardKeepCount", min = 0, max = 64, rebuild = false,
            disabled = function() return BagOverrides("shardKeepFromBag") end,
            tooltip = "Default 8. Greyed out while Keep a full Soul Bag applies." })
    local warning = b:Note("Clicking the icon (or the orb's red trim badge) permanently destroys one shard. Deletion stops at your reserve and also works in combat, one shard per press.")
    warning:SetTextColor(1, 0.65, 0.25)

    b:Section("Warnings")
    b:Row({ type = "toggle", text = "Shard count warnings", key = "shardWarningsEnabled", onChange = RefreshShardWarning },
        { type = "toggle", text = "Yellow when the bag overflows", key = "shardHighFromBag", default = true,
            onChange = RefreshShardWarning,
            tooltip = "Turns yellow when you have more shards than your largest equipped soul shard bag holds, or when shards sit in regular bags while a soul bag is equipped. A full bag stays normal. Off, or without a soul bag, the Yellow slider applies." })
    b:Row({ type = "slider", text = "Red at or below", key = "shardLowThreshold", onChange = RefreshShardWarning,
            limits = function() return 0, math.max(0, ((Profile() or {}).shardHighThreshold or 1) - 1) end },
        { type = "slider", text = "Yellow at or above", key = "shardHighThreshold", onChange = RefreshShardWarning,
            limits = function() return ((Profile() or {}).shardLowThreshold or 0) + 1, 64 end,
            disabled = function() return BagOverrides("shardHighFromBag") end })

    -- Trim while casting: a macro line or key binding is the press the game
    -- requires for each delete.
    b:Section("Trim while you cast", "Life Tap works in the macro too. Or bind a key: Key Bindings > Grimoire > Trim one Soul Shard.")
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
    local macroText = "/whud trimshard\n/cast Drain Soul"
    macroBox:SetText(macroText)
    macroBox:SetScript("OnTextChanged", function(self, userInput)
        if userInput then self:SetText(macroText) end
    end)
    macroBox:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    macroBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

    b:Space(6)
    b:Buttons({
        { text = "Reset warnings to default", width = 200, tooltip = "Puts the low and high shard warning counts back to their defaults.", onClick = function()
            local defaults = DefaultProfile()
            Profile().shardLowThreshold = defaults.shardLowThreshold
            Profile().shardHighThreshold = defaults.shardHighThreshold
            RefreshShardWarning()
        end },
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
