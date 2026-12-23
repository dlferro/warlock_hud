local api = WarlockHudAPI
local panels = {}
local refreshers = {}
local dirty = false
local NUMERIC_DEFAULTS = {
    mainSize = 48, cooldownSize = 24, buffSize = 24,
    procSize = 32, consumeSize = 24, shardSize = 32, utilityBarSize = 32,
    mainHeight = 36, manaBarHeight = 9, cooldownHeight = 24,
}

local LABELS = {
    corruption = "Corruption", bane = "Banes", curse = "Curses", drain = "Drains",
    immolate = "Immolate", siphonlife = "Siphon Life", demonicbrand = "Demonic Brand",
    healthstone = "Healthstone", soulstone = "Soulstone", fear = "Fear",
    ubshards = "Soul Shards", ubdemon = "Summon demon", ubbuffs = "Warlock buffs",
    ubstones = "Stones", ubsacrifice = "Demonic Sacrifice", ubsummon = "Ritual of Summoning", ubwindows = "Windows",
    banish = "Banish",
    conflagrate = "Conflagrate",
    deathcoil = "Death Coil", shadowward = "Shadow Ward",
    soulfire = "Soul Fire", feldomination = "Fel Domination",
    amplifycurse = "Amplify Curse", shadowburn = "Shadowburn", howlofterror = "Howl of Terror",
    torment = "Torment",
    suffering = "Suffering",
    phaseshift = "Phase Shift",
    lashofpain = "Lash of Pain",
    soothingkiss = "Soothing Kiss",
    devourmagic = "Devour Magic",
    spelllock = "Spell Lock",
    demon = "Missing demon",
    burningshadow = "Burning Shadow", felstamina = "Fel Stamina",
    touchoffire = "Touch of Fire", felenergy = "Fel Energy",
    soullink = "Soul Link",
    soulshards = "Soul Shards",
    armor = "Armor / Skin", wellfed = "Well Fed",
    flask = "Flask", spelldamage = "Greater Arcane Elixir",
    shadow = "Elixir of Shadow Power", fire = "Fire Damage Elixir", mongoose = "Elixir of the Mongoose",
    wizardoil = "Weapon Stone", weaponoil = "Wizard Oil", manaregen = "Mana Regeneration",
    owl = "Elixir of the Owl", wickedregen = "Elixir of Wicked Regeneration",
    greaterfortitude = "Elixir of Greater Fortitude",
    phalanx = "Elixir of the Phalanx", whale = "Elixir of the Whale",
    racial1 = "Racial ability 1", racial2 = "Racial ability 2",
    fort = "Fortitude", motw = "Mark of the Wild", int = "Intellect",
    spirit = "Spirit", kings = "Kings", salv = "Salvation",
    thorns = "Thorns", breath = "Unending Breath",
    powerinfusion = "Power Infusion", nightfall = "Nightfall",
    decimation = "Decimation", soulharvest = "Soul Harvest",
}
local TILE_LABELS = { motw = "Wild", breath = "Breath",
    shadow = "Shadow", fire = "Fire",
    wizardoil = "Stone", weaponoil = "Oil", manaregen = "Mana", owl = "Owl",
    wickedregen = "Wicked Regen", greaterfortitude = "Greater Fortitude",
    phalanx = "Phalanx", whale = "Whale", mongoose = "Mongoose", spelldamage = "Arcane",
    demonicbrand = "Brand", demon = "Missing demon",
    ubshards = "Shards", ubdemon = "Demon", ubbuffs = "Buffs", ubstones = "Stones",
    ubsacrifice = "Sacrifice", ubsummon = "Summon", ubwindows = "Windows" }

local ICON_HELP = {
    corruption = "Target DoT. Shows its active aura countdown.",
    immolate = "Target DoT. Shows its active aura countdown.",
    bane = "Banes share one Target DoTs icon slot. Its idle image is under Advanced on this page.",
    curse = "Curses share one Target DoTs icon slot. Its idle image is under Advanced on this page.",
    drain = "Drains share one Target DoTs icon slot. Its idle image is under Advanced on this page.",
    siphonlife = "Siphon Life appears when talented and tracks its target DoT.",
    demonicbrand = "Tracks the Demonic Brand target effect when talented. Blizzard renders its duration; remaining attack counts need in-game verification.",
    healthstone = "Hidden until Create Healthstone is learned by default. Enable it early to arrange the icon; shows its item cooldown.",
    soulstone = "Hidden until Create Soulstone is learned by default. Enable it early to arrange the icon; shows its item cooldown.",
    soulshards = "Hidden until Drain Soul is learned by default. Enable it early to arrange the icon.",
    fear = "Shows Fear on the current target when available.",
    banish = "Shows Banish on the current target when available.",
    conflagrate = "Shows Conflagrate and its cooldown when learned. The icon pulses when your Immolate is active on the current target.",
    deathcoil = "Shows Death Coil and its cooldown when learned.",
    shadowward = "Shows Shadow Ward and its cooldown when learned.",
    soulfire = "Shows Soul Fire and its cooldown when learned.",
    feldomination = "Shows Fel Domination and its cooldown when talented.",
    amplifycurse = "Shows Amplify Curse and its cooldown when talented.",
    shadowburn = "Shows Shadowburn and its cooldown when talented.",
    howlofterror = "Shows Howl of Terror and its cooldown when learned.",
    torment = "Shows the active pet's Torment ability and its cooldown when known (Voidwalker).",
    suffering = "Shows the active Voidwalker's Suffering ability and its cooldown when known.",
    phaseshift = "Shows the active Imp's Phase Shift ability and its cooldown when known.",
    lashofpain = "Shows the active Succubus or Incubus's Lash of Pain ability and its cooldown when known.",
    soothingkiss = "Shows the active Succubus or Incubus's Soothing Kiss ability and its cooldown when known.",
    devourmagic = "Shows the active Felhunter's Devour Magic ability and its cooldown when known.",
    spelllock = "Shows the active Felhunter's Spell Lock ability and its cooldown when known.",
    demon = "Reminds you to summon or sacrifice a demon, following your Demon plan for your talent tree and group (Buffs & Consumes page). One click fixes it.",
    burningshadow = "Imp Demonic Sacrifice: increases Shadow damage. Tracks its native aura duration.",
    felstamina = "Voidwalker Demonic Sacrifice: restores health over time. Tracks its native aura duration.",
    touchoffire = "Succubus or Incubus Demonic Sacrifice: increases Fire damage. Tracks its native aura duration.",
    felenergy = "Felhunter Demonic Sacrifice: restores mana over time. Tracks its native aura duration.",
    soullink = "Remind you when Soul Link is known, a demon is summoned, and the buff is confirmed missing.",
    racial1 = "Shows an available racial ability and its cooldown.",
    racial2 = "Shows a second racial ability when available.",
    armor = "Demon Armor or Demon Skin. Breathes a violet glow when missing.",
    wellfed = "Well Fed. Breathes a violet glow when missing.",
    flask = "Flask of Supreme Power effect. Native aura countdown.",
    spelldamage = "Greater Arcane Elixir (Lesser and regular Arcane Elixir count too). Native aura countdown.",
    mongoose = "Elixir of the Mongoose (agility and crit). Native aura countdown.",
    shadow = "Elixir of Shadow Power. Native aura countdown.",
    fire = "Fire Power or Greater Firepower elixir effect. Native aura countdown.",
    wizardoil = "Firestone or Spellstone on your weapon. Tracked apart from Wizard Oil: an oil doesn't count. Firestone shows its remaining time when readable. Available before learning a stone spell; protected states may delay updates.",
    weaponoil = "Wizard Oil on your weapon. Tracked apart from the Firestone or Spellstone: a stone doesn't count. Untick the one you don't use, or it will keep reminding you.",
    manaregen = "Mageblood family effects, including Mana Regeneration. Native aura countdown.",
    owl = "Tracks Elixir of the Owl with its native aura countdown.",
    wickedregen = "Tracks Elixir of Wicked Regeneration with its native aura countdown.",
    greaterfortitude = "Tracks Elixir of Greater Fortitude with its native aura countdown.",
    phalanx = "Tracks Elixir of the Phalanx with its native aura countdown.",
    whale = "Tracks Elixir of the Whale with its native aura countdown.",
    fort = "Includes Power Word: Fortitude and Prayer of Fortitude.",
    motw = "Includes Mark of the Wild and Gift of the Wild.",
    int = "Includes Arcane Intellect and Arcane Brilliance.",
    spirit = "Includes Divine Spirit and Prayer of Spirit.",
    kings = "Includes Blessing of Kings and Greater Blessing of Kings.",
    salv = "Includes Blessing of Salvation and Greater Blessing of Salvation.",
    thorns = "Shows Thorns while active and warns when a Druid in your group can provide it.",
    breath = "Unending Breath appears at the right end only while active, with a native countdown.",
    powerinfusion = "Appears only while Power Infusion is active, with a pulsing countdown.",
    nightfall = "Shows Shadow Trance while active, with a pulsing countdown.",
    decimation = "Shows your active Decimation Soul Fire buff with its native countdown.",
    soulharvest = "Shows Soul Harvest for 10 seconds after a Drain Soul kill, with its native countdown.",
    ubshards = "Row style only (the ring uses the orb). Click: trim one shard above what you keep (Soul Shards page).",
    ubdemon = "Click: summon your favorite demon. Right-click: the list of demons; Shift+click a name there to make it your favorite (gold star).",
    ubbuffs = "Click: cast your favorite (your armor at first). Right-click: the list; Shift+click a name there to make it your favorite (gold star).",
    ubstones = "Click: use or create your favorite (a Healthstone at first). Right-click: the list; Shift+click a name there to make it your favorite (gold star).",
    ubsacrifice = "Click: Demonic Sacrifice. Shows once it is talented.",
    ubsummon = "Click: Ritual of Summoning. Pulses while someone waits; right-click opens the summon queue.",
    ubwindows = "Row style only (the ring uses the orb). Click: summon queue. Right-click: show or hide DoT Bars.",
}

