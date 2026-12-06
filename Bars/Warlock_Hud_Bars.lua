-- Mana bar and cast bar of the HUD block: a thin mana bar with its value on
-- the top edge above Target DoTs, and a cast bar (icon, spell name,
-- elapsed / total, latency) under the Utility row. Both are parented to the
-- Target DoTs row, so they move, scale and hide with the HUD.
--
-- Forever hides the player's health and mana in combat (secret values).
-- StatusBar:SetValue, SetMinMaxValues and FontString:SetText accept secret
-- values, so the mana bar hands them over without doing any arithmetic.
WarlockHudBars = {}
local bars = WarlockHudBars

local FAIL_COLOR = { 0.85, 0.15, 0.1 }
local MANA_GAP = 0   -- mana bar to Target DoTs (default; profile.manaBarGap)
local CAST_GAP = 8   -- lowest row to cast bar (default; profile.castBarGap)

bars.DefaultManaColor = "2a6fd6"
bars.DefaultCastColor = "a3a3ad"

local mana, cast

local function Profile()
    return WarlockHudAPI and WarlockHudAPI.GetProfile and WarlockHudAPI.GetProfile()
end

local function IsSecret(value)
    return issecretvalue ~= nil and issecretvalue(value) == true
end

local function Plain(value)
    return type(value) == "number" and not IsSecret(value)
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
    frame.bar, frame.overlay, frame.back = bar, overlay, back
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
-- Cast bar
---------------------------------------------------------------------------
local function Latency()
    if not GetNetStats then return nil end
    local ok, _, _, home, world = pcall(GetNetStats)
    if not ok then return nil end
    return Plain(world) and world > 0 and world or (Plain(home) and home or nil)
end

local function ShowLatency(total)
    local profile = Profile()
    local latency = Latency()
    if not latency or not Plain(total) or total <= 0
        or (profile and profile.castBarLatency == false) then
        cast.lag:Hide()
        cast.lagText:SetText("")
        cast.latencySuffix = ""
        return
    end
    local width = cast.bar:GetWidth() or 0
    local share = math.min(1, latency / 1000 / total)
    cast.lag:ClearAllPoints()
    if cast.channel then
        cast.lag:SetPoint("TOPLEFT", cast.bar, "TOPLEFT")
        cast.lag:SetPoint("BOTTOMLEFT", cast.bar, "BOTTOMLEFT")
    else
        cast.lag:SetPoint("TOPRIGHT", cast.bar, "TOPRIGHT")
        cast.lag:SetPoint("BOTTOMRIGHT", cast.bar, "BOTTOMRIGHT")
    end
    cast.lag:SetWidth(math.max(1, width * share))
    cast.lag:Show()
    -- As on EllesmereUI: the latency in brackets after the cast time.
    cast.lagText:SetText("")
    cast.latencySuffix = (profile and profile.castBarLatencyText == false) and ""
        or string.format(" (%dms)", latency)
end

---------------------------------------------------------------------------
-- Channel ticks, as on EllesmereUI's cast bar: a thin mark at each damage
-- tick and a wider gold mark at the last tick before the end, the last
-- point where you can recast without losing a tick. Tick counts are per
-- cast, so haste only shortens the spacing.
---------------------------------------------------------------------------
local CHANNEL_TICKS = {}
for _, entry in ipairs({
    { "Drain Life", 5, { 689, 699, 709, 7651, 11699, 11700 } },
    { "Drain Mana", 5, { 5138, 6226, 11703, 11704 } },
    { "Drain Soul", 5, { 1120, 8288, 8289, 11675 } },
    { "Health Funnel", 10, { 755, 3698, 3699, 3700, 11693, 11694, 11695 } },
    { "Hellfire", 15, { 1949, 11683, 11684 } },
    { "Rain of Fire", 4, { 5740, 6219, 11677, 11678, 27212 } },
    { "Wrack", 5, { 1316697 } },
}) do
    CHANNEL_TICKS[entry[1]] = entry[2]
    for _, id in ipairs(entry[3]) do CHANNEL_TICKS[id] = entry[2] end
end
bars.ChannelTicks = CHANNEL_TICKS
local MAX_TICKS = 15

local function TickCount(spellID, name)
    if Plain(spellID) and CHANNEL_TICKS[spellID] then return CHANNEL_TICKS[spellID] end
    if Plain(name) and type(name) == "string" then return CHANNEL_TICKS[name] end
end

local function HideTicks()
    if not cast or not cast.ticks then return end
    for _, tick in ipairs(cast.ticks) do tick:Hide() end
end

