-- Soul Shards settings page. Shard deletion remains in the core addon.
WarlockHudOptionsShards = {}

function WarlockHudOptionsShards.Build(context)
    local api = context.api
    local Panel, Text, Check, Button = context.Panel, context.Text, context.Check, context.Button
    local SizeSlider, ResetPageButton = context.SizeSlider, context.ResetPageButton
    local Profile, DefaultProfile, MarkChanged = context.Profile, context.DefaultProfile, context.MarkChanged
    local refreshers = context.refreshers

    local shards = Panel("Warlock HUD - Soul Shards")
    Text(shards, "Hidden until Drain Soul is learned by default. Enable it early to arrange in Edit Mode.",
        20, -50, "GameFontHighlightSmall")
    Text(shards, "Shard icon", 20, -80, "GameFontNormal")
    Check(shards, 20, -105, "Show standalone Soul Shards icon (when the utility bar has no Shards button)",
        function()
            local enabled = Profile().enabled.soulshards
            if enabled ~= nil then return enabled == true end
            return api.FeatureSpellLearned
                and api.FeatureSpellLearned("soulshards") == true
        end,
        function(value)
            Profile().enabled.soulshards = value and true or false
        end,
        "Appears automatically after Drain Soul is learned unless disabled. Enable early to show it before then.")
    SizeSlider(shards, "Shard icon size", "shardSize", 16, 64, 20, -140)
    -- A slider is greyed out while a Soul Bag option overrides it.
    local function BagOverrides(optionKey)
        return Profile()[optionKey] ~= false and api.LargestSoulBag
            and api.LargestSoulBag() ~= nil
    end
    local function ShardNumberSlider(label, key, y, limits, onChange, overriddenBy)
        Text(shards, label, 20, y - 5, "GameFontHighlight")
        local slider = CreateFrame("Slider", nil, shards, "OptionsSliderTemplate")
        slider:SetSize(165, 17)
        slider:SetPoint("TOPLEFT", shards, "TOPLEFT", 245, y - 3)
        slider:SetValueStep(1)
        local valueText = Text(shards, "", 470, y - 5, "GameFontHighlight")
        local function Clamp(value)
            local minimum, maximum = limits()
            return math.max(minimum, math.min(maximum, math.floor(value + 0.5)))
        end
        local function Commit(value)
            value = Clamp(value)
            slider:SetValue(value)
            if Profile()[key] ~= value then
                Profile()[key] = value
                if onChange then onChange() end
                MarkChanged(false)
            end
        end
        slider:SetScript("OnValueChanged", function(_, value)
            valueText:SetText(tostring(Clamp(value)))
        end)
        slider:SetScript("OnMouseUp", function(self) Commit(self:GetValue()) end)
        local minus = Button(shards, "-", 210, y, 24, function()
            Commit(Profile()[key] - 1)
        end)
        local plus = Button(shards, "+", 420, y, 24, function()
            Commit(Profile()[key] + 1)
        end)
        refreshers[#refreshers + 1] = function()
            local minimum, maximum = limits()
            slider:SetMinMaxValues(minimum, maximum)
            local value = Profile()[key]
            slider:SetValue(value)
            valueText:SetText(tostring(value))
            local overridden = overriddenBy and BagOverrides(overriddenBy)
            minus:SetEnabled(not overridden and value > minimum)
            plus:SetEnabled(not overridden and value < maximum)
            slider:SetEnabled(not overridden)
            slider:SetAlpha(overridden and 0.4 or 1)
            valueText:SetAlpha(overridden and 0.4 or 1)
        end
    end
    Text(shards, "Shard reserve", 20, -185, "GameFontNormal")
    ShardNumberSlider("Minimum shards to keep", "shardKeepCount", -210,
        function() return 0, 64 end, nil, "shardKeepFromBag")
    Check(shards, 20, -235, "Keep a full Soul Bag",
        function() return Profile().shardKeepFromBag ~= false end,
        function(value) Profile().shardKeepFromBag = value end,
        "Clicking the shard icon destroys shards above your largest equipped soul bag's size. Without a soul bag, the Minimum slider applies.", false)
    Button(shards, "Use default 8", 520, -210, 125, function()
        if Profile().shardKeepCount ~= 8 then
            Profile().shardKeepCount = 8
            MarkChanged(false)
        end
    end)
    local shardWarning = Text(shards,
        "Clicking the icon permanently destroys one shard, regular bags first.",
        20, -480, "GameFontHighlightSmall")
    shardWarning:SetTextColor(1, 0.65, 0.25)
    Text(shards, "Deletion stops at your reserve and also works in combat, one shard per press.",
        20, -500, "GameFontHighlightSmall")
    -- Trim while casting: a macro line or key binding is the press the game
    -- requires for each delete.
    Text(shards, "Trim while you cast", 520, -265, "GameFontNormal")
    Text(shards, "Copy into a macro:", 520, -287, "GameFontHighlightSmall")
    -- A plain framed box: InputBoxTemplate's art is one line tall.
    local macroFrame = CreateFrame("Frame", nil, shards)
    macroFrame:SetSize(180, 44)
    macroFrame:SetPoint("TOPLEFT", shards, "TOPLEFT", 520, -303)
    local macroBackground = macroFrame:CreateTexture(nil, "BACKGROUND")
    macroBackground:SetAllPoints(macroFrame)
    macroBackground:SetColorTexture(0, 0, 0, 0.6)
    for _, edge in ipairs({
        { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true },
        { "TOPLEFT", "BOTTOMLEFT", false }, { "TOPRIGHT", "BOTTOMRIGHT", false },
    }) do
        local line = macroFrame:CreateTexture(nil, "BORDER")
        line:SetColorTexture(0.5, 0.5, 0.5, 0.9)
        line:SetPoint(edge[1], macroFrame, edge[1])
        line:SetPoint(edge[2], macroFrame, edge[2])
        if edge[3] then line:SetHeight(1) else line:SetWidth(1) end
    end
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
    Text(shards, "Life Tap works too. Or bind a key:", 520, -355, "GameFontHighlightSmall")
    Text(shards, "Key Bindings > Warlock HUD", 520, -371, "GameFontHighlightSmall")
    Text(shards, "> Trim one Soul Shard", 520, -387, "GameFontHighlightSmall")
    Text(shards, "Shard warnings", 20, -265, "GameFontNormal")
    local function RefreshShardWarning()
        if api.RefreshShardWarning then api.RefreshShardWarning() end
    end
    Check(shards, 20, -290, "Enable shard warnings",
        function() return Profile().shardWarningsEnabled end,
        function(value)
            Profile().shardWarningsEnabled = value
            RefreshShardWarning()
        end, nil, false)
    ShardNumberSlider("Red at or below", "shardLowThreshold", -330,
        function() return 0, Profile().shardHighThreshold - 1 end, RefreshShardWarning)
    ShardNumberSlider("Yellow at or above", "shardHighThreshold", -370,
        function() return Profile().shardLowThreshold + 1, 64 end, RefreshShardWarning,
        "shardHighFromBag")
    Check(shards, 20, -410, "Warn when shards overflow the Soul Bag",
        function() return Profile().shardWarnOverflow end,
        function(value)
            Profile().shardWarnOverflow = value
            RefreshShardWarning()
        end,
        "Detects shards in regular bags while a Soul Bag is equipped.", false)
    Check(shards, 205, -445, "Yellow only when my Soul Bag overflows",
        function() return Profile().shardHighFromBag ~= false end,
        function(value)
            Profile().shardHighFromBag = value
            RefreshShardWarning()
        end,
        "Turns yellow once you have more shards than your largest equipped soul shard bag holds, instead of using the Yellow slider. A full bag stays normal. Without a soul bag, the slider applies.", false)
    Button(shards, "Use warning defaults", 20, -445, 165, function()
        local defaults = DefaultProfile()
        Profile().shardLowThreshold = defaults.shardLowThreshold
        Profile().shardHighThreshold = defaults.shardHighThreshold
        RefreshShardWarning()
        MarkChanged(false)
    end)
    ResetPageButton(shards, "Soul Shards", function()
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
    end)
    return shards
end
