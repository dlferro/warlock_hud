-- Row settings pages. Each page is built by Options/Warlock_Hud_Options.lua after shared controls exist.
WarlockHudOptionsRows = {}

function WarlockHudOptionsRows.BuildLayout(context)
    local api, layout = context.api, context.layout
    local Text, Check = context.Text, context.Check
    local SizeSlider, LinkedTargetUtilityRows = context.SizeSlider, context.LinkedTargetUtilityRows
    local ResetRowValues, ResetPageButton = context.ResetRowValues, context.ResetPageButton
    local DefaultProfile, Profile, MarkChanged = context.DefaultProfile, context.Profile, context.MarkChanged

    Text(layout, "Top-right checks enable or disable each icon. Drag grips to reorder; move rows in Edit Mode.",
        20, -50, "GameFontHighlightSmall")
    Text(layout, "Icon sizes", 20, -72, "GameFontNormal")
    SizeSlider(layout, "Target DoT icon size", "mainSize", 16, 96, 20, -95)
    SizeSlider(layout, "Utility icon size", "cooldownSize", 16, 64, 20, -125)
    local nameplatesY = LinkedTargetUtilityRows(layout)
    Text(layout, "Nameplates", 20, nameplatesY, "GameFontNormal")
    Check(layout, 20, nameplatesY - 20, "20% health marker",
        function() return Profile().enabled.executeMarker ~= false end,
        function(value)
            if value then
                Profile().enabled.executeMarker = nil
            else
                Profile().enabled.executeMarker = false
            end
        end,
        "Show the marker on attackable nameplates, the target health bar, and Multi-Target rows.")
    Check(layout, 235, nameplatesY - 20, "35% health marker",
        function() return Profile().enabled.executeMarker35 ~= false end,
        function(value)
            if value then
                Profile().enabled.executeMarker35 = nil
            else
                Profile().enabled.executeMarker35 = false
            end
        end,
        "Show the marker on attackable nameplates, the target health bar, and Multi-Target rows.")
    ResetPageButton(layout, "Rows & Layout", function()
        local defaults = DefaultProfile()
        ResetRowValues("mainSize", "mainOrder", api.MainKeys, defaults)
        ResetRowValues("cooldownSize", "cooldownOrder", api.CooldownKeys, defaults)
        WarlockHudSpecAuras.ResetOrder(Profile())
        Profile().enabled.executeMarker = nil
        Profile().enabled.executeMarker35 = nil
        MarkChanged()
    end, 470, nameplatesY - 48)
end

