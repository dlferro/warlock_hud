-- HUD Block settings page: the mana bar, Target DoTs, Utility row and cast
-- bar as one stacked unit. Built by Options/Warlock_Hud_Options.lua.
WarlockHudOptionsBlock = {}

function WarlockHudOptionsBlock.Build(context)
    local Panel, Text, Check, Button = context.Panel, context.Text, context.Check, context.Button
    local SizeSlider, ResetPageButton = context.SizeSlider, context.ResetPageButton
    local Profile, MarkChanged = context.Profile, context.MarkChanged
    local refreshers = context.refreshers
    local bars = WarlockHudBars

    local panel = Panel("Warlock HUD - HUD Block")

    -- Texture and colour changes restyle the bars at once, without a HUD
    -- rebuild, so they also apply in combat.
    local function Restyle()
        if bars and bars.Attach then pcall(bars.Attach) end
        MarkChanged(false)
    end

    Text(panel, "Mana bar, Target DoTs, Utility row and cast bar stacked as one block. Move it by dragging Target DoTs in Edit Mode.",
        20, -50, "GameFontHighlightSmall")
    Check(panel, 20, -75, "Attach the Utility row under Target DoTs",
        function() return Profile().hudBlockLinked ~= false end,
        function(value) Profile().hudBlockLinked = value end,
        "On (default): the Utility row sits right under Target DoTs and moves with it. Off: the Utility row has its own Edit Mode position again.")
    local preset = Button(panel, "Use reference layout", 430, -73, 170, function()
        bars.ApplyReferenceLayout(Profile())
        MarkChanged()
    end)
    preset:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Use reference layout")
        GameTooltip:AddLine("Sets every size from your Target DoT icon width to match the reference screenshot: DoT icons 3:4 tall, small square Utility icons, a thin mana bar and a cast bar two-thirds of an icon tall. Icon widths are on Rows & Layout.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    preset:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- A strip of each texture on the right of its menu entry. The menu's
    -- buttons are shared with every other dropdown, so the strips hide
    -- again whenever that menu level closes.
    local hookedLevels = {}
    local function HidePreviews(level)
        local index = 1
        while true do
            local button = _G["DropDownList" .. level .. "Button" .. index]
            if not button then break end
            if button.whudPreview then
                button.whudPreview:Hide()
                button.whudPreviewEdge:Hide()
            end
            index = index + 1
        end
    end
    local function PreviewLastButton(level, path, r, g, b)
        local list = _G["DropDownList" .. level]
        local button = list and _G["DropDownList" .. level .. "Button" .. (list.numButtons or 0)]
        if not button then return end
        if not hookedLevels[level] then
            hookedLevels[level] = true
            list:HookScript("OnHide", function() HidePreviews(level) end)
        end
        if not path then
            if button.whudPreview then
                button.whudPreview:Hide()
                button.whudPreviewEdge:Hide()
            end
            return
        end
        if not button.whudPreview then
            local edge = button:CreateTexture(nil, "BACKGROUND")
            edge:SetSize(92, 12)
            edge:SetPoint("RIGHT", button, "RIGHT", -4, 0)
            edge:SetColorTexture(0, 0, 0, 1)
            local strip = button:CreateTexture(nil, "ARTWORK")
            strip:SetPoint("TOPLEFT", edge, "TOPLEFT", 1, -1)
            strip:SetPoint("BOTTOMRIGHT", edge, "BOTTOMRIGHT", -1, 1)
            button.whudPreview, button.whudPreviewEdge = strip, edge
        end
        button.whudPreview:SetTexture(path)
        button.whudPreview:SetVertexColor(r, g, b, 1)
        button.whudPreview:Show()
        button.whudPreviewEdge:Show()
    end

    -- Texture menu with a preview strip of the chosen texture.
    local function TextureMenu(key, x, y, fallbackColor, colorKey)
        Text(panel, "Texture", x, y - 5, "GameFontHighlight")
        local menu = CreateFrame("Frame", nil, panel, "UIDropDownMenuTemplate")
        menu:SetPoint("TOPLEFT", panel, "TOPLEFT", x + 45, y + 4)
        UIDropDownMenu_SetWidth(menu, 170)
        local groups = {
            { prefix = "blizz:", label = "Blizzard" },
            { prefix = "eui:", label = "EllesmereUI" },
            { prefix = "sm:", label = "SharedMedia" },
        }
        local function Choose(entryKey)
            Profile()[key] = entryKey
            Restyle()
        end
        UIDropDownMenu_Initialize(menu, function(_, level, menuList)
            level = level or 1
            local list = bars.Textures()
            -- Runs once while the page is built, before the profile exists.
            local profile = Profile()
            local current = profile and profile[key]
            if level == 1 then
                for _, group in ipairs(groups) do
                    local count = 0
                    for _, entry in ipairs(list) do
                        if entry.key:sub(1, #group.prefix) == group.prefix then count = count + 1 end
                    end
                    if count > 0 then
                        local info = UIDropDownMenu_CreateInfo()
                        info.text = group.label .. " (" .. count .. ")"
                        info.hasArrow, info.notCheckable = true, true
                        info.menuList = group.prefix
                        UIDropDownMenu_AddButton(info, level)
                        PreviewLastButton(level, nil)
                    end
                end
            else
                for _, entry in ipairs(list) do
                    if entry.key:sub(1, #menuList) == menuList then
                        local info = UIDropDownMenu_CreateInfo()
                        info.text = entry.label:gsub("^Ellesmere: ", "")
                        info.checked = current == entry.key
                        info.minWidth = 240
                        info.func = function()
                            Choose(entry.key)
                            CloseDropDownMenus()
                        end
                        UIDropDownMenu_AddButton(info, level)
                        local r, g, b = bars.ParseColor(profile and profile[colorKey], fallbackColor)
                        PreviewLastButton(level, entry.path, r, g, b)
                    end
                end
            end
        end)
        local preview = CreateFrame("Frame", nil, panel)
        preview:SetSize(150, 12)
        preview:SetPoint("TOPLEFT", panel, "TOPLEFT", x + 270, y - 3)
        local edge = preview:CreateTexture(nil, "BACKGROUND")
        edge:SetAllPoints(preview)
        edge:SetColorTexture(0, 0, 0, 1)
        local fill = preview:CreateTexture(nil, "ARTWORK")
        fill:SetPoint("TOPLEFT", preview, "TOPLEFT", 1, -1)
        fill:SetPoint("BOTTOMRIGHT", preview, "BOTTOMRIGHT", -1, 1)
        refreshers[#refreshers + 1] = function()
            UIDropDownMenu_SetText(menu, bars.TextureLabel(Profile()[key]))
            fill:SetTexture(bars.TexturePath(Profile()[key]))
            fill:SetVertexColor(bars.ParseColor(Profile()[colorKey], fallbackColor))
        end
    end

    local function ColorSwatch(label, key, fallback, x, y)
        Text(panel, label, x, y - 5, "GameFontHighlight")
        local swatch = CreateFrame("Button", nil, panel)
        swatch:SetSize(26, 20)
        swatch:SetPoint("TOPLEFT", panel, "TOPLEFT", x + 95, y - 1)
        local edge = swatch:CreateTexture(nil, "BACKGROUND")
        edge:SetAllPoints(swatch)
        edge:SetColorTexture(0, 0, 0, 1)
        local color = swatch:CreateTexture(nil, "ARTWORK")
        color:SetPoint("TOPLEFT", 2, -2)
        color:SetPoint("BOTTOMRIGHT", -2, 2)
        local function Save(r, g, b)
            Profile()[key] = bars.FormatColor(r, g, b)
            color:SetColorTexture(r, g, b)
            Restyle()
        end
        swatch:SetScript("OnClick", function()
            local r, g, b = bars.ParseColor(Profile()[key], fallback)
            local info = {
                r = r, g = g, b = b, hasOpacity = false,
                swatchFunc = function()
                    local nr, ng, nb = ColorPickerFrame:GetColorRGB()
                    Save(nr, ng, nb)
                end,
                cancelFunc = function() Save(r, g, b) end,
            }
            if ColorPickerFrame and ColorPickerFrame.SetupColorPickerAndShow then
                ColorPickerFrame:SetupColorPickerAndShow(info)
            elseif OpenColorPicker then
                OpenColorPicker(info)
            end
        end)
        Button(panel, "Default", x + 130, y + 1, 70, function()
            Profile()[key] = nil
            Restyle()
        end)
        refreshers[#refreshers + 1] = function()
            color:SetColorTexture(bars.ParseColor(Profile()[key], fallback))
        end
    end

    -- Mana bar
    Text(panel, "Mana bar", 20, -115, "GameFontNormal")
    Check(panel, 20, -138, "Show the mana bar above Target DoTs",
        function() return Profile().manaBarEnabled ~= false end,
        function(value) Profile().manaBarEnabled = value end,
        "Forever hides your mana numbers in combat; the bar still fills from the hidden value.")
    Check(panel, 330, -138, "Show the mana value",
        function() return Profile().manaBarText ~= false end,
        function(value) Profile().manaBarText = value end)
    SizeSlider(panel, "Mana bar height", "manaBarHeight", 6, 30, 20, -170)
    TextureMenu("manaBarTexture", 20, -205, bars.DefaultManaColor, "manaBarColor")
    ColorSwatch("Bar colour", "manaBarColor", bars.DefaultManaColor, 20, -240)

    -- Cast bar
    Text(panel, "Cast bar", 20, -285, "GameFontNormal")
    Check(panel, 20, -308, "Show the cast bar under the block",
        function() return Profile().castBarEnabled ~= false end,
        function(value) Profile().castBarEnabled = value end,
        "Spell icon, name and elapsed / total time, the width of Target DoTs. Blizzard's own cast bar is not changed.")
    Check(panel, 330, -308, "Show latency",
        function() return Profile().castBarLatency ~= false end,
        function(value) Profile().castBarLatency = value end,
        "Red end of the bar: your world latency. Pressing the next spell once the bar reaches the red part queues it without a gap.",
        false)
    SizeSlider(panel, "Cast bar height", "castBarHeight", 10, 40, 20, -340)
    TextureMenu("castBarTexture", 20, -375, bars.DefaultCastColor, "castBarColor")
    ColorSwatch("Bar colour", "castBarColor", bars.DefaultCastColor, 20, -410)

    Button(panel, "Test cast bar", 20, -460, 140, function()
        if not (bars and bars.TestCast(2.5)) then
            print("|cffff7a7aWarlock HUD:|r The HUD must be built and the cast bar on to test it.")
        end
    end)
    Text(panel, "Icon widths and heights for Target DoTs and Utility are on Rows & Layout.",
        180, -465, "GameFontHighlightSmall")
    ResetPageButton(panel, "HUD Block", function()
        local p = Profile()
        p.hudBlockLinked = true
        p.manaBarEnabled, p.manaBarText = true, true
        p.castBarEnabled, p.castBarLatency = true, true
        p.manaBarTexture, p.castBarTexture = nil, nil
        p.manaBarColor, p.castBarColor = nil, nil
        bars.ApplyReferenceLayout(p)
        MarkChanged()
    end, 470, -490)
    return panel
end
