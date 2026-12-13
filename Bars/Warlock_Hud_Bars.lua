-- Mana bar of the HUD block: a thin mana bar with its value on the top edge
-- above Target DoTs. It is parented to the Target DoTs row, so it moves,
-- scales and hides with the HUD. The cast bar is its own piece
-- (CastBar/Warlock_Hud_CastBar.lua).
--
-- Forever hides the player's health and mana in combat (secret values).
-- StatusBar:SetValue, SetMinMaxValues and FontString:SetText accept secret
-- values, so the mana bar hands them over without doing any arithmetic.
WarlockHudBars = {}
local bars = WarlockHudBars

local MANA_GAP = 0   -- mana bar to Target DoTs (default; profile.manaBarGap)

bars.DefaultManaColor = "2a6fd6"

local mana

local function Profile()
    return WarlockHudAPI and WarlockHudAPI.GetProfile and WarlockHudAPI.GetProfile()
end

---------------------------------------------------------------------------
-- Textures and colours
---------------------------------------------------------------------------

-- Bar textures, like EllesmereUI's picker: a few Blizzard textures, then
-- EllesmereUI's own set when that addon is loaded, then every statusbar
-- texture registered with LibSharedMedia by other addons. Saved keys:
-- "blizz:<name>", "eui:<name>", "sm:<name>".
local BLIZZARD_TEXTURES = {
    { key = "blizz:flat", label = "Flat", path = "Interface\\Buttons\\WHITE8X8" },
    { key = "blizz:default", label = "Blizzard", path = "Interface\\TargetingFrame\\UI-StatusBar" },
    { key = "blizz:raid", label = "Blizzard Raid", path = "Interface\\RaidFrame\\Raid-Bar-Hp-Fill" },
    { key = "blizz:skills", label = "Blizzard Skills",
        path = "Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar" },
}
local EUI_MEDIA = "Interface\\AddOns\\EllesmereUI\\media\\textures\\"

local function AddonLoaded(name)
    if C_AddOns and C_AddOns.IsAddOnLoaded then
        local ok, loaded = pcall(C_AddOns.IsAddOnLoaded, name)
        return ok and loaded and true or false
    end
    return IsAddOnLoaded and IsAddOnLoaded(name) and true or false
end

local function SharedMedia()
    return LibStub and LibStub("LibSharedMedia-3.0", true)
end

