-- Mana bar and cast bar that sit on the Target DoTs row: a thin blue mana
-- bar with its value above the row, and a cast bar (icon, spell name,
-- elapsed / total, latency) under it. Both are parented to the row, so they
-- move, scale and hide with the HUD.
--
-- Forever hides the player's health and mana in combat (secret values).
-- StatusBar:SetValue, SetMinMaxValues and FontString:SetText accept secret
-- values, so the mana bar hands them over without doing any arithmetic.
WarlockHudBars = {}
local bars = WarlockHudBars

local TEXTURE = "Interface\\TargetingFrame\\UI-StatusBar"
local MANA_COLOR = { 0.16, 0.42, 0.92 }
local CAST_COLOR = { 0.58, 0.51, 0.79 }
local CHANNEL_COLOR = { 0.35, 0.65, 0.35 }
local FAIL_COLOR = { 0.85, 0.15, 0.1 }
local GAP = 3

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

local function SetFontSize(fontString, size)
    local profile = Profile()
    local path = WarlockHudFonts and WarlockHudFonts.Path(profile)
        or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
    local ok, applied = pcall(fontString.SetFont, fontString, path, size, "OUTLINE")
    if not ok or applied == false then
        fontString:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, "OUTLINE")
    end
end

-- A 1 px black frame with a dark background and a status bar inside it.
local function MakeBar(color)
    local frame = CreateFrame("Frame", nil, UIParent)
    frame:Hide()
    local edge = frame:CreateTexture(nil, "BACKGROUND")
    edge:SetAllPoints(frame)
    edge:SetColorTexture(0, 0, 0, 1)
    local bar = CreateFrame("StatusBar", nil, frame)
    bar:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
    bar:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
    bar:SetStatusBarTexture(TEXTURE)
    bar:SetStatusBarColor(color[1], color[2], color[3], 1)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    local back = bar:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints(bar)
    back:SetColorTexture(0.04, 0.04, 0.07, 0.85)
    local overlay = CreateFrame("Frame", nil, frame)
    overlay:SetAllPoints(frame)
    overlay:SetFrameLevel(bar:GetFrameLevel() + 2)
    frame.bar, frame.overlay = bar, overlay
    return frame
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
    mana = MakeBar(MANA_COLOR)
    mana.text = mana.overlay:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    mana.text:SetPoint("CENTER", mana, "CENTER", 0, 0)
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
    local value = Plain(world) and world > 0 and world or (Plain(home) and home or nil)
    return value
end

local function ShowLatency(total)
    local profile = Profile()
    local latency = Latency()
    if not latency or not Plain(total) or total <= 0
        or (profile and profile.castBarLatency == false) then
        cast.lag:Hide()
        cast.lagText:SetText("")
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
    cast.lagText:SetText(string.format("%d ms", latency))
end

local function CastInfo()
    local name, texture, startMS, endMS, channel
    if UnitCastingInfo then
        local ok, n, _, t, s, e = pcall(UnitCastingInfo, "player")
        if ok and n ~= nil then name, texture, startMS, endMS = n, t, s, e end
    end
    if name == nil and UnitChannelInfo then
        local ok, n, _, t, s, e = pcall(UnitChannelInfo, "player")
        if ok and n ~= nil then
            name, texture, startMS, endMS, channel = n, t, s, e, true
        end
    end
    return name, texture, startMS, endMS, channel
end

local function StopCast()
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
    if self.channel then
        local left = total - elapsed
        self.bar:SetValue(left / total)
        self.time:SetText(string.format("%.1f / %.1f", left, total))
    else
        self.bar:SetValue(elapsed / total)
        self.time:SetText(string.format("%.1f / %.1f", elapsed, total))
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

local function StartCast()
    local profile = Profile()
    if not cast or not cast.attached or (profile and profile.castBarEnabled == false) then
        if cast then StopCast() end
        return
    end
    local name, texture, startMS, endMS, channel = CastInfo()
    if name == nil then
        StopCast()
        return
    end
    cast.channel = channel
    local color = channel and CHANNEL_COLOR or CAST_COLOR
    cast.bar:SetStatusBarColor(color[1], color[2], color[3], 1)
    cast.bar:SetMinMaxValues(0, 1)
    SetName(name)
    SetIcon(texture)
    cast:Show()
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
    local token = {}
    cast.failToken = token
    C_Timer.After(0.6, function()
        if cast.failToken == token and not cast.active then
            -- A new cast may have started while the message showed.
            if CastInfo() ~= nil then StartCast() else StopCast() end
        end
    end)
end

local function CastOnEvent(_, event)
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

