-- Shared dark window shell used by the auxiliary Grimoire windows.
WarlockHudWindowChrome = {}

-- Warlock palette for every Grimoire window: fel green for accents
-- (switches, headings, selected items), shadow purple for borders, hover
-- and selection, on a near-black violet body.
WarlockHudTheme = {
    accent = { 0.52, 0.94, 0.34 },      -- fel green
    accentLight = { 0.80, 1, 0.66 },    -- pale fel, for text on dark purple
    shadow = { 0.58, 0.42, 0.86 },      -- shadow purple
    body = { 0.035, 0.026, 0.05 },
    sidebar = { 0.018, 0.012, 0.028 },
    hover = { 0.12, 0.06, 0.17 },
    active = { 0.20, 0.09, 0.29 },
    chevron = { 0.82, 0.62, 1 },        -- soft violet, for menu arrows (on greyed art)
}
local THEME = WarlockHudTheme

-- The game's arrow art is gold, and a tint multiplies it, so it is made
-- grey first: then the tint shows as violet.
function WarlockHudWindowChrome.Violet(texture)
    if not texture then return end
    if texture.SetDesaturated then texture:SetDesaturated(true) end
    local c = THEME.chevron
    texture:SetVertexColor(c[1], c[2], c[3], 1)
end

-- A small violet chevron for anything that opens a menu or list (Daniel
-- liked the purple chevrons in Warlock Kit; this is the game's own flyout
-- arrow, tinted). direction: "DOWN" (default), "UP", "LEFT" or "RIGHT".
local CHEVRON_ROTATION = { UP = 0, LEFT = math.pi / 2, DOWN = math.pi, RIGHT = -math.pi / 2 }
function WarlockHudWindowChrome.ChevronArt(texture, direction)
    local ok = texture.SetAtlas and pcall(texture.SetAtlas, texture, "UI-HUD-ActionBar-Flyout")
    if not ok or not texture:GetAtlas() then
        texture:SetTexture("Interface\\Buttons\\ActionBarFlyoutButton")
        texture:SetTexCoord(0.625, 0.984375, 0.7421875, 0.828125)
    end
    WarlockHudWindowChrome.Violet(texture)
    if texture.SetRotation then texture:SetRotation(CHEVRON_ROTATION[direction or "DOWN"] or math.pi) end
    return texture
end

function WarlockHudWindowChrome.Chevron(parent, width, height, direction)
    local texture = parent:CreateTexture(nil, "OVERLAY", nil, 7)
    texture:SetSize(width or 12, height or 7)
    return WarlockHudWindowChrome.ChevronArt(texture, direction)
end

-- Tints a UIDropDownMenuTemplate's arrow button violet.
function WarlockHudWindowChrome.TintDropdown(menu)
    local button = menu and (menu.Button or (menu:GetName() and _G[menu:GetName() .. "Button"]))
    if not button then return end
    for _, getter in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture" }) do
        local texture = button[getter] and button[getter](button)
        if texture then WarlockHudWindowChrome.Violet(texture) end
    end
end
local BORDER_COLOR = { THEME.shadow[1], THEME.shadow[2], THEME.shadow[3], 0.55 }
local BODY = THEME.body

function WarlockHudWindowChrome.SetBackground(frame, bodyAlpha, onCreated)
    local background = frame:CreateTexture(nil, "BACKGROUND")
    if onCreated then onCreated(background) end
    background:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    if bodyAlpha then
        background:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", 0, -25)
        local body = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
        if onCreated then onCreated(body) end
        body:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -25)
        body:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
        body:SetColorTexture(BODY[1], BODY[2], BODY[3], bodyAlpha)
    else
        background:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    end
    background:SetColorTexture(BODY[1], BODY[2], BODY[3], 0.88)
end

