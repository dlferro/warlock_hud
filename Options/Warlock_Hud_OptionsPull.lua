-- Pull & Burst page: the opener guide, the burst cue and its macro, the
-- Wrack cut-early cue and the before-the-pull consume check.
WarlockHudOptionsPull = {}

local TARGETS = {
    { key = "boss", label = "Bosses" },
    { key = "elite", label = "Bosses and elites" },
    { key = "any", label = "Any enemy" },
}

local SCOPES = {
    { key = "always", label = "Everywhere" },
    { key = "group", label = "Party and raid" },
    { key = "raid", label = "Raid only" },
}

-- A "Use in" dropdown: where a cue works (always, any group, raids).
function WarlockHudOptionsPull.ScopeRow(Profile, key, default, hidden)
    return { type = "dropdown", text = "Use in", menuWidth = 150, rebuild = false, hidden = hidden,
        values = SCOPES,
        tooltip = "Where this works. Raid only: not solo or in a party. The Test button works anywhere.",
        get = function() return Profile()[key] or default end,
        set = function(value) Profile()[key] = value end }
end

function WarlockHudOptionsPull.Build(context)
    local Panel, Profile = context.Panel, context.Profile
    local UI = WarlockHudUI
    local panel = Panel("Grimoire - Pull & Burst")
    local b = UI.Builder(panel, -50)
    b:Note("Cues for the start of a fight, from what Grimoire Logs found in your kills: the opener, stacking your cooldowns, letting Wrack finish, and having your consumes up. Drag the opener and burst frame with Move everything (/grim move); the Wrack cue shows in the expiry warning stack.")

    local function Off(key) return function() return Profile()[key] == false end end
    local function Guide() return WarlockHudPullGuide end

    -- Opener
    b:Section("Opener guide", "With a boss targeted before the pull: a row of icons for the opener (pre-cast Shadow Bolt, Corruption, your other DoTs, Burst, then Wrack). The next step glows; each lights off as you cast it; one you skip goes dim red. Gone once the opener is done or 25 s in. Your DoTs come from your talent tree's Target DoTs.",
        { { text = "Test", width = 70, onClick = function() if Guide() then Guide().Test() end end },
          { text = "Reset position", width = 120, onClick = function() if Guide() then Guide().ResetPosition() end end } })
    b:Row({ type = "toggle", text = "Show the opener", key = "pullOpener", default = true, rebuild = false },
        { type = "dropdown", text = "Show for", menuWidth = 160, rebuild = false, hidden = Off("pullOpener"),
            values = { TARGETS[1], TARGETS[2] },
            get = function() return Profile().pullOpenerTargets or "boss" end,
            set = function(value) Profile().pullOpenerTargets = value end })
    b:Under(function() return Profile().pullOpener ~= false end):Row(
        WarlockHudOptionsPull.ScopeRow(Profile, "pullOpenerScope", "raid"),
        { type = "toggle", text = "Also on a ready check", key = "pullOpenerOnReady", default = true, rebuild = false,
            tooltip = "A ready check brings the opener up for a minute, with or without a boss targeted (it still waits for your Use in setting)." })
    b:Row({ type = "slider", text = "Icon size", key = "pullGuideSize", default = 32, min = 20, max = 56, step = 2,
            rebuild = false }, { type = "spacer" })

    -- Burst
    b:Section("Burst cue", "Your burst cooldowns: racial (Blood Fury or Berserking), on-use trinkets and a potion. \"Burst now\" shows their icons at the pull (after your DoTs, or 6 s in) and again whenever all of them are ready together. Each icon goes as you use it. Ignored, it stays away until you use one.")
    b:Row({ type = "toggle", text = "Show the burst cue", key = "burstCue", default = true, rebuild = false },
        { type = "dropdown", text = "Show for", menuWidth = 160, rebuild = false, hidden = Off("burstCue"),
            values = TARGETS,
            get = function() return Profile().burstTargets or "elite" end,
            set = function(value) Profile().burstTargets = value end })
    b:Under(function() return Profile().burstCue ~= false end):Row(
        WarlockHudOptionsPull.ScopeRow(Profile, "burstScope", "raid"), { type = "spacer" })
    b:Under(function() return Profile().burstCue ~= false end):Row(
        { type = "toggle", text = "Include on-use trinkets", key = "burstTrinkets", default = true, rebuild = false },
        { type = "toggle", text = "Include a potion", key = "burstPotion", default = true, rebuild = false,
            tooltip = "Your best mana potion in your bags (or another non-healing potion)." })
    b:Status(function()
        local guide = Guide()
        if not guide then return "" end
        local names = {}
        for _, piece in ipairs(guide.Pieces(true)) do names[#names + 1] = piece.name end
        if #names == 0 then return "Found: none (no racial, on-use trinket or potion)." end
        return "Found: |cffd9b8ff" .. table.concat(names, ", ") .. "|r"
    end, 2)

    -- Macro
    b:Section("Burst macro", "One button for every burst cooldown. /use 13 and /use 14 press whatever trinket is in each trinket slot, so the macro keeps working when you swap trinkets; a trinket with no use effect is skipped by the game. Racials and trinkets are off the global cooldown, so a spell can go last.")
    local macroState = {}
    local function Finisher()
        local value = Profile().burstMacroFinisher
        if value == nil then value = "Wrack" end
        return value
    end
    b:Row({ type = "dropdown", text = "Then cast", menuWidth = 140, rebuild = false,
            values = { { key = "Wrack", label = "Wrack" }, { key = "Shadow Bolt", label = "Shadow Bolt" },
                { key = "none", label = "Nothing" } },
            get = function() return Finisher() end,
            set = function(value) Profile().burstMacroFinisher = value; macroState.refresh() end },
        { type = "toggle", text = "Add the potion", key = "burstMacroPotion", default = false, rebuild = false,
            onChange = function() macroState.refresh() end,
            tooltip = "Adds /use <your best potion>. Off by default: a mana potion at full mana is wasted, and potions share one cooldown." })
    local box = b:Custom(118)
    local back = box:CreateTexture(nil, "BACKGROUND")
    back:SetPoint("TOPLEFT", box, "TOPLEFT", 0, 0)
    back:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -16, 0)
    back:SetColorTexture(0, 0, 0, 0.45)
    local edit = CreateFrame("EditBox", nil, box)
    edit:SetMultiLine(true)
    edit:SetAutoFocus(false)
    edit:SetFontObject(ChatFontNormal or GameFontHighlight)
    edit:SetPoint("TOPLEFT", box, "TOPLEFT", 8, -6)
    edit:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -24, 6)
    edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    edit:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    local count = box:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    count:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -22, 4)
    edit:SetScript("OnTextChanged", function(self) count:SetText(#(self:GetText() or "") .. "/255") end)
    local result = b:Note(" ")
    function macroState.refresh()
        local guide = Guide()
        if not guide then return end
        local finisher = Finisher()
        local text, trinkets = guide.MacroText(finisher ~= "none" and finisher or nil,
            Profile().burstMacroPotion == true)
        edit:SetText(text)
        edit:SetCursorPosition(0)
        result:SetText(trinkets == 0 and "No on-use trinket equipped right now: add /use 13 or /use 14 once you wear one."
            or "Click the text and press Ctrl+C to copy it, or make it as a macro below. You can edit it first.")
    end
    box:HookScript("OnShow", function() macroState.refresh() end)
    b:Buttons({
        { text = "Make GrimBurst macro", width = 170, onClick = function()
            local guide = Guide()
            if guide then result:SetText(guide.SaveMacro(edit:GetText() or "")) end
        end, tooltip = "Saves the text above as a character macro named GrimBurst (or updates it). Then drag it from /macro to your action bar." },
        { text = "Refresh", width = 90, onClick = function() macroState.refresh() end,
          tooltip = "Rebuild the text from your current trinkets and bags." },
    })
    b:Note("Examples:\n|cffd9b8ff#showtooltip\n/cast Blood Fury\n/use 13\n/use 14\n/cast Wrack|r   all burst, then Wrack (use it after your DoTs)\n|cffd9b8ff#showtooltip 13\n/use 13\n/cast Shadow Bolt|r   just the top trinket, on a filler\n|cffd9b8ff/use [mod:shift] 14; 13|r   top trinket, bottom with Shift held", 6)

    -- Wrack
    b:Section("Wrack cut early", "A red \"Wrack cut early\" cue when you stop Wrack with time left and no reason: you weren't moving, didn't recast a DoT that was running out, weren't in one of Wrack's free windows, didn't fire an instant Shadow Bolt and your target is still alive. Most of Wrack's damage is its bonus ticks, so letting it run pays.",
        { { text = "Test", width = 70, onClick = function()
            if WarlockHudWrackCut then WarlockHudWrackCut.Cue(2.4) end
        end } })
    b:Row({ type = "toggle", text = "Show the Wrack cue", key = "pullWrackCut", default = true, rebuild = false },
        { type = "slider", text = "When at least this many seconds were left", key = "pullWrackCutSeconds",
            default = 1, min = 0.5, max = 4, step = 0.5, rebuild = false, hidden = Off("pullWrackCut") })
    b:Under(function() return Profile().pullWrackCut ~= false end):Row(
        WarlockHudOptionsPull.ScopeRow(Profile, "pullWrackCutScope", "raid"), { type = "spacer" })

    -- Pre-pull consumes
    b:Section("Before the pull", "A small list of the consumes you'd be missing: the ones you track on Buffs & Consumes that aren't on you (flask, Shadow Power, Greater Arcane, Well Fed, weapon oil or stone), ones about to run out, and no potion in your bags. Click a row to use it. Closes on its own after 20 s or as the fight starts, and doesn't open when nothing is missing.",
        { { text = "Test", width = 70, onClick = function()
            if WarlockHudPrePull then WarlockHudPrePull.Test() end
        end }, { text = "Reset position", width = 120, onClick = function()
            if WarlockHudPrePull then WarlockHudPrePull.ResetPosition() end
        end } })
    b:Row({ type = "toggle", text = "Check before the pull", key = "prePull", default = true, rebuild = false },
        { type = "toggle", text = "Warn with no potion in bags", key = "prePullPotion", default = true,
            rebuild = false, hidden = Off("prePull") })
    b:Under(function() return Profile().prePull ~= false end):Row(
        WarlockHudOptionsPull.ScopeRow(Profile, "prePullScope", "raid"), { type = "spacer" })
    b:Under(function() return Profile().prePull ~= false end):Row(
        { type = "toggle", text = "On a ready check", key = "prePullOnReady", default = true, rebuild = false },
        { type = "toggle", text = "When I target a boss", key = "prePullOnBoss", default = true, rebuild = false,
            tooltip = "Out of combat, once per boss every 5 minutes." })
    b:Space(4)
    b:Buttons({ UI.ResetButton("Pull & Burst", function()
        local p = Profile()
        for _, key in ipairs({ "pullOpener", "burstCue", "burstTrinkets", "burstPotion", "pullWrackCut",
            "prePull", "prePullPotion", "prePullOnReady", "prePullOnBoss" }) do p[key] = true end
        p.burstMacroPotion = false
        p.pullOpenerTargets, p.burstTargets, p.burstMacroFinisher = "boss", "elite", nil
        p.pullGuideSize, p.pullWrackCutSeconds = 32, 1
        p.pullOpenerOnReady = true
        p.pullOpenerScope, p.burstScope, p.pullWrackCutScope, p.prePullScope = "raid", "raid", "raid", "raid"
        macroState.refresh()
    end) })
    return panel
end
