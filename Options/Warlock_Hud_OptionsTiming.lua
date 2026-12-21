-- Advanced features page (an on/off switch for each timing cue) and the
-- Tips page (the Life Tap and DoT timing guides), each with a live preview.
-- The cues themselves are in Timing/Warlock_Hud_Timing.lua, TapWise and the
-- Fight Review.
WarlockHudOptionsTiming = {}
WarlockHudTips = { selected = 1 }
local Tips = WarlockHudTips
local Window = WarlockHudSettingsWindow

local function Profile()
    return WarlockHudAPI and WarlockHudAPI.GetProfile and WarlockHudAPI.GetProfile()
end

local function On(feature)
    local timing = WarlockHudTiming
    return timing and timing.On(feature, Profile()) or false
end

---------------------------------------------------------------------------
-- The tips
---------------------------------------------------------------------------
Tips.LIST = {
    { title = "Refresh at the right moment",
      summary = "Right after a DoT falls off. Early wastes damage, late leaves a gap.",
      bullets = {
          "Recast when the DoT's icon flashes green (GO): it has just ended.",
          "A recast with time still left (Agony over 4 s, Corruption or Immolate over 3 s) gets a red EARLY tag and counts in Fight Review.",
          "Late leaves the target without the DoT: every second of it is damage you don't get back.",
      },
      callouts = { "Green GO: recast now", "EARLY: recast with time left" },
      show = { "dots" }, scene = { flash = true, early = true } },
    { title = "Fill the gaps",
      summary = "Immolate or Life Tap fit 1.5 s, Shadow Bolt fits 2.5 s. Wrack: keep channeling unless a DoT is dropping.",
      bullets = {
          "When the next refresh is a few seconds away, the chip beside the Life Tap icon says what fits.",
          "1.5 s: Life Tap or Immolate. 2.5 s: Shadow Bolt. Under one GCD: wait for the flash.",
          "Shadow Trance up: the instant Shadow Bolt beats a tap. Wrack build: keep channeling Wrack, but when a DoT runs out before it ends the chip turns red: break Wrack, recast it, go back to Wrack.",
      },
      callouts = { "Chip: what fits before the next refresh" },
      show = { "chip" }, scene = { chip = true } },
    { title = "Check DoTs before chaining taps",
      summary = "Every DoT and your curse must outlast the taps. Add 1.5 s for Immolate.",
      bullets = {
          "Each Life Tap is a 1.5 s global cooldown. Two taps = 3 s where nothing gets refreshed.",
          "If any DoT or your curse ends inside that window, refresh it first.",
          "Immolate needs an extra 1.5 s because it has a cast time.",
      },
      callouts = { "Your DoT timers: Immolate (amber) ends in 3.4 s", "Tap icon: x1 means one tap fits" },
      show = { "dots", "tap" }, scene = { amber = true, badge = 1 } },
    { title = "Tap for your build",
      summary = "Wrack: under ~40%. Shadow Mastery & Ruin: while moving or between refreshes.",
      bullets = {
          "Wrack builds tap once mana drops under about 40%, and never break a Wrack channel to tap.",
          "Shadow Mastery & Ruin builds have no line: tap while you move, or in a 1.5 s gap before a refresh.",
          "TapWise reads your talents and picks the rule (Advanced features). You can pin your own line instead.",
      },
      callouts = { "The tap line follows your build" },
      show = { "mana", "tap" }, scene = { rule = true, badge = 2 } },
    { title = "Save health late in the fight",
      summary = "Only tap when you can't afford your next spell.",
      bullets = {
          "With the boss low, health you pay for a tap never turns into damage.",
          "End-of-fight mode keeps the tap quiet under the boss line (15% by default).",
          "It lights again (orange) only when your next spell costs more than the mana you have: the red block on the bar.",
      },
      callouts = { "END: the boss is low, taps stay quiet" },
      show = { "mana", "tap" }, scene = { finish = true } },
    { title = "The 5-second rule",
      summary = "Regen comes back 5 s after you spend mana. Life Tap doesn't reset it.",
      bullets = {
          "Spirit regen stops when you spend mana and comes back 5 s later.",
          "The ring at the mana bar's left end fills over those 5 s; full and glowing means regen is on.",
          "Life Tap costs no mana, so it doesn't reset the ring.",
      },
      callouts = { "Ring: fills as regen comes back" },
      show = { "ring" }, scene = { ring = true } },
}

---------------------------------------------------------------------------
-- The sample HUD drawn in both previews
---------------------------------------------------------------------------
local Kit = WarlockHudPreviewKit
local ICON_W, ICON_H, GAP = 34, 26, 2
local DOT_X, DOT_Y = 60, -26
local MANA_Y, MANA_H = -58, 9
local SAMPLE = {
    { "Corruption", 136118, "12" }, { "Bane of Agony", 136139, "9" }, { "Immolate", 135817, "3.4" },
    { "Siphon Life", 136188, "15" }, { "Curse of the Elements", 136130, "88" },
}

local function Edge(parent, r, g, b, thick)
    if WarlockHudTiming and WarlockHudTiming.Edge then return WarlockHudTiming.Edge(parent, r, g, b, thick) end
    return {}
