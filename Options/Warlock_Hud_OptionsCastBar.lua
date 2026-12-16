-- Cast Bar settings page: Grimoire's own cast bar (size, look, text,
-- latency, hiding the other player cast bars), its channel tick marks and
-- the Wrack guide, with a legend of every Wrack mark. docs/WRACK.md has the
-- long version. Built by Options/Warlock_Hud_Options.lua.
WarlockHudOptionsCastBar = {}

-- What each Wrack mark means: the legend on the page, and the tooltip text.
-- { sample kind, title, text }
local LEGEND = {
    { "tick", "Wrack's own ticks",
      "Faint white lines: Wrack's own ticks still to come. With Gold last tick on, the last tick before the end is wider and gold: stop or recast after it and you lose nothing." },
    { "bonus", "Bonus ticks",
      "A line in a DoT's colour for each extra tick Wrack makes it deal: violet Corruption, green Siphon Life, yellow-green Bane of Agony. Each one disappears once it has landed, so what you see is still to come." },
    { "stage", "Bane of Agony stage",
      "The small number at the top of the bar, by a Bane of Agony bonus tick: 1, 2 or 3. Agony hits harder as it runs, so stage 3 ticks are worth the most." },
    { "close", "Close call (!)",
      "A yellow line with ! is a bonus tick within 0.1 sec of Wrack's end. The server's timing decides whether it lands; don't count on it." },
    { "stub", "+N at the end",
      "An amber +N in a dark tag at the bar's end edge: N bonus ticks are due in the second after Wrack ends. They are lost unless you are channelling Wrack again by then, so recast straight away." },
    { "gap", "Shaded gap",
      "A shaded band (violet unless you pick another colour) where no bonus tick lands for at least one global cooldown, the 1.5 sec lockout after a spell. You can stop channelling, cast one other spell, and restart Wrack without losing a bonus tick. The number is the seconds the window has left. On a bar of a similar colour the band switches to one that stands out." },
    { "nightfall", "Gold gap: Nightfall",
      "While Shadow Bolt is instant (Nightfall / Shadow Trance), its icon sits over the next shaded gap and that gap turns gold: that is where to cast the free Shadow Bolt." },
    { "count", "Count",
      "Right of the bar: bonus ticks landed / due by the end. In orange with a minus, how many pushback has cost you." },
}
WarlockHudOptionsCastBar.Legend = LEGEND

-- How to play with the marks: { title, text }, in the order you meet them.
local HOWTO = {
    { "Before Wrack: all three DoTs up",
      "Get Bane of Agony, Corruption and Siphon Life on the mob first: Wrack doubles their tick speed and hits harder for each one. The count shows +N bonus ticks at the start; 0 to 2 means a DoT is missing or running out, so refresh it first." },
    { "Bright marks ahead: keep channelling",
      "Every bright mark left of the bar's edge is a free hit that only happens while Wrack runs. Don't cut the channel while they are coming." },
    { "Shaded gap: room for one other spell",
      "No bonus tick lands in the shaded stretch. You can stop channelling, cast one other spell (Shadow Bolt, a DoT that is running out, Life Tap, your curse), and restart Wrack before the number runs out, without losing a bonus tick. Nothing else to cast? Just keep channelling." },
    { "A DoT running out: break Wrack for it",
      "Stopping Wrack never costs a DoT's normal ticks: each keeps its own timing. It only costs the bonus ticks you would have had, and none in a shaded gap. So never let a DoT drop to finish the channel. On the Wrack channel bar, a DoT that runs out before Wrack ends gets a red line where it drops, and its icon over the last gap to recast it in, outlined red (or at the playhead: recast now). Recast it, then restart Wrack." },
    { "Gold gap: cast the free Shadow Bolt there",
      "With Nightfall up, the next gap turns gold with the Shadow Bolt icon over it. Stop channelling, cast the instant Shadow Bolt, and restart Wrack straight away: it costs no bonus ticks." },
    { "+N or ! at the end: recast at once",
      "An amber +N at the bar's end edge counts bonus ticks due just after Wrack ends, and a yellow ! is a tick right at the end (a coin flip). Start the next Wrack the moment this one ends to keep them." },
    { "Nothing left: do the rest",
      "No marks ahead, no +N: the channel has nothing more to give. Refresh DoTs, use procs or Life Tap, then start the next Wrack. An orange -N on the count is what pushback cost you." },
}
WarlockHudOptionsCastBar.HowTo = HOWTO

