-- Shard orb: a round Soul Shard button you can place anywhere on the
-- screen. It shows your shard count (red when low, amber when too many) and
-- a trim badge when you carry more than you keep.
--   The Utility Bar ring stays around the orb by default (Keep the ring
--   open). With that off:
--   Left-click: fans the Utility Bar out in a ring around the orb (a secure
--     snippet, so it opens and closes in combat too). The ring stays open
--     until you click the orb again, press its key binding, or the optional
--     close timer runs out (Esc leaves it open). With the Utility Bar
--     set to "row" or turned off, left-click does nothing.
--   Right-click: menu of Grimoire windows (menus open on right-click
--     everywhere, like the flyouts).
--   Drag: move (out of combat, unless locked in settings).
-- Fix-it pop-outs sit in one row under the orb and its ring: one button
-- for each missing armor, demon, Healthstone, Soulstone or Soul Link, and
-- Ritual of Summoning while someone waits, then missing
-- consumes you carry (food, flask, elixirs, oils). Only things you can fix
-- yourself; other players' buffs are left out. They are secure buttons
-- updated out of combat from the combined missing bar's answers (no aura
-- scans), and while they are on that bar stays empty.
WarlockHudLauncher = {}

local launcher = WarlockHudLauncher
local GOLD = { 1, 0.82, 0.2 }
local SUMMON_RIM = { 0.3, 1, 0.4 }
local FEL = { 0.58, 0.51, 0.79 }
local DEFAULT_X, DEFAULT_Y = -330, -170
local MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local FIXIT_KEYS = { "armor", "demon", "healthstone", "soulstone", "soullink" }
local FIXIT_TITLES = { armor = "Armor missing", demon = "Demon missing",
    healthstone = "No Healthstone", soulstone = "No Soulstone", soullink = "Soul Link off",
    summon = "Summon waiting" }
-- Unending Breath while swimming (like Warlock Kit's breath reminder).
FIXIT_TITLES.breath = "Swimming without Unending Breath"
local orb, menu, fixits
local fixitButtons = {}
local pending = false

local function Profile()
    return WarlockHudAPI and WarlockHudAPI.GetProfile and WarlockHudAPI.GetProfile() or nil
end

local function Print(text)
    print("|cff9482c9Grimoire:|r " .. text)
end

local function RingOn()
    local p = Profile()
    local bar = WarlockHudUtilityBar
    return p ~= nil and p.utilityBarStyle ~= "row" and p.utilityBarEnabled ~= false
        and bar and bar.Anchor and bar.Anchor() ~= nil
end

-- Ring kept open (Utility Bar page): nothing closes the ring, and the
-- orb's left-click does nothing.
local function RingFixed()
    local bar = WarlockHudUtilityBar
    return RingOn() and bar and bar.AlwaysOpen and bar.AlwaysOpen() or false
end

local function Place()
    local p = Profile()
    local x = p and tonumber(p.launcherX) or DEFAULT_X
    local y = p and tonumber(p.launcherY) or DEFAULT_Y
    orb:ClearAllPoints()
    orb:SetPoint("CENTER", UIParent, "CENTER", x, y)
end

local function SavePosition()
    local p = Profile()
    if not p then return end
    local bx, by = orb:GetCenter()
    local ux, uy = UIParent:GetCenter()
    if not bx or not ux then return end
    local scale = orb:GetEffectiveScale() / UIParent:GetEffectiveScale()
    p.launcherX = math.floor(bx * scale - ux + 0.5)
    p.launcherY = math.floor(by * scale - uy + 0.5)
    Place()
end

local function Round(texture, owner)
    local mask = owner:CreateMaskTexture()
    mask:SetTexture(MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(texture)
    texture:AddMaskTexture(mask)
end

---------------------------------------------------------------------------
-- Windows menu (right-click)
---------------------------------------------------------------------------
local ITEMS = {
    { text = "Summon queue", run = function()
        if WarlockHudOpenSummonQueue then WarlockHudOpenSummonQueue() end
    end },
    { text = "DoT Bars", run = function()
        if InCombatLockdown() then
            Print("The DoT Bars window can be shown or hidden after combat.")
        elseif WarlockHudMultiTarget and WarlockHudMultiTarget.Toggle then
            WarlockHudMultiTarget.Toggle()
        end
    end },
    { text = "Fight review", run = function()
        if WarlockHudFightReview and WarlockHudFightReview.Open then WarlockHudFightReview.Open(1) end
    end },
    { text = "Group assignments", run = function()
        if WarlockHudOpenAssignments then WarlockHudOpenAssignments() end
    end },
    { text = "Move HUD pieces", run = function()
        if WarlockHudPlace then WarlockHudPlace.Toggle() end
    end },
    { text = "Settings", run = function()
        if WarlockHudSettingsWindow then WarlockHudSettingsWindow.Open() end
    end },
    { text = "Take the tour", run = function()
        if WarlockHudTour then WarlockHudTour.Start() end
    end },
}

local function HideMenu()
    if menu then menu:Hide() end
end

local function BuildMenu()
    menu = CreateFrame("Frame", "WarlockHudLauncherMenu", UIParent)
    menu:SetFrameStrata("DIALOG")
    menu:SetClampedToScreen(true)
    menu:EnableMouse(true)
    menu:Hide()
    local back = menu:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints(menu)
    back:SetColorTexture(0.05, 0.05, 0.06, 0.96)
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local line = menu:CreateTexture(nil, "BORDER")
        line:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.45)
        if side == "TOP" or side == "BOTTOM" then
            line:SetHeight(1)
            line:SetPoint(side .. "LEFT", menu, side .. "LEFT")
            line:SetPoint(side .. "RIGHT", menu, side .. "RIGHT")
        else
            line:SetWidth(1)
            line:SetPoint("TOP" .. side, menu, "TOP" .. side)
            line:SetPoint("BOTTOM" .. side, menu, "BOTTOM" .. side)
        end
    end
    local title = menu:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("TOPLEFT", menu, "TOPLEFT", 10, -8)
    title:SetText("GRIMOIRE")
    title:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    local width, y = 170, -26
    for _, item in ipairs(ITEMS) do
        local entry = CreateFrame("Button", nil, menu)
        entry:SetSize(width - 12, 22)
        entry:SetPoint("TOPLEFT", menu, "TOPLEFT", 6, y)
        local hover = entry:CreateTexture(nil, "BACKGROUND")
        hover:SetAllPoints(entry)
        hover:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.14)
        hover:Hide()
        local label = entry:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        label:SetPoint("LEFT", entry, "LEFT", 6, 0)
        label:SetText(item.text)
        entry:SetScript("OnEnter", function() hover:Show() end)
        entry:SetScript("OnLeave", function() hover:Hide() end)
        entry:SetScript("OnClick", function()
            HideMenu()
            item.run()
        end)
        y = y - 22
    end
    menu:SetSize(width, -y + 6)
    -- Closes a moment after the pointer leaves it and the orb. The check
    -- runs only while the menu is open.
    menu:SetScript("OnUpdate", function(self, elapsed)
        if self:IsMouseOver() or (orb and orb:IsMouseOver()) then
            self.away = 0
            return
        end
        self.away = (self.away or 0) + elapsed
        if self.away > 1.2 then self:Hide() end
    end)
    menu:SetScript("OnShow", function(self) self.away = 0 end)
    -- A click anywhere else closes it (a plain frame, so in combat too).
    menu:RegisterEvent("GLOBAL_MOUSE_DOWN")
    menu:SetScript("OnEvent", function(self)
        if self:IsShown() and not self:IsMouseOver() and not (orb and orb:IsMouseOver()) then
            self:Hide()
        end
    end)
    if UISpecialFrames then table.insert(UISpecialFrames, "WarlockHudLauncherMenu") end
