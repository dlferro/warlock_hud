-- Shard and bag queries plus the shard-row display. Deletion remains in the HUD.
WarlockHudShards = { ItemID = 6265 }

-- Last equipped bag index. Modern clients add a fifth bag slot (index 5,
-- the reagent/extra slot), where a soul bag can be equipped.
function WarlockHudShards.LastBag()
    return NUM_TOTAL_EQUIPPED_BAG_SLOTS or math.max(5, NUM_BAG_SLOTS or 4)
end

local function HasSoulFlag(family)
    return type(family) == "number" and (not issecretvalue or not issecretvalue(family))
        and math.floor(family / 4) % 2 == 1
end

-- The equipped bag item's own type: a Soul Bag (container class 1,
-- subclass 1) or an item family with the soul shard flag. Used when the
-- container's free-slot family reads 0, which some clients report even
-- for an equipped soul bag.
local function BagItemIsSoulBag(bag)
    if not C_Container or not C_Container.ContainerIDToInventoryID
        or not GetInventoryItemID then return nil end
    local ok, invID = pcall(C_Container.ContainerIDToInventoryID, bag)
    if not ok or type(invID) ~= "number" then return nil end
    local itemOK, itemID = pcall(GetInventoryItemID, "player", invID)
    if not itemOK or type(itemID) ~= "number" then return nil end
    local getFamily = (C_Item and C_Item.GetItemFamily) or GetItemFamily
    if getFamily then
        local famOK, family = pcall(getFamily, itemID)
        if famOK and HasSoulFlag(family) then return true end
    end
    local getInfo = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if getInfo then
        local infoOK, _, _, _, _, _, classID, subclassID = pcall(getInfo, itemID)
        if infoOK and classID == 1 and subclassID == 1 then return true end
        if infoOK and type(classID) == "number" then return false end
    end
    return nil
end

function WarlockHudShards.IsSoulShardBag(bag)
    if bag == 0 then return false end
    if not C_Container or not C_Container.GetContainerNumFreeSlots then return BagItemIsSoulBag(bag) end
    local ok, _, family = pcall(C_Container.GetContainerNumFreeSlots, bag)
    if ok and HasSoulFlag(family) then return true end
    local fromItem = BagItemIsSoulBag(bag)
    if fromItem ~= nil then return fromItem end
    if not ok or (issecretvalue and issecretvalue(family))
        or type(family) ~= "number" then return nil end
    return false
end

function WarlockHudShards.HasShardOverflow()
    if not C_Container or not C_Container.GetContainerNumSlots
        or not C_Container.GetContainerItemID then return nil end
    local soulBagCapacity, regularShards = 0, false
    for bag = 0, WarlockHudShards.LastBag() do
        local ok, slots = pcall(C_Container.GetContainerNumSlots, bag)
        if not ok or (issecretvalue and issecretvalue(slots))
            or type(slots) ~= "number" then return nil end
        if slots > 0 then
            local isSoulBag = WarlockHudShards.IsSoulShardBag(bag)
            if isSoulBag == nil then return nil end
            if isSoulBag then soulBagCapacity = soulBagCapacity + slots end
            for slot = 1, slots do
                local itemOK, itemID = pcall(C_Container.GetContainerItemID, bag, slot)
                if not itemOK or (issecretvalue and issecretvalue(itemID)) then return nil end
                if itemID == WarlockHudShards.ItemID and not isSoulBag then regularShards = true end
            end
        end
    end
    return soulBagCapacity > 0 and regularShards
end

-- Slot count of the largest equipped soul shard bag, or nil if none.
function WarlockHudShards.LargestSoulBag()
    if not C_Container or not C_Container.GetContainerNumSlots then return nil end
    local largest
    for bag = 1, WarlockHudShards.LastBag() do
        local ok, slots = pcall(C_Container.GetContainerNumSlots, bag)
        if ok and type(slots) == "number" and slots > 0
            and (not issecretvalue or not issecretvalue(slots))
            and WarlockHudShards.IsSoulShardBag(bag) then
            largest = math.max(largest or 0, slots)
        end
    end
    return largest
end

-- Yellow threshold: one more than the largest soul bag holds (a full bag is
-- normal; spilling over is the warning) when that option is on and a soul
-- bag is equipped, otherwise the saved slider value.
function WarlockHudShards.HighThreshold(profile)
    local high = profile.shardHighThreshold
    if profile.shardHighFromBag ~= false then
        local bagSize = WarlockHudShards.LargestSoulBag()
        if bagSize then high = math.max(profile.shardLowThreshold + 1, bagSize + 1) end
    end
    return high
end

