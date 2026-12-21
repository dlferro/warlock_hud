-- Expiry warning: the icon and name of what is about to run out, in a small
-- stack near the middle of the screen (drag it with Move everything).
--
--   DoTs     your DoTs and curse on your current target, a few seconds
--            before each falls off, with a countdown. The row turns red
--            in the last second and goes away when you recast it (or a
--            moment after it falls off). Timers come from your own casts
--            (Timing/Warlock_Hud_Timing.lua), since Forever hides aura
--            timers from addons in combat.
--   Buffs    your own buffs and consumes (armor, food, flask, elixirs,
--            weapon oil or stone) the moment they enter their "Remind
--            before they run out" time (Utility/Warlock_Hud_Expiring.lua):
--            icon + "Demon Armor runs out in 5 min" for a few seconds.
--
-- Plain frames only (no secure buttons), so it shows and updates in combat.
WarlockHudExpiryAlert = {}
local A = WarlockHudExpiryAlert

local MAX_ROWS = 4
local BUFF_SHOW = 5       -- seconds a buff warning stays up
local FADED_SHOW = 1      -- seconds a fallen-off DoT stays up (red)
local DEFAULT_Y = 170

local holder, mover, rows
local buffAlerts = {}     -- { key, name, icon, text, untilAt }
local pushed = {}         -- other cues (Wrack cut early): { key, icon, text, kind, untilAt }
local dotState = {}       -- name -> { ends, shown }
local faded = {}          -- name -> { icon, untilAt }
local testing = false
local testStart = 0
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

-- "Use in" for Grimoire's cues: "always", "group" (party or raid) or "raid".
function WarlockHudScopeOK(scope)
    if scope == "raid" then return IsInRaid and IsInRaid() or false end
    if scope == "group" then
        return (IsInRaid and IsInRaid()) or (IsInGroup and IsInGroup()) or false
    end
    return true
end

function A.Enabled(p)
    p = p or Profile()
    return p ~= nil and p.expiryAlert ~= false and WarlockHudScopeOK(p.expiryAlertScope or "always")
end

local function SpellIcon(name)
    local icon = C_Spell and Read(C_Spell.GetSpellTexture, name)
    if not icon and GetSpellTexture then icon = Read(GetSpellTexture, name) end
    return icon or 136243 -- question mark
end

---------------------------------------------------------------------------
-- Frames
---------------------------------------------------------------------------
local function Size(p)
    return math.max(20, math.min(64, tonumber(p and p.expiryAlertSize) or 36))
end

local function Place()
    if not holder then return end
    local p = Profile()
    holder:ClearAllPoints()
    holder:SetPoint("CENTER", UIParent, "CENTER", tonumber(p and p.expiryAlertX) or 0,
        tonumber(p and p.expiryAlertY) or DEFAULT_Y)
end

local function SavePosition()
    local p = Profile()
    if not p or not holder then return end
    local l, b, w, h = holder:GetRect()
    if not l then return end
    local k = holder:GetEffectiveScale() / UIParent:GetEffectiveScale()
    p.expiryAlertX = math.floor((l + w / 2) * k - UIParent:GetWidth() / 2 + 0.5)
    p.expiryAlertY = math.floor((b + h / 2) * k - UIParent:GetHeight() / 2 + 0.5)
    Place()
end

local function Edge(parent)
    local edges = {}
    for i = 1, 4 do edges[i] = parent:CreateTexture(nil, "OVERLAY") end
    edges[1]:SetPoint("TOPLEFT", -2, 2) edges[1]:SetPoint("TOPRIGHT", 2, 2) edges[1]:SetHeight(2)
    edges[2]:SetPoint("BOTTOMLEFT", -2, -2) edges[2]:SetPoint("BOTTOMRIGHT", 2, -2) edges[2]:SetHeight(2)
    edges[3]:SetPoint("TOPLEFT", -2, 2) edges[3]:SetPoint("BOTTOMLEFT", -2, -2) edges[3]:SetWidth(2)
    edges[4]:SetPoint("TOPRIGHT", 2, 2) edges[4]:SetPoint("BOTTOMRIGHT", 2, -2) edges[4]:SetWidth(2)
    function edges:SetColor(r, g, b, a)
        for i = 1, 4 do self[i]:SetColorTexture(r, g, b, a or 1) end
    end
    return edges
