-- TapWise: advice only. It never casts anything. It shows on the HUD's mana
-- bar when Life Tap is worth it and safe, and counts how much mana went into
-- DoTs that were clipped or cut short by a death.
--
-- Forever can hide health, aura and combat values from addons in combat.
-- Every read here is guarded: a hidden value pauses that line instead of
-- erroring, and target auras are never read (durations come from spell text).
WarlockHudTapWise = {}
local tapwise = WarlockHudTapWise

local built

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

---------------------------------------------------------------------------
-- Spells: DoTs judged against time-to-die, with fallback durations
---------------------------------------------------------------------------
local DOTS = {
    { name = "Corruption", short = "Corr", dur = 18 },
    { name = "Bane of Agony", short = "Agony", dur = 24 },
    { name = "Bane of Doom", short = "Doom", dur = 60 },
    { name = "Immolate", short = "Immo", dur = 15 },
    { name = "Siphon Life", short = "Siphon", dur = 30 },
}
local DOT_BY_NAME, DOT_BY_ID = {}, {}
for _, dot in ipairs(DOTS) do DOT_BY_NAME[dot.name] = dot end
for _, spell in ipairs(WarlockHudEffects.Spells) do
    local dot = DOT_BY_NAME[spell.name]
    if dot then
        dot.spell = spell
        for _, id in ipairs(spell.ids) do DOT_BY_ID[id] = dot end
    end
end
local LIFE_TAP_IDS = { 1454, 1455, 1456, 11687, 11688, 11689 }
local lifeTapID, lifeTapHealth, lifeTapMana

local function CurrentID(name)
    if not C_Spell or not C_Spell.GetSpellIDForSpellIdentifier then return nil end
    local id = Read(C_Spell.GetSpellIDForSpellIdentifier, name)
    return type(id) == "number" and id or nil
end

local function Description(id)
    if not id or not C_Spell or not C_Spell.GetSpellDescription then return nil end
    local text = Read(C_Spell.GetSpellDescription, id)
    return type(text) == "string" and text or nil
end

local function Number(text)
    return text and tonumber((text:gsub(",", "")))
end

local function ManaCost(spellID)
    local getter = (C_Spell and C_Spell.GetSpellPowerCost) or GetSpellPowerCost
    local costs = Read(getter, spellID)
    if type(costs) ~= "table" then return nil end
    for _, cost in ipairs(costs) do
        if Plain(cost) and type(cost) == "table" and Plain(cost.type)
            and (cost.type == 0 or cost.name == "MANA") and Plain(cost.cost) then
            return cost.cost
        end
    end
end

-- Durations and costs come from the spellbook outside combat, so the rank
-- you actually know (and talents that change the text) are used.
local function LearnSpells()
    if InCombatLockdown() then return end
    for _, dot in ipairs(DOTS) do
        local id = CurrentID(dot.name)
        dot.known = dot.spell and WarlockHudSpellbook
            and WarlockHudSpellbook.LearnedAnySpell({ dot.name }, dot.spell.ids) or false
        local text = Description(id)
        local seconds = text and (Number(text:match("over%s+([%d%.,]+)%s+sec"))
            or Number(text:match("for%s+([%d%.,]+)%s+sec"))
            or (Number(text:match("([%d%.,]+)%s+min")) or 0) * 60)
        if seconds and seconds >= 6 then dot.dur = seconds end
        if id then dot.cost = ManaCost(id) or dot.cost end
    end
    lifeTapID = CurrentID("Life Tap")
    if not lifeTapID and WarlockHudSpellbook then
        for index = #LIFE_TAP_IDS, 1, -1 do
            if WarlockHudSpellbook.KnownSpellID(LIFE_TAP_IDS[index]) then
                lifeTapID = LIFE_TAP_IDS[index]
                break
            end
        end
    end
    local text = Description(lifeTapID)
    lifeTapHealth = text and Number(text:match("([%d,]+)%s+health")) or nil
    lifeTapMana = text and Number(text:match("([%d,]+)%s+mana")) or nil
end