-- Marks on a channel bar that empties from right to left: the tick after
-- a share f of the channel sits at (1 - f) of the bar's width.
local function ShowTicks(count)
    HideTicks()
    local profile = Profile()
    if not count or count < 2 or (profile and profile.castBarTicks == false) then return end
    local width = cast.bar:GetWidth()
    if not Plain(width) or type(width) ~= "number" or width < 10 then return end
    local r, g, b = bars.ParseColor(profile and profile.castBarTickColor, "ffffff")
    local lastGold = not profile or profile.castBarLastTick ~= false
    for index = 1, math.min(count - 1, MAX_TICKS) do
        local tick = cast.ticks[index]
        local last = index == count - 1 and lastGold
        tick:SetWidth(last and 3 or 2)
        if last then tick:SetColorTexture(1, 0.82, 0.2, 1) else tick:SetColorTexture(r, g, b, 0.85) end
        tick:ClearAllPoints()
        local x = width * (1 - index / count)
        tick:SetPoint("TOP", cast.bar, "TOPLEFT", x, 0)
        tick:SetPoint("BOTTOM", cast.bar, "BOTTOMLEFT", x, 0)
        tick:Show()
    end
end

local function CastInfo()
    local name, texture, startMS, endMS, channel
    if UnitCastingInfo then
        local ok, n, _, t, s, e = pcall(UnitCastingInfo, "player")
        if ok and n ~= nil then name, texture, startMS, endMS = n, t, s, e end
    end
    local spellID
    if name == nil and UnitChannelInfo then
        local ok, n, _, t, s, e, _, _, id = pcall(UnitChannelInfo, "player")
        if ok and n ~= nil then
            name, texture, startMS, endMS, channel, spellID = n, t, s, e, true, id
        end
    end
    return name, texture, startMS, endMS, channel, spellID
end

local function StopCast()
    HideTicks()
    cast.active = nil
    cast:SetScript("OnUpdate", nil)
    cast:Hide()
end

local function CastOnUpdate(self)
    if not self.active then return end
    local now = GetTime()
    local total = self.finish - self.start
    if total <= 0 then return end
    local elapsed = math.min(total, math.max(0, now - self.start))
    local left = total - elapsed
    local shown = self.channel and left or elapsed
    self.bar:SetValue(shown / total)
    local suffix = self.latencySuffix or ""
    if self.totalTime then
        self.time:SetText(string.format("%.1f / %.1f", shown, total) .. suffix)
    else
        self.time:SetText(string.format("%.1f", left) .. suffix)
    end
    if now > self.finish + 0.5 then StopCast() end
end

local function SetName(name)
    if not pcall(cast.name.SetText, cast.name, name) then cast.name:SetText("") end
end

local function SetIcon(texture)
    if texture == nil or not pcall(cast.icon.SetTexture, cast.icon, texture) then
        cast.icon:SetTexture(136243) -- Interface\Icons\Trade_Engineering
    end
end

local function RestoreCastColor()
    local color = cast.color or { 0.64, 0.64, 0.68 }
    local profile = Profile()
    if cast.channel and profile and profile.castBarChannelColor then
        local r, g, b = bars.ParseColor(profile.castBarChannelColor, bars.DefaultCastColor)
        color = { r, g, b }
    end
    cast.bar:SetStatusBarColor(color[1], color[2], color[3], 1)
end

local function StartCast()
    local profile = Profile()
    if not cast or not cast.attached or (profile and profile.castBarEnabled == false) then
        if cast then StopCast() end
        return
    end
    local name, texture, startMS, endMS, channel, spellID = CastInfo()
    if name == nil then
        StopCast()
        return
    end
    cast.channel = channel
    RestoreCastColor()
    cast.bar:SetMinMaxValues(0, 1)
    SetName(name)
    SetIcon(texture)
    cast:Show()
    if channel then
        ShowTicks(TickCount(spellID, name) or TickCount(cast.eventSpell))
    else
        HideTicks()
    end
    if Plain(startMS) and Plain(endMS) and endMS > startMS then
        cast.start, cast.finish = startMS / 1000, endMS / 1000
        cast.active = true
        ShowLatency(cast.finish - cast.start)
        cast:SetScript("OnUpdate", CastOnUpdate)
        CastOnUpdate(cast)
        return
    end
    -- Hidden timing: let the client drive the bar from a duration object
    -- when it offers one; otherwise show the name and icon only.
    cast.active = nil
    cast:SetScript("OnUpdate", nil)
    cast.time:SetText("")
    cast.lag:Hide()
    cast.lagText:SetText("")
    local getter = channel and UnitChannelDuration or UnitCastingDuration
    if getter and cast.bar.SetTimerDuration then
        local ok, duration = pcall(getter, "player")
        if ok and duration ~= nil then
            pcall(cast.bar.SetTimerDuration, cast.bar, duration)
        end
    end
