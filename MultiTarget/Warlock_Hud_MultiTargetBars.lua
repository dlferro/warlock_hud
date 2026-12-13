-- Multi-Target DoTs, Bars style: no window. Every enemy with one of your
-- DoTs on it gets a block on screen, as Warlock Kit's DoT bars do: a plate
-- with its name, health and Elite / Rare / Boss, and under it a bar for each
-- of your DoTs on it, draining as it runs (icon, name, time left, the DoT's
-- colour). Blocks stack down from where you put them (move mode, /grim move,
-- or Edit Mode) and close up as DoTs and mobs drop off, in a fight too.
--
-- How, without reading a single aura: each block is one of the game's
-- AuraContainers pointed at a nameplate (nameplate1-16), with a group per
-- DoT (your auras only) whose slots the game fills, drains and counts down
-- itself. Two spacer groups match any of your DoTs: one at the head for the
-- plate, one at the foot for the gap to the next mob. So a block has height
-- only while one of your DoTs is on that mob, the game sizes it, and each
-- block hangs from the foot of the one before it: nothing is moved by Lua.
-- The plate sits in a frame that clips to its block, so it goes with the
-- mob's last DoT. Enemy nameplates must be on; a mob shows once its
-- nameplate does.
--
-- Clicks: each block carries a secure button sized to it (it shrinks to
-- nothing with the block). Click targets, right-click focuses, Shift / Ctrl
-- click cast your spread DoTs on that mob, as the window's rows did.
--
-- Bane of Agony has its own bar, with marks where its three damage stages
-- change; Doom and Havoc share the other bane bar. "Soonest to run out
-- first" puts every DoT in one group the game sorts by time left, so those
-- bars share one colour. Bars are sized when built, so a change to them
-- rebuilds the stack out of combat.
WarlockHudMultiTargetBars = {}
local B = WarlockHudMultiTargetBars

local GAP = 3    -- between bars
local LAYOUT = "DisableUntrustedLayoutScriptsTemplate"
local WHITE = "Interface\\Buttons\\WHITE8X8"
local SPARK = "Interface\\CastingBar\\UI-CastingBar-Spark"
local AGONY = "Bane of Agony"
local SORTED_COLOR = { 0.62, 0.42, 0.95 }

local COLORS = {
    corruption = { 0.62, 0.36, 0.96 },
    agony = { 0.80, 0.86, 0.26 },
    bane = { 0.90, 0.38, 0.24 },
    curse = { 0.44, 0.56, 0.98 },
    drain = { 0.36, 0.76, 0.96 },
    immolate = { 1, 0.48, 0.16 },
    siphonlife = { 0.30, 0.86, 0.46 },
    demonicbrand = { 0.96, 0.32, 0.62 },
}

function B.On(p)
    return type(p) == "table" and p.multiDotStyle ~= "icons"
end

function B.BarHeight(p)
    return math.max(10, math.min(24, tonumber(p and p.multiDotBarHeight) or 14))
end

local function Soonest(p) return p and p.multiDotBarSort == "soonest" end

-- The bar groups, in row order: { key, color, ids, agony, stacks }.
local function Groups(p, positions, active, spells, slotKeys)
    local byKey = {}
    for _, spell in ipairs(spells) do
        local key = spell.group ~= 2 and slotKeys[spell.slot]
        if key and active[key] and WarlockHudSpecAuras.Tracked(p, spell.name) then
            local groupKey = (key == "bane" and spell.name == AGONY) and "agony" or key
            local group = byKey[groupKey]
            if not group then
                group = { key = groupKey, slot = key, ids = {}, color = COLORS[groupKey] or SORTED_COLOR,
                    agony = groupKey == "agony", stacks = spell.talentEffect and true or false }
                byKey[groupKey] = group
            end
            for _, id in ipairs(spell.ids) do group.ids[id] = true end
        end
    end
    local list = {}
    for _, group in pairs(byKey) do list[#list + 1] = group end
    table.sort(list, function(a, b)
        local pa, pb = positions[a.slot] or 99, positions[b.slot] or 99
        if pa ~= pb then return pa < pb end
        return a.key == "agony" -- Agony before the other banes
    end)
    return list
end

local function SlotFrame(kind, parent)
    local ok, frame = pcall(CreateFrame, kind, nil, parent, LAYOUT)
    if ok and frame then return frame end
    return CreateFrame(kind, nil, parent)
end

local function Font(text, size)
    text:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, "OUTLINE")
    text:SetShadowOffset(0, 0)
end

