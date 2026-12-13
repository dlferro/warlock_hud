-- Fight review window: shows one saved report from
-- Review/Warlock_Hud_FightReview.lua. A plain (non-secure) frame, so it can
-- open in combat. Opened from the orb menu, /grim review, the Fight Review
-- settings page, or by itself after a fight when that setting is on.
local review = WarlockHudFightReview
local WIDTH = 560
local HEIGHT = 520
local PAD = 14
local GOLD = { 1, 0.82, 0.2 }
local FEL = { 0.58, 0.51, 0.79 }
local COLORS = { bad = { 0.88, 0.35, 0.31 }, warn = { 0.94, 0.63, 0.13 }, good = { 0.37, 0.77, 0.42 } }
local MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"

local window, index = nil, 1
local pools = {}

local function Profile()
    return WarlockHudAPI and WarlockHudAPI.GetProfile and WarlockHudAPI.GetProfile() or nil
end

local function Pct(value) return math.floor((value or 0) * 100 + 0.5) .. "%" end

local function UptimeColor(value)
    if value >= 0.9 then return COLORS.good elseif value >= 0.75 then return COLORS.warn end
    return COLORS.bad
end

-- Reusable widgets, hidden at the start of each render.
local function Take(kind, make)
    local pool = pools[kind]
    if not pool then pool = { used = 0 }; pools[kind] = pool end
    pool.used = pool.used + 1
    local item = pool[pool.used]
    if not item then
        item = make()
        pool[pool.used] = item
    end
    item:Show()
    return item
end

local function ResetPools()
    for _, pool in pairs(pools) do
        for i = 1, #pool do pool[i]:Hide() end
        pool.used = 0
    end
end

local function Text(template)
    local text = Take(template or "text", function()
        local made = window.body:CreateFontString(nil, "OVERLAY", template or "GameFontHighlight")
        made.defaultColor = { made:GetTextColor() }
        return made
    end)
    -- A reused string starts clean: no old anchors, alignment or colour.
    text:ClearAllPoints()
    text:SetJustifyH("LEFT")
    text:SetWordWrap(true)
    text:SetTextColor(unpack(text.defaultColor))
    return text
end

local function Box()
    return Take("box", function()
        local texture = window.body:CreateTexture(nil, "BORDER")
        return texture
    end)
end

local function Heading(y, label)
    local text = Text("GameFontNormalSmall")
    text:ClearAllPoints()
    text:SetPoint("TOPLEFT", window.body, "TOPLEFT", PAD, y)
    text:SetWidth(WIDTH - 2 * PAD)
    text:SetText(label:upper())
    text:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    return y - 18
end

local function Rect(x, y, w, h, r, g, b, a, layer)
    local box = Box()
    box:SetDrawLayer(layer or "BORDER")
    box:ClearAllPoints()
    box:SetPoint("TOPLEFT", window.body, "TOPLEFT", x, y)
    box:SetSize(math.max(1, w), math.max(1, h))
    box:SetColorTexture(r, g, b, a or 1)
    return box
end

-- Section bounds for the guide: each Begin closes the section before it.
local function Begin(key, y)
    local sections = window.sections
    if window.lastSection then sections[window.lastSection].bottom = y end
    window.lastSection = key
    if key then sections[key] = { top = y } end
end

local ApplyGuide -- the guide's step, put back after each render

