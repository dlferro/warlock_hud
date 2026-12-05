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
    local top = WarlockHudUI.Builder(layout, -62)
    top:Section("Icon sizes")
    top:Row({ type = "slider", text = "Target DoT width", key = "mainSize", default = 48, min = 16, max = 96 },
        { type = "slider", text = "Target DoT height", key = "mainHeight", default = 36, min = 12, max = 96,
          tooltip = "Never taller than the icon is wide." })
    top:Row({ type = "slider", text = "Utility width", key = "cooldownSize", default = 24, min = 16, max = 64 },
        { type = "slider", text = "Utility height", key = "cooldownHeight", default = 24, min = 12, max = 64,
          tooltip = "Never taller than the icon is wide." })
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
    -- Text on the HUD icons: counts, the Soulstone label and countdowns.
    local text = WarlockHudUI.Builder(layout, nameplatesY - 78)
    text:Section("Icon text")
    text:Row({ type = "slider", text = "Count size", key = "fontIconSize", default = 12, min = 8, max = 24,
               tooltip = "Stack counts, the shard count and the Soulstone label." },
        { type = "slider", text = "Countdown size", key = "fontTimerSize", default = 14, min = 8, max = 30,
          tooltip = "Countdown numbers on Target DoTs and Utility icons." })
    text:Row({ type = "font", text = "Font", key = "hudFontFace", global = true,
               tooltip = "Global follows the font on the General page." },
        { type = "spacer" })
    ResetPageButton(layout, "Rows & Layout", function()
        local defaults = DefaultProfile()
        ResetRowValues("mainSize", "mainOrder", api.MainKeys, defaults)
        Profile().mainHeight = math.floor(Profile().mainSize * 0.75 + 0.5)
        Profile().cooldownHeight = Profile().cooldownSize
        ResetRowValues("cooldownSize", "cooldownOrder", api.CooldownKeys, defaults)
        WarlockHudSpecAuras.ResetOrder(Profile())
        Profile().enabled.executeMarker = nil
        Profile().enabled.executeMarker35 = nil
        Profile().hudFontFace, Profile().fontIconSize, Profile().fontTimerSize = nil, nil, nil
        MarkChanged()
    end, 470, text.y - 10)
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
    local function OverlayMode() return context.Profile().procStyle ~= "icons" end

    local procLayout = Panel("Warlock HUD - Procs")
    Text(procLayout, "Procs show only while active. Untick a proc to never show it.",
        20, -50, "GameFontHighlightSmall")

    -- Active procs: one checkbox each.
    Text(procLayout, "Active procs", 20, -85, "GameFontNormal")
    for index, key in ipairs(api.ProcKeys) do
        local name = key
        for _, proc in ipairs(api.Procs or {}) do
            if proc.key == key then name = proc.name end
        end
        local x = 20 + (index - 1) * 170
        local icon = procLayout:CreateTexture(nil, "ARTWORK")
        icon:SetSize(22, 22)
        icon:SetPoint("TOPLEFT", procLayout, "TOPLEFT", x + 26, -112)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        for _, proc in ipairs(api.Procs or {}) do
            if proc.key == key then
                icon:SetTexture(C_Spell.GetSpellTexture(proc.ids[1]) or C_Spell.GetSpellTexture(proc.name))
            end
        end
        context.Check(procLayout, x, -112, "      " .. name,
            function() return context.Profile().enabled[key] ~= false end,
            function(value) context.Profile().enabled[key] = value and true or false end)
    end

    -- Display.
    Text(procLayout, "Display", 20, -160, "GameFontNormal")
    context.Check(procLayout, 20, -188, "Show procs as overlays around your character",
        function() return OverlayMode() end,
        function(value) context.Profile().procStyle = value and "overlay" or "icons" end,
        "WeakAuras-style designs around your character, using ForeverAuras' Power Auras art. Choose each proc's graphic, colour, position and scale below. Off: a row of proc icons, placed in Edit Mode.")
    context.Check(procLayout, 20, -220, "Graphic drains from the top as the proc runs out",
        function() return context.Profile().procArtTimer ~= false end,
        function(value) context.Profile().procArtTimer = value and true or false end,
        "Uses each overlay graphic as a timer: full when the proc starts, gone when it ends.")
    context.Button(procLayout, "Test procs", 20, -260, 120, function()
        if not (WarlockHudPreview and WarlockHudPreview.Procs()) then
            print("|cffff7a7aWarlock HUD:|r The HUD must be built and a proc enabled to preview.")
        end
    end)
    Text(procLayout, "Plays each enabled proc in turn, as it will appear.",
        154, -266, "GameFontHighlightSmall")

    -- Icon mode only: the icon size (the row is placed in Edit Mode).
    local iconLayer = WarlockHudOptionsShowWhen(procLayout, function() return not OverlayMode() end)
    Text(iconLayer, "Proc icons", 20, -315, "GameFontNormal")
    SizeSlider(iconLayer, "Icon size", "procSize", 20, 64, 20, -342)
    Text(iconLayer, "Move the icon row in Edit Mode.", 20, -380, "GameFontHighlightSmall")

    -- Overlay mode only: each proc's graphic, colour, position and scale.
    -- Positions start at the centre of the screen (0, 0).
    local overlay = WarlockHudProcOverlay
    if not overlay then return procLayout end
    local layer = WarlockHudOptionsShowWhen(procLayout, OverlayMode)
    Text(layer, "Overlay graphics", 20, -315, "GameFontNormal")
    Text(layer, "Arrows change the graphic (Shift: 10 at a time). X and Y are offsets from the screen centre. Show toggles a live preview.",
        20, -335, "GameFontHighlightSmall")
    local names = { nightfall = "Shadow Trance", decimation = "Decimation",
        powerinfusion = "Power Infusion", soulharvest = "Soul Harvest" }
    local order = { "nightfall", "decimation", "powerinfusion", "soulharvest" }
    local function Art(key)
        return tonumber(context.Profile().procArt[key]) or overlay.Designs[key][1].art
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
    local ROW = 112
    for index, key in ipairs(order) do
        local y = -370 - (index - 1) * ROW
        -- Card behind each proc.
        local card = layer:CreateTexture(nil, "BACKGROUND")
        card:SetPoint("TOPLEFT", layer, "TOPLEFT", 14, y + 8)
        card:SetSize(680, ROW - 14)
        card:SetColorTexture(0.025, 0.035, 0.05, 0.55)
        Text(layer, names[key], 28, y - 8, "GameFontNormal")

        -- Line 1: graphic, colour, preview, reset.
        local swatch = layer:CreateTexture(nil, "ARTWORK")
        swatch:SetSize(36, 36)
        swatch:SetPoint("TOPLEFT", layer, "TOPLEFT", 170, y)
        local back = layer:CreateTexture(nil, "BORDER")
        back:SetAllPoints(swatch)
        back:SetColorTexture(0, 0, 0, 0.8)
        local function Step(delta)
            local value = (Art(key) + delta - 1) % overlay.ArtCount + 1
            context.Profile().procArt[key] = value
            Changed()
        end
        context.Button(layer, "<", 220, y - 6, 24, function() Step(IsShiftKeyDown() and -10 or -1) end)
        local number = Text(layer, "", 252, y - 12, "GameFontHighlight")
        context.Button(layer, ">", 296, y - 6, 24, function() Step(IsShiftKeyDown() and 10 or 1) end)
        local colorButton = context.Button(layer, "", 340, y - 6, 96, function()
            local p = context.Profile()
            local nextIndex = (ColorIndex(key) or 0) % #overlay.Colors + 1
            p.procArtColor[key] = overlay.Colors[nextIndex].key
            Changed()
        end)
        context.Button(layer, "Show", 452, y - 6, 80, function()
            if WarlockHudPreview and WarlockHudPreview.ProcOverlay then
                WarlockHudPreview.ProcOverlay(key)
            end
        end)
        context.Button(layer, "Reset", 548, y - 6, 80, function()
            local p = context.Profile()
            p.procArtX[key], p.procArtY[key], p.procArtScale[key] = nil, nil, nil
            Changed()
        end)

        -- Line 2: X, Y and scale sliders. Values show while dragging and
        -- save on release; the open preview follows the drag.
        local sliders = {}
        local specs = {
            { id = "X", field = "procArtX", label = "X offset", min = -400, max = 400, step = 1,
              x = 170, fallback = 0, fmt = "%d px" },
            { id = "Y", field = "procArtY", label = "Y offset", min = -400, max = 400, step = 1,
              x = 350, fallback = 0, fmt = "%d px" },
            { id = "S", field = "procArtScale", label = "Scale", min = 50, max = 200, step = 5,
              x = 530, fallback = 100, fmt = "%d%%" },
        }
        for _, spec in ipairs(specs) do
            local label = Text(layer, "", spec.x, y - 52, "GameFontHighlightSmall")
            local slider = CreateFrame("Slider", nil, layer, "OptionsSliderTemplate")
            slider:SetSize(150, 17)
            slider:SetPoint("TOPLEFT", layer, "TOPLEFT", spec.x, y - 68)
            slider:SetMinMaxValues(spec.min, spec.max)
            slider:SetValueStep(spec.step)
            slider:SetObeyStepOnDrag(true)
            for _, part in ipairs({ "Low", "High", "Text" }) do
                if slider[part] then slider[part]:SetText("") end
            end
            local function Round(value)
                return math.floor(value / spec.step + 0.5) * spec.step
            end
            local function Stored(value)
                -- Scale is stored as a multiplier (1 = 100%).
                if spec.id == "S" then return value / 100 end
                return value
            end
            slider:SetScript("OnValueChanged", function(_, value)
                value = Round(value)
                label:SetText(spec.label .. ": " .. string.format(spec.fmt, value))
                if WarlockHudPreview and WarlockHudPreview.MoveProc then
                    WarlockHudPreview.MoveProc(key, spec.id, Stored(value))
                end
            end)
            slider:SetScript("OnMouseUp", function(self)
                local value = Round(self:GetValue())
                local p = context.Profile()
                local current = tonumber(p[spec.field][key])
                local new = value ~= spec.fallback and Stored(value) or nil
                if current ~= new then
                    p[spec.field][key] = new
                    Changed()
                end
            end)
            slider:EnableMouseWheel(false)
            label:SetText(spec.label .. ": " .. string.format(spec.fmt, spec.fallback))
            sliders[spec.id] = { slider = slider, spec = spec }
        end
        context.refreshers[#context.refreshers + 1] = function()
            local p = context.Profile()
            for _, entry in pairs(sliders) do
                local stored = tonumber(p[entry.spec.field][key])
                local value = stored and (entry.spec.id == "S" and stored * 100 or stored)
                    or entry.spec.fallback
                entry.slider:SetValue(value)
            end
            local art = overlay.Layers(key)[1]
            swatch:SetTexture(overlay.ArtPath .. art.art)
            swatch:SetVertexColor(art.color[1], art.color[2], art.color[3], 1)
            number:SetText("#" .. art.art)
            local colorIndex = ColorIndex(key)
            colorButton:SetText(colorIndex and overlay.Colors[colorIndex].label or "Default")
        end
    end
    return procLayout
end
