-- Utility bar: clickable warlock tools, either as an always-visible row or
-- (utilityBarStyle "orb", the default) as a ring that fans out around the
-- shard orb (Utility/Warlock_Hud_Launcher.lua). Buttons are round. Shards
-- trims one extra shard. Demon, Buffs and Stones are flyouts (a small gold
-- arrow): right-click opens a list of icons and names on the side away from
-- the orb, a click on a name casts it, Shift+click on a name makes it your
-- favorite (marked with a star) without casting, and
-- left-click casts the favorite straight away (secure snippets show the
-- list, so it works in combat). Pinned buttons sit in
-- a row under the orb and stay out while the ring is closed. Actions come
-- from the combined-bar code in Warlock_Hud.lua through WarlockHudAPI.
local api = WarlockHudAPI
WarlockHudUtilityBar = {}
local bar = WarlockHudUtilityBar

local SPACING = 2
local CROP = (1 - 1 / 1.3) / 2
local SHARD_ID = 6265
local DEMONS = { "Imp", "Voidwalker", "Succubus", "Incubus", "Felhunter", "Felguard" }
-- Each entry lists ranks or variants, best first; the first known one is used.
local BUFF_SPELLS = {
    { "Fel Armor" },
    { "Demon Armor", "Demon Skin" },
    { "Shadow Ward" },
    { "Unending Breath" },
    { "Detect Greater Invisibility", "Detect Invisibility", "Detect Lesser Invisibility" },
}

local anchor, mover, header, pinned
local buttons = {}
local MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local GOLD = { 1, 0.82, 0.2 }
local FEL = { 0.58, 0.51, 0.79 }
local RIM = { 0.17, 0.13, 0.2 }
-- Buttons that can be pinned under the orb, and their key bindings.
bar.PinnableKeys = { "demon", "buffs", "stones", "sacrifice", "summon" }
local BUTTON_NAMES = { demon = "WarlockHudToolDemon", buffs = "WarlockHudToolBuffs",
    stones = "WarlockHudToolStones", sacrifice = "WarlockHudToolSacrifice",
    summon = "WarlockHudToolSummon" }
local pendingRefresh = false
local currentMode
local DRAWER_KEYS = { "demon", "buffs", "stones" }

local function OrbMode()
    local p = api and api.GetProfile and api.GetProfile()
    local orb = WarlockHudLauncher and WarlockHudLauncher.Orb and WarlockHudLauncher.Orb()
    return p ~= nil and p.utilityBarStyle ~= "row" and orb ~= nil and orb:IsShown(), orb
end
bar.OrbMode = OrbMode

-- Ring style with the ring kept open: no toggling, closing or pinning.
local function AlwaysOpen()
    local p = api and api.GetProfile and api.GetProfile()
    return p ~= nil and p.orbRingAlwaysOpen ~= false
end
bar.AlwaysOpen = AlwaysOpen

local function Profile() return api and api.GetProfile and api.GetProfile() end

-- Summoning-circle art behind the ring: the outer polygon through the
-- buttons in shadow purple, and a fel star inside it (a pentagram with five
-- buttons). Plain lines on a frame under the orb; laid out out of combat.
local art, artLines = nil, {}
local function ArtLine(index)
    local line = artLines[index]
    if not line then
        line = art:CreateLine(nil, "BACKGROUND")
        artLines[index] = line
    end
    return line