end

local function FailCast(text)
    if not cast or not cast:IsShown() then return end
    cast.active = nil
    cast:SetScript("OnUpdate", nil)
    cast.bar:SetStatusBarColor(FAIL_COLOR[1], FAIL_COLOR[2], FAIL_COLOR[3], 1)
    cast.bar:SetMinMaxValues(0, 1)
    cast.bar:SetValue(1)
    cast.name:SetText(text)
    cast.time:SetText("")
    cast.lag:Hide()
    cast.lagText:SetText("")
    HideTicks()
    local token = {}
    cast.failToken = token
    C_Timer.After(0.6, function()
        if cast.failToken == token and not cast.active then
            -- A new cast may have started while the message showed.
            if CastInfo() ~= nil then StartCast() else StopCast() end
        end
    end)
end

local function CastOnEvent(_, event, _, _, spellID)
    if event == "UNIT_SPELLCAST_CHANNEL_START" then cast.eventSpell = spellID end
    if event == "UNIT_SPELLCAST_FAILED" or event == "UNIT_SPELLCAST_INTERRUPTED" then
        -- FAILED also fires for a key press during another cast; only show it
        -- when nothing is being cast any more.
        if CastInfo() == nil then
            FailCast(event == "UNIT_SPELLCAST_INTERRUPTED" and "Interrupted" or "Failed")
        end
        return
    end
    if event == "UNIT_SPELLCAST_STOP" or event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        if CastInfo() == nil then StopCast() end
        return
    end
    cast.failToken = nil
    StartCast()
end

-- The cast frame spans the block's full width: the square spell icon on the
-- left, then the bar.
local function BuildCast()
    if cast then return cast end
    cast = CreateFrame("Frame", nil, UIParent)
    cast:Hide()
    local iconFrame = CreateFrame("Frame", nil, cast)
    iconFrame:SetPoint("TOPLEFT", cast, "TOPLEFT")
    iconFrame:SetPoint("BOTTOMLEFT", cast, "BOTTOMLEFT")
    local iconEdge = iconFrame:CreateTexture(nil, "BACKGROUND")
    iconEdge:SetAllPoints(iconFrame)
    iconEdge:SetColorTexture(0, 0, 0, 1)
    local icon = iconFrame:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", iconFrame, "TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", iconFrame, "BOTTOMRIGHT", -1, 1)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local body = CreateFrame("Frame", nil, cast)
    body:SetPoint("TOPLEFT", iconFrame, "TOPRIGHT", 0, 0)
    body:SetPoint("BOTTOMRIGHT", cast, "BOTTOMRIGHT", 0, 0)
    MakeBar(body)
    body:Show()
    body.back:SetColorTexture(0.18, 0.18, 0.2, 0.9)
    cast.iconFrame, cast.icon, cast.body = iconFrame, icon, body
    cast.bar, cast.overlay = body.bar, body.overlay
    cast.lag = cast.bar:CreateTexture(nil, "OVERLAY")
    cast.lag:SetColorTexture(0.9, 0.12, 0.1, 0.65)
    cast.lag:Hide()
    cast.name = cast.overlay:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cast.name:SetPoint("LEFT", body, "LEFT", 5, 0)
    cast.name:SetJustifyH("LEFT")
    cast.name:SetWordWrap(false)
    cast.time = cast.overlay:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cast.time:SetPoint("RIGHT", body, "RIGHT", -5, 0)
    cast.time:SetJustifyH("RIGHT")
    cast.totalTime = true
    cast.lagText = cast.overlay:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cast.lagText:SetPoint("TOPRIGHT", body, "BOTTOMRIGHT", -2, -1)
    cast.lagText:SetTextColor(1, 0.25, 0.2)
    cast.ticks = {}
    for index = 1, MAX_TICKS do
        local tick = cast.overlay:CreateTexture(nil, "OVERLAY", nil, 1)
        tick:Hide()
        cast.ticks[index] = tick
    end
    -- The bar is hidden between casts; a separate frame keeps listening.
    local listener = CreateFrame("Frame")
    listener:SetScript("OnEvent", CastOnEvent)
    for _, event in ipairs({
        "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED",
        "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_DELAYED",
        "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_UPDATE",
        "UNIT_SPELLCAST_CHANNEL_STOP",
    }) do
        pcall(listener.RegisterUnitEvent, listener, event, "player")
    end
    return cast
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

    BuildCast()
    if profile.castBarEnabled ~= false then
        local height = profile.castBarHeight or 21
        -- Under the Utility row when it is part of the block and has icons,
        -- otherwise under Target DoTs.
        local below = row
        local utility = anchors.utility
        if bars.Linked(profile) and utility and (anchors.utilityWidth or 0) > 0 then
            below = utility
        end
        StyleBar(cast.body, profile.castBarTexture, profile.castBarColor, bars.DefaultCastColor)
        cast.color = cast.body.color
        cast:SetParent(row)
        cast:SetFrameLevel(row:GetFrameLevel() + 2)
        cast:ClearAllPoints()
        cast:SetPoint("TOP", below, "BOTTOM", 0, -(profile.castBarGap or CAST_GAP))
        if profile.castBarMatchWidth == false then
            width = profile.castBarWidth or 240
        end
        cast:SetSize(width, height)
        -- Spell icon on the left, or none: the bar then takes the full width.
        cast.body:ClearAllPoints()
        if profile.castBarIcon ~= false then
            cast.iconFrame:SetWidth(height)
            cast.iconFrame:Show()
            cast.body:SetPoint("TOPLEFT", cast.iconFrame, "TOPRIGHT", 0, 0)
        else
            cast.iconFrame:Hide()
            cast.body:SetPoint("TOPLEFT", cast, "TOPLEFT", 0, 0)
        end
        cast.body:SetPoint("BOTTOMRIGHT", cast, "BOTTOMRIGHT", 0, 0)
        local fontSize = math.max(8, math.min(16, height - 6))
        SetFontSize(cast.name, profile.castBarFontSize or fontSize, "castBarFontFace")
        SetFontSize(cast.time, profile.castBarTimeFontSize or fontSize, "castBarFontFace")
        SetFontSize(cast.lagText, math.max(8, fontSize - 2), "castBarFontFace")
        local spellSide = profile.castBarSpellText or "left"
        local timeSide = profile.castBarTimeText or "right"
        cast.name:SetShown(spellSide ~= "none")
        cast.time:SetShown(timeSide ~= "none")
        cast.lagText:SetShown(profile.castBarLatencyText ~= false)
        cast.totalTime = profile.castBarTotalTime ~= false
        local bodyWidth = width - (profile.castBarIcon ~= false and height or 0)
        cast.name:SetWidth(math.max(20, bodyWidth - (timeSide ~= "none" and (profile.castBarLatencyText ~= false and 110 or 70) or 12)))
        bars.PlaceText(cast.name, cast.body, spellSide,
            profile.castBarSpellTextX, profile.castBarSpellTextY)
        bars.PlaceText(cast.time, cast.body, timeSide,
            profile.castBarTimeTextX, profile.castBarTimeTextY)
        cast.attached = true
        StartCast()
    else
        cast.attached = nil
        StopCast()
    end
