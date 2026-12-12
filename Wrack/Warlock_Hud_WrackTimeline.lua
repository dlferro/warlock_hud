-- Wrack timeline: a bar of its own for Wrack's 6 second channel.
--
-- While you channel Wrack (WoW: Forever), your Corruption, Siphon Life and
-- Bane of Agony on that mob tick again halfway between their usual ticks.
-- The timeline lays the channel out left to right (or right to left):
--   fill         the channel so far, with a playhead at now and the time
--                left in it;
--   Wrack ticks  faint lines at Wrack's own six ticks;
--   bonus ticks  a mark in each DoT's colour, with the DoT's icon over it
--                (Bane of Agony's shows its stage, 1 to 3); landed ones dim;
--   windows      a band over each stretch of a global cooldown or more with
--                no bonus tick: stop, cast one other spell (a DoT running
--                out, Life Tap, Shadow Bolt) and restart Wrack there without
--                losing a bonus tick. The window you are in brightens, with
--                the seconds it has left;
--   Nightfall    with Shadow Bolt instant, its icon marks where the next
--                window opens and that window turns gold (and can sound);
--   lookahead    the timeline runs on past Wrack's end, dimmed, to show the
--                bonus ticks due just after it (recast in time to keep them);
--   pushback     time a hit took off the channel is shaded ember, with the
--                bonus ticks it cost;
--   count        bonus ticks landed / due.
-- After Wrack stops the timeline stays a moment, so a early stop shows what
-- it gave up. Timing comes from your own casts of each DoT (CastTicks): the
-- mob's auras are hidden in a fight. Plain frames only, so it works in
-- combat. Move it with /grim move or Edit Mode; /grimwrack test runs a
-- sample with a pushback hit.

WarlockHudWrackTimeline = {}
local W = WarlockHudWrackTimeline

local WHITE = "Interface\\Buttons\\WHITE8X8"
local LINGER = 1.2         -- seconds the timeline stays after Wrack stops
local TEST_LOOP = 8        -- the test sample restarts this often
local FILL = { 0.46, 0.27, 0.78 }
local GOLD = { 1, 0.82, 0.2 }
local EMBER = { 1, 0.42, 0.24 }
local ICONS = {
    agony = "Interface\\Icons\\Spell_Shadow_CurseOfSargeras",
    corruption = "Interface\\Icons\\Spell_Shadow_AbominationExplosion",
    siphon = "Interface\\Icons\\Spell_Shadow_Requiem",
}

local holder, track, top, mover, poll
local state, stoppedAt, lastLive -- what is drawn, and when it stopped
local testStart                  -- the test sample, while it runs
local soundFor                   -- the window the Nightfall sound played for
W.testing = false

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------
local function Profile()
    return WarlockHudAPI and WarlockHudAPI.GetProfile and WarlockHudAPI.GetProfile() or nil
end
local function On(key)
    local p = Profile()
    return not p or p[key] ~= false
end
local function Num(key, default, low, high)
    local p = Profile()
    local value = tonumber(p and p[key]) or default
    return math.max(low, math.min(high, value))
end
local function Plain(value)
    return value ~= nil and not (issecretvalue and issecretvalue(value))
end
local function Enabled()
    local p = Profile()
    return p and p.wrackTimeline ~= false
        and (not (WarlockHudAPI and WarlockHudAPI.IsAddonEnabled) or WarlockHudAPI.IsAddonEnabled())
end
function W.Width() return Num("wtWidth", 300, 160, 600) end
function W.Height() return Num("wtHeight", 16, 8, 32) end
function W.IconSize() return Num("wtIconSize", 18, 10, 32) end
function W.Lookahead() return Num("wtLookahead", 1.5, 0, 3) end
local function IconSide()
    local p = Profile()
    local side = p and p.wtIcons
    if side == "below" or side == "none" then return side end
    return "above"
end
local function Reversed()
    local p = Profile()
    return p and p.wtReverse == true
end

local iconCache = {}
local function DotIcon(dot)
    if iconCache[dot.key] then return iconCache[dot.key] end
    local tex
    if C_Spell and C_Spell.GetSpellTexture then
        local ok, value = pcall(C_Spell.GetSpellTexture, dot.name)
        if ok and Plain(value) then tex = value end
    end
    iconCache[dot.key] = tex or ICONS[dot.key] or "Interface\\Icons\\INV_Misc_QuestionMark"
    return iconCache[dot.key]
end

---------------------------------------------------------------------------
-- Pools: textures, texts and icons, reused each frame.
---------------------------------------------------------------------------
local pools = { lines = {}, bands = {}, texts = {}, icons = {} }
local used = {}

local function Take(kind, make)
    used[kind] = (used[kind] or 0) + 1
    local item = pools[kind][used[kind]]
    if not item then
        item = make()
        pools[kind][used[kind]] = item
    end
    item:Show()
    return item
end
local function Release()
    for kind, list in pairs(pools) do
        for _, item in ipairs(list) do item:Hide() end
        used[kind] = 0
    end
end
local function Line(layer, sub)
    local line = Take("lines", function() return top:CreateTexture(nil, "OVERLAY") end)
    line:SetDrawLayer(layer or "OVERLAY", sub or 0)
    line:ClearAllPoints()
    return line
end
local function Band()
    local band = Take("bands", function() return track:CreateTexture(nil, "ARTWORK") end)
    band:ClearAllPoints()
    return band
end
local function Text(size)
    local text = Take("texts", function()
        local fs = top:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetShadowOffset(1, -1)
        return fs
    end)
    text:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size or 10, "OUTLINE")
    text:ClearAllPoints()
    return text
