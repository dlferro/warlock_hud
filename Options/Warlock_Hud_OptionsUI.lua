-- Settings row kit in the style of EllesmereUI's option pages: uppercase
-- section headers, rows that hold two settings side by side (label on the
-- left of each half, control on the right), a cog beside a setting that
-- opens its extra options (text size, offsets, font) and an inline colour
-- swatch. Every page builds its rows with WarlockHudUI.Builder.
--
-- Row settings (cfg):
--   type     "toggle", "slider", "dropdown", "font", "texture", "button",
--            "color" (key, fallback hex), "stepper", "input", "label" or "spacer"
--   icon     texture shown before the label
--   limits   sliders: function returning min, max (re-read on refresh)
--   onDrag   sliders: function(value) while the thumb moves
--   format   steppers: function(value) returning the shown text
--   wrap     steppers: true wraps from max back to min
--   width    sliders and inputs: control width
--   text     label; tooltip: hover text for the label
--   key      profile key to read and write, or get / set functions
--   default  value shown while the key is nil
--   min, max, step   sliders
--   values   dropdowns: list (or function returning a list) of { key, label }
--   global   font: offer "Use global font" (the key left nil)
--   colorKey, fallbackColor   texture: colour used for the previews
--   swatch   { key = hexKey, fallback = "rrggbb" } colour square
--   cog      { title = "...", rows = { cfg, ... } } extra options
--   disabled function: true dims the setting and blocks input
--   hidden   function: true hides the setting (its half of the row stays empty)
--   type "either" with options = { cfg, ... }: settings sharing one spot,
--            each with its own hidden()
--   onChange function run after a change instead of the default update
--   rebuild  false: the change does not need a HUD rebuild
WarlockHudUI = {}
local UI = WarlockHudUI

local PAD = 20
local ROW_H = 40
local HEADER_H = 34
local POPUP_ROW_H = 36
-- The accent colour (fel green) from the shared Warlock theme.
local GOLD = WarlockHudTheme and WarlockHudTheme.accent or { 1, 0.82, 0.2 }
local THEME = WarlockHudTheme
local context = { refreshers = {} }
local openPopup

function UI.Setup(ctx)
    context = ctx
    -- Settings that lock in combat grey out as combat starts and ends.
    local events = CreateFrame("Frame")
    events:RegisterEvent("PLAYER_REGEN_DISABLED")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:SetScript("OnEvent", function()
        local window = WarlockHudSettingsFrame
        if window and window:IsShown() and context.RefreshAll then pcall(context.RefreshAll) end
    end)
end

local function Profile()
    return context.Profile and context.Profile() or nil
end

local function AddRefresher(fn)
    local list = context.refreshers
    list[#list + 1] = function() pcall(fn) end
end

local function Get(cfg)
    if cfg.get then return cfg.get() end
    local p = Profile()
    if not p or not cfg.key then return cfg.default end
    local value = p[cfg.key]
    if value == nil then value = cfg.default end
    return value
end

local function Changed(cfg)
    if cfg.onChange then
        cfg.onChange()
    elseif context.MarkChanged then
        context.MarkChanged(cfg.rebuild)
    end
    if WarlockHudSettingsWindow and WarlockHudSettingsWindow.UpdatePreview then
        WarlockHudSettingsWindow.UpdatePreview()
    end
end

local function Set(cfg, value)
    if cfg.set then
        cfg.set(value)
    else
        local p = Profile()
        if not p or not cfg.key then return end
        p[cfg.key] = value
    end
    Changed(cfg)
end

local function Tooltip(owner, title, body)
    if not title and not body then return end
    owner:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title or "")
        -- body may be a function, read each time the tooltip opens.
        local text = type(body) == "function" and body() or body
        if text then GameTooltip:AddLine(text, 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    owner:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function Font(parent, template, size)
    local text = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlight")
    if size then
        local path, _, flags = text:GetFont()
        if path then text:SetFont(path, size, flags) end
    end
    return text
end

-- Flat dark button with a thin gold edge, used instead of Blizzard's red
-- panel buttons on every page.
function UI.FlatButton(parent, text, width, height)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width or 120, height or 24)
    local back = button:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints(button)
    local edges = {}
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local line = button:CreateTexture(nil, "BORDER")
        if side == "TOP" or side == "BOTTOM" then
            line:SetHeight(1)
            line:SetPoint(side .. "LEFT", button, side .. "LEFT")
            line:SetPoint(side .. "RIGHT", button, side .. "RIGHT")
        else
            line:SetWidth(1)
            line:SetPoint("TOP" .. side, button, "TOP" .. side)
            line:SetPoint("BOTTOM" .. side, button, "BOTTOM" .. side)
        end
        edges[#edges + 1] = line
    end
    local label = Font(button, "GameFontNormal", 12)
    label:SetPoint("LEFT", button, "LEFT", 6, 0)
    label:SetPoint("RIGHT", button, "RIGHT", -6, 0)
    label:SetJustifyH("CENTER")
    label:SetWordWrap(false)
    button:SetFontString(label)
    local hovered = false
    local function Paint()
        local enabled = button:IsEnabled()
        local c = hovered and enabled and THEME.active or THEME.hover
        back:SetColorTexture(c[1], c[2], c[3], 0.95)
        for _, line in ipairs(edges) do
            line:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], enabled and (hovered and 0.8 or 0.4) or 0.15)
        end
        if enabled then label:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
        else label:SetTextColor(0.5, 0.5, 0.5) end
    end
    button:HookScript("OnEnter", function() hovered = true; Paint() end)
    button:HookScript("OnLeave", function() hovered = false; Paint() end)
    button:HookScript("OnEnable", Paint)
    button:HookScript("OnDisable", Paint)
    button:SetScript("OnMouseDown", function() label:SetPoint("LEFT", button, "LEFT", 7, -1) end)
    button:SetScript("OnMouseUp", function() label:SetPoint("LEFT", button, "LEFT", 6, 0) end)
    button:SetText(text or "")
    Paint()
    return button
