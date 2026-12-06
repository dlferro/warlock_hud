-- Utility bar: clickable warlock tools, either as an always-visible row or
-- (utilityBarStyle "orb", the default) as a ring that fans out around the
-- shard orb (Utility/Warlock_Hud_Launcher.lua). Shards trims one extra
-- shard; Demon, Buffs and Stones each cast their main action on click and
-- open a drawer of choices on hover out of combat, or on right-click at any
-- time (secure snippets show the drawer, so it works in combat). The last
-- drawer pick becomes the button's main action. Actions come from the
-- combined-bar code in Warlock_Hud.lua through WarlockHudAPI.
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

local anchor, mover, header
local buttons = {}
local pendingRefresh = false
local currentMode
local DRAWER_KEYS = { "demon", "buffs", "stones" }

local function OrbMode()
    local p = api and api.GetProfile and api.GetProfile()
    local orb = WarlockHudLauncher and WarlockHudLauncher.Orb and WarlockHudLauncher.Orb()
    return p ~= nil and p.utilityBarStyle ~= "row" and orb ~= nil and orb:IsShown(), orb
end
bar.OrbMode = OrbMode

local function Profile() return api and api.GetProfile and api.GetProfile() end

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

-- In the ring each button's drawer opens away from the orb: up, down, left
-- or right, whichever side the button sits on.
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
    GameTooltip:AddLine(action and ("Click: " .. action.label)
        or "Nothing to click: not learned or none in your bags.", 0.4, 1, 0.4, true)
    if button.popup then
        GameTooltip:AddLine("Right-click (also in combat) or hover: more choices. Your pick becomes the click.",
            1, 1, 1, true)
    end
    GameTooltip:Show()
end

local function MakeIconButton(parent, secure, fallbackTexture)
    local button = CreateFrame("Button", nil, parent,
        secure and "SecureActionButtonTemplate" or nil)
    button:SetSize(Size(), Size())
    -- Secure buttons filter down/up themselves; a plain button would fire twice.
    if secure then button:RegisterForClicks("AnyUp", "AnyDown")
    else button:RegisterForClicks("LeftButtonUp") end
    local background = button:CreateTexture(nil, "BACKGROUND")
    background:SetPoint("TOPLEFT", button, "TOPLEFT", -1, 1)
    background:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 1, -1)
    background:SetColorTexture(0, 0, 0, 1)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints(button)
    icon:SetTexCoord(CROP, 1 - CROP, CROP, 1 - CROP)
    icon:SetTexture(fallbackTexture)
    button.icon = icon
    button.fallbackTexture = fallbackTexture
    -- Spell cooldown swipe, drawn natively from the game's duration object.
    local cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
    cooldown:SetAllPoints(button)
    cooldown:SetDrawBling(false)
    cooldown:SetDrawEdge(false)
    button.cooldown = cooldown
    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints(button)
    highlight:SetColorTexture(1, 1, 1, 0.15)
    return button
end

-- A popup of secure choice buttons above owner. entries(): list of
-- { action, title } for the choices that are available right now.
local popups = {}

-- Out of combat: where the drawer sits for its owner's current place.
local function PlacePopup(popup, owner)
    popup:ClearAllPoints()
    local side = Outward(owner)
    if side == "DOWN" then popup:SetPoint("TOP", owner, "BOTTOM", 0, -1)
    elseif side == "LEFT" then popup:SetPoint("RIGHT", owner, "LEFT", -1, 0)
    elseif side == "RIGHT" then popup:SetPoint("LEFT", owner, "RIGHT", 1, 0)
    else popup:SetPoint("BOTTOM", owner, "TOP", 0, 1) end
end