-- Shards the delete click keeps: the largest soul bag's size when that
-- option is on and a soul bag is equipped, otherwise the saved reserve.
-- False while some equipped bag's type can't be read yet (right after
-- login or a loading screen), so callers don't mistake a soul bag for none.
function WarlockHudShards.BagsReadable()
    if not C_Container or not C_Container.GetContainerNumSlots then return false end
    for bag = 1, WarlockHudShards.LastBag() do
        local ok, slots = pcall(C_Container.GetContainerNumSlots, bag)
        if not ok or (issecretvalue and issecretvalue(slots)) then return false end
        if type(slots) == "number" and slots > 0
            and WarlockHudShards.IsSoulShardBag(bag) == nil then return false end
    end
    return true
end

-- nil while bag types are unreadable: unknown, so nothing gets trimmed.
function WarlockHudShards.KeepCount(profile)
    if profile.shardKeepFromBag ~= false then
        local bagSize = WarlockHudShards.LargestSoulBag()
        if bagSize then return bagSize end
        if not WarlockHudShards.BagsReadable() then return nil end
    end
    return profile.shardKeepCount
end

function WarlockHudShards.WarningState(count, profile)
    if not profile or not profile.shardWarningsEnabled or type(count) ~= "number" then
        return "NORMAL"
    end
    if count <= profile.shardLowThreshold then return "LOW" end
    if count >= WarlockHudShards.HighThreshold(profile) then return "HIGH" end
    -- One option covers both: more shards than the bag holds (above) and
    -- loose shards in regular bags while a soul bag is equipped.
    if profile.shardHighFromBag ~= false and WarlockHudShards.HasShardOverflow() then
        return "HIGH"
    end
    return "NORMAL"
end

function WarlockHudShards.GetCount()
    if not C_Item or not C_Item.GetItemCount then return nil end
    local ok, count = pcall(C_Item.GetItemCount, WarlockHudShards.ItemID)
    if not ok or (issecretvalue and issecretvalue(count))
        or type(count) ~= "number" then return nil end
    return count
end

local function UpdateWarningVisual(shardState, state, count)
    if not shardState.glow or not shardState.icon then return end
    if state == "NORMAL" then
        shardState.glow:Hide()
        shardState.icon:SetAlpha(1)
        shardState.icon:SetVertexColor(1, 1, 1)
        shardState.button:SetAlpha(count > 0 and 1 or 0.5)
        return
    end
    shardState.button:SetAlpha(1)
    shardState.icon:SetVertexColor(1,
        state == "LOW" and 0.2 or 0.85, state == "LOW" and 0.2 or 0.1)
    shardState.glow.texture:SetVertexColor(1,
        state == "LOW" and 0.12 or 0.75, state == "LOW" and 0.12 or 0)
    shardState.glow:Show()
end

-- "have/carry": shards in your bags over the number you keep (your soul
-- bag's size, or the saved reserve without one).
function WarlockHudShards.CountText(count, profile)
    if type(count) ~= "number" then return "" end
    local keep = profile and WarlockHudShards.KeepCount(profile)
    if type(keep) ~= "number" or keep <= 0 then return tostring(count) end
    return count .. "/" .. keep
end

-- Small outlined count, centered along the icon's bottom edge, sized to
-- the icon so "12/28" fits inside it.
function WarlockHudShards.StyleCount(fontString, owner, profile)
    if not fontString or not owner then return end
    local width = owner:GetWidth()
    if type(width) ~= "number" or (issecretvalue and issecretvalue(width)) or width <= 0 then
        width = 36
    end
    local size = math.max(7, math.min(12, math.floor(width * 0.24 + 0.5)))
    if fontString.whudCountSize == size then return end
    fontString.whudCountSize = size
    local path = WarlockHudFonts and WarlockHudFonts.Path(profile, "hudFontFace") or STANDARD_TEXT_FONT
    local ok, applied = pcall(fontString.SetFont, fontString, path, size, "OUTLINE")
    if not ok or applied == false then
        fontString:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, "OUTLINE")
    end
    fontString:ClearAllPoints()
    fontString:SetPoint("BOTTOM", owner, "BOTTOM", 0, 2)
    fontString:SetJustifyH("CENTER")
end

function WarlockHudShards.UpdateDisplay(shardState, profile)
    if not shardState.countText then return end
    local count = WarlockHudShards.GetCount()
    if not count then return end
    WarlockHudShards.StyleCount(shardState.countText, shardState.button, profile)
    shardState.countText:SetText(WarlockHudShards.CountText(count, profile))
    UpdateWarningVisual(shardState, WarlockHudShards.WarningState(count, profile), count)
end