end

local function Paint(lines, r, g, b)
    for _, line in ipairs(lines) do line:SetColorTexture(r, g, b, 1) end
end

local function SmallText(parent, size)
    local text = parent:CreateFontString(nil, "OVERLAY")
    text:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size or 10, "OUTLINE")
    return text
end

local function BuildScene(canvas)
    local s = { canvas = canvas, icons = {} }
    for i, spec in ipairs(SAMPLE) do
        local icon = Kit.NewIcon(canvas)
        icon:SetPoint("TOPLEFT", canvas, "TOPLEFT", DOT_X + (i - 1) * (ICON_W + GAP), DOT_Y)
        Kit.PlaceIcon(icon, ICON_W, ICON_H, Kit.SpellTexture(spec[1], spec[2]))
        icon.text:SetText(spec[3])
        icon.amber = CreateFrame("Frame", nil, icon)
        icon.amber:SetAllPoints(icon)
        Paint(Edge(icon.amber, 1, 0.62, 0.15, 2), 1, 0.62, 0.15)
        icon.flash = CreateFrame("Frame", nil, icon)
        icon.flash:SetAllPoints(icon)
        icon.flash:SetFrameLevel(icon:GetFrameLevel() + 3)
        local wash = icon.flash:CreateTexture(nil, "ARTWORK")
        wash:SetAllPoints(icon.flash)
        wash:SetColorTexture(0.1, 0.5, 0.18, 0.85)
        Edge(icon.flash, 0.3, 1, 0.42, 2)
        local go = SmallText(icon.flash, 13)
        go:SetPoint("CENTER")
        go:SetText("GO")
        go:SetTextColor(0.8, 1, 0.82)
        icon.early = CreateFrame("Frame", nil, icon)
        icon.early:SetAllPoints(icon)
        local label = SmallText(icon.early, 8)
        label:SetPoint("BOTTOM", icon.early, "TOP", 0, 2)
        label:SetText("EARLY")
        local tag = icon.early:CreateTexture(nil, "BACKGROUND")
        tag:SetColorTexture(0.75, 0.14, 0.14, 0.95)
        tag:SetPoint("TOPLEFT", label, "TOPLEFT", -2, 1)
        tag:SetPoint("BOTTOMRIGHT", label, "BOTTOMRIGHT", 2, -1)
        s.icons[i] = icon
    end
    local rowW = 5 * ICON_W + 4 * GAP
    s.mana = Kit.NewBar(canvas)
    s.mana:SetPoint("TOPLEFT", canvas, "TOPLEFT", DOT_X, MANA_Y)
    s.mana:SetSize(rowW, MANA_H)
    s.cost = s.mana.overlay:CreateTexture(nil, "OVERLAY")
    s.cost:SetColorTexture(0.9, 0.2, 0.18, 0.55)
    s.cost:SetPoint("TOPLEFT", s.mana.bar, "TOPLEFT")
    s.cost:SetPoint("BOTTOMLEFT", s.mana.bar, "BOTTOMLEFT")
    s.cost:SetWidth(rowW * 0.12)
    s.tick = s.mana.overlay:CreateTexture(nil, "OVERLAY")
    s.tick:SetColorTexture(1, 1, 1, 1)
    s.tick:SetSize(2, MANA_H + 6)
    s.tap = Kit.NewIcon(canvas)
    s.tap:SetPoint("LEFT", s.mana, "RIGHT", 6, 0)
    s.tapEdge = s.tap:CreateTexture(nil, "BACKGROUND", nil, -1)
    s.tapEdge:SetPoint("TOPLEFT", s.tap, "TOPLEFT", -2, 2)
    s.tapEdge:SetPoint("BOTTOMRIGHT", s.tap, "BOTTOMRIGHT", 2, -2)
    s.badge = SmallText(s.tap, 11)
    s.badge:SetPoint("BOTTOMRIGHT", s.tap, "BOTTOMRIGHT", 1, 1)
    s.endTag = SmallText(canvas, 9)
    s.endTag:SetPoint("BOTTOM", s.tap, "TOP", 0, 2)
    s.endTag:SetText("END")
    s.endTag:SetTextColor(1, 0.55, 0.12)
    s.chip = CreateFrame("Frame", nil, canvas)
    s.chip.back = s.chip:CreateTexture(nil, "BACKGROUND")
    s.chip.back:SetAllPoints(s.chip)
    s.chip.back:SetColorTexture(0.05, 0.05, 0.07, 0.9)
    s.chip.edge = Edge(s.chip, 0.3, 0.95, 0.4, 1)
    s.chip.icons = {}
    for i = 1, 2 do
        s.chip.icons[i] = s.chip:CreateTexture(nil, "ARTWORK")
        s.chip.icons[i]:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
    s.chip.text = s.chip:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    s.chip.due = s.chip:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    s.ring = CreateFrame("Frame", nil, canvas)
    s.ring:SetSize(16, 16)
    s.ring:SetPoint("RIGHT", s.mana, "LEFT", -4, 0)
    s.ring.disc = s.ring:CreateTexture(nil, "ARTWORK")
    s.ring.disc:SetAllPoints(s.ring)
    s.ring.disc:SetColorTexture(0.2, 0.5, 1, 1)
    local mask = s.ring:CreateMaskTexture()
    mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE",
        "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(s.ring)
    s.ring.disc:AddMaskTexture(mask)
    s.ring.half = s.ring:CreateTexture(nil, "OVERLAY")
    s.ring.half:SetPoint("TOPLEFT", s.ring, "TOPLEFT")
    s.ring.half:SetPoint("BOTTOMLEFT", s.ring, "BOTTOMLEFT")
    s.ring.half:SetWidth(8)
    s.ring.half:SetColorTexture(0, 0, 0, 0.7)
    s.ring.half:AddMaskTexture(mask)
    s.ring.text = SmallText(s.ring, 8)
    s.ring.text:SetPoint("CENTER")
    s.rule = SmallText(canvas, 9)
    s.rule:SetPoint("TOPLEFT", s.mana, "BOTTOMLEFT", 0, -5)
    s.rule:SetTextColor(0.75, 0.7, 1)
    -- Highlight boxes (Tips) and their labels.
    s.boxes = {}
    for i = 1, 3 do
        local box = CreateFrame("Frame", nil, canvas)
        box.lines = Edge(box, 1, 0.82, 0.2, 2)
        box.label = SmallText(box, 9)
        box.label:SetTextColor(1, 0.82, 0.2)
        box:Hide()
        s.boxes[i] = box
    end
    return s
