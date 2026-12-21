-- Before the pull: on a ready check, or when you target a boss out of
-- combat, a small list of the consumes you'd be missing for the fight:
--   - consumes you track on Buffs & Consumes that aren't on you (flask,
--     elixirs such as Shadow Power or Greater Arcane, Well Fed, weapon oil
--     or stone);
--   - ones that run out soon (their "Remind before they run out" time);
--   - no potion in your bags for the burst.
-- Click a row to use it (when you carry it). The list closes on its own
-- after 20 s, as the fight starts, or with its X; with nothing missing it
-- doesn't open. Rows are secure buttons, so it only opens out of combat.
WarlockHudPrePull = {}
local P = WarlockHudPrePull

local SHOW_FOR = 20
local BOSS_AGAIN = 300   -- seconds before the same boss opens it again
local MAX_ROWS = 8
local ROW_H = 26
local POTION_ICON = 134854

local panel, rows, titleText
local hideAt = 0
local bossSeen = {}
local testing = false

local function Profile()
    return WarlockHudAPI and WarlockHudAPI.GetProfile and WarlockHudAPI.GetProfile()
end

local function Plain(value)
    return value ~= nil and not (issecretvalue and issecretvalue(value))
end

local function Read(func, ...)
    if not func then return nil end
    local ok, value = pcall(func, ...)
    if ok and Plain(value) then return value end
end

local function Enabled(p)
    p = p or Profile()
    return p ~= nil and p.prePull ~= false and WarlockHudScopeOK(p.prePullScope or "raid")
end

-- The consume keys, in the Buffs & Consumes order.
local function ConsumeKeys()
    local keys = {}
    for _, effect in ipairs(WarlockHudPlayerEffects and WarlockHudPlayerEffects.Consumables or {}) do
        keys[#keys + 1] = effect.key
    end
    keys[#keys + 1] = "wellfed"
    keys[#keys + 1] = "wizardoil"
    keys[#keys + 1] = "weaponoil"
    return keys
end

local function LabelOf(key)
    local api = WarlockHudAPI
    local names = api and api.MissingNames
    if type(names) == "table" and names[key] then return names[key] end
    for _, effect in ipairs(WarlockHudPlayerEffects and WarlockHudPlayerEffects.Consumables or {}) do
        if effect.key == key then return effect.label end
    end
    local fallback = { wellfed = "Well Fed", wizardoil = "Firestone / Spellstone", weaponoil = "Wizard Oil" }
    return fallback[key] or key
end

local function IconOf(key, action)
    if action and action.itemID and C_Item and C_Item.GetItemIconByID then
        local icon = Read(C_Item.GetItemIconByID, action.itemID)
        if icon then return icon end
    end
    if action and action.spell and C_Spell then
        local icon = Read(C_Spell.GetSpellTexture, action.spell)
        if icon then return icon end
    end
    return WarlockHudOptionsIconForKey and WarlockHudOptionsIconForKey(key) or 136243
end

-- { key, name, icon, status, action }
function P.Items()
    local p = Profile()
    local list = {}
    if not p then return list end
    local api = WarlockHudAPI
    local states = api and api.MissingStates and api.MissingStates() or nil
    local soon = WarlockHudExpiring and WarlockHudExpiring.List and WarlockHudExpiring.List() or {}
    for _, key in ipairs(ConsumeKeys()) do
        local action = api and api.MissingBarAction and api.MissingBarAction(key) or nil
        if states and states[key] == true then
            list[#list + 1] = { key = key, name = LabelOf(key), icon = IconOf(key, action),
                status = action and "|cffff6060missing|r" or "|cffff6060missing, none in bags|r",
                action = action }
        elseif soon[key] then
            local left = WarlockHudExpiring.Format(soon[key])
            list[#list + 1] = { key = key, name = LabelOf(key), icon = IconOf(key, action),
                status = "|cffffb030runs out in " .. left .. "|r", action = action }
        end
    end
    if p.prePullPotion ~= false then
        local guide = WarlockHudPullGuide
        if guide and guide.BestPotion and not guide.BestPotion() then
            list[#list + 1] = { key = "potion", name = "Potion", icon = POTION_ICON,
                status = "|cffff6060none in your bags|r" }
        end
    end
    return list
end

---------------------------------------------------------------------------
-- Panel
---------------------------------------------------------------------------
local function Place()
    if not panel then return end
    local p = Profile()
    panel:ClearAllPoints()
    panel:SetPoint("CENTER", UIParent, "CENTER", tonumber(p and p.prePullX) or 0,
        tonumber(p and p.prePullY) or 120)
end

local function SavePosition()
    local p = Profile()
    if not p or not panel then return end
    local l, b, w, h = panel:GetRect()
    if not l then return end
    local k = panel:GetEffectiveScale() / UIParent:GetEffectiveScale()
    p.prePullX = math.floor((l + w / 2) * k - UIParent:GetWidth() / 2 + 0.5)
    p.prePullY = math.floor((b + h / 2) * k - UIParent:GetHeight() / 2 + 0.5)
    Place()
end

local function NewRow(index)
    local row = CreateFrame("Button", nil, panel, "SecureActionButtonTemplate")
    row:RegisterForClicks("AnyUp", "AnyDown")
    row:SetHeight(ROW_H)
    row:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -30 - (index - 1) * ROW_H)
    row:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -10, -30 - (index - 1) * ROW_H)
    row.hl = row:CreateTexture(nil, "HIGHLIGHT")
    row.hl:SetAllPoints(row)
    row.hl:SetColorTexture(0.75, 0.45, 1, 0.15)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(ROW_H - 4, ROW_H - 4)
    row.icon:SetPoint("LEFT", row, "LEFT", 0, 0)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
    row.status = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.status:SetPoint("RIGHT", row, "RIGHT", 0, 0)
    row:SetScript("OnEnter", function(self)
        if not self.item then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.item.name)
        GameTooltip:AddLine(self.item.action and ("Click: " .. (self.item.action.label or "use it"))
            or "Not in your bags.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:Hide()
    return row
end

local function Build()
    if panel then return end
    panel = CreateFrame("Frame", "WarlockHudPrePullFrame", UIParent, "BackdropTemplate")
    panel:SetSize(300, 60)
    panel:SetFrameStrata("HIGH")
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    panel:SetMovable(true)
    panel:RegisterForDrag("LeftButton")
    if panel.SetBackdrop then
        panel:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8",
            edgeSize = 1 })
        panel:SetBackdropColor(0.06, 0.03, 0.09, 0.92)
        panel:SetBackdropBorderColor(0.55, 0.35, 0.8, 1)
    end
    panel:SetScript("OnDragStart", function(self)
        if InCombatLockdown() then return end
        self:StartMoving()
    end)
    panel:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        SavePosition()
    end)
    titleText = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    titleText:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -9)
    titleText:SetTextColor(1, 0.82, 0.25)
    titleText:SetText("Before the pull")
    local close = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
    close:SetSize(22, 22)
    close:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, 0)
    close:SetScript("OnClick", function() P.Hide() end)
    rows = {}
    for i = 1, MAX_ROWS do rows[i] = NewRow(i) end
    panel:Hide()
    Place()
