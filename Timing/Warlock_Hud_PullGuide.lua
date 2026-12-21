-- Pull guide: the opener and the burst cue, in one small frame near the
-- middle of the screen (drag it with Move everything, key "pullguide").
--
--   Opener   With a boss (or, by setting, an elite) targeted before the
--            pull, a row of icons shows the opener: pre-cast Shadow Bolt,
--            Corruption, your other DoTs, Burst, then Wrack. The step to
--            cast next glows; each lights off as you cast it, and a step
--            you skip goes dim red. It goes away once the opener is done
--            or 25 s into the fight.
--   Burst    Your burst cooldowns are your racial (Blood Fury, Berserking),
--            on-use trinkets and a potion. "Burst now" shows their icons
--            at the pull (once your DoTs are up, or 6 s in) and again
--            whenever all of them are ready at once. Each icon goes as you
--            use it. Ignored, it stays away until you use one of them.
--
-- Cooldowns are read from the game when it lets addons see them; in a
-- fight, when it hides them, from your own last use of each.
WarlockHudPullGuide = {}
local G = WarlockHudPullGuide

local MAX_ICONS = 8
local OPENER_TIMEOUT = 25   -- seconds into the fight
local PULL_BURST_AFTER = 6  -- seconds into the fight with no opener
local BURST_SHOW = 12       -- seconds a burst prompt stays without use
local DEFAULT_Y = 230
local QUESTION = 136243

local holder, mover, title, icons
local editing = false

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

local function Known(name)
    local api = WarlockHudAPI
    return api and api.HighestKnownSpell and api.HighestKnownSpell({ name }) ~= nil or false
end

local function SpellIcon(name)
    local icon = C_Spell and Read(C_Spell.GetSpellTexture, name)
    if not icon and GetSpellTexture then icon = Read(GetSpellTexture, name) end
    return icon or QUESTION
end

local function SpellNameOf(spellID)
    return C_Spell and Read(C_Spell.GetSpellName, spellID) or (GetSpellInfo and Read(GetSpellInfo, spellID))
end

local function InCombat()
    return Read(UnitAffectingCombat, "player") == true or InCombatLockdown()
end

-- The target kind: "boss", "elite" or "normal" (nil with no hostile target).
local function TargetKind()
    if Read(UnitCanAttack, "player", "target") ~= true then return nil end
    if Read(UnitIsDead, "target") == true then return nil end
    local level = Read(UnitLevel, "target")
    local class = Read(UnitClassification, "target")
    if level == -1 or class == "worldboss" then return "boss" end
    if class == "elite" or class == "rareelite" then return "elite" end
    return "normal"
end
G.TargetKind = TargetKind

local function Fits(kind, wanted)
    if not kind then return false end
    if wanted == "any" then return true end
    if wanted == "elite" then return kind == "boss" or kind == "elite" end
    return kind == "boss"
end

---------------------------------------------------------------------------
-- Burst cooldowns
---------------------------------------------------------------------------
local RACIALS = { { name = "Blood Fury", cd = 120 }, { name = "Berserking", cd = 180 } }
local POTION_CD = 120
local pieces = {}
local piecesAt = -10
local used = {} -- piece id -> GetTime() of your last use (from your casts)

local function ItemName(itemID)
    local getName = (C_Item and C_Item.GetItemNameByID) or GetItemInfo
    return getName and Read(getName, itemID) or nil
end

local function ItemSpell(itemID)
    local get = (C_Item and C_Item.GetItemSpell) or GetItemSpell
    if not get then return nil end
    local ok, name = pcall(get, itemID)
    if ok and Plain(name) and type(name) == "string" then return name end
end

local function ItemIcon(itemID)
    return (C_Item and C_Item.GetItemIconByID and Read(C_Item.GetItemIconByID, itemID))
        or (GetItemIcon and Read(GetItemIcon, itemID)) or QUESTION
end