end
-- Runes along the star's lines, like the rune band under the orb: small
-- glyphs of a few strokes, turned to follow their line, with a soft glow
-- that travels around the star. Textures only, so the glow runs in combat.
local RUNE_SHAPES = {
    { { 0, 0, 0 }, { 35, 2, 2 } },
    { { 0, 0, 0 }, { -35, -2, 2 }, { 35, 2, -1 } },
    { { 45, 0, 0 }, { -45, 0, 0 } },
    { { 0, 0, 0 }, { -35, -2, -1 } },
    { { 0, 0, 0 }, { 90, 0, 1 } },
}
local RUNE_GAP = 15
local runes, runeCount = {}, 0
local function PlaceRune(index, x, y, angle, s)
    local rune = runes[index]
    if not rune then
        rune = { strokes = {} }
        for strokeIndex, stroke in ipairs(RUNE_SHAPES[(index - 1) % #RUNE_SHAPES + 1]) do
            local texture = art:CreateTexture(nil, "BORDER")
            texture:SetColorTexture(0.72, 0.55, 1, 1)
            texture:SetSize(1, stroke[1] == 90 and 5 or (strokeIndex == 1 and 8 or 5))
            rune.strokes[strokeIndex] = { texture = texture, shape = stroke }
        end
        runes[index] = rune
    end
    -- The glyph stands across its line: stems at right angles to it.
    local turn = angle - math.pi / 2
    local cos, sin = math.cos(turn), math.sin(turn)
    for _, stroke in ipairs(rune.strokes) do
        local dx, dy = stroke.shape[2], stroke.shape[3]
        stroke.texture:SetRotation(turn + math.rad(stroke.shape[1]))
        stroke.texture:ClearAllPoints()
        stroke.texture:SetPoint("CENTER", art, "CENTER", x + dx * cos - dy * sin, y + dx * sin + dy * cos)
        stroke.texture:Show()
    end
    rune.s = s
end

-- A soft glow along the outer ring, in short pieces so the same sweep that
-- lights the runes travels around it. Under the ring's own line.
local halos, haloCount = {}, 0
local HALO_PIECES = 4
local function Halo(index)
    local halo = halos[index]
    if not halo then
        halo = { line = art:CreateLine(nil, "BACKGROUND", nil, -2) }
        halo.line:SetColorTexture(0.66, 0.46, 1, 1)
        halo.line:SetBlendMode("ADD")
        halo.line:SetThickness(8)
        halos[index] = halo
    end
    return halo
end

-- In the ring each button's rim is a purple glow (additive) that flares as
-- the sweep passes it; in a row it is the plain dark rim again.
local glowButtons = {}
local function RimGlow(button)
    button.rim:SetVertexColor(0.7, 0.45, 1, 1)
    button.rim:SetBlendMode("ADD")
    return button.rim
end
local function PlainRims()
    for _, button in ipairs(glowButtons) do
        button.rim:SetBlendMode("BLEND")
        button.rim:SetVertexColor(RIM[1], RIM[2], RIM[3], 1)
        button.rim:SetAlpha(1)
    end
    glowButtons = {}
end

local function Flare(s, phase, width)
    local distance = math.abs(s - phase)
    distance = math.min(distance, 1 - distance)
    return math.max(0, 1 - distance / width)
end

local function ShimmerRunes()
    local phase = (GetTime() / 6) % 1
    for index = 1, haloCount do
        local halo = halos[index]
        halo.line:SetAlpha(0.12 + 0.33 * Flare(halo.s, phase, 0.12))
    end
    for _, button in ipairs(glowButtons) do
        button.rim:SetAlpha(0.5 + 0.5 * Flare(button.ringS, phase, 0.1))
    end
    for index = 1, runeCount do
        local rune = runes[index]
        local distance = math.abs(rune.s - phase)
        distance = math.min(distance, 1 - distance)
        local alpha = 0.3 + 0.7 * math.max(0, 1 - distance / 0.07)
        for _, stroke in ipairs(rune.strokes) do stroke.texture:SetAlpha(alpha) end
    end
end

local function DrawArt(orb, positions, buttons)
    if not art then return end
    PlainRims()
    for index, button in ipairs(buttons or {}) do
        local glow = RimGlow(button)
        button.ringS = (index - 1) / math.max(1, #buttons)
        glow:SetAlpha(0.5)
        glowButtons[#glowButtons + 1] = button
    end
    for _, line in ipairs(artLines) do line:Hide() end
    for _, rune in ipairs(runes) do
        for _, stroke in ipairs(rune.strokes) do stroke.texture:Hide() end
    end
    for _, halo in ipairs(halos) do halo.line:Hide() end
    runeCount, haloCount = 0, 0
    local n = #positions
    if n < 3 or not art.CreateLine then art:Hide(); return end
    art:SetFrameLevel(math.max(0, orb:GetFrameLevel() - 1))
    local used = 0
    local function Draw(a, b, r, g, bl, alpha, thick)
        used = used + 1
        local line = ArtLine(used)
        line:SetColorTexture(r, g, bl, alpha)
        line:SetThickness(thick)
        line:SetStartPoint("CENTER", art, a[1], a[2])
        line:SetEndPoint("CENTER", art, b[1], b[2])
        line:Show()
    end
    for i = 1, n do
        local a, b = positions[i], positions[i % n + 1]
        Draw(a, b, 0.58, 0.42, 0.86, 0.45, 2)
        for k = 1, HALO_PIECES do
            local t0, t1 = (k - 1) / HALO_PIECES, k / HALO_PIECES
            haloCount = haloCount + 1
            local halo = Halo(haloCount)
            halo.line:SetStartPoint("CENTER", art, a[1] + (b[1] - a[1]) * t0, a[2] + (b[2] - a[2]) * t0)
            halo.line:SetEndPoint("CENTER", art, a[1] + (b[1] - a[1]) * t1, a[2] + (b[2] - a[2]) * t1)
            halo.s = ((i - 1) + (k - 0.5) / HALO_PIECES) / n
            halo.line:Show()
        end
    end
    if n >= 5 then
        -- The star: a faint fel line with runes along it, clear of the
        -- buttons at each end.
        local p = Profile()
        local clear = (tonumber(p and p.utilityBarSize) or 32) / 2 + 6
        for i = 1, n do
            local a, b = positions[i], positions[(i + 1) % n + 1]
            Draw(a, b, 0.52, 0.94, 0.34, 0.2, 1)
            local dx, dy = b[1] - a[1], b[2] - a[2]
            local length = math.sqrt(dx * dx + dy * dy)
            local room = length - 2 * clear
            if room > RUNE_GAP then
                local count = math.floor(room / RUNE_GAP)
                local step = room / count
                local angle = math.atan2(dy, dx)
                for k = 1, count do
                    local t = (clear + (k - 0.5) * step) / length
                    runeCount = runeCount + 1
                    PlaceRune(runeCount, a[1] + dx * t, a[2] + dy * t, angle, ((i - 1) + t) / n)
                end
            end
        end
    end
    art:SetScript("OnUpdate", (runeCount > 0 or haloCount > 0) and ShimmerRunes or nil)
    art:Show()
end

-- Button size from the Utility Bar page (16-64 px, default 32).
local function Size()
    local p = Profile()
    return p and tonumber(p.utilityBarSize) or 32
end

local function SpellAction(names)
    local name = api.HighestKnownSpell(names)
    return name and { type = "spell", spell = name, label = "Cast " .. name }
end

local function Texture(action, fallback)
    if action and action.itemID and C_Item and C_Item.GetItemIconByID then
        return C_Item.GetItemIconByID(action.itemID)
    end
    if action and action.spell and C_Spell and C_Spell.GetSpellTexture then
        return C_Spell.GetSpellTexture(action.spell) or fallback
    end
    return fallback
end

-- Item cooldowns (Soulstone, Healthstone) are readable, so the round
-- button shows them too; spells use the duration object below.
local function ItemCooldown(button, itemID)
    local getter = C_Container and C_Container.GetItemCooldown or GetItemCooldown
    if not getter then return false end
    local ok, start, duration = pcall(getter, itemID)
    if not ok or (issecretvalue and (issecretvalue(start) or issecretvalue(duration)))
        or type(start) ~= "number" or type(duration) ~= "number" then return false end
    if duration > 1.5 and start > 0 then
        button.cooldown:SetCooldown(start, duration)
    else
        button.cooldown:Clear()
    end
    return true
end

-- Secure attributes; call out of combat only.
local function Apply(button, action)
    button:SetAttribute("type", action and action.type or nil)
    button:SetAttribute("spell", action and action.spell or nil)
    button:SetAttribute("item", action and action.item or nil)
    button:SetAttribute("macrotext", action and action.macrotext or nil)
    button.action = action
    local texture = Texture(action, button.fallbackTexture)
    if texture then button.icon:SetTexture(texture) end
    button.icon:SetDesaturated(action == nil)
    bar.UpdateCooldown(button)
end

function bar.UpdateCooldown(button)
    local action = button.action
    if not button.cooldown then return end
    if action and action.itemID and not action.spell and ItemCooldown(button, action.itemID) then return end
    if not (action and action.spell and C_Spell and C_Spell.GetSpellCooldownDuration) then
        button.cooldown:Clear()
        return
    end
    local ok, duration = pcall(C_Spell.GetSpellCooldownDuration, action.spell, true)
    if ok and duration then
        pcall(button.cooldown.SetCooldownFromDurationObject, button.cooldown, duration)
    else
        button.cooldown:Clear()
    end
end

-- Where the bar sits decides where menus and tooltips go: menus open away
-- from the nearest top or bottom edge, and tooltips sit beside the bar (or
-- beside the open menu), on the side with more room, so neither covers the
-- bar.
local function BarInUpperHalf()
    local _, y = anchor and anchor:GetCenter()
    return y ~= nil and y > UIParent:GetHeight() / 2
end

-- In the ring each drawer slides out sideways, away from the orb; under
-- the orb (pinned row) it opens below, or above near the screen bottom.
local function Outward(owner)
    if owner.outward then return owner.outward end
    return BarInUpperHalf() and "DOWN" or "UP"
end

local function PlaceTooltip(owner, beside)
    GameTooltip:SetOwner(owner, "ANCHOR_NONE")
    GameTooltip:ClearAllPoints()
    local x = beside:GetCenter()
    local toLeft = x ~= nil and x > UIParent:GetWidth() * 0.6
    local vertical = BarInUpperHalf() and "TOP" or "BOTTOM"
    if toLeft then
        GameTooltip:SetPoint(vertical .. "RIGHT", beside, vertical .. "LEFT", -8, 0)
    else
        GameTooltip:SetPoint(vertical .. "LEFT", beside, vertical .. "RIGHT", 8, 0)
    end
end

local function ShowTooltip(button, title, besideFrame)
    PlaceTooltip(button, besideFrame or anchor or button)
    local action = button.action
    local shown = false
    if action and action.spell and GameTooltip.SetSpellByID and C_Spell
        and C_Spell.GetSpellIDForSpellIdentifier then
        local spellID = C_Spell.GetSpellIDForSpellIdentifier(action.spell)
        if spellID then shown = pcall(GameTooltip.SetSpellByID, GameTooltip, spellID) end
    elseif action and action.itemID and GameTooltip.SetItemByID then
        shown = pcall(GameTooltip.SetItemByID, GameTooltip, action.itemID)
    end
    if not shown then GameTooltip:SetText(title) end
    if button.popup and (button.popup.count or 0) > 0 then
        GameTooltip:AddDoubleLine("Click", action and action.label or "Nothing",
            0.4, 1, 0.4, 1, 1, 1)
        GameTooltip:AddDoubleLine("Right-click", "Open the list", 0.4, 1, 0.4, 1, 1, 1)
        GameTooltip:AddLine("Favorite: right-click to open the list, then Shift+click a name. It gets a gold star, and this button's click casts it from then on.",
            0.7, 0.7, 0.7, true)
    else
        GameTooltip:AddLine(action and ("Click: " .. action.label)
            or "Nothing to click: not learned or none in your bags.", 0.4, 1, 0.4, true)
        -- A name in a list that can be the button's favorite.
        if button.pick ~= nil then
            if button.star and button.star:IsShown() then
                GameTooltip:AddLine("Your favorite (gold star): the button's click casts this.", 1, 0.82, 0, true)
            else
                GameTooltip:AddDoubleLine("Shift+click", "Make this your favorite", 0.4, 1, 0.4, 1, 1, 1)
                GameTooltip:AddLine("It gets a gold star, and the button's click casts it from then on. Nothing is cast.",
                    0.7, 0.7, 0.7, true)
            end
        end
    end
    GameTooltip:Show()
end

local function Round(texture, owner)
    local mask = owner:CreateMaskTexture()
    mask:SetTexture(MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(texture)
    texture:AddMaskTexture(mask)
end

-- A round button: dark rim, round icon, round cooldown swipe with the
-- game's countdown numbers, and a soft highlight.
local function MakeIconButton(parent, secure, fallbackTexture, name)
    local button = CreateFrame("Button", name, parent,
        secure and "SecureActionButtonTemplate" or nil)
    button:SetSize(Size(), Size())
    -- Secure buttons filter down/up themselves; a plain button would fire twice.
    if secure then button:RegisterForClicks("AnyUp", "AnyDown")
    else button:RegisterForClicks("LeftButtonUp") end
    local rim = button:CreateTexture(nil, "BACKGROUND")
    rim:SetPoint("TOPLEFT", button, "TOPLEFT", -2, 2)
    rim:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 2, -2)
    rim:SetTexture(MASK)
    rim:SetVertexColor(RIM[1], RIM[2], RIM[3], 1)
    button.rim = rim
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints(button)
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    icon:SetTexture(fallbackTexture)
    Round(icon, button)
    button.icon = icon
    button.fallbackTexture = fallbackTexture
    -- Spell cooldown swipe, drawn natively from the game's duration object.
    local cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
    cooldown:SetAllPoints(button)
    cooldown:SetDrawBling(false)
    cooldown:SetDrawEdge(false)
    if cooldown.SetSwipeTexture then cooldown:SetSwipeTexture(MASK) end
    if cooldown.SetUseCircularEdge then cooldown:SetUseCircularEdge(true) end
    if cooldown.SetHideCountdownNumbers then cooldown:SetHideCountdownNumbers(false) end
    button.cooldown = cooldown
    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints(button)
    highlight:SetTexture(MASK)
    highlight:SetVertexColor(1, 1, 1, 0.2)
    return button
end

-- A popup of secure choice buttons above owner. entries(): list of
-- { action, title } for the choices that are available right now.
local popups = {}

local ROW_H, ROW_W, ROW_PAD = 28, 190, 4
local STAR = "Interface\\Common\\ReputationStar"

-- A list row: round icon, spell name, a star on your favorite. It carries
-- icon, rim and cooldown like MakeIconButton, so Apply and the cooldown
-- updates treat it the same.
local function MakeRow(parent)
    local row = CreateFrame("Button", nil, parent, "SecureActionButtonTemplate")
    row:RegisterForClicks("AnyUp", "AnyDown")
    row:SetSize(ROW_W, ROW_H)
    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints(row)
    highlight:SetColorTexture(FEL[1], FEL[2], FEL[3], 0.25)
    row.pickShade = row:CreateTexture(nil, "BACKGROUND", nil, 2)
    row.pickShade:SetAllPoints(row)
    row.pickShade:SetColorTexture(FEL[1], FEL[2], FEL[3], 0.18)
    local iconSize = ROW_H - 4
    local holder = CreateFrame("Frame", nil, row)
    holder:SetSize(iconSize, iconSize)
    holder:SetPoint("LEFT", row, "LEFT", 3, 0)
    local rim = row:CreateTexture(nil, "BORDER")
    rim:SetPoint("TOPLEFT", holder, "TOPLEFT", -2, 2)
    rim:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", 2, -2)
    rim:SetTexture(MASK)
    rim:SetVertexColor(RIM[1], RIM[2], RIM[3], 1)
    row.rim = rim
    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints(holder)
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    Round(icon, row)
    row.icon = icon
    local cooldown = CreateFrame("Cooldown", nil, holder, "CooldownFrameTemplate")
    cooldown:SetAllPoints(holder)
    cooldown:SetDrawBling(false)
    cooldown:SetDrawEdge(false)
    if cooldown.SetSwipeTexture then cooldown:SetSwipeTexture(MASK) end
    if cooldown.SetHideCountdownNumbers then cooldown:SetHideCountdownNumbers(false) end
    row.cooldown = cooldown
    row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.label:SetPoint("LEFT", holder, "RIGHT", 8, 0)
    row.label:SetPoint("RIGHT", row, "RIGHT", -22, 0)
    row.label:SetJustifyH("LEFT")
    row.label:SetWordWrap(false)
    row.star = row:CreateTexture(nil, "OVERLAY")
    row.star:SetSize(14, 14)
    row.star:SetPoint("RIGHT", row, "RIGHT", -5, 0)
    row.star:SetTexture(STAR)
    row.star:SetTexCoord(0, 0.5, 0, 0.5)
    row.star:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 1)
    return row
end

-- Small flyout arrow on the side the list opens to.
local ARROW_ROTATION = { UP = 0, LEFT = math.pi / 2, DOWN = math.pi, RIGHT = -math.pi / 2 }
local function MakeArrow(owner)
    local holder = CreateFrame("Frame", nil, owner)
    holder:SetAllPoints(owner)
    -- Behind the button, so the chevron peeks out from under its icon
    -- instead of drawing over it.
    local function Behind() holder:SetFrameLevel(math.max(0, owner:GetFrameLevel() - 1)) end
    Behind()
    local arrow = holder:CreateTexture(nil, "BACKGROUND")
    arrow:SetSize(12, 7)
    local ok = arrow.SetAtlas and pcall(arrow.SetAtlas, arrow, "UI-HUD-ActionBar-Flyout")
    if not ok or not arrow:GetAtlas() then
        arrow:SetTexture("Interface\\Buttons\\ActionBarFlyoutButton")
        arrow:SetTexCoord(0.625, 0.984375, 0.7421875, 0.828125)
    end
    -- Violet, like the menu chevrons in every Grimoire window.
    WarlockHudWindowChrome.Violet(arrow)
    holder.arrow = arrow
    function holder.Point(side)
        Behind()
        arrow:ClearAllPoints()
        if side == "RIGHT" then arrow:SetPoint("CENTER", owner, "RIGHT", 5, 0)
        elseif side == "LEFT" then arrow:SetPoint("CENTER", owner, "LEFT", -5, 0)
        elseif side == "DOWN" then arrow:SetPoint("CENTER", owner, "BOTTOM", 0, -5)
        else arrow:SetPoint("CENTER", owner, "TOP", 0, 5) end
        arrow:SetRotation(ARROW_ROTATION[side] or 0)
    end
    return holder
end

-- Out of combat: where the list sits for its owner's current place, on the
-- side away from the orb.
local function PlacePopup(popup, owner)
    popup:ClearAllPoints()
    local side = Outward(owner)
    if side == "DOWN" then popup:SetPoint("TOP", owner, "BOTTOM", 0, -8)
    elseif side == "LEFT" then popup:SetPoint("RIGHT", owner, "LEFT", -10, 0)
    elseif side == "RIGHT" then popup:SetPoint("LEFT", owner, "RIGHT", 10, 0)
    else popup:SetPoint("BOTTOM", owner, "TOP", 0, 8) end
    if owner.flyoutArrow then owner.flyoutArrow.Point(side) end
end

local function MakePopup(owner, entries, onPick, currentPick)
    -- Protected, so the owner's click snippet can show it in combat.
    local popup = CreateFrame("Frame", nil, owner, "SecureHandlerBaseTemplate")
    popup:SetPoint("LEFT", owner, "RIGHT", 10, 0)
    popup:SetFrameStrata("DIALOG")
    local edge = popup:CreateTexture(nil, "BACKGROUND")
    edge:SetAllPoints(popup)
    edge:SetColorTexture(FEL[1], FEL[2], FEL[3], 0.8)
    local background = popup:CreateTexture(nil, "BACKGROUND", nil, 1)
    background:SetPoint("TOPLEFT", popup, "TOPLEFT", 1, -1)
    background:SetPoint("BOTTOMRIGHT", popup, "BOTTOMRIGHT", -1, 1)
    background:SetColorTexture(0.05, 0.04, 0.06, 0.95)
    popup.choices = {}
    -- Your favorite (the button's plain click) wears a star and a gold rim.
    -- Only textures change, so this also works in combat.
    function popup.MarkPick()
        local picked = currentPick and currentPick()
        for _, choice in ipairs(popup.choices) do
            local isPick = picked ~= nil and choice.pick ~= nil and choice.pick == picked
            local c = isPick and GOLD or RIM
            choice.rim:SetVertexColor(c[1], c[2], c[3], 1)
            choice.star:SetShown(isPick)
            choice.pickShade:SetShown(isPick)
        end
    end
    function popup.Refresh()
        local list = entries()
        for index = #popup.choices + 1, #list do
            local choice = MakeRow(popup)
            choice:SetScript("OnEnter", function(self) ShowTooltip(self, self.title or "", popup) end)
            choice:SetScript("OnLeave", function() GameTooltip:Hide() end)
            -- Shift+click makes this name your favorite: the star moves now,
            -- and the button's click is updated now or after combat.
            choice:SetScript("PreClick", function(self)
                if not (IsShiftKeyDown() and self.pick ~= nil) then return end
                if onPick then onPick(self) end
                popup.MarkPick()
                bar.Refresh()
            end)
            choice:SetScript("PostClick", function(self)
                if IsShiftKeyDown() and self.pick ~= nil then return end
                if self.keepOpen then return end
                -- The secure wrap below closes the list (and the ring).
                bar.Refresh()
            end)
            -- Shift+click on a name that can be your favorite casts nothing
            -- and keeps the list open. Any other click casts, then closes
            -- the list, in combat too; also the ring when "Close after a
            -- cast" is on.
            SecureHandlerWrapScript(choice, "OnClick", header, [[
                if IsShiftKeyDown() and self:GetAttribute("whudcanpick") then return false end
                return nil, true
            ]], [[
                if down then return end
                if self:GetAttribute("whudkeepopen") then return end
                self:GetParent():Hide()
                local ring = owner:GetFrameRef("ring")
                if ring and owner:GetAttribute("closeaftercast") then ring:Hide()
                    local fix = owner:GetFrameRef("fixits")
                    if fix and owner:GetAttribute("fixitson") then fix:Show() end
                end
            ]])
            popup.choices[index] = choice
        end
        for index, choice in ipairs(popup.choices) do
            local entry = list[index]
            if entry then
                choice.title = entry.title
                choice.pick = entry.pick
                choice.keepOpen = entry.keepOpen
                choice:SetAttribute("whudkeepopen", entry.keepOpen and true or nil)
                choice:SetAttribute("whudcanpick", entry.pick ~= nil or nil)
                Apply(choice, entry.action)
                choice.label:SetText(entry.title)
                choice:ClearAllPoints()
                choice:SetPoint("TOPLEFT", popup, "TOPLEFT", ROW_PAD, -ROW_PAD - (index - 1) * ROW_H)
                choice:Show()
            else
                choice:Hide()
            end
        end
        popup.MarkPick()
        popup:SetSize(ROW_W + 2 * ROW_PAD, math.max(1, #list) * ROW_H + 2 * ROW_PAD)
        popup.count = #list
        PlacePopup(popup, owner)
    end
    -- Opens on right-click and stays until a pick, another click on its
    -- button, Esc or the ring closing.
    popup:Hide()
    popup.owner = owner
    popups[#popups + 1] = popup
    header:SetFrameRef("popup" .. #popups, popup)
    SecureHandlerSetFrameRef(owner, "popup", popup)
    -- Right-click opens or closes this list (and closes the others), in
    -- combat too; that click casts nothing. Left-click falls through and
    -- casts your favorite. With nothing to list, right-click casts too.
    SecureHandlerWrapScript(owner, "OnClick", header, [[
        if button ~= "RightButton" or not self:GetAttribute("whudhasdrawer") then return end
        if not down then
            local popup = self:GetFrameRef("popup")
            for index = 1, 3 do
                local other = owner:GetFrameRef("popup" .. index)
                if other and other ~= popup then other:Hide() end
            end
            if popup:IsShown() then popup:Hide() else popup:Show() end
        end
        return false
    ]])
    owner.flyoutArrow = MakeArrow(owner)
    owner.popup = popup
    return popup
end

-- A click anywhere else closes an open list. The lists are protected, so
-- this works out of combat only; in combat a list closes when you pick a
-- name or right-click its button again.
local outside = CreateFrame("Frame")
outside:RegisterEvent("GLOBAL_MOUSE_DOWN")
outside:SetScript("OnEvent", function()
    if InCombatLockdown() then return end
    for _, popup in ipairs(popups) do
        if popup:IsShown() and not popup:IsMouseOver()
            and not (popup.owner and popup.owner:IsMouseOver()) then
            popup:Hide()
        end
    end
end)

local function DemonEntries()
    local list = {}
    -- Fel Domination first, when talented; the popup stays open after it so
    -- the next click can pick the demon to summon quickly.
    local felDomination = SpellAction({ "Fel Domination" })
    if felDomination then
        list[1] = { action = felDomination, title = "Fel Domination", keepOpen = true }
    end
    local known = {}
    for _, name in ipairs(DEMONS) do
        if api.HighestKnownSpell({ "Summon " .. name }) then known[#known + 1] = name end
    end
    for _, name in ipairs(WarlockHudFilterSayaad(known, Profile())) do
        local action = SpellAction({ "Summon " .. name })
        if action then
            list[#list + 1] = { action = action, title = "Summon " .. name, pick = name }
        end
    end
    -- Temporary guardians: Infernal (Inferno, aimed at the ground) and
    -- Doomguard (Ritual of Doom, needs party members to help). Never the
    -- remembered pick, so a plain click keeps summoning your main demon.
    for _, guardian in ipairs({ { "Inferno", "Summon Infernal (Inferno)" },
        { "Ritual of Doom", "Summon Doomguard (Ritual of Doom)" } }) do
        local action = SpellAction({ guardian[1] })
        if action then list[#list + 1] = { action = action, title = guardian[2] } end
    end
    -- Eye of Kilrogg (scouting): listed last, never the favorite.
    local eye = SpellAction({ "Eye of Kilrogg" })
    if eye then list[#list + 1] = { action = eye, title = "Eye of Kilrogg" } end
    return list
end

local function BuffEntries()
    local list = {}
    for index, names in ipairs(BUFF_SPELLS) do
        local action = SpellAction(names)
        if action then list[#list + 1] = { action = action, title = action.spell, pick = index } end
    end
    return list
end

local function StoneEntries()
    local list = {}
    for _, entry in ipairs({
        { "healthstone", "Healthstone" }, { "soulstone", "Soulstone" },
        { "wizardoil", "Weapon Stone" }, { "weaponoil", "Wizard Oil" },
    }) do
        local action = api.MissingBarAction(entry[1])
        if action then list[#list + 1] = { action = action, title = entry[2], pick = entry[1] } end
    end
    return list
end

local SavePosition, PlaceAnchor

local function UpdateShardCount()
    local button = buttons.shards
    if not button then return end
    local count = api.GetSoulShardCount and api.GetSoulShardCount()
    WarlockHudShards.StyleCount(button.count, button, Profile())
    button.count:SetText(WarlockHudShards.CountText(count, Profile()))
    -- Same red/yellow warning as the old standalone shard icon.
    local state = count and WarlockHudShards.WarningState(count, Profile()) or "NORMAL"
    button.icon:SetVertexColor(1, state == "LOW" and 0.25 or state == "HIGH" and 0.85 or 1,
        state == "LOW" and 0.25 or state == "HIGH" and 0.1 or 1)
    button.count:SetTextColor(1, state == "LOW" and 0.3 or state == "HIGH" and 0.85 or 1,
        state == "LOW" and 0.3 or state == "HIGH" and 0.1 or 1)
end


-- Ritual of Summoning pulses, with a count, while someone waits for a summon.
function bar.UpdateSummonGlow()
    local button = buttons.summon
    if not button then return end
    local p = Profile()
    local queue = WarlockHudGetSummonQueue and WarlockHudGetSummonQueue() or {}
    local waiting = p and p.summonGlow ~= false and p.summonQueueEnabled ~= false and #queue or 0
    if waiting > 0 then
        button.waitText:SetText(waiting)
        button.waitGlow:Show()
        if not button.waitPulse:IsPlaying() then button.waitPulse:Play() end
    else
        button.waitText:SetText("")
        button.waitPulse:Stop()
        button.waitGlow:Hide()
    end
end

-- The ring's open/closed state is the anchor's; the orb toggles it.
function bar.Anchor() return anchor end
function bar.Header() return header end
function bar.Popups() return popups end
function bar.Pinned() return pinned end

function bar.Refresh()
    if not anchor then return end
    UpdateShardCount()
    bar.UpdateSummonGlow()
    if InCombatLockdown() then
        pendingRefresh = true
        return
    end
    pendingRefresh = false
    local p = Profile()
    local orbMode, orb = OrbMode()
    local shown = p and p.utilityBarEnabled ~= false
        and (not api.IsAddonEnabled or api.IsAddonEnabled())
    local alwaysOpen = orbMode and AlwaysOpen()
    header:SetAttribute("closeaftercast", orbMode and not alwaysOpen and p and p.orbCloseAfterCast == true or nil)
    local mode = shown and (orbMode and (alwaysOpen and "orbopen" or "orb") or "row") or "off"
    if mode ~= currentMode then
        -- Entering orb mode opens the ring as it was last left (closed if
        -- it was never opened); the row is always shown. "switching" keeps
        -- this from counting as the player closing the ring.
        local reopen = mode == "orb" and WarlockHudLauncher and WarlockHudLauncher.WantRingOpen
            and WarlockHudLauncher.WantRingOpen()
        bar.switching = true
        anchor:SetShown(mode == "row" or mode == "orbopen" or reopen == true)
        for _, popup in ipairs(popups) do popup:Hide() end
        bar.switching = false
        currentMode = mode
        if mode ~= "orb" then pinned:Hide() end
        if mode == "orbopen" then
            for _, popup in ipairs(popups) do popup:Hide() end
        end
        if WarlockHudLauncher and WarlockHudLauncher.RingChanged then WarlockHudLauncher.RingChanged() end
    end
    if not shown then return end
    -- Main actions: the remembered drawer pick, or the default.
    Apply(buttons.demon, api.MissingBarAction("demon"))
    local buff = p.utilityBarBuff and BUFF_SPELLS[p.utilityBarBuff]
    Apply(buttons.buffs, buff and SpellAction(buff) or SpellAction({ "Fel Armor", "Demon Armor", "Demon Skin" }))
    Apply(buttons.stones, p.utilityBarStone and api.MissingBarAction(p.utilityBarStone)
        or api.MissingBarAction("healthstone"))
    Apply(buttons.sacrifice, SpellAction({ "Demonic Sacrifice" }))
    local summon = SpellAction({ "Ritual of Summoning" })
    if summon then summon.label = "Cast Ritual of Summoning on your target" end
    Apply(buttons.summon, summon)
    -- Saved order; a tile's checkmark on the Utility Bar page hides it. In
    -- the ring the orb itself is the shard counter and the windows menu.
    local list, pins = {}, {}
    local pinnedKeys = type(p.utilityPinned) == "table" and p.utilityPinned or {}
    for _, orderKey in ipairs(p.utilityBarOrder or { "ubshards", "ubdemon", "ubbuffs", "ubstones", "ubsacrifice", "ubsummon", "ubwindows" }) do
        local key = orderKey:sub(3)
        local button = buttons[key]
        if button then
            -- Demonic Sacrifice shows only when talented.
            local on = p.enabled[orderKey] ~= false
                and (orderKey ~= "ubsacrifice" or SpellAction({ "Demonic Sacrifice" }) ~= nil)
                and (orderKey ~= "ubsummon" or SpellAction({ "Ritual of Summoning" }) ~= nil)
                and not (orbMode and (key == "shards" or key == "windows"))
            button:SetShown(on)
            local isPinned = orbMode and not alwaysOpen and pinnedKeys[key] == true
            -- Pinned buttons live in the row under the orb, which stays out
            -- when the ring closes; the rest belong to the ring.
            local parent = isPinned and pinned or anchor
            if button:GetParent() ~= parent then button:SetParent(parent) end
            if on then
                if isPinned then pins[#pins + 1] = button else list[#list + 1] = button end
            end
        end
    end
    local size = Size()
    anchor:ClearAllPoints()
    if orbMode then
        -- A compact circle around the orb, starting at the top and going
        -- clockwise; it widens only when the buttons would touch.
        local orbSize = orb:GetWidth()
        -- A clear gap between the orb and the buttons (Warlock Kit style).
        local radius = math.max(orbSize / 2 + size / 2 + 14,
            #list * (size + 5) / (2 * math.pi))
        bar.ringReach = radius + size / 2
        local span = 2 * radius + size + 4
        anchor:SetSize(span, span)
        anchor:SetPoint("CENTER", orb, "CENTER", 0, 0)
        local positions = {}
        for index, button in ipairs(list) do
            local angle = math.pi / 2 - (index - 1) * 2 * math.pi / math.max(1, #list)
            local dx, dy = math.cos(angle) * radius, math.sin(angle) * radius
            positions[index] = { dx, dy }
            button:SetSize(size, size)
            button:ClearAllPoints()
            button:SetPoint("CENTER", anchor, "CENTER", dx, dy)
            button.outward = dx >= -0.5 and "RIGHT" or "LEFT"
        end
        DrawArt(orb, positions, list)
        -- Pinned row: under the orb (above it near the screen bottom), with
        -- a thin divider line.
        local _, orbY = orb:GetCenter()
        local below = not orbY or orbY > UIParent:GetHeight() * 0.3
        local rowW = math.max(1, #pins * (size + 6) - 6)
        pinned:ClearAllPoints()
        pinned:SetSize(math.max(rowW, size * 3), size + 10)
        if below then pinned:SetPoint("TOP", orb, "BOTTOM", 0, -(radius - orbSize / 2 + size / 2 + 2))
        else pinned:SetPoint("BOTTOM", orb, "TOP", 0, radius - orbSize / 2 + size / 2 + 2) end
        pinned.line:ClearAllPoints()
        pinned.line:SetPoint(below and "TOP" or "BOTTOM", pinned, below and "TOP" or "BOTTOM", 0, 0)
        pinned.line:SetSize(math.max(rowW + 30, size * 3), 2)
        for index, button in ipairs(pins) do
            button:SetSize(size, size)
            button:ClearAllPoints()
            button:SetPoint(below and "TOPLEFT" or "BOTTOMLEFT", pinned, below and "TOP" or "BOTTOM",
                -rowW / 2 + (index - 1) * (size + 6), below and -8 or 8)
            button.outward = below and "DOWN" or "UP"
        end
        pinned:SetShown(#pins > 0)
        pinned.count = #pins
        -- Fix-it pop-outs move past the pinned row.
        if WarlockHudFixitsChanged then WarlockHudFixitsChanged() end
    else
        pinned:Hide()
        pinned.count = 0
        if art then art:Hide() end
        -- A row has no ring, so no rim glows.
        PlainRims()
        PlaceAnchor()
        for index, button in ipairs(list) do
            button.outward = nil
            button:SetSize(size, size)
            button:ClearAllPoints()
            button:SetPoint("LEFT", anchor, "LEFT", (index - 1) * (size + SPACING + 2), 0)
        end
        anchor:SetSize(math.max(1, #list * (size + SPACING + 2) - SPACING - 2), size)
    end
    -- Drawers are filled and placed now, so right-click can open them in
    -- combat without moving anything.
    for _, key in ipairs(DRAWER_KEYS) do
        local owner = buttons[key]
        local popup = owner.popup
        if popup then
            popup.Refresh()
            owner:SetAttribute("whudhasdrawer", (popup.count or 0) > 0 or nil)
        end
    end
end

function SavePosition()
    local x, y = anchor:GetCenter()
    if not x or not y then return end
    local p = Profile()
    if not p then return end
    p.utilityBarX = x / UIParent:GetWidth()
    p.utilityBarY = y / UIParent:GetHeight()
end

function PlaceAnchor()
    local p = Profile()
    anchor:ClearAllPoints()
    -- A row that was never moved sits where the shard orb is (or would be),
    -- so turning the orb off leaves the tools where you last saw them
    -- instead of down behind the action bars.
    if p and type(p.utilityBarX) ~= "number" then
        anchor:SetPoint("CENTER", UIParent, "CENTER",
            tonumber(p.launcherX) or -330, tonumber(p.launcherY) or -170)
        return
    end
    local x = p and type(p.utilityBarX) == "number" and p.utilityBarX or 0.5
    local y = p and type(p.utilityBarY) == "number" and p.utilityBarY or 0.18
    anchor:SetPoint("CENTER", UIParent, "BOTTOMLEFT",
        x * UIParent:GetWidth(), y * UIParent:GetHeight())
end

local function Build()
    if anchor or InCombatLockdown() or not Profile() then return end
    -- Protected frames: the orb's click snippet shows and hides the ring,
    -- and the drawers' snippets run against the header.
    anchor = CreateFrame("Frame", "WarlockHudUtilityBarFrame", UIParent, "SecureHandlerBaseTemplate")
    header = CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
    header:SetFrameRef("ring", anchor)
    pinned = CreateFrame("Frame", "WarlockHudUtilityPinnedFrame", UIParent, "SecureHandlerBaseTemplate")
    pinned:SetFrameStrata("MEDIUM")
    pinned:Hide()
    art = CreateFrame("Frame", nil, anchor)
    art:SetFrameStrata("MEDIUM")
    art:SetAllPoints(anchor)
    art:Hide()
    pinned.line = pinned:CreateTexture(nil, "BACKGROUND")
    pinned.line:SetColorTexture(0.58, 0.51, 0.79, 0.7)
    pinned.count = 0
    anchor:SetSize(4 * Size() + 3 * SPACING, Size())
    anchor:SetMovable(true)
    anchor:SetClampedToScreen(true)
    PlaceAnchor()

    local order = { "shards", "demon", "buffs", "stones", "sacrifice", "summon", "windows" }
    local fallbacks = {
        shards = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(SHARD_ID),
        demon = C_Spell.GetSpellTexture(688),
        buffs = C_Spell.GetSpellTexture(706) or C_Spell.GetSpellTexture(687),
        stones = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(5512),
        sacrifice = C_Spell.GetSpellTexture(18788),
        summon = C_Spell.GetSpellTexture(698),
        windows = "Interface\\Icons\\INV_Misc_Book_09",
    }
    local titles = { shards = "Soul Shards", demon = "Summon demon",
        buffs = "Warlock buffs", stones = "Stones", sacrifice = "Demonic Sacrifice",
        summon = "Ritual of Summoning", windows = "Windows" }
    for index, key in ipairs(order) do
        local button = MakeIconButton(anchor, key ~= "shards" and key ~= "windows", fallbacks[key],
            BUTTON_NAMES[key])
        button:SetPoint("LEFT", anchor, "LEFT", (index - 1) * (Size() + SPACING), 0)
        button:SetScript("OnEnter", function(self) ShowTooltip(self, titles[key]) end)
        button:SetScript("OnLeave", function() GameTooltip:Hide() end)
        buttons[key] = button
        -- In the ring, a cast closes the ring when "Close after a cast" is
        -- on (secure, so it works in combat). A right-click on a flyout
        -- only opens its list; Summon's right-click opens the queue.
        if key ~= "shards" and key ~= "windows" then
            SecureHandlerWrapScript(button, "OnClick", header, [[ return nil, true ]], [[
                if down then return end
                if button == "RightButton" then return end
                local ring = owner:GetFrameRef("ring")
                if ring and owner:GetAttribute("closeaftercast") then
                    ring:Hide()
                    for index = 1, 3 do
                        local popup = owner:GetFrameRef("popup" .. index)
                        if popup then popup:Hide() end
                    end
                    local fix = owner:GetFrameRef("fixits")
                    if fix and owner:GetAttribute("fixitson") then fix:Show() end
                end
            ]])
        end
    end

    -- Shards: a plain button; the click is the press the game needs to delete.
    local shards = buttons.shards
    shards.count = shards:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    shards.count:SetPoint("BOTTOMRIGHT", shards, "BOTTOMRIGHT", -2, 2)
    shards:SetScript("OnClick", function()
        if WarlockHudTrimShard then WarlockHudTrimShard() end
        UpdateShardCount()
    end)
    shards:SetScript("OnEnter", function(self)
        PlaceTooltip(self, anchor or self)
        GameTooltip:SetText("Soul Shards")
        GameTooltip:AddLine("Click: trim (delete) one shard above what you keep, regular bags first.",
            0.4, 1, 0.4, true)
        GameTooltip:AddLine("Works in combat, one shard per click.", 1, 1, 1, true)
        GameTooltip:Show()
    end)

    -- The demon pick is kept per talent tree (Warlock_Hud.lua).
    MakePopup(buttons.demon, DemonEntries, function(choice)
        if choice.pick and WarlockHudSetDemonPick then WarlockHudSetDemonPick(choice.pick) end
    end, function()
        return WarlockHudDemonPick and WarlockHudDemonPick()
    end)
    MakePopup(buttons.buffs, BuffEntries, function(choice)
        local p = Profile()
        if p and choice.pick then p.utilityBarBuff = choice.pick end
    end, function()
        local p = Profile()
        return p and p.utilityBarBuff or 1
    end)
    MakePopup(buttons.stones, StoneEntries, function(choice)
        local p = Profile()
        if p and choice.pick then p.utilityBarStone = choice.pick end
    end, function()
        local p = Profile()
        return p and p.utilityBarStone or "healthstone"
    end)

    -- Windows: left-click opens the summon queue, right-click shows or hides
    -- the DoT Bars window (out of combat: it has secure rows).
    local windows = buttons.windows
    windows:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    windows:SetScript("OnClick", function(_, mouseButton)
        if mouseButton == "RightButton" then
            if InCombatLockdown() then
                print("|cffff7a7aGrimoire:|r The DoT Bars window can be shown or hidden after combat.")
            elseif WarlockHudMultiTarget and WarlockHudMultiTarget.Toggle then
                WarlockHudMultiTarget.Toggle()
            end
        elseif WarlockHudOpenSummonQueue then
            WarlockHudOpenSummonQueue()
        end
    end)
    windows:SetScript("OnEnter", function(self)
        PlaceTooltip(self, anchor or self)
        GameTooltip:SetText("Windows")
        GameTooltip:AddLine("Click: open the summon queue.", 0.4, 1, 0.4, true)
        GameTooltip:AddLine("Right-click: show or hide the DoT Bars window (out of combat).",
            0.4, 1, 0.4, true)
        GameTooltip:Show()
    end)

    -- Summon: left-click casts Ritual of Summoning on your target; right-click
    -- opens the summon queue (an unknown secure type does nothing itself).
    local summon = buttons.summon
    summon:SetAttribute("type2", "whudsummonqueue")
    local lastQueueOpen = 0
    summon:HookScript("PostClick", function(_, mouseButton)
        if mouseButton ~= "RightButton" or not WarlockHudOpenSummonQueue then return end
        local now = GetTime()
        if now - lastQueueOpen < 0.4 then return end
        lastQueueOpen = now
        WarlockHudOpenSummonQueue()
    end)
    summon:SetScript("OnEnter", function(self)
        ShowTooltip(self, "Ritual of Summoning")
        GameTooltip:AddLine("Right-click: open the summon queue.", 0.4, 1, 0.4, true)
        GameTooltip:Show()
    end)
    -- Waiting-for-summon pulse and count (textures only, safe in combat).
    summon.waitGlow = summon:CreateTexture(nil, "OVERLAY", nil, 5)
    summon.waitGlow:SetPoint("TOPLEFT", summon, "TOPLEFT", -6, 6)
    summon.waitGlow:SetPoint("BOTTOMRIGHT", summon, "BOTTOMRIGHT", 6, -6)
    summon.waitGlow:SetTexture(MASK)
    summon.waitGlow:SetDrawLayer("BACKGROUND", -1)
    summon.waitGlow:SetBlendMode("ADD")
    summon.waitGlow:SetVertexColor(0.4, 1, 0.5, 1)
    summon.waitGlow:Hide()
    summon.waitPulse = summon.waitGlow:CreateAnimationGroup()
    summon.waitPulse:SetLooping("BOUNCE")
    local fade = summon.waitPulse:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0.25)
    fade:SetDuration(0.6)
    summon.waitText = summon:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    summon.waitText:SetPoint("TOPRIGHT", summon, "TOPRIGHT", -1, -1)
    summon.waitText:SetTextColor(0.4, 1, 0.5)

    -- Edit Mode mover, like the HUD rows.
    mover = CreateFrame("Button", nil, anchor)
    mover:SetAllPoints(anchor)
    mover:SetFrameStrata("DIALOG")
    mover:EnableMouse(true)
    mover:RegisterForDrag("LeftButton")
    local shade = mover:CreateTexture(nil, "BACKGROUND")
    shade:SetAllPoints(mover)
    shade:SetColorTexture(0, 0.65, 0.85, 0.25)
    local label = mover:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    label:SetPoint("BOTTOM", mover, "TOP", 0, 5)
    label:SetText("Grimoire Utility Bar")
    mover:SetScript("OnDragStart", function()
        if not InCombatLockdown() and WarlockHudPlace then WarlockHudPlace.Begin(anchor, "CENTER") end
    end)
    mover:SetScript("OnDragStop", function()
        if WarlockHudPlace then WarlockHudPlace.Stop() end
        anchor:StopMovingOrSizing()
        SavePosition()
        bar.Refresh()
    end)
    mover:Hide()
    if WarlockHudPlace then WarlockHudPlace.Register("utilitybar", mover, anchor) end
    local editCheck = 0
    anchor:SetScript("OnUpdate", function(_, elapsed)
        editCheck = editCheck + elapsed
        if editCheck < 0.25 then return end
        editCheck = 0
        if pendingRefresh and not InCombatLockdown() then bar.Refresh() end
        if InCombatLockdown() then return end
        local editing = (EditModeManagerFrame and EditModeManagerFrame:IsShown())
            or (WarlockHudPlace and WarlockHudPlace.Active())
        mover:SetShown(editing and currentMode == "row" or false)
    end)
    bar.Refresh()
end
bar.Build = Build

local events = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED",
    "BAG_UPDATE_DELAYED", "SPELLS_CHANGED", "UNIT_PET", "GROUP_ROSTER_UPDATE",
    "SPELL_UPDATE_COOLDOWN", "BAG_UPDATE_COOLDOWN", "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_TALENT_UPDATE" }) do
    events:RegisterEvent(event)
end
for _, event in ipairs({ "TRAIT_CONFIG_UPDATED", "CHARACTER_POINTS_CHANGED" }) do
    pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function(_, event)
    if not anchor then
        Build()
        return
    end
    if event == "PLAYER_REGEN_DISABLED" then return end
    if event == "SPELL_UPDATE_COOLDOWN" or event == "BAG_UPDATE_COOLDOWN" then
        -- Cooldown swipes are display only and safe to update in combat.
        for _, key in ipairs({ "demon", "buffs", "stones", "sacrifice", "summon" }) do
            local button = buttons[key]
            if button then
                bar.UpdateCooldown(button)
                for _, choice in ipairs(button.popup and button.popup.choices or {}) do
                    bar.UpdateCooldown(choice)
                end
            end
        end
        return
    end
    bar.Refresh()
end)