end
local function Icon()
    local icon = Take("icons", function()
        local f = CreateFrame("Frame", nil, holder)
        f:EnableMouse(false)
        f.edge = f:CreateTexture(nil, "BACKGROUND")
        f.edge:SetAllPoints(f)
        f.tex = f:CreateTexture(nil, "ARTWORK")
        f.tex:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
        f.tex:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
        f.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        f.label = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        f.label:SetPoint("CENTER", f, "CENTER", 0, 0)
        return f
    end)
    icon:ClearAllPoints()
    icon:SetAlpha(1)
    return icon
end

---------------------------------------------------------------------------
-- Drawing one moment of a Wrack state.
---------------------------------------------------------------------------
local function Gradient(tex, r, g, b, a1, a2)
    tex:SetColorTexture(1, 1, 1, 1)
    if CreateColor and pcall(tex.SetGradient, tex, "HORIZONTAL",
            CreateColor(r, g, b, a1), CreateColor(r, g, b, a2)) then
        return
    end
    tex:SetColorTexture(r, g, b, (a1 + a2) / 2)
end

local function Draw(s, now, frozen)
    local CT = WarlockHudCastTicks
    Release()
    local w, h = W.Width(), W.Height()
    local look = W.Lookahead()
    local t0, t1 = s.start, s.firstFinish + look
    local span = t1 - t0
    if span <= 0 then return end
    local reversed = Reversed()
    local function X(t)
        local f = math.max(0, math.min(1, (t - t0) / span))
        if reversed then f = 1 - f end
        return f * w
    end
    local function Span(tex, a, b, top, bottom)
        local x1, x2 = X(a), X(b)
        if math.abs(x2 - x1) < 0.5 then tex:Hide() return end
        tex:SetPoint("TOPLEFT", track, "TOPLEFT", math.min(x1, x2), top or 0)
        tex:SetPoint("BOTTOMRIGHT", track, "BOTTOMLEFT", math.max(x1, x2), bottom or 0)
    end
    local finish = s.finish
    local playT = math.min(now, finish)

    -- Lookahead past Wrack's first end: dimmed, projected time.
    if look > 0 then
        local band = Band()
        band:SetDrawLayer("BACKGROUND", 2)
        band:SetColorTexture(0.5, 0.5, 0.6, 0.12)
        Span(band, s.firstFinish, t1)
    end
    -- The channel so far.
    local fill = Band()
    fill:SetDrawLayer("ARTWORK", 0)
    if reversed then
        Gradient(fill, FILL[1], FILL[2], FILL[3], 0.95, 0.55)
    else
        Gradient(fill, FILL[1], FILL[2], FILL[3], 0.55, 0.95)
    end
    Span(fill, t0, playT)
    -- Time pushback took off.
    if On("wtPushback") and finish < s.firstFinish - 0.05 then
        local lost = Band()
        lost:SetDrawLayer("ARTWORK", 1)
        lost:SetColorTexture(EMBER[1], EMBER[2], EMBER[3], 0.35)
        Span(lost, finish, s.firstFinish)
    end

    local ticks = CT.BonusTicks(s, look + 0.05)

    -- Windows to spend a global cooldown in.
    if On("wtWindows") then
        local gaps = CT.Gaps(s, ticks)
        local nightfall = On("wtNightfall") and CT.Nightfall(s)
        local nextGap
        for _, gap in ipairs(gaps) do
            if gap[2] > now then
                nextGap = nextGap or gap
                local inside = now >= gap[1]
                local gold = nightfall and gap == nextGap
                local c = gold and GOLD or { 0.62, 0.42, 1 }
                local cb = WarlockHudCastBar
                if not gold and cb and cb.Color and Profile() then
                    c = { cb.Color(Profile().cbGapColor, "9e6bff") }
                end
                local band = Band()
                band:SetDrawLayer("ARTWORK", 2)
                local strong = inside and 0.6 or 0.35
                if reversed then
                    Gradient(band, c[1], c[2], c[3], 0.08, strong)
                else
                    Gradient(band, c[1], c[2], c[3], strong, 0.08)
                end
                Span(band, math.max(gap[1], now), gap[2])
                if math.abs(X(gap[2]) - X(math.max(gap[1], now))) > 24 then
                    local text = Text(math.max(9, math.min(12, h - 4)))
                    text:SetText(string.format("%.1f", gap[2] - math.max(gap[1], now)))
                    text:SetTextColor(1, 1, 1, inside and 1 or 0.75)
                    text:SetPoint("CENTER", track, "LEFT", (X(math.max(gap[1], now)) + X(gap[2])) / 2, 0)
                end
                -- The Nightfall sound, once, as its window opens.
                if gold and inside and Profile().wtNightfallSound == true
                    and soundFor ~= gap[1] and not frozen then
                    soundFor = gap[1]
                    if PlaySound then
                        pcall(PlaySound, (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959, "Master")
                    end
                end
            end
        end
        if nightfall and nextGap then
            local size = W.IconSize()
            local x = X(math.max(nextGap[1], now))
            local icon = Icon()
            icon:SetSize(size, size)
            icon.edge:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.75 + 0.25 * math.sin(now * 5))
            icon.tex:SetTexture(CT.NightfallTexture())
            icon.label:SetText("")
            local side = IconSide()
            if side == "below" then
                icon:SetPoint("TOP", track, "BOTTOMLEFT", x, -3 - size - 2)
            else
                icon:SetPoint("BOTTOM", track, "TOPLEFT", x, 3 + (side == "above" and size + 2 or 0))
            end
            icon:SetFrameLevel(track:GetFrameLevel() + 6)
        end
    end

    -- Wrack's own ticks.
    if On("wtTicks") then
        for i = 1, (s.count or 6) - 1 do
            local t = s.start + i * (s.interval or 1)
            if t < finish - 0.05 then
                local line = Line("OVERLAY", 0)
                line:SetColorTexture(1, 1, 1, t <= now and 0.2 or 0.45)
                line:SetWidth(1)
                line:SetPoint("TOP", track, "TOPLEFT", X(t), 0)
                line:SetPoint("BOTTOM", track, "BOTTOMLEFT", X(t), 0)
            end
        end
    end

    -- Bonus ticks: a mark in the DoT's colour and its icon.
    local side = IconSide()
    local size = W.IconSize()
    local landed, due, lostCount, after = 0, 0, 0, 0
    local lastX = { -999, -999 }
    for _, tick in ipairs(ticks) do
        local beforeEnd = tick.t <= finish + CT.CLOSE
        if beforeEnd and tick.t <= now then landed = landed + 1 end
        if beforeEnd and tick.t > now then due = due + 1 end
        if not beforeEnd and tick.t <= s.firstFinish then lostCount = lostCount + 1 end
        if not beforeEnd and tick.t > s.firstFinish then after = after + 1 end
        local x = X(tick.t)
        local c = tick.dot.color
        local close = math.abs(tick.t - finish) <= CT.CLOSE
        if close then c = { 1, 0.9, 0.15 } end
        local alpha = (tick.t <= now and 0.3) or (beforeEnd and 1) or 0.45
        local edge = Line("OVERLAY", 1)
        edge:SetColorTexture(0, 0, 0, 0.6 * alpha)
        edge:SetWidth(4)
        edge:SetPoint("TOP", track, "TOPLEFT", x, 1)
        edge:SetPoint("BOTTOM", track, "BOTTOMLEFT", x, -1)
        local mark = Line("OVERLAY", 2)
        mark:SetColorTexture(c[1], c[2], c[3], alpha)
        mark:SetWidth(2)
        mark:SetPoint("TOP", track, "TOPLEFT", x, 1)
        mark:SetPoint("BOTTOM", track, "BOTTOMLEFT", x, -1)
        if side ~= "none" then
            -- Two rows, so icons close together don't cover each other.
            local row = 1
            if math.abs(x - lastX[1]) < size + 1 and math.abs(x - lastX[2]) >= size + 1 then row = 2 end
            lastX[row] = x
            local offset = 3 + (row - 1) * (size + 2)
            local icon = Icon()
            icon:SetSize(size, size)
            icon:SetFrameLevel(track:GetFrameLevel() + 4)
            icon.edge:SetColorTexture(c[1], c[2], c[3], 1)
            icon.tex:SetTexture(DotIcon(tick.dot))
            icon:SetAlpha(alpha)
            local label = close and "!" or (tick.stage and On("wtAgonyStages") and tostring(tick.stage)) or ""
            icon.label:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", math.max(8, size - 6), "OUTLINE")
            icon.label:SetText(label)
            icon.label:SetTextColor(1, 1, 1, 1)
            local link = Line("ARTWORK", 3)
            link:SetColorTexture(c[1], c[2], c[3], 0.6 * alpha)
            link:SetWidth(1)
            if side == "below" then
                icon:SetPoint("TOP", track, "BOTTOMLEFT", x, -offset)
                link:SetPoint("TOP", track, "BOTTOMLEFT", x, 0)
                link:SetPoint("BOTTOM", icon, "TOP", 0, 0)
            else
                icon:SetPoint("BOTTOM", track, "TOPLEFT", x, offset)
                link:SetPoint("BOTTOM", track, "TOPLEFT", x, 0)
                link:SetPoint("TOP", icon, "BOTTOM", 0, 0)
            end
        end
    end

    -- Wrack's end, the playhead and the numbers.
    local endLine = Line("OVERLAY", 3)
    endLine:SetColorTexture(1, 1, 1, 0.9)
    endLine:SetWidth(2)
    endLine:SetPoint("TOP", track, "TOPLEFT", X(finish), 2)
    endLine:SetPoint("BOTTOM", track, "BOTTOMLEFT", X(finish), -2)
    local head = Line("OVERLAY", 4)
    head:SetColorTexture(1, 1, 1, frozen and 0.4 or 1)
    head:SetWidth(2)
    head:SetPoint("TOP", track, "TOPLEFT", X(now), 4)
    head:SetPoint("BOTTOM", track, "BOTTOMLEFT", X(now), -4)

    local fontSize = math.max(9, math.min(13, h - 2))
    if On("wtCountdown") then
        local left = finish - now
        local text = Text(fontSize + 1)
        if frozen then
            text:SetText(now < finish - 0.1 and "stopped" or "done")
            text:SetTextColor(0.8, 0.8, 0.85, 0.9)
        else
            text:SetText(string.format("%.1f", math.max(0, left)))
            text:SetTextColor(1, 0.95, 0.82, 1)
        end
        if reversed then
            text:SetPoint("LEFT", track, "RIGHT", 5, 0)
        else
            text:SetPoint("RIGHT", track, "LEFT", -5, 0)
        end
    end
    if On("wtCount") then
        local text = Text(fontSize)
        local line = landed .. "/" .. (landed + due)
        if lostCount > 0 then line = line .. " |cffff6b3d-" .. lostCount .. "|r" end
        if after > 0 then line = line .. " |cffffbf40+" .. after .. "|r" end
        text:SetText(line)
        text:SetTextColor(1, 1, 1, 1)
        if reversed then
            text:SetPoint("RIGHT", track, "LEFT", -5, 0)
        else
            text:SetPoint("LEFT", track, "RIGHT", 5, 0)
        end
    end