-- "Hogger · Dec 06 03:58 · B" for the fight picker.
local function FightLabel(fight, withGrade)
    local bits = { fight.title or "Fight" }
    if date and type(fight.at) == "number" and fight.at > 0 then bits[#bits + 1] = date("%b %d %H:%M", fight.at) end
    if withGrade and fight.grade then bits[#bits + 1] = fight.grade end
    return table.concat(bits, " · ")
end

local function Render()
    if not window then return end
    ResetPools()
    local list = review.History()
    local report = list[index]
    local p = Profile()
    local showGrade = p == nil or p.reviewShowGrade ~= false
    window.picker.label:SetText(report and FightLabel(report, showGrade) or "No fights yet")
    window.picker:SetEnabled(#list > 0)
    window.pickList:Hide()
    window.prev:SetEnabled(index < #list)
    window.next:SetEnabled(index > 1)
    window.copy:SetEnabled(report ~= nil)
    local y = -8
    window.sections, window.lastSection = {}, nil
    Begin("header", -2)
    if not report then
        local text = Text()
        text:SetPoint("TOPLEFT", window.body, "TOPLEFT", PAD, y)
        text:SetWidth(WIDTH - 2 * PAD)
        text:SetText("No fights recorded yet. Fights longer than " .. (p and p.reviewMinSeconds or 20)
            .. " seconds are kept here (the last 10). Fight something, then open this again.")
        window.grade:Hide()
        window.body:SetHeight(120)
        window.scroll:SetVerticalScroll(0)
        ApplyGuide()
        return
    end

    -- Header: grade, title, details, trend.
    local textX = PAD
    if showGrade then
        window.grade:Show()
        window.grade.text:SetText(report.grade)
        local c = report.score >= 80 and FEL or report.score >= 60 and COLORS.warn or COLORS.bad
        window.grade.ring:SetVertexColor(c[1], c[2], c[3], 1)
        textX = PAD + 66
    else
        window.grade:Hide()
    end
    local title = Text("GameFontNormalLarge")
    title:SetPoint("TOPLEFT", window.body, "TOPLEFT", textX, y - 8)
    title:SetWidth(WIDTH - textX - PAD - 70)
    title:SetText(report.title .. "  " .. review.Clock(report.duration))
    title:SetTextColor(1, 1, 1)
    local detail = Text("GameFontHighlightSmall")
    detail:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    detail:SetWidth(WIDTH - textX - PAD - 70)
    local bits = {}
    -- When it happened (date and time on this computer's clock).
    if date and type(report.at) == "number" and report.at > 0 then
        bits[#bits + 1] = date("%b %d, %H:%M", report.at)
    end
    if report.zone and report.zone ~= "" then bits[#bits + 1] = report.zone end
    if report.spec then bits[#bits + 1] = report.spec end
    bits[#bits + 1] = report.casts .. " casts"
    if report.boss then bits[#bits + 1] = "boss" end
    if showGrade then bits[#bits + 1] = "score " .. report.score end
    detail:SetText(table.concat(bits, " · "))
    detail:SetTextColor(0.62, 0.6, 0.56)
    -- Who you fought (older reports have no list).
    local enemies = report.enemies or {}
    if #enemies > 0 then
        local names = {}
        for i = 1, math.min(5, #enemies) do
            local enemy = enemies[i]
            names[i] = enemy.name .. (enemy.count > 1 and (" x" .. enemy.count) or "")
        end
        if #enemies > 5 then names[#names + 1] = "+" .. (#enemies - 5) .. " more" end
        local against = Text("GameFontHighlightSmall")
        against:SetPoint("TOPLEFT", detail, "BOTTOMLEFT", 0, -3)
        against:SetWidth(WIDTH - textX - PAD - 70)
        against:SetText("|cff9482c9Fought:|r " .. table.concat(names, ", "))
        against:SetTextColor(0.85, 0.83, 0.78)
        y = y - math.max(0, against:GetStringHeight() - 4)
    end
    -- Trend: this fight's score next to earlier fights with the same name.
    local scores = {}
    for i = #list, 1, -1 do
        local other = list[i]
        if other.title == report.title and i >= index then scores[#scores + 1] = { other.score, i == index } end
    end
    if showGrade and #scores > 1 then
        local start = math.max(1, #scores - 5)
        local x = WIDTH - PAD - 8 * 10
        for i = start, #scores do
            local h = math.max(3, scores[i][1] / 100 * 34)
            local c = scores[i][2] and GOLD or FEL
            Rect(x, y - 8 - (34 - h), 8, h, c[1], c[2], c[3], 1)
            x = x + 10
        end
        local label = Text("GameFontDisableSmall")
        label:SetPoint("TOPRIGHT", window.body, "TOPRIGHT", -PAD, y - 46)
        label:SetText("trend")
    end
    y = y - 70

    -- Tips.
    Begin("tips", y)
    y = Heading(y, report.tips[1] and report.tips[1].level == "good" and "Summary" or "Top things to fix")
    for _, tip in ipairs(report.tips) do
        local c = COLORS[tip.level] or COLORS.warn
        local line = Text()
        line:SetPoint("TOPLEFT", window.body, "TOPLEFT", PAD + 12, y - 6)
        line:SetWidth(WIDTH - 2 * PAD - 20)
        line:SetText(tip.text)
        local advice = Text("GameFontHighlightSmall")
        advice:SetPoint("TOPLEFT", line, "BOTTOMLEFT", 0, -3)
        advice:SetWidth(WIDTH - 2 * PAD - 20)
        advice:SetText(tip.advice or "")
        advice:SetTextColor(0.62, 0.6, 0.56)
        local h = 12 + line:GetStringHeight() + 3 + advice:GetStringHeight()
        Rect(PAD, y, WIDTH - 2 * PAD, h, 1, 1, 1, 0.04, "BACKGROUND")
        Rect(PAD, y, 3, h, c[1], c[2], c[3], 1)
        y = y - h - 5
    end

    -- DoT uptime.
    if #report.effects > 0 then
        Begin("dots", y)
        y = Heading(y - 6, "DoT uptime (est. from your casts)")
        for _, effect in ipairs(report.effects) do
            local name = Text("GameFontHighlightSmall")
            name:SetPoint("TOPLEFT", window.body, "TOPLEFT", PAD, y)
            name:SetWidth(150)
            name:SetText(effect.name)
            local barX, barW = PAD + 150, 230
            Rect(barX, y - 2, barW, 9, 0.15, 0.14, 0.17, 1)
            local c = UptimeColor(effect.uptime)
            Rect(barX, y - 2, barW * effect.uptime, 9, c[1], c[2], c[3], 1, "ARTWORK")
            local value = Text("GameFontHighlightSmall")
            value:SetPoint("TOPLEFT", window.body, "TOPLEFT", barX + barW + 8, y)
            value:SetWidth(40)
            value:SetText(Pct(effect.uptime))
            value:SetTextColor(c[1], c[2], c[3])
            local extra = Text("GameFontDisableSmall")
            extra:SetPoint("TOPLEFT", window.body, "TOPLEFT", barX + barW + 50, y)
            extra:SetWidth(WIDTH - (barX + barW + 50) - PAD)
            extra:SetText(effect.drops .. (effect.drops == 1 and " drop" or " drops") .. " · "
                .. effect.clips .. (effect.clips == 1 and " clip" or " clips"))
            y = y - 17
        end
    end

    -- Timing scorecard (Advanced features).
    local timing = report.timing
    if timing and timing.grade then
        Begin("timing", y)
        y = Heading(y - 8, "Timing")
        local head = Text("GameFontHighlight")
        head:SetPoint("TOPLEFT", window.body, "TOPLEFT", PAD, y)
        head:SetWidth(WIDTH - 2 * PAD)
        head:SetText("Timing score |cffffd133" .. timing.grade .. "|r  |cff9e9a8f(" .. timing.score
            .. (timing.prev and (", was " .. timing.prev .. " last time against " .. report.title) or "") .. ")|r")
        y = y - 20
        for _, fix in ipairs(timing.fixes or {}) do
            local c = COLORS[fix.level] or COLORS.warn
            local line = Text()
            line:SetPoint("TOPLEFT", window.body, "TOPLEFT", PAD + 12, y - 6)
            line:SetWidth(WIDTH - 2 * PAD - 20)
            line:SetText(fix.text)
            local advice = Text("GameFontHighlightSmall")
            advice:SetPoint("TOPLEFT", line, "BOTTOMLEFT", 0, -3)
            advice:SetWidth(WIDTH - 2 * PAD - 20)
            advice:SetText(fix.advice or "")
            advice:SetTextColor(0.62, 0.6, 0.56)
            local h = 12 + line:GetStringHeight() + 3 + advice:GetStringHeight()
            Rect(PAD, y, WIDTH - 2 * PAD, h, 1, 1, 1, 0.04, "BACKGROUND")
            Rect(PAD, y, 3, h, c[1], c[2], c[3], 1)
            y = y - h - 5
        end
        -- Refresh timing: each recast as a dot, against when the DoT was due
        -- to end (from -8 s early to +4 s late).
        if #(timing.refresh or {}) > 0 then
            y = Heading(y - 4, "Refresh timing (est. from your casts)")
            local nameW, plotX, plotW = 110, PAD + 110, 250
            local function X(delta) return plotX + (delta + 8) / 12 * plotW end
            for _, tick in ipairs({ { -6, "-6 s early" }, { -3, "-3 s" }, { 0, "expired" }, { 2, "+2 s" } }) do
                local label = Text("GameFontDisableSmall")
                label:SetPoint("TOP", window.body, "TOPLEFT", X(tick[1]), y)
                label:SetJustifyH("CENTER")
                label:SetWordWrap(false)
                label:SetText(tick[2])
                if tick[1] == 0 then label:SetTextColor(COLORS.good[1], COLORS.good[2], COLORS.good[3]) end
            end
            y = y - 14
            local thresholds = WarlockHudTiming and WarlockHudTiming.EARLY or {}
            for _, row in ipairs(timing.refresh) do
                local name = Text("GameFontHighlightSmall")
                name:SetPoint("TOPLEFT", window.body, "TOPLEFT", PAD, y)
                name:SetWidth(nameW - 6)
                name:SetWordWrap(false)
                name:SetText(row.name)
                Rect(plotX, y + 1, plotW, 12, 0.13, 0.13, 0.16, 1, "BACKGROUND")
                local limit = thresholds[row.name] or 3
                Rect(X(-limit), y + 1, X(0.5) - X(-limit), 12, COLORS.good[1], COLORS.good[2], COLORS.good[3],
                    0.18, "BORDER")
                Rect(X(0), y + 1, 2, 12, COLORS.good[1], COLORS.good[2], COLORS.good[3], 0.9, "ARTWORK")
                for _, delta in ipairs(row.points) do
                    local c = delta < -limit and COLORS.warn or delta > 0.5 and COLORS.bad or COLORS.good
                    Rect(X(delta) - 3, y - 2, 6, 6, c[1], c[2], c[3], 1, "OVERLAY")
                end
                local summary = Text("GameFontHighlightSmall")
                summary:SetPoint("TOPLEFT", window.body, "TOPLEFT", plotX + plotW + 10, y)
                summary:SetWidth(WIDTH - (plotX + plotW + 10) - PAD)
                summary:SetWordWrap(false)
                local bits = { "|cff5ec46b" .. row.ontime .. " on time|r" }
                if row.early > 0 then bits[#bits + 1] = "|cfff0a121" .. row.early .. " early|r" end
                if row.late > 0 then bits[#bits + 1] = "|cffe05a4f" .. row.late .. " late|r" end
                summary:SetText(table.concat(bits, " · "))
                y = y - 18
            end
        end
        -- Life Tap & fillers.
        y = Heading(y - 6, "Life Tap & fillers")
        local taps, gaps, trance = timing.taps or {}, timing.gaps or {}, timing.trance or {}
        local tapLine = "|cff5ec46b" .. (taps.good or 0) .. " good|r"
        if (taps.broke or 0) > 0 then tapLine = tapLine .. " · |cffe05a4f" .. taps.broke .. " broke a DoT|r" end
        if (taps.late or 0) > 0 then tapLine = tapLine .. " · |cfff0a121" .. taps.late .. " at end of fight|r" end
        local manaEnd = timing.manaEnd and math.floor(timing.manaEnd + 0.5)
        local tiles = {
            { (taps.total or 0) .. " Life Taps", tapLine },
            { (gaps.total or 0) > 0 and (gaps.filled .. " / " .. gaps.total) or "-",
              "short gaps filled with the right spell (tap, Immolate or Shadow Bolt)",
              (gaps.total or 0) > 0 and (gaps.filled == gaps.total and COLORS.good or COLORS.warn) or nil },
            { (trance.up or 0) > 0 and ((trance.used or 0) .. " / " .. trance.up) or "-",
              "Shadow Trance procs used before they ran out",
              (trance.lost or 0) > 0 and COLORS.warn or ((trance.up or 0) > 0 and COLORS.good or nil) },
            { tostring(timing.oom or 0), "\"Not enough mana\" errors", (timing.oom or 0) > 0 and COLORS.bad or nil },
            { manaEnd and (manaEnd .. "%") or "-", "mana left at the end (aim for under 10% on a kill)",
              manaEnd and (manaEnd <= 10 and COLORS.good or manaEnd >= 25 and COLORS.warn) or nil },
            { timing.regenPct and Pct(timing.regenPct) or "-",
              "of the fight with spirit regen on (5-second rule)" },
        }
        local cellW = math.floor((WIDTH - 2 * PAD - 12) / 3)
        for i, tile in ipairs(tiles) do
            local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
            local x, cy = PAD + col * (cellW + 6), y - row * 58
            Rect(x, cy, cellW, 52, 1, 1, 1, 0.04, "BACKGROUND")
            local big = Text("GameFontNormalLarge")
            big:SetPoint("TOPLEFT", window.body, "TOPLEFT", x + 8, cy - 4)
            big:SetWidth(cellW - 12)
            big:SetWordWrap(false)
            big:SetText(tile[1])
            local c = tile[3] or { 1, 1, 1 }
            big:SetTextColor(c[1], c[2], c[3])
            local small = Text("GameFontDisableSmall")
            small:SetPoint("TOPLEFT", window.body, "TOPLEFT", x + 8, cy - 23)
            small:SetWidth(cellW - 12)
            small:SetText(tile[2])
        end
        y = y - 2 * 58 - 4
    end

    -- Casting stats.
    Begin("casting", y)
    y = Heading(y - 8, "Casting")
    local idleColor = report.idlePct >= 0.15 and COLORS.bad or report.idlePct >= 0.08 and COLORS.warn or COLORS.good
    local shards = (report.shardsGained > 0 and "+" or "") .. report.shardsGained .. " / -" .. report.shardsUsed
    local stats = {
        { Pct(report.idlePct), "idle (" .. math.floor(report.idle + 0.5) .. " s, longest "
            .. string.format("%.1f", report.longestGap) .. " s)", idleColor },
        { tostring(report.taps), "Life Taps · " .. #report.oom .. " mana errors",
            #report.oom > 0 and COLORS.bad or nil },
        { tostring(report.interrupts), "casts cut short", report.interrupts >= 3 and COLORS.warn or nil },
        { tostring(#report.downranks), "lower-rank casts", #report.downranks > 0 and COLORS.warn or COLORS.good },
        { shards, "shards gained / used" .. (report.shardsEnd and (" · " .. report.shardsEnd .. " left") or "") },
        { tostring(report.petLost), "demon lost", report.petLost > 0 and COLORS.bad or COLORS.good },
    }
    -- The timing section above has the Life Taps and mana errors.
    if timing and timing.grade then table.remove(stats, 2) end
    -- Newer reports only (older saved fights don't have these).
    if report.failTotal then
        local reasons = {}
        for reason, count in pairs(report.fails or {}) do
            reasons[#reasons + 1] = count .. " " .. ((review.FailLabels or {})[reason] or reason)
        end
        stats[#stats + 1] = { tostring(report.failTotal), #reasons > 0 and table.concat(reasons, ", ")
            or "failed casts (range, sight...)",
            report.failTotal >= 6 and COLORS.bad or report.failTotal >= 2 and COLORS.warn or COLORS.good }
        stats[#stats + 1] = { tostring(report.cutCount or 0), "channels cut short"
            .. ((report.drainKills or 0) > 0 and (" · " .. report.drainKills .. " Drain Soul kills") or ""),
            (report.cutCount or 0) > 0 and COLORS.warn or COLORS.good }
        stats[#stats + 1] = { report.died and review.Clock(report.died) or "0",
            report.died and "you died" or "deaths", report.died and COLORS.bad or COLORS.good }
    end
    local cellW = math.floor((WIDTH - 2 * PAD - 12) / 3)
    for i, stat in ipairs(stats) do
        local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
        local x, cy = PAD + col * (cellW + 6), y - row * 46
        Rect(x, cy, cellW, 40, 1, 1, 1, 0.04, "BACKGROUND")
        local big = Text("GameFontNormalLarge")
        big:SetPoint("TOPLEFT", window.body, "TOPLEFT", x + 8, cy - 4)
        big:SetWidth(cellW - 12)
        big:SetText(stat[1])
        local c = stat[3] or { 1, 1, 1 }
        big:SetTextColor(c[1], c[2], c[3])
        local small = Text("GameFontDisableSmall")
        small:SetPoint("TOPLEFT", window.body, "TOPLEFT", x + 8, cy - 23)
        small:SetWidth(cellW - 12)
        small:SetWordWrap(false)
        small:SetText(stat[2])
    end
    y = y - math.ceil(#stats / 3) * 46 - 4

    -- Death recap: the last hits you took.
    if report.died then
        Begin("death", y)
        y = Heading(y, "Death at " .. review.Clock(report.died))
        local hits = report.deathHits or {}
        if #hits == 0 then
            local none = Text("GameFontHighlightSmall")
            none:SetPoint("TOPLEFT", window.body, "TOPLEFT", PAD, y)
            none:SetWidth(WIDTH - 2 * PAD)
            none:SetText("No readable hits before you died.")
            y = y - 16
        end
        for i = #hits, 1, -1 do
            local hit = hits[i]
            local line = Text("GameFontHighlightSmall")
            line:SetPoint("TOPLEFT", window.body, "TOPLEFT", PAD, y)
            line:SetWidth(WIDTH - 2 * PAD)
            line:SetText(string.format("|cff9e9a8f%.1f s|r   %d %s%s", hit.ago or 0, hit.amount or 0,
                (review.Schools or {})[hit.school] or "magic", hit.crit and " |cffe05a4f(crit)|r" or ""))
            y = y - 15
        end
        y = y - 6
    end

    -- What you cast, most first, in two columns.
    if report.spells and #report.spells > 0 then
        Begin("spells", y)
        y = Heading(y, "Spells cast")
        local shown = math.min(16, #report.spells)
        local colW = math.floor((WIDTH - 2 * PAD) / 2)
        for i = 1, shown do
            local spell = report.spells[i]
            local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
            local x, ly = PAD + col * colW, y - row * 15
            local name = Text("GameFontHighlightSmall")
            name:SetPoint("TOPLEFT", window.body, "TOPLEFT", x, ly)
            name:SetWidth(colW - 50)
            name:SetWordWrap(false)
            local label = spell.name
            -- A spell with a cast bar landing instantly is a proc
            -- (Nightfall's instant Shadow Bolt, for example).
            if spell.instant > 0 and spell.instant < spell.n then
                label = label .. " |cff9482c9(" .. spell.instant .. " instant)|r"
            end
            if spell.item then label = label .. " |cffffd133(item)|r" end
            name:SetText(label)
            local count = Text("GameFontHighlightSmall")
            count:SetPoint("TOPLEFT", window.body, "TOPLEFT", x + colW - 46, ly)
            count:SetWidth(36)
            count:SetJustifyH("RIGHT")
            count:SetText(tostring(spell.n))
            count:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
        end
        y = y - math.ceil(shown / 2) * 15 - 8
    end

    -- Timeline.
    Begin("timeline", y)
    y = Heading(y, "Timeline")
    local stripW = WIDTH - 2 * PAD
    Rect(PAD, y, stripW, 30, 0.09, 0.09, 0.11, 1, "BACKGROUND")
    local scale = stripW / math.max(1, report.duration)
    for _, mark in ipairs(report.marks or {}) do
        local kind = mark[2]
        local c = kind == "early" and { 1, 0.62, 0.15 } or kind == "tap" and GOLD or kind == "int" and COLORS.bad or kind == "oom" and { 0.3, 0.55, 1 }
            or kind == "fail" and COLORS.warn or kind == "cut" and { 0.9, 0.45, 0.8 }
            or kind == "death" and { 1, 1, 1 } or FEL
        local tall = kind == "death"
        Rect(PAD + math.max(0, math.min(stripW - 2, mark[1] * scale)), tall and y or y - 3, tall and 3 or 2,
            tall and 30 or 12, c[1], c[2], c[3], 1, tall and "OVERLAY" or "ARTWORK")
    end
    for _, gap in ipairs(report.gaps or {}) do
        Rect(PAD + gap[1] * scale, y - 18, math.max(2, gap[2] * scale), 8, COLORS.bad[1], COLORS.bad[2],
            COLORS.bad[3], 0.6, "ARTWORK")
    end
    if timing and timing.grade then
        if timing.endFrom then
            Rect(PAD + timing.endFrom * scale, y, math.max(1, stripW - timing.endFrom * scale), 30,
                GOLD[1], GOLD[2], GOLD[3], 0.12, "BORDER")
        end
        for _, drop in ipairs(timing.drops or {}) do
            Rect(PAD + math.max(0, drop[1]) * scale, y - 24, math.max(3, drop[2] * scale), 5,
                COLORS.bad[1], COLORS.bad[2], COLORS.bad[3], 0.9, "ARTWORK")
        end
    end
    local legend = Text("GameFontDisableSmall")
    legend:SetPoint("TOPLEFT", window.body, "TOPLEFT", PAD, y - 34)
    legend:SetWidth(stripW)
    legend:SetText("Top: |cff9482c9casts|r, |cffffd133Life Tap|r, |cffe05a4finterrupted|r, "
        .. "|cffe673ccchannel cut|r, |cfff0a121failed cast|r, |cff4d8cffno mana|r, |cffffffffdeath|r. "
        .. "Bottom: |cffe05a4fnot casting for 1.5 s or more|r."
        .. (timing and timing.grade and (" |cffff9e26Amber|r: early refresh. Thin red under it: DoT gap."
            .. (timing.endFrom and " Shaded: end of fight (est.)." or "")) or ""))
    y = y - 40 - legend:GetStringHeight()
    Begin(nil, y)

    local note = Text("GameFontDisableSmall")
    note:SetPoint("TOPLEFT", window.body, "TOPLEFT", PAD, y)
    note:SetWidth(WIDTH - 2 * PAD)
    note:SetText("Built from your own casts: Forever doesn't let addons read the combat log, so "
        .. "uptime and clips are estimates from base durations.")
    y = y - note:GetStringHeight() - 8
    -- Fixed window: the content scrolls. Room at the bottom so the guide's
    -- card never covers the last section.
    window.body:SetHeight(-y + (window.guideStep and 150 or 0))
    window.scroll:SetVerticalScroll(0)
    ApplyGuide()
end

local function ShowCopy()
    local report = review.History()[index]
    if not report then return end
    local box = window.copyBox
    box:SetText(review.Summary(report))
    box:Show()
    box:SetFocus()
    box:HighlightText()
end

local function SmallButton(parent, label, width, onClick)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width, 20)
    local text = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    text:SetPoint("CENTER")
    text:SetText(label)
    button.text = text
    local back = button:CreateTexture(nil, "ARTWORK")
    back:SetAllPoints()
    back:SetColorTexture(1, 0.82, 0.2, 0.08)
    local edge = button:CreateTexture(nil, "BORDER")
    edge:SetPoint("TOPLEFT", -1, 1)
    edge:SetPoint("BOTTOMRIGHT", 1, -1)
    edge:SetColorTexture(0, 0, 0, 0.7)
    button:SetScript("OnClick", onClick)
    button:SetScript("OnEnable", function() text:SetTextColor(1, 0.82, 0.2) end)
    button:SetScript("OnDisable", function() text:SetTextColor(0.4, 0.4, 0.4) end)
    return button
end

---------------------------------------------------------------------------
-- Guide: a short walkthrough. Each step scrolls the report to its section,
-- outlines it, and explains it in a card at the bottom of the window.
---------------------------------------------------------------------------
local GUIDE = {
    { title = "Welcome to Fight Review",
      text = "This short guide explains each part of a review and what to do about it. Grimoire records "
          .. "every fight longer than 20 seconds from your own casts and keeps the last 10 for each "
          .. "character. Pick a fight with the menu at the top, or step through them with the arrows." },
    { section = "header", title = "Your grade",
      text = "The score starts at 100 and loses points for DoTs falling off, time not casting, early "
          .. "re-casts, mana errors, interrupted or failed casts, cut channels, lower ranks, losing your "
          .. "demon and dying (most: DoT uptime 40, idle time 25, dying 15). A+ is 95 or more, A 90, B 80, "
          .. "C 70, D 60. The bars on the right compare it with earlier fights against the same enemy." },
    { section = "tips", title = "Top things to fix",
      text = "The three things that cost you the most, worst first. Red is serious, orange is worth fixing. "
          .. "Work on the first one until it stops showing up, then move to the next." },
    { section = "dots", title = "DoT uptime",
      text = "How much of each target's fight your DoTs and curse were up. Aim for 90% or more on long "
          .. "fights. A drop means it fell off before you refreshed it: refresh sooner. A clip means you "
          .. "re-cast it with lots of time left, which wastes a GCD and mana. These are estimates from your "
          .. "casts, so a resisted DoT still counts as up." },
    { section = "timing", title = "Timing",
      text = "Only with the timing scorecard on (Advanced features). On time means you recast a DoT between "
          .. "its early line and half a second after it expired; early wastes a GCD and late leaves a gap. "
          .. "Broke a DoT: you tapped with no tap fitting and that DoT then fell off. End-of-fight taps are "
          .. "estimated from the last part of a boss kill. Regen time is 5 s or more after your last "
          .. "mana-costing cast." },
    { section = "casting", title = "Casting",
      text = "Idle is time you weren't casting, channelling or wanding: keep a filler or your wand going. "
          .. "A mana error means you should have used Life Tap earlier. Interrupted casts come from moving "
          .. "or being kicked mid-cast. Lower ranks mean an old rank is still on your bars." },
    { section = "casting", title = "Failed casts, cut channels, deaths",
      text = "Failed casts are presses the game refused: out of range, out of line of sight, facing the wrong "
          .. "way, moving, or no target. Cut channels are Drain Life, Drain Soul or Hellfire stopped early. A "
          .. "Drain Soul that ends because the target died counts as a kill, not a cut." },
    { section = "death", title = "Death recap",
      text = "When you die, the review shows when and the last hits you took, newest first, with their "
          .. "school. Look for one big hit or many small ones, and whether a Healthstone, Death Coil or "
          .. "one less Life Tap would have saved you. Shown only for fights where you died." },
    { section = "spells", title = "Spells cast",
      text = "Every spell you cast, most first. \"Instant\" on a spell that normally has a cast bar is a "
          .. "proc, such as Nightfall's instant Shadow Bolt. \"Item\" marks potions, Healthstones and "
          .. "trinkets, so you can check you used them in a hard fight." },
    { section = "timeline", title = "Timeline",
      text = "Each mark on the top line is a cast, coloured for Life Taps, interrupted and failed casts, cut "
          .. "channels, mana errors and death. Red blocks underneath are gaps of 1.5 s or more without "
          .. "casting: clusters of them show where to tighten up." },
    { title = "Make it a habit",
      text = "After a fight, read the top tip and change one thing on the next pull. Copy summary gives you "
          .. "a one-line recap to paste in chat. In Settings you can have this window open by itself after "
          .. "boss fights. Reopen this guide any time with the ? button." },
}

local function ShowGuideStep()
    local step = GUIDE[window.guideStep]
    local card, outline = window.guideCard, window.guideOutline
    if not step then
        card:Hide()
        outline:Hide()
        return
    end
    card.count:SetText(window.guideStep .. " of " .. #GUIDE)
    card.title:SetText(step.title)
    card.text:SetText(step.text)
    card.back:SetEnabled(window.guideStep > 1)
    card.next.text:SetText(window.guideStep == #GUIDE and "Done" or "Next")
    card:Show()
    local section = step.section and window.sections and window.sections[step.section]
    if section and section.bottom then
        outline:ClearAllPoints()
        outline:SetPoint("TOPLEFT", window.body, "TOPLEFT", PAD - 6, section.top + 2)
        outline:SetSize(WIDTH - 2 * PAD + 12, math.max(20, section.top - section.bottom))
        outline:Show()
        local range = math.max(0, window.body:GetHeight() - window.scroll:GetHeight())
        window.scroll:SetVerticalScroll(math.min(range, math.max(0, -section.top - 6)))
    else
        outline:Hide()
        window.scroll:SetVerticalScroll(0)
    end
end

ApplyGuide = function()
    if window and window.guideCard then ShowGuideStep() end
end

local function GuideStart()
    WarlockHudDB = WarlockHudDB or {}
    WarlockHudDB.fightReviewGuideSeen = true
    window.guideStep = 1
    Render()
end

local function GuideStop()
    window.guideStep = nil
    Render()
end

local function BuildGuide()
    local outline = CreateFrame("Frame", nil, window.body)
    outline:SetFrameLevel(window.body:GetFrameLevel() + 5)
    local edges = {
        { "TOPLEFT", "TOPRIGHT", nil, 2 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 2 },
        { "TOPLEFT", "BOTTOMLEFT", 2, nil }, { "TOPRIGHT", "BOTTOMRIGHT", 2, nil },
    }
    for _, edge in ipairs(edges) do
        local line = outline:CreateTexture(nil, "OVERLAY")
        line:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.9)
        line:SetPoint(edge[1])
        line:SetPoint(edge[2])
        if edge[3] then line:SetWidth(edge[3]) else line:SetHeight(edge[4]) end
    end
    local wash = outline:CreateTexture(nil, "BACKGROUND")
    wash:SetAllPoints()
    wash:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.05)
    outline:Hide()
    window.guideOutline = outline

    local card = CreateFrame("Frame", nil, window)
    card:SetFrameLevel(window:GetFrameLevel() + 20)
    card:SetPoint("BOTTOMLEFT", window, "BOTTOMLEFT", 8, 36)
    card:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -8, 36)
    card:SetHeight(140)
    card:EnableMouse(true)
    local back = card:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(0.07, 0.06, 0.1, 0.97)
    local top = card:CreateTexture(nil, "BORDER")
    top:SetPoint("TOPLEFT")
    top:SetPoint("TOPRIGHT")
    top:SetHeight(2)
    top:SetColorTexture(FEL[1], FEL[2], FEL[3], 0.9)
    card.title = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    card.title:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -10)
    card.title:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    card.count = card:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    card.count:SetPoint("TOPRIGHT", card, "TOPRIGHT", -12, -12)
    card.text = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    card.text:SetPoint("TOPLEFT", card.title, "BOTTOMLEFT", 0, -6)
    card.text:SetPoint("RIGHT", card, "RIGHT", -12, 0)
    card.text:SetJustifyH("LEFT")
    card.text:SetJustifyV("TOP")
    card.text:SetWordWrap(true)
    card.text:SetSpacing(2)
    card.next = SmallButton(card, "Next", 70, function()
        if window.guideStep >= #GUIDE then GuideStop() return end
        window.guideStep = window.guideStep + 1
        ShowGuideStep()
    end)
    card.next:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -10, 8)
    card.back = SmallButton(card, "Back", 70, function()
        window.guideStep = math.max(1, window.guideStep - 1)
        ShowGuideStep()
    end)
    card.back:SetPoint("RIGHT", card.next, "LEFT", -6, 0)
    local skip = SmallButton(card, "Close guide", 90, GuideStop)
    skip:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 10, 8)
    card:Hide()
    window.guideCard = card
end

local function Build()
    window = CreateFrame("Frame", "WarlockHudFightReviewFrame", UIParent)
    window:SetSize(WIDTH + 26, HEIGHT)
    window:SetPoint("CENTER", UIParent, "CENTER", 0, 60)
    window:SetFrameStrata("DIALOG")
    window:SetClampedToScreen(true)
    window:SetMovable(true)
    window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", window.StopMovingOrSizing)
    window:Hide()
    WarlockHudWindowChrome.Apply(window, "Grimoire · Fight Review", function() window:Hide() end, 0.96)
    if UISpecialFrames then table.insert(UISpecialFrames, "WarlockHudFightReviewFrame") end

    -- The window keeps its size; the report scrolls inside it (mouse wheel
    -- or the scroll bar).
    local scroll = CreateFrame("ScrollFrame", nil, window, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", window, "TOPLEFT", 0, -30)
    scroll:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -24, 34)
    window.scroll = scroll
    window.body = CreateFrame("Frame", nil, scroll)
    window.body:SetSize(WIDTH, 100)
    scroll:SetScrollChild(window.body)

    window.next = SmallButton(window, ">", 22, function()
        index = math.max(1, index - 1); Render()
    end)
    window.next:SetPoint("TOPRIGHT", window, "TOPRIGHT", -30, -3)
    -- Fight picker: the shown fight (enemy, date, grade); click for the
    -- list of saved fights, newest first. The arrows step older / newer.
    local picker = SmallButton(window, "", 250, nil)
    picker.text:Hide()
    picker.label = picker:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    picker.label:SetPoint("LEFT", picker, "LEFT", 8, 0)
    picker.label:SetPoint("RIGHT", picker, "RIGHT", -18, 0)
    picker.label:SetJustifyH("LEFT")
    picker.label:SetWordWrap(false)
    local caret = WarlockHudWindowChrome.Chevron(picker, 11, 6, "DOWN")
    caret:SetPoint("RIGHT", picker, "RIGHT", -6, 0)
    picker:SetPoint("RIGHT", window.next, "LEFT", -4, 0)
    window.picker = picker
    local pickList = CreateFrame("Frame", nil, window)
    pickList:SetFrameStrata("FULLSCREEN_DIALOG")
    pickList:SetPoint("TOPLEFT", picker, "BOTTOMLEFT", 0, -2)
    pickList:SetWidth(250)
    pickList:EnableMouse(true)
    pickList:Hide()
    local listBack = pickList:CreateTexture(nil, "BACKGROUND")
    listBack:SetAllPoints()
    listBack:SetColorTexture(0.06, 0.05, 0.08, 0.98)
    local listEdge = pickList:CreateTexture(nil, "BORDER")
    listEdge:SetPoint("TOPLEFT", -1, 1)
    listEdge:SetPoint("BOTTOMRIGHT", 1, -1)
    listEdge:SetColorTexture(FEL[1], FEL[2], FEL[3], 0.6)
    listBack:SetDrawLayer("ARTWORK", -8)
    pickList.rows = {}
    window.pickList = pickList
    picker:SetScript("OnClick", function()
        if pickList:IsShown() then pickList:Hide(); return end
        local list = review.History()
        local p = Profile()
        local showGrade = p == nil or p.reviewShowGrade ~= false
        for _, row in ipairs(pickList.rows) do row:Hide() end
        for i, fight in ipairs(list) do
            local row = pickList.rows[i]
            if not row then
                row = CreateFrame("Button", nil, pickList)
                row:SetSize(246, 20)
                row:SetPoint("TOPLEFT", pickList, "TOPLEFT", 2, -2 - (i - 1) * 20)
                local hover = row:CreateTexture(nil, "HIGHLIGHT")
                hover:SetAllPoints()
                hover:SetColorTexture(FEL[1], FEL[2], FEL[3], 0.25)
                row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                row.text:SetPoint("LEFT", row, "LEFT", 6, 0)
                row.text:SetPoint("RIGHT", row, "RIGHT", -6, 0)
                row.text:SetJustifyH("LEFT")
                row.text:SetWordWrap(false)
                pickList.rows[i] = row
            end
            row.text:SetText(FightLabel(fight, showGrade) .. "  |cff9e9a8f" .. review.Clock(fight.duration or 0) .. "|r")
            local c = i == index and GOLD or { 1, 1, 1 }
            row.text:SetTextColor(c[1], c[2], c[3])
            row:SetScript("OnClick", function()
                index = i
                pickList:Hide()
                Render()
            end)
            row:Show()
        end
        pickList:SetHeight(4 + #list * 20)
        pickList:Show()
    end)
    -- A click anywhere else closes the list.
    pickList:RegisterEvent("GLOBAL_MOUSE_DOWN")
    pickList:SetScript("OnEvent", function(self)
        if self:IsShown() and not self:IsMouseOver() and not picker:IsMouseOver() then self:Hide() end
    end)
    window.prev = SmallButton(window, "<", 22, function()
        index = math.min(#review.History(), index + 1); Render()
    end)
    window.prev:SetPoint("RIGHT", picker, "LEFT", -4, 0)
    window.prev:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM"); GameTooltip:SetText("Older fight"); GameTooltip:Show()
    end)
    window.prev:SetScript("OnLeave", function() GameTooltip:Hide() end)
    window.next:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM"); GameTooltip:SetText("Newer fight"); GameTooltip:Show()
    end)
    window.next:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- Grade badge.
    local grade = CreateFrame("Frame", nil, window.body)
    grade:SetSize(54, 54)
    grade:SetPoint("TOPLEFT", window.body, "TOPLEFT", PAD, -6)
    grade.ring = grade:CreateTexture(nil, "BORDER")
    grade.ring:SetAllPoints()
    grade.ring:SetTexture(MASK)
    local inner = grade:CreateTexture(nil, "ARTWORK")
    inner:SetPoint("TOPLEFT", 3, -3)
    inner:SetPoint("BOTTOMRIGHT", -3, 3)
    inner:SetTexture(MASK)
    inner:SetVertexColor(0.1, 0.08, 0.14, 1)
    grade.text = grade:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    grade.text:SetTextColor(1, 1, 1)
    grade.text:SetPoint("CENTER", 0, 0)
    window.grade = grade

    window.copy = SmallButton(window, "Copy summary", 110, ShowCopy)
    window.copy:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -PAD, 9)
    local settings = SmallButton(window, "Settings", 80, function()
        if WarlockHudSettingsWindow and WarlockHudSettingsWindow.Open then
            WarlockHudSettingsWindow.Open("review")
        end
    end)
    settings:SetPoint("RIGHT", window.copy, "LEFT", -8, 0)
    local guide = SmallButton(window, "?", 22, function()
        if window.guideStep then GuideStop() else GuideStart() end
    end)
    guide:SetPoint("RIGHT", settings, "LEFT", -8, 0)
    guide:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText("How to read this review"); GameTooltip:Show()
    end)
    guide:SetScript("OnLeave", function() GameTooltip:Hide() end)
    BuildGuide()

    local box = CreateFrame("EditBox", nil, window, "InputBoxTemplate")
    box:SetSize(WIDTH - 2 * PAD - 220, 20)
    box:SetPoint("BOTTOMLEFT", window, "BOTTOMLEFT", PAD + 6, 9)
    box:SetAutoFocus(false)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus(); self:Hide() end)
    box:SetScript("OnEditFocusLost", function(self) self:Hide() end)
    box:Hide()
    window.copyBox = box
    window:SetScript("OnShow", Render)
    window:SetScript("OnHide", function() window.guideStep = nil end)
end

function review.Open(which)
    if not window then Build() end
    index = which or 1
    -- The first time a review is shown, the guide starts by itself.
    WarlockHudDB = WarlockHudDB or {}
    if not WarlockHudDB.fightReviewGuideSeen and review.History()[1] then
        WarlockHudDB.fightReviewGuideSeen = true
        window.guideStep = 1
    end
    if window:IsShown() then Render() else window:Show() end
end

-- Opens the window with the guide running (settings page button).
function review.OpenGuide()
    review.Open(1)
    GuideStart()
end

function review.Toggle()
    if window and window:IsShown() then window:Hide() else review.Open(1) end
end

function review.OnNewReport(report)
    local p = Profile()
    if window and window:IsShown() then index = 1; Render() end
    if p and p.reviewChatLine then
        print("|cff9482c9Grimoire:|r " .. review.Summary(report)
            .. " |Haddon:grimoire:review|h|cffffd133[Open review]|r|h")
    end
    -- Tips page (Advanced features): point at the guide for the top fix.
    if report.timing and WarlockHudTips and WarlockHudTips.AfterReview then
        pcall(WarlockHudTips.AfterReview, report)
    end
    local mode = p and p.reviewOpen or "MANUAL"
    if mode == "ALL" or (mode == "BOSS" and report.boss) then review.Open(1) end
end

-- [Open review] in the chat line.
if hooksecurefunc and SetItemRef then
    hooksecurefunc("SetItemRef", function(link)
        if link == "addon:grimoire:review" then pcall(review.Open, 1) end
    end)
end
