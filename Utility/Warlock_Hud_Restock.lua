-- Reagent restocking: when a vendor that sells a tracked reagent opens, buy
-- up to the target count, within a per-visit gold cap, and say what was
-- bought. Off until turned on in settings.
WarlockHudRestock = {}
local restock = WarlockHudRestock

restock.Reagents = {
    { key = "infernal", name = "Infernal Stone", itemID = 5565, default = 5 },
    { key = "figurine", name = "Demonic Figurine", itemID = 16583, default = 5 },
}

local function Profile()
    return WarlockHudAPI and WarlockHudAPI.GetProfile and WarlockHudAPI.GetProfile()
end

local function Report(text) print("|cffff7a7aWarlock HUD:|r " .. text) end

function restock.Target(profile, reagent)
    local targets = profile and profile.restockTargets
    local value = targets and tonumber(targets[reagent.key])
    if value == nil then value = reagent.default end
    return math.max(0, math.floor(value))
end

local function MerchantItem(index)
    local itemID = GetMerchantItemID and GetMerchantItemID(index)
    local name, price, stack, available
    if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
        local info = C_MerchantFrame.GetItemInfo(index)
        if info then
            name, price, stack, available = info.name, info.price, info.stackCount,
                info.numAvailable
        end
    elseif GetMerchantItemInfo then
        local _, _, itemPrice, quantity, numAvailable
        name, _, itemPrice, quantity, numAvailable = GetMerchantItemInfo(index)
        price, stack, available = itemPrice, quantity, numAvailable
    end
    return itemID, name, price or 0, math.max(1, stack or 1), available or -1
end

local function Money(copper)
    if GetCoinTextureString then return GetCoinTextureString(copper) end
    return tostring(math.floor(copper / 10000)) .. "g"
end

function restock.Run()
    local profile = Profile()
    if not profile or profile.restockEnabled ~= true then return end
    if not GetMerchantNumItems or not BuyMerchantItem then return end
    local budget = (tonumber(profile.restockGoldCap) or 5) * 10000
    budget = math.min(budget, GetMoney and GetMoney() or 0)
    local bought, spent = {}, 0
    for index = 1, GetMerchantNumItems() do
        local itemID, name, price, stack, available = MerchantItem(index)
        for _, reagent in ipairs(restock.Reagents) do
            if itemID == reagent.itemID or name == reagent.name then
                local have = C_Item and C_Item.GetItemCount and C_Item.GetItemCount(reagent.itemID) or 0
                local need = restock.Target(profile, reagent) - have
                local unitPrice = price / stack
                if need > 0 and unitPrice > 0 then
                    need = math.min(need, math.floor((budget - spent) / unitPrice))
                    if available >= 0 then need = math.min(need, available * stack) end
                end
                if need > 0 then
                    BuyMerchantItem(index, need)
                    spent = spent + need * unitPrice
                    bought[#bought + 1] = need .. "x " .. reagent.name
                end
            end
        end
    end
    if #bought > 0 then
        Report("Restocked " .. table.concat(bought, ", ") .. " for " .. Money(spent) .. ".")
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("MERCHANT_SHOW")
events:SetScript("OnEvent", function() restock.Run() end)
