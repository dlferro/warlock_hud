---------------------------------------------------------------------------
-- Grimoire's cast bar: the player's casts and channels on a bar of
-- Grimoire's own, styled the EllesmereUI way (size, texture, colours,
-- border, spell icon, spell name and timer text, spark, latency), placed
-- with /grim move or Edit Mode. The channel ticks and the Wrack guide
-- (SpellFeedback/Warlock_Hud_CastTicks.lua) draw on it.
--
-- Hiding the game's and EllesmereUI's player cast bars is optional (on by
-- default while this bar is on): their OnShow is hooked and they hide
-- again; nothing of theirs is changed, so turning it off brings them back
-- at the next cast.
--
-- Forever may hide cast times (secret values). Then the bar is driven by
-- the client's duration object, with no timer text, spark or latency.
--
-- Settings live in the profile under cb* keys (the old castBar* keys of
-- the cast bar removed on Dec 5 are still cleared on load).
---------------------------------------------------------------------------

WarlockHudCastBar = {}
local CB = WarlockHudCastBar

CB.DefaultColor = "9482c9"        -- warlock violet
CB.DefaultChannelColor = "5ec27a"
CB.DefaultBgColor = "000000"
CB.DefaultBorderColor = "000000"
CB.DefaultLatencyColor = "d54a4a"
CB.DefaultTextColor = "ffffff"
CB.DefaultTickColor = "ffffff"
CB.DefaultLastTickColor = "ffd133"
CB.DefaultX, CB.DefaultY = 0, -190

local FAIL = { 0.85, 0.15, 0.1 }
local SPARK = "Interface\\CastingBar\\UI-CastingBar-Spark"
local FALLBACK_ICON = 136243

local holder           -- the bar's frame (what moves)
local mover            -- its handle in move mode and Edit Mode
local cast             -- the cast being shown, or nil
local failToken
local editing = false

local function Profile()
    return WarlockHudAPI and WarlockHudAPI.GetProfile and WarlockHudAPI.GetProfile()
end

local function Plain(value)
    return value ~= nil and not (issecretvalue and issecretvalue(value))
end
local function Num(value)
    return Plain(value) and type(value) == "number" and value or nil
end

local function Clamp(value, low, high, default)
    value = tonumber(value) or default
    return math.max(low, math.min(high, value))
end

local function Color(hex, fallback)
    local bars = WarlockHudBars
    if bars and bars.ParseColor then return bars.ParseColor(hex, fallback) end
    return 1, 1, 1
end
CB.Color = Color

local function AddonOn()
    return not (WarlockHudAPI and WarlockHudAPI.IsAddonEnabled) or WarlockHudAPI.IsAddonEnabled()
end

-- The bar is on (the setting, and Grimoire as a whole).
function CB.Enabled(p)
    p = p or Profile()
    return p ~= nil and p.cbEnabled ~= false and AddonOn()
end

---------------------------------------------------------------------------
-- Building a bar (also used by the settings preview)
---------------------------------------------------------------------------
local function SetFont(fontString, size, p)
    local path = WarlockHudFonts and WarlockHudFonts.Path(p, "cbFontFace")
        or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
    local ok, applied = pcall(fontString.SetFont, fontString, path, size, "OUTLINE")
    if not ok or applied == false then
        fontString:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, "OUTLINE")
    end
end

