-- Live previews at the top of the settings pages, in the style of
-- EllesmereUI: a sample of the element the page sets up, drawn from the
-- current profile and redrawn after every change. Everything here is a
-- plain mock with made-up values; nothing reads or changes the real HUD,
-- auras or units.
local Window = WarlockHudSettingsWindow
if not Window or not Window.SetPreview then return end

local function Profile()
    return WarlockHudAPI and WarlockHudAPI.GetProfile and WarlockHudAPI.GetProfile()
end

local function Clamp(value, low, high) return math.max(low, math.min(high, value)) end

local function SetFont(fontString, size, faceKey, flags)
    local path = WarlockHudFonts and WarlockHudFonts.Path(Profile(), faceKey)
        or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
    local ok, applied = pcall(fontString.SetFont, fontString, path, size, flags or "OUTLINE")
    if not ok or applied == false then
        fontString:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, flags or "OUTLINE")
    end
end

local function SpellTexture(name, fallback)
    if not C_Spell or not C_Spell.GetSpellTexture then return fallback end
    local ok, texture = pcall(C_Spell.GetSpellTexture, name)
    if ok and (type(texture) == "number" or type(texture) == "string") then return texture end
    return fallback
end

local function DemoTexture(key)
    local api = WarlockHudAPI
    if not api or not api.GetDemoIconTexture then return nil end
    local ok, texture = pcall(api.GetDemoIconTexture, key)
    if ok and (type(texture) == "number" or type(texture) == "string") then return texture end
end

local function Coords(width, height)
    if WarlockHudIconCoords then return WarlockHudIconCoords(width, height) end
    return 0.08, 0.92, 0.08, 0.92
end

-- Icon with a 1 px black edge and an optional centred text.
local function NewIcon(parent)
    local icon = CreateFrame("Frame", nil, parent)
    local edge = icon:CreateTexture(nil, "BACKGROUND")
    edge:SetAllPoints(icon)
    edge:SetColorTexture(0, 0, 0, 1)
    icon.art = icon:CreateTexture(nil, "ARTWORK")
    icon.art:SetPoint("TOPLEFT", icon, "TOPLEFT", 1, -1)
    icon.art:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", -1, 1)
    icon.text = icon:CreateFontString(nil, "OVERLAY")
    icon.text:SetPoint("CENTER", icon, "CENTER", 0, 0)
    icon.text:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 12, "OUTLINE")
    icon:Hide()
    return icon
end

local function PlaceIcon(icon, width, height, texture)
    icon:SetSize(width, height)
    icon.art:SetTexture(texture or 134400)
    icon.art:SetTexCoord(Coords(width, height))
    icon:Show()
end

-- Bar with a 1 px black edge, dark track and a fill.
local function NewBar(parent)
    local frame = CreateFrame("Frame", nil, parent)
    local edge = frame:CreateTexture(nil, "BACKGROUND")
    edge:SetAllPoints(frame)
    edge:SetColorTexture(0, 0, 0, 1)
    local bar = CreateFrame("StatusBar", nil, frame)
    bar:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
    bar:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
    bar:SetMinMaxValues(0, 1)
    local back = bar:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints(bar)
    back:SetColorTexture(0.05, 0.05, 0.07, 0.85)
    local overlay = CreateFrame("Frame", nil, frame)
    overlay:SetAllPoints(frame)
    overlay:SetFrameLevel(bar:GetFrameLevel() + 2)
    frame.bar, frame.back, frame.overlay = bar, back, overlay
    return frame
end

local function StyleBar(frame, textureKey, hex, fallback, value)
    local bars = WarlockHudBars
    local path = bars and bars.TexturePath and bars.TexturePath(textureKey)
        or "Interface\\TargetingFrame\\UI-StatusBar"
    frame.bar:SetStatusBarTexture(path)
    local r, g, b = 0.5, 0.5, 0.5
    if bars and bars.ParseColor then r, g, b = bars.ParseColor(hex, fallback) end
    frame.bar:SetStatusBarColor(r, g, b, 1)
    frame.bar:SetValue(value)