function WarlockHudWindowChrome.AddBorder(frame, onCreated)
    local border = CreateFrame("Frame", nil, frame)
    border:SetAllPoints(frame)
    border:SetFrameLevel(frame:GetFrameLevel() + 3)
    local left = border:CreateTexture(nil, "OVERLAY")
    if onCreated then onCreated(left) end
    left:SetPoint("TOPLEFT", border, "TOPLEFT", 1, -1)
    left:SetPoint("BOTTOMLEFT", border, "BOTTOMLEFT", 1, 1)
    left:SetWidth(1)
    left:SetColorTexture(BORDER_COLOR[1], BORDER_COLOR[2], BORDER_COLOR[3], BORDER_COLOR[4])
    local right = border:CreateTexture(nil, "OVERLAY")
    if onCreated then onCreated(right) end
    right:SetPoint("TOPRIGHT", border, "TOPRIGHT", -1, -1)
    right:SetPoint("BOTTOMRIGHT", border, "BOTTOMRIGHT", -1, 1)
    right:SetWidth(1)
    right:SetColorTexture(BORDER_COLOR[1], BORDER_COLOR[2], BORDER_COLOR[3], BORDER_COLOR[4])
    local top = border:CreateTexture(nil, "OVERLAY")
    if onCreated then onCreated(top) end
    top:SetPoint("TOPLEFT", border, "TOPLEFT", 1, 0)
    top:SetPoint("TOPRIGHT", border, "TOPRIGHT", -1, 0)
    top:SetHeight(1)
    top:SetColorTexture(BORDER_COLOR[1], BORDER_COLOR[2], BORDER_COLOR[3], BORDER_COLOR[4])
    local bottom = border:CreateTexture(nil, "OVERLAY")
    if onCreated then onCreated(bottom) end
    bottom:SetPoint("BOTTOMLEFT", border, "BOTTOMLEFT", 2, 1)
    bottom:SetPoint("BOTTOMRIGHT", border, "BOTTOMRIGHT", -2, 1)
    bottom:SetHeight(1)
    bottom:SetColorTexture(BORDER_COLOR[1], BORDER_COLOR[2], BORDER_COLOR[3], BORDER_COLOR[4])
end

function WarlockHudWindowChrome.StyleButton(button)
    if not button then return end
    local regions = { button:GetRegions() }
    for _, region in ipairs(regions) do
        if region.GetObjectType and region:GetObjectType() == "Texture" then
            region:SetAlpha(0)
        end
    end
    local background = button:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints(button)
    local border = {}
    local function Edge(point1, point2, width, height)
        local texture = button:CreateTexture(nil, "OVERLAY")
        texture:SetPoint(point1, button, point1, 0, 0)
        texture:SetPoint(point2, button, point2, 0, 0)
        if width then texture:SetWidth(width) end
        if height then texture:SetHeight(height) end
        border[#border + 1] = texture
    end
    Edge("TOPLEFT", "TOPRIGHT", nil, 1)
    Edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 1)
    Edge("TOPLEFT", "BOTTOMLEFT", 1, nil)
    Edge("TOPRIGHT", "BOTTOMRIGHT", 1, nil)
    local label = button:GetFontString()
    if label then
        label:SetFontObject(GameFontNormalSmall)
        label:SetTextColor(THEME.accent[1], THEME.accent[2], THEME.accent[3])
    end
    local function SetState(hovered)
        local c = hovered and THEME.active or BODY
        background:SetColorTexture(c[1], c[2], c[3], hovered and 0.95 or 0.78)
        for _, edge in ipairs(border) do
            edge:SetColorTexture(THEME.accent[1], THEME.accent[2], THEME.accent[3], hovered and 0.95 or 0.5)
        end
        if label then
            local t = hovered and THEME.accentLight or THEME.accent
            label:SetTextColor(t[1], t[2], t[3])
        end
    end
    SetState(false)
    button:HookScript("OnEnter", function() SetState(true) end)
    button:HookScript("OnLeave", function() SetState(false) end)
end

function WarlockHudWindowChrome.StyleScrollbar(scrollBar)
    if not scrollBar then return end
    scrollBar:SetWidth(6)
    for _, key in ipairs({ "ScrollUpButton", "ScrollDownButton" }) do
        local button = scrollBar[key]
        if button then button:Hide() end
    end
    if scrollBar.SetThumbTexture and scrollBar.GetThumbTexture then
        scrollBar:SetThumbTexture("Interface\\Buttons\\WHITE8X8")
        local thumb = scrollBar:GetThumbTexture()
        if thumb then
            thumb:SetSize(6, 28)
            thumb:SetColorTexture(THEME.shadow[1], THEME.shadow[2], THEME.shadow[3], 0.8)
        end
    end
    local track = scrollBar:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints(scrollBar)
    track:SetColorTexture(0.02, 0.02, 0.025, 0.55)
