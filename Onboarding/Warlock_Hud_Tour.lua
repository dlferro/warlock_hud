-- Grimoire tour: a step-by-step look at the addon. Each step outlines a
-- piece of the HUD in gold (when it is on screen) and explains it in a card
-- next to it, with Back / Next. Plain frames only: nothing here is secure,
-- so the tour never touches protected buttons and can stay open in combat.
-- It starts by itself once, after Getting Started is done and out of
-- combat (WarlockHudDB.tourSeen), and again from /grim tour, Settings > Overview,
-- or the shard orb's right-click menu.
WarlockHudTour = {}
local tour = WarlockHudTour

local GOLD = { 1, 0.82, 0.2 }
local FEL = { 0.58, 0.51, 0.79 }
local CARD_W = 380
local PAD = 8

local card, outline, step

local function Api() return WarlockHudAPI end

local function Anchors()
    local api = Api()
    local ok, anchors = pcall(function() return api and api.GetDemoAnchors and api.GetDemoAnchors() end)
    return ok and anchors or {}
end

local function RingOpen()
    local ring = _G.WarlockHudUtilityBarFrame
    return ring and ring:IsVisible() or false
end

---------------------------------------------------------------------------
-- Steps. targets() returns the frames to outline (any that are hidden are
-- skipped); text may be a function for wording that depends on the screen.
---------------------------------------------------------------------------
local STEPS = {
    { title = "Welcome to Grimoire",
      text = "A quick look at what's on your screen and how to use it. Each step outlines a part of the "
          .. "HUD in gold. Use Next and Back, or press Esc to stop. You can take the tour again any time: "
          .. "type /grim tour, use Settings > Overview, or right-click the shard orb." },
    { title = "Target DoTs",
      targets = function() return { Anchors().main } end,
      text = "Your DoTs and curse on your current target, with the game's own countdowns. An icon in colour "
          .. "is up; grey is missing. Icons fade when no enemy is targeted and turn red when it's out of "
          .. "range. A gold pulse means it's time to refresh: start the re-cast so it lands as the old one ends." },
    { title = "Mana bar and TapWise",
      targets = function() return { WarlockHudBars and WarlockHudBars.ManaFrame and WarlockHudBars.ManaFrame() } end,
      text = "Your mana. The block after the blue fill shows how much mana one Life Tap would give you: "
          .. "green means tap, red means your health is too low to tap safely. The tick marks the level to "
          .. "tap below, and the Life Tap icon at the right end lights up when a tap is worth it." },
    { title = "Cooldowns",
      targets = function() return { Anchors().utility } end,
      text = "Healthstone, Soulstone, Fear, Banish, Death Coil, racials and your demon's abilities, with "
          .. "countdowns, so you know what's ready before you need it." },
    { title = "Buffs and consumes",
      targets = function() local a = Anchors() return { a.buffs, a.consumes } end,
      text = "Your armor, group buffs, food, flasks, elixirs and weapon oil. Anything missing pulses red so "
          .. "you notice it before the pull. Rows that are hidden out of combat show again in combat." },
    { title = "Procs",
      targets = function() return { Anchors().procs } end,
      text = "Nightfall, Decimation and other procs appear here only while they're active, with a glow. "
          .. "Nightfall means your next Shadow Bolt is instant: use it before it fades." },
    { title = "The shard orb",
      targets = function() return { WarlockHudLauncher and WarlockHudLauncher.Orb and WarlockHudLauncher.Orb() } end,
      text = "It shows how many Soul Shards you carry. A purple ring is fine, a pulsing red ring means "
          .. "you're running low, and amber means you carry too many. When you have more than you keep, a "
          .. "red badge shows the extra: click it to destroy one, out of combat. Drag the orb to move it, "
          .. "and right-click it for Grimoire's windows." },
    { title = "The tool ring",
      targets = function() return { _G.WarlockHudUtilityBarFrame, _G.WarlockHudUtilityPinnedFrame } end,
      text = function()
          local lead = RingOpen() and "" or "Left-click the orb to open the ring. "
          return lead .. "Your warlock tools sit around the orb: Soul Shards, Summon demon, Buffs, Stones, "
              .. "Demonic Sacrifice, Ritual of Summoning and Windows. A button with a small purple arrow holds"
              .. "a list: left-click casts your favourite, right-click opens the list, click a name to cast it, "
              .. "and Shift+click a name to make it your favourite (it gets a star). Right-click Ritual of "
              .. "Summoning for the summon queue."
      end },
    { title = "Fix-it row",
      targets = function() return { WarlockHudLauncher and WarlockHudLauncher.Fixits and WarlockHudLauncher.Fixits() } end,
      text = "Under the orb, one button for each thing you can fix yourself: missing armor, demon, "
          .. "Healthstone, Soulstone or Soul Link, someone waiting for a summon, and food, flask, elixirs or "
          .. "oil you carry but haven't used. Click one to fix it. A gold ring that drains means it's about "
          .. "to run out, and one click renews it. Bind keys in Key Bindings > Grimoire > Rebuff button 1-6, "
          .. "counted from the left. The row is empty when nothing needs fixing." },
    { title = "Multi-Target DoTs",
      text = "For pulls with several enemies: one row per mob with your DoTs, its health, your threat and "
          .. "an estimate of the damage your DoTs still have to deal. Show or hide it from the orb's "
          .. "right-click menu or /grim mtd, out of combat. Drag its title to move it." },
    { title = "Fight Review",
      action = { text = "Open Fight Review", run = function()
          if WarlockHudFightReview and WarlockHudFightReview.Open then WarlockHudFightReview.Open(1) end
      end },
      text = "After each fight, Grimoire grades how you played and lists the top things to fix: DoT uptime, "
          .. "idle time, mana errors, failed casts and more. Open it from the orb's right-click menu or "
          .. "/grim review. It has its own guide behind the ? button." },
    { title = "Settings",
      targets = function() return { _G.WarlockHudMinimapButton } end,
      action = { text = "Open Settings", run = function()
          if WarlockHudSettingsWindow and WarlockHudSettingsWindow.Open then WarlockHudSettingsWindow.Open() end
      end },
      text = "Everything can be changed in Settings: type /grim, use the orb's right-click menu, or click "
          .. "the minimap button. Each page shows a live preview, and changes are saved straight away." },
    { title = "Moving things",
      text = "Move the HUD rows in Edit Mode (Esc > Edit Mode): each row shows a handle you can drag. Drag the "
          .. "shard orb any time out of combat; you can lock it in Settings > Shard Orb & Utility Bar. Nothing can be moved "
          .. "during combat." },
    { title = "You're all set",
      text = "That's the tour. Take it again any time with /grim tour. Good luck out there." },
}

