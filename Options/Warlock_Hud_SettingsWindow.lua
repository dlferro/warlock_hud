-- Standalone, movable settings window with sidebar navigation.
-- The option pages are the same 720x560 canvas frames the addon has always
-- built; this window only hosts them, so every setting keeps its profile key.
WarlockHudSettingsWindow = {}

local Window = WarlockHudSettingsWindow
-- Pages are built on a 720x560 canvas; the window shows a little more so
-- the sidebar fits every page with room for the status line under it.
local PAGE_WIDTH, PAGE_HEIGHT = 720, 650
local NAV_ROW = 16 -- 24 pages, four headers: must fit above Move everything
local SIDEBAR_WIDTH = 184
local TITLE_HEIGHT = 25
local PADDING = 8
local FRAME_WIDTH = SIDEBAR_WIDTH + PADDING + PAGE_WIDTH + PADDING
local FRAME_HEIGHT = TITLE_HEIGHT + PADDING + PAGE_HEIGHT + PADDING
-- The accent colour (fel green) from the shared Warlock theme.
local GOLD = WarlockHudTheme and WarlockHudTheme.accent or { 1, 0.82, 0.2 }
local THEME = WarlockHudTheme

local pages = {}
local pagesByKey = {}
local groups = {}
local frame, contentHost, scrollFrame, scrollBar
local activeKey
-- Live previews: a band above the page that does not scroll, as in
-- EllesmereUI. previews[key] = { height, build(frame, width), update(frame) }.
local previews = {}
local previewHost
local viewHeight = PAGE_HEIGHT
local hint, retryButton
local HINT = "Changes save immediately.\n/grim toggles this window."

-- Pages keep their 720x560 canvas; anything placed below it scrolls. The
-- page's real height is the lowest shown widget on it.
local function LowestBottom(object, lowest, depth)
    if depth > 4 then return lowest end
    local function Check(item)
        if item.IsShown and not item:IsShown() then return end
        local bottom = item.GetBottom and item:GetBottom()
        if bottom and (not lowest or bottom < lowest) then lowest = bottom end
    end
    for _, region in ipairs({ object:GetRegions() }) do Check(region) end
    for _, child in ipairs({ object:GetChildren() }) do
        if child:IsShown() then
            Check(child)
            lowest = LowestBottom(child, lowest, depth + 1)
        end
    end
    return lowest
end

local function UpdateScroll()
    if not scrollFrame or not contentHost then return end
    local height = PAGE_HEIGHT
    local top = contentHost:GetTop()
    if Window.searching and Window.resultsHeight then
        height = math.max(PAGE_HEIGHT, Window.resultsHeight)
        top = nil
    end
    for _, page in ipairs(pages) do
        if page.key == activeKey and top then
            local lowest = LowestBottom(page.panel, nil, 1)
            if lowest then height = math.max(PAGE_HEIGHT, math.ceil(top - lowest + 16)) end
        end
    end
    contentHost:SetHeight(height)
    local range = math.max(0, height - viewHeight)
    scrollBar:SetMinMaxValues(0, range)
    scrollBar:SetShown(range > 0)
    if scrollBar:GetValue() > range then scrollBar:SetValue(range) end
    scrollFrame:SetVerticalScroll(math.min(scrollBar:GetValue(), range))
end

local function State()
    if type(WarlockHudDB) ~= "table" then return nil end
    if type(WarlockHudDB.settingsWindow) ~= "table" then
        WarlockHudDB.settingsWindow = {}
    end
    return WarlockHudDB.settingsWindow
end

local function AddonVersion()
    local value = C_AddOns and C_AddOns.GetAddOnMetadata
        and C_AddOns.GetAddOnMetadata("Warlock_Hud", "Version")
    if type(value) == "string" and value ~= "" then return value end
end

