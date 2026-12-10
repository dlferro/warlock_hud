-- Healthstone button on the trade window.
--
-- While a trade is open, a Healthstone button sits beside your portrait in
-- the trade window. Clicking it puts your biggest Healthstone into the first
-- free trade slot. With none in your bags it casts your best Create
-- Healthstone instead (1 Soul Shard) and puts the new stone in as soon as it
-- lands in your bags. A check mark shows once a Healthstone is in the trade.
--
-- Casting is protected, so the button is a secure action button: it switches
-- between "make one" and "put it in", and shows or hides, only out of combat.
-- In a fight it fades out and catches up afterwards. Moving an item into the
-- trade is not protected and works from plain Lua.
--
-- Setting: profile.stones.tradeHealthstoneButton (on unless set false), on the
-- Stones & Reagents page.

local api = WarlockHudAPI
local SIZE = 32
local MAKE_WAIT = 10 -- seconds to wait for a fresh stone after the cast starts

local button
local dirty = false
local waitingSince

local function Public(value)
    return value ~= nil and (not issecretvalue or not issecretvalue(value))
end

local HEALTHSTONE_IDS = api.Stones[1].ids -- best rank first
local IS_HEALTHSTONE = {}
for _, itemID in ipairs(HEALTHSTONE_IDS) do IS_HEALTHSTONE[itemID] = true end

local function Enabled()
    if api.IsAddonEnabled and not api.IsAddonEnabled() then return false end
    local profile = api.GetProfile and api.GetProfile()
    local stones = profile and profile.stones
    return not stones or stones.tradeHealthstoneButton ~= false
end

local function Trading()
    return TradeFrame and TradeFrame:IsShown()
end

local function TradeSlotCount()
    return MAX_TRADABLE_ITEMS or 6 -- the 7th slot ("will not be traded") is left alone
end

local function TradeSlotItemID(slot)
    if GetTradePlayerItemLink then
        local ok, link = pcall(GetTradePlayerItemLink, slot)
        if ok and Public(link) and type(link) == "string" then
            return tonumber(link:match("|Hitem:(%d+)"))
        end
    end
end

local function TradeSlotUsed(slot)
    if TradeSlotItemID(slot) then return true end
    if GetTradePlayerItemInfo then
        local ok, name = pcall(GetTradePlayerItemInfo, slot)
        if ok and Public(name) and name ~= nil and name ~= "" then return true end
    end
    return false
end

local function StoneInTrade()
    for slot = 1, TradeSlotCount() do
        local itemID = TradeSlotItemID(slot)
        if itemID and IS_HEALTHSTONE[itemID] then return true end
    end
    return false
end

local function FreeTradeSlot()
    for slot = 1, TradeSlotCount() do
        if not TradeSlotUsed(slot) then return slot end
    end
end

-- Bag and slot of the biggest unlocked Healthstone you carry.
local function FindStone()
    if not C_Container or not C_Container.GetContainerNumSlots
        or not C_Container.GetContainerItemInfo then return nil end
    local lastBag = WarlockHudShards and WarlockHudShards.LastBag and WarlockHudShards.LastBag() or 4
    for _, itemID in ipairs(HEALTHSTONE_IDS) do
        for bag = 0, lastBag do
            local okCount, count = pcall(C_Container.GetContainerNumSlots, bag)
            if okCount and Public(count) and type(count) == "number" then
                for slot = 1, count do
                    local ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
                    if ok and Public(info) and info and Public(info.itemID)
                        and info.itemID == itemID
                        and (not issecretvalue or not issecretvalue(info.isLocked))
                        and info.isLocked ~= true then
                        return bag, slot, itemID, Public(info.stackCount) and info.stackCount or 1
                    end
                end
            end
        end
    end
end

