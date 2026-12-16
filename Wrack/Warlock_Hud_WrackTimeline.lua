-- Wrack channel bar (code name: the Wrack timeline): a bar just for Wrack's
-- 6 second channel, in the cast bar's place while you channel it.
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
local ELBOW = 5           -- leader lines bend this far above the bar
local LIFT = 11           -- icons sit this far above the bar
local FILL = { 0.46, 0.27, 0.78 }
local GOLD = { 1, 0.82, 0.2 }
local EMBER = { 1, 0.42, 0.24 }
local ICONS = {
    agony = "Interface\\Icons\\Spell_Shadow_CurseOfSargeras",
    corruption = "Interface\\Icons\\Spell_Shadow_AbominationExplosion",
    siphon = "Interface\\Icons\\Spell_Shadow_Requiem",
}

local holder, track, top, mover, poll
local big -- above everything: the big time-left number
local win -- the windows, over the bar's marks (below the icons and the countdown)
local state, stoppedAt, lastLive -- what is drawn, and when it stopped
local testStart                  -- the test sample, while it runs
local testNightfall = false      -- every other test run has Nightfall up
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
    local CT = WarlockHudCastTicks
    return p and (not (CT and CT.Where) or CT.Where() ~= "castbar")
        and (not (WarlockHudAPI and WarlockHudAPI.IsAddonEnabled) or WarlockHudAPI.IsAddonEnabled())
end
-- Stacked on Grimoire's cast bar: while it is on, the timeline takes the
-- cast bar's exact place (its bar, and Wrack's icon over its spell icon)
-- and the cast bar hides while the timeline shows. Returns the cast bar.
local function RealStack()
    local cb = WarlockHudCastBar
    local f = cb and cb.Frame and cb.Frame()
    if f and f.bar and f.barW and f.barH and f.barW > 20 then return f end
end
-- The settings preview draws as a bar of its own (never stacked).
local previewing = false
local function Stack()
    if previewing then return nil end
    return RealStack()
end
W.Stack = Stack

-- The bar's width: the cast bar's bar while stacked on it; otherwise the
-- cast bar's width (less room for Wrack's icon) while "Match the cast
-- bar's width" is on, or its own.
function W.Width()
    local stack = RealStack()
    if stack then return stack.barW end
    local p = Profile()
    if p and p.wtMatchCastBar ~= false then
        local cast = math.max(60, math.min(600, tonumber(p.cbWidth) or 240))
        return math.max(100, cast - (Num("wtHeight", 16, 8, 32) + 7))
    end
    return Num("wtWidth", 300, 160, 600)
end
function W.Height()
    local stack = RealStack()
    if stack then return stack.barH end
    return Num("wtHeight", 16, 8, 32)
end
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

local wrackTexture
function W.WrackTexture()
    if wrackTexture then return wrackTexture end
    local CT = WarlockHudCastTicks
    if C_Spell and C_Spell.GetSpellTexture and CT and CT.WrackID then
        local ok, value = pcall(C_Spell.GetSpellTexture, CT.WrackID)
        if ok and Plain(value) and value then wrackTexture = value end
    end
    return wrackTexture or "Interface\\Icons\\Spell_Shadow_AbominationExplosion"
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
local pools = { lines = {}, bands = {}, texts = {}, icons = {}, hatches = {}, wins = {}, wintexts = {} }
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
local function EdgePiece()
    local tex = Take("hatches", function() return track:CreateTexture(nil, "ARTWORK", nil, 3) end)
    tex:ClearAllPoints()
    return tex
end
-- On the windows' layer, over the tick lines, fill and strips.
local function WinTex(layer, sub)
    local tex = Take("wins", function() return win:CreateTexture(nil, "ARTWORK") end)
    tex:SetDrawLayer(layer or "ARTWORK", sub or 0)
    tex:ClearAllPoints()
    return tex
end
local function WinEdge() return WinTex("OVERLAY", 1) end
local function WinText(size)
    local text = Take("wintexts", function()
        local fs = win:CreateFontString(nil, "OVERLAY")
        fs:SetShadowOffset(1, -1)
        fs:SetShadowColor(0, 0, 0, 1)
        return fs
    end)
    text:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size or 10, "THICKOUTLINE")
    text:ClearAllPoints()
    return text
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
    icon.label:SetFontObject(GameFontHighlightSmall)
    icon.tex:SetVertexColor(1, 1, 1, 1)
    return icon