local function Tracked(dot)
    if not dot.known then return false end
    local p = Profile()
    if p and WarlockHudSpecAuras and WarlockHudSpecAuras.Tracked then
        local ok, tracked = pcall(WarlockHudSpecAuras.Tracked, p, dot.name)
        if ok then return tracked and true or false end
    end
    return true
end

---------------------------------------------------------------------------
-- Readable unit values
---------------------------------------------------------------------------
local function HealthPercent(unit)
    local health, maximum = Read(UnitHealth, unit), Read(UnitHealthMax, unit)
    if type(health) == "number" and type(maximum) == "number" and maximum > 0 then
        return health / maximum * 100
    end
    if UnitHealthPercent and CurveConstants and CurveConstants.ScaleTo100 then
        local percent = Read(UnitHealthPercent, unit, true, CurveConstants.ScaleTo100)
        if type(percent) == "number" then return percent end
    end
end

local function ManaPercent(unit)
    local mana, maximum = Read(UnitPower, unit, 0), Read(UnitPowerMax, unit, 0)
    if type(mana) == "number" and type(maximum) == "number" and maximum > 0 then
        return mana / maximum * 100
    end
end

local function Flag(func, ...)
    local value = Read(func, ...)
    if value == nil then return nil end
    return value and true or false
end

---------------------------------------------------------------------------
-- Wasted-DoT tracking from your own casts (no aura or combat-log reads)
---------------------------------------------------------------------------
local tracked = {} -- mob GUID -> dot name -> { start, dur, cost, mob }
local fight

local function NewFight()
    fight = { dots = 0, cut = 0, clipped = 0, wasted = 0 }
end
NewFight()

local function Stats()
    local db = WarlockHudDB
    if not db then return nil end
    if type(db.tapwiseStats) ~= "table" then db.tapwiseStats = {} end
    local s = db.tapwiseStats
    for _, key in ipairs({ "dots", "cut", "clipped", "wasted" }) do
        s[key] = tonumber(s[key]) or 0
    end
    return s
end

local function AddWaste(entry, name, remaining, kind)
    if not entry.dur or entry.dur <= 0 then return end
    local lost = (entry.cost or 0) * remaining / entry.dur
    fight.wasted = fight.wasted + lost
    fight[kind] = fight[kind] + 1
    if not fight.worst or lost > fight.worst.lost then
        fight.worst = { lost = lost, spell = name, mob = entry.mob or "?",
            left = remaining }
    end
end

local function MobDied(guid, now)
    local mob = tracked[guid]
    if not mob then return end
    for name, entry in pairs(mob) do
        local remaining = entry.start + entry.dur - now
        if remaining > 0.5 then AddWaste(entry, name, remaining, "cut") end
    end
    tracked[guid] = nil
end

local function OnDotCast(spellID)
    local dot = DOT_BY_ID[spellID]
    if not dot and C_Spell and C_Spell.GetSpellName then
        dot = DOT_BY_NAME[Read(C_Spell.GetSpellName, spellID) or ""]
    end
    if not dot then return end
    local guid = Read(UnitGUID, "target")
    if not guid then return end
    local now = GetTime()
    local mob = tracked[guid] or {}
    tracked[guid] = mob
    local old = mob[dot.name]
    if old then
        local remaining = old.start + old.dur - now
        if remaining > 0.5 then AddWaste(old, dot.name, remaining, "clipped") end
    end
    mob[dot.name] = { start = now, dur = dot.dur, cost = ManaCost(spellID) or dot.cost or 0,
        mob = Read(UnitName, "target") }
    fight.dots = fight.dots + 1
end