local function MakePopup(owner, entries, onPick)
    -- Protected, so the right-click snippet can show it in combat.
    local popup = CreateFrame("Frame", nil, owner, "SecureHandlerBaseTemplate")
    popup:SetPoint("BOTTOM", owner, "TOP", 0, 1)
    popup:SetFrameStrata("DIALOG")
    local background = popup:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints(popup)
    background:SetColorTexture(0, 0, 0, 0.75)
    popup.choices = {}
    function popup.Refresh()
        local list = entries()
        for index = #popup.choices + 1, #list do
            local choice = MakeIconButton(popup, true)
            choice:SetScript("OnEnter", function(self) ShowTooltip(self, self.title or "", popup) end)
            choice:SetScript("OnLeave", function() GameTooltip:Hide() end)
            choice:SetScript("PostClick", function(self)
                if onPick then onPick(self) end
                if self.keepOpen then return end
                -- The secure wrap below closes the drawer (and the ring);
                -- the new pick is applied now, or after combat.
                bar.Refresh()
            end)
            -- Closes the drawer after a cast, in combat too; also the ring
            -- when "Close after a cast" is on.
            SecureHandlerWrapScript(choice, "OnClick", header, [[ return nil, true ]], [[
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
                Apply(choice, entry.action)
                choice:ClearAllPoints()
                choice:SetSize(Size(), Size())
                choice:SetPoint("LEFT", popup, "LEFT", 2 + (index - 1) * (Size() + SPACING), 0)
                choice:Show()
            else
                choice:Hide()
            end
        end
        popup:SetSize(math.max(1, #list) * (Size() + SPACING) + 2, Size() + 4)
        popup.count = #list
        PlacePopup(popup, owner)
    end
    -- Stay open while the cursor crosses to the popup; close shortly after
    -- the mouse leaves both.
    local awayFor = 0
    popup:SetScript("OnShow", function() awayFor = 0 end)
    popup:SetScript("OnUpdate", function(self, elapsed)
        if InCombatLockdown() then return end
        if owner:IsMouseOver(8, -4, -4, 4) or self:IsMouseOver(8, -8, -8, 8) then
            awayFor = 0
            return
        end
        awayFor = awayFor + elapsed
        if awayFor > 0.4 then self:Hide() end
    end)
    popup:Hide()
    popups[#popups + 1] = popup
    header:SetFrameRef("popup" .. #popups, popup)
    SecureHandlerSetFrameRef(owner, "popup", popup)
    -- Right-click opens or closes this drawer (and closes the others), in
    -- combat too; the click itself casts nothing.
    SecureHandlerWrapScript(owner, "OnClick", header, [[
        if button ~= "RightButton" then return end
        if not down then
            local popup = self:GetFrameRef("popup")
            for index = 1, 3 do
                local other = owner:GetFrameRef("popup" .. index)
                if other and other ~= popup then other:Hide() end
            end
            if popup:IsShown() then popup:Hide()
            elseif self:GetAttribute("whudhasdrawer") then popup:Show() end
        end
        return false
    ]])
    -- Blizzard's flyout arrow on the top edge says "this button has a menu
    -- above it". It dims in combat, when the menu cannot open.
    local arrow = owner:CreateTexture(nil, "OVERLAY", nil, 7)
    arrow:SetTexture("Interface\\Buttons\\ActionBarFlyoutButton")
    arrow:SetTexCoord(0.625, 0.984375, 0.7421875, 0.828125)
    -- Larger, brighter and on a dark tab just above the button, so it reads
    -- against any icon.
    arrow:SetSize(20, 9)
    arrow:SetVertexColor(1, 0.92, 0.35, 1)
    arrow:SetPoint("BOTTOM", owner, "TOP", 0, 1)
    local back = owner:CreateTexture(nil, "OVERLAY", nil, 6)
    back:SetColorTexture(0, 0, 0, 0.85)
    back:SetSize(24, 11)
    back:SetPoint("CENTER", arrow, "CENTER")
    owner.flyoutArrow = arrow
    owner.flyoutBack = back
    owner:HookScript("OnEnter", function()
        if InCombatLockdown() then return end
        -- Only one popup at a time: entering a button closes the others now.
        for _, other in ipairs(popups) do
            if other ~= popup then other:Hide() end
        end
        popup.Refresh()
        if popup.count and popup.count > 0 then popup:Show() end
    end)
    owner.popup = popup
    return popup
end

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
        { "wizardoil", "Weapon stone" }, { "weaponoil", "Wizard Oil" },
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

-- The arrow points the way the drawer opens. It stays bright in combat:
-- right-click still opens the drawer.
local function UpdateArrows()
    if InCombatLockdown() then return end
    for _, key in ipairs(DRAWER_KEYS) do
        local owner = buttons[key]
        local arrow = owner and owner.flyoutArrow
        if arrow then
            arrow:ClearAllPoints()
            owner.flyoutBack:ClearAllPoints()
            local side = Outward(owner)
            -- Flyout art points up; flipping the coords points it down. Side
            -- drawers use a rotated arrow.
            if side == "DOWN" then
                arrow:SetRotation(0)
                arrow:SetSize(20, 9)
                arrow:SetPoint("TOP", owner, "BOTTOM", 0, -1)
                arrow:SetTexCoord(0.625, 0.984375, 0.828125, 0.7421875)
                owner.flyoutBack:SetSize(24, 11)
            elseif side == "LEFT" or side == "RIGHT" then
                arrow:SetTexCoord(0.625, 0.984375, 0.7421875, 0.828125)
                arrow:SetSize(20, 9)
                arrow:SetRotation(side == "LEFT" and math.pi / 2 or -math.pi / 2)
                if side == "LEFT" then arrow:SetPoint("RIGHT", owner, "LEFT", 5, 0)
                else arrow:SetPoint("LEFT", owner, "RIGHT", -5, 0) end
                owner.flyoutBack:SetSize(11, 24)
            else
                arrow:SetRotation(0)
                arrow:SetSize(20, 9)
                arrow:SetPoint("BOTTOM", owner, "TOP", 0, 1)
                arrow:SetTexCoord(0.625, 0.984375, 0.7421875, 0.828125)
                owner.flyoutBack:SetSize(24, 11)
            end
            if side == "LEFT" then owner.flyoutBack:SetPoint("RIGHT", owner, "LEFT", 0, 0)
            elseif side == "RIGHT" then owner.flyoutBack:SetPoint("LEFT", owner, "RIGHT", 0, 0)
            else owner.flyoutBack:SetPoint("CENTER", arrow, "CENTER") end
        end
    end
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
    header:SetAttribute("closeaftercast", orbMode and p and p.orbCloseAfterCast ~= false or nil)
    local mode = shown and (orbMode and "orb" or "row") or "off"
    if mode ~= currentMode then
        -- Entering orb mode starts closed; the row is always shown.
        anchor:SetShown(mode == "row")
        for _, popup in ipairs(popups) do popup:Hide() end
        currentMode = mode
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
    local list = {}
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
            if on then list[#list + 1] = button end
        end
    end
    local size = Size()
    anchor:ClearAllPoints()
    if orbMode then
        -- Buttons on a circle around the orb, starting at the top and going
        -- clockwise. The circle grows so the buttons never overlap.
        local orbSize = orb:GetWidth()
        local radius = math.max(orbSize / 2 + size / 2 + 6,
            #list * (size + 6) / (2 * math.pi))
        local span = 2 * radius + size + 4
        anchor:SetSize(span, span)
        anchor:SetPoint("CENTER", orb, "CENTER", 0, 0)
        for index, button in ipairs(list) do
            local angle = math.pi / 2 - (index - 1) * 2 * math.pi / math.max(1, #list)
            local dx, dy = math.cos(angle) * radius, math.sin(angle) * radius
            button:SetSize(size, size)
            button:ClearAllPoints()
            button:SetPoint("CENTER", anchor, "CENTER", dx, dy)
            if math.abs(dy) >= math.abs(dx) * 0.9 then
                button.outward = dy >= 0 and "UP" or "DOWN"
            else
                button.outward = dx >= 0 and "RIGHT" or "LEFT"
            end
        end
    else
        PlaceAnchor()
        for index, button in ipairs(list) do
            button.outward = nil
            button:SetSize(size, size)
            button:ClearAllPoints()
            button:SetPoint("LEFT", anchor, "LEFT", (index - 1) * (size + SPACING), 0)
        end
        anchor:SetSize(math.max(1, #list * (size + SPACING) - SPACING), size)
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
    UpdateArrows()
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
    local x = p and type(p.utilityBarX) == "number" and p.utilityBarX or 0.5
    local y = p and type(p.utilityBarY) == "number" and p.utilityBarY or 0.18
    anchor:ClearAllPoints()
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
        local button = MakeIconButton(anchor, key ~= "shards" and key ~= "windows", fallbacks[key])
        button:SetPoint("LEFT", anchor, "LEFT", (index - 1) * (Size() + SPACING), 0)
        button:SetScript("OnEnter", function(self) ShowTooltip(self, titles[key]) end)
        button:SetScript("OnLeave", function() GameTooltip:Hide() end)
        buttons[key] = button
        -- In the ring, a cast closes the ring when "Close after a cast" is
        -- on (secure, so it works in combat). Right-clicks open drawers.
        if key ~= "shards" and key ~= "windows" then
            SecureHandlerWrapScript(button, "OnClick", header, [[ return nil, true ]], [[
                if down or button == "RightButton" then return end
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
        GameTooltip:AddLine("Click: destroy one shard above your keep count, regular bags first.",
            0.4, 1, 0.4, true)
        GameTooltip:AddLine("Works in combat, one shard per click.", 1, 1, 1, true)
        GameTooltip:Show()
    end)

    shards:HookScript("OnEnter", function()
        if InCombatLockdown() then return end
        for _, popup in ipairs(popups) do popup:Hide() end
    end)
    MakePopup(buttons.demon, DemonEntries, function(choice)
        local p = Profile()
        if p and choice.pick then p.missingBarDemon = choice.pick end
    end)
    MakePopup(buttons.buffs, BuffEntries, function(choice)
        local p = Profile()
        if p and choice.pick then p.utilityBarBuff = choice.pick end
    end)
    MakePopup(buttons.stones, StoneEntries, function(choice)
        local p = Profile()
        if p and choice.pick then p.utilityBarStone = choice.pick end
    end)

    -- Windows: left-click opens the summon queue, right-click shows or hides
    -- the Multi-Target DoTs window (out of combat: it has secure rows).
    local windows = buttons.windows
    windows:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    windows:SetScript("OnClick", function(_, mouseButton)
        if mouseButton == "RightButton" then
            if InCombatLockdown() then
                print("|cffff7a7aWarlock HUD:|r The Multi-Target window can be shown or hidden after combat.")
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
        GameTooltip:AddLine("Right-click: show or hide the Multi-Target DoTs window (out of combat).",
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
    summon.waitGlow:SetPoint("TOPLEFT", summon, "TOPLEFT", -3, 3)
    summon.waitGlow:SetPoint("BOTTOMRIGHT", summon, "BOTTOMRIGHT", 3, -3)
    summon.waitGlow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    summon.waitGlow:SetTexCoord(0.2, 0.8, 0.2, 0.8)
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
    label:SetText("Warlock HUD Utility Bar")
    mover:SetScript("OnDragStart", function()
        if not InCombatLockdown() then anchor:StartMoving() end
    end)
    mover:SetScript("OnDragStop", function()
        anchor:StopMovingOrSizing()
        SavePosition()
        bar.Refresh()
    end)
    mover:Hide()
    local editCheck = 0
    anchor:SetScript("OnUpdate", function(_, elapsed)
        editCheck = editCheck + elapsed
        if editCheck < 0.25 then return end
        editCheck = 0
        if pendingRefresh and not InCombatLockdown() then bar.Refresh() end
        if InCombatLockdown() then return end
        local editing = EditModeManagerFrame and EditModeManagerFrame:IsShown()
        mover:SetShown(editing and currentMode == "row" or false)
    end)
    bar.Refresh()
end
bar.Build = Build

local events = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED",
    "BAG_UPDATE_DELAYED", "SPELLS_CHANGED", "UNIT_PET", "GROUP_ROSTER_UPDATE",
    "SPELL_UPDATE_COOLDOWN", "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_TALENT_UPDATE" }) do
    events:RegisterEvent(event)
end
events:SetScript("OnEvent", function(_, event)
    if not anchor then
        Build()
        return
    end
    if event == "PLAYER_REGEN_DISABLED" then return end
    if event == "SPELL_UPDATE_COOLDOWN" then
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