end

local function ToggleMenu()
    if not menu then BuildMenu() end
    if menu:IsShown() then
        menu:Hide()
        return
    end
    GameTooltip:Hide()
    menu:ClearAllPoints()
    local _, y = orb:GetCenter()
    local _, height = UIParent:GetCenter()
    if y and height and y > height then
        menu:SetPoint("TOPLEFT", orb, "BOTTOMRIGHT", -4, -2)
    else
        menu:SetPoint("BOTTOMLEFT", orb, "TOPRIGHT", -4, 2)
    end
    menu:Show()
end

---------------------------------------------------------------------------
-- Shard count, ring colour and trim badge
---------------------------------------------------------------------------
function launcher.UpdateCount()
    if not orb then return end
    local p = Profile()
    local shards = WarlockHudShards
    local count = shards and shards.GetCount()
    local state = count and p and shards.WarningState(count, p) or "NORMAL"
    local color = state == "LOW" and { 1, 0.2, 0.2 } or state == "HIGH" and { 1, 0.72, 0.1 } or FEL
    orb.border:SetVertexColor(color[1], color[2], color[3], 1)
    orb.count:SetShown(p == nil or p.orbShowCount ~= false)
    orb.count:SetText(count and tostring(count) or "")
    orb.count:SetTextColor(state == "LOW" and 1 or 1, state == "LOW" and 0.35 or state == "HIGH" and 0.85 or 1,
        state == "LOW" and 0.35 or state == "HIGH" and 0.2 or 1)
    -- The halo is only the shard warning. Things about to run out show on
    -- their own button under the orb (a draining gold ring) instead.
    if state == "NORMAL" then orb.warnPulse:Stop(); orb.warn:Hide()
    else
        orb.warn:SetVertexColor(color[1], color[2], color[3], 1)
        orb.warn:Show()
        if not orb.warnPulse:IsPlaying() then orb.warnPulse:Play() end
    end
    -- Trim badge: more shards than you keep. A plain button child, so it
    -- can change in combat; the click is the press the game needs to delete.
    local keep = p and shards and shards.KeepCount(p)
    local extra = type(count) == "number" and type(keep) == "number" and keep > 0 and count > keep
    orb.trim:SetAlpha(extra and 1 or 0)
    orb.trim:EnableMouse(extra and true or false)
    if extra then orb.trim.text:SetText("-" .. (count - keep)) end
end

---------------------------------------------------------------------------
-- Fix-it pop-outs
---------------------------------------------------------------------------
local function FixitSize()
    local p = Profile()
    return math.max(22, math.floor((p and p.orbSize or 42) * 0.7))
end

local function MakeFixit(key)
    local button = CreateFrame("Button", nil, fixits, "SecureActionButtonTemplate")
    button:RegisterForClicks("AnyUp", "AnyDown")
    local back = button:CreateTexture(nil, "BACKGROUND")
    back:SetPoint("TOPLEFT", button, "TOPLEFT", -2, 2)
    back:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 2, -2)
    back:SetTexture(MASK)
    -- A summon request is green; a missing buff is violet, Warlock Kit's
    -- reminder colour.
    local rim = key == "summon" and SUMMON_RIM or WarlockHudReminderGlow.color
    back:SetVertexColor(rim[1], rim[2], rim[3], 1)
    -- The coloured edge glows (additive) and brightens as the rune band's
    -- sweep passes (ShimmerRunes).
    back:SetBlendMode("ADD")
    button.back = back
    -- For a buff about to run out: a gold ring around the icon that drains
    -- over the warning window (a native cooldown swipe, so it keeps running
    -- in combat).
    button.ring = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
    button.ring:SetPoint("TOPLEFT", button, "TOPLEFT", -3, 3)
    button.ring:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 3, -3)
    button.ring:SetFrameLevel(math.max(0, button:GetFrameLevel() - 1))
    button.ring:SetDrawBling(false)
    button.ring:SetDrawEdge(false)
    if button.ring.SetSwipeTexture then button.ring:SetSwipeTexture(MASK) end
    local violet = WarlockHudReminderGlow.color
    button.ring:SetSwipeColor(violet[1], violet[2], violet[3], 1)
    -- The breathing violet reminder glow round it (not for a summon).
    if key ~= "summon" then
        button.reminderGlow = WarlockHudReminderGlow.Add(button, button, true, FixitSize())
    end
    if button.ring.SetHideCountdownNumbers then button.ring:SetHideCountdownNumbers(true) end
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetAllPoints(button)
    -- Crop the icon's own bevelled edge so no light rim shows inside the circle.
    button.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    Round(button.icon, button)
    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints(button)
    highlight:SetTexture(MASK)
    highlight:SetVertexColor(1, 1, 1, 0.2)
    button.badge = button:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    button.badge:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 2, -2)
    -- The key bound to this slot, if any.
    button.hotkey = button:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmallGray")
    button.hotkey:SetPoint("TOPRIGHT", button, "TOPRIGHT", 3, 3)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local names = WarlockHudAPI and WarlockHudAPI.MissingNames or {}
        if self.expiresAt then
            local left = self.expiresAt - GetTime()
            local name = (names[key] or FIXIT_TITLES[key] or key):gsub(" missing$", "")
            GameTooltip:SetText(left > 0 and (name .. " runs out in " .. WarlockHudExpiring.Format(left))
                or (name .. " has run out"))
        else
            GameTooltip:SetText(FIXIT_TITLES[key] or ((names[key] or key) .. " missing"))
        end
        GameTooltip:AddLine(self.action and ("Click: " .. (self.action.label or "fix it"))
            or "Nothing to click.", 0.4, 1, 0.4, true)
        if key == "summon" then
            GameTooltip:AddLine("Right-click: open the summon queue.", 0.4, 1, 0.4, true)
        end
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    if key == "summon" then
        button:SetAttribute("type2", "whudsummonqueue")
        local last = 0
        button:HookScript("PostClick", function(_, mouseButton)
            if mouseButton ~= "RightButton" or not WarlockHudOpenSummonQueue then return end
            if GetTime() - last < 0.4 then return end
            last = GetTime()
            WarlockHudOpenSummonQueue()
        end)
    end
    button:Hide()
    fixitButtons[key] = button
    return button
