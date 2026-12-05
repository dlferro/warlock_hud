local api = WarlockHudAPI
local panels = {}
local refreshers = {}
local dirty = false
local NUMERIC_DEFAULTS = {
    mainSize = 48, cooldownSize = 24, buffSize = 24,
    procSize = 32, consumeSize = 24, shardSize = 32, utilityBarSize = 32,
    mainHeight = 30, manaBarHeight = 12, castBarHeight = 20,
}

local LABELS = {
    corruption = "Corruption", bane = "Banes", curse = "Curses", drain = "Drains",
    immolate = "Immolate", siphonlife = "Siphon Life", demonicbrand = "Demonic Brand",
    healthstone = "Healthstone", soulstone = "Soulstone", fear = "Fear",
    ubshards = "Soul Shards", ubdemon = "Summon demon", ubbuffs = "Warlock buffs",
    ubstones = "Stones", ubsacrifice = "Demonic Sacrifice", ubsummon = "Ritual of Summoning",
    banish = "Banish",
    conflagrate = "Conflagrate",
    deathcoil = "Death Coil", shadowward = "Shadow Ward",
    soulfire = "Soul Fire", feldomination = "Fel Domination",
    torment = "Torment",
    suffering = "Suffering",
    phaseshift = "Phase Shift",
    lashofpain = "Lash of Pain",
    soothingkiss = "Soothing Kiss",
    devourmagic = "Devour Magic",
    spelllock = "Spell Lock",
    demon = "Missing Demon Reminder",
    burningshadow = "Burning Shadow", felstamina = "Fel Stamina",
    touchoffire = "Touch of Fire", felenergy = "Fel Energy",
    soullink = "Soul Link",
    soulshards = "Soul Shards",
    armor = "Armor / Skin", wellfed = "Well Fed",
    flask = "Flask", spelldamage = "Spell Damage Elixir",
    shadow = "Shadow Damage Elixir", fire = "Fire Damage Elixir",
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
    spelldamage = "Spell Dmg", shadow = "Shadow", fire = "Fire",
    wizardoil = "Stone", weaponoil = "Oil", manaregen = "Mana", owl = "Owl",
    wickedregen = "Wicked Regen", greaterfortitude = "Greater Fortitude",
    phalanx = "Phalanx", whale = "Whale",
    demonicbrand = "Brand", demon = "Missing Demon",
    ubshards = "Shards", ubdemon = "Demon", ubbuffs = "Buffs", ubstones = "Stones",
    ubsacrifice = "Sacrifice", ubsummon = "Summon" }

