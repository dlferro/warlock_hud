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
    icon.edge = edge
    icon:Hide()
    return icon
end

-- Show borders (General, Display behavior).
local function BordersShown()
    local p = Profile()
    return not p or p.showBorders ~= false
end

local function PlaceIcon(icon, width, height, texture)
    icon.edge:SetShown(BordersShown())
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
    frame.bar, frame.back, frame.overlay, frame.edge = bar, back, overlay, edge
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
    local barIcons = math.max(1, #dots)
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
        mana.edge:SetShown(BordersShown())
        SetFont(mana.text, p.manaBarFontSize or Clamp(manaH + 3, 9, 16), "manaBarFontFace")
        mana.text:SetText(p.manaBarText ~= false and "4250" or "")
        PlaceText(mana.text, mana, p.manaBarTextPos or "top", p.manaBarTextX, p.manaBarTextY)
    end

end

local hudSpec = { height = HUD_HEIGHT, build = BuildHud, update = UpdateHud }
for _, key in ipairs({ "general", "auras", "bars" }) do
    Window.SetPreview(key, { height = hudSpec.height, build = hudSpec.build, update = hudSpec.update })
end

---------------------------------------------------------------------------
-- Procs
---------------------------------------------------------------------------
-- Procs: the overlay graphic of each enabled proc in its colour, or the
-- icon row, depending on the display style.
local PROC_ORDER = { "nightfall", "decimation", "powerinfusion", "soulharvest" }
local PROC_NAMES = { nightfall = "Shadow Trance", decimation = "Decimation",
    powerinfusion = "Power Infusion", soulharvest = "Soul Harvest" }

local function ProcIcon(key)
    local api = WarlockHudAPI
    for _, proc in ipairs(api and api.Procs or {}) do
        if proc.key == key then return SpellTexture(proc.ids[1], SpellTexture(proc.name)) end
    end
    return 134400
end

Window.SetPreview("procs", { height = 110,
    build = function(frame)
        frame.canvas = NewCanvas(frame)
        frame.slots = {}
        for index = 1, #PROC_ORDER do
            local slot = CreateFrame("Frame", nil, frame.canvas)
            slot.art = slot:CreateTexture(nil, "ARTWORK")
            slot.art:SetPoint("TOP", slot, "TOP", 0, 0)
            slot.icon = NewIcon(slot)
            slot.label = slot:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            slot.label:SetPoint("BOTTOM", slot, "BOTTOM", 0, 0)
            frame.slots[index] = slot
        end
    end,
    update = function(frame)
        local p = Profile()
        if not p then return end
        local overlay = WarlockHudProcOverlay
        local overlayMode = p.procStyle ~= "icons" and overlay
        local shown = {}
        for _, key in ipairs(PROC_ORDER) do
            if not p.enabled or p.enabled[key] ~= false then shown[#shown + 1] = key end
        end
        local slotW, slotH = 130, 80
        FitCanvas(frame.canvas, frame, math.max(1, #shown) * slotW, slotH, 110)
        for index, slot in ipairs(frame.slots) do
            local key = shown[index]
            slot:SetShown(key ~= nil)
            if key then
                slot:ClearAllPoints()
                slot:SetSize(slotW, slotH)
                slot:SetPoint("TOPLEFT", frame.canvas, "TOPLEFT", (index - 1) * slotW, 0)
                slot.label:SetText(PROC_NAMES[key])
                local layer = overlayMode and overlay.Layers and overlay.Layers(key)
                layer = layer and layer[1]
                if layer then
                    slot.icon:Hide()
                    slot.art:Show()
                    slot.art:SetSize(60, 60)
                    slot.art:SetTexture(overlay.ArtPath .. layer.art)
                    slot.art:SetVertexColor(layer.color[1], layer.color[2], layer.color[3], 1)
                    slot.art:SetBlendMode("ADD")
                else
                    slot.art:Hide()
                    local size = math.min(p.procSize or 32, 56)
                    PlaceIcon(slot.icon, size, size, ProcIcon(key))
                    slot.icon:ClearAllPoints()
                    slot.icon:SetPoint("TOP", slot, "TOP", 0, -((60 - size) / 2))
                end
            end
        end
    end })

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
        -- With the shard orb on, the preview is the round orb.
        local orbMode = p.launcherEnabled ~= false and p.utilityBarStyle ~= "row"
        local size = orbMode and (p.orbSize or 42) or (p.shardSize or 32)
        FitCanvas(frame.canvas, frame, size, size, 90)
        PlaceIcon(frame.icon, size, size, DemoTexture("soulshards") or 134075)
        frame.icon.art:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        if orbMode and not frame.icon.orbMask then
            local mask = frame.icon:CreateMaskTexture()
            mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            mask:SetAllPoints(frame.icon.art)
            frame.icon.orbMask = mask
            frame.icon.orbRim = frame.icon:CreateTexture(nil, "BORDER")
            frame.icon.orbRim:SetPoint("TOPLEFT", frame.icon, "TOPLEFT", -3, 3)
            frame.icon.orbRim:SetPoint("BOTTOMRIGHT", frame.icon, "BOTTOMRIGHT", 3, -3)
            frame.icon.orbRim:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
            frame.icon.orbRim:SetVertexColor(0.58, 0.51, 0.79, 1)
        end
        if frame.icon.orbMask then
            if orbMode and not frame.icon.masked then
                frame.icon.art:AddMaskTexture(frame.icon.orbMask)
                frame.icon.masked = true
            elseif not orbMode and frame.icon.masked then
                frame.icon.art:RemoveMaskTexture(frame.icon.orbMask)
                frame.icon.masked = nil
            end
            frame.icon.orbRim:SetShown(orbMode)
        end
        local edges = { frame.icon:GetRegions() }
        if edges[1] and edges[1].SetAlpha then edges[1]:SetAlpha(orbMode and 0 or 1) end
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
-- TapWise: the mana bar in its two states (tap now / health too low), and
-- under them the low mana warning pulsing red.
---------------------------------------------------------------------------
Window.SetPreview("tapwise", { height = 150,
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
        -- Low mana warning row: a red tint and outline that pulse.
        local warn = NewBar(frame.canvas)
        warn.pulse = CreateFrame("Frame", nil, warn)
        warn.pulse:SetAllPoints(warn)
        warn.pulse:SetFrameLevel(warn.overlay:GetFrameLevel() + 1)
        local tint = warn.pulse:CreateTexture(nil, "ARTWORK")
        tint:SetAllPoints(warn.bar)
        tint:SetColorTexture(1, 0.1, 0.05, 0.55)
        for _, e in ipairs({
            { "TOPLEFT", -2, 2, "TOPRIGHT", 2, 0 }, { "BOTTOMLEFT", -2, 0, "BOTTOMRIGHT", 2, -2 },
            { "TOPLEFT", -2, 0, "BOTTOMLEFT", 0, 0 }, { "TOPRIGHT", 0, 0, "BOTTOMRIGHT", 2, 0 },
        }) do
            local edge = warn.pulse:CreateTexture(nil, "OVERLAY")
            edge:SetColorTexture(1, 0.15, 0.1, 1)
            edge:SetPoint("TOPLEFT", warn, e[1], e[2], e[3])
            edge:SetPoint("BOTTOMRIGHT", warn, e[4], e[5], e[6])
        end
        local anim = warn.pulse:CreateAnimationGroup()
        anim:SetLooping("BOUNCE")
        local fade = anim:CreateAnimation("Alpha")
        fade:SetFromAlpha(1)
        fade:SetToAlpha(0.2)
        fade:SetDuration(0.45)
        warn.anim = anim
        warn.tick = warn.overlay:CreateTexture(nil, "OVERLAY")
        warn.tick:SetColorTexture(1, 0.4, 0.35, 1)
        warn.label = frame.canvas:CreateFontString(nil, "OVERLAY")
        warn.label:SetTextColor(1, 0.35, 0.3)
        frame.warn = warn
    end,
    update = function(frame)
        local p = Profile()
        if not p then return end
        local width, height = 246, p.manaBarHeight or 9
        local size = p.tapwiseIconSize or 22
        local fontSize = p.tapwiseFontSize or 10
        local rowH = math.max(height, size) + fontSize + 10
        local total = width + 8 + size
        FitCanvas(frame.canvas, frame, total + 4, rowH * 3, 150)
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
        local warn = frame.warn
        if warn then
            local y = -2 * rowH - math.max(0, (size - height) / 2) - 2
            warn:ClearAllPoints()
            warn:SetPoint("TOPLEFT", frame.canvas, "TOPLEFT", 2, y)
            warn:SetSize(width, height)
            local warnLine = (p.lowManaPercent or 20) / 100
            StyleBar(warn, p.manaBarTexture, p.manaBarColor,
                WarlockHudBars and WarlockHudBars.DefaultManaColor or "2a6fd6", math.max(0.03, warnLine * 0.6))
            local inner = width - 2
            warn.tick:ClearAllPoints()
            warn.tick:SetWidth(2)
            warn.tick:SetPoint("TOP", warn.bar, "TOPLEFT", inner * warnLine, 3)
            warn.tick:SetPoint("BOTTOM", warn.bar, "BOTTOMLEFT", inner * warnLine, -3)
            local on = p.lowManaWarn ~= false
            local flashOn = on and p.lowManaFlash ~= false
            if flashOn then
                warn.pulse:Show()
                if not warn.anim:IsPlaying() then warn.anim:Play() end
            else
                warn.anim:Stop()
                warn.pulse:Hide()
            end
            SetFont(warn.label, fontSize, "tapwiseFontFace", "OUTLINE")
            warn.label:ClearAllPoints()
            warn.label:SetPoint("LEFT", warn, "RIGHT", 6, 0)
            local sound = p.lowManaSound ~= false and " + sound" or ""
            warn.label:SetText(not on and "Low mana: off"
                or ((flashOn and "Low mana" or "Low mana (no flash)") .. sound))
            warn:SetAlpha(on and 1 or 0.35)
            warn.label:SetAlpha(on and 1 or 0.6)
        end
    end })

---------------------------------------------------------------------------
-- DoT Bars: a small window with three sample rows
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
        canvas.title:SetText("DoT Bars")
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

-- The helpers above, for the other pages' previews
-- (Options/Warlock_Hud_OptionsPagePreviews.lua).
WarlockHudPreviewKit = {
    Profile = Profile, Clamp = Clamp, SetFont = SetFont, SpellTexture = SpellTexture,
    DemoTexture = DemoTexture, NewIcon = NewIcon, PlaceIcon = PlaceIcon, NewBar = NewBar,
    StyleBar = StyleBar, NewCanvas = NewCanvas, FitCanvas = FitCanvas, TIMERS = TIMERS,
}
