-- Timing: the advanced Life Tap and DoT timing cues (Advanced features page).
--
--   refresh flash   a short green "GO" on a Target DoTs icon when that DoT
--                   falls off your current target, and a red EARLY tag when
--                   you recast one with more than its threshold left
--   gap filler      a chip beside the Life Tap icon: which filler fits
--                   before the next refresh is due
--   5-second ring   a ring at the mana bar's left end that fills over the
--                   5 s after you last spent mana (spirit regen back on)
--   smart tap and   used by TapWise (TapWise/Warlock_Hud_TapWise.lua):
--   build rules     how many taps fit before a DoT is due, and which tap
--                   rule your talents call for (read through C_Traits)
--
-- Forever hides aura timers from addons in combat, so DoT timers here come
-- from your own casts (UNIT_SPELLCAST_SUCCEEDED + your target's GUID) and
-- each spell's full duration, the same estimate the Fight Review uses. A
-- resisted DoT still counts as up. Nothing here reads auras or nameplates,
-- and nothing is drawn on Blizzard or nameplate frames: the flash sits on
-- the Target DoTs row's own anchor frame (as the Bane pick badge does).
WarlockHudTiming = {}
local T = WarlockHudTiming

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
-- Feature switches (Advanced features page). nil means on.
---------------------------------------------------------------------------
T.FEATURES = {
    { key = "smartTap", profile = "advSmartTap", label = "Smart Life Tap" },
    { key = "flash", profile = "advRefreshFlash", label = "Refresh flash & EARLY tag" },
    { key = "filler", profile = "advGapFiller", label = "Gap filler chip" },
    { key = "endFight", profile = "advEndFight", label = "End-of-fight mode" },
    { key = "fiveSecond", profile = "advFiveSecond", label = "5-second rule ring" },
    { key = "buildTaps", profile = "advBuildTaps", label = "Build-aware tap rules" },
    { key = "review", profile = "advReviewTiming", label = "Fight Review timing scorecard" },
    { key = "tips", profile = "advTips", label = "Tips page" },
}
local PROFILE_KEY = {}
for _, feature in ipairs(T.FEATURES) do PROFILE_KEY[feature.key] = feature.profile end

function T.On(feature, p)
    p = p or Profile()
    local key = PROFILE_KEY[feature]
    if not p or not key then return false end
    return p[key] ~= false
end

---------------------------------------------------------------------------
-- Spells
---------------------------------------------------------------------------
-- Seconds left above which a recast counts as early.
T.EARLY = {
    ["Corruption"] = 3, ["Bane of Agony"] = 4, ["Bane of Doom"] = 10, ["Immolate"] = 3,
    ["Siphon Life"] = 3, ["Curse of the Elements"] = 10, ["Curse of Weakness"] = 10,
    ["Curse of Recklessness"] = 10, ["Curse of Tongues"] = 6, ["Curse of Exhaustion"] = 3,
}
local DEFAULT_DURATIONS = {
    ["Corruption"] = 18, ["Bane of Agony"] = 24, ["Bane of Doom"] = 60, ["Immolate"] = 15,
    ["Siphon Life"] = 30, ["Curse of the Elements"] = 300, ["Curse of Weakness"] = 120,
    ["Curse of Recklessness"] = 120, ["Curse of Tongues"] = 30, ["Curse of Exhaustion"] = 12,
}
local RANK_DURATIONS = { [172] = 12, [6222] = 15 }
local DOT_BY_ID = {}
for _, spell in ipairs(WarlockHudEffects and WarlockHudEffects.Spells or {}) do
    if T.EARLY[spell.name] then
        for _, id in ipairs(spell.ids) do DOT_BY_ID[id] = spell.name end
    end
end

local function SpellName(spellID)
    if DOT_BY_ID[spellID] then return DOT_BY_ID[spellID] end
    return C_Spell and Read(C_Spell.GetSpellName, spellID)
end

local function Duration(name, spellID)
    if spellID and RANK_DURATIONS[spellID] then return RANK_DURATIONS[spellID] end
    local glow = WarlockHudExpiryGlow
    if glow and glow.Duration then
        local ok, value = pcall(glow.Duration, name)
        if ok and type(value) == "number" and value > 0 then return value end
    end
    return DEFAULT_DURATIONS[name]
end

-- The hasted global cooldown (spell data, readable in combat).
local function GCD()
    local haste = Read(GetHaste) or 0
    if type(haste) ~= "number" then haste = 0 end
    return math.max(1, 1.5 / (1 + haste / 100))
end
T.GCD = GCD

-- Cast time in seconds from the spellbook (haste and talents included).
local castCache, castCacheAt = {}, 0
local function CastTime(name)
    if GetTime() - castCacheAt > 2 then castCache, castCacheAt = {}, GetTime() end
    if castCache[name] then return castCache[name] end
    local seconds = 0
    if C_Spell and C_Spell.GetSpellInfo then
        local info = Read(C_Spell.GetSpellInfo, name)
        if type(info) == "table" and Plain(info.castTime) and type(info.castTime) == "number" then
            seconds = info.castTime / 1000
        end
    end
    castCache[name] = seconds
    return seconds
end
T.CastTime = CastTime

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
T.ManaCost = ManaCost

local function KnownID(name)
    if not C_Spell or not C_Spell.GetSpellIDForSpellIdentifier then return nil end
    local id = Read(C_Spell.GetSpellIDForSpellIdentifier, name)
    return type(id) == "number" and id or nil
end

-- Mana % of your next filler (Shadow Bolt, else the dearest DoT you know),
-- for end-of-fight mode's "can you still afford it".
function T.NextSpellCostPercent()
    local maximum = Read(UnitPowerMax, "player", 0)
    if type(maximum) ~= "number" or maximum <= 0 then return nil end
    local best
    for _, name in ipairs({ "Shadow Bolt", "Immolate", "Corruption" }) do
        local id = KnownID(name)
        local cost = id and ManaCost(id)
        if cost and cost > 0 then best = cost break end
    end
    return best and math.min(100, best / maximum * 100) or nil
end

---------------------------------------------------------------------------
-- Talents through C_Traits (the warlock tree is 1116), as Talents Forever
-- lists the nodes.
---------------------------------------------------------------------------
local NODES = { wrack = 105909, shadowMastery = 105910, ruin = 105883 }
local WRACK_SPELL = 1316697
local rankCache = { at = -10 }

local function TraitConfig()
    if not C_Traits or not C_Traits.GetNodeInfo then return nil end
    local function Holds(cfg)
        if type(cfg) ~= "number" or cfg <= 0 or not C_Traits.GetConfigInfo then return false end
        local ok, info = pcall(C_Traits.GetConfigInfo, cfg)
        if not ok or type(info) ~= "table" then return false end
        for _, tree in ipairs(info.treeIDs or {}) do
            if tree == 1116 then return true end
        end
        return false
    end
    if C_ClassTalents and C_ClassTalents.GetActiveConfigID then
        local ok, cfg = pcall(C_ClassTalents.GetActiveConfigID)
        if ok and Holds(cfg) then return cfg end
    end
    if C_Traits.GetConfigIDByTreeID then
        local ok, cfg = pcall(C_Traits.GetConfigIDByTreeID, 1116)
        if ok and Holds(cfg) then return cfg end
    end
end

local function Ranks()
    if GetTime() - rankCache.at < 2 then return rankCache end
    rankCache = { at = GetTime() }
    local cfg = TraitConfig()
    for key, nodeID in pairs(NODES) do
        local rank
        if cfg then
            local ok, node = pcall(C_Traits.GetNodeInfo, cfg, nodeID)
            if ok and type(node) == "table" then
                local value = node.activeRank or node.ranksPurchased or node.currentRank
                if Plain(value) and type(value) == "number" then rank = value end
            end
        end
        rankCache[key] = rank
    end
    rankCache.read = cfg ~= nil
    if not rankCache.wrack then
        -- No tree: Wrack is a spell you learn from the talent.
        local known = WarlockHudSpellbook and WarlockHudSpellbook.KnownSpellID
            and WarlockHudSpellbook.KnownSpellID(WRACK_SPELL)
        if known then rankCache.wrack = 1 end
    end
    return rankCache
end

function T.ResetTalents() rankCache.at = -10 end

-- The tap rule your build calls for:
--   "wrack"  Wrack build: tap under ~40% mana, never while channeling Wrack
--   "gaps"   Shadow Mastery & Ruin: no line; tap while moving or in a
--            1.5 s gap before a refresh
--   "fixed"  your own line from the TapWise page
-- plus a label for settings and tooltips.
T.WRACK_LINE = 40
function T.TapRule(p)
    p = p or Profile()
    if not p or not T.On("buildTaps", p) or p.advTapRule == "fixed" then
        return "fixed", "Your own line (TapWise page)"
    end
    local ranks = Ranks()
    if (ranks.wrack or 0) > 0 then
        return "wrack", "Wrack build: tap under " .. T.WRACK_LINE .. "% mana, not while channeling Wrack"
    end
    if (ranks.shadowMastery or 0) > 0 and (ranks.ruin or 0) > 0 then
        return "gaps", "Shadow Mastery & Ruin: tap while moving or in a 1.5 s gap"
    end
    return "fixed", ranks.read and "No build rule for your talents: your own line"
        or "Talents unreadable: your own line"
end

function T.ChannelingWrack()
    if not UnitChannelInfo then return false end
    local ok, name, _, _, _, _, _, _, spellID = pcall(UnitChannelInfo, "player")
    if not ok then return false end
    if Plain(spellID) and spellID == WRACK_SPELL then return true end
    return Plain(name) and name == "Wrack" or false
end

-- Seconds left in your Wrack channel, or nil when you are not channelling it.
function T.WrackLeft(now)
    if not T.ChannelingWrack() then return nil end
    local ok, _, _, _, _, endMS = pcall(UnitChannelInfo, "player")
    if not ok or not Plain(endMS) or type(endMS) ~= "number" then return nil end
    return endMS / 1000 - (now or GetTime())
end

---------------------------------------------------------------------------
-- DoT timers from your own casts
---------------------------------------------------------------------------
local timers = {} -- target key -> name -> { start, ends, dur }

local function TargetKey()
    local guid = Read(UnitGUID, "target")
    if type(guid) == "string" then return guid end
    return Read(UnitExists, "target") and "target" or nil
end

-- Mobs seen dead (GUID -> GetTime), so a DoT that ends because its mob
-- died never flashes or counts as dropped. Read from unit tokens only
-- (target, focus, mouseover, nameplateN units), never from frames.
local dead = {}
local function UnitDead(unit)
    if Read(UnitIsDead, unit) == true or Read(UnitIsDeadOrGhost, unit) == true then return true end
    return Read(UnitHealth, unit) == 0 and Read(UnitExists, unit) == true
end

local SCAN = { "target", "focus", "mouseover" }
for index = 1, 40 do SCAN[#SCAN + 1] = "nameplate" .. index end

local function ScanDeaths(now)
    if next(timers) == nil then return end
    for _, unit in ipairs(SCAN) do
        local guid = Read(UnitGUID, unit)
        if guid and timers[guid] and not dead[guid] and UnitDead(unit) then
            dead[guid] = now
            timers[guid] = nil
            local review = WarlockHudFightReview
            if review and review.NoteTiming then pcall(review.NoteTiming, "died", guid) end
        end
    end
end

function T.Died(guid) return guid and dead[guid] or nil end

local function Hostile()
    if Read(UnitCanAttack, "player", "target") ~= true or UnitDead("target") then return false end
    local guid = Read(UnitGUID, "target")
    return not (guid and dead[guid])
end

local function Notify(kind, data)
    local review = WarlockHudFightReview
    if review and review.NoteTiming then pcall(review.NoteTiming, kind, data) end
end

-- The tracked DoTs on your target, refresh-start order:
-- { name, ends, left, due } (due = seconds until the refresh cast must start).
function T.TargetDots(now)
    now = now or GetTime()
    local list = {}
    local key = TargetKey()
    local mine = key and timers[key]
    if not mine then return list end
    for name, entry in pairs(mine) do
        if entry.ends > now then
            list[#list + 1] = { name = name, ends = entry.ends, left = entry.ends - now,
                due = entry.ends - now - CastTime(name) }
        end
    end
    table.sort(list, function(a, b) return a.due < b.due end)
    return list
end

-- How many Life Taps fit before a DoT or your curse is due (capped at 3),
-- and that DoT. nil when no DoT is tracked on your target.
function T.TapsFit(now)
    local dots = T.TargetDots(now)
    local first = dots[1]
    if not first then return nil end
    local fit = math.floor(math.max(0, first.due) / GCD())
    return math.min(3, fit), first.name, first.ends
end

-- Seconds until the next refresh must start, and its DoT.
function T.NextRefresh(now)
    local first = T.TargetDots(now)[1]
    if not first then return nil end
    return first.due, first.name
end

-- True while a 1.5 s slot (one GCD, not a Shadow Bolt) is open before the
-- next refresh: the "gaps" tap rule taps here.
function T.GapOpen(now)
    local due = T.NextRefresh(now)
    if not due then return false end
    local gcd = GCD()
    local bolt = math.max(gcd, CastTime("Shadow Bolt"))
    return due >= gcd and due < bolt + 0.3
end

---------------------------------------------------------------------------
-- Refresh flash and EARLY tag on the Target DoTs row
---------------------------------------------------------------------------
local slots = {}      -- row key -> overlay frame
local slotByName = {} -- spell name -> row key
local FLASH = 0.6
local EARLY_SHOW = 2

local function Edge(parent, r, g, b, thick)
    local lines = {}
    for i = 1, 4 do
        local line = parent:CreateTexture(nil, "OVERLAY", nil, 3)
        line:SetColorTexture(r, g, b, 1)
        lines[i] = line
    end
    lines[1]:SetPoint("TOPLEFT", parent, "TOPLEFT", -thick, thick)
    lines[1]:SetPoint("TOPRIGHT", parent, "TOPRIGHT", thick, thick)
    lines[1]:SetHeight(thick)
    lines[2]:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", -thick, -thick)
    lines[2]:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", thick, -thick)
    lines[2]:SetHeight(thick)
    lines[3]:SetPoint("TOPLEFT", parent, "TOPLEFT", -thick, thick)
    lines[3]:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", -thick, -thick)
    lines[3]:SetWidth(thick)
    lines[4]:SetPoint("TOPRIGHT", parent, "TOPRIGHT", thick, thick)
    lines[4]:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", thick, -thick)
    lines[4]:SetWidth(thick)
    return lines
end
T.Edge = Edge

local function NewSlot()
    local slot = CreateFrame("Frame", nil, UIParent)
    slot.flash = CreateFrame("Frame", nil, slot)
    slot.flash:SetAllPoints(slot)
    local wash = slot.flash:CreateTexture(nil, "ARTWORK")
    wash:SetAllPoints(slot.flash)
    wash:SetColorTexture(0.2, 0.9, 0.35, 0.25)
    Edge(slot.flash, 0.3, 1, 0.42, 2)
    slot.flash.text = slot.flash:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    slot.flash.text:SetPoint("CENTER", slot.flash, "CENTER", 0, 0)
    slot.flash.text:SetText("GO")
    slot.flash.text:SetTextColor(0.75, 1, 0.78)
    slot.flash:Hide()
    slot.early = CreateFrame("Frame", nil, slot)
    slot.early:SetAllPoints(slot)
    local tag = slot.early:CreateTexture(nil, "ARTWORK")
    tag:SetColorTexture(0.75, 0.14, 0.14, 0.95)
    slot.early.label = slot.early:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    slot.early.label:SetText("EARLY")
    slot.early.label:SetPoint("BOTTOM", slot.early, "TOP", 0, 2)
    tag:SetPoint("TOPLEFT", slot.early.label, "TOPLEFT", -3, 2)
    tag:SetPoint("BOTTOMRIGHT", slot.early.label, "BOTTOMRIGHT", 3, -1)
    local under = slot.early:CreateTexture(nil, "OVERLAY")
    under:SetColorTexture(0.9, 0.25, 0.22, 1)
    under:SetPoint("TOPLEFT", slot.early, "BOTTOMLEFT", 0, -2)
    under:SetPoint("TOPRIGHT", slot.early, "BOTTOMRIGHT", 0, -2)
    under:SetHeight(2)
    slot.early:Hide()
    -- Amber outline: the DoT that a second Life Tap would let fall off.
    slot.amber = CreateFrame("Frame", nil, slot)
    slot.amber:SetAllPoints(slot)
    Edge(slot.amber, 1, 0.62, 0.15, 2)
    slot.amber:Hide()
    slot:Hide()
    return slot
end

-- Called while Target DoTs are built (Warlock_Hud.lua), once per DoT spell
-- with its slot's place in the row. The frame hangs off the row's anchor.
function T.AttachSlot(key, spellName, anchor, x, width, height)
    if not key or not anchor or not x then return end
    slotByName[spellName] = key
    local slot = slots[key] or NewSlot()
    slots[key] = slot
    height = height or width
    slot:SetParent(anchor)
    slot:SetFrameStrata(anchor:GetFrameStrata())
    slot:SetFrameLevel((tonumber(anchor:GetFrameLevel()) or 1) + 62)
    slot:ClearAllPoints()
    slot:SetPoint("CENTER", anchor, "CENTER", x, 0)
    slot:SetSize(width, height)
    slot:Show()
end

function T.ResetSlots()
    for _, slot in pairs(slots) do slot:Hide() end
    wipe(slotByName)
end

local function SlotFor(name)
    local key = slotByName[name]
    return key and slots[key]
end

local function Flash(name, now)
    local slot = SlotFor(name)
    if not slot then return end
    slot.flashUntil = now + FLASH
    slot.flash:Show()
end

local function TagEarly(name, now)
    local slot = SlotFor(name)
    if not slot then return end
    slot.earlyUntil = now + EARLY_SHOW
    slot.early:Show()
end

---------------------------------------------------------------------------
-- Gap filler chip and 5-second ring, beside the mana bar
---------------------------------------------------------------------------
local chip, ring
local lastSpend
local function ManaFrame()
    local mana = WarlockHudBars and WarlockHudBars.ManaFrame and WarlockHudBars.ManaFrame()
    if mana and mana.bar then return mana end
end

local function Texture(name, fallback)
    if C_Spell and C_Spell.GetSpellTexture then
        local value = Read(C_Spell.GetSpellTexture, name)
        if value then return value end
    end
    return fallback
end

local CHIP_COLORS = {
    tap = { 0.3, 0.95, 0.4 }, bolt = { 0.72, 0.5, 1 }, trance = { 0.82, 0.6, 1 },
    wait = { 0.75, 0.75, 0.75 }, wrack = { 0.65, 0.55, 1 }, ["break"] = { 1, 0.3, 0.25 },
}

-- What fits before the next refresh: text, kind, icon textures.
function T.FillerAdvice(now, state)
    state = state or {}
    local due = state.due
    if due == nil then due = T.NextRefresh(now) end
    if not due then return nil end
    local gcd, bolt = GCD(), math.max(GCD(), CastTime("Shadow Bolt"))
    local trance = state.trance
    if trance == nil and WarlockHudCastTicks and WarlockHudCastTicks.Nightfall then
        local ok, up = pcall(WarlockHudCastTicks.Nightfall)
        trance = ok and up or false
    end
    local wracking = state.wrack
    if wracking == nil then wracking = T.ChannelingWrack() end
    if due <= 0 then return nil end
    if wracking then
        -- A DoT that drops before Wrack ends: break the channel for it as it
        -- runs out (never let it drop to finish Wrack). Stopping Wrack keeps
        -- every DoT's own tick timing; it only costs bonus ticks.
        local name = state.name
        local left = state.wrackLeft
        if left == nil then left = T.WrackLeft(now) end
        if name and left and due < left and due <= 1 then
            return "Break Wrack: recast " .. name, "break", { Texture(name, 136197) }
        end
        return "Keep channeling Wrack", "wrack", { Texture("Wrack", 136197) }
    end
    if trance and due >= gcd then
        return "Instant Shadow Bolt beats a tap", "trance", { Texture("Shadow Bolt", 136197) }
    end
    if due < gcd then return "Wait for the flash", "wait", {} end
    if due >= bolt then
        return string.format("%.1f s fits: Shadow Bolt", bolt), "bolt", { Texture("Shadow Bolt", 136197) }
    end
    return string.format("%.1f s fits: Life Tap or Immolate", gcd), "tap",
        { Texture("Life Tap", 136126), Texture("Immolate", 135817) }
end

local CHIP_WINDOW = 4 -- show the chip when the next refresh is this close

local function NewChip()
    local f = CreateFrame("Frame", "WarlockHudGapChip", UIParent)
    f:SetSize(160, 18)
    f.back = f:CreateTexture(nil, "BACKGROUND")
    f.back:SetAllPoints(f)
    f.back:SetColorTexture(0.05, 0.05, 0.07, 0.85)
    f.edge = Edge(f, 0.3, 0.95, 0.4, 1)
    f.icons = {}
    for i = 1, 2 do
        local icon = f:CreateTexture(nil, "ARTWORK")
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        f.icons[i] = icon
    end
    f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.text:SetJustifyH("LEFT")
    f.due = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f:Hide()
    return f
end

function T.PaintChip(f, text, kind, icons, due, size)
    size = size or 16
    local c = CHIP_COLORS[kind] or CHIP_COLORS.wait
    for _, line in ipairs(f.edge) do line:SetColorTexture(c[1], c[2], c[3], 1) end
    local x = 3
    if due then
        f.due:SetText(string.format("%.1f", math.max(0, due)))
        f.due:ClearAllPoints()
        f.due:SetPoint("LEFT", f, "LEFT", x + 1, 0)
        f.due:SetTextColor(1, 0.82, 0.2)
        f.due:Show()
        x = x + 24
    else
        f.due:Hide()
    end
    for i, icon in ipairs(f.icons) do
        if icons and icons[i] then
            icon:SetTexture(icons[i])
            icon:SetSize(size - 4, size - 4)
            icon:ClearAllPoints()
            icon:SetPoint("LEFT", f, "LEFT", x, 0)
            icon:Show()
            x = x + size - 2
        else
            icon:Hide()
        end
    end
    f.text:SetText(text)
    f.text:SetTextColor(c[1], c[2], c[3])
    f.text:ClearAllPoints()
    f.text:SetPoint("LEFT", f, "LEFT", x + 2, 0)
    f:SetSize(x + 8 + f.text:GetStringWidth(), size)
end

local function NewRing()
    local f = CreateFrame("Frame", "WarlockHudRegenRing", UIParent)
    f:SetSize(16, 16)
    f.disc = f:CreateTexture(nil, "BACKGROUND")
    f.disc:SetAllPoints(f)
    f.disc:SetColorTexture(0.2, 0.5, 1, 1)
    local mask = f:CreateMaskTexture()
    mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE",
        "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(f)
    f.disc:AddMaskTexture(mask)
    f.cd = CreateFrame("Cooldown", nil, f, "CooldownFrameTemplate")
    f.cd:SetAllPoints(f)
    f.cd:SetDrawEdge(false)
    f.cd:SetDrawBling(false)
    f.cd:SetHideCountdownNumbers(true)
    if f.cd.SetSwipeTexture then
        f.cd:SetSwipeTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
    end
    f.cd:SetSwipeColor(0, 0, 0, 0.75)
    f.glow = f:CreateTexture(nil, "OVERLAY")
    f.glow:SetTexture("Interface\\AddOns\\Warlock_Hud\\Textures\\GlowRing")
    f.glow:SetBlendMode("ADD")
    f.glow:SetVertexColor(0.35, 0.65, 1, 0.9)
    f.glow:SetPoint("CENTER", f, "CENTER")
    f.text = f.cd:CreateFontString(nil, "OVERLAY")
    f.text:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 8, "OUTLINE")
    f.text:SetPoint("CENTER", f, "CENTER", 0, 0)
    f:Hide()
    return f
end

local REGEN_DELAY = 5
function T.LastSpend() return lastSpend end

---------------------------------------------------------------------------
-- Shadow Trance, for the review
---------------------------------------------------------------------------
local tranceUp, tranceUsed = false, false
local function WatchTrance(now)
    local up = false
    if WarlockHudCastTicks and WarlockHudCastTicks.Nightfall then
        local ok, value = pcall(WarlockHudCastTicks.Nightfall)
        up = ok and value and true or false
    end
    if up and not tranceUp then
        tranceUsed = false
        Notify("trance", "up")
    elseif not up and tranceUp and not tranceUsed then
        Notify("trance", "lost")
    end
    tranceUp = up
end

---------------------------------------------------------------------------
-- Casts
---------------------------------------------------------------------------
local gapSeen = {} -- "name:ends" already scored for the review

-- A cast starting (or an instant landing): was it inside a short gap
-- before a refresh, and did it fit?
local function ScoreGap(name, castSeconds, now)
    local due, dueName = T.NextRefresh(now)
    if not due or due <= 0 or due >= 3 then return end
    local key = TargetKey()
    local mine = key and timers[key]
    local entry = mine and dueName and mine[dueName]
    local id = dueName .. ":" .. (entry and string.format("%.1f", entry.ends) or "?")
    if gapSeen[id] then return end
    gapSeen[id] = true
    -- Recasting the due DoT itself is the refresh, not a filler.
    if name == dueName then return end
    local length = math.max(GCD(), castSeconds or 0)
    Notify("gap", { fit = length <= due + 0.25, gap = due, spell = name })
end

local castStarted -- the spell whose cast bar is up
-- Which mob a cast went to. A cast with a cast bar belongs to the target it
-- started on (switching target mid-cast doesn't move it); a cast sent to a
-- named unit that isn't your target (focus or mouseover macros) is skipped.
local castInfo = {} -- castGUID -> { key, name, sentTo }
local function CastKey(castGUID)
    local info = castGUID and castInfo[castGUID]
    if castGUID then castInfo[castGUID] = nil end
    local key, unitName = TargetKey(), Read(UnitName, "target")
    if info and info.key then key, unitName = info.key, info.name end
    if info and type(info.sentTo) == "string" and info.sentTo ~= "" and type(unitName) == "string"
        and info.sentTo ~= unitName and not unitName:find(info.sentTo, 1, true) then
        return nil
    end
    return key
end

local function OnSent(castGUID, sentTo)
    if castGUID == nil or not Plain(castGUID) then return end
    castInfo[castGUID] = { sentTo = Plain(sentTo) and sentTo or nil }
end

local function OnStart(spellID, castGUID)
    local name = SpellName(spellID)
    if castGUID ~= nil and Plain(castGUID) then
        local info = castInfo[castGUID] or {}
        info.key, info.name = TargetKey(), Read(UnitName, "target")
        castInfo[castGUID] = info
    end
    if not name then return end
    castStarted = name
    ScoreGap(name, CastTime(name), GetTime())
end

local function OnSucceeded(spellID, castGUID)
    local now = GetTime()
    local name = SpellName(spellID)
    local castKey = CastKey(castGUID ~= nil and Plain(castGUID) and castGUID or nil)
    if not name then return end
    if castStarted ~= name then ScoreGap(name, 0, now) end
    castStarted = nil
    if name == "Shadow Bolt" and tranceUp then
        tranceUsed = true
        Notify("trance", "used")
    end
    local cost = ManaCost(spellID)
    if cost and cost > 0 then
        lastSpend = now
        Notify("spend", now)
        if ring and ring.cd then ring.cd:SetCooldown(now, REGEN_DELAY) end
    end
    if name == "Life Tap" then
        local fit, due, dueEnds = T.TapsFit(now)
        Notify("tap", { fit = fit, due = due, dueEnds = dueEnds, key = TargetKey() })
        return
    end
    local early = T.EARLY[name]
    if not early then return end
    local key = castKey
    if not key then return end
    local mine = timers[key] or {}
    timers[key] = mine
    local old = mine[name]
    -- EARLY only for the same mob: a real GUID, not the "target" stand-in
    -- used when the game hides it (that could be a different mob).
    if old and key ~= "target" and old.ends - now > early then
        if T.On("flash") and Hostile() then TagEarly(name, now) end
        Notify("early", { name = name, left = old.ends - now })
    end
    local dur = Duration(name, spellID) or 15
    mine[name] = { start = now, ends = now + dur, dur = dur }
    local slot = SlotFor(name)
    if slot then slot.flashUntil = nil slot.flash:Hide() end
end

---------------------------------------------------------------------------
-- The driver
---------------------------------------------------------------------------
local function UpdateSlots(now, inCombat, p)
    local flashOn = T.On("flash", p)
    local key = TargetKey()
    local mine = key and timers[key]
    if flashOn and inCombat and mine and Hostile() then
        for name, entry in pairs(mine) do
            if not entry.flashed and now >= entry.ends + 0.25 and now - entry.ends < 1.2 then
                entry.flashed = true
                Flash(name, now)
            end
        end
    end
    -- Smart tap's amber DoT: the one a second tap would let fall off.
    local amberName
    if T.On("smartTap", p) and inCombat and Hostile() then
        local fit, name = T.TapsFit(now)
        if fit and fit <= 1 then amberName = name end
    end
    local alive = Hostile()
    for _, slot in pairs(slots) do
        if slot.flashUntil and (now > slot.flashUntil or not flashOn or not alive) then
            slot.flashUntil = nil
            slot.flash:Hide()
        end
        if slot.earlyUntil and (now > slot.earlyUntil or not flashOn) then
            slot.earlyUntil = nil
            slot.early:Hide()
        end
        slot.amber:Hide()
    end
    local amber = amberName and SlotFor(amberName)
    if amber then amber.amber:Show() end
end

local function UpdateChip(now, inCombat, p, mana)
    if not T.On("filler", p) or not inCombat or not mana or not mana:IsShown() or not Hostile() then
        if chip then chip:Hide() end
        return
    end
    local due, dueName = T.NextRefresh(now)
    if not due or due <= 0 or due > CHIP_WINDOW then
        if chip then chip:Hide() end
        return
    end
    local text, kind, icons = T.FillerAdvice(now, { due = due, name = dueName })
    if not text then
        if chip then chip:Hide() end
        return
    end
    chip = chip or NewChip()
    local size = math.max(16, math.min(22, (p.tapwiseIconSize or 22) - 4))
    chip:ClearAllPoints()
    chip:SetPoint("LEFT", mana, "RIGHT", 6 + (p.tapwiseIconSize or 22) + 8, 0)
    T.PaintChip(chip, text, kind, icons, due, size)
    chip:Show()
end

local function UpdateRing(now, inCombat, p, mana)
    if not T.On("fiveSecond", p) or not mana or not mana:IsShown() or not inCombat then
        if ring then ring:Hide() end
        return
    end
    ring = ring or NewRing()
    local size = math.max(12, math.min(28, (mana:GetHeight() or 9) + 8))
    ring:SetSize(size, size)
    ring.glow:SetSize(size * 1.6, size * 1.6)
    ring:ClearAllPoints()
    ring:SetPoint("RIGHT", mana, "LEFT", -4, 0)
    local left = lastSpend and (lastSpend + REGEN_DELAY - now) or 0
    if left > 0 then
        ring.text:SetText(string.format("%.1f", left))
        ring.disc:SetAlpha(0.55)
        ring.glow:Hide()
        if not ring.cd:IsShown() then ring.cd:SetCooldown(lastSpend, REGEN_DELAY) end
    else
        ring.text:SetText("")
        ring.disc:SetAlpha(0.9)
        ring.glow:Show()
    end
    ring:Show()
end

local function Prune(now)
    for key, mine in pairs(timers) do
        for name, entry in pairs(mine) do
            if entry.ends < now - 12 then mine[name] = nil end
        end
        if next(mine) == nil then timers[key] = nil end
    end
    ScanDeaths(now)
    for guid, at in pairs(dead) do
        if now - at > 120 then dead[guid] = nil end
    end
end

local elapsed = 0
local driver = CreateFrame("Frame")
driver:SetScript("OnUpdate", function(_, dt)
    elapsed = elapsed + dt
    if elapsed < 0.05 then return end
    elapsed = 0
    local p = Profile()
    if not p then return end
    local now = GetTime()
    local inCombat = Read(UnitAffectingCombat, "player") == true or InCombatLockdown()
    Prune(now)
    WatchTrance(now)
    local mana = ManaFrame()
    UpdateSlots(now, inCombat, p)
    UpdateChip(now, inCombat, p, mana)
    UpdateRing(now, inCombat, p, mana)
end)

local events = CreateFrame("Frame")
events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
events:RegisterUnitEvent("UNIT_SPELLCAST_START", "player")
events:RegisterUnitEvent("UNIT_SPELLCAST_SENT", "player")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("PLAYER_TARGET_CHANGED")
for _, event in ipairs({ "TRAIT_CONFIG_UPDATED", "CHARACTER_POINTS_CHANGED",
    "ACTIVE_TALENT_GROUP_CHANGED", "SPELLS_CHANGED" }) do
    pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function(_, event, ...)
    if event == "UNIT_SPELLCAST_SUCCEEDED" or event == "UNIT_SPELLCAST_START" then
        local _, castGUID, spellID = ...
        if not Plain(spellID) or type(spellID) ~= "number" then return end
        if event == "UNIT_SPELLCAST_START" then OnStart(spellID, castGUID) else OnSucceeded(spellID, castGUID) end
    elseif event == "UNIT_SPELLCAST_SENT" then
        local _, sentTo, castGUID = ...
        OnSent(castGUID, sentTo)
    elseif event == "PLAYER_TARGET_CHANGED" then
        -- Without a readable GUID, timers live under "target": they belong
        -- to the mob you had, not the next one.
        timers.target = nil
    elseif event == "PLAYER_REGEN_ENABLED" then
        wipe(gapSeen)
        wipe(castInfo)
    else
        T.ResetTalents()
    end
end)

-- /grim debug timing
function T.Debug()
    local p = Profile()
    local rule, label = T.TapRule(p)
    local ranks = Ranks()
    local lines = {
        "rule=" .. rule .. " (" .. label .. ")",
        "talents read=" .. tostring(ranks.read) .. " wrack=" .. tostring(ranks.wrack)
            .. " shadowMastery=" .. tostring(ranks.shadowMastery) .. " ruin=" .. tostring(ranks.ruin),
        string.format("gcd=%.2f bolt=%.2f immolate=%.2f", GCD(), CastTime("Shadow Bolt"), CastTime("Immolate")),
    }
    for _, dot in ipairs(T.TargetDots()) do
        lines[#lines + 1] = string.format("%s: %.1fs left, refresh in %.1fs", dot.name, dot.left, dot.due)
    end
    local fit, name = T.TapsFit()
    lines[#lines + 1] = "taps fit=" .. tostring(fit) .. " before " .. tostring(name)
    for _, feature in ipairs(T.FEATURES) do
        lines[#lines + 1] = feature.label .. ": " .. (T.On(feature.key, p) and "on" or "off")
    end
    return lines
end