---------------------------------------------------------------------------
-- Frames
---------------------------------------------------------------------------
-- A frame's box in UIParent coordinates, or nil when it isn't on screen.
local function Box(frame)
    if type(frame) ~= "table" or not frame.GetRect or not frame.IsVisible then return nil end
    local okVisible, visible = pcall(frame.IsVisible, frame)
    if not okVisible or not visible then return nil end
    local ok, left, bottom, width, height = pcall(frame.GetRect, frame)
    if not ok or type(left) ~= "number" or type(width) ~= "number" or width <= 1 or height <= 1 then return nil end
    local scale = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
    return left * scale, bottom * scale, (left + width) * scale, (bottom + height) * scale
end

local function Union(frames)
    local l, b, r, t
    for _, frame in ipairs(frames or {}) do
        local fl, fb, fr, ft = Box(frame)
        if fl then
            l, b = l and math.min(l, fl) or fl, b and math.min(b, fb) or fb
            r, t = r and math.max(r, fr) or fr, t and math.max(t, ft) or ft
        end
    end
    return l, b, r, t
end

local function Button(parent, label, width, onClick)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width, 22)
    local back = button:CreateTexture(nil, "ARTWORK")
    back:SetAllPoints()
    back:SetColorTexture(1, 0.82, 0.2, 0.1)
    local edge = button:CreateTexture(nil, "BORDER")
    edge:SetPoint("TOPLEFT", -1, 1)
    edge:SetPoint("BOTTOMRIGHT", 1, -1)
    edge:SetColorTexture(0, 0, 0, 0.7)
    local hover = button:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 0.82, 0.2, 0.15)
    button.text = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    button.text:SetPoint("CENTER")
    button.text:SetText(label)
    button:SetScript("OnClick", onClick)
    button:SetScript("OnEnable", function() button.text:SetTextColor(GOLD[1], GOLD[2], GOLD[3]) end)
    button:SetScript("OnDisable", function() button.text:SetTextColor(0.4, 0.4, 0.4) end)
    return button