end

-- state: which features show (flash, early, amber, badge, chip, finish,
-- ring, rule) and highlight keys.
local function DrawScene(s, state, p)
    local textureKey = p and p.manaBarTexture
    local hex = p and p.manaBarColor
    local fallback = WarlockHudBars and WarlockHudBars.DefaultManaColor or "2a6fd6"
    local finish = state.finish
    Kit.StyleBar(s.mana, textureKey, hex, fallback, state.mana or (finish and 0.1 or 0.42))
    local rowW = 5 * ICON_W + 4 * GAP
    local rule = WarlockHudTiming and WarlockHudTiming.TapRule(p) or "fixed"
    local line = rule == "wrack" and (WarlockHudTiming.WRACK_LINE / 100)
        or ((p and p.tapwiseCombatManaBelow or 50) / 100)
    s.tick:ClearAllPoints()
    s.tick:SetPoint("CENTER", s.mana.bar, "LEFT", (rowW - 2) * line, 0)
    s.tick:SetShown(rule ~= "gaps")
    -- Animated states pass icon indexes (flashIcon, earlyIcon, amberIcon)
    -- and texts; static ones use the fixed sample.
    local flashAt = state.flashIcon or (state.flash and 1)
    local earlyAt = state.earlyIcon or (state.early and 5)
    local amberAt = state.amberIcon or (state.amber and 3)
    for i, icon in ipairs(s.icons) do
        icon.flash:SetShown(flashAt == i)
        icon.early:SetShown(earlyAt == i)
        icon.amber:SetShown(amberAt == i)
        if state.texts then icon.text:SetText(state.texts[i] or "") end
        icon.art:SetDesaturated(state.texts and state.texts[i] == "" or false)
        icon.text:SetTextColor(1, amberAt == i and 0.62 or 1, amberAt == i and 0.15 or 1)
    end
    local size = 24
    Kit.PlaceIcon(s.tap, size, size, Kit.SpellTexture("Life Tap", 136126))
    s.tap.text:SetText(finish and "!" or "")
    local c = finish and { 1, 0.55, 0.12 } or (state.badge == 1 and { 1, 0.62, 0.15 }) or { 0.28, 0.95, 0.35 }
    s.tapEdge:SetColorTexture(c[1], c[2], c[3], 1)
    s.badge:SetText(state.badge and ("x" .. state.badge) or "")
    s.tap:SetAlpha(state.tapAlpha or 1)
    s.tapEdge:SetAlpha(state.tapAlpha or 1)
    s.badge:SetTextColor(c[1], c[2], c[3])
    s.endTag:SetShown((finish or state.endTag) and true or false)
    s.cost:SetShown(finish and true or false)
    if state.chip then
        local text, kind, icons = "1.5 s fits: Life Tap or Immolate", "tap",
            { Kit.SpellTexture("Life Tap", 136126), Kit.SpellTexture("Immolate", 135817) }
        if state.chipText then text, kind, icons = state.chipText, state.chipKind, state.chipIcons end
        if WarlockHudTiming and WarlockHudTiming.PaintChip then
            WarlockHudTiming.PaintChip(s.chip, text, kind, icons or {}, state.chipDue or 1.6, 18)
        end
        s.chip:ClearAllPoints()
        s.chip:SetPoint("LEFT", s.tap, "RIGHT", 8, 0)
        s.chip:Show()
    else
        s.chip:Hide()
    end
    s.ring:SetShown(state.ring and true or false)
    local ringLeft = state.ringLeft or 2
    s.ring.text:SetText(ringLeft > 0 and string.format("%.1f", ringLeft) or "")
    -- The dark part shrinks as regen comes back; full ring = regen on.
    s.ring.half:SetWidth(math.max(0.01, 16 * ringLeft / 5))
    s.ring.half:SetShown(ringLeft > 0)
    s.ring.disc:SetAlpha(ringLeft > 0 and 0.6 or 1)
    if s.caption then s.caption:SetText(state.caption or "") end
    if state.rule then
        local _, label = "fixed", "Your own line"
        if WarlockHudTiming then _, label = WarlockHudTiming.TapRule(p) end
        s.rule:SetText("Rule: " .. label)
        s.rule:Show()
    else
        s.rule:Hide()
    end
    -- Highlights.
    local targets = {
        dots = { s.icons[1], s.icons[5] }, mana = { s.mana, s.mana }, tap = { s.tap, s.tap },
        chip = { s.chip, s.chip }, ring = { s.ring, s.ring },
    }
    for i, box in ipairs(s.boxes) do
        local key = state.show and state.show[i]
        local pair = key and targets[key]
        if pair then
            box:ClearAllPoints()
            box:SetPoint("TOPLEFT", pair[1], "TOPLEFT", -4, 4)
            box:SetPoint("BOTTOMRIGHT", pair[2], "BOTTOMRIGHT", 4, -4)
            box.label:ClearAllPoints()
            if key == "dots" then
                box.label:SetPoint("BOTTOMLEFT", box, "TOPLEFT", 0, 12)
            else
                box.label:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -3)
            end
            box.label:SetText(state.callouts and state.callouts[i] or "")
            box:Show()
        else
            box:Hide()
        end
    end