local function Profile()
    return api.GetProfile()
end

local function IsFeatureEnabled(key)
    local enabled = Profile().enabled[key]
    -- A Target DoTs slot is off when none of its effects is tracked, for
    -- example Immolate under Affliction's spec defaults.
    if WarlockHudSpecAuras.IsTargetSlot(key) and enabled ~= false
        and not WarlockHudSpecAuras.SlotTracked(Profile(), key) then
        return false
    end
    if enabled ~= nil then return enabled == true end
    if key == "healthstone" or key == "soulstone" or key == "soulshards" then
        return api.FeatureSpellLearned and api.FeatureSpellLearned(key) == true
    end
    return true
end

local function RefreshAll()
    if not Profile() then api.InitializeProfiles() end
    if not Profile() then return end
    WarlockHudSpecAuras.ApplyOrder(Profile())
    WarlockHudProcSpecs.Apply(Profile())
    for _, refresh in ipairs(refreshers) do refresh() end
    if WarlockHudSettingsWindow and WarlockHudSettingsWindow.UpdatePreview then
        WarlockHudSettingsWindow.UpdatePreview()
    end
end

local function MarkChanged(needsRebuild)
    if needsRebuild ~= false then
        dirty = true
        if api.Rebuild() then dirty = false end
    end
    if WarlockHudMultiTarget then WarlockHudMultiTarget.Refresh() end
    RefreshAll()
end

local function CanRebuild()
    return not InCombatLockdown()
        and not (C_Secrets and C_Secrets.ShouldAurasBeSecret
            and C_Secrets.ShouldAurasBeSecret())
end

-- Ellesmere-style rows used by the option pages (Options/Warlock_Hud_OptionsUI.lua).
WarlockHudUI.Setup({
    Profile = Profile, MarkChanged = MarkChanged, RefreshAll = RefreshAll,
    refreshers = refreshers,
})

local function Text(parent, value, x, y, font)
    local label = parent:CreateFontString(nil, "ARTWORK", font or "GameFontNormal")
    label:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    label:SetText(value)
    return label
end

local function Button(parent, label, x, y, width, onClick)
    local button = WarlockHudUI.FlatButton(parent, label, width, 24)
    button:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    button:SetScript("OnClick", onClick)
    return button
end