end

---------------------------------------------------------------------------
-- The frame, its handle and its place
---------------------------------------------------------------------------
local function Place()
    local p = Profile()
    holder:ClearAllPoints()
    if p and type(p.wtX) == "number" and type(p.wtY) == "number" then
        holder:SetPoint("CENTER", UIParent, "BOTTOMLEFT", p.wtX * UIParent:GetWidth(), p.wtY * UIParent:GetHeight())
    else
        holder:SetPoint("CENTER", UIParent, "CENTER", 0, -230)
    end
end

local function SavePosition()
    local x, y = holder:GetCenter()
    local p = Profile()
    if not (p and Plain(x) and Plain(y)) then return end
    p.wtX, p.wtY = x / UIParent:GetWidth(), y / UIParent:GetHeight()
end

-- Size the frame and the bar (the frame also holds the icon rows).
local function Layout()
    local w, h, size = W.Width(), W.Height(), W.IconSize()
    local side = IconSide()
    local rows = side == "none" and 0 or (size * 2 + 7)
    holder:SetSize(w, h + rows)
    track:ClearAllPoints()
    track:SetSize(w, h)
    if side == "below" then
        track:SetPoint("TOP", holder, "TOP", 0, 0)
    else
        track:SetPoint("BOTTOM", holder, "BOTTOM", 0, 0)
    end
    local border = On("wtBorder")
    track.edge:SetShown(border)
