-- Target DoTs settings page: tracked effects, icon order and Bane pick. Built by Options/Warlock_Hud_Options.lua after its shared controls exist.
WarlockHudOptionsTrackedAuras = {}

function WarlockHudOptionsTrackedAuras.Build(context)
    local api = context.api
    local Panel, Text, Check = context.Panel, context.Text, context.Check
    local Button, ResetPageButton = context.Button, context.ResetPageButton
    local Profile, MarkChanged = context.Profile, context.MarkChanged
    local refreshers = context.refreshers
    local LinkedTargetUtilityRows = context.LinkedTargetUtilityRows

    local spells = Panel("Warlock HUD - Target DoTs")
    local specAuras = WarlockHudSpecAuras
    Check(spells, 20, -44, "Start from my talent spec's defaults",
        function() return specAuras.IsAuto(Profile()) end,
        function(value) Profile().autoTrackedAuras = value end,
        "On (default): your spec (the talent tree with the most points) picks which "
            .. "DoTs, Banes, and Drains its rotation uses, here and in Multi-Target DoTs. "
            .. "Check or uncheck any of them to add or remove it; changes are saved for "
            .. "that spec only. Curses, Fear, and Banish always follow your own checkboxes. "
            .. "Turn this off to ignore spec defaults and use one manual list.",
        nil, 22, 5)
    local specStatus = Text(spells, "", 20, -71, "GameFontHighlightSmall")
    -- Override for the detected spec: pick a tree's DoT defaults by hand.
    Text(spells, "DoTs for", 400, -49, "GameFontHighlight")
    local specMenu = CreateFrame("Frame", nil, spells, "UIDropDownMenuTemplate")
    specMenu:SetPoint("TOPLEFT", spells, "TOPLEFT", 450, -40)
    UIDropDownMenu_SetWidth(specMenu, 150)
    local function SpecChoiceLabel(value)
        return value and specAuras.Labels[value] or "My talents (auto)"
    end
    UIDropDownMenu_Initialize(specMenu, function(_, level)
        if (level or 1) ~= 1 then return end
        -- Blizzard runs this once while the page is built, before the
        -- profile exists; a nil profile there must not stop the settings file.
        local profile = Profile()
        local options = { false }
        for _, tree in ipairs(specAuras.Trees) do options[#options + 1] = tree end
        for _, option in ipairs(options) do
            local value = option or nil
            local info = UIDropDownMenu_CreateInfo()
            info.text = SpecChoiceLabel(value)
            info.checked = profile ~= nil and profile.dotSpec == value
            info.func = function()
                Profile().dotSpec = value
                MarkChanged()
            end
            UIDropDownMenu_AddButton(info, level)
        end
    end)
    specMenu:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("DoTs for")
        GameTooltip:AddLine("My talents (auto) uses the tree with the most talent points. "
            .. "Pick a tree to use its DoT defaults whatever your talents say, for "
            .. "example a Demonology/Destruction hybrid that plays like Destruction.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    specMenu:SetScript("OnLeave", function() GameTooltip:Hide() end)
    refreshers[#refreshers + 1] = function()
        UIDropDownMenu_SetText(specMenu, SpecChoiceLabel(Profile().dotSpec))
        if specAuras.IsAuto(Profile()) then
            UIDropDownMenu_EnableDropDown(specMenu)
        else
            UIDropDownMenu_DisableDropDown(specMenu)
        end
    end
    local function GovernedBySpec(spell)
        return specAuras.PresetValue(Profile(), spell.name) ~= nil
    end
    refreshers[#refreshers + 1] = function()
        specAuras.Invalidate()
        local spec, points = specAuras.Spec()
        local split = points and (points.affliction .. "/" .. points.demonology
            .. "/" .. points.destruction) or "?"
        if not specAuras.IsAuto(Profile()) then
            specStatus:SetText("Manual: check effects to track. Banes, Curses, and "
                .. "Drains share one HUD slot.")
        elseif specAuras.IsForced(Profile()) then
            specStatus:SetText("Using " .. specAuras.Labels[Profile().dotSpec]
                .. " defaults (talents " .. split .. "). Your changes stay with that spec.")
        elseif spec then
            specStatus:SetText("Spec: " .. specAuras.Labels[spec] .. " (" .. split
                .. "). Boxes start from its defaults; your changes stay with this spec.")
        else
            specStatus:SetText("Spec not detected (" .. split .. "); using your "
                .. "manual choices until one tree leads.")
        end
    end
    local spellGroups = {
        { title = "Core Effects", x = 20, y = -90,
            contains = function(spell)
                return spell.slot == 1 or spell.slot == 5 or spell.slot == 6 or spell.slot == 7
            end },
        { title = "Banes", x = 20, y = -265, spacing = 28,
            contains = function(spell) return spell.slot == 2 end },
        { title = "Drains", x = 20, y = -395, spacing = 28,
            contains = function(spell) return spell.slot == 4 end },
        { title = "Curses", x = 285, y = -255, spacing = 28,
            contains = function(spell) return spell.slot == 3 and spell.group ~= 2 end },
        { title = "Control", x = 285, y = -455,
            contains = function(spell) return spell.group == 2 end },
    }
    Text(spells, "Default shared-slot icons", 285, -90, "GameFontNormal")
    local defaultsBox = CreateFrame("Frame", nil, spells)
    defaultsBox:SetSize(360, 126)
    defaultsBox:SetPoint("TOPLEFT", spells, "TOPLEFT", 275, -111)
    local defaultsBack = defaultsBox:CreateTexture(nil, "BACKGROUND")
    defaultsBack:SetAllPoints(defaultsBox)
    defaultsBack:SetColorTexture(0.025, 0.035, 0.05, 0.5)
    local defaultsBorder = CreateFrame("Frame", nil, defaultsBox)
    defaultsBorder:SetAllPoints(defaultsBox)
    for _, edgeInfo in ipairs({
        { "TOP", defaultsBox:GetWidth(), 1 }, { "BOTTOM", defaultsBox:GetWidth(), 1 },
        { "LEFT", 1, defaultsBox:GetHeight() }, { "RIGHT", 1, defaultsBox:GetHeight() },
    }) do
        local edge = defaultsBorder:CreateTexture(nil, "BORDER")
        edge:SetSize(edgeInfo[2], edgeInfo[3])
        edge:SetPoint(edgeInfo[1], defaultsBorder, edgeInfo[1])
        edge:SetColorTexture(0.7, 0.54, 0.2, 0.75)
    end
    local function DefaultMenu(key, label, y)
        Text(defaultsBox, label, 12, y, "GameFontHighlight")
        local menu = CreateFrame("Frame", nil, defaultsBox, "UIDropDownMenuTemplate")
        menu:SetPoint("TOPLEFT", defaultsBox, "TOPLEFT", 105, y)
        UIDropDownMenu_SetWidth(menu, 155)
        UIDropDownMenu_Initialize(menu, function(_, level)
            if (level or 1) ~= 1 then return end
            local profile = Profile()
            local selected = profile and profile.defaultDotIcons
                and profile.defaultDotIcons[key]
            local options = { { name = "Automatic" } }
            for _, spell in ipairs(api.Spells) do
                if spell.slot == api.DotDefaultSlots[key] and spell.group ~= 2 then
                    options[#options + 1] = { name = spell.name, value = spell.name }
                end
            end
            for _, option in ipairs(options) do
                local info = UIDropDownMenu_CreateInfo()
                info.text = option.name
                info.checked = selected == option.value
                info.func = function()
                    Profile().defaultDotIcons[key] = option.value
                    MarkChanged()
                end
                UIDropDownMenu_AddButton(info, level)
            end
        end)
        refreshers[#refreshers + 1] = function()
            local profile = Profile()
            UIDropDownMenu_SetText(menu,
                profile and profile.defaultDotIcons
                    and profile.defaultDotIcons[key] or "Automatic")
        end
    end
    DefaultMenu("bane", "Default Bane", -9)
    DefaultMenu("curse", "Default Curse", -47)
    DefaultMenu("drain", "Default Drain", -85)
    local function SpellHelp(spell)
        if spell.group == 2 then
            return "Fear and Banish appear in Cooldowns when enabled."
        elseif spell.slot == 2 then
            return "Banes share one Target DoTs icon slot. Enable this aura to make it eligible."
        elseif spell.slot == 3 then
            return "Curses share one Target DoTs icon slot. Enable this aura to make it eligible."
        elseif spell.slot == 4 then
            return "Drains share one Target DoTs icon slot. Enable this aura to make it eligible."
        elseif spell.talentEffect then
            return "Tracks Demonic Brand when talented. Blizzard renders its duration; remaining attack counts need in-game verification."
        end
        return "Shows this aura on Target DoTs when active."
    end
    for _, group in ipairs(spellGroups) do
        Text(spells, group.title, group.x, group.y, "GameFontNormal")
        local index = 0
        for _, spell in ipairs(api.Spells) do
            if group.contains(spell) then
                local check = Check(spells, group.x,
                    group.y - 30 - index * (group.spacing or 31), spell.name,
                    function() return specAuras.Tracked(Profile(), spell.name) end,
                    function(value)
                        -- Under a spec this saves a per-spec change from its
                        -- default; otherwise it writes the manual choice.
                        specAuras.SetTracked(Profile(), spell.name, value)
                    end, SpellHelp(spell), nil, 22, 5)
                local help = SpellHelp(spell)
                check:SetScript("OnEnter", function(self)
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:SetText(spell.name)
                    GameTooltip:AddLine(help, 1, 1, 1, true)
                    if GovernedBySpec(spell) then
                        local label = specAuras.Labels[specAuras.ActiveSpec(Profile())] or "Spec"
                        local default = specAuras.PresetValue(Profile(), spell.name)
                        local line = label .. " default: " .. (default and "tracked" or "not tracked") .. "."
                        if specAuras.Override(Profile(), spell.name) ~= nil then
                            line = line .. " You changed it for this spec; Reset Page restores the default."
                        end
                        GameTooltip:AddLine(line, 1, 0.82, 0, true)
                    end
                    GameTooltip:Show()
                end)
                check:SetScript("OnLeave", function() GameTooltip:Hide() end)
                index = index + 1
            end
        end
    end
    Text(spells, "Appearance", 400, -455, "GameFontNormal")
    Check(spells, 400, -485, "Color active DoTs",
        function() return Profile().colorActiveDoTs ~= false end,
        function(value)
            if value then Profile().colorActiveDoTs = nil
            else Profile().colorActiveDoTs = false end
        end,
        "On (default): color when active, grey when missing. This affects the Target DoTs row only.",
        nil, 22, 5)
    Check(spells, 400, -510, "Timer ms",
        function() return Profile().dotTimerMilliseconds ~= false end,
        function(value) Profile().dotTimerMilliseconds = value end,
        "Applies to Target DoTs and Multi-Target DoTs. Saves now; native timers update when combat and aura protection allow a rebuild.",
        nil, 22, 5)
    ResetPageButton(spells, "Target DoTs", function()
        for _, spell in ipairs(api.Spells) do Profile().enabled[spell.name] = nil end
        Profile().autoTrackedAuras = true
        Profile().dotSpec = nil
        specAuras.ClearOverrides(Profile())
        Profile().defaultDotIcons = {}
        Profile().colorActiveDoTs = nil
        Profile().dotTimerMilliseconds = true
        MarkChanged()
    end, 350, -540)
    local test = Button(spells, "Test DoTs", 520, -540, 120, function()
        if not (WarlockHudPreview and WarlockHudPreview.DoTs()) then
            print("|cffff7a7aWarlock HUD:|r The HUD must be built and a Target DoT enabled to preview.")
        end
    end)
    test:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Test DoTs")
        GameTooltip:AddLine("Shows sample DoTs on the Target DoTs row that run out one after another, each pulsing in its refresh window. Nothing real is cast.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    test:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- Icon order: Target DoTs and Cooldowns share one drag area.
    Text(spells, "Icon order", 20, -590, "GameFontNormalLarge")
    Text(spells, "Drag the gold grips to reorder, or between the two rows. Which DoTs show is set above; on Cooldowns, the checkmark shows or hides an icon. Move the rows in Edit Mode.",
        20, -612, "GameFontHighlightSmall"):SetWidth(680)
    local nameplatesY = LinkedTargetUtilityRows(spells, -650)

    -- Bane pick, under the order grids.
    local bane = WarlockHudUI.Builder(spells, nameplatesY - 85)
    bane:Section("Bane pick", "Doom or Agony for the current target.")
    bane:Row({ type = "toggle", text = "Show Bane pick", key = "banePickEnabled", default = true,
            tooltip = "A small Doom or Agony icon on the Bane icon in Target DoTs: which Bane to use on your target. Doom when the target has enough time left, Agony otherwise. It learns how long each kind of enemy takes to die in your group, since Forever hides target health in combat.",
            onChange = function() MarkChanged(false) end },
        { type = "slider", text = "Doom needs (seconds left)", key = "banePickSeconds",
          default = 60, min = 15, max = 180, step = 5,
          tooltip = "Pick Doom only when the target should live at least this long.",
          onChange = function() MarkChanged(false) end })
    bane:Row({ type = "slider", text = "New boss: Doom above health %", key = "banePickBossHealth",
            default = 25, min = 5, max = 90, step = 5,
            tooltip = "For a boss you haven't killed yet in this group size, pick Doom while its health is above this. The game makes the comparison, so it works while health is hidden.",
            onChange = function() MarkChanged(false) end },
        { type = "button", text = "Learned kill times", button = "Forget", width = 90,
          tooltip = "Clear the kill times Bane pick has learned.",
          onClick = function()
              if WarlockHudBanePick then WarlockHudBanePick.ForgetLearned() end
          end })
    return spells
end