end

local SCENE_W, SCENE_H = 520, 96

---------------------------------------------------------------------------
-- Advanced features page
---------------------------------------------------------------------------
local function Refresh()
    if WarlockHudTapWise and WarlockHudTapWise.Refresh then pcall(WarlockHudTapWise.Refresh) end
    if Window and Window.Rebuild then Window.Rebuild() end
end

local TOOLTIPS = {
    advSmartTap = "Before the Life Tap icon lights, TapWise checks that every DoT and your curse on your target outlasts the taps (Immolate gets its 1.5 s cast added). The icon shows how many taps fit: x2 green, x1 amber (one tap, then refresh the amber DoT). None fit: the icon stays off.",
    advRefreshFlash = "A 0.6 s green GO on a Target DoTs icon when that DoT falls off your target: recast now. A recast with time still left gets a small red EARLY tag for 2 s and counts in Fight Review.",
    advGapFiller = "When a refresh is a few seconds away, a chip beside the Life Tap icon says which filler fits first: Life Tap or Immolate in 1.5 s, Shadow Bolt in 2.5 s, the instant Shadow Bolt with Shadow Trance, or keep channeling Wrack (red \"Break Wrack: recast ...\" when a DoT runs out before Wrack ends).",
    advEndFight = "On a boss or elite under the health below, TapWise stops asking for taps: health you pay then never turns into damage. It lights again (orange) only when you can't afford your next spell.",
    advFiveSecond = "A ring at the mana bar's left end fills over the 5 s after you last spent mana; full and glowing means spirit regen is on. Life Tap costs no mana and doesn't reset it. Forever is said to keep spirit regen with a 5-second rule (beta reports); check the ring matches what you see.",
    advBuildTaps = "TapWise picks its tap rule from your talents (read through C_Traits): Wrack builds tap under about 40% and never break a Wrack channel; Shadow Mastery & Ruin has no line and taps while moving or in a 1.5 s gap.",
    advReviewTiming = "Adds a Timing part to Fight Review: refresh timing per DoT, Life Taps that broke a DoT or came late in the fight, gaps filled, Shadow Trance used, regen time and mana left.",
    advTips = "Shows the Tips page: short guides for these habits that light up the matching part of the HUD.",
}