end

local function ApplyFixit(button, action)
    button:SetAttribute("type", action and action.type or nil)
    button:SetAttribute("spell", action and action.spell or nil)
    button:SetAttribute("item", action and action.item or nil)
    button:SetAttribute("macrotext", action and action.macrotext or nil)
    button.action = action
    local texture
    if action and action.itemID and C_Item and C_Item.GetItemIconByID then
        texture = C_Item.GetItemIconByID(action.itemID)
    elseif action and action.spell and C_Spell and C_Spell.GetSpellTexture then
        texture = C_Spell.GetSpellTexture(action.spell)
    end
    button.icon:SetTexture(texture or 134400)
end

-- Key bindings for the row under the orb: hidden secure buttons, one per
-- slot from the left (Key Bindings > Grimoire > Rebuff button N). Each
-- carries a copy of that slot's click, set out of combat with the row, so
-- a bound key does what clicking the button does.
local REBUFF_SLOTS = 6
local rebuffKeys = {}
for index = 1, REBUFF_SLOTS do
    local key = CreateFrame("Button", "WarlockHudRebuff" .. index, UIParent, "SecureActionButtonTemplate")
    key:RegisterForClicks("AnyUp", "AnyDown")
    key:Hide()
    rebuffKeys[index] = key
end

local function SlotBindingText(index)
    local key = GetBindingKey and GetBindingKey("CLICK WarlockHudRebuff" .. index .. ":LeftButton")
    if not key then return "" end
    if GetBindingText then key = GetBindingText(key, true) or key end
    return (key:gsub("SHIFT%-", "s"):gsub("CTRL%-", "c"):gsub("ALT%-", "a"))
end

-- Rune band glyphs: each is a short stem with branches at set angles
-- (degrees), cycling through a few shapes so the band reads as script.
local RUNE_SHAPES = {
    { { 0, 0, 0 }, { 35, 2, 2 } },                    -- stem, branch up-right
    { { 0, 0, 0 }, { -35, -2, 2 }, { 35, 2, -1 } },    -- stem, two branches
    { { 45, 0, 0 }, { -45, 0, 0 } },                   -- crossed
    { { 0, 0, 0 }, { -35, -2, -1 } },                  -- stem, branch down-left
    { { 0, 0, 0 }, { 90, 0, 1 } },                     -- stem with a bar
}
local RUNE_GAP = 13
local RUNE_COLOR = { 0.72, 0.55, 1 }

