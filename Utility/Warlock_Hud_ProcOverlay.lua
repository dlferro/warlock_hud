-- Proc overlays: WeakAuras-style designs around the character instead of
-- proc icons. Each proc is a few layered, tinted textures near the screen
-- centre. The native aura slot still decides when a proc shows (it works
-- in combat); this file only dresses that native button.
--
-- The art is the classic Power Auras set that ships with ForeverAuras
-- (the WeakAuras build for Forever). It is referenced in place, not
-- copied. Without ForeverAuras, each proc falls back to its spell icon.
WarlockHudProcOverlay = {}
local overlay = WarlockHudProcOverlay

local PA = "Interface\\AddOns\\ForeverAuras\\PowerAurasMedia\\Auras\\Aura"
-- Layers: art number, size, offset from the character, tint and alpha.
-- One texture per proc, drawn the way a WeakAuras texture aura draws it:
-- square at the art's own proportions, normal blending, full opacity and
-- no pulse. Stacking tinted copies in additive blend, squashing them and
-- pulsing made the earlier designs look muddy.
overlay.Designs = {
    -- Shadow Trance: runic arcs either side of the character, glowing purple.
    nightfall = { { art = 1, w = 300, h = 300, x = 0, y = 0, color = { 0.7, 0.3, 1, 1 },
        blend = "ADD", pulse = true } },
    -- Power Infusion: claw marks either side, gold, outside the other designs.
    powerinfusion = { { art = 7, w = 380, h = 380, x = 0, y = 0, color = { 1, 0.85, 0.35, 1 } } },
    -- Decimation: clean arcs either side of the character, red-orange; sized
    -- between the others so several procs can show at once.
    decimation = { { art = 6, w = 340, h = 340, x = 0, y = 0, color = { 1, 0.35, 0.1, 1 } } },
    -- Soul Harvest: vine arcs either side, green, inside the other designs.
    soulharvest = { { art = 5, w = 250, h = 250, x = 0, y = 0, color = { 0.45, 1, 0.35, 1 } } },
}