end

-- Repaints an older UICheckButtonTemplate checkbox as the gold switch the
-- row kit uses; its label stays where the page placed it.
function UI.StyleCheck(check)
    if check.whudSwitch then return check end
    check.whudSwitch = true
    check:SetSize(32, 16)
    for _, method in ipairs({ "SetNormalTexture", "SetPushedTexture", "SetHighlightTexture",
        "SetCheckedTexture", "SetDisabledCheckedTexture", "SetDisabledTexture" }) do
        if check[method] then pcall(check[method], check, "") end
    end
    for _, region in ipairs({ check:GetRegions() }) do
        if region.GetObjectType and region:GetObjectType() == "Texture" then region:SetAlpha(0) end
    end
    local track = check:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints(check)
    track:SetAlpha(1)
    local knob = check:CreateTexture(nil, "ARTWORK")
    knob:SetSize(12, 12)
    knob:SetAlpha(1)
    local function Paint()
        local on = check:GetChecked() and true or false
        knob:ClearAllPoints()
        if on then
            track:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.85)
            knob:SetPoint("RIGHT", check, "RIGHT", -2, 0)
            knob:SetColorTexture(1, 1, 1, 1)
        else
            track:SetColorTexture(1, 1, 1, 0.14)
            knob:SetPoint("LEFT", check, "LEFT", 2, 0)
            knob:SetColorTexture(0.6, 0.6, 0.62, 1)
        end
        check:SetAlpha(check:IsEnabled() and 1 or 0.4)
    end
    hooksecurefunc(check, "SetChecked", Paint)
    check:HookScript("OnClick", Paint)
    check:HookScript("OnEnable", Paint)
    check:HookScript("OnDisable", Paint)
    Paint()
    return check
end

---------------------------------------------------------------------------
-- Controls. Each returns the frame whose left edge cogs and swatches
-- line up against.
---------------------------------------------------------------------------
local function Toggle(region, cfg)
    local button = CreateFrame("Button", nil, region)
    button:SetSize(36, 18)
    button:SetPoint("RIGHT", region, "RIGHT", -12, 0)
    local track = button:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints(button)
    local knob = button:CreateTexture(nil, "ARTWORK")
    knob:SetSize(14, 14)
    local function Paint(on)
        knob:ClearAllPoints()
        if on then
            track:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.85)
            knob:SetPoint("RIGHT", button, "RIGHT", -2, 0)
            knob:SetColorTexture(1, 1, 1, 1)
        else
            track:SetColorTexture(1, 1, 1, 0.14)
            knob:SetPoint("LEFT", button, "LEFT", 2, 0)
            knob:SetColorTexture(0.6, 0.6, 0.62, 1)
        end
    end
    button:SetScript("OnClick", function()
        local value = not Get(cfg)
        Paint(value)
        Set(cfg, value)
    end)
    AddRefresher(function() Paint(Get(cfg) and true or false) end)
    Paint(false)
    return button
end

local function Clamp(cfg, value)
    if cfg.limits and (not cfg.min or not cfg.max) then cfg.min, cfg.max = cfg.limits() end
    local step = cfg.step or 1
    value = math.floor(value / step + 0.5) * step
    return math.max(cfg.min, math.min(cfg.max, value))
end

local function Slider(region, cfg)
    local box = CreateFrame("EditBox", nil, region, "InputBoxTemplate")
    box:SetSize(36, 20)
    box:SetPoint("RIGHT", region, "RIGHT", -12, 0)
    box:SetAutoFocus(false)
    box:SetJustifyH("CENTER")
    box:SetMaxLetters(5)
    local slider = CreateFrame("Slider", nil, region)
    slider:SetOrientation("HORIZONTAL")
    slider:SetSize(cfg.width or 110, 16)
    slider:SetPoint("RIGHT", box, "LEFT", -12, 0)
    slider:SetHitRectInsets(0, 0, -6, -6)
    -- Sliders with limits read them now; the profile may not exist yet at
    -- file load, so fall back to a placeholder range until the refresh.
    if cfg.limits and (not cfg.min or not cfg.max) then
        local ok, low, high = pcall(cfg.limits)
        if ok and low and high then cfg.min, cfg.max = low, high end
    end
    slider:SetMinMaxValues(cfg.min or 0, cfg.max or 1)
    slider:SetValueStep(cfg.step or 1)
    if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
    local track = slider:CreateTexture(nil, "BACKGROUND")
    track:SetHeight(4)
    track:SetPoint("LEFT", slider, "LEFT")
    track:SetPoint("RIGHT", slider, "RIGHT")
    track:SetColorTexture(1, 1, 1, 0.14)
    local thumb = slider:CreateTexture(nil, "OVERLAY")
    thumb:SetSize(8, 14)
    thumb:SetColorTexture(1, 1, 1, 1)
    slider:SetThumbTexture(thumb)
    local fill = slider:CreateTexture(nil, "ARTWORK")
    fill:SetHeight(4)
    fill:SetPoint("LEFT", track, "LEFT")
    fill:SetPoint("RIGHT", thumb, "CENTER")
    fill:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.85)
    local function Show(value)
        box:SetText(tostring(value))
        box:SetCursorPosition(0)
    end
    local function Commit(value)
        value = Clamp(cfg, value)
        slider:SetValue(value)
        Show(value)
        if Get(cfg) ~= value then Set(cfg, value) end
    end
    slider:SetScript("OnValueChanged", function(_, value)
        if not box:HasFocus() then Show(Clamp(cfg, value)) end
        if cfg.onDrag then pcall(cfg.onDrag, Clamp(cfg, value)) end
    end)
    slider:SetScript("OnMouseUp", function(self) Commit(self:GetValue()) end)
    slider:EnableMouseWheel(true)
    slider:SetScript("OnMouseWheel", function(_, delta)
        Commit((Get(cfg) or cfg.min) + delta * (cfg.step or 1))
    end)
    box:SetScript("OnEnterPressed", function(self)
        local value = tonumber(self:GetText())
        self:ClearFocus()
        if value then Commit(value) else Show(Get(cfg) or cfg.min) end
    end)
    box:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
        Show(Get(cfg) or cfg.min)
    end)
    box:SetScript("OnEditFocusLost", function() Show(Get(cfg) or cfg.min) end)
    AddRefresher(function()
        if cfg.limits then
            cfg.min, cfg.max = cfg.limits()
            slider:SetMinMaxValues(cfg.min, cfg.max)
        end
        local value = Get(cfg) or cfg.min
        slider:SetValue(value)
        Show(value)
    end)
    return slider