-- Register a page. Call in display order; groups appear in first-use order.
-- Optional options: visible() hides the page from the sidebar while it
-- returns false (opening it then shows fallback instead), and label()
-- supplies a sidebar label that can change with settings.
function Window.AddPage(key, label, group, panel, options)
    if pagesByKey[key] or not panel then return end
    options = options or {}
    local page = { key = key, label = label, group = group, panel = panel,
        visible = options.visible, labelFn = options.label,
        fallback = options.fallback }
    pages[#pages + 1] = page
    pagesByKey[key] = page
    if group and not groups[group] then
        groups[group] = true
        groups[#groups + 1] = group
    end
    panel:Hide()
    if frame then Window.Rebuild() end
end

-- Puts the pages in Warlock Kit's kind of order: sections grouped by what
-- they are for. layout = { { group, { key, ... } }, ... } (group nil: above
-- the first label). Pages it leaves out keep their group, after these.
function Window.Arrange(layout)
    local ordered, placed, newGroups = {}, {}, {}
    for _, entry in ipairs(layout) do
        local group = entry[1]
        for _, key in ipairs(entry[2]) do
            local page = pagesByKey[key]
            if page and not placed[key] then
                page.group = group
                ordered[#ordered + 1] = page
                placed[key] = true
            end
        end
    end
    for _, page in ipairs(pages) do
        if not placed[page.key] then ordered[#ordered + 1] = page end
    end
    for index = #pages, 1, -1 do pages[index] = nil end
    for index, page in ipairs(ordered) do pages[index] = page end
    for index = #groups, 1, -1 do groups[groups[index]] = nil groups[index] = nil end
    for _, page in ipairs(pages) do
        if page.group and not newGroups[page.group] then
            newGroups[page.group] = true
            groups[page.group] = true
            groups[#groups + 1] = page.group
        end
    end
    if frame then Window.Rebuild() end
end

local function SavePosition()
    local state = State()
    if not state or not frame then return end
    local point, _, relativePoint, x, y = frame:GetPoint(1)
    state.point, state.relativePoint = point, relativePoint
    state.x, state.y = x, y
end

local function RestorePosition()
    frame:ClearAllPoints()
    local state = State()
    if state and type(state.point) == "string" and type(state.x) == "number"
        and type(state.y) == "number" then
        frame:SetPoint(state.point, UIParent, state.relativePoint or state.point,
            state.x, state.y)
    else
        frame:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    end
end

local navButtons = {}
local navHeaders = {}

local function StyleNav(button, active, hovered)
    if active then
        button.background:SetColorTexture(THEME.active[1], THEME.active[2], THEME.active[3], 0.95)
        button.marker:Show()
        button.label:SetTextColor(THEME.accentLight[1], THEME.accentLight[2], THEME.accentLight[3])
    elseif hovered then
        button.background:SetColorTexture(THEME.hover[1], THEME.hover[2], THEME.hover[3], 0.85)
        button.marker:Hide()
        button.label:SetTextColor(THEME.accent[1], THEME.accent[2], THEME.accent[3])
    else
        button.background:SetColorTexture(0, 0, 0, 0)
        button.marker:Hide()
        button.label:SetTextColor(0.86, 0.86, 0.88)
    end
end

local function PageVisible(page)
    return not page.visible or page.visible() ~= false
end

-- Builds (once) and shows the active page's preview, and moves the page
-- below it.
local function LayoutPreview()
    if not scrollFrame then return end
    local spec = activeKey and previews[activeKey]
    for _, other in pairs(previews) do
        if other ~= spec and other.frame then other.frame:Hide() end
    end
    local height = 0
    if spec and previewHost then
        if not spec.frame then
            spec.frame = CreateFrame("Frame", nil, previewHost)
            spec.frame:SetAllPoints(previewHost)
            local ok, err = pcall(spec.build, spec.frame, PAGE_WIDTH)
            if not ok then geterrorhandler()(err) end
        end
        height = spec.height
        spec.frame:Show()
        local ok, err = pcall(spec.update, spec.frame)
        if not ok then geterrorhandler()(err) end
    end
    if previewHost then
        previewHost:SetHeight(math.max(1, height))
        previewHost:SetShown(height > 0)
    end
    viewHeight = PAGE_HEIGHT - height
    scrollFrame:ClearAllPoints()
    scrollFrame:SetPoint("TOPLEFT", frame, "TOPLEFT",
        SIDEBAR_WIDTH + PADDING, -(TITLE_HEIGHT + PADDING + height))
    scrollFrame:SetSize(PAGE_WIDTH, viewHeight)
end

-- Register a page's preview; see previews above.
function Window.SetPreview(key, spec)
    previews[key] = spec
    if frame and frame:IsShown() and key == activeKey then LayoutPreview() end
end

-- Ends every test and sample started from settings or its slash commands
-- (/grimwrack, /grimbars test, /grimticks, the Test buttons). Runs when the
-- settings window closes; each stop does nothing when its test is not on.
function Window.StopTests()
    local function Try(fn, ...)
        if type(fn) ~= "function" then return end
        local ok, err = pcall(fn, ...)
        if not ok then geterrorhandler()(err) end
    end
    local preview = WarlockHudPreview
    Try(preview and preview.Stop) -- Test DoTs, Test procs, proc overlay Test
    local ticks = WarlockHudCastTicks
    Try(ticks and ticks.StopTest) -- Test Wrack, Test channel, /grimticks
    local castBar = WarlockHudCastBar
    Try(castBar and castBar.EndTest) -- Test cast
    local wrack = WarlockHudWrackTimeline
    if wrack and wrack.testing then Try(wrack.SetTesting, false) end -- /grimwrack
    local dotBars = WarlockHudMultiTargetBars
    if dotBars and dotBars.testing then Try(dotBars.SetTesting, false) end -- /grimbars test
    local raid = WarlockHudRaidTools
    Try(raid and raid.StopTest) -- Test timers
    local expiryAlert = WarlockHudExpiryAlert
    Try(expiryAlert and expiryAlert.StopTest) -- Test expiry warning
    Try(WarlockHudPullGuide and WarlockHudPullGuide.StopTest) -- Test opener/burst
    Try(WarlockHudPrePull and WarlockHudPrePull.StopTest) -- Test before the pull
    Try(WarlockHudCloseSummonQueueDemo) -- Test requests
    Try(WarlockHudOptionsStopIconDemo) -- Test all HUD bars
    Try(WarlockHudTips and WarlockHudTips.ClearHighlight) -- Tips page HUD outlines
    local api = WarlockHudAPI
    if api and api.IsMissingBarTestActive and api.IsMissingBarTestActive() then
        Try(api.TestMissingBar) -- /grim testbar
    end
end

-- Redraws the shown preview after a setting changes.
function Window.UpdatePreview()
    local spec = activeKey and previews[activeKey]
    if not spec or not spec.frame or not frame or not frame:IsShown() then return end
    local ok, err = pcall(spec.update, spec.frame)
    if not ok then geterrorhandler()(err) end
end

local HideResults -- (the search results, below)

local function SelectPage(key)
    if HideResults then HideResults() end
    local page = pagesByKey[key] or pages[1]
    if page and not PageVisible(page) then
        page = page.fallback and pagesByKey[page.fallback] or pages[1]
    end
    if not page then return end
    for _, other in ipairs(pages) do
        if other ~= page then other.panel:Hide() end
    end
    activeKey = page.key
    local state = State()
    if state then state.page = page.key end
    local panel = page.panel
    if panel:GetParent() ~= contentHost then panel:SetParent(contentHost) end
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT", contentHost, "TOPLEFT", 0, 0)
    panel:SetSize(PAGE_WIDTH, PAGE_HEIGHT)
    panel:Show()
    LayoutPreview()
    if scrollBar then scrollBar:SetValue(0) end
    UpdateScroll()
    -- Widgets placed on show settle a frame later.
    if C_Timer and C_Timer.After then C_Timer.After(0, UpdateScroll) end
    for _, button in ipairs(navButtons) do
        StyleNav(button, button.key == activeKey, button:IsMouseOver())
    end
end

---------------------------------------------------------------------------
-- Find a setting (as in Warlock Kit): two or more letters in the header's
-- search box list every matching setting from every page; click one to go
-- to its page, scrolled to it, with the row lit briefly.
---------------------------------------------------------------------------
local searchBox, results
local resultRows = {}
local MAX_RESULTS = 40
local RESULT_H = 34

local function PageForPanel(panel)
    for _, page in ipairs(pages) do
        if page.panel == panel then return page end
    end
end

local function Flash(row)
    if not row then return end
    if not row.whudFlash then
        row.whudFlash = row:CreateTexture(nil, "OVERLAY")
        row.whudFlash:SetAllPoints(row)
        row.whudFlash:SetColorTexture(THEME.shadow[1], THEME.shadow[2], THEME.shadow[3], 0.35)
    end
    row.whudFlash:Show()
    if C_Timer and C_Timer.After then
        C_Timer.After(1.4, function() row.whudFlash:Hide() end)
    end
end

local function GoTo(entry)
    local page = PageForPanel(entry.panel)
    if not page then return end
    if searchBox then
        searchBox:SetText("")
        searchBox:ClearFocus()
    end
    SelectPage(page.key)
    if entry.card and not entry.card.open and entry.card.SetOpen then entry.card.SetOpen(true) end
    local function Scroll()
        local top, rowTop = entry.panel:GetTop(), entry.row and entry.row:GetTop()
        if scrollBar and top and rowTop then
            local _, maximum = scrollBar:GetMinMaxValues()
            scrollBar:SetValue(math.max(0, math.min(maximum or 0, top - rowTop - 40)))
        end
        Flash(entry.row)
    end
    if C_Timer and C_Timer.After then C_Timer.After(0.05, Scroll) else Scroll() end
end

HideResults = function()
    Window.searching = nil
    Window.resultsHeight = nil
    if results then results:Hide() end
end

local function ResultRow(index)
    local row = resultRows[index]
    if row then return row end
    row = CreateFrame("Button", nil, results)
    row:SetSize(PAGE_WIDTH - 40, RESULT_H)
    row.back = row:CreateTexture(nil, "BACKGROUND")
    row.back:SetAllPoints(row)
    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.name:SetPoint("TOPLEFT", row, "TOPLEFT", 10, -4)
    row.name:SetPoint("RIGHT", row, "RIGHT", -10, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.where = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.where:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -3)
    row.where:SetPoint("RIGHT", row, "RIGHT", -10, 0)
    row.where:SetJustifyH("LEFT")
    row.where:SetWordWrap(false)
    row:SetScript("OnEnter", function(self)
        self.back:SetColorTexture(THEME.hover[1], THEME.hover[2], THEME.hover[3], 0.9)
        if self.entry and self.entry.tooltip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.entry.text, 1, 1, 1)
            GameTooltip:AddLine(self.entry.tooltip, nil, nil, nil, true)
            GameTooltip:Show()
        end
    end)
    row:SetScript("OnLeave", function(self)
        self.back:SetColorTexture(1, 1, 1, self.stripe)
        GameTooltip:Hide()
    end)
    row:SetScript("OnClick", function(self) if self.entry then GoTo(self.entry) end end)
    resultRows[index] = row
    return row
end

local function Matches(query)
    local named, described, seen = {}, {}, {}
    local index = WarlockHudUI and WarlockHudUI.searchIndex or {}
    for _, entry in ipairs(index) do
        local page = PageForPanel(entry.panel)
        -- (A row in a folded card counts as shown: going to it opens the card.)
        local folded = entry.card and not entry.card.open
        local shown = page and PageVisible(page)
            and (folded or not entry.row or not entry.row.IsShown or entry.row:IsShown())
        if shown and entry.hidden then
            local ok, hidden = pcall(entry.hidden)
            if ok and hidden then shown = false end
        end
        local id = page and (page.key .. "\1" .. entry.text .. "\1" .. (entry.section or ""))
        if shown and not seen[id] then
            local text = entry.text:lower()
            if text:find(query, 1, true) or (entry.section or ""):lower():find(query, 1, true) then
                seen[id] = true
                named[#named + 1] = { entry = entry, page = page }
            elseif entry.tooltip and entry.tooltip:lower():find(query, 1, true) then
                seen[id] = true
                described[#described + 1] = { entry = entry, page = page }
            end
        end
    end
    for _, match in ipairs(described) do named[#named + 1] = match end
    return named
end

local function ShowResults(query)
    if not results then
        results = CreateFrame("Frame", nil, contentHost)
        results:SetPoint("TOPLEFT", contentHost, "TOPLEFT", 0, 0)
        results:SetSize(PAGE_WIDTH, PAGE_HEIGHT)
        results.title = results:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        results.title:SetPoint("TOPLEFT", results, "TOPLEFT", 20, -18)
        results.title:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    end
    Window.searching = true
    for _, page in ipairs(pages) do page.panel:Hide() end
    if previewHost then previewHost:Hide() end
    viewHeight = PAGE_HEIGHT
    scrollFrame:ClearAllPoints()
    scrollFrame:SetPoint("TOPLEFT", frame, "TOPLEFT",
        SIDEBAR_WIDTH + PADDING, -(TITLE_HEIGHT + PADDING))
    scrollFrame:SetSize(PAGE_WIDTH, viewHeight)
    local found = Matches(query)
    local count = math.min(#found, MAX_RESULTS)
    results.title:SetText(#found == 0 and ("No settings match \"" .. query .. "\".")
        or (#found > MAX_RESULTS and ("First " .. MAX_RESULTS .. " of " .. #found .. " settings matching \"" .. query .. "\"")
        or (#found == 1 and "1 setting" or (#found .. " settings")) .. " matching \"" .. query .. "\""))
    local y = -44
    for index = 1, count do
        local row, match = ResultRow(index), found[index]
        row.entry = match.entry
        row.stripe = index % 2 == 1 and 0.035 or 0.015
        row.back:SetColorTexture(1, 1, 1, row.stripe)
        row.name:SetText(match.entry.text)
        local where = match.page.label
        if match.entry.section and match.entry.section ~= match.entry.text then
            where = where .. "  >  " .. match.entry.section
        end
        row.where:SetText(where)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", results, "TOPLEFT", 20, y)
        row:Show()
        y = y - RESULT_H - 2
    end
    for index = count + 1, #resultRows do resultRows[index]:Hide() end
    Window.resultsHeight = -y + 16
    results:Show()
    if scrollBar then scrollBar:SetValue(0) end
    for _, button in ipairs(navButtons) do StyleNav(button, false, button:IsMouseOver()) end
    UpdateScroll()
end

local function CreateSearchBox()
    local box = CreateFrame("EditBox", nil, frame)
    box:SetSize(170, 18)
    box:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -32, -4)
    box:SetFrameLevel(frame:GetFrameLevel() + 10)
    box:SetAutoFocus(false)
    box:SetFontObject("GameFontHighlightSmall")
    box:SetTextInsets(20, 6, 0, 0)
    box:SetMaxLetters(40)
    local back = box:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints(box)
    back:SetColorTexture(0, 0, 0, 0.55)
    local edge = box:CreateTexture(nil, "BORDER")
    edge:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", 0, 0)
    edge:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", 0, 0)
    edge:SetHeight(1)
    edge:SetColorTexture(THEME.shadow[1], THEME.shadow[2], THEME.shadow[3], 0.8)
    local glass = box:CreateTexture(nil, "OVERLAY")
    glass:SetSize(12, 12)
    glass:SetPoint("LEFT", box, "LEFT", 5, 0)
    glass:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
    glass:SetVertexColor(THEME.chevron[1], THEME.chevron[2], THEME.chevron[3])
    local placeholder = box:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    placeholder:SetPoint("LEFT", box, "LEFT", 20, 0)
    placeholder:SetText("Find a setting")
    local function Hint() placeholder:SetShown(box:GetText() == "" and not box:HasFocus()) end
    box:SetScript("OnEditFocusGained", Hint)
    box:SetScript("OnEditFocusLost", Hint)
    box:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
    end)
    box:SetScript("OnEnterPressed", function(self)
        -- Enter goes to the first match.
        local first = resultRows[1]
        if Window.searching and first and first:IsShown() and first.entry then
            GoTo(first.entry)
        else
            self:ClearFocus()
        end
    end)
    box:SetScript("OnTextChanged", function(self)
        Hint()
        local query = (self:GetText() or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
        if #query >= 2 then
            ShowResults(query)
        elseif Window.searching then
            SelectPage(activeKey)
        end
    end)
    searchBox = box
    return box
end

local function OpenKeyBindings()
    if InCombatLockdown() then
        print("|cffff7a7aGrimoire:|r Key bindings open after combat.")
        return
    end
    if Settings and Settings.OpenToCategory and Settings.KEYBINDINGS_CATEGORY_ID then
        frame:Hide()
        Settings.OpenToCategory(Settings.KEYBINDINGS_CATEGORY_ID)
    else
        print("|cffff7a7aGrimoire:|r Open Esc > Options > Keybindings and look for Grimoire.")
    end
end

local function FootButton(parent, text, tooltip, onClick)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(SIDEBAR_WIDTH - 12, 20)
    button.label = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    button.label:SetPoint("LEFT", button, "LEFT", 10, 0)
    button.label:SetText(text)
    button.label:SetTextColor(0.86, 0.86, 0.88)
    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints(button)
    highlight:SetColorTexture(THEME.hover[1], THEME.hover[2], THEME.hover[3], 0.85)
    button:SetScript("OnClick", onClick)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(text, 1, 1, 1)
        GameTooltip:AddLine(tooltip, nil, nil, nil, true)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return button
end

local function NavButton(parent)
    local button = CreateFrame("Button", nil, parent)
    button:SetHeight(NAV_ROW)
    button.background = button:CreateTexture(nil, "BACKGROUND")
    button.background:SetAllPoints(button)
    button.marker = button:CreateTexture(nil, "ARTWORK")
    button.marker:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
    button.marker:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 0, 0)
    button.marker:SetWidth(3)
    button.marker:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
    button.label = button:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    button.label:SetPoint("LEFT", button, "LEFT", 14, 0)
    button.label:SetPoint("RIGHT", button, "RIGHT", -6, 0)
    button.label:SetJustifyH("LEFT")
    button.label:SetWordWrap(false)
    button:SetScript("OnEnter", function(self)
        StyleNav(self, self.key == activeKey, true)
    end)
    button:SetScript("OnLeave", function(self)
        StyleNav(self, self.key == activeKey, false)
    end)
    button:SetScript("OnClick", function(self)
        if self.key ~= activeKey and PlaySound and SOUNDKIT
            and SOUNDKIT.IG_CHARACTER_INFO_TAB then
            PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB)
        end
        SelectPage(self.key)
    end)
    return button
end

-- Lay out the sidebar from the registered pages.
function Window.Rebuild()
    if not frame then return end
    local nav = frame.nav
    for _, button in ipairs(navButtons) do button:Hide() end
    for _, header in ipairs(navHeaders) do header:Hide() end
    local y, buttonIndex, headerIndex = 0, 0, 0
    local function Place(group)
        if group then
            headerIndex = headerIndex + 1
            local header = navHeaders[headerIndex]
            if not header then
                header = nav:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                header:SetJustifyH("LEFT")
                header:SetTextColor(GOLD[1], GOLD[2], GOLD[3], 0.85)
                navHeaders[headerIndex] = header
            end
            header:ClearAllPoints()
            header:SetPoint("TOPLEFT", nav, "TOPLEFT", 8, y - (headerIndex > 1 and 6 or 0))
            header:SetText(string.upper(group))
            header:Show()
            y = y - (headerIndex > 1 and 6 or 0) - 16
        end
        for _, page in ipairs(pages) do
            if page.group == group and PageVisible(page) then
                buttonIndex = buttonIndex + 1
                local button = navButtons[buttonIndex] or NavButton(nav)
                navButtons[buttonIndex] = button
                button.key = page.key
                button.label:SetText(page.labelFn and page.labelFn() or page.label)
                button:ClearAllPoints()
                button:SetPoint("TOPLEFT", nav, "TOPLEFT", 0, y)
                button:SetPoint("TOPRIGHT", nav, "TOPRIGHT", 0, y)
                button:Show()
                StyleNav(button, page.key == activeKey, false)
                y = y - NAV_ROW
            end
        end
    end
    Place(nil)
    if #pages > 0 and pages[1].group == nil then y = y - 4 end
    for _, group in ipairs(groups) do Place(group) end
end

local function CreateWindow()
    frame = CreateFrame("Frame", "WarlockHudSettingsFrame", UIParent)
    frame:SetSize(FRAME_WIDTH, FRAME_HEIGHT)
    frame:SetFrameStrata("HIGH")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:Hide()

    local version = AddonVersion()
    WarlockHudWindowChrome.Apply(frame,
        "Grimoire settings" .. (version and ("  |cff9a9aa0v" .. version .. "|r") or ""),
        function() frame:Hide() end, 0.97, "WarlockHudSettingsFrameClose")

    -- Drag by the title bar only, so page widgets keep their own mouse input.
    local titleBar = CreateFrame("Frame", nil, frame)
    titleBar:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    titleBar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -210, 0)
    titleBar:SetHeight(TITLE_HEIGHT)
    titleBar:EnableMouse(true)
    titleBar:RegisterForDrag("LeftButton")
    titleBar:SetScript("OnDragStart", function() frame:StartMoving() end)
    titleBar:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        SavePosition()
    end)

    -- Sidebar.
    local sidebar = CreateFrame("Frame", nil, frame)
    sidebar:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -TITLE_HEIGHT)
    sidebar:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 1, 1)
    sidebar:SetWidth(SIDEBAR_WIDTH)
    local sidebarBack = sidebar:CreateTexture(nil, "BACKGROUND", nil, 2)
    sidebarBack:SetAllPoints(sidebar)
    sidebarBack:SetColorTexture(THEME.sidebar[1], THEME.sidebar[2], THEME.sidebar[3], 0.92)
    local divider = sidebar:CreateTexture(nil, "ARTWORK")
    divider:SetPoint("TOPRIGHT", sidebar, "TOPRIGHT", 0, 0)
    divider:SetPoint("BOTTOMRIGHT", sidebar, "BOTTOMRIGHT", 0, 0)
    divider:SetWidth(1)
    divider:SetColorTexture(THEME.shadow[1], THEME.shadow[2], THEME.shadow[3], 0.45)

    local logo = sidebar:CreateTexture(nil, "ARTWORK")
    logo:SetSize(34, 34)
    logo:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 10, -10)
    logo:SetTexture("Interface\\Icons\\INV_Misc_Book_06")
    logo:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local name = sidebar:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    name:SetPoint("TOPLEFT", logo, "TOPRIGHT", 8, -1)
    name:SetText("Grimoire")
    local tagline = sidebar:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    tagline:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -3)
    tagline:SetText(version and ("Version " .. version) or "Settings")

    local nav = CreateFrame("Frame", nil, sidebar)
    nav:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 4, -56)
    nav:SetPoint("BOTTOMRIGHT", sidebar, "BOTTOMRIGHT", -5, 112)
    frame.nav = nav

    -- Status at the foot of the sidebar: the save hint, or a pending HUD
    -- update with its Retry button (Window.SetStatus).
    local footLine = sidebar:CreateTexture(nil, "ARTWORK")
    footLine:SetHeight(1)
    footLine:SetPoint("BOTTOMLEFT", sidebar, "BOTTOMLEFT", 8, 58)
    footLine:SetPoint("BOTTOMRIGHT", sidebar, "BOTTOMRIGHT", -8, 58)
    footLine:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.2)
    -- Move everything and Key bindings at the foot of the list, as in
    -- Warlock Kit.
    local keys = FootButton(sidebar, "Key bindings",
        "Opens the game's key bindings; Grimoire's are under its own heading.", OpenKeyBindings)
    keys:SetPoint("BOTTOMLEFT", sidebar, "BOTTOMLEFT", 6, 64)
    local move = FootButton(sidebar, "Move everything",
        "Shows every Grimoire piece on a grid so you can drag them where you want. Done (or /grim move) when you're finished.",
        function()
            if WarlockHudPlace and WarlockHudPlace.Toggle then
                frame:Hide()
                WarlockHudPlace.Toggle()
            end
        end)
    move:SetPoint("BOTTOMLEFT", keys, "TOPLEFT", 0, 2)
    local footTop = sidebar:CreateTexture(nil, "ARTWORK")
    footTop:SetHeight(1)
    footTop:SetPoint("BOTTOMLEFT", move, "TOPLEFT", 2, 4)
    footTop:SetPoint("BOTTOMRIGHT", move, "TOPRIGHT", -2, 4)
    footTop:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.2)
    CreateSearchBox()
    hint = sidebar:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("TOPLEFT", footLine, "BOTTOMLEFT", 2, -8)
    hint:SetWidth(SIDEBAR_WIDTH - 20)
    hint:SetJustifyH("LEFT")
    hint:SetText(HINT)
    retryButton = WarlockHudUI and WarlockHudUI.FlatButton
        and WarlockHudUI.FlatButton(sidebar, "Retry HUD update", SIDEBAR_WIDTH - 20, 20)
    if retryButton then
        retryButton:SetPoint("BOTTOMLEFT", sidebar, "BOTTOMLEFT", 10, 8)
        retryButton:Hide()
    end

    -- Pages scroll with the mouse wheel or the bar on the right when they
    -- are taller than the window.
    scrollFrame = CreateFrame("ScrollFrame", nil, frame)
    scrollFrame:SetPoint("TOPLEFT", frame, "TOPLEFT",
        SIDEBAR_WIDTH + PADDING, -(TITLE_HEIGHT + PADDING))
    scrollFrame:SetSize(PAGE_WIDTH, PAGE_HEIGHT)
    contentHost = CreateFrame("Frame", nil, scrollFrame)
    contentHost:SetSize(PAGE_WIDTH, PAGE_HEIGHT)
    scrollFrame:SetScrollChild(contentHost)

    previewHost = CreateFrame("Frame", nil, frame)
    previewHost:SetPoint("TOPLEFT", frame, "TOPLEFT",
        SIDEBAR_WIDTH + PADDING, -(TITLE_HEIGHT + PADDING))
    previewHost:SetSize(PAGE_WIDTH, 1)
    previewHost:SetClipsChildren(true)
    local previewBack = previewHost:CreateTexture(nil, "BACKGROUND")
    previewBack:SetAllPoints(previewHost)
    previewBack:SetColorTexture(0, 0, 0, 0.35)
    local previewLine = previewHost:CreateTexture(nil, "ARTWORK")
    previewLine:SetHeight(1)
    previewLine:SetPoint("BOTTOMLEFT", previewHost, "BOTTOMLEFT", 0, 0)
    previewLine:SetPoint("BOTTOMRIGHT", previewHost, "BOTTOMRIGHT", 0, 0)
    previewLine:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.35)
    local previewLabel = previewHost:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    previewLabel:SetPoint("TOPLEFT", previewHost, "TOPLEFT", 8, -6)
    previewLabel:SetText("PREVIEW")
    previewHost:Hide()

    scrollBar = CreateFrame("Slider", nil, frame)
    scrollBar:SetOrientation("VERTICAL")
    scrollBar:SetPoint("TOPLEFT", scrollFrame, "TOPRIGHT", 1, 0)
    scrollBar:SetPoint("BOTTOMLEFT", scrollFrame, "BOTTOMRIGHT", 1, 0)
    scrollBar:SetWidth(6)
    scrollBar:SetMinMaxValues(0, 0)
    scrollBar:SetValueStep(1)
    scrollBar:SetObeyStepOnDrag(true)
    local track = scrollBar:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints(scrollBar)
    track:SetColorTexture(0, 0, 0, 0.5)
    local thumb = scrollBar:CreateTexture(nil, "ARTWORK")
    thumb:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.7)
    thumb:SetSize(6, 60)
    scrollBar:SetThumbTexture(thumb)
    scrollBar:SetScript("OnValueChanged", function(_, value)
        scrollFrame:SetVerticalScroll(value)
    end)
    scrollBar:Hide()
    scrollFrame:EnableMouseWheel(true)
    scrollFrame:SetScript("OnMouseWheel", function(_, delta)
        local _, maximum = scrollBar:GetMinMaxValues()
        if maximum <= 0 then return end
        scrollBar:SetValue(math.max(0, math.min(maximum, scrollBar:GetValue() - delta * 50)))
    end)

    frame:SetScript("OnShow", function()
        if PlaySound and SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPEN then
            PlaySound(SOUNDKIT.IG_MAINMENU_OPEN)
        end
    end)
    frame:SetScript("OnHide", function()
        if PlaySound and SOUNDKIT and SOUNDKIT.IG_MAINMENU_CLOSE then
            PlaySound(SOUNDKIT.IG_MAINMENU_CLOSE)
        end
        GameTooltip:Hide()
        Window.StopTests()
    end)

    -- Escape closes the window like other UI panels.
    if UISpecialFrames then
        local listed = false
        for _, value in ipairs(UISpecialFrames) do
            if value == "WarlockHudSettingsFrame" then listed = true break end
        end
        if not listed then table.insert(UISpecialFrames, "WarlockHudSettingsFrame") end
    end

    RestorePosition()
    Window.Rebuild()
