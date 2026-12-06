-- Fight review: records each fight from your own casts and turns it into a
-- short report (grade, top tips, DoT uptime, idle time, mana errors...).
-- Forever does not let addons read the combat log, so everything here comes
-- from your own UNIT_SPELLCAST_* events, UI error messages, your shard count
-- and your target. DoT uptime and clipping are estimates from cast times and
-- base durations; the window labels them "est.". Nothing here reads auras,
-- and nothing does arithmetic on secret values (each value is checked
-- readable first). The window is in Warlock_Hud_FightReviewUI.lua.
WarlockHudFightReview = {}
local review = WarlockHudFightReview

local HISTORY = 10
local GCD = 1.5
local MAX_MARKS = 400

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

local function Mark(kind)
    if not current or #current.marks >= MAX_MARKS then return end
    current.marks[#current.marks + 1] = { Now() - current.start, kind }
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

local function Start()
    local p = Profile()
    if p and p.reviewEnabled == false then return end
    current = {
        start = Now(), busy = {}, marks = {}, casts = {}, effects = {}, lastSeen = {},
        names = {}, dead = {}, taps = 0, oom = {}, interrupts = 0, downranks = {},
        shardsStart = ShardCount(), shardsGained = 0, shardsUsed = 0,
        petAtStart = Read(UnitExists, "pet") == true, petLost = 0,
        zone = Read(GetRealZoneText) or "",
    }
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

local casting -- { start, spell } for the cast or channel in progress
local autoRepeatSince

local function OnSucceeded(spellID)
    if not current or not Plain(spellID) or type(spellID) ~= "number" then return end
    local now = Now()
    local name = SpellName(spellID)
    current.casts[#current.casts + 1] = now
    current.lastSpell, current.lastSpellAt = name, now
    if casting and casting.channel then
        -- A channel reports success as it starts; CHANNEL_STOP closes it.
    elseif casting then
        Busy(casting.start, now)
        casting = nil
    else
        Busy(now, now + GCD)
    end
    if name == "Life Tap" or name == "Dark Pact" then
        current.taps = current.taps + 1
        Mark("tap")
    else
        Mark("cast")
    end
    local tracked = TRACKED_BY_ID[spellID] and name
    if tracked then
        local key = TargetKey() or "target"
        current.effects[tracked] = current.effects[tracked] or {}
        local list = current.effects[tracked][key] or {}
        current.effects[tracked][key] = list
        list[#list + 1] = { now, RANK_DURATIONS[spellID] or DURATIONS[tracked] }
        current.lastSeen[key] = nil
    end
end

-- Called by SpellFeedback/Warlock_Hud_Downranks.lua for a lower-rank cast.
function WarlockHudFightReviewNote(kind, text)
    if not current or kind ~= "downrank" or type(text) ~= "string" then return end
    current.downranks[#current.downranks + 1] = text
end

local function Finish()
    if not current then return end
    local fight = current
    current = nil
    casting = nil
    local now = Now()
    if autoRepeatSince then Busy(autoRepeatSince, now); autoRepeatSince = now end
    fight.duration = now - fight.start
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

local function Analyze(fight, finishedAt)
    local duration = fight.duration
    local report = {
        title = fight.bossName or (fight.names[fight.targetKey or ""] ) or "Fight",
        boss = fight.boss and true or false, zone = fight.zone, spec = fight.spec,
        duration = duration, at = time and time() or 0, casts = #fight.casts,
        taps = fight.taps, oom = {}, interrupts = fight.interrupts,
        downranks = fight.downranks, petLost = fight.petLost,
        shardsGained = fight.shardsGained, shardsUsed = fight.shardsUsed,
        shardsEnd = ShardCount(), effects = {}, gaps = {}, marks = fight.marks,
    }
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
    report.idlePct = duration > 0 and idle / duration or 0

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
            "Watch the Pet Health Alert, and keep Health Funnel or a Soulstone-free resummon ready.")
    end
    table.sort(tips, function(a, b) return a.weight > b.weight end)
    while #tips > 3 do table.remove(tips) end
    if #tips == 0 then
        tips[1] = { level = "good", text = "Clean fight: nothing stands out.",
            advice = "DoTs stayed up and you kept casting." }
    end
    report.tips = tips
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
    if report.dotUptime then parts[#parts + 1] = "DoT uptime " .. math.floor(report.dotUptime * 100 + 0.5) .. "% (est.)" end
    parts[#parts + 1] = "idle " .. math.floor(report.idlePct * 100 + 0.5) .. "%"
    local tip = report.tips and report.tips[1]
    if tip and tip.level ~= "good" then parts[#parts + 1] = "fix first: " .. tip.text end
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
events:RegisterEvent("UI_ERROR_MESSAGE")
events:RegisterEvent("BAG_UPDATE_DELAYED")
events:RegisterEvent("START_AUTOREPEAT_SPELL")
events:RegisterEvent("STOP_AUTOREPEAT_SPELL")
events:RegisterEvent("ENCOUNTER_START")
events:RegisterEvent("ENCOUNTER_END")
events:RegisterUnitEvent("UNIT_PET", "player")
for _, event in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_SUCCEEDED",
    "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_CHANNEL_START",
    "UNIT_SPELLCAST_CHANNEL_STOP" }) do
    events:RegisterUnitEvent(event, "player")
end

local OOM_TEXT = {}
for _, key in ipairs({ "ERR_OUT_OF_MANA", "SPELL_FAILED_NO_POWER" }) do
    if type(_G[key]) == "string" then OOM_TEXT[_G[key]] = true end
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
    if not current then return end
    if event == "PLAYER_TARGET_CHANGED" then
        NoteTarget()
    elseif event == "UI_ERROR_MESSAGE" then
        local _, message = ...
        if Plain(message) and OOM_TEXT[message] then
            local last = current.oom[#current.oom]
            if not last or Now() - last > 1 then
                current.oom[#current.oom + 1] = Now()
                Mark("oom")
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
    elseif event == "UNIT_SPELLCAST_START" then
        casting = { start = Now() }
    elseif event == "UNIT_SPELLCAST_CHANNEL_START" then
        casting = { start = Now(), channel = true }
    elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        if casting then Busy(casting.start, Now()) end
        casting = nil
    elseif event == "UNIT_SPELLCAST_INTERRUPTED" then
        if casting then
            Busy(casting.start, Now())
            current.interrupts = current.interrupts + 1
            Mark("int")
        end
        casting = nil
    elseif event == "UNIT_SPELLCAST_FAILED" then
        -- A failed press never started a cast; nothing to record.
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local _, _, spellID = ...
        OnSucceeded(spellID)
    elseif event == "UNIT_SPELLCAST_STOP" then
        -- STOP follows SUCCEEDED for a finished cast, and INTERRUPTED for a
        -- cut one; both already closed the cast.
    end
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
    end
    if autoRepeatSince and Now() - autoRepeatSince > 5 then
        Busy(autoRepeatSince, Now())
        autoRepeatSince = Now()
    end
end)