end

-- A strip of a texture on the right of a dropdown entry. The menu's
-- buttons are shared with every other dropdown, so the strips hide again
-- when that menu level closes.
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

local function MenuFrame(region, width)
    local menu = CreateFrame("Frame", nil, region, "UIDropDownMenuTemplate")
    UIDropDownMenu_SetWidth(menu, width or 130)
    if WarlockHudWindowChrome.TintDropdown then WarlockHudWindowChrome.TintDropdown(menu) end
    -- The template pads its art by about 16 px on each side.
    menu:SetPoint("RIGHT", region, "RIGHT", 4, -2)
    return menu
end

local function Values(cfg)
    local values = cfg.values
    if type(values) == "function" then values = values() end
    return values or {}
end

local function Dropdown(region, cfg)
    local menu = MenuFrame(region, cfg.menuWidth)
    UIDropDownMenu_Initialize(menu, function(_, level)
        -- UIDropDownMenu_Initialize runs this at once, while the settings
        -- file loads and before the profile exists: an error here stops
        -- every later page from being added.
        if not Profile() then return end
        local current = Get(cfg)
        for _, item in ipairs(Values(cfg)) do
            local info = UIDropDownMenu_CreateInfo()
            info.text = item.label
            info.checked = current == item.key
            info.func = function()
                Set(cfg, item.key)
                UIDropDownMenu_SetText(menu, item.label)
            end
            UIDropDownMenu_AddButton(info, level)
        end
    end)
    AddRefresher(function()
        local current = Get(cfg)
        for _, item in ipairs(Values(cfg)) do
            if item.key == current then UIDropDownMenu_SetText(menu, item.label) end
        end
    end)
    return menu
end

local function FontLabel(key)
    for _, choice in ipairs(WarlockHudFonts.Choices) do
        if choice.key == (key or "default") then return choice.label end
    end
    return "Blizzard default"
end

-- Global font (cfg.global false) or a section font that can follow it.
local function FontDropdown(region, cfg)
    local menu = MenuFrame(region, cfg.menuWidth or 150)
    local function Current()
        local p = Profile()
        return p and p[cfg.key] or nil
    end
    local function Label()
        local p = Profile()
        local current = Current()
        if cfg.global and current == nil then
            return "Global (" .. FontLabel(p and p.fontFace) .. ")"
        end
        return FontLabel(current)
    end
    UIDropDownMenu_Initialize(menu, function(_, level)
        local p = Profile()
        if not p then return end
        local current = Current()
        local function Add(text, value, checked)
            local info = UIDropDownMenu_CreateInfo()
            info.text = text
            info.checked = checked
            info.func = function()
                local profile = Profile()
                if not profile then return end
                profile[cfg.key] = value
                UIDropDownMenu_SetText(menu, Label())
                Changed(cfg)
            end
            UIDropDownMenu_AddButton(info, level)
        end
        if cfg.global then
            Add("Use global font (" .. FontLabel(p and p.fontFace) .. ")", nil, current == nil)
        end
        for _, choice in ipairs(WarlockHudFonts.Choices) do
            local value = choice.key
            -- The global font stores Blizzard's as nil; a section stores
            -- "default" so it can differ from the global font.
            if not cfg.global and value == "default" then value = nil end
            local selected
            if cfg.global then selected = current == choice.key
            else selected = (current or "default") == choice.key end
            Add(choice.label, value, selected)
        end
    end)
    AddRefresher(function() UIDropDownMenu_SetText(menu, Label()) end)
    return menu
end

local TEXTURE_GROUPS = {
    { prefix = "blizz:", label = "Blizzard" },
    { prefix = "eui:", label = "EllesmereUI" },
    { prefix = "sm:", label = "SharedMedia" },
}