function WarlockHudOptionsTiming.BuildAdvanced(context)
    local Panel, ProfileFn = context.Panel, context.Profile
    local UI = WarlockHudUI
    local panel = Panel("Grimoire - Advanced features")
    local b = UI.Builder(panel, -50)
    b:Note("Life Tap and DoT timing cues, new and still being tuned. Turn each one on or off. DoT timers come from your own casts on your current target (Forever hides aura timers in combat), so a resisted DoT still counts as up.")

    local function Toggle(key, text)
        return { type = "toggle", text = text, key = key, default = true, rebuild = false,
            tooltip = TOOLTIPS[key], onChange = Refresh }
    end
    b:Section("On the HUD")
    b:Row(Toggle("advSmartTap", "Smart Life Tap"), Toggle("advRefreshFlash", "Refresh flash & EARLY tag"))
    b:Row(Toggle("advGapFiller", "Gap filler chip"), Toggle("advEndFight", "End-of-fight mode"))
    b:Row(Toggle("advFiveSecond", "5-second rule ring"), Toggle("advBuildTaps", "Build-aware tap rules"))
    b:Section("Expiry warning", "The icon and name of what is about to run out, in a small stack near the middle of the screen. Drag it with Move everything (/grim move).",
        { { text = "Test", width = 70, onClick = function()
            if WarlockHudExpiryAlert then WarlockHudExpiryAlert.Test() end
        end }, { text = "Reset position", width = 120, onClick = function()
            if WarlockHudExpiryAlert then WarlockHudExpiryAlert.ResetPosition() end
        end } })
    local function AlertOff() return ProfileFn().expiryAlert == false end
    b:Row({ type = "toggle", text = "Show expiry warning", key = "expiryAlert", default = true, rebuild = false,
            tooltip = "Icon + name of a DoT, curse, buff or consume that is about to run out." },
        { type = "slider", text = "Icon size", key = "expiryAlertSize", default = 36, min = 20, max = 64, step = 2,
            rebuild = false, hidden = AlertOff })
    b:Row({ type = "dropdown", text = "Use in", menuWidth = 150, rebuild = false, hidden = AlertOff,
            values = { { key = "always", label = "Everywhere" }, { key = "group", label = "Party and raid" },
                { key = "raid", label = "Raid only" } },
            tooltip = "Where the expiry warning works. Raid only: not solo or in a party.",
            get = function() return ProfileFn().expiryAlertScope or "always" end,
            set = function(value) ProfileFn().expiryAlertScope = value end }, { type = "spacer" })
    b:Row({ type = "toggle", text = "DoTs and curse on my target", key = "expiryAlertDots", default = true,
            rebuild = false, hidden = AlertOff,
            tooltip = "In combat, a few seconds before each of your DoTs or your curse falls off your current target: its icon, name and a countdown (red in the last second). It goes away when you recast it. Timers come from your own casts, so a resisted DoT still counts as up." },
        { type = "slider", text = "Seconds before it falls off", key = "expiryAlertDotSeconds", default = 3,
            min = 1, max = 10, step = 1, rebuild = false,
            hidden = function() return AlertOff() or ProfileFn().expiryAlertDots == false end })
    b:Row({ type = "toggle", text = "Buffs and consumes", key = "expiryAlertBuffs", default = true,
            rebuild = false, hidden = AlertOff,
            tooltip = "When armor, food, a flask or elixir, or your weapon oil or stone enters its Remind before they run out time (Shard Orb & Utility Bar page): its icon and \"... runs out in 5 min\" for a few seconds." },
        { type = "spacer" })
    b:Section("After the fight and learning")
    b:Row(Toggle("advReviewTiming", "Fight Review timing scorecard"), Toggle("advTips", "Tips page"))

    local function Off(key) return function() return ProfileFn()[key] == false end end
    b:Section("Settings")
    b:Row({ type = "slider", text = "End mode under boss health %", key = "advEndFightHealth", default = 15,
            min = 5, max = 50, step = 1, rebuild = false, hidden = Off("advEndFight"), onChange = Refresh,
            tooltip = "Boss and elite targets only. Under this health, taps stay quiet unless you can't afford your next spell." },
        { type = "dropdown", text = "Tap rule", menuWidth = 200, rebuild = false, hidden = Off("advBuildTaps"),
            values = {
                { key = "auto", label = "From my talents" },
                { key = "fixed", label = "My own line (TapWise page)" },
            },
            tooltip = "From my talents: Wrack and Shadow Mastery & Ruin builds get their own rule; other builds use your line. My own line: always the TapWise page's line.",
            get = function() return ProfileFn().advTapRule or "auto" end,
            set = function(value) ProfileFn().advTapRule = value Refresh() end })
    b:Under(function() return ProfileFn().advBuildTaps ~= false end):Status(function()
        if not WarlockHudTiming then return "" end
        local _, label = WarlockHudTiming.TapRule(ProfileFn())
        return "Rule in use: |cffd9b8ff" .. label .. "|r"
    end)
    b:Space(4)
    b:Buttons({
        { text = "Open Tips", width = 120, onClick = function() Window.Open("tips") end,
          tooltip = "The guides behind these cues. Also /grim tips." },
        { text = "Open last review", width = 140, onClick = function()
            if WarlockHudFightReview then WarlockHudFightReview.Open(1) end
        end },
        UI.ResetButton("Advanced features", function()
            local p = ProfileFn()
            for _, feature in ipairs(WarlockHudTiming and WarlockHudTiming.FEATURES or {}) do p[feature.profile] = true end
            p.advEndFightHealth, p.advTapRule = 15, "auto"
            Refresh()
        end),
    })
    return panel
end

---------------------------------------------------------------------------
-- The Advanced features preview plays a made-up 16 s fight on a loop, and
-- each cue shows only while its switch is on:
--   0-3 s   Corruption runs out: the chip counts down, then GO flashes
--   4 s     Corruption recast; Smart Life Tap counts taps (x2, x1 amber)
--   6.5-8 s Immolate cast lands just as it ends
--   9 s     the curse is recast with time left: EARLY
--   12-16 s the boss is under 15%: END, the tap waits, "!" when you
--           can't afford a spell
-- The 5-second ring empties at every mana-costing cast and refills.
---------------------------------------------------------------------------
local LOOP = 16
local DOTS = { -- name, first end, recast at (or nil), duration after the recast
    { "Corruption", 3, 4, 18 }, { "Bane of Agony", 20 }, { "Immolate", 8, 8, 15 },
    { "Siphon Life", 15 }, { "Curse of the Elements", 88, 9, 300 },
}
local SPENDS = { 0.5, 4, 8, 9 }
local TAPS = { 1.5, 5.5 }