end

local function Make()
    holder = CreateFrame("Frame", "WarlockHudWrackTimeline", UIParent)
    holder:SetFrameStrata("MEDIUM")
    holder:SetMovable(true)
    holder:SetClampedToScreen(true)
    holder:EnableMouse(false)
    track = CreateFrame("Frame", nil, holder)
    track:EnableMouse(false)
    track.back = track:CreateTexture(nil, "BACKGROUND", nil, 0)
    track.back:SetAllPoints(track)
    track.back:SetColorTexture(0.04, 0.03, 0.06, 0.85)
    track.edge = track:CreateTexture(nil, "BACKGROUND", nil, -8)
    track.edge:SetPoint("TOPLEFT", track, "TOPLEFT", -1, 1)
    track.edge:SetPoint("BOTTOMRIGHT", track, "BOTTOMRIGHT", 1, -1)
    track.edge:SetColorTexture(0, 0, 0, 1)
    top = CreateFrame("Frame", nil, holder)
    top:SetAllPoints(holder)
    top:EnableMouse(false)
    top:SetFrameLevel(track:GetFrameLevel() + 3)
    Layout()
    Place()
    holder:Hide()

    mover = CreateFrame("Button", nil, UIParent)
    mover:SetAllPoints(holder)
    mover:SetFrameStrata("DIALOG")
    mover:EnableMouse(true)
    mover:RegisterForDrag("LeftButton")
    local shade = mover:CreateTexture(nil, "BACKGROUND")
    shade:SetAllPoints(mover)
    shade:SetColorTexture(0, 0.65, 0.85, 0.25)
    local label = mover:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("BOTTOM", mover, "TOP", 0, 4)
    label:SetText("Grimoire Wrack timeline")
    mover:SetScript("OnDragStart", function()
        if not InCombatLockdown() and WarlockHudPlace then WarlockHudPlace.Begin(holder, "CENTER") end
    end)
    mover:SetScript("OnDragStop", function()
        if WarlockHudPlace then WarlockHudPlace.Stop() end
        holder:StopMovingOrSizing()
        SavePosition()
    end)
    mover:Hide()
    if WarlockHudPlace and WarlockHudPlace.Register then
        WarlockHudPlace.Register("wracktimeline", mover, holder)
    end