local function Rune(index)
    local rune = fixits.runes[index]
    if rune then return rune end
    rune = { strokes = {} }
    local shape = RUNE_SHAPES[(index - 1) % #RUNE_SHAPES + 1]
    for strokeIndex, stroke in ipairs(shape) do
        local texture = fixits:CreateTexture(nil, "OVERLAY")
        texture:SetColorTexture(RUNE_COLOR[1], RUNE_COLOR[2], RUNE_COLOR[3], 1)
        texture:SetSize(1, stroke[1] == 90 and 5 or (strokeIndex == 1 and 8 or 5))
        texture:SetRotation(math.rad(stroke[1]))
        rune.strokes[strokeIndex] = { texture = texture, dx = stroke[2], dy = stroke[3] }
    end
    fixits.runes[index] = rune
    return rune
end

-- Spreads glyphs evenly along a band width wide, centred on the line.
local function LayoutRunes(width)
    local count = math.max(3, math.floor(width / RUNE_GAP))
    local step = width / count
    for index = 1, math.max(count, #fixits.runes) do
        local rune = index <= count and Rune(index) or fixits.runes[index]
        local shown = index <= count
        local x = -width / 2 + (index - 0.5) * step
        for _, stroke in ipairs(rune.strokes) do
            stroke.texture:ClearAllPoints()
            stroke.texture:SetPoint("CENTER", fixits.line, "CENTER", x + stroke.dx, stroke.dy)
            stroke.texture:SetShown(shown)
        end
        rune.x = shown and (index - 0.5) / count or nil
    end
end

-- The shimmer: a soft glow sweeping left to right every few seconds.
-- Textures only, so it also runs in combat.
local function ShimmerRunes(now)
    local sweep = (now / 3.5) % 1.6 - 0.3
    for _, rune in ipairs(fixits.runes) do
        if rune.x then
            local near = math.max(0, 1 - math.abs(rune.x - sweep) / 0.18)
            local alpha = 0.35 + 0.65 * near
            for _, stroke in ipairs(rune.strokes) do stroke.texture:SetAlpha(alpha) end
        end
    end
    -- The pop-outs' glowing edges brighten as the sweep passes under them.
    local left, width = fixits:GetLeft(), fixits:GetWidth()
    if not left or not width or width <= 0 then return end
    for _, button in pairs(fixitButtons) do
        if button:IsShown() then
            local x = button:GetCenter()
            local near = x and math.max(0, 1 - math.abs((x - left) / width - sweep) / 0.18) or 0
            button.back:SetAlpha(0.55 + 0.45 * near)
        end
    end
end

-- Quiet times, as Warlock Kit does it: nothing pops out while you are
-- dead, mounted, on a flight or in a vehicle, when you could not fix it
-- anyway, and (opt in) while resting in an inn or a city. A summon
-- request still shows: someone is waiting on you.
local function Quiet(p)
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return true end
    if IsMounted and IsMounted() then return true end
    if UnitOnTaxi and UnitOnTaxi("player") then return true end
    if UnitInVehicle and UnitInVehicle("player") then return true end
    if p and p.orbFixitsMuteResting and IsResting and IsResting() then return true end
    return false
end

-- Swimming with no Unending Breath on you (out of combat reads only).
local function BreathMissing(p)
    if not p or p.orbFixitBreath == false then return false end
    if not (IsSwimming and IsSwimming()) then return false end
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName) then return false end
    if C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret() then return false end
    local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", "Unending Breath", "HELPFUL")
    if not ok or (issecretvalue and issecretvalue(aura)) then return false end
    return aura == nil
end

local function UpdateFixits()
    if not orb or not fixits then return end
    if InCombatLockdown() then
        pending = true
        -- Secure buttons can't go away mid-fight, but one you just renewed
        -- fades out (alpha is allowed) until the row is redone after combat.
        -- Only a real renewal (its end moved later): one that just ran out
        -- keeps showing.
        local expiring = WarlockHudExpiring
        for key, button in pairs(fixitButtons) do
            local ends = expiring and expiring.EndTime(key)
            if button.expiresAt and button:IsShown() and ends and ends > button.expiresAt + 5 then
                button:SetAlpha(0)
                button.ring:Clear()
            end
        end
        return
    end
    for _, button in pairs(fixitButtons) do button:SetAlpha(1) end
    local p = Profile()
    local api = WarlockHudAPI
    local on = p and p.orbFixits ~= false and orb:IsShown()
    local header = WarlockHudUtilityBar and WarlockHudUtilityBar.Header and WarlockHudUtilityBar.Header()
    local shown, extra = {}, {}
    local quiet = on and Quiet(p)
    if on and not quiet then
        local states = api.MissingStates and api.MissingStates() or {}
        for _, key in ipairs(FIXIT_KEYS) do
            -- "Show in" (Always, Party+, Raid) wins over the spec checks.
            local allowed = not api.ScopeAllows or api.ScopeAllows(key)
            local action = states[key] and allowed and api.MissingBarAction(key)
            if action then shown[#shown + 1] = { key = key, action = action } end
        end
        -- Consumes, in the bar's order, only when one is in your bags.
        local consume = {}
        for _, key in ipairs(api.ConsumeKeys or {}) do consume[key] = true end
        -- The weapon stone and Wizard Oil are tracked apart: each pops out
        -- when it isn't on. The stone is a warlock fix, as in Warlock Kit,
        -- and sits with them; the oil goes with the consumes.
        local WARLOCK = { wizardoil = true }
        for _, key in ipairs(api.MissingList and api.MissingList() or {}) do
            local action = consume[key] and api.MissingBarAction(key)
            if action then
                local list = WARLOCK[key] and shown or extra
                list[#list + 1] = { key = key, action = action }
            end
        end
        local breath = BreathMissing(p) and api.HighestKnownSpell({ "Unending Breath" })
        if breath then
            shown[#shown + 1] = { key = "breath", action = { type = "macro",
                macrotext = "/cast [@player] " .. breath, spell = breath,
                label = "Cast Unending Breath on yourself" } }
        end
        -- About to run out: in the same spots as missing ones, with a gold
        -- ring that drains, when you can renew it (spell known or item in
        -- your bags). Armor goes with the warlock fixes, the rest with the
        -- consumes.
        local soon = WarlockHudExpiring and WarlockHudExpiring.List() or {}
        local soonKeys = {}
        for key in pairs(soon) do
            if not states[key] then soonKeys[#soonKeys + 1] = key end
        end
        table.sort(soonKeys, function(a, b) return soon[a] < soon[b] end)
        for _, key in ipairs(soonKeys) do
            local action = api.MissingBarAction(key)
            if action then
                local entry = { key = key, action = action, expiresAt = WarlockHudExpiring.EndTime(key) }
                if key == "armor" or WARLOCK[key] then shown[#shown + 1] = entry else extra[#extra + 1] = entry end
            end
        end
    end
    if on then
        local queue = WarlockHudGetSummonQueue and WarlockHudGetSummonQueue() or {}
        local ritual = #queue > 0 and p.summonQueueEnabled ~= false
            and api.HighestKnownSpell({ "Ritual of Summoning" })
        if ritual then
            shown[#shown + 1] = { key = "summon", badge = #queue,
                action = { type = "spell", spell = ritual, label = "Cast Ritual of Summoning on your target" } }
        end
    end
    for _, button in pairs(fixitButtons) do button:Hide() end
    -- One row under the orb, below the tool ring's reach and a thin
    -- divider: warlock fixes first, then consumes. It stays put while the
    -- ring is open, and goes under the pinned row when there is one.
    local size, gap = FixitSize(), 10
    local list = {}
    for _, entry in ipairs(shown) do list[#list + 1] = entry end
    for _, entry in ipairs(extra) do list[#list + 1] = entry end
    local count = #list
    if header then header:SetAttribute("fixitson", on and count > 0 or nil) end
    orb:SetAttribute("fixitson", on and count > 0 or nil)
    local rowW = count * size + math.max(0, count - 1) * gap
    local utility = WarlockHudUtilityBar
    local reach = RingOn() and utility and utility.ringReach or (orb:GetWidth() / 2)
    local pinned = utility and utility.Pinned and utility.Pinned()
    -- Always under the orb, like Warlock Kit: the divider on top, then
    -- the row.
    local lineW = rowW + 2 * gap
    fixits:ClearAllPoints()
    fixits:SetSize(math.max(lineW, size * 2), size + 28)
    local pinnedY = pinned and pinned:IsShown() and (pinned.count or 0) > 0 and select(2, pinned:GetCenter())
    local _, orbY = orb:GetCenter()
    if pinnedY and orbY and pinnedY < orbY then
        fixits:SetPoint("TOP", pinned, "BOTTOM", 0, -4)
    else
        fixits:SetPoint("TOP", orb, "CENTER", 0, -(reach + 4))
    end
    fixits.line:ClearAllPoints()
    fixits.line:SetPoint("CENTER", fixits, "TOP", 0, -1)
    fixits.line:SetSize(lineW, 1)
    LayoutRunes(lineW)
    for index, entry in ipairs(list) do
        local button = fixitButtons[entry.key] or MakeFixit(entry.key)
        ApplyFixit(button, entry.action)
        button.badge:SetText(entry.badge or "")
        button.hotkey:SetText(index <= REBUFF_SLOTS and SlotBindingText(index) or "")
        button.expiresAt = entry.expiresAt
        if entry.expiresAt then
            -- No red rim: the draining gold ring is the edge and shows the
            -- time left.
            button.back:SetVertexColor(0, 0, 0, 0)
            button.icon:SetDesaturated(false)
            local window = WarlockHudExpiring.WindowFor and WarlockHudExpiring.WindowFor(entry.key) or WarlockHudExpiring.Window()
            if not window or window <= 0 then window = WarlockHudExpiring.Window() end
            button.ring:SetCooldown(entry.expiresAt - window, window)
            button.ring:Show()
        else
            local rim = entry.key == "summon" and SUMMON_RIM or WarlockHudReminderGlow.color
            button.back:SetVertexColor(rim[1], rim[2], rim[3], 1)
            button.ring:Clear()
            button.ring:Hide()
            button.icon:SetDesaturated(false)
        end
        button:SetSize(size, size)
        if button.reminderGlow then
            WarlockHudReminderGlow.Resize(button.reminderGlow, size)
            button.reminderGlow:Show()
        end
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", fixits, "TOP", -rowW / 2 + (index - 1) * (size + gap), -18)
        button:Show()
    end
    -- Bound keys follow the row: slot N does what the Nth button does.
    for index, key in ipairs(rebuffKeys) do
        local entry = on and list[index]
        local action = entry and entry.action
        key:SetAttribute("type", action and action.type or nil)
        key:SetAttribute("spell", action and action.spell or nil)
        key:SetAttribute("item", action and action.item or nil)
        key:SetAttribute("macrotext", action and action.macrotext or nil)
    end
    fixits:SetShown(on and count > 0 or false)
end
WarlockHudFixitsChanged = UpdateFixits

-- /grim debug missing: why each reminder shows under the orb or not.
function launcher.Debug()
    local function Say(text) print("|cff9482c9Grimoire missing:|r " .. text) end
    local p = Profile()
    local api = WarlockHudAPI or {}
    Say("profile " .. tostring(p ~= nil) .. ", orb " .. tostring(orb ~= nil and orb:IsShown())
        .. ", pop-outs setting " .. tostring(p and p.orbFixits) .. ", combined bar " .. tostring(p and p.combinedMissingBar)
        .. ", in combat " .. tostring(InCombatLockdown()) .. ", waiting for combat end " .. tostring(pending))
    Say("quiet " .. tostring(Quiet(p)) .. " (dead " .. tostring(UnitIsDeadOrGhost and UnitIsDeadOrGhost("player"))
        .. ", mounted " .. tostring(IsMounted and IsMounted()) .. ", flight " .. tostring(UnitOnTaxi and UnitOnTaxi("player"))
        .. ", vehicle " .. tostring(UnitInVehicle and UnitInVehicle("player")) .. ", resting " .. tostring(IsResting and IsResting())
        .. ", mute resting " .. tostring(p and p.orbFixitsMuteResting) .. ")")
    local states = api.MissingStates and api.MissingStates()
    Say("missing bar built " .. tostring(states ~= nil) .. ", in group " .. tostring(IsInGroup and IsInGroup())
        .. ", in raid " .. tostring(IsInRaid and IsInRaid()))
    local missing = {}
    for key, value in pairs(states or {}) do
        if value then
            local action = api.MissingBarAction and api.MissingBarAction(key)
            missing[#missing + 1] = key .. (api.ScopeAllows and not api.ScopeAllows(key) and " (Show in hides it)" or "")
                .. (action and "" or " (nothing to click)")
        end
    end
    Say("missing: " .. (#missing > 0 and table.concat(missing, ", ") or "nothing"))
    local listed = api.MissingList and api.MissingList() or {}
    Say("listed for the bar: " .. (#listed > 0 and table.concat(listed, ", ") or "nothing"))
    local shown = {}
    for key, button in pairs(fixitButtons) do
        if button:IsShown() then shown[#shown + 1] = key end
    end
    Say("pop-outs shown: " .. (#shown > 0 and table.concat(shown, ", ") or "none")
        .. ", row frame shown " .. tostring(fixits ~= nil and fixits:IsShown()))
end

-- A key bound or cleared: refresh the key labels on the row.
local bindingWatch = CreateFrame("Frame")
bindingWatch:RegisterEvent("UPDATE_BINDINGS")
bindingWatch:SetScript("OnEvent", function() UpdateFixits() end)

-- Expiring module: something entered or left the warning window.
function launcher.ExpiringChanged(any)
    launcher.expiring = any and true or nil
    launcher.UpdateCount()
    UpdateFixits()
end

-- True while the orb's fix-its stand in for the combined missing bar.
function launcher.FixitsOn()
    local p = Profile()
    return orb ~= nil and orb:IsShown() and p ~= nil and p.orbFixits ~= false
end

local function RelayoutMissingBar()
    if WarlockHudAPI and WarlockHudAPI.LayoutMissingBar then WarlockHudAPI.LayoutMissingBar() end
end

---------------------------------------------------------------------------
-- Orb
---------------------------------------------------------------------------
local function Create()
    orb = CreateFrame("Button", "WarlockHudLauncherButton", UIParent, "SecureHandlerClickTemplate")
    orb:SetFrameStrata("MEDIUM")
    orb:SetClampedToScreen(true)
    orb:SetMovable(true)
    orb:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    orb:RegisterForDrag("LeftButton")

    orb.border = orb:CreateTexture(nil, "BACKGROUND")
    orb.border:SetPoint("TOPLEFT", orb, "TOPLEFT", -3, 3)
    orb.border:SetPoint("BOTTOMRIGHT", orb, "BOTTOMRIGHT", 3, -3)
    orb.border:SetTexture(MASK)
    local inner = orb:CreateTexture(nil, "BORDER")
    inner:SetAllPoints(orb)
    inner:SetTexture(MASK)
    inner:SetVertexColor(0, 0, 0, 1)
    orb.icon = orb:CreateTexture(nil, "ARTWORK")
    orb.icon:SetPoint("TOPLEFT", orb, "TOPLEFT", 1, -1)
    orb.icon:SetPoint("BOTTOMRIGHT", orb, "BOTTOMRIGHT", -1, 1)
    orb.icon:SetTexture(C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(6265) or 134075)
    orb.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
    Round(orb.icon, orb)
    -- Warning halo: pulses red (low) or amber (too many).
    -- The border is a glow (additive) that slowly breathes.
    orb.border:SetBlendMode("ADD")
    local breathe = orb.border:CreateAnimationGroup()
    breathe:SetLooping("BOUNCE")
    local glowFade = breathe:CreateAnimation("Alpha")
    glowFade:SetFromAlpha(0.55)
    glowFade:SetToAlpha(1)
    glowFade:SetDuration(3)
    glowFade:SetSmoothing("IN_OUT")
    breathe:Play()
    orb.warn = orb:CreateTexture(nil, "BACKGROUND", nil, -1)
    orb.warn:SetPoint("TOPLEFT", orb, "TOPLEFT", -9, 9)
    orb.warn:SetPoint("BOTTOMRIGHT", orb, "BOTTOMRIGHT", 9, -9)
    orb.warn:SetTexture(MASK)
    orb.warn:SetBlendMode("ADD")
    orb.warn:Hide()
    orb.warnPulse = orb.warn:CreateAnimationGroup()
    orb.warnPulse:SetLooping("BOUNCE")
    local fade = orb.warnPulse:CreateAnimation("Alpha")
    fade:SetFromAlpha(0.7)
    fade:SetToAlpha(0.1)
    fade:SetDuration(0.8)
    local highlight = orb:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints(orb)
    highlight:SetTexture(MASK)
    highlight:SetVertexColor(1, 1, 1, 0.18)
    orb.count = orb:CreateFontString(nil, "OVERLAY", "NumberFontNormalLarge")
    orb.count:SetPoint("CENTER", orb, "BOTTOM", 0, 4)

    -- Trim badge (top right).
    local trim = CreateFrame("Button", nil, orb)
    trim:SetSize(20, 20)
    trim:SetPoint("CENTER", orb, "TOPRIGHT", -3, -3)
    trim:SetFrameLevel(orb:GetFrameLevel() + 5)
    trim:RegisterForClicks("LeftButtonUp")
    local trimBack = trim:CreateTexture(nil, "BACKGROUND")
    trimBack:SetAllPoints(trim)
    trimBack:SetTexture(MASK)
    trimBack:SetVertexColor(0.75, 0.12, 0.12, 1)
    trim.text = trim:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    trim.text:SetPoint("CENTER", trim, "CENTER", 0, 0)
    trim:SetScript("OnClick", function()
        if WarlockHudTrimShard then WarlockHudTrimShard() end
        launcher.UpdateCount()
    end)
    trim:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local shards = WarlockHudShards
        local p = Profile()
        local have = tonumber(shards and shards.GetCount and shards.GetCount()) or 0
        local keep = p and shards and shards.KeepCount and shards.KeepCount(p) or 0
        local bagSize = shards and shards.LargestSoulBag and shards.LargestSoulBag()
        local fromBag = p and p.shardKeepFromBag ~= false and bagSize
        local spare = math.max(0, have - keep)
        GameTooltip:SetText("Trim extra Soul Shards")
        GameTooltip:AddLine(string.format("You have %d. Keeping %d (%s).", have, keep,
            fromBag and "what your soul bag holds" or "your minimum"), 1, 1, 1, true)
        if spare > 0 then
            GameTooltip:AddLine(string.format("Click: trim (delete) one extra shard (%d extra). Works in combat.", spare),
                0.4, 1, 0.4, true)
        else
            GameTooltip:AddLine("Nothing extra to delete.", 0.4, 1, 0.4, true)
        end
        GameTooltip:AddLine("Deletes from your regular bags first, then the soul bag.", 0.7, 0.7, 0.7, true)
        GameTooltip:AddLine("Settings: Soul Shards page (how many to keep).", 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
    end)
    trim:SetScript("OnLeave", function() GameTooltip:Hide() end)
    trim:SetAlpha(0)
    trim:EnableMouse(false)
    orb.trim = trim

    -- Fix-its container: protected so the orb's snippet can swap it with
    -- the ring in combat.
    fixits = CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
    fixits:SetFrameStrata("MEDIUM")
    fixits:SetSize(1, 1)
    fixits:SetPoint("TOP", orb, "BOTTOM", 0, -8)
    -- Divider over the row: a rune band. A faint purple line with small
    -- glyphs along it (built in LayoutRunes); a slow glow runs across them.
    fixits.line = fixits:CreateTexture(nil, "ARTWORK")
    fixits.line:SetColorTexture(0.58, 0.42, 0.86, 0.3)
    fixits.runes = {}
    fixits:Hide()
    orb:SetFrameRef("fixits", fixits)
    -- Countdowns on pop-outs for buffs about to run out (text only, so it
    -- runs in combat too, from the end time noted before the fight).
    local tick = 0
    fixits:SetScript("OnUpdate", function(_, elapsed)
        ShimmerRunes(GetTime())
        tick = tick + elapsed
        if tick < 0.5 then return end
        tick = 0
        local now = GetTime()
        for _, button in pairs(fixitButtons) do
            if button.expiresAt and button:IsShown() then
                local left = button.expiresAt - now
                button.icon:SetDesaturated(left <= 0)
            end
        end
    end)

    -- Left-click toggles the ring (secure: works in combat).
    orb:SetAttribute("_onclick", [[
        if button ~= "LeftButton" or self:GetAttribute("whuddragged") then return end
        local ring = self:GetFrameRef("ring")
        if not ring or not self:GetAttribute("ringon") then return end
        local fix = self:GetFrameRef("fixits")
        if ring:IsShown() then
            -- Out of combat the ring shrinks and fades as it closes
            -- (WhudAnimateClose hides it at the end); in combat it just goes.
            if self:GetAttribute("animring") and not PlayerInCombat() then
                self:CallMethod("WhudAnimateClose")
                return
            end
            ring:Hide()
            for index = 1, 3 do
                local popup = self:GetFrameRef("popup" .. index)
                if popup then popup:Hide() end
            end
            if fix and self:GetAttribute("fixitson") then fix:Show() end
        else
            ring:Show()
        end
    ]])
    orb:HookScript("OnClick", function(_, mouse)
        if orb.dragged then
            -- The release that ends a drag is not a click.
        elseif mouse == "RightButton" and IsShiftKeyDown() then
            -- Shift-right-click goes straight to settings, like Warlock
            -- Kit's kit button.
            HideMenu()
            GameTooltip:Hide()
            if WarlockHudSettingsWindow then WarlockHudSettingsWindow.Open() end
        elseif mouse == "RightButton" then
            ToggleMenu()
        else
            HideMenu()
            GameTooltip:Hide()
        end
    end)
    -- Drag (left button) moves the orb out of combat unless its position
    -- is locked. The release that ends the drag must not also toggle the
    -- ring, so a flag (and an attribute the secure snippet reads) covers it.
    orb:SetScript("OnDragStart", function(self)
        local p = Profile()
        if InCombatLockdown() then
            Print("The orb can be moved after combat.")
            return
        end
        if p and p.launcherLocked then
            Print("The orb's position is locked. Unlock it in Settings > Shard Orb & Utility Bar.")
            return
        end
        HideMenu()
        GameTooltip:Hide()
        self.dragged = true
        self:SetAttribute("whuddragged", true)
        self.moving = true
        self:StartMoving()
    end)
    local function EndDrag(self)
        if not self.moving then return end
        self.moving = nil
        self:StopMovingOrSizing()
        -- StartMoving can leave the orb user-placed; the saved offsets are
        -- the only position source.
        if self.SetUserPlaced then pcall(self.SetUserPlaced, self, false) end
        if not InCombatLockdown() then
            SavePosition()
            if WarlockHudUtilityBar then WarlockHudUtilityBar.Refresh() end
            UpdateFixits()
        end
        local function Clear()
            self.dragged = nil
            if not InCombatLockdown() then self:SetAttribute("whuddragged", nil) end
        end
        if C_Timer and C_Timer.After then C_Timer.After(0.15, Clear) else Clear() end
    end
    orb:SetScript("OnDragStop", EndDrag)
    -- A release outside the orb doesn't always send OnDragStop.
    orb:HookScript("OnMouseUp", function(self) if self.moving then EndDrag(self) end end)
    orb:SetScript("OnEnter", function(self)
        if menu and menu:IsShown() then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local p = Profile()
        local count = WarlockHudShards and WarlockHudShards.GetCount()
        local keep = p and WarlockHudShards.KeepCount(p)
        GameTooltip:SetText("Soul Shards" .. (count and (": " .. count) or ""))
        if count and type(keep) == "number" and keep > 0 then
            GameTooltip:AddLine("Keeping " .. keep .. "; the red badge trims extras.", 0.8, 0.8, 0.8, true)
        end
        -- One line per mouse action, so each does exactly one thing.
        if self:GetAttribute("ringon") then
            GameTooltip:AddDoubleLine("Left-click", "Tool ring", 0.4, 1, 0.4, 1, 1, 1)
        end
        GameTooltip:AddDoubleLine("Right-click", "Windows menu", 0.4, 1, 0.4, 1, 1, 1)
        GameTooltip:AddDoubleLine("Shift-right-click", "Settings", 0.4, 1, 0.4, 1, 1, 1)
        if p and p.launcherLocked then
            GameTooltip:AddDoubleLine("Drag", "Locked", 0.4, 1, 0.4, 0.6, 0.6, 0.6)
        else
            GameTooltip:AddDoubleLine("Drag", "Move", 0.4, 1, 0.4, 1, 1, 1)
        end
        GameTooltip:Show()
    end)
    orb:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- Optional close timer (Utility Bar page, 0 = off): out of combat the
    -- ring closes that many seconds after the pointer leaves the orb, the
    -- ring and its lists.
    local away, check = 0, 0
    orb:SetScript("OnUpdate", function(self, elapsed)
        check = check + elapsed
        if check < 0.2 then return end
        local step = check
        check = 0
        if pending and not InCombatLockdown() then
            pending = false
            launcher.Refresh()
        end
        local ring = WarlockHudUtilityBar and WarlockHudUtilityBar.Anchor and WarlockHudUtilityBar.Anchor()
        local p = Profile()
        local limit = p and tonumber(p.orbAutoClose) or 0
        if limit <= 0 or not ring or not ring:IsShown() or InCombatLockdown()
            or not self:GetAttribute("ringon") then
            away = 0
            return
        end
        local over = self:IsMouseOver(6, -6, -6, 6) or ring:IsMouseOver()
        if not over then
            for _, child in ipairs({ ring:GetChildren() }) do
                if child:IsShown() and child:IsMouseOver(4, -4, -4, 4) then over = true; break end
            end
        end
        if not over then
            for _, popup in ipairs(WarlockHudUtilityBar.Popups and WarlockHudUtilityBar.Popups() or {}) do
                if popup:IsShown() and popup:IsMouseOver(4, -4, -4, 4) then over = true; break end
            end
        end
        if over then away = 0; return end
        away = away + step
        if away > limit then
            away = 0
            launcher.CloseRing()
        end
    end)
end

-- Ring animation (as Warlock Kit's kit opens and closes): out of combat
-- the ring grows in from the orb and fades in as it opens, and shrinks and
-- fades as it closes. In combat it opens and closes at once, since the
-- secure click can't wait for an animation. Utility Bar page: Animate the
-- ring.
local ringIn, ringOut
local function Animated()
    local p = Profile()
    return p ~= nil and p.orbRingAnimate ~= false
end

local function ScaleAnim(group, from, to, duration)
    local scale = group:CreateAnimation("Scale")
    if scale.SetScaleFrom then
        scale:SetScaleFrom(from, from)
        scale:SetScaleTo(to, to)
    elseif scale.SetFromScale then
        scale:SetFromScale(from, from)
        scale:SetToScale(to, to)
    else
        scale:SetScale(to / from, to / from)
    end
    scale:SetOrigin("CENTER", 0, 0)
    scale:SetDuration(duration)
    scale:SetSmoothing("OUT")
end

local function AlphaAnim(group, from, to, duration)
    local alpha = group:CreateAnimation("Alpha")
    alpha:SetFromAlpha(from)
    alpha:SetToAlpha(to)
    alpha:SetDuration(duration)
    alpha:SetSmoothing("OUT")
end

local CloseRingNow
local function SetupRingAnimation(ring)
    if ringIn or not ring or not ring.CreateAnimationGroup then return end
    ringIn = ring:CreateAnimationGroup()
    ScaleAnim(ringIn, 0.6, 1, 0.18)
    AlphaAnim(ringIn, 0, 1, 0.18)
    ringOut = ring:CreateAnimationGroup()
    ScaleAnim(ringOut, 1, 0.6, 0.14)
    AlphaAnim(ringOut, 1, 0, 0.14)
    ringOut:SetScript("OnFinished", function()
        ring:SetAlpha(1)
        if InCombatLockdown() then return end -- (combat came first: it stays open)
        CloseRingNow()
    end)
    ring:HookScript("OnShow", function()
        if ringOut:IsPlaying() then ringOut:Stop() end
        ring:SetAlpha(1)
        if InCombatLockdown() or not Animated() or not RingOn() or RingFixed() then return end
        ringIn:Stop()
        ringIn:Play()
    end)
    -- The orb's secure click calls this out of combat to close the ring.
    orb.WhudAnimateClose = function() launcher.CloseRing() end
end

-- Out of combat: close the ring and show the pop-outs again (animated,
-- unless instant or Animate the ring is off).
function launcher.CloseRing(instant)
    if InCombatLockdown() then return end
    local ring = WarlockHudUtilityBar and WarlockHudUtilityBar.Anchor and WarlockHudUtilityBar.Anchor()
    if not instant and ringOut and ring and ring:IsShown() and Animated() and RingOn() and not RingFixed() then
        if not ringOut:IsPlaying() then
            if ringIn:IsPlaying() then ringIn:Stop() end
            for _, popup in ipairs(WarlockHudUtilityBar.Popups and WarlockHudUtilityBar.Popups() or {}) do
                popup:Hide()
            end
            ringOut:Play()
        end
        return
    end
    CloseRingNow()
end

CloseRingNow = function()
    if InCombatLockdown() then return end
    local ring = WarlockHudUtilityBar and WarlockHudUtilityBar.Anchor and WarlockHudUtilityBar.Anchor()
    if ring and RingOn() and not RingFixed() then
        ring:Hide()
        for _, popup in ipairs(WarlockHudUtilityBar.Popups and WarlockHudUtilityBar.Popups() or {}) do
            popup:Hide()
        end
    end
    UpdateFixits()
end

-- Esc used to close the open ring through a stand-in frame in
-- UISpecialFrames. It no longer does: the stand-in is never listed or shown.
local escProxy, escHooked
local function SyncEsc()
    if not escProxy then return end
    local ring = WarlockHudUtilityBar and WarlockHudUtilityBar.Anchor and WarlockHudUtilityBar.Anchor()
    -- Esc no longer closes the ring (Daniel: the tools stay out); the
    -- stand-in stays hidden so Esc goes straight to the game.
    local want = false
    if want ~= escProxy:IsShown() then
        escProxy.syncing = true
        escProxy:SetShown(want)
        escProxy.syncing = nil
    end
end

local function HookEsc(ring)
    if escHooked or not ring then return end
    escHooked = true
    escProxy = CreateFrame("Frame", "WarlockHudRingEscProxy", UIParent)
    escProxy:Hide()
    escProxy:SetScript("OnHide", function(self)
        if self.syncing or InCombatLockdown() then return end
        launcher.CloseRing()
    end)
    ring:HookScript("OnShow", SyncEsc)
    ring:HookScript("OnHide", SyncEsc)
    local events = CreateFrame("Frame")
    events:RegisterEvent("PLAYER_REGEN_DISABLED")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" then
            escProxy.syncing = true
            escProxy:Hide()
            escProxy.syncing = nil
        else
            SyncEsc()
        end
    end)
    SyncEsc()
end

-- The Utility Bar calls this when it enters or leaves ring mode.
-- The ring's open or closed state is kept between sessions (/reload,
-- logout, restart), per character, for a ring that opens on click. It is
-- noted whenever the ring opens or closes after login (a secure click in
-- combat too: the note is plain Lua), and put back once at login.
local ringTracking, ringRestored = false, false
local function RingStateTable()
    if type(WarlockHudDB) ~= "table" then return nil end
    if type(WarlockHudDB.ringOpen) ~= "table" then WarlockHudDB.ringOpen = {} end
    return WarlockHudDB.ringOpen
end
local function CharacterKey()
    -- UnitFullName can leave the realm out early in login, which gave the
    -- same character two keys; the realm name is always there.
    local name = UnitName("player") or "?"
    return name .. "-" .. (GetRealmName and GetRealmName() or "")
end
local function SavedOpen()
    local states = RingStateTable()
    if not states then return nil end
    local key = CharacterKey()
    local open = states[key]
    if open == nil then
        -- Builds bars120-133 could save under "Name-" with no realm.
        open = states[(UnitName("player") or "?") .. "-"]
        if open ~= nil then states[key] = open end
    end
    return open
end
local function NoteRing(open)
    if not ringTracking or not RingOn() or RingFixed() then return end
    -- Only a real open or close counts: the Utility Bar switching modes,
    -- or the ring vanishing with its parent (logout, loading screens,
    -- hidden UI), is not the player closing it.
    local bar = WarlockHudUtilityBar
    if bar and bar.switching then return end
    local ring = bar and bar.Anchor and bar.Anchor()
    if not open and ring and ring:IsShown() then return end
    local states = RingStateTable()
    if states then states[CharacterKey()] = open and true or false end
end
-- The Utility Bar asks this when it enters ring mode, so the ring comes
-- back the way it was left instead of always starting closed.
function launcher.WantRingOpen()
    if not RingOn() or RingFixed() or not orb or not orb:IsShown() then return false end
    return SavedOpen() == true
end
local function RestoreRing(ring)
    if ringRestored or not ring or InCombatLockdown() then return end
    if not RingOn() or RingFixed() or not orb:IsShown() then return end
    ringRestored = true
    local open = SavedOpen()
    if open == true and not ring:IsShown() then
        ring:Show()
    elseif open == false and ring:IsShown() then
        ring:Hide()
    end
    if not ring.whudStateHooked then
        ring.whudStateHooked = true
        ring:HookScript("OnShow", function() NoteRing(true) end)
        ring:HookScript("OnHide", function() NoteRing(false) end)
    end
    ringTracking = true
end

function launcher.RingChanged()
    if not orb or InCombatLockdown() then
        pending = true
        return
    end
    local bar = WarlockHudUtilityBar
    local ring = bar and bar.Anchor and bar.Anchor()
    local header = bar and bar.Header and bar.Header()
    if ring then
        orb:SetFrameRef("ring", ring)
        HookEsc(ring)
        SetupRingAnimation(ring)
    end
    if header then
        header:SetFrameRef("fixits", fixits)
        for index, popup in ipairs(bar.Popups and bar.Popups() or {}) do
            orb:SetFrameRef("popup" .. index, popup)
        end
    end
    -- With the ring kept open the orb's left-click has nothing to toggle.
    orb:SetAttribute("ringon", RingOn() and not RingFixed() and orb:IsShown() or nil)
    orb:SetAttribute("animring", Animated() or nil)
    SyncEsc()
    RestoreRing(ring)
    UpdateFixits()
end

function launcher.Orb() return orb end
function launcher.Fixits() return fixits end

function launcher.Refresh()
    if InCombatLockdown() then
        pending = true
        launcher.UpdateCount()
        return
    end
    local p = Profile()
    local show = p and p.launcherEnabled ~= false
        and (not WarlockHudAPI.IsAddonEnabled or WarlockHudAPI.IsAddonEnabled())
    if not show then
        if orb then orb:Hide() end
        if fixits then fixits:Hide() end
        HideMenu()
        if WarlockHudUtilityBar and WarlockHudUtilityBar.Refresh then WarlockHudUtilityBar.Refresh() end
        RelayoutMissingBar()
        return
    end
    if not orb then Create() end
    local size = p.orbSize or 42
    orb:SetSize(size, size)
    orb.count:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", math.max(11, math.floor(size * 0.36)), "OUTLINE")
    Place()
    orb:Show()
    launcher.UpdateCount()
    -- The Utility Bar lays its ring out around the orb, then calls
    -- RingChanged when its mode changes; set the refs either way.
    if WarlockHudUtilityBar and WarlockHudUtilityBar.Refresh then WarlockHudUtilityBar.Refresh() end
    launcher.RingChanged()
    RelayoutMissingBar()
end

function launcher.ResetPosition()
    local p = Profile()
    if p then p.launcherX, p.launcherY = nil, nil end
    launcher.Refresh()
end

-- Summon queue changes: the pop-out (out of combat) and the Ritual glow.
function WarlockHudSummonWaitingChanged()
    if WarlockHudUtilityBar and WarlockHudUtilityBar.UpdateSummonGlow then
        WarlockHudUtilityBar.UpdateSummonGlow()
    end
    UpdateFixits()
end

-- Mounting, dying, flights, swimming and resting have no one event on
-- every client, so a light check (out of combat, twice a second) redoes
-- the row when one of them changes.
do
    local last, wait = nil, 0
    local watch = CreateFrame("Frame")
    watch:SetScript("OnUpdate", function(_, elapsed)
        wait = wait + elapsed
        if wait < 0.5 then return end
        wait = 0
        if not orb or InCombatLockdown() then return end
        local p = Profile()
        local now = tostring(Quiet(p)) .. tostring(BreathMissing(p))
        if now ~= last then
            last = now
            UpdateFixits()
        end
    end)
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("BAG_UPDATE_DELAYED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
-- Bag types can read as unknown at login and after loading screens, and
-- nothing in the bags changes to send BAG_UPDATE_DELAYED, so recheck the
-- count on these too and again a few seconds after entering the world.
events:RegisterEvent("PLAYER_ENTERING_WORLD")
pcall(events.RegisterEvent, events, "BAG_CONTAINER_UPDATE")
pcall(events.RegisterUnitEvent, events, "UNIT_INVENTORY_CHANGED", "player")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        if C_Timer and C_Timer.After then C_Timer.After(0, launcher.Refresh) else launcher.Refresh() end
    elseif event == "PLAYER_ENTERING_WORLD" then
        launcher.UpdateCount()
        if C_Timer and C_Timer.After then
            C_Timer.After(2, launcher.UpdateCount)
            C_Timer.After(6, launcher.UpdateCount)
        end
    elseif event == "BAG_UPDATE_DELAYED" or event == "BAG_CONTAINER_UPDATE"
        or event == "UNIT_INVENTORY_CHANGED" then
        launcher.UpdateCount()
    elseif pending then
        pending = false
        launcher.Refresh()
    end
end)
