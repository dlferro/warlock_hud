-- Floating Warlock HUD button: a small icon you can place anywhere on the
-- screen. Left-click opens a menu of Warlock HUD windows, right-click opens
-- the settings, Shift-drag moves it. It does no work until clicked or
-- dragged (no OnUpdate while idle).
WarlockHudLauncher = {}

local launcher = WarlockHudLauncher
local GOLD = { 1, 0.82, 0.2 }
local SIZE = 34
local DEFAULT_X, DEFAULT_Y = -330, -170
local button, menu

local function Profile()
    return WarlockHudAPI and WarlockHudAPI.GetProfile and WarlockHudAPI.GetProfile() or nil
end

local function Print(text)
    print("|cff9482c9Warlock HUD:|r " .. text)
end

local function Place()
    local p = Profile()
    local x = p and tonumber(p.launcherX) or DEFAULT_X
    local y = p and tonumber(p.launcherY) or DEFAULT_Y
    button:ClearAllPoints()
    button:SetPoint("CENTER", UIParent, "CENTER", x, y)
end

local function SavePosition()
    local p = Profile()
    if not p then return end
    local bx, by = button:GetCenter()
    local ux, uy = UIParent:GetCenter()
    if not bx or not ux then return end
    local scale = button:GetEffectiveScale() / UIParent:GetEffectiveScale()
    p.launcherX = math.floor(bx * scale - ux + 0.5)
    p.launcherY = math.floor(by * scale - uy + 0.5)
    Place()
end

---------------------------------------------------------------------------
-- Menu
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
    -- Closes a moment after the pointer leaves it and the button. The
    -- check runs only while the menu is open.
    menu:SetScript("OnUpdate", function(self, elapsed)
        if self:IsMouseOver() or (button and button:IsMouseOver()) then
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
    local _, y = button:GetCenter()
    local _, height = UIParent:GetCenter()
    if y and height and y > height then
        menu:SetPoint("TOPLEFT", button, "BOTTOMRIGHT", -4, -2)
    else
        menu:SetPoint("BOTTOMLEFT", button, "TOPRIGHT", -4, 2)
    end
    menu:Show()
end

---------------------------------------------------------------------------
-- Button
---------------------------------------------------------------------------
local function Create()
    button = CreateFrame("Button", "WarlockHudLauncherButton", UIParent)
    button:SetSize(SIZE, SIZE)
    button:SetFrameStrata("MEDIUM")
    button:SetClampedToScreen(true)
    button:SetMovable(true)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    local edge = button:CreateTexture(nil, "BACKGROUND")
    edge:SetAllPoints(button)
    edge:SetColorTexture(0, 0, 0, 1)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", button, "TOPLEFT", 2, -2)
    icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -2, 2)
    icon:SetTexture(626007)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local ring = {}
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local line = button:CreateTexture(nil, "OVERLAY")
        if side == "TOP" or side == "BOTTOM" then
            line:SetHeight(1)
            line:SetPoint(side .. "LEFT", button, side .. "LEFT")
            line:SetPoint(side .. "RIGHT", button, side .. "RIGHT")
        else
            line:SetWidth(1)
            line:SetPoint("TOP" .. side, button, "TOP" .. side)
            line:SetPoint("BOTTOM" .. side, button, "BOTTOM" .. side)
        end
        ring[#ring + 1] = line
    end
    local function Ring(alpha)
        for _, line in ipairs(ring) do line:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], alpha) end
    end
    Ring(0.5)
    button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")

    button:SetScript("OnClick", function(_, mouse)
        if mouse == "RightButton" then
            HideMenu()
            if WarlockHudSettingsWindow then WarlockHudSettingsWindow.Toggle() end
        else
            ToggleMenu()
        end
    end)
    button:SetScript("OnDragStart", function(self)
        local p = Profile()
        if p and p.launcherLocked then return end
        if not IsShiftKeyDown() then return end
        HideMenu()
        GameTooltip:Hide()
        self:StartMoving()
    end)
    button:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        SavePosition()
    end)
    button:SetScript("OnEnter", function(self)
        Ring(0.95)
        if menu and menu:IsShown() then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Warlock HUD")
        GameTooltip:AddLine("Click: summon queue, Multi-Target, assignments, settings.", 1, 1, 1, true)
        GameTooltip:AddLine("Right-click: settings.", 1, 1, 1, true)
        local p = Profile()
        if p and p.launcherLocked then
            GameTooltip:AddLine("Position locked (General settings).", 0.6, 0.6, 0.6, true)
        else
            GameTooltip:AddLine("Shift-drag: move.", 0.6, 0.6, 0.6, true)
        end
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function()
        Ring(0.5)
        GameTooltip:Hide()
    end)
end

function launcher.Refresh()
    local p = Profile()
    local show = p and p.launcherEnabled ~= false
        and (not WarlockHudAPI.IsAddonEnabled or WarlockHudAPI.IsAddonEnabled())
    if not show then
        if button then button:Hide() end
        HideMenu()
        return
    end
    if not button then Create() end
    Place()
    button:Show()
end

function launcher.ResetPosition()
    local p = Profile()
    if p then p.launcherX, p.launcherY = nil, nil end
    launcher.Refresh()
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function()
    if C_Timer and C_Timer.After then C_Timer.After(0, launcher.Refresh) else launcher.Refresh() end
end)