-- Each proc has its own scale on the Procs page (1 = the design's size).
local function Scale(key)
    local profile = WarlockHudAPI and WarlockHudAPI.GetProfile and WarlockHudAPI.GetProfile()
    local value = profile and profile.procArtScale and tonumber(profile.procArtScale[key])
    return math.max(0.5, math.min(2, value or 1))
end
overlay.Scale = Scale

-- Overlays sit at fixed offsets from the screen centre, so the Edit Mode
-- proc mover is only for the icon row.
function overlay.Active()
    local profile = WarlockHudAPI and WarlockHudAPI.GetProfile and WarlockHudAPI.GetProfile()
    return profile ~= nil and profile.procStyle ~= "icons"
end

-- Colour choices offered on the Procs page.
overlay.Colors = {
    { key = "purple", label = "Purple", rgb = { 0.7, 0.3, 1 } },
    { key = "redorange", label = "Red-orange", rgb = { 1, 0.35, 0.1 } },
    { key = "green", label = "Green", rgb = { 0.45, 1, 0.35 } },
    { key = "gold", label = "Gold", rgb = { 1, 0.85, 0.35 } },
    { key = "pink", label = "Pink", rgb = { 1, 0.5, 0.9 } },
    { key = "blue", label = "Blue", rgb = { 0.35, 0.65, 1 } },
    { key = "white", label = "White", rgb = { 1, 1, 1 } },
}
overlay.ArtCount = 145
overlay.ArtPath = PA

local function ColorByKey(key)
    for _, color in ipairs(overlay.Colors) do
        if color.key == key then return color end
    end
end
overlay.ColorByKey = ColorByKey

-- The design to draw: the default, with the player's picks from the Procs
-- page (graphic number and colour) applied to its main layer, and the
-- player's position offsets applied to every layer.
function overlay.Layers(key)
    local layers = overlay.Designs[key]
    if not layers then return nil end
    local profile = WarlockHudAPI and WarlockHudAPI.GetProfile and WarlockHudAPI.GetProfile()
    local art = profile and profile.procArt and tonumber(profile.procArt[key])
    local colorKey = profile and profile.procArtColor and profile.procArtColor[key]
    local offsetX = profile and profile.procArtX and tonumber(profile.procArtX[key]) or 0
    local offsetY = profile and profile.procArtY and tonumber(profile.procArtY[key]) or 0
    if not art and not colorKey and offsetX == 0 and offsetY == 0 then return layers end
    local result = {}
    for index, layer in ipairs(layers) do
        local copy = {}
        for field, value in pairs(layer) do copy[field] = value end
        copy.x = (layer.x or 0) + offsetX
        copy.y = (layer.y or 0) + offsetY
        if index == 1 then
            if art and art >= 1 and art <= overlay.ArtCount then copy.art = math.floor(art) end
            local color = ColorByKey(colorKey)
            if color then
                copy.color = { color.rgb[1], color.rgb[2], color.rgb[3], 1 }
            end
        end
        result[index] = copy
    end
    return result
end

local function ProcIcon(key)
    for _, proc in ipairs(WarlockHudPlayerEffects and WarlockHudPlayerEffects.Procs or {}) do
        if proc.key == key then
            return C_Spell.GetSpellTexture(proc.ids[1]) or C_Spell.GetSpellTexture(proc.name)
        end
    end
end

-- Visual timer: the art drains away from the top as the proc runs out. A
-- vertical status bar, filling downward, covers the design; a mask shows
-- the art only below the fill. On a native proc button the engine drives
-- the bar (SetDurationBar works in combat, like the DoT refresh pulse);
-- previews set its value themselves.
local function AddDrain(frame, layers, scale, textures)
    if #textures == 0 or not frame.CreateMaskTexture then return end
    local first = layers[1]
    local box = 0
    for _, layer in ipairs(layers) do box = math.max(box, layer.w, layer.h) end
    box = box * scale
    local bar = CreateFrame("StatusBar", nil, frame)
    bar:SetSize(box, box)
    bar:SetPoint("CENTER", frame, "CENTER", first.x * scale, first.y * scale)
    bar:SetOrientation("VERTICAL")
    bar:SetReverseFill(true)
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    bar:SetStatusBarColor(1, 1, 1, 0)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    local fill = bar:GetStatusBarTexture()
    if not fill then bar:Hide() return end
    local mask = frame:CreateMaskTexture()
    mask:SetTexture("Interface\\AddOns\\Warlock_Hud\\Textures\\MaskWhite",
        "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetPoint("TOPLEFT", fill, "BOTTOMLEFT", -box, 0)
    mask:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", box, -box)
    for _, texture in ipairs(textures) do texture:AddMaskTexture(mask) end
    frame.drainBar = bar
end

-- Builds the design on `frame` (a native aura button or a preview frame),
-- centred on the character. Returns false for an unknown proc.
function overlay.Decorate(frame, key)
    local layers = overlay.Layers(key)
    if not layers then return false end
    local scale = Scale(key)
    frame:ClearAllPoints()
    frame:SetSize(1, 1)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    local loadedAny = false
    local textures = {}
    for _, layer in ipairs(layers) do
        local texture = frame:CreateTexture(nil, "ARTWORK")
        local ok = texture:SetTexture(PA .. layer.art)
        if ok ~= false and texture:GetTexture() then
            loadedAny = true
            texture:SetBlendMode(layer.blend or "BLEND")
            if layer.pulse then frame.wantsPulse = true end
            local c = layer.color
            texture:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
            texture:SetSize(layer.w * scale, layer.h * scale)
            texture:SetPoint("CENTER", frame, "CENTER", layer.x * scale, layer.y * scale)
            textures[#textures + 1] = texture
        else
            texture:Hide()
        end
    end
    if frame.wantsPulse then
        -- A soft glow pulse for designs marked as glowing.
        local group = frame:CreateAnimationGroup()
        group:SetLooping("BOUNCE")
        local fade = group:CreateAnimation("Alpha")
        fade:SetFromAlpha(0.55)
        fade:SetToAlpha(1)
        fade:SetDuration(0.7)
        group:Play()
    end
    local profile = WarlockHudAPI and WarlockHudAPI.GetProfile and WarlockHudAPI.GetProfile()
    if loadedAny and not (profile and profile.procArtTimer == false) then
        AddDrain(frame, layers, scale, textures)
    end
    if not loadedAny then
        -- ForeverAuras missing: show the proc's icon where the design would be.
        local first = layers[1]
        local icon = frame:CreateTexture(nil, "ARTWORK")
        icon:SetTexture(ProcIcon(key) or "Interface\\Icons\\INV_Misc_QuestionMark")
        icon:SetSize(64 * scale, 64 * scale)
        icon:SetPoint("CENTER", frame, "CENTER", first.x * scale, first.y * scale)
        frame.usedFallback = true
    end
    return true
end

-- initializeFrame for a native proc aura slot.
function overlay.Init(button, key)
    button:EnableMouse(false)
    -- The native button expects an icon texture; keep it invisible.
    local icon = button:CreateTexture(nil, "BACKGROUND")
    icon:SetSize(1, 1)
    icon:SetPoint("CENTER", button, "CENTER")
    icon:SetAlpha(0)
    if button.SetIcon then button:SetIcon(icon) end
    overlay.Decorate(button, key)
    if button.drainBar and button.SetDurationBar
        and not pcall(button.SetDurationBar, button, button.drainBar) then
        button.drainBar:SetValue(0)
    end
    -- Time left, written by the engine (works in combat), at the top centre
    -- of the design.
    local layers = overlay.Layers(key)
    local layer = layers and layers[1]
    if layer and button.SetDurationText then
        local scale = Scale(key)
        local text = button:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        local font, size = text:GetFont()
        if font then text:SetFont(font, math.max(14, math.floor(18 * scale)), "OUTLINE") end
        text:SetTextColor(1, 1, 1, 1)
        text:SetPoint("TOP", button, "CENTER", layer.x * scale,
            (layer.y + layer.h / 2 - layer.h * 0.12) * scale)
        pcall(button.SetDurationText, button, text)
    end
end
