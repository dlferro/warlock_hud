-- Live previews for the pages Warlock_Hud_OptionsPreviews.lua does not
-- cover: Cooldowns, Buffs & Consumes, Shard Orb & Utility Bar, Demon,
-- Summons, Raid & Assignments and Notifications. Same rules as there: a
-- plain mock with made-up values, drawn from the current profile and
-- redrawn after every change; nothing reads or changes the real HUD.
local Window = WarlockHudSettingsWindow
local Kit = WarlockHudPreviewKit
if not Window or not Window.SetPreview or not Kit then return end

local Profile, Clamp, SetFont, SpellTexture = Kit.Profile, Kit.Clamp, Kit.SetFont, Kit.SpellTexture
local NewIcon, PlaceIcon, NewBar, StyleBar = Kit.NewIcon, Kit.PlaceIcon, Kit.NewBar, Kit.StyleBar
local NewCanvas, FitCanvas = Kit.NewCanvas, Kit.FitCanvas

local MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local VIOLET = WarlockHudReminderGlow and WarlockHudReminderGlow.color or { 0.75, 0.45, 1 }
local ORB_RIM = { 0.58, 0.51, 0.79 }
local SUMMON_GREEN = { 0.3, 1, 0.4 }
local DIM = 0.35

local function Enabled(p, key)
    return not p.enabled or p.enabled[key] ~= false
end

-- The icon the HUD shows for a key, else the order grid's.
local function IconFor(key)
    local texture = Kit.DemoTexture(key)
    if texture then return texture end
    if WarlockHudOptionsIconForKey then
        local ok, value = pcall(WarlockHudOptionsIconForKey, key)
        if ok and (type(value) == "number" or type(value) == "string") then return value end
    end
    return 134400
end

-- 0..1 and back, once every period seconds.
local function Wave(period)
    local t = (GetTime() % period) / period
    return 0.5 - 0.5 * math.cos(t * 2 * math.pi)
end

-- Runs fn(frame) about 20 times a second while the preview shows.
local function Animate(frame, fn)
    local elapsed = 0
    frame:SetScript("OnUpdate", function(self, delta)
        elapsed = elapsed + delta
        if elapsed < 0.05 then return end
        elapsed = 0
        local ok, err = pcall(fn, self)
        if not ok then self:SetScript("OnUpdate", nil) geterrorhandler()(err) end
    end)
end

-- Four 1 px lines round a frame, for glows and warning edges.
local function NewEdge(parent, thickness, layer)
    local edge = {}
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local line = parent:CreateTexture(nil, layer or "OVERLAY", nil, 3)
        edge[side] = line
    end
    function edge:Place(target, size, outset)
        size, outset = size or thickness or 1, outset or 0
        for side, line in pairs(self) do
            if type(line) == "table" and line.ClearAllPoints then
                line:ClearAllPoints()
                if side == "TOP" or side == "BOTTOM" then
                    local y = side == "TOP" and outset or -outset
                    line:SetPoint(side .. "LEFT", target, side .. "LEFT", -outset, y)
                    line:SetPoint(side .. "RIGHT", target, side .. "RIGHT", outset, y)
                    line:SetHeight(size)
                else
                    local x = side == "LEFT" and -outset or outset
                    line:SetPoint("TOP" .. side, target, "TOP" .. side, x, outset)
                    line:SetPoint("BOTTOM" .. side, target, "BOTTOM" .. side, x, -outset)
                    line:SetWidth(size)
                end
            end
        end
    end
    function edge:Color(r, g, b, a)
        for _, line in pairs(self) do
            if type(line) == "table" and line.SetColorTexture then line:SetColorTexture(r, g, b, a or 1) end
        end
    end
    function edge:Show(shown)
        for _, line in pairs(self) do
            if type(line) == "table" and line.SetShown then line:SetShown(shown) end
        end
    end
    return edge
end

-- A round button: icon in a circle with a coloured rim behind it.
local function NewRound(parent)
    local button = CreateFrame("Frame", nil, parent)
    button.rim = button:CreateTexture(nil, "BACKGROUND")
    button.rim:SetPoint("TOPLEFT", button, "TOPLEFT", -2, 2)
    button.rim:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 2, -2)
    button.rim:SetTexture(MASK)
    button.art = button:CreateTexture(nil, "ARTWORK")
    button.art:SetAllPoints(button)
    button.art:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local mask = button:CreateMaskTexture()
    mask:SetTexture(MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(button)
    button.art:AddMaskTexture(mask)
    button.text = button:CreateFontString(nil, "OVERLAY")
    button.text:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 12, "OUTLINE")
    button.text:SetPoint("CENTER", button, "CENTER", 0, 0)
    button:Hide()
    return button
end

local function PlaceRound(button, size, texture, rim, rimAlpha)
    button:SetSize(size, size)
    button.art:SetTexture(texture or 134400)
    rim = rim or ORB_RIM
    button.rim:SetVertexColor(rim[1], rim[2], rim[3], rimAlpha or 1)
    button:Show()