end

---------------------------------------------------------------------------
-- Driver: what to show this frame.
---------------------------------------------------------------------------
local function TestState(now)
    local CT = WarlockHudCastTicks
    if not testStart or now - testStart >= TEST_LOOP then testStart = now end
    local s = CT.Sample(testStart)
    -- A pushback hit 3.5 sec in takes 0.8 sec off.
    if now >= testStart + 3.5 then s.finish = s.finish - 0.8 end
    return s
end

local function Update()
    if not holder then return end
    local now = GetTime()
    local CT = WarlockHudCastTicks
    local editing = WarlockHudPlace and WarlockHudPlace.Editing and WarlockHudPlace.Editing()
        and not InCombatLockdown()
    mover:SetShown((editing and Enabled()) and true or false)
    if not (Enabled() and CT and CT.BonusTicks) then holder:Hide() return end

    local live = CT.Channel()
    if live and not live.wrack then live = nil end
    if live then
        state, stoppedAt, lastLive = live, nil, live
        Draw(live, now, false)
        holder:SetAlpha(1)
        holder:Show()
        return
    end
    if lastLive then
        -- Wrack just stopped: stay a moment, showing where it ended.
        stoppedAt = stoppedAt or now
        if now - stoppedAt < LINGER then
            Draw(lastLive, math.min(stoppedAt, lastLive.finish), true)
            holder:SetAlpha(1 - (now - stoppedAt) / LINGER * 0.6)
            holder:Show()
            return
        end
        lastLive, stoppedAt = nil, nil
        holder:SetAlpha(1)
    end
    if (W.testing or editing) and not InCombatLockdown() then
        local s = TestState(now)
        Draw(s, math.min(now, s.finish + W.Lookahead()), false)
        holder:SetAlpha(1)
        holder:Show()
        return
    end
    testStart = nil
    holder:Hide()