local ICON_HELP = {
    corruption = "Target DoT. Shows its active aura countdown.",
    immolate = "Target DoT. Shows its active aura countdown.",
    bane = "Banes share one Target DoTs icon slot. Choose its idle image on Tracked Auras.",
    curse = "Curses share one Target DoTs icon slot. Choose its idle image on Tracked Auras.",
    drain = "Drains share one Target DoTs icon slot. Choose its idle image on Tracked Auras.",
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
    torment = "Shows the active pet's Torment ability and its cooldown when known (Voidwalker).",
    suffering = "Shows the active Voidwalker's Suffering ability and its cooldown when known.",
    phaseshift = "Shows the active Imp's Phase Shift ability and its cooldown when known.",
    lashofpain = "Shows the active Succubus or Incubus's Lash of Pain ability and its cooldown when known.",
    soothingkiss = "Shows the active Succubus or Incubus's Soothing Kiss ability and its cooldown when known.",
    devourmagic = "Shows the active Felhunter's Devour Magic ability and its cooldown when known.",
    spelllock = "Shows the active Felhunter's Spell Lock ability and its cooldown when known.",
    demon = "Flash a warning when no demon is summoned and no active Demonic Sacrifice is detected.",
    burningshadow = "Imp Demonic Sacrifice: increases Shadow damage. Tracks its native aura duration.",
    felstamina = "Voidwalker Demonic Sacrifice: restores health over time. Tracks its native aura duration.",
    touchoffire = "Succubus or Incubus Demonic Sacrifice: increases Fire damage. Tracks its native aura duration.",
    felenergy = "Felhunter Demonic Sacrifice: restores mana over time. Tracks its native aura duration.",
    soullink = "Remind you when Soul Link is known, a demon is summoned, and the buff is confirmed missing.",
    racial1 = "Shows an available racial ability and its cooldown.",
    racial2 = "Shows a second racial ability when available.",
    armor = "Demon Armor or Demon Skin. Glows when missing.",
    wellfed = "Well Fed. Glows when missing.",
    flask = "Flask of Supreme Power effect. Native aura countdown.",
    spelldamage = "Lesser, regular, or Greater Arcane Elixir effect. Native aura countdown.",
    shadow = "Shadow Power elixir effect. Native aura countdown.",
    fire = "Fire Power or Greater Firepower elixir effect. Native aura countdown.",
    wizardoil = "Wizard Oil, Firestone, or Spellstone on your weapon. Firestone shows its remaining time when readable. Available before learning a stone spell; protected states may delay updates.",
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
    for _, refresh in ipairs(refreshers) do refresh() end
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

local function Text(parent, value, x, y, font)
    local label = parent:CreateFontString(nil, "ARTWORK", font or "GameFontNormal")
    label:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    label:SetText(value)
    return label
end

local function Button(parent, label, x, y, width, onClick)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width, 24)
    button:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    button:SetText(label)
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
    UtilityShards = function()
        return Profile().utilityBarEnabled ~= false and Profile().enabled.ubshards ~= false
    end,
}

local function Check(parent, x, y, label, getValue, setValue, tooltip, needsRebuild,
    checkSize, labelGap)
    checkSize = checkSize or 22
    labelGap = labelGap or 5
    local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    check:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    check:SetSize(checkSize, checkSize)
    local textOffset = checkSize + labelGap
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
        print("|cffff7a7aWarlock HUD:|r HUD update is still pending.")
        return
    end
    dirty = false
    RefreshAll()
end