end

function Window.Open(key)
    if not frame then CreateWindow() end
    if SettingsPanel and SettingsPanel.IsShown and SettingsPanel:IsShown()
        and HideUIPanel then
        HideUIPanel(SettingsPanel)
    end
    local state = State()
    frame:Show()
    frame:Raise()
    SelectPage(key or activeKey or (state and state.page))
    return true
end

-- True when key names a registered page (/grim <page> opens it).
function Window.HasPage(key)
    return pagesByKey[key] ~= nil
end

function Window.Toggle(key)
    if frame and frame:IsShown() and (not key or key == activeKey) then
        frame:Hide()
        return true
    end
    return Window.Open(key)
end

-- Re-applies page visibility and labels after a setting changes them.
function Window.Refresh()
    if not frame then return end
    Window.Rebuild()
    UpdateScroll()
    -- Pages re-lay out (hidden settings close up) later in the same refresh.
    if C_Timer and C_Timer.After then C_Timer.After(0, UpdateScroll) end
    local active = activeKey and pagesByKey[activeKey]
    if active and not PageVisible(active) and frame:IsShown() then
        SelectPage(activeKey)
    end
end

-- text nil: the usual hint. Otherwise text in orange, and a Retry button
-- that runs onRetry (greyed while canRetry is false).
function Window.SetStatus(text, onRetry, canRetry)
    if not hint then return end
    if not text then
        hint:SetText(HINT)
        hint:SetTextColor(0.5, 0.5, 0.5)
        if retryButton then retryButton:Hide() end
        return
    end
    hint:SetText(text)
    hint:SetTextColor(1, 0.65, 0.25)
    if retryButton then
        retryButton:SetScript("OnClick", function() if onRetry then onRetry() end end)
        retryButton:SetEnabled(canRetry and true or false)
        retryButton:SetShown(onRetry ~= nil)
    end