local function TextureDropdown(region, cfg)
    local bars = WarlockHudBars
    local menu = MenuFrame(region, cfg.menuWidth or 150)
    UIDropDownMenu_Initialize(menu, function(_, level, menuList)
        level = level or 1
        local list = bars.Textures()
        local p = Profile()
        local current = p and p[cfg.key]
        if level == 1 then
            for _, group in ipairs(TEXTURE_GROUPS) do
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
            return
        end
        local r, g, b = bars.ParseColor(p and cfg.colorKey and p[cfg.colorKey], cfg.fallbackColor)
        for _, entry in ipairs(list) do
            if entry.key:sub(1, #menuList) == menuList then
                local info = UIDropDownMenu_CreateInfo()
                info.text = entry.label:gsub("^Ellesmere: ", "")
                info.checked = current == entry.key
                info.minWidth = 240
                info.func = function()
                    local profile = Profile()
                    if profile then profile[cfg.key] = entry.key end
                    UIDropDownMenu_SetText(menu, bars.TextureLabel(entry.key))
                    CloseDropDownMenus()
                    Changed(cfg)
                end
                UIDropDownMenu_AddButton(info, level)
                PreviewLastButton(level, entry.path, r, g, b)
            end
        end
    end)
    AddRefresher(function()
        UIDropDownMenu_SetText(menu, bars.TextureLabel(Profile()[cfg.key]))
    end)
    return menu
end

local function ButtonControl(region, cfg)
    local button = UI.FlatButton(region, cfg.button or cfg.text, cfg.width or 170, 24)
    button:SetPoint("RIGHT", region, "RIGHT", -12, 0)
    button:SetScript("OnClick", function() cfg.onClick() end)
    Tooltip(button, cfg.button or cfg.text, cfg.tooltip)
    return button
end

-- [<] value [>]: steps a number; Shift steps 10 at a time.
local function Stepper(region, cfg)
    local holder = CreateFrame("Frame", nil, region)
    holder:SetSize(cfg.width or 110, 22)
    holder:SetPoint("RIGHT", region, "RIGHT", -12, 0)
    local value = Font(holder, "GameFontHighlight", 13)
    value:SetPoint("CENTER", holder, "CENTER", 0, 0)
    local function Step(delta)
        local current = Get(cfg) or cfg.min
        local nextValue = current + delta
        if cfg.wrap then
            local span = cfg.max - cfg.min + 1
            nextValue = (nextValue - cfg.min) % span + cfg.min
        else
            nextValue = math.max(cfg.min, math.min(cfg.max, nextValue))
        end
        if nextValue ~= current then Set(cfg, nextValue) end
    end
    local less = UI.FlatButton(holder, "<", 22, 22)
    less:SetPoint("LEFT", holder, "LEFT", 0, 0)
    less:SetScript("OnClick", function() Step(IsShiftKeyDown() and -10 or -1) end)
    local more = UI.FlatButton(holder, ">", 22, 22)
    more:SetPoint("RIGHT", holder, "RIGHT", 0, 0)
    more:SetScript("OnClick", function() Step(IsShiftKeyDown() and 10 or 1) end)
    AddRefresher(function()
        local current = Get(cfg) or cfg.min
        value:SetText(cfg.format and cfg.format(current) or tostring(current))
    end)
    return holder
end

-- One-line text box; Enter or leaving the box saves through cfg.set (or
-- cfg.key). cfg.set may return false to reject the text.
local function Input(region, cfg)
    local box = CreateFrame("EditBox", nil, region, "InputBoxTemplate")
    box:SetSize(cfg.width or 200, 22)
    box:SetPoint("RIGHT", region, "RIGHT", -12, 0)
    box:SetAutoFocus(false)
    box:SetMaxLetters(cfg.maxLetters or 140)
    box:SetFontObject(ChatFontNormal)
    local function ShowValue()
        if not box:HasFocus() then
            box:SetText(tostring(Get(cfg) or ""))
            box:SetCursorPosition(0)
        end
    end
    local function Save()
        local text = box:GetText() or ""
        if text ~= tostring(Get(cfg) or "") then Set(cfg, text) end
    end
    box:SetScript("OnEnterPressed", function(self)
        Save()
        self:SetText(tostring(Get(cfg) or ""))
        self:ClearFocus()
    end)
    -- cfg.onType(text) sees the text as it is typed (nil once editing
    -- ends), so the page preview can show it before it is saved.
    local function Typed(text)
        if not cfg.onType then return end
        cfg.onType(text)
        if WarlockHudSettingsWindow and WarlockHudSettingsWindow.UpdatePreview then
            WarlockHudSettingsWindow.UpdatePreview()
        end
    end
    box:HookScript("OnTextChanged", function(self, userInput)
        if userInput then Typed(self:GetText() or "") end
    end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus(); ShowValue() end)
    box:SetScript("OnEditFocusLost", function() Save(); Typed(nil); ShowValue() end)
    box:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    AddRefresher(ShowValue)
    return box
end

---------------------------------------------------------------------------
-- Swatches and cogs
---------------------------------------------------------------------------
local function Swatch(region, anchor, swatch)
    local bars = WarlockHudBars
    local button = CreateFrame("Button", nil, region)
    button:SetSize(20, 20)
    button:SetPoint("RIGHT", anchor, "LEFT", -8, 0)
    local edge = button:CreateTexture(nil, "BACKGROUND")
    edge:SetAllPoints(button)
    edge:SetColorTexture(0, 0, 0, 1)
    local color = button:CreateTexture(nil, "ARTWORK")
    color:SetPoint("TOPLEFT", 2, -2)
    color:SetPoint("BOTTOMRIGHT", -2, 2)
    -- swatch.get() / swatch.set(r, g, b) / swatch.reset() replace the hex
    -- key for colours stored another way.
    local function Current()
        if swatch.get then return swatch.get() end
        local p = Profile()
        return bars.ParseColor(p and p[swatch.key], swatch.fallback)
    end
    local function Save(r, g, b)
        local p = Profile()
        if not p then return end
        if swatch.set then swatch.set(r, g, b)
        else p[swatch.key] = bars.FormatColor(r, g, b) end
        color:SetColorTexture(r, g, b)
        if swatch.onChange then swatch.onChange() elseif context.MarkChanged then context.MarkChanged(false) end
        if WarlockHudSettingsWindow and WarlockHudSettingsWindow.UpdatePreview then
            WarlockHudSettingsWindow.UpdatePreview()
        end
    end
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:SetScript("OnClick", function(_, mouse)
        if mouse == "RightButton" then
            local p = Profile()
            if swatch.reset then swatch.reset()
            elseif p then p[swatch.key] = nil end
            if not swatch.set then Save(Current()) else color:SetColorTexture(Current()) end
            if swatch.onChange then swatch.onChange() end
            return
        end
        local r, g, b = Current()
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
    Tooltip(button, swatch.title or "Colour", "Click to choose. Right-click: default colour.")
    AddRefresher(function() color:SetColorTexture(Current()) end)
    return button
end

local BuildHalf

local function ClosePopup()
    if openPopup then openPopup:Hide() end
    openPopup = nil
end

local function Popup(cog, spec, page)
    local frame = CreateFrame("Frame", nil, UIParent)
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:Hide()
    local width = spec.width or 330
    local back = frame:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints(frame)
    back:SetColorTexture(0.05, 0.05, 0.06, 0.97)
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local line = frame:CreateTexture(nil, "BORDER")
        line:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.45)
        if side == "TOP" or side == "BOTTOM" then
            line:SetHeight(1)
            line:SetPoint(side .. "LEFT", frame, side .. "LEFT")
            line:SetPoint(side .. "RIGHT", frame, side .. "RIGHT")
        else
            line:SetWidth(1)
            line:SetPoint("TOP" .. side, frame, "TOP" .. side)
            line:SetPoint("BOTTOM" .. side, frame, "BOTTOM" .. side)
        end
    end
    local title = Font(frame, "GameFontNormal")
    title:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -10)
    title:SetText(spec.title or "Settings")
    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetSize(24, 24)
    close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
    close:SetScript("OnClick", ClosePopup)
    local y = -32
    for _, rowCfg in ipairs(spec.rows) do
        local region = CreateFrame("Frame", nil, frame)
        region:SetSize(width, POPUP_ROW_H)
        region:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, y)
        BuildHalf(region, rowCfg, true)
        y = y - POPUP_ROW_H
    end
    frame:SetSize(width, -y + 8)
    page:HookScript("OnHide", function()
        if frame:IsShown() then ClosePopup() end
    end)
    return frame