end

local function ShardCount()
    local shards = WarlockHudShards
    if shards and shards.GetCount then
        local ok, real = pcall(shards.GetCount)
        if ok and type(real) == "number" then return real end
    end
    return 12
end

-- The shard orb as the HUD draws it, with the shard count.
local function PlaceOrb(orb, p)
    local size = p.orbSize or 42
    PlaceRound(orb, size, IconFor("soulshards"), ORB_RIM, 1)
    orb.rim:SetPoint("TOPLEFT", orb, "TOPLEFT", -3, 3)
    orb.rim:SetPoint("BOTTOMRIGHT", orb, "BOTTOMRIGHT", 3, -3)
    SetFont(orb.text, Clamp(math.floor(size * 0.4), 10, 24), "fontFace")
    orb.text:SetText(tostring(ShardCount()))
    return size
end

-- A small grey caption.
local function NewCaption(parent)
    local text = parent:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    text:SetJustifyH("CENTER")
    return text
end

---------------------------------------------------------------------------
-- Cooldowns: the Cooldowns row ticking down, each icon coming ready in
-- turn (with the ready glow), as the HUD shows it.
---------------------------------------------------------------------------
local CD_MAX = 14
-- Seconds of cooldown per slot; 0 is a cooldown that is ready.
local CD_CYCLE = { 9, 0, 5, 14, 0, 7, 11, 0, 4, 16, 0, 6, 12, 8 }
local CD_READY_HOLD = 2