-- Build one bar in the game's slot (while the game sets the slot up).
local function Dress(slot, group, width, height, color)
    slot:SetSize(width, height)
    if slot.EnableMouse then slot:EnableMouse(false) end
    local icon = slot:CreateTexture(nil, "ARTWORK")
    icon:SetSize(height, height)
    icon:SetPoint("LEFT", slot, "LEFT", 0, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    local bar = SlotFrame("StatusBar", slot)
    bar:SetPoint("TOPLEFT", slot, "TOPLEFT", height + 2, 0)
    bar:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", 0, 0)
    bar:SetStatusBarTexture(WHITE)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(1)
    if bar.EnableMouse then bar:EnableMouse(false) end
    local fill = bar:GetStatusBarTexture()
    fill:SetColorTexture(1, 1, 1, 1)
    local r, g, b = color[1], color[2], color[3]
    local shaded = CreateColor and pcall(fill.SetGradient, fill, "HORIZONTAL",
        CreateColor(r * 0.5, g * 0.5, b * 0.5, 1), CreateColor(r, g, b, 1))
    if not shaded then fill:SetVertexColor(r, g, b, 1) end
    local back = bar:CreateTexture(nil, "BACKGROUND", nil, -7)
    back:SetAllPoints(bar)
    back:SetColorTexture(0.03, 0.025, 0.04, 0.9)
    local edge = bar:CreateTexture(nil, "BACKGROUND", nil, -8)
    edge:SetPoint("TOPLEFT", bar, "TOPLEFT", -1, 1)
    edge:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 1, -1)
    edge:SetColorTexture(r * 0.35, g * 0.35, b * 0.35, 1)
    local spark = bar:CreateTexture(nil, "OVERLAY")
    spark:SetTexture(SPARK)
    spark:SetBlendMode("ADD")
    spark:SetSize(8, height * 1.8)
    spark:SetPoint("CENTER", fill, "RIGHT", 0, 0)

    -- Bane of Agony hits harder in three stages: marks where they change.
    if group.agony then
        local barWidth = width - height - 2
        for i = 1, 2 do
            local mark = bar:CreateTexture(nil, "OVERLAY", nil, 2)
            mark:SetColorTexture(0, 0, 0, 0.8)
            mark:SetWidth(1)
            local x = math.floor(barWidth * i / 3 + 0.5)
            mark:SetPoint("TOP", bar, "TOPLEFT", x, 0)
            mark:SetPoint("BOTTOM", bar, "BOTTOMLEFT", x, 0)
        end
    end

    local top = SlotFrame("Frame", slot)
    top:SetAllPoints(slot)
    top:SetFrameLevel(bar:GetFrameLevel() + 2)
    if top.EnableMouse then top:EnableMouse(false) end
    local size = math.max(8, math.min(12, height - 3))
    local name = top:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    Font(name, size)
    name:SetTextColor(0.96, 0.94, 1)
    name:SetJustifyH("LEFT")
    if name.SetWordWrap then name:SetWordWrap(false) end
    name:SetPoint("LEFT", bar, "LEFT", 4, 0)
    name:SetPoint("RIGHT", bar, "RIGHT", -40, 0)
    name:SetHeight(height)
    local time = top:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    Font(time, size + 1)
    time:SetTextColor(1, 0.95, 0.82)
    time:SetJustifyH("RIGHT")
    time:SetPoint("RIGHT", bar, "RIGHT", -3, 0)
    time:SetSize(38, height)

    slot:SetIcon(icon)
    if slot.SetSpellName then slot:SetSpellName(name) end
    local direction = Enum and Enum.StatusBarTimerDirection
        and Enum.StatusBarTimerDirection.RemainingTime or 1
    slot:SetDurationBar(bar, { direction = direction, interpolation = 0 })
    if slot.SetDurationText then slot:SetDurationText(time, {}) end
    -- Demonic Brand: attacks left on it, as the game counts them.
    if group.stacks and slot.SetApplicationCount then
        local count = top:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        Font(count, math.max(8, height - 4))
        count:SetPoint("CENTER", icon, "CENTER", 0, 0)
        count:SetSize(height, height)
        if not pcall(slot.SetApplicationCount, slot, count, {}) then count:SetAlpha(0) end
    end
end


---------------------------------------------------------------------------
-- The stack
---------------------------------------------------------------------------
local PLATE_H = 22  -- a mob's plate over its bars
local MOB_GAP = 8   -- to the next mob
local SIDE = 4      -- room left and right of the plate for the target edge
local MOBS = 16     -- nameplate1-16

local holder, mover, poll
local blocks, byUnit = {}, {}
local builtSig, driverOn, pending, warned = nil, false, false, false
local Repoint, repointWarned, nameplateWarned
local lastError, lastGroups, clickWarning -- for /grimbars

local function Profile()
    return WarlockHudAPI and WarlockHudAPI.GetProfile and WarlockHudAPI.GetProfile() or nil
end
local function Plain(value)
    return value ~= nil and not (issecretvalue and issecretvalue(value))
end
local function Enabled(p)
    return p and B.On(p) and p.multiDotEnabled ~= false
        and WarlockHudAPI.IsAddonEnabled and WarlockHudAPI.IsAddonEnabled()
end

function B.Width(p)
    return math.max(140, math.min(400, tonumber(p and p.dotBarsWidth) or 220))
end

-- How far the DoT bars sit in from the left of the name strip.
function B.Indent(p)
    return math.max(0, math.min(40, tonumber(p and p.dotBarsIndent) or 12))
end