end

function WarlockHudWindowChrome.CreateCloseButton(frame, onClose, name)
    local close = CreateFrame("Button", name, frame)
    close:SetSize(18, 18)
    close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -5, -4)
    close:SetFrameLevel(frame:GetFrameLevel() + 5)
    local background = close:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints(close)
    background:SetColorTexture(BODY[1], BODY[2], BODY[3], 0.88)
    local closeText = close:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    closeText:SetAllPoints(close)
    closeText:SetText("X")
    closeText:SetTextColor(0.72, 0.75, 0.80)
    close:SetScript("OnEnter", function()
        closeText:SetTextColor(THEME.accentLight[1], THEME.accentLight[2], THEME.accentLight[3])
        background:SetColorTexture(THEME.active[1], THEME.active[2], THEME.active[3], 0.95)
    end)
    close:SetScript("OnLeave", function()
        closeText:SetTextColor(0.72, 0.75, 0.80)
        background:SetColorTexture(BODY[1], BODY[2], BODY[3], 0.88)
    end)
    close:SetScript("OnClick", onClose)
    return close
end

function WarlockHudWindowChrome.Apply(frame, titleText, onClose, bodyAlpha, closeName)
    WarlockHudWindowChrome.SetBackground(frame, bodyAlpha)
    WarlockHudWindowChrome.AddBorder(frame)

    -- Title bar: a shadow-purple glow fading out to the right, a thin fel
    -- line under it and a small soul shard before the title.
    local glow = frame:CreateTexture(nil, "BACKGROUND", nil, 2)
    glow:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
    glow:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", -1, -25)
    glow:SetColorTexture(1, 1, 1, 1)
    if glow.SetGradient and CreateColor then
        pcall(glow.SetGradient, glow, "HORIZONTAL",
            CreateColor(THEME.shadow[1], THEME.shadow[2], THEME.shadow[3], 0.35),
            CreateColor(THEME.shadow[1], THEME.shadow[2], THEME.shadow[3], 0))
    else
        glow:SetColorTexture(THEME.shadow[1], THEME.shadow[2], THEME.shadow[3], 0.15)
    end
    local felLine = frame:CreateTexture(nil, "BORDER")
    felLine:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -25)
    felLine:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -25)
    felLine:SetHeight(1)
    felLine:SetColorTexture(1, 1, 1, 1)
    if felLine.SetGradient and CreateColor then
        pcall(felLine.SetGradient, felLine, "HORIZONTAL",
            CreateColor(THEME.accent[1], THEME.accent[2], THEME.accent[3], 0.7),
            CreateColor(THEME.accent[1], THEME.accent[2], THEME.accent[3], 0.05))
    else
        felLine:SetColorTexture(THEME.accent[1], THEME.accent[2], THEME.accent[3], 0.4)
    end
    local shard = frame:CreateTexture(nil, "ARTWORK")
    shard:SetSize(14, 14)
    shard:SetPoint("TOPLEFT", frame, "TOPLEFT", 7, -6)
    shard:SetTexture(C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(6265) or 134075)
    shard:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local mask = frame:CreateMaskTexture()
    mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(shard)
    shard:AddMaskTexture(mask)

    local title = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    title:SetPoint("TOPLEFT", frame, "TOPLEFT", 26, -8)
    title:SetTextColor(THEME.accentLight[1], THEME.accentLight[2], THEME.accentLight[3])
    title:SetWidth(math.max(1, frame:GetWidth() - 64))
    title:SetJustifyH("LEFT")
    title:SetText(titleText)
    title:SetShadowColor(0, 0, 0, 1)
    title:SetShadowOffset(1, -1)

    local close = WarlockHudWindowChrome.CreateCloseButton(frame, onClose, closeName)

    return title, close
end