function WarlockHudOptionsRows.BuildConsumes(context)
    local api = context.api
    local Panel, Text, Check = context.Panel, context.Text, context.Check
    local SizeSlider, OrderSection = context.SizeSlider, context.OrderSection
    local ResetRowValues, ResetPageButton = context.ResetRowValues, context.ResetPageButton
    local DefaultProfile, Profile, MarkChanged = context.DefaultProfile, context.Profile, context.MarkChanged

    local consumeLayout = Panel("Warlock HUD - Consumes")
    Text(consumeLayout, "Tile checkboxes enable or disable each tracker. Drag gold grips to reorder; move row in Edit Mode.",
        20, -50, "GameFontHighlightSmall")
    Check(consumeLayout, 20, -80, "Enable Consumes row",
        function() return Profile().consumesEnabled ~= false end,
        function(value)
            Profile().consumesEnabled = value
            if api.RefreshRowVisibility then api.RefreshRowVisibility() end
        end, "The row stays movable in Edit Mode when disabled. In the combined bar, this hides consumes from the bar.", false)
    Check(consumeLayout, 300, -80, "One missing-only bar with Buffs",
        function() return Profile().combinedMissingBar ~= false end,
        function(value) Profile().combinedMissingBar = value end,
        "Same setting as on the Buffs page. Active consumes hide; missing ones appear after missing buffs in one bar.")
    Text(consumeLayout, "Icon size (separate rows only; the combined bar uses the Buffs size)",
        20, -125, "GameFontNormal")
    SizeSlider(consumeLayout, "Consume icon size", "consumeSize", 16, 64, 20, -150)
    local trackedFrame = CreateFrame("Frame", nil, consumeLayout)
    trackedFrame:SetSize(504, 144)
    trackedFrame:SetPoint("TOPLEFT", consumeLayout, "TOPLEFT", 50, -221)
    local trackedBackground = trackedFrame:CreateTexture(nil, "BACKGROUND")
    trackedBackground:SetAllPoints(trackedFrame)
    trackedBackground:SetColorTexture(0.025, 0.035, 0.05, 0.55)
    for _, edgeInfo in ipairs({
        { "TOP", trackedFrame:GetWidth(), 1 },
        { "BOTTOM", trackedFrame:GetWidth(), 1 },
        { "LEFT", 1, trackedFrame:GetHeight() },
        { "RIGHT", 1, trackedFrame:GetHeight() },
    }) do
        local edge = trackedFrame:CreateTexture(nil, "BORDER")
        edge:SetSize(edgeInfo[2], edgeInfo[3])
        edge:SetPoint(edgeInfo[1], trackedFrame, edgeInfo[1])
        edge:SetColorTexture(0.7, 0.54, 0.2, 0.75)
    end
    OrderSection(consumeLayout, "Tracked consumables", "consumeOrder", api.ConsumeKeys,
        -185, 6, function()
            local defaults = DefaultProfile()
            ResetRowValues("consumeSize", "consumeOrder", api.ConsumeKeys, defaults)
            for _, key in ipairs(api.ConsumeKeys) do
                Profile().enabled[key] = defaults.enabled[key]
            end
            Profile().consumeReminders = defaults.consumeReminders
            Profile().colorActiveConsumes = nil
            MarkChanged()
        end, 80, 68, true, true, 74, 70)
    Text(consumeLayout, "Reminder settings", 20, -380, "GameFontNormal")
    Text(consumeLayout, "Reminder checkboxes control flashing alerts only; tile checks control tracker visibility.",
        20, -400, "GameFontHighlightSmall")
    for index, option in ipairs({
        { "wellfed", "Well Fed" }, { "flask", "Flask" },
        { "spelldamage", "Spell Damage" }, { "shadow", "Shadow Damage" },
        { "fire", "Fire Damage" }, { "wizardoil", "Weapon Stone" },
        { "weaponoil", "Wizard Oil" },
        { "manaregen", "Mana Regeneration" }, { "owl", "Owl" },
        { "wickedregen", "Wicked Regen" },
        { "greaterfortitude", "Greater Fortitude" },
        { "phalanx", "Phalanx" }, { "whale", "Whale" },
    }) do
        local key, label = option[1], option[2]
        Check(consumeLayout, 20 + ((index - 1) % 5) * 140,
            -420 - math.floor((index - 1) / 5) * 26, label,
            function() return Profile().consumeReminders[key] == true end,
            function(value)
                Profile().consumeReminders[key] = value
                if api.RefreshConsumableGlows then api.RefreshConsumableGlows() end
            end, "Only flashes when this tracker is enabled and the effect is confirmed missing.",
            false)
    end
    Text(consumeLayout, "Appearance", 20, -500, "GameFontNormal")
    Check(consumeLayout, 125, -496, "Color when active; grey when missing",
        function() return Profile().colorActiveConsumes ~= false end,
        function(value)
            if value then Profile().colorActiveConsumes = nil
            else Profile().colorActiveConsumes = false end
        end, "On (default): color when active, grey when missing. Off reverses the colors.")
    ResetPageButton(consumeLayout, "Consumes", function()
        local defaults = DefaultProfile()
        ResetRowValues("consumeSize", "consumeOrder", api.ConsumeKeys, defaults)
        for _, key in ipairs(api.ConsumeKeys) do
            Profile().enabled[key] = defaults.enabled[key]
        end
        Profile().consumeReminders = defaults.consumeReminders
        Profile().consumesEnabled = nil
        Profile().showOutOfCombat.consumes = nil
        Profile().colorActiveConsumes = nil
        MarkChanged()
    end, 450, -496)
    return consumeLayout
