-- Raid tools: curse assignment warnings and Banish/Fear timers.
--
-- Curse: your assigned curse comes from Group Assignments. The warning is a
-- red overlay drawn under the HUD's native curse aura buttons, so Blizzard
-- decides whether it is covered (your curse is up) or visible (missing).
-- An extra native slot shows the same curse cast by another Warlock. No
-- target aura is read in Lua.
--
-- Banish/Fear: timers start from your successful casts and use the duration
-- from your spell rank. Forever can hide unit and combat values from addons
-- in combat, so every read is guarded. When the combat log is readable it
-- confirms resists and early breaks; otherwise the timer runs its full length.
WarlockHudRaidTools = {}
local raid = WarlockHudRaidTools

local function Profile()
    return WarlockHudAPI and WarlockHudAPI.GetProfile and WarlockHudAPI.GetProfile()
end

local function Plain(value)
    return value ~= nil and not (issecretvalue and issecretvalue(value))
end

local function Read(func, ...)
    if not func then return nil end
    local ok, value = pcall(func, ...)
    if ok and Plain(value) then return value end
end

local function Flag(func, ...)
    local value = Read(func, ...)
    if value == nil then return nil end
    return value and true or false
end

local function CurrentID(name)
    if not C_Spell or not C_Spell.GetSpellIDForSpellIdentifier then return nil end
    local id = Read(C_Spell.GetSpellIDForSpellIdentifier, name)
    return type(id) == "number" and id or nil
end

local function SpellTexture(id)
    if not id then return nil end
    if C_Spell and C_Spell.GetSpellTexture then
        local texture = Read(C_Spell.GetSpellTexture, id)
        if texture then return texture end
    end
    if GetSpellTexture then return Read(GetSpellTexture, id) end
end

local function Say(message)
    print("|cff9482c9Warlock HUD:|r " .. message)
end

local function InGroup()
    return (IsInRaid and IsInRaid()) or (IsInGroup and IsInGroup()) or false
end

---------------------------------------------------------------------------
-- Curse assignment
---------------------------------------------------------------------------
raid.Curses = {
    { "NONE", "None" }, { "ELEMENTS", "Elements" },
    { "RECKLESSNESS", "Recklessness" }, { "WEAKNESS", "Weakness" },
    { "TONGUES", "Tongues" }, { "EXHAUSTION", "Exhaustion" },
}

local curse = { overlay = nil, slotName = nil, requested = nil, pendingRebuild = false }

local function AssignedCurse()
    return WarlockHudAssignmentSpell and WarlockHudAssignmentSpell("curse") or nil
end

local function CurseKnown(spell)
    return spell and WarlockHudSpellbook and WarlockHudSpellbook.LearnedAnySpell
        and WarlockHudSpellbook.LearnedAnySpell({ spell.name }, spell.ids) or false
end

local function CurseTracked(spell)
    local p = Profile()
    if not spell or not p then return false end
    if WarlockHudSpecAuras and WarlockHudSpecAuras.Tracked then
        local ok, tracked = pcall(WarlockHudSpecAuras.Tracked, p, spell.name)
        if ok then return tracked and true or false end
    end
    return true
end