end

local function PlaceText(fontString, frame, side, x, y)
    if WarlockHudBars and WarlockHudBars.PlaceText then
        WarlockHudBars.PlaceText(fontString, frame, side, x, y)
    else
        fontString:ClearAllPoints()
        fontString:SetPoint("CENTER", frame, "CENTER", x or 0, y or 0)
    end
end

-- A canvas centred in the preview band, scaled down when the sample is
-- larger than the band.
local function NewCanvas(frame)
    local canvas = CreateFrame("Frame", nil, frame)
    canvas:SetSize(1, 1)
    return canvas
end

local function FitCanvas(canvas, frame, width, height, bandHeight)
    width, height = math.max(1, width), math.max(1, height)
    local scale = math.min(1, (700 - 40) / width, (bandHeight - 30) / height)
    canvas:SetScale(scale)
    canvas:SetSize(width, height)
    canvas:ClearAllPoints()
    canvas:SetPoint("CENTER", frame, "CENTER", 0, -6 / scale)
end

-- Icons of a HUD row's saved order, as the HUD draws them.
local function OrderTextures(order, limit, fallback)
    local list = {}
    if type(order) == "table" then
        for _, key in ipairs(order) do
            local texture = DemoTexture(key)
            if texture then list[#list + 1] = { key = key, texture = texture } end
            if #list >= limit then break end
        end
    end
    if #list == 0 and fallback then
        for _, item in ipairs(fallback) do list[#list + 1] = item end
    end
    return list
end

---------------------------------------------------------------------------
-- HUD block: mana bar, Target DoTs and Utility row
---------------------------------------------------------------------------
local HUD_HEIGHT = 170
local MAX_DOTS, MAX_UTILITY = 10, 14
local TIMERS = { "14", "8", "21", "3", "17", "11", "6", "25", "9", "12" }
local FALLBACK_DOTS = {
    { key = "corruption", texture = SpellTexture("Corruption", 136118) },
    { key = "bane", texture = SpellTexture("Bane of Agony", 136139) },
    { key = "immolate", texture = SpellTexture("Immolate", 135817) },
    { key = "curse", texture = SpellTexture("Curse of the Elements", 136130) },
}

local function BuildHud(frame)
    local hud = { canvas = NewCanvas(frame), dots = {}, utility = {} }
    for index = 1, MAX_DOTS do hud.dots[index] = NewIcon(hud.canvas) end
    for index = 1, MAX_UTILITY do hud.utility[index] = NewIcon(hud.canvas) end
    hud.mana = NewBar(hud.canvas)
    hud.mana.text = hud.mana.overlay:CreateFontString(nil, "OVERLAY")
    hud.badge = NewIcon(hud.canvas)
    hud.badge:SetFrameLevel(hud.canvas:GetFrameLevel() + 10)
    frame.hud = hud
end

local function UpdateHud(frame)
    local hud, p = frame.hud, Profile()
    if not hud or not p then return end
    local spacing = 1
    -- Target DoTs
    local dots = OrderTextures(p.mainOrder, MAX_DOTS, FALLBACK_DOTS)
    local dotW = p.mainSize or 48
    local dotH = math.min(dotW, p.mainHeight or math.floor(dotW * 0.75 + 0.5))
    local rowW = #dots * dotW + (#dots - 1) * spacing
    local barIcons = math.max(5, #dots)
    local barW = barIcons * dotW + (barIcons - 1) * spacing + 2
    -- Utility row
    local utility = OrderTextures(p.cooldownOrder, MAX_UTILITY)
    local utilW = p.cooldownSize or 24
    local utilH = math.min(utilW, p.cooldownHeight or utilW)
    local utilRowW = #utility > 0 and (#utility * utilW + (#utility - 1) * spacing) or 0
    local linked = not WarlockHudBars or WarlockHudBars.Linked(p)
    if not linked then utility = {} utilRowW = 0 end
    -- Bars
    local manaOn = p.manaBarEnabled ~= false
    local manaH = p.manaBarHeight or 9
    local manaGap = p.manaBarGap or 0

    local blockW = math.max(rowW, utilRowW, manaOn and barW or 0)
    local top = manaOn and (manaH + manaGap) or 0
    local below = (#utility > 0 and (utilH + 1) or 0)
    local blockH = top + dotH + below
    FitCanvas(hud.canvas, frame, blockW, blockH, HUD_HEIGHT)
    local canvas = hud.canvas

    local timerSize = p.fontTimerSize or 14
    for index, icon in ipairs(hud.dots) do
        local item = dots[index]
        if item then
            PlaceIcon(icon, dotW, dotH, item.texture)
            icon:ClearAllPoints()
            icon:SetPoint("TOPLEFT", canvas, "TOP",
                -rowW / 2 + (index - 1) * (dotW + spacing), -top)
            SetFont(icon.text, timerSize, "hudFontFace")
            icon.text:SetText(TIMERS[index])
            icon.key = item.key
        else
            icon:Hide()
            icon.key = nil
        end
    end
    local utilTop = top + dotH + 1
    for index, icon in ipairs(hud.utility) do
        local item = utility[index]
        if item then
            PlaceIcon(icon, utilW, utilH, item.texture)
            icon:ClearAllPoints()
            icon:SetPoint("TOPLEFT", canvas, "TOP",
                -utilRowW / 2 + (index - 1) * (utilW + spacing), -utilTop)
            icon.text:SetText("")
        else
            icon:Hide()
        end
    end

    -- Bane pick badge on the Bane icon.
    hud.badge:Hide()
    if p.banePickEnabled ~= false then
        for _, icon in ipairs(hud.dots) do
            if icon.key == "bane" and icon:IsShown() then
                local size = math.max(10, math.floor(math.min(dotW, dotH) * 0.5))
                PlaceIcon(hud.badge, size, size, SpellTexture("Bane of Doom", 136122))
                hud.badge:ClearAllPoints()
                hud.badge:SetPoint("CENTER", icon, "TOPRIGHT", -size * 0.2, -size * 0.2)
                hud.badge.text:SetText("")
            end
        end
    end

    -- Mana bar
    local mana = hud.mana
    mana:SetShown(manaOn)
    if manaOn then
        mana:ClearAllPoints()
        mana:SetPoint("TOP", canvas, "TOP", 0, 0)
        mana:SetSize(barW, manaH)
        StyleBar(mana, p.manaBarTexture, p.manaBarColor,
            WarlockHudBars and WarlockHudBars.DefaultManaColor or "2a6fd6", 0.68)
        SetFont(mana.text, p.manaBarFontSize or Clamp(manaH + 3, 9, 16), "manaBarFontFace")
        mana.text:SetText(p.manaBarText ~= false and "4250" or "")
        PlaceText(mana.text, mana, p.manaBarTextPos or "top", p.manaBarTextX, p.manaBarTextY)
    end

end

local hudSpec = { height = HUD_HEIGHT, build = BuildHud, update = UpdateHud }
for _, key in ipairs({ "general", "layout", "auras", "bars" }) do
    Window.SetPreview(key, { height = hudSpec.height, build = hudSpec.build, update = hudSpec.update })
end

---------------------------------------------------------------------------
-- Single HUD rows: Consumes, Buffs, Procs
---------------------------------------------------------------------------
local function RowPreview(orderKey, sizeKey, defaultSize, fallback)
    local height = 90
    return { height = height,
        build = function(frame)
            frame.canvas = NewCanvas(frame)
            frame.icons = {}
            for index = 1, 12 do frame.icons[index] = NewIcon(frame.canvas) end
        end,
        update = function(frame)
            local p = Profile()
            if not p then return end
            local items = OrderTextures(p[orderKey], 12, fallback)
            local size = p[sizeKey] or defaultSize
            local rowW = math.max(1, #items * (size + 1) - 1)
            FitCanvas(frame.canvas, frame, rowW, size, height)
            for index, icon in ipairs(frame.icons) do
                local item = items[index]
                if item then
                    PlaceIcon(icon, size, size, item.texture)
                    icon:ClearAllPoints()
                    icon:SetPoint("TOPLEFT", frame.canvas, "TOPLEFT", (index - 1) * (size + 1), 0)
                    SetFont(icon.text, p.fontTimerSize and math.min(p.fontTimerSize, size) or
                        Clamp(math.floor(size * 0.4), 8, 16), "hudFontFace")
                    icon.text:SetText(TIMERS[index] .. "m")
                else
                    icon:Hide()
                end
            end
        end }
end

Window.SetPreview("consumes", RowPreview("consumeOrder", "consumeSize", 24))
Window.SetPreview("buffs", RowPreview("buffOrder", "buffSize", 24))
Window.SetPreview("procs", RowPreview("procOrder", "procSize", 32))

---------------------------------------------------------------------------
-- Soul Shards
---------------------------------------------------------------------------
Window.SetPreview("shards", { height = 90,
    build = function(frame)
        frame.canvas = NewCanvas(frame)
        frame.icon = NewIcon(frame.canvas)
    end,
    update = function(frame)
        local p = Profile()
        if not p then return end
        local size = p.shardSize or 32
        FitCanvas(frame.canvas, frame, size, size, 90)
        PlaceIcon(frame.icon, size, size, DemoTexture("soulshards") or 134075)
        frame.icon.art:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        frame.icon:ClearAllPoints()
        frame.icon:SetPoint("TOPLEFT", frame.canvas, "TOPLEFT", 0, 0)
        local shards = WarlockHudShards
        local count = 12
        if shards and shards.GetCount then
            local ok, real = pcall(shards.GetCount)
            if ok and type(real) == "number" then count = real end
        end
        local text = shards and shards.CountText and shards.CountText(count, p) or tostring(count)
        if shards and shards.StyleCount then
            frame.icon.text.whudCountSize = nil
            shards.StyleCount(frame.icon.text, frame.icon, p)
        end
        frame.icon.text:SetText(text)
    end })

---------------------------------------------------------------------------
-- TapWise: the mana bar in its two states (tap now / health too low)
---------------------------------------------------------------------------
Window.SetPreview("tapwise", { height = 120,
    build = function(frame)
        frame.canvas = NewCanvas(frame)
        frame.rows = {}
        for index, spec in ipairs({
            { 0.28, 0.95, 0.35, false, "" }, { 1, 0.3, 0.26, true, "Low HP" },
        }) do
            local row = NewBar(frame.canvas)
            row.ghost = row.overlay:CreateTexture(nil, "ARTWORK")
            row.ghost:SetColorTexture(spec[1], spec[2], spec[3], 0.55)
            row.tick = row.overlay:CreateTexture(nil, "OVERLAY")
            row.tick:SetColorTexture(1, 1, 1, 1)
            row.icon = NewIcon(frame.canvas)
            row.edge = row.icon:CreateTexture(nil, "BACKGROUND", nil, -1)
            row.edge:SetPoint("TOPLEFT", row.icon, "TOPLEFT", -2, 2)
            row.edge:SetPoint("BOTTOMRIGHT", row.icon, "BOTTOMRIGHT", 2, -2)
            row.edge:SetColorTexture(spec[1], spec[2], spec[3], 1)
            if spec[4] then row.icon.art:SetDesaturated(true) end
            row.label = frame.canvas:CreateFontString(nil, "OVERLAY")
            row.label:SetTextColor(spec[1], spec[2], spec[3])
            row.labelText = spec[5]
            frame.rows[index] = row
        end
    end,
    update = function(frame)
        local p = Profile()
        if not p then return end
        local width, height = 246, p.manaBarHeight or 9
        local size = p.tapwiseIconSize or 22
        local fontSize = p.tapwiseFontSize or 10
        local rowH = math.max(height, size) + fontSize + 10
        local total = width + 8 + size
        FitCanvas(frame.canvas, frame, total + 4, rowH * 2, 120)
        local fill, gain = 0.3, 0.2
        local line = (p.tapwiseCombatManaBelow or 50) / 100
        for index, row in ipairs(frame.rows) do
            local y = -(index - 1) * rowH - math.max(0, (size - height) / 2) - 2
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", frame.canvas, "TOPLEFT", 2, y)
            row:SetSize(width, height)
            StyleBar(row, p.manaBarTexture, p.manaBarColor,
                WarlockHudBars and WarlockHudBars.DefaultManaColor or "2a6fd6", fill)
            local inner = width - 2
            row.ghost:ClearAllPoints()
            row.ghost:SetPoint("TOPLEFT", row.bar, "TOPLEFT", inner * fill, 0)
            row.ghost:SetPoint("BOTTOMLEFT", row.bar, "BOTTOMLEFT", inner * fill, 0)
            row.ghost:SetWidth(inner * gain)
            row.tick:ClearAllPoints()
            row.tick:SetWidth(2)
            row.tick:SetPoint("TOP", row.bar, "TOPLEFT", inner * line, 3)
            row.tick:SetPoint("BOTTOM", row.bar, "BOTTOMLEFT", inner * line, -3)
            PlaceIcon(row.icon, size, size, SpellTexture("Life Tap", 136126))
            row.icon:ClearAllPoints()
            row.icon:SetPoint("LEFT", row, "RIGHT", 6, 0)
            SetFont(row.label, fontSize, "tapwiseFontFace", "OUTLINE")
            row.label:ClearAllPoints()
            row.label:SetPoint("TOP", row.icon, "BOTTOM", 0, -3)
            row.label:SetText(row.labelText)
            local alpha = p.tapwiseEnabled == false and 0.35 or 1
            row:SetAlpha(alpha)
            row.icon:SetAlpha(alpha)
        end
    end })

---------------------------------------------------------------------------
-- Multi-Target DoTs: a small window with three sample rows
---------------------------------------------------------------------------
local MT_ROWS = {
    { name = "Focus: Skeletal Guardian", health = 0.82, dots = { 1, 2, 3 }, threat = "LOW", focus = true },
    { name = "Bonelord Shade", health = 0.55, dots = { 1, 2 }, threat = "MED" },
    { name = "Plagued Hound", health = 0.18, dots = { 1 }, threat = "HIGH" },
}
local MT_TEXTURES = {
    SpellTexture("Corruption", 136118), SpellTexture("Bane of Agony", 136139),
    SpellTexture("Siphon Life", 136188),
}
local MT_THREAT = { LOW = { 0.4, 0.9, 0.4 }, MED = { 1, 0.8, 0.2 }, HIGH = { 1, 0.3, 0.25 } }

Window.SetPreview("multitarget", { height = 170,
    build = function(frame)
        local canvas = NewCanvas(frame)
        frame.canvas = canvas
        canvas.back = canvas:CreateTexture(nil, "BACKGROUND")
        canvas.back:SetAllPoints(canvas)
        canvas.border = {}
        for index, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
            local line = canvas:CreateTexture(nil, "BORDER")
            line:SetColorTexture(0.86, 0.66, 0.25, 1)
            if side == "TOP" or side == "BOTTOM" then
                line:SetHeight(1)
                line:SetPoint(side .. "LEFT", canvas, side .. "LEFT")
                line:SetPoint(side .. "RIGHT", canvas, side .. "RIGHT")
            else
                line:SetWidth(1)
                line:SetPoint("TOP" .. side, canvas, "TOP" .. side)
                line:SetPoint("BOTTOM" .. side, canvas, "BOTTOM" .. side)
            end
            canvas.border[index] = line
        end
        canvas.title = canvas:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        canvas.title:SetPoint("TOPLEFT", canvas, "TOPLEFT", 8, -6)
        canvas.title:SetText("Multi-Target DoTs")
        frame.rows = {}
        for index = 1, #MT_ROWS do
            local row = CreateFrame("Frame", nil, canvas)
            row.back = row:CreateTexture(nil, "BACKGROUND")
            row.back:SetAllPoints(row)
            row.back:SetColorTexture(0.055, 0.055, 0.065, 0.9)
            row.health = CreateFrame("StatusBar", nil, row)
            row.health:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
            row.health:SetStatusBarColor(0.5, 0.15, 0.17, 0.9)
            row.health:SetMinMaxValues(0, 1)
            local track = row.health:CreateTexture(nil, "BACKGROUND")
            track:SetAllPoints(row.health)
            track:SetColorTexture(0.025, 0.025, 0.03, 0.95)
            row.name = row:CreateFontString(nil, "OVERLAY")
            row.name:SetJustifyH("LEFT")
            row.name:SetWordWrap(false)
            row.threat = row:CreateFontString(nil, "OVERLAY")
            row.percent = row:CreateFontString(nil, "OVERLAY")
            row.percent:SetJustifyH("RIGHT")
            row.icons = {}
            for slot = 1, 3 do row.icons[slot] = NewIcon(row) end
            frame.rows[index] = row
        end
    end,
    update = function(frame)
        local p = Profile()
        if not p then return end
        local canvas = frame.canvas
        local width, rowH = 380, 43
        local height = 26 + #MT_ROWS * (rowH + 2) + 6
        FitCanvas(canvas, frame, width, height, 170)
        canvas:SetScale(canvas:GetScale() * Clamp(p.multiDotWindowScale or 1, 0.5, 1))
        canvas.back:SetColorTexture(0.02, 0.02, 0.025, p.multiDotBackgroundAlpha or 0.85)
        for _, line in ipairs(canvas.border) do line:SetAlpha(p.multiDotBorderAlpha or 1) end
        local labelSize = p.fontMultiTargetSize or 10
        local timerSize = p.fontMultiTargetTimerSize or 10
        local iconsOn = p.multiDotShowIcons ~= false
        local threatOn = p.multiDotThreatIndicator ~= false
        for index, row in ipairs(frame.rows) do
            local sample = MT_ROWS[index]
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", canvas, "TOPLEFT", 6, -26 - (index - 1) * (rowH + 2))
            row:SetSize(width - 12, rowH)
            row.health:ClearAllPoints()
            row.health:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 8, 2)
            row.health:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -4, 2)
            row.health:SetHeight(8)
            row.health:SetValue(sample.health)
            SetFont(row.name, labelSize, "multiTargetFontFace", "")
            row.name:ClearAllPoints()
            row.name:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -3)
            row.name:SetWidth(170)
            row.name:SetText(sample.name)
            if sample.focus then row.name:SetTextColor(1, 0.82, 0.2) else row.name:SetTextColor(0.96, 0.96, 0.94) end
            SetFont(row.threat, labelSize, "multiTargetFontFace", "")
            row.threat:ClearAllPoints()
            row.threat:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -2)
            row.threat:SetShown(threatOn)
            row.threat:SetText(sample.threat)
            local c = MT_THREAT[sample.threat]
            row.threat:SetTextColor(c[1], c[2], c[3])
            SetFont(row.percent, labelSize, "multiTargetFontFace", "")
            row.percent:ClearAllPoints()
            row.percent:SetPoint("BOTTOMRIGHT", row.health, "TOPRIGHT", 0, 2)
            row.percent:SetText(math.floor(sample.health * 100) .. "%")
            for slot, icon in ipairs(row.icons) do
                if iconsOn and sample.dots[slot] then
                    PlaceIcon(icon, 20, 20, MT_TEXTURES[sample.dots[slot]])
                    icon.art:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                    icon:ClearAllPoints()
                    icon:SetPoint("TOPLEFT", row, "TOPLEFT", 190 + (slot - 1) * 22, -4)
                    SetFont(icon.text, timerSize, "multiTargetFontFace")
                    icon.text:SetText(TIMERS[slot + index])
                else
                    icon:Hide()
                end
            end
        end
        canvas:SetAlpha(p.multiDotEnabled == false and 0.35 or 1)
    end })
