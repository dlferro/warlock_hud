-- Target DoTs settings page: tracked effects, icon order and Bane pick. Built by Options/Warlock_Hud_Options.lua after its shared controls exist.
WarlockHudOptionsTrackedAuras = {}

function WarlockHudOptionsTrackedAuras.Build(context)
    local api = context.api
    local Panel = context.Panel
    local Profile, MarkChanged = context.Profile, context.MarkChanged
    local LinkedTargetUtilityRows = context.LinkedTargetUtilityRows
    local UI = WarlockHudUI

    local spells = Panel("Grimoire - Target DoTs")
    local specAuras = WarlockHudSpecAuras
    local b = UI.Builder(spells, -50)

    local function GovernedBySpec(spell)
        return specAuras.PresetValue(Profile(), spell.name) ~= nil
    end
    -- While your talents or a tree pick an effect, its switch is hidden:
    -- choose Manual to pick effects yourself.
    local function SpecHidden(spell)
        return GovernedBySpec(spell)
    end

    -- Spec ------------------------------------------------------------------
    b:Section("Which DoTs to track")
    local trackValues = { { key = "auto", label = "My talents (auto)" } }
    for _, tree in ipairs(specAuras.Trees) do
        trackValues[#trackValues + 1] = { key = tree, label = specAuras.Labels[tree] .. " defaults" }
    end
    trackValues[#trackValues + 1] = { key = "manual", label = "Manual (my own list)" }
    b:Row({ type = "dropdown", text = "Track", values = trackValues, menuWidth = 180,
            tooltip = "My talents (auto, default): the tree with the most points picks the DoTs, "
                .. "Banes and Drains its rotation uses, here and in Multi-Target DoTs. A tree: use "
                .. "its defaults whatever your talents say, for example a hybrid that plays like "
                .. "Destruction. Manual: one list of your own. Curses, Fear and Banish are never "
                .. "picked for you, so their switches always show.",
            get = function()
                if not specAuras.IsAuto(Profile()) then return "manual" end
                return Profile().dotSpec or "auto"
            end,
            set = function(value)
                local p = Profile()
                p.autoTrackedAuras = value ~= "manual"
                if value ~= "manual" then p.dotSpec = value ~= "auto" and value or nil end
            end },
        { type = "spacer" })
    b:Status(function()
        specAuras.Invalidate()
        local spec, points = specAuras.Spec()
        local split = points and (points.affliction .. "/" .. points.demonology
            .. "/" .. points.destruction) or "?"
        if not specAuras.IsAuto(Profile()) then
            return "Manual: turn on the effects to track. Banes, Curses, and Drains share one HUD slot."
        elseif specAuras.IsForced(Profile()) then
            return "Using " .. specAuras.Labels[Profile().dotSpec]
                .. " defaults (talents " .. split .. "). Its DoTs, Banes and Drains are picked for you; choose Manual to pick them yourself."
        elseif spec then
            return "Spec: " .. specAuras.Labels[spec] .. " (" .. split .. "). Its DoTs, Banes and Drains are picked for you; choose Manual to pick them yourself."
        end
        return "Spec not detected (" .. split .. "); using your manual choices until one tree leads."
    end, 2)

    -- Tracked effects -------------------------------------------------------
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
    local function SpellToggle(spell)
        local texture = C_Spell and C_Spell.GetSpellTexture
            and (C_Spell.GetSpellTexture(spell.ids and spell.ids[1] or spell.name)
                or C_Spell.GetSpellTexture(spell.name))
        return { type = "toggle", text = spell.name, icon = texture,
            hidden = function() return SpecHidden(spell) end,
            get = function() return specAuras.Tracked(Profile(), spell.name) end,
            -- Under a spec this saves a per-spec change from its default;
            -- otherwise it writes the manual choice.
            set = function(value) specAuras.SetTracked(Profile(), spell.name, value) end,
            tooltip = function()
                local text = SpellHelp(spell)
                if GovernedBySpec(spell) then
                    local label = specAuras.Labels[specAuras.ActiveSpec(Profile())] or "Spec"
                    local default = specAuras.PresetValue(Profile(), spell.name)
                    text = text .. "\n|cffffd100" .. label .. " default: "
                        .. (default and "tracked" or "not tracked") .. "."
                    if specAuras.Override(Profile(), spell.name) ~= nil then
                        text = text .. " You changed it for this spec; Reset to default restores it."
                    end
                    text = text .. "|r"
                end
                return text
            end }
    end
    local groups = {
        { title = "Core effects", contains = function(spell)
            return spell.slot == 1 or spell.slot == 5 or spell.slot == 6 or spell.slot == 7
        end },
        { title = "Banes", contains = function(spell) return spell.slot == 2 end, default = "bane" },
        { title = "Curses", contains = function(spell) return spell.slot == 3 and spell.group ~= 2 end,
            default = "curse" },
        { title = "Drains", contains = function(spell) return spell.slot == 4 end, default = "drain" },
        { title = "Control", contains = function(spell) return spell.group == 2 end },
    }
    local function DefaultIcon(key, text)
        return { type = "dropdown", text = text, menuWidth = 150,
            tooltip = "The image the shared slot shows while none of its effects is on your target.",
            values = function()
                local list = { { key = nil, label = "Automatic" } }
                for _, spell in ipairs(api.Spells) do
                    if spell.slot == api.DotDefaultSlots[key] and spell.group ~= 2 then
                        list[#list + 1] = { key = spell.name, label = spell.name }
                    end
                end
                return list
            end,
            -- Moot while none of the slot's effects is tracked (Drains under
            -- every spec's defaults, for example).
            hidden = function() return not specAuras.SlotTracked(Profile(), key) end,
            get = function() return Profile().defaultDotIcons and Profile().defaultDotIcons[key] end,
            set = function(value) Profile().defaultDotIcons[key] = value end }
    end
    for _, group in ipairs(groups) do
        local members, cfgs = {}, {}
        for _, spell in ipairs(api.Spells) do
            if group.contains(spell) then
                members[#members + 1] = spell
                cfgs[#cfgs + 1] = SpellToggle(spell)
            end
        end
        -- The heading goes with its switches when a spec picks them all.
        b:Under(function()
            for _, spell in ipairs(members) do
                if not SpecHidden(spell) then return true end
            end
            return false
        end):Section(group.title)
        for index = 1, #cfgs, 2 do b:Row(cfgs[index], cfgs[index + 1] or { type = "spacer" }) end
    end

    -- Appearance ------------------------------------------------------------
    b:Section("Appearance", nil, {
        { text = "Test DoTs", width = 100, onClick = function()
            if not (WarlockHudPreview and WarlockHudPreview.DoTs()) then
                print("|cffff7a7aGrimoire:|r The HUD must be built and a Target DoT enabled to preview.")
            end
        end, tooltip = "Shows sample DoTs on the Target DoTs row that run out one after another, each pulsing in its refresh window. Nothing real is cast." },
        UI.ResetButton("Target DoTs", function()
            for _, spell in ipairs(api.Spells) do Profile().enabled[spell.name] = nil end
            Profile().autoTrackedAuras = true
            Profile().dotSpec = nil
            specAuras.ClearOverrides(Profile())
            Profile().defaultDotIcons = {}
            Profile().colorActiveDoTs = nil
            Profile().dotTimerMilliseconds = true
            Profile().expiryGlow, Profile().onlyActiveCooldowns = nil, nil
            Profile().cooldownReadyGlow = nil
            -- Icon order and Cooldowns visibility too; sizes stay (HUD Block).
            local defaults = api.NormalizeProfile({})
            for _, orderKey in ipairs({ "mainOrder", "cooldownOrder" }) do
                Profile()[orderKey] = {}
                for index, key in ipairs(defaults[orderKey]) do Profile()[orderKey][index] = key end
            end
            for _, key in ipairs(api.MainKeys) do Profile().enabled[key] = nil end
            for _, key in ipairs(api.CooldownKeys) do Profile().enabled[key] = nil end
            specAuras.ResetOrder(Profile())
            MarkChanged()
        end),
    })
    b:Row({ type = "toggle", text = "Colour active DoTs",
            tooltip = "On (default): colour when active, grey when missing. This affects the Target DoTs row only.",
            get = function() return Profile().colorActiveDoTs ~= false end,
            set = function(value) Profile().colorActiveDoTs = (not value) and false or nil end },
        { type = "toggle", text = "Timer milliseconds",
            tooltip = "Applies to Target DoTs and Multi-Target DoTs. Saves now; native timers update when combat and aura protection allow a rebuild.",
            get = function() return Profile().dotTimerMilliseconds ~= false end,
            set = function(value) Profile().dotTimerMilliseconds = value end })
    b:Row({ type = "toggle", text = "DoT refresh pulse",
            tooltip = "A gold glow pulses on a Target DoT icon during its refresh window: at least 2.5 seconds before it ends, longer if your hasted cast needs it. The game drives it, so it works in combat.",
            get = function() return Profile().expiryGlow ~= false end,
            set = function(value)
                if value then Profile().expiryGlow = nil else Profile().expiryGlow = false end
            end,
            onChange = function()
                if WarlockHudExpiryGlow and WarlockHudExpiryGlow.Refresh then
                    WarlockHudExpiryGlow.Refresh()
                end
                MarkChanged(false)
            end },
        { type = "toggle", text = "Only show cooldowns in use",
            tooltip = "Hides ready Cooldowns icons. Icons reappear while their cooldown is active.",
            get = function() return Profile().onlyActiveCooldowns == true end,
            set = function(value) Profile().onlyActiveCooldowns = value and true or nil end,
            onChange = function()
                if api.RefreshCooldownVisibility then api.RefreshCooldownVisibility() end
                MarkChanged(false)
            end })
    b:Row({ type = "toggle", text = "Cooldown ready glow",
            tooltip = "On (default): a violet glow flashes round a Cooldowns icon when it comes off cooldown. The global cooldown never sets it off.",
            get = function() return Profile().cooldownReadyGlow ~= false end,
            set = function(value)
                if value then Profile().cooldownReadyGlow = nil else Profile().cooldownReadyGlow = false end
            end,
            onChange = function() MarkChanged(false) end })

    -- Icon order: Target DoTs and Cooldowns share one drag area.
    b:Section("Icon order")
    b:Note("Drag the grips to reorder, or between the two rows. Which DoTs show is set above; on Cooldowns, the checkmark shows or hides an icon. Move the rows in Edit Mode.")
    b:Space(6)
    local orderTop = b.y
    local canvas = CreateFrame("Frame", nil, spells)
    local orderBottom = LinkedTargetUtilityRows(canvas, orderTop) - 85
    local holder = b:Custom(orderTop - orderBottom - 6)
    canvas:SetParent(holder)
    canvas:SetPoint("TOPLEFT", holder, "TOPLEFT", -20, -orderTop)
    local pageWidth = spells:GetWidth()
    canvas:SetSize(type(pageWidth) == "number" and pageWidth >= 200 and pageWidth or 720, 1)

    -- Bane pick, under the order grids.
    local bane = b
    bane:Section("Bane pick", "Doom or Agony for the current target.")
    bane:Row({ type = "toggle", text = "Show Bane pick", key = "banePickEnabled", default = true,
            tooltip = "A small Doom or Agony icon on the Bane icon in Target DoTs: which Bane to use on your target. Doom when the target has enough time left, Agony otherwise. It learns how long each kind of enemy takes to die in your group, since Forever hides target health in combat.",
            onChange = function() MarkChanged(false) end },
        { type = "spacer" })
    local adv = WarlockHudOptionsAdvanced(spells, bane, "Advanced")
    local function PickOff() return Profile().banePickEnabled == false end
    adv:Row(DefaultIcon("bane", "Bane idle image"), DefaultIcon("curse", "Curse idle image"))
    adv:Row(DefaultIcon("drain", "Drain idle image"), { type = "spacer" })
    adv:Row({ type = "slider", text = "Doom needs (seconds left)", key = "banePickSeconds",
          default = 60, min = 15, max = 180, step = 5,
          tooltip = "Pick Doom only when the target should live at least this long.", hidden = PickOff,
          onChange = function() MarkChanged(false) end }, { type = "spacer" })
    adv:Row({ type = "slider", text = "New boss: Doom above health %", key = "banePickBossHealth",
            default = 25, min = 5, max = 90, step = 5, hidden = PickOff,
            tooltip = "For a boss you haven't killed yet in this group size, pick Doom while its health is above this. The game makes the comparison, so it works while health is hidden.",
            onChange = function() MarkChanged(false) end },
        { type = "button", text = "Learned kill times", button = "Forget", width = 90,
          tooltip = "Clear the kill times Bane pick has learned.", hidden = PickOff,
          onClick = function()
              if WarlockHudBanePick then WarlockHudBanePick.ForgetLearned() end
          end })
    return spells
end
