-- Fight review: records each fight from your own casts and turns it into a
-- short report (grade, top tips, DoT uptime, idle time, mana errors...).
-- Forever does not let addons read the combat log, so everything here comes
-- from your own UNIT_SPELLCAST_* events, UI error messages, your shard count,
-- your target and the hits you take (UNIT_COMBAT on the player). DoT uptime
-- and clipping are estimates from cast times and base durations; the window
-- labels them "est.". Nothing here reads auras, and nothing does arithmetic
-- on secret values (each value is checked readable first). The window is in
-- Warlock_Hud_FightReviewUI.lua.
WarlockHudFightReview = {}
local review = WarlockHudFightReview

local HISTORY = 10
local GCD = 1.5
local MAX_MARKS = 400
-- Casts at an enemy this many seconds before combat starts belong to the
-- fight (the opener: a Shadow Bolt, Corruption or curse that pulls).
local PREPULL = 6
-- Hits kept for the death recap.
local DEATH_HITS = 5
local DEATH_WINDOW = 8

-- Channels report success as they start; CHANNEL_STOP closes them.
local CHANNELS = { ["Drain Life"] = true, ["Drain Soul"] = true, ["Drain Mana"] = true,
    ["Health Funnel"] = true, ["Hellfire"] = true, ["Rain of Fire"] = true }

local SCHOOLS = { [1] = "Physical", [2] = "Holy", [4] = "Fire", [8] = "Nature", [16] = "Frost",
    [32] = "Shadow", [64] = "Arcane" }

-- Failed casts worth counting, by reason. Cooldown and "another action in
-- progress" errors are button mashing, not lost time, so they're left out.
local FAIL_KEYS = {
    range = { "ERR_OUT_OF_RANGE", "SPELL_FAILED_OUT_OF_RANGE", "ERR_SPELL_OUT_OF_RANGE" },
    sight = { "SPELL_FAILED_LINE_OF_SIGHT" },
    facing = { "SPELL_FAILED_UNIT_NOT_INFRONT", "ERR_BADATTACKFACING", "SPELL_FAILED_NOT_INFRONT" },
    moving = { "SPELL_FAILED_MOVING", "ERR_SPELL_FAILED_MOVING" },
    target = { "SPELL_FAILED_BAD_TARGETS", "SPELL_FAILED_BAD_IMPLICIT_TARGETS", "ERR_GENERIC_NO_TARGET",
        "SPELL_FAILED_TARGETS_DEAD", "ERR_INVALID_ATTACK_TARGET" },
}
local FAIL_TEXT = {}
for reason, keys in pairs(FAIL_KEYS) do
    for _, key in ipairs(keys) do
        if type(_G[key]) == "string" then FAIL_TEXT[_G[key]] = reason end
    end
end
local FAIL_LABELS = { range = "out of range", sight = "line of sight", facing = "facing",
    moving = "moving", target = "no valid target" }
review.FailLabels = FAIL_LABELS

-- Base durations (seconds) for the effects the review tracks. A few low
-- ranks are shorter.
local DURATIONS = {
    ["Corruption"] = 18, ["Immolate"] = 15, ["Bane of Agony"] = 24, ["Bane of Doom"] = 60,
    ["Siphon Life"] = 30, ["Curse of the Elements"] = 300, ["Curse of Weakness"] = 120,
    ["Curse of Recklessness"] = 120, ["Curse of Tongues"] = 30, ["Curse of Exhaustion"] = 12,
}
local RANK_DURATIONS = { [172] = 12, [6222] = 15 }
local CURSES = { ["Curse of the Elements"] = true, ["Curse of Weakness"] = true,
    ["Curse of Recklessness"] = true, ["Curse of Tongues"] = true, ["Curse of Exhaustion"] = true }
local TRACKED_BY_ID = {}
for _, spell in ipairs(WarlockHudEffects and WarlockHudEffects.Spells or {}) do
    if DURATIONS[spell.name] then
        for _, id in ipairs(spell.ids) do TRACKED_BY_ID[id] = spell.name end
    end
end

local current -- the fight being recorded
local lastEncounter

local function Profile()
    return WarlockHudAPI and WarlockHudAPI.GetProfile and WarlockHudAPI.GetProfile() or nil
end

local function Plain(value)
    return value ~= nil and not (issecretvalue and issecretvalue(value))
end

local function Read(fn, ...)
    if not fn then return nil end
    local ok, value = pcall(fn, ...)
    if ok and Plain(value) then return value end
    return nil
end

local function SpellName(spellID)
    if TRACKED_BY_ID[spellID] then return TRACKED_BY_ID[spellID] end
    return C_Spell and Read(C_Spell.GetSpellName, spellID)
end

local function ShardCount()
    return WarlockHudShards and WarlockHudShards.GetCount() or nil
end

local function TargetKey()
    local guid = Read(UnitGUID, "target")
    if type(guid) == "string" then return guid end
    return Read(UnitExists, "target") and "target" or nil
end

-- Saved history, per character, newest first.
local function History()
    WarlockHudDB = WarlockHudDB or {}
    WarlockHudDB.fightReviews = WarlockHudDB.fightReviews or {}
    local name = Read(UnitName, "player") or "?"
    local realm = Read(GetRealmName) or ""
    local key = name .. "-" .. realm
    WarlockHudDB.fightReviews[key] = WarlockHudDB.fightReviews[key] or {}
    return WarlockHudDB.fightReviews[key]
end
review.History = History

function review.Clear()
    local list = History()
    for index = #list, 1, -1 do list[index] = nil end
end

---------------------------------------------------------------------------
-- Recording
---------------------------------------------------------------------------
local function Now() return GetTime() end