end

local function Cog(region, anchor, spec)
    local button = CreateFrame("Button", nil, region)
    button:SetSize(18, 18)
    button:SetPoint("RIGHT", anchor, "LEFT", -8, 0)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints(button)
    icon:SetTexture("Interface\\Buttons\\UI-OptionsButton")
    icon:SetVertexColor(0.85, 0.85, 0.88)
    button:SetScript("OnEnter", function(self)
        icon:SetVertexColor(GOLD[1], GOLD[2], GOLD[3])
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(spec.title or "More options")
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function()
        icon:SetVertexColor(0.85, 0.85, 0.88)
        GameTooltip:Hide()
    end)
    local page = region
    while page:GetParent() and not page.whudPage do page = page:GetParent() end
    local popup
    button:SetScript("OnClick", function(self)
        popup = popup or Popup(self, spec, page)
        if openPopup == popup then
            ClosePopup()
            return
        end
        ClosePopup()
        popup:ClearAllPoints()
        popup:SetPoint("TOPLEFT", self, "BOTTOMRIGHT", 4, -2)
        popup:Show()
        openPopup = popup
        if context.RefreshAll then context.RefreshAll() end
    end)
    return button
end

---------------------------------------------------------------------------
-- One half of a row (or one row of a cog popup)
---------------------------------------------------------------------------
BuildHalf = function(region, cfg, inPopup)
    if not cfg or cfg.type == "spacer" then return end
    -- Settings that share one spot and show by mode: each option has hidden().
    if cfg.type == "either" then
        for _, option in ipairs(cfg.options) do
            local sub = CreateFrame("Frame", nil, region)
            sub:SetAllPoints(region)
            BuildHalf(sub, option, inPopup)
        end
        return
    end
    if cfg.hidden then
        AddRefresher(function()
            local ok, hidden = pcall(cfg.hidden)
            region:SetShown(not (ok and hidden))
        end)
    end
    local label
    if cfg.type ~= "button" or cfg.button then
        label = Font(region, "GameFontHighlight", inPopup and 12 or 13)
        local labelX = inPopup and 12 or 14
        if cfg.icon then
            local icon = region:CreateTexture(nil, "ARTWORK")
            icon:SetSize(22, 22)
            icon:SetPoint("LEFT", region, "LEFT", labelX, 0)
            icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            if type(cfg.icon) == "function" then
                AddRefresher(function()
                    local texture, r, g, b = cfg.icon()
                    icon:SetTexture(texture or 134400)
                    icon:SetVertexColor(r or 1, g or 1, b or 1)
                end)
            else
                icon:SetTexture(cfg.icon)
            end
            labelX = labelX + 30
        end
        label:SetPoint("LEFT", region, "LEFT", labelX, 0)
        label:SetJustifyH("LEFT")
        label:SetWordWrap(false)
        label:SetText(cfg.text or "")
        if cfg.tooltip then
            local hit = CreateFrame("Frame", nil, region)
            hit:SetPoint("TOPLEFT", label, "TOPLEFT", -4, 4)
            hit:SetPoint("BOTTOMRIGHT", label, "BOTTOMRIGHT", 4, -4)
            Tooltip(hit, cfg.text, cfg.tooltip)
        end
    end
    local control
    local kind = cfg.type
    if kind == "toggle" then control = Toggle(region, cfg)
    elseif kind == "slider" then control = Slider(region, cfg)
    elseif kind == "dropdown" then control = Dropdown(region, cfg)
    elseif kind == "font" then control = FontDropdown(region, cfg)
    elseif kind == "texture" then control = TextureDropdown(region, cfg)
    elseif kind == "button" then control = ButtonControl(region, cfg)
    elseif kind == "stepper" then control = Stepper(region, cfg)
    elseif kind == "input" then control = Input(region, cfg)
    elseif kind == "color" then
        -- A colour square on its own: cfg.key, cfg.fallback, cfg.onChange.
        local right = CreateFrame("Frame", nil, region)
        right:SetSize(1, 1)
        right:SetPoint("RIGHT", region, "RIGHT", -6, 0)
        control = Swatch(region, right, { key = cfg.key, fallback = cfg.fallback,
            title = cfg.text, onChange = cfg.onChange,
            get = cfg.getColor, set = cfg.setColor, reset = cfg.resetColor })
    end
    -- Dropdown art starts about 16 px inside the template frame.
    local anchor = control
    if control and (kind == "dropdown" or kind == "font" or kind == "texture") then
        anchor = CreateFrame("Frame", nil, region)
        anchor:SetSize(1, 1)
        anchor:SetPoint("RIGHT", control, "LEFT", 14, 2)
    end
    if anchor and cfg.cog then anchor = Cog(region, anchor, cfg.cog) end
    if anchor and cfg.swatch then Swatch(region, anchor, cfg.swatch) end
    if label and anchor then label:SetPoint("RIGHT", anchor, "LEFT", -8, 0) end
    if cfg.disabled then
        local block = CreateFrame("Frame", nil, region)
        block:SetAllPoints(region)
        block:SetFrameLevel((tonumber(region:GetFrameLevel()) or 1) + 20)
        block:EnableMouse(true)
        AddRefresher(function()
            local off = cfg.disabled() and true or false
            block:SetShown(off)
            region:SetAlpha(off and 0.35 or 1)
        end)
    end
