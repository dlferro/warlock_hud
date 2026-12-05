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

-- Where each graphic's visible pixels start and end, as fractions of the
-- texture height from the top. Measured from ForeverAuras' Aura1-145 TGA
-- files (rows with alpha above 20/255). The drain timer spans only this
-- band, so the art empties exactly when the proc ends rather than early
-- for graphics with empty space below them.
overlay.ArtBounds = {
    [1] = { 0.066, 0.867 }, [2] = { 0.098, 0.836 }, [3] = { 0.094, 0.898 }, [4] = { 0.145, 0.84 }, [5] = { 0.168, 0.805 }, [6] = { 0.07, 0.914 },
    [7] = { 0.066, 0.398 }, [8] = { 0, 0.984 }, [9] = { 0.242, 0.781 }, [10] = { 0.219, 0.898 }, [11] = { 0.16, 0.832 }, [12] = { 0.031, 0.938 },
    [13] = { 0.07, 0.977 }, [14] = { 0.156, 0.867 }, [15] = { 0.031, 1 }, [16] = { 0.063, 0.719 }, [17] = { 0.133, 0.617 }, [18] = { 0.105, 0.902 },
    [19] = { 0.063, 0.938 }, [20] = { 0.352, 0.633 }, [21] = { 0.125, 0.906 }, [22] = { 0.18, 0.773 }, [23] = { 0.332, 0.957 }, [24] = { 0.105, 0.922 },
    [25] = { 0.055, 0.938 }, [26] = { 0.086, 0.945 }, [27] = { 0.063, 0.938 }, [28] = { 0.059, 0.957 }, [29] = { 0.07, 0.969 }, [30] = { 0.039, 0.984 },
    [31] = { 0.375, 0.629 }, [32] = { 0.297, 1 }, [33] = { 0.051, 0.344 }, [34] = { 0.016, 0.984 }, [35] = { 0, 1 }, [36] = { 0.289, 0.695 },
    [37] = { 0.352, 0.656 }, [38] = { 0.352, 0.656 }, [39] = { 0.391, 0.641 }, [40] = { 0.352, 0.656 }, [41] = { 0.398, 0.641 }, [42] = { 0.367, 0.641 },
    [43] = { 0.367, 0.641 }, [44] = { 0.336, 0.641 }, [45] = { 0.109, 0.867 }, [46] = { 0.086, 0.367 }, [47] = { 0.398, 0.969 }, [48] = { 0.039, 0.938 },
    [49] = { 0.004, 0.988 }, [50] = { 0, 1 }, [51] = { 0.07, 0.93 }, [52] = { 0.023, 0.969 }, [53] = { 0.008, 1 }, [54] = { 0.109, 0.898 },
    [55] = { 0.043, 0.945 }, [56] = { 0.031, 0.965 }, [57] = { 0.035, 1 }, [58] = { 0, 1 }, [59] = { 0.129, 0.871 }, [60] = { 0.129, 0.871 },
    [61] = { 0.348, 0.648 }, [62] = { 0.352, 0.652 }, [63] = { 0.402, 0.848 }, [64] = { 0.402, 0.848 }, [65] = { 0.609, 0.777 }, [66] = { 0.746, 0.805 },
    [67] = { 0.609, 0.777 }, [68] = { 0.008, 0.992 }, [69] = { 0.406, 0.602 }, [70] = { 0.414, 0.734 }, [71] = { 0, 0.957 }, [72] = { 0.176, 0.824 },
    [73] = { 0.125, 0.875 }, [74] = { 0.109, 0.891 }, [75] = { 0.367, 0.641 }, [76] = { 0.055, 0.93 }, [77] = { 0.156, 0.945 }, [78] = { 0.133, 0.867 },
    [79] = { 0.156, 0.875 }, [80] = { 0.031, 0.777 }, [81] = { 0.031, 0.961 }, [82] = { 0.559, 0.965 }, [83] = { 0.145, 0.684 }, [84] = { 0.031, 0.773 },
    [85] = { 0.117, 0.914 }, [86] = { 0.016, 0.906 }, [87] = { 0.047, 0.938 }, [88] = { 0.02, 0.965 }, [89] = { 0.141, 0.602 }, [90] = { 0.645, 0.949 },
    [91] = { 0.66, 0.949 }, [92] = { 0.16, 0.629 }, [93] = { 0.051, 0.176 }, [94] = { 0.047, 0.984 }, [95] = { 0.016, 0.984 }, [96] = { 0.281, 0.648 },
    [97] = { 0.047, 0.969 }, [98] = { 0.039, 0.922 }, [99] = { 0.078, 0.945 }, [100] = { 0.078, 1 }, [101] = { 0.039, 0.969 }, [102] = { 0.016, 0.984 },
    [103] = { 0.008, 0.93 }, [104] = { 0.25, 0.484 }, [105] = { 0.016, 0.984 }, [106] = { 0.016, 0.352 }, [107] = { 0.016, 0.352 }, [108] = { 0.336, 0.906 },
    [109] = { 0.32, 0.984 }, [110] = { 0.07, 0.969 }, [111] = { 0.094, 0.898 }, [112] = { 0.039, 0.953 }, [113] = { 0.008, 1 }, [114] = { 0.047, 0.969 },
    [115] = { 0.047, 0.953 }, [116] = { 0, 1 }, [117] = { 0.008, 0.992 }, [118] = { 0.063, 0.93 }, [119] = { 0.039, 0.984 }, [120] = { 0.281, 0.82 },
    [121] = { 0.25, 0.484 }, [122] = { 0.422, 0.703 }, [123] = { 0.609, 0.875 }, [124] = { 0.055, 0.969 }, [125] = { 0.133, 0.93 }, [126] = { 0.016, 0.508 },
    [127] = { 0.508, 0.984 }, [128] = { 0.125, 0.914 }, [129] = { 0.016, 0.992 }, [130] = { 0, 1 }, [131] = { 0.195, 0.793 }, [132] = { 0.047, 0.977 },
    [133] = { 0.016, 0.977 }, [134] = { 0.016, 0.977 }, [135] = { 0.016, 0.977 }, [136] = { 0.016, 0.977 }, [137] = { 0.016, 0.977 }, [138] = { 0.016, 0.988 },
    [139] = { 0.016, 0.969 }, [140] = { 0.008, 0.984 }, [141] = { 0.047, 0.938 }, [142] = { 0.016, 0.977 }, [143] = { 0.09, 0.988 }, [144] = { 0.121, 0.945 },
    [145] = { 0.039, 0.867 },
}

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
    local bounds = overlay.ArtBounds[first.art] or { 0, 1 }
    local height = first.h * scale
    local bar = CreateFrame("StatusBar", nil, frame)
    bar:SetSize(box, math.max(1, (bounds[2] - bounds[1]) * height))
    bar:SetPoint("TOP", frame, "CENTER", first.x * scale,
        first.y * scale + height / 2 - bounds[1] * height)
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
