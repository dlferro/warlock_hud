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
overlay.Designs = {
    -- Shadow Trance: a purple petal ring with scythe arcs over the character.
    nightfall = {
        { art = 11, w = 200, h = 200, x = 0, y = 70, color = { 0.75, 0.3, 1, 0.95 } },
        { art = 24, w = 270, h = 210, x = 0, y = 85, color = { 0.95, 0.8, 1, 0.8 } },
    },
    -- Power Infusion: a pink swirl at the centre.
    powerinfusion = {
        { art = 95, w = 110, h = 110, x = 0, y = 0, color = { 1, 0.45, 0.9, 0.85 } },
    },
    -- Decimation: a bronze-red ornate ring below the character.
    decimation = {
        { art = 23, w = 270, h = 150, x = 0, y = -95, color = { 1, 0.35, 0.12, 0.95 } },
        { art = 64, w = 250, h = 125, x = 0, y = -115, color = { 0.95, 0.65, 0.3, 0.8 } },
    },
    -- Soul Harvest: a spiky green burst beside the character.
    soulharvest = {
        { art = 103, w = 150, h = 150, x = 175, y = 15, color = { 0.4, 1, 0.3, 0.95 } },
        { art = 22, w = 130, h = 130, x = 175, y = 15, color = { 0.7, 1, 0.6, 0.8 } },
    },
}

local function Scale()
    local profile = WarlockHudAPI and WarlockHudAPI.GetProfile and WarlockHudAPI.GetProfile()
    return profile and tonumber(profile.procOverlayScale) or 1
end

local function ProcIcon(key)
    for _, proc in ipairs(WarlockHudPlayerEffects and WarlockHudPlayerEffects.Procs or {}) do
        if proc.key == key then
            return C_Spell.GetSpellTexture(proc.ids[1]) or C_Spell.GetSpellTexture(proc.name)
        end
    end
end

-- Builds the design on `frame` (a native aura button or a preview frame),
-- centred on the character. Returns false for an unknown proc.
function overlay.Decorate(frame, key)
    local layers = overlay.Designs[key]
    if not layers then return false end
    local scale = Scale()
    frame:ClearAllPoints()
    frame:SetSize(1, 1)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, -20 * scale)
    local loadedAny = false
    for _, layer in ipairs(layers) do
        local texture = frame:CreateTexture(nil, "ARTWORK")
        local ok = texture:SetTexture(PA .. layer.art)
        if ok ~= false and texture:GetTexture() then
            loadedAny = true
            texture:SetBlendMode("ADD")
            local c = layer.color
            texture:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
            texture:SetSize(layer.w * scale, layer.h * scale)
            texture:SetPoint("CENTER", frame, "CENTER", layer.x * scale, layer.y * scale)
        else
            texture:Hide()
        end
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
    -- Gentle pulse, like WeakAuras' glow animations.
    local group = frame:CreateAnimationGroup()
    group:SetLooping("BOUNCE")
    local fade = group:CreateAnimation("Alpha")
    fade:SetFromAlpha(0.6)
    fade:SetToAlpha(1)
    fade:SetDuration(0.8)
    group:Play()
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
end
