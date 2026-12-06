-- Shard orb: a round Soul Shard button you can place anywhere on the
-- screen. It shows your shard count (red when low, amber when too many) and
-- a trim badge when you carry more than you keep.
--   Left-click: fans the Utility Bar out in a ring around the orb (a secure
--     snippet, so it opens and closes in combat too). The ring stays open
--     until you click the orb again, press its key binding, press Esc (out
--     of combat), or the optional close timer runs out. With the Utility Bar
--     set to "row" or turned off, left-click opens the windows menu.
--   Right-click: menu of Warlock HUD windows.
--   Drag: move (out of combat, unless locked in General settings).
-- Fix-it pop-outs sit under the orb while the ring is closed: one button
-- for each missing armor, demon, Healthstone, Soulstone or Soul Link, and
-- Ritual of Summoning while someone waits; a second row for missing
-- consumes you carry (food, flask, elixirs, oils). Only things you can fix
-- yourself; other players' buffs are left out. They are secure buttons
-- updated out of combat from the combined missing bar's answers (no aura
-- scans), and while they are on that bar stays empty.
WarlockHudLauncher = {}

local launcher = WarlockHudLauncher
local GOLD = { 1, 0.82, 0.2 }
local FEL = { 0.58, 0.51, 0.79 }
local DEFAULT_X, DEFAULT_Y = -330, -170
local MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local FIXIT_KEYS = { "armor", "demon", "healthstone", "soulstone", "soullink" }
local FIXIT_TITLES = { armor = "Armor missing", demon = "Demon missing",
    healthstone = "No Healthstone", soulstone = "No Soulstone", soullink = "Soul Link off",
    summon = "Summon waiting" }
local orb, menu, fixits
local fixitButtons = {}
local pending = false

local function Profile()
    return WarlockHudAPI and WarlockHudAPI.GetProfile and WarlockHudAPI.GetProfile() or nil
end

local function Print(text)
    print("|cff9482c9Warlock HUD:|r " .. text)
end

local function RingOn()
    local p = Profile()
    local bar = WarlockHudUtilityBar
    return p ~= nil and p.utilityBarStyle ~= "row" and p.utilityBarEnabled ~= false
        and bar and bar.Anchor and bar.Anchor() ~= nil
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
    { text = "Multi-Target DoTs", run = function()
        if InCombatLockdown() then
            Print("The Multi-Target window can be shown or hidden after combat.")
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
    { text = "Settings", run = function()
        if WarlockHudSettingsWindow then WarlockHudSettingsWindow.Open() end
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
    title:SetText("WARLOCK HUD")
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
    -- No shard warning: a gold pulse while something is about to run out.
    local expiringPulse = launcher.expiring and p and p.expiryPulse ~= false
    if state == "NORMAL" and expiringPulse then
        orb.warn:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 1)
        orb.warn:Show()
        if not orb.warnPulse:IsPlaying() then orb.warnPulse:Play() end
    elseif state == "NORMAL" then orb.warnPulse:Stop(); orb.warn:Hide()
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
    back:SetVertexColor(key == "summon" and 0.3 or 1, key == "summon" and 1 or 0.3,
        key == "summon" and 0.4 or 0.25, 1)
    button.back = back
    -- Countdown for a buff about to run out.
    button.timer = button:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    button.timer:SetPoint("CENTER", button, "CENTER", 0, 0)
    button.timer:SetTextColor(1, 0.85, 0.3)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetAllPoints(button)
    Round(button.icon, button)
    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints(button)
    highlight:SetTexture(MASK)
    highlight:SetVertexColor(1, 1, 1, 0.2)
    button.badge = button:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    button.badge:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 2, -2)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local names = WarlockHudAPI and WarlockHudAPI.MissingNames or {}
        if self.expiresAt then
            local left = math.max(0, self.expiresAt - GetTime())
            GameTooltip:SetText((names[key] or FIXIT_TITLES[key] or key):gsub(" missing$", "")
                .. " runs out in " .. WarlockHudExpiring.Format(left))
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