local function CreateSpell()
    local action = api.MissingBarAction and api.MissingBarAction("healthstone")
    -- MissingBarAction gives a spell only while no Healthstone is carried;
    -- otherwise fall back to the highest known create spell directly.
    if action and action.type == "spell" then return action.spell end
    local stone = api.Stones[1]
    if api.HighestKnownSpell then
        local names = {}
        for index = #stone.learnNames, 1, -1 do names[#names + 1] = stone.learnNames[index] end
        return api.HighestKnownSpell(names)
    end
end

local function ShardCount()
    if not C_Item or not C_Item.GetItemCount then return 0 end
    return C_Item.GetItemCount(WarlockHudShards and WarlockHudShards.ItemID or 6265) or 0
end

-- "in" (one is already in the trade), "add" (you carry one), "make" (you
-- can make one) or "none".
local function Mode()
    if StoneInTrade() then return "in" end
    if FindStone() then return "add" end
    if CreateSpell() then return "make" end
    return "none"
end

-- Put your biggest Healthstone into a free trade slot. Returns true if it went in.
local function AddStone()
    if not Trading() or StoneInTrade() then return false end
    if not C_Container or not C_Container.PickupContainerItem or not ClickTradeButton
        or not GetCursorInfo then return false end
    if GetCursorInfo() ~= nil then return false end -- don't drop what the player is holding
    local tradeSlot = FreeTradeSlot()
    if not tradeSlot then
        print("|cffff7a7aGrimoire:|r The trade is full; no room for a Healthstone.")
        return false
    end
    local bag, slot, _, stack = FindStone()
    if not bag then return false end
    local picked
    if stack > 1 and C_Container.SplitContainerItem then
        picked = pcall(C_Container.SplitContainerItem, bag, slot, 1)
    else
        picked = pcall(C_Container.PickupContainerItem, bag, slot)
    end
    if not picked or GetCursorInfo() ~= "item" then
        if GetCursorInfo() then ClearCursor() end
        return false
    end
    pcall(ClickTradeButton, tradeSlot)
    if GetCursorInfo() then ClearCursor() end -- it didn't take: don't leave it on the cursor
    return true
end

local function Icon()
    local _, _, itemID = FindStone()
    itemID = itemID or api.Stones[1].defaultID
    local texture = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(itemID)
    return texture or "Interface\\Icons\\INV_Stone_04"
end

local function Paint()
    if not button then return end
    local mode = Mode()
    button.icon:SetTexture(Icon())
    local dim = mode == "none" or mode == "in" or (mode == "make" and ShardCount() == 0)
    button.icon:SetDesaturated(dim)
    local shade = dim and 0.6 or 1
    button.icon:SetVertexColor(shade, shade, shade)
    button.check:SetShown(mode == "in")
end

-- Secure part: cast the create spell only while you carry none.
local function Wire()
    if not button then return end
    if InCombatLockdown() then dirty = true return end
    local spell = (not StoneInTrade() and not FindStone()) and CreateSpell() or nil
    if spell then
        button:SetAttribute("type", "spell")
        button:SetAttribute("spell", spell)
    else
        button:SetAttribute("type", nil)
        button:SetAttribute("spell", nil)
    end
end