end

---------------------------------------------------------------------------
-- Search index (the settings window's "Find a setting" box, as in Warlock
-- Kit): every section title and named setting built through a Builder,
-- with the page panel it is on and the row that holds it.
---------------------------------------------------------------------------
UI.searchIndex = {}

function UI.IndexSetting(panel, row, text, tooltip, section, hidden, card)
    if type(text) ~= "string" or text == "" then return end
    UI.searchIndex[#UI.searchIndex + 1] = { panel = panel, row = row, text = text,
        tooltip = type(tooltip) == "string" and tooltip or nil, section = section, hidden = hidden, card = card }
end

---------------------------------------------------------------------------
-- Page builder
---------------------------------------------------------------------------
-- Items are placed top to bottom. Anything built inside b:When(predicate,
-- fn) shows only while predicate() is true, and the items below move up to
-- close the gap (re-laid out on every settings refresh).
local Builder = {}
Builder.__index = Builder

function UI.Builder(panel, startY)
    panel.whudPage = true
    local width = panel:GetWidth()
    if type(width) ~= "number" or width < 200 then width = 720 end
    return setmetatable({ panel = panel, y = startY or -50, startY = startY or -50, index = 0,
        items = {}, width = width - PAD * 2 }, Builder)
end

-- Records an item (frame may be nil for plain space) at the current y and
-- moves y down by advance.
function Builder:Place(frame, x, offset, advance)
    local item = { frame = frame, x = x, offset = offset, advance = advance, when = self.when,
        card = self.card }
    self.items[#self.items + 1] = item
    if frame then
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", self.panel, "TOPLEFT", x, self.y + offset)
    end
    if (item.when or item.card) and not self.hooked then
        self.hooked = true
        AddRefresher(function() self:Layout() end)
    end
    self.y = self.y - advance
    return item
end

-- Cards (Warlock Kit's groups inside a section): the box behind a card
-- runs from its title to its last shown item.
local CARD_PAD = 8

local function PlaceCard(builder, card)
    local back = card.back
    if not card.layTop or not card.headerShown then
        back:Hide()
        return
    end
    local bottom = card.layBottom or (card.layTop - 30)
    back:ClearAllPoints()
    back:SetPoint("TOPLEFT", builder.panel, "TOPLEFT", PAD - CARD_PAD, card.layTop + 2)
    back:SetSize(builder.width + CARD_PAD * 2, math.max(30, card.layTop - bottom + 4))
    back:Show()
end

function Builder:Layout()
    local y = self.startY
    for _, card in ipairs(self.cards or {}) do
        card.layTop, card.layBottom, card.headerShown = nil, nil, false
    end
    for _, item in ipairs(self.items) do
        local shown = true
        if item.when then
            local ok, value = pcall(item.when)
            shown = not ok or value and true or false
        end
        -- A folded card shows only its title.
        if shown and item.card and not item.cardHeader and not item.card.open then shown = false end
        if item.cardHeader and shown then
            item.card.layTop = y + item.offset
            item.card.headerShown = true
        end
        if item.frame then
            item.frame:SetShown(shown)
            if shown then
                item.frame:ClearAllPoints()
                item.frame:SetPoint("TOPLEFT", self.panel, "TOPLEFT", item.x, y + item.offset)
            end
        end
        if shown then
            y = y - item.advance
            local card = item.cardHeader or item.card
            if card and card.headerShown then card.layBottom = y end
        end
    end
    for _, card in ipairs(self.cards or {}) do PlaceCard(self, card) end
end

-- A card: a titled box around the items that follow, up to the next Card,
-- Section or EndCard (as Warlock Kit draws the groups on its pages).
-- tooltip: hover text for the title. opts.fold: starts folded away under
-- its title, for settings few people need (click the title to open it).
function Builder:Card(title, tooltip, opts)
    self:EndCard()
    opts = opts or {}
    local card = { title = title, open = not opts.fold }
    local back = CreateFrame("Frame", nil, self.panel)
    back:SetFrameLevel(math.max(0, (self.panel:GetFrameLevel() or 1)))
    local fill = back:CreateTexture(nil, "BACKGROUND", nil, -6)
    fill:SetAllPoints(back)
    fill:SetColorTexture(1, 1, 1, 0.025)
    local edgeColor = THEME and THEME.shadow or { 0.58, 0.42, 0.86 }
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local line = back:CreateTexture(nil, "BACKGROUND", nil, -5)
        line:SetColorTexture(edgeColor[1], edgeColor[2], edgeColor[3], 0.35)
        if side == "TOP" or side == "BOTTOM" then
            line:SetHeight(1)
            line:SetPoint(side .. "LEFT", back, side .. "LEFT")
            line:SetPoint(side .. "RIGHT", back, side .. "RIGHT")
        else
            line:SetWidth(1)
            line:SetPoint("TOP" .. side, back, "TOP" .. side)
            line:SetPoint("BOTTOM" .. side, back, "BOTTOM" .. side)
        end
    end
    back:Hide()
    card.back = back

    local header = CreateFrame("Button", nil, self.panel)
    header:SetSize(self.width, 28)
    local label = Font(header, "GameFontNormal")
    label:SetPoint("LEFT", header, "LEFT", opts.fold and 18 or 4, 0)
    label:SetText(title)
    local light = THEME and THEME.accentLight or GOLD
    label:SetTextColor(light[1], light[2], light[3])
    if opts.fold then
        local chevron = WarlockHudWindowChrome.Chevron(header, 11, 6, card.open and "DOWN" or "RIGHT")
        chevron:SetPoint("LEFT", header, "LEFT", 4, 0)
        local hint = Font(header, "GameFontDisableSmall")
        hint:SetPoint("LEFT", label, "RIGHT", 8, 0)
        local function Show()
            WarlockHudWindowChrome.ChevronArt(chevron, card.open and "DOWN" or "RIGHT")
            hint:SetText(card.open and "" or "click to show")
        end
        function card.SetOpen(open)
            card.open = open and true or false
            Show()
            self:Layout()
            if WarlockHudSettingsWindow and WarlockHudSettingsWindow.Refresh then
                WarlockHudSettingsWindow.Refresh()
            end
        end
        header:SetScript("OnClick", function() card.SetOpen(not card.open) end)
        local highlight = header:CreateTexture(nil, "HIGHLIGHT")
        highlight:SetAllPoints(header)
        highlight:SetColorTexture(1, 1, 1, 0.04)
        Show()
    end
    if tooltip then
        Tooltip(header, title, tooltip)
        if opts.fold then
            -- Tooltip replaced OnEnter; the click still folds.
            header:SetScript("OnClick", function() card.SetOpen(not card.open) end)
        end
    end
    UI.IndexSetting(self.panel, header, title, tooltip, self.sectionTitle)
    local item = self:Place(header, PAD, 0, 30)
    item.cardHeader = card
    item.card = nil
    self.cards = self.cards or {}
    self.cards[#self.cards + 1] = card
    self.card = card
    self.cardTitle = title
    return card
end

-- Ends the current card (a gap under it).
function Builder:EndCard()
    if not self.card then return end
    self.card = nil
    self.cardTitle = nil
    self:Place(nil, 0, 0, 14)
end

-- Builds fn(b) so its items show only while predicate() is true (and any
-- outer When holds too).
function Builder:When(predicate, fn)
    local outer = self.when
    self.when = outer and function() return outer() and predicate() end or predicate
    local ok, err = pcall(fn, self)
    self.when = outer
    if not ok then geterrorhandler()(err) end
end

-- The same builder, but everything made through it shows only while
-- predicate() is true: b:Under(pred):Row(...). Items below still reflow.
function Builder:Under(predicate)
    local b = self
    return setmetatable({}, { __index = function(_, key)
        local value = b[key]
        if type(value) ~= "function" then return value end
        return function(_, ...)
            local outer = b.when
            b.when = outer and function() return outer() and predicate() end or predicate
            local results = { pcall(value, b, ...) }
            b.when = outer
            if not results[1] then geterrorhandler()(results[2]) return end
            return (table.unpack or unpack)(results, 2)
        end
    end, __newindex = b })
end

function Builder:Section(title, tooltip, actions)
    self:EndCard()
    local frame = CreateFrame("Frame", nil, self.panel)
    frame:SetSize(self.width, HEADER_H)
    local label = Font(frame, "GameFontNormal")
    label:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 2, 7)
    label:SetText(string.upper(title))
    label:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    local line = frame:CreateTexture(nil, "ARTWORK")
    line:SetHeight(1)
    line:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
    line:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    line:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.25)
    if tooltip then Tooltip(frame, title, tooltip) end
    self.sectionTitle = title
    UI.IndexSetting(self.panel, frame, title, tooltip, nil)
    -- Small buttons on the right of the header: { { text, onClick, width, tooltip } }.
    local right = frame
    for index = #(actions or {}), 1, -1 do
        local item = actions[index]
        local button = UI.FlatButton(frame, item.text, item.width or 80, 20)
        if right == frame then
            button:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 5)
        else
            button:SetPoint("RIGHT", right, "LEFT", -6, 0)
        end
        button:SetScript("OnClick", item.onClick)
        Tooltip(button, item.tooltip and item.text, item.tooltip)
        right = button
    end
    self:Place(frame, PAD, 0, HEADER_H + 4)
    self.index = 0
    return frame