Window.SetPreview("cooldowns", { height = 110,
    build = function(frame)
        frame.canvas = NewCanvas(frame)
        frame.icons = {}
        for index = 1, CD_MAX do
            local icon = NewIcon(frame.canvas)
            icon.shade = icon:CreateTexture(nil, "ARTWORK", nil, 2)
            icon.shade:SetColorTexture(0, 0, 0, 0.62)
            icon.glow = NewEdge(icon, 2)
            icon.glow:Place(icon, 2, 1)
            icon.start = GetTime() - index * 0.7
            frame.icons[index] = icon
        end
        frame.empty = NewCaption(frame)
        frame.empty:SetPoint("CENTER", frame, "CENTER", 0, -6)
        Animate(frame, function(self)
            local p = Profile()
            if not p or not self.shown then return end
            local now = GetTime()
            for index, icon in ipairs(self.icons) do
                if icon.inUse then
                    local duration = CD_CYCLE[index] or 0
                    local text, cooling, glow = "", false, false
                    if duration > 0 then
                        local cycle = duration + CD_READY_HOLD
                        local age = (now - icon.start) % cycle
                        if age < duration then
                            cooling = true
                            local left = duration - age
                            text = left >= 1 and tostring(math.ceil(left)) or string.format("%.1f", left)
                            icon.shade:ClearAllPoints()
                            icon.shade:SetPoint("BOTTOMLEFT", icon.art, "BOTTOMLEFT")
                            icon.shade:SetPoint("BOTTOMRIGHT", icon.art, "BOTTOMRIGHT")
                            icon.shade:SetHeight(math.max(0.5, icon.art:GetHeight() * left / duration))
                        else
                            glow = (age - duration) < 1.2
                        end
                    end
                    icon.shade:SetShown(cooling)
                    icon.text:SetText(text)
                    local showGlow = glow and p.cooldownReadyGlow ~= false
                    icon.glow:Show(showGlow)
                    if showGlow then
                        icon.glow:Color(VIOLET[1], VIOLET[2], VIOLET[3], 0.4 + 0.6 * Wave(0.6))
                    end
                    -- Only show cooldowns in use: a ready icon fades out
                    -- (the glow still plays as it comes ready).
                    local hidden = p.onlyActiveCooldowns == true and not cooling and not showGlow
                    icon:SetAlpha(hidden and 0 or 1)
                end
            end
        end)
    end,
    update = function(frame)
        local p = Profile()
        if not p then return end
        local api = WarlockHudAPI
        local valid = {}
        for _, key in ipairs(api and api.CooldownKeys or {}) do valid[key] = true end
        local order = type(p.cooldownOrder) == "table" and p.cooldownOrder or (api and api.CooldownKeys) or {}
        local keys = {}
        for _, key in ipairs(order) do
            if (next(valid) == nil or valid[key]) and Enabled(p, key) then keys[#keys + 1] = key end
            if #keys >= CD_MAX then break end
        end
        local width = p.cooldownSize or 24
        local height = math.min(width, p.cooldownHeight or width)
        local spacing = 1
        local rowW = math.max(1, #keys * width + (#keys - 1) * spacing)
        FitCanvas(frame.canvas, frame, rowW, height, 110)
        local timerSize = p.fontTimerSize or 14
        for index, icon in ipairs(frame.icons) do
            local key = keys[index]
            icon.inUse = key ~= nil
            if key then
                PlaceIcon(icon, width, height, IconFor(key))
                icon:ClearAllPoints()
                icon:SetPoint("TOPLEFT", frame.canvas, "TOPLEFT", (index - 1) * (width + spacing), 0)
                SetFont(icon.text, math.min(timerSize, math.max(8, height - 4)), "hudFontFace")
            else
                icon:Hide()
            end
        end
        frame.empty:SetText(#keys == 0 and "No cooldowns turned on" or "")
        frame.shown = true
    end })

---------------------------------------------------------------------------
-- Buffs & Consumes: what's missing popping out under the shard orb.
---------------------------------------------------------------------------
local FIX_MAX = 16

Window.SetPreview("buffs", { height = 130,
    build = function(frame)
        frame.canvas = NewCanvas(frame)
        frame.orb = NewRound(frame.canvas)
        frame.fixits = {}
        for index = 1, FIX_MAX do frame.fixits[index] = NewRound(frame.canvas) end
        frame.empty = NewCaption(frame)
        frame.empty:SetPoint("CENTER", frame, "CENTER", 0, -6)
        Animate(frame, function(self)
            -- Warlock Kit's breathing violet reminder rim.
            local alpha = 0.45 + 0.55 * Wave(1.6)
            for _, fixit in ipairs(self.fixits) do
                if fixit:IsShown() then fixit.rim:SetVertexColor(VIOLET[1], VIOLET[2], VIOLET[3], alpha) end
            end
        end)
    end,
    update = function(frame)
        local p = Profile()
        if not p then return end
        local api = WarlockHudAPI
        local consumes = {}
        for _, key in ipairs(api and api.ConsumeKeys or {}) do consumes[key] = true end
        local order = type(p.missingBarOrder) == "table" and p.missingBarOrder or (api and api.MissingBarKeys) or {}
        local keys = {}
        for _, key in ipairs(order) do
            local on = Enabled(p, key) and not (consumes[key] and p.consumesEnabled == false)
            if on then keys[#keys + 1] = key end
            if #keys >= FIX_MAX then break end
        end
        local orbOn = p.launcherEnabled ~= false
        local orbSize = p.orbSize or 42
        local size = math.max(22, math.floor(orbSize * 0.7))
        local gap = 6
        local rowW = math.max(1, #keys * (size + gap) - gap)
        local top = orbOn and (orbSize + 10) or 0
        FitCanvas(frame.canvas, frame, math.max(rowW, orbOn and orbSize or 1), top + size, 130)
        frame.orb:SetShown(orbOn)
        if orbOn then
            PlaceOrb(frame.orb, p)
            frame.orb:ClearAllPoints()
            frame.orb:SetPoint("TOP", frame.canvas, "TOP", 0, 0)
        end
        for index, fixit in ipairs(frame.fixits) do
            local key = keys[index]
            if key then
                PlaceRound(fixit, size, IconFor(key), VIOLET, 1)
                fixit.rim:SetBlendMode("ADD")
                fixit:ClearAllPoints()
                fixit:SetPoint("TOPLEFT", frame.canvas, "TOP", -rowW / 2 + (index - 1) * (size + gap), -top)
                fixit.text:SetText("")
            else
                fixit:Hide()
            end
        end
        frame.empty:SetText(#keys == 0 and "Nothing tracked" or "")
    end })

---------------------------------------------------------------------------
-- Shard Orb & Utility Bar: the ring round the orb, or the row.
---------------------------------------------------------------------------
local UB_DEFAULT = { "ubshards", "ubdemon", "ubbuffs", "ubstones", "ubsacrifice", "ubsummon", "ubwindows" }
local UB_HEIGHT = 190

Window.SetPreview("utilitybar", { height = UB_HEIGHT,
    build = function(frame)
        frame.canvas = NewCanvas(frame)
        frame.orb = NewRound(frame.canvas)
        frame.round, frame.square = {}, {}
        for index = 1, #UB_DEFAULT do
            frame.round[index] = NewRound(frame.canvas)
            frame.square[index] = NewIcon(frame.canvas)
        end
        frame.divider = frame.canvas:CreateTexture(nil, "ARTWORK")
        frame.divider:SetColorTexture(ORB_RIM[1], ORB_RIM[2], ORB_RIM[3], 0.6)
        frame.note = NewCaption(frame)
        frame.note:SetPoint("BOTTOM", frame, "BOTTOM", 0, 6)
    end,
    update = function(frame)
        local p = Profile()
        if not p then return end
        local orbOn = p.launcherEnabled ~= false
        local barOn = p.utilityBarEnabled ~= false
        local ringMode = orbOn and p.utilityBarStyle ~= "row"
        local clickRing = ringMode and p.orbRingAlwaysOpen == false
        local pinnedKeys = type(p.utilityPinned) == "table" and p.utilityPinned or {}
        local size = p.utilityBarSize or 32
        local list, pins = {}, {}
        if barOn then
            for _, orderKey in ipairs(type(p.utilityBarOrder) == "table" and p.utilityBarOrder or UB_DEFAULT) do
                local key = orderKey:sub(3)
                if Enabled(p, orderKey) and not (ringMode and (key == "shards" or key == "windows")) then
                    if clickRing and pinnedKeys[key] == true then pins[#pins + 1] = orderKey
                    else list[#list + 1] = orderKey end
                end
            end
        end
        for _, button in ipairs(frame.round) do button:Hide() end
        for _, button in ipairs(frame.square) do button:Hide() end
        frame.divider:Hide()
        frame.orb:SetShown(orbOn)
        local note = ""
        if ringMode then
            local orbSize = p.orbSize or 42
            local radius = math.max(orbSize / 2 + size / 2 + 14, #list * (size + 5) / (2 * math.pi))
            local span = 2 * radius + size + 4
            local pinH = #pins > 0 and (size + 10) or 0
            FitCanvas(frame.canvas, frame, span, span + pinH, UB_HEIGHT - 14)
            PlaceOrb(frame.orb, p)
            frame.orb:ClearAllPoints()
            frame.orb:SetPoint("CENTER", frame.canvas, "TOP", 0, -span / 2)
            for index, orderKey in ipairs(list) do
                local button = frame.round[index]
                local angle = math.pi / 2 - (index - 1) * 2 * math.pi / math.max(1, #list)
                PlaceRound(button, size, IconFor(orderKey), ORB_RIM, 0.9)
                button.text:SetText("")
                button:ClearAllPoints()
                button:SetPoint("CENTER", frame.orb, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
                -- A ring that opens on click shows faint: it is closed until you click the orb.
                button:SetAlpha(clickRing and 0.4 or 1)
            end
            if #pins > 0 then
                local rowW = #pins * (size + 6) - 6
                local y = -(radius - orbSize / 2 + size / 2 + 2)
                frame.divider:ClearAllPoints()
                frame.divider:SetPoint("TOP", frame.orb, "BOTTOM", 0, y)
                frame.divider:SetSize(math.max(rowW + 30, size * 3), 2)
                frame.divider:Show()
                for index, orderKey in ipairs(pins) do
                    local button = frame.round[#list + index]
                    PlaceRound(button, size, IconFor(orderKey), ORB_RIM, 0.9)
                    button.text:SetText("")
                    button:SetAlpha(1)
                    button:ClearAllPoints()
                    button:SetPoint("TOPLEFT", frame.divider, "TOP", -rowW / 2 + (index - 1) * (size + 6), -8)
                end
            end
            if clickRing then note = "The ring opens when you click the orb" end
        else
            local orbSize = orbOn and (p.orbSize or 42) or 0
            local step = size + 4
            local rowW = math.max(1, #list * step - 4)
            local gap = orbOn and 14 or 0
            FitCanvas(frame.canvas, frame, orbSize + gap + rowW, math.max(orbSize, size), UB_HEIGHT - 14)
            if orbOn then
                PlaceOrb(frame.orb, p)
                frame.orb:ClearAllPoints()
                frame.orb:SetPoint("LEFT", frame.canvas, "LEFT", 0, 0)
            end
            for index, orderKey in ipairs(list) do
                local button = frame.square[index]
                PlaceIcon(button, size, size, IconFor(orderKey))
                button.text:SetText("")
                button:ClearAllPoints()
                button:SetPoint("LEFT", frame.canvas, "LEFT", orbSize + gap + (index - 1) * step, 0)
            end
        end
        if not barOn then note = orbOn and "Utility Bar off: only the shard orb shows" or "Shard orb and Utility Bar off" end
        frame.note:SetText(note)
    end })

---------------------------------------------------------------------------
-- Demon: a pet frame at low health, flashing the alert as set.
---------------------------------------------------------------------------
Window.SetPreview("pethealth", { height = 110,
    build = function(frame)
        local canvas = NewCanvas(frame)
        frame.canvas = canvas
        frame.portrait = NewRound(canvas)
        frame.name = canvas:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        frame.health = NewBar(canvas)
        frame.health.text = frame.health.overlay:CreateFontString(nil, "OVERLAY", "TextStatusBarText")
        frame.health.text:SetPoint("CENTER", frame.health, "CENTER", 0, 0)
        frame.mana = NewBar(canvas)
        -- The warning: a tinted wash and a glowing edge over the frame.
        local alert = CreateFrame("Frame", nil, canvas)
        alert:SetFrameLevel(canvas:GetFrameLevel() + 8)
        alert.fill = alert:CreateTexture(nil, "ARTWORK")
        alert.fill:SetAllPoints(alert)
        alert.edge = NewEdge(alert, 2)
        alert.edge:Place(alert, 2, 0)
        alert.outer = NewEdge(alert, 1)
        alert.outer:Place(alert, 1, 3)
        frame.alert = alert
        Animate(frame, function(self)
            local p = Profile()
            if not p or not self.alert:IsShown() then return end
            local fade = math.max(0.05, p.petHealthAlertFrequency or 0.5)
            -- One fade direction takes fade seconds; then back.
            local t = (GetTime() % (2 * fade)) / fade
            local a = t <= 1 and t or 2 - t
            local low = (p.petHealthAlertMinAlpha or 30) / 100
            local high = (p.petHealthAlertMaxAlpha or 100) / 100
            self.alert:SetAlpha(low + (high - low) * a)
        end)
    end,
    update = function(frame)
        local p = Profile()
        if not p then return end
        local width, barW = 190, 120
        FitCanvas(frame.canvas, frame, width, 48, 110)
        local pick = p.sayaadPick == "Incubus" and "Incubus" or "Succubus"
        PlaceRound(frame.portrait, 40, SpellTexture("Summon " .. pick, SpellTexture("Summon Succubus", 136220)),
            { 0.8, 0.65, 0.2 }, 1)
        frame.portrait.text:SetText("")
        frame.portrait:ClearAllPoints()
        frame.portrait:SetPoint("LEFT", frame.canvas, "LEFT", 4, 0)
        frame.name:ClearAllPoints()
        frame.name:SetPoint("BOTTOMLEFT", frame.health, "TOPLEFT", 1, 3)
        frame.name:SetText(pick)
        frame.health:ClearAllPoints()
        frame.health:SetPoint("LEFT", frame.portrait, "RIGHT", 8, -2)
        frame.health:SetSize(barW, 12)
        StyleBar(frame.health, nil, "1fbf2a", "1fbf2a", 0.28)
        frame.health.text:SetText("28%")
        frame.mana:ClearAllPoints()
        frame.mana:SetPoint("TOPLEFT", frame.health, "BOTTOMLEFT", 0, -1)
        frame.mana:SetSize(barW, 8)
        StyleBar(frame.mana, nil, "2a6fd6", "2a6fd6", 0.7)
        local alert = frame.alert
        local on = p.petHealthAlertEnabled ~= false
        alert:SetShown(on)
        if on then
            local r = p.petHealthAlertColorR or 1
            local g = p.petHealthAlertColorG or 0.015
            local b = p.petHealthAlertColorB or 0.015
            alert:ClearAllPoints()
            alert:SetPoint("TOPLEFT", frame.name, "TOPLEFT", -5, 4)
            alert:SetPoint("BOTTOMRIGHT", frame.mana, "BOTTOMRIGHT", 4, -4)
            alert.fill:SetColorTexture(r, g, b, 0.34)
            alert.edge:Color(r, g, b, 1)
            alert.outer:Color(r, g, b, 0.45)
        end
    end })

---------------------------------------------------------------------------
-- Summons: a request in chat, the queue window and the pulsing Ritual of
-- Summoning button.
---------------------------------------------------------------------------
local SUMMON_ROWS = {
    { "Thalia", "MAGE", "Stormwind" }, { "Brakk", "WARRIOR", "Ironforge" }, { "Seren", "PRIEST", "Darnassus" },
}

Window.SetPreview("summons", { height = 140,
    build = function(frame)
        local canvas = NewCanvas(frame)
        frame.canvas = canvas
        frame.chat = canvas:CreateFontString(nil, "OVERLAY", "ChatFontNormal")
        frame.chat:SetJustifyH("LEFT")
        local window = CreateFrame("Frame", nil, canvas)
        if WarlockHudWindowChrome then
            WarlockHudWindowChrome.SetBackground(window)
            WarlockHudWindowChrome.AddBorder(window)
        end
        window.title = window:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        window.title:SetPoint("TOPLEFT", window, "TOPLEFT", 8, -6)
        window.title:SetText("Summon queue")
        window.rows = {}
        for index, sample in ipairs(SUMMON_ROWS) do
            local row = window:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row:SetPoint("TOPLEFT", window, "TOPLEFT", 10, -24 - (index - 1) * 18)
            local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[sample[2]]
            local hex = color and color.colorStr or "ffffffff"
            row:SetText("|c" .. hex .. sample[1] .. "|r  |cff9a9aa0" .. sample[3] .. "|r")
            local button = CreateFrame("Frame", nil, window)
            button:SetSize(56, 15)
            button:SetPoint("TOPRIGHT", window, "TOPRIGHT", -8, -22 - (index - 1) * 18)
            local back = button:CreateTexture(nil, "BACKGROUND")
            back:SetAllPoints(button)
            back:SetColorTexture(0.18, 0.12, 0.24, 0.95)
            local label = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            label:SetPoint("CENTER", button, "CENTER", 0, 0)
            label:SetText("Summon")
            window.rows[index] = row
        end
        window:SetSize(200, 24 + #SUMMON_ROWS * 18 + 6)
        frame.window = window
        frame.ritual = NewIcon(canvas)
        frame.ritual.glow = NewEdge(frame.ritual, 2)
        frame.ritual.glow:Place(frame.ritual, 2, 1)
        frame.ritual.count = frame.ritual:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        frame.ritual.count:SetPoint("BOTTOMRIGHT", frame.ritual, "BOTTOMRIGHT", -1, 2)
        frame.ritualLabel = NewCaption(canvas)
        Animate(frame, function(self)
            if self.pulse then
                self.ritual.glow:Color(SUMMON_GREEN[1], SUMMON_GREEN[2], SUMMON_GREEN[3], 0.3 + 0.7 * Wave(1.2))
            end
        end)
    end,
    update = function(frame)
        local p = Profile()
        if not p then return end
        local api = WarlockHudAPI
        local words = WarlockHudOptionsSummons and WarlockHudOptionsSummons.draftWords or p.summonKeywords
        if type(words) ~= "string" or words:match("^[%s,]*$") then
            words = api and api.DefaultSummonKeywords or "123"
        end
        local word = words:match("^[%s,]*([^,%s]+)") or "123"
        local scale = Clamp((p.summonQueueWindow and p.summonQueueWindow.scale) or 1, 0.5, 1)
        local window = frame.window
        local winW, winH = window:GetWidth() * scale, window:GetHeight() * scale
        local width = 260 + winW + 70
        FitCanvas(frame.canvas, frame, width, math.max(winH, 60), 140)
        local party = ChatTypeInfo and ChatTypeInfo.PARTY
        local r, g, b = party and party.r or 0.67, party and party.g or 0.67, party and party.b or 1
        frame.chat:ClearAllPoints()
        frame.chat:SetPoint("LEFT", frame.canvas, "LEFT", 0, 0)
        frame.chat:SetWidth(250)
        frame.chat:SetTextColor(r, g, b)
        frame.chat:SetText("[Party] [Thalia]: " .. word)
        window:SetScale(scale)
        window:ClearAllPoints()
        window:SetPoint("LEFT", frame.canvas, "LEFT", 260 / scale, 0)
        local ritual = frame.ritual
        PlaceIcon(ritual, 36, 36, SpellTexture("Ritual of Summoning", 136223))
        ritual.text:SetText("")
        ritual:ClearAllPoints()
        ritual:SetPoint("LEFT", frame.canvas, "LEFT", 260 + winW + 24, 6)
        frame.pulse = p.summonGlow ~= false
        ritual.glow:Show(frame.pulse)
        ritual.count:SetText(frame.pulse and tostring(#SUMMON_ROWS) or "")
        frame.ritualLabel:ClearAllPoints()
        frame.ritualLabel:SetPoint("TOP", ritual, "BOTTOM", 0, -3)
        frame.ritualLabel:SetText(frame.pulse and "Pulses" or "No pulse")
        -- Without the queue nothing joins it.
        frame.canvas:SetAlpha(p.summonQueueEnabled == false and DIM or 1)
    end })

---------------------------------------------------------------------------
-- Raid & Assignments: the Banish / Fear timer window running down, and
-- the HUD's Curse slot in its two assignment states.
---------------------------------------------------------------------------
local CC_SAMPLES = {
    { name = "Banish", target = "Fel Elemental", color = { 0.55, 0.35, 0.95 }, marker = 6, dur = 30, offset = 0,
      icon = "Banish", fallback = 136135 },
    { name = "Fear", target = "Gnoll Brute", color = { 0.85, 0.45, 0.15 }, marker = 2, dur = 20, offset = 7,
      icon = "Fear", fallback = 136183 },
}
local CC_W, CC_H = 210, 22
local CURSE_NAMES = {
    ELEMENTS = "Curse of the Elements", RECKLESSNESS = "Curse of Recklessness",
    WEAKNESS = "Curse of Weakness", TONGUES = "Curse of Tongues", EXHAUSTION = "Curse of Exhaustion",
}

Window.SetPreview("raidtools", { height = 140,
    build = function(frame)
        local canvas = NewCanvas(frame)
        frame.canvas = canvas
        local window = CreateFrame("Frame", nil, canvas)
        window:SetSize(CC_W + 12, #CC_SAMPLES * (CC_H + 4) + 8)
        if WarlockHudWindowChrome then WarlockHudWindowChrome.SetBackground(window) end
        window.bars = {}
        for index, sample in ipairs(CC_SAMPLES) do
            local bar = CreateFrame("Frame", nil, window)
            bar:SetSize(CC_W, CC_H)
            bar:SetPoint("TOPLEFT", window, "TOPLEFT", 6, -6 - (index - 1) * (CC_H + 4))
            bar.icon = bar:CreateTexture(nil, "ARTWORK")
            bar.icon:SetSize(CC_H, CC_H)
            bar.icon:SetPoint("LEFT", bar, "LEFT")
            bar.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            bar.icon:SetTexture(SpellTexture(sample.icon, sample.fallback))
            bar.status = CreateFrame("StatusBar", nil, bar)
            bar.status:SetPoint("TOPLEFT", bar.icon, "TOPRIGHT", 2, 0)
            bar.status:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT")
            bar.status:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
            bar.status:SetMinMaxValues(0, 1)
            local back = bar.status:CreateTexture(nil, "BACKGROUND")
            back:SetAllPoints(bar.status)
            back:SetColorTexture(0, 0, 0, 0.55)
            local marker = bar.status:CreateTexture(nil, "OVERLAY")
            marker:SetSize(CC_H - 6, CC_H - 6)
            marker:SetPoint("LEFT", bar.status, "LEFT", 3, 0)
            marker:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
            local column, row = (sample.marker - 1) % 4, math.floor((sample.marker - 1) / 4)
            marker:SetTexCoord(column * 0.25, (column + 1) * 0.25, row * 0.25, (row + 1) * 0.25)
            local label = bar.status:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            label:SetJustifyH("LEFT")
            label:SetPoint("LEFT", marker, "RIGHT", 3, 0)
            label:SetPoint("RIGHT", bar.status, "RIGHT", -40, 0)
            label:SetText(sample.name .. ": " .. sample.target)
            bar.time = bar.status:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            bar.time:SetPoint("RIGHT", bar.status, "RIGHT", -4, 0)
            bar.sample = sample
            window.bars[index] = bar
        end
        frame.window = window
        frame.ccLabel = NewCaption(canvas)
        -- Curse slots: yours missing, and another Warlock's copy.
        frame.missing = NewIcon(canvas)
        frame.missing.tint = frame.missing:CreateTexture(nil, "OVERLAY")
        frame.missing.tint:SetAllPoints(frame.missing)
        frame.missing.tint:SetColorTexture(0.85, 0.05, 0.05, 0.45)
        frame.missing.edge = NewEdge(frame.missing, 2)
        frame.missing.edge:Color(1, 0.15, 0.1, 1)
        frame.missing.label = frame.missing:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        frame.missing.label:SetTextColor(1, 0.85, 0.2)
        frame.other = NewIcon(canvas)
        frame.other.shade = frame.other:CreateTexture(nil, "OVERLAY")
        frame.other.shade:SetAllPoints(frame.other)
        frame.other.shade:SetColorTexture(0.1, 0.55, 0.65, 0.35)
        frame.other.edge = NewEdge(frame.other, 2)
        frame.other.edge:Color(0.25, 0.9, 1, 1)
        frame.other.label = frame.other:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        frame.other.label:SetTextColor(0.6, 1, 1)
        frame.missingCaption = NewCaption(canvas)
        frame.otherCaption = NewCaption(canvas)
        Animate(frame, function(self)
            local p = Profile()
            if not p then return end
            local now = GetTime()
            local warn = p.ccWarnSeconds or 5
            for _, bar in ipairs(self.window.bars) do
                local sample = bar.sample
                -- Each loop: the timer runs down, then starts again.
                local left = sample.dur - ((now + sample.offset) % (sample.dur + 1.5))
                left = math.max(0, left)
                bar.status:SetValue(left / sample.dur)
                local r, g, b = sample.color[1], sample.color[2], sample.color[3]
                if left <= warn then
                    r, g, b = 0.95, 0.15, 0.1
                    bar.status:SetAlpha(0.55 + 0.45 * math.abs(math.sin(now * 6)))
                else
                    bar.status:SetAlpha(1)
                end
                bar.status:SetStatusBarColor(r, g, b)
                bar.time:SetText(left >= 10 and string.format("%d", left) or string.format("%.1f", left))
            end
            if self.missing:IsShown() and self.missingPulse then
                self.missing.tint:SetAlpha(0.5 + 0.5 * Wave(1))
            end
        end)
    end,
    update = function(frame)
        local p = Profile()
        if not p then return end
        local ccScale = Clamp((p.ccScale or 100) / 100, 0.5, 2)
        local window = frame.window
        local winW, winH = window:GetWidth() * ccScale, window:GetHeight() * ccScale
        local slotW = p.mainSize or 48
        local slotH = math.min(slotW, p.mainHeight or math.floor(slotW * 0.75 + 0.5))
        local curseW = 2 * slotW + 60
        FitCanvas(frame.canvas, frame, winW + 40 + curseW, math.max(winH, slotH) + 16, 140)
        window:SetScale(ccScale)
        window:ClearAllPoints()
        window:SetPoint("TOPLEFT", frame.canvas, "TOPLEFT", 0, 0)
        window:SetAlpha(p.ccEnabled == false and DIM or 1)
        frame.ccLabel:ClearAllPoints()
        frame.ccLabel:SetPoint("TOP", frame.canvas, "TOPLEFT", winW / 2, -winH - 3)
        frame.ccLabel:SetText(p.ccEnabled == false and "Banish / Fear timers off"
            or ("Turns red " .. (p.ccWarnSeconds or 5) .. " sec before the end"))

        local raid = WarlockHudRaidTools
        local curseKey = raid and raid.CurseKey and raid.CurseKey() or "NONE"
        local assignOn = p.assignmentsEnabled ~= false
        local name = CURSE_NAMES[curseKey]
        local texture = name and SpellTexture(name) or "Interface\\Icons\\Spell_Shadow_CurseOfMannoroth"
        local x = winW + 40
        local tall = slotH >= 34
        local function Slot(icon, caption, shown, labelText, captionText, col)
            icon:SetShown(shown)
            caption:SetShown(shown)
            if not shown then return end
            PlaceIcon(icon, slotW, slotH, texture)
            icon.text:SetText("")
            icon:ClearAllPoints()
            icon:SetPoint("TOPLEFT", frame.canvas, "TOPLEFT", x + col * (slotW + 40), -2)
            local thickness = math.max(2, math.floor(slotH / 14))
            icon.edge:Place(icon, thickness, 0)
            icon.label:ClearAllPoints()
            icon.label:SetPoint("BOTTOM", icon, "BOTTOM", 0, thickness + 1)
            icon.label:SetText(labelText)
            caption:ClearAllPoints()
            caption:SetPoint("TOP", icon, "BOTTOM", 0, -3)
            caption:SetText(captionText)
        end
        local warnOn = assignOn and name ~= nil and p.raidCurseWarn ~= false
        local otherOn = assignOn and name ~= nil and p.raidCurseOther ~= false
        frame.missingPulse = warnOn
        if name and assignOn then
            Slot(frame.missing, frame.missingCaption, true, warnOn and (tall and "MISSING" or "!") or "",
                warnOn and "Yours missing" or "No missing warning", 0)
            frame.missing.tint:SetShown(warnOn)
            frame.missing.edge:Show(warnOn)
            Slot(frame.other, frame.otherCaption, otherOn, tall and "OTHER" or "+", "Another Warlock's", 1)
        else
            Slot(frame.missing, frame.missingCaption, true, "",
                assignOn and "No raid curse picked" or "Assignments off", 0)
            frame.missing.tint:Hide()
            frame.missing.edge:Show(false)
            Slot(frame.other, frame.otherCaption, false)
        end
    end })

---------------------------------------------------------------------------
-- Notifications: each announcement as it would show in chat, with its
-- channel, updating as you type.
---------------------------------------------------------------------------
local CHANNEL_SHOW = {
    GROUP = { "PARTY", "[Party] " }, PARTY = { "PARTY", "[Party] " }, RAID = { "RAID", "[Raid] " },
    RAID_WARNING = { "RAID_WARNING", "[Raid Warning] " }, WHISPER = { "WHISPER_INFORM", "To [Player]: " },
    SELF = { nil, "|cffff7a7aGrimoire:|r " },
}

local function AnnouncementText(p, kind)
    local key = kind == "summon" and "announceSummonText" or "announceSoulstoneText"
    local drafts = WarlockHudOptionsNotifications and WarlockHudOptionsNotifications.drafts
    local draft = drafts and drafts[kind]
    if not WarlockHudAnnouncementPreview then return draft or "" end
    local saved = p[key]
    if draft ~= nil then p[key] = draft end
    local ok, text = pcall(WarlockHudAnnouncementPreview, kind)
    p[key] = saved
    return ok and text or ""
end

Window.SetPreview("notifications", { height = 110,
    build = function(frame)
        frame.lines = {}
        for index = 1, 3 do
            local line = frame:CreateFontString(nil, "OVERLAY", "ChatFontNormal")
            line:SetJustifyH("LEFT")
            line:SetWordWrap(false)
            line:SetPoint("TOPLEFT", frame, "TOPLEFT", 24, -26 - (index - 1) * 22)
            line:SetPoint("RIGHT", frame, "RIGHT", -24, 0)
            frame.lines[index] = line
        end
    end,
    update = function(frame)
        local p = Profile()
        if not p then return end
        local me = UnitName and UnitName("player") or "You"
        local entries = {
            { "notifySummon", p.announceSummonChannel or "SELF", AnnouncementText(p, "summon") },
            { "notifySoulstone", p.announceSoulstoneChannel or "GROUP", AnnouncementText(p, "soulstone") },
            { "notifyHealthstone", p.announceHealthstoneChannel or "SELF", "Healthstone trade completed with Player." },
        }
        for index, entry in ipairs(entries) do
            local line = frame.lines[index]
            if Enabled(p, entry[1]) then
                local show = CHANNEL_SHOW[entry[2]] or CHANNEL_SHOW.SELF
                local info = show[1] and ChatTypeInfo and ChatTypeInfo[show[1]]
                line:SetTextColor(info and info.r or 1, info and info.g or 1, info and info.b or 1)
                local prefix = show[2]
                if entry[2] ~= "SELF" and entry[2] ~= "WHISPER" then prefix = prefix .. "[" .. me .. "]: " end
                line:SetText(prefix .. entry[3])
            else
                line:SetTextColor(0.5, 0.5, 0.52)
                local names = { "Summon announcement off", "Soulstone announcement off", "Healthstone trade announcement off" }
                line:SetText(names[index])
            end
        end
    end })