function WarlockHudOptionsCastBar.Build(context)
    local Panel, Profile, MarkChanged = context.Panel, context.Profile, context.MarkChanged
    local UI = WarlockHudUI
    local CB = WarlockHudCastBar

    local panel = Panel("Grimoire - Cast Bar")
    local b = UI.Builder(panel, -50)

    local function Restyle()
        if CB and CB.Apply then pcall(CB.Apply) end
        MarkChanged(false)
        if WarlockHudSettingsWindow and WarlockHudSettingsWindow.UpdatePreview then
            WarlockHudSettingsWindow.UpdatePreview()
        end
    end
    local function Off() return Profile().cbEnabled == false end
    local function On(cfg) cfg.onChange = cfg.onChange or Restyle; cfg.hidden = cfg.hidden or Off; return cfg end
    local function Offsets(xKey, yKey)
        return {
            { type = "slider", text = "X offset", key = xKey, default = 0, min = -100, max = 100, onChange = Restyle },
            { type = "slider", text = "Y offset", key = yKey, default = 0, min = -50, max = 50, onChange = Restyle },
        }
    end
    local function TextCog(title, sizeKey, xKey, yKey)
        local rows = { { type = "slider", text = "Text size", key = sizeKey, min = 6, max = 30,
            get = function()
                local p = Profile()
                local h = math.max(8, math.min(60, tonumber(p.cbHeight) or 22))
                return p[sizeKey] or math.max(8, math.min(16, math.floor(h * 0.55 + 0.5)))
            end,
            set = function(value) Profile()[sizeKey] = value end, onChange = Restyle } }
        for _, row in ipairs(Offsets(xKey, yKey)) do rows[#rows + 1] = row end
        return { title = title, rows = rows }
    end
    local SIDES = {
        { key = "left", label = "Left" }, { key = "center", label = "Center" },
        { key = "right", label = "Right" }, { key = "none", label = "None" },
    }

    b:Note("Grimoire's own cast bar, for your casts, with tick marks on channels. Wrack has its own bar, the Wrack channel bar, which takes this bar's place while you channel Wrack (Wrack page). Move it with Move below, /grim move or Edit Mode. Changes show at once.")

    b:Section("Cast bar")
    b:Card("Bar")
    b:Row(
        { type = "toggle", text = "Show Grimoire's cast bar", key = "cbEnabled", default = true, onChange = Restyle,
          tooltip = "Off: no Grimoire cast bar, and the tick marks go back on EllesmereUI's or the game's cast bar." },
        On({ type = "button", text = "Position", button = "Move", width = 90,
             tooltip = "Shows every Grimoire piece with its handle (/grim move). Drag the cast bar; Esc or Done when finished.",
             onClick = function()
                 if WarlockHudPlace and WarlockHudPlace.SetActive then WarlockHudPlace.SetActive(true) end
             end }))
    b:Row(
        On({ type = "toggle", text = "Hide the game's cast bar", key = "cbHideBlizzard", default = true,
             tooltip = "Hides Blizzard's player cast bar while Grimoire's is on. Off: it comes back at your next cast." }),
        On({ type = "toggle", text = "Hide EllesmereUI's cast bar", key = "cbHideEllesmere", default = true,
             hidden = function() return Off() or not (CB and CB.EllesmereLoaded and CB.EllesmereLoaded()) end,
             tooltip = "Hides EllesmereUI's player cast bars (Resource Bars and Player frame) while Grimoire's is on. Off: they come back at your next cast." }))
    b:Row(
        On({ type = "slider", text = "Width", key = "cbWidth", default = 240, min = 60, max = 600,
             tooltip = "The whole bar, spell icon included." }),
        On({ type = "slider", text = "Height", key = "cbHeight", default = 22, min = 8, max = 60 }))
    b:Row(
        On({ type = "toggle", text = "Always show", key = "cbAlwaysShow", default = false,
             tooltip = "Keep the bar on screen, empty, while you are not casting." }),
        On({ type = "toggle", text = "Show interrupts and fails", key = "cbShowFail", default = true,
             tooltip = "The bar turns red for a moment with Interrupted or Failed." }))

    b:Card("Look")
    b:Row(
        On({ type = "texture", text = "Bar texture", key = "cbTexture",
             colorKey = "cbColor", fallbackColor = CB and CB.DefaultColor or "9482c9" }),
        On({ type = "toggle", text = "Warlock class colour", key = "cbClassColor", default = false,
             tooltip = "Fill casts with the warlock class colour instead of the colour below." }))
    b:Row(
        On({ type = "color", text = "Cast colour", key = "cbColor", fallback = CB and CB.DefaultColor or "9482c9",
             hidden = function() return Off() or Profile().cbClassColor == true end }),
        On({ type = "toggle", text = "Own channel colour", key = "cbChannelOwn", default = false,
             tooltip = "Channels (Drain Life, Wrack, Hellfire...) get their own fill colour.",
             swatch = { key = "cbChannelColor", fallback = CB and CB.DefaultChannelColor or "5ec27a",
                        title = "Channel colour", onChange = Restyle } }))
    b:Row(
        On({ type = "color", text = "Background", key = "cbBgColor", fallback = "000000" }),
        On({ type = "slider", text = "Background opacity", key = "cbBgAlpha", default = 70, min = 0, max = 100 }))
    b:Row(
        On({ type = "slider", text = "Border size", key = "cbBorderSize", default = 1, min = 0, max = 4 }),
        On({ type = "color", text = "Border colour", key = "cbBorderColor", fallback = "000000",
             hidden = function() return Off() or Profile().cbBorderSize == 0 end }))
    b:Row(
        On({ type = "dropdown", text = "Spell icon", key = "cbIcon", default = "left",
             values = { { key = "left", label = "Left" }, { key = "right", label = "Right" },
                        { key = "none", label = "None" } } }),
        On({ type = "toggle", text = "Spark", key = "cbSpark", default = true,
             tooltip = "A bright line at the bar's moving edge." }))

    b:Card("Text")
    b:Row(
        On({ type = "dropdown", text = "Spell name", key = "cbSpellText", default = "left", values = SIDES,
             cog = TextCog("Spell name", "cbSpellSize", "cbSpellX", "cbSpellY"),
             swatch = { key = "cbSpellColor", fallback = "ffffff", title = "Spell name colour", onChange = Restyle } }),
        On({ type = "dropdown", text = "Timer", key = "cbTimeText", default = "right",
             values = { { key = "left", label = "Left" }, { key = "right", label = "Right" },
                        { key = "none", label = "None" } },
             cog = TextCog("Timer", "cbTimeSize", "cbTimeX", "cbTimeY"),
             swatch = { key = "cbTimeColor", fallback = "ffffff", title = "Timer colour", onChange = Restyle } }))
    b:Row(
        On({ type = "toggle", text = "Show total time", key = "cbTotalTime", default = false,
             hidden = function() return Off() or Profile().cbTimeText == "none" end,
             tooltip = "Timer as 1.2 / 2.5 (time left / whole cast) instead of the time left alone." }),
        On({ type = "font", text = "Font", key = "cbFontFace", global = true,
             tooltip = "Global follows the font on the General page. Sizes are in the cogs." }))

    b:Card("Latency")
    b:Row(
        On({ type = "toggle", text = "Latency zone", key = "cbLatency", default = true,
             tooltip = "Shades your latency: at the end of a cast (you can start the next cast there), at the start of a channel.",
             swatch = { key = "cbLatencyColor", fallback = CB and CB.DefaultLatencyColor or "d54a4a",
                        title = "Latency colour", onChange = Restyle } }),
        On({ type = "toggle", text = "Latency in the timer", key = "cbLatencyText", default = false,
             tooltip = "Adds your latency in brackets after the timer, like 1.2 (45ms)." }))
    b:EndCard()
    b:Buttons({
        { text = "Test cast", width = 110, tooltip = "A 2.5 sec sample Shadow Bolt on the bar.",
          onClick = function() if CB then CB.TestCast() end end },
        { text = "Test channel", width = 110, tooltip = "A 5 sec sample Drain Life on the bar, with its tick marks.",
          onClick = function()
              if WarlockHudCastTicks and WarlockHudCastTicks.TestChannel then
                  WarlockHudCastTicks.TestChannel()
              elseif CB then
                  CB.TestChannel()
              end
          end },
    })

    -- Marks are read live, so nothing needs a rebuild.
    local function Saved() MarkChanged(false); Restyle() end
    local function TicksOff() return Profile().castTicks == false end
    b:Section("Channel ticks")
    b:Row(
        { type = "toggle", text = "Channel tick marks", key = "castTicks", default = true, onChange = Saved,
          tooltip = "A mark where each tick of Drain Life, Drain Soul, Drain Mana, Health Funnel, Hellfire, Rain of Fire and Wrack lands. Marks move in with pushback.",
          swatch = { key = "cbTickColor", fallback = "ffffff", title = "Tick colour", onChange = Restyle } },
        { type = "toggle", text = "Gold last tick", key = "castTicksGold", default = true, onChange = Saved,
          hidden = TicksOff, tooltip = "The last tick before the channel ends is wider and gold: the last point you can stop or recast without losing a tick.",
          swatch = { key = "cbLastTickColor", fallback = CB and CB.DefaultLastTickColor or "ffd133",
                     title = "Last tick colour", onChange = Restyle } })

    -- Wrack has a page of its own (Grimoire - Wrack): the guide, its legend
    -- and how-to, and the Wrack channel bar. Built here as they share helpers.
    local castBuilder = b
    local wrackPanel = Panel("Grimoire - Wrack")
    WarlockHudOptionsCastBar.WrackPanel = wrackPanel
    b = UI.Builder(wrackPanel, -50)

    -- Two bars, kept apart: the cast bar (Cast Bar page) shows your casts;
    -- the Wrack channel bar (Wrack/Warlock_Hud_WrackTimeline.lua) shows
    -- Wrack, taking the cast bar's place while you channel it. Or, with
    -- "Wrack shows on" set to the cast bar, Wrack stays on the cast bar with
    -- the guide's marks over it. (wrackWhere: "timeline" or "castbar"; an
    -- old wrackTimeline = false means the cast bar.)
    local function Where() return WarlockHudCastTicks and WarlockHudCastTicks.Where and WarlockHudCastTicks.Where() or "timeline" end
    local function OnCastBar() return Where() == "castbar" end
    local function OnTimeline() return Where() ~= "castbar" end
    local function Timeline() if WarlockHudWrackTimeline then WarlockHudWrackTimeline.Refresh() end end
    local function TimelineSaved() MarkChanged(false); Timeline() end
    local function Both() Saved(); Timeline() end
    b:Section("Wrack", "While you channel Wrack, your Corruption, Siphon Life and Bane of Agony on that mob tick again halfway between their usual ticks. Grimoire shows those bonus ticks on the Wrack channel bar, a bar just for Wrack.")
    b:Note("While you channel Wrack, your Corruption, Siphon Life and Bane of Agony on that mob tick twice as fast: one extra tick halfway between their usual ones. The Wrack channel bar marks those bonus ticks, so you can see when to keep channelling and when to spend a global cooldown on something else. It takes the cast bar's place while you channel Wrack, then the cast bar comes back. Bonus ticks are timed from your own casts of each DoT (the mob's auras are hidden in a fight), so a resisted DoT still shows them.", 2)
    b:Row(
        { type = "dropdown", text = "Wrack shows on", onChange = function()
              local p = Profile()
              p.wrackTimeline = nil -- the old on/off switch; this covers it now
              Both()
          end,
          values = { { key = "timeline", label = "The Wrack channel bar" }, { key = "castbar", label = "The cast bar (marks on it)" } },
          get = Where,
          set = function(value) Profile().wrackWhere = value end,
          tooltip = "The Wrack channel bar: a bar just for Wrack, with each bonus tick's icon, that takes the cast bar's place while you channel. The cast bar: no Wrack channel bar; Wrack stays on the cast bar with the bonus ticks, windows and count marked over it." },
        { type = "toggle", text = "Bonus tick count", key = "wrackCount", default = true, onChange = Both,
          tooltip = LEGEND[8][3] })
    b:Row(
        { type = "toggle", text = "Windows (gaps)", key = "wrackGaps", default = true, onChange = Both,
          tooltip = LEGEND[6][3] },
        { type = "toggle", text = "Nightfall over next window", key = "wrackNightfall", default = true, onChange = Both,
          hidden = function() return Profile().wrackGaps == false end, tooltip = LEGEND[7][3] })
    b:Row(
        { type = "toggle", text = "Bane of Agony stages", key = "wrackAgonyStages", default = true, onChange = Both,
          tooltip = LEGEND[3][3] },
        { type = "color", text = "Window colour", key = "cbGapColor", fallback = "9e6bff", onChange = function() Restyle(); Timeline() end,
          hidden = function() return Profile().wrackGaps == false end,
          tooltip = "The shaded windows. Right-click the square for the default violet." })
    local onBar = b:Under(OnCastBar)
    onBar:Row(
        { type = "toggle", text = "Bonus tick lines", key = "wrackBonus", default = true, onChange = Saved,
          tooltip = LEGEND[2][3] .. " " .. LEGEND[4][3] .. " " .. LEGEND[5][3] },
        { type = "toggle", text = "Stand out on a similar bar", key = "cbGapAuto", default = true, onChange = Saved,
          hidden = function() return Profile().wrackGaps == false end,
          tooltip = "When the cast bar is filled in a colour close to the window colour (a violet bar and violet windows), the windows on it switch to a colour that stands out against it: cyan, white, orange or green." })

    -- The legend: a small sample of each mark, its name and what it means.
    b:Card("What the marks mean", "Every mark the Wrack guide draws. docs/WRACK.md in the addon folder has the long version.")
    local ROW = 64
    local legend = b:Custom(#LEGEND * ROW)
    local DOTS = WarlockHudCastTicks and WarlockHudCastTicks.Dots or {}
    local function DotColor(key)
        for _, dot in ipairs(DOTS) do
            if dot.key == key then return dot.color[1], dot.color[2], dot.color[3] end
        end
        return 1, 1, 1
    end
    local function Sample(parent, kind)
        local box = CreateFrame("Frame", nil, parent)
        box:SetSize(56, 18)
        local back = box:CreateTexture(nil, "BACKGROUND")
        back:SetAllPoints(box)
        back:SetColorTexture(0.35, 0.25, 0.55, 0.9)
        local function Line(x, r, g, bl, a, w, top, bottom)
            local t = box:CreateTexture(nil, "OVERLAY")
            t:SetColorTexture(r, g, bl, a)
            t:SetWidth(w or 2)
            t:SetPoint("TOP", box, "TOPLEFT", x, top or 0)
            t:SetPoint("BOTTOM", box, "BOTTOMLEFT", x, bottom or 0)
            return t
        end
        local function Label(x, text, r, g, bl)
            local fs = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            fs:SetPoint("BOTTOM", box, "TOPLEFT", x, 0)
            fs:SetText(text)
            fs:SetTextColor(r, g, bl)
        end
        if kind == "tick" then
            Line(14, 1, 1, 1, 0.45)
            Line(28, 1, 1, 1, 0.45)
            Line(42, 1, 0.82, 0.2, 1, 3)
        elseif kind == "bonus" then
            local r, g, bl = DotColor("corruption")
            Line(12, r, g, bl, 1, 2, -2, 2)
            r, g, bl = DotColor("siphon")
            Line(28, r, g, bl, 1, 2, -2, 2)
            r, g, bl = DotColor("agony")
            Line(44, r, g, bl, 0.35, 2, -2, 2)
        elseif kind == "stage" then
            local r, g, bl = DotColor("agony")
            Line(28, r, g, bl, 1, 2, -2, 2)
            Label(28, "3", r, g, bl)
        elseif kind == "close" then
            Line(40, 1, 0.9, 0.15, 1, 2, -2, 2)
            Label(40, "!", 1, 0.9, 0.15)
        elseif kind == "stub" then
            local stub = box:CreateTexture(nil, "ARTWORK")
            stub:SetColorTexture(0.08, 0.06, 0.1, 0.8)
            stub:SetPoint("TOPLEFT", box, "TOPLEFT", 0, 0)
            stub:SetPoint("BOTTOMRIGHT", box, "BOTTOMLEFT", 22, 0)
            local fs = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            fs:SetPoint("LEFT", box, "LEFT", 3, 0)
            fs:SetText("+2")
            fs:SetTextColor(1, 0.75, 0.25)
        elseif kind == "gap" or kind == "nightfall" then
            local band = box:CreateTexture(nil, "ARTWORK")
            band:SetPoint("TOPLEFT", box, "TOPLEFT", 6, 0)
            band:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -6, 0)
            if kind == "gap" then
                local r, g, bl = 0.62, 0.42, 1
                if WarlockHudCastBar and Profile() then r, g, bl = WarlockHudCastBar.Color(Profile().cbGapColor, "9e6bff") end
                band:SetColorTexture(r, g, bl, 0.5)
            else band:SetColorTexture(1, 0.82, 0.2, 0.55) end
            local fs = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            fs:SetPoint("CENTER", box, "CENTER")
            fs:SetText("1.8")
            if kind == "nightfall" then
                local icon = box:CreateTexture(nil, "OVERLAY", nil, 2)
                icon:SetSize(14, 14)
                icon:SetPoint("BOTTOM", box, "TOP", 0, 1)
                icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                local tex = "Interface\\Icons\\Spell_Shadow_Twilight"
                if C_Spell and C_Spell.GetSpellTexture then
                    local ok, value = pcall(C_Spell.GetSpellTexture, 17941)
                    if ok and value and not (issecretvalue and issecretvalue(value)) then tex = value end
                end
                icon:SetTexture(tex)
            end
        elseif kind == "count" then
            back:SetColorTexture(0, 0, 0, 0)
            local fs = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            fs:SetPoint("CENTER", box, "CENTER")
            fs:SetText("3/7 |cffff6b3d-1|r")
        end
        return box
    end
    for index, entry in ipairs(LEGEND) do
        local y = -(index - 1) * ROW - 8
        local sample = Sample(legend, entry[1])
        sample:SetPoint("TOPLEFT", legend, "TOPLEFT", 14, y - 14)
        local title = legend:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        title:SetPoint("TOPLEFT", legend, "TOPLEFT", 84, y)
        title:SetText(entry[2])
        local text = legend:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        text:SetPoint("TOPLEFT", legend, "TOPLEFT", 84, y - 14)
        text:SetPoint("RIGHT", legend, "RIGHT", -10, 0)
        text:SetJustifyH("LEFT")
        text:SetJustifyV("TOP")
        text:SetHeight(ROW - 18)
        text:SetText(entry[3])
        UI.IndexSetting(wrackPanel, legend, entry[2], entry[3], "Wrack guide")
    end
    b:EndCard()
    -- How to play with the marks: the short version of docs/WRACK.md.
    b:Card("How to use it", "What to do with what the marks show. docs/WRACK.md has the long version, with a full Wrack cycle.")
    local STEP = 68
    local steps = b:Custom(#HOWTO * STEP)
    for index, entry in ipairs(HOWTO) do
        local y = -(index - 1) * STEP - 8
        local number = steps:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        number:SetPoint("TOPLEFT", steps, "TOPLEFT", 22, y - 4)
        number:SetText(tostring(index))
        local title = steps:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        title:SetPoint("TOPLEFT", steps, "TOPLEFT", 84, y)
        title:SetText(entry[1])
        local text = steps:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        text:SetPoint("TOPLEFT", steps, "TOPLEFT", 84, y - 14)
        text:SetPoint("RIGHT", steps, "RIGHT", -10, 0)
        text:SetJustifyH("LEFT")
        text:SetJustifyV("TOP")
        text:SetHeight(STEP - 18)
        text:SetText(entry[2])
        UI.IndexSetting(wrackPanel, steps, entry[1], entry[2], "Wrack guide")
    end
    b:EndCard()
    -- One Test button: Wrack on whichever bar it shows on.
    b:Buttons({ { text = "Test Wrack", width = 120,
        tooltip = "Runs a sample Wrack, with a pushback hit 3.5 sec in, on the bar Wrack shows on: the Wrack channel bar (over and over; click again to stop, combat stops it too; also /grimwrack) or the cast bar (once; also /grimticks).",
        onClick = function()
            if OnTimeline() then
                if WarlockHudWrackTimeline then WarlockHudWrackTimeline.ToggleTesting() end
            elseif WarlockHudCastTicks then
                WarlockHudCastTicks.Test()
            end
        end } })

    -- The Wrack channel bar (Wrack/Warlock_Hud_WrackTimeline.lua).
    -- What it marks is set in the Wrack guide section above; this is its look.
    b:Section("Wrack channel bar", "A bar just for Wrack, shown while you channel it: the channel left to right, each bonus tick with its DoT's icon, the windows to spend a global cooldown in, and what comes just after Wrack ends.")
    b:Under(OnTimeline):Note("Bonus ticks show as a mark in the DoT's colour (with its icon above, if Bonus tick icons is on); landed ones dim. The window you are in brightens and counts down. Past the white end line, dimmed, are the ticks due just after Wrack ends: recast straight away to keep them. Ember shading is time pushback took off. The numbers: bonus ticks landed / due, then -lost to pushback and +due after the end.", 2)
    local wt = b:Under(OnTimeline)
    -- In the cast bar's place while Grimoire's cast bar is on: same spot and size.
    local function Stacked()
        return WarlockHudCastBar and WarlockHudCastBar.Enabled and WarlockHudCastBar.Enabled() and true or false
    end
    b:Under(function() return OnTimeline() and Stacked() end):Note("While you channel Wrack, the Wrack channel bar takes the cast bar's place: same spot, width and height, with Wrack's icon where the spell icon goes. The cast bar comes back when you stop. To move or size it, move or size the cast bar (Cast Bar page).", 2)
    local free = b:Under(function() return OnTimeline() and not Stacked() end)
    b:Under(function() return not OnTimeline() end):Note("Off: Wrack shows on the cast bar instead. Set Wrack shows on, above, to the Wrack channel bar to use it.", 2)
    wt:Row(
        { type = "toggle", text = "Wrack's own ticks", key = "wtTicks", default = true, onChange = TimelineSaved,
          tooltip = "Faint lines at Wrack's six ticks." },
        { type = "toggle", text = "Pushback", key = "wtPushback", default = true, onChange = TimelineSaved,
          tooltip = "Ember shading over the time a hit took off the channel." })
    wt:Row(
        { type = "dropdown", text = "Fill shows", onChange = TimelineSaved,
          values = { { key = "left", label = "Time left (drains)" }, { key = "gone", label = "Time gone (fills)" } },
          get = function() return Profile().wtFill == "gone" and "gone" or "left" end,
          set = function(value) Profile().wtFill = value end,
          tooltip = "Time left: the bright fill runs from the playhead to Wrack's end and shrinks as you channel, so its length is how long Wrack has to go. Time gone: the fill grows from the start." },
        { type = "toggle", text = "Time left strip", key = "wtLeftStrip", default = true, onChange = TimelineSaved,
          tooltip = "A bright white strip along the bar's bottom edge, from now to Wrack's end: the time you have left, plain on any fill." })
    wt:Row(
        { type = "dropdown", text = "Countdown on", onChange = TimelineSaved,
          hidden = function() return Profile().wtCountdown == false end,
          values = { { key = "end", label = "Outside the bar's end" }, { key = "bar", label = "Middle of the bar" }, { key = "icon", label = "Wrack's icon" } },
          get = function() local v = Profile().wtCountdownAt return (v == "icon" or v == "bar") and v or "end" end,
          set = function(value) Profile().wtCountdownAt = value end,
          tooltip = "Where the big seconds-left number sits." },
        { type = "slider", text = "Countdown size", key = "wtCountdownSize", default = 22, min = 10, max = 40, onChange = TimelineSaved,
          hidden = function() return Profile().wtCountdown == false end })
    wt:Row(
        { type = "toggle", text = "DoT running out", key = "wtExpiring", default = true, onChange = TimelineSaved,
          tooltip = "A DoT that runs out before Wrack ends gets a red line where it drops, and its icon over the last gap to recast it in, outlined red (at the playhead when no gap is left: recast now). Never let a DoT drop to finish the channel." },
        { type = "spacer" })
    wt:Row(
        { type = "toggle", text = "Countdown", key = "wtCountdown", default = true, onChange = TimelineSaved,
          tooltip = "Seconds left in Wrack, in big type (Countdown on and Countdown size, above). Turns red in the last global cooldown." },
        { type = "toggle", text = "Nightfall sound", key = "wtNightfallSound", default = false, onChange = TimelineSaved,
          hidden = function() return Profile().wrackGaps == false or Profile().wrackNightfall == false end,
          tooltip = "A sound as a gold Nightfall window opens: cast the instant Shadow Bolt now." })
    wt:Row(
        { type = "toggle", text = "Bonus tick icons", key = "wtTickIcons", default = false, onChange = TimelineSaved,
          tooltip = "Each bonus tick's DoT icon over its mark, with Agony's stage and a ! for a close call. Off, the mark's colour tells the DoTs apart and the bar stays clear; the Nightfall Shadow Bolt and DoT-running-out icons show either way." },
        { type = "spacer" })
    wt:Row(
        { type = "dropdown", text = "Icons", onChange = TimelineSaved,
          values = { { key = "above", label = "Above the bar" }, { key = "below", label = "Below the bar" }, { key = "none", label = "None" } },
          get = function() local v = Profile().wtIcons return (v == "below" or v == "none") and v or "above" end,
          set = function(value) Profile().wtIcons = value end,
          tooltip = "Where the icons sit: the Nightfall Shadow Bolt, a DoT running out, and bonus tick icons if on. Icons close together sit side by side. None: no icons at all." },
        { type = "toggle", text = "Right to left", key = "wtReverse", default = false, onChange = TimelineSaved,
          tooltip = "Run the Wrack channel bar from right to left." })
    free:Row(
        { type = "toggle", text = "Match the cast bar's width", key = "wtMatchCastBar", default = true, onChange = TimelineSaved,
          tooltip = "The Wrack channel bar, with Wrack's icon, is as wide as the cast bar setting (Cast Bar page, Width). Turn off to set its own width." },
        { type = "slider", text = "Width", key = "wtWidth", default = 300, min = 160, max = 600, onChange = TimelineSaved,
          hidden = function() return Profile().wtMatchCastBar ~= false end })
    free:Row(
        { type = "slider", text = "Bar height", key = "wtHeight", default = 16, min = 8, max = 32, onChange = TimelineSaved },
        { type = "spacer" })
    wt:Row(
        { type = "toggle", text = "Border", key = "wtBorder", default = true, onChange = TimelineSaved,
          tooltip = "A thin dark edge round the bar." },
        { type = "spacer" })
    wt:Row(
        { type = "slider", text = "Icon size", key = "wtIconSize", default = 18, min = 10, max = 32, onChange = TimelineSaved,
          hidden = function() return Profile().wtIcons == "none" end },
        { type = "slider", text = "Lookahead (sec)", key = "wtLookahead", default = 1.5, min = 0, max = 3, step = 0.5,
          onChange = TimelineSaved,
          tooltip = "How far past Wrack's end the Wrack channel bar runs, to show the bonus ticks due just after it." })
    wt:Buttons({
        { text = "Move everything", width = 140, tooltip = "Move mode: drag the Wrack channel bar (and the rest of the HUD). Also /grim move.",
          onClick = function() if WarlockHudPlace then WarlockHudPlace.SetActive(true) end end },
        { text = "Reset position", width = 130, onClick = function()
            if not InCombatLockdown() and WarlockHudWrackTimeline then WarlockHudWrackTimeline.ResetPosition() end
        end },
    })

    b:Buttons({
        UI.ResetButton("Wrack", function()
            local p = Profile()
            for _, key in ipairs({ "wrackWhere", "wrackBonus", "wrackGaps", "wrackNightfall", "wrackCount",
                    "wrackAgonyStages", "wrackTimeline", "cbGapColor", "cbGapAuto", "wtTicks", "wtNightfallSound",
                    "wtPushback", "wtCountdown", "wtExpiring", "wtTickIcons", "wtCountdownAt", "wtCountdownSize", "wtLeftStrip", "wtFill", "wtReverse", "wtIcons", "wtBorder", "wtMatchCastBar", "wtWidth",
                    "wtHeight", "wtIconSize", "wtLookahead" }) do
                p[key] = nil
            end
            Restyle()
            Timeline()
        end),
    })
    b = castBuilder
    b:Buttons({
        UI.ResetButton("Cast Bar", function()
            local p = Profile()
            for key in pairs(p) do
                if type(key) == "string" and key:sub(1, 2) == "cb" and key ~= "cbX" and key ~= "cbY" then
                    p[key] = nil
                end
            end
            for _, key in ipairs({ "castTicks", "castTicksGold" }) do p[key] = nil end
            Restyle()
            if WarlockHudWrackTimeline then WarlockHudWrackTimeline.Refresh() end
            MarkChanged(false)
        end),
    })

    -- Preview: the bar as styled, 2.4 sec into a sample Wrack with every mark.
    if WarlockHudSettingsWindow and WarlockHudSettingsWindow.SetPreview and CB then
        local function Spec(plain) return {
            height = plain and 96 or 190,
            build = function(frame)
                frame.sample = CB.NewBar(frame)
                frame.off = frame:CreateFontString(nil, "OVERLAY", "GameFontDisable")
                frame.off:SetPoint("CENTER", frame, "CENTER", 0, -6)
                frame.off:SetText("Grimoire's cast bar is off: the tick marks show on EllesmereUI's or the game's cast bar.")
                -- The Wrack page: two live Wrack channel bars running the
                -- sample, a clean run on top and one with a pushback hit.
                if not plain and WarlockHudWrackTimeline and WarlockHudWrackTimeline.NewPreview then
                    frame.channels = {}
                    for i, label in ipairs({ "No interruptions", "Pushback hit 3.5 sec in" }) do
                        local v = WarlockHudWrackTimeline.NewPreview(frame)
                        v.clean = i == 1
                        v.label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                        v.label:SetText(label)
                        frame.channels[i] = v
                    end
                end
            end,
            update = function(frame)
                local p = Profile()
                local on = p and p.cbEnabled ~= false
                if frame.channels then
                    local channel = OnTimeline()
                    for _, v in ipairs(frame.channels) do
                        v.holder:SetShown(channel)
                        v.label:SetShown(channel)
                    end
                    if channel then
                        -- Centred, with room on the left for Wrack's icon;
                        -- each with its name under its left end.
                        local h = WarlockHudWrackTimeline.Height()
                        local x = math.floor((h + 7) / 2)
                        local y = 18
                        for i = #frame.channels, 1, -1 do
                            local v = frame.channels[i]
                            v.start = nil
                            WarlockHudWrackTimeline.DrawPreview(v)
                            v.holder:ClearAllPoints()
                            v.holder:SetPoint("BOTTOM", frame, "BOTTOM", x, y)
                            v.label:ClearAllPoints()
                            v.label:SetPoint("TOPLEFT", v.holder, "BOTTOMLEFT", -(h + 7), -2)
                            y = y + v.holder:GetHeight() + 18
                        end
                        frame.sample:Hide()
                        frame.off:Hide()
                        return
                    end
                end
                frame.off:SetShown(not on)
                frame.sample:SetShown(on and true or false)
                if not on then return end
                CB.PreviewPaint(frame.sample, p)
                frame.sample:ClearAllPoints()
                frame.sample:SetPoint("CENTER", frame, "CENTER", -20, -10)
                if WarlockHudCastTicks and WarlockHudCastTicks.DrawSample then
                    WarlockHudCastTicks.DrawSample(frame.sample.bar, frame.sample.barW, frame.sample.barH, plain)
                end
            end,
        } end
        WarlockHudSettingsWindow.SetPreview("castbar", Spec(true))
        WarlockHudSettingsWindow.SetPreview("wrack", Spec())
    end
    return panel
end