function WarlockHudOptionsTiming.AnimState(t, p)
    local state = { texts = {}, rule = On("buildTaps") }
    local ends = {}
    for i, dot in ipairs(DOTS) do
        local stop = dot[2]
        if dot[3] and t >= dot[3] then stop = dot[3] + dot[4] end
        ends[i] = stop
        local left = stop - t
        state.texts[i] = left <= 0 and "" or left >= 10 and tostring(math.floor(left))
            or string.format("%.1f", left)
    end
    local finish = t >= 12 and On("endFight")
    -- Refresh flash: Corruption ran out at 3 s (shown from 3.25 s for 0.6 s).
    if On("flash") then
        if t >= 3.25 and t < 3.85 then state.flashIcon = 1 end
        if t >= 9 and t < 11 then state.earlyIcon = 5 end
    end
    -- Due: seconds until each refresh must start (Immolate has a 1.5 s cast).
    local gcd, dueBest, dueIndex = 1.5, nil, nil
    for i, stop in ipairs(ends) do
        local due = stop - t - (DOTS[i][1] == "Immolate" and 1.5 or 0)
        if stop > t and (not dueBest or due < dueBest) then dueBest, dueIndex = due, i end
    end
    -- Mana: drains with each cast, a tap gives some back.
    local mana = 0.5 - t * 0.022
    for _, at in ipairs(TAPS) do if t >= at then mana = mana + 0.12 end end
    if t >= 12 then mana = 0.06 end
    state.mana = math.max(0.03, math.min(1, mana))
    local fit = dueBest and math.min(3, math.floor(math.max(0, dueBest) / gcd)) or nil
    if On("smartTap") and fit and not finish then
        state.badge = fit
        if fit <= 1 then state.amberIcon = dueIndex end
    end
    local line = (WarlockHudTiming and WarlockHudTiming.TapRule(p) == "wrack" and 40 or (p.tapwiseCombatManaBelow or 50)) / 100
    local wants = state.mana < line
    if On("smartTap") and fit == 0 then wants = false end
    state.tapAlpha = wants and 1 or 0.25
    if finish then
        state.finish = state.mana < 0.1
        state.tapAlpha = state.finish and 1 or 0.25
    end
    if On("endFight") and t >= 12 then state.endTag = true end
    -- Filler chip: the next refresh is close.
    if On("filler") and dueBest and dueBest > 0 and dueBest <= 4 and not finish then
        local text, kind, icons = nil, nil, nil
        if WarlockHudTiming and WarlockHudTiming.FillerAdvice then
            text, kind, icons = WarlockHudTiming.FillerAdvice(t, { due = dueBest, trance = false, wrack = false })
        end
        if text then
            state.chip, state.chipText, state.chipKind, state.chipIcons, state.chipDue = true, text, kind, icons, dueBest
        end
    end
    -- 5-second ring.
    if On("fiveSecond") then
        local last
        for _, at in ipairs(SPENDS) do if t >= at then last = at end end
        state.ring = true
        state.ringLeft = last and math.max(0, 5 - (t - last)) or 0
    end
    -- What is happening now.
    if t >= 12 then
        state.caption = On("endFight") and (state.finish and "Boss under 15% and you can't afford a spell: tap now"
            or "Boss under 15%: taps wait (END)") or "Boss under 15%"
    elseif t >= 9 and t < 11 and On("flash") then
        state.caption = "Curse recast with 88 s left: EARLY"
    elseif t >= 3.25 and t < 4 and On("flash") then
        state.caption = "Corruption fell off: GO, recast now"
    elseif state.chip then
        state.caption = string.format("Next refresh in %.1f s: %s", dueBest, state.chipText)
    elseif state.badge then
        state.caption = state.badge == 0 and "No tap fits: refresh first"
            or (state.badge .. (state.badge == 1 and " tap fits, then refresh the amber DoT" or " taps fit before a DoT is due"))
    else
        state.caption = ""
    end
    return state
end

if Window and Window.SetPreview and Kit then
    Window.SetPreview("advanced", { height = 140,
        build = function(frame)
            frame.canvas = Kit.NewCanvas(frame)
            frame.scene = BuildScene(frame.canvas)
            frame.scene.caption = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            frame.scene.caption:SetPoint("BOTTOM", frame, "BOTTOM", 0, 8)
            frame.scene.caption:SetTextColor(1, 0.82, 0.2)
            frame.label = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            frame.label:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -8)
            frame.label:SetText("Live example (a made-up fight, on a loop)")
            -- Plays while the page is open.
            local elapsed = 0
            frame:SetScript("OnUpdate", function(self, dt)
                elapsed = elapsed + dt
                if elapsed < 0.05 then return end
                elapsed = 0
                local p = Profile()
                if p then DrawScene(self.scene, WarlockHudOptionsTiming.AnimState(GetTime() % LOOP, p), p) end
            end)
        end,
        update = function(frame)
            local p = Profile()
            if not p then return end
            Kit.FitCanvas(frame.canvas, frame, SCENE_W, SCENE_H, 140)
            DrawScene(frame.scene, WarlockHudOptionsTiming.AnimState(GetTime() % LOOP, p), p)
        end })