end

local function NewRow(index)
    local row = CreateFrame("Frame", nil, holder)
    row:SetSize(200, 36)
    row.iconFrame = CreateFrame("Frame", nil, row)
    row.icon = row.iconFrame:CreateTexture(nil, "ARTWORK")
    row.icon:SetAllPoints(row.iconFrame)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.edge = Edge(row.iconFrame)
    row.glow = row.iconFrame:CreateTexture(nil, "BACKGROUND")
    row.glow:SetTexture("Interface\\AddOns\\Warlock_Hud\\Textures\\GlowSquare")
    row.glow:SetBlendMode("ADD")
    row.glow:SetPoint("CENTER")
    row.name = row:CreateFontString(nil, "OVERLAY")
    row.name:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 16, "OUTLINE")
    row.name:SetJustifyH("LEFT")
    row.time = row:CreateFontString(nil, "OVERLAY")
    row.time:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 16, "OUTLINE")
    row.time:SetJustifyH("LEFT")
    row:Hide()
    return row
end

local function Build()
    if holder then return end
    holder = CreateFrame("Frame", "WarlockHudExpiryAlertFrame", UIParent)
    holder:SetSize(220, 40)
    holder:SetFrameStrata("HIGH")
    holder:SetClampedToScreen(true)
    rows = {}
    for i = 1, MAX_ROWS do rows[i] = NewRow(i) end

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
    label:SetText("Grimoire Expiry Warning")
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
        GameTooltip:SetText("Grimoire Expiry Warning")
        GameTooltip:AddLine("Drag to move. Settings: Grimoire settings, Advanced features, Expiry warning.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    mover:SetScript("OnLeave", function() GameTooltip:Hide() end)
    mover:Hide()
    if WarlockHudPlace then WarlockHudPlace.Register("expiryalert", mover, holder) end
    Place()
end

-- kind: "dot" (amber, red under 1 s), "faded" (red), "buff" (violet).
local function Paint(row, entry, p, now)
    local size = Size(p)
    local fontSize = math.max(11, math.floor(size * 0.45 + 0.5))
    local fontPath = WarlockHudFonts and WarlockHudFonts.Path(p, "expiryAlertFontFace")
        or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
    if row.fontKey ~= fontPath .. fontSize then
        row.fontKey = fontPath .. fontSize
        if not pcall(row.name.SetFont, row.name, fontPath, fontSize, "OUTLINE") then
            row.name:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", fontSize, "OUTLINE")
        end
        if not pcall(row.time.SetFont, row.time, fontPath, fontSize, "OUTLINE") then
            row.time:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", fontSize, "OUTLINE")
        end
    end
    row:SetHeight(size)
    row.iconFrame:SetSize(size, size)
    row.iconFrame:ClearAllPoints()
    row.iconFrame:SetPoint("LEFT", row, "LEFT", 0, 0)
    row.glow:SetSize(size * 1.7, size * 1.7)
    row.name:ClearAllPoints()
    row.name:SetPoint("LEFT", row.iconFrame, "RIGHT", 8, 0)
    row.time:ClearAllPoints()
    row.time:SetPoint("LEFT", row.name, "RIGHT", 8, 0)
    row.icon:SetTexture(entry.icon)
    row.icon:SetDesaturated(entry.kind == "faded")
    row.name:SetText(entry.text)
    local r, g, b
    if entry.kind == "buff" then
        r, g, b = 0.75, 0.45, 1
        row.time:SetText("")
    elseif entry.kind == "warn" then
        r, g, b = 1, 0.25, 0.25
        row.time:SetText(entry.detail or "")
    elseif entry.kind == "faded" then
        r, g, b = 1, 0.2, 0.2
        row.time:SetText("|cffff4040off|r")
    else
        local left = math.max(0, entry.left or 0)
        if left <= 1 then r, g, b = 1, 0.2, 0.2 else r, g, b = 1, 0.65, 0.15 end
        row.time:SetText(string.format("|cff%02x%02x%02x%.1f|r", math.floor(r * 255), math.floor(g * 255), math.floor(b * 255), left))
    end
    row.name:SetTextColor(1, 1, 1)
    row.edge:SetColor(r, g, b, 1)
    row.glow:SetVertexColor(r, g, b)
    -- A breathing glow: faster as a DoT gets close.
    local speed = (entry.kind == "dot" and (entry.left or 9) <= 1) and 6 or 3
    row.glow:SetAlpha(0.35 + 0.35 * (0.5 + 0.5 * math.cos(now * speed)))
    local width = size + 8 + (row.name:GetStringWidth() or 0) + 8 + (row.time:GetStringWidth() or 0)
    row:SetWidth(math.max(size, width))
    -- Buff warnings fade out over their last second.
    if entry.untilAt and entry.kind ~= "dot" then
        row:SetAlpha(math.max(0, math.min(1, entry.untilAt - now)))
    else
        row:SetAlpha(1)
    end
end

---------------------------------------------------------------------------
-- What to show
---------------------------------------------------------------------------
local function HostileTarget()
    if Read(UnitCanAttack, "player", "target") ~= true then return false end
    if Read(UnitIsDead, "target") == true then return false end
    local guid = Read(UnitGUID, "target")
    local T = WarlockHudTiming
    return not (guid and T and T.Died and T.Died(guid))
end

local function DotEntries(p, now, list)
    if p.expiryAlertDots == false then
        wipe(dotState) wipe(faded)
        return
    end
    local T = WarlockHudTiming
    if not (T and T.TargetDots) then return end
    local inCombat = Read(UnitAffectingCombat, "player") == true or InCombatLockdown()
    local lead = math.max(1, math.min(10, tonumber(p.expiryAlertDotSeconds) or 3))
    local seen = {}
    if inCombat and HostileTarget() then
        for _, dot in ipairs(T.TargetDots(now)) do
            seen[dot.name] = true
            local state = dotState[dot.name]
            if not state or math.abs(state.ends - dot.ends) > 0.5 then
                -- New or recast: a recast clears its red "off" row.
                state = { ends = dot.ends }
                dotState[dot.name] = state
                faded[dot.name] = nil
            end
            if dot.left <= lead then
                state.shown = true
                list[#list + 1] = { kind = "dot", text = dot.name, icon = SpellIcon(dot.name),
                    left = dot.left, order = dot.left }
            end
        end
    end
    -- One that ran out while it was shown stays a moment, red.
    for name, state in pairs(dotState) do
        if not seen[name] then
            if state.shown and inCombat and HostileTarget() and now - state.ends < 0.5 then
                faded[name] = { icon = SpellIcon(name), untilAt = now + FADED_SHOW }
            end
            dotState[name] = nil
        end
    end
    for name, entry in pairs(faded) do
        if now > entry.untilAt or not inCombat then
            faded[name] = nil
        else
            list[#list + 1] = { kind = "faded", text = name, icon = entry.icon, order = -1,
                untilAt = entry.untilAt }
        end
    end
end

local function BuffEntries(p, now, list)
    for i = #buffAlerts, 1, -1 do
        if now > buffAlerts[i].untilAt then table.remove(buffAlerts, i) end
    end
    if p.expiryAlertBuffs == false then return end
    for _, alert in ipairs(buffAlerts) do
        list[#list + 1] = { kind = "buff", text = alert.text, icon = alert.icon, order = 100,
            untilAt = alert.untilAt }
    end
end

local function PushedEntries(now, list)
    for i = #pushed, 1, -1 do
        if now > pushed[i].untilAt then table.remove(pushed, i) end
    end
    for _, cue in ipairs(pushed) do
        list[#list + 1] = { kind = cue.kind, text = cue.text, icon = cue.icon, detail = cue.detail,
            order = -2, untilAt = cue.untilAt }
    end
end

local TEST_LOOP = 8
local function TestEntries(now, list)
    local t = (now - testStart) % TEST_LOOP
    -- Corruption runs out at 4 s; Bane of Agony at 6 s; a buff warning
    -- shows for the first 5 s of each loop.
    local corruption = 4 - t
    if corruption > 0 and corruption <= 3 then
        list[#list + 1] = { kind = "dot", text = "Corruption", icon = SpellIcon("Corruption"),
            left = corruption, order = corruption }
    elseif corruption <= 0 and corruption > -FADED_SHOW then
        list[#list + 1] = { kind = "faded", text = "Corruption", icon = SpellIcon("Corruption"),
            order = -1, untilAt = now + FADED_SHOW + corruption }
    end
    local agony = 6.5 - t
    if agony > 0 and agony <= 3 then
        list[#list + 1] = { kind = "dot", text = "Bane of Agony", icon = SpellIcon("Bane of Agony"),
            left = agony, order = agony }
    end
    if t < BUFF_SHOW then
        list[#list + 1] = { kind = "buff", text = "Demon Armor runs out in 5 min",
            icon = SpellIcon("Demon Armor"), order = 100, untilAt = now - t + BUFF_SHOW }
    end
end

local function Update(now)
    local p = Profile()
    if not holder then return end
    local list = {}
    if p and (testing or A.Enabled(p)) then
        if testing then
            TestEntries(now, list)
        else
            DotEntries(p, now, list)
            BuffEntries(p, now, list)
        end
    end
    if p then PushedEntries(now, list) end
    table.sort(list, function(a, b) return a.order < b.order end)
    local size = Size(p)
    local gap = 6
    local shown, widest = 0, 0
    for i = 1, MAX_ROWS do
        local row, entry = rows[i], list[i]
        if entry then
            Paint(row, entry, p, now)
            row:ClearAllPoints()
            row:SetPoint("TOP", holder, "TOP", 0, -(i - 1) * (size + gap))
            row:Show()
            shown = i
            widest = math.max(widest, row:GetWidth())
        else
            row:Hide()
        end
    end
    holder:SetSize(math.max(220, widest), math.max(size, shown * (size + gap) - gap))
    holder:SetShown(shown > 0 or editing)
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
    local nowEditing = not InCombatLockdown() and A.Enabled()
        and (WarlockHudPlace and WarlockHudPlace.Editing()
            or (EditModeManagerFrame and EditModeManagerFrame:IsShown())) or false
    if nowEditing ~= editing then
        editing = nowEditing
        mover:SetShown(nowEditing)
    end
    Update(GetTime())
end)