end

local Show -- shows the current step

local function Build()
    outline = CreateFrame("Frame", nil, UIParent)
    outline:SetFrameStrata("FULLSCREEN_DIALOG")
    outline:EnableMouse(false)
    local edges = {
        { "TOPLEFT", "TOPRIGHT", nil, 2 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 2 },
        { "TOPLEFT", "BOTTOMLEFT", 2, nil }, { "TOPRIGHT", "BOTTOMRIGHT", 2, nil },
    }
    for _, edge in ipairs(edges) do
        local line = outline:CreateTexture(nil, "OVERLAY")
        line:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
        line:SetPoint(edge[1])
        line:SetPoint(edge[2])
        if edge[3] then line:SetWidth(edge[3]) else line:SetHeight(edge[4]) end
    end
    local wash = outline:CreateTexture(nil, "BACKGROUND")
    wash:SetAllPoints()
    wash:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.08)
    local pulse = outline:CreateAnimationGroup()
    pulse:SetLooping("BOUNCE")
    local fade = pulse:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0.35)
    fade:SetDuration(0.7)
    outline.pulse = pulse
    outline:Hide()

    card = CreateFrame("Frame", "WarlockHudTourCard", UIParent)
    card:SetFrameStrata("FULLSCREEN_DIALOG")
    card:SetFrameLevel(outline:GetFrameLevel() + 10)
    card:SetWidth(CARD_W)
    card:SetClampedToScreen(true)
    card:EnableMouse(true)
    card:SetMovable(true)
    card:RegisterForDrag("LeftButton")
    card:SetScript("OnDragStart", card.StartMoving)
    card:SetScript("OnDragStop", card.StopMovingOrSizing)
    local back = card:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(0.07, 0.06, 0.1, 0.97)
    local rim = card:CreateTexture(nil, "BORDER")
    rim:SetPoint("TOPLEFT", -1, 1)
    rim:SetPoint("BOTTOMRIGHT", 1, -1)
    rim:SetColorTexture(0, 0, 0, 0.8)
    rim:SetDrawLayer("BACKGROUND", -1)
    local top = card:CreateTexture(nil, "BORDER")
    top:SetPoint("TOPLEFT")
    top:SetPoint("TOPRIGHT")
    top:SetHeight(2)
    top:SetColorTexture(FEL[1], FEL[2], FEL[3], 1)
    card.title = card:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    card.title:SetPoint("TOPLEFT", card, "TOPLEFT", 14, -12)
    card.title:SetPoint("RIGHT", card, "RIGHT", -70, 0)
    card.title:SetJustifyH("LEFT")
    card.title:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    card.count = card:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    card.count:SetPoint("TOPRIGHT", card, "TOPRIGHT", -14, -15)
    card.text = card:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    card.text:SetPoint("TOPLEFT", card.title, "BOTTOMLEFT", 0, -8)
    card.text:SetWidth(CARD_W - 28)
    card.text:SetJustifyH("LEFT")
    card.text:SetWordWrap(true)
    card.text:SetSpacing(2)
    card.note = card:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    card.note:SetPoint("TOPLEFT", card.text, "BOTTOMLEFT", 0, -6)
    card.note:SetWidth(CARD_W - 28)
    card.note:SetJustifyH("LEFT")
    card.next = Button(card, "Next", 74, function()
        if step >= #STEPS then tour.Stop() return end
        step = step + 1
        Show()
    end)
    card.next:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -12, 10)
    card.back = Button(card, "Back", 74, function()
        step = math.max(1, step - 1)
        Show()
    end)
    card.back:SetPoint("RIGHT", card.next, "LEFT", -6, 0)
    card.close = Button(card, "End tour", 80, function() tour.Stop() end)
    card.close:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 12, 10)
    card.action = Button(card, "", 130, nil)
    card.action:SetPoint("LEFT", card.close, "RIGHT", 6, 0)
    card:SetScript("OnHide", function()
        step = nil
        outline.pulse:Stop()
        outline:Hide()
    end)
    card:Hide()
    if UISpecialFrames then table.insert(UISpecialFrames, "WarlockHudTourCard") end