end

---------------------------------------------------------------------------
-- Tips page
---------------------------------------------------------------------------
-- Lights the matching part of the live HUD while the page is open.
local live = {}
local function LiveBox(index)
    local box = live[index]
    if not box then
        box = CreateFrame("Frame", nil, UIParent)
        box:SetFrameStrata("HIGH")
        box.lines = Edge(box, 1, 0.82, 0.2, 2)
        box.label = box:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        box.label:SetPoint("BOTTOMLEFT", box, "TOPLEFT", 0, 3)
        box:Hide()
        live[index] = box
    end
    return box
end

function Tips.ClearHighlight()
    for _, box in pairs(live) do box:Hide() end
end

function Tips.Highlight()
    Tips.ClearHighlight()
    local p = Profile()
    if not p or p.tipsHighlight == false or not On("tips") then return end
    local tip = Tips.LIST[Tips.selected]
    if not tip then return end
    local api = WarlockHudAPI
    local anchors = api and api.GetDemoAnchors and api.GetDemoAnchors()
    local mana = WarlockHudBars and WarlockHudBars.ManaFrame and WarlockHudBars.ManaFrame()
    local size = p.tapwiseIconSize or 22
    for index, key in ipairs(tip.show) do
        local box = LiveBox(index)
        box:ClearAllPoints()
        local placed = false
        if key == "dots" and anchors and anchors.main then
            local width = tonumber(anchors.mainWidth) or anchors.main:GetWidth() or 160
            local height = anchors.main:GetHeight() or 30
            box:SetPoint("CENTER", anchors.main, "CENTER")
            box:SetSize(width + 10, height + 10)
            placed = true
        elseif mana and mana:IsShown() then
            if key == "mana" then
                box:SetPoint("TOPLEFT", mana, "TOPLEFT", -5, 5)
                box:SetPoint("BOTTOMRIGHT", mana, "BOTTOMRIGHT", 5, -5)
            elseif key == "tap" then
                box:SetPoint("LEFT", mana, "RIGHT", 1, 0)
                box:SetSize(size + 10, size + 10)
            elseif key == "chip" then
                box:SetPoint("LEFT", mana, "RIGHT", 6 + size + 4, 0)
                box:SetSize(170, size + 4)
            elseif key == "ring" then
                box:SetPoint("RIGHT", mana, "LEFT", 1, 0)
                local ring = math.max(12, math.min(28, (mana:GetHeight() or 9) + 8))
                box:SetSize(ring + 10, ring + 10)
            end
            placed = true
        end
        if placed then
            box.label:SetText((index == 1 and Tips.selected .. " · " or "") .. (tip.callouts[index] or ""))
            box:Show()
        end
    end
end

local function SelectTip(index)
    Tips.selected = index
    if Tips.Render then Tips.Render() end
    if Window and Window.UpdatePreview then Window.UpdatePreview() end
    Tips.Highlight()
end
Tips.Select = SelectTip

-- After a review: the tip behind its top timing fix, once, in chat.
local FIX_TIP = {
    { "fell off during a Life Tap", 3 }, { "refreshed early", 1 }, { "refreshed late", 1 },
    { "short gaps", 2 }, { "Shadow Trance", 2 }, { "after the boss", 5 }, { "mana left", 5 },
}
function Tips.AfterReview(report)
    local p = Profile()
    if not p or p.tipsAfterReview == false or not On("tips") then return end
    local fix = report and report.timing and report.timing.fixes and report.timing.fixes[1]
    if not fix then return end
    for _, pair in ipairs(FIX_TIP) do
        if fix.text:find(pair[1], 1, true) then
            local tip = Tips.LIST[pair[2]]
            print("|cff9482c9Grimoire tip:|r " .. tip.title .. ". " .. tip.summary
                .. " |Haddon:grimoire:tip:" .. pair[2] .. "|h|cffffd133[Open tip]|r|h")
            return
        end
    end
end

if hooksecurefunc and SetItemRef then
    hooksecurefunc("SetItemRef", function(link)
        if type(link) ~= "string" then return end
        local index = tonumber(link:match("^addon:grimoire:tip:(%d+)$"))
        if index and Tips.LIST[index] and Window then
            pcall(Window.Open, "tips")
            pcall(SelectTip, index)
        end
    end)
end