end

local function Run()
    if poll then return end
    poll = CreateFrame("Frame")
    local wait = 0
    poll:SetScript("OnUpdate", function(_, elapsed)
        wait = wait + elapsed
        if wait < 0.03 then return end
        wait = 0
        Update()
    end)
end

function W.Refresh()
    if not holder then Make() end
    if not InCombatLockdown() then Layout() end
    Update()
end

function W.ResetPosition()
    local p = Profile()
    if p then p.wtX, p.wtY = nil, nil end
    if holder and not InCombatLockdown() then Place() end
end

function W.SetTesting(on)
    if on and InCombatLockdown() then
        print("|cff9482c9Grimoire:|r the Wrack timeline test can't start in combat.")
        return
    end
    W.testing = on and true or false
    testStart = nil
    if not Enabled() and W.testing then
        print("|cff9482c9Grimoire:|r the Wrack timeline is off (Cast Bar settings, Wrack timeline).")
    end
    W.Refresh()
end
function W.ToggleTesting() W.SetTesting(not W.testing) end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        W.Refresh()
        Run()
    elseif event == "PLAYER_REGEN_DISABLED" then
        W.testing = false
    end
end)

SLASH_WARLOCKHUDWRACK1 = "/grimwrack"
SlashCmdList.WARLOCKHUDWRACK = function(message)
    message = strtrim and strtrim(message or ""):lower() or ""
    if message == "reset" then
        W.ResetPosition()
        print("|cff9482c9Grimoire:|r Wrack timeline moved back to its place.")
        return
    end
    W.ToggleTesting()
    print("|cff9482c9Grimoire:|r Wrack timeline test " .. (W.testing and "on" or "off")
        .. ". /grim move to place it; /grimwrack reset puts it back.")
end