-- Called from the HUD build (out of combat) with the curse slot's place.
function raid.AddCurseSlots(container, anchor, x, iconSize, iconHeight)
    iconHeight = iconHeight or iconSize
    -- Short Target DoTs icons show a band from the middle of the artwork.
    local half = 0.42 * math.min(1, iconHeight / math.max(1, iconSize))
    local top, bottom = 0.5 - half, 0.5 + half
    curse.overlay = nil
    local p = Profile()
    local spell = AssignedCurse()
    curse.slotName = spell and spell.name or false
    curse.requested = curse.slotName
    if not p or not anchor or not x then return end

    -- Missing warning: textures on the row anchor sit above the idle icon and
    -- below the native aura buttons, which cover them while a curse is up.
    local overlay = { regions = {} }
    local tint = anchor:CreateTexture(nil, "OVERLAY")
    tint:SetSize(iconSize, iconHeight)
    tint:SetPoint("CENTER", anchor, "CENTER", x, 0)
    tint:SetColorTexture(0.85, 0.05, 0.05, 0.45)
    overlay.regions[#overlay.regions + 1] = tint
    local thickness = math.max(2, math.floor(iconHeight / 14))
    for _, edge in ipairs({
        { "TOP", iconSize, thickness }, { "BOTTOM", iconSize, thickness },
        { "LEFT", thickness, iconHeight }, { "RIGHT", thickness, iconHeight },
    }) do
        local line = anchor:CreateTexture(nil, "OVERLAY", nil, 2)
        line:SetSize(edge[2], edge[3])
        line:SetPoint(edge[1], tint, edge[1])
        line:SetColorTexture(1, 0.15, 0.1, 1)
        overlay.regions[#overlay.regions + 1] = line
    end
    local label = anchor:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("BOTTOM", tint, "BOTTOM", 0, thickness + 1)
    label:SetText("MISSING")
    label:SetTextColor(1, 0.85, 0.2)
    label:SetShadowColor(0, 0, 0, 1)
    label:SetShadowOffset(1, -1)
    if iconHeight < 34 then label:SetText("!") end
    overlay.regions[#overlay.regions + 1] = label
    for _, region in ipairs(overlay.regions) do region:Hide() end
    curse.overlay = overlay

    -- Another Warlock's copy of your assigned curse. Added after your own
    -- curse slots so your aura is matched there first and drawn above.
    if not spell or p.raidCurseOther == false or not container
        or type(container.AddAuraSlot) ~= "function" then return end
    local ids = {}
    for _, id in ipairs(spell.ids) do ids[id] = true end
    local current = CurrentID(spell.name)
    if current then ids[current] = true end
    container:AddAuraSlot("raidtools-curse-other", "HARMFUL", {
        candidateFilters = { includeSpellIDs = ids },
        initializeFrame = function(button)
            button:SetSize(iconSize, iconHeight)
            button:ClearAllPoints()
            button:SetPoint("CENTER", anchor, "CENTER", x, 0)
            local icon = button:CreateTexture(nil, "ARTWORK")
            icon:SetAllPoints(button)
            icon:SetTexCoord(0.08, 0.92, top, bottom)
            button:SetIcon(icon)
            local cast = SpellTexture(current or spell.ids[1])
            if cast then
                local castIcon = button:CreateTexture(nil, "ARTWORK", nil, 1)
                castIcon:SetAllPoints(button)
                castIcon:SetTexture(cast)
                castIcon:SetTexCoord(0.08, 0.92, top, bottom)
            end
            local shade = button:CreateTexture(nil, "OVERLAY")
            shade:SetAllPoints(button)
            shade:SetColorTexture(0.1, 0.55, 0.65, 0.35)
            for _, edge in ipairs({
                { "TOP", iconSize, 2 }, { "BOTTOM", iconSize, 2 },
                { "LEFT", 2, iconHeight }, { "RIGHT", 2, iconHeight },
            }) do
                local line = button:CreateTexture(nil, "OVERLAY", nil, 2)
                line:SetSize(edge[2], edge[3])
                line:SetPoint(edge[1], button, edge[1])
                line:SetColorTexture(0.25, 0.9, 1, 1)
            end
            local text = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            text:SetPoint("BOTTOM", button, "BOTTOM", 0, 3)
            text:SetText(iconHeight < 34 and "+" or "OTHER")
            text:SetTextColor(0.6, 1, 1)
            text:SetShadowColor(0, 0, 0, 1)
            text:SetShadowOffset(1, -1)
            local cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
            cooldown:SetAllPoints(button)
            cooldown:SetDrawBling(false)
            cooldown:SetDrawEdge(false)
            cooldown:SetReverse(true)
            cooldown:SetHideCountdownNumbers(true)
            button:SetDurationCooldown(cooldown)
            button:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:SetText(spell.name)
                GameTooltip:AddLine("Another Warlock's curse is on your target. Yours is not needed here.", 1, 1, 1, true)
                GameTooltip:Show()
            end)
            button:SetScript("OnLeave", function() GameTooltip:Hide() end)
        end,
    })
end

-- Reason the missing warning is not active, or nil when it is armed.
function raid.CurseStatus()
    local p = Profile()
    if not p then return "Settings are still loading." end
    if p.assignmentsEnabled == false then
        return "Assignments are off. Turn them on on the Assignments page to choose a curse."
    end
    local spell = AssignedCurse()
    if not spell then return "No curse chosen. Pick one above or in the Assignments window." end
    if not CurseKnown(spell) then return spell.name .. " is not in your spellbook." end
    if not CurseTracked(spell) then
        return spell.name .. " is not tracked. Turn it on under Tracked Auras so the HUD can see it."
    end
    if p.raidCurseWarn == false then return "Missing warning is off." end
    if not curse.overlay then
        return "The HUD's Curse slot is hidden. Show it under Rows to see the warning."
    end
    return nil
end

local function CurseWarningWanted(p)
    if not curse.overlay or p.raidCurseWarn == false then return false end
    local spell = AssignedCurse()
    if not spell or not CurseKnown(spell) or not CurseTracked(spell) then return false end
    if p.raidCurseGroupOnly ~= false and not InGroup() then return false end
    if p.raidCurseCombatOnly ~= false and not Flag(UnitAffectingCombat, "player") then
        return false
    end
    -- Only when the target can be read as a living enemy.
    return Flag(UnitExists, "target") == true
        and Flag(UnitCanAttack, "player", "target") == true
        and Flag(UnitIsDead, "target") == false
end

local function UpdateCurse(now)
    local p = Profile()
    local overlay = curse.overlay
    if not overlay then return end
    local wanted = p and CurseWarningWanted(p)
    local alpha = 0.55 + 0.45 * math.abs(math.sin(now * 3))
    for _, region in ipairs(overlay.regions) do
        region:SetShown(wanted and true or false)
        if wanted then region:SetAlpha(alpha) end
    end
end

-- The "other Warlock" slot is built for one curse; rebuild when it changes.
local function RequestCurseRebuild()
    -- Before the first HUD build there is nothing to rebuild yet.
    if curse.slotName == nil then return end
    local p = Profile()
    local spell = AssignedCurse()
    local name = spell and spell.name or false
    if name == curse.requested then return end
    if not p or p.raidCurseOther == false then
        curse.requested = name
        return
    end
    curse.requested = name
    local api = WarlockHudAPI
    if api and api.Rebuild and api.Rebuild() then
        curse.pendingRebuild = false
    else
        curse.pendingRebuild = true
    end
end

if WarlockHudRefreshAssignmentIcons then
    hooksecurefunc("WarlockHudRefreshAssignmentIcons", RequestCurseRebuild)
end

function raid.SetCurse(key)
    local guid = Read(UnitGUID, "player")
    if not guid or not WarlockHudSetAssignment then return end
    WarlockHudSetAssignment(guid, "curse", key)
end

function raid.CurseKey()
    return WarlockHudAssignmentKey and WarlockHudAssignmentKey("curse") or "NONE"
end

---------------------------------------------------------------------------
-- Banish / Fear timers
---------------------------------------------------------------------------
local KINDS = {
    { key = "banish", name = "Banish", color = { 0.55, 0.35, 0.95 }, fallback = 30,
        ranks = { [710] = 20, [18647] = 30 } },
    { key = "fear", name = "Fear", color = { 0.85, 0.45, 0.15 }, fallback = 20,
        ranks = { [5782] = 10, [6213] = 15, [6215] = 20 } },
    -- Soulstone on a friend: 30 minutes, from using the stone. It is a
    -- reminder to put a new one up, so it outlives the target's death, has
    -- no early warning, and survives a reload.
    { key = "soulstone", name = "Soulstone", color = { 0.6, 0.3, 0.9 }, fallback = 1800,
        friendly = true, fixed = true, icon = 136210,
        ranks = { [20707] = 1800, [20762] = 1800, [20763] = 1800, [20764] = 1800,
            [20765] = 1800 } },
}
KINDS[3].alias = "Soulstone Resurrection"
local KIND_BY_ID, KIND_BY_NAME = {}, {}
for _, kind in ipairs(KINDS) do
    KIND_BY_NAME[kind.name] = kind
    for id in pairs(kind.ranks) do KIND_BY_ID[id] = kind end
end
for _, kind in ipairs(KINDS) do
    if kind.alias then KIND_BY_NAME[kind.alias] = kind end
end

local entries = {}          -- kind.key -> active timer
local pendingCasts = {}     -- castGUID -> { guid, name, marker }
local testUntil
local root, bars, built
local combatLogReadable

local function LearnDurations()
    if InCombatLockdown() then return end
    for _, kind in ipairs(KINDS) do
        local id = not kind.fixed and CurrentID(kind.name)
        kind.currentID = id or kind.currentID
        local text = id and C_Spell and C_Spell.GetSpellDescription
            and Read(C_Spell.GetSpellDescription, id)
        local seconds = type(text) == "string"
            and tonumber(text:match("up to%s+(%d+)%s+sec") or text:match("(%d+)%s+sec"))
        if seconds and seconds >= 3 and seconds <= 120 then kind.learned = seconds end
        if id then kind.icon = SpellTexture(id) or kind.icon end
    end
end

local function KindFor(spellID)
    local kind = KIND_BY_ID[spellID]
    if kind then return kind end
    if C_Spell and C_Spell.GetSpellName then
        return KIND_BY_NAME[Read(C_Spell.GetSpellName, spellID) or ""]
    end
end

local function DurationFor(kind, spellID)
    return kind.ranks[spellID] or kind.learned or kind.fallback
end

local function UnitInfo(unit)
    local guid = Read(UnitGUID, unit)
    if not guid then return nil end
    return { guid = guid, name = Read(UnitName, unit),
        marker = Read(GetRaidTargetIndex, unit) }
end

-- Prefer the unit whose name matches the cast's target (focus or mouseover
-- macros); otherwise the current target.
local function CastTarget(targetName)
    if type(targetName) == "string" and targetName ~= "" then
        for _, unit in ipairs({ "target", "focus", "mouseover" }) do
            local name = Read(UnitName, unit)
            if name and name == targetName then return UnitInfo(unit) end
        end
    end
    return UnitInfo("target") or (type(targetName) == "string"
        and { name = targetName } or nil)
end

local function Warn(text, r, g, b)
    local p = Profile()
    if not p or p.ccScreenWarning == false then return end
    local shown = false
    if RaidNotice_AddMessage and RaidWarningFrame then
        local info = { r = r or 1, g = g or 0.3, b = b or 0.2 }
        shown = pcall(RaidNotice_AddMessage, RaidWarningFrame, text, info)
    end
    if not shown and UIErrorsFrame then
        UIErrorsFrame:AddMessage(text, r or 1, g or 0.3, b or 0.2)
    end
end

local function Sound()
    local p = Profile()
    if not p or p.ccSound == false or not PlaySound then return end
    local kit = SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959
    pcall(PlaySound, kit, "Master")
end

local MARKER_NAMES = { "Star", "Circle", "Diamond", "Triangle", "Moon", "Square", "Cross", "Skull" }

local function TargetLabel(entry)
    local marker = entry.marker and MARKER_NAMES[entry.marker]
    if marker then return marker end
    return entry.name or "your target"
end

local function Finish(entry, reason)
    if entry.finished then return end
    entry.finished = GetTime()
    entry.reason = reason
    if reason == "broke" then
        Warn(entry.kind.name .. " on " .. TargetLabel(entry) .. " broke early!", 1, 0.2, 0.2)
        Sound()
    elseif reason == "resisted" then
        Warn(entry.kind.name .. " on " .. TargetLabel(entry) .. " was resisted!", 1, 0.2, 0.2)
        Sound()
    elseif reason == "expired" then
        Warn(entry.kind.name .. " on " .. TargetLabel(entry) .. " has ended.", 1, 0.5, 0.2)
    end
end

-- The Soulstone timer is kept in saved variables with wall-clock time, so
-- it survives a reload or relog.
local function SaveSoulstone(entry)
    if type(WarlockHudDB) ~= "table" then return end
    if not entry then WarlockHudDB.soulstoneTimer = nil return end
    WarlockHudDB.soulstoneTimer = { name = entry.name,
        endsAt = time() + (entry.start + entry.dur - GetTime()) }
end

local function RestoreSoulstone()
    local saved = type(WarlockHudDB) == "table" and WarlockHudDB.soulstoneTimer
    if type(saved) ~= "table" or type(saved.endsAt) ~= "number" then return end
    local remaining = saved.endsAt - time()
    if remaining <= 0 then WarlockHudDB.soulstoneTimer = nil return end
    local kind = KIND_BY_NAME.Soulstone
    entries.soulstone = { kind = kind, name = saved.name, dur = kind.fallback,
        start = GetTime() - (kind.fallback - remaining), icon = kind.icon }
end

local function OnCast(spellID, castGUID)
    local kind = KindFor(spellID)
    if not kind then return end
    local p = Profile()
    if not p or p.ccEnabled == false then return end
    if kind.friendly and p.ccSoulstone == false then return end
    local target = (castGUID and pendingCasts[castGUID]) or CastTarget(nil) or {}
    if castGUID then pendingCasts[castGUID] = nil end
    local now = GetTime()
    entries[kind.key] = {
        kind = kind, guid = target.guid, name = target.name, marker = target.marker,
        start = now, dur = DurationFor(kind, spellID),
        icon = SpellTexture(spellID) or kind.icon,
    }
    if kind.friendly then
        entries[kind.key].guid = nil -- never dropped when the friend dies
        SaveSoulstone(entries[kind.key])
    end
    testUntil = nil
end

local SCAN_UNITS = { "target", "focus", "mouseover" }
for index = 1, 40 do SCAN_UNITS[#SCAN_UNITS + 1] = "nameplate" .. index end

-- Drop timers on dead mobs and refresh their raid marker when visible.
local function ScanUnits()
    local wanted = {}
    for _, entry in pairs(entries) do
        if entry.guid and not entry.finished then wanted[entry.guid] = entry end
    end
    if next(wanted) == nil then return end
    for _, unit in ipairs(SCAN_UNITS) do
        local guid = Read(UnitGUID, unit)
        local entry = guid and wanted[guid]
        if entry then
            if Flag(UnitIsDead, unit) then
                entries[entry.kind.key] = nil
            else
                local marker = Read(GetRaidTargetIndex, unit)
                if marker then entry.marker = marker end
                entry.name = entry.name or Read(UnitName, unit)
            end
            wanted[guid] = nil
        end
    end
end

local function OnCombatLog()
    if not CombatLogGetCurrentEventInfo then return end
    local ok, _, subevent, _, sourceGUID, _, _, _, destGUID, _, _, _, spellID, spellName
        = pcall(CombatLogGetCurrentEventInfo)
    if not ok or not Plain(subevent) or not Plain(sourceGUID) then return end
    combatLogReadable = true
    if sourceGUID ~= Read(UnitGUID, "player") then return end
    local kind = (Plain(spellName) and KIND_BY_NAME[spellName])
        or (Plain(spellID) and KIND_BY_ID[spellID])
    if not kind then return end
    local entry = entries[kind.key]
    if not entry or entry.finished then return end
    if entry.guid and Plain(destGUID) and destGUID ~= entry.guid then return end
    local remaining = entry.start + entry.dur - GetTime()
    if subevent == "SPELL_MISSED" then
        Finish(entry, "resisted")
    elseif subevent == "SPELL_AURA_APPLIED" or subevent == "SPELL_AURA_REFRESH" then
        entry.confirmed = true
    elseif subevent == "SPELL_AURA_REMOVED" or subevent == "SPELL_AURA_BROKEN"
        or subevent == "SPELL_AURA_BROKEN_SPELL" then
        Finish(entry, remaining > 1 and "broke" or "expired")
    end
end

---------------------------------------------------------------------------
-- Timer window
---------------------------------------------------------------------------
local BAR_WIDTH, BAR_HEIGHT = 210, 22

local function SavePosition()
    local p = Profile()
    local x, y = root:GetCenter()
    if not p or not Plain(x) or not Plain(y) then return end
    local scale = root:GetEffectiveScale() / UIParent:GetEffectiveScale()
    p.ccX = x * scale / UIParent:GetWidth()
    p.ccY = y * scale / UIParent:GetHeight()
end

local function Place()
    local p = Profile()
    local scale = (p and p.ccScale or 100) / 100
    root:SetScale(scale)
    local x = p and type(p.ccX) == "number" and p.ccX or 0.5
    local y = p and type(p.ccY) == "number" and p.ccY or 0.62
    root:ClearAllPoints()
    root:SetPoint("CENTER", UIParent, "BOTTOMLEFT",
        x * UIParent:GetWidth() / scale, y * UIParent:GetHeight() / scale)
end

local function NewBar(index)
    local bar = CreateFrame("Frame", nil, root)
    bar:SetSize(BAR_WIDTH, BAR_HEIGHT)
    bar:SetPoint("TOPLEFT", root, "TOPLEFT", 6, -6 - (index - 1) * (BAR_HEIGHT + 4))
    bar.icon = bar:CreateTexture(nil, "ARTWORK")
    bar.icon:SetSize(BAR_HEIGHT, BAR_HEIGHT)
    bar.icon:SetPoint("LEFT", bar, "LEFT")
    bar.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    bar.status = CreateFrame("StatusBar", nil, bar)
    bar.status:SetPoint("TOPLEFT", bar.icon, "TOPRIGHT", 2, 0)
    bar.status:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT")
    bar.status:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    bar.status:SetMinMaxValues(0, 1)
    local back = bar.status:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints(bar.status)
    back:SetColorTexture(0, 0, 0, 0.55)
    bar.marker = bar.status:CreateTexture(nil, "OVERLAY")
    bar.marker:SetSize(BAR_HEIGHT - 6, BAR_HEIGHT - 6)
    bar.marker:SetPoint("LEFT", bar.status, "LEFT", 3, 0)
    bar.marker:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
    bar.label = bar.status:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    bar.label:SetJustifyH("LEFT")
    bar.label:SetPoint("RIGHT", bar.status, "RIGHT", -40, 0)
    bar.time = bar.status:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    bar.time:SetPoint("RIGHT", bar.status, "RIGHT", -4, 0)
    return bar
end

local function ShowBar(bar, entry, now, warnSeconds)
    local remaining = math.max(0, entry.start + entry.dur - now)
    local r, g, b = entry.kind.color[1], entry.kind.color[2], entry.kind.color[3]
    local text
    if entry.finished then
        r, g, b = 0.75, 0.1, 0.1
        text = entry.reason == "broke" and "BROKE" or entry.reason == "resisted"
            and "RESIST" or "ENDED"
        bar.status:SetValue(0)
        bar.status:SetAlpha(1)
    else
        bar.status:SetValue(entry.dur > 0 and remaining / entry.dur or 0)
        text = remaining >= 60 and string.format("%d:%02d", math.floor(remaining / 60),
                math.floor(remaining % 60))
            or remaining >= 10 and string.format("%d", remaining)
            or string.format("%.1f", remaining)
        if remaining <= warnSeconds then
            r, g, b = 0.95, 0.15, 0.1
            bar.status:SetAlpha(0.55 + 0.45 * math.abs(math.sin(now * 6)))
        else
            bar.status:SetAlpha(1)
        end
    end
    bar.status:SetStatusBarColor(r, g, b)
    bar.icon:SetTexture(entry.icon or entry.kind.icon or 136222)
    if entry.marker and entry.marker >= 1 and entry.marker <= 8 then
        local column = (entry.marker - 1) % 4
        local row = math.floor((entry.marker - 1) / 4)
        bar.marker:SetTexCoord(column * 0.25, (column + 1) * 0.25, row * 0.25, (row + 1) * 0.25)
        bar.marker:Show()
        bar.label:SetPoint("LEFT", bar.marker, "RIGHT", 3, 0)
    else
        bar.marker:Hide()
        bar.label:SetPoint("LEFT", bar.status, "LEFT", 5, 0)
    end
    bar.label:SetText(entry.kind.name .. ": " .. (entry.name or "target"))
    bar.time:SetText(text)
    bar:Show()
end

local function TestEntries(now)
    local start = testUntil - 14
    return {
        { kind = KINDS[1], name = "Test Elemental", marker = 6, start = start, dur = 30 },
        { kind = KINDS[2], name = "Test Hound", marker = 2, start = start + 2, dur = 20 },
        { kind = KINDS[3], name = "Test Priest", start = now - 300, dur = 1800 },
    }
end

local function Update()
    local p = Profile()
    if not root or not p then return end
    local now = GetTime()
    UpdateCurse(now)
    if p.ccEnabled == false then
        wipe(entries)
        root:Hide()
        return
    end
    ScanUnits()
    local warnSeconds = p.ccWarnSeconds or 5
    local shown = {}
    if testUntil and now < testUntil then
        shown = TestEntries(now)
    else
        testUntil = nil
        for _, kind in ipairs(KINDS) do
            local entry = entries[kind.key]
            if entry then
                local remaining = entry.start + entry.dur - now
                if entry.finished then
                    if now - entry.finished > 3 then
                        entries[kind.key] = nil
                        entry = nil
                    end
                elseif remaining <= 0 then
                    Finish(entry, "expired")
                    if kind.friendly then SaveSoulstone(nil) end
                elseif kind.friendly and p.ccSoulstone == false then
                    entries[kind.key] = nil
                    entry = nil
                elseif remaining <= warnSeconds and not entry.warned and not kind.friendly then
                    entry.warned = true
                    Warn(kind.name .. " on " .. TargetLabel(entry) .. " ends in "
                        .. math.ceil(remaining) .. " sec!", 1, 0.3, 0.2)
                    Sound()
                end
                if entry then shown[#shown + 1] = entry end
            end
        end
    end
    for index, bar in ipairs(bars) do
        local entry = shown[index]
        if entry then ShowBar(bar, entry, now, warnSeconds) else bar:Hide() end
    end
    local unlocked = not p.ccLocked and not InCombatLockdown()
    root.hint:SetShown(#shown == 0 and unlocked)
    if #shown == 0 and not unlocked then
        root:Hide()
        return
    end
    local rows = math.max(1, #shown)
    root:SetSize(BAR_WIDTH + 12, rows * (BAR_HEIGHT + 4) + 8)
    root.chrome:SetShown(unlocked)
    root:EnableMouse(unlocked)
    root:Show()
end

local function Build()
    if built or not Profile() then return end
    local _, class = UnitClass("player")
    if class ~= "WARLOCK" then return end
    built = true
    root = CreateFrame("Frame", "WarlockHudCrowdControlFrame", UIParent)
    root:SetSize(BAR_WIDTH + 12, BAR_HEIGHT + 12)
    root:SetFrameStrata("MEDIUM")
    root:SetMovable(true)
    root:SetClampedToScreen(true)
    root:RegisterForDrag("LeftButton")
    root.chrome = CreateFrame("Frame", nil, root)
    root.chrome:SetAllPoints(root)
    root.chrome:SetFrameLevel(math.max(0, root:GetFrameLevel() - 1))
    WarlockHudWindowChrome.SetBackground(root.chrome)
    WarlockHudWindowChrome.AddBorder(root.chrome)
    root.hint = root:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    root.hint:SetPoint("CENTER", root, "CENTER")
    root.hint:SetText("Banish / Fear / Soulstone timers - drag to move")
    bars = { NewBar(1), NewBar(2), NewBar(3) }
    root:SetScript("OnDragStart", function(self)
        local p = Profile()
        if p and not p.ccLocked and not InCombatLockdown() then self:StartMoving() end
    end)
    root:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        SavePosition()
        Place()
    end)
    root:SetScript("OnEnter", function(self)
        local p = Profile()
        if not p or p.ccLocked then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Banish / Fear / Soulstone timers")
        GameTooltip:AddLine("Drag to move. Lock it on the Raid Tools settings page.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    root:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local driver, elapsed = CreateFrame("Frame"), 0
    driver:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        if elapsed < 0.1 then return end
        elapsed = 0
        Update()
    end)
    LearnDurations()
    RestoreSoulstone()
    Place()
    Update()
end

function raid.Refresh()
    if not built then Build() end
    if not built then return end
    Place()
    Update()
end

function raid.ResetPosition()
    local p = Profile()
    if not p then return end
    p.ccX, p.ccY = nil, nil
    raid.Refresh()
end

function raid.Test()
    if not built then Build() end
    if not built then return end
    testUntil = GetTime() + 12
    Update()
end

function raid.Status()
    local parts = {}
    for _, kind in ipairs(KINDS) do
        parts[#parts + 1] = kind.name .. " " .. (kind.learned or kind.fallback) .. "s"
    end
    local log = combatLogReadable and "combat log readable (resists and early breaks shown)"
        or "combat log not seen yet (timers run full length)"
    return table.concat(parts, ", ") .. "; " .. log .. "."
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("SPELLS_CHANGED")
events:RegisterUnitEvent("UNIT_SPELLCAST_SENT", "player")
events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
events:RegisterUnitEvent("UNIT_SPELLCAST_FAILED", "player")
events:RegisterUnitEvent("UNIT_SPELLCAST_INTERRUPTED", "player")
-- Some clients refuse the combat log to addons; the timers work without it.
pcall(events.RegisterEvent, events, "COMBAT_LOG_EVENT_UNFILTERED")

events:SetScript("OnEvent", function(_, event, ...)
    if event == "COMBAT_LOG_EVENT_UNFILTERED" then
        if built and next(entries) then OnCombatLog() end
        return
    end
    if event == "UNIT_SPELLCAST_SENT" then
        local _, targetName, castGUID, spellID = ...
        if Plain(castGUID) and Plain(spellID) and KindFor(spellID) then
            pendingCasts[castGUID] = CastTarget(Plain(targetName) and targetName or nil)
        end
        return
    end
    if event == "UNIT_SPELLCAST_FAILED" or event == "UNIT_SPELLCAST_INTERRUPTED" then
        local _, castGUID = ...
        if Plain(castGUID) then pendingCasts[castGUID] = nil end
        return
    end
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        if not built then return end
        local _, castGUID, spellID = ...
        if type(spellID) == "number" and Plain(spellID) then
            OnCast(spellID, Plain(castGUID) and castGUID or nil)
        end
        return
    end
    if not built then
        Build()
        return
    end
    if event == "PLAYER_REGEN_ENABLED" then
        LearnDurations()
        wipe(pendingCasts)
        if curse.pendingRebuild and WarlockHudAPI and WarlockHudAPI.Rebuild
            and WarlockHudAPI.Rebuild() then
            curse.pendingRebuild = false
        end
    elseif event == "SPELLS_CHANGED" then
        LearnDurations()
    elseif event == "PLAYER_ENTERING_WORLD" then
        Place()
    end
end)