-- Ordered list of { key, label, path } for the settings menus.
function bars.Textures()
    local list = {}
    for _, entry in ipairs(BLIZZARD_TEXTURES) do list[#list + 1] = entry end
    local eui = EllesmereUI
    if type(eui) == "table" and AddonLoaded("EllesmereUI")
        and type(eui.BAR_TEXTURE_ORDER) == "table"
        and type(eui.BAR_TEXTURE_FILES) == "table" then
        for _, name in ipairs(eui.BAR_TEXTURE_ORDER) do
            local file = eui.BAR_TEXTURE_FILES[name]
            if type(file) == "string" then
                local label = type(eui.BAR_TEXTURE_NAMES) == "table"
                    and eui.BAR_TEXTURE_NAMES[name] or name
                list[#list + 1] = { key = "eui:" .. name, label = "Ellesmere: " .. tostring(label),
                    path = EUI_MEDIA .. file }
            end
        end
    end
    local lsm = SharedMedia()
    if lsm then
        local ok, names = pcall(lsm.List, lsm, "statusbar")
        if ok and type(names) == "table" then
            for _, name in ipairs(names) do
                local fetched, path = pcall(lsm.Fetch, lsm, "statusbar", name, true)
                if fetched and path then
                    list[#list + 1] = { key = "sm:" .. name, label = name, path = path }
                end
            end
        end
    end
    return list
end

-- The default texture: EllesmereUI's "Melli" when that addon is loaded
-- (the look of Daniel's reference screenshot), otherwise Flat.
local function DefaultTextureKey()
    if AddonLoaded("EllesmereUI") then return "eui:melli" end
    return "blizz:flat"
end

function bars.TexturePath(key)
    key = key or DefaultTextureKey()
    for _, entry in ipairs(BLIZZARD_TEXTURES) do
        if entry.key == key then return entry.path end
    end
    local euiName = type(key) == "string" and key:match("^eui:(.+)")
    if euiName then
        local files = type(EllesmereUI) == "table" and EllesmereUI.BAR_TEXTURE_FILES
        local file = type(files) == "table" and files[euiName]
        if file and AddonLoaded("EllesmereUI") then return EUI_MEDIA .. file end
    end
    local smName = type(key) == "string" and key:match("^sm:(.+)")
    local lsm = smName and SharedMedia()
    if lsm then
        local ok, path = pcall(lsm.Fetch, lsm, "statusbar", smName, true)
        if ok and path then return path end
    end
    return BLIZZARD_TEXTURES[1].path
end

function bars.TextureLabel(key)
    key = key or DefaultTextureKey()
    for _, entry in ipairs(bars.Textures()) do
        if entry.key == key then return entry.label end
    end
    return "Flat"
end

-- "rrggbb" -> r, g, b (0-1); bad input gives the fallback colour.
function bars.ParseColor(hex, fallback)
    if type(hex) ~= "string" or not hex:match("^%x%x%x%x%x%x$") then hex = fallback end
    return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255,
        tonumber(hex:sub(5, 6), 16) / 255
end

function bars.FormatColor(r, g, b)
    local function Byte(value)
        return math.max(0, math.min(255, math.floor((value or 0) * 255 + 0.5)))
    end
    return string.format("%02x%02x%02x", Byte(r), Byte(g), Byte(b))
end

local function SetFontSize(fontString, size, faceKey)
    local profile = Profile()
    local path = WarlockHudFonts and WarlockHudFonts.Path(profile, faceKey)
        or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
    local ok, applied = pcall(fontString.SetFont, fontString, path, size, "OUTLINE")
    if not ok or applied == false then
        fontString:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, "OUTLINE")
    end
end

-- A 1 px black frame with a dark background and a status bar inside it.
local function MakeBar(parentFrame)
    local frame = parentFrame or CreateFrame("Frame", nil, UIParent)
    frame:Hide()
    local edge = frame:CreateTexture(nil, "BACKGROUND")
    edge:SetAllPoints(frame)
    edge:SetColorTexture(0, 0, 0, 1)
    local bar = CreateFrame("StatusBar", nil, frame)
    bar:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
    bar:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
    bar:SetStatusBarTexture(BLIZZARD_TEXTURES[1].path)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    local back = bar:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints(bar)
    back:SetColorTexture(0.05, 0.05, 0.07, 0.85)
    local overlay = CreateFrame("Frame", nil, frame)
    overlay:SetAllPoints(frame)
    overlay:SetFrameLevel(bar:GetFrameLevel() + 2)
    frame.bar, frame.overlay, frame.back, frame.edge = bar, overlay, back, edge
    return frame
end

local function StyleBar(frame, textureKey, hex, fallback)
    frame.bar:SetStatusBarTexture(bars.TexturePath(textureKey))
    local r, g, b = bars.ParseColor(hex, fallback)
    frame.bar:SetStatusBarColor(r, g, b, 1)
    frame.color = { r, g, b }
end

---------------------------------------------------------------------------
-- Mana bar
---------------------------------------------------------------------------
local function ManaPowerType()
    return Enum and Enum.PowerType and Enum.PowerType.Mana or 0
end

local function UpdateMana()
    if not mana or not mana:IsShown() then return end
    local power = ManaPowerType()
    local okMax, maximum = pcall(UnitPowerMax, "player", power)
    local okValue, value = pcall(UnitPower, "player", power)
    if okMax and maximum ~= nil then
        pcall(mana.bar.SetMinMaxValues, mana.bar, 0, maximum)
    end
    if okValue and value ~= nil then
        pcall(mana.bar.SetValue, mana.bar, value)
    end
    local profile = Profile()
    if profile and profile.manaBarText == false then
        mana.text:SetText("")
    elseif okValue and value ~= nil then
        if not pcall(mana.text.SetText, mana.text, value) then mana.text:SetText("") end
    else
        mana.text:SetText("")
    end
end

local function BuildMana()
    if mana then return mana end
    mana = MakeBar()
    mana.text = mana.overlay:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    -- The value sits on the bar's top edge, as in the reference layout.
    mana.text:SetPoint("CENTER", mana, "TOP", 0, -1)
    mana.text:SetJustifyH("CENTER")
    mana:RegisterUnitEvent("UNIT_POWER_FREQUENT", "player")
    mana:RegisterUnitEvent("UNIT_MAXPOWER", "player")
    mana:RegisterUnitEvent("UNIT_DISPLAYPOWER", "player")
    mana:RegisterEvent("PLAYER_ENTERING_WORLD")
    mana:SetScript("OnEvent", UpdateMana)
    mana:SetScript("OnShow", UpdateMana)
    return mana
end

---------------------------------------------------------------------------
-- Placement
---------------------------------------------------------------------------

-- Is the Utility row attached under Target DoTs as one block?
function bars.Linked(profile)
    return type(profile) ~= "table" or profile.hudBlockLinked ~= false
end

-- Called at the end of every HUD build, with the new row anchors.
function bars.Attach()
    local profile = Profile()
    -- A HUD build (profile switch, reset) also restyles the cast bar.
    if WarlockHudCastBar and WarlockHudCastBar.Apply then pcall(WarlockHudCastBar.Apply) end
    local anchors = WarlockHudAPI and WarlockHudAPI.GetDemoAnchors
        and WarlockHudAPI.GetDemoAnchors()
    local row = anchors and anchors.main
    if not profile or not row then
        bars.Detach()
        return
    end
    local width = math.max(40, anchors.mainWidth or row:GetWidth() or 0)
    local manaGap = profile.manaBarGap or MANA_GAP

    if profile.manaBarEnabled ~= false then
        BuildMana()
        StyleBar(mana, profile.manaBarTexture, profile.manaBarColor, bars.DefaultManaColor)
        -- Show borders off: no black edge (the bar keeps its size and inset).
        mana.edge:SetShown(profile.showBorders ~= false)
        mana:SetParent(row)
        mana:SetFrameLevel(row:GetFrameLevel() + 2)
        mana:ClearAllPoints()
        mana:SetPoint("BOTTOM", row, "TOP", 0, manaGap)
        mana:SetSize(width, profile.manaBarHeight or 9)
        SetFontSize(mana.text, profile.manaBarFontSize
            or math.max(9, math.min(16, (profile.manaBarHeight or 9) + 3)), "manaBarFontFace")
        bars.PlaceText(mana.text, mana, profile.manaBarTextPos or "top",
            profile.manaBarTextX, profile.manaBarTextY)
        mana:Show()
        UpdateMana()
    elseif mana then
        mana:Hide()
    end
end

function bars.Detach()
    if mana then mana:Hide() end
end

-- The mana bar frame (or nil), for TapWise to draw on.
function bars.ManaFrame() return mana end

-- Space the mana bar takes above the row, for anchoring things above it.
function bars.TopInset(profile)
    if type(profile) ~= "table" or profile.manaBarEnabled == false then return 0 end
    return (profile.manaBarHeight or 9) + (profile.manaBarGap or MANA_GAP)
end

-- Puts a bar's text at "left", "center", "right" or "top" (centred on the
-- bar's top edge), nudged by x / y.
function bars.PlaceText(fontString, frame, side, x, y)
    x, y = x or 0, y or 0
    fontString:ClearAllPoints()
    if side == "left" then
        fontString:SetPoint("LEFT", frame, "LEFT", 5 + x, y)
        fontString:SetJustifyH("LEFT")
    elseif side == "right" then
        fontString:SetPoint("RIGHT", frame, "RIGHT", -5 + x, y)
        fontString:SetJustifyH("RIGHT")
    elseif side == "top" then
        fontString:SetPoint("CENTER", frame, "TOP", x, -1 + y)
        fontString:SetJustifyH("CENTER")
    else
        fontString:SetPoint("CENTER", frame, "CENTER", x, y)
        fontString:SetJustifyH("CENTER")
    end
end

-- The reference layout's proportions, from the Target DoT icon width:
-- DoT icons 3:4 tall and a thin mana bar. Utility icons stay small and square (24 px), as Daniel asked.
function bars.ApplyReferenceLayout(profile)
    local width = profile.mainSize or 48
    profile.mainHeight = math.floor(width * 0.75 + 0.5)
    profile.cooldownSize = 24
    profile.cooldownHeight = 24
    profile.manaBarHeight = math.max(6, math.min(30, math.floor(width * 0.28 + 0.5)))
    profile.hudBlockLinked = true
end
