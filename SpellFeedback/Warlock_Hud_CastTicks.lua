-- Cast bar ticks for channels, and a guide to Wrack's bonus ticks.
--
-- The marks go on Grimoire's own cast bar (CastBar/Warlock_Hud_CastBar.lua)
-- while it is on. With it off, they are laid over every other player cast
-- bar that could be showing the channel: EllesmereUI's Resource Bars cast
-- bar, its Player frame cast bar, and the game's. A hidden bar hides its own
-- marks, so whichever one is in use shows them. They are plain textures on a
-- frame of Grimoire's; no bar is changed. docs/WRACK.md explains every mark.
--
-- Channel ticks. A channel deals its damage in equal steps, so tick i of n
-- lands i/n of the way through the channel as it was first cast, whatever
-- the haste. The bar drains as the channel runs, so the mark for a tick sits
-- where the bar's edge will be at that moment. A pushback hit shortens the
-- channel but leaves the ticks at their times: the bar's end moves in, the
-- marks move with it, and a tick the channel no longer reaches goes. The
-- last tick before the end is gold.
--
-- Wrack (WoW: Forever). While you channel Wrack on a mob, your Corruption,
-- Siphon Life and Bane of Agony on it tick again halfway between their usual
-- ticks. The mob's auras are hidden in a fight, so each DoT is timed from
-- your own cast of it: it ticks every `every` seconds from the cast, for
-- `lasts` seconds, and a recast starts it over. Over Wrack's bar:
--   bonus marks  a mark for each bonus tick in its DoT's colour, dimmed once
--                it has landed; Bane of Agony's show its stage (1 to 3);
--   close calls  a bonus tick within 0.1 sec of Wrack's end, either side,
--                is yellow with "!": the server's timing decides it;
--   past the end a stub past the bar's end shows bonus ticks due in the
--                second after Wrack ends, lost unless you recast in time;
--   gaps         a band over each stretch of at least a global cooldown
--                with no bonus tick (none in Wrack's own global cooldown),
--                fading towards the tick that closes it, with the seconds
--                left in it;
--   Nightfall    while Shadow Bolt is instant, its icon sits over the next
--                gap and that gap turns gold;
--   count        bonus ticks landed / due by the bar, and in ember how many
--                pushback cost.
-- Timing comes from your casts only, so a resisted or dispelled DoT still
-- shows its ticks until it would have run out.

WarlockHudCastTicks = {}
local M = WarlockHudCastTicks

local WRACK_ID = 1316697
local GCD = 1.5
local CLOSE = 0.1      -- a bonus tick this near Wrack's end is a close call
local PAST_END = 1.0   -- how far past Wrack's end to look for bonus ticks
local NIGHTFALL_ID = 17941
local NIGHTFALL_LASTS = 10
local SHADOW_BOLT_IDS = { 686, 695, 705, 1088, 1106, 7641, 11659, 11660, 11661, 25307 }

-- Channels and their ticks. Spell IDs first; names cover ranks not listed.
local CHANNELS, CHANNEL_NAMES = {}, {}
for _, entry in ipairs({
    { "Drain Life", 5, { 689, 699, 709, 7651, 11699, 11700 } },
    { "Drain Mana", 5, { 5138, 6226, 11703, 11704 } },
    { "Drain Soul", 5, { 1120, 8288, 8289, 11675 } },
    { "Health Funnel", 10, { 755, 3698, 3699, 3700, 11693, 11694, 11695 } },
    { "Hellfire", 15, { 1949, 11683, 11684 } },
    { "Rain of Fire", 4, { 5740, 6219, 11677, 11678, 27212 } },
    { "Wrack", 6, { WRACK_ID } },
}) do
    CHANNEL_NAMES[entry[1]] = entry[2]
    for _, id in ipairs(entry[3]) do CHANNELS[id] = entry[2] end
end
M.Channels = CHANNELS

-- The DoTs Wrack speeds up. ranks: shorter early ranks (seconds).
local DOTS = {
    { key = "agony", name = "Bane of Agony", every = 2, lasts = 24, color = { 0.78, 0.86, 0.26 }, stages = true },
    { key = "corruption", name = "Corruption", every = 3, lasts = 18, color = { 0.66, 0.38, 1 },
      ranks = { [172] = 12, [6222] = 15 } },
    { key = "siphon", name = "Siphon Life", every = 3, lasts = 30, color = { 0.36, 0.88, 0.52 } },
}
M.Dots = DOTS
M.WrackID = WRACK_ID
local DOT_BY_ID = {}
local function LoadDotIDs()
    local spells = WarlockHudEffects and WarlockHudEffects.Spells
    if type(spells) ~= "table" then return end
    for _, dot in ipairs(DOTS) do
        for _, spell in ipairs(spells) do
            if spell.name == dot.name then
                for _, id in ipairs(spell.ids) do DOT_BY_ID[id] = dot end
            end
        end
    end
end
LoadDotIDs()

local SHADOW_BOLT = {}
for _, id in ipairs(SHADOW_BOLT_IDS) do SHADOW_BOLT[id] = true end

local function Plain(value)
    return value ~= nil and not (issecretvalue and issecretvalue(value))
end
local function Num(value)
    return Plain(value) and type(value) == "number" and value or nil
end

local function Profile()
    return WarlockHudAPI and WarlockHudAPI.GetProfile and WarlockHudAPI.GetProfile()
end
local function Setting(key)
    local p = Profile()
    return not p or p[key] ~= false
end
-- Where Wrack shows: "timeline" (the Wrack channel bar, in the cast
-- bar's place while channelling) or "castbar" (marks on the cast bar). The
-- older "both" is the channel bar now; an old timeline switch off = cast bar.
function M.Where()
    local p = Profile()
    local where = p and p.wrackWhere
    if where == "castbar" or where == "timeline" then return where end
    if p and p.wrackTimeline == false then return "castbar" end
    return "timeline"
end
local function Enabled()
    return not (WarlockHudAPI and WarlockHudAPI.IsAddonEnabled)
        or WarlockHudAPI.IsAddonEnabled()
end

---------------------------------------------------------------------------
-- Your DoTs, mob by mob, from your own casts
---------------------------------------------------------------------------
local dotsOn = {} -- mob key -> dot key -> { cast, lasts }

local function MobKey(unit)
    local ok, guid = pcall(UnitGUID, unit)
    if ok and Plain(guid) and type(guid) == "string" then return guid end
    return "target"
end

local function DotCast(spellID)
    local dot = DOT_BY_ID[spellID]
    if not dot then return end
    local mob = MobKey("target")
    dotsOn[mob] = dotsOn[mob] or {}
    dotsOn[mob][dot.key] = { cast = GetTime(), lasts = (dot.ranks and dot.ranks[spellID]) or dot.lasts }
    -- Forget mobs whose DoTs have all run out.
    local now = GetTime()
    for key, list in pairs(dotsOn) do
        local live = false
        for _, entry in pairs(list) do
            if entry.cast + entry.lasts > now then live = true end
        end
        if not live then dotsOn[key] = nil end
    end
end

---------------------------------------------------------------------------
-- Nightfall: Forever hides buffs in a fight, so look for Shadow Bolt
-- turning instant, the proc art and Shadow Bolt's glow.
---------------------------------------------------------------------------
local nightfallUntil = 0

local function ShadowBoltInstant()
    if not (C_Spell and C_Spell.GetSpellInfo) then return false end
    local ok, info = pcall(C_Spell.GetSpellInfo, "Shadow Bolt")
    if not ok or not Plain(info) or type(info) ~= "table" then return false end
    local cast = Num(info.castTime)
    return cast ~= nil and cast == 0
end

local function NightfallUp(state)
    if state and state.test then return state.nightfall end
    return GetTime() < nightfallUntil or ShadowBoltInstant()
end

local nightfallIcon
local function NightfallTexture()
    if nightfallIcon then return nightfallIcon end
    local tex
    if C_Spell and C_Spell.GetSpellTexture then
        local ok, value = pcall(C_Spell.GetSpellTexture, NIGHTFALL_ID)
        if ok and Plain(value) then tex = value end
    end
    nightfallIcon = tex or "Interface\\Icons\\Spell_Shadow_Twilight"
    return nightfallIcon
end

---------------------------------------------------------------------------
-- The channel being cast
---------------------------------------------------------------------------
local channel   -- the live channel, or nil
local testState -- the test run, or nil

local function ChannelTimes()
    if not UnitChannelInfo then return end
    local ok, name, _, _, startMS, endMS, _, _, spellID = pcall(UnitChannelInfo, "player")
    if not ok then return end
    return Plain(name) and name or nil, Num(startMS), Num(endMS), Num(spellID)
end

local function StartChannel(eventSpell)
    local name, startMS, endMS, spellID = ChannelTimes()
    spellID = Num(eventSpell) or spellID
    local count = (spellID and CHANNELS[spellID])
        or (type(name) == "string" and CHANNEL_NAMES[name])
    if not count then channel = nil return end
    local wrack = spellID == WRACK_ID or name == "Wrack"
    local start, finish
    if startMS and endMS and endMS > startMS then
        start, finish = startMS / 1000, endMS / 1000
    else
        -- Times unreadable: even spacing still matches the bar.
        start = GetTime()
        finish = start + (wrack and 6 or count)
    end
    channel = {
        count = count, wrack = wrack, start = start, finish = finish,
        firstFinish = finish, interval = (finish - start) / count,
        mob = MobKey("target"), seen = {}, landed = 0,
    }
end

local function UpdateChannel()
    if not channel then return end
    local _, startMS, endMS = ChannelTimes()
    if startMS and endMS and endMS > startMS then
        channel.finish = endMS / 1000
    end
end

-- Wrack's bonus ticks for a state: { t, dot, stage, k }, by time.
-- horizon: how far past Wrack's first end to look (default PAST_END).
local function BonusTicks(state, horizon)
    local list = {}
    local on = state.dots or dotsOn[state.mob]
    if not on then return list end
    for _, dot in ipairs(DOTS) do
        local entry = on[dot.key]
        if entry then
            local steps = math.floor(entry.lasts / dot.every + 0.01)
            for k = 1, steps do
                local t = entry.cast + (k - 0.5) * dot.every
                if t > state.start and t <= state.firstFinish + (horizon or PAST_END)
                    and t <= entry.cast + entry.lasts then
                    local stage
                    if dot.stages then
                        stage = math.min(3, math.max(1, math.ceil((k - 1) / 4)))
                    end
                    list[#list + 1] = { t = t, dot = dot, stage = stage,
                        id = dot.key .. ":" .. string.format("%.2f", entry.cast) .. ":" .. k }
                end
            end
        end
    end
    table.sort(list, function(a, b) return a.t < b.t end)
    return list
end

-- Windows: stretches of a global cooldown or more with no bonus tick, from
-- the end of Wrack's own global cooldown to its end, as { from, to }. The
-- last one closes a global cooldown before the first tick past the end, so
-- a recast in it still catches that tick.
function M.Gaps(state, ticks)
    local finish = state.finish
    local gaps, from, after = {}, state.start + GCD, nil
    for _, tick in ipairs(ticks) do
        if tick.t > finish then after = after or tick
        else
            if tick.t - from >= GCD then gaps[#gaps + 1] = { from, tick.t } end
            if tick.t > from then from = tick.t end
        end
    end
    local close = finish
    if after then close = math.min(finish, after.t - GCD) end
    if close - from >= GCD then gaps[#gaps + 1] = { from, close } end
    return gaps
end

-- For the Wrack timeline (Wrack/Warlock_Hud_WrackTimeline.lua).
M.GCD, M.CLOSE = GCD, CLOSE
M.BonusTicks = BonusTicks
-- Your DoTs on the state's mob: { [key] = { cast, lasts } }.
function M.DotsOf(state) return state and (state.dots or dotsOn[state.mob]) or nil end
function M.Channel() return channel end
function M.Nightfall(state) return NightfallUp(state) end
function M.NightfallTexture() return NightfallTexture() end

---------------------------------------------------------------------------
-- Bars and their overlays
---------------------------------------------------------------------------
-- The other player cast bars, used while Grimoire's own is off.
local BARS = {
    function() return _G.ERB_CastBar end,
    function()
        local f = _G.EllesmereUIUnitFrames_Player
        return f and f.Castbar
    end,
    function() return _G.PlayerCastingBarFrame end,
    function() return _G.CastingBarFrame end,
}

local function GrimoireBar()
    local cb = WarlockHudCastBar
    return cb and cb.TickBar and cb.TickBar() or nil
end

-- The bars to draw on now: Grimoire's alone while it is on.
local function Bars()
    local own = GrimoireBar()
    if own then return { function() return own end } end
    return BARS
end

local overlays = {} -- bar -> overlay

-- Hang the overlay outside any frame that clips its children to itself
-- (EllesmereUI's Resource Bars do), so the stub, icon and count past the
-- bar's edges are not cut off.
local function Host(bar)
    local host, f = bar, bar
    while f and f ~= UIParent do
        if f.DoesClipChildren then
            local ok, clips = pcall(f.DoesClipChildren, f)
            if ok and Plain(clips) and clips then host = f:GetParent() or bar end
        end
        f = f:GetParent()
    end
    return host
end

local function Overlay(bar)
    if overlays[bar] then return overlays[bar] end
    local ok, frame = pcall(CreateFrame, "Frame", nil, Host(bar))
    if not ok or not frame then return end
    if not pcall(frame.SetAllPoints, frame, bar) then
        -- The game won't let this bar be anchored to from outside: draw on it.
        frame:SetParent(bar)
        pcall(frame.SetAllPoints, frame, bar)
    end
    pcall(frame.SetFrameStrata, frame, bar:GetFrameStrata())
    local level = Num(bar:GetFrameLevel())
    if level then frame:SetFrameLevel(level + 10) end
    frame.lines, frame.bands, frame.texts, frame.hatches, frame.used = {}, {}, {}, {}, {}
    frame.stub = frame:CreateTexture(nil, "ARTWORK", nil, 3)
    frame.stub:SetColorTexture(0.08, 0.06, 0.1, 0.85)
    frame.nfBorder = frame:CreateTexture(nil, "OVERLAY", nil, 1)
    frame.nfBorder:SetColorTexture(1, 0.82, 0.25, 1)
    frame.nfIcon = frame:CreateTexture(nil, "OVERLAY", nil, 2)
    frame.nfIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    frame.count = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.countBg = frame:CreateTexture(nil, "ARTWORK")
    frame.countBg:SetColorTexture(0, 0, 0, 0.65)
    frame:Hide()
    overlays[bar] = frame
    return frame
end

local function Take(frame, pool, make)
    frame.used[pool] = (frame.used[pool] or 0) + 1
    local list = frame[pool]
    local item = list[frame.used[pool]]
    if not item then
        item = make()
        list[frame.used[pool]] = item
    end
    item:Show()
    return item
end

local function Line(frame)
    return Take(frame, "lines", function() return frame:CreateTexture(nil, "OVERLAY") end)
end
local function Band(frame)
    return Take(frame, "bands", function() return frame:CreateTexture(nil, "ARTWORK", nil, 1) end)
end

-- The windows' outline: a solid strip along the top and bottom and a thin
-- line at each end, in the window colour, so a window reads at a glance on
-- any fill even where its shading fades out. take() hands out a fresh
-- texture; anchor is the frame the x offsets are from.
function M.Outline(take, anchor, x1, x2, h, r, g, b, a)
    local left, right = math.min(x1, x2), math.max(x1, x2)
    if right - left < 2 then return end
    local strip = h >= 12 and 2 or 1
    local function Piece(x, y, w, ht)
        local tex = take()
        tex:ClearAllPoints()
        tex:SetColorTexture(r, g, b, a)
        tex:SetPoint("TOPLEFT", anchor, "TOPLEFT", x, y)
        tex:SetSize(math.max(1, w), math.max(1, ht))
    end
    Piece(left, 0, right - left, strip)
    Piece(left, -(h - strip), right - left, strip)
    Piece(left, 0, 1, h)
    Piece(right - 1, 0, 1, h)
end
local function Edge(frame)
    return Take(frame, "hatches", function() return frame:CreateTexture(nil, "ARTWORK", nil, 2) end)
end
local function Text(frame)
    return Take(frame, "texts", function()
        local text = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        text:SetShadowOffset(1, -1)
        return text
    end)
end

local function Clear(frame)
    for _, pool in ipairs({ "lines", "bands", "texts", "hatches" }) do
        for _, item in ipairs(frame[pool]) do item:Hide() end
        frame.used[pool] = 0
    end
    frame.stub:Hide()
    frame.nfBorder:Hide()
    frame.nfIcon:Hide()
    frame.count:Hide()
    frame.countBg:Hide()
end

-- Width and height, or the last readable ones (some bars' sizes are secret
-- in a fight; bars don't change size then).
local function Size(frame, bar)
    local w, h = Num(bar:GetWidth()), Num(bar:GetHeight())
    if w and h and w > 10 then frame.w, frame.h = w, h end
    return frame.w, frame.h
end

local function Reversed(bar)
    if not bar.GetReverseFill then return false end
    local ok, value = pcall(bar.GetReverseFill, bar)
    return ok and Plain(value) and value and true or false
end

local function Shown(bar)
    local ok, visible = pcall(bar.IsVisible, bar)
    if not ok or not Plain(visible) or not visible then return false end
    local okA, alpha = pcall(bar.GetEffectiveAlpha, bar)
    return not okA or not Plain(alpha) or alpha > 0.05
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
local function Gradient(tex, r, g, b, alpha, fullOnRight)
    tex:SetColorTexture(1, 1, 1, 1)
    local solid, clear = { r, g, b, alpha }, { r, g, b, 0 }
    local left, right = clear, solid
    if not fullOnRight then left, right = solid, clear end
    if CreateColor then
        local ok = pcall(tex.SetGradient, tex, "HORIZONTAL",
            CreateColor(left[1], left[2], left[3], left[4]),
            CreateColor(right[1], right[2], right[3], right[4]))
        if ok then return end
    end
    tex:SetColorTexture(r, g, b, alpha * 0.6)
end

local function Mark(frame, x, h, width, r, g, b, a, top, bottom)
    local line = Line(frame)
    line:SetDrawLayer("OVERLAY", 1)
    line:SetColorTexture(r, g, b, a)
    line:ClearAllPoints()
    line:SetWidth(width)
    line:SetPoint("TOP", frame, "TOPLEFT", x, top or 0)
    line:SetPoint("BOTTOM", frame, "BOTTOMLEFT", x, bottom or 0)
    return line
end

-- The gap band colour: the setting (violet by default), or, when the bar
-- is filled in a colour close to it, whichever of a few colours stands out
-- most against the fill (a violet band vanishes on a violet bar).
local GAP_DEFAULT = "9e6bff"
local GAP_CHOICES = { { 0.25, 0.85, 1 }, { 1, 1, 1 }, { 1, 0.5, 0.15 }, { 0.3, 1, 0.45 } }
local function GapColor(bar)
    local p = Profile()
    local cb = WarlockHudCastBar
    local r, g, b = 0.62, 0.42, 1
    if cb and cb.Color then r, g, b = cb.Color(p and p.cbGapColor, GAP_DEFAULT) end
    if p and p.cbGapAuto == false then return r, g, b end
    local ok, fr, fg, fb = pcall(bar.GetStatusBarColor, bar)
    fr, fg, fb = Num(fr), Num(fg), Num(fb)
    if not (ok and fr and fg and fb) then return r, g, b end
    local function Dist(c) return math.sqrt((c[1] - fr) ^ 2 + (c[2] - fg) ^ 2 + (c[3] - fb) ^ 2) end
    if Dist({ r, g, b }) >= 0.5 then return r, g, b end
    local best, bestD = nil, -1
    for _, c in ipairs(GAP_CHOICES) do
        local d = Dist(c)
        if d > bestD then best, bestD = c, d end
    end
    return best[1], best[2], best[3]
end
M.GapColor = GapColor

local function Draw(frame, bar, state, now)
    Clear(frame)
    local w, h = Size(frame, bar)
    if not w then return false end
    local span = state.finish - state.start
    if span <= 0 then return false end
    local reversed = Reversed(bar)
    local function X(t)
        local f = (state.finish - t) / span
        if reversed then f = 1 - f end
        return w * f
    end

    -- The channel's own ticks.
    if Setting("castTicks") then
        local last
        for i = 1, state.count - 1 do
            local t = state.start + i * state.interval
            if t < state.finish - 0.05 then last = i end
        end
        local gold = Setting("castTicksGold")
        local p = Profile()
        local Color = WarlockHudCastBar and WarlockHudCastBar.Color
        local tr, tg, tb, lr, lg, lb = 1, 1, 1, 1, 0.82, 0.2
        if Color and p then
            tr, tg, tb = Color(p.cbTickColor, WarlockHudCastBar.DefaultTickColor)
            lr, lg, lb = Color(p.cbLastTickColor, WarlockHudCastBar.DefaultLastTickColor)
        end
        for i = 1, last or 0 do
            local t = state.start + i * state.interval
            local x = X(t)
            -- Only ticks still to come: passed ones would hang over the
            -- empty part of the bar.
            if t <= now then
                -- (passed)
            elseif i == last and gold then
                Mark(frame, x, h, 3, lr, lg, lb, 1)
            elseif state.wrack and M.Where() ~= "timeline" then
                Mark(frame, x, h, 2, tr, tg, tb, 0.45)
            else
                Mark(frame, x, h, 2, tr, tg, tb, 0.85)
            end
        end
    end
    if not state.wrack or M.Where() == "timeline" then return true end

    local ticks = BonusTicks(state)
    if #ticks == 0 then return true end
    local finish = state.finish

    -- Count what has landed, once each.
    local due, lost, stubTick = 0, 0, nil
    for _, tick in ipairs(ticks) do
        if tick.t <= now and tick.t <= finish + CLOSE and not state.seen[tick.id] then
            state.seen[tick.id] = true
            state.landed = state.landed + 1
        end
        if tick.t > now and tick.t <= finish + CLOSE then due = due + 1 end
        if tick.t > finish + CLOSE and tick.t <= state.firstFinish then lost = lost + 1 end
        if tick.t > finish and not stubTick then stubTick = tick end
    end

    -- Gaps: stretches of a global cooldown or more with no bonus tick.
    if Setting("wrackGaps") then
        local gaps = M.Gaps(state, ticks)
        local nightfall = Setting("wrackNightfall") and NightfallUp(state)
        local nextGap
        local gapR, gapG, gapB = GapColor(bar)
        for _, gap in ipairs(gaps) do
            if gap[2] > now then
                nextGap = nextGap or gap
                local a, b = math.max(gap[1], now), gap[2]
                local band = Band(frame)
                local gold = nightfall and gap == nextGap
                local r, g, bl = gapR, gapG, gapB
                if gold then r, g, bl = 1, 0.82, 0.2 end
                -- Full where the gap opens, clear at the tick that closes it.
                Gradient(band, r, g, bl, gold and 0.55 or 0.5, not reversed)
                band:ClearAllPoints()
                local x1, x2 = X(a), X(b)
                band:SetPoint("TOPLEFT", frame, "TOPLEFT", math.min(x1, x2), 0)
                band:SetPoint("BOTTOMRIGHT", frame, "BOTTOMLEFT", math.max(x1, x2), 0)
                M.Outline(function() return Edge(frame) end, frame, x1, x2, h, math.min(1, r + 0.2), math.min(1, g + 0.2), math.min(1, bl + 0.2), 0.9)
                if math.abs(x1 - x2) > 22 then
                    local text = Text(frame)
                    text:SetText(string.format("%.1f", b - math.max(a, now)))
                    text:SetTextColor(1, 1, 1, 0.9)
                    text:ClearAllPoints()
                    text:SetPoint("CENTER", frame, "LEFT", (x1 + x2) / 2, 0)
                end
            end
        end
        if nightfall then
            local x = nextGap and (X(math.max(nextGap[1], now)) + X(nextGap[2])) / 2 or X(finish)
            local size = math.max(14, math.min(24, h + 4))
            local pulse = 0.75 + 0.25 * math.sin(now * 5)
            frame.nfBorder:ClearAllPoints()
            frame.nfBorder:SetSize(size + 2, size + 2)
            frame.nfBorder:SetPoint("BOTTOM", frame, "TOPLEFT", x, 2)
            frame.nfBorder:SetAlpha(pulse)
            frame.nfBorder:Show()
            frame.nfIcon:SetTexture(NightfallTexture())
            frame.nfIcon:ClearAllPoints()
            frame.nfIcon:SetSize(size, size)
            frame.nfIcon:SetPoint("CENTER", frame.nfBorder, "CENTER")
            frame.nfIcon:Show()
        end
    end

    -- Bonus tick marks and close calls, inside the bar. Ticks due just past
    -- the end become a "+N" tag at the bar's end edge: drawn past the end
    -- they would sit over the spell icon.
    if Setting("wrackBonus") then
        local after = 0
        for _, tick in ipairs(ticks) do
            if tick.t > finish + CLOSE and tick.t <= finish + PAST_END then after = after + 1 end
        end
        if after > 0 then
            local x = math.max(0, math.min(w, X(finish)))
            local text = Text(frame)
            text:SetText("+" .. after)
            text:SetTextColor(1, 0.75, 0.25, 1)
            text:ClearAllPoints()
            if reversed then
                text:SetPoint("RIGHT", frame, "LEFT", x - 3, 0)
            else
                text:SetPoint("LEFT", frame, "LEFT", x + 3, 0)
            end
            local okW, sw = pcall(text.GetStringWidth, text)
            sw = okW and Num(sw) or 14
            frame.stub:ClearAllPoints()
            if reversed then
                frame.stub:SetPoint("TOPRIGHT", frame, "TOPLEFT", x, 0)
            else
                frame.stub:SetPoint("TOPLEFT", frame, "TOPLEFT", x, 0)
            end
            frame.stub:SetSize(sw + 6, h)
            frame.stub:Show()
        end
        local labels = h >= 14
        for _, tick in ipairs(ticks) do
            if tick.t > now and tick.t <= finish + CLOSE then
                local x = math.max(1, math.min(w - 1, X(tick.t)))
                local closeCall = math.abs(tick.t - finish) <= CLOSE
                local r, g, b = tick.dot.color[1], tick.dot.color[2], tick.dot.color[3]
                if closeCall then r, g, b = 1, 0.9, 0.15 end
                -- A dark edge on each side keeps the mark readable on any fill
                -- (Corruption violet on a violet bar).
                local edge = Mark(frame, x, h, 4, 0, 0, 0, 0.6, 0, 0)
                edge:SetDrawLayer("OVERLAY", 0)
                local mark = Mark(frame, x, h, 2, r, g, b, 1, 0, 0)
                mark:SetDrawLayer("OVERLAY", 2)
                local label = closeCall and "!"
                    or (tick.stage and Setting("wrackAgonyStages") and tostring(tick.stage))
                if label and labels then
                    local text = Text(frame)
                    text:SetText(label)
                    text:SetTextColor(r, g, b, 1)
                    text:ClearAllPoints()
                    text:SetPoint("TOPLEFT", frame, "TOPLEFT", x + 2, -1)
                end
            end
        end
    end

    if Setting("wrackCount") then
        local total = state.landed + due
        local text
        if state.landed == 0 and now - state.start < 0.3 then
            text = "+" .. total
        else
            text = state.landed .. "/" .. total
        end
        if lost > 0 then text = text .. " |cffff6b3d-" .. lost .. "|r" end
        frame.count:SetText(text)
        frame.count:ClearAllPoints()
        if reversed then
            frame.count:SetPoint("RIGHT", frame, "LEFT", -4, 0)
        else
            frame.count:SetPoint("LEFT", frame, "RIGHT", 4, 0)
        end
        frame.count:Show()
        frame.countBg:ClearAllPoints()
        frame.countBg:SetPoint("TOPLEFT", frame.count, "TOPLEFT", -3, 2)
        frame.countBg:SetPoint("BOTTOMRIGHT", frame.count, "BOTTOMRIGHT", 3, -2)
        frame.countBg:Show()
    end
    return true
end

---------------------------------------------------------------------------
-- Test: a sample Wrack, on Grimoire's cast bar while it is on, otherwise
-- on a bar of its own over the cast bar in use.
---------------------------------------------------------------------------
local testBar, testDrawnOn

local function TestBar()
    if testBar then return testBar end
    testBar = CreateFrame("StatusBar", nil, UIParent)
    testBar:SetSize(260, 18)
    testBar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    testBar:SetStatusBarColor(0.45, 0.25, 0.7)
    testBar:SetFrameStrata("HIGH")
    local bg = testBar:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.6)
    testBar.label = testBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    testBar.label:SetPoint("BOTTOMLEFT", testBar, "TOPLEFT", 0, 22)
    testBar:Hide()
    return testBar
end

local function WrackIcon()
    if C_Spell and C_Spell.GetSpellTexture then
        local ok, value = pcall(C_Spell.GetSpellTexture, WRACK_ID)
        if ok and Plain(value) and value then return value end
    end
    return "Interface\\Icons\\Spell_Shadow_AbominationExplosion"
end

-- A Wrack state: start/finish around `now`, three DoTs placed so every
-- kind of mark shows. The same sample feeds the test and the preview.
local function SampleState(now)
    return {
        test = true, count = 6, wrack = true, start = now, finish = now + 6,
        firstFinish = now + 6, interval = 1, seen = {}, landed = 0, nightfall = true,
        dots = {
            agony = { cast = now - 7.3, lasts = 24 },
            corruption = { cast = now - 2.2, lasts = 18 },
            siphon = { cast = now - 16.8, lasts = 30 },
        },
    }
end

function M.Sample(now) return SampleState(now) end
local function StartTest()
    local now = GetTime()
    testState = SampleState(now)
    -- A pushback hit 3.5 sec in takes 0.8 sec off.
    testState.pushAt, testState.push = now + 3.5, 0.8
    testState.cast = { name = "Wrack (sample)", icon = WrackIcon(), start = now,
        finish = now + 6, channel = true }
end

local function PlaceTestBar()
    local bar = TestBar()
    -- Over the first cast bar there is, or below the middle of the screen.
    bar:ClearAllPoints()
    local anchor
    for _, get in ipairs(BARS) do
        local ok, found = pcall(get)
        if ok and found and found.GetWidth and overlays[found] and overlays[found].w then
            anchor = found
            break
        end
    end
    if anchor then
        bar:SetSize(overlays[anchor].w, math.max(14, overlays[anchor].h))
        bar:SetPoint("BOTTOM", anchor, "TOP", 0, 40)
    else
        bar:SetPoint("CENTER", UIParent, "CENTER", 0, -160)
    end
    bar.label:SetText(testState and testState.wrack and "Grimoire: sample Wrack (pushback at 3.5 sec)"
        or "Grimoire: sample channel")
    bar:SetMinMaxValues(0, 6)
    bar:Show()
end

-- A still sample of every Wrack mark on any bar (the settings preview):
-- 2.4 sec into a 6 sec Wrack. Not touched by the live driver.
local samples = {}
-- plain: only the channel ticks, no Wrack guide (the Cast Bar page).
function M.DrawSample(bar, w, h, plain)
    if not bar then return end
    local frame = samples[bar]
    if not frame then
        frame = Overlay(bar)
        overlays[bar] = nil
        samples[bar] = frame
        if not frame then return end
        -- On the bar itself, so the sample hides with the settings page it
        -- is on (hung off the window, it showed over every page).
        frame:SetParent(bar)
        frame:ClearAllPoints()
        frame:SetAllPoints(bar)
        frame:SetFrameLevel(bar:GetFrameLevel() + 10)
    end
    -- The size the bar was given, for before the game has laid it out.
    if w and h then frame.w, frame.h = w, h end
    local state = SampleState(0)
    if plain then state.wrack = false end
    if Draw(frame, bar, state, 2.4) then frame:Show() else frame:Hide() end
end

---------------------------------------------------------------------------
-- Driver
---------------------------------------------------------------------------
local driver = CreateFrame("Frame")
local elapsed = 0

local function HideAll()
    for _, frame in pairs(overlays) do
        Clear(frame)
        frame:Hide()
    end
end

local function EndTest()
    local cb = WarlockHudCastBar
    if testState and testState.cast and cb and cb.EndTest then cb.EndTest(testState.cast) end
    testState = nil
    if testBar then testBar:Hide() end
end

function M.Refresh()
    local now = GetTime()
    local drawnOn
    if testState then
        if testState.pushAt and now >= testState.pushAt then
            testState.finish = testState.finish - testState.push
            testState.pushAt = nil
        end
        if now >= testState.finish then
            EndTest()
        else
            local bar
            local cb = WarlockHudCastBar
            testState.cast.finish = testState.finish
            if GrimoireBar() and cb.ShowTest(testState.cast) then
                bar = GrimoireBar()
                if testBar then testBar:Hide() end
            else
                bar = TestBar()
                if not bar:IsShown() then PlaceTestBar() end
                bar:SetMinMaxValues(0, testState.finish - testState.start)
                bar:SetValue(testState.finish - now)
            end
            local frame = Overlay(bar)
            if frame and Draw(frame, bar, testState, now) then frame:Show() end
            drawnOn = bar
        end
    end
    if testDrawnOn and testDrawnOn ~= drawnOn and overlays[testDrawnOn] then
        Clear(overlays[testDrawnOn])
        overlays[testDrawnOn]:Hide()
    end
    testDrawnOn = drawnOn

    local state = channel
    if state and now > state.finish + 0.5 then channel, state = nil, nil end
    -- A real channel takes over from the test.
    if state and testState then
        EndTest()
        drawnOn = nil
    end
    for _, get in ipairs(Bars()) do
        local ok, bar = pcall(get)
        if ok and type(bar) == "table" and bar.GetWidth and bar ~= drawnOn then
            local frame = Overlay(bar)
            if frame then
                if state and Enabled() and Shown(bar) and Draw(frame, bar, state, now) then
                    frame:Show()
                else
                    Clear(frame)
                    frame:Hide()
                end
            end
        end
    end
    if not channel and not testState then
        driver:SetScript("OnUpdate", nil)
        HideAll()
    end
end

local function Run()
    elapsed = 0
    driver:SetScript("OnUpdate", function(_, delta)
        elapsed = elapsed + delta
        if elapsed < 0.03 then return end
        elapsed = 0
        M.Refresh()
    end)
    M.Refresh()
end
function M.Test()
    StartTest()
    Run()
end

-- Ends a running test (Test Wrack, Test channel).
function M.StopTest()
    if not testState then return end
    EndTest()
    M.Refresh()
end

-- A sample Drain Life: 5 ticks over 5 sec, no Wrack marks.
function M.TestChannel()
    local now = GetTime()
    testState = { test = true, count = 5, wrack = false, start = now, finish = now + 5,
        firstFinish = now + 5, interval = 1, seen = {}, landed = 0,
        cast = { name = "Drain Life", icon = 136169, start = now, finish = now + 5, channel = true } }
    Run()
end

driver:RegisterEvent("PLAYER_LOGIN")
driver:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_START", "player")
driver:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_UPDATE", "player")
driver:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player")
driver:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
for _, event in ipairs({ "SPELL_ACTIVATION_OVERLAY_SHOW", "SPELL_ACTIVATION_OVERLAY_HIDE",
        "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE" }) do
    pcall(driver.RegisterEvent, driver, event)
end
driver:SetScript("OnEvent", function(_, event, a, _, c)
    if event == "PLAYER_LOGIN" then
        LoadDotIDs()
    elseif event == "UNIT_SPELLCAST_CHANNEL_START" then
        StartChannel(c)
        if channel then Run() end
        if WarlockHudTraceChannel then
            WarlockHudTraceChannel("START", "spellID=" .. tostring(Num(c) or "unavailable")
                .. " ticks=" .. tostring(channel and channel.count or "none"))
        end
    elseif event == "UNIT_SPELLCAST_CHANNEL_UPDATE" then
        UpdateChannel()
    elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        channel = nil
        M.Refresh()
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local spellID = Num(c)
        if spellID then
            DotCast(spellID)
            if SHADOW_BOLT[spellID] then nightfallUntil = 0 end
        end
    else
        local spellID = Num(a)
        if spellID == NIGHTFALL_ID or (spellID and SHADOW_BOLT[spellID]) then
            if event:sub(-4) == "SHOW" then
                nightfallUntil = GetTime() + NIGHTFALL_LASTS
            else
                nightfallUntil = 0
            end
        end
    end
end)

-- Trace for the Channel debug button on the Notifications page.
function WarlockHudChannelTickTraceState()
    if not WarlockHudTraceChannel then return end
    local parts = {}
    for index, get in ipairs(BARS) do
        local ok, bar = pcall(get)
        local frame = ok and bar and overlays[bar]
        parts[#parts + 1] = index .. "=" .. (not (ok and bar) and "missing"
            or ("shown:" .. tostring(Shown(bar)) .. ",marks:" .. tostring(frame and frame:IsShown())
                .. ",w:" .. tostring(frame and frame.w)))
    end
    WarlockHudTraceChannel("STATE", "channel=" .. tostring(channel and channel.count or "none")
        .. " wrack=" .. tostring(channel and channel.wrack) .. " " .. table.concat(parts, " "), true)
end

SLASH_WARLOCKHUDTICKS1 = "/grimticks"
SlashCmdList.WARLOCKHUDTICKS = function() M.Test() end