-- Positions in your Target DoTs order, and the slots that are tracked.
local function Positions(p)
    local order, seen = {}, {}
    if type(p.mainOrder) == "table" then
        for _, key in ipairs(p.mainOrder) do
            if not seen[key] then order[#order + 1], seen[key] = key, true end
        end
    end
    for _, key in ipairs(WarlockHudEffects.MainKeys) do
        if not seen[key] then order[#order + 1] = key end
    end
    local positions = {}
    for index, key in ipairs(order) do positions[key] = index end
    return positions
end
local function Active()
    local set = {}
    local ok, keys = pcall(WarlockHudAPI.GetMultiTargetEffectOrder)
    if ok and type(keys) == "table" then
        for _, key in ipairs(keys) do set[key] = true end
    end
    return set
end
local function CurrentGroups(p)
    return Groups(p, Positions(p), Active(), WarlockHudEffects.Spells, WarlockHudEffects.MainKeys)
end

-- What the built stack depends on; a change rebuilds it.
local function Signature(p, groups)
    local keys = {}
    for _, group in ipairs(groups) do keys[#keys + 1] = group.key end
    return table.concat({ B.Width(p), B.Indent(p), B.BarHeight(p), Soonest(p) and "soonest" or "order",
        p.multiDotClickable ~= false and "click" or "view", table.concat(keys, ",") }, ":")
end

---------------------------------------------------------------------------
-- Clicks: each mouse button casts a spell on that mob (its nameplate unit),
-- without changing your target, so DoTs can be kept up on adds. Shift-click
-- targets and Shift-right-click focuses. Set per button in the settings
-- (profile.dotBarsClick = { LeftButton = choice, ... }); unset buttons use
-- the defaults below. A choice is a spell name (its highest known rank is
-- cast), "target", "focus" or "none".
---------------------------------------------------------------------------
local BUTTONS = {
    { key = "LeftButton", n = 1, label = "Left-click" },
    { key = "RightButton", n = 2, label = "Right-click" },
    { key = "MiddleButton", n = 3, label = "Middle-click" },
}
B.ClickButtons = BUTTONS

-- The spells offered (lower ranks and old names are tried too).
local CHOICE_SPELLS = {
    ["Corruption"] = { "Corruption" },
    ["Bane of Agony"] = { "Bane of Agony", "Curse of Agony" },
    ["Bane of Doom"] = { "Bane of Doom", "Curse of Doom" },
    ["Immolate"] = { "Immolate" },
    ["Siphon Life"] = { "Siphon Life" },
    ["Curse of the Elements"] = { "Curse of the Elements" },
    ["Curse of Weakness"] = { "Curse of Weakness" },
    ["Curse of Recklessness"] = { "Curse of Recklessness" },
    ["Curse of Tongues"] = { "Curse of Tongues" },
    ["Curse of Exhaustion"] = { "Curse of Exhaustion" },
    ["Searing Pain"] = { "Searing Pain" },
    ["Shadow Bolt"] = { "Shadow Bolt" },
    ["Drain Soul"] = { "Drain Soul" },
    ["Death Coil"] = { "Death Coil" },
    ["Fear"] = { "Fear" },
}
B.ClickChoices = {
    { key = "default", label = "Default" },
    { key = "Corruption", label = "Corruption" },
    { key = "Bane of Agony", label = "Bane of Agony" },
    { key = "Bane of Doom", label = "Bane of Doom" },
    { key = "Immolate", label = "Immolate" },
    { key = "Siphon Life", label = "Siphon Life" },
    { key = "Curse of the Elements", label = "Curse of the Elements" },
    { key = "Curse of Weakness", label = "Curse of Weakness" },
    { key = "Curse of Recklessness", label = "Curse of Recklessness" },
    { key = "Curse of Tongues", label = "Curse of Tongues" },
    { key = "Curse of Exhaustion", label = "Curse of Exhaustion" },
    { key = "Searing Pain", label = "Searing Pain" },
    { key = "Shadow Bolt", label = "Shadow Bolt" },
    { key = "Drain Soul", label = "Drain Soul" },
    { key = "Death Coil", label = "Death Coil" },
    { key = "Fear", label = "Fear" },
    { key = "target", label = "Target it" },
    { key = "focus", label = "Focus it" },
    { key = "none", label = "Nothing" },
}

-- Defaults: your two main DoTs on left and right (Corruption, then
-- Immolate for Destruction or Bane of Agony otherwise), middle targets.
function B.DefaultClick(p, key)
    if key == "LeftButton" then return "Corruption" end
    if key == "RightButton" then
        local spec = WarlockHudSpecAuras and WarlockHudSpecAuras.ActiveSpec
            and WarlockHudSpecAuras.ActiveSpec(p)
        return spec == "destruction" and "Immolate" or "Bane of Agony"
    end
    return "target"
end

function B.ClickChoice(p, key)
    local set = p and type(p.dotBarsClick) == "table" and p.dotBarsClick[key]
    if type(set) == "string" and set ~= "default" then return set end
    return B.DefaultClick(p, key)
end

-- type, spell (or nil) and a label for a choice.
local function Resolve(choice)
    if choice == "target" then return "target", nil, "target" end
    if choice == "focus" then return "focus", nil, "focus" end
    local names = CHOICE_SPELLS[choice]
    if not names then return nil, nil, nil end
    local spell = WarlockHudAPI.HighestKnownSpell and WarlockHudAPI.HighestKnownSpell(names)
    if not spell then return nil, nil, nil end
    return "spell", spell, choice
end

local function UpdateClickSpells()
    if InCombatLockdown() then return end
    local p = Profile()
    if not p then return end
    local hints = {}
    for _, b in ipairs(BUTTONS) do
        local kind, spell, label = Resolve(B.ClickChoice(p, b.key))
        hints[#hints + 1] = { b.label, label }
        for _, block in ipairs(blocks) do
            local button = block.button
            if button then
                button:SetAttribute("type" .. b.n, kind)
                button:SetAttribute("spell" .. b.n, spell)
            end
        end
    end
    for _, block in ipairs(blocks) do
        local button = block.button
        if button then
            button:SetAttribute("shift-type1", "target")
            button:SetAttribute("shift-type2", "focus")
            button.hints = hints
        end
    end
end

local function ClickTooltip(button)
    if not GameTooltip then return end
    -- The button follows the game-laid-out bars, so the tooltip may not
    -- hang off it: hang it off the plain holder instead.
    local owner = holder or UIParent
    if not pcall(GameTooltip.SetOwner, GameTooltip, owner, "ANCHOR_NONE") then return end
    GameTooltip:ClearAllPoints()
    if not pcall(GameTooltip.SetPoint, GameTooltip, "TOPLEFT", owner, "TOPRIGHT", 8, 0) then
        GameTooltip:Hide()
        return
    end
    GameTooltip:SetText("Grimoire DoT Bars")
    for _, hint in ipairs(button.hints or {}) do
        if hint[2] then GameTooltip:AddLine(hint[1] .. ": " .. hint[2], 0.4, 1, 0.4) end
    end
    GameTooltip:AddLine("Shift-click: target   Shift-right-click: focus", 0.8, 0.8, 0.8)
    GameTooltip:Show()
end

---------------------------------------------------------------------------
-- Plates: name, health, class tag, target edge. Values the game hides are
-- passed straight to the font string and status bar, never read back.
---------------------------------------------------------------------------
local TAGS = { elite = "Elite", rareelite = "Rare Elite", rare = "Rare", worldboss = "Boss" }

-- The plate hangs off a frame the game sizes, and in combat the game can
-- refuse changes to it from addon code (e.g. on Tab targeting). Every
-- change is guarded, so a refusal just leaves the plate as it was.
local function UpdateTarget(block)
    local ok, isTarget = pcall(UnitIsUnit, block.unit, "target")
    if not ok then return end
    if Plain(isTarget) then
        pcall(block.edge.SetAlpha, block.edge, isTarget and 1 or 0)
    elseif block.edge.SetAlphaFromBoolean then
        pcall(block.edge.SetAlphaFromBoolean, block.edge, isTarget, 1, 0)
    end
end

local function UpdateHealth(block)
    local okMax, maximum = pcall(UnitHealthMax, block.unit)
    local okNow, current = pcall(UnitHealth, block.unit)
    if okMax and okNow and maximum ~= nil and current ~= nil then
        if not pcall(block.health.SetMinMaxValues, block.health, 0, maximum)
            or not pcall(block.health.SetValue, block.health, current) then
            pcall(block.health.SetMinMaxValues, block.health, 0, 1)
            pcall(block.health.SetValue, block.health, 0)
        end
    end
end

local function UpdatePlate(block)
    local ok, name = pcall(UnitName, block.unit)
    if not ok or not pcall(block.name.SetText, block.name, name) then pcall(block.name.SetText, block.name, "") end
    local okTag, class = pcall(UnitClassification, block.unit)
    pcall(block.tag.SetText, block.tag, okTag and Plain(class) and TAGS[class] or "")
    UpdateHealth(block)
    UpdateTarget(block)
end

local function MakePlate(parent, width)
    local plate = CreateFrame("Frame", nil, parent)
    plate:SetSize(width, PLATE_H)
    plate:EnableMouse(false)
    local edge = plate:CreateTexture(nil, "BACKGROUND", nil, -8)
    edge:SetPoint("TOPLEFT", plate, "TOPLEFT", -2, 2)
    edge:SetPoint("BOTTOMRIGHT", plate, "BOTTOMRIGHT", 2, -2)
    edge:SetColorTexture(1, 0.82, 0.25, 1)
    edge:SetAlpha(0)
    local back = plate:CreateTexture(nil, "BACKGROUND", nil, -7)
    back:SetAllPoints(plate)
    back:SetColorTexture(0.05, 0.04, 0.07, 0.9)
    -- Health fills the plate behind the words, a dark red.
    local health = CreateFrame("StatusBar", nil, plate)
    health:SetAllPoints(plate)
    health:SetStatusBarTexture(WHITE)
    health:SetStatusBarColor(0.55, 0.1, 0.13, 0.8)
    health:SetMinMaxValues(0, 1)
    health:SetValue(0)
    health:EnableMouse(false)
    local words = CreateFrame("Frame", nil, plate)
    words:SetAllPoints(plate)
    words:SetFrameLevel(health:GetFrameLevel() + 2)
    local name = words:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    Font(name, 11)
    name:SetTextColor(1, 0.96, 0.9)
    name:SetPoint("LEFT", plate, "LEFT", 5, 0)
    name:SetPoint("RIGHT", plate, "RIGHT", -64, 0)
    name:SetJustifyH("LEFT")
    if name.SetWordWrap then name:SetWordWrap(false) end
    local tag = words:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    Font(tag, 9)
    tag:SetPoint("RIGHT", plate, "RIGHT", -5, 0)
    tag:SetTextColor(1, 0.82, 0.3)
    return plate, edge, health, name, tag
end

---------------------------------------------------------------------------
-- Building
---------------------------------------------------------------------------
local function Spacer(slot)
    if slot.EnableMouse then pcall(slot.EnableMouse, slot, false) end
    pcall(slot.SetAlpha, slot, 0)
end

local function Retire()
    for _, block in ipairs(blocks) do
        pcall(block.c.SetUnit, block.c, "none")
        block.c:Hide()
        block.clip:Hide()
        if block.button then
            block.button:SetAttribute("unit", nil)
            block.button:Hide()
        end
    end
    blocks, byUnit = {}, {}
    builtSig = nil
end

local function Build(p, groups)
    Retire()
    if #groups == 0 then builtSig = Signature(p, groups) return end
    local width, height = B.Width(p), B.BarHeight(p)
    local indent = B.Indent(p)
    local barWidth = width - indent
    local all = {}
    for _, group in ipairs(groups) do
        for id in pairs(group.ids) do all[id] = true end
    end
    local clickable = p.multiDotClickable ~= false
    local soonest = Soonest(p)
    local previous
    for i = 1, MOBS do
        local unit = "nameplate" .. i
        -- The container is sized by the game: it needs the template that
        -- lets the game lay out a frame addon code can't read back.
        local made, c = pcall(CreateFrame, "AuraContainer", nil, holder,
            "CustomAuraContainerTemplate," .. LAYOUT)
        if not made or not c then
            c = CreateFrame("AuraContainer", nil, holder, "CustomAuraContainerTemplate")
        end
        assert(type(c.AddAuraGroup) == "function", "this client has no aura groups")
        c:EnableMouse(false)
        c:SetUnit("none")
        c:ClearAllPoints()
        if previous then
            c:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, 0)
        else
            c:SetPoint("TOPLEFT", holder, "TOPLEFT", SIDE + indent, 0)
        end
        c:SetFlowLayoutAnchorPoint("TOPLEFT")
        c:SetFlowLayoutGrowthDirection(1, -1)
        c:SetFlowLayoutAxis(1)
        local function Layout(index, elementHeight, spacing)
            return { layoutIndex = index, elementWidth = barWidth, elementHeight = elementHeight,
                elementSpacing = spacing or 0, lineSpacing = 0, groupSpacing = GAP }
        end
        c:AddAuraGroup("head", "HARMFUL|PLAYER", {
            maxFrameCount = 1, sortMethod = 5, sortDirection = 0,
            candidateFilters = { isFromPlayerOrPlayerPet = true, includeSpellIDs = all },
            layout = Layout(1, PLATE_H), initializeFrame = Spacer,
        })
        if soonest then
            local stacks = false
            for _, group in ipairs(groups) do if group.stacks then stacks = true end end
            local merged = { key = "dots", stacks = stacks }
            c:AddAuraGroup("dots", "HARMFUL|PLAYER", {
                maxFrameCount = #groups, sortMethod = 5, sortDirection = 0,
                candidateFilters = { isFromPlayerOrPlayerPet = true, includeSpellIDs = all },
                layout = Layout(2, height, GAP),
                initializeFrame = function(slot) Dress(slot, merged, barWidth, height, SORTED_COLOR) end,
            })
        else
            for index, group in ipairs(groups) do
                c:AddAuraGroup(group.key, "HARMFUL|PLAYER", {
                    maxFrameCount = 1, sortMethod = 5, sortDirection = 0,
                    candidateFilters = { isFromPlayerOrPlayerPet = true, includeSpellIDs = group.ids },
                    layout = Layout(1 + index, height),
                    initializeFrame = function(slot) Dress(slot, group, barWidth, height, group.color) end,
                })
            end
        end
        c:AddAuraGroup("foot", "HARMFUL|PLAYER", {
            maxFrameCount = 1, sortMethod = 5, sortDirection = 0,
            candidateFilters = { isFromPlayerOrPlayerPet = true, includeSpellIDs = all },
            layout = Layout(99, math.max(1, MOB_GAP - GAP)), initializeFrame = Spacer,
        })
        -- The plate, clipped to the block so it goes with the last DoT.
        -- (the same template: it hangs off a frame the game sizes)
        local clip = SlotFrame("Frame", holder)
        clip:EnableMouse(false)
        clip:SetClipsChildren(true)
        -- Flush with the block's top: a mob with no DoTs has a block 0 high,
        -- so its clip is 0 high too and nothing of the plate peeks out.
        clip:SetPoint("TOPLEFT", c, "TOPLEFT", -SIDE - indent, 0)
        -- Raised by the foot gap: an empty block may still be a few pixels
        -- tall, and this keeps its clip at nothing then. A block with DoTs is
        -- always taller than plate + gap, so the plate still shows whole.
        clip:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", SIDE, MOB_GAP)
        clip:SetFrameLevel(c:GetFrameLevel() + 1)
        local plate, edge, health, name, tag = MakePlate(clip, width)
        plate:SetPoint("TOPLEFT", clip, "TOPLEFT", SIDE, 0)
        local block = { unit = unit, c = c, clip = clip, plate = plate, edge = edge,
            health = health, name = name, tag = tag }
        -- The click button hangs off the game-sized container, so it needs
        -- the same no-layout-scripts template as the clip, or the game
        -- refuses the anchor (and that used to stop the whole stack being
        -- built). If it still refuses, the mob shows without clicks.
        local button
        if clickable then
            local made, b = pcall(CreateFrame, "Button", nil, holder,
                "SecureActionButtonTemplate," .. LAYOUT)
            if not made or not b then b = CreateFrame("Button", nil, holder, "SecureActionButtonTemplate") end
            local anchored = pcall(b.SetPoint, b, "TOPLEFT", c, "TOPLEFT", -indent, 0)
                and pcall(b.SetPoint, b, "BOTTOMRIGHT", c, "BOTTOMRIGHT", 0, 0)
            if anchored then
                button = b
            else
                pcall(b.ClearAllPoints, b)
                b:Hide()
                clickWarning = clickWarning or "clicking a mob's bars is off: the game won't let its button follow the bars"
            end
        end
        if button then
            button:SetFrameLevel(clip:GetFrameLevel() + 5)
            button:RegisterForClicks("AnyUp", "AnyDown")
            button:SetAttribute("unit", unit)
            button:SetScript("OnEnter", ClickTooltip)
            button:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
            local glow = button:CreateTexture(nil, "HIGHLIGHT")
            glow:SetAllPoints(button)
            glow:SetColorTexture(1, 1, 1, 0.06)
            block.button = button
        end
        c:SetUnit(unit)
        if c.UpdateAllAuras then pcall(c.UpdateAllAuras, c) end
        blocks[#blocks + 1] = block
        byUnit[unit] = block
        UpdatePlate(block)
        previous = c
    end
    UpdateClickSpells()
    builtSig = Signature(p, groups)
end

---------------------------------------------------------------------------
-- The holder, its handle and showing
---------------------------------------------------------------------------
local function Place()
    local p = Profile()
    holder:ClearAllPoints()
    if p and type(p.dotBarsX) == "number" and type(p.dotBarsY) == "number" then
        holder:SetPoint("CENTER", UIParent, "BOTTOMLEFT",
            p.dotBarsX * UIParent:GetWidth(), p.dotBarsY * UIParent:GetHeight())
    else
        holder:SetPoint("CENTER", UIParent, "BOTTOMLEFT",
            UIParent:GetWidth() / 2 + 320, UIParent:GetHeight() / 2 + 40)
    end
end

local function SavePosition()
    local x, y = holder:GetCenter()
    local p = Profile()
    if not (p and Plain(x) and Plain(y)) then return end
    p.dotBarsX, p.dotBarsY = x / UIParent:GetWidth(), y / UIParent:GetHeight()
end

local function MakeHolder()
    holder = CreateFrame("Frame", "WarlockHudDotBars", UIParent)
    holder:SetFrameStrata("MEDIUM")
    holder:SetMovable(true)
    holder:SetClampedToScreen(true)
    holder:SetSize(220, 80)
    Place()
    mover = CreateFrame("Button", nil, UIParent)
    mover:SetAllPoints(holder)
    mover:SetFrameStrata("DIALOG")
    mover:EnableMouse(true)
    mover:RegisterForDrag("LeftButton")
    local shade = mover:CreateTexture(nil, "BACKGROUND")
    shade:SetAllPoints(mover)
    shade:SetColorTexture(0, 0.65, 0.85, 0.25)
    local label = mover:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    label:SetPoint("BOTTOM", mover, "TOP", 0, 5)
    label:SetText("Grimoire DoT Bars")
    local hint = mover:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", mover, "TOPLEFT", 6, -6)
    hint:SetPoint("TOPRIGHT", mover, "TOPRIGHT", -6, -6)
    hint:SetJustifyH("LEFT")
    hint:SetText("Each dotted enemy's bars stack down from the top of this box.")
    mover:SetScript("OnDragStart", function()
        if not InCombatLockdown() and WarlockHudPlace then WarlockHudPlace.Begin(holder, "CENTER") end
    end)
    mover:SetScript("OnDragStop", function()
        if WarlockHudPlace then WarlockHudPlace.Stop() end
        holder:StopMovingOrSizing()
        SavePosition()
    end)
    mover:Hide()
    if WarlockHudPlace then WarlockHudPlace.Register("multitarget", mover, holder) end
    -- The handle shows in move mode and Edit Mode, out of combat.
    poll = CreateFrame("Frame")
    local wait = 0
    poll:SetScript("OnUpdate", function(_, elapsed)
        wait = wait + elapsed
        if wait < 0.25 then return end
        wait = 0
        if B.UpdatePreview then B.UpdatePreview() end
        if InCombatLockdown() then
            if mover:IsShown() then mover:Hide() end
            return
        end
        local editing = WarlockHudPlace and WarlockHudPlace.Editing()
        mover:SetShown(editing and Enabled(Profile()) and true or false)
        if pending then B.Refresh() end
    end)
end

local function ApplyShown(p)
    local want = Enabled(p) and true or false
    local wantDriver = want and p.multiDotHideOutOfCombat == true
    if wantDriver ~= driverOn and RegisterStateDriver then
        if wantDriver then
            driverOn = pcall(RegisterStateDriver, holder, "visibility", "[combat]show;hide")
        else
            pcall(UnregisterStateDriver, holder, "visibility")
            driverOn = false
        end
    end
    if not driverOn then holder:SetShown(want) end
end

function B.Refresh()
    if InCombatLockdown() then pending = true return false end
    local p = Profile()
    if not p then return false end
    if not holder then MakeHolder() end
    pending = false
    if not Enabled(p) then
        if #blocks > 0 then Retire() end
        ApplyShown(p)
        return true
    end
    if C_AddOns and not C_AddOns.IsAddOnLoaded("Blizzard_AuraContainer") then
        local ok, loaded = pcall(C_AddOns.LoadAddOn, "Blizzard_AuraContainer")
        if not ok or not loaded then pending = true return false end
    end
    local groups = CurrentGroups(p)
    lastGroups = #groups
    local width, height = B.Width(p), B.BarHeight(p)
    holder:SetSize(width + SIDE * 2, PLATE_H + 3 * (height + GAP) + MOB_GAP)
    if builtSig ~= Signature(p, groups) then
        local ok, err = pcall(Build, p, groups)
        lastError = (not ok) and tostring(err) or nil
        if not ok then
            Retire()
            builtSig = Signature(p, groups)
            if not warned then
                warned = true
                print("|cff9482c9Grimoire:|r DoT bars could not be built: " .. tostring(err))
            end
        end
    end
    UpdateClickSpells()
    for _, block in ipairs(blocks) do UpdatePlate(block) end
    ApplyShown(p)
    if B.UpdatePreview then B.UpdatePreview() end
    return true
end

function B.ResetPosition()
    local p = Profile()
    if p then p.dotBarsX, p.dotBarsY = nil, nil end
    if holder and not InCombatLockdown() then Place() end
end


---------------------------------------------------------------------------
-- Test mode: pretend enemies with names, health and draining DoT bars, laid
-- out like the real stack, so the bars can be seen and placed with no mobs.
-- Plain frames (no game auras, nothing clickable); shows while testing and
-- in move mode, never in combat.
---------------------------------------------------------------------------
local FAKE_MOBS = {
    { name = "Ravenous Ghoul", health = 0.86, tag = "", target = true, phase = 0.15 },
    { name = "Cultist Adept", health = 0.52, tag = "Elite", phase = 0.55 },
    { name = "Bone Archer", health = 0.21, tag = "", phase = 0.8 },
}
local FAKE_TIME = { corruption = 18, agony = 24, bane = 60, curse = 120, drain = 15,
    immolate = 15, siphonlife = 30, demonicbrand = 15 }
local FAKE_FALLBACK = {
    { key = "corruption", name = "Corruption", icon = "Interface\\Icons\\Spell_Shadow_AbominationExplosion" },
    { key = "agony", name = "Bane of Agony", icon = "Interface\\Icons\\Spell_Shadow_CurseOfSargeras", agony = true },
    { key = "immolate", name = "Immolate", icon = "Interface\\Icons\\Spell_Fire_Immolation" },
}
local preview, previewSig
B.testing = false

local function SpellLook(group)
    for id in pairs(group.ids or {}) do
        local icon, name
        if C_Spell and C_Spell.GetSpellTexture then
            local ok, value = pcall(C_Spell.GetSpellTexture, id)
            if ok then icon = value end
        end
        if C_Spell and C_Spell.GetSpellName then
            local ok, value = pcall(C_Spell.GetSpellName, id)
            if ok then name = value end
        elseif GetSpellInfo then
            name = GetSpellInfo(id)
        end
        if icon or name then return icon, name end
    end
end

local function FakeGroups(p)
    local list = {}
    for _, group in ipairs(CurrentGroups(p)) do
        local icon, name = SpellLook(group)
        list[#list + 1] = { key = group.key, color = group.color, agony = group.agony,
            icon = icon or "Interface\\Icons\\INV_Misc_QuestionMark", name = name or group.key }
    end
    if #list == 0 then
        for _, fake in ipairs(FAKE_FALLBACK) do
            list[#list + 1] = { key = fake.key, color = COLORS[fake.key], agony = fake.agony,
                icon = fake.icon, name = fake.name }
        end
    end
    return list
end

local function FakeBar(parent, group, width, height, color)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(width, height)
    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(height, height)
    icon:SetPoint("LEFT", row, "LEFT", 0, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:SetTexture(group.icon)
    local bar = CreateFrame("StatusBar", nil, row)
    bar:SetPoint("TOPLEFT", row, "TOPLEFT", height + 2, 0)
    bar:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
    bar:SetStatusBarTexture(WHITE)
    bar:SetMinMaxValues(0, 1)
    local fill = bar:GetStatusBarTexture()
    fill:SetColorTexture(1, 1, 1, 1)
    local r, g, b = color[1], color[2], color[3]
    local shaded = CreateColor and pcall(fill.SetGradient, fill, "HORIZONTAL",
        CreateColor(r * 0.5, g * 0.5, b * 0.5, 1), CreateColor(r, g, b, 1))
    if not shaded then fill:SetVertexColor(r, g, b, 1) end
    local back = bar:CreateTexture(nil, "BACKGROUND", nil, -7)
    back:SetAllPoints(bar)
    back:SetColorTexture(0.03, 0.025, 0.04, 0.9)
    local edge = bar:CreateTexture(nil, "BACKGROUND", nil, -8)
    edge:SetPoint("TOPLEFT", bar, "TOPLEFT", -1, 1)
    edge:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 1, -1)
    edge:SetColorTexture(r * 0.35, g * 0.35, b * 0.35, 1)
    local spark = bar:CreateTexture(nil, "OVERLAY")
    spark:SetTexture(SPARK)
    spark:SetBlendMode("ADD")
    spark:SetSize(8, height * 1.8)
    spark:SetPoint("CENTER", fill, "RIGHT", 0, 0)
    if group.agony then
        local barWidth = width - height - 2
        for i = 1, 2 do
            local mark = bar:CreateTexture(nil, "OVERLAY", nil, 2)
            mark:SetColorTexture(0, 0, 0, 0.8)
            mark:SetWidth(1)
            local x = math.floor(barWidth * i / 3 + 0.5)
            mark:SetPoint("TOP", bar, "TOPLEFT", x, 0)
            mark:SetPoint("BOTTOM", bar, "BOTTOMLEFT", x, 0)
        end
    end
    local top = CreateFrame("Frame", nil, row)
    top:SetAllPoints(row)
    top:SetFrameLevel(bar:GetFrameLevel() + 2)
    local size = math.max(8, math.min(12, height - 3))
    local name = top:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    Font(name, size)
    name:SetTextColor(0.96, 0.94, 1)
    name:SetJustifyH("LEFT")
    if name.SetWordWrap then name:SetWordWrap(false) end
    name:SetPoint("LEFT", bar, "LEFT", 4, 0)
    name:SetPoint("RIGHT", bar, "RIGHT", -40, 0)
    name:SetHeight(height)
    name:SetText(group.name)
    local time = top:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    Font(time, size + 1)
    time:SetTextColor(1, 0.95, 0.82)
    time:SetJustifyH("RIGHT")
    time:SetPoint("RIGHT", bar, "RIGHT", -3, 0)
    time:SetSize(38, height)
    row.bar, row.time, row.spark = bar, time, spark
    return row
end

local function BuildPreview(p)
    if preview then preview:Hide() preview:SetParent(nil) end
    local width, height = B.Width(p), B.BarHeight(p)
    local soonest = Soonest(p)
    local groups = FakeGroups(p)
    local indent = B.Indent(p)
    preview = CreateFrame("Frame", nil, UIParent)
    preview:SetFrameStrata("MEDIUM")
    preview:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
    preview:SetSize(width + SIDE * 2, 1)
    preview:EnableMouse(false)
    local mobs, y = {}, 0
    for m, fake in ipairs(FAKE_MOBS) do
        local block = CreateFrame("Frame", nil, preview)
        block:SetPoint("TOPLEFT", preview, "TOPLEFT", SIDE, -y)
        block:SetSize(width, PLATE_H)
        local plate, edge, health, name, tag = MakePlate(block, width)
        plate:SetPoint("TOPLEFT", block, "TOPLEFT", 0, 0)
        name:SetText(fake.name)
        tag:SetText(fake.tag)
        health:SetValue(fake.health)
        edge:SetAlpha(fake.target and 1 or 0)
        local rows = {}
        for index, group in ipairs(groups) do
            local row = FakeBar(block, group, width - indent, height, soonest and SORTED_COLOR or group.color)
            local length = FAKE_TIME[group.key] or 18
            -- spread the timers so bars sit at different points
            row.length = length
            row.offset = length * ((fake.phase + index * 0.29) % 1)
            rows[#rows + 1] = row
        end
        mobs[m] = { rows = rows, top = y }
        y = y + PLATE_H + #rows * (height + GAP) + MOB_GAP
    end
    preview:SetHeight(math.max(1, y))
    local start = GetTime()
    local function Place(mob, list)
        for i, row in ipairs(list) do
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", preview, "TOPLEFT", SIDE + indent, -(mob.top + PLATE_H + GAP + (i - 1) * (height + GAP)))
        end
    end
    local sorted = {}
    local wait = 0
    preview:SetScript("OnUpdate", function(_, elapsed)
        wait = wait + elapsed
        if wait < 0.05 then return end
        wait = 0
        local now = GetTime() - start
        for _, mob in ipairs(mobs) do
            for _, row in ipairs(mob.rows) do
                local left = row.length - ((now + row.offset) % row.length)
                row.left = left
                row.bar:SetValue(left / row.length)
                row.time:SetText(left >= 10 and string.format("%d", left) or string.format("%.1f", left))
            end
            if soonest then
                for i, row in ipairs(mob.rows) do sorted[i] = row end
                for i = #mob.rows + 1, #sorted do sorted[i] = nil end
                table.sort(sorted, function(a, b) return a.left < b.left end)
                Place(mob, sorted)
            end
        end
    end)
    for _, mob in ipairs(mobs) do Place(mob, mob.rows) end
    local keys = {}
    for _, group in ipairs(groups) do keys[#keys + 1] = group.key end
    previewSig = table.concat({ width, indent, height, soonest and "s" or "o", table.concat(keys, ",") }, ":")
end

-- Show or hide the pretend enemies (called often: cheap when nothing changed).
local function UpdatePreview()
    local p = Profile()
    local editing = WarlockHudPlace and WarlockHudPlace.Editing() and Enabled(p)
    local want = holder and p and B.On(p) and (B.testing or editing) and not InCombatLockdown()
    if not want then
        if preview then preview:Hide() end
        return
    end
    local groups = FakeGroups(p)
    local keys = {}
    for _, group in ipairs(groups) do keys[#keys + 1] = group.key end
    local sig = table.concat({ B.Width(p), B.Indent(p), B.BarHeight(p), Soonest(p) and "s" or "o", table.concat(keys, ",") }, ":")
    if not preview or sig ~= previewSig then BuildPreview(p) end
    preview:Show()
end

function B.SetTesting(on)
    if on and InCombatLockdown() then
        print("|cff9482c9Grimoire:|r DoT Bars test mode can't start in combat.")
        return
    end
    B.testing = on and true or false
    if not holder then B.Refresh() end
    local p = Profile()
    if B.testing and p and not B.On(p) then
        print("|cff9482c9Grimoire:|r DoT Bars test mode needs the Bars style (DoT Bars settings, Style).")
    end
    UpdatePreview()
end

B.UpdatePreview = UpdatePreview
function B.ToggleTesting() B.SetTesting(not B.testing) end

---------------------------------------------------------------------------
-- Nameplate tokens move between mobs: nameplate2 can be one mob now and
-- another a second later. A block's container doesn't notice by itself and
-- keeps showing nothing (or the old mob) for a token that changed hands, so
-- only the mob it saw first ever showed. When a token is handed out or taken
-- back, ask the game to redo that block's auras (allowed in combat, as the
-- window style does), and out of combat point it at the token afresh too.
---------------------------------------------------------------------------
Repoint = function(block)
    local c = block.c
    if not InCombatLockdown() then
        pcall(c.SetUnit, c, "none")
        pcall(c.SetUnit, c, block.unit)
    end
    if c.UpdateAllAuras and not pcall(c.UpdateAllAuras, c) and not repointWarned then
        repointWarned = true
        print("|cff9482c9Grimoire:|r DoT Bars could not refresh a mob's DoTs; report this with /grimbars.")
    end
end

-- Every block, e.g. after a reload with nameplates already up.
local function RepointAll()
    for _, block in ipairs(blocks) do Repoint(block) end
end

-- Mobs only show while their nameplate does: say so once if enemy
-- nameplates are off, the usual reason for a single (or no) mob.
local function CheckNameplates()
    if nameplateWarned or not (GetCVar and Enabled(Profile())) then return end
    local ok, value = pcall(GetCVar, "nameplateShowEnemies")
    if ok and value == "0" then
        nameplateWarned = true
        print("|cff9482c9Grimoire:|r DoT Bars shows a mob only while its nameplate is up. "
            .. "Enemy nameplates are off: press V (or Interface > Names > Enemy Units) to turn them on.")
    end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_TARGET_CHANGED")
events:RegisterEvent("NAME_PLATE_UNIT_ADDED")
events:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
events:RegisterEvent("UNIT_HEALTH")
events:RegisterEvent("UNIT_MAXHEALTH")
events:RegisterEvent("UNIT_NAME_UPDATE")
events:RegisterEvent("UNIT_CLASSIFICATION_CHANGED")
events:RegisterEvent("SPELLS_CHANGED")
events:SetScript("OnEvent", function(_, event, unit)
    if event == "PLAYER_REGEN_DISABLED" then
        if B.testing then B.testing = false end
        UpdatePreview()
        return
    end
    if event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_REGEN_ENABLED"
        or event == "SPELLS_CHANGED" then
        if event ~= "SPELLS_CHANGED" or not InCombatLockdown() then
            B.Refresh()
            if event == "PLAYER_ENTERING_WORLD" then RepointAll() CheckNameplates() end
        end
        return
    end
    if event == "PLAYER_TARGET_CHANGED" then
        for _, block in ipairs(blocks) do UpdateTarget(block) end
        return
    end
    local block = Plain(unit) and byUnit[unit]
    if not block then return end
    if event == "NAME_PLATE_UNIT_ADDED" or event == "NAME_PLATE_UNIT_REMOVED" then
        Repoint(block)
        UpdatePlate(block)
        return
    end
    if event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then
        UpdateHealth(block)
    else
        UpdatePlate(block)
    end
end)

---------------------------------------------------------------------------
-- /grimbars: what each block looks like to the game, for bug reports.
---------------------------------------------------------------------------
local function Show(value)
    if value == nil then return "nil" end
    if not Plain(value) then return "hidden" end
    if type(value) == "number" then return string.format("%.0f", value) end
    return tostring(value)
end

function B.Debug()
    local p = Profile()
    -- Nothing built: try once more now, so the report says why.
    if #blocks == 0 and not InCombatLockdown() and Enabled(p) then
        builtSig = nil
        B.Refresh()
    end
    local active = {}
    for key in pairs(Active()) do active[#active + 1] = key end
    table.sort(active)
    print("|cff9482c9Grimoire DoT Bars:|r build=" .. ((C_AddOns and C_AddOns.GetAddOnMetadata
        and C_AddOns.GetAddOnMetadata("Warlock_Hud", "Version")) or "?")
        .. " bar groups=" .. tostring(lastGroups) .. " DoTs on Target row=" .. (#active > 0 and table.concat(active, ",") or "none")
        .. " in combat=" .. tostring(InCombatLockdown() and true or false))
    if lastError then print("  build error: " .. lastError) end
    if clickWarning then print("  note: " .. clickWarning) end
    print("|cff9482c9Grimoire DoT Bars:|r style=" .. tostring(p and p.multiDotStyle or "bars")
        .. " on=" .. tostring(Enabled(p) and true or false)
        .. " built=" .. #blocks .. " holder=" .. tostring(holder and holder:IsShown()))
    local plates = 0
    for i = 1, MOBS do
        local okE, exists = pcall(UnitExists, "nameplate" .. i)
        if okE and Plain(exists) and exists then plates = plates + 1 end
    end
    local okC, enemies = pcall(GetCVar, "nameplateShowEnemies")
    print("  nameplates up=" .. plates .. " enemy nameplates=" .. (okC and tostring(enemies) or "?"))
    for _, block in ipairs(blocks) do
        local okE, exists = pcall(UnitExists, block.unit)
        if okE and exists then
            local okP, protected = pcall(block.c.IsProtected, block.c)
            local okN, name = pcall(UnitName, block.unit)
            local okT, top = pcall(block.c.GetTop, block.c)
            local okU, unitSet = pcall(function() return block.c.GetUnit and block.c:GetUnit() end)
            print(string.format("  %s (%s): block %sx%s top %s shown=%s unit=%s clip h%s protected=%s",
                block.unit, okN and Show(name) or "?", Show(block.c:GetWidth()), Show(block.c:GetHeight()),
                okT and Show(top) or "?", Show(block.c:IsVisible()), okU and Show(unitSet) or "?",
                Show(block.clip:GetHeight()), okP and Show(protected) or "?"))
        end
    end
end

SLASH_WARLOCKHUDDOTBARS1 = "/grimbars"
SlashCmdList.WARLOCKHUDDOTBARS = function(message)
    message = strtrim and strtrim(message or ""):lower() or ""
    if message == "test" then
        B.ToggleTesting()
        print("|cff9482c9Grimoire:|r DoT Bars test mode " .. (B.testing and "on" or "off") .. ".")
        return
    end
    B.Debug()
end