---------------------------------------------------------------------------
-- Calls from other files
---------------------------------------------------------------------------

-- Expiring.lua: a buff or consume just entered its warning time.
function A.BuffEntered(key, left)
    local p = Profile()
    if not A.Enabled(p) or p.expiryAlertBuffs == false then return end
    local expiring = WarlockHudExpiring
    local name, icon = expiring and expiring.Info and expiring.Info(key)
    name = name or key
    local text = name .. " runs out in " .. (expiring and expiring.Format(left) or math.ceil(left) .. "s")
    for i = #buffAlerts, 1, -1 do
        if buffAlerts[i].key == key then table.remove(buffAlerts, i) end
    end
    buffAlerts[#buffAlerts + 1] = { key = key, text = text, icon = icon or 136243,
        untilAt = GetTime() + BUFF_SHOW }
end

-- Another Grimoire cue in the same stack (shown even with the expiry
-- warning itself off). kind "warn" is red. A cue with the same key replaces
-- the last one.
function A.Push(key, icon, text, seconds, kind, detail)
    Build()
    for i = #pushed, 1, -1 do
        if pushed[i].key == key then table.remove(pushed, i) end
    end
    pushed[#pushed + 1] = { key = key, icon = icon or 136243, text = text, detail = detail,
        kind = kind or "warn", untilAt = GetTime() + (seconds or 3) }
end

-- A renewed buff takes its warning down.
function A.BuffRenewed(key)
    for i = #buffAlerts, 1, -1 do
        if buffAlerts[i].key == key then table.remove(buffAlerts, i) end
    end
end

function A.Test()
    Build()
    testing = true
    testStart = GetTime()
    C_Timer.After(TEST_LOOP * 2, function()
        if testing and GetTime() - testStart >= TEST_LOOP * 2 - 0.1 then testing = false end
    end)
end

function A.StopTest() testing = false end
function A.Testing() return testing end

function A.ResetPosition()
    local p = Profile()
    if p then p.expiryAlertX, p.expiryAlertY = nil, nil end
    Place()
end

function A.Refresh() Place() end