-- The potion for the burst: your best mana potion (use spell "Restore
-- Mana"), or failing that another potion that isn't a healing one.
local function BestPotion()
    if not (C_Container and C_Container.GetContainerNumSlots) then return nil end
    local best, bestLevel, other
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local itemID = C_Container.GetContainerItemID(bag, slot)
            if itemID then
                local spell = ItemSpell(itemID)
                local name = ItemName(itemID)
                if spell and name then
                    if spell == "Restore Mana" or spell:find("Restore Mana", 1, true) then
                        local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
                        local level = 0
                        if getInfo then
                            local ok, _, _, _, itemLevel = pcall(getInfo, itemID)
                            level = ok and tonumber(itemLevel) or 0
                        end
                        if not best or level > bestLevel then best, bestLevel = itemID, level end
                    elseif not other and name:find("Potion", 1, true) and not spell:find("Heal", 1, true)
                        and not name:find("Heal", 1, true) then
                        other = itemID
                    end
                end
            end
        end
    end
    return best or other
end
G.BestPotion = BestPotion

-- Your burst pieces: { id, kind = "spell"|"slot"|"item", name, icon, useSpell, cd, slot, itemID }.
function G.Pieces(force)
    local now = GetTime()
    if not force and now - piecesAt < 2 then return pieces end
    if InCombatLockdown() and #pieces > 0 and not force then return pieces end
    piecesAt = now
    local p = Profile() or {}
    local list = {}
    for _, racial in ipairs(RACIALS) do
        if Known(racial.name) then
            list[#list + 1] = { id = racial.name, kind = "spell", name = racial.name,
                useSpell = racial.name, icon = SpellIcon(racial.name), cd = racial.cd }
        end
    end
    if p.burstTrinkets ~= false then
        for _, slot in ipairs({ 13, 14 }) do
            local itemID = GetInventoryItemID and Read(GetInventoryItemID, "player", slot)
            local useSpell = itemID and ItemSpell(itemID)
            if useSpell then
                list[#list + 1] = { id = "slot" .. slot, kind = "slot", slot = slot, itemID = itemID,
                    name = ItemName(itemID) or ("Trinket " .. slot), useSpell = useSpell,
                    icon = (GetInventoryItemTexture and Read(GetInventoryItemTexture, "player", slot)) or ItemIcon(itemID),
                    cd = 120 }
            end
        end
    end
    if p.burstPotion ~= false then
        local itemID = BestPotion()
        if itemID then
            list[#list + 1] = { id = "potion", kind = "item", itemID = itemID,
                name = ItemName(itemID) or "Potion", useSpell = ItemSpell(itemID),
                icon = ItemIcon(itemID), cd = POTION_CD, potion = true }
        end
    end
    pieces = list
    return pieces
end

local function Cooldown(piece)
    local ok, a, b
    if piece.kind == "spell" then
        if C_Spell and C_Spell.GetSpellCooldown then
            ok, a = pcall(C_Spell.GetSpellCooldown, piece.name)
            if ok and type(a) == "table" then
                local okFields, start, duration = pcall(function() return a.startTime, a.duration end)
                if okFields then return start, duration end
                return nil
            end
        elseif GetSpellCooldown then
            ok, a, b = pcall(GetSpellCooldown, piece.name)
        end
    elseif piece.kind == "slot" then
        if GetInventoryItemCooldown then ok, a, b = pcall(GetInventoryItemCooldown, "player", piece.slot) end
    else
        local get = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
        if get then ok, a, b = pcall(get, piece.itemID) end
    end
    if ok then return a, b end
end

-- Whether a piece can be used now.
function G.Ready(piece, now)
    now = now or GetTime()
    local start, duration = Cooldown(piece)
    if Plain(start) and Plain(duration) and type(start) == "number" and type(duration) == "number" then
        if start == 0 or duration <= 1.6 then return true end
        piece.cd = duration
        used[piece.id] = start
        return start + duration <= now
    end
    local at = used[piece.id]
    return not (at and now < at + (piece.cd or 120))
end

local function ReadyList(now)
    local ready, all = {}, G.Pieces()
    for _, piece in ipairs(all) do
        if G.Ready(piece, now) then ready[#ready + 1] = piece end
    end
    return ready, all
end

---------------------------------------------------------------------------
-- Opener steps
---------------------------------------------------------------------------
local opener = { steps = nil, active = false, pullAt = nil, doneAt = nil }

local function SpecTracked(p, name)
    local spec = WarlockHudSpecAuras
    if spec and spec.Tracked then
        local ok, tracked = pcall(spec.Tracked, p, name)
        if ok then return tracked and true or false end
    end
    return true
end

function G.OpenerSteps(p, kind)
    p = p or Profile() or {}
    local steps = {}
    local function Add(name, label, extra)
        local step = { name = name, label = label, icon = SpellIcon(name) }
        if extra then for k, v in pairs(extra) do step[k] = v end end
        steps[#steps + 1] = step
    end
    local wrack = Known("Wrack")
    if Known("Shadow Bolt") then Add("Shadow Bolt", "Pre-cast") end
    if Known("Corruption") and SpecTracked(p, "Corruption") then Add("Corruption") end
    -- Wrack builds use Agony (Wrack speeds its ticks); otherwise Doom on a boss.
    local bane
    if wrack or kind ~= "boss" then
        bane = (Known("Bane of Agony") and SpecTracked(p, "Bane of Agony")) and "Bane of Agony"
            or (Known("Bane of Doom") and SpecTracked(p, "Bane of Doom")) and "Bane of Doom" or nil
    else
        bane = (Known("Bane of Doom") and SpecTracked(p, "Bane of Doom")) and "Bane of Doom"
            or (Known("Bane of Agony") and SpecTracked(p, "Bane of Agony")) and "Bane of Agony" or nil
    end
    if bane then Add(bane) end
    for _, name in ipairs({ "Immolate", "Siphon Life" }) do
        if Known(name) and SpecTracked(p, name) then Add(name) end
    end
    if p.burstCue ~= false and #G.Pieces() > 0 then
        Add("Burst", "Burst", { burst = true, icon = G.Pieces()[1].icon })
    end
    if wrack then Add("Wrack") end
    return steps
end

local function ResetOpener()
    opener.steps, opener.active, opener.pullAt, opener.doneAt = nil, false, nil, nil
    opener.readyUntil = nil
end

local function MarkStep(name, isBurst)
    local steps = opener.steps
    if not steps then return end
    for index, step in ipairs(steps) do
        if not step.done and ((isBurst and step.burst) or (not isBurst and step.name == name)) then
            step.done = true
            -- Anything before it you didn't cast counts as skipped.
            for j = 1, index - 1 do
                if not steps[j].done then steps[j].done, steps[j].skipped = true, true end
            end
            break
        end
    end
    local all = true
    for _, step in ipairs(steps) do if not step.done then all = false end end
    if all and not opener.doneAt then opener.doneAt = GetTime() end
end

-- The opener's DoTs are up (every step before Burst/Wrack done).
local function DotsDone()
    if not opener.steps then return false end
    for _, step in ipairs(opener.steps) do
        if step.burst or step.name == "Wrack" then return true end
        if not step.done then return false end
    end
    return true
end

---------------------------------------------------------------------------
-- Burst prompt
---------------------------------------------------------------------------
local burst = { armed = true, showing = false, since = 0, pullPending = false }

local function BurstPrompt(p, now, inCombat)
    if p.burstCue == false or not inCombat or not WarlockHudScopeOK(p.burstScope or "raid") then
        burst.showing = false
        return nil
    end
    if not Fits(TargetKind(), p.burstTargets or "elite") then
        burst.showing = false
        return nil
    end
    local ready, all = ReadyList(now)
    if #all == 0 then return nil end
    if burst.showing then
        if #ready == 0 or now - burst.since > BURST_SHOW then
            burst.showing = false
            burst.armed = false
            return nil
        end
        return ready
    end
    if not burst.armed or #ready == 0 then return nil end
    local pullTime = burst.pullPending and opener.pullAt == nil and burst.pullAt
        and (now - burst.pullAt >= PULL_BURST_AFTER or DotsDone())
    if pullTime or #ready == #all then
        burst.pullPending = false
        burst.showing = true
        burst.since = now
        return ready
    end
    return nil
end

---------------------------------------------------------------------------
-- Frames
---------------------------------------------------------------------------
local function Size(p)
    return math.max(20, math.min(56, tonumber(p and p.pullGuideSize) or 32))
end

local function Place()
    if not holder then return end
    local p = Profile()
    holder:ClearAllPoints()
    holder:SetPoint("CENTER", UIParent, "CENTER", tonumber(p and p.pullGuideX) or 0,
        tonumber(p and p.pullGuideY) or DEFAULT_Y)
end

local function SavePosition()
    local p = Profile()
    if not p or not holder then return end
    local l, b, w, h = holder:GetRect()
    if not l then return end
    local k = holder:GetEffectiveScale() / UIParent:GetEffectiveScale()
    p.pullGuideX = math.floor((l + w / 2) * k - UIParent:GetWidth() / 2 + 0.5)
    p.pullGuideY = math.floor((b + h / 2) * k - UIParent:GetHeight() / 2 + 0.5)
    Place()
end

local function NewIcon()
    local f = CreateFrame("Frame", nil, holder)
    f.tex = f:CreateTexture(nil, "ARTWORK")
    f.tex:SetAllPoints(f)
    f.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f.border = f:CreateTexture(nil, "BACKGROUND")
    f.border:SetPoint("TOPLEFT", -2, 2)
    f.border:SetPoint("BOTTOMRIGHT", 2, -2)
    f.glow = f:CreateTexture(nil, "BACKGROUND", nil, -1)
    f.glow:SetTexture("Interface\\AddOns\\Warlock_Hud\\Textures\\GlowSquare")
    f.glow:SetBlendMode("ADD")
    f.glow:SetPoint("CENTER")
    f.check = f:CreateTexture(nil, "OVERLAY")
    f.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    f.check:SetPoint("CENTER")
    f.label = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.label:SetPoint("TOP", f, "BOTTOM", 0, -3)
    f.number = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.number:SetPoint("TOPLEFT", f, "TOPLEFT", 2, -1)
    f:Hide()
    return f
end

local function Build()
    if holder then return end
    holder = CreateFrame("Frame", "WarlockHudPullGuideFrame", UIParent)
    holder:SetSize(260, 60)
    holder:SetFrameStrata("HIGH")
    holder:SetClampedToScreen(true)
    title = holder:CreateFontString(nil, "OVERLAY")
    title:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 15, "OUTLINE")
    title:SetPoint("TOP", holder, "TOP", 0, 0)
    icons = {}
    for i = 1, MAX_ICONS do icons[i] = NewIcon() end

    mover = CreateFrame("Button", nil, holder)
    mover:SetAllPoints(holder)
    mover:SetFrameStrata("DIALOG")
    mover:EnableMouse(true)
    mover:RegisterForDrag("LeftButton")
    local shade = mover:CreateTexture(nil, "BACKGROUND")
    shade:SetAllPoints(mover)
    shade:SetColorTexture(0.55, 0.3, 0.85, 0.25)
    local label = mover:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("BOTTOM", mover, "TOP", 0, 4)
    label:SetText("Grimoire Opener & Burst")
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
        GameTooltip:SetText("Grimoire Opener & Burst")
        GameTooltip:AddLine("Drag to move. Settings: Grimoire settings, Pull & Burst.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    mover:SetScript("OnLeave", function() GameTooltip:Hide() end)
    mover:Hide()
    if WarlockHudPlace then WarlockHudPlace.Register("pullguide", mover, holder) end
    Place()
end

-- entries: { icon, label, state = "next"|"done"|"skipped"|"later"|"burst", number }
local function Draw(p, heading, color, entries, now)
    local size = Size(p)
    local gap = 8
    title:SetText(heading or "")
    title:SetTextColor(color[1], color[2], color[3])
    local count = math.min(MAX_ICONS, #entries)
    local width = count * size + math.max(0, count - 1) * gap
    local x0 = -width / 2
    local pulse = 0.5 + 0.5 * math.cos(now * 4)
    for i = 1, MAX_ICONS do
        local f, entry = icons[i], entries[i]
        if entry and i <= count then
            f:SetSize(size, size)
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", holder, "TOP", x0 + (i - 1) * (size + gap), -20)
            f.tex:SetTexture(entry.icon or QUESTION)
            f.glow:SetSize(size * 1.8, size * 1.8)
            f.check:SetSize(size * 0.8, size * 0.8)
            f.label:SetText(entry.label or "")
            f.number:SetText(entry.number or "")
            local state = entry.state
            f.tex:SetDesaturated(state == "done" or state == "skipped")
            f.tex:SetAlpha((state == "later") and 0.55 or (state == "done" or state == "skipped") and 0.45 or 1)
            f.check:SetShown(state == "done")
            if state == "skipped" then
                f.border:SetColorTexture(0.9, 0.2, 0.2, 0.9)
            elseif state == "next" then
                f.border:SetColorTexture(0.75, 0.45, 1, 1)
            elseif state == "burst" then
                f.border:SetColorTexture(1, 0.8, 0.2, 1)
            else
                f.border:SetColorTexture(0, 0, 0, 0.8)
            end
            if state == "next" or state == "burst" then
                f.glow:SetVertexColor(state == "burst" and 1 or 0.75, state == "burst" and 0.8 or 0.45,
                    state == "burst" and 0.2 or 1)
                f.glow:SetAlpha(0.3 + 0.5 * pulse)
                f.glow:Show()
            else
                f.glow:Hide()
            end
            f:Show()
        else
            f:Hide()
        end
    end
    holder:SetSize(math.max(200, width + 20), 20 + size + 16)
    holder:Show()
end

---------------------------------------------------------------------------
-- The driver
---------------------------------------------------------------------------
local testing, testStart = false, 0
local TEST_LOOP = 12

local function TestDraw(p, now)
    local t = (now - testStart) % TEST_LOOP
    local steps = G.OpenerSteps(p, "boss")
    if #steps == 0 then
        steps = { { name = "Shadow Bolt", label = "Pre-cast", icon = SpellIcon("Shadow Bolt") },
            { name = "Corruption", icon = SpellIcon("Corruption") },
            { name = "Bane of Agony", icon = SpellIcon("Bane of Agony") },
            { name = "Wrack", icon = SpellIcon("Wrack") } }
    end
    if t < 8 then
        local at = math.floor(t / 1.5) + 1
        local entries = {}
        for i, step in ipairs(steps) do
            entries[i] = { icon = step.icon, label = step.label, number = tostring(i),
                state = i < at and "done" or i == at and "next" or "later" }
        end
        Draw(p, at > #steps and "Opener done" or "Opener", { 0.8, 0.6, 1 }, entries, now)
    else
        local entries = {}
        for _, piece in ipairs(G.Pieces()) do
            entries[#entries + 1] = { icon = piece.icon, label = piece.potion and "Potion" or nil, state = "burst" }
        end
        if #entries == 0 then
            entries = { { icon = SpellIcon("Blood Fury"), state = "burst" },
                { icon = QUESTION, label = "Trinket", state = "burst" } }
        end
        Draw(p, "Burst now", { 1, 0.82, 0.25 }, entries, now)
    end
end

local function Update(now)
    local p = Profile()
    if not holder or not p then return end
    if testing then TestDraw(p, now) return end
    local inCombat = InCombat()
    local kind = TargetKind()

    -- Opener: set up out of combat on a fitting target.
    local readyCheck = opener.readyUntil and now < opener.readyUntil
    if p.pullOpener ~= false and WarlockHudScopeOK(p.pullOpenerScope or "raid") then
        if not inCombat then
            if Fits(kind, p.pullOpenerTargets or "boss") or readyCheck then
                if not opener.active then
                    opener.steps = G.OpenerSteps(p, kind or "boss")
                    opener.active = #opener.steps > 0
                end
            elseif opener.active and not opener.pullAt then
                ResetOpener()
            end
        elseif opener.active and opener.pullAt
            and (now - opener.pullAt > OPENER_TIMEOUT or (opener.doneAt and now - opener.doneAt > 1.5)) then
            ResetOpener()
        end
    elseif opener.active then
        ResetOpener()
    end

    if opener.active and opener.steps then
        local entries, nextFound = {}, false
        local readyPieces = ReadyList(now)
        for i, step in ipairs(opener.steps) do
            local state
            if step.skipped then state = "skipped"
            elseif step.done then state = "done"
            elseif not nextFound then state = "next" nextFound = true
            else state = "later" end
            local icon = step.icon
            if step.burst and readyPieces[1] then icon = readyPieces[1].icon end
            entries[i] = { icon = icon, label = step.label, number = tostring(i), state = state }
        end
        Draw(p, opener.doneAt and "Opener done" or (inCombat and "Opener" or "Opener: pre-cast to pull"),
            { 0.8, 0.6, 1 }, entries, now)
        return
    end

    local ready = BurstPrompt(p, now, inCombat)
    if ready and #ready > 0 then
        local entries = {}
        for _, piece in ipairs(ready) do
            entries[#entries + 1] = { icon = piece.icon, label = piece.potion and "Potion" or nil, state = "burst" }
        end
        Draw(p, "Burst now", { 1, 0.82, 0.25 }, entries, now)
        return
    end
    if editing then
        Draw(p, "Opener & Burst", { 0.8, 0.6, 1 }, { { icon = SpellIcon("Corruption"), state = "next" } }, now)
        return
    end
    holder:Hide()
end

local elapsed = 0
local driver = CreateFrame("Frame")
driver:SetScript("OnUpdate", function(_, dt)
    elapsed = elapsed + dt
    if elapsed < 0.05 then return end
    elapsed = 0
    if not holder then
        if not Profile() then return end
        Build()
    end
    local nowEditing = not InCombatLockdown()
        and (WarlockHudPlace and WarlockHudPlace.Editing()
            or (EditModeManagerFrame and EditModeManagerFrame:IsShown())) or false
    if nowEditing ~= editing then
        editing = nowEditing
        mover:SetShown(nowEditing)
    end
    Update(GetTime())
end)

-- One of your casts: opener steps, burst pieces used.
local function OnCast(name)
    if type(name) ~= "string" then return end
    local now = GetTime()
    local burstUsed = false
    for _, piece in ipairs(pieces) do
        if piece.useSpell == name or piece.name == name then
            used[piece.id] = now
            burstUsed = true
        end
    end
    if burstUsed then
        burst.armed = true
        MarkStep(nil, true)
    end
    MarkStep(name, false)
    -- Wrack with a Burst step still open: the burst was skipped.
end

local events = CreateFrame("Frame")
events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
events:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_START", "player")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("PLAYER_TARGET_CHANGED")
events:RegisterEvent("READY_CHECK")
events:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
events:RegisterEvent("BAG_UPDATE_DELAYED")
events:RegisterEvent("SPELLS_CHANGED")
local lastCast = { name = nil, at = 0 }
events:SetScript("OnEvent", function(_, event, ...)
    if event == "UNIT_SPELLCAST_SUCCEEDED" or event == "UNIT_SPELLCAST_CHANNEL_START" then
        local _, _, spellID = ...
        if not Plain(spellID) or type(spellID) ~= "number" then return end
        local name = SpellNameOf(spellID)
        -- A channel fires both events: count it once.
        local now = GetTime()
        if name == lastCast.name and now - lastCast.at < 0.3 then return end
        lastCast.name, lastCast.at = name, now
        OnCast(name)
    elseif event == "PLAYER_REGEN_DISABLED" then
        local now = GetTime()
        burst.pullAt = now
        -- With the opener up, its Burst step is the pull's burst.
        burst.pullPending = not opener.active
        burst.armed = true
        if opener.active then opener.pullAt = now end
    elseif event == "PLAYER_REGEN_ENABLED" then
        ResetOpener()
        burst.showing, burst.armed, burst.pullPending = false, true, false
        piecesAt = -10
    elseif event == "PLAYER_TARGET_CHANGED" then
        -- A ready check keeps the opener up while you pick your target.
        if not InCombat() and not (opener.readyUntil and GetTime() < opener.readyUntil) then ResetOpener() end
    elseif event == "READY_CHECK" then
        local p = Profile()
        if p and p.pullOpenerOnReady ~= false and not InCombat() then
            ResetOpener()
            opener.readyUntil = GetTime() + 60
        end
    else
        piecesAt = -10
    end
end)

---------------------------------------------------------------------------
-- Burst macro examples (Pull & Burst page)
---------------------------------------------------------------------------
G.MACRO_NAME = "GrimBurst"

-- A macro that fires every burst cooldown you have, then a spell
-- (finisher: "Wrack", "Shadow Bolt" or nil). By slot, so it keeps working
-- when you swap trinkets. Racials and trinkets are off the global cooldown.
function G.MacroText(finisher, withPotion)
    local lines = { "#showtooltip" }
    for _, racial in ipairs(RACIALS) do
        if Known(racial.name) then lines[#lines + 1] = "/cast " .. racial.name end
    end
    local trinkets = 0
    for _, slot in ipairs({ 13, 14 }) do
        local itemID = GetInventoryItemID and Read(GetInventoryItemID, "player", slot)
        if itemID and ItemSpell(itemID) then
            lines[#lines + 1] = "/use " .. slot
            trinkets = trinkets + 1
        end
    end
    if withPotion then
        local itemID = BestPotion()
        local name = itemID and ItemName(itemID)
        if name then lines[#lines + 1] = "/use " .. name end
    end
    if finisher then lines[#lines + 1] = "/cast " .. finisher end
    return table.concat(lines, "\n"), trinkets
end

-- Creates or updates the GrimBurst macro (per character). Returns a message.
function G.SaveMacro(body)
    if InCombatLockdown() then return "Can't change macros in combat." end
    if not (GetMacroIndexByName and CreateMacro and EditMacro) then return "Macros aren't available." end
    if #body > 255 then return "Too long for one macro (255 characters)." end
    local index = GetMacroIndexByName(G.MACRO_NAME)
    local ok, err
    if index and index > 0 then
        ok, err = pcall(EditMacro, index, G.MACRO_NAME, "INV_MISC_QUESTIONMARK", body)
        if ok then return "Updated macro " .. G.MACRO_NAME .. ". Drag it from the macro window (/macro) to your bar." end
    else
        ok, err = pcall(CreateMacro, G.MACRO_NAME, "INV_MISC_QUESTIONMARK", body, true)
        if ok then return "Made macro " .. G.MACRO_NAME .. " (character macros). Drag it from /macro to your bar." end
    end
    return "Couldn't save the macro: " .. tostring(err)
end

function G.Test()
    Build()
    testing = true
    testStart = GetTime()
    G.Pieces(true)
    C_Timer.After(TEST_LOOP * 2, function()
        if testing and GetTime() - testStart >= TEST_LOOP * 2 - 0.1 then testing = false end
    end)
end
function G.StopTest() testing = false end

function G.ResetPosition()
    local p = Profile()
    if p then p.pullGuideX, p.pullGuideY = nil, nil end
    Place()
end

-- /grim debug burst
function G.Debug()
    local lines = {}
    local now = GetTime()
    for _, piece in ipairs(G.Pieces(true)) do
        lines[#lines + 1] = string.format("%s (%s): %s", piece.name, piece.kind,
            G.Ready(piece, now) and "ready" or "on cooldown")
    end
    if #lines == 0 then lines[1] = "No burst cooldowns found (racial, on-use trinket, potion)." end
    lines[#lines + 1] = "target=" .. tostring(TargetKind()) .. " armed=" .. tostring(burst.armed)
    return lines
end
