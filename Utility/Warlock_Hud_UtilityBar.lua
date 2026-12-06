-- Utility bar: an always-visible row of clickable warlock tools. Shards trims
-- one extra shard; Demon, Buffs and Stones each cast their main action on
-- click and open a popup of choices on hover (out of combat only, because
-- secure buttons cannot show or hide in combat). Actions come from the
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

local anchor, mover
local buttons = {}
local pendingRefresh = false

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
        GameTooltip:AddLine("Hover out of combat for more choices.", 1, 1, 1, true)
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
local function MakePopup(owner, entries, onPick)
    local popup = CreateFrame("Frame", nil, owner)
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
                if not InCombatLockdown() then
                    popup:Hide()
                    bar.Refresh()
                end
            end)
            popup.choices[index] = choice
        end
        for index, choice in ipairs(popup.choices) do
            local entry = list[index]
            if entry then
                choice.title = entry.title
                choice.pick = entry.pick
                choice.keepOpen = entry.keepOpen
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
        -- Open away from the screen edge the bar is near.
        popup:ClearAllPoints()
        if BarInUpperHalf() then
            popup:SetPoint("TOP", owner, "BOTTOM", 0, -1)
        else
            popup:SetPoint("BOTTOM", owner, "TOP", 0, 1)
        end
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
    for _, names in ipairs(BUFF_SPELLS) do
        local action = SpellAction(names)
        if action then list[#list + 1] = { action = action, title = action.spell } end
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
        if action then list[#list + 1] = { action = action, title = entry[2] } end
    end
    return list
end

---------------------------------------------------------------------------
-- Water, food, bandages and potions: the best one in your bags. Items are
-- sorted by what they do (their use spell is Drink, Food, First Aid,
-- Restore Mana or Healing Potion), then by
-- item level, the best you can use first. Secure buttons can only change
-- out of combat, so the pick is refreshed on every bag change outside it;
-- in combat a button keeps the item it had.
---------------------------------------------------------------------------
local CONSUMABLE_KINDS = { water = "Drink", food = "Food", bandage = "First Aid",
    manapot = "Restore Mana", healthpot = "Healing Potion" }
local consumablePick = {}

local function ItemKinds(itemID)
    local getSpell = (C_Item and C_Item.GetItemSpell) or GetItemSpell
    if not getSpell then return nil end
    local ok, spellName = pcall(getSpell, itemID)
    if not ok or type(spellName) ~= "string" then return nil end
    -- "Food & Drink" style items count as both.
    local kinds = {}
    for kind, word in pairs(CONSUMABLE_KINDS) do
        if spellName == word or spellName:find(word, 1, true) then kinds[kind] = true end
    end
    if spellName == "Refreshment" then kinds.water, kinds.food = true, true end
    return next(kinds) and kinds or nil
end

local function ItemRank(itemID)
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not getInfo then return 0, 0 end
    local ok, name, _, _, itemLevel, minLevel = pcall(getInfo, itemID)
    if not ok then return 0, 0 end
    return tonumber(itemLevel) or 0, tonumber(minLevel) or 0, name
end

local function ScanConsumables()
    local best = {}
    if not C_Container or not C_Container.GetContainerNumSlots then return best end
    local playerLevel = UnitLevel("player") or 0
    local seen = {}
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local itemID = C_Container.GetContainerItemID(bag, slot)
            if itemID and not seen[itemID] then
                seen[itemID] = true
                local kinds = ItemKinds(itemID)
                if kinds then
                    local itemLevel, minLevel, name = ItemRank(itemID)
                    if minLevel <= playerLevel then
                        for kind in pairs(kinds) do
                            local current = best[kind]
                            if not current or itemLevel > current.level
                                or (itemLevel == current.level and minLevel > current.minLevel) then
                                best[kind] = { itemID = itemID, level = itemLevel,
                                    minLevel = minLevel, name = name }
                            end
                        end
                    end
                end
            end
        end
    end
    return best
end

local function ConsumableAction(kind)
    local pick = consumablePick[kind]
    if not pick then return nil end
    local name = pick.name or ("item " .. pick.itemID)
    return { type = "item", item = "item:" .. pick.itemID, itemID = pick.itemID,
        label = "Use " .. name .. (kind == "bandage" and " on yourself" or "") }
end

local function ItemCount(itemID)
    if not itemID then return 0 end
    local getCount = (C_Item and C_Item.GetItemCount) or GetItemCount
    local ok, count = pcall(getCount, itemID)
    return ok and tonumber(count) or 0
end

local function UpdateConsumableCounts()
    for kind in pairs(CONSUMABLE_KINDS) do
        local button = buttons[kind]
        if button and button.count then
            local action = button.action
            local count = action and ItemCount(action.itemID) or 0
            button.count:SetText(count > 0 and count or "")
            button.icon:SetDesaturated(count == 0)
        end
    end
end

local function UpdateItemCooldown(button)
    local action = button and button.action
    if not (action and action.itemID and button.cooldown) then return end
    local getCooldown = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
    if not getCooldown then return end
    local ok, start, duration, enable = pcall(getCooldown, action.itemID)
    if ok and type(start) == "number" and type(duration) == "number"
        and not (issecretvalue and (issecretvalue(start) or issecretvalue(duration)))
        and duration > 0 and enable ~= 0 then
        button.cooldown:SetCooldown(start, duration)
    else
        button.cooldown:Clear()
    end
end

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

local function UpdateArrows(inCombat)
    local down = not InCombatLockdown() and BarInUpperHalf()
    for _, key in ipairs({ "demon", "buffs", "stones" }) do
        local owner = buttons[key]
        local arrow = owner and owner.flyoutArrow
        if arrow and not InCombatLockdown() then
            arrow:ClearAllPoints()
            if down then
                arrow:SetPoint("TOP", owner, "BOTTOM", 0, -1)
                arrow:SetTexCoord(0.625, 0.984375, 0.828125, 0.7421875)
            else
                arrow:SetPoint("BOTTOM", owner, "TOP", 0, 1)
                arrow:SetTexCoord(0.625, 0.984375, 0.7421875, 0.828125)
            end
        end
    end
    for _, key in ipairs({ "demon", "buffs", "stones" }) do
        local arrow = buttons[key] and buttons[key].flyoutArrow
        if arrow then arrow:SetAlpha(inCombat and 0.3 or 1) end
        local back = buttons[key] and buttons[key].flyoutBack
        if back then back:SetAlpha(inCombat and 0.3 or 1) end
    end
end

function bar.Refresh()
    if not anchor then return end
    UpdateShardCount()
    UpdateConsumableCounts()
    UpdateArrows(InCombatLockdown())
    if InCombatLockdown() then
        pendingRefresh = true
        return
    end
    pendingRefresh = false
    local p = Profile()
    local shown = p and p.utilityBarEnabled ~= false
        and (not api.IsAddonEnabled or api.IsAddonEnabled())
    anchor:SetShown(shown and true or false)
    if not shown then return end
    -- Saved order; a tile's checkmark on the Utility Bar page hides it.
    local visible = 0
    for _, orderKey in ipairs(p.utilityBarOrder or { "ubshards", "ubdemon", "ubbuffs", "ubstones", "ubsacrifice", "ubsummon", "ubwater", "ubfood", "ubbandage", "ubmanapot", "ubhealthpot" }) do
        local button = buttons[orderKey:sub(3)]
        if button then
            -- Demonic Sacrifice shows only when talented.
            local on = p.enabled[orderKey] ~= false
                and (orderKey ~= "ubsacrifice" or SpellAction({ "Demonic Sacrifice" }) ~= nil)
                and (orderKey ~= "ubsummon" or SpellAction({ "Ritual of Summoning" }) ~= nil)
            button:SetShown(on)
            if on then
                button:SetSize(Size(), Size())
                button:ClearAllPoints()
                button:SetPoint("LEFT", anchor, "LEFT", visible * (Size() + SPACING), 0)
                visible = visible + 1
            end
        end
    end
    anchor:SetSize(math.max(1, visible * (Size() + SPACING) - SPACING), Size())
    Apply(buttons.demon, api.MissingBarAction("demon"))
    Apply(buttons.buffs, SpellAction({ "Fel Armor", "Demon Armor", "Demon Skin" }))
    Apply(buttons.stones, api.MissingBarAction("healthstone"))
    Apply(buttons.sacrifice, SpellAction({ "Demonic Sacrifice" }))
    local summon = SpellAction({ "Ritual of Summoning" })
    if summon then summon.label = "Cast Ritual of Summoning on your target" end
    Apply(buttons.summon, summon)
    consumablePick = ScanConsumables()
    for kind in pairs(CONSUMABLE_KINDS) do
        Apply(buttons[kind], ConsumableAction(kind))
        UpdateItemCooldown(buttons[kind])
    end
    UpdateConsumableCounts()
    for _, key in ipairs({ "demon", "buffs", "stones" }) do
        local popup = buttons[key].popup
        if popup and popup:IsShown() then popup.Refresh() end
    end
end

local function SavePosition()
    local x, y = anchor:GetCenter()
    if not x or not y then return end
    local p = Profile()
    if not p then return end
    p.utilityBarX = x / UIParent:GetWidth()
    p.utilityBarY = y / UIParent:GetHeight()
end

local function PlaceAnchor()
    local p = Profile()
    local x = p and type(p.utilityBarX) == "number" and p.utilityBarX or 0.5
    local y = p and type(p.utilityBarY) == "number" and p.utilityBarY or 0.18
    anchor:ClearAllPoints()
    anchor:SetPoint("CENTER", UIParent, "BOTTOMLEFT",
        x * UIParent:GetWidth(), y * UIParent:GetHeight())
end

local function Build()
    if anchor or InCombatLockdown() or not Profile() then return end
    anchor = CreateFrame("Frame", "WarlockHudUtilityBarFrame", UIParent)
    anchor:SetSize(4 * Size() + 3 * SPACING, Size())
    anchor:SetMovable(true)
    anchor:SetClampedToScreen(true)
    PlaceAnchor()

    local order = { "shards", "demon", "buffs", "stones", "sacrifice", "summon",
        "water", "food", "bandage", "manapot", "healthpot" }
    local fallbacks = {
        shards = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(SHARD_ID),
        demon = C_Spell.GetSpellTexture(688),
        buffs = C_Spell.GetSpellTexture(706) or C_Spell.GetSpellTexture(687),
        stones = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(5512),
        sacrifice = C_Spell.GetSpellTexture(18788),
        summon = C_Spell.GetSpellTexture(698),
        water = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(8079),
        food = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(8952),
        bandage = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(14530),
        manapot = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(13444),
        healthpot = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(13446),
    }
    local titles = { shards = "Soul Shards", demon = "Summon demon",
        buffs = "Warlock buffs", stones = "Stones", sacrifice = "Demonic Sacrifice",
        summon = "Ritual of Summoning", water = "Water", food = "Food",
        bandage = "Bandage", manapot = "Mana potion", healthpot = "Health potion" }
    for index, key in ipairs(order) do
        local button = MakeIconButton(anchor, key ~= "shards", fallbacks[key])
        button:SetPoint("LEFT", anchor, "LEFT", (index - 1) * (Size() + SPACING), 0)
        button:SetScript("OnEnter", function(self) ShowTooltip(self, titles[key]) end)
        button:SetScript("OnLeave", function() GameTooltip:Hide() end)
        buttons[key] = button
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
    MakePopup(buttons.buffs, BuffEntries)
    MakePopup(buttons.stones, StoneEntries)

    -- Water, food and bandage: item count in the corner; bandages go on you.
    for kind in pairs(CONSUMABLE_KINDS) do
        local button = buttons[kind]
        button.count = button:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        button.count:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -2, 2)
        if kind == "bandage" then button:SetAttribute("unit", "player") end
    end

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
        mover:SetShown(editing and true or false)
    end)
    bar.Refresh()
end
bar.Build = Build

local events = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED",
    "BAG_UPDATE_DELAYED", "SPELLS_CHANGED", "UNIT_PET", "GROUP_ROSTER_UPDATE",
    "SPELL_UPDATE_COOLDOWN", "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_TALENT_UPDATE",
    "BAG_UPDATE_COOLDOWN", "GET_ITEM_INFO_RECEIVED", "PLAYER_LEVEL_UP" }) do
    events:RegisterEvent(event)
end
events:SetScript("OnEvent", function(_, event)
    if not anchor then
        Build()
        return
    end
    if event == "PLAYER_REGEN_DISABLED" then
        UpdateArrows(true)
        return
    end
    if event == "BAG_UPDATE_COOLDOWN" then
        for kind in pairs(CONSUMABLE_KINDS) do UpdateItemCooldown(buttons[kind]) end
        return
    end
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
    if event == "PLAYER_ENTERING_WORLD" and not InCombatLockdown() then PlaceAnchor() end
    bar.Refresh()
end)