local function Mark(kind, at)
    if not current or #current.marks >= MAX_MARKS then return end
    current.marks[#current.marks + 1] = { (at or Now()) - current.start, kind }
end

-- True for item and other non-spellbook casts (potions, Healthstones,
-- trinkets); nil when the client can't say.
local function IsItemSpell(spellID)
    local checker = C_SpellBook and C_SpellBook.IsSpellKnown or IsPlayerSpell
    if not checker then return nil end
    local known = Read(checker, spellID)
    if known == nil then return nil end
    return known == false
end

local function Busy(from, to)
    if not current or not from or not to or to <= from then return end
    current.busy[#current.busy + 1] = { from, to }
end

local function NoteTarget()
    if not current then return end
    local key = TargetKey()
    local previous = current.targetKey
    if previous and previous ~= key then current.lastSeen[previous] = Now() end
    current.targetKey = key
    if key then
        current.lastSeen[key] = nil
        -- Only enemies name the fight (not a friend you targeted).
        if not current.names[key] and Read(UnitCanAttack, "player", "target") == true then
            current.names[key] = Read(UnitName, "target")
        end
        local level = Read(UnitLevel, "target")
        local class = Read(UnitClassification, "target")
        if level == -1 or class == "worldboss" then
            current.boss = true
            current.bossName = current.bossName or current.names[key]
        end
    end
end

local casting -- { start, channel, name, ends } for the cast or channel in progress
local autoRepeatSince
local prepull = {} -- casts at an enemy just before combat started
local hits = {} -- recent hits on you, for the death recap

local function PrunePrepull(now)
    while prepull[1] and now - (prepull[1].castStart or prepull[1].at) > PREPULL do
        table.remove(prepull, 1)
    end
end

local Record -- defined below Start

local function Start()
    local p = Profile()
    if p and p.reviewEnabled == false then return end
    local now = Now()
    current = {
        start = now, busy = {}, marks = {}, casts = {}, effects = {}, lastSeen = {},
        names = {}, dead = {}, taps = 0, oom = {}, interrupts = 0, downranks = {},
        shardsStart = ShardCount(), shardsGained = 0, shardsUsed = 0,
        petAtStart = Read(UnitExists, "pet") == true, petLost = 0,
        zone = Read(GetRealZoneText) or "",
        spells = {}, fails = {}, lastFail = {}, cuts = {}, cutTime = 0, drainKills = 0,
        timing = { taps = {}, gaps = {}, trance = {}, spends = {}, deaths = {} },
    }
    -- The opener: start the fight at the first cast that pulled it, and
    -- record those casts as part of the fight.
    PrunePrepull(now)
    for _, entry in ipairs(prepull) do
        current.start = math.min(current.start, entry.castStart or entry.at)
    end
    if casting and casting.start and now - casting.start <= PREPULL then
        current.start = math.min(current.start, casting.start)
    end
    for _, entry in ipairs(prepull) do
        if entry.key and entry.targetName and not current.names[entry.key] then
            current.names[entry.key] = entry.targetName
        end
        Record(entry)
    end
    for index = #prepull, 1, -1 do prepull[index] = nil end
    current.lastShards = current.shardsStart
    if lastEncounter and Now() - lastEncounter.at < 10 then
        current.boss, current.bossName = true, lastEncounter.name
    end
    local spec = WarlockHudSpecAuras and WarlockHudSpecAuras.Spec
    if spec then
        local ok, tree, points = pcall(spec)
        if ok and points then
            current.spec = (tree and WarlockHudSpecAuras.Labels[tree] or "Warlock")
                .. " (" .. points.affliction .. "/" .. points.demonology .. "/" .. points.destruction .. ")"
        end
    end
    NoteTarget()
end

-- One successful cast: { at, spellID, name, key, castStart, channel, item }.
-- castStart is set for a cast with a cast bar; neither it nor channel for an
-- instant.
Record = function(entry)
    if not current then return end
    local now, name, spellID = entry.at, entry.name, entry.spellID
    current.casts[#current.casts + 1] = now
    current.lastSpell, current.lastSpellAt = name, now
    if entry.channel then
        -- CHANNEL_STOP closes the busy span.
    elseif entry.castStart then
        Busy(entry.castStart, now)
    else
        Busy(now, now + GCD)
    end
    if type(name) == "string" then
        local spell = current.spells[name]
        if not spell then
            spell = { n = 0, instant = 0, item = entry.item }
            current.spells[name] = spell
        end
        spell.n = spell.n + 1
        if not entry.castStart and not entry.channel then spell.instant = spell.instant + 1 end
    end
    if name == "Life Tap" or name == "Dark Pact" then
        current.taps = current.taps + 1
        Mark("tap", now)
    else
        Mark("cast", now)
    end
    local tracked = TRACKED_BY_ID[spellID] and name
    if tracked then
        local key = entry.key or "target"
        current.effects[tracked] = current.effects[tracked] or {}
        local list = current.effects[tracked][key] or {}
        current.effects[tracked][key] = list
        list[#list + 1] = { now, RANK_DURATIONS[spellID] or DURATIONS[tracked] }
        current.lastSeen[key] = nil
    end
end

local function OnSucceeded(spellID)
    if not Plain(spellID) or type(spellID) ~= "number" then return end
    local now = Now()
    local name = SpellName(spellID)
    local entry = { at = now, spellID = spellID, name = name, key = TargetKey(), item = IsItemSpell(spellID) }
    if casting and casting.stopped and now - casting.stopped > 0.3 then
        -- A cast that stopped without succeeding (cancelled); this one is new.
        casting = nil
    end
    if CHANNELS[name] or (casting and casting.channel) then
        entry.channel = true
    elseif casting then
        entry.castStart = casting.start
        casting = nil
    end
    if current then
        Record(entry)
    elseif Read(UnitCanAttack, "player", "target") == true then
        -- Maybe the opener of a fight that hasn't started yet.
        entry.targetName = Read(UnitName, "target")
        prepull[#prepull + 1] = entry
        PrunePrepull(now)
    end
end

-- Called by SpellFeedback/Warlock_Hud_Downranks.lua for a lower-rank cast.
function WarlockHudFightReviewNote(kind, text)
    if not current or kind ~= "downrank" or type(text) ~= "string" then return end
    current.downranks[#current.downranks + 1] = text
end

-- Called by Timing/Warlock_Hud_Timing.lua (Advanced features): Life Taps
-- with how many fit, short gaps before a refresh, Shadow Trance procs,
-- mana spent (for the 5-second rule) and early refreshes.
function review.NoteTiming(kind, data)
    if not current then return end
    local timing = current.timing
    local now = Now()
    if kind == "tap" and type(data) == "table" then
        if #timing.taps < MAX_MARKS then
            timing.taps[#timing.taps + 1] = { at = now - current.start, fit = data.fit, due = data.due,
                dueEnds = data.dueEnds and (data.dueEnds - current.start) or nil, key = data.key }
        end
    elseif kind == "gap" and type(data) == "table" then
        timing.gaps[#timing.gaps + 1] = data.fit and true or false
    elseif kind == "trance" then
        timing.trance[data] = (timing.trance[data] or 0) + 1
    elseif kind == "spend" then
        if #timing.spends < MAX_MARKS * 2 then timing.spends[#timing.spends + 1] = now - current.start end
    elseif kind == "early" then
        Mark("early", now)
    elseif kind == "died" then
        -- A mob seen dead (target, focus, mouseover or a nameplate unit): its
        -- DoTs ending then are not drops, late refreshes or broken taps.
        timing.deaths[#timing.deaths + 1] = now
        if type(data) == "string" and not current.dead[data] then current.dead[data] = now end
    end
end

local function Finish()
    if not current then return end
    local fight = current
    current = nil
    local now = Now()
    if autoRepeatSince then
        current = fight
        Busy(autoRepeatSince, now)
        current = nil
        autoRepeatSince = now
    end
    fight.duration = now - fight.start
    -- Mana left at the end (readable once combat is over).
    local mana, manaMax = Read(UnitPower, "player", 0), Read(UnitPowerMax, "player", 0)
    if type(mana) == "number" and type(manaMax) == "number" and manaMax > 0 then
        fight.manaEnd = mana / manaMax * 100
    end
    local p = Profile()
    local minimum = p and tonumber(p.reviewMinSeconds) or 20
    if fight.duration < minimum or #fight.casts == 0 then return end
    local report = review.Analyze(fight, now)
    local list = History()
    table.insert(list, 1, report)
    while #list > HISTORY do table.remove(list) end
    if review.OnNewReport then review.OnNewReport(report) end
end

---------------------------------------------------------------------------
-- Analysis
---------------------------------------------------------------------------
local function Clock(seconds)
    seconds = math.max(0, math.floor(seconds + 0.5))
    return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end
review.Clock = Clock

-- "812 Shadow (crit), 640 Physical" from the death recap, newest first.
function review.HitList(list, limit)
    local parts = {}
    if type(list) ~= "table" then return "" end
    for index = #list, 1, -1 do
        local hit = list[index]
        parts[#parts + 1] = hit.amount .. " " .. (SCHOOLS[hit.school] or "magic") .. (hit.crit and " (crit)" or "")
        if limit and #parts >= limit then break end
    end
    return table.concat(parts, ", ")
end
review.Schools = SCHOOLS

---------------------------------------------------------------------------
-- Timing scorecard (Advanced features): refresh timing, Life Taps, gaps,
-- Shadow Trance, regen time and mana left. Estimates from your own casts.
---------------------------------------------------------------------------
local function TimingGrade(s)
    return s >= 97 and "A+" or s >= 93 and "A" or s >= 90 and "A-" or s >= 87 and "B+" or s >= 83 and "B"
        or s >= 80 and "B-" or s >= 77 and "C+" or s >= 73 and "C" or s >= 70 and "C-" or s >= 60 and "D" or "F"
end

local function AnalyzeTiming(fight, report, finishedAt)
    local timing = fight.timing
    if not timing then return nil end
    local early = WarlockHudTiming and WarlockHudTiming.EARLY or {}
    local active = math.max(1, finishedAt - fight.start)
    local out = { refresh = {}, drops = {}, fixes = {} }
    -- Refresh timing: each recast against when the last cast was due to end.
    local recasts = {} -- name -> key -> list of recast times (fight seconds)
    for name, perTarget in pairs(fight.effects) do
        if early[name] and not CURSES[name] then
            local row = { name = name, ontime = 0, early = 0, late = 0, points = {}, earlyLeft = 0 }
            for key, list in pairs(perTarget) do
                -- Without a readable GUID every mob shares "target": two casts
                -- there may be on different mobs, so they aren't scored.
                if key == "target" then list = {} end
                for index = 2, #list do
                    local prev, cast = list[index - 1], list[index]
                    local delta = cast[1] - (prev[1] + prev[2])
                    local diedBetween = false
                    if key == "target" then
                        for _, at in ipairs(timing.deaths or {}) do
                            if at > prev[1] and at <= cast[1] then diedBetween = true end
                        end
                    end
                    if diedBetween then
                        -- A new mob, not a refresh.
                    elseif delta < -(early[name] or 3) then
                        row.early = row.early + 1
                        row.earlyLeft = row.earlyLeft - delta
                    elseif delta <= 0.5 then
                        row.ontime = row.ontime + 1
                    elseif delta <= 10 then
                        row.late = row.late + 1
                        out.drops[#out.drops + 1] = { prev[1] + prev[2] - fight.start, delta }
                    end
                    if not diedBetween and delta <= 10 and #row.points < 40 then
                        row.points[#row.points + 1] = math.max(-8, math.min(4, delta))
                    end
                    recasts[name] = recasts[name] or {}
                    recasts[name][key] = recasts[name][key] or {}
                    table.insert(recasts[name][key], cast[1] - fight.start)
                end
            end
            if row.ontime + row.early + row.late > 0 then out.refresh[#out.refresh + 1] = row end
        end
    end
    table.sort(out.refresh, function(a, b) return a.name < b.name end)

    -- End of fight (est.): on a boss kill, the last share of the fight
    -- stands in for "under the boss line" (target health is hidden in combat).
    local p = Profile()
    local line = p and p.advEndFightHealth or 15
    local killed = fight.targetKey and fight.dead[fight.targetKey]
    if report.boss and killed then
        out.endFrom = math.max(0, (finishedAt - fight.start) * (1 - line / 100))
        out.endLine = line
    end

    -- Life Taps: good, broke a DoT (tapped with none fitting, then that DoT
    -- was refreshed late or not at all) or after end mode began.
    local taps = { total = #timing.taps, good = 0, broke = 0, late = 0 }
    for _, tap in ipairs(timing.taps) do
        local broke = false
        if tap.fit == 0 and tap.due and tap.dueEnds then
            broke = true
            for _, list in pairs(recasts[tap.due] or {}) do
                for _, at in ipairs(list) do
                    if at >= tap.dueEnds - (early[tap.due] or 3) and at <= tap.dueEnds + 0.5 then broke = false end
                end
            end
            local diedAt = tap.key and fight.dead[tap.key]
            if diedAt and diedAt - fight.start <= tap.dueEnds + 0.5 then broke = false end
            if broke then out.firstBroke = out.firstBroke or tap end
        end
        if broke then
            taps.broke = taps.broke + 1
        elseif out.endFrom and tap.at >= out.endFrom then
            taps.late = taps.late + 1
        else
            taps.good = taps.good + 1
        end
    end
    out.taps = taps
    local filled = 0
    for _, fit in ipairs(timing.gaps) do if fit then filled = filled + 1 end end
    out.gaps = { filled = filled, total = #timing.gaps }
    out.trance = { up = timing.trance.up or 0, used = timing.trance.used or 0, lost = timing.trance.lost or 0 }
    out.oom = #report.oom
    out.manaEnd = fight.manaEnd
    -- Regen: time 5 s or more after your last mana-costing cast.
    local regen, last = 0, 0
    for _, at in ipairs(timing.spends) do
        if at - last > 5 then regen = regen + (at - last - 5) end
        last = math.max(last, at)
    end
    if active - last > 5 then regen = regen + (active - last - 5) end
    out.regenPct = #timing.spends > 0 and math.min(1, regen / active) or nil

    -- Score.
    local earlyCount, lateCount = 0, 0
    for _, row in ipairs(out.refresh) do
        earlyCount, lateCount = earlyCount + row.early, lateCount + row.late
    end
    out.early, out.late = earlyCount, lateCount
    local score = 100 - math.min(25, earlyCount * 4) - math.min(20, lateCount * 3) - math.min(24, taps.broke * 8)
        - math.min(12, taps.late * 4) - math.min(12, out.trance.lost * 4) - math.min(15, out.oom * 5)
    if out.gaps.total >= 3 then score = score - 15 * (1 - filled / out.gaps.total) end
    if report.boss and killed and out.manaEnd and out.manaEnd > 10 then
        score = score - math.min(10, (out.manaEnd - 10) / 2)
    end
    out.score = math.max(0, math.floor(score + 0.5))
    out.grade = TimingGrade(out.score)
    for _, older in ipairs(History()) do
        if older.title == report.title and older.timing and older.timing.grade then
            out.prev = older.timing.grade
            break
        end
    end

    -- Top timing fixes, worst first.
    local fixes = {}
    local function Fix(weight, level, text, advice, short)
        fixes[#fixes + 1] = { weight = weight, level = level, text = text, advice = advice, short = short }
    end
    if out.firstBroke then
        local tap = out.firstBroke
        Fix(30 + taps.broke * 8, "bad", tap.due .. " fell off during a Life Tap chain at " .. Clock(tap.at)
                .. (taps.broke > 1 and (" (" .. taps.broke .. " times)") or "") .. ".",
            "TapWise showed no taps fitting (or x1, amber) and you tapped anyway. Refresh the amber DoT first.",
            "don't tap again when the icon is amber")
    end
    for _, row in ipairs(out.refresh) do
        if row.early >= 2 then
            Fix(row.early * 4, "warn", row.name .. " refreshed early " .. row.early .. " times (avg. "
                    .. string.format("%.0f", row.earlyLeft / row.early) .. " s left).",
                "About " .. row.early .. " wasted GCDs. Wait for the green flash on its icon.",
                "wait for the green flash on " .. row.name)
        end
        if row.late >= 2 then
            Fix(row.late * 3, "warn", row.name .. " refreshed late " .. row.late .. " times.",
                "It fell off before you recast it. Recast as soon as its icon flashes green.",
                "recast " .. row.name .. " on the green flash")
        end
    end
    if taps.late > 0 then
        Fix(taps.late * 4, "warn", taps.late .. " Life " .. (taps.late == 1 and "Tap" or "Taps") .. " after the boss went under "
                .. line .. "% (est.).",
            (out.manaEnd and ("You ended with " .. math.floor(out.manaEnd + 0.5) .. "% mana. ") or "")
                .. "Near the end, tap only when you can't afford your next spell.",
            "stop tapping in the last " .. line .. "%")
    end
    if out.gaps.total >= 3 and out.gaps.total - filled >= 2 then
        Fix((out.gaps.total - filled) * 2, "warn", (out.gaps.total - filled) .. " of " .. out.gaps.total
                .. " short gaps before a refresh went to a spell that didn't fit.",
            "Use the chip beside the Life Tap icon: Life Tap or Immolate fit 1.5 s, Shadow Bolt 2.5 s.",
            "use the gap filler chip")
    end
    if out.trance.lost > 0 then
        Fix(out.trance.lost * 4, "warn", out.trance.lost .. " Shadow Trance " .. (out.trance.lost == 1 and "proc" or "procs")
                .. " ran out unused.", "Cast the instant Shadow Bolt as soon as it lights up.", "use Shadow Trance")
    end
    if report.boss and killed and out.manaEnd and out.manaEnd >= 25 then
        Fix((out.manaEnd - 10) / 3, "warn", math.floor(out.manaEnd + 0.5) .. "% mana left at the kill.",
            "Fewer Life Taps late in the fight: aim for under 10% at the kill.", "end the fight with less mana")
    end
    table.sort(fixes, function(a, b) return a.weight > b.weight end)
    while #fixes > 3 do table.remove(fixes) end
    out.fixes = fixes
    return out
end
review.TimingGrade = TimingGrade

local function Analyze(fight, finishedAt)
    local duration = fight.duration
    -- After you die nothing more is yours to cast or refresh.
    if fight.died and fight.died < finishedAt then finishedAt = fight.died end
    local active = math.max(1, finishedAt - fight.start)
    local report = {
        title = fight.bossName or (fight.names[fight.targetKey or ""] ) or "Fight",
        boss = fight.boss and true or false, zone = fight.zone, spec = fight.spec,
        duration = duration, at = time and time() or 0, casts = #fight.casts,
        taps = fight.taps, oom = {}, interrupts = fight.interrupts,
        downranks = fight.downranks, petLost = fight.petLost,
        shardsGained = fight.shardsGained, shardsUsed = fight.shardsUsed,
        shardsEnd = ShardCount(), effects = {}, gaps = {}, marks = fight.marks,
        died = fight.died and (fight.died - fight.start) or nil, deathHits = fight.deathHits,
        spells = {}, fails = fight.fails, failTotal = 0, cuts = {}, cutCount = 0,
        cutTime = fight.cutTime, drainKills = fight.drainKills,
    }
    -- What you cast, most first.
    for name, spell in pairs(fight.spells) do
        report.spells[#report.spells + 1] = { name = name, n = spell.n, instant = spell.instant, item = spell.item }
    end
    table.sort(report.spells, function(a, b)
        if a.n ~= b.n then return a.n > b.n end
        return a.name < b.name
    end)
    for _, count in pairs(fight.fails) do report.failTotal = report.failTotal + count end
    for name, count in pairs(fight.cuts) do
        report.cuts[#report.cuts + 1] = { name = name, n = count }
        report.cutCount = report.cutCount + count
    end
    table.sort(report.cuts, function(a, b) return a.n > b.n end)
    if not fight.bossName then
        -- The target you spent the most casts on names the fight.
        local best, bestCount = nil, 0
        for _, perTarget in pairs(fight.effects) do
            for key, list in pairs(perTarget) do
                if #list > bestCount and fight.names[key] then best, bestCount = key, #list end
            end
        end
        if best then report.title = fight.names[best] end
    end
    -- Who you fought: every enemy you targeted or put a DoT on, same names
    -- counted together, the one that names the fight first.
    local seen, enemies = {}, {}
    for _, name in pairs(fight.names) do
        if type(name) == "string" and name ~= "" then
            if not seen[name] then
                seen[name] = { name = name, count = 0 }
                enemies[#enemies + 1] = seen[name]
            end
            seen[name].count = seen[name].count + 1
        end
    end
    if fight.bossName and not seen[fight.bossName] then
        seen[fight.bossName] = { name = fight.bossName, count = 1 }
        enemies[#enemies + 1] = seen[fight.bossName]
    end
    table.sort(enemies, function(a, b)
        if (a.name == report.title) ~= (b.name == report.title) then return a.name == report.title end
        if a.count ~= b.count then return a.count > b.count end
        return a.name < b.name
    end)
    report.enemies = enemies
    for _, at in ipairs(fight.oom) do report.oom[#report.oom + 1] = at - fight.start end

    -- Idle: time in the fight not covered by a cast, channel, GCD or wand.
    table.sort(fight.busy, function(a, b) return a[1] < b[1] end)
    local cursor, idle, longest = fight.start, 0, 0
    for _, span in ipairs(fight.busy) do
        if span[1] > cursor then
            local gap = span[1] - cursor
            if gap >= 0.5 then idle = idle + gap end
            if gap > longest then longest = gap end
            if gap >= 1.5 then report.gaps[#report.gaps + 1] = { cursor - fight.start, gap } end
        end
        if span[2] > cursor then cursor = span[2] end
    end
    local tail = finishedAt - cursor
    if tail > 3 then
        -- After your last cast the fight may simply be ending (loot, the
        -- last enemy fleeing); count up to 3 s of it.
        tail = 3
    end
    if tail > 0.5 then idle = idle + tail end
    report.idle, report.longestGap = idle, longest
    report.idlePct = math.min(1, idle / active)

    -- DoT uptime per effect, over each target's time in the fight.
    local totalWindow, totalCovered = 0, 0
    for name, perTarget in pairs(fight.effects) do
        local window, covered, drops, dropTime, clips = 0, 0, 0, 0, 0
        local lastFell
        for key, list in pairs(perTarget) do
            local first = list[1][1]
            local stop = fight.dead[key] or fight.lastSeen[key] or finishedAt
            if stop - first >= 6 then
                window = window + (stop - first)
                for index, cast in ipairs(list) do
                    local expires = cast[1] + cast[2]
                    local nextCast = list[index + 1]
                    local upTo = math.min(expires, nextCast and nextCast[1] or stop, stop)
                    if upTo > cast[1] then covered = covered + (upTo - cast[1]) end
                    if nextCast then
                        local remaining = expires - nextCast[1]
                        if remaining > cast[2] * 0.3 and remaining > 3 then clips = clips + 1 end
                        if nextCast[1] - expires > 1 and expires < stop then
                            drops = drops + 1
                            dropTime = dropTime + (math.min(nextCast[1], stop) - expires)
                            lastFell = expires - fight.start
                        end
                    elseif expires < stop - 1 then
                        drops = drops + 1
                        dropTime = dropTime + (stop - expires)
                        lastFell = expires - fight.start
                    end
                end
            end
        end
        if window > 0 then
            report.effects[#report.effects + 1] = { name = name, uptime = math.min(1, covered / window),
                drops = drops, dropTime = dropTime, clips = clips, curse = CURSES[name] or false,
                lastFell = lastFell }
            if not CURSES[name] then
                totalWindow, totalCovered = totalWindow + window, totalCovered + covered
            end
        end
    end
    table.sort(report.effects, function(a, b)
        if a.curse ~= b.curse then return not a.curse end
        return a.name < b.name
    end)
    report.dotUptime = totalWindow > 0 and totalCovered / totalWindow or nil

    -- Score and grade.
    local clips, dropTime = 0, 0
    for _, effect in ipairs(report.effects) do
        clips = clips + effect.clips
        dropTime = dropTime + effect.dropTime
    end
    local score = 100
    if report.dotUptime then score = score - 40 * (1 - report.dotUptime) end
    score = score - math.min(25, report.idlePct * 100)
    score = score - math.min(10, clips * 2)
    score = score - math.min(10, #report.oom * 4)
    score = score - math.min(10, report.interrupts * 1.5)
    score = score - math.min(5, #report.downranks * 2)
    score = score - math.min(10, report.petLost * 10)
    if report.died then score = score - 15 end
    score = score - math.min(8, report.failTotal)
    score = score - math.min(6, report.cutCount * 1.5)
    report.score = math.max(0, math.floor(score + 0.5))
    local s = report.score
    report.grade = s >= 95 and "A+" or s >= 90 and "A" or s >= 80 and "B" or s >= 70 and "C"
        or s >= 60 and "D" or "F"

    -- Tips, worst first.
    local tips = {}
    local function Tip(weight, level, text, advice)
        tips[#tips + 1] = { weight = weight, level = level, text = text, advice = advice }
    end
    for _, effect in ipairs(report.effects) do
        if effect.drops > 0 and effect.dropTime >= 3 then
            Tip(effect.dropTime, effect.uptime < 0.8 and "bad" or "warn",
                effect.name .. " fell off " .. effect.drops .. (effect.drops == 1 and " time" or " times")
                    .. " for " .. math.floor(effect.dropTime + 0.5) .. " s in total (est.).",
                effect.curse and "Keep your curse up: re-cast it as soon as it fades."
                    or "Refresh it when the HUD's refresh window lights up, not after it ends.")
        end
        if effect.clips > 0 then
            Tip(effect.clips * 3, "warn",
                "You re-cast " .. effect.name .. " " .. effect.clips
                    .. (effect.clips == 1 and " time" or " times") .. " with lots of time left (est.).",
                "Each early re-cast throws away the rest of the old one and costs a GCD. Wait for the refresh window.")
        end
    end
    if report.idlePct >= 0.08 then
        Tip(report.idle, report.idlePct >= 0.15 and "bad" or "warn",
            "You weren't casting for " .. math.floor(report.idle + 0.5) .. " s ("
                .. math.floor(report.idlePct * 100 + 0.5) .. "% of the fight, longest gap "
                .. string.format("%.1f", report.longestGap) .. " s).",
            "Keep something going between DoTs: a filler, your wand, or Life Tap. Cast instants while you move.")
    end
    if #report.oom > 0 then
        local times = {}
        for index = 1, math.min(3, #report.oom) do times[index] = Clock(report.oom[index]) end
        Tip(#report.oom * 8, "bad",
            #report.oom .. ' "Not enough mana" ' .. (#report.oom == 1 and "error" or "errors")
                .. " (at " .. table.concat(times, ", ") .. (#report.oom > 3 and ", ..." or "") .. ").",
            "Life Tap earlier. TapWise on the mana bar shows when a tap is safe.")
    end
    if report.interrupts >= 3 then
        Tip(report.interrupts * 3, "warn", report.interrupts .. " casts were cut short.",
            "Finish the cast before you move, or use instants (Corruption, curses) while moving.")
    end
    if #report.downranks > 0 then
        Tip(#report.downranks * 4, "warn", "Lower ranks cast " .. #report.downranks
                .. (#report.downranks == 1 and " time" or " times") .. ": " .. report.downranks[1] .. ".",
            "Put the highest rank on your action bar (or your demon's bar).")
    end
    if report.petLost > 0 then
        Tip(10, "warn", "You lost your demon during the fight.",
            "Watch the low-health demon alert, and keep Health Funnel or a Soulstone-free resummon ready.")
    end
    if report.died then
        local recap = review.HitList(report.deathHits, 3)
        Tip(40, "bad", "You died at " .. Clock(report.died) .. "."
                .. (recap ~= "" and (" Last hits: " .. recap .. ".") or ""),
            "Stop Life Tapping while you're taking damage, and use a Healthstone, Drain Life or Death Coil sooner.")
    end
    if report.failTotal >= 2 then
        local reasons = {}
        for reason, count in pairs(report.fails) do reasons[#reasons + 1] = { reason, count } end
        table.sort(reasons, function(a, b) return a[2] > b[2] end)
        local parts = {}
        for _, pair in ipairs(reasons) do parts[#parts + 1] = pair[2] .. " " .. (FAIL_LABELS[pair[1]] or pair[1]) end
        local ADVICE = {
            range = "Check range before you cast: the action button turns red when the target is too far.",
            sight = "Step out from behind walls and pillars before you start a cast.",
            facing = "Turn to face your target before you cast.",
            moving = "Stop before a cast, or use instants (Corruption, curses) while you move.",
            target = "Make sure a living enemy is targeted before you press the button.",
        }
        Tip(report.failTotal * 3, report.failTotal >= 6 and "bad" or "warn",
            report.failTotal .. " casts failed: " .. table.concat(parts, ", ") .. ".",
            ADVICE[reasons[1][1]] or "")
    end
    if report.cutCount > 0 and (report.cutTime or 0) >= 2 then
        local parts = {}
        for _, cut in ipairs(report.cuts) do parts[#parts + 1] = cut.name .. (cut.n > 1 and (" x" .. cut.n) or "") end
        Tip(report.cutCount * 2.5, "warn", "You cut short " .. report.cutCount
                .. (report.cutCount == 1 and " channel" or " channels") .. " (" .. table.concat(parts, ", ")
                .. "), about " .. math.floor(report.cutTime + 0.5) .. " s of channel lost.",
            "Let channels finish unless you have to move: each cut wastes the GCD and the mana you paid.")
    end
    table.sort(tips, function(a, b) return a.weight > b.weight end)
    while #tips > 3 do table.remove(tips) end
    if #tips == 0 then
        tips[1] = { level = "good", text = "Clean fight: nothing stands out.",
            advice = "DoTs stayed up and you kept casting." }
    end
    report.tips = tips
    local p = Profile()
    if not WarlockHudTiming or WarlockHudTiming.On("review", p) then
        local ok, timing = pcall(AnalyzeTiming, fight, report, finishedAt)
        if ok then report.timing = timing elseif geterrorhandler then geterrorhandler()(timing) end
    end
    return report
end
review.Analyze = Analyze

-- One line for chat or the Copy box.
function review.Summary(report)
    if not report then return "" end
    local p = Profile()
    local parts = { report.title .. " " .. Clock(report.duration) }
    if date and type(report.at) == "number" and report.at > 0 then
        parts[#parts + 1] = date("%b %d %H:%M", report.at)
    end
    if p == nil or p.reviewShowGrade ~= false then parts[#parts + 1] = "grade " .. report.grade end
    if report.timing and report.timing.grade then parts[#parts + 1] = "timing " .. report.timing.grade end
    if report.dotUptime then parts[#parts + 1] = "DoT uptime " .. math.floor(report.dotUptime * 100 + 0.5) .. "% (est.)" end
    parts[#parts + 1] = "idle " .. math.floor(report.idlePct * 100 + 0.5) .. "%"
    if report.died then parts[#parts + 1] = "died at " .. Clock(report.died) end
    local tip = report.tips and report.tips[1]
    if tip and tip.level ~= "good" then
        parts[#parts + 1] = "fix first: " .. tip.text
    elseif report.timing and report.timing.fixes and report.timing.fixes[1] then
        parts[#parts + 1] = "fix first: " .. (report.timing.fixes[1].short or report.timing.fixes[1].text)
    end
    return table.concat(parts, " - ")
end

function review.Latest() return History()[1] end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("PLAYER_TARGET_CHANGED")
events:RegisterEvent("PLAYER_DEAD")
events:RegisterEvent("UI_ERROR_MESSAGE")
events:RegisterEvent("BAG_UPDATE_DELAYED")
events:RegisterEvent("START_AUTOREPEAT_SPELL")
events:RegisterEvent("STOP_AUTOREPEAT_SPELL")
events:RegisterEvent("ENCOUNTER_START")
events:RegisterEvent("ENCOUNTER_END")
events:RegisterUnitEvent("UNIT_PET", "player")
events:RegisterUnitEvent("UNIT_COMBAT", "player")
for _, event in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_SUCCEEDED",
    "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_CHANNEL_START",
    "UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_SPELLCAST_CHANNEL_STOP" }) do
    events:RegisterUnitEvent(event, "player")
end

local OOM_TEXT = {}
for _, key in ipairs({ "ERR_OUT_OF_MANA", "SPELL_FAILED_NO_POWER" }) do
    if type(_G[key]) == "string" then OOM_TEXT[_G[key]] = true end
end

-- When the channel in progress will end on its own (GetTime seconds), or nil.
local function ChannelEnds()
    if not UnitChannelInfo then return nil end
    local ok, _, _, _, _, endMS = pcall(UnitChannelInfo, "player")
    if ok and Plain(endMS) and type(endMS) == "number" and endMS > 0 then return endMS / 1000 end
    return nil
end

-- A channel ended: count it as cut short when it stopped well before its
-- end, unless the target died (a Drain Soul that finished a kill).
local function CloseChannel()
    local channel = casting
    casting = nil
    if not current or not channel or not channel.channel then return end
    local now = Now()
    Busy(channel.start, now)
    if current.died or not channel.ends or type(channel.name) ~= "string" then return end
    if channel.ends - now <= 0.5 then return end
    if Read(UnitIsDead, "target") == true or Read(UnitExists, "target") ~= true then
        if channel.name == "Drain Soul" then current.drainKills = current.drainKills + 1 end
        return
    end
    current.cuts[channel.name] = (current.cuts[channel.name] or 0) + 1
    current.cutTime = current.cutTime + (channel.ends - now)
    Mark("cut", now)
end

-- A hit you took, kept for the death recap. Every value is checked readable.
local function NoteHit(action, flag, amount, school)
    if not Plain(action) or action ~= "WOUND" or not Plain(amount) or type(amount) ~= "number"
        or amount <= 0 then return end
    local now = Now()
    hits[#hits + 1] = { at = now, amount = amount, school = Plain(school) and school or nil,
        crit = Plain(flag) and type(flag) == "string" and flag:find("CRITICAL", 1, true) ~= nil or nil }
    while #hits > DEATH_HITS or (hits[1] and now - hits[1].at > DEATH_WINDOW) do table.remove(hits, 1) end
end

events:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_REGEN_DISABLED" then
        Start()
        return
    elseif event == "PLAYER_REGEN_ENABLED" then
        Finish()
        return
    elseif event == "ENCOUNTER_START" then
        local _, name = ...
        if Plain(name) and type(name) == "string" then
            lastEncounter = { name = name, at = Now() }
            if current then current.boss, current.bossName = true, name end
        end
        return
    elseif event == "ENCOUNTER_END" then
        return
    end
    -- Casts are followed in and out of combat, so an opener cast before the
    -- pull still counts.
    if event == "UNIT_SPELLCAST_START" then
        casting = { start = Now() }
        return
    elseif event == "UNIT_SPELLCAST_CHANNEL_START" then
        local _, _, spellID = ...
        casting = { start = Now(), channel = true, ends = ChannelEnds(),
            name = Plain(spellID) and type(spellID) == "number" and SpellName(spellID) or nil }
        return
    elseif event == "UNIT_SPELLCAST_CHANNEL_UPDATE" then
        if casting and casting.channel then casting.ends = ChannelEnds() or casting.ends end
        return
    elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        CloseChannel()
        return
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local _, _, spellID = ...
        OnSucceeded(spellID)
        return
    elseif event == "UNIT_SPELLCAST_INTERRUPTED" then
        -- A channel's CHANNEL_STOP decides whether it was cut short.
        if casting and casting.channel then return end
        if casting and current then
            Busy(casting.start, Now())
            current.interrupts = current.interrupts + 1
            Mark("int")
        end
        casting = nil
        return
    elseif event == "UNIT_SPELLCAST_STOP" then
        -- A cut cast already closed on INTERRUPTED. SUCCEEDED may come just
        -- before or just after STOP, so only note when the cast stopped:
        -- a cast still open well after that was cancelled.
        if casting and not casting.channel then casting.stopped = Now() end
        return
    elseif event == "UNIT_COMBAT" then
        local _, action, flag, amount, school = ...
        NoteHit(action, flag, amount, school)
        return
    end
    if not current then return end
    if event == "PLAYER_TARGET_CHANGED" then
        NoteTarget()
    elseif event == "PLAYER_DEAD" then
        if not current.died then
            current.died = Now()
            Mark("death")
            local recap = {}
            for _, hit in ipairs(hits) do
                if current.died - hit.at <= DEATH_WINDOW then
                    recap[#recap + 1] = { ago = hit.at - current.died, amount = hit.amount,
                        school = hit.school, crit = hit.crit }
                end
            end
            current.deathHits = recap
        end
    elseif event == "UI_ERROR_MESSAGE" then
        local _, message = ...
        if not Plain(message) then return end
        if OOM_TEXT[message] then
            local last = current.oom[#current.oom]
            if not last or Now() - last > 1 then
                current.oom[#current.oom + 1] = Now()
                Mark("oom")
            end
        elseif FAIL_TEXT[message] then
            -- One press can raise the same error more than once; count it once a second.
            local reason = FAIL_TEXT[message]
            local last = current.lastFail[reason]
            if not last or Now() - last > 1 then
                current.fails[reason] = (current.fails[reason] or 0) + 1
                current.lastFail[reason] = Now()
                Mark("fail")
            end
        end
    elseif event == "BAG_UPDATE_DELAYED" then
        local count = ShardCount()
        if count and current.lastShards then
            local delta = count - current.lastShards
            if delta > 0 then current.shardsGained = current.shardsGained + delta
            elseif delta < 0 then current.shardsUsed = current.shardsUsed - delta end
        end
        current.lastShards = count or current.lastShards
    elseif event == "START_AUTOREPEAT_SPELL" then
        autoRepeatSince = Now()
    elseif event == "STOP_AUTOREPEAT_SPELL" then
        if autoRepeatSince then Busy(autoRepeatSince, Now()) end
        autoRepeatSince = nil
    elseif event == "UNIT_PET" then
        local has = Read(UnitExists, "pet") == true
        -- Demonic Sacrifice removes the demon on purpose.
        local sacrificed = current.lastSpell == "Demonic Sacrifice" and Now() - (current.lastSpellAt or 0) < 3
        if current.petAtStart and not has and not sacrificed then current.petLost = current.petLost + 1 end
        current.petAtStart = has
    end
    -- UNIT_SPELLCAST_FAILED: a failed press never started a cast; the UI
    -- error above says why.
end)

-- Notices dead targets so a DoT on a corpse doesn't count as dropped.
local tick = 0
events:SetScript("OnUpdate", function(_, elapsed)
    if not current then return end
    tick = tick + elapsed
    if tick < 0.5 then return end
    tick = 0
    local key = current.targetKey
    if key and not current.dead[key] and Read(UnitIsDead, "target") == true then
        current.dead[key] = Now()
        current.timing.deaths[#current.timing.deaths + 1] = Now()
    end
    if autoRepeatSince and Now() - autoRepeatSince > 5 then
        Busy(autoRepeatSince, Now())
        autoRepeatSince = Now()
    end
end)