end

function Window.IsShown()
    return frame ~= nil and frame:IsShown()
end

function Window.ResetPosition()
    local state = State()
    if state then state.point, state.relativePoint, state.x, state.y = nil, nil, nil, nil end
    if frame then RestorePosition() end
end

---------------------------------------------------------------------------
-- /grim uicheck: opens every page in turn and lists controls whose boxes
-- overlap, or that run past the page's right edge.
---------------------------------------------------------------------------
local CONTROL_TYPES = { Button = true, CheckButton = true, Slider = true, EditBox = true }

local function Box(item)
    local left, right = item:GetLeft(), item:GetRight()
    local top, bottom = item:GetTop(), item:GetBottom()
    if not left or not right or not top or not bottom then return nil end
    if item.GetStringWidth then
        local width = item:GetStringWidth() or 0
        local justify = item.GetJustifyH and item:GetJustifyH() or "LEFT"
        if width > 0 and width < right - left and not (item.CanWordWrap and item:CanWordWrap()
            and item.GetNumLines and (item:GetNumLines() or 1) > 1) then
            if justify == "RIGHT" then left = right - width
            elseif justify == "CENTER" then
                local middle = (left + right) / 2
                left, right = middle - width / 2, middle + width / 2
            else right = left + width end
        end
    end
    if right - left < 2 or top - bottom < 2 then return nil end
    return { left = left, right = right, top = top, bottom = bottom }