local function ShowTooltip(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    local mode = Mode()
    local _, _, itemID = FindStone()
    if itemID and mode == "add" then
        GameTooltip:SetItemByID(itemID)
    else
        GameTooltip:AddLine("Healthstone")
    end
    if mode == "add" then
        GameTooltip:AddLine("Click: put your biggest Healthstone in the trade.", 0.3, 1, 0.4, true)
    elseif mode == "make" then
        GameTooltip:AddLine("Click: make one of your best rank and put it in the trade.", 0.3, 1, 0.4, true)
        if ShardCount() == 0 then GameTooltip:AddLine("You need a Soul Shard.", 1, 0.4, 0.4) end
    elseif mode == "in" then
        GameTooltip:AddLine("A Healthstone is already in the trade.", 1, 1, 1, true)
    else
        GameTooltip:AddLine("You haven't learned Create Healthstone yet.", 0.6, 0.6, 0.6, true)
    end
    GameTooltip:AddLine("Turn this button off on Grimoire's Stones & Reagents page.", 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
end

local function Make()
    -- Parented to UIParent and anchored to the trade window: a secure child
    -- inside TradeFrame would stop the game showing or hiding it in combat.
    button = CreateFrame("Button", "WarlockHudTradeHealthstoneButton", UIParent,
        "SecureActionButtonTemplate")
    button:SetSize(SIZE, SIZE)
    button:SetFrameStrata("DIALOG")
    button:SetAttribute("useOnKeyDown", false)
    button:RegisterForClicks("AnyUp", "AnyDown")
    if TradeFramePlayerPortrait then
        button:SetPoint("LEFT", TradeFramePlayerPortrait, "RIGHT", 8, -10)
    else
        button:SetPoint("CENTER", TradeFrame, "TOPLEFT", 75, -40)
    end

    local bg = button:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.9)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetPoint("TOPLEFT", 1, -1)
    button.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    button.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints(button.icon)
    highlight:SetColorTexture(1, 1, 1, 0.18)
    button.check = button:CreateTexture(nil, "OVERLAY", nil, 7)
    button.check:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
    button.check:SetSize(16, 16)
    button.check:SetPoint("BOTTOMRIGHT", 3, -3)
    button.check:Hide()

    button:SetScript("PreClick", function(self, _, down)
        if not down and self:GetAttribute("type") == "spell" then waitingSince = GetTime() end
    end)
    button:SetScript("PostClick", function(self, _, down)
        if down then return end -- the click comes down and up: act once, on release
        if self:GetAttribute("type") ~= "spell" then
            if not AddStone() and Mode() == "make" then Wire() end
        end
        Paint()
        if self:IsMouseOver() then ShowTooltip(self) end
    end)
    button:SetScript("OnEnter", ShowTooltip)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    button:Hide()
end

local function Show()
    if not Enabled() or not TradeFrame then return end
    if InCombatLockdown() then dirty = true return end
    if not button then Make() end
    dirty = false
    Wire()
    Paint()
    button:SetAlpha(1)
    button:Show()
end

local function Hide()
    waitingSince = nil
    if not button then return end
    if InCombatLockdown() then
        button:SetAlpha(0) -- can't hide a secure button in a fight; hide it after
        dirty = true
        return
    end
    dirty = false
    button:Hide()
end

-- Called by the settings toggle.
function WarlockHudTradeHealthstoneUpdate()
    if Trading() and Enabled() then Show() else Hide() end
end

local events = CreateFrame("Frame")
events:RegisterEvent("TRADE_SHOW")
events:RegisterEvent("TRADE_CLOSED")
events:RegisterEvent("TRADE_PLAYER_ITEM_CHANGED")
events:RegisterEvent("BAG_UPDATE_DELAYED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterUnitEvent("UNIT_SPELLCAST_FAILED", "player")
events:RegisterUnitEvent("UNIT_SPELLCAST_INTERRUPTED", "player")
events:SetScript("OnEvent", function(_, event)
    if event == "TRADE_SHOW" then
        -- The trade window's slots fill in a moment after it opens.
        Show()
        if C_Timer and C_Timer.After then
            C_Timer.After(0.3, function() if button and button:IsShown() then Wire() Paint() end end)
        end
    elseif event == "TRADE_CLOSED" then
        Hide()
    elseif event == "UNIT_SPELLCAST_FAILED" or event == "UNIT_SPELLCAST_INTERRUPTED" then
        waitingSince = nil
    elseif event == "PLAYER_REGEN_ENABLED" then
        if dirty then WarlockHudTradeHealthstoneUpdate() end
    else -- bags or the trade changed
        if not (button and button:IsShown()) then return end
        if waitingSince then
            if GetTime() - waitingSince > MAKE_WAIT then
                waitingSince = nil
            elseif FindStone() and AddStone() then
                waitingSince = nil
            end
        end
        Wire()
        Paint()
    end
end)
