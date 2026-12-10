---------------------------------------------------------------------------
-- Move mode: placing Grimoire's HUD pieces the Warlock Kit way.
--
-- /grim move, the orb's Windows menu or the settings' Quick Actions turn it
-- on. Every HUD piece shows its handle (as in Edit Mode), the screen gets a
-- gold grid out from its middle, and a small bar at the top has the grid
-- size, Snap and Done (Esc closes it too). Combat ends it.
--
-- Dragging a handle moves the piece live: it lines up with the screen's
-- middle lines and the other pieces' edges and middles (a bright guide line
-- shows what it lined up with), or else its left and top edges go on the
-- grid. Hold Shift to place it freely.
--
-- Blizzard's Edit Mode still moves the same handles. There the pieces line
-- up with each other the same way, and with Edit Mode's own grid while that
-- grid is showing.
--
-- Each handle calls Begin on its drag start and Stop on its drag stop, then
-- saves where its anchor ended up, as it always has.
---------------------------------------------------------------------------

WarlockHudPlace = {}
local P = WarlockHudPlace

local GOLD = { 1, 0.82, 0.2 }
local GRID_SIZES = { 8, 16, 24, 32 }
local ALIGN = 8 -- how close (UI units) before a piece lines up with something

local active = false
local drag, gridFrame, guides, bar
local handles = {} -- [key] = { handle = , anchor = }

local function Profile()
    return WarlockHudAPI and WarlockHudAPI.GetProfile and WarlockHudAPI.GetProfile() or nil
end

local function Print(text)
    print("|cff9482c9Grimoire:|r " .. text)
end

-- Move mode's grid size and Snap (kept in the profile).
local function Cfg()
    local p = Profile() or {}
    local step = tonumber(p.placeGrid) or 16
    return step, p.placeSnap ~= false, p
end

local function EditModeOpen()
    return EditModeManagerFrame and EditModeManagerFrame:IsShown() or false
end

-- The grid a dragged piece goes on: move mode's, or Edit Mode's while its
-- grid is showing.
local function GridStep()
    if active then
        local step, snapping = Cfg()
        return snapping and step or nil
    end
    local g = EditModeManagerFrame and EditModeManagerFrame.Grid
    if g and g:IsShown() and type(g.gridSpacing) == "number" and g.gridSpacing > 0 then
        return g.gridSpacing
    end
end

local function AlignOn()
    if active then
        local _, snapping = Cfg()
        return snapping
    end
    return true
end

-- A frame's box in UIParent units from the bottom left: left, bottom, width, height.
local function Box(f)
    if not (f and f.GetRect) then return nil end
    local l, b, w, h = f:GetRect()
    if not l then return nil end
    local k = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
    return l * k, b * k, w * k, h * k
end

local function Cursor()
    local x, y = GetCursorPosition()
    local s = UIParent:GetEffectiveScale()
    return x / s, y / s
end

local function Round(v, step) return math.floor(v / step + 0.5) * step end

---------------------------------------------------------------------------
-- Handles
---------------------------------------------------------------------------

-- A piece's drag handle, so the others can line up with it.
function P.Register(key, handle, anchor)
    handles[key] = { handle = handle, anchor = anchor }
end

-- Whether f hangs off the piece being dragged (it moves with it, as the
-- Cooldowns row does under Target DoTs), so it is no line to line up with.
local function HangsOff(f, skip)
    for _ = 1, 6 do
        if not f or f == UIParent then return false end
        if f == skip then return true end
        local _, rel = f:GetPoint(1)
        f = rel
    end
    return false
end