end

local function Describe(item)
    local text = item.GetText and item:GetText()
    if type(text) ~= "string" or text == "" then
        local label = item.Text or item.text
        text = label and label.GetText and label:GetText()
    end
    if type(text) ~= "string" or text == "" then text = item.GetObjectType and item:GetObjectType() or "?" end
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("\n", " ")
    if #text > 34 then text = text:sub(1, 32) .. ".." end
    return '"' .. text .. '"'
end

local function Collect(object, list, depth)
    if depth > 8 then return end
    for _, region in ipairs({ object:GetRegions() }) do
        if region.GetText and region:IsVisible() then
            local text = region:GetText()
            if type(text) == "string" and text:match("%S") then
                list[#list + 1] = { item = region, owner = object }
            end
        end
    end
    for _, child in ipairs({ object:GetChildren() }) do
        if child:IsVisible() then
            if CONTROL_TYPES[child:GetObjectType()] then
                list[#list + 1] = { item = child, owner = child }
            end
            Collect(child, list, depth + 1)
        end
    end
end

local function Inside(owner, other)
    local parent = owner
    while parent do
        if parent == other then return true end
        parent = parent.GetParent and parent:GetParent()
    end
    return false
end

local function ScanPage(page, report)
    local list, problems = {}, 0
    Collect(page.panel, list, 1)
    local edge = page.panel:GetRight()
    for _, entry in ipairs(list) do entry.box = Box(entry.item) end
    for index, a in ipairs(list) do
        if a.box and edge and a.box.right > edge + 2 and problems < 10 then
            problems = problems + 1
            report(page.label .. ": " .. Describe(a.item) .. " runs past the right edge")
        end
        for other = index + 1, #list do
            local b = list[other]
            if a.box and b.box and not Inside(a.owner, b.owner) and not Inside(b.owner, a.owner) then
                local w = math.min(a.box.right, b.box.right) - math.max(a.box.left, b.box.left)
                local h = math.min(a.box.top, b.box.top) - math.max(a.box.bottom, b.box.bottom)
                if w > 3 and h > 3 and problems < 10 then
                    problems = problems + 1
                    report(page.label .. ": " .. Describe(a.item) .. " overlaps " .. Describe(b.item))
                end
            end
        end
    end
    return problems
end

function Window.CheckOverlaps(report)
    if InCombatLockdown() then report("Run this out of combat.") return end
    if not Window.Open() then return end
    local queue = {}
    for _, page in ipairs(pages) do
        if PageVisible(page) then queue[#queue + 1] = page end
    end
    local returnTo, total, index = activeKey, 0, 0
    local function Step()
        index = index + 1
        local page = queue[index]
        if not page then
            SelectPage(returnTo)
            report(total == 0 and ("No overlaps found on " .. #queue .. " pages.")
                or (total .. " problem(s) found."))
            return
        end
        SelectPage(page.key)
        C_Timer.After(0.1, function()
            total = total + ScanPage(page, report)
            Step()
        end)
    end
    Step()
end

-- Key binding (Bindings.xml) and global helpers.
BINDING_HEADER_WARLOCKHUD = "Grimoire"
BINDING_NAME_WARLOCKHUD_TOGGLE_SETTINGS = "Toggle settings window"
BINDING_NAME_WARLOCKHUD_TRIM_SHARD = "Trim one Soul Shard"
_G["BINDING_NAME_CLICK WarlockHudLauncherButton:LeftButton"] = "Open or close the tool ring (Keep the ring open off)"
_G["BINDING_NAME_CLICK WarlockHudToolDemon:LeftButton"] = "Utility: summon your favorite demon"
_G["BINDING_NAME_CLICK WarlockHudToolBuffs:LeftButton"] = "Utility: cast your favorite buff"
_G["BINDING_NAME_CLICK WarlockHudToolStones:LeftButton"] = "Utility: use your favorite stone"
_G["BINDING_NAME_CLICK WarlockHudToolSacrifice:LeftButton"] = "Utility: Demonic Sacrifice"
_G["BINDING_NAME_CLICK WarlockHudToolSummon:LeftButton"] = "Utility: Ritual of Summoning"
for index = 1, 6 do
    _G["BINDING_NAME_CLICK WarlockHudRebuff" .. index .. ":LeftButton"] = "Rebuff button " .. index
        .. (index == 1 and " (leftmost, under the orb)" or "")
end

function WarlockHudToggleSettings(key)
    return Window.Toggle(key)
end