local SCAN_UNITS = { "target", "focus", "mouseover" }
for index = 1, 40 do SCAN_UNITS[#SCAN_UNITS + 1] = "nameplate" .. index end

local function ScanDeaths(now)
    if next(tracked) == nil then return end
    for _, unit in ipairs(SCAN_UNITS) do
        local guid = Read(UnitGUID, unit)
        if guid and tracked[guid] and Flag(UnitIsDead, unit) then
            MobDied(guid, now)
        end
    end
    -- Forget DoTs that have already run their full length.
    for guid, mob in pairs(tracked) do
        for name, entry in pairs(mob) do
            if entry.start + entry.dur < now then mob[name] = nil end
        end
        if next(mob) == nil then tracked[guid] = nil end
    end
end

local lastFight

local function EndFight()
    ScanDeaths(GetTime())
    if fight.dots > 0 then
        local s = Stats()
        if s then
            s.dots, s.cut, s.clipped, s.wasted = s.dots + fight.dots,
                s.cut + fight.cut, s.clipped + fight.clipped, s.wasted + fight.wasted
        end
        lastFight = fight
        local p = Profile()
        if p and p.tapwiseFightSummary then
            local msg = string.format(
                "|cff9482c9Warlock HUD TapWise:|r %d DoTs, %d cut short by deaths, %d clipped, ~%d mana wasted.",
                fight.dots, fight.cut, fight.clipped, math.floor(fight.wasted + 0.5))
            if fight.worst and fight.worst.lost >= 1 then
                msg = msg .. string.format(" Worst: %s on %s (%.0fs left).",
                    fight.worst.spell, fight.worst.mob, fight.worst.left)
            end
            print(msg)
        end
    end
    NewFight()
    wipe(tracked) -- mobs that reset or ran off
end

-- Health % one Life Tap costs.
local function TapMargin(p)
    local maximum = Read(UnitHealthMax, "player")
    if lifeTapHealth and type(maximum) == "number" and maximum > 0 then
        return lifeTapHealth / maximum * 100
    end
    return p.tapwiseTapMargin
end

-- Mana % one Life Tap gives back, or nil when it can't be read.
local function TapGain()
    local maximum = Read(UnitPowerMax, "player", 0)
    local gain = lifeTapMana or lifeTapHealth
    if gain and type(maximum) == "number" and maximum > 0 then
        return gain / maximum * 100
    end
end

---------------------------------------------------------------------------
-- The Life Tap signal, in two states:
--   tap (green)        mana is low enough that the tap is not wasted, and
--                      your health stays above your floor after paying it
--   low (red)          you need mana but tapping would drop you too low
--   nothing            mana is fine, or a tap would overfill it
-- While you move you can't cast, so the tap is free: the signal then shows
-- as soon as a whole tap fits in your mana bar.
--
-- Forever hides your health and mana from addons in combat (and sometimes
-- outside it). The game can still compare them to a threshold for us: a
-- step curve turns the hidden percent into 0 or 1, and that hidden 0/1
-- drives the alpha of the two states, so exactly the right one shows.
-- Lua never learns the numbers.
---------------------------------------------------------------------------
local signal
local curves = {}

local function CurvesAvailable()
    return C_CurveUtil and C_CurveUtil.CreateCurve and UnitPowerPercent
        and UnitHealthPercent and Enum and Enum.LuaCurveType
        and Enum.LuaCurveType.Step and true or false
end

-- Step curve over 0..1: below the threshold gives low, at or above gives high.
local function StepCurve(threshold, low, high)
    local curve = C_CurveUtil.CreateCurve()
    curve:SetType(Enum.LuaCurveType.Step)
    curve:AddPoint(0, low)
    curve:AddPoint(math.max(0.0001, math.min(1, threshold)), high)
    return curve
end

local function Curve(threshold, low, high)
    local key = string.format("%.3f:%d:%d", threshold, low, high)
    if curves[key] == nil then
        local ok, curve = pcall(StepCurve, threshold, low, high)
        curves[key] = ok and curve or false
    end
    return curves[key] or nil
end

local function Moving()
    local speed = Read(GetUnitSpeed, "player")
    return type(speed) == "number" and speed > 0
end

-- Mana % to tap below and health % needed to tap, for this moment.
local function Thresholds(p, inCombat, moving)
    local gain = TapGain()
    local room = gain and math.max(1, 100 - gain) or 100
    local manaBelow
    if not inCombat then
        manaBelow = p.tapwiseRestManaBelow
    elseif moving and p.tapwiseMoveTap ~= false then
        manaBelow = room
    else
        manaBelow = p.tapwiseCombatManaBelow
    end
    manaBelow = math.min(manaBelow, room)
    local floor = inCombat and p.tapwiseCombatHealthFloor or p.tapwiseRestHealthFloor
    return manaBelow, math.min(100, floor + TapMargin(p))
end

-- Sets the two states' alphas. Returns false when nothing could be read.
local function ApplySignal(p, inCombat)
    local manaBelow, healthNeeded = Thresholds(p, inCombat, Moving())
    local tap, low = signal.tap, signal.low
    local hp, mp = HealthPercent("player"), ManaPercent("player")
    if hp and mp then
        local manaLow = mp < manaBelow and 1 or 0
        local healthOK = hp >= healthNeeded and 1 or 0
        tap:SetAlpha(healthOK)
        tap.inner:SetAlpha(manaLow)
        low:SetAlpha(1 - healthOK)
        low.inner:SetAlpha(manaLow)
        return true
    end
    if not CurvesAvailable() then return false end
    local manaPower = Enum.PowerType and Enum.PowerType.Mana or 0
    local manaCurve = Curve(manaBelow / 100, 1, 0)
    local okCurve = Curve(healthNeeded / 100, 0, 1)
    local lowCurve = Curve(healthNeeded / 100, 1, 0)
    if not manaCurve or not okCurve or not lowCurve then return false end
    local function Value(func, ...)
        local ok, value = pcall(func, ...)
        if ok and value ~= nil then return value end
    end
    local manaLow = Value(UnitPowerPercent, "player", manaPower, false, manaCurve)
    local healthOK = Value(UnitHealthPercent, "player", false, okCurve)
    local healthLow = Value(UnitHealthPercent, "player", false, lowCurve)
    if manaLow == nil or healthOK == nil or healthLow == nil then return false end
    return pcall(function()
        tap:SetAlpha(healthOK)
        tap.inner:SetAlpha(manaLow)
        low:SetAlpha(healthLow)
        low.inner:SetAlpha(manaLow)
    end) and true or false
end

---------------------------------------------------------------------------
-- On the mana bar: a tick at the "tap below" line, a block after the blue
-- fill showing the mana one tap gives (green: tap, red: health too low),
-- and the Life Tap icon at the bar's right end. The block is anchored to
-- the end of the fill, so the game moves it with hidden mana.
---------------------------------------------------------------------------
local signalMana

local function LifeTapIcon()
    local texture = lifeTapID and C_Spell and C_Spell.GetSpellTexture
        and Read(C_Spell.GetSpellTexture, lifeTapID)
    return texture or 136126 -- Spell_Shadow_BurningSpirit
end

local function ManaFrame()
    local mana = WarlockHudBars and WarlockHudBars.ManaFrame and WarlockHudBars.ManaFrame()
    if mana and mana.bar and mana.overlay then return mana end
end

local function NewState(holder, r, g, b, desaturate)
    local state = CreateFrame("Frame", nil, holder)
    state:SetAllPoints(holder)
    local inner = CreateFrame("Frame", nil, state)
    inner:SetAllPoints(state)
    state.inner = inner
    inner.ghost = inner:CreateTexture(nil, "ARTWORK", nil, 2)
    inner.ghost:SetColorTexture(r, g, b, 0.55)
    inner.tick = inner:CreateTexture(nil, "OVERLAY", nil, 2)
    inner.tick:SetColorTexture(1, 1, 1, 1)
    inner.tick:SetWidth(2)
    inner.edge = inner:CreateTexture(nil, "BACKGROUND")
    inner.edge:SetColorTexture(r, g, b, 1)
    inner.icon = inner:CreateTexture(nil, "ARTWORK")
    inner.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    if desaturate then inner.icon:SetDesaturated(true) end
    inner.edge:SetPoint("TOPLEFT", inner.icon, "TOPLEFT", -2, 2)
    inner.edge:SetPoint("BOTTOMRIGHT", inner.icon, "BOTTOMRIGHT", 2, -2)
    inner.text = inner:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    inner.text:SetPoint("TOP", inner.icon, "BOTTOM", 0, -3)
    inner.text:SetTextColor(r, g, b)
    inner.text:SetShadowColor(0, 0, 0, 1)
    inner.text:SetShadowOffset(1, -1)
    return state
end

local function BuildSignal(mana)
    if signal and signalMana == mana then return signal end
    signalMana = mana
    signal = {}
    local holder = CreateFrame("Frame", nil, mana.overlay)
    holder:SetAllPoints(mana)
    signal.holder = holder
    signal.base = holder:CreateTexture(nil, "OVERLAY", nil, 1)
    signal.base:SetColorTexture(1, 1, 1, 0.35)
    signal.base:SetWidth(2)
    signal.tap = NewState(holder, 0.28, 0.95, 0.35)
    signal.low = NewState(holder, 1, 0.3, 0.26, true)
    return signal
end

local function ApplyAppearance()
    local p = Profile()
    if not signal or not p then return end
    local size = p.tapwiseIconSize or 22
    for _, state in ipairs({ signal.tap, signal.low }) do
        local inner = state.inner
        inner.icon:SetSize(size, size)
        inner.icon:SetTexture(LifeTapIcon())
        inner.icon:ClearAllPoints()
        inner.icon:SetPoint("LEFT", signalMana, "RIGHT", 6, 0)
        WarlockHudFonts.Apply(inner.text, p, "tapwiseFontSize", 10, "tapwiseFontFace")
    end
end

-- Tick positions and block width follow the bar's size and this moment's
-- line (combat, moving or resting).
local function Layout(p, inCombat)
    local mana = signalMana
    local width = mana.bar:GetWidth()
    if not Plain(width) or type(width) ~= "number" or width < 10 then return false end
    local manaBelow = Thresholds(p, inCombat, Moving())
    local x = width * math.max(0, math.min(100, manaBelow)) / 100
    local gain = TapGain()
    local fill = mana.bar:GetStatusBarTexture()
    for _, tick in ipairs({ signal.base, signal.tap.inner.tick, signal.low.inner.tick }) do
        tick:ClearAllPoints()
        tick:SetPoint("TOP", mana.bar, "TOPLEFT", x, 3)
        tick:SetPoint("BOTTOM", mana.bar, "BOTTOMLEFT", x, -3)
    end
    for _, state in ipairs({ signal.tap, signal.low }) do
        local ghost = state.inner.ghost
        ghost:ClearAllPoints()
        if gain and fill then
            ghost:SetPoint("TOPLEFT", fill, "TOPRIGHT", 0, 0)
            ghost:SetPoint("BOTTOMLEFT", fill, "BOTTOMRIGHT", 0, 0)
            ghost:SetWidth(math.max(1, width * gain / 100))
            ghost:Show()
        else
            ghost:Hide()
        end
    end
    return true
end

local function Update()
    local p = Profile()
    if not p then return end
    ScanDeaths(GetTime())
    local mana = ManaFrame()
    if not mana then
        if signal then signal.holder:Hide() end
        return
    end
    BuildSignal(mana)
    if not signal.styled then
        signal.styled = true
        ApplyAppearance()
    end
    local inCombat = Flag(UnitAffectingCombat, "player") and true or false
    local active = p.tapwiseEnabled and lifeTapID and mana:IsShown()
        and not Flag(UnitIsDeadOrGhost, "player")
        and (inCombat or p.tapwiseRestAdvice ~= false)
    if not active or not Layout(p, inCombat) then
        signal.holder:Hide()
        return
    end
    local shown = ApplySignal(p, inCombat)
    signal.tap:SetShown(shown)
    signal.low:SetShown(shown)
    signal.low.inner.text:SetText(inCombat and "Low HP" or "Eat first")
    -- In combat a threat warning beats the signal: never tap with aggro.
    local threat = inCombat and UnitThreatSituation and Read(UnitThreatSituation, "player")
    if shown and type(threat) == "number" and threat >= 2 then
        signal.tap:SetAlpha(0)
    end
    signal.holder:Show()
end

local function Build()
    if built or not Profile() then return end
    local _, class = UnitClass("player")
    if class ~= "WARLOCK" then return end
    built = true
    -- A driver keeps the signal and the waste tracking current.
    local driver, elapsed = CreateFrame("Frame"), 0
    driver:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        if elapsed < 0.2 then return end
        elapsed = 0
        Update()
    end)
    LearnSpells()
    Update()