end

---------------------------------------------------------------------------
-- Icons in one row: each wants to sit at its tick (item.x). Icons closer
-- than `gap` join a group, laid side by side and centred on the average of
-- where they want to be, kept between lo and hi. Sets item.at.
---------------------------------------------------------------------------
function W.Spread(items, gap, lo, hi)
    table.sort(items, function(a, b) return a.x < b.x end)
    local groups = {}
    for _, item in ipairs(items) do
        groups[#groups + 1] = { item }
        while true do
            -- Centre the last group on where its icons want to be.
            local last = groups[#groups]
            local sum = 0
            for i, member in ipairs(last) do sum = sum + member.x - (i - 1) * gap end
            last.at = math.max(lo, math.min(hi - (#last - 1) * gap, sum / #last))
            -- Merge it into the group before while they run into each other.
            local prev = groups[#groups - 1]
            if not prev or last.at - (prev.at + (#prev - 1) * gap) >= gap then break end
            for _, member in ipairs(last) do prev[#prev + 1] = member end
            groups[#groups] = nil
        end
    end
    for _, group in ipairs(groups) do
        for i, member in ipairs(group) do member.at = group.at + (i - 1) * gap end
    end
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
    local icons = {}
    local playT = math.min(now, finish)

    -- Wrack itself gets the bar's dark back; past its end (the lookahead)
    -- is a thin grey strip only, so the bar plainly stops where Wrack ends.
    track.back:ClearAllPoints()
    do
        local x1, x2 = X(t0), X(finish)
        track.back:SetPoint("TOPLEFT", track, "TOPLEFT", math.min(x1, x2), 0)
        track.back:SetPoint("BOTTOMRIGHT", track, "BOTTOMLEFT", math.max(math.max(x1, x2), math.min(x1, x2) + 1), 0)
    end
    track.edge:SetShown(false)
    if On("wtBorder") then
        track.edge:ClearAllPoints()
        track.edge:SetPoint("TOPLEFT", track.back, "TOPLEFT", -1, 1)
        track.edge:SetPoint("BOTTOMRIGHT", track.back, "BOTTOMRIGHT", 1, -1)
        track.edge:Show()
    end
    if look > 0 then
        local band = Band()
        band:SetDrawLayer("BACKGROUND", 2)
        band:SetColorTexture(0.45, 0.45, 0.5, 0.35)
        local thin = math.max(2, math.floor(h / 4))
        local mid = -math.floor((h - thin) / 2)
        Span(band, finish, t1, mid, h + mid - thin)
    end
    -- The fill: by default the time left, draining from the end of Wrack
    -- toward the playhead, so its length is how long Wrack has to go.
    -- (wtFill = "gone": the channel so far instead.)
    local drain = (Profile() or {}).wtFill ~= "gone"
    local fill = Band()
    fill:SetDrawLayer("ARTWORK", 0)
    if drain then
        Gradient(fill, FILL[1], FILL[2], FILL[3], reversed and 0.6 or 1, reversed and 1 or 0.6)
        if not frozen then Span(fill, playT, finish) else fill:Hide() end
    else
        if reversed then
            Gradient(fill, FILL[1], FILL[2], FILL[3], 0.95, 0.55)
        else
            Gradient(fill, FILL[1], FILL[2], FILL[3], 0.55, 0.95)
        end
        Span(fill, t0, playT)
    end
    -- The last global cooldown of Wrack in red: once the playhead is in it,
    -- there is no time left for anything but letting Wrack finish.
    if not frozen and finish > now then
        local gcd = CT.GCD or 1.5
        local last = Band()
        last:SetDrawLayer("OVERLAY", 1)
        local inLast = now >= finish - gcd
        last:SetColorTexture(1, 0.22, 0.18, inLast and 1 or 0.7)
        -- A red strip along the top edge (the white time-left strip runs along
        -- the bottom), so windows under it keep their own colour.
        Span(last, math.max(now, finish - gcd), finish, 0, h - math.max(3, math.floor(h / 4)))
    end
    -- Time pushback took off.
    if On("wtPushback") and finish < s.firstFinish - 0.05 then
        local lost = Band()
        lost:SetDrawLayer("ARTWORK", 1)
        lost:SetColorTexture(EMBER[1], EMBER[2], EMBER[3], 0.35)
        Span(lost, finish, s.firstFinish)
    end

    local ticks = CT.BonusTicks(s, look + 0.05)

    -- Windows to spend a global cooldown in.
    if On("wrackGaps") then
        local gaps = CT.Gaps(s, ticks)
        local nightfall = On("wrackNightfall") and CT.Nightfall(s)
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
                -- The window sits over everything on the bar (fill, tick
                -- lines, strips): a dark base, its own colour, an outline and
                -- FREE, so it can't be missed.
                local from = math.max(gap[1], now)
                local base = WinTex("BACKGROUND", 0)
                base:SetColorTexture(0.03, 0.02, 0.05, 0.95)
                Span(base, from, gap[2])
                local band = WinTex("ARTWORK", 0)
                band:SetColorTexture(c[1], c[2], c[3], inside and 0.7 or 0.5)
                Span(band, from, gap[2])
                CT.Outline(WinEdge, track, X(from), X(gap[2]), h, math.min(1, c[1] + 0.2),
                    math.min(1, c[2] + 0.2), math.min(1, c[3] + 0.2), 1)
                local width = math.abs(X(gap[2]) - X(from))
                if width > 22 then
                    local text = WinText(math.max(9, math.min(14, h - 2)))
                    if width > 58 then
                        text:SetText(string.format("FREE %.1f", gap[2] - from))
                    else
                        text:SetText("FREE")
                    end
                    text:SetTextColor(1, 1, 1, 1)
                    text:SetPoint("CENTER", track, "LEFT", (X(from) + X(gap[2])) / 2, 0)
                end
                -- The playhead stays visible inside the window.
                if inside then
                    local head = WinTex("OVERLAY", 2)
                    head:SetColorTexture(1, 1, 1, 1)
                    head:SetWidth(2)
                    head:SetPoint("TOP", track, "TOPLEFT", X(now), 4)
                    head:SetPoint("BOTTOM", track, "BOTTOMLEFT", X(now), -4)
                end
                -- The Nightfall sound, once, as its window opens.
                if gold and inside and Profile().wtNightfallSound == true
                    and soundFor ~= gap[1] and not frozen and not previewing then
                    soundFor = gap[1]
                    if WarlockHudAlertSound then
                        WarlockHudAlertSound.RaidWarning()
                    elseif PlaySound then
                        pcall(PlaySound, (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959, "Master")
                    end
                end
            end
        end
        if nightfall and nextGap and IconSide() ~= "none" then
            -- Big, over the middle of the gold window: cast the free Shadow Bolt here.
            icons[#icons + 1] = { x = (X(math.max(nextGap[1], now)) + X(nextGap[2])) / 2, color = GOLD, alpha = 1, scale = 1.7,
                edgeAlpha = 0.75 + 0.25 * math.sin(now * 5), texture = CT.NightfallTexture(),
                label = "", nightfall = true }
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

    -- Bonus ticks: a mark in the DoT's colour, and its icon in one row over
    -- the bar. Icons that would overlap sit side by side, centred over their
    -- ticks, each joined to its tick by a bent leader line.
    local side = IconSide()
    local landed, due, lostCount, after = 0, 0, 0, 0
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
        -- Each bonus tick's DoT icon: off unless turned on (Bonus tick icons);
        -- the mark's colour already says which DoT it is.
        if side ~= "none" and (Profile() or {}).wtTickIcons == true then
            icons[#icons + 1] = { x = x, color = c, alpha = alpha, texture = DotIcon(tick.dot),
                label = close and "!" or (tick.stage and On("wrackAgonyStages") and tostring(tick.stage)) or "" }
        end
    end
    -- A DoT that runs out before Wrack ends: never let it drop to finish the
    -- channel. Its expiry gets a red line, and the last window it can be
    -- recast in (or now, if none is left) its icon in a red frame.
    if On("wtExpiring") and not frozen then
        local gcd = CT.GCD or 1.5
        local gaps = CT.Gaps(s, ticks)
        for _, dot in ipairs(CT.Dots or {}) do
            local entry = CT.DotsOf and CT.DotsOf(s)
            entry = entry and entry[dot.key]
            local ends = entry and entry.cast and entry.lasts and (entry.cast + entry.lasts)
            if ends and ends > now and ends < finish then
                local line = Line("OVERLAY", 2)
                line:SetColorTexture(1, 0.2, 0.15, 1)
                line:SetWidth(2)
                line:SetPoint("TOP", track, "TOPLEFT", X(ends), 3)
                line:SetPoint("BOTTOM", track, "BOTTOMLEFT", X(ends), -3)
                local at
                for _, gap in ipairs(gaps) do
                    if gap[2] > now and math.max(gap[1], now) + gcd <= ends then at = gap end
                end
                local x
                if at then
                    x = (X(math.max(at[1], now)) + X(at[2])) / 2
                else
                    x = X(now)
                end
                if side ~= "none" then
                    icons[#icons + 1] = { x = x, color = { 1, 0.2, 0.15 }, alpha = 1, texture = DotIcon(dot),
                        label = "", nightfall = true }
                end
            end
        end
    end
    if side ~= "none" and #icons > 0 then
        local size = W.IconSize()
        W.Spread(icons, size + 2, size / 2, w - size / 2)
        local below = side == "below"
        local sign = below and -1 or 1
        local edgePoint = below and "BOTTOMLEFT" or "TOPLEFT"
        local function Seg(color, alpha, x1, y1, x2, y2)
            local seg = Line("ARTWORK", 3)
            seg:SetColorTexture(color[1], color[2], color[3], 0.85 * alpha)
            seg:SetPoint("BOTTOMLEFT", track, edgePoint, math.min(x1, x2) - 0.5, sign > 0 and math.min(y1, y2) or -math.max(y1, y2))
            seg:SetPoint("TOPRIGHT", track, edgePoint, math.max(x1, x2) + 0.5, sign > 0 and math.max(y1, y2) or -math.min(y1, y2))
        end
        for _, item in ipairs(icons) do
            local icon = Icon()
            icon:SetSize(size * (item.scale or 1), size * (item.scale or 1))
            icon:SetFrameLevel(track:GetFrameLevel() + (item.nightfall and 6 or 4))
            icon.edge:SetColorTexture(item.color[1], item.color[2], item.color[3], item.edgeAlpha or 1)
            icon.tex:SetTexture(item.texture)
            icon:SetAlpha(item.alpha)
            icon.label:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", math.max(9, size - 3), "THICKOUTLINE")
            icon.label:SetText(item.label)
            icon.label:SetTextColor(1, 1, 1, 1)
            if below then
                icon:SetPoint("TOP", track, "BOTTOMLEFT", item.at, -LIFT)
            else
                icon:SetPoint("BOTTOM", track, "TOPLEFT", item.at, LIFT)
            end
            -- The leader: up from the tick, across, and up to the icon.
            if math.abs(item.at - item.x) < 1 then
                Seg(item.color, item.alpha, item.x, 0, item.x, LIFT)
            else
                Seg(item.color, item.alpha, item.x, 0, item.x, ELBOW)
                Seg(item.color, item.alpha, item.x, ELBOW - 1, item.at, ELBOW)
                Seg(item.color, item.alpha, item.at, ELBOW, item.at, LIFT)
            end
        end
    end

    -- Wrack's end, the playhead and the numbers.
    local endLine = Line("OVERLAY", 3)
    endLine:SetColorTexture(1, 1, 1, 1)
    endLine:SetWidth(3)
    endLine:SetPoint("TOP", track, "TOPLEFT", X(finish), 5)
    endLine:SetPoint("BOTTOM", track, "BOTTOMLEFT", X(finish), -5)
    local head = Line("OVERLAY", 4)
    head:SetColorTexture(1, 1, 1, frozen and 0.4 or 1)
    head:SetWidth(2)
    head:SetPoint("TOP", track, "TOPLEFT", X(now), 4)
    head:SetPoint("BOTTOM", track, "BOTTOMLEFT", X(now), -4)

    local fontSize = math.max(9, math.min(13, h - 2))
    -- Wrack's icon at the start edge, the time left inside the far end.
    local wrackIcon = Icon()
    wrackIcon:SetSize(h + 4, h + 4)
    wrackIcon:SetFrameLevel(track:GetFrameLevel() + 4)
    wrackIcon.edge:SetColorTexture(0, 0, 0, 1)
    wrackIcon.tex:SetTexture(W.WrackTexture())
    wrackIcon.label:SetText("")
    local stack = Stack()
    if stack and stack.iconFrame and stack.iconFrame:IsShown() then
        -- Stacked: over the cast bar's spell icon.
        wrackIcon:SetAllPoints(stack.iconFrame)
    elseif stack then
        wrackIcon:Hide()
    elseif reversed then
        wrackIcon:SetPoint("LEFT", track, "RIGHT", 3, 0)
    else
        wrackIcon:SetPoint("RIGHT", track, "LEFT", -3, 0)
    end
    -- Time left, made plain: a bright strip along the bar's bottom edge from
    -- the playhead to Wrack's end, and the seconds left in big type.
    if On("wtLeftStrip") and not frozen and finish > now then
        local strip = Band()
        strip:SetDrawLayer("OVERLAY", 1)
        strip:SetColorTexture(1, 1, 1, 0.95)
        Span(strip, now, finish, -(h - math.max(2, math.floor(h / 5))), 0)
    end
    big.text:Hide()
    local countText -- the countdown, when it sits past the far end
    if On("wtCountdown") then
        local p = Profile() or {}
        local at = p.wtCountdownAt
        if at ~= "icon" and at ~= "bar" then at = "end" end
        local onIcon = at == "icon" and wrackIcon:IsShown() and wrackIcon:GetNumPoints() > 0
        if at == "icon" and not onIcon then at = "end" end
        local size = Num("wtCountdownSize", 22, 10, 40)
        local left = math.max(0, finish - now)
        local text = big.text
        text:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, "THICKOUTLINE")
        text:ClearAllPoints()
        if frozen then
            text:SetText(now < finish - 0.1 and "stopped" or "done")
            text:SetTextColor(0.8, 0.8, 0.85, 0.9)
            text:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", math.max(9, math.floor(size * 0.6)), "OUTLINE")
        else
            text:SetText(left >= 10 and string.format("%d", left) or string.format("%.1f", left))
            if left <= (WarlockHudCastTicks.GCD or 1.5) then text:SetTextColor(1, 0.3, 0.25, 1)
            else text:SetTextColor(1, 1, 1, 1) end
        end
        if at == "icon" then
            wrackIcon.tex:SetVertexColor(0.45, 0.45, 0.45, 1)
            text:SetPoint("CENTER", wrackIcon, "CENTER", 0, 0)
        elseif at == "bar" then
            text:SetPoint("CENTER", track, "CENTER", 0, 0)
        elseif reversed then
            text:SetPoint("RIGHT", track, "LEFT", -6, 0)
            countText = text
        else
            text:SetPoint("LEFT", track, "RIGHT", 6, 0)
            countText = text
        end
        text:Show()
    end
    if On("wrackCount") then
        local text = Text(fontSize)
        local line = landed .. "/" .. (landed + due)
        if lostCount > 0 then line = line .. " |cffff6b3d-" .. lostCount .. "|r" end
        if after > 0 then line = line .. " |cffffbf40+" .. after .. "|r" end
        text:SetText(line)
        text:SetTextColor(1, 1, 1, 1)
        if countText then
            text:SetPoint(reversed and "RIGHT" or "LEFT", countText, reversed and "LEFT" or "RIGHT", reversed and -8 or 8, 0)
        elseif reversed then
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
    local rows = side == "none" and 0 or (LIFT + size + 2)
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
    -- Stacked: the bar sits exactly on the cast bar's bar.
    local stack = Stack()
    if stack then
        holder:ClearAllPoints()
        if side == "below" then
            holder:SetPoint("TOPLEFT", stack.bar, "TOPLEFT", 0, 0)
        else
            holder:SetPoint("BOTTOMLEFT", stack.bar, "BOTTOMLEFT", 0, 0)
        end
        holder:SetFrameLevel(stack:GetFrameLevel() + 5)
    elseif holder.stacked then
        Place()
    end
    holder.stacked = stack and true or false
end

local function MakeBig(parent, base)
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints(parent)
    f:EnableMouse(false)
    f:SetFrameLevel(base + 8)
    f.text = f:CreateFontString(nil, "OVERLAY")
    f.text:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 20, "THICKOUTLINE")
    f.text:SetShadowOffset(2, -2)
    f.text:SetShadowColor(0, 0, 0, 1)
    f.text:Hide()
    return f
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
    big = MakeBig(holder, track:GetFrameLevel())
    win = CreateFrame("Frame", nil, holder)
    win:SetAllPoints(holder)
    win:EnableMouse(false)
    win:SetFrameLevel(track:GetFrameLevel() + 5)
    Place()
    Layout()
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
    label:SetText("Grimoire Wrack channel bar")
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
    if not testStart or now - testStart >= TEST_LOOP then
        testNightfall = testStart ~= nil and not testNightfall
        testStart = now
    end
    local s = CT.Sample(testStart)
    -- A pushback hit 3.5 sec in takes 0.8 sec off.
    if now >= testStart + 3.5 then s.finish = s.finish - 0.8 end
    -- Every other run has Nightfall up, so the window shows in its own
    -- colour one run and Nightfall gold the next.
    s.nightfall = testNightfall
    -- Siphon Life runs out 5.5 sec in, before Wrack ends: shows the refresh cue.
    if s.dots and s.dots.siphon then s.dots.siphon.lasts = 22.3 end
    return s
end

-- Another cast or channel on the go (the cast bar should show it).
local function OtherCast()
    for _, info in ipairs({ UnitCastingInfo, UnitChannelInfo }) do
        if info then
            local ok, name = pcall(info, "player")
            if ok and name ~= nil then return true end
        end
    end
    return false
end

-- What the timeline shows now: true when it is up.
local function Show(now, editing, stack)
    local CT = WarlockHudCastTicks
    if not (Enabled() and CT and CT.BonusTicks) then return false end
    local live = CT.Channel()
    if live and not live.wrack then live = nil end
    if live then
        state, stoppedAt, lastLive = live, nil, live
        Draw(live, now, false)
        holder:SetAlpha(1)
        return true
    end
    if lastLive then
        -- Wrack just stopped: stay a moment, showing where it ended (not
        -- over another cast, when stacked on the cast bar).
        stoppedAt = stoppedAt or now
        if now - stoppedAt < LINGER and not (stack and OtherCast()) then
            Draw(lastLive, math.min(stoppedAt, lastLive.finish), true)
            holder:SetAlpha(1 - (now - stoppedAt) / LINGER * 0.6)
            return true
        end
        lastLive, stoppedAt = nil, nil
        holder:SetAlpha(1)
    end
    -- The sample: the test, or move mode (stacked, the cast bar's handle
    -- moves both, so the cast bar shows then).
    if (W.testing or (editing and not stack)) and not InCombatLockdown() then
        local s = TestState(now)
        Draw(s, math.min(now, s.finish + W.Lookahead()), false)
        holder:SetAlpha(1)
        return true
    end
    testStart = nil
    return false
end

local covered = false
local function Update()
    if not holder then return end
    local stack = Stack()
    -- Sizes can change from other pages (the cast bar's size): lay out again.
    if not InCombatLockdown() then
        local sig = W.Width() .. ":" .. W.Height() .. ":" .. W.IconSize() .. ":" .. IconSide() .. ":"
            .. tostring(On("wtBorder")) .. ":" .. tostring(stack and true or false)
        if sig ~= holder.sig then holder.sig = sig; Layout() end
    end
    local editing = WarlockHudPlace and WarlockHudPlace.Editing and WarlockHudPlace.Editing()
        and not InCombatLockdown()
    mover:SetShown((editing and Enabled() and not stack) and true or false)
    local shown = Show(GetTime(), editing, stack)
    holder:SetShown(shown)
    -- Stacked: the cast bar steps aside while the timeline is up.
    local cover = shown and stack and true or false
    if cover ~= covered then
        covered = cover
        local cb = WarlockHudCastBar
        if cb and cb.SetCovered then cb.SetCovered(cover) end
    end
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
    if holder and not InCombatLockdown() then Place(); Layout() end
end

function W.SetTesting(on)
    if on and InCombatLockdown() then
        print("|cff9482c9Grimoire:|r the Wrack channel bar test can't start in combat.")
        return
    end
    W.testing = on and true or false
    testStart = nil
    if not Enabled() and W.testing then
        print("|cff9482c9Grimoire:|r the Wrack channel bar is off (Grimoire settings, Wrack: Wrack shows on).")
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
        print("|cff9482c9Grimoire:|r Wrack channel bar moved back to its place.")
        return
    end
    W.ToggleTesting()
    print("|cff9482c9Grimoire:|r Wrack channel bar test " .. (W.testing and "on" or "off")
        .. ". /grim move to place it; /grimwrack reset puts it back.")
end

---------------------------------------------------------------------------
-- Settings preview: a Wrack channel bar of its own inside a frame (the Wrack
-- settings page), running the sample Wrack over and over with the current
-- settings, so a change shows at once.
---------------------------------------------------------------------------
function W.NewPreview(parent)
    local v = { pools = { lines = {}, bands = {}, texts = {}, icons = {}, hatches = {}, wins = {}, wintexts = {} }, used = {} }
    v.holder = CreateFrame("Frame", nil, parent)
    v.holder:EnableMouse(false)
    v.track = CreateFrame("Frame", nil, v.holder)
    v.track:EnableMouse(false)
    v.track.back = v.track:CreateTexture(nil, "BACKGROUND", nil, 0)
    v.track.back:SetAllPoints(v.track)
    v.track.back:SetColorTexture(0.04, 0.03, 0.06, 0.85)
    v.track.edge = v.track:CreateTexture(nil, "BACKGROUND", nil, -8)
    v.track.edge:SetPoint("TOPLEFT", v.track, "TOPLEFT", -1, 1)
    v.track.edge:SetPoint("BOTTOMRIGHT", v.track, "BOTTOMRIGHT", 1, -1)
    v.track.edge:SetColorTexture(0, 0, 0, 1)
    v.top = CreateFrame("Frame", nil, v.holder)
    v.top:SetAllPoints(v.holder)
    v.top:EnableMouse(false)
    v.top:SetFrameLevel(v.track:GetFrameLevel() + 3)
    v.big = MakeBig(v.holder, v.track:GetFrameLevel())
    v.win = CreateFrame("Frame", nil, v.holder)
    v.win:SetAllPoints(v.holder)
    v.win:EnableMouse(false)
    v.win:SetFrameLevel(v.track:GetFrameLevel() + 5)
    -- Runs while shown.
    local wait = 0
    v.holder:SetScript("OnUpdate", function(_, elapsed)
        wait = wait + elapsed
        if wait < 0.03 then return end
        wait = 0
        W.DrawPreview(v)
    end)
    return v
end

-- Lay out and draw one moment of the sample on a preview, with the live
-- settings. Drawing borrows the module's frames for the call.
function W.DrawPreview(v)
    local saved = { holder, track, top, pools, used, big, win }
    holder, track, top, pools, used, big, win = v.holder, v.track, v.top, v.pools, v.used, v.big, v.win
    previewing = true
    local ok, err = pcall(function()
        local w, h, size = W.Width(), W.Height(), W.IconSize()
        local side = IconSide()
        local rows = side == "none" and 0 or (LIFT + size + 2)
        holder:SetSize(w, h + rows)
        track:ClearAllPoints()
        track:SetSize(w, h)
        if side == "below" then
            track:SetPoint("TOP", holder, "TOP", 0, 0)
        else
            track:SetPoint("BOTTOM", holder, "BOTTOM", 0, 0)
        end
        track.edge:SetShown(On("wtBorder"))
        local now = GetTime()
        if not v.start or now - v.start >= TEST_LOOP then
            v.nightfall = v.start ~= nil and not v.nightfall
            v.start = now
        end
        local s = WarlockHudCastTicks.Sample(v.start)
        if not v.clean and now >= v.start + 3.5 then s.finish = s.finish - 0.8 end
        s.nightfall = v.nightfall -- every other run: window colour, then Nightfall gold
        if s.dots and s.dots.siphon then s.dots.siphon.lasts = 22.3 end -- runs out before Wrack ends
        Draw(s, math.min(now, s.finish + W.Lookahead()), false)
    end)
    previewing = false
    holder, track, top, pools, used, big, win = saved[1], saved[2], saved[3], saved[4], saved[5], saved[6], saved[7]
    if not ok and not v.warned then
        v.warned = true
        geterrorhandler()(err)
    end
end