end

function WarlockHudOptionsRows.BuildBuffs(context)
    local api = context.api
    local Panel, Text, Check = context.Panel, context.Text, context.Check
    local SizeSlider, OrderSection = context.SizeSlider, context.OrderSection
    local ResetRowValues, DefaultProfile = context.ResetRowValues, context.DefaultProfile
    local Profile, MarkChanged = context.Profile, context.MarkChanged

    local buffLayout = Panel("Warlock HUD - Buffs")
    Text(buffLayout, "Top-right checks enable or disable each buff. Drag grips to reorder; move row in Edit Mode.",
        20, -50, "GameFontHighlightSmall")
    local separateOnly = WarlockHudOptionsShowWhen(buffLayout, function()
        return not WarlockHudOptionsModes.Combined()
    end)
    Check(separateOnly, 430, -78, "Enable Buffs row",
        function() return Profile().buffsEnabled ~= false end,
        function(value)
            Profile().buffsEnabled = value
            if api.RefreshRowVisibility then api.RefreshRowVisibility() end
        end,
        "Show or hide the Buffs row. The row stays available in Edit Mode when disabled.",
        false)
    Text(buffLayout, "Icon size", 20, -85, "GameFontNormal")
    SizeSlider(buffLayout, "Buff icon size", "buffSize", 16, 64, 20, -110)
    local trackedFrame = CreateFrame("Frame", nil, buffLayout)
    trackedFrame:SetSize(504, 152)
    trackedFrame:SetPoint("TOPLEFT", buffLayout, "TOPLEFT", 50, -201)
    local trackedBackground = trackedFrame:CreateTexture(nil, "BACKGROUND")
    trackedBackground:SetAllPoints(trackedFrame)
    trackedBackground:SetColorTexture(0.025, 0.035, 0.05, 0.55)
    for _, edgeInfo in ipairs({
        { "TOP", trackedFrame:GetWidth(), 1 },
        { "BOTTOM", trackedFrame:GetWidth(), 1 },
        { "LEFT", 1, trackedFrame:GetHeight() },
        { "RIGHT", 1, trackedFrame:GetHeight() },
    }) do
        local edge = trackedFrame:CreateTexture(nil, "BORDER")
        edge:SetSize(edgeInfo[2], edgeInfo[3])
        edge:SetPoint(edgeInfo[1], trackedFrame, edgeInfo[1])
        edge:SetColorTexture(0.7, 0.54, 0.2, 0.75)
    end
    -- Separate rows order the Buffs row; the combined bar has one order for
    -- its self-cast buffs and consumes together.
    local separateBuffs = CreateFrame("Frame", nil, buffLayout)
    separateBuffs:SetAllPoints(buffLayout)
    local combinedItems = CreateFrame("Frame", nil, buffLayout)
    combinedItems:SetAllPoints(buffLayout)
    context.refreshers[#context.refreshers + 1] = function()
        local combined = Profile().combinedMissingBar ~= false
        separateBuffs:SetShown(not combined)
        combinedItems:SetShown(combined)
        if buffLayout.title then
            buffLayout.title:SetText(combined and "Warlock HUD - Buffs & Consumes"
                or "Warlock HUD - Buffs")
        end
    end
    OrderSection(separateBuffs, "Player buffs", "buffOrder", api.BuffKeys, -165, 8, function()
        ResetRowValues("buffSize", "buffOrder", api.BuffKeys, DefaultProfile())
        Profile().colorActiveBuffs = nil
        MarkChanged()
    end, 102, 68, true, true, 50, 50)
    -- 17 items: 9 columns keep them in two rows inside the framed area.
    local combinedColumns = math.ceil(#api.MissingBarKeys / 2)
    OrderSection(combinedItems, "Combined bar items", "missingBarOrder", api.MissingBarKeys,
        -165, combinedColumns, function()
            ResetRowValues("buffSize", "missingBarOrder", {}, DefaultProfile())
            MarkChanged()
        end, 50 + (504 - combinedColumns * 50) / 2, 68, true, true, 50, 50)
    Text(buffLayout, "Display", 20, -390, "GameFontNormal")
    Check(buffLayout, 20, -408, "One missing-only bar for buffs and consumes",
        function() return Profile().combinedMissingBar ~= false end,
        function(value) Profile().combinedMissingBar = value end,
        "On: one bar shows only your missing self-cast buffs (Demon Armor / Skin, Soul Link) and missing consumes, packed left to right. Group buffs from other players are not shown. Off: separate Buffs and Consumes rows with active timers. While auras are restricted in combat, the bar keeps the last readable state.")
    local testButton = context.Button(buffLayout, "Test bar", 470, -406, 110, function(self)
        if not api.TestMissingBar then return end
        if not api.TestMissingBar(15) then
            print("|cffff7a7aWarlock HUD:|r Turn on the combined bar first. The HUD must be built (out of combat).")
        end
    end)
    testButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Test bar")
        GameTooltip:AddLine("Shows Demon Armor / Skin, Soul Link, and every tracked consume in the combined bar as missing for 15 seconds. Click again to stop. Also: /whud testbar", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    testButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    Text(buffLayout, "Combined bar: only self-cast buffs (Demon Armor / Skin, Soul Link) plus consumes.",
        20, -436, "GameFontHighlightSmall")
    Text(buffLayout, "Group buffs, sacrifice buffs, and Unending Breath show only in the separate Buffs row.",
        20, -454, "GameFontHighlightSmall")
    Text(buffLayout, "Separate rows: missing group buffs pulse when your group has the matching class.",
        20, -472, "GameFontHighlightSmall")
    Check(separateOnly, 20, -490, "Color when active; grey when missing (separate rows)",
        function() return Profile().colorActiveBuffs ~= false end,
        function(value)
            if value then Profile().colorActiveBuffs = nil
            else Profile().colorActiveBuffs = false end
        end,
        "Separate rows only. On (default): color when active, grey when missing. Off reverses the colors. Missing-buff pulses stay red. The combined bar always shows its icons in color.")
    return buffLayout
end

function WarlockHudOptionsRows.BuildProcs(context)
    local api = context.api
    local Panel, Text = context.Panel, context.Text
    local SizeSlider, OrderSection = context.SizeSlider, context.OrderSection
    local ResetRowValues, DefaultProfile = context.ResetRowValues, context.DefaultProfile
    local MarkChanged = context.MarkChanged

    local procLayout = Panel("Warlock HUD - Procs")
    Text(procLayout, "Top-right checks enable or disable each proc. Procs show only while active; drag grips to reorder.",
        20, -50, "GameFontHighlightSmall")
    Text(procLayout, "Icon size", 20, -85, "GameFontNormal")
    SizeSlider(procLayout, "Proc size (icons and overlays)", "procSize", 20, 64, 20, -110)
    local trackedFrame = CreateFrame("Frame", nil, procLayout)
    trackedFrame:SetSize(504, 68)
    trackedFrame:SetPoint("TOPLEFT", procLayout, "TOPLEFT", 50, -201)
    local trackedBackground = trackedFrame:CreateTexture(nil, "BACKGROUND")
    trackedBackground:SetAllPoints(trackedFrame)
    trackedBackground:SetColorTexture(0.025, 0.035, 0.05, 0.55)
    for _, edgeInfo in ipairs({
        { "TOP", trackedFrame:GetWidth(), 1 },
        { "BOTTOM", trackedFrame:GetWidth(), 1 },
        { "LEFT", 1, trackedFrame:GetHeight() },
        { "RIGHT", 1, trackedFrame:GetHeight() },
    }) do
        local edge = trackedFrame:CreateTexture(nil, "BORDER")
        edge:SetSize(edgeInfo[2], edgeInfo[3])
        edge:SetPoint(edgeInfo[1], trackedFrame, edgeInfo[1])
        edge:SetColorTexture(0.7, 0.54, 0.2, 0.75)
    end
    OrderSection(procLayout, "Active procs", "procOrder", api.ProcKeys, -165, 7, function()
        ResetRowValues("procSize", "procOrder", api.ProcKeys, DefaultProfile())
        MarkChanged()
    end, 127, 68, true, true, 50, 50)
    Text(procLayout, "Power Infusion and Nightfall (Shadow Trance) pulse with a countdown.",
        20, -310, "GameFontHighlightSmall")
    context.Button(procLayout, "Test procs", 20, -340, 120, function()
        if not (WarlockHudPreview and WarlockHudPreview.Procs()) then
            print("|cffff7a7aWarlock HUD:|r The HUD must be built and a proc enabled to preview.")
        end
    end)
    Text(procLayout, "Shows each enabled proc as it will appear, overlay or icon.",
        150, -345, "GameFontHighlightSmall")
    context.Check(procLayout, 20, -380, "Show procs as overlays around your character",
        function() return context.Profile().procStyle ~= "icons" end,
        function(value) context.Profile().procStyle = value and "overlay" or "icons" end,
        "WeakAuras-style designs around your character, using ForeverAuras' Power Auras art. Choose each proc's graphic and colour below. Off: the icon row.")
    context.Check(procLayout, 20, -406, "Graphic drains from the top as the proc runs out",
        function() return context.Profile().procArtTimer ~= false end,
        function(value) context.Profile().procArtTimer = value and true or false end,
        "Uses each overlay graphic as a timer: full when the proc starts, gone when it ends.")

    -- Graphic picker: per proc, a Power Auras graphic number and a colour.
    local overlay = WarlockHudProcOverlay
    if overlay then
        context.Text(procLayout, "Overlay graphics", 20, -440, "GameFontNormal")
        context.Text(procLayout, "Arrows change the graphic (shift: 10); sliders move it; Show toggles a live preview.",
            140, -444, "GameFontHighlightSmall")
        local names = { nightfall = "Shadow Trance", decimation = "Decimation",
            powerinfusion = "Power Infusion", soulharvest = "Soul Harvest" }
        local order = { "nightfall", "decimation", "powerinfusion", "soulharvest" }
        local function Art(key)
            local p = context.Profile()
            return tonumber(p.procArt[key]) or overlay.Designs[key][1].art
        end
        local function ColorIndex(key)
            local p = context.Profile()
            for index, color in ipairs(overlay.Colors) do
                if color.key == p.procArtColor[key] then return index end
            end
        end
        -- A held preview is rebuilt so it shows the new pick.
        local function Changed()
            MarkChanged()
            local held = WarlockHudPreview and WarlockHudPreview.heldKey
            if held and WarlockHudPreview.ProcOverlay then
                WarlockHudPreview.ProcOverlay(held, true)
            end
        end
        for index, key in ipairs(order) do
            local x = 20 + ((index - 1) % 2) * 345
            local y = -468 - math.floor((index - 1) / 2) * 84
            context.Text(procLayout, names[key], x, y - 7, "GameFontHighlight")
            local swatch = procLayout:CreateTexture(nil, "ARTWORK")
            swatch:SetSize(30, 30)
            swatch:SetPoint("TOPLEFT", procLayout, "TOPLEFT", x + 100, y)
            local back = procLayout:CreateTexture(nil, "BACKGROUND")
            back:SetAllPoints(swatch)
            back:SetColorTexture(0, 0, 0, 0.8)
            local number = context.Text(procLayout, "", x + 158, y - 7, "GameFontHighlight")
            local function Step(delta)
                local p = context.Profile()
                local value = Art(key) + delta
                value = (value - 1) % overlay.ArtCount + 1
                p.procArt[key] = value
                Changed()
            end
            context.Button(procLayout, "<", x + 134, y - 2, 22, function()
                Step(IsShiftKeyDown() and -10 or -1)
            end)
            context.Button(procLayout, ">", x + 186, y - 2, 22, function()
                Step(IsShiftKeyDown() and 10 or 1)
            end)
            local colorButton = context.Button(procLayout, "", x + 212, y - 2, 74, function()
                local p = context.Profile()
                local nextIndex = (ColorIndex(key) or 0) % #overlay.Colors + 1
                p.procArtColor[key] = overlay.Colors[nextIndex].key
                Changed()
            end)
            context.Button(procLayout, "Show", x + 290, y - 2, 46, function()
                if WarlockHudPreview and WarlockHudPreview.ProcOverlay then
                    WarlockHudPreview.ProcOverlay(key)
                end
            end)
            -- Position offsets: a slider each for left/right and up/down.
            -- The value shows while dragging; it saves on release.
            local offsetLabels, offsetSliders = {}, {}
            for axisIndex, axis in ipairs({ "X", "Y" }) do
                local field = axis == "X" and "procArtX" or "procArtY"
                local ax = x + (axisIndex - 1) * 140
                offsetLabels[axis] = context.Text(procLayout, "", ax, y - 38, "GameFontHighlightSmall")
                local slider = CreateFrame("Slider", nil, procLayout, "OptionsSliderTemplate")
                slider:SetSize(130, 17)
                slider:SetPoint("TOPLEFT", procLayout, "TOPLEFT", ax, y - 52)
                slider:SetMinMaxValues(-300, 300)
                slider:SetValueStep(1)
                slider:SetObeyStepOnDrag(true)
                for _, part in ipairs({ "Low", "High", "Text" }) do
                    local label = slider[part]
                    if label then label:SetText("") end
                end
                local function Label(value)
                    offsetLabels[axis]:SetText(string.format("%s offset: %d", axis, value))
                end
                local function Commit(value)
                    value = math.max(-300, math.min(300, math.floor(value + 0.5)))
                    local p = context.Profile()
                    if (tonumber(p[field][key]) or 0) ~= value then
                        p[field][key] = value ~= 0 and value or nil
                        Changed()
                    end
                end
                slider:SetScript("OnValueChanged", function(_, value)
                    Label(math.floor(value + 0.5))
                    if WarlockHudPreview and WarlockHudPreview.MoveProc then
                        WarlockHudPreview.MoveProc(key, axis, math.floor(value + 0.5))
                    end
                end)
                slider:SetScript("OnMouseUp", function(self) Commit(self:GetValue()) end)
                slider:EnableMouseWheel(false)
                offsetSliders[axis] = slider
                Label(0)
            end
            context.Button(procLayout, "Reset", x + 284, y - 48, 52, function()
                local p = context.Profile()
                p.procArtX[key], p.procArtY[key] = nil, nil
                Changed()
            end)
            context.refreshers[#context.refreshers + 1] = function()
                local p = context.Profile()
                offsetSliders.X:SetValue(tonumber(p.procArtX[key]) or 0)
                offsetSliders.Y:SetValue(tonumber(p.procArtY[key]) or 0)
            end
            context.refreshers[#context.refreshers + 1] = function()
                local layer = overlay.Layers(key)[1]
                swatch:SetTexture(overlay.ArtPath .. layer.art)
                swatch:SetVertexColor(layer.color[1], layer.color[2], layer.color[3], 1)
                number:SetText("#" .. layer.art)
                local colorIndex = ColorIndex(key)
                colorButton:SetText(colorIndex and overlay.Colors[colorIndex].label or "Default")
            end
        end
    end
    return procLayout
end
