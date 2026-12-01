-- Proc overlays: WeakAuras-style art around the character instead of proc
-- icons, like Blizzard's spell activation overlays. The native aura slot
-- still decides when a proc shows (it works in combat); this file only
-- dresses that native button as large overlay art near the screen centre.
WarlockHudProcOverlay = {}
local overlay = WarlockHudProcOverlay

local ART = "Interface\\SpellActivationOverlay\\"
-- One design per proc. place: "sides" (mirrored left and right), "top" or
-- "bottom". Colours tint the art; offsets are from the screen centre.
overlay.Designs = {
    nightfall = { texture = ART .. "Nightfall", place = "sides", offset = 150,
        width = 128, height = 256, color = { 0.75, 0.45, 1 } },
    decimation = { texture = ART .. "Backlash", place = "top", offset = 150,
        width = 256, height = 128, color = { 1, 0.45, 0.15 } },
    powerinfusion = { texture = ART .. "Generic_Arc_1", place = "sides", offset = 215,
        width = 128, height = 256, color = { 1, 0.95, 0.6 } },
    soulharvest = { texture = ART .. "Generic_Top_01", place = "bottom", offset = 150,
        width = 256, height = 128, color = { 0.55, 1, 0.55 } },
}

local function Scale()
    local profile = WarlockHudAPI and WarlockHudAPI.GetProfile and WarlockHudAPI.GetProfile()
    return profile and tonumber(profile.procOverlayScale) or 1
end

local function Art(frame, design, flipX, flipY, rotate)
    local texture = frame:CreateTexture(nil, "ARTWORK")
    texture:SetTexture(design.texture)
    texture:SetBlendMode("ADD")
    texture:SetVertexColor(design.color[1], design.color[2], design.color[3], 1)
    texture:SetTexCoord(flipX and 1 or 0, flipX and 0 or 1, flipY and 1 or 0, flipY and 0 or 1)
    if rotate and texture.SetRotation then texture:SetRotation(rotate) end
    return texture
end

-- Builds the design on `frame` (a native aura button or a preview frame),
-- placed around the screen centre. Returns false for an unknown proc.
function overlay.Decorate(frame, key)
    local design = overlay.Designs[key]
    if not design then return false end
    local scale = Scale()
    local width, height = design.width * scale, design.height * scale
    local offset = design.offset * scale
    frame:ClearAllPoints()
    if design.place == "sides" then
        frame:SetSize(offset * 2 + width, height)
        frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        local left = Art(frame, design, false, false)
        left:SetSize(width, height)
        left:SetPoint("CENTER", frame, "CENTER", -offset, 0)
        local right = Art(frame, design, true, false)
        right:SetSize(width, height)
        right:SetPoint("CENTER", frame, "CENTER", offset, 0)
    else
        local up = design.place == "top"
        frame:SetSize(width, height)
        frame:SetPoint("CENTER", UIParent, "CENTER", 0, up and offset or -offset)
        local art = Art(frame, design, false, not up)
        art:SetAllPoints(frame)
    end
    -- Gentle pulse, like Blizzard's overlays.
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