local function ApplyFooter(parent)
    local status = Text(parent, "", 20, -530, "GameFontHighlightSmall")
    local button = Button(parent, "Retry HUD Update", 430, -520, 150, RetryHudUpdate)
    local function RefreshFooter()
        button:SetShown(dirty)
        button:SetEnabled(dirty and CanRebuild())
        if not dirty then
            status:SetText("")
        elseif InCombatLockdown() then
            status:SetText("Saved; HUD updates after combat.")
        elseif not CanRebuild() then
            status:SetText("Saved; waiting for aura access.")
        else
            status:SetText("Saved; HUD update pending.")
        end
    end
    parent:SetScript("OnUpdate", function(self, elapsed)
        if not dirty then return end
        self.refreshElapsed = (self.refreshElapsed or 0) + elapsed
        if self.refreshElapsed >= 0.5 then
            self.refreshElapsed = 0
            RefreshFooter()
        end
    end)
    refreshers[#refreshers + 1] = RefreshFooter
end

local function Panel(name, hasFooter)
    local frame = CreateFrame("Frame")
    frame:SetSize(720, 560)
    frame.title = Text(frame, name, 20, -20, "GameFontNormalLarge")
    frame:SetScript("OnShow", RefreshAll)
    panels[#panels + 1] = frame
    if hasFooter ~= false then ApplyFooter(frame) end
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
        feldomination = 18708, torment = 3716,
        suffering = 17735, phaseshift = 4511, lashofpain = 7814,
        soothingkiss = 6360, devourmagic = 19505, spelllock = 19244,
        armor = 706, wellfed = 19705, flask = 17628,
        spelldamage = 16889, shadow = 11474, fire = 26276,
        manaregen = 24363,
        owl = 1250940, wickedregen = 1250932, greaterfortitude = 1250931,
        phalanx = 1250920, whale = 1250797,
        demon = 5500, burningshadow = 18789, felstamina = 18790,
        touchoffire = 18791, felenergy = 18792, soullink = 19028,
        fort = 1243, motw = 1126, int = 1459,
        spirit = 14752, kings = 20217, salv = 1038,
        thorns = 467, breath = 5697, ubdemon = 688, ubbuffs = 706, ubsacrifice = 18788, ubsummon = 698,
        powerinfusion = 10060, nightfall = 17941, soulharvest = 1242853,
    }
    local itemIDs = {
        owl = 250337, wickedregen = 250336, greaterfortitude = 250335,
        phalanx = 250329, whale = 250348,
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

local iconDemo
local function ShowIconDemo()
    if iconDemo and iconDemo:IsShown() then
        iconDemo:Hide()
        RefreshAll()
        return
    end
    if not CanRebuild() then
        print("|cffff7a7aWarlock HUD:|r Start the HUD demo after combat.")
        return
    end
    local anchors = api.GetDemoAnchors and api.GetDemoAnchors()
    if not anchors then
        print("|cffff7a7aWarlock HUD:|r Enable Warlock HUD to preview its bars on screen.")
        return
    end
    if iconDemo and iconDemo:GetParent() ~= anchors.root then iconDemo = nil end
    if not iconDemo then
        local demo = CreateFrame("Frame", nil, anchors.root)
        demo:SetAllPoints(UIParent)
        demo:SetFrameStrata("DIALOG")
        local close = Button(demo, "End HUD demo", 0, 0, 140, function()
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

        DemoRow("Target DoTs", api.MainKeys, "mainOrder", "mainSize", anchors.main)
        DemoRow("Utility", api.CooldownKeys, "cooldownOrder", "cooldownSize", anchors.utility)
        if Profile().combinedMissingBar ~= false then
            -- The combined bar shows buffs, then consumes, packed from the left.
            local combined = {}
            for _, key in ipairs(Profile().missingBarOrder or {}) do
                combined[#combined + 1] = key
            end
            DemoRow("Missing buffs", nil, "buffOrder", "buffSize", anchors.buffs, combined)
        else
            DemoRow("Consumes", api.ConsumeKeys, "consumeOrder", "consumeSize", anchors.consumes)
            DemoRow("Buffs", api.BuffKeys, "buffOrder", "buffSize", anchors.buffs)
        end
        if Profile().procStyle == "icons" then
            DemoRow("Procs", api.ProcKeys, "procOrder", "procSize", anchors.procs)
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
        DemoRow("Soul Shards", { "soulshards" }, nil, "shardSize", shardAnchor)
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
        local reset = Button(parent, "Reset Row", 480, y + 8, 100, onReset)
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
                mark:SetColorTexture(1, 0.82, 0.25, 1)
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
                GameTooltip:AddLine("Drag this icon tile by its gold grip to reorder it.",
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

local function LinkedTargetUtilityRows(parent)
    local keys = { "mainOrder", "cooldownOrder" }
    local titles = { "Target DoTs", "Utility" }
    local strips = {}
    local allKeys = #api.MainKeys + #api.CooldownKeys
    local columns, boxColumns, cellWidth, cellHeight = 11, 12, 50, 38
    local gridRows = math.max(1, math.ceil(allKeys / columns))
    local firstTitleY = -185
    local gridHeight = gridRows * cellHeight + 18
    local secondTitleY = firstTitleY - 20 - gridHeight - 15
    local nameplatesY = secondTitleY - 20 - gridHeight - 10
    local resetY = nameplatesY - 48

    local function ResetBoth()
        local defaults = DefaultProfile()
        ResetRowValues("mainSize", "mainOrder", api.MainKeys, defaults)
        Profile().mainHeight = math.floor(Profile().mainSize * 0.625 + 0.5)
        ResetRowValues("cooldownSize", "cooldownOrder", api.CooldownKeys, defaults)
        WarlockHudSpecAuras.ResetOrder(Profile())
        MarkChanged()
    end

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
                mark:SetColorTexture(1, 0.82, 0.25, 1)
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
                        .. " Check it to add it, or pick effects on Tracked Auras.",
                        1, 0.82, 0, true)
                end
                GameTooltip:AddLine("Drag this icon tile by its gold grip. Drop in either grid to reorder or move it.",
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
                                local destinationCount = #destination
                                local row = math.max(1, math.min(visibleRows,
                                    math.floor((top - cursorY) / cellHeight) + 1))
                                local rowCount = math.max(0, math.min(columns,
                                    destinationCount - (row - 1) * columns))
                                local rowOffset = (strip:GetWidth() - rowCount * cellWidth) / 2
                                local column = math.max(1, math.min(columns,
                                    math.floor((cursorX - stripLeft - rowOffset) / cellWidth) + 1))
                                local slot = (row - 1) * columns + column
                                table.remove(source, sourceIndex)
                                if source == destination and slot > sourceIndex then
                                    slot = slot - 1
                                end
                                table.insert(destination, math.min(slot, #destination + 1), self.key)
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
                    entry.label:SetText(TILE_LABELS[key] or DisplayName(key))
                end
            end
        end
    end
    local reset = Button(parent, "Reset Both Rows", 300, resetY, 140, ResetBoth)
    reset:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Reset Target DoTs and Utility")
        GameTooltip:AddLine(
            "Restores both rows' icon sizes, order, and visibility. Edit Mode positions stay.",
            1, 1, 1, true)
        GameTooltip:Show()
    end)
    reset:SetScript("OnLeave", function() GameTooltip:Hide() end)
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
    text = "Reset %s settings in the current profile?\nEdit Mode positions are kept.",
    button1 = "Reset Page",
    button2 = CANCEL,
    OnAccept = function(_, reset) if reset then reset() end end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
}

local function ResetPageButton(parent, pageName, reset, x, y)
    Button(parent, "Reset Page", x or 300, y or -520, 110, function()
        StaticPopup_Show("WARLOCKHUD_RESET_PAGE", pageName, nil, reset)
    end)
end

local layout = Panel("Warlock HUD - Rows & Layout")
local general = Panel("Warlock HUD - General", false)
local assignmentsPanel = Panel("Warlock HUD - Assignments", false)
local fonts = Panel("Warlock HUD - Fonts")
Text(fonts, "Choose a built-in font and set sizes for HUD text.",
    20, -50, "GameFontHighlightSmall")
local function FontSelector(label, key, y, sizeKey)
    Text(fonts, label, 20, y, "GameFontNormal")
    local menu = CreateFrame("Frame", nil, fonts, "UIDropDownMenuTemplate")
    menu:SetPoint("TOPLEFT", fonts, "TOPLEFT", 190, y + 16)
    UIDropDownMenu_SetWidth(menu, 175)
    UIDropDownMenu_Initialize(menu, function(_, level)
        for _, choice in ipairs(WarlockHudFonts.Choices) do
            local info = UIDropDownMenu_CreateInfo()
            info.text = choice.label
            local current = Profile()
            info.checked = ((current and current[key]) or "default") == choice.key
            info.func = function()
                Profile()[key] = choice.key ~= "default" and choice.key or nil
                MarkChanged()
            end
            UIDropDownMenu_AddButton(info, level)
        end
    end)
    local preview = Text(fonts, "", 445, y, "GameFontHighlight")
    refreshers[#refreshers + 1] = function()
        local selected = Profile()[key] or "default"
        for _, choice in ipairs(WarlockHudFonts.Choices) do
            if choice.key == selected then
                UIDropDownMenu_SetText(menu, choice.label)
                preview:SetText(choice.label)
                break
            end
        end
        local path, size, flags = GameFontHighlight:GetFont()
        preview:SetFont(path, size, flags)
        WarlockHudFonts.Apply(preview, Profile(), sizeKey, 16, key)
    end
end
FontSelector("Main HUD font", "fontFace", -85, "fontIconSize")
FontSelector("Multi-Target font", "multiTargetFontFace", -145, "fontMultiTargetSize")
local function FontSizeControl(label, key, y, minimum, maximum, suggested)
    Text(fonts, label, 20, y, "GameFontNormal")
    local slider = CreateFrame("Slider", nil, fonts, "OptionsSliderTemplate")
    slider:SetSize(165, 17)
    slider:SetPoint("TOPLEFT", fonts, "TOPLEFT", 220, y + 2)
    slider:SetMinMaxValues(minimum, maximum)
    slider:SetValueStep(1)
    local valueText = Text(fonts, "", 440, y, "GameFontHighlight")
    local function Commit(value)
        value = math.max(minimum, math.min(maximum, math.floor(value + 0.5)))
        if Profile()[key] ~= value then
            Profile()[key] = value
            MarkChanged()
        end
    end
    slider:SetScript("OnValueChanged", function(_, value)
        valueText:SetText(math.floor(value + 0.5) .. " px")
    end)
    slider:SetScript("OnMouseUp", function(self) Commit(self:GetValue()) end)
    Button(fonts, "-", 185, y + 4, 24, function()
        Commit((Profile()[key] or suggested) - 1)
    end)
    Button(fonts, "+", 395, y + 4, 24, function()
        Commit((Profile()[key] or suggested) + 1)
    end)
    Button(fonts, "Default", 535, y + 4, 90, function()
        if Profile()[key] ~= nil then
            Profile()[key] = nil
            MarkChanged()
        end
    end)
    refreshers[#refreshers + 1] = function()
        slider:SetValue(Profile()[key] or suggested)
        valueText:SetText(Profile()[key] and (Profile()[key] .. " px") or "Default")
    end
end
FontSizeControl("Icon counts and Soulstone", "fontIconSize", -220, 8, 24, 12)
FontSizeControl("Target aura countdowns", "fontTimerSize", -285, 8, 30, 14)
FontSizeControl("Multi-Target labels", "fontMultiTargetSize", -350, 8, 18, 10)
FontSizeControl("Multi-Target countdowns", "fontMultiTargetTimerSize", -415, 8, 24, 10)
Text(fonts, "Changes save immediately. HUD visuals update when combat and aura state allow it.",
    20, -470, "GameFontHighlightSmall")
ResetPageButton(fonts, "Fonts", function()
    local p = Profile()
    p.fontFace, p.fontIconSize, p.fontTimerSize = nil, nil, nil
    p.multiTargetFontFace = nil
    p.fontMultiTargetSize, p.fontMultiTargetTimerSize = nil, nil
    MarkChanged()
end)
local multiDotPanel = Panel("Warlock HUD - Multi-Target DoTs", false)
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
WarlockHudOptionsRows.BuildLayout({
    api = api,
    layout = layout,
    Text = Text,
    Check = Check,
    SizeSlider = SizeSlider,
    OrderSection = OrderSection,
    LinkedTargetUtilityRows = LinkedTargetUtilityRows,
    ResetRowValues = ResetRowValues,
    ResetPageButton = ResetPageButton,
    DefaultProfile = DefaultProfile,
    Profile = Profile,
    MarkChanged = MarkChanged,
})

local consumeLayout = WarlockHudOptionsRows.BuildConsumes({
    api = api,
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
})

Text(assignmentsPanel, "Assignments Window", 20, -55, "GameFontNormal")
Text(assignmentsPanel, "Open the group assignment window.",
    20, -82, "GameFontHighlightSmall")
Button(assignmentsPanel, "Group Assignments", 20, -108, 165, function()
    if WarlockHudOpenAssignments then WarlockHudOpenAssignments() end
end)
Text(assignmentsPanel, "Scale applies to the Assignments window only.",
    20, -150, "GameFontHighlightSmall")
Text(assignmentsPanel, "Window scale", 20, -190, "GameFontHighlight")
local assignmentScaleValue = Text(assignmentsPanel, "100%", 400, -190,
    "GameFontHighlight")
local assignmentScaleSlider = CreateFrame("Slider", nil, assignmentsPanel,
    "OptionsSliderTemplate")
assignmentScaleSlider:SetSize(165, 17)
assignmentScaleSlider:SetPoint("TOPLEFT", assignmentsPanel, "TOPLEFT", 203, -187)
assignmentScaleSlider:SetMinMaxValues(50, 100)
assignmentScaleSlider:SetValueStep(5)
assignmentScaleSlider:SetScript("OnValueChanged", function(_, value)
    local percent = math.max(50,
        math.min(100, math.floor(value / 5 + 0.5) * 5))
    assignmentScaleValue:SetText(percent .. "%")
    local p = Profile()
    if p and p.assignmentWindowScale ~= percent / 100 then
        p.assignmentWindowScale = percent / 100
        if WarlockHudSetAssignmentWindowScale then
            WarlockHudSetAssignmentWindowScale(p.assignmentWindowScale)
        end
        MarkChanged(false)
    end
end)
refreshers[#refreshers + 1] = function()
    assignmentScaleSlider:SetValue(math.floor(((Profile().assignmentWindowScale
        or 1) * 100) / 5 + 0.5) * 5)
end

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
SettingsWindow.AddPage("layout", "Rows & Layout", "HUD", layout)
SettingsWindow.AddPage("auras", "Tracked Auras", "HUD", spells)
SettingsWindow.AddPage("multitarget", "Multi-Target DoTs", "HUD", multiDotPanel)
-- With the combined bar on, buffs and consumes are one bar, so they share
-- the Buffs page and the Consumes page leaves the sidebar.
local function CombinedBar() return Profile().combinedMissingBar ~= false end
SettingsWindow.AddPage("consumes", "Consumes", "HUD", consumeLayout, {
    visible = function() return not CombinedBar() end, fallback = "buffs",
})
SettingsWindow.AddPage("buffs", "Buffs", "HUD", buffLayout, {
    label = function() return CombinedBar() and "Buffs & Consumes" or "Buffs" end,
})
refreshers[#refreshers + 1] = function() SettingsWindow.Refresh() end
SettingsWindow.AddPage("procs", "Procs", "HUD", procLayout)

-- Mana & Cast Bars page: the bars attached to the Target DoTs row.
local barsPanel = Panel("Warlock HUD - Mana & Cast Bars")
Text(barsPanel, "Both bars are attached to the Target DoTs row: they move with it in Edit Mode and match its width.",
    20, -50, "GameFontHighlightSmall")
Text(barsPanel, "Mana bar", 20, -80, "GameFontNormal")
Check(barsPanel, 20, -105, "Show the mana bar above Target DoTs",
    function() return Profile().manaBarEnabled ~= false end,
    function(value) Profile().manaBarEnabled = value end,
    "A thin blue bar with your current mana. Forever hides your mana numbers in combat; the bar still fills from the hidden value.")
Check(barsPanel, 20, -135, "Show the mana value on the bar",
    function() return Profile().manaBarText ~= false end,
    function(value) Profile().manaBarText = value end)
SizeSlider(barsPanel, "Mana bar height", "manaBarHeight", 6, 30, 20, -170)
Text(barsPanel, "Cast bar", 20, -215, "GameFontNormal")
Check(barsPanel, 20, -240, "Show the cast bar under the HUD",
    function() return Profile().castBarEnabled ~= false end,
    function(value) Profile().castBarEnabled = value end,
    "Spell icon, name, elapsed / total time. It sits under the Utility row when that row is just below Target DoTs, otherwise under Target DoTs. Blizzard's own cast bar is not changed.")
Check(barsPanel, 20, -270, "Show latency",
    function() return Profile().castBarLatency ~= false end,
    function(value) Profile().castBarLatency = value end,
    "Red end of the bar: your world latency. Casting the next spell once the bar reaches the red part queues it without a gap.")
SizeSlider(barsPanel, "Cast bar height", "castBarHeight", 10, 40, 20, -305)
Button(barsPanel, "Test cast bar", 20, -350, 140, function()
    if not (WarlockHudBars and WarlockHudBars.TestCast(2.5)) then
        print("|cffff7a7aWarlock HUD:|r The HUD must be built and the cast bar on to test it.")
    end
end)
ResetPageButton(barsPanel, "Mana & Cast Bars", function()
    local p = Profile()
    p.manaBarEnabled, p.manaBarText, p.manaBarHeight = true, true, 12
    p.castBarEnabled, p.castBarLatency, p.castBarHeight = true, true, 20
    MarkChanged()
end, 470, -350)
SettingsWindow.AddPage("bars", "Mana & Cast Bars", "HUD", barsPanel)

-- Utility Bar page: show it, and order or hide its buttons.
local utilityPanel = Panel("Warlock HUD - Utility Bar")
Text(utilityPanel, "Clickable warlock tools. Hover Demon, Buffs and Stones out of combat for more choices; move the bar in Edit Mode.",
    20, -50, "GameFontHighlightSmall")
Check(utilityPanel, 20, -75, "Show the utility bar",
    function() return Profile().utilityBarEnabled ~= false end,
    function(value)
        Profile().utilityBarEnabled = value
        if WarlockHudUtilityBar then WarlockHudUtilityBar.Refresh() end
    end, "Its Shards button replaces the standalone Soul Shards icon.")
OrderSection(utilityPanel, "Buttons", "utilityBarOrder",
    { "ubshards", "ubdemon", "ubbuffs", "ubstones", "ubsacrifice", "ubsummon" }, -120, 5, function()
        Profile().utilityBarOrder = { "ubshards", "ubdemon", "ubbuffs", "ubstones", "ubsacrifice", "ubsummon" }
        for _, key in ipairs(Profile().utilityBarOrder) do Profile().enabled[key] = nil end
        MarkChanged(false)
    end, 162, 68, true, true, 80, 76)
Text(utilityPanel, "Drag the gold grips to reorder. The checkmark shows or hides a button.",
    20, -230, "GameFontHighlightSmall")
Text(utilityPanel, "Shards: click trims one shard above your keep count (see Soul Shards).",
    20, -260, "GameFontHighlightSmall")
Text(utilityPanel, "Demon: click summons your last pick. Buffs: click casts your armor.",
    20, -278, "GameFontHighlightSmall")
Text(utilityPanel, "Stones: click uses or creates a Healthstone; hover for Soulstone and weapon stone.",
    20, -296, "GameFontHighlightSmall")
Text(utilityPanel, "Icon size", 20, -330, "GameFontNormal")
SizeSlider(utilityPanel, "Utility button size", "utilityBarSize", 16, 64, 20, -355)
refreshers[#refreshers + 1] = function()
    if WarlockHudUtilityBar and WarlockHudUtilityBar.Refresh then
        WarlockHudUtilityBar.Refresh()
    end
end
SettingsWindow.AddPage("utilitybar", "Utility Bar", "HUD", utilityPanel)
SettingsWindow.AddPage("fonts", "Fonts", "HUD", fonts)
SettingsWindow.AddPage("pethealth", "Pet Health Alert", "Warlock", petHealthAlert)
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
SettingsWindow.AddPage("stones", "Stones", "Warlock", stones)

-- Reagents page: auto-buy targets used when a vendor opens.
local reagentsPanel = Panel("Warlock HUD - Reagents")
Text(reagentsPanel, "When you open a vendor that sells these, Warlock HUD buys up to your target count.",
    20, -50, "GameFontHighlightSmall")
Check(reagentsPanel, 20, -75, "Restock reagents automatically at vendors",
    function() return Profile().restockEnabled == true end,
    function(value) Profile().restockEnabled = value end,
    "Buys only what is missing up to each target, never more than the gold cap per visit, and prints what it bought.",
    false)
local function ReagentSlider(label, y, minimum, maximum, getValue, setValue, suffix)
    Text(reagentsPanel, label, 20, y - 5, "GameFontHighlight")
    local valueText = Text(reagentsPanel, "", 400, y - 5, "GameFontHighlight")
    local slider = CreateFrame("Slider", nil, reagentsPanel, "OptionsSliderTemplate")
    slider:SetSize(165, 17)
    slider:SetPoint("TOPLEFT", reagentsPanel, "TOPLEFT", 210, y - 3)
    slider:SetMinMaxValues(minimum, maximum)
    slider:SetValueStep(1)
    slider:SetObeyStepOnDrag(true)
    slider:SetScript("OnValueChanged", function(_, value)
        value = math.floor(value + 0.5)
        valueText:SetText(value .. (suffix or ""))
        if getValue() ~= value then setValue(value) end
    end)
    refreshers[#refreshers + 1] = function() slider:SetValue(getValue()) end
end
Text(reagentsPanel, "Targets", 20, -120, "GameFontNormal")
for index, reagent in ipairs(WarlockHudRestock.Reagents) do
    ReagentSlider(reagent.name, -150 - (index - 1) * 35, 0, 20,
        function() return WarlockHudRestock.Target(Profile(), reagent) end,
        function(value) Profile().restockTargets[reagent.key] = value end)
end
local capY = -150 - #WarlockHudRestock.Reagents * 35 - 20
Text(reagentsPanel, "Spending", 20, capY, "GameFontNormal")
ReagentSlider("Gold cap per vendor visit", capY - 30, 1, 100,
    function() return Profile().restockGoldCap or 5 end,
    function(value) Profile().restockGoldCap = value end, "g")
SettingsWindow.AddPage("reagents", "Reagents", "Warlock", reagentsPanel)
SettingsWindow.AddPage("summons", "Summons", "Group", summons)
SettingsWindow.AddPage("assignments", "Assignments", "Group", assignmentsPanel)
SettingsWindow.AddPage("raidtools", "Raid Tools", "Group", WarlockHudOptionsRaidTools.Build({
    Panel = Panel, Text = Text, Check = Check, Button = Button,
    Profile = Profile, MarkChanged = MarkChanged, refreshers = refreshers,
}))
SettingsWindow.AddPage("notifications", "Notifications", "Group", notifications)
SettingsWindow.AddPage("profiles", "Profiles", "Profiles", profiles)
SettingsWindow.AddPage("sharing", "Share Settings", "Profiles", sharingPanel)

-- Blizzard's AddOns list keeps one launcher entry; every page lives in the
-- Warlock HUD settings window.
local launcher = CreateFrame("Frame")
launcher:SetSize(720, 560)
Text(launcher, "Warlock HUD", 20, -20, "GameFontNormalLarge")
Text(launcher, "Warlock HUD settings now open in their own window.",
    20, -55, "GameFontHighlight")
Text(launcher, "Open it any time with /whud, the minimap button, or a key binding.",
    20, -78, "GameFontHighlightSmall")
Button(launcher, "Open Warlock HUD Settings", 20, -110, 220, function()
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
    if Settings and Settings.RegisterCanvasLayoutCategory then
        category = Settings.RegisterCanvasLayoutCategory(launcher, "Warlock HUD")
        Settings.RegisterAddOnCategory(category)
    end
end)

function WarlockHudOpenSettings(pageKey)
    return WarlockHudSettingsWindow.Open(pageKey)
end