end

-- Two settings side by side; leave right out for one setting across the row.
-- hidden() on a setting (or on every option of an "either").
local function HalfHides(cfg)
    if type(cfg) ~= "table" then return false end
    if cfg.type == "spacer" then return true end
    if cfg.type == "either" then
        for _, option in ipairs(cfg.options) do
            if not option.hidden then return false end
        end
        return true
    end
    return cfg.hidden ~= nil
end

local function HalfShown(cfg)
    if cfg.type == "spacer" then return false end
    if cfg.type == "either" then
        for _, option in ipairs(cfg.options) do
            if HalfShown(option) then return true end
        end
        return false
    end
    local ok, hidden = pcall(cfg.hidden)
    return not (ok and hidden)
end

function Builder:Row(left, right)
    local frame = CreateFrame("Frame", nil, self.panel)
    frame:SetSize(self.width, ROW_H)
    self.index = self.index + 1
    local back = frame:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints(frame)
    back:SetColorTexture(1, 1, 1, self.index % 2 == 1 and 0.035 or 0.015)
    local half = math.floor(self.width / 2)
    local leftRegion = CreateFrame("Frame", nil, frame)
    leftRegion:SetPoint("TOPLEFT", frame, "TOPLEFT")
    leftRegion:SetSize(right and half or self.width, ROW_H)
    local rightRegion = CreateFrame("Frame", nil, frame)
    rightRegion:SetPoint("TOPRIGHT", frame, "TOPRIGHT")
    rightRegion:SetSize(half, ROW_H)
    if right then
        local divider = frame:CreateTexture(nil, "BORDER")
        divider:SetWidth(1)
        divider:SetPoint("TOP", frame, "TOP", 0, -8)
        divider:SetPoint("BOTTOM", frame, "BOTTOM", 0, 8)
        divider:SetColorTexture(1, 1, 1, 0.06)
    end
    -- Every named setting goes in the search index (Find a setting).
    local function Index(cfg)
        if type(cfg) ~= "table" then return end
        if cfg.type == "either" then
            for _, option in ipairs(cfg.options or {}) do Index(option) end
        elseif type(cfg.text) == "string" and cfg.text ~= "" then
            UI.IndexSetting(self.panel, frame, cfg.text, cfg.tooltip, self.cardTitle or self.sectionTitle, cfg.hidden, self.card)
        end
    end
    Index(left)
    Index(right)
    -- A broken setting must not stop the rest of the settings from loading.
    for _, half in ipairs({ { leftRegion, left }, { rightRegion, right } }) do
        local ok, err = pcall(BuildHalf, half[1], half[2])
        if not ok then geterrorhandler()(err) end
    end
    -- A row whose settings are all hidden by their own hidden() drops out.
    local outer = self.when
    if HalfHides(left) and (not right or HalfHides(right)) then
        self.when = function()
            if outer and not outer() then return false end
            return HalfShown(left) or (right and HalfShown(right)) or false
        end
    end
    self:Place(frame, PAD, 0, ROW_H + 2)
    self.when = outer
    return { frame = frame, left = leftRegion, right = rightRegion }
