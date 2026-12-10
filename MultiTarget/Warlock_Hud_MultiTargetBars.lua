-- Multi-Target DoTs, Bars style: under each enemy's name, health and threat,
-- one bar per DoT of yours on it, draining as it runs, with its icon, name
-- and time left. The rows stay the same rows (fixed unit tokens, clickable
-- through the secure layer), only taller.
--
-- Auras stay native: each row's AuraContainer gets one group per DoT slot,
-- and the game fills each group's bar, name, icon and countdown itself
-- (SetDurationBar / SetDurationText). Lua never reads the aura or its time.
-- The groups stack top down, so the DoTs that are on sit together at the top
-- of the row's bar area. Bane of Agony has its own group, with marks where
-- its three damage stages change; Doom and Havoc share the other bane group.
--
-- "Soonest to run out first" puts every DoT in one group that the game sorts
-- by when they end. It can't say which slot holds which DoT then, so those
-- bars share one colour (the icon and name still say which is which).
--
-- Slots are sized when the window is built, so a width or bar-height change
-- rebuilds the window (out of combat), like the other structural settings.
WarlockHudMultiTargetBars = {}
local B = WarlockHudMultiTargetBars

local HEAD = 42  -- the name, threat and health part of a row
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

-- Row height for the style (43 for icons, as before).
function B.RowHeight(p, dotSlots)
    if not B.On(p) then return 43 end
    local count = (dotSlots or 0) + 1 -- the banes can be two groups
    return HEAD + count * (B.BarHeight(p) + GAP) + 2
end

-- What the built window depends on; a change rebuilds it.
function B.Signature(p)
    if not B.On(p) then return "icons" end
    return table.concat({ "bars", B.BarHeight(p), Soonest(p) and "soonest" or "order",
        math.floor(tonumber(p.multiDotWidth) or 0) }, ":")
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

-- Move a row's name, threat, portrait and health into the head of a taller
-- row. Out of combat, while the window is built.
local function Head(row)
    row.portrait:ClearAllPoints()
    row.portrait:SetPoint("TOPLEFT", row.display, "TOPLEFT", 8, -7)
    row.healthBar:ClearAllPoints()
    row.healthBar:SetPoint("TOPLEFT", row.display, "TOPLEFT", 44, -30)
    row.healthBar:SetPoint("TOPRIGHT", row.display, "TOPRIGHT", 0, -30)
    row.healthText:ClearAllPoints()
    row.healthText:SetPoint("TOPRIGHT", row.display, "TOPRIGHT", -2, -15)
    row.target:ClearAllPoints()
    row.target:SetPoint("TOPLEFT", row.display, "TOPLEFT", 0, 0)
    row.target:SetPoint("BOTTOMLEFT", row.display, "BOTTOMLEFT", 0, 0)
end

-- Set up a row in the Bars style. Returns true when its bars are built;
-- false leaves the row for the icon slots (an old client without groups).
function B.Setup(row, p, positions, active, spells, slotKeys)
    Head(row)
    if row.source == "ghost" then return true end
    local container = row.auras
    if type(container.AddAuraGroup) ~= "function"
        or type(container.SetFlowLayoutAxis) ~= "function" then return false end
    local groups = Groups(p, positions, active, spells, slotKeys)
    if #groups == 0 then return true end
    local height = B.BarHeight(p)
    local width = math.max(80, row.display:GetWidth() - 46)
    local count = #groups
    container:ClearAllPoints()
    container:SetPoint("TOPLEFT", row.display, "TOPLEFT", 44, -HEAD)
    container:SetSize(width, count * (height + GAP))
    container:SetFlowLayoutAnchorPoint("TOPLEFT")
    container:SetFlowLayoutGrowthDirection(1, -1)
    container:SetFlowLayoutAxis(1)
    if container.EnableMouse then container:EnableMouse(false) end
    local layout = { elementWidth = width, elementHeight = height, elementSpacing = 0,
        lineSpacing = 0, groupSpacing = GAP }
    if Soonest(p) then
        local ids, stacks = {}, false
        for _, group in ipairs(groups) do
            for id in pairs(group.ids) do ids[id] = true end
            if group.stacks then stacks = true end
        end
        local merged = { key = "dots", stacks = stacks }
        layout.elementSpacing = GAP
        container:AddAuraGroup("dots", "HARMFUL|PLAYER", {
            maxFrameCount = #groups, sortMethod = 5, sortDirection = 0,
            candidateFilters = { isFromPlayerOrPlayerPet = true, includeSpellIDs = ids },
            layout = layout,
            initializeFrame = function(slot) Dress(slot, merged, width, height, SORTED_COLOR) end,
        })
    else
        for _, group in ipairs(groups) do
            container:AddAuraGroup(group.key, "HARMFUL|PLAYER", {
                maxFrameCount = 1, sortMethod = 5, sortDirection = 0,
                candidateFilters = { isFromPlayerOrPlayerPet = true, includeSpellIDs = group.ids },
                layout = layout,
                initializeFrame = function(slot) Dress(slot, group, width, height, group.color) end,
            })
        end
    end
    return true
end