-- What a piece can line up with along one axis: the screen's middle line,
-- the other pieces' handles and the shard orb (edges and middles).
local function Targets(skip, vertical)
    local list = { vertical and UIParent:GetWidth() / 2 or UIParent:GetHeight() / 2 }
    local function Add(f)
        if not (f and f:IsVisible()) or HangsOff(f, skip) then return end
        local l, b, w, h = Box(f)
        if not l then return end
        if vertical then
            list[#list + 1] = l
            list[#list + 1] = l + w / 2
            list[#list + 1] = l + w
        else
            list[#list + 1] = b
            list[#list + 1] = b + h / 2
            list[#list + 1] = b + h
        end
    end
    for _, entry in pairs(handles) do
        if entry.anchor ~= skip and entry.handle:IsVisible() then Add(entry.anchor) end
    end
    Add(_G.WarlockHudLauncherButton)
    return list
end

-- The nearest target to any of the values, if one is close: the shift and the line.
local function Nearest(values, targets)
    local best, bestD, at
    for _, v in ipairs(values) do
        for _, t in ipairs(targets) do
            local d = math.abs(v - t)
            if d <= ALIGN and (not bestD or d < bestD) then
                best, bestD, at = t - v, d, t
            end
        end
    end
    return best, at
end

local function Snap(anchor, l, b, w, h)
    if IsShiftKeyDown() then return l, b end
    local gx, gy
    if AlignOn() then
        local dx, dy
        dx, gx = Nearest({ l, l + w / 2, l + w }, Targets(anchor, true))
        dy, gy = Nearest({ b, b + h / 2, b + h }, Targets(anchor, false))
        if dx then l = l + dx end
        if dy then b = b + dy end
        local step = GridStep()
        if step then
            -- Otherwise its left and top edges on the grid, out from the middle.
            local mx, my = UIParent:GetWidth() / 2, UIParent:GetHeight() / 2
            if not dx then l = mx + Round(l - mx, step) end
            if not dy then b = my + Round(b + h - my, step) - h end
        end
    end
    return l, b, gx, gy
end

---------------------------------------------------------------------------
-- Guide lines (also in Edit Mode)
---------------------------------------------------------------------------

local function Guide(vx, hy)
    if not guides then
        guides = CreateFrame("Frame", nil, UIParent)
        guides:SetAllPoints(UIParent)
        guides:SetFrameStrata("FULLSCREEN")
        guides:EnableMouse(false)
        guides.v = guides:CreateTexture(nil, "OVERLAY")
        guides.v:SetWidth(2)
        guides.v:SetColorTexture(1, 0.85, 0.45, 0.9)
        guides.h = guides:CreateTexture(nil, "OVERLAY")
        guides.h:SetHeight(2)
        guides.h:SetColorTexture(1, 0.85, 0.45, 0.9)
    end
    guides.v:ClearAllPoints()
    guides.h:ClearAllPoints()
    if vx then
        guides.v:SetPoint("TOP", UIParent, "TOPLEFT", vx, 0)
        guides.v:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", vx, 0)
        guides.v:Show()
    else
        guides.v:Hide()
    end
    if hy then
        guides.h:SetPoint("LEFT", UIParent, "BOTTOMLEFT", 0, hy)
        guides.h:SetPoint("RIGHT", UIParent, "BOTTOMRIGHT", 0, hy)
        guides.h:Show()
    else
        guides.h:Hide()
    end
end

---------------------------------------------------------------------------
-- Dragging
---------------------------------------------------------------------------

local driver = CreateFrame("Frame")
driver:Hide()
driver:SetScript("OnUpdate", function()
    local d = drag
    if not d then driver:Hide() return end
    if InCombatLockdown() then P.Stop() return end
    local mx, my = Cursor()
    if not d.moved and math.abs(mx - d.x0) + math.abs(my - d.y0) < 2 then return end
    d.moved = true
    local l, b, gx, gy = Snap(d.anchor, mx + d.offX, my + d.offY, d.w, d.h)
    local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
    l = math.max(0, math.min(sw - d.w, l))
    b = math.max(0, math.min(sh - d.h, b))
    local k = d.anchor:GetEffectiveScale() / UIParent:GetEffectiveScale()
    d.anchor:ClearAllPoints()
    if d.point == "LEFT" then
        d.anchor:SetPoint("LEFT", UIParent, "BOTTOMLEFT", l / k, (b + d.h / 2) / k)
    else
        d.anchor:SetPoint("CENTER", UIParent, "BOTTOMLEFT", (l + d.w / 2) / k, (b + d.h / 2) / k)
    end
    Guide(gx, gy)
end)

-- A handle's drag starts: anchor follows the pointer, kept by point
-- ("CENTER", or "LEFT" for the rows saved by their left edge).
function P.Begin(anchor, point)
    if InCombatLockdown() or not anchor then return end
    local l, b, w, h = Box(anchor)
    if not l then return end
    local mx, my = Cursor()
    drag = { anchor = anchor, point = point or "CENTER", offX = l - mx, offY = b - my,
        w = w, h = h, x0 = mx, y0 = my }
    driver:Show()
end

-- The drag ends (before the handle saves). Returns whether it moved.
function P.Stop()
    local d = drag
    drag = nil
    driver:Hide()
    Guide(nil, nil)
    return d and d.moved or false
end

---------------------------------------------------------------------------
-- The grid and the bar at the top
---------------------------------------------------------------------------

local function DrawGrid()
    if not gridFrame then return end
    local step = Cfg()
    local w, h = UIParent:GetWidth(), UIParent:GetHeight()
    local n = 0
    local function Add(vertical, at)
        n = n + 1
        local t = gridFrame.lines[n]
        if not t then
            t = gridFrame:CreateTexture(nil, "ARTWORK")
            gridFrame.lines[n] = t
        end
        t:ClearAllPoints()
        t:Show()
        local centre = math.abs(at) < 0.5
        t:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], centre and 0.45 or 0.1)
        if vertical then
            t:SetWidth(centre and 2 or 1)
            t:SetPoint("TOP", UIParent, "TOP", at, 0)
            t:SetPoint("BOTTOM", UIParent, "BOTTOM", at, 0)
        else
            t:SetHeight(centre and 2 or 1)
            t:SetPoint("LEFT", UIParent, "LEFT", 0, at)
            t:SetPoint("RIGHT", UIParent, "RIGHT", 0, at)
        end
    end
    for x = 0, w / 2, step do
        Add(true, x)
        if x > 0 then Add(true, -x) end
    end
    for y = 0, h / 2, step do
        Add(false, y)
        if y > 0 then Add(false, -y) end
    end
    for i = n + 1, #gridFrame.lines do gridFrame.lines[i]:Hide() end
end

local function BuildGrid()
    -- Under the HUD, so the pieces stay bright over its shade.
    gridFrame = CreateFrame("Frame", nil, UIParent)
    gridFrame:SetAllPoints(UIParent)
    gridFrame:SetFrameStrata("BACKGROUND")
    gridFrame:EnableMouse(false)
    local shade = gridFrame:CreateTexture(nil, "BACKGROUND")
    shade:SetAllPoints()
    shade:SetColorTexture(0, 0, 0, 0.35)
    gridFrame.lines = {}
    gridFrame:SetScript("OnSizeChanged", function() if gridFrame:IsShown() then DrawGrid() end end)
    gridFrame:Hide()
end

local function SmallButton(parent, text, w, fn)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w, 22)
    b:SetText(text)
    b:SetScript("OnClick", fn)
    return b
end

local function BuildBar()
    bar = CreateFrame("Frame", "WarlockHudMoveBar", UIParent, "BackdropTemplate")
    bar:SetSize(380, 64)
    bar:SetPoint("TOP", 0, -20)
    bar:SetFrameStrata("FULLSCREEN_DIALOG")
    bar:EnableMouse(true)
    bar:SetMovable(true)
    bar:SetClampedToScreen(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", bar.StartMoving)
    bar:SetScript("OnDragStop", bar.StopMovingOrSizing)
    if bar.SetBackdrop then
        bar:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        bar:SetBackdropColor(0.05, 0.05, 0.06, 0.94)
        bar:SetBackdropBorderColor(GOLD[1], GOLD[2], GOLD[3], 0.45)
    end
    if UISpecialFrames then table.insert(UISpecialFrames, "WarlockHudMoveBar") end -- Esc closes it

    local title = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 12, -9)
    title:SetText("Moving Grimoire")
    local hint = bar:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("LEFT", title, "RIGHT", 10, 0)
    hint:SetText("Drag to move, Shift for free")

    local grid = SmallButton(bar, "", 80, nil)
    grid:SetPoint("BOTTOMLEFT", 12, 10)
    local snap = CreateFrame("CheckButton", nil, bar, "UICheckButtonTemplate")
    snap:SetSize(24, 24)
    snap:SetPoint("BOTTOMLEFT", 100, 9)
    local snapLabel = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    snapLabel:SetPoint("LEFT", snap, "RIGHT", 2, 0)
    snapLabel:SetText("Snap")
    local function Paint()
        local step, snapping = Cfg()
        grid:SetText("Grid " .. step)
        snap:SetChecked(snapping)
    end
    bar.paint = Paint
    -- Grid size steps through the sizes.
    grid:SetScript("OnClick", function()
        local step, _, p = Cfg()
        local i = 1
        for n, g in ipairs(GRID_SIZES) do if g == step then i = n end end
        p.placeGrid = GRID_SIZES[i % #GRID_SIZES + 1]
        DrawGrid()
        Paint()
    end)
    snap:SetScript("OnClick", function(self)
        local _, _, p = Cfg()
        p.placeSnap = self:GetChecked() and true or false
        Paint()
    end)
    snap:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Snap")
        GameTooltip:AddLine("Line pieces up with the grid, the middle of the screen and each other as you drag. Shift places freely either way.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    snap:SetScript("OnLeave", function() GameTooltip:Hide() end)

    local done = SmallButton(bar, "Done", 70, function() bar:Hide() end)
    done:SetPoint("BOTTOMRIGHT", -12, 10)
    local editMode = SmallButton(bar, "Edit Mode", 86, function()
        if InCombatLockdown() or not EditModeManagerFrame or not ShowUIPanel then return end
        bar:Hide()
        ShowUIPanel(EditModeManagerFrame)
    end)
    editMode:SetPoint("RIGHT", done, "LEFT", -6, 0)
    editMode:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Blizzard's Edit Mode")
        GameTooltip:AddLine("Moves Grimoire's pieces together with the game's own frames.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    editMode:SetScript("OnLeave", function() GameTooltip:Hide() end)

    bar:Hide()
    -- Done or Esc ends move mode. (Set only now: a new frame starts shown.)
    bar:SetScript("OnHide", function() if active then P.SetActive(false) end end)
end

local function Refresh()
    -- The handles follow on their own (each checks Active a few times a second).
    if WarlockHudUtilityBar and WarlockHudUtilityBar.Refresh and not InCombatLockdown() then
        pcall(WarlockHudUtilityBar.Refresh)
    end
end

---------------------------------------------------------------------------
-- Move mode on and off
---------------------------------------------------------------------------

function P.Active() return active end

-- Move mode or Edit Mode: the handles show and hidden rows come out.
function P.Editing() return active or EditModeOpen() end

function P.SetActive(on)
    on = on and true or false
    if on == active then return end
    if on and InCombatLockdown() then
        Print("Grimoire's pieces can be moved after combat.")
        return
    end
    if on and EditModeOpen() and HideUIPanel then HideUIPanel(EditModeManagerFrame) end
    active = on
    if on then
        if not gridFrame then BuildGrid() end
        if not bar then BuildBar() end
        DrawGrid()
        gridFrame:Show()
        bar.paint()
        bar:Show()
    else
        P.Stop()
        if gridFrame then gridFrame:Hide() end
        if bar and bar:IsShown() then bar:Hide() end
    end
    Refresh()
end

function P.Toggle() P.SetActive(not active) end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_DISABLED" then
        if drag then P.Stop() end
        if active then
            P.SetActive(false)
            Print("Move mode closed for combat.")
        end
    elseif event == "PLAYER_LOGIN" then
        -- Opening Blizzard's Edit Mode takes over from move mode.
        if EditModeManagerFrame and EditModeManagerFrame.HookScript then
            EditModeManagerFrame:HookScript("OnShow", function()
                if active then P.SetActive(false) end
            end)
        end
    end
end)