end

function bars.Detach()
    if mana then mana:Hide() end
    if cast then
        cast.attached = nil
        StopCast()
    end
end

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
-- DoT icons 3:4 tall, a thin mana bar and a cast bar about two-thirds of
-- an icon tall. Utility icons stay small and square (24 px), as Daniel asked.
function bars.ApplyReferenceLayout(profile)
    local width = profile.mainSize or 48
    profile.mainHeight = math.floor(width * 0.75 + 0.5)
    profile.cooldownSize = 24
    profile.cooldownHeight = 24
    profile.manaBarHeight = math.max(6, math.min(30, math.floor(width * 0.28 + 0.5)))
    profile.castBarHeight = math.max(10, math.min(40, math.floor(width * 0.66 + 0.5)))
    profile.hudBlockLinked = true
end

-- Test channel: a sample Drain Life so the channel ticks can be seen.
function bars.TestChannel(seconds)
    if not cast or not cast.attached then return false end
    seconds = seconds or 5
    cast.channel = true
    RestoreCastColor()
    cast.bar:SetMinMaxValues(0, 1)
    cast.name:SetText("Drain Life (test)")
    SetIcon(136169) -- Spell_Shadow_LifeDrain02
    cast.start, cast.finish = GetTime(), GetTime() + seconds
    cast.active = true
    cast:Show()
    ShowLatency(seconds)
    ShowTicks(5)
    cast:SetScript("OnUpdate", CastOnUpdate)
    return true
end

-- Test cast bar: a sample cast so the cast bar can be seen out of combat.
function bars.TestCast(seconds)
    if not cast or not cast.attached then return false end
    seconds = seconds or 2.5
    cast.channel = nil
    HideTicks()
    RestoreCastColor()
    cast.bar:SetMinMaxValues(0, 1)
    cast.name:SetText("Corruption (test)")
    SetIcon(136118) -- Spell_Shadow_AbominationExplosion (Corruption)
    cast.start, cast.finish = GetTime(), GetTime() + seconds
    cast.active = true
    cast:Show()
    ShowLatency(seconds)
    cast:SetScript("OnUpdate", CastOnUpdate)
    return true
end