end

function P.Hide()
    testing = false
    if panel and not InCombatLockdown() then panel:Hide() end
end

-- Opens the list if anything is missing (out of combat only).
function P.Show(reason, force)
    if InCombatLockdown() then return false end
    if not force and not Enabled() then return false end
    Build()
    local items = P.Items()
    if testing and #items == 0 then
        items = { { key = "shadow", name = "Shadow Damage Elixir", icon = 134743,
                status = "|cffff6060missing|r" },
            { key = "spelldamage", name = "Spell Damage Elixir", icon = 134810,
                status = "|cffffb030runs out in 3m|r" },
            { key = "potion", name = "Potion", icon = POTION_ICON, status = "|cffff6060none in your bags|r" } }
    end
    if #items == 0 then
        if panel:IsShown() then panel:Hide() end
        return false
    end
    titleText:SetText(reason == "ready" and "Ready check: before the pull" or "Before the pull")
    local widest = 0
    for i = 1, MAX_ROWS do
        local row, item = rows[i], items[i]
        if item then
            row.item = item
            row.icon:SetTexture(item.icon)
            row.name:SetText(item.name)
            row.status:SetText(item.status or "")
            local action = item.action
            row:SetAttribute("type", action and action.type or nil)
            row:SetAttribute("spell", action and action.spell or nil)
            row:SetAttribute("item", action and action.item or nil)
            row:SetAttribute("macrotext", action and action.macrotext or nil)
            widest = math.max(widest, ROW_H + 8 + (row.name:GetStringWidth() or 0) + 16
                + (row.status:GetStringWidth() or 0))
            row:Show()
        else
            row.item = nil
            row:SetAttribute("type", nil)
            row:Hide()
        end
    end
    local count = math.min(MAX_ROWS, #items)
    panel:SetSize(math.max(260, widest + 20), 38 + count * ROW_H)
    if not panel:IsShown() then hideAt = GetTime() + SHOW_FOR end
    panel:Show()
    return true
end

function P.Test()
    testing = true
    P.Show("test", true)
end
P.StopTest = P.Hide

function P.ResetPosition()
    local p = Profile()
    if p then p.prePullX, p.prePullY = nil, nil end
    Place()
end

local ticker = CreateFrame("Frame")
local since = 0
ticker:SetScript("OnUpdate", function(_, dt)
    since = since + dt
    if since < 0.5 then return end
    since = 0
    if not panel or not panel:IsShown() or InCombatLockdown() then return end
    if GetTime() > hideAt then P.Hide() return end
    -- Refresh as you fix things; close once nothing is left.
    if not testing then P.Show(panel.reason or "boss", false) end
end)

local events = CreateFrame("Frame")
events:RegisterEvent("READY_CHECK")
events:RegisterEvent("PLAYER_TARGET_CHANGED")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:SetScript("OnEvent", function(_, event)
    local p = Profile()
    if event == "PLAYER_REGEN_DISABLED" then
        -- Close before combat locks the secure rows in place.
        testing = false
        if panel then panel:Hide() end
        return
    end
    if not Enabled(p) or InCombatLockdown() then return end
    if event == "READY_CHECK" then
        if p.prePullOnReady ~= false then
            -- Let the missing list catch up with any aura change first.
            C_Timer.After(0.3, function()
                if P.Show("ready") and panel then panel.reason = "ready" end
            end)
        end
    elseif event == "PLAYER_TARGET_CHANGED" then
        if p.prePullOnBoss == false then return end
        local guide = WarlockHudPullGuide
        if not (guide and guide.TargetKind and guide.TargetKind() == "boss") then return end
        local guid = Read(UnitGUID, "target") or "boss"
        local now = GetTime()
        if bossSeen[guid] and now - bossSeen[guid] < BOSS_AGAIN then return end
        bossSeen[guid] = now
        if P.Show("boss") and panel then panel.reason = "boss" end
    end
end)