end

Show = function()
    local entry = STEPS[step]
    if not entry then tour.Stop() return end
    card.count:SetText(step .. " / " .. #STEPS)
    card.title:SetText(entry.title)
    local text = entry.text
    if type(text) == "function" then text = text() end
    card.text:SetText(text)
    card.back:SetEnabled(step > 1)
    card.next.text:SetText(step == #STEPS and "Finish" or "Next")
    if entry.action then
        card.action.text:SetText(entry.action.text)
        card.action:SetScript("OnClick", entry.action.run)
        card.action:Show()
    else
        card.action:Hide()
    end

    local l, b, r, t
    if entry.targets then
        local ok, frames = pcall(entry.targets)
        if ok then l, b, r, t = Union(frames) end
    end
    card.note:SetText(entry.targets and not l and "(Not on screen right now.)" or "")
    card:SetHeight(12 + card.title:GetStringHeight() + 8 + card.text:GetStringHeight()
        + (card.note:GetText() ~= "" and (6 + card.note:GetStringHeight()) or 0) + 44)
    card:ClearAllPoints()
    if l then
        outline:ClearAllPoints()
        outline:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l - PAD, b - PAD)
        outline:SetSize(r - l + 2 * PAD, t - b + 2 * PAD)
        outline:Show()
        outline.pulse:Play()
        -- The card goes below the outline, or above it when there's no room.
        local centerX = (l + r) / 2
        if b - PAD - 12 - card:GetHeight() > 20 then
            card:SetPoint("TOP", UIParent, "BOTTOMLEFT", centerX, b - PAD - 12)
        else
            card:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", centerX, t + PAD + 12)
        end
    else
        outline.pulse:Stop()
        outline:Hide()
        card:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
    end
    card:Show()
end

function tour.Start()
    if not card then Build() end
    WarlockHudDB = WarlockHudDB or {}
    WarlockHudDB.tourSeen = true
    step = 1
    Show()
end

function tour.Stop()
    step = nil
    if card then card:Hide() end
    if outline then outline.pulse:Stop(); outline:Hide() end
end

function tour.IsRunning() return step ~= nil end

---------------------------------------------------------------------------
-- First time: after Getting Started is done, out of combat, with nothing
-- else in the way, a few seconds after login.
---------------------------------------------------------------------------
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
local readyAt
local tick = 0
events:SetScript("OnEvent", function()
    readyAt = GetTime() + 6
end)
events:SetScript("OnUpdate", function(self, elapsed)
    tick = tick + elapsed
    if tick < 1 then return end
    tick = 0
    if not readyAt or GetTime() < readyAt then return end
    local db = WarlockHudDB
    if type(db) ~= "table" or db.tourSeen then self:SetScript("OnUpdate", nil) return end
    local api = Api()
    if not db.onboarding or not db.onboarding.completed then return end
    if api and api.IsAddonEnabled and not api.IsAddonEnabled() then return end
    if InCombatLockdown() or not UIParent:IsShown() then return end
    local welcome = _G.WarlockHudWelcomeFrame
    if welcome and welcome:IsShown() then return end
    for index = 1, 4 do
        local popup = _G["StaticPopup" .. index]
        if popup and popup:IsShown() then return end
    end
    self:SetScript("OnUpdate", nil)
    tour.Start()
end)