function WarlockHudOptionsTiming.BuildTips(context)
    local Panel = context.Panel
    local UI = WarlockHudUI
    local panel = Panel("Grimoire - Tips")
    local b = UI.Builder(panel, -50)
    b:Note("The Life Tap and DoT timing habits as short guides. Pick one: the preview above shows where to look, and the live HUD lights up the same part while this page is open.")

    local ROW_H, LIST_W = 58, 318
    local area = b:Custom(#Tips.LIST * ROW_H + 4)
    local rows = {}
    for index, tip in ipairs(Tips.LIST) do
        local row = CreateFrame("Button", nil, area)
        row:SetSize(LIST_W, ROW_H - 6)
        row:SetPoint("TOPLEFT", area, "TOPLEFT", 0, -(index - 1) * ROW_H)
        row.back = row:CreateTexture(nil, "BACKGROUND")
        row.back:SetAllPoints(row)
        row.edge = Edge(row, 1, 0.82, 0.2, 1)
        row.num = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        row.num:SetPoint("TOPLEFT", row, "TOPLEFT", 10, -8)
        row.num:SetText(index)
        row.title = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.title:SetPoint("TOPLEFT", row, "TOPLEFT", 30, -7)
        row.title:SetWidth(LIST_W - 38)
        row.title:SetJustifyH("LEFT")
        row.title:SetText(tip.title)
        row.text = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        row.text:SetPoint("TOPLEFT", row.title, "BOTTOMLEFT", 0, -3)
        row.text:SetWidth(LIST_W - 38)
        row.text:SetJustifyH("LEFT")
        row.text:SetText(tip.summary)
        row:SetScript("OnClick", function() SelectTip(index) end)
        rows[index] = row
    end
    -- The chosen tip's detail, on the right.
    local detail = CreateFrame("Frame", nil, area)
    detail:SetPoint("TOPLEFT", area, "TOPLEFT", LIST_W + 14, 0)
    detail:SetPoint("BOTTOMRIGHT", area, "BOTTOMRIGHT", 0, 6)
    local back = detail:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints(detail)
    back:SetColorTexture(1, 1, 1, 0.04)
    detail.title = detail:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    detail.title:SetPoint("TOPLEFT", detail, "TOPLEFT", 12, -12)
    detail.title:SetPoint("RIGHT", detail, "RIGHT", -12, 0)
    detail.title:SetJustifyH("LEFT")
    detail.body = detail:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    detail.body:SetPoint("TOPLEFT", detail.title, "BOTTOMLEFT", 0, -10)
    detail.body:SetPoint("RIGHT", detail, "RIGHT", -12, 0)
    detail.body:SetJustifyH("LEFT")
    detail.body:SetSpacing(4)
    detail.extra = detail:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    detail.extra:SetPoint("TOPLEFT", detail.body, "BOTTOMLEFT", 0, -10)
    detail.extra:SetPoint("RIGHT", detail, "RIGHT", -12, 0)
    detail.extra:SetJustifyH("LEFT")

    function Tips.Render()
        local selected = Tips.selected
        for index, row in ipairs(rows) do
            local active = index == selected
            row.back:SetColorTexture(active and 0.25 or 1, active and 0.2 or 1, active and 0.05 or 1,
                active and 0.35 or 0.04)
            for _, line in ipairs(row.edge) do line:SetShown(active) end
            row.title:SetTextColor(active and 1 or 0.92, active and 0.82 or 0.9, active and 0.2 or 0.86)
        end
        local tip = Tips.LIST[selected]
        detail.title:SetText(selected .. " · " .. tip.title)
        local lines = {}
        for _, bullet in ipairs(tip.bullets) do lines[#lines + 1] = "• " .. bullet end
        detail.body:SetText(table.concat(lines, "\n"))
        local extra = ""
        if selected == 4 and WarlockHudTiming then
            local _, label = WarlockHudTiming.TapRule(Profile())
            extra = "Your rule now: " .. label .. "."
        elseif selected == 5 then
            extra = "End-of-fight mode is " .. (On("endFight") and "on" or "off") .. " (Advanced features)."
        elseif selected == 6 then
            extra = "The ring is " .. (On("fiveSecond") and "on" or "off") .. " (Advanced features)."
        end
        detail.extra:SetText(extra)
    end

    b:Section("Options")
    b:Row({ type = "toggle", text = "Highlight on the HUD while this page is open", key = "tipsHighlight",
            default = true, rebuild = false, onChange = function() Tips.Highlight() end,
            tooltip = "Outlines the part of your live HUD that the chosen tip is about." },
        { type = "toggle", text = "Show a tip after a fight review flags it", key = "tipsAfterReview",
            default = true, rebuild = false,
            tooltip = "After a fight, when the timing scorecard's top fix matches a tip, a one-line tip with an [Open tip] link is printed in your chat." })

    panel:HookScript("OnShow", function()
        Tips.Render()
        Tips.Highlight()
    end)
    panel:HookScript("OnHide", Tips.ClearHighlight)
    return panel
end

if Window and Window.SetPreview and Kit then
    Window.SetPreview("tips", { height = 140,
        build = function(frame)
            frame.canvas = Kit.NewCanvas(frame)
            frame.scene = BuildScene(frame.canvas)
            frame.caption = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            frame.caption:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -8)
            frame.caption:SetText("On your HUD")
        end,
        update = function(frame)
            local p = Profile()
            if not p then return end
            Kit.FitCanvas(frame.canvas, frame, SCENE_W, SCENE_H + 20, 140)
            local tip = Tips.LIST[Tips.selected] or Tips.LIST[1]
            local state = {}
            for k, v in pairs(tip.scene) do state[k] = v end
            state.show, state.callouts = tip.show, tip.callouts
            DrawScene(frame.scene, state, p)
        end })
end