local function BuildCast()
    if cast then return cast end
    cast = MakeBar(CAST_COLOR)
    local iconFrame = CreateFrame("Frame", nil, cast)
    iconFrame:SetPoint("TOPRIGHT", cast, "TOPLEFT", -1, 0)
    iconFrame:SetPoint("BOTTOMRIGHT", cast, "BOTTOMLEFT", -1, 0)
    local iconEdge = iconFrame:CreateTexture(nil, "BACKGROUND")
    iconEdge:SetAllPoints(iconFrame)
    iconEdge:SetColorTexture(0, 0, 0, 1)
    cast.icon = iconFrame:CreateTexture(nil, "ARTWORK")
    cast.icon:SetPoint("TOPLEFT", iconFrame, "TOPLEFT", 1, -1)
    cast.icon:SetPoint("BOTTOMRIGHT", iconFrame, "BOTTOMRIGHT", -1, 1)
    cast.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    cast.iconFrame = iconFrame
    cast.lag = cast.bar:CreateTexture(nil, "OVERLAY")
    cast.lag:SetColorTexture(0.9, 0.12, 0.1, 0.65)
    cast.lag:Hide()
    cast.name = cast.overlay:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cast.name:SetPoint("LEFT", cast, "LEFT", 5, 0)
    cast.name:SetJustifyH("LEFT")
    cast.name:SetWordWrap(false)
    cast.time = cast.overlay:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cast.time:SetPoint("RIGHT", cast, "RIGHT", -5, 0)
    cast.time:SetJustifyH("RIGHT")
    cast.name:SetPoint("RIGHT", cast.time, "LEFT", -6, 0)
    cast.lagText = cast.overlay:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cast.lagText:SetPoint("TOPRIGHT", cast, "BOTTOMRIGHT", -2, -1)
    cast.lagText:SetTextColor(1, 0.25, 0.2)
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
    local width = math.max(120, anchors.mainWidth or row:GetWidth() or 0)

    if profile.manaBarEnabled ~= false then
        BuildMana()
        mana:SetParent(row)
        mana:SetFrameLevel(row:GetFrameLevel() + 2)
        mana:ClearAllPoints()
        mana:SetPoint("BOTTOM", row, "TOP", 0, GAP)
        mana:SetSize(width, profile.manaBarHeight or 12)
        SetFontSize(mana.text, math.max(8, math.min(16, (profile.manaBarHeight or 12) - 1)))
        mana:Show()
        UpdateMana()
    elseif mana then
        mana:Hide()
    end

    BuildCast()
    if profile.castBarEnabled ~= false then
        local height = profile.castBarHeight or 20
        -- Under the Utility row when it sits just below Target DoTs (the
        -- default layout), otherwise under Target DoTs.
        local below = row
        local utility = anchors.utility
        if utility and utility:IsShown() and (utility:GetWidth() or 0) > 1 then
            local _, rowY = row:GetCenter()
            local _, utilityY = utility:GetCenter()
            local rowX = row:GetCenter()
            local utilityX = utility:GetCenter()
            if rowY and utilityY and rowX and utilityX and utilityY < rowY
                and rowY - utilityY < 120 and math.abs(rowX - utilityX) < 60 then
                below = utility
            end
        end
        cast:SetParent(row)
        cast:SetFrameLevel(row:GetFrameLevel() + 2)
        cast:ClearAllPoints()
        -- Icon plus bar span the row's width; the square icon sits on the left.
        cast:SetPoint("TOP", below, "BOTTOM", (height + 1) / 2, -GAP - 1)
        cast:SetSize(math.max(40, width - height - 1), height)
        cast.iconFrame:SetWidth(height)
        local fontSize = math.max(8, math.min(16, height - 6))
        SetFontSize(cast.name, fontSize)
        SetFontSize(cast.time, fontSize)
        SetFontSize(cast.lagText, math.max(8, fontSize - 2))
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
    return (profile.manaBarHeight or 12) + GAP
end

-- Test Bars: a sample cast so the cast bar can be seen out of combat.
function bars.TestCast(seconds)
    if not cast or not cast.attached then return false end
    seconds = seconds or 2.5
    cast.channel = nil
    cast.bar:SetStatusBarColor(CAST_COLOR[1], CAST_COLOR[2], CAST_COLOR[3], 1)
    cast.bar:SetMinMaxValues(0, 1)
    cast.name:SetText("Shadow Bolt (test)")
    SetIcon(136197) -- Spell_Shadow_ShadowBolt
    cast.start, cast.finish = GetTime(), GetTime() + seconds
    cast.active = true
    cast:Show()
    ShowLatency(seconds)
    cast:SetScript("OnUpdate", CastOnUpdate)
    return true
end