end

-- Settings and slash commands.
function tapwise.Refresh()
    if not built then Build() end
    if not built then return end
    ApplyAppearance()
    Update()
end

function tapwise.Stats() return Stats() end

function tapwise.ResetStats()
    if WarlockHudDB then WarlockHudDB.tapwiseStats = nil end
    lastFight = nil
    return Stats()
end

-- /whud tapdebug: what TapWise can read right now (run it in combat).
function tapwise.Debug()
    local function Probe(label, func, ...)
        if not func then return label .. "=missing" end
        local ok, value = pcall(func, ...)
        if not ok then return label .. "=error" end
        if value == nil then return label .. "=nil" end
        if issecretvalue and issecretvalue(value) then return label .. "=SECRET" end
        return label .. "=" .. tostring(value)
    end
    local p = Profile()
    local out = {}
    out[#out + 1] = "built=" .. tostring(built) .. " enabled=" .. tostring(p and p.tapwiseEnabled)
        .. " manaBar=" .. tostring(ManaFrame() ~= nil)
        .. " shown=" .. tostring(signal and signal.holder:IsShown()) .. " lifeTap=" .. tostring(lifeTapID)
    out[#out + 1] = table.concat({
        Probe("combat", UnitAffectingCombat, "player"),
        Probe("hp", UnitHealth, "player"), Probe("hpMax", UnitHealthMax, "player"),
        Probe("mana", UnitPower, "player", 0), Probe("manaMax", UnitPowerMax, "player", 0),
    }, " ")
    out[#out + 1] = table.concat({
        Probe("tExists", UnitExists, "target"), Probe("tAttack", UnitCanAttack, "player", "target"),
        Probe("tGUID", UnitGUID, "target"), Probe("tHP", UnitHealth, "target"),
        Probe("tHPMax", UnitHealthMax, "target"),
        Probe("tPct", UnitHealthPercent, "target", true,
            CurveConstants and CurveConstants.ScaleTo100),
    }, " ")
    -- Pet mana: can a low-mana demon be detected in combat?
    local petCurve
    if CurvesAvailable() then petCurve = Curve(0.3, 1, 0) end
    out[#out + 1] = table.concat({
        Probe("pet", UnitExists, "pet"),
        Probe("petMana", UnitPower, "pet", 0), Probe("petManaMax", UnitPowerMax, "pet", 0),
        Probe("petPctRaw", UnitPowerPercent, "pet", 0, false,
            CurveConstants and CurveConstants.ScaleTo100),
        petCurve and Probe("petBelow30Curve", UnitPowerPercent, "pet", 0, false, petCurve)
            or "petBelow30Curve=missing",
        Probe("threat", UnitThreatSituation, "player"),
        Probe("speed", GetUnitSpeed, "player"),
    }, " ")
    out[#out + 1] = "tapHealth=" .. tostring(lifeTapHealth) .. " tapMana=" .. tostring(lifeTapMana)
        .. " moving=" .. tostring(Moving())
    return out
end

function tapwise.StatsText()
    local s = Stats()
    if not s then return "No stats yet." end
    return string.format("Since last reset: %d DoTs, %d cut short by deaths, %d clipped, ~%d mana wasted.",
        s.dots, s.cut, s.clipped, math.floor(s.wasted + 0.5))
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("SPELLS_CHANGED")
events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
events:SetScript("OnEvent", function(_, event, ...)
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        if not built then return end
        local _, _, spellID = ...
        if type(spellID) == "number" and Plain(spellID) then OnDotCast(spellID) end
        return
    end
    if not built then
        Build()
        return
    end
    if event == "PLAYER_REGEN_ENABLED" then
        EndFight()
        LearnSpells()
    elseif event == "SPELLS_CHANGED" then
        LearnSpells()
    elseif event == "PLAYER_ENTERING_WORLD" then
        ApplyAppearance()
    end
    if event == "SPELLS_CHANGED" or event == "PLAYER_REGEN_ENABLED" then ApplyAppearance() end
end)