local function UpdateFixits()
    if not orb or not fixits then return end
    if InCombatLockdown() then
        pending = true
        return
    end
    local p = Profile()
    local api = WarlockHudAPI
    local on = p and p.orbFixits ~= false and orb:IsShown()
    local header = WarlockHudUtilityBar and WarlockHudUtilityBar.Header and WarlockHudUtilityBar.Header()
    if header then header:SetAttribute("fixitson", on or nil) end
    orb:SetAttribute("fixitson", on or nil)
    local shown, extra = {}, {}
    if on then
        local states = api.MissingStates and api.MissingStates() or {}
        for _, key in ipairs(FIXIT_KEYS) do
            local action = states[key] and api.MissingBarAction(key)
            if action then shown[#shown + 1] = { key = key, action = action } end
        end
        -- Consumes, in the bar's order, only when one is in your bags.
        local consume = {}
        for _, key in ipairs(api.ConsumeKeys or {}) do consume[key] = true end
        for _, key in ipairs(api.MissingList and api.MissingList() or {}) do
            local action = consume[key] and api.MissingBarAction(key)
            if action then extra[#extra + 1] = { key = key, action = action } end
        end

        local queue = WarlockHudGetSummonQueue and WarlockHudGetSummonQueue() or {}
        local ritual = #queue > 0 and p.summonQueueEnabled ~= false
            and api.HighestKnownSpell({ "Ritual of Summoning" })
        if ritual then
            shown[#shown + 1] = { key = "summon", badge = #queue,
                action = { type = "spell", spell = ritual, label = "Cast Ritual of Summoning on your target" } }
        end
    end
    for _, button in pairs(fixitButtons) do button:Hide() end
    -- A row centred under the orb, or above it when the orb is low on the
    -- screen.
    local size, gap = FixitSize(), 6
    local _, y = orb:GetCenter()
    local below = not y or y > UIParent:GetHeight() * 0.3
    -- Warlock fixes on the first row, consumes on the next (seven a row).
    local rows = {}
    if #shown > 0 then rows[#rows + 1] = shown end
    for index = 1, #extra, 7 do
        local row = {}
        for i = index, math.min(#extra, index + 6) do row[#row + 1] = extra[i] end
        rows[#rows + 1] = row
    end
    local widest = 0
    for _, row in ipairs(rows) do widest = math.max(widest, #row) end
    local total = widest * size + math.max(0, widest - 1) * gap
    fixits:ClearAllPoints()
    fixits:SetSize(math.max(1, total), math.max(1, #rows * size + math.max(0, #rows - 1) * gap))
    -- With a pinned row out, the pop-outs sit past it.
    local pinned = WarlockHudUtilityBar and WarlockHudUtilityBar.Pinned and WarlockHudUtilityBar.Pinned()
    if pinned and pinned:IsShown() and (pinned.count or 0) > 0 then
        if below then fixits:SetPoint("TOP", pinned, "BOTTOM", 0, -4)
        else fixits:SetPoint("BOTTOM", pinned, "TOP", 0, 4) end
    elseif below then fixits:SetPoint("TOP", orb, "BOTTOM", 0, -8)
    else fixits:SetPoint("BOTTOM", orb, "TOP", 0, 8) end
    for rowIndex, row in ipairs(rows) do
        -- Rows run away from the orb and are centred.
        local rowW = #row * size + math.max(0, #row - 1) * gap
        local offsetY = (rowIndex - 1) * (size + gap)
        for index, entry in ipairs(row) do
            local button = fixitButtons[entry.key] or MakeFixit(entry.key)
            ApplyFixit(button, entry.action)
            button.badge:SetText(entry.badge or "")
            button.expiresAt = entry.expiresAt
            if entry.expiresAt then button.back:SetVertexColor(1, 0.7, 0.1, 1)
            else
                button.back:SetVertexColor(entry.key == "summon" and 0.3 or 1,
                    entry.key == "summon" and 1 or 0.3, entry.key == "summon" and 0.4 or 0.25, 1)
                button.timer:SetText("")
            end
            button:SetSize(size, size)
            button:ClearAllPoints()
            local x = (total - rowW) / 2 + (index - 1) * (size + gap)
            if below then button:SetPoint("TOPLEFT", fixits, "TOPLEFT", x, -offsetY)
            else button:SetPoint("BOTTOMLEFT", fixits, "BOTTOMLEFT", x, offsetY) end
            button:Show()
        end
    end
    -- Hidden while the ring is open; the orb's click swaps the two.
    local ring = WarlockHudUtilityBar and WarlockHudUtilityBar.Anchor and WarlockHudUtilityBar.Anchor()
    local ringOpen = RingOn() and ring and ring:IsShown()
    fixits:SetShown(on and #rows > 0 and not ringOpen or false)
end
WarlockHudFixitsChanged = UpdateFixits

---------------------------------------------------------------------------
-- Expiring soon: small icons on the orb's rim, each with a gold ring that
-- drains as the buff runs out (a native cooldown swipe over the warning
-- window). The icons are plain frames, so they can come and go in combat;
-- a secure click layer on top renews the buff, set out of combat only.
---------------------------------------------------------------------------
-- Up to six, spread evenly around the rim, the first on the left and the
-- rest clockwise.
local SAT_ANGLES = { 1, 2, 3, 4, 5, 6 }
local sats, satClicks, satHolder = {}, {}, nil
local satClickHolder

local function SatSize()
    local p = Profile()
    return math.max(16, math.floor((p and p.orbSize or 42) * 0.46))
end

local function SatTexture(key, action)
    if action and action.itemID and C_Item and C_Item.GetItemIconByID then
        return C_Item.GetItemIconByID(action.itemID)
    elseif action and action.spell and C_Spell and C_Spell.GetSpellTexture then
        return C_Spell.GetSpellTexture(action.spell)
    end
    for _, effect in ipairs(WarlockHudPlayerEffects and WarlockHudPlayerEffects.Consumables or {}) do
        if effect.key == key and effect.itemID and C_Item and C_Item.GetItemIconByID then
            return C_Item.GetItemIconByID(effect.itemID)
        end
    end
    if key == "armor" and C_Spell and C_Spell.GetSpellTexture then return C_Spell.GetSpellTexture(706) end
    return 134400
end

local function SatTooltip(self)
    if not self.key then return end
    local names = WarlockHudAPI and WarlockHudAPI.MissingNames or {}
    local left = math.max(0, (self.endsAt or 0) - GetTime())
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText((names[self.key] or self.key) .. " runs out in " .. WarlockHudExpiring.Format(left))
    if self.action then
        GameTooltip:AddLine("Click: " .. (self.action.label or "renew it") .. (InCombatLockdown()
            and " (after combat)" or ""), 0.4, 1, 0.4, true)
    else
        GameTooltip:AddLine("Nothing in your bags to renew it.", 1, 0.5, 0.5, true)
    end
    GameTooltip:Show()
end

local function MakeSat()
    local sat = CreateFrame("Frame", nil, satHolder)
    sat:EnableMouse(true)
    -- The gold ring: a round cooldown swipe slightly larger than the icon;
    -- the gold part is the time left and shrinks to nothing at expiry.
    sat.ring = CreateFrame("Cooldown", nil, sat, "CooldownFrameTemplate")
    sat.ring:SetAllPoints(sat)
    sat.ring:SetDrawBling(false)
    sat.ring:SetDrawEdge(false)
    if sat.ring.SetSwipeTexture then sat.ring:SetSwipeTexture(MASK) end
    sat.ring:SetSwipeColor(GOLD[1], GOLD[2], GOLD[3], 1)
    if sat.ring.SetHideCountdownNumbers then sat.ring:SetHideCountdownNumbers(true) end
    local face = CreateFrame("Frame", nil, sat)
    face:SetPoint("TOPLEFT", sat, "TOPLEFT", 3, -3)
    face:SetPoint("BOTTOMRIGHT", sat, "BOTTOMRIGHT", -3, 3)
    face:SetFrameLevel(sat.ring:GetFrameLevel() + 2)
    local back = face:CreateTexture(nil, "BACKGROUND")
    back:SetPoint("TOPLEFT", face, "TOPLEFT", -1, 1)
    back:SetPoint("BOTTOMRIGHT", face, "BOTTOMRIGHT", 1, -1)
    back:SetTexture(MASK)
    back:SetVertexColor(0, 0, 0, 1)
    sat.icon = face:CreateTexture(nil, "ARTWORK")
    sat.icon:SetAllPoints(face)
    sat.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    Round(sat.icon, face)
    sat:SetScript("OnEnter", SatTooltip)
    sat:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return sat
end

local function MakeSatClick()
    local button = CreateFrame("Button", nil, satClickHolder, "SecureActionButtonTemplate")
    button:RegisterForClicks("AnyUp", "AnyDown")
    button:SetFrameStrata("MEDIUM")
    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints(button)
    highlight:SetTexture(MASK)
    highlight:SetVertexColor(1, 1, 1, 0.2)
    button:SetScript("OnEnter", SatTooltip)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    button:Hide()
    return button
end

local function UpdateSatellites()
    if not orb then return end
    if not satHolder then
        satHolder = CreateFrame("Frame", nil, orb)
        satHolder:SetAllPoints(orb)
        satHolder:SetFrameLevel(orb:GetFrameLevel() + 3)
    end
    if not satClickHolder then
        if InCombatLockdown() then pending = true return end
        -- Protected, so the orb's snippet can hide the click layer when the
        -- ring opens in combat.
        satClickHolder = CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
        satClickHolder:SetFrameStrata("MEDIUM")
        satClickHolder:SetAllPoints(orb)
        orb:SetFrameRef("satclicks", satClickHolder)
    end
    local p = Profile()
    local list = WarlockHudExpiring and WarlockHudExpiring.List() or {}
    local keys = {}
    if p and p.expiryEnabled ~= false and orb:IsShown() then
        for key in pairs(list) do keys[#keys + 1] = key end
        table.sort(keys, function(a, b) return list[a] < list[b] end)
    end
    local api = WarlockHudAPI
    local size = SatSize() + 6
    local radius = orb:GetWidth() / 2 + size / 2 - 2
    local window = WarlockHudExpiring and WarlockHudExpiring.Window() or 300
    local combat = InCombatLockdown()
    for index = 1, #SAT_ANGLES do
        local key = keys[index]
        local sat = sats[index]
        if key and not sat then sat = MakeSat(); sats[index] = sat end
        if sat then
            if key then
                local angle = math.rad(180 - (index - 1) * 360 / math.min(#keys, #SAT_ANGLES))
                local x, y = math.cos(angle) * radius, math.sin(angle) * radius
                local endsAt = WarlockHudExpiring.EndTime(key) or GetTime()
                local action = api and api.MissingBarAction and api.MissingBarAction(key)
                sat.key, sat.endsAt, sat.action = key, endsAt, action
                sat:SetSize(size, size)
                sat:ClearAllPoints()
                sat:SetPoint("CENTER", orb, "CENTER", x, y)
                sat.icon:SetTexture(SatTexture(key, action))
                sat.icon:SetDesaturated(action == nil)
                sat.ring:SetCooldown(endsAt - window, window)
                sat:Show()
                -- Click layer: out of combat only (secure attributes).
                if not combat then
                    local click = satClicks[index] or MakeSatClick()
                    satClicks[index] = click
                    click.key, click.endsAt, click.action = key, endsAt, action
                    click:SetAttribute("type", action and action.type or nil)
                    click:SetAttribute("spell", action and action.spell or nil)
                    click:SetAttribute("item", action and action.item or nil)
                    click:SetAttribute("macrotext", action and action.macrotext or nil)
                    click:SetSize(size, size)
                    click:ClearAllPoints()
                    click:SetPoint("CENTER", orb, "CENTER", x, y)
                    click:SetFrameLevel(orb:GetFrameLevel() + 8)
                    click:SetShown(action ~= nil)
                end
            else
                sat.key = nil
                sat:Hide()
                if not combat and satClicks[index] then satClicks[index]:Hide() end
            end
        end
    end
    if combat then pending = true end
    -- Out of the way while the tool ring is open.
    local ring = WarlockHudUtilityBar and WarlockHudUtilityBar.Anchor and WarlockHudUtilityBar.Anchor()
    local ringOpen = RingOn() and ring and ring:IsShown()
    satHolder:SetShown(not ringOpen)
    if not combat then satClickHolder:SetShown(not ringOpen) end
end
launcher.UpdateSatellites = UpdateSatellites

-- Expiring module: something entered or left the warning window.
function launcher.ExpiringChanged(any)
    launcher.expiring = any and true or nil
    launcher.UpdateCount()
    UpdateSatellites()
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
        GameTooltip:SetText("Trim Soul Shards")
        GameTooltip:AddLine("Click: destroy one shard above your keep count, regular bags first. Works in combat.",
            1, 1, 1, true)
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
    fixits:Hide()
    orb:SetFrameRef("fixits", fixits)
    -- Countdowns on pop-outs for buffs about to run out (text only, so it
    -- runs in combat too, from the end time noted before the fight).
    local tick = 0
    fixits:SetScript("OnUpdate", function(_, elapsed)
        tick = tick + elapsed
        if tick < 0.5 then return end
        tick = 0
        local now = GetTime()
        for _, button in pairs(fixitButtons) do
            if button.expiresAt and button:IsShown() then
                local left = button.expiresAt - now
                button.timer:SetText(left > 0 and WarlockHudExpiring.Format(left) or "")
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
        local sats = self:GetFrameRef("satclicks")
        if ring:IsShown() then
            ring:Hide()
            for index = 1, 3 do
                local popup = self:GetFrameRef("popup" .. index)
                if popup then popup:Hide() end
            end
            if fix and self:GetAttribute("fixitson") then fix:Show() end
            if sats then sats:Show() end
        else
            ring:Show()
            if fix then fix:Hide() end
            if sats then sats:Hide() end
        end
    ]])
    orb:HookScript("OnClick", function(_, mouse)
        if orb.dragged then
            -- The release that ends a drag is not a click.
        elseif mouse == "RightButton" then
            ToggleMenu()
        elseif not orb:GetAttribute("ringon") then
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
            Print("The orb's position is locked. Unlock it in Settings > General > Shard orb.")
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
            GameTooltip:AddDoubleLine("Right-click", "Windows menu", 0.4, 1, 0.4, 1, 1, 1)
        else
            GameTooltip:AddDoubleLine("Click", "Windows menu", 0.4, 1, 0.4, 1, 1, 1)
        end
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

-- Out of combat: close the ring and show the pop-outs again.
function launcher.CloseRing()
    if InCombatLockdown() then return end
    local ring = WarlockHudUtilityBar and WarlockHudUtilityBar.Anchor and WarlockHudUtilityBar.Anchor()
    if ring and RingOn() then
        ring:Hide()
        for _, popup in ipairs(WarlockHudUtilityBar.Popups and WarlockHudUtilityBar.Popups() or {}) do
            popup:Hide()
        end
    end
    UpdateFixits()
end

-- Esc closes the open ring out of combat: a plain frame in UISpecialFrames
-- stands in for the protected ring, shown while the ring is open. It is
-- hidden in combat so Esc still reaches the game menu there.
local escProxy, escHooked
local function SyncEsc()
    if not escProxy then return end
    local ring = WarlockHudUtilityBar and WarlockHudUtilityBar.Anchor and WarlockHudUtilityBar.Anchor()
    local want = ring and ring:IsShown() and RingOn() and not InCombatLockdown() or false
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
    tinsert(UISpecialFrames, "WarlockHudRingEscProxy")
    escProxy:SetScript("OnHide", function(self)
        if self.syncing or InCombatLockdown() then return end
        launcher.CloseRing()
    end)
    ring:HookScript("OnShow", SyncEsc)
    ring:HookScript("OnHide", SyncEsc)
    -- Rim icons step aside while the ring is open (plain frames: fine in
    -- combat).
    ring:HookScript("OnShow", function()
        if satHolder and RingOn() then satHolder:Hide() end
        if satClickHolder and RingOn() and not InCombatLockdown() then satClickHolder:Hide() end
    end)
    ring:HookScript("OnHide", function()
        if satHolder then satHolder:Show() end
        if satClickHolder and not InCombatLockdown() then satClickHolder:Show() end
    end)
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
    end
    if header then
        header:SetFrameRef("fixits", fixits)
        for index, popup in ipairs(bar.Popups and bar.Popups() or {}) do
            orb:SetFrameRef("popup" .. index, popup)
        end
    end
    orb:SetAttribute("ringon", RingOn() and orb:IsShown() or nil)
    UpdateFixits()
end

function launcher.Orb() return orb end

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
        if satClickHolder then satClickHolder:Hide() end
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
    UpdateSatellites()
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

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("BAG_UPDATE_DELAYED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        if C_Timer and C_Timer.After then C_Timer.After(0, launcher.Refresh) else launcher.Refresh() end
    elseif event == "BAG_UPDATE_DELAYED" then
        launcher.UpdateCount()
    elseif pending then
        pending = false
        launcher.Refresh()
    end
end)