-- A layer over a settings page for options that only apply in some modes.
-- Widgets made on it keep the page's coordinates; it shows while
-- predicate() is true and re-checks on every settings refresh.
function WarlockHudOptionsShowWhen(page, predicate)
    local layer = CreateFrame("Frame", nil, page)
    layer:SetAllPoints(page)
    refreshers[#refreshers + 1] = function()
        local ok, shown = pcall(predicate)
        layer:SetShown(not ok or shown and true or false)
    end
    return layer
end
WarlockHudOptionsModes = {
    Combined = function() return Profile().combinedMissingBar ~= false end,
    -- The orb's fix-it pop-outs show what's missing; the combined bar stays empty.
    OrbFixits = function()
        local p = Profile()
        return p.combinedMissingBar ~= false and p.launcherEnabled ~= false and p.orbFixits ~= false
    end,
    -- "Show advanced options" (General). A window preference, not a profile
    -- setting, so it is the same for every profile.
    Advanced = function()
        local state = type(WarlockHudDB) == "table" and WarlockHudDB.settingsWindow
        return type(state) == "table" and state.advanced == true
    end,
    UtilityShards = function()
        if Profile().utilityBarStyle ~= "row" and Profile().launcherEnabled ~= false then return true end
        return Profile().utilityBarEnabled ~= false and Profile().enabled.ubshards ~= false
    end,
}

-- A page's Advanced section: builder b, but what is made through the
-- returned builder shows only while Show advanced options is on (and
-- when(), if given); anything below it moves up while it is hidden.
function WarlockHudOptionsAdvanced(page, b, title, when)
    local advanced = b:Under(function()
        return WarlockHudOptionsModes.Advanced() and (not when or when())
    end)
    if title ~= false then advanced:Section(title or "Advanced") end
    return advanced
end

local function Check(parent, x, y, label, getValue, setValue, tooltip, needsRebuild,
    checkSize, labelGap)
    -- Drawn as the row kit's gold switch (WarlockHudUI.StyleCheck).
    labelGap = labelGap or 10
    local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    check:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 3)
    WarlockHudUI.StyleCheck(check)
    local textOffset = 32 + labelGap
    Text(parent, label, x + textOffset, y - 5, "GameFontHighlight")
    check:SetScript("OnClick", function(self)
        setValue(self:GetChecked() and true or false)
        MarkChanged(needsRebuild)
    end)
    if tooltip then
        check:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(label)
            GameTooltip:AddLine(tooltip, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        check:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    refreshers[#refreshers + 1] = function()
        check:SetChecked(getValue())
    end
    return check
end

local function RetryHudUpdate()
    if not dirty then return end
    if not CanRebuild() then return end
    if not api.Rebuild() then
        print("|cffff7a7aGrimoire:|r HUD update is still pending.")
        return
    end
    dirty = false
    RefreshAll()
end

-- "HUD update pending" lives at the bottom of the settings window's
-- sidebar (one place for every page), with its Retry button.
local function RefreshFooter()
    local window = WarlockHudSettingsWindow
    if not window or not window.SetStatus then return end
    if not dirty then
        window.SetStatus(nil)
    elseif InCombatLockdown() then
        window.SetStatus("Saved; HUD updates after combat.", RetryHudUpdate, false)
    elseif not CanRebuild() then
        window.SetStatus("Saved; waiting for aura access.", RetryHudUpdate, false)
    else
        window.SetStatus("Saved; HUD update pending.", RetryHudUpdate, true)
    end
end
refreshers[#refreshers + 1] = RefreshFooter
local footerTicker = CreateFrame("Frame")
footerTicker:SetScript("OnUpdate", function(self, elapsed)
    if not dirty then return end
    self.elapsed = (self.elapsed or 0) + elapsed
    if self.elapsed >= 0.5 then
        self.elapsed = 0
        RefreshFooter()
    end
end)

local function Panel(name)
    local frame = CreateFrame("Frame")
    frame:SetSize(720, 560)
    frame.title = Text(frame, name, 20, -20, "GameFontNormalLarge")
    frame:SetScript("OnShow", RefreshAll)
    panels[#panels + 1] = frame
    return frame
end

local function SizeSlider(parent, label, key, minimum, maximum, x, y)
    Text(parent, label, x, y - 5, "GameFontHighlight")
    local valueText = Text(parent, "", x + 395, y - 5, "GameFontHighlight")
    Text(parent, minimum .. "-" .. maximum .. " px", x + 460, y - 5, "GameFontHighlightSmall")
    local slider = CreateFrame("Slider", nil, parent, "OptionsSliderTemplate")
    slider:SetSize(165, 17)
    slider:SetPoint("TOPLEFT", parent, "TOPLEFT", x + 183, y - 3)
    slider:SetMinMaxValues(minimum, maximum)
    slider:SetValueStep(1)
    local function Clamp(value)
        return math.max(minimum, math.min(maximum, math.floor(value + 0.5)))
    end
    local function Commit(value)
        value = Clamp(value)
        slider:SetValue(value)
        if Profile()[key] ~= value then
            Profile()[key] = value
            MarkChanged()
        end
    end
    slider:SetScript("OnValueChanged", function(_, value)
        valueText:SetText(Clamp(value) .. " px")
    end)
    slider:SetScript("OnMouseUp", function(self)
        Commit(self:GetValue())
    end)
    local minus = Button(parent, "-", x + 150, y, 24, function()
        Commit(Profile()[key] - 1)
    end)
    local plus = Button(parent, "+", x + 355, y, 24, function()
        Commit(Profile()[key] + 1)
    end)
    refreshers[#refreshers + 1] = function()
        local value = (Profile() and Profile()[key]) or NUMERIC_DEFAULTS[key]
        slider:SetValue(value)
        valueText:SetText(value .. " px")
        minus:SetEnabled(value > minimum)
        plus:SetEnabled(value < maximum)
    end
end

local function DisplayName(key)
    if key == "racial1" or key == "racial2" then
        local _, _, raceID = UnitRace("player")
        local racial = api.Racials[raceID]
            and api.Racials[raceID][key == "racial1" and 1 or 2]
        if racial then return racial[1] end
    end
    return LABELS[key] or key
end

local function IconForKey(key)
    if api.GetDotDefaultSpell then
        local selected = api.GetDotDefaultSpell(key)
        if selected and C_Spell and C_Spell.GetSpellTexture then
            local texture = C_Spell.GetSpellTexture(selected.ids[1])
            if texture then return texture end
        end
    end
    local spellIDs = {
        fear = 5782, banish = 710, conflagrate = 1293817,
        deathcoil = 6789, shadowward = 6229, soulfire = 6353,
        amplifycurse = 18288, shadowburn = 17877, howlofterror = 5484,
        feldomination = 18708, torment = 3716,
        suffering = 17735, phaseshift = 4511, lashofpain = 7814,
        soothingkiss = 6360, devourmagic = 19505, spelllock = 19244,
        armor = 706, wellfed = 19705, flask = 17628,
        spelldamage = 16889, shadow = 11474, fire = 26276,
        manaregen = 24363,
        owl = 1250940, wickedregen = 1250932, greaterfortitude = 1250931,
        phalanx = 1250920, whale = 1250797, mongoose = 17538,
        demon = 5500, burningshadow = 18789, felstamina = 18790,
        touchoffire = 18791, felenergy = 18792, soullink = 19028,
        fort = 1243, motw = 1126, int = 1459,
        spirit = 14752, kings = 20217, salv = 1038,
        thorns = 467, breath = 5697, ubdemon = 688, ubbuffs = 706, ubsacrifice = 18788, ubsummon = 698,
        powerinfusion = 10060, nightfall = 17941, soulharvest = 1242853,
    }
    local itemIDs = {
        owl = 250337, wickedregen = 250336, greaterfortitude = 250335,
        phalanx = 250329, whale = 250348, mongoose = 13452, spelldamage = 13454, shadow = 9264,
        ubshards = 6265, ubstones = 5512, weaponoil = 20749,
    }
    if itemIDs[key] and C_Item and C_Item.GetItemIconByID then
        local itemIcon = C_Item.GetItemIconByID(itemIDs[key])
        if itemIcon then return itemIcon end
    end
    if spellIDs[key] and api.PetSpellID and C_Spell
        and C_Spell.GetSpellTexture then
        for _, petSpell in ipairs(api.PetCooldowns or {}) do
            if petSpell.key == key then
                local spellID = api.PetSpellID(petSpell.name)
                if spellID then return C_Spell.GetSpellTexture(spellID) end
                break
            end
        end
    end
    if key == "ubwindows" then return "Interface\\Icons\\INV_Misc_Book_09" end
    if key == "wizardoil" then
        return C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(5522)
            or "Interface\\Icons\\INV_Stone_04"
    end
    if key == "healthstone" or key == "soulstone" or key == "soulshards" then
        return C_Item and C_Item.GetItemIconByID
            and C_Item.GetItemIconByID(key == "healthstone" and 5512
                or key == "soulstone" and 5232 or 6265)
    end
    if key == "racial1" or key == "racial2" then
        local _, _, raceID = UnitRace("player")
        local racial = api.Racials[raceID]
            and api.Racials[raceID][key == "racial1" and 1 or 2]
        return racial and C_Spell and C_Spell.GetSpellTexture(racial[2])
    end
    if key == "curse" then
        return "Interface\\Icons\\Spell_Shadow_CurseOfMannoroth"
    end
    local spellID = WarlockHudEffects.PreviewSpellIDs[key] or spellIDs[key]
    local texture = spellID and C_Spell and C_Spell.GetSpellTexture(spellID)
    if texture then return texture end
    if key == "salv" then
        return C_Spell and C_Spell.GetSpellTexture(25895)
            or "Interface\\Icons\\Spell_Holy_SealOfSalvation"
    end
end
-- Settings previews draw the same icons as the order grids.
WarlockHudOptionsIconForKey = IconForKey

local iconDemo
-- Ends "Test all HUD bars" (the settings window calls this on close).
function WarlockHudOptionsStopIconDemo()
    if iconDemo and iconDemo:IsShown() then
        iconDemo:Hide()
        RefreshAll()
    end
end
local function ShowIconDemo()
    if iconDemo and iconDemo:IsShown() then
        iconDemo:Hide()
        RefreshAll()
        return
    end
    if not CanRebuild() then
        print("|cffff7a7aGrimoire:|r Start the HUD test after combat.")
        return
    end
    local anchors = api.GetDemoAnchors and api.GetDemoAnchors()
    if not anchors then
        print("|cffff7a7aGrimoire:|r Enable Grimoire to preview its bars on screen.")
        return
    end
    -- Built fresh each time, so it follows the current setup.
    if iconDemo then
        iconDemo:Hide()
        iconDemo:SetParent(nil)
        iconDemo = nil
    end
    if not iconDemo then
        local demo = CreateFrame("Frame", nil, anchors.root)
        demo:SetAllPoints(UIParent)
        demo:SetFrameStrata("DIALOG")
        local close = Button(demo, "End HUD test", 0, 0, 140, function()
            demo:Hide()
            RefreshAll()
        end)
        close:ClearAllPoints()
        close:SetPoint("TOP", UIParent, "TOP", 0, -45)

        local demoIcons = {}
        local function DemoRow(title, keys, orderKey, sizeKey, anchor, explicitOrder)
            local profile = Profile()
            local order = explicitOrder or orderKey and profile[orderKey] or keys
            local size = profile[sizeKey]
            local iconSpacing = 1
            local iconCrop = (1 - 1 / 1.3) / 2
            local width = math.max(1, #order * size
                + math.max(0, #order - 1) * iconSpacing)
            local row = CreateFrame("Frame", nil, demo)
            row:SetSize(width, size)
            if orderKey == "buffOrder" or orderKey == "consumeOrder" then
                row:SetPoint("LEFT", anchor, "LEFT")
            else
                row:SetPoint("CENTER", anchor, "CENTER")
            end
            local rowLabel = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            rowLabel:SetSize(95, 18)
            local rowLeft = (orderKey == "buffOrder" or orderKey == "consumeOrder")
                and anchor:GetLeft()
                or (anchor:GetCenter() or 0) - width / 2
            if rowLeft < 110 then
                rowLabel:SetPoint("LEFT", row, "RIGHT", 6, 0)
                rowLabel:SetJustifyH("LEFT")
            else
                rowLabel:SetPoint("RIGHT", row, "LEFT", -6, 0)
                rowLabel:SetJustifyH("RIGHT")
            end
            rowLabel:SetText(title)
            for index = 1, #order do
                local key = order[index]
                local button = CreateFrame("Button", nil, row)
                button:SetSize(size, size)
                button:SetPoint("CENTER", row, "CENTER",
                    (index - (#order + 1) / 2) * (size + iconSpacing), 0)
                local icon = button:CreateTexture(nil, "ARTWORK")
                icon:SetAllPoints(button)
                local texture = api.GetDemoIconTexture
                    and api.GetDemoIconTexture(key)
                icon:SetTexture(texture or IconForKey(key)
                    or "Interface\\Icons\\INV_Misc_QuestionMark")
                demoIcons[#demoIcons + 1] = { icon = icon, key = key }
                icon:SetTexCoord(iconCrop, 1 - iconCrop, iconCrop, 1 - iconCrop)
                if (orderKey == "mainOrder" or orderKey == "cooldownOrder")
                    and key ~= "fear" then
                    icon:SetDesaturated(profile.colorActiveDoTs ~= false)
                elseif explicitOrder then
                    icon:SetDesaturated(false)
                elseif orderKey == "buffOrder" then
                    icon:SetDesaturated(profile.colorActiveBuffs ~= false)
                elseif orderKey == "consumeOrder" then
                    icon:SetDesaturated(profile.colorActiveConsumes ~= false)
                end

                local border = CreateFrame("Frame", nil, button)
                border:SetSize(size + 2, size + 2)
                border:SetPoint("CENTER", button, "CENTER")
                local edges = {
                    { "TOP", size + 2, 1 }, { "BOTTOM", size + 2, 1 },
                    { "LEFT", 1, size + 2 }, { "RIGHT", 1, size + 2 },
                }
                for _, edgeInfo in ipairs(edges) do
                    local edge = border:CreateTexture(nil, "OVERLAY")
                    edge:SetSize(edgeInfo[2], edgeInfo[3])
                    edge:SetPoint(edgeInfo[1], border, edgeInfo[1])
                    edge:SetColorTexture(0, 0, 0, 1)
                end
                button:SetScript("OnEnter", function(self)
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:SetText(DisplayName(key))
                    if ICON_HELP[key] then
                        GameTooltip:AddLine(ICON_HELP[key], 1, 1, 1, true)
                    end
                    GameTooltip:Show()
                end)
                button:SetScript("OnLeave", function() GameTooltip:Hide() end)
            end
        end

        -- Only what the HUD shows with the current setup: known, enabled
        -- icons, and no bar or icon that the shard orb stands in for.
        local function Shown(orderKey)
            return api.GetShownOrder and api.GetShownOrder(orderKey) or Profile()[orderKey] or {}
        end
        local function ShownRow(title, orderKey, sizeKey, anchor)
            local order = Shown(orderKey)
            if #order > 0 then DemoRow(title, nil, orderKey, sizeKey, anchor, order) end
        end
        ShownRow("Target DoTs", "mainOrder", "mainSize", anchors.main)
        ShownRow("Cooldowns", "cooldownOrder", "cooldownSize", anchors.utility)
        if WarlockHudOptionsModes.OrbFixits() then
            -- Missing buffs pop out under the shard orb, not in a bar.
        elseif Profile().combinedMissingBar ~= false then
            -- The combined bar shows buffs, then consumes, packed from the left.
            local combined = {}
            for _, key in ipairs(Profile().missingBarOrder or {}) do
                combined[#combined + 1] = key
            end
            DemoRow("Missing buffs", nil, "buffOrder", "buffSize", anchors.buffs, combined)
        else
            ShownRow("Consumes", "consumeOrder", "consumeSize", anchors.consumes)
            ShownRow("Buffs", "buffOrder", "buffSize", anchors.buffs)
        end
        if Profile().procStyle == "icons" then
            ShownRow("Procs", "procOrder", "procSize", anchors.procs)
        end
        local shardAnchor = anchors.shards
        if not shardAnchor then
            shardAnchor = CreateFrame("Frame", nil, demo)
            shardAnchor:SetSize(Profile().shardSize, Profile().shardSize)
            if type(Profile().shardX) == "number" and type(Profile().shardY) == "number" then
                shardAnchor:SetPoint("CENTER", UIParent, "BOTTOMLEFT",
                    Profile().shardX * UIParent:GetWidth(),
                    Profile().shardY * UIParent:GetHeight())
            elseif PlayerFrame then
                shardAnchor:SetPoint("RIGHT", PlayerFrame, "TOPLEFT", -8, -44)
            else
                shardAnchor:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 100, 210)
            end
        end
        if not WarlockHudOptionsModes.UtilityShards() and IsFeatureEnabled("soulshards") then
            DemoRow("Soul Shards", { "soulshards" }, nil, "shardSize", shardAnchor)
        end
        local textureRefresh = 0
        demo:SetScript("OnUpdate", function(self, elapsed)
            textureRefresh = textureRefresh + elapsed
            if textureRefresh < 0.5 then return end
            textureRefresh = 0
            for _, entry in ipairs(demoIcons) do
                local current = api.GetDemoIconTexture
                    and api.GetDemoIconTexture(entry.key)
                if current then entry.icon:SetTexture(current) end
            end
        end)
        demo:Hide()
        iconDemo = demo
    end
    iconDemo:Show()
    RefreshAll()
end

local function OrderSection(parent, title, orderKey, defaults, y, columns, onReset,
    stripX, rowPitch, centerRows, cornerControls, cellWidth, labelWidth)
    Text(parent, title, 20, y, "GameFontNormal")
    if onReset then
        local reset = Button(parent, "Reset to default", 460, y + 8, 120, onReset)
        reset:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(title)
            GameTooltip:AddLine(orderKey == "consumeOrder"
                and "Restores size, order, tracked icons, colors, and reminders. Edit Mode position stays."
                or "Restores icon size, order, and visibility. Edit Mode position stays.",
                1, 1, 1, true)
            GameTooltip:Show()
        end)
        reset:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    columns = columns or #defaults
    rowPitch = rowPitch or 95
    cellWidth = cellWidth or 78
    local rows = math.ceil(#defaults / columns)
    local strip = CreateFrame("Frame", nil, parent)
    strip:SetSize(columns * cellWidth, rows * rowPitch)
    strip:SetPoint("TOPLEFT", parent, "TOPLEFT", stripX or 24, y - 29)
    local tiles = {}
    for index = 1, #defaults do
        -- Keep each widget's position stable inside its event closures on the
        -- WoW Lua runtime; otherwise clicks can write the wrong order entry.
        local tileIndex = index
        local tile = CreateFrame("Button", nil, strip)
        local tileSize = cornerControls and 34 or 42
        tile:SetSize(tileSize, tileSize)
        tile:SetMovable(true)
        tile:EnableMouse(true)
        tile:RegisterForDrag("LeftButton")
        local background = tile:CreateTexture(nil, "BACKGROUND")
        background:SetAllPoints(tile)
        background:SetColorTexture(0, 0, 0, 1)
        local icon = tile:CreateTexture(nil, "ARTWORK")
        local iconInset = cornerControls and 1 or 2
        icon:SetPoint("TOPLEFT", tile, "TOPLEFT", iconInset, -iconInset)
        icon:SetPoint("BOTTOMRIGHT", tile, "BOTTOMRIGHT", -iconInset, iconInset)
        icon:SetTexCoord(0.115, 0.885, 0.115, 0.885)
        tile.icon = icon
        if cornerControls then
            local grip = tile:CreateTexture(nil, "OVERLAY")
            grip:SetPoint("TOPLEFT", tile, "TOPLEFT", 3, -3)
            grip:SetSize(10, 13)
            grip:SetColorTexture(0.04, 0.035, 0.025, 0.85)
            for dot = 1, 6 do
                local mark = tile:CreateTexture(nil, "OVERLAY")
                mark:SetSize(2, 2)
                mark:SetPoint("TOPLEFT", grip, "TOPLEFT",
                    2 + ((dot - 1) % 2) * 4, -2 - math.floor((dot - 1) / 2) * 4)
                mark:SetColorTexture(WarlockHudTheme.accent[1], WarlockHudTheme.accent[2], WarlockHudTheme.accent[3], 1)
            end
        end
        -- Combined-bar tiles: right-click cycles where the item may show.
        if orderKey == "missingBarOrder" then
            tile:RegisterForClicks("RightButtonUp")
            tile:SetScript("OnClick", function(self, button)
                if button ~= "RightButton" or not self.key then return end
                local scopes = Profile().missingBarScope
                local current = scopes[self.key]
                scopes[self.key] = current == nil and "group"
                    or current == "group" and "raid" or nil
                MarkChanged()
                if self:IsMouseOver() and self:GetScript("OnEnter") then
                    self:GetScript("OnEnter")(self)
                end
            end)
            local badge = tile:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
            badge:SetPoint("BOTTOMLEFT", tile, "BOTTOMLEFT", 2, 2)
            tile.scopeBadge = badge
        end
        tile:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(DisplayName(self.key))
            if ICON_HELP[self.key] then
                GameTooltip:AddLine(ICON_HELP[self.key], 1, 1, 1, true)
            end
            if orderKey == "missingBarOrder" then
                local scope = Profile().missingBarScope[self.key]
                GameTooltip:AddLine("Shows: " .. (scope == "group" and "in parties and raids"
                    or scope == "raid" and "in raids only" or "always"), 0.4, 1, 0.4)
                GameTooltip:AddLine("Right-click to change: Always, Party or raid, Raid only.",
                    1, 1, 1, true)
            end
            if cornerControls then
                GameTooltip:AddLine("Drag this icon tile by its grip to reorder it.",
                    1, 1, 1, true)
                GameTooltip:AddLine("Top-right checkmark enables/shows or disables/hides this tracker.",
                    1, 1, 1, true)
            elseif orderKey == "buffOrder" and self.key == "breath" then
                GameTooltip:AddLine("Fixed at the right end of the buff row", 1, 1, 1)
            else
                GameTooltip:AddLine("Drag to change order", 1, 1, 1)
            end
            GameTooltip:Show()
        end)
        tile:SetScript("OnLeave", function() GameTooltip:Hide() end)
        tile:SetScript("OnDragStart", function(self)
            if orderKey == "buffOrder" and self.key == "breath" then return end
            self:StartMoving()
            self.restoreStrata = self:GetFrameStrata()
            self:SetFrameStrata("DIALOG")
            GameTooltip:Hide()
        end)
        tile:SetScript("OnDragStop", function(self)
            if orderKey == "buffOrder" and self.key == "breath" then
                RefreshAll()
                return
            end
            self:StopMovingOrSizing()
            self:SetFrameStrata(self.restoreStrata or "MEDIUM")
            local cursorX, cursorY = GetCursorPosition()
            local scale = UIParent:GetEffectiveScale()
            cursorX, cursorY = cursorX / scale, cursorY / scale
            local left, bottom, top = strip:GetLeft(), strip:GetBottom(), strip:GetTop()
            if left and bottom and top and cursorY >= bottom - 20 and cursorY <= top + 20 then
                local row = rows > 1 and math.max(1, math.min(rows,
                    math.floor((top - cursorY) / rowPitch) + 1)) or 1
                local rowCount = math.min(columns, #defaults - (row - 1) * columns)
                local rowOffset = centerRows
                    and (columns - rowCount) * cellWidth / 2 or 0
                local column = math.max(1, math.min(columns,
                    math.floor((cursorX - left - rowOffset) / cellWidth) + 1))
                local lastMovable = orderKey == "buffOrder" and #defaults - 1 or #defaults
                local destination = math.min(lastMovable, (row - 1) * columns + column)
                if destination ~= tileIndex then
                    local order = Profile()[orderKey]
                    local moved = table.remove(order, tileIndex)
                    table.insert(order, destination, moved)
                    MarkChanged()
                    return
                end
            end
            RefreshAll()
        end)
        local check = CreateFrame("CheckButton", nil,
            cornerControls and tile or parent, "UICheckButtonTemplate")
        if cornerControls then
            check:SetSize(16, 16)
            check:SetPoint("TOPRIGHT", tile, "TOPRIGHT", 0, 0)
        else
            check:SetPoint("TOP", tile, "BOTTOM", 0, -19)
        end
        check:SetScript("OnClick", function(self)
            local key = Profile()[orderKey][tileIndex]
            local enabled = not IsFeatureEnabled(key)
            self:SetChecked(enabled)
            if enabled then
                -- Consumes other than Well Fed are opt-in, so they need an
                -- explicit true; buffs are on unless set false.
                local isConsume = orderKey == "consumeOrder"
                    or (orderKey == "missingBarOrder" and key ~= "armor"
                        and key ~= "soullink" and key ~= "demon"
                        and key ~= "healthstone" and key ~= "soulstone")
                Profile().enabled[key] = isConsume
                    and key ~= "wellfed" and true or nil
            else
                Profile().enabled[key] = false
            end
            MarkChanged()
        end)
        local label = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        label:SetSize(labelWidth or 70, 16)
        label:SetPoint("TOP", tile, "BOTTOM", 0, -2)
        label:SetJustifyH("CENTER")
        -- Combined-bar tiles get a visible Show-in toggle under the name.
        local scopeButton
        if orderKey == "missingBarOrder" then
            scopeButton = CreateFrame("Button", nil, parent)
            scopeButton:SetSize(labelWidth or 70, 14)
            scopeButton:SetPoint("TOP", label, "BOTTOM", 0, 0)
            scopeButton.text = scopeButton:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            scopeButton.text:SetAllPoints(scopeButton)
            scopeButton.text:SetJustifyH("CENTER")
            scopeButton:SetScript("OnClick", function()
                local key = tile.key
                if not key then return end
                local scopes = Profile().missingBarScope
                local current = scopes[key]
                scopes[key] = current == nil and "group"
                    or current == "group" and "raid" or nil
                MarkChanged()
            end)
            scopeButton:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText("Show in")
                GameTooltip:AddLine("Click to cycle: Always, Party or raid, Raid only.", 1, 1, 1, true)
                GameTooltip:Show()
            end)
            scopeButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
        end
        tiles[index] = { frame = tile, check = check, label = label, scope = scopeButton }
    end
    refreshers[#refreshers + 1] = function()
        for index, tile in ipairs(tiles) do
            local key = Profile()[orderKey][index]
            tile.frame.key = key
            tile.frame:ClearAllPoints()
            local rowIndex = math.floor((index - 1) / columns)
            local rowCount = math.min(columns, #defaults - rowIndex * columns)
            local rowOffset = centerRows
                and (columns - rowCount) * cellWidth / 2 or 0
            local tileOffset = cornerControls
                and (cellWidth - tile.frame:GetWidth()) / 2 or 0
            tile.frame:SetPoint("TOPLEFT", strip, "TOPLEFT",
                rowOffset + tileOffset + ((index - 1) % columns) * cellWidth,
                -rowIndex * rowPitch - (cornerControls and 20 or 0))
            tile.frame.icon:SetTexture(IconForKey(key) or "Interface\\Icons\\INV_Misc_QuestionMark")
            tile.frame.icon:SetDesaturated(Profile().enabled[key] == false)
            tile.frame:SetAlpha(Profile().enabled[key] == false and 0.5 or 1)
            tile.label:SetText(TILE_LABELS[key] or DisplayName(key))
            tile.check:SetChecked(Profile().enabled[key] ~= false)
            if tile.frame.scopeBadge then
                local scope = Profile().missingBarScope[key]
                tile.frame.scopeBadge:SetText(scope == "group" and "P"
                    or scope == "raid" and "R" or "")
            end
            if tile.scope then
                local scope = Profile().missingBarScope[key]
                tile.scope.text:SetText(scope == "group" and "Party+"
                    or scope == "raid" and "Raid" or "Always")
                tile.scope.text:SetTextColor(scope == "raid" and 1 or scope == "group" and 0.6 or 0.7,
                    scope == "raid" and 0.5 or scope == "group" and 0.85 or 0.7,
                    scope == "raid" and 0.2 or scope == "group" and 1 or 0.7)
            end
        end
    end
end

local DefaultProfile, ResetRowValues

local function LinkedTargetUtilityRows(parent, startY)
    local keys = { "mainOrder", "cooldownOrder" }
    local titles = { "Target DoTs", "Cooldowns" }
    local strips = {}
    local visibleOrders = {}
    local allKeys = #api.MainKeys + #api.CooldownKeys
    local columns, boxColumns, cellWidth, cellHeight = 11, 12, 50, 38
    local gridRows = math.max(1, math.ceil(allKeys / columns))
    local firstTitleY = startY or -215
    local gridHeight = gridRows * cellHeight + 18
    local secondTitleY = firstTitleY - 20 - gridHeight - 15
    local nameplatesY = secondTitleY - 20 - gridHeight - 10


    for rowIndex, orderKey in ipairs(keys) do
        local y = rowIndex == 1 and firstTitleY or secondTitleY
        Text(parent, titles[rowIndex], 20, y, "GameFontNormal")
        local strip = CreateFrame("Frame", nil, parent)
        local rowKeys = orderKey == "mainOrder" and api.MainKeys or api.CooldownKeys
        local visibleRows = gridRows
        strip:SetSize(boxColumns * cellWidth, visibleRows * cellHeight + 18)
        strip:SetPoint("TOP", parent, "TOP", 0, y - 20)
        local back = strip:CreateTexture(nil, "BACKGROUND")
        back:SetAllPoints(strip)
        back:SetColorTexture(0.025, 0.035, 0.05, 0.55)
        local border = CreateFrame("Frame", nil, strip)
        border:SetAllPoints(strip)
        for _, edgeInfo in ipairs({
            { "TOP", strip:GetWidth(), 1 }, { "BOTTOM", strip:GetWidth(), 1 },
            { "LEFT", 1, strip:GetHeight() }, { "RIGHT", 1, strip:GetHeight() },
        }) do
            local edge = border:CreateTexture(nil, "BORDER")
            edge:SetSize(edgeInfo[2], edgeInfo[3])
            edge:SetPoint(edgeInfo[1], border, edgeInfo[1])
            edge:SetColorTexture(0.7, 0.54, 0.2, 0.75)
        end
        strips[rowIndex] = strip
        local tiles = {}
        for index = 1, allKeys do
            local tile = CreateFrame("Button", nil, strip)
            tile:SetSize(24, 24)
            tile:SetMovable(true)
            tile:EnableMouse(true)
            tile:RegisterForDrag("LeftButton")
            local border = tile:CreateTexture(nil, "BACKGROUND")
            border:SetAllPoints(tile)
            border:SetColorTexture(0, 0, 0, 1)
            local icon = tile:CreateTexture(nil, "ARTWORK")
            icon:SetPoint("TOPLEFT", tile, "TOPLEFT", 1, -1)
            icon:SetPoint("BOTTOMRIGHT", tile, "BOTTOMRIGHT", -1, 1)
            icon:SetTexCoord(0.115, 0.885, 0.115, 0.885)
            tile.icon = icon
            local grip = tile:CreateTexture(nil, "OVERLAY")
            grip:SetPoint("TOPLEFT", tile, "TOPLEFT", 3, -3)
            grip:SetSize(8, 11)
            grip:SetColorTexture(0.04, 0.035, 0.025, 0.85)
            for dot = 1, 6 do
                local mark = tile:CreateTexture(nil, "OVERLAY")
                mark:SetSize(2, 2)
                mark:SetPoint("TOPLEFT", grip, "TOPLEFT",
                    2 + ((dot - 1) % 2) * 4, -2 - math.floor((dot - 1) / 2) * 4)
                mark:SetColorTexture(WarlockHudTheme.accent[1], WarlockHudTheme.accent[2], WarlockHudTheme.accent[3], 1)
            end
            local check = CreateFrame("CheckButton", nil, tile, "UICheckButtonTemplate")
            check:SetSize(14, 14)
            check:SetPoint("TOPRIGHT", tile, "TOPRIGHT", 0, 0)
            check:SetScript("OnClick", function(self)
                if not tile.key then return end
                local key = tile.key
                if self:GetChecked() then
                    Profile().enabled[key] = (key == "healthstone"
                        or key == "soulstone") and true or nil
                    if WarlockHudSpecAuras.IsTargetSlot(key) then
                        WarlockHudSpecAuras.EnableSlot(Profile(), key)
                    end
                else
                    Profile().enabled[key] = false
                end
                MarkChanged()
            end)
            tile:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(DisplayName(self.key))
                if ICON_HELP[self.key] then
                    GameTooltip:AddLine(ICON_HELP[self.key], 1, 1, 1, true)
                end
                local specAuras = WarlockHudSpecAuras
                if specAuras.IsTargetSlot(self.key) and Profile().enabled[self.key] ~= false
                    and not specAuras.SlotTracked(Profile(), self.key) then
                    local spec = specAuras.IsAuto(Profile()) and specAuras.Spec()
                    GameTooltip:AddLine((spec and ("Your " .. specAuras.Labels[spec]
                        .. " spec doesn't use this.") or "No effect in this slot is tracked.")
                        .. " Pick its effects at the top of this page.",
                        1, 0.82, 0, true)
                end
                GameTooltip:AddLine("Drag this icon tile by its grip. Drop in either grid to reorder or move it.",
                    1, 1, 1, true)
                GameTooltip:AddLine("Top-right checkmark enables/shows or disables/hides this tracker.",
                    1, 1, 1, true)
                GameTooltip:Show()
            end)
            tile:SetScript("OnLeave", function() GameTooltip:Hide() end)
            tile:SetScript("OnDragStart", function(self)
                self:StartMoving()
                self.restoreStrata = self:GetFrameStrata()
                self:SetFrameStrata("DIALOG")
                GameTooltip:Hide()
            end)
            tile:SetScript("OnDragStop", function(self)
                self:StopMovingOrSizing()
                self:SetFrameStrata(self.restoreStrata or "MEDIUM")
                local cursorX, cursorY = GetCursorPosition()
                local scale = UIParent:GetEffectiveScale()
                cursorX, cursorY = cursorX / scale, cursorY / scale
                for destinationRow, target in ipairs(strips) do
                    local stripLeft, stripTop = target:GetLeft(), target:GetTop()
                    if stripLeft and stripTop then
                        local left, right = stripLeft, stripLeft + boxColumns * cellWidth
                        local top = stripTop - 17
                        local visibleRows = gridRows
                        local bottom = top - visibleRows * cellHeight
                        if cursorX >= left - 8 and cursorX <= right + 8
                            and cursorY >= bottom - 8 and cursorY <= top + 8 then
                            local source = Profile()[orderKey]
                            local sourceIndex
                            for i, key in ipairs(source) do
                                if key == self.key then sourceIndex = i; break end
                            end
                            if sourceIndex then
                                local destination = Profile()[keys[destinationRow]]
                                -- The grid shows only some keys; drop before the tile
                                -- under the cursor, wherever it sits in the full order.
                                local visible = visibleOrders[keys[destinationRow]] or destination
                                local destinationCount = #visible
                                local row = math.max(1, math.min(visibleRows,
                                    math.floor((top - cursorY) / cellHeight) + 1))
                                local rowCount = math.max(0, math.min(columns,
                                    destinationCount - (row - 1) * columns))
                                local rowOffset = (strip:GetWidth() - rowCount * cellWidth) / 2
                                local column = math.max(1, math.min(columns,
                                    math.floor((cursorX - stripLeft - rowOffset) / cellWidth) + 1))
                                local slot = (row - 1) * columns + column
                                local anchorKey = visible[slot]
                                table.remove(source, sourceIndex)
                                local at = #destination + 1
                                if anchorKey and anchorKey ~= self.key then
                                    for i, key in ipairs(destination) do
                                        if key == anchorKey then at = i; break end
                                    end
                                elseif anchorKey == self.key then
                                    at = math.min(sourceIndex, #destination + 1)
                                end
                                table.insert(destination, at, self.key)
                                WarlockHudSpecAuras.SaveOrder(Profile())
                                MarkChanged()
                                return
                            end
                        end
                    end
                end
                RefreshAll()
            end)
            local label = strip:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
            label:SetSize(cellWidth, 12)
            label:SetPoint("TOP", tile, "BOTTOM", 0, -2)
            label:SetJustifyH("CENTER")
            tiles[index] = { frame = tile, check = check, label = label }
        end
        refreshers[#refreshers + 1] = function()
            local order = Profile()[orderKey]
            if WarlockHudOptionsModes.Combined() then
                -- Healthstone, Soulstone and the missing-demon reminder live in
                -- the combined bar, so their row tiles do nothing.
                local moved = { healthstone = true, soulstone = true, demon = true }
                local shown = {}
                for _, key in ipairs(order) do
                    if not moved[key] then shown[#shown + 1] = key end
                end
                order = shown
            end
            -- A Target DoTs slot none of whose effects is tracked (your spec
            -- leaves it out, or Manual has it off) does nothing, so its tile
            -- is left out.
            local specAuras = WarlockHudSpecAuras
            local tracked = {}
            for _, key in ipairs(order) do
                if not (specAuras.IsTargetSlot(key) and not specAuras.SlotTracked(Profile(), key)) then
                    tracked[#tracked + 1] = key
                end
            end
            order = tracked
            visibleOrders[orderKey] = order
            for index, entry in ipairs(tiles) do
                local key = order[index]
                local tile = entry.frame
                tile:SetShown(key ~= nil)
                entry.label:SetShown(key ~= nil)
                if key then
                    tile.key = key
                    tile:ClearAllPoints()
                    local rowIndex = math.floor((index - 1) / columns)
                    local rowCount = math.min(columns, #order - rowIndex * columns)
                    local firstX = (strip:GetWidth() - rowCount * cellWidth) / 2
                    tile:SetPoint("TOPLEFT", strip, "TOPLEFT",
                        firstX + ((index - 1) % columns) * cellWidth,
                        -17 - rowIndex * cellHeight)
                    tile.icon:SetTexture(IconForKey(key)
                        or "Interface\\Icons\\INV_Misc_QuestionMark")
                    local enabled = IsFeatureEnabled(key)
                    tile.icon:SetDesaturated(not enabled)
                    tile:SetAlpha(enabled and 1 or 0.5)
                    entry.check:SetChecked(enabled)
                    -- Which DoTs show is chosen with the tracked effects, not here.
                    entry.check:SetShown(not WarlockHudSpecAuras.IsTargetSlot(key))
                    entry.label:SetText(TILE_LABELS[key] or DisplayName(key))
                end
            end
        end
    end
    return nameplatesY
end

DefaultProfile = function()
    return api.NormalizeProfile({})
end

ResetRowValues = function(sizeKey, orderKey, keys, defaults)
    local profile = Profile()
    profile[sizeKey] = defaults[sizeKey]
    profile[orderKey] = {}
    for index, key in ipairs(defaults[orderKey]) do
        profile[orderKey][index] = key
    end
    for _, key in ipairs(keys) do profile.enabled[key] = nil end
end

StaticPopupDialogs.WARLOCKHUD_RESET_PAGE = {
    text = "Reset the %s settings to default?\nOnly the current profile changes. Edit Mode positions stay.",
    button1 = "Reset",
    button2 = CANCEL,
    OnAccept = function(_, reset) if reset then reset() end end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
}

local function ResetPageButton(parent, pageName, reset, x, y)
    Button(parent, "Reset to default", x or 300, y or -520, 130, function()
        StaticPopup_Show("WARLOCKHUD_RESET_PAGE", pageName, nil, reset)
    end)
end

local general = Panel("Grimoire - General", false)
local multiDotPanel = Panel("Grimoire - DoT Bars", false)
WarlockHudOptionsMultiTarget.Build({
    multiDotPanel = multiDotPanel,
    Text = Text,
    Check = Check,
    Button = Button,
    Profile = Profile,
    refreshers = refreshers,
})
WarlockHudOptionsGeneral.Build({
    api = api,
    general = general,
    Text = Text,
    Check = Check,
    Button = Button,
    Profile = Profile,
    MarkChanged = MarkChanged,
    ShowIconDemo = ShowIconDemo,
    IsDemoShown = function() return iconDemo and iconDemo:IsShown() end,
    refreshers = refreshers,
})
local petHealthAlert = WarlockHudOptionsPetHealth.Build({
    Panel = Panel,
    Text = Text,
    Check = Check,
    Button = Button,
    Profile = Profile,
    MarkChanged = MarkChanged,
    refreshers = refreshers,
})
local buffLayout = WarlockHudOptionsRows.BuildBuffs({
    api = api,
    Panel = Panel,
    Button = Button,
    refreshers = refreshers,
    Text = Text,
    Check = Check,
    SizeSlider = SizeSlider,
    OrderSection = OrderSection,
    ResetRowValues = ResetRowValues,
    DefaultProfile = DefaultProfile,
    Profile = Profile,
    MarkChanged = MarkChanged,
})
-- Consumes settings continue under the buffs on the same page.
WarlockHudOptionsRows.BuildConsumes({
    api = api,
    page = buffLayout,
    Panel = Panel,
    refreshers = refreshers,
    Text = Text,
    Check = Check,
    SizeSlider = SizeSlider,
    OrderSection = OrderSection,
    ResetRowValues = ResetRowValues,
    ResetPageButton = ResetPageButton,
    DefaultProfile = DefaultProfile,
    Profile = Profile,
    MarkChanged = MarkChanged,
})


local procLayout = WarlockHudOptionsRows.BuildProcs({
    api = api,
    Panel = Panel,
    Button = Button,
    Check = Check,
    Profile = Profile,
    refreshers = refreshers,
    Text = Text,
    SizeSlider = SizeSlider,
    OrderSection = OrderSection,
    ResetRowValues = ResetRowValues,
    DefaultProfile = DefaultProfile,
    MarkChanged = MarkChanged,
})

local spells = WarlockHudOptionsTrackedAuras.Build({
    api = api,
    Panel = Panel,
    Text = Text,
    Check = Check,
    Button = Button,
    ResetPageButton = ResetPageButton,
    Profile = Profile,
    MarkChanged = MarkChanged,
    refreshers = refreshers,
    LinkedTargetUtilityRows = LinkedTargetUtilityRows,
})

local profiles = WarlockHudOptionsProfiles.Build({
    api = api,
    Panel = Panel,
    Text = Text,
    Check = Check,
    Button = Button,
    Profile = Profile,
    MarkChanged = MarkChanged,
    refreshers = refreshers,
})

local sharingPanel = WarlockHudOptionsSharing.Build({
    api = api,
    Panel = Panel,
    Text = Text,
    Button = Button,
    MarkChanged = MarkChanged,
})

local notifications = WarlockHudOptionsNotifications.Build({
    Panel = Panel,
    Text = Text,
    Check = Check,
    ResetPageButton = ResetPageButton,
    Profile = Profile,
    MarkChanged = MarkChanged,
})

local summons = WarlockHudOptionsSummons.Build({
    api = api,
    Panel = Panel,
    Text = Text,
    Check = Check,
    Button = Button,
    ResetPageButton = ResetPageButton,
    Profile = Profile,
    MarkChanged = MarkChanged,
    refreshers = refreshers,
})

local stones = WarlockHudOptionsStones.Build({
    Panel = Panel,
    Text = Text,
    Check = Check,
    Button = Button,
    Profile = Profile,
    RefreshAll = RefreshAll,
    refreshers = refreshers,
})

local shards = WarlockHudOptionsShards.Build({
    api = api,
    Panel = Panel,
    Text = Text,
    Check = Check,
    Button = Button,
    SizeSlider = SizeSlider,
    ResetPageButton = ResetPageButton,
    Profile = Profile,
    DefaultProfile = DefaultProfile,
    MarkChanged = MarkChanged,
    refreshers = refreshers,
})

local about = WarlockHudOptionsAbout.Build({
    api = api,
    Panel = Panel,
    Text = Text,
    Button = Button,
    refreshers = refreshers,
    ShowIconDemo = ShowIconDemo,
    IsDemoShown = function() return iconDemo and iconDemo:IsShown() end,
    OpenSharingSettings = function()
        WarlockHudSettingsWindow.Open("sharing")
    end,
})

local SettingsWindow = WarlockHudSettingsWindow
SettingsWindow.AddPage("overview", "Overview", nil, about)
SettingsWindow.AddPage("general", "General", "HUD", general)
SettingsWindow.AddPage("auras", "Target DoTs", "HUD", spells)

-- Cooldowns page: the Cooldowns row's own settings in one place (which
-- cooldowns show, only while in use, the ready glow, icon size). The
-- order is dragged on the Target DoTs page, where both rows share one area.
local cooldownsPanel = Panel("Grimoire - Cooldowns")
do
    local b = WarlockHudUI.Builder(cooldownsPanel, -50)
    b:Note("The Cooldowns row: your warlock, pet, stone and racial cooldowns, with the game's own swipe and countdown. Move it with the HUD Block, in Edit Mode or with /grim move.")

    b:Section("Showing")
    b:Row({ type = "toggle", text = "Only show cooldowns in use",
            tooltip = "Hides ready Cooldowns icons. Icons reappear while their cooldown is active.",
            get = function() return Profile().onlyActiveCooldowns == true end,
            set = function(value) Profile().onlyActiveCooldowns = value and true or nil end,
            onChange = function()
                if api.RefreshCooldownVisibility then api.RefreshCooldownVisibility() end
                MarkChanged(false)
            end },
        { type = "toggle", text = "Cooldown ready glow",
            tooltip = "On (default): a violet glow flashes round a Cooldowns icon when it comes off cooldown. The global cooldown never sets it off.",
            get = function() return Profile().cooldownReadyGlow ~= false end,
            set = function(value)
                if value then Profile().cooldownReadyGlow = nil else Profile().cooldownReadyGlow = false end
            end,
            onChange = function() MarkChanged(false) end })
    b:Row({ type = "slider", text = "Cooldown size", key = "cooldownSize", default = 24, min = 16, max = 64,
            tooltip = "Square icons (HUD Block > Advanced sets the height apart).",
            onChange = function()
                local p = Profile()
                p.cooldownHeight = p.cooldownSize
                MarkChanged()
            end },
        { type = "toggle", text = "Brighten as it comes back",
            tooltip = "On (default): a cooling icon starts dark and brightens steadily, full bright when it's ready. The global cooldown never darkens it.",
            get = function() return Profile().cooldownFade ~= false end,
            set = function(value)
                if value then Profile().cooldownFade = nil else Profile().cooldownFade = false end
            end,
            onChange = function() MarkChanged(false) end })

    b:Section("Which cooldowns")
    b:Note("Each shows once you know the spell (or have the stone). Drag to reorder on the Target DoTs page, under Icon order.")
    local keys = api.CooldownKeys or {}
    local function Toggle(key)
        if not key then return nil end
        return { type = "toggle", text = DisplayName(key), tooltip = ICON_HELP[key],
            get = function() return Profile().enabled[key] ~= false end,
            set = function(value)
                if value then
                    Profile().enabled[key] = (key == "healthstone" or key == "soulstone") and true or nil
                else
                    Profile().enabled[key] = false
                end
            end,
            onChange = function() MarkChanged() end }
    end
    for index = 1, #keys, 2 do
        b:Row(Toggle(keys[index]), Toggle(keys[index + 1]) or { type = "spacer" })
    end

    b:Buttons({
        { text = "Icon order", width = 120,
          tooltip = "Drag Cooldowns icons into order (Target DoTs page).",
          onClick = function() WarlockHudSettingsWindow.Open("auras") end },
        { text = "HUD Block", width = 120,
          tooltip = "Attach the row under Target DoTs, countdown text size and font.",
          onClick = function() WarlockHudSettingsWindow.Open("bars") end },
        WarlockHudUI.ResetButton("Cooldowns", function()
            local p = Profile()
            p.onlyActiveCooldowns, p.cooldownReadyGlow, p.cooldownFade = nil, nil, nil
            for _, key in ipairs(keys) do p.enabled[key] = nil end
            MarkChanged()
        end),
    })
end
SettingsWindow.AddPage("cooldowns", "Cooldowns", "HUD", cooldownsPanel)
SettingsWindow.AddPage("multitarget", "DoT Bars", "HUD", multiDotPanel)
SettingsWindow.AddPage("buffs", "Buffs & Consumes", "HUD", buffLayout)
refreshers[#refreshers + 1] = function() SettingsWindow.Refresh() end
SettingsWindow.AddPage("procs", "Procs", "HUD", procLayout)

-- HUD Block page: mana bar, Target DoTs and Utility row.
SettingsWindow.AddPage("bars", "HUD Block", "HUD", WarlockHudOptionsBlock.Build({
    Panel = Panel, Text = Text, Check = Check, Button = Button,
    SizeSlider = SizeSlider, ResetPageButton = ResetPageButton,
    Profile = Profile, MarkChanged = MarkChanged, refreshers = refreshers,
}))

-- Cast Bar page: Grimoire's cast bar and channel ticks.
SettingsWindow.AddPage("castbar", "Cast Bar", "HUD", WarlockHudOptionsCastBar.Build({
    Panel = Panel, Profile = Profile, MarkChanged = MarkChanged, refreshers = refreshers,
}))
-- Wrack page: the Wrack guide and the Wrack timeline (built with the Cast Bar page).
if WarlockHudOptionsCastBar.WrackPanel then
    SettingsWindow.AddPage("wrack", "Wrack", "HUD", WarlockHudOptionsCastBar.WrackPanel)
end

-- Utility Bar page: show it, and order or hide its buttons.
local utilityPanel = Panel("Grimoire - Shard Orb & Utility Bar")
do
    local b = WarlockHudUI.Builder(utilityPanel, -50)
    WarlockHudOptionsGeneral.BuildOrb({ Profile = Profile, MarkChanged = MarkChanged,
        refreshers = refreshers }, b)
    b:Space(6)
    b:Section("Utility Bar")
    b:Note("Clickable warlock tools; all work in combat. Click a tool to cast your favorite. Right-click Demon, Buffs or Stones for the list, and Shift+click a name there to make it your favorite (it gets a gold star). Key bindings: Game Menu > Options > Keybindings > Grimoire.")
    local function RefreshBar()
        if WarlockHudLauncher and WarlockHudLauncher.Refresh then WarlockHudLauncher.Refresh() end
        if WarlockHudUtilityBar then WarlockHudUtilityBar.Refresh() end
    end
    -- Without the shard orb the bar is always a row.
    local function RowStyle()
        return Profile().utilityBarStyle == "row" or Profile().launcherEnabled == false
    end
    -- The ring opens and closes on the orb only with Keep the ring open off.
    local function ClickRing() return not RowStyle() and Profile().orbRingAlwaysOpen == false end
    local function BarOn() return Profile().utilityBarEnabled ~= false end
    local function BarOff() return not BarOn() end
    b:Row({ type = "toggle", text = "Show the Utility Bar", rebuild = false,
            tooltip = "As a row, its Shards button replaces the standalone Soul Shards icon. As a ring, the shard orb does.",
            get = function() return Profile().utilityBarEnabled ~= false end,
            set = function(value)
                Profile().utilityBarEnabled = value
                RefreshBar()
            end },
        { type = "slider", text = "Button size", key = "utilityBarSize", min = 16, max = 64, hidden = BarOff })
    local bar = b:Under(BarOn)
    b:Under(function() return BarOn() and Profile().launcherEnabled ~= false end):Row({ type = "dropdown", text = "Style", menuWidth = 170,
            values = { { key = "orb", label = "Ring around the orb" }, { key = "row", label = "Row" } },
            tooltip = "Ring around the orb (default): the buttons sit in a ring around the shard orb, which also stands in for the Shards and Windows buttons. Row: an always-visible row you move with Move everything or /grim move.",
            get = function() return Profile().utilityBarStyle or "orb" end,
            set = function(value) Profile().utilityBarStyle = value end,
            onChange = function() MarkChanged(); RefreshBar() end },
        { type = "toggle", text = "Keep the ring open", key = "orbRingAlwaysOpen", default = true,
            onChange = function() MarkChanged(); RefreshBar() end,
            hidden = function() return RowStyle() end,
            tooltip = "On (default): the ring stays around the orb. Off: left-click the orb to open and close it (it stays open or closed across logouts), and more options appear at the bottom of this page." })
    -- A row (style Row, or the orb off): where it sits.
    local rowOnly = b:Under(function() return BarOn() and RowStyle() end)
    rowOnly:Buttons({ { text = "Reset row position", width = 150,
        tooltip = "Puts the row back where the shard orb sits (or would). Move it with Move everything or /grim move.",
        onClick = function()
            Profile().utilityBarX, Profile().utilityBarY = nil, nil
            RefreshBar()
        end } })
    bar:Section("Buttons", "Drag the grips to reorder. The checkmark shows or hides a button. Hover a button for what it does.")
    local canvas, gridY = bar:Canvas(185)
    local resetOrder = function()
        Profile().utilityBarOrder = { "ubshards", "ubdemon", "ubbuffs", "ubstones", "ubsacrifice", "ubsummon", "ubwindows" }
        for _, key in ipairs(Profile().utilityBarOrder) do Profile().enabled[key] = nil end
        MarkChanged(false)
    end
    -- OrderSection draws from y - 29 below its title; the title line sits
    -- just above the grid box.
    OrderSection(canvas, "", "utilityBarOrder",
        { "ubshards", "ubdemon", "ubbuffs", "ubstones", "ubsacrifice", "ubsummon", "ubwindows" }, gridY - 10, 5,
        resetOrder, 162, 68, true, true, 80, 76)

    -- Only for a ring that opens on click.
    local ring = b:Under(function() return BarOn() and ClickRing() end)
    ring:Section("Ring that opens on click")
    ring:Row({ type = "toggle", text = "Animate the ring", key = "orbRingAnimate", default = true, rebuild = false,
            onChange = function() MarkChanged(false); RefreshBar() end,
            tooltip = "The ring grows out of the orb as it opens and shrinks back as it closes (out of combat; in combat it opens and closes at once)." },
        { type = "spacer" })
    ring:Row({ type = "slider", text = "Auto-close the ring after (s)", key = "orbAutoClose", default = 0,
            min = 0, max = 30, step = 1, rebuild = false,
            tooltip = "0 (default): the ring stays open until you close it. Otherwise, out of combat, the ring closes this many seconds after the pointer leaves the orb, the ring and its lists." },
        { type = "toggle", text = "Close the ring after a cast", key = "orbCloseAfterCast", default = false,
            rebuild = false, onChange = function() MarkChanged(false); RefreshBar() end,
            tooltip = "Off (default): clicking a tool in the ring casts it and the ring stays open. On: casting from the ring or one of its lists closes the ring, in combat too." })
    ring:Section("Pinned under the orb", "Pinned buttons sit in a row under the orb and stay out while the ring is closed.")
    local function Pin(key, text)
        return { type = "toggle", text = text, rebuild = false,
            get = function()
                local pins = Profile().utilityPinned
                return type(pins) == "table" and pins[key] == true
            end,
            set = function(value)
                local p = Profile()
                if type(p.utilityPinned) ~= "table" then p.utilityPinned = {} end
                p.utilityPinned[key] = value and true or nil
                MarkChanged(false)
                RefreshBar()
            end }
    end
    ring:Row(Pin("demon", "Demon"), Pin("buffs", "Buffs"))
    ring:Row(Pin("stones", "Stones"), Pin("sacrifice", "Demonic Sacrifice"))
    ring:Row(Pin("summon", "Ritual of Summoning"), { type = "spacer" })
end
refreshers[#refreshers + 1] = function()
    if WarlockHudUtilityBar and WarlockHudUtilityBar.Refresh then
        WarlockHudUtilityBar.Refresh()
    end
end
SettingsWindow.AddPage("utilitybar", "Shard Orb & Utility Bar", "HUD", utilityPanel)
SettingsWindow.AddPage("pethealth", "Demon", "Warlock", petHealthAlert)
SettingsWindow.AddPage("tapwise", "TapWise", "Warlock", WarlockHudOptionsTapWise.Build({
    Panel = Panel,
    Text = Text,
    Check = Check,
    Button = Button,
    Profile = Profile,
    MarkChanged = MarkChanged,
    refreshers = refreshers,
}))
SettingsWindow.AddPage("shards", "Soul Shards", "Warlock", shards)
SettingsWindow.AddPage("stones", "Stones & Reagents", "Warlock", stones)
SettingsWindow.AddPage("review", "Fight Review", "Warlock", WarlockHudOptionsReview.Build({
    Panel = Panel, Profile = Profile, MarkChanged = MarkChanged,
}))
-- Advanced features (timing cues) and the Tips page.
SettingsWindow.AddPage("advanced", "Advanced features", "More", WarlockHudOptionsTiming.BuildAdvanced({
    Panel = Panel, Profile = Profile, MarkChanged = MarkChanged,
}))
SettingsWindow.AddPage("pull", "Pull & Burst", "Timers", WarlockHudOptionsPull.Build({
    Panel = Panel, Profile = Profile, MarkChanged = MarkChanged,
}))
SettingsWindow.AddPage("tips", "Tips", "More", WarlockHudOptionsTiming.BuildTips({
    Panel = Panel, Profile = Profile, MarkChanged = MarkChanged,
}), { visible = function()
    local p = Profile()
    return not p or p.advTips ~= false
end, fallback = "advanced" })

-- Reagent restock, under the stones: auto-buy targets used when a vendor opens.
do
    local b = stones.whudBuilder
    b:Space(6)
    b:Section("Reagent restock", "When you open a vendor that sells these, Grimoire buys up to your target count.")
    b:Row({ type = "toggle", text = "Restock at vendors", key = "restockEnabled", default = false, rebuild = false,
            tooltip = "Buys only what is missing up to each target, never more than the gold cap per visit, and prints what it bought." },
        { type = "slider", text = "Gold cap per visit", min = 1, max = 100, rebuild = false,
            hidden = function() return Profile().restockEnabled ~= true end,
            get = function() return Profile().restockGoldCap or 5 end,
            set = function(value) Profile().restockGoldCap = value end })
    local cfgs = {}
    for _, reagent in ipairs(WarlockHudRestock.Reagents) do
        cfgs[#cfgs + 1] = { type = "slider", text = reagent.name, min = 0, max = 20, rebuild = false,
            get = function() return WarlockHudRestock.Target(Profile(), reagent) end,
            set = function(value) Profile().restockTargets[reagent.key] = value end }
    end
    local targets = b:Under(function() return Profile().restockEnabled == true end)
    for index = 1, #cfgs, 2 do targets:Row(cfgs[index], cfgs[index + 1] or { type = "spacer" }) end
end
SettingsWindow.AddPage("summons", "Summons", "Group", summons)
SettingsWindow.AddPage("raidtools", "Raid & Assignments", "Group", WarlockHudOptionsRaidTools.Build({
    Panel = Panel, Text = Text, Check = Check, Button = Button,
    Profile = Profile, MarkChanged = MarkChanged, refreshers = refreshers,
}))
SettingsWindow.AddPage("notifications", "Notifications", "Group", notifications)
SettingsWindow.AddPage("profiles", "Profiles", "Profiles", profiles)
SettingsWindow.AddPage("sharing", "Share Settings", "Profiles", sharingPanel)

-- The sidebar in Warlock Kit's order: Grimoire's own pieces first, then the
-- timers and bars, then group play, then the rest. A page added later
-- without a place here keeps its own group, after these.
SettingsWindow.Arrange({
    { nil, { "overview" } },
    { "Grimoire", { "general", "utilitybar", "shards", "stones", "buffs", "pethealth", "tapwise" } },
    { "Timers", { "bars", "castbar", "wrack", "pull", "auras", "cooldowns", "multitarget", "procs" } },
    { "Group play", { "summons", "raidtools", "notifications" } },
    { "More", { "review", "advanced", "tips", "profiles", "sharing" } },
})

-- Blizzard's AddOns list keeps one launcher entry; every page lives in the
-- Grimoire settings window.
local launcher = CreateFrame("Frame")
launcher:SetSize(720, 560)
Text(launcher, "Grimoire", 20, -20, "GameFontNormalLarge")
Text(launcher, "Grimoire settings now open in their own window.",
    20, -55, "GameFontHighlight")
Text(launcher, "Open it any time with /grim, the minimap button, or a key binding.",
    20, -78, "GameFontHighlightSmall")
Button(launcher, "Open settings", 20, -110, 160, function()
    WarlockHudSettingsWindow.Open()
end)

local category
local registration = CreateFrame("Frame")
registration:RegisterEvent("PLAYER_LOGIN")
registration:RegisterEvent("PLAYER_REGEN_ENABLED")
registration:RegisterEvent("PLAYER_REGEN_DISABLED")
registration:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
registration:SetScript("OnEvent", function(_, event)
    if event == "ACTIVE_TALENT_GROUP_CHANGED" then
        RefreshAll()
        return
    end
    if event == "PLAYER_REGEN_DISABLED" then
        RefreshAll()
        return
    end
    if event == "PLAYER_REGEN_ENABLED" then
        if dirty and api.Rebuild() then
            dirty = false
        end
        RefreshAll()
        return
    end
    api.InitializeProfiles()
    RefreshAll()
    if category then return end
    -- As Warlock Kit does it: one "Grimoire settings [Open]" row that closes
    -- the game's options and opens Grimoire's own window. The canvas page
    -- above is the fallback when this client lacks the button initializer.
    if Settings and Settings.RegisterVerticalLayoutCategory
        and CreateSettingsButtonInitializer then
        local ok = pcall(function()
            local vertical, layout = Settings.RegisterVerticalLayoutCategory("Grimoire")
            layout:AddInitializer(CreateSettingsButtonInitializer("Grimoire settings", "Open",
                function() WarlockHudSettingsWindow.Open() end,
                "Grimoire's settings are in their own window. Also from the minimap button,"
                    .. " the addon menu by the minimap, shift-right-click on the Shard Orb, or /grim.",
                true))
            Settings.RegisterAddOnCategory(vertical)
            category = vertical
        end)
        if ok then return end
    end
    if Settings and Settings.RegisterCanvasLayoutCategory then
        category = Settings.RegisterCanvasLayoutCategory(launcher, "Grimoire")
        Settings.RegisterAddOnCategory(category)
    end
end)

function WarlockHudOpenSettings(pageKey)
    return WarlockHudSettingsWindow.Open(pageKey)
end