-- A bar: f.iconFrame/f.icon, f.body (the bar's box), f.bar (StatusBar),
-- f.bg, f.spark, f.lag, f.name, f.time. f.edge is the border colour behind.
function CB.NewBar(parent)
    local f = CreateFrame("Frame", nil, parent or UIParent)
    f.edge = f:CreateTexture(nil, "BACKGROUND", nil, -7)
    f.iconFrame = CreateFrame("Frame", nil, f)
    f.iconEdge = f.iconFrame:CreateTexture(nil, "BACKGROUND")
    f.iconEdge:SetAllPoints(f.iconFrame)
    f.icon = f.iconFrame:CreateTexture(nil, "ARTWORK")
    f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f.body = CreateFrame("Frame", nil, f)
    f.bodyEdge = f.body:CreateTexture(nil, "BACKGROUND")
    f.bodyEdge:SetAllPoints(f.body)
    f.bar = CreateFrame("StatusBar", nil, f.body)
    f.bar:SetMinMaxValues(0, 1)
    f.bar:SetValue(0)
    f.bg = f.bar:CreateTexture(nil, "BACKGROUND")
    f.bg:SetAllPoints(f.bar)
    f.lag = f.bar:CreateTexture(nil, "ARTWORK", nil, 2)
    f.lag:Hide()
    f.spark = f.bar:CreateTexture(nil, "OVERLAY", nil, 3)
    f.spark:SetTexture(SPARK)
    f.spark:SetBlendMode("ADD")
    f.spark:Hide()
    -- Text sits above the tick marks (they hang at the bar's level + 10).
    f.textLayer = CreateFrame("Frame", nil, f.body)
    f.textLayer:SetAllPoints(f.body)
    f.textLayer:SetFrameLevel(f.bar:GetFrameLevel() + 20)
    f.name = f.textLayer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.name:SetWordWrap(false)
    f.time = f.textLayer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.time:SetWordWrap(false)
    return f
end

local function PlaceText(fontString, frame, side, x, y)
    if WarlockHudBars and WarlockHudBars.PlaceText then
        WarlockHudBars.PlaceText(fontString, frame, side, x, y)
    else
        fontString:ClearAllPoints()
        fontString:SetPoint("CENTER", frame, "CENTER", x or 0, y or 0)
    end
end

-- Size, colours and text placement from the profile.
function CB.Style(f, p)
    p = p or Profile() or {}
    local w = Clamp(p.cbWidth, 60, 600, 240)
    local h = Clamp(p.cbHeight, 8, 60, 22)
    local border = Clamp(p.cbBorderSize, 0, 4, 1)
    f:SetSize(w, h)
    f.w, f.h = w, h

    local br, bg, bb = Color(p.cbBorderColor, CB.DefaultBorderColor)
    f.edge:Hide()
    f.iconEdge:SetColorTexture(br, bg, bb, border > 0 and 1 or 0)
    f.bodyEdge:SetColorTexture(br, bg, bb, border > 0 and 1 or 0)

    -- Spell icon: a square the bar's height, on the left or the right.
    local side = p.cbIcon or "left"
    f.iconFrame:ClearAllPoints()
    f.body:ClearAllPoints()
    if side == "left" or side == "right" then
        f.iconFrame:SetSize(h, h)
        f.iconFrame:SetPoint(side == "left" and "TOPLEFT" or "TOPRIGHT", f)
        f.iconFrame:Show()
        if side == "left" then
            f.body:SetPoint("TOPLEFT", f.iconFrame, "TOPRIGHT", 0, 0)
            f.body:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT")
        else
            f.body:SetPoint("TOPLEFT", f, "TOPLEFT")
            f.body:SetPoint("BOTTOMRIGHT", f.iconFrame, "BOTTOMLEFT", 0, 0)
        end
    else
        f.iconFrame:Hide()
        f.body:SetAllPoints(f)
    end
    f.icon:ClearAllPoints()
    f.icon:SetPoint("TOPLEFT", f.iconFrame, "TOPLEFT", border, -border)
    f.icon:SetPoint("BOTTOMRIGHT", f.iconFrame, "BOTTOMRIGHT", -border, border)
    f.bar:ClearAllPoints()
    f.bar:SetPoint("TOPLEFT", f.body, "TOPLEFT", border, -border)
    f.bar:SetPoint("BOTTOMRIGHT", f.body, "BOTTOMRIGHT", -border, border)
    f.barW = w - (f.iconFrame:IsShown() and h or 0) - border * 2
    f.barH = h - border * 2

    local bars = WarlockHudBars
    f.bar:SetStatusBarTexture(bars and bars.TexturePath and bars.TexturePath(p.cbTexture)
        or "Interface\\TargetingFrame\\UI-StatusBar")
    f.castColor = { Color(p.cbColor, CB.DefaultColor) }
    if p.cbClassColor then
        local class = (C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor("WARLOCK"))
            or (RAID_CLASS_COLORS and RAID_CLASS_COLORS.WARLOCK)
        if class then f.castColor = { class.r, class.g, class.b } end
    end
    f.channelColor = p.cbChannelOwn and { Color(p.cbChannelColor, CB.DefaultChannelColor) } or f.castColor
    local r, g, b = Color(p.cbBgColor, CB.DefaultBgColor)
    f.bg:SetColorTexture(r, g, b, Clamp(p.cbBgAlpha, 0, 100, 70) / 100)
    r, g, b = Color(p.cbLatencyColor, CB.DefaultLatencyColor)
    f.lag:SetColorTexture(r, g, b, 0.6)
    f.spark:SetSize(math.max(8, f.barH), f.barH * 2.2)
    f.showSpark = p.cbSpark ~= false

    -- Spell name and timer.
    local auto = Clamp(math.floor(h * 0.55 + 0.5), 8, 16, 11)
    SetFont(f.name, Clamp(p.cbSpellSize, 6, 30, auto), p)
    SetFont(f.time, Clamp(p.cbTimeSize, 6, 30, auto), p)
    r, g, b = Color(p.cbSpellColor, CB.DefaultTextColor)
    f.name:SetTextColor(r, g, b)
    r, g, b = Color(p.cbTimeColor, CB.DefaultTextColor)
    f.time:SetTextColor(r, g, b)
    local spellSide = p.cbSpellText or "left"
    local timeSide = p.cbTimeText or "right"
    f.name:SetShown(spellSide ~= "none")
    f.time:SetShown(timeSide ~= "none")
    f.timeSide = timeSide
    PlaceText(f.name, f.body, spellSide, p.cbSpellX, p.cbSpellY)
    PlaceText(f.time, f.body, timeSide, p.cbTimeX, p.cbTimeY)
    local room = f.barW - 10
    if timeSide ~= "none" and spellSide ~= "center" and timeSide ~= "center" then room = room - 56 end
    f.name:SetWidth(math.max(20, room))
    f.totalTime = p.cbTotalTime == true
    f.latencyOn = p.cbLatency ~= false
    f.latencyText = p.cbLatencyText == true
end

---------------------------------------------------------------------------
-- Showing a cast
---------------------------------------------------------------------------
local function Latency()
    if not GetNetStats then return nil end
    local ok, _, _, home, world = pcall(GetNetStats)
    if not ok then return nil end
    world, home = Num(world), Num(home)
    return (world and world > 0 and world) or home
end

local function ClearTimer(bar)
    if bar.ClearTimerDuration then pcall(bar.ClearTimerDuration, bar) end
end

local function Paint(f, state, now)
    local total = state.finish - state.start
    if total <= 0 then return end
    local left = math.max(0, state.finish - now)
    local frac = state.channel and left / total or math.min(1, (now - state.start) / total)
    frac = math.max(0, math.min(1, frac))
    f.bar:SetValue(frac)
    if f.showSpark and frac > 0 and frac < 1 and f.barW then
        f.spark:ClearAllPoints()
        f.spark:SetPoint("CENTER", f.bar, "LEFT", f.barW * frac, 0)
        f.spark:Show()
    else
        f.spark:Hide()
    end
    local text
    if f.totalTime then
        text = string.format("%.1f / %.1f", left, total)
    else
        text = string.format("%.1f", left)
    end
    if f.latencyText and state.latency then text = text .. string.format(" (%dms)", state.latency) end
    f.time:SetText(text)
end

-- The latency share: at the end of a cast (the part you can start the next
-- cast in), at the start of a channel, as on EllesmereUI.
local function ShowLatency(f, state)
    f.lag:Hide()
    local latency = state.latency
    if not f.latencyOn or not latency or not f.barW then return end
    local total = state.finish - state.start
    if total <= 0 then return end
    local width = math.max(1, f.barW * math.min(1, latency / 1000 / total))
    f.lag:ClearAllPoints()
    if state.channel then
        f.lag:SetPoint("TOPLEFT", f.bar, "TOPLEFT")
        f.lag:SetPoint("BOTTOMLEFT", f.bar, "BOTTOMLEFT")
    else
        f.lag:SetPoint("TOPRIGHT", f.bar, "TOPRIGHT")
        f.lag:SetPoint("BOTTOMRIGHT", f.bar, "BOTTOMRIGHT")
    end
    f.lag:SetWidth(width)
    f.lag:Show()
end

local function CastInfo()
    if UnitCastingInfo then
        local ok, name, _, texture, startMS, endMS = pcall(UnitCastingInfo, "player")
        if ok and name ~= nil then return name, texture, startMS, endMS, false end
    end
    if UnitChannelInfo then
        local ok, name, _, texture, startMS, endMS = pcall(UnitChannelInfo, "player")
        if ok and name ~= nil then return name, texture, startMS, endMS, true end
    end
end

local function SetName(f, name)
    if not pcall(f.name.SetText, f.name, name) then f.name:SetText("") end
end

local function SetIcon(f, texture)
    if texture == nil or not pcall(f.icon.SetTexture, f.icon, texture) then
        f.icon:SetTexture(FALLBACK_ICON)
    end
end

local function Idle()
    if not holder then return end
    cast = nil
    holder:SetScript("OnUpdate", nil)
    ClearTimer(holder.bar)
    holder.spark:Hide()
    holder.lag:Hide()
    local p = Profile()
    if editing then
        local r, g, b = unpack(holder.castColor)
        holder.bar:SetStatusBarColor(r, g, b, 1)
        holder.bar:SetValue(0.6)
        holder.name:SetText("Grimoire Cast Bar")
        holder.time:SetText("1.2")
        SetIcon(holder, 136197) -- Spell_Shadow_ShadowBolt
        holder:Show()
    elseif CB.Enabled(p) and p.cbAlwaysShow then
        holder.bar:SetValue(0)
        holder.name:SetText("")
        holder.time:SetText("")
        holder.icon:SetTexture(nil)
        holder:Show()
    else
        holder:Hide()
    end
end

local function OnUpdate(f)
    local state = cast
    if not state then return end
    local now = GetTime()
    if now > state.finish + 0.4 then
        Idle()
        return
    end
    Paint(f, state, now)
end

-- Shows a cast state { name, icon, start, finish, channel } on the bar.
local function Begin(state)
    local f = holder
    cast = state
    failToken = nil
    ClearTimer(f.bar)
    local color = state.channel and f.channelColor or f.castColor
    f.bar:SetStatusBarColor(color[1], color[2], color[3], 1)
    f.bar:SetMinMaxValues(0, 1)
    SetName(f, state.name)
    SetIcon(f, state.icon)
    f:Show()
    if state.start and state.finish then
        state.latency = state.test and 45 or Latency()
        ShowLatency(f, state)
        f:SetScript("OnUpdate", OnUpdate)
        OnUpdate(f)
        return
    end
    -- Hidden times: the client fills the bar from its duration object.
    f:SetScript("OnUpdate", nil)
    f.time:SetText("")
    f.spark:Hide()
    f.lag:Hide()
    local getter = state.channel and UnitChannelDuration or UnitCastingDuration
    if getter and f.bar.SetTimerDuration then
        local ok, duration = pcall(getter, "player")
        if ok and duration ~= nil then
            local direction = state.channel and Enum and Enum.StatusBarTimerDirection
                and Enum.StatusBarTimerDirection.RemainingTime
            if not (direction and pcall(f.bar.SetTimerDuration, f.bar, duration, nil, direction)) then
                pcall(f.bar.SetTimerDuration, f.bar, duration)
            end
        end
    end
end

local function StartFromGame()
    if not holder or not CB.Enabled() then return end
    local name, texture, startMS, endMS, channel = CastInfo()
    if name == nil then
        if cast and not cast.test then Idle() end
        return
    end
    local state = { name = name, icon = texture, channel = channel }
    startMS, endMS = Num(startMS), Num(endMS)
    if startMS and endMS and endMS > startMS then
        state.start, state.finish = startMS / 1000, endMS / 1000
    end
    Begin(state)
end

local function Fail(text)
    if not holder or not holder:IsShown() or not cast or cast.test then return end
    if Profile() and Profile().cbShowFail == false then Idle() return end
    holder:SetScript("OnUpdate", nil)
    ClearTimer(holder.bar)
    cast = nil
    holder.bar:SetStatusBarColor(FAIL[1], FAIL[2], FAIL[3], 1)
    holder.bar:SetMinMaxValues(0, 1)
    holder.bar:SetValue(1)
    holder.spark:Hide()
    holder.lag:Hide()
    holder.name:SetText(text)
    holder.time:SetText("")
    local token = {}
    failToken = token
    C_Timer.After(0.6, function()
        if failToken ~= token then return end
        failToken = nil
        if CastInfo() ~= nil then StartFromGame() else Idle() end
    end)
end

---------------------------------------------------------------------------
-- Hiding the other player cast bars
---------------------------------------------------------------------------
local OTHERS = {
    { kind = "blizzard", get = function() return _G.PlayerCastingBarFrame end },
    { kind = "blizzard", get = function() return _G.CastingBarFrame end },
    { kind = "ellesmere", get = function() return _G.ERB_CastBarFrame end },
    { kind = "ellesmere", get = function()
        local f = _G.EllesmereUIUnitFrames_Player
        return f and f.Castbar
    end },
}
local hooked = {}

local function WantHidden(kind)
    local p = Profile()
    if not CB.Enabled(p) then return false end
    if kind == "blizzard" then return p.cbHideBlizzard ~= false end
    return p.cbHideEllesmere ~= false
end

local function HideOther(frame)
    local okP, protected = pcall(frame.IsProtected, frame)
    if okP and protected and InCombatLockdown() then return end
    pcall(frame.Hide, frame)
end

local visibilityHooked = false

function CB.ApplyHiding()
    -- And when EllesmereUI fades its bar back in (SetElementVisibility).
    local eui = _G.EllesmereUI
    if not visibilityHooked and hooksecurefunc and type(eui) == "table"
        and type(eui.SetElementVisibility) == "function" then
        visibilityHooked = true
        pcall(hooksecurefunc, eui, "SetElementVisibility", function(frame, visible)
            local kind = visible and frame and hooked[frame]
            if kind and WantHidden(kind) then HideOther(frame) end
        end)
    end
    for _, entry in ipairs(OTHERS) do
        local ok, frame = pcall(entry.get)
        if ok and type(frame) == "table" and frame.HookScript then
            if not hooked[frame] then
                local kind = entry.kind
                hooked[frame] = kind
                local function Check(self)
                    if WantHidden(kind) then HideOther(self) end
                end
                pcall(frame.HookScript, frame, "OnShow", Check)
                -- EllesmereUI never hides its cast bar between casts: it
                -- fades it to alpha 0 and calls Show() again on the next
                -- cast, which fires no OnShow. Catch the Show call itself.
                if hooksecurefunc and type(frame.Show) == "function" then
                    pcall(hooksecurefunc, frame, "Show", Check)
                end
            end
            local okS, shown = pcall(frame.IsShown, frame)
            if WantHidden(entry.kind) and okS and Plain(shown) and shown then HideOther(frame) end
        end
    end
end

-- Whether EllesmereUI's cast bars are around (for the settings page).
function CB.EllesmereLoaded()
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded
    if not loaded then return false end
    for _, name in ipairs({ "EllesmereUIResourceBars", "EllesmereUIUnitFrames" }) do
        local ok, on = pcall(loaded, name)
        if ok and on then return true end
    end
    return false
end

---------------------------------------------------------------------------
-- Position and the move handle
---------------------------------------------------------------------------
local function Place()
    local p = Profile() or {}
    holder:ClearAllPoints()
    holder:SetPoint("CENTER", UIParent, "CENTER", tonumber(p.cbX) or CB.DefaultX, tonumber(p.cbY) or CB.DefaultY)
end

local function SavePosition()
    local p = Profile()
    if not p or not holder then return end
    local l, b, w, h = holder:GetRect()
    if not l then return end
    local k = holder:GetEffectiveScale() / UIParent:GetEffectiveScale()
    p.cbX = math.floor((l + w / 2) * k - UIParent:GetWidth() / 2 + 0.5)
    p.cbY = math.floor((b + h / 2) * k - UIParent:GetHeight() / 2 + 0.5)
    Place()
end

local function BuildMover()
    mover = CreateFrame("Button", nil, holder)
    mover:SetAllPoints(holder)
    mover:SetFrameStrata("DIALOG")
    mover:EnableMouse(true)
    mover:RegisterForDrag("LeftButton")
    local shade = mover:CreateTexture(nil, "BACKGROUND")
    shade:SetAllPoints(mover)
    shade:SetColorTexture(0, 0.65, 0.85, 0.25)
    local label = mover:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    label:SetPoint("BOTTOM", mover, "TOP", 0, 5)
    label:SetText("Grimoire Cast Bar")
    mover:SetScript("OnDragStart", function()
        if InCombatLockdown() then return end
        if WarlockHudPlace then
            WarlockHudPlace.Begin(holder, "CENTER")
        else
            holder:SetMovable(true)
            holder:StartMoving()
        end
    end)
    mover:SetScript("OnDragStop", function()
        if WarlockHudPlace then WarlockHudPlace.Stop() end
        holder:StopMovingOrSizing()
        SavePosition()
    end)
    mover:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Grimoire Cast Bar")
        GameTooltip:AddLine("Drag to move. Size and look: Grimoire settings, Cast Bar. The Wrack guide: Grimoire settings, Wrack.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    mover:SetScript("OnLeave", function() GameTooltip:Hide() end)
    mover:Hide()
    if WarlockHudPlace then WarlockHudPlace.Register("castbar", mover, holder) end
end

local function Build()
    if holder then return holder end
    holder = CB.NewBar(UIParent)
    holder:SetFrameStrata("MEDIUM")
    holder:SetFrameLevel(20)
    holder:SetClampedToScreen(true)
    holder:Hide()
    BuildMover()
    -- Move mode and Edit Mode: the bar shows with its handle.
    local watch = CreateFrame("Frame")
    local since = 0
    watch:SetScript("OnUpdate", function(_, elapsed)
        since = since + elapsed
        if since < 0.25 then return end
        since = 0
        local now = not InCombatLockdown() and CB.Enabled()
            and (WarlockHudPlace and WarlockHudPlace.Editing()
                or (EditModeManagerFrame and EditModeManagerFrame:IsShown())) or false
        if now ~= editing then
            editing = now
            mover:SetShown(now)
            if not cast then Idle() end
        end
    end)
    return holder
end

---------------------------------------------------------------------------
-- Public
---------------------------------------------------------------------------

-- Re-reads the settings (any change on the Cast Bar page, profile switches).
function CB.Apply()
    local p = Profile()
    if not p then return end
    Build()
    CB.Style(holder, p)
    Place()
    if not CB.Enabled(p) then
        cast = nil
        holder:SetScript("OnUpdate", nil)
        holder:Hide()
        mover:Hide()
        editing = false
    elseif cast then
        Begin(cast)
    else
        StartFromGame()
        if not cast then Idle() end
    end
    CB.ApplyHiding()
end

-- The cast bar frame while it is in use (the Wrack timeline stacks on it).
function CB.Frame()
    if holder and CB.Enabled() then return holder end
end

-- The Wrack timeline covers the cast bar while you channel Wrack: the bar
-- keeps running underneath, unseen, and shows again after.
function CB.SetCovered(on)
    if holder then holder:SetAlpha(on and 0 or 1) end
end

-- The StatusBar the tick marks go on, while this bar is in use.
function CB.TickBar()
    if holder and CB.Enabled() then return holder.bar end
end

-- A sample cast for the test buttons (and the Wrack test, which updates
-- spec.finish for its pushback and calls this again each frame).
function CB.ShowTest(spec)
    if not holder or not CB.Enabled() then return false end
    if cast == spec then return true end
    if cast and not cast.test then return false end -- a real cast wins
    spec.test = true
    Begin(spec)
    return true
end

function CB.EndTest(spec)
    if cast and cast.test and (not spec or cast == spec) then Idle() end
end

-- The settings preview: a bar styled from the profile, still, 2.4 sec into
-- a 6 sec Wrack (the tick module draws the sample marks on f.bar).
function CB.PreviewPaint(f, p)
    CB.Style(f, p)
    local state = { name = "Wrack", channel = true, start = 0, finish = 6, latency = 45 }
    local color = f.channelColor
    f.bar:SetStatusBarColor(color[1], color[2], color[3], 1)
    f.bar:SetMinMaxValues(0, 1)
    SetName(f, state.name)
    local icon
    if C_Spell and C_Spell.GetSpellTexture then
        local ok, value = pcall(C_Spell.GetSpellTexture, 1316697)
        if ok and Plain(value) then icon = value end
    end
    SetIcon(f, icon or "Interface\\Icons\\Spell_Shadow_AbominationExplosion")
    if not f.latencyText then state.latency = nil end
    Paint(f, state, 2.4)
    state.latency = 45
    ShowLatency(f, state)
    f:Show()
end

function CB.TestCast()
    local now = GetTime()
    return CB.ShowTest({ name = "Shadow Bolt", icon = 136197, start = now, finish = now + 2.5 })
end

function CB.TestChannel()
    local now = GetTime()
    return CB.ShowTest({ name = "Drain Life", icon = 136169, start = now, finish = now + 5, channel = true })
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
for _, event in ipairs({
    "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED",
    "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_DELAYED",
    "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_SPELLCAST_CHANNEL_STOP",
}) do
    pcall(events.RegisterUnitEvent, events, event, "player")
end
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_ENTERING_WORLD" then
        CB.Apply()
        -- EllesmereUI builds its bars late; catch them once more.
        C_Timer.After(2, CB.ApplyHiding)
        return
    end
    if not holder or not CB.Enabled() then return end
    if event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START" then
        CB.ApplyHiding()
    end
    if event == "UNIT_SPELLCAST_FAILED" or event == "UNIT_SPELLCAST_INTERRUPTED" then
        -- FAILED also fires for a key press during another cast: show it
        -- only when nothing is being cast any more.
        if CastInfo() == nil then
            Fail(event == "UNIT_SPELLCAST_INTERRUPTED" and "Interrupted" or "Failed")
        end
        return
    end
    if event == "UNIT_SPELLCAST_STOP" or event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        if CastInfo() == nil and not failToken and not (cast and cast.test) then Idle() end
        return
    end
    StartFromGame()
end)