end

-- A line of small text across the page. extraLines: room to keep for text
-- that may wrap later (status lines).
function Builder:Note(text, extraLines)
    local label = Font(self.panel, "GameFontHighlightSmall")
    label:SetWidth(self.width - 4)
    label:SetJustifyH("LEFT")
    label:SetText(text)
    local height = label:GetStringHeight()
    if type(height) ~= "number" then height = 14 end
    self:Place(label, PAD + 2, -4, math.max(14, math.ceil(height)) + 10 + (extraLines or 0) * 13)
    return label
end

-- Plain buttons in a line: { { text, onClick, width, tooltip }, ... }.
function Builder:Buttons(list)
    local holder = CreateFrame("Frame", nil, self.panel)
    holder:SetSize(self.width, 24)
    local buttons = {}
    local x = 0
    for _, item in ipairs(list) do
        local button = UI.FlatButton(holder, item.text, item.width or 140, 24)
        button:SetPoint("TOPLEFT", holder, "TOPLEFT", x, 0)
        button:SetScript("OnClick", item.onClick)
        Tooltip(button, item.tooltip and item.text, item.tooltip)
        buttons[#buttons + 1] = button
        x = x + (item.width or 140) + 10
    end
    self:Place(holder, PAD, -10, 44)
    return buttons
end

-- A line of text that is re-read on every refresh (status lines).
-- lines: room to keep for text that may wrap (default 1).
function Builder:Status(read, lines)
    local label = self:Note(" ", (lines or 1) - 1)
    AddRefresher(function() label:SetText(read() or "") end)
    return label
end

-- Free space for a page's own widgets (icon grids, boxes): returns a frame
-- across the page at the current position. Draw on that frame so the
-- widgets move with it.
function Builder:Custom(height)
    local frame = CreateFrame("Frame", nil, self.panel)
    frame:SetSize(self.width, height)
    self:Place(frame, PAD, 0, height + 6)
    return frame
end

-- Like Custom, but returns a canvas that uses the page's own coordinates
-- (for widgets placed with page x/y) and moves with the layout. Also
-- returns the page y where the space starts.
function Builder:Canvas(height)
    local top = self.y
    local frame = self:Custom(height)
    local canvas = CreateFrame("Frame", nil, frame)
    canvas:SetPoint("TOPLEFT", frame, "TOPLEFT", -PAD, -top)
    canvas:SetSize(self.width + PAD * 2, 1)
    return canvas, top
end

-- "Reset to default" with a confirmation naming what it resets.
function UI.ResetButton(pageName, reset)
    return { text = "Reset to default", width = 130,
        tooltip = "Puts the " .. pageName .. " settings back to their defaults (asks first). Edit Mode positions stay.",
        onClick = function()
        StaticPopup_Show("WARLOCKHUD_RESET_PAGE", pageName, nil, reset)
    end }
end

function Builder:Space(height)
    self:Place(nil, 0, 0, height or 10)
end
-- Font size and face rows for a cog popup.
function UI.FontRows(faceKey, sizeKey, sizeDefault, minimum, maximum)
    local rows = {}
    if sizeKey then
        rows[#rows + 1] = { type = "slider", text = "Text size", key = sizeKey,
            default = sizeDefault, min = minimum or 6, max = maximum or 24 }
    end
    if faceKey then
        rows[#rows + 1] = { type = "font", text = "Font", key = faceKey, global = true }
    end
    return rows
end
