-- Blizzard selects and renders each aura; this addon never reads target aura
-- data or computes a timer. Each spell rank has its own aura ID.
local SPELLS = WarlockHudEffects.Spells
local ICON_SIZE = 48
local ICON_HEIGHT = 30
local COOLDOWN_ICON_SIZE = 24
local COOLDOWN_ICON_HEIGHT = 24
local BUFF_ICON_SIZE = 24
local consumeState = { size = 24, keys = {
    "wellfed", "flask", "spelldamage", "shadow", "fire", "wizardoil", "weaponoil",
    "manaregen", "owl", "wickedregen", "greaterfortitude", "phalanx", "whale", "mongoose",
}, glows = {} }
local PROC_ICON_SIZE = 32
-- Adjacent one-pixel borders overlap to form one shared divider.
local ICON_SPACING = 1
local BORDER_SIZE = 1
local ICON_CROP = (1 - 1 / 1.3) / 2

-- Texture coordinates that fill a width x height icon without stretching:
-- a short icon shows a horizontal band from the middle of the artwork.
-- A global, not a local: Build() is at Lua 5.1's 60-upvalue limit.
function WarlockHudIconCoords(width, height)
    local left, right, top, bottom = ICON_CROP, 1 - ICON_CROP, ICON_CROP, 1 - ICON_CROP
    if type(width) == "number" and type(height) == "number" and width > 0
        and height > 0 and height ~= width then
        local span = 1 - 2 * ICON_CROP
        if height < width then
            local half = span * height / width / 2
            top, bottom = 0.5 - half, 0.5 + half
        else
            local half = span * width / height / 2
            left, right = 0.5 - half, 0.5 + half
        end
    end
    return left, right, top, bottom
end
local IN_RANGE_COLOR = CreateColor(1, 1, 1, 1)
local OUT_OF_RANGE_COLOR = CreateColor(1, 0.2, 0.2, 1)

local container
local hudRoot
local rowFrames = {}
local soulstoneLabel
local armorGlow
local wellFedGlow
local shardState = {}
local playerAuraContainer
local wellFedSlotCreated = false
local icons = {}
local itemIcons = {}
local spellCooldownIcons = {}
local groupBuffIcons = {}
WarlockHudRowVisibility = {
    masks = {},
    containers = {},
}
local lastGroupCasterClasses = {}
local pendingSpecRebuild = false
local pendingKnownRebuild = false
local pendingDemonRebuild = false
local events = CreateFrame("Frame")
local ARMOR_IDS = { 687, 696, 706, 1086, 11733, 11734, 11735 }
local ARMOR_SPELL = { name = "Demon Armor", ids = ARMOR_IDS }
local SOUL_SHARD_ID = WarlockHudShards.ItemID
local IsSoulShardBag = WarlockHudShards.IsSoulShardBag
local MAIN_KEYS = WarlockHudEffects.MainKeys
local MAIN_KEY_SET = {}
for _, key in ipairs(MAIN_KEYS) do MAIN_KEY_SET[key] = true end
local DOT_DEFAULT_SLOTS = WarlockHudEffects.DefaultSlots
local COOLDOWN_KEYS = WarlockHudPlayerEffects.CooldownKeys
local BUFF_KEYS = WarlockHudPlayerEffects.BuffKeys
local PROC_KEYS = WarlockHudPlayerEffects.ProcKeys
local PROCS = WarlockHudPlayerEffects.Procs
local BUFFS = WarlockHudPlayerEffects.Buffs
local STONES = WarlockHudPlayerEffects.Stones
local SACRIFICE_BUFFS = {}
local SACRIFICE_KEYS = { "burningshadow", "felstamina", "touchoffire", "felenergy" }
local SACRIFICE_KEY_SET = {}
for _, key in ipairs(SACRIFICE_KEYS) do SACRIFICE_KEY_SET[key] = true end
for _, buff in ipairs(BUFFS) do
    if SACRIFICE_KEY_SET[buff.key] then SACRIFICE_BUFFS[buff.key] = buff end
end
local profile
local wellFedIDs = WarlockHudPlayerEffects.WellFedIDs
-- Keep both locales: spell-name lookup is also the fallback when an aura ID
-- is not in the static list or has not yet been learned on this character.
local WELL_FED_NAMES = { "Well Fed", "Satt" }
consumeState.effects = WarlockHudPlayerEffects.Consumables
consumeState.oilEnchantIDs = WarlockHudPlayerEffects.OilEnchantIDs
consumeState.firestoneEnchantIDs = WarlockHudPlayerEffects.FirestoneEnchantIDs
consumeState.spellstoneEnchantIDs = WarlockHudPlayerEffects.SpellstoneEnchantIDs
consumeState.firestoneEnchantIconID = WarlockHudPlayerEffects.FirestoneEnchantIconID
consumeState.spellstoneEnchantIconID = WarlockHudPlayerEffects.SpellstoneEnchantIconID
local buffIDs = {}
local buffSlotCreated = {}
-- Combined missing bar: set at build time so layout always matches the widgets
-- that exist. Active buffs and consumes get no native aura button in this mode.
local missingBar = { built = false, buffs = {}, consumes = {}, order = {} }

for _, buff in ipairs(BUFFS) do
    buffIDs[buff.key] = {}
    for _, id in ipairs(buff.ids) do buffIDs[buff.key][id] = true end
end

local function LearnBuffs()
    if not C_UnitAuras or not C_UnitAuras.GetAuraDataBySpellName
        or InCombatLockdown()
        or (C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret()) then
        return
    end
    for _, buff in ipairs(BUFFS) do
        for _, name in ipairs(buff.names) do
            local ok, spellID = pcall(function()
                local aura = C_UnitAuras.GetAuraDataBySpellName("player", name, "HELPFUL")
                if aura then return aura.spellId end
            end)
            if ok and (not issecretvalue or not issecretvalue(spellID))
                and type(spellID) == "number" and not buffIDs[buff.key][spellID] then
                buffIDs[buff.key][spellID] = true
                WarlockHudDB.buffIDs = WarlockHudDB.buffIDs or {}
                WarlockHudDB.buffIDs[buff.key] = WarlockHudDB.buffIDs[buff.key] or {}
                WarlockHudDB.buffIDs[buff.key][spellID] = true
                local targetContainer = buff.key == "soullink"
                    and WarlockHudRowVisibility.containers.pet or playerAuraContainer
                if targetContainer and buffSlotCreated[buff.key] then
                    targetContainer:SetAuraSlotCandidateFilters(buff.key,
                        { includeSpellIDs = buffIDs[buff.key] })
                    targetContainer:UpdateAllAuras()
                end
            end
        end
    end
end

local function LearnWellFed()
    if not C_UnitAuras or not C_UnitAuras.GetAuraDataBySpellName
        or InCombatLockdown()
        or (C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret()) then
        return
    end
    local learned = false
    for _, name in ipairs(WELL_FED_NAMES) do
        local ok, spellID = pcall(function()
            local aura = C_UnitAuras.GetAuraDataBySpellName("player", name, "HELPFUL")
            if aura then return aura.spellId end
        end)
        if ok and not (issecretvalue and issecretvalue(spellID))
            and type(spellID) == "number" and not wellFedIDs[spellID] then
            wellFedIDs[spellID] = true
            WarlockHudDB.wellFedIDs = WarlockHudDB.wellFedIDs or {}
            WarlockHudDB.wellFedIDs[spellID] = true
            learned = true
        end
    end
    if learned and consumeState.auraContainer and wellFedSlotCreated then
        consumeState.auraContainer:SetAuraSlotCandidateFilters("Well Fed", { includeSpellIDs = wellFedIDs })
        consumeState.auraContainer:UpdateAllAuras()
    end
end

local function LearnConsumables()
    if not C_UnitAuras or not C_UnitAuras.GetAuraDataBySpellName
        or InCombatLockdown()
        or (C_Secrets and C_Secrets.ShouldAurasBeSecret
            and C_Secrets.ShouldAurasBeSecret()) then return end
    for _, effect in ipairs(consumeState.effects) do
        for _, name in ipairs(effect.learnNames or {}) do
            local ok, spellID = pcall(function()
                local aura = C_UnitAuras.GetAuraDataBySpellName("player", name, "HELPFUL")
                if aura then return aura.spellId end
            end)
            if ok and (not issecretvalue or not issecretvalue(spellID))
                and type(spellID) == "number" and not effect.ids[spellID] then
                effect.ids[spellID] = true
                WarlockHudDB.consumeIDs = WarlockHudDB.consumeIDs or {}
                WarlockHudDB.consumeIDs[effect.key] = WarlockHudDB.consumeIDs[effect.key] or {}
                WarlockHudDB.consumeIDs[effect.key][spellID] = true
                if consumeState.auraContainer and consumeState.slots
                    and consumeState.slots[effect.key] then
                    consumeState.auraContainer:SetAuraSlotCandidateFilters(
                        effect.label, { includeSpellIDs = effect.ids })
                    consumeState.auraContainer:UpdateAllAuras()
                end
            end
        end
    end
end

local DEFAULT_SUMMON_KEYWORDS = WarlockHudProfile.DefaultSummonKeywords
local NormalizeSummonKeywords = WarlockHudProfile.NormalizeSummonKeywords
local NormalizeProfile = WarlockHudProfile.CreateNormalizer({
    consume = consumeState.keys, cooldown = COOLDOWN_KEYS,
    buff = BUFF_KEYS, proc = PROC_KEYS,
})

local function ActiveTalentGroup()
    local getters = {}
    if C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup then
        getters[#getters + 1] = C_SpecializationInfo.GetActiveSpecGroup
    end
    if GetActiveTalentGroup then getters[#getters + 1] = GetActiveTalentGroup end
    for _, getter in ipairs(getters) do
        local ok, group = pcall(getter)
        if ok and (not issecretvalue or not issecretvalue(group))
            and (group == 1 or group == 2) then
            return group
        end
    end
end

local function InitializeProfiles()
    if type(WarlockHudDB) ~= "table" then WarlockHudDB = {} end
    WarlockHudOnboarding.Migrate(WarlockHudDB)
    if type(WarlockHudDB.wellFedIDs) == "table" then
        for spellID, known in pairs(WarlockHudDB.wellFedIDs) do
            if type(spellID) == "number" and known then wellFedIDs[spellID] = true end
        end
    end
    if type(WarlockHudDB.consumeIDs) == "table" then
        for _, effect in ipairs(consumeState.effects) do
            local ids = WarlockHudDB.consumeIDs[effect.key]
            if type(ids) == "table" then
                for spellID, known in pairs(ids) do
                    if type(spellID) == "number" and known then
                        effect.ids[spellID] = true
                    end
                end
            end
        end
    end
    if type(WarlockHudDB.buffIDs) == "table" then
        for key, ids in pairs(WarlockHudDB.buffIDs) do
            if buffIDs[key] and type(ids) == "table" then
                for spellID, known in pairs(ids) do
                    if type(spellID) == "number" and known then buffIDs[key][spellID] = true end
                end
            end
        end
    end
    if type(WarlockHudDB.profiles) ~= "table" then
        -- Keep positions from versions that stored them at the top level.
        WarlockHudDB.profiles = { Default = NormalizeProfile({
            x = WarlockHudDB.x, y = WarlockHudDB.y,
            cooldownX = WarlockHudDB.cooldownX, cooldownY = WarlockHudDB.cooldownY,
        }) }
    end
    if not next(WarlockHudDB.profiles) then
        WarlockHudDB.profiles.Default = NormalizeProfile({})
    end
    for name, savedProfile in pairs(WarlockHudDB.profiles) do
        WarlockHudDB.profiles[name] = NormalizeProfile(savedProfile)
    end
    if type(WarlockHudDB.activeProfile) ~= "string"
        or not WarlockHudDB.profiles[WarlockHudDB.activeProfile] then
        WarlockHudDB.activeProfile = WarlockHudDB.profiles.Default and "Default"
            or next(WarlockHudDB.profiles)
    end
    if WarlockHudDB.autoSpecProfiles and type(WarlockHudDB.specProfiles) == "table" then
        local group = ActiveTalentGroup()
        local assigned = group and WarlockHudDB.specProfiles[group]
        if assigned and WarlockHudDB.profiles[assigned] then
            WarlockHudDB.activeProfile = assigned
        end
    end
    profile = WarlockHudDB.profiles[WarlockHudDB.activeProfile]
    -- Sort Target DoTs by the current spec's rotation (or its saved order).
    WarlockHudSpecAuras.ApplyOrder(profile)
    -- Load the active dual spec's proc settings.
    WarlockHudProcSpecs.Apply(profile)
    ICON_SIZE = profile.mainSize
    ICON_HEIGHT = math.min(ICON_SIZE, profile.mainHeight or ICON_SIZE)
    COOLDOWN_ICON_SIZE = profile.cooldownSize
    COOLDOWN_ICON_HEIGHT = math.min(COOLDOWN_ICON_SIZE, profile.cooldownHeight or COOLDOWN_ICON_SIZE)
    BUFF_ICON_SIZE = profile.buffSize
    consumeState.size = profile.consumeSize
    PROC_ICON_SIZE = profile.procSize
end

local playerClass, playerGUID
local function PlayerIdentity()
    if not playerClass then _, playerClass = UnitClass("player") end
    if not playerGUID then playerGUID = UnitGUID("player") end
    return playerClass, playerGUID
end

local function IsAddonEnabled()
    local class, character = PlayerIdentity()
    local overrides = WarlockHudDB and WarlockHudDB.characterEnabled
    local choice = character and overrides and overrides[character]
    if choice ~= nil then return choice == true end
    return class == "WARLOCK"
end

local function SetAddonEnabled(value)
    local _, character = PlayerIdentity()
    if not character then return end
    WarlockHudDB.characterEnabled = WarlockHudDB.characterEnabled or {}
    WarlockHudDB.characterEnabled[character] = value and true or false
    if WarlockHudRefreshWandBinding then WarlockHudRefreshWandBinding() end
end

-- Target-effect names may follow the talent-spec preset; every other key
-- (buffs, cooldowns, consumes) falls through to the saved manual choice.
local function Enabled(key)
    return profile and WarlockHudSpecAuras.Tracked(profile, key)
end

local function GetDotDefaultSpell(key)
    local selected = profile and profile.defaultDotIcons
        and profile.defaultDotIcons[key]
    local slot = DOT_DEFAULT_SLOTS[key]
    if not selected or not slot then return nil end
    for _, spell in ipairs(SPELLS) do
        if spell.slot == slot and spell.group ~= 2
            and spell.name == selected then return spell end
    end
end

local CastSpellTexture = WarlockHudSpellbook.CastSpellTexture
local KnownSpellID = WarlockHudSpellbook.KnownSpellID
local KnownSpell = WarlockHudSpellbook.KnownSpell
local LearnedAnySpell = WarlockHudSpellbook.LearnedAnySpell
local KnowsDemonicBrand = WarlockHudSpellbook.KnowsDemonicBrand
local PetSpellID = WarlockHudSpellbook.PetSpellID

-- The known rank of a Cooldowns-row spell (WarlockCooldowns entry), or nil.
-- Classic IDs first, then the spell's name, which also finds Forever's own
-- IDs. A talent's spell is known only while the talent is taken.
local function WarlockCooldownSpellID(spell)
    for _, rankID in ipairs(spell.ids) do
        if KnownSpellID(rankID) == true then return rankID end
    end
    if C_Spell and C_Spell.GetSpellIDForSpellIdentifier then
        local ok, currentID = pcall(C_Spell.GetSpellIDForSpellIdentifier, spell.name)
        if ok and type(currentID) == "number"
            and not (issecretvalue and issecretvalue(currentID))
            and KnownSpellID(currentID) == true then
            return currentID
        end
    end
end
local DRAIN_SOUL_SPELL
for _, spell in ipairs(SPELLS) do
    if spell.name == "Drain Soul" then DRAIN_SOUL_SPELL = spell; break end
end
WarlockHudRowVisibility.KnowsDemonicBrand = KnowsDemonicBrand
WarlockHudRowVisibility.ConflagrateSpellID = WarlockHudSpellbook.ConflagrateSpellID

local function FeatureSpellLearned(key)
    if key == "soulshards" then
        return DRAIN_SOUL_SPELL ~= nil
            and LearnedAnySpell({ DRAIN_SOUL_SPELL.name }, DRAIN_SOUL_SPELL.ids)
    end
    for _, stone in ipairs(STONES) do
        local stoneKey = stone.name == "Healthstone" and "healthstone" or "soulstone"
        if stoneKey == key then
            return LearnedAnySpell(stone.learnNames, stone.learnIDs)
        end
    end
    return true
end

function WarlockHudRowVisibility.RefreshConflagrate()
    local entry = groupBuffIcons.conflagrate
    if not entry then return end
    if C_Secrets and C_Secrets.ShouldAurasBeSecret
        and C_Secrets.ShouldAurasBeSecret() then
        entry.icon:SetDesaturated(true)
        entry.glow:Hide()
        return
    end
    local immolateActive = false
    for _, button in ipairs(entry.immolateButtons) do
        local ok, shown = pcall(button.IsShown, button)
        if not ok or (issecretvalue and issecretvalue(shown)) then
            entry.icon:SetDesaturated(true)
            entry.glow:Hide()
            return
        end
        if shown then
            immolateActive = true
            break
        end
    end
    entry.icon:SetDesaturated(not immolateActive)
    entry.glow:SetShown(immolateActive)
    if not immolateActive then entry.icon:SetAlpha(1) end
end

local function VisibleOrder(order)
    local visible = {}
    for _, key in ipairs(order) do
        local hasSpell = true
        if key == "demonicbrand" then
            hasSpell = KnowsDemonicBrand() and Enabled("Demonic Brand")
        elseif key == "fear" or key == "banish" or MAIN_KEY_SET[key] then
            hasSpell = false
            for _, spell in ipairs(SPELLS) do
                local spellKey = spell.group == 2
                    and (spell.name == "Banish" and "banish" or "fear")
                    or MAIN_KEYS[spell.slot]
                if spellKey == key and Enabled(spell.name) and KnownSpell(spell) then
                    hasSpell = true
                    break
                end
            end
        elseif key == "healthstone" or key == "soulstone" then
            hasSpell = FeatureSpellLearned(key) or profile.enabled[key] == true
        elseif key == "armor" then
            hasSpell = KnownSpell(ARMOR_SPELL)
        elseif key == "soullink" then
            hasSpell = KnownSpellID(19028) == true
        elseif key == "conflagrate" then
            hasSpell = WarlockHudRowVisibility.ConflagrateSpellID() ~= nil
        elseif key == "deathcoil" or key == "shadowward"
            or key == "soulfire" or key == "feldomination"
            or key == "amplifycurse" or key == "shadowburn"
            or key == "howlofterror" then
            hasSpell = false
            for _, spell in ipairs(WarlockHudPlayerEffects.WarlockCooldowns) do
                if spell.key == key then
                    hasSpell = WarlockCooldownSpellID(spell) ~= nil
                    break
                end
            end
        elseif key == "torment" or key == "suffering"
            or key == "phaseshift" or key == "lashofpain"
            or key == "soothingkiss" or key == "devourmagic"
            or key == "spelllock" then
            local spellName
            for _, petCooldown in ipairs(WarlockHudPlayerEffects.PetCooldowns) do
                if key == petCooldown.key then
                    spellName = petCooldown.name
                    break
                end
            end
            hasSpell = spellName ~= nil and PetSpellID(spellName) ~= nil
        elseif key == "demon" then
            hasSpell = KnownSpellID(688) == true
                and groupBuffIcons.demonLayoutVisible == true
        end
        if Enabled(key) and hasSpell then
            visible[#visible + 1] = key
        end
    end
    return visible
end

local function Position(order, key, size)
    for i, value in ipairs(order) do
        if value == key then
            return (i - (#order + 1) / 2) * (size + ICON_SPACING)
        end
    end
end

local RACIALS = WarlockHudPlayerEffects.Racials

local function RowPlacement(key, mainOrder, utilityOrder)
    local x = Position(mainOrder, key, ICON_SIZE)
    if x then return rowFrames.hudAnchor, x, ICON_SIZE, true, ICON_HEIGHT end
    x = Position(utilityOrder, key, COOLDOWN_ICON_SIZE)
    if x then
        return rowFrames.cooldownAnchor, x, COOLDOWN_ICON_SIZE, false, COOLDOWN_ICON_HEIGHT
    end
end

-- Show borders (General, Display behavior): off hides the 1 px black edges
-- round the HUD icons. Sizes and positions stay the same; a toggle rebuilds.
local function BordersShown()
    return not profile or profile.showBorders ~= false
end

local function MakeBorder(anchor, x, iconSize, iconHeight)
    iconSize = iconSize or ICON_SIZE
    iconHeight = iconHeight or iconSize
    local border = CreateFrame("Frame", nil, anchor)
    border:SetSize(iconSize + 2 * BORDER_SIZE, iconHeight + 2 * BORDER_SIZE)
    border:SetPoint("CENTER", anchor, "CENTER", x, 0)
    border:SetFrameStrata(hudRoot:GetFrameStrata())
    border:SetFrameLevel(hudRoot:GetFrameLevel() + 3)
    local edges = {
        { "TOP", iconSize + 2 * BORDER_SIZE, BORDER_SIZE },
        { "BOTTOM", iconSize + 2 * BORDER_SIZE, BORDER_SIZE },
        { "LEFT", BORDER_SIZE, iconHeight + 2 * BORDER_SIZE },
        { "RIGHT", BORDER_SIZE, iconHeight + 2 * BORDER_SIZE },
    }
    for _, edgeInfo in ipairs(edges) do
        local edge = border:CreateTexture(nil, "OVERLAY")
        edge:SetSize(edgeInfo[2], edgeInfo[3])
        edge:SetPoint(edgeInfo[1], border, edgeInfo[1])
        edge:SetColorTexture(0, 0, 0, 1)
        edge:SetShown(BordersShown())
    end
    return border
end

local function MakeNativeButtonBorder(button, iconSize)
    local edges = {
        { "TOP", iconSize + 2 * BORDER_SIZE, BORDER_SIZE, 0, BORDER_SIZE },
        { "BOTTOM", iconSize + 2 * BORDER_SIZE, BORDER_SIZE, 0, -BORDER_SIZE },
        { "LEFT", BORDER_SIZE, iconSize + 2 * BORDER_SIZE, -BORDER_SIZE, 0 },
        { "RIGHT", BORDER_SIZE, iconSize + 2 * BORDER_SIZE, BORDER_SIZE, 0 },
    }
    for _, edgeInfo in ipairs(edges) do
        local edge = button:CreateTexture(nil, "OVERLAY")
        edge:SetSize(edgeInfo[2], edgeInfo[3])
        edge:SetPoint(edgeInfo[1], button, edgeInfo[1], edgeInfo[4], edgeInfo[5])
        edge:SetColorTexture(0, 0, 0, 1)
        edge:SetShown(BordersShown())
    end
end

-- Reminder glow, the Warlock Kit way in Grimoire's own art: a soft violet
-- glow round an icon that slowly breathes, for a buff that is missing or
-- about to run out. One clock breathes every glow together. Used by the
-- HUD rows, the missing buffs bar and the shard orb's pop-outs.
WarlockHudReminderGlow = { color = { 0.75, 0.45, 1 }, mul = 1.6 }
local reminderGlows = setmetatable({}, { __mode = "k" })
local reminderClock = CreateFrame("Frame")
reminderClock:SetScript("OnUpdate", function()
    local t = GetTime() % 1.4 / 0.7
    local k = t <= 1 and t or (2 - t)
    k = 0.5 - 0.5 * math.cos(k * math.pi)
    local alpha = 0.35 + 0.65 * k
    for glow in pairs(reminderGlows) do
        if glow:IsShown() then glow:SetAlpha(alpha) end
    end
end)

-- A glow texture on frame, centred on region (or frame), for an icon of
-- width x height. round: the circle art (orb pop-outs), else rounded square.
function WarlockHudReminderGlow.Add(frame, region, round, width, height)
    local glow = frame:CreateTexture(nil, "OVERLAY", nil, 7)
    glow:SetTexture("Interface\\AddOns\\Warlock_Hud\\Textures\\"
        .. (round and "GlowRing" or "GlowSquare"))
    glow:SetBlendMode("ADD")
    local c = WarlockHudReminderGlow.color
    glow:SetVertexColor(c[1], c[2], c[3], 1)
    glow:SetPoint("CENTER", region or frame, "CENTER")
    WarlockHudReminderGlow.Resize(glow, width, height)
    glow:Hide()
    reminderGlows[glow] = true
    return glow
end

function WarlockHudReminderGlow.Resize(glow, width, height)
    local mul = WarlockHudReminderGlow.mul
    width = width or 24
    glow:SetSize(width * mul, (height or width) * mul)
end

local function MakeReminderGlow(anchor, x, border, iconSize, red, iconHeight)
    if red then
        -- Reminders (a missing buff or stone): the violet breathing glow.
        local glow = CreateFrame("Frame", nil, anchor)
        glow:SetSize(iconSize, iconHeight or iconSize)
        glow:SetPoint("CENTER", anchor, "CENTER", x, 0)
        glow:SetFrameStrata(hudRoot:GetFrameStrata())
        glow:SetFrameLevel(hudRoot:GetFrameLevel() + 1)
        glow.texture = WarlockHudReminderGlow.Add(glow, glow, false,
            iconSize, iconHeight or iconSize)
        glow.texture:Show()
        glow:Hide()
        return glow
    end
    local glow = CreateFrame("Frame", nil, anchor)
    -- The border texture has transparent padding. Give it room outside the
    -- icon so the yellow pulse remains visible after row-three icons move.
    glow:SetSize(iconSize + 16, (iconHeight or iconSize) + 16)
    glow:SetPoint("CENTER", anchor, "CENTER", x, 0)
    glow:SetFrameStrata(hudRoot:GetFrameStrata())
    glow:SetFrameLevel(hudRoot:GetFrameLevel() + 1)
    local texture = glow:CreateTexture(nil, "OVERLAY")
    texture:SetAllPoints(glow)
    texture:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    texture:SetBlendMode("ADD")
    glow.texture = texture
    if red then
        texture:SetVertexColor(1, 0.12, 0.12, 1)
    else
        texture:SetVertexColor(1, 0.75, 0, 1)
    end
    glow:SetScript("OnUpdate", function(self, elapsed)
        self.pulseTime = (self.pulseTime or 0) + elapsed
        local alpha = 0.25 + 0.75 * (0.5 + 0.5 * math.sin(self.pulseTime * 6))
        self:SetAlpha(alpha)
        if self.pulseIcon then self.pulseIcon:SetAlpha(alpha) end
    end)
    glow:Hide()
    return glow
end

-- Cooldown ready glow: when a tracked cooldown comes off cooldown, a violet
-- glow flashes round its icon, grows a little and fades (like Warlock Kit's
-- ready flash, in Grimoire's violet). It only reads the same active/ready
-- state the icons already use, so it never infers anything from secrets.
local READY_GLOW_SECONDS = 0.8
local READY_GLOW_MIN_ACTIVE = 2 -- ignore the global cooldown
local READY_GLOW_SCALE = 1.65

local function MakeReadyGlow(anchor, icon, iconSize, iconHeight)
    local glow = CreateFrame("Frame", nil, anchor)
    glow:SetFrameStrata(hudRoot:GetFrameStrata())
    glow:SetFrameLevel(hudRoot:GetFrameLevel() + 2)
    glow:SetPoint("CENTER", icon, "CENTER")
    glow.baseWidth = iconSize * READY_GLOW_SCALE
    glow.baseHeight = (iconHeight or iconSize) * READY_GLOW_SCALE
    glow:SetSize(glow.baseWidth, glow.baseHeight)
    local texture = glow:CreateTexture(nil, "OVERLAY")
    texture:SetAllPoints(glow)
    texture:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    texture:SetBlendMode("ADD")
    texture:SetVertexColor(0.72, 0.36, 1, 1)
    glow.texture = texture
    glow:SetScript("OnUpdate", function(self, elapsed)
        self.elapsed = (self.elapsed or 0) + elapsed
        local k = self.elapsed / READY_GLOW_SECONDS
        if k >= 1 then
            self:Hide()
            return
        end
        self:SetAlpha(1 - k)
        local grow = 1 + 0.25 * k
        self:SetSize(self.baseWidth * grow, self.baseHeight * grow)
    end)
    glow:Hide()
    return glow
end

-- active: true while cooling, false once ready, nil when the game can't say.
local function TrackReadyGlow(entry, active, shown)
    if not entry.readyGlow then return end
    if active == true then
        entry.activeSince = entry.activeSince or GetTime()
    elseif active == false then
        local since = entry.activeSince
        entry.activeSince = nil
        if since and GetTime() - since >= READY_GLOW_MIN_ACTIVE and shown
            and profile and profile.cooldownReadyGlow ~= false then
            entry.readyGlow.elapsed = 0
            entry.readyGlow:SetAlpha(1)
            entry.readyGlow:Show()
        end
    end
    if not shown then entry.readyGlow:Hide() end
end

-- Cooldown fade-in: while a Cooldowns icon is cooling it starts dark and
-- brightens steadily, full bright as it comes ready. The time comes from
-- the game when it is readable; in combat, where Forever may hide it, from
-- the start and length last read (or when the icon was seen to start, with
-- the spell's base cooldown). A global cooldown never darkens an icon.
local FADE_DARKEST = 0.3
local FADE_MIN_LENGTH = 1.6 -- longer than any global cooldown

local function Readable(...)
    for index = 1, select("#", ...) do
        local value = select(index, ...)
        if type(value) ~= "number" or (issecretvalue and issecretvalue(value)) then
            return false
        end
    end
    return true
end

-- How far through its cooldown the entry is (0 just used, 1 ready), or nil
-- when it isn't cooling or the addon can't tell.
local function CooldownProgress(entry, now)
    local start, length
    if entry.spellID and C_Spell and C_Spell.GetSpellCooldown then
        local ok, info = pcall(C_Spell.GetSpellCooldown, entry.spellID)
        if ok and type(info) == "table" then start, length = info.startTime, info.duration end
    elseif entry.itemID and C_Item and C_Item.GetItemCooldown then
        local ok, itemStart, itemLength = pcall(C_Item.GetItemCooldown, entry.itemID)
        if ok then start, length = itemStart, itemLength end
    end
    if Readable(start, length) then
        if length > FADE_MIN_LENGTH and start > 0 and start + length > now then
            entry.fadeStart, entry.fadeLength = start, length
            return (now - start) / length
        end
        -- A global cooldown, or ready.
        if length <= 0 or start + length <= now then entry.fadeStart = nil end
        return nil
    end
    -- Hidden in combat: the last reading, if that cooldown is still running.
    if entry.fadeStart and entry.fadeStart + entry.fadeLength > now
        and entry.activeSince then
        return (now - entry.fadeStart) / entry.fadeLength
    end
    -- Else from when the icon was seen to start, once it has outlasted a
    -- global cooldown, with the spell's base length.
    local since = entry.activeSince
    if since and now - since > FADE_MIN_LENGTH and entry.spellID and GetSpellBaseCooldown then
        local ok, base = pcall(GetSpellBaseCooldown, entry.spellID)
        if ok and Readable(base) and base > FADE_MIN_LENGTH * 1000 then
            return math.min(1, (now - since) / (base / 1000))
        end
    end
end

local function FadeEntry(entry, now)
    if not entry.icon or not entry.readyGlow then return end
    local progress = profile and profile.cooldownFade ~= false
        and CooldownProgress(entry, now) or nil
    local bright = 1
    if progress then
        bright = FADE_DARKEST + (1 - FADE_DARKEST) * math.max(0, math.min(1, progress))
    end
    bright = math.floor(bright * 50 + 0.5) / 50
    if entry.fadeBright ~= bright then
        entry.fadeBright = bright
        entry.icon:SetVertexColor(bright, bright, bright, 1)
    end
end

local fadeElapsed = 0
local cooldownFader = CreateFrame("Frame")
cooldownFader:SetScript("OnUpdate", function(_, elapsed)
    fadeElapsed = fadeElapsed + elapsed
    if fadeElapsed < 0.05 then return end
    fadeElapsed = 0
    local now = GetTime()
    for _, entry in ipairs(spellCooldownIcons) do FadeEntry(entry, now) end
    for _, entry in ipairs(itemIcons) do FadeEntry(entry, now) end
end)

-- Combined-bar styling follows EllesmereUI's buff reminders: no glow or
-- motion (the icon appearing is the alert), a short label under each
-- spaced-out icon, a bag count for items, and grey when a click cannot fix it. The empty
-- frame keeps the reminder-glow interface the update code expects.
local function MakeQuietGlow(anchor)
    local glow = CreateFrame("Frame", nil, anchor)
    glow:Hide()
    return glow
end

-- Combined-bar icons get no glow; separate rows keep their pulse.
local function MakeBarGlow(anchor, x, border, iconSize, red)
    if missingBar.built then return MakeQuietGlow(anchor) end
    -- Every missing-buff glow is a reminder: violet, as in Warlock Kit.
    return MakeReminderGlow(anchor, x, border, iconSize, true)
end
missingBar.MakeBarGlow = MakeBarGlow

local function Report(message)
    print("|cffff7a7aGrimoire:|r " .. message)
end

local GetSoulShardCount = WarlockHudShards.GetCount

local function UpdateShardCount()
    WarlockHudShards.UpdateDisplay(shardState, profile)
end

-- Deletes one shard above the keep count. It must run inside a click or
-- key press (one delete per press), and works in combat: the Forever
-- server accepts it, as Soul Shards Forever relies on. Loose shards in
-- regular bags go first, then soul bag shards. While any shard is still
-- locked from the last delete, nothing more is deleted.
local function DestroyOneShard()
    if GetCursorInfo and GetCursorInfo() then
        Report("Clear your cursor before trimming a shard.")
        return false
    end
    if not GetCursorInfo or not C_Container or not C_Container.GetContainerItemID
        or not C_Container.GetContainerNumSlots
        or not C_Container.GetContainerNumFreeSlots or not DeleteCursorItem then
        Report("Soul shard deletion is unavailable on this client.")
        return false
    end
    local count = C_Item and C_Item.GetItemCount and C_Item.GetItemCount(SOUL_SHARD_ID)
    if type(count) ~= "number" then
        Report("Soul shard count is unavailable on this client.")
        return false
    end
    local keep = WarlockHudShards.KeepCount(profile)
    if type(keep) ~= "number" then
        Report("Bag types aren't readable yet; try again in a moment.")
        return false
    end
    if count <= keep then
        return false
    end
    local getInfo = C_Container.GetContainerItemInfo
    for bag = 0, WarlockHudShards.LastBag() do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            if C_Container.GetContainerItemID(bag, slot) == SOUL_SHARD_ID then
                local info = getInfo and getInfo(bag, slot)
                if info and info.isLocked then
                    return false
                end
            end
        end
    end
    for _, soulPass in ipairs({ false, true }) do
    for bag = 0, WarlockHudShards.LastBag() do
        if IsSoulShardBag(bag) == soulPass then
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            if C_Container.GetContainerItemID(bag, slot) == SOUL_SHARD_ID then
                local info = C_Container.GetContainerItemInfo
                    and C_Container.GetContainerItemInfo(bag, slot)
                if not info or not info.isLocked then
                    local stacked = info and info.stackCount and info.stackCount > 1
                    local pickup = stacked and C_Container.SplitContainerItem
                        or C_Container.PickupContainerItem
                    if not pickup then return false end
                    local ok
                    if stacked then
                        ok = pcall(pickup, bag, slot, 1)
                    else
                        ok = pcall(pickup, bag, slot)
                    end
                    if not ok then
                        Report("Could not pick up a soul shard.")
                        return false
                    end
                    local kind, itemID = GetCursorInfo()
                    if kind ~= "item" or itemID ~= SOUL_SHARD_ID then
                        if ClearCursor then ClearCursor() end
                        Report("No soul shard was picked up.")
                        return false
                    end
                    if not pcall(DeleteCursorItem) then
                        if ClearCursor then ClearCursor() end
                        Report("The client did not allow shard deletion.")
                        return false
                    end
                    UpdateShardCount()
                    return true
                end
            end
        end
        end
    end
    end
    Report("No shard could be picked: bag types were not readable. Try /grim shards.")
    return false
end

-- /grim shards: what the trim sees, for troubleshooting.
local function ReportShardBags()
    local count = WarlockHudShards.GetCount()
    Report("Shards: " .. tostring(count) .. ", keeping "
        .. tostring(WarlockHudShards.KeepCount(profile)) .. ", largest soul bag: "
        .. tostring(WarlockHudShards.LargestSoulBag() or "none") .. ".")
    if not C_Container or not C_Container.GetContainerNumSlots then return end
    for bag = 0, WarlockHudShards.LastBag() do
        local slots = C_Container.GetContainerNumSlots(bag) or 0
        if slots > 0 then
            local shards = 0
            for slot = 1, slots do
                if C_Container.GetContainerItemID(bag, slot) == SOUL_SHARD_ID then
                    shards = shards + 1
                end
            end
            local _, family = C_Container.GetContainerNumFreeSlots(bag)
            local soul = IsSoulShardBag(bag)
            Report("Bag " .. bag .. ": " .. slots .. " slots, " .. shards
                .. " shards, soul bag " .. tostring(soul) .. " (family "
                .. tostring(family) .. ")")
        end
    end
end

local function DestroyShardClick()
    DestroyOneShard()
    UpdateShardCount()
end
shardState.click = DestroyShardClick
-- Key binding and /grim trimshard (use it in a Drain Soul or Life Tap macro).
function WarlockHudTrimShard()
    if profile then DestroyShardClick() end
end

local function UpdateVisualState()
    local hasAttackableTarget = UnitExists("target")
        and not UnitIsDeadOrGhost("target")
        and UnitCanAttack("player", "target")
    if container then
        container:SetAlpha(hasAttackableTarget and 1 or 0.5)
    end
    if WarlockHudRowVisibility.containers.utility then
        WarlockHudRowVisibility.containers.utility:SetAlpha(
            hasAttackableTarget and 1 or 0.5)
    end
    for _, entry in ipairs(icons) do
        entry.icon:SetAlpha(hasAttackableTarget and 1 or 0.5)
        entry.border:SetAlpha(hasAttackableTarget and 1 or 0.5)
    end
    for _, entry in ipairs(itemIcons) do
        local soulstonePulsing = entry.stone
            and entry.stone.name == "Soulstone"
            and entry.glow and entry.glow:IsShown()
        if not soulstonePulsing then entry.icon:SetAlpha(1) end
        entry.border:SetAlpha(1)
    end
end

local function RowAlpha(key)
    if not profile then return end
    local editMode = (EditModeManagerFrame and EditModeManagerFrame:IsShown())
        or (WarlockHudPlace and WarlockHudPlace.Active())
    if key == "buffs" and missingBar.built and missingBar.testUntil then return 1 end
    -- The combined bar hides in combat (Edit Mode still shows it).
    if key == "buffs" and missingBar.built and not editMode
        and (missingBar.inCombat or InCombatLockdown()) then
        return 0
    end
    if missingBar.built then
        -- Each section of the combined bar is filtered in LayoutMissingBar.
        if key == "buffs" and profile.buffsEnabled == false
            and profile.consumesEnabled == false and not editMode then
            return 0
        end
    else
        if key == "consumes" and profile.consumesEnabled == false and not editMode then
            return 0
        end
        if key == "buffs" and profile.buffsEnabled == false and not editMode then
            return 0
        end
    end
    local settings = profile.showOutOfCombat or {}
    return (InCombatLockdown() or editMode or settings[key] ~= false) and 1 or 0
end

local function UpdateRowVisibility()
    for key, mask in pairs(WarlockHudRowVisibility.masks) do
        local alpha = RowAlpha(key)
        mask:SetAlpha(alpha)
        if key == "shards" and shardState.button then
            shardState.button:EnableMouse(alpha == 1)
        end
        if key == "buffs" and not InCombatLockdown() then
            for _, button in pairs(missingBar.buttons or {}) do
                button:EnableMouse(alpha == 1)
            end
        end
    end
end
WarlockHudRowVisibility.Update = UpdateRowVisibility

local function UpdateStones()
    if not C_Item or not C_Item.GetItemCooldown then
        return
    end
    if missingBar.UpdateStoneStates then missingBar.UpdateStoneStates() end
    for _, entry in ipairs(itemIcons) do
        local chosen = entry.itemID or entry.stone.defaultID
        local owned = false
        for _, itemID in ipairs(entry.stone.ids) do
            if C_Item.GetItemCount and C_Item.GetItemCount(itemID) > 0 then
                chosen = itemID
                owned = true
                break
            end
        end
        if entry.itemID ~= chosen then
            entry.itemID = chosen
            local texture = C_Item.GetItemIconByID and C_Item.GetItemIconByID(chosen)
            if texture then
                entry.icon:SetTexture(texture)
            end
        end
        local start, duration = C_Item.GetItemCooldown(chosen)
        local showOnlyActive = profile and profile.onlyActiveCooldowns == true
        local cooldownActive
        if (not issecretvalue or (not issecretvalue(start)
            and not issecretvalue(duration)))
            and type(start) == "number" and type(duration) == "number" then
            cooldownActive = duration > 0 and start + duration > GetTime()
        end
        if start and duration then
            -- Avoid restarting the native swipe every polling tick. Keep secret
            -- cooldown values on the widget's native path without comparing them.
            local readable = not issecretvalue
                or (not issecretvalue(start) and not issecretvalue(duration))
            local changed = not readable or entry.lastCooldownStart ~= start
                or entry.lastCooldownDuration ~= duration
            if changed then
                local ok = pcall(entry.cooldown.SetCooldown,
                    entry.cooldown, start, duration)
                if ok and readable then
                    entry.lastCooldownStart = start
                    entry.lastCooldownDuration = duration
                end
            end
        end
        if entry.stone.name == "Soulstone" then
            local ready
            if (not issecretvalue
                or (not issecretvalue(start) and not issecretvalue(duration)))
                and type(start) == "number" and type(duration) == "number" then
                ready = duration <= 0 or start + duration <= GetTime()
            elseif not owned then
                -- An uncreated stone has no usable item cooldown to wait for.
                ready = true
            end
            local target = WarlockHudSoulstoneAssignmentTarget
                and WarlockHudSoulstoneAssignmentTarget()
            local status = target and WarlockHudSoulstoneAuraStatus
                and WarlockHudSoulstoneAuraStatus(target)
            local stones = profile.stones
            local flashEnabled = not stones
                or stones.soulstoneReadyFlash ~= false
            local applied = status == true
            local flash = flashEnabled and ready == true
            if WarlockHudSoulstoneWarningState then
                WarlockHudSoulstoneWarningState.owned = owned
                WarlockHudSoulstoneWarningState.ready = ready
                WarlockHudSoulstoneWarningState.status = status
                WarlockHudSoulstoneWarningState.target = target
                WarlockHudSoulstoneWarningState.flash = flash and true or false
                WarlockHudSoulstoneWarningState.cooldown =
                    (not issecretvalue or (not issecretvalue(start)
                        and not issecretvalue(duration)))
                    and (tostring(start) .. "/" .. tostring(duration)) or "secret"
            end
            entry.glow:SetShown(flash and true or false)
            entry.icon:SetDesaturated(not (owned or applied or flash))
            -- (no red tint: the violet glow marks it)
            entry.icon:SetVertexColor(1, 1, 1, 1)
            if not flash then entry.icon:SetAlpha(1) end
        else
            entry.icon:SetDesaturated(not owned)
        end
        local reminderActive = entry.stone.name == "Soulstone"
            and entry.glow and entry.glow:IsShown()
        local shown = not showOnlyActive or cooldownActive ~= false
            or reminderActive
        if entry.icon then entry.icon:SetShown(shown) end
        if entry.border then entry.border:SetShown(shown) end
        if entry.cooldown.SetShown then
            entry.cooldown:SetShown(shown and not reminderActive)
        end
        if entry.glow then entry.glow:SetShown(shown
            and entry.glow:IsShown()) end
        TrackReadyGlow(entry, cooldownActive, shown)
    end
end

WarlockHudSoulstoneWarningState = {}

function WarlockHudSoulstoneWarningTraceState()
    if not WarlockHudTraceAssignment then return end
    local state = WarlockHudSoulstoneWarningState
    WarlockHudTraceAssignment("STATE", "soulstoneHUD target="
        .. tostring(state.target or "NONE") .. " aura="
        .. tostring(state.status) .. " owned=" .. tostring(state.owned)
        .. " ready=" .. tostring(state.ready)
        .. " cooldown=" .. tostring(state.cooldown)
        .. " flash=" .. tostring(state.flash), true)
end

function WarlockHudRefreshSoulstoneWarning()
    UpdateStones()
end

local function SpellCooldownActive(spellID)
    if C_Spell and C_Spell.GetSpellCooldown then
        local ok, info = pcall(C_Spell.GetSpellCooldown, spellID)
        if ok and type(info) == "table" then
            local active = info.isActive
            if type(active) == "boolean"
                and (not issecretvalue or not issecretvalue(active)) then
                return active
            end
            local start, duration = info.startTime, info.duration
            if (not issecretvalue or (not issecretvalue(start)
                and not issecretvalue(duration)))
                and type(start) == "number" and type(duration) == "number" then
                return duration > 0 and start > 0 and start + duration > GetTime()
            end
        end
    end
    if C_Spell and C_Spell.GetSpellCooldownDuration then
        local ok, duration = pcall(C_Spell.GetSpellCooldownDuration,
            spellID, true)
        if ok and duration and duration.IsZero then
            local zeroOk, isZero = pcall(duration.IsZero, duration)
            if zeroOk and type(isZero) == "boolean"
                and (not issecretvalue or not issecretvalue(isZero)) then
                return not isZero
            end
        end
    end
end

local function UpdateSpellCooldowns()
    for _, entry in ipairs(spellCooldownIcons) do
        local active = SpellCooldownActive(entry.spellID)
        if C_Spell and C_Spell.GetSpellCooldownDuration then
            local ok, duration = pcall(C_Spell.GetSpellCooldownDuration,
                entry.spellID, true)
            if ok and duration then
                pcall(entry.cooldown.SetCooldownFromDurationObject,
                    entry.cooldown, duration)
            end
        end
        local shown = not (profile and profile.onlyActiveCooldowns == true)
            or active ~= false
        if entry.icon then entry.icon:SetShown(shown) end
        if entry.border then entry.border:SetShown(shown) end
        if entry.cooldown.SetShown then entry.cooldown:SetShown(shown) end
        if active == nil and profile and profile.onlyActiveCooldowns == true then
            -- If the duration is restricted or unavailable, keep the native
            -- cooldown visible rather than infer a ready state in Lua.
            if entry.icon then entry.icon:SetShown(true) end
            if entry.border then entry.border:SetShown(true) end
            if entry.cooldown.SetShown then entry.cooldown:SetShown(true) end
            shown = true
        end
        TrackReadyGlow(entry, active, shown)
    end
    for _, entry in ipairs(icons) do
        if entry.spell and entry.spell.group == 2 then
            local spellID = C_Spell and C_Spell.GetSpellIDForSpellIdentifier
                and C_Spell.GetSpellIDForSpellIdentifier(entry.spell.name)
                or entry.spell.ids[1]
            local active = spellID and SpellCooldownActive(spellID)
            local shown = not (profile and profile.onlyActiveCooldowns == true)
                or active ~= false
            if entry.icon then entry.icon:SetShown(shown) end
            if entry.border then entry.border:SetShown(shown) end
        end
    end
end

function WarlockHudRefreshCooldownVisibility()
    UpdateStones()
    UpdateSpellCooldowns()
end

local function ConfigureCooldownNumbers(cooldown)
    if cooldown.SetHideCountdownNumbers then
        cooldown:SetHideCountdownNumbers(false)
    end
    if cooldown.SetCountdownMillisecondsThreshold then
        cooldown:SetCountdownMillisecondsThreshold(0)
    end
    if cooldown.SetCountdownAbbrevThreshold then
        cooldown:SetCountdownAbbrevThreshold(3600)
    end
    if cooldown.SetCountdownFont then
        local name = "WarlockHudCooldownCountdownFont"
        local font = _G[name] or (CreateFont and CreateFont(name))
        if font then
            local size = math.min(12, profile and profile.fontTimerSize or 10)
            local ok, applied = pcall(font.SetFont, font,
                WarlockHudFonts.Path(profile, "hudFontFace"), size, "OUTLINE")
            if not ok or applied == false then
                font:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF",
                    size, "OUTLINE")
            end
            font:SetShadowColor(0, 0, 0, 1)
            font:SetShadowOffset(1, -1)
            cooldown:SetCountdownFont(name)
        end
    end
end

local function ReadPlayerBuffNames(names)
    if not C_UnitAuras or not C_UnitAuras.GetAuraDataBySpellName
        or (C_Secrets and C_Secrets.ShouldAurasBeSecret
            and C_Secrets.ShouldAurasBeSecret()) then return nil end
    for _, name in ipairs(names) do
        local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName,
            "player", name, "HELPFUL")
        if not ok or (issecretvalue and issecretvalue(aura)) then return nil end
        if aura then return true end
    end
    return false
end

local function ReadPlayerBuffIDs(spellIDs)
    if InCombatLockdown() or not C_UnitAuras
        or not C_UnitAuras.GetPlayerAuraBySpellID
        or (C_Secrets and C_Secrets.ShouldAurasBeSecret
            and C_Secrets.ShouldAurasBeSecret()) then return nil end
    for spellID in pairs(spellIDs) do
        local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, spellID)
        if not ok or (issecretvalue and issecretvalue(aura)) then return nil end
        if aura then return true end
    end
    return false
end

-- Reminder icons start grey in the separate rows (colored = active). The
-- combined bar only ever shows missing effects, so its icons stay in color.
local function ReminderDesaturated(colorActive)
    if missingBar.built then return false end
    return colorActive ~= false
end
-- Build is near Lua 5.1's 60-upvalue limit; reach bar helpers through missingBar.
missingBar.ReminderDesaturated = ReminderDesaturated

-- Click actions for the combined bar. Secure attributes can only change out
-- of combat, so actions are refreshed then and stay fixed during combat.
local STONE_CREATE_SPELLS = {
    spellstone = { "Create Spellstone (Master)", "Create Spellstone (Major)",
        "Create Spellstone (Greater)", "Create Spellstone" },
    firestone = { "Create Firestone (Major)", "Create Firestone (Greater)",
        "Create Firestone", "Create Firestone (Lesser)" },
}
local STONE_ITEM_PATTERNS = { spellstone = "Spellstone", firestone = "Firestone",
    oil = "Wizard Oil" }

local function HighestKnownSpell(names)
    if not C_Spell or not C_Spell.GetSpellIDForSpellIdentifier then return nil end
    for _, name in ipairs(names) do
        local ok, spellID = pcall(C_Spell.GetSpellIDForSpellIdentifier, name)
        if ok and type(spellID) == "number"
            and (not issecretvalue or not issecretvalue(spellID))
            and KnownSpellID(spellID) == true then
            return name
        end
    end
end

-- Talent points by tree (1 Affliction, 2 Demonology, 3 Destruction).
-- Points spent from the tab header (both return layouts the client has used).
local function TabInfoPoints(tab, group)
    if not GetTalentTabInfo then return 0 end
    local results = { pcall(GetTalentTabInfo, tab, false, false, group) }
    if not results[1] then return 0 end
    local points = type(results[2]) == "string" and results[4] or results[6]
    if type(points) ~= "number" or (issecretvalue and issecretvalue(points)) then return 0 end
    return points
end

local function TreePoints(tab, group)
    local fromTab = TabInfoPoints(tab, group)
    if fromTab > 0 then return fromTab end
    if not GetNumTalents or not GetTalentInfo then return 0 end
    local ok, count = pcall(GetNumTalents, tab)
    if not ok or type(count) ~= "number" then return 0 end
    local total = 0
    for index = 1, count do
        local found, _, _, _, _, rank = pcall(GetTalentInfo, tab, index, false, false, group)
        if found and type(rank) == "number" then total = total + rank end
    end
    return total
end

-- Forever keeps talents in a C_Traits tree (the warlock tree is 1116);
-- the classic tab APIs report 0. These are the tree's node IDs per tab
-- (Affliction, Demonology, Destruction), as Talents Forever lists them.
local TRAIT_TREE = 1116
local TRAIT_NODES = {
    { 105921, 105925, 105924, 105923, 105922, 105920, 105919, 105918, 105916, 105917,
      110876, 105914, 105913, 105912, 105911, 105910, 105909 },
    { 105905, 105908, 105907, 105906, 105902, 105904, 105903, 105899, 105901, 105900,
      105898, 105897, 105895, 105896, 105894, 105892, 105893, 105891, 105890 },
    { 105881, 105889, 105888, 105885, 105887, 105886, 105883, 105884, 105882, 105879,
      105880, 105878, 105876, 105877, 105875, 105874 },
}
local traitCache = { at = -1 }

local function TraitConfig()
    if not C_Traits or not C_Traits.GetNodeInfo then return nil end
    local function Holds(cfg)
        if type(cfg) ~= "number" or cfg <= 0 or not C_Traits.GetConfigInfo then return false end
        local ok, info = pcall(C_Traits.GetConfigInfo, cfg)
        if not ok or type(info) ~= "table" then return false end
        for _, tree in ipairs(info.treeIDs or {}) do
            if tree == TRAIT_TREE then return true end
        end
        return false
    end
    if C_ClassTalents and C_ClassTalents.GetActiveConfigID then
        local ok, cfg = pcall(C_ClassTalents.GetActiveConfigID)
        if ok and Holds(cfg) then return cfg end
    end
    if C_Traits.GetConfigIDByTreeID then
        local ok, cfg = pcall(C_Traits.GetConfigIDByTreeID, TRAIT_TREE)
        if ok and Holds(cfg) then return cfg end
    end
end

-- Ranks bought per tab from the trait tree, or nil when unavailable.
local function TraitPoints()
    if GetTime() - traitCache.at < 0.25 then return traitCache.points end
    traitCache.at = GetTime()
    traitCache.points = nil
    local cfg = TraitConfig()
    if not cfg then return nil end
    local points, total = { 0, 0, 0 }, 0
    for tab, nodes in ipairs(TRAIT_NODES) do
        for _, nodeID in ipairs(nodes) do
            local ok, node = pcall(C_Traits.GetNodeInfo, cfg, nodeID)
            if ok and type(node) == "table" then
                local rank = node.activeRank or node.ranksPurchased or node.currentRank or 0
                if type(rank) == "number" and not (issecretvalue and issecretvalue(rank)) then
                    points[tab] = points[tab] + rank
                    total = total + rank
                end
            end
        end
    end
    if total > 0 then traitCache.points = points end
    return traitCache.points
end

-- When the client reports no talent points at all, count learned spells
-- that only come from each tree's talents (every rank listed).
local TREE_SIGNATURES = {
    [1] = { 18265, 18223, 18288, 18220, 18094, 18095, 18271, 18272, 18273, 18274, 18275,
        17810, 17811, 17812, 17813, 17814, 17783, 17784, 17785, 17786, 17787,
        18174, 18175, 18176, 18177, 18178, 18827, 18829, 18213, 18372 },
    [2] = { 18708, 19028, 18788, 30146, 18697, 18698, 18699, 18700, 18701,
        18744, 18745, 18746, 18747, 18748, 18709, 18710, 18769, 18770, 18771, 18772, 18773 },
    [3] = { 17877, 17962, 1293817, 17959, 17954, 17955, 17956, 17957, 17958,
        18130, 18131, 18132, 18133, 18134, 18096, 18073, 17788, 17789, 17790, 17791, 17792,
        17793, 17796, 17801, 17802, 17803, 17778, 17779, 17780, 17781, 17782,
        18119, 18120, 18121, 18122, 18123, 17917, 17918, 18135, 18136 },
}
local function SignatureCount(tab)
    local count = 0
    for _, spellID in ipairs(TREE_SIGNATURES[tab] or {}) do
        if KnownSpellID(spellID) == true then count = count + 1 end
    end
    return count
end

-- With dual spec, read the active talent group; without the group
-- argument the client can report the primary spec's ranks. If the client
-- reports nothing at all for the group, fall back to the plain call.
local function TalentPoints(tab)
    local traits = TraitPoints()
    if traits then return traits[tab] end
    local group = ActiveTalentGroup()
    if group and TreePoints(1, group) + TreePoints(2, group) + TreePoints(3, group) > 0 then
        return TreePoints(tab, group)
    end
    if TreePoints(1) + TreePoints(2) + TreePoints(3) > 0 then return TreePoints(tab) end
    return SignatureCount(tab)
end
-- Tracked Auras reads the spec through this (Core/Warlock_Hud_SpecAuras.lua).
WarlockHudTalentPoints = TalentPoints

-- Destruction uses Firestone (Fire damage and crit). Affliction uses
-- Spellstone (Shadow damage and haste). Demonology follows its secondary
-- tree: Fire builds lean Destruction, Shadow builds lean Affliction.
-- The talent guess: more Destruction than Affliction points means Fire.
-- Shadow Bolt builds that take Destruction talents (Improved Shadow Bolt,
-- Bane) read as Fire here, which is why the stone can be chosen instead.
local function AutoStone()
    local affliction, destruction = TalentPoints(1), TalentPoints(3)
    return destruction > affliction and "firestone" or "spellstone"
end

local function PreferredStone()
    local chosen = profile and profile.preferredStone
    local preferred = (chosen == "firestone" or chosen == "spellstone") and chosen or AutoStone()
    local other = preferred == "firestone" and "spellstone" or "firestone"
    -- While leveling, a stone may not be learned yet; fall back to the other.
    if not HighestKnownSpell(STONE_CREATE_SPELLS[preferred])
        and HighestKnownSpell(STONE_CREATE_SPELLS[other]) then
        return other
    end
    return preferred
end

-- /grim stone: why the bar picks the stone it does.
function WarlockHudStoneDebug()
    local function Say(text) print("|cff9482c9Grimoire stone:|r " .. text) end
    local parts = {}
    if C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup then
        local ok, value = pcall(C_SpecializationInfo.GetActiveSpecGroup)
        parts[#parts + 1] = "C_SpecializationInfo=" .. tostring(ok and value)
    end
    if GetActiveTalentGroup then
        local ok, value = pcall(GetActiveTalentGroup)
        parts[#parts + 1] = "GetActiveTalentGroup=" .. tostring(ok and value)
    end
    if GetNumTalentGroups then
        local ok, value = pcall(GetNumTalentGroups)
        parts[#parts + 1] = "groups=" .. tostring(ok and value)
    end
    Say("active group " .. tostring(ActiveTalentGroup()) .. " (" .. table.concat(parts, ", ") .. ")")
    for _, group in ipairs({ "none", 1, 2 }) do
        local g = group ~= "none" and group or nil
        Say(string.format("group %s: Affliction %d, Demonology %d, Destruction %d",
            tostring(group), TreePoints(1, g), TreePoints(2, g), TreePoints(3, g)))
    end
    Say(string.format("tab headers: Affliction %d, Demonology %d, Destruction %d",
        TabInfoPoints(1, ActiveTalentGroup()), TabInfoPoints(2, ActiveTalentGroup()),
        TabInfoPoints(3, ActiveTalentGroup())))
    local traits = TraitPoints()
    Say("trait tree (config " .. tostring(TraitConfig()) .. "): " .. (traits
        and string.format("Affliction %d, Demonology %d, Destruction %d", traits[1], traits[2], traits[3])
        or "unavailable"))
    Say(string.format("talent spells known: Affliction %d, Demonology %d, Destruction %d",
        SignatureCount(1), SignatureCount(2), SignatureCount(3)))
    if GetNumTalents then
        local ok, count = pcall(GetNumTalents, 3)
        local info = { pcall(GetTalentInfo or function() end, 3, 1, false, false, ActiveTalentGroup()) }
        local shown = {}
        for index = 2, math.min(#info, 9) do shown[#shown + 1] = tostring(info[index]) end
        Say("GetNumTalents(3)=" .. tostring(ok and count) .. ", GetTalentInfo(3,1)=" .. table.concat(shown, ", "))
    end
    Say(string.format("used: Affliction %d, Destruction %d",
        TalentPoints(1), TalentPoints(3)))
    Say("known: Firestone " .. tostring(HighestKnownSpell(STONE_CREATE_SPELLS.firestone))
        .. ", Spellstone " .. tostring(HighestKnownSpell(STONE_CREATE_SPELLS.spellstone)))
    Say("picks: " .. tostring(PreferredStone()))
end

-- The missing-stone icon shows the stone your spec uses.
function missingBar.PreferredStoneTexture()
    local stone = PreferredStone()
    return stone == "firestone" and consumeState.firestoneTexture
        or stone == "spellstone" and consumeState.spellstoneTexture or nil
end

local function FindBagItem(pattern)
    if not C_Container or not C_Container.GetContainerNumSlots then return nil end
    for bag = 0, WarlockHudShards.LastBag() do
        local slots = C_Container.GetContainerNumSlots(bag) or 0
        for slot = 1, slots do
            local itemID = C_Container.GetContainerItemID(bag, slot)
            if itemID then
                local name = C_Item and C_Item.GetItemNameByID
                    and C_Item.GetItemNameByID(itemID)
                if name and name:find(pattern, 1, true) then return itemID, name end
            end
        end
    end
end

-- Spell power foods in WoW Forever, best first (per Wowhead's Forever
-- warlock guide). Matched by exact item name; usable ones only.
local SPELL_POWER_FOODS = {
    "Baked Salmon", "Lobster Stew",              -- +28 spell power, level 45
    "Nightfin Soup", "Spotted Yellowtail",       -- +22, level 35
    "Briny Seafood Stew",                        -- +14, level 25
    "Sagefish Delight", "Smoked Sagefish",       -- level 10
    "Rainbow Fin Albacore",                      -- +1, level 5
}

local function FindBestFood()
    if not C_Container or not C_Container.GetContainerNumSlots
        or not C_Item or not C_Item.GetItemNameByID then return nil end
    local found = {}
    for bag = 0, WarlockHudShards.LastBag() do
        local slots = C_Container.GetContainerNumSlots(bag) or 0
        for slot = 1, slots do
            local itemID = C_Container.GetContainerItemID(bag, slot)
            local name = itemID and C_Item.GetItemNameByID(itemID)
            if name then found[name] = found[name] or itemID end
        end
    end
    for _, name in ipairs(SPELL_POWER_FOODS) do
        local itemID = found[name]
        local usable = itemID and (not C_Item.IsUsableItem
            or C_Item.IsUsableItem(itemID))
        if usable then return itemID, name end
    end
end

local DEMON_NAMES = { "Imp", "Voidwalker", "Succubus", "Incubus", "Felhunter", "Felguard" }

local function KnownDemons()
    local known = {}
    for _, name in ipairs(DEMON_NAMES) do
        if HighestKnownSpell({ "Summon " .. name }) then known[#known + 1] = name end
    end
    return WarlockHudFilterSayaad(known, profile)
end

-- The remembered pick when still known, else the first known demon.
-- In Forever, sacrificing the Imp gives +15% Shadow damage and the Sayaad
-- (Succubus or Incubus) +15% Fire damage. Shadow builds sacrifice the Imp
-- and keep a Sayaad out; Fire builds do the reverse. Destruction-leaning
-- talents mean a Fire build, unless the Demon page sets the sacrifice
-- (Demonology Fire and Shadow builds look alike in talent points).
local function AutoFireBuild()
    return TalentPoints(3) > TalentPoints(1)
end

local function FireBuild()
    local chosen = profile and profile.sacrificeBuild
    if chosen == "fire" then return true elseif chosen == "shadow" then return false end
    return AutoFireBuild()
end

local function SpecDemon(forSacrifice)
    local wantImp = forSacrifice ~= FireBuild()
    local known = {}
    for _, name in ipairs(KnownDemons()) do known[name] = true end
    if wantImp then return known.Imp and "Imp" or nil end
    return known[WarlockHudSayaadPick(profile)] and WarlockHudSayaadPick(profile)
        or known.Succubus and "Succubus" or known.Incubus and "Incubus" or nil
end

-- The demon to summon. With Demonic Sacrifice learned, the demon to
-- sacrifice and the follow-up demon come from the spec unless picked from
-- the popup for that step. forSacrifice: the demon summoned to sacrifice.
-- Popup picks are kept per build (Fire or Shadow), so switching spec never
-- carries the other build's demons over.
function missingBar.DemonPickKey(forSacrifice)
    return (FireBuild() and "fire" or "shadow") .. (forSacrifice and "Sacrifice" or "Follow")
end

-- Without Demonic Sacrifice the demon is kept per talent tree (the one
-- with the most points), so a pick made as Demonology never follows you
-- into Affliction. With no pick yet, each tree has its usual demon.
local TREE_KEYS = { "affliction", "demonology", "destruction" }
local TREE_DEMONS = {
    affliction = { "Imp", "Felhunter", "Voidwalker" },
    demonology = { "Felguard", "Sayaad", "Voidwalker", "Felhunter", "Imp" },
    destruction = { "Imp", "Sayaad", "Felhunter", "Voidwalker" },
}
local function TreeKey()
    local best, top = 1, -1
    for tab = 1, 3 do
        local points = TalentPoints(tab) or 0
        if points > top then best, top = tab, points end
    end
    return TREE_KEYS[best]
end
function WarlockHudDemonPick()
    local picks = profile and profile.missingBarDemonPicks
    return type(picks) == "table" and picks[TreeKey()] or nil
end
function WarlockHudSetDemonPick(name)
    if not profile or type(name) ~= "string" then return end
    if type(profile.missingBarDemonPicks) ~= "table" then profile.missingBarDemonPicks = {} end
    profile.missingBarDemonPicks[TreeKey()] = name
end
local function TreeDemon(known)
    local have = {}
    for _, name in ipairs(known) do have[name] = true end
    for _, name in ipairs(TREE_DEMONS[TreeKey()] or {}) do
        if name == "Sayaad" then name = WarlockHudSayaadPick(profile) end
        if have[name] then return name end
    end
end

local function ChosenDemon(forSacrifice, sacrificeBuild)
    local known = KnownDemons()
    local pick
    if sacrificeBuild then
        local picks = profile and profile.missingBarDemonPicks
        pick = type(picks) == "table" and picks[missingBar.DemonPickKey(forSacrifice)]
            or SpecDemon(forSacrifice)
    else
        pick = WarlockHudDemonPick() or TreeDemon(known)
    end
    -- An older pick of the other Sayaad means the chosen one now.
    if pick == "Succubus" or pick == "Incubus" then pick = WarlockHudSayaadPick(profile) end
    for _, name in ipairs(known) do
        if name == pick then return name end
    end
    return known[1]
end

-- After Demonic Sacrifice, summoning a demon ends the sacrifice buff, so
-- the reminder stays quiet while it is up (Affliction plays this way). Only
-- Demonic Pact (the Demonology capstone, which needs Soul Link) keeps the
-- sacrifice through a summon (of a different demon). It is read from its
-- talent node (105890, spell 425464, as Talents Forever lists it); when the
-- tree can't be read, Soul Link known with Demonology the leading tree
-- stands in, as Warlock Kit does.
local PACT_NODE, PACT_SPELL = 105890, 425464
function missingBar.PactLearned()
    local cfg = TraitConfig()
    if cfg then
        local ok, node = pcall(C_Traits.GetNodeInfo, cfg, PACT_NODE)
        if ok and type(node) == "table" then
            local rank = node.activeRank or node.ranksPurchased or node.currentRank
            if type(rank) == "number" and not (issecretvalue and issecretvalue(rank)) then
                return rank > 0, "talent"
            end
        end
    end
    if KnownSpellID(PACT_SPELL) == true then return true, "spell" end
    return HighestKnownSpell({ "Soul Link" }) ~= nil and TreeKey() == "demonology", "guess"
end
function missingBar.KeepsDemonAfterSacrifice()
    return (missingBar.PactLearned())
end

-- Demon plan, per talent tree (Buffs & Consumes > Demon plan):
--   "sacrifice"  summon the demon you sacrifice and sacrifice it until the
--                buff is up, then quiet (another demon out still reminds)
--   "keep"       keep your demon for this tree out; remind when it isn't
--   "either"     a sacrifice buff or any demon out is fine (the default)
--   "off"        no demon reminder
-- Each tree has a plan for solo, party and raid (keys "affliction_raid"
-- and so on); unset means the default below. Without Demonic Sacrifice
-- learned, Sacrifice counts as Either.
missingBar.DEMON_PLAN_DEFAULTS = { affliction_raid = "sacrifice" }
function missingBar.GroupKind()
    if IsInRaid and IsInRaid() then return "raid" end
    if IsInGroup and IsInGroup() then return "party" end
    return "solo"
end
function missingBar.DemonPlanFor(key)
    local plans = profile and profile.demonPlans
    return type(plans) == "table" and plans[key] or missingBar.DEMON_PLAN_DEFAULTS[key] or "either"
end
function missingBar.DemonPlan(sacrificeKnown)
    local plan = missingBar.DemonPlanFor(TreeKey() .. "_" .. missingBar.GroupKind())
    if plan == "sacrifice" and not sacrificeKnown then return "either" end
    return plan
end
missingBar.TreeKey = function() return TreeKey() end

-- Whether an item's "Show in" setting (Always, Party+, Raid) lets it show
-- now. It wins over the spec checks: a demon set to Party+ never reminds
-- you solo, whatever your talents would ask for.
function missingBar.ScopeAllows(key)
    local scope = profile and profile.missingBarScope and profile.missingBarScope[key]
    if scope == nil then return true end
    local inRaid = IsInRaid and IsInRaid() or false
    if scope == "raid" then return inRaid end
    return inRaid or (IsInGroup and IsInGroup()) or false
end

-- A spec or talent change: the demon reminder, its plan and pick, and the
-- Utility Bar's demon button follow the new tree. The client can report
-- the new talents a moment after the event, so this runs now and again
-- after half a second and two seconds, reading the tree fresh each time.
function missingBar.TalentsChanged()
    local function Redo()
        traitCache.at = -1
        if InCombatLockdown() then
            missingBar.talentsPending = true
            return
        end
        missingBar.talentsPending = nil
        if missingBar.UpdateGroupBuffs then missingBar.UpdateGroupBuffs() end
        if missingBar.Layout then missingBar.Layout() end
        if WarlockHudUtilityBar and WarlockHudUtilityBar.Refresh then WarlockHudUtilityBar.Refresh() end
        if WarlockHudFixitsChanged then WarlockHudFixitsChanged() end
    end
    Redo()
    if C_Timer and C_Timer.After then
        C_Timer.After(0.5, Redo)
        C_Timer.After(2, Redo)
    end
end

-- /grim debug demon: how the demon reminder picks its demon.
function missingBar.DemonDebug()
    local function Say(text) print("|cff9482c9Grimoire demon:|r " .. text) end
    traitCache.at = -1
    local traits = TraitPoints()
    Say("trait config " .. tostring(TraitConfig()) .. ", trait points "
        .. (traits and table.concat(traits, "/") or "none"))
    Say("tab API points " .. TreePoints(1) .. "/" .. TreePoints(2) .. "/" .. TreePoints(3)
        .. ", signatures " .. SignatureCount(1) .. "/" .. SignatureCount(2) .. "/" .. SignatureCount(3))
    Say("used points " .. tostring(TalentPoints(1)) .. "/" .. tostring(TalentPoints(2)) .. "/"
        .. tostring(TalentPoints(3)) .. " (Affliction/Demonology/Destruction) -> tree " .. TreeKey()
        .. ", fire build " .. tostring(FireBuild()))
    local sacrifice = KnownSpellID(18788) == true
    Say("Demonic Sacrifice known " .. tostring(sacrifice) .. ", stage " .. tostring(groupBuffIcons.demonStage)
        .. ", pet " .. tostring(missingBar.PetDemonName and missingBar.PetDemonName() or "?"))
    Say("known demons " .. table.concat(KnownDemons(), ", ") .. ", Sayaad pick "
        .. tostring(WarlockHudSayaadPick(profile)))
    local picks = {}
    for key, value in pairs(profile and profile.missingBarDemonPicks or {}) do
        picks[#picks + 1] = key .. "=" .. tostring(value)
    end
    Say("saved picks " .. (#picks > 0 and table.concat(picks, ", ") or "none")
        .. ", old single pick " .. tostring(profile and profile.missingBarDemon))
    local planKey = TreeKey() .. "_" .. missingBar.GroupKind()
    Say("demon plan " .. tostring(missingBar.DemonPlan(sacrifice)) .. " (" .. planKey .. " set to "
        .. missingBar.DemonPlanFor(planKey) .. ")")
    local pact, how = missingBar.PactLearned()
    Say("Demonic Pact " .. tostring(pact) .. " (from " .. tostring(how) .. "), fire build "
        .. tostring(FireBuild()) .. ": sacrifice " .. tostring(ChosenDemon(true, true))
        .. ", then keep out " .. tostring(ChosenDemon(false, true)))
    Say("chosen: to keep out " .. tostring(ChosenDemon(false, sacrifice))
        .. (sacrifice and (", to sacrifice " .. tostring(ChosenDemon(true, true))) or ""))
    local action = WarlockHudAPI and WarlockHudAPI.MissingBarAction and WarlockHudAPI.MissingBarAction("demon")
    Say("button: " .. tostring(action and action.label))
end

-- Items the combined bar takes over from the main and utility rows.
local MOVED_TO_BAR = { demon = true, healthstone = true, soulstone = true }
function missingBar.UtilityHasShards()
    if profile == nil then return false end
    -- The shard orb shows the count and trims, so the HUD's shard icon is
    -- not needed while it is on.
    if profile.utilityBarStyle ~= "row" and profile.launcherEnabled ~= false then return true end
    return profile.utilityBarEnabled ~= false and profile.enabled.ubshards ~= false
end

function missingBar.WithoutDemon(order)
    if not missingBar.built then return order end
    local result = {}
    for _, key in ipairs(order) do
        if not MOVED_TO_BAR[key] then result[#result + 1] = key end
    end
    return result
end

-- Stones join the bar once their create spell is learned (or the stone
-- is forced on), matching the old row rule.
function missingBar.StoneShown(key)
    if not profile or profile.enabled[key] == false then return false end
    return FeatureSpellLearned(key) or profile.enabled[key] == true
end

local function StoneData(key)
    for _, stone in ipairs(STONES) do
        if (stone.name == "Healthstone" and "healthstone" or "soulstone") == key then
            return stone
        end
    end
end

-- Wizard Oil slot: oil icon, tooltip and missing glow.
function missingBar.BuildWeaponOil(holder)
    local icon = holder:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints(holder)
    icon:SetTexture(C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(20749)
        or "Interface\\Icons\\INV_Potion_104")
    icon:SetTexCoord(ICON_CROP, 1 - ICON_CROP, ICON_CROP, 1 - ICON_CROP)
    icon:SetDesaturated(missingBar.ReminderDesaturated(profile.colorActiveConsumes))
    holder:EnableMouse(true)
    holder:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Wizard Oil")
        GameTooltip:AddLine("Tracks a Wizard Oil on your weapon.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    holder:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local border = MakeBorder(holder, 0, consumeState.size)
    local glow = missingBar.MakeBarGlow(holder, 0, border, consumeState.size, true)
    glow.pulseIcon = icon
    consumeState.glows.weaponoil = glow
end

function missingBar.BuildStoneIcon(holder, key)
    local stone = StoneData(key)
    local icon = holder:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints(holder)
    icon:SetTexture(stone and C_Item and C_Item.GetItemIconByID
        and C_Item.GetItemIconByID(stone.defaultID))
    icon:SetTexCoord(ICON_CROP, 1 - ICON_CROP, ICON_CROP, 1 - ICON_CROP)
    MakeBorder(holder, 0, BUFF_ICON_SIZE)
    local glow = missingBar.MakeBarGlow(holder, 0, nil, BUFF_ICON_SIZE)
    glow.pulseIcon = icon
    groupBuffIcons.stoneBar = groupBuffIcons.stoneBar or {}
    groupBuffIcons.stoneBar[key] = { icon = icon, glow = glow }
end

-- Owned stone item in the bags, if any.
local function OwnedStone(stone)
    if not stone or not C_Item or not C_Item.GetItemCount then return nil end
    for _, itemID in ipairs(stone.ids) do
        if (C_Item.GetItemCount(itemID) or 0) > 0 then return itemID end
    end
end

-- Highest-rank create spell; learnNames are listed lowest rank first.
local function StoneCreateSpell(stone)
    if not stone then return nil end
    local names = {}
    for index = #stone.learnNames, 1, -1 do names[#names + 1] = stone.learnNames[index] end
    return HighestKnownSpell(names)
end

-- Healthstone is missing when none is in the bags. Soulstone is missing
-- when its cooldown is ready and no assigned soulstone is active.
function missingBar.UpdateStoneStates()
    if not missingBar.built or not groupBuffIcons.stoneBar then return end
    groupBuffIcons.stoneMissing = groupBuffIcons.stoneMissing or {}
    local changed = false
    local health = StoneData("healthstone")
    if groupBuffIcons.stoneBar.healthstone then
        local missing = OwnedStone(health) == nil
        if groupBuffIcons.stoneMissing.healthstone ~= missing then changed = true end
        groupBuffIcons.stoneMissing.healthstone = missing
    end
    local soul = StoneData("soulstone")
    if groupBuffIcons.stoneBar.soulstone and soul and C_Item.GetItemCooldown then
        local owned = OwnedStone(soul)
        local start, duration = C_Item.GetItemCooldown(owned or soul.defaultID)
        local ready
        if (not issecretvalue or (not issecretvalue(start) and not issecretvalue(duration)))
            and type(start) == "number" and type(duration) == "number" then
            ready = duration <= 0 or start + duration <= GetTime()
        elseif not owned then
            ready = true
        end
        local target = WarlockHudSoulstoneAssignmentTarget
            and WarlockHudSoulstoneAssignmentTarget()
        local status = target and WarlockHudSoulstoneAuraStatus
            and WarlockHudSoulstoneAuraStatus(target)
        local state = WarlockHudSoulstoneWarningState
        if state then
            state.owned, state.ready, state.status, state.target = owned ~= nil, ready, status, target
            state.flash = false
            state.cooldown = (not issecretvalue or (not issecretvalue(start)
                and not issecretvalue(duration)))
                and (tostring(start) .. "/" .. tostring(duration)) or "secret"
        end
        if ready ~= nil then
            local missing = ready == true and status ~= true
            if groupBuffIcons.stoneMissing.soulstone ~= missing then changed = true end
            groupBuffIcons.stoneMissing.soulstone = missing
        end
    end
    if changed and missingBar.Layout then missingBar.Layout() end
end

-- Group member name for a GUID, for /use [@name] targeting.
local function GroupNameForGUID(guid)
    if not guid then return nil end
    local units = { "player" }
    local raid = IsInRaid and IsInRaid()
    local count = raid and GetNumGroupMembers() or (GetNumSubgroupMembers and GetNumSubgroupMembers() or 0)
    for index = 1, count do units[#units + 1] = (raid and "raid" or "party") .. index end
    for _, unit in ipairs(units) do
        local ok, unitGUID = pcall(UnitGUID, unit)
        if ok and unitGUID == guid and (not issecretvalue or not issecretvalue(unitGUID)) then
            local name, realm = UnitName(unit)
            if name and realm and realm ~= "" then name = name .. "-" .. realm end
            return name
        end
    end
end

function missingBar.BuildDemonIcon(holder)
    local icon = holder:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints(holder)
    icon:SetTexture(C_Spell.GetSpellTexture(688))
    icon:SetTexCoord(ICON_CROP, 1 - ICON_CROP, ICON_CROP, 1 - ICON_CROP)
    MakeBorder(holder, 0, BUFF_ICON_SIZE)
    local glow = missingBar.MakeBarGlow(holder, 0, nil, BUFF_ICON_SIZE)
    glow.pulseIcon = icon
    groupBuffIcons.demonBar = { icon = icon, glow = glow }
end

-- Where to change the demon the button summons. This button has no hover
-- menu (removed in bars22: clicks only); the per-tree pick comes from the
-- utility bar's Summon demon list. The Sacrifice plan picks its own demons
-- and ignores that pick, so it gets no hint.
missingBar.DEMON_PICK_HINT = "To summon a different demon, right-click the utility bar's"
    .. " Summon demon button and pick one."

local function MissingBarAction(key)
    if key == "healthstone" or key == "soulstone" then
        local stone = StoneData(key)
        local owned = OwnedStone(stone)
        if not owned then
            local create = StoneCreateSpell(stone)
            return create and { type = "spell", spell = create, label = create }
        end
        if key == "healthstone" then
            return { type = "item", item = "item:" .. owned,
                label = "Use Healthstone", itemID = owned }
        end
        local target = WarlockHudSoulstoneAssignmentTarget
            and WarlockHudSoulstoneAssignmentTarget()
        local name = GroupNameForGUID(target)
        if name then
            return { type = "macro", macrotext = "/use [@" .. name .. "] item:" .. owned,
                label = "Soulstone " .. name .. " (your assignment)", itemID = owned }
        end
        return { type = "macro",
            macrotext = "/use [@target,help,nodead][@player] item:" .. owned,
            label = "Soulstone your friendly target, or yourself", itemID = owned }
    end
    if key == "demon" then
        -- Outside its "Show in" setting the sacrifice plan is off: the
        -- button just summons your demon for this talent tree.
        if not missingBar.ScopeAllows("demon") then
            local name = ChosenDemon(false, false)
            return name and { type = "spell", spell = "Summon " .. name,
                label = "Summon " .. name, hint = missingBar.DEMON_PICK_HINT }
        end
        local stage = groupBuffIcons.demonStage
        if stage == "sacrifice" then
            return { type = "spell", spell = "Demonic Sacrifice",
                label = "Cast Demonic Sacrifice" }
        end
        -- The Sacrifice plan summons the demon you sacrifice (the follow-up
        -- demon only with Demonic Pact); the other plans your demon for
        -- this talent tree.
        local plan = groupBuffIcons.demonPlan or missingBar.DemonPlan(KnownSpellID(18788) == true)
        local forSacrifice = stage == "summon_sacrifice" or (stage == nil and plan == "sacrifice"
            and not missingBar.KeepsDemonAfterSacrifice())
        local name = ChosenDemon(forSacrifice, plan == "sacrifice")
        return name and { type = "spell", spell = "Summon " .. name,
            label = "Summon " .. name .. (forSacrifice and " to sacrifice" or ""),
            hint = plan ~= "sacrifice" and missingBar.DEMON_PICK_HINT or nil }
    end
    if key == "wellfed" then
        local itemID, name = FindBestFood()
        return itemID and { type = "item", item = "item:" .. itemID,
            label = "Eat " .. name, itemID = itemID }
    end
    if key == "armor" then
        local name = HighestKnownSpell({ "Demon Armor", "Demon Skin" })
        return name and { type = "spell", spell = name, label = "Cast " .. name }
    elseif key == "soullink" then
        return HighestKnownSpell({ "Soul Link" })
            and { type = "spell", spell = "Soul Link", label = "Cast Soul Link" }
    elseif key == "wizardoil" then
        local stone = PreferredStone()
        local label = stone == "firestone" and "Firestone" or "Spellstone"
        local itemID, itemName = FindBagItem(STONE_ITEM_PATTERNS[stone])
        if itemID then
            return { type = "macro", macrotext = "/use item:" .. itemID .. "\n/use 16",
                label = "Apply " .. (itemName or label) .. " to your main hand",
                itemID = itemID }
        end
        local create = HighestKnownSpell(STONE_CREATE_SPELLS[stone])
        if create then
            return { type = "spell", spell = create,
                label = create .. ", then click again to apply it" }
        end
        return nil
    elseif key == "weaponoil" then
        local oilID, oilName = FindBagItem(STONE_ITEM_PATTERNS.oil)
        if oilID then
            return { type = "macro", macrotext = "/use item:" .. oilID .. "\n/use 16",
                label = "Apply " .. (oilName or "Wizard Oil") .. " to your main hand",
                itemID = oilID }
        end
        return nil
    end
    for _, effect in ipairs(consumeState.effects) do
        if effect.key == key and effect.itemID and C_Item and C_Item.GetItemCount
            and (C_Item.GetItemCount(effect.itemID) or 0) > 0 then
            local name = C_Item.GetItemNameByID and C_Item.GetItemNameByID(effect.itemID)
            return { type = "item", item = "item:" .. effect.itemID,
                label = "Use " .. (name or effect.label), itemID = effect.itemID }
        end
    end
end

local function RefreshMissingBarActions()
    if not missingBar.built or InCombatLockdown() then return end
    for key, button in pairs(missingBar.buttons or {}) do
        local action = MissingBarAction(key)
        button:SetAttribute("type", action and action.type or nil)
        button:SetAttribute("spell", action and action.spell or nil)
        button:SetAttribute("item", action and action.item or nil)
        button:SetAttribute("macrotext", action and action.macrotext or nil)
        button.actionLabel = action and action.label
        button.actionHint = action and action.hint
        button.actionItemID = action and action.itemID
        button.actionSpellID = nil
        if action and action.spell and C_Spell and C_Spell.GetSpellIDForSpellIdentifier then
            local ok, spellID = pcall(C_Spell.GetSpellIDForSpellIdentifier, action.spell)
            if ok and type(spellID) == "number"
                and (not issecretvalue or not issecretvalue(spellID)) then
                button.actionSpellID = spellID
            end
        end
        local holder = button:GetParent()
        if holder then
            if not holder.barCount then
                local count = holder:CreateFontString(nil, "OVERLAY",
                    "NumberFontNormalSmall")
                count:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -1, 1)
                holder.barCount = count
            end
            local itemCount = action and action.itemID and C_Item and C_Item.GetItemCount
                and C_Item.GetItemCount(action.itemID) or 0
            holder.barCount:SetText(itemCount > 1 and tostring(itemCount) or "")
        end
        -- Grey icons have nothing to click: not learned or none in bags.
        local glow = key == "armor" and armorGlow
            or key == "wellfed" and wellFedGlow
            or key == "demon" and groupBuffIcons.demonBar
                and groupBuffIcons.demonBar.glow
            or (key == "healthstone" or key == "soulstone") and groupBuffIcons.stoneBar
                and groupBuffIcons.stoneBar[key] and groupBuffIcons.stoneBar[key].glow
            or key == "soullink" and groupBuffIcons.soulLinkReminder
                and groupBuffIcons.soulLinkReminder.glow
            or consumeState.glows and consumeState.glows[key]
        if glow then
            glow.noAction = action == nil
            if glow.pulseIcon then glow.pulseIcon:SetDesaturated(action == nil) end
            -- The demon icon shows the demon a click would summon.
            if key == "demon" and glow.pulseIcon and button.actionSpellID then
                local texture = C_Spell.GetSpellTexture(button.actionSpellID)
                if texture then glow.pulseIcon:SetTexture(texture) end
            end
            -- The food icon shows the food a click would eat.
            if key == "wellfed" and glow.pulseIcon then
                glow.defaultTexture = glow.defaultTexture or glow.pulseIcon:GetTexture()
                local texture = action and action.itemID and C_Item
                    and C_Item.GetItemIconByID and C_Item.GetItemIconByID(action.itemID)
                glow.pulseIcon:SetTexture(texture or glow.defaultTexture)
            end
        end
    end
end

local function MakeMissingBarButton(holder, key)
    local button = CreateFrame("Button", nil, holder, "SecureActionButtonTemplate")
    button:SetAllPoints(holder)
    button:SetFrameLevel(holder:GetFrameLevel() + 10)
    button:RegisterForClicks("AnyUp", "AnyDown")
    button:SetScript("OnEnter", function(self)
        local holderEnter = holder:GetScript("OnEnter")
        -- Prefer the game's own spell or item tooltip for the click action.
        local shown = false
        if self.actionSpellID and GameTooltip.SetSpellByID then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            shown = pcall(GameTooltip.SetSpellByID, GameTooltip, self.actionSpellID)
        elseif self.actionItemID and GameTooltip.SetItemByID then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            shown = pcall(GameTooltip.SetItemByID, GameTooltip, self.actionItemID)
        end
        if shown then
            GameTooltip:AddLine(" ")
        elseif holderEnter then
            holderEnter(holder)
        else
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText((missingBar.NAMES[key] or "Buff") .. " missing")
        end
        GameTooltip:AddLine(self.actionLabel and ("Click: " .. self.actionLabel)
            or "Nothing to click: not learned or none in your bags.", 0.4, 1, 0.4, true)
        if self.actionHint then GameTooltip:AddLine(self.actionHint, 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    missingBar.buttons = missingBar.buttons or {}
    missingBar.buttons[key] = button
    return button
end
missingBar.MakeMissingBarButton = MakeMissingBarButton

-- Short labels under combined-bar icons, like EllesmereUI's first-word labels.
missingBar.LABELS = {
    armor = "Armor", soullink = "Link", demon = "Demon",
    healthstone = "Health", soulstone = "Soul", wellfed = "Food", flask = "Flask",
    spelldamage = "Arcane", shadow = "Shadow", fire = "Fire", wizardoil = "Stone",
    weaponoil = "Oil",
    manaregen = "Mana", owl = "Owl", wickedregen = "Wicked",
    greaterfortitude = "Fort", phalanx = "Phalanx", whale = "Whale", mongoose = "Mongoose",
}

-- Tooltip titles for combined-bar icons.
missingBar.NAMES = {
    armor = "Demon Armor / Demon Skin", soullink = "Soul Link", wellfed = "Well Fed",
    demon = "Demon", healthstone = "Healthstone", soulstone = "Soulstone",
    wizardoil = "Firestone / Spellstone", weaponoil = "Wizard Oil",
    flask = "Flask", spelldamage = "Greater Arcane Elixir",
    shadow = "Elixir of Shadow Power", fire = "Fire Damage Elixir",
    mongoose = "Elixir of the Mongoose",
    manaregen = "Mana Regeneration", owl = "Elixir of the Owl",
    wickedregen = "Elixir of Wicked Regeneration",
    greaterfortitude = "Elixir of Greater Fortitude",
    phalanx = "Elixir of the Phalanx", whale = "Elixir of the Whale",
}

-- Packs the combined bar left to right with only confirmed-missing effects.
-- A nil (unreadable) aura state keeps the last readable answer, so the bar
-- does not empty itself while auras are restricted in combat.
local function LayoutMissingBar()
    if not missingBar.built or not profile or not rowFrames.buffAnchor then return end
    -- Holders own secure click buttons, so they cannot move or hide in
    -- combat. Keep the bar as it was and lay it out again afterwards.
    if InCombatLockdown() then
        missingBar.pendingLayout = true
        return
    end
    missingBar.pendingLayout = false
    RefreshMissingBarActions()
    local size = BUFF_ICON_SIZE
    -- Labels sit under the icons, so the bar leaves room between them.
    local spacing = math.max(ICON_SPACING, math.floor(size / 2))
    -- Missing icons are collected first, then centered in the bar's Edit
    -- Mode area so the row stays centered as icons come and go.
    local queue = {}
    local function Place(holder, missing, key, label, renewTexture)
        if not holder then return end
        holder:SetShown(missing and true or false)
        -- A buff about to run out: its own icon over the slot, since the
        -- slot's missing icon stays hidden while the buff is up.
        if renewTexture and not holder.renewFrame then
            holder.renewFrame = CreateFrame("Frame", nil, holder)
            holder.renewFrame:SetAllPoints(holder)
            holder.renewFrame:SetFrameLevel(holder:GetFrameLevel() + 8)
            holder.renewFrame:EnableMouse(false)
            holder.renewFrame.icon = holder.renewFrame:CreateTexture(nil, "ARTWORK")
            holder.renewFrame.icon:SetAllPoints(holder.renewFrame)
            holder.renewFrame.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        end
        if holder.renewFrame then
            if renewTexture then holder.renewFrame.icon:SetTexture(renewTexture) end
            holder.renewFrame:SetShown(renewTexture ~= nil and missing and true or false)
        end
        -- Missing or about to run out: the violet reminder glow round it.
        if missing and not holder.reminderGlow then
            holder.reminderGlow = WarlockHudReminderGlow.Add(holder, holder, false, size, size)
        end
        if holder.reminderGlow then
            WarlockHudReminderGlow.Resize(holder.reminderGlow, size, size)
            holder.reminderGlow:SetShown(missing and true or false)
        end
        if missing then
            if not holder.barLabel then
                local label = holder:CreateFontString(nil, "OVERLAY",
                    "GameFontHighlightSmall")
                label:SetPoint("TOP", holder, "BOTTOM", 0, -2)
                label:SetTextColor(1, 1, 1, 1)
                WarlockHudFonts.Apply(label, profile, "fontIconSize", 10, "hudFontFace")
                holder.barLabel = label
            end
            holder.barLabel:SetText(label or missingBar.LABELS[key] or "")
            queue[#queue + 1] = holder
        end
    end
    local function Flush()
        local count = #queue
        local total = count * size + math.max(0, count - 1) * spacing
        local start = math.max(0, ((rowFrames.buffAnchor:GetWidth() or total) - total) / 2)
        for index, holder in ipairs(queue) do
            holder:ClearAllPoints()
            holder:SetPoint("CENTER", rowFrames.buffAnchor, "LEFT",
                start + (index - 1) * (size + spacing) + size / 2, 0)
        end
    end
    local holders = groupBuffIcons.holders or {}
    if missingBar.testUntil then
        -- Test preview: every built buff and consume shows as missing. The
        -- normal update functions restore real state when the test ends.
        local function Force(part) if part then part:Show() end end
        for _, entry in ipairs(groupBuffIcons) do
            Force(entry.icon); Force(entry.border); Force(entry.glow)
        end
        local soulLink = groupBuffIcons.soulLinkReminder
        if soulLink then
            Force(soulLink.icon); Force(soulLink.border); Force(soulLink.glow)
        end
        Force(armorGlow)
        Force(wellFedGlow)
        for _, glow in pairs(consumeState.glows or {}) do Force(glow) end
        for _, key in ipairs(missingBar.order) do
            Place(holders[key] or (consumeState.holders or {})[key], true, key)
        end
        Flush()
        return
    end
    local states = {}
    local buffsOn = profile.buffsEnabled ~= false
    for _, key in ipairs(missingBar.buffs) do
        local missing = false
        if buffsOn then
            if key == "armor" then
                missing = armorGlow ~= nil and armorGlow.lastStatus == false
            elseif key == "demon" then
                missing = groupBuffIcons.demonMissing == true
            elseif key == "healthstone" or key == "soulstone" then
                missing = groupBuffIcons.stoneMissing ~= nil
                    and groupBuffIcons.stoneMissing[key] == true
            elseif key == "soullink" then
                local reminder = groupBuffIcons.soulLinkReminder
                missing = reminder ~= nil and reminder.icon:IsShown()
            else
                for _, entry in ipairs(groupBuffIcons) do
                    if entry.buff.key == key then
                        missing = entry.hasCaster == true and entry.hasBuff == false
                        break
                    end
                end
            end
        end
        states[key] = missing
    end
    local consumesOn = profile.consumesEnabled ~= false
    local consumeHolders = consumeState.holders or {}
    for _, key in ipairs(missingBar.consumes) do
        local glow = key == "wellfed" and wellFedGlow
            or (consumeState.glows and consumeState.glows[key])
        states[key] = consumesOn and glow ~= nil and glow.lastStatus == false
    end
    -- Items limited to parties or raids stay hidden elsewhere.
    local scopes = profile.missingBarScope or {}
    local inRaid = IsInRaid and IsInRaid() or false
    local inGroup = inRaid or (IsInGroup and IsInGroup()) or false
    -- With the shard orb's fix-its on, the orb shows what is missing and
    -- this bar stays empty (its answers are still worked out here).
    local orbTakes = WarlockHudLauncher and WarlockHudLauncher.FixitsOn
        and WarlockHudLauncher.FixitsOn() or false
    local visible = {}
    local soon = not orbTakes and WarlockHudExpiring and WarlockHudExpiring.List
        and WarlockHudExpiring.List() or {}
    for _, key in ipairs(missingBar.order) do
        local scope = scopes[key]
        local allowed = scope == nil or (scope == "group" and inGroup)
            or (scope == "raid" and inRaid)
        if states[key] and allowed then visible[#visible + 1] = key end
        -- About to run out (Expiring soon): with the orb's pop-outs off it
        -- shows here, labelled Renew, when you can renew it.
        local action = not states[key] and not orbTakes and soon[key] ~= nil and MissingBarAction(key)
        local renewTexture = action and (action.itemID and C_Item and C_Item.GetItemIconByID
            and C_Item.GetItemIconByID(action.itemID)
            or action.spell and C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(action.spell))
            or nil
        local renew = action and renewTexture and true or false
        Place(holders[key] or consumeHolders[key], (states[key] or renew) and allowed and not orbTakes, key,
            renew and "Renew" or nil, renew and renewTexture or nil)
    end
    Flush()
    -- The orb's fix-it pop-outs read the same answers (out of combat only).
    missingBar.states = states
    missingBar.visible = visible
    if WarlockHudFixitsChanged then WarlockHudFixitsChanged() end
end

missingBar.Layout = LayoutMissingBar

local function SetMissingGlow(glow, status, colorActive)
    if not glow then return end
    if status ~= nil then glow.lastStatus = status end
    if status ~= nil and glow.pulseIcon and profile then
        if missingBar.built then
            glow.pulseIcon:SetDesaturated(glow.noAction == true)
        else
            glow.pulseIcon:SetDesaturated((status == true)
                ~= (colorActive ~= false))
        end
    end
    local missing = status == false
    glow:SetShown(missing)
    if not missing and glow.pulseIcon then glow.pulseIcon:SetAlpha(1) end
end

local function UpdateArmorGlow()
    SetMissingGlow(armorGlow, ReadPlayerBuffNames({ "Demon Armor", "Demon Skin" }),
        profile.colorActiveBuffs)
    LayoutMissingBar()
end

local function UpdateWellFedGlow()
    local active = ReadPlayerBuffIDs(wellFedIDs)
    if active ~= true then
        local named = ReadPlayerBuffNames(WELL_FED_NAMES)
        if named == true then active = true
        elseif active == nil then active = named end
    end
    SetMissingGlow(wellFedGlow, active, profile.colorActiveConsumes)
    if wellFedGlow and profile.consumeReminders.wellfed == false then
        wellFedGlow:Hide()
        if wellFedGlow.pulseIcon then wellFedGlow.pulseIcon:SetAlpha(1) end
    end
    LayoutMissingBar()
end

local function ReadConsumableEffect(effect)
    if InCombatLockdown() or not C_UnitAuras
        or (C_Secrets and C_Secrets.ShouldAurasBeSecret
            and C_Secrets.ShouldAurasBeSecret()) then return nil end
    if not C_UnitAuras.GetPlayerAuraBySpellID then
        return ReadPlayerBuffNames(effect.names)
    end
    for spellID in pairs(effect.ids) do
        local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, spellID)
        if not ok or (issecretvalue and issecretvalue(aura)) then return nil end
        if aura then return true end
    end
    -- None of the known effect IDs: look the buff up by name, and remember
    -- its ID (Forever's elixir effects often differ from classic's).
    if effect.names and C_UnitAuras.GetAuraDataBySpellName then
        for _, name in ipairs(effect.names) do
            local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", name, "HELPFUL")
            if ok and aura and not (issecretvalue and issecretvalue(aura)) then
                local spellID = aura.spellId
                if type(spellID) == "number" and not (issecretvalue and issecretvalue(spellID)) then
                    effect.ids[spellID] = true
                end
                return true
            end
        end
    end
    return false
end

-- A coating whose enchant ID we don't know (Forever reports some by their
-- effect spell): read the weapon's tooltip, where the coating shows by
-- name ("Brilliant Wizard Oil (30 min)"). Out of combat only; the answer
-- is kept per ID so it is read once.
local coatingByTooltip = {}
local function TooltipCoatings(slotIndex)
    if not C_TooltipInfo or not C_TooltipInfo.GetInventoryItem then return nil end
    local ok, info = pcall(C_TooltipInfo.GetInventoryItem, "player", slotIndex == 1 and 17 or 16)
    if not ok or (issecretvalue and issecretvalue(info)) or type(info) ~= "table"
        or type(info.lines) ~= "table" then return nil end
    local found = {}
    for _, line in ipairs(info.lines) do
        local text = type(line) == "table" and line.leftText
        if type(text) == "string" and not (issecretvalue and issecretvalue(text)) then
            local kind = (text:find("Wizard Oil", 1, true) or text:find("Mana Oil", 1, true)) and "oil"
                or text:find("Firestone", 1, true) and "firestone"
                or text:find("Spellstone", 1, true) and "spellstone" or nil
            -- Only a timed coating line ("(15 min)"), not the item's name.
            local amount, unit = text:match("%((%d+) ?(%a+)%)")
            if kind and amount then
                local minutes = tonumber(amount)
                if unit:sub(1, 1) == "h" then minutes = minutes * 60
                elseif unit:sub(1, 1) == "s" then minutes = minutes / 60 end
                found[#found + 1] = { kind = kind, minutes = minutes }
            end
        end
    end
    return found
end
-- An enchant whose ID we don't know (Forever reports some by their effect
-- spell): named from the weapon's tooltip, where coatings show by name. With
-- two coatings on, the one whose time matches this enchant's.
local function CoatingFromTooltip(slotIndex, enchantID, timeLeft)
    if enchantID and coatingByTooltip[enchantID] then return coatingByTooltip[enchantID] end
    local found = TooltipCoatings(slotIndex)
    if not found or #found == 0 then return nil end
    if #found == 1 then
        if enchantID then coatingByTooltip[enchantID] = found[1].kind end
        return found[1].kind
    end
    if type(timeLeft) ~= "number" then return nil end
    local minutes, best, gap = timeLeft / 60000, nil, nil
    for _, entry in ipairs(found) do
        local d = math.abs(entry.minutes - minutes)
        if not gap or d < gap then best, gap = entry.kind, d end
    end
    return gap and gap <= 1.5 and best or nil
end

-- What is on the weapons: status is "firestone", "spellstone", "oil", false
-- (nothing) or nil (unreadable); then the stone's time left (ms), whether
-- an oil is on, and each coating's time left by kind ({ stone =, oil = },
-- ms). A Firestone or Spellstone and an oil can be on at once.
local function ReadWeaponCoating()
    -- Weapon coatings are not UNIT_AURA data. Check each returned field below;
    -- the global secret-aura state must not suppress an otherwise readable
    -- empty weapon-enchant list (which confirms the buff is missing).
    if InCombatLockdown() or not C_Item or not C_Item.GetWeaponEnchantInfo then
        return nil
    end
    local ok, status, remainingMs, oil, times = pcall(function()
        local oilFound, stone, stoneRemaining, left = false, nil, nil, {}
        local slots = { 0, 1, 2 }
        for _, slot in ipairs(slots) do
            local enchants = C_Item.GetWeaponEnchantInfo(slot)
            if (issecretvalue and issecretvalue(enchants))
                or type(enchants) ~= "table" then return nil end
            for _, enchant in ipairs(enchants) do
                if (issecretvalue and issecretvalue(enchant))
                    or type(enchant) ~= "table" then return nil end
                local present, enchantType, id, iconID = enchant.hasEnchant,
                    enchant.enchantType, enchant.enchantID, enchant.enchantIconID
                if issecretvalue and (issecretvalue(present)
                    or issecretvalue(enchantType) or issecretvalue(id)
                    or issecretvalue(iconID)) then return nil end
                local timeLeft = enchant.timeLeft
                if (issecretvalue and issecretvalue(timeLeft)) or type(timeLeft) ~= "number" then
                    timeLeft = nil
                end
                local kind
                if present then
                    local number = type(id) == "number"
                    if number and consumeState.oilEnchantIDs[id] then kind = "oil"
                    elseif number and consumeState.firestoneEnchantIDs[id] then kind = "firestone"
                    elseif number and consumeState.spellstoneEnchantIDs
                        and consumeState.spellstoneEnchantIDs[id] then kind = "spellstone"
                    elseif iconID ~= nil and iconID == consumeState.firestoneEnchantIconID then kind = "firestone"
                    elseif iconID ~= nil and iconID == consumeState.spellstoneEnchantIconID then kind = "spellstone"
                    else
                        kind = CoatingFromTooltip(slot, number and id or nil, timeLeft)
                        if not kind and not number then return nil end
                    end
                end
                if kind == "oil" then
                    oilFound = true
                    if timeLeft then left.oil = math.min(left.oil or timeLeft, timeLeft) end
                elseif kind and not stone then
                    stone = kind
                    if timeLeft then
                        left.stone = timeLeft
                        if kind == "firestone" then stoneRemaining = timeLeft end
                    end
                end
            end
        end
        if stone then return stone, stoneRemaining, oilFound, left end
        return oilFound and "oil" or false, nil, oilFound, left
    end)
    if not ok or (issecretvalue and issecretvalue(status)) then return nil end
    if issecretvalue and issecretvalue(remainingMs) then remainingMs = nil end
    return status, remainingMs, oil, times
end

-- /grim debug oil: every step that decides whether the weapon coating
-- shows as missing.
function missingBar.OilDebug()
    local function Say(text) print("|cff9482c9Grimoire oil:|r " .. text) end
    local function Has(list, key)
        for _, value in ipairs(list or {}) do if value == key then return true end end
        return false
    end
    Say("in combat " .. tostring(InCombatLockdown()))
    if C_Item and C_Item.GetWeaponEnchantInfo then
        for _, slot in ipairs({ 0, 1, 2 }) do
            local ok, enchants = pcall(C_Item.GetWeaponEnchantInfo, slot)
            if not ok then
                Say("slot " .. slot .. ": error " .. tostring(enchants))
            elseif type(enchants) ~= "table" then
                Say("slot " .. slot .. ": " .. type(enchants))
            else
                Say("slot " .. slot .. ": " .. #enchants .. " enchant(s)")
                for _, e in ipairs(enchants) do
                    if type(e) == "table" then
                        Say(string.format("  has %s type %s id %s icon %s",
                            tostring(e.hasEnchant), tostring(e.enchantType),
                            tostring(e.enchantID), tostring(e.enchantIconID)))
                    end
                end
            end
        end
    else
        Say("no C_Item.GetWeaponEnchantInfo")
    end
    local coating = ReadWeaponCoating()
    Say("coating read: " .. tostring(coating))
    for _, key in ipairs({ "wizardoil", "weaponoil" }) do
        local glow = consumeState.glows and consumeState.glows[key]
        Say(string.format("%s: enabled %s, reminder %s, in bar %s, glow %s, status %s, scope %s, state %s, listed %s, action %s",
            key, tostring(profile.enabled[key]), tostring(profile.consumeReminders[key]),
            tostring(Has(missingBar.consumes, key)), tostring(glow ~= nil),
            tostring(glow and glow.lastStatus), tostring((profile.missingBarScope or {})[key]),
            tostring(missingBar.states and missingBar.states[key]),
            tostring(Has(missingBar.visible, key)),
            tostring(MissingBarAction(key) and MissingBarAction(key).label)))
    end
    Say("in group " .. tostring(IsInGroup and IsInGroup()) .. ", in raid " .. tostring(IsInRaid and IsInRaid()))
end

local function UpdateConsumableGlows()
    if not profile then return end
    for _, effect in ipairs(consumeState.effects) do
        local glow = consumeState.glows[effect.key]
        if glow then
            SetMissingGlow(glow, ReadConsumableEffect(effect),
                profile.colorActiveConsumes)
            if not profile.consumeReminders[effect.key] then
                glow:Hide()
                glow.pulseIcon:SetAlpha(1)
            end
        end
    end
    local oilGlow = consumeState.glows.wizardoil
    local weaponOilGlow = consumeState.glows.weaponoil
    local coating, remainingMs, oilOn
    if oilGlow or weaponOilGlow then
        coating, remainingMs, oilOn = ReadWeaponCoating()
    end
    if weaponOilGlow then
        -- Wizard Oil is tracked on its own: only an oil counts, a
        -- Firestone or Spellstone does not.
        local oilStatus
        if coating ~= nil then oilStatus = coating == "oil" or oilOn == true end
        SetMissingGlow(weaponOilGlow, oilStatus, profile.colorActiveConsumes)
        if not profile.consumeReminders.weaponoil then
            weaponOilGlow:Hide()
            weaponOilGlow.pulseIcon:SetAlpha(1)
        end
    end
    if oilGlow then
        -- The stone is tracked on its own: only a Firestone or Spellstone
        -- counts, Wizard Oil does not.
        local coatingStatus
        if coating ~= nil then coatingStatus = coating == "firestone" or coating == "spellstone" end
        SetMissingGlow(oilGlow, coatingStatus, profile.colorActiveConsumes)
        if coating ~= nil and consumeState.oilIcon then
            consumeState.coating = coating
            local texture = coating == "firestone" and consumeState.firestoneTexture
                or coating == "spellstone" and consumeState.spellstoneTexture
                or missingBar.PreferredStoneTexture() or consumeState.oilTexture
            consumeState.oilIcon:SetTexture(texture)
            if coating == "firestone" and type(remainingMs) == "number"
                and remainingMs > 0 and consumeState.coatingCooldown then
                local seconds = math.min(7200, remainingMs / 1000)
                local now = GetTime()
                consumeState.coatingExpiresAt = now + seconds
                local shown = pcall(consumeState.coatingCooldown.SetCooldown,
                    consumeState.coatingCooldown, now - (7200 - seconds), 7200)
                consumeState.coatingCooldown:SetShown(shown)
            elseif coating ~= "firestone" then
                consumeState.coatingExpiresAt = nil
                if consumeState.coatingCooldown then
                    consumeState.coatingCooldown:Hide()
                end
            end
        end
        if not profile.consumeReminders.wizardoil then
            oilGlow:Hide()
            oilGlow.pulseIcon:SetAlpha(1)
        end
    end
    LayoutMissingBar()
end

local function ReadGroupBuff(buff)
    if not C_UnitAuras or not C_UnitAuras.GetPlayerAuraBySpellID
        or (C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret()) then
        return nil
    end
    local uncertain = false
    for spellID in pairs(buffIDs[buff.key]) do
        local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, spellID)
        if ok and (not issecretvalue or not issecretvalue(aura)) then
            if aura ~= nil then return true end
        else
            uncertain = true
        end
    end
    if uncertain then
        if not C_UnitAuras.GetAuraDataBySpellName then return nil end
        for _, name in ipairs(buff.names) do
            local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName,
                "player", name, "HELPFUL")
            if not ok or (issecretvalue and issecretvalue(aura)) then return nil end
            if aura ~= nil then return true end
        end
    end
    return false
end

local function DemonPresence()
    if not UnitExists or not UnitIsDeadOrGhost then return nil end
    local ok, exists, dead = pcall(function()
        local present = UnitExists("pet")
        return present, present and UnitIsDeadOrGhost("pet")
    end)
    if not ok or (issecretvalue and (issecretvalue(exists) or issecretvalue(dead))) then
        return nil
    end
    if exists and not dead then return true end
    return false
end

local function ReadDemonologyBuff(buff)
    if InCombatLockdown() then return nil end
    return ReadGroupBuff(buff)
end

function WarlockHudRowVisibility.DemonLayoutNeeded()
    if DemonPresence() ~= false then return false end
    local anyActive, allInactive = false, true
    for _, key in ipairs(SACRIFICE_KEYS) do
        local state = ReadDemonologyBuff(SACRIFICE_BUFFS[key])
        if state == true then anyActive = true end
        if state ~= false then allInactive = false end
    end
    return not anyActive and allInactive
end

local function ReadSoulLink()
    if InCombatLockdown() or not C_UnitAuras
        or not C_UnitAuras.GetAuraDataBySpellName
        or (C_Secrets and C_Secrets.ShouldAurasBeSecret
            and C_Secrets.ShouldAurasBeSecret()) then return nil end
    for _, unit in ipairs({ "pet", "player" }) do
        local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName,
            unit, "Soul Link", "HELPFUL")
        if not ok or (issecretvalue and issecretvalue(aura)) then return nil end
        if aura then return true end
    end
    return false
end

-- The current pet's demon type, or nil when it cannot be read. Succubus
-- and Incubus are the same demon (Sayaad) for Demonic Sacrifice.
local function PetDemonName()
    if not UnitCreatureFamily then return nil end
    local ok, family = pcall(UnitCreatureFamily, "pet")
    if not ok or type(family) ~= "string" or (issecretvalue and issecretvalue(family)) then
        return nil
    end
    if family == "Incubus" or family == "Sayaad" then return "Succubus" end
    return family
end
missingBar.PetDemonName = PetDemonName

local function UpdateDemonology()
    if not profile then return end
    local pet = DemonPresence()
    groupBuffIcons.sacrificeStates = groupBuffIcons.sacrificeStates or {}
    local sacrifice, allSacrificesInactive = false, true
    for _, key in ipairs(SACRIFICE_KEYS) do
        local state = ReadDemonologyBuff(SACRIFICE_BUFFS[key])
        if state ~= nil then groupBuffIcons.sacrificeStates[key] = state end
        if groupBuffIcons.sacrificeStates[key] == true then sacrifice = true end
        if state ~= false then allSacrificesInactive = false end
        local holder = groupBuffIcons.holders and groupBuffIcons.holders[key]
        if holder then holder:SetShown(groupBuffIcons.sacrificeStates[key] == true) end
    end
    local demonReminder = groupBuffIcons.demonReminder
    if demonReminder then
        local missing = pet == false and allSacrificesInactive
        demonReminder.icon:SetShown(missing)
        demonReminder.border:SetShown(missing)
        demonReminder.glow:SetShown(missing)
        if not missing then demonReminder.icon:SetAlpha(1) end
    end
    if pet ~= nil then
        -- Missing when there is no demon and no sacrifice buff, or, once
        -- Demonic Sacrifice is learned, whenever no sacrifice buff is up.
        -- With Demonic Sacrifice learned there are three steps:
        --   "summon_sacrifice": no sacrifice buff, no demon -> summon one to sacrifice
        --   "sacrifice": no sacrifice buff, demon out -> sacrifice it
        --   "summon": sacrifice buff up, no demon -> summon the follow-up demon
        -- Without the talent: no demon and no sacrifice buff -> summon.
        local sacrificeKnown = KnownSpellID(18788) == true
        local sacrificeUp = not allSacrificesInactive and sacrifice
        local plan = missingBar.DemonPlan(sacrificeKnown)
        local stage
        local function Same(a, b)
            if a == "Incubus" then a = "Succubus" end
            if b == "Incubus" then b = "Succubus" end
            return a ~= nil and a == b
        end
        if plan == "sacrifice" then
            -- Summon the demon you sacrifice and sacrifice it until the buff
            -- is up. Demonic Pact keeps the buff through a summon, so then
            -- the follow-up demon is reminded too.
            if allSacrificesInactive then
                local current = pet == true and PetDemonName()
                if pet == false then stage = "summon_sacrifice"
                elseif current and Same(current, ChosenDemon(true, true)) then stage = "sacrifice"
                elseif current then stage = "summon_sacrifice" end
            elseif sacrificeUp and pet == false and missingBar.KeepsDemonAfterSacrifice() then
                stage = "summon"
            end
        elseif plan == "keep" then
            -- A demon out, whatever else is up. Only a demon you picked
            -- yourself (Shift-click in the Utility Bar's demon list) has to
            -- be that one; with no pick, any demon out is fine.
            local current = pet == true and PetDemonName()
            local picked = WarlockHudDemonPick()
            if pet == false then stage = "summon"
            elseif current and picked and not Same(current, picked) then stage = "summon" end
        elseif plan == "either" then
            if allSacrificesInactive and pet == false then stage = "summon" end
        end
        groupBuffIcons.demonPlan = plan
        groupBuffIcons.demonStage = stage
        groupBuffIcons.demonMissing = stage ~= nil
    end
    -- The combined bar shows or hides its demon icon without a rebuild.
    if not missingBar.built and (pet == true or sacrifice or allSacrificesInactive)
        and groupBuffIcons.demonLayoutVisible ~= (pet == false and allSacrificesInactive) then
        pendingDemonRebuild = true
    end
    local soulLinkReminder = groupBuffIcons.soulLinkReminder
    if soulLinkReminder then
        local active = ReadSoulLink()
        local missing = pet == true and active == false
        soulLinkReminder.icon:SetShown(missing)
        soulLinkReminder.border:SetShown(missing)
        soulLinkReminder.glow:SetShown(missing)
        if not missing then soulLinkReminder.icon:SetAlpha(1) end
        if active ~= nil then groupBuffIcons.soulLinkState = active end
        -- In the combined bar this holder owns a secure button; the bar
        -- layout decides its visibility out of combat.
        if not missingBar.built then
            soulLinkReminder.holder:SetShown(pet == true
                or groupBuffIcons.soulLinkState == true)
        end
    end
end

local function GroupCasterClasses()
    if InCombatLockdown() then return lastGroupCasterClasses end
    local classes = {}
    if not IsInGroup() then
        lastGroupCasterClasses = classes
        return classes
    end
    local raid = IsInRaid()
    local count = GetNumGroupMembers()
    for index = 1, raid and count or count - 1 do
        local unit = (raid and "raid" or "party") .. index
        local ok, class = pcall(function() return select(2, UnitClass(unit)) end)
        if ok and class and (not issecretvalue or not issecretvalue(class)) then
            classes[class] = true
        end
    end
    lastGroupCasterClasses = classes
    return classes
end

local function UpdateGroupBuffs()
    if not profile then return end
    UpdateDemonology()
    local classes = GroupCasterClasses()
    for _, entry in ipairs(groupBuffIcons) do
        if not entry.buff.activeOnly then
            local hasBuff = ReadGroupBuff(entry.buff)
            if hasBuff ~= nil then entry.hasBuff = hasBuff end
            local hasCaster = classes[entry.buff.casterClass] and true or false
            entry.hasCaster = hasCaster
            -- During restricted aura states, the last readable value may say
            -- "active" after the native aura button has already disappeared.
            -- Show the reminder icon for a present caster so its border never
            -- becomes an empty square; leave native aura rendering alone.
            entry.icon:SetShown(hasCaster
                and (hasBuff == nil or entry.hasBuff ~= true))
            entry.border:SetShown(hasCaster
                or (hasBuff ~= nil and entry.hasBuff == true))
            -- A caster being present does not prove the buff is absent. Keep
            -- the placeholder during unknown aura states, but only pulse on
            -- a confirmed missing result.
            entry.glow:SetShown(hasCaster and hasBuff == false)
            if hasBuff ~= false and entry.icon then entry.icon:SetAlpha(1) end
        end
    end
    if missingBar.built then
        LayoutMissingBar()
        return
    end
    local visible = 0
    local breathHolder
    for _, key in ipairs(profile.buffOrder) do
        local holder = groupBuffIcons.holders and groupBuffIcons.holders[key]
        if holder then
            if key == "breath" then
                breathHolder = holder
            else
                local shown = key == "armor"
                    or (SACRIFICE_KEY_SET[key]
                        and groupBuffIcons.sacrificeStates
                        and groupBuffIcons.sacrificeStates[key] == true)
                    or (key == "soullink" and groupBuffIcons.soulLinkReminder
                        and groupBuffIcons.soulLinkReminder.holder:IsShown())
                if not shown then
                    for _, entry in ipairs(groupBuffIcons) do
                        if entry.buff.key == key then
                            shown = entry.hasBuff == true or entry.hasCaster
                            break
                        end
                    end
                end
                holder:SetShown(shown and true or false)
                if shown then
                    holder:ClearAllPoints()
                    holder:SetPoint("CENTER", rowFrames.buffAnchor, "LEFT",
                        visible * (BUFF_ICON_SIZE + ICON_SPACING) + BUFF_ICON_SIZE / 2, 0)
                    visible = visible + 1
                end
            end
        end
    end
    if breathHolder then
        breathHolder:ClearAllPoints()
        breathHolder:SetPoint("CENTER", rowFrames.buffAnchor, "LEFT",
            visible * (BUFF_ICON_SIZE + ICON_SPACING) + BUFF_ICON_SIZE / 2, 0)
        breathHolder:Show()
    end
end
missingBar.UpdateGroupBuffs = UpdateGroupBuffs

local function SetRangeColor(icon, inRange)
    if not icon then
        return
    end
    if (not issecretvalue or not issecretvalue(inRange)) and inRange == nil then
        icon:SetVertexColor(1, 1, 1)
    else
        icon:SetVertexColorFromBoolean(inRange, IN_RANGE_COLOR, OUT_OF_RANGE_COLOR)
    end
end

local function UpdateRange()
    if not C_Spell or not C_Spell.IsSpellInRange then
        return
    end

    for _, entry in ipairs(icons) do
        local inRange = C_Spell.IsSpellInRange(entry.rangeSpell.name, "target")
        SetRangeColor(entry.icon, inRange)
    end
end

local assignmentFlashes = {}
local activeAssignmentWarnings = {}
function WarlockHudPositionAssignmentHighlights()
    for key, frame in pairs(assignmentFlashes) do
        frame:Hide()
        if activeAssignmentWarnings[key] then
            for _, entry in ipairs(icons) do
                if entry.key == key then
                    frame:ClearAllPoints()
                    frame:SetPoint("CENTER", entry.icon, "CENTER")
                    frame:Show()
                    break
                end
            end
        end
    end
end

function WarlockHudPrepareAssignmentFlash(root, size, height)
    assignmentFlashes = {}
    for _, key in ipairs({ "curse", "bane" }) do
        local frame = CreateFrame("Frame", nil, root)
        frame:SetFrameLevel(root:GetFrameLevel() + 6)
        -- Target DoTs height; read here because Build() is at the upvalue limit.
        height = height or ICON_HEIGHT
        frame:SetSize(size, height)
        local tint = frame:CreateTexture(nil, "OVERLAY")
        tint:SetAllPoints(frame)
        tint:SetColorTexture(0.48, 0.12, 0.82, 0.5)
        local edges = {
            { "BOTTOM", "TOP", 0, 0, size + 8, 3, 0.85 },
            { "TOP", "BOTTOM", 0, 0, size + 8, 3, 0.85 },
            { "RIGHT", "LEFT", 0, 0, 3, height + 8, 0.85 },
            { "LEFT", "RIGHT", 0, 0, 3, height + 8, 0.85 },
            { "BOTTOM", "TOP", 0, 3, size + 14, 3, 0.3 },
            { "TOP", "BOTTOM", 0, -3, size + 14, 3, 0.3 },
            { "RIGHT", "LEFT", -3, 0, 3, height + 14, 0.3 },
            { "LEFT", "RIGHT", 3, 0, 3, height + 14, 0.3 },
        }
        for _, edge in ipairs(edges) do
            local glow = frame:CreateTexture(nil, "OVERLAY")
            glow:SetSize(edge[5], edge[6])
            glow:SetPoint(edge[1], frame, edge[2], edge[3], edge[4])
            glow:SetColorTexture(0.68, 0.28, 1, edge[7])
            glow:SetBlendMode("ADD")
        end
        frame:Hide()
        assignmentFlashes[key] = frame
    end
end
local function BuildShardRow(saved)
    if profile.enabled.soulshards ~= false
        and (FeatureSpellLearned("soulshards")
            or profile.enabled.soulshards == true) then
        local shardSize = profile.shardSize
        local shardAnchor = CreateFrame("Frame", nil, WarlockHudRowVisibility.masks.shards)
        shardState.anchor = shardAnchor
        shardAnchor:SetSize(shardSize, shardSize)
        shardAnchor:SetMovable(true)
        shardAnchor:SetClampedToScreen(true)
        if type(saved.shardX) == "number" and type(saved.shardY) == "number" then
            shardAnchor:SetPoint("CENTER", UIParent, "BOTTOMLEFT",
                saved.shardX * UIParent:GetWidth(), saved.shardY * UIParent:GetHeight())
        elseif PlayerFrame then
            shardAnchor:SetPoint("RIGHT", PlayerFrame, "TOPLEFT", -8, -44)
        else
            shardAnchor:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 100, 210)
        end
        local shardMover = CreateFrame("Button", nil, shardAnchor)
        shardState.mover = shardMover
        shardMover:SetAllPoints(shardAnchor)
        shardMover:SetFrameStrata("DIALOG")
        shardMover:EnableMouse(true)
        shardMover:RegisterForDrag("LeftButton")
        local shardShade = shardMover:CreateTexture(nil, "BACKGROUND")
        shardShade:SetAllPoints(shardMover)
        shardShade:SetColorTexture(0, 0.65, 0.85, 0.25)
        local shardLabel = shardMover:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        shardLabel:SetPoint("BOTTOM", shardMover, "TOP", 0, 5)
        shardLabel:SetText("Soul Shards")
        shardMover:SetScript("OnDragStart", function()
            if not InCombatLockdown() then WarlockHudPlace.Begin(shardAnchor, "CENTER") end
        end)
        shardMover:SetScript("OnDragStop", function()
            WarlockHudPlace.Stop()
            shardAnchor:StopMovingOrSizing()
            local centerX, centerY = shardAnchor:GetCenter()
            if centerX and centerY then
                -- (WarlockHudPlace already put it on the grid while dragging)
                local grid = not WarlockHudPlace and EditModeManagerFrame and EditModeManagerFrame.Grid
                if grid and grid:IsShown() and type(grid.gridSpacing) == "number"
                    and grid.gridSpacing > 0 then
                    local gridX, gridY = grid:GetCenter()
                    if gridX and gridY then
                        local spacing = grid.gridSpacing
                        centerX = gridX + math.floor((centerX - gridX) / spacing + 0.5) * spacing
                        centerY = gridY + math.floor((centerY - gridY) / spacing + 0.5) * spacing
                        shardAnchor:ClearAllPoints()
                        shardAnchor:SetPoint("CENTER", UIParent, "BOTTOMLEFT", centerX, centerY)
                    end
                end
                profile.shardX = centerX / UIParent:GetWidth()
                profile.shardY = centerY / UIParent:GetHeight()
            end
        end)
        shardMover:Hide()
        if WarlockHudPlace then WarlockHudPlace.Register("shards", shardMover, shardAnchor) end
        local shardButton = CreateFrame("Button", nil, shardAnchor)
        shardState.button = shardButton
        shardButton:SetSize(shardSize, shardSize)
        shardButton:SetPoint("CENTER", shardAnchor, "CENTER")
        shardButton:RegisterForClicks("LeftButtonUp")
        local icon = shardButton:CreateTexture(nil, "ARTWORK")
        icon:SetAllPoints(shardButton)
        icon:SetTexture(C_Item and C_Item.GetItemIconByID
            and C_Item.GetItemIconByID(SOUL_SHARD_ID)
            or "Interface\\Icons\\INV_Misc_Gem_Amethyst_02")
        icon:SetTexCoord(ICON_CROP, 1 - ICON_CROP, ICON_CROP, 1 - ICON_CROP)
        shardState.icon = icon
        local shardCountText = shardButton:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        shardState.countText = shardCountText
        shardCountText:SetPoint("BOTTOMRIGHT", shardButton, "BOTTOMRIGHT", -2, 2)
        shardCountText:SetTextColor(1, 1, 1)
        WarlockHudFonts.Apply(shardCountText, profile, "fontIconSize", 12, "hudFontFace")
        shardButton:SetScript("OnClick", shardState.click)
        shardButton:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText("Soul Shards")
            GameTooltip:AddLine("Click: trim (delete) one shard above what you keep, regular bags first.", 1, 1, 1)
            GameTooltip:AddLine("Stops when " ..
                tostring(WarlockHudShards.KeepCount(profile) or "?") .. " shards remain. Works in combat.", 1, 1, 1)
            GameTooltip:AddLine("Also: /grim trimshard in a macro, or a key binding.", 1, 1, 1)
            GameTooltip:Show()
        end)
        shardButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
        MakeBorder(shardAnchor, 0, shardSize)
        shardState.glow = MakeReminderGlow(shardAnchor, 0, nil, shardSize)
        shardState.glow.pulseIcon = icon
        UpdateShardCount()
    end
end

local function BuildProcAnchor(saved, procOrder)
    local procWidth = math.max(1, #procOrder * PROC_ICON_SIZE
        + math.max(0, #procOrder - 1) * ICON_SPACING)
    rowFrames.procAnchor = CreateFrame("Frame", nil, WarlockHudRowVisibility.masks.procs)
    rowFrames.procAnchor:SetSize(procWidth, PROC_ICON_SIZE)
    rowFrames.procAnchor:SetMovable(true)
    rowFrames.procAnchor:SetClampedToScreen(true)
    if type(saved.procX) == "number" and type(saved.procY) == "number" then
        rowFrames.procAnchor:SetPoint("CENTER", UIParent, "BOTTOMLEFT",
            saved.procX * UIParent:GetWidth(), saved.procY * UIParent:GetHeight())
    else
        rowFrames.procAnchor:SetPoint("BOTTOM", rowFrames.hudAnchor, "TOP", 0,
            12 + (WarlockHudBars and WarlockHudBars.TopInset(profile) or 0))
    end
    rowFrames.procMover = CreateFrame("Button", nil, rowFrames.procAnchor)
    rowFrames.procMover:SetAllPoints(rowFrames.procAnchor)
    rowFrames.procMover:SetFrameStrata("DIALOG")
    rowFrames.procMover:EnableMouse(true)
    rowFrames.procMover:RegisterForDrag("LeftButton")
    local procShade = rowFrames.procMover:CreateTexture(nil, "BACKGROUND")
    procShade:SetAllPoints(rowFrames.procMover)
    procShade:SetColorTexture(0, 0.65, 0.85, 0.25)
    local procLabel = rowFrames.procMover:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    procLabel:SetPoint("BOTTOM", rowFrames.procMover, "TOP", 0, 5)
    procLabel:SetText("Grimoire Procs")
    rowFrames.procMover:SetScript("OnDragStart", function()
        if not InCombatLockdown() then WarlockHudPlace.Begin(rowFrames.procAnchor, "CENTER") end
    end)
    rowFrames.procMover:SetScript("OnDragStop", function()
        WarlockHudPlace.Stop()
        rowFrames.procAnchor:StopMovingOrSizing()
        local centerX, centerY = rowFrames.procAnchor:GetCenter()
        if centerX and centerY then
            -- (WarlockHudPlace already put it on the grid while dragging)
            local grid = not WarlockHudPlace and EditModeManagerFrame and EditModeManagerFrame.Grid
            if grid and grid:IsShown() and type(grid.gridSpacing) == "number"
                and grid.gridSpacing > 0 then
                local gridX, gridY = grid:GetCenter()
                if gridX and gridY then
                    local spacing = grid.gridSpacing
                    centerX = gridX + math.floor((centerX - gridX) / spacing + 0.5) * spacing
                    centerY = gridY + math.floor((centerY - gridY) / spacing + 0.5) * spacing
                    rowFrames.procAnchor:ClearAllPoints()
                    rowFrames.procAnchor:SetPoint("CENTER", UIParent, "BOTTOMLEFT", centerX, centerY)
                end
            end
            profile.procX = centerX / UIParent:GetWidth()
            profile.procY = centerY / UIParent:GetHeight()
        end
    end)
    rowFrames.procMover:Hide()
    if WarlockHudPlace then WarlockHudPlace.Register("procs", rowFrames.procMover, rowFrames.procAnchor) end
end

local function BuildBuffAnchor(saved, buffOrder)
    -- The combined bar leaves room for labels between icons.
    local spacing = missingBar.built
        and math.max(ICON_SPACING, math.floor(BUFF_ICON_SIZE / 2)) or ICON_SPACING
    local buffWidth = math.max(1, #buffOrder * BUFF_ICON_SIZE
        + math.max(0, #buffOrder - 1) * spacing)
    rowFrames.buffAnchor = CreateFrame("Frame", nil, WarlockHudRowVisibility.masks.buffs)
    rowFrames.buffAnchor:SetSize(buffWidth, BUFF_ICON_SIZE)
    rowFrames.buffAnchor:SetMovable(true)
    rowFrames.buffAnchor:SetClampedToScreen(true)
    if type(saved.buffX) == "number" and type(saved.buffY) == "number" then
        if not saved.buffLeftAligned then
            saved.buffX = saved.buffX - buffWidth / (2 * UIParent:GetWidth())
            saved.buffLeftAligned = true
        end
        rowFrames.buffAnchor:SetPoint("LEFT", UIParent, "BOTTOMLEFT",
            saved.buffX * UIParent:GetWidth(), saved.buffY * UIParent:GetHeight())
    elseif PlayerFrame then
        local fullWidth = #BUFF_KEYS * BUFF_ICON_SIZE
            + (#BUFF_KEYS - 1) * ICON_SPACING
        rowFrames.buffAnchor:SetPoint("LEFT", PlayerFrame, "TOP",
            -fullWidth / 2, 12 + BUFF_ICON_SIZE / 2)
    else
        rowFrames.buffAnchor:SetPoint("LEFT", UIParent, "BOTTOMLEFT",
            180, 210 + BUFF_ICON_SIZE / 2)
    end
    rowFrames.buffMover = CreateFrame("Button", nil, rowFrames.buffAnchor)
    rowFrames.buffMover:SetAllPoints(rowFrames.buffAnchor)
    rowFrames.buffMover:SetFrameStrata("DIALOG")
    rowFrames.buffMover:EnableMouse(true)
    rowFrames.buffMover:RegisterForDrag("LeftButton")
    local buffShade = rowFrames.buffMover:CreateTexture(nil, "BACKGROUND")
    buffShade:SetAllPoints(rowFrames.buffMover)
    buffShade:SetColorTexture(0, 0.65, 0.85, 0.25)
    local buffLabel = rowFrames.buffMover:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    buffLabel:SetPoint("BOTTOM", rowFrames.buffMover, "TOP", 0, 5)
    buffLabel:SetText(missingBar.built and "Grimoire Missing Buffs"
        or "Grimoire Buffs")
    rowFrames.buffMover:SetScript("OnDragStart", function()
        if not InCombatLockdown() then WarlockHudPlace.Begin(rowFrames.buffAnchor, "LEFT") end
    end)
    rowFrames.buffMover:SetScript("OnDragStop", function()
        WarlockHudPlace.Stop()
        rowFrames.buffAnchor:StopMovingOrSizing()
        local leftX = rowFrames.buffAnchor:GetLeft()
        local _, centerY = rowFrames.buffAnchor:GetCenter()
        if leftX and centerY then
            -- (WarlockHudPlace already put it on the grid while dragging)
            local grid = not WarlockHudPlace and EditModeManagerFrame and EditModeManagerFrame.Grid
            if grid and grid:IsShown() and type(grid.gridSpacing) == "number"
                and grid.gridSpacing > 0 then
                local gridX, gridY = grid:GetCenter()
                if gridX and gridY then
                    local spacing = grid.gridSpacing
                    leftX = gridX + math.floor((leftX - gridX) / spacing + 0.5) * spacing
                    centerY = gridY + math.floor((centerY - gridY) / spacing + 0.5) * spacing
                    rowFrames.buffAnchor:ClearAllPoints()
                    rowFrames.buffAnchor:SetPoint("LEFT", UIParent, "BOTTOMLEFT", leftX, centerY)
                end
            end
            profile.buffX = leftX / UIParent:GetWidth()
            profile.buffY = centerY / UIParent:GetHeight()
            profile.buffLeftAligned = true
        end
    end)
    rowFrames.buffMover:Hide()
    if WarlockHudPlace then WarlockHudPlace.Register("buffs", rowFrames.buffMover, rowFrames.buffAnchor) end
end

local function BuildConsumeAnchor(saved, consumeOrder)
    local consumeWidth = math.max(1, #consumeOrder * consumeState.size
        + math.max(0, #consumeOrder - 1) * ICON_SPACING)
    consumeState.anchor = CreateFrame("Frame", nil, WarlockHudRowVisibility.masks.consumes)
    consumeState.anchor:SetSize(consumeWidth, consumeState.size)
    consumeState.anchor:SetMovable(true)
    consumeState.anchor:SetClampedToScreen(true)
    if type(saved.consumeX) == "number" and type(saved.consumeY) == "number" then
        if not saved.consumeLeftAligned then
            local buffCenterX, buffCenterY = rowFrames.buffAnchor:GetCenter()
            local defaultY = buffCenterY
                and buffCenterY + (BUFF_ICON_SIZE + consumeState.size) / 2 + 18
            if buffCenterX and defaultY and rowFrames.buffAnchor:GetLeft()
                and math.abs(saved.consumeX * UIParent:GetWidth() - buffCenterX) < 1
                and math.abs(saved.consumeY * UIParent:GetHeight() - defaultY) < 1 then
                saved.consumeX = rowFrames.buffAnchor:GetLeft() / UIParent:GetWidth()
            else
                saved.consumeX = saved.consumeX - consumeWidth / (2 * UIParent:GetWidth())
            end
            saved.consumeLeftAligned = true
        end
        consumeState.anchor:SetPoint("LEFT", UIParent, "BOTTOMLEFT",
            saved.consumeX * UIParent:GetWidth(), saved.consumeY * UIParent:GetHeight())
    else
        local buffLeftX = rowFrames.buffAnchor:GetLeft()
        local _, buffCenterY = rowFrames.buffAnchor:GetCenter()
        buffLeftX = buffLeftX or UIParent:GetWidth() / 2
        buffCenterY = buffCenterY or UIParent:GetHeight() / 2
        local consumeY = buffCenterY + (BUFF_ICON_SIZE + consumeState.size) / 2 + 18
        consumeState.anchor:SetPoint("LEFT", UIParent, "BOTTOMLEFT", buffLeftX, consumeY)
        saved.consumeX = buffLeftX / UIParent:GetWidth()
        saved.consumeY = consumeY / UIParent:GetHeight()
        saved.consumeLeftAligned = true
    end
    consumeState.mover = CreateFrame("Button", nil, consumeState.anchor)
    consumeState.mover:SetAllPoints(consumeState.anchor)
    consumeState.mover:SetFrameStrata("DIALOG")
    consumeState.mover:EnableMouse(true)
    consumeState.mover:RegisterForDrag("LeftButton")
    local consumeShade = consumeState.mover:CreateTexture(nil, "BACKGROUND")
    consumeShade:SetAllPoints(consumeState.mover)
    consumeShade:SetColorTexture(0, 0.65, 0.85, 0.25)
    local consumeLabel = consumeState.mover:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    consumeLabel:SetPoint("BOTTOM", consumeState.mover, "TOP", 0, 5)
    consumeLabel:SetText("Grimoire Consumes")
    consumeState.mover:SetScript("OnDragStart", function()
        if not InCombatLockdown() then WarlockHudPlace.Begin(consumeState.anchor, "LEFT") end
    end)
    consumeState.mover:SetScript("OnDragStop", function()
        WarlockHudPlace.Stop()
        consumeState.anchor:StopMovingOrSizing()
        local leftX = consumeState.anchor:GetLeft()
        local _, centerY = consumeState.anchor:GetCenter()
        if leftX and centerY then
            -- (WarlockHudPlace already put it on the grid while dragging)
            local grid = not WarlockHudPlace and EditModeManagerFrame and EditModeManagerFrame.Grid
            if grid and grid:IsShown() and type(grid.gridSpacing) == "number"
                and grid.gridSpacing > 0 then
                local gridX, gridY = grid:GetCenter()
                if gridX and gridY then
                    local spacing = grid.gridSpacing
                    leftX = gridX + math.floor((leftX - gridX) / spacing + 0.5) * spacing
                    centerY = gridY + math.floor((centerY - gridY) / spacing + 0.5) * spacing
                    consumeState.anchor:ClearAllPoints()
                    consumeState.anchor:SetPoint("LEFT", UIParent, "BOTTOMLEFT", leftX, centerY)
                end
            end
            profile.consumeX = leftX / UIParent:GetWidth()
            profile.consumeY = centerY / UIParent:GetHeight()
            profile.consumeLeftAligned = true
        end
    end)
    consumeState.mover:Hide()
    if WarlockHudPlace then WarlockHudPlace.Register("consumes", consumeState.mover, consumeState.anchor) end
    return consumeWidth
end

local function BuildCooldownAnchor(saved, cooldownOrder)
    -- Size the Edit Mode mover to the saved layout, even if no Utility spells
    -- are currently available to render.
    -- Width of the Utility icons actually shown.
    rowFrames.visibleUtilityWidth = #cooldownOrder * COOLDOWN_ICON_SIZE
        + math.max(0, #cooldownOrder - 1) * ICON_SPACING
    cooldownOrder = type(saved.cooldownOrder) == "table"
        and saved.cooldownOrder or cooldownOrder
    local cooldownWidth = math.max(1, #cooldownOrder * COOLDOWN_ICON_SIZE
        + math.max(0, #cooldownOrder - 1) * ICON_SPACING)
    rowFrames.cooldownAnchor = CreateFrame("Frame", nil, WarlockHudRowVisibility.masks.utility)
    rowFrames.cooldownAnchor:SetSize(cooldownWidth, COOLDOWN_ICON_HEIGHT)
    rowFrames.cooldownAnchor:SetMovable(true)
    rowFrames.cooldownAnchor:SetClampedToScreen(true)
    -- One HUD block: the Utility row hangs right under Target DoTs and moves
    -- with it. The saved Utility position is kept for when it is unlinked.
    local linked = type(saved) ~= "table" or saved.hudBlockLinked ~= false
    if linked then
        rowFrames.cooldownAnchor:SetPoint("TOP", rowFrames.hudAnchor, "BOTTOM", 0, -1)
    elseif type(saved) == "table" and type(saved.cooldownX) == "number"
        and type(saved.cooldownY) == "number" then
        rowFrames.cooldownAnchor:SetPoint("CENTER", UIParent, "BOTTOMLEFT",
            saved.cooldownX * UIParent:GetWidth(), saved.cooldownY * UIParent:GetHeight())
    else
        rowFrames.cooldownAnchor:SetPoint("CENTER", rowFrames.hudAnchor, "CENTER", 0, -60)
    end
    rowFrames.cooldownMover = CreateFrame("Button", nil, rowFrames.cooldownAnchor)
    rowFrames.cooldownMover:SetAllPoints(rowFrames.cooldownAnchor)
    rowFrames.cooldownMover:SetFrameStrata("DIALOG")
    rowFrames.cooldownMover:EnableMouse(true)
    rowFrames.cooldownMover:RegisterForDrag("LeftButton")
    local cooldownShade = rowFrames.cooldownMover:CreateTexture(nil, "BACKGROUND")
    cooldownShade:SetAllPoints(rowFrames.cooldownMover)
    cooldownShade:SetColorTexture(0, 0.65, 0.85, 0.25)
    local cooldownLabel = rowFrames.cooldownMover:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    cooldownLabel:SetPoint("BOTTOM", rowFrames.cooldownMover, "TOP", 0, 5)
    cooldownLabel:SetText(linked and "" or "Grimoire Cooldowns")
    rowFrames.cooldownMover:SetScript("OnDragStart", function()
        if linked then
            -- Dragging any part of the block moves the whole block.
            local start = rowFrames.editMover and rowFrames.editMover:GetScript("OnDragStart")
            if start then start(rowFrames.editMover) end
            return
        end
        if not InCombatLockdown() then
            WarlockHudPlace.Begin(rowFrames.cooldownAnchor, "CENTER")
        end
    end)
    rowFrames.cooldownMover:SetScript("OnDragStop", function()
        if linked then
            local stop = rowFrames.editMover and rowFrames.editMover:GetScript("OnDragStop")
            if stop then stop(rowFrames.editMover) end
            return
        end
        WarlockHudPlace.Stop()
        rowFrames.cooldownAnchor:StopMovingOrSizing()
        local centerX, centerY = rowFrames.cooldownAnchor:GetCenter()
        if centerX and centerY then
            -- (WarlockHudPlace already put it on the grid while dragging)
            local grid = not WarlockHudPlace and EditModeManagerFrame and EditModeManagerFrame.Grid
            if grid and grid:IsShown() and type(grid.gridSpacing) == "number"
                and grid.gridSpacing > 0 then
                local gridX, gridY = grid:GetCenter()
                if gridX and gridY then
                    local spacing = grid.gridSpacing
                    centerX = gridX + math.floor((centerX - gridX) / spacing + 0.5) * spacing
                    centerY = gridY + math.floor((centerY - gridY) / spacing + 0.5) * spacing
                    rowFrames.cooldownAnchor:ClearAllPoints()
                    rowFrames.cooldownAnchor:SetPoint("CENTER", UIParent, "BOTTOMLEFT", centerX, centerY)
                end
            end
            profile.cooldownX = centerX / UIParent:GetWidth()
            profile.cooldownY = centerY / UIParent:GetHeight()
        end
    end)
    rowFrames.cooldownMover:Hide()
    if WarlockHudPlace then WarlockHudPlace.Register("cooldowns", rowFrames.cooldownMover, rowFrames.cooldownAnchor) end
    return cooldownWidth
end

local function BuildMainAnchor(saved, mainOrder)
    -- Size the Edit Mode mover to the saved layout, even if no target spells
    -- are currently available to render.
    -- Width of the icons actually shown, for the mana bar.
    -- Outer edge to outer edge, icon borders included, so the bars line up
    -- with the icons they sit on: exactly as wide as the Target DoTs row.
    local barIcons = math.max(1, #mainOrder)
    rowFrames.visibleMainWidth = barIcons * ICON_SIZE
        + (barIcons - 1) * ICON_SPACING + 2 * BORDER_SIZE
    mainOrder = type(saved.mainOrder) == "table" and saved.mainOrder or mainOrder
    local rowWidth = math.max(1, #mainOrder * ICON_SIZE + math.max(0, #mainOrder - 1) * ICON_SPACING)
    rowFrames.hudAnchor = CreateFrame("Frame", nil, WarlockHudRowVisibility.masks.main)
    rowFrames.hudAnchor:SetSize(rowWidth, ICON_HEIGHT)
    rowFrames.hudAnchor:SetMovable(true)
    rowFrames.hudAnchor:SetClampedToScreen(true)
    if type(saved) == "table" and type(saved.x) == "number" and type(saved.y) == "number" then
        rowFrames.hudAnchor:SetPoint("CENTER", UIParent, "BOTTOMLEFT",
            saved.x * UIParent:GetWidth(), saved.y * UIParent:GetHeight())
    else
        rowFrames.hudAnchor:SetPoint("CENTER", UIParent, "CENTER", 0, -120)
    end

    rowFrames.editMover = CreateFrame("Button", nil, rowFrames.hudAnchor)
    rowFrames.editMover:SetAllPoints(rowFrames.hudAnchor)
    rowFrames.editMover:SetFrameStrata("DIALOG")
    rowFrames.editMover:EnableMouse(true)
    rowFrames.editMover:RegisterForDrag("LeftButton")
    local moverShade = rowFrames.editMover:CreateTexture(nil, "BACKGROUND")
    moverShade:SetAllPoints(rowFrames.editMover)
    moverShade:SetColorTexture(0, 0.65, 0.85, 0.25)
    local moverLabel = rowFrames.editMover:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    moverLabel:SetPoint("BOTTOM", rowFrames.editMover, "TOP", 0, 5)
    moverLabel:SetText("Grimoire")
    rowFrames.editMover:SetScript("OnDragStart", function()
        if not InCombatLockdown() then
            WarlockHudPlace.Begin(rowFrames.hudAnchor, "CENTER")
        end
    end)
    rowFrames.editMover:SetScript("OnDragStop", function()
        WarlockHudPlace.Stop()
        rowFrames.hudAnchor:StopMovingOrSizing()
        local centerX, centerY = rowFrames.hudAnchor:GetCenter()
        if centerX and centerY then
            -- (WarlockHudPlace already put it on the grid while dragging)
            local grid = not WarlockHudPlace and EditModeManagerFrame and EditModeManagerFrame.Grid
            if grid and grid:IsShown() and type(grid.gridSpacing) == "number"
                and grid.gridSpacing > 0 then
                local gridX, gridY = grid:GetCenter()
                if gridX and gridY then
                    local spacing = grid.gridSpacing
                    centerX = gridX + math.floor((centerX - gridX) / spacing + 0.5) * spacing
                    centerY = gridY + math.floor((centerY - gridY) / spacing + 0.5) * spacing
                    rowFrames.hudAnchor:ClearAllPoints()
                    rowFrames.hudAnchor:SetPoint("CENTER", UIParent, "BOTTOMLEFT", centerX, centerY)
                end
            end
            profile.x = centerX / UIParent:GetWidth()
            profile.y = centerY / UIParent:GetHeight()
        end
    end)
    rowFrames.editMover:Hide()
    if WarlockHudPlace then WarlockHudPlace.Register("main", rowFrames.editMover, rowFrames.hudAnchor) end
    return rowWidth
end

local function BuildTargetAuraSlots(auraContainer, utilityAuras, mainOrder, utilityOrder, rowWidth)
    auraContainer:SetSize(rowWidth, ICON_HEIGHT)
    auraContainer:SetPoint("CENTER", rowFrames.hudAnchor, "CENTER")
    local countdownFontReady = WarlockHudFonts.ConfigureCountdown(
        "WarlockHudTargetCountdownFont", profile, "fontTimerSize", 14, "hudFontFace")

    local baseCreated = {}
    for _, spell in ipairs(SPELLS) do
        local includeSpellIDs = {}
        local currentSpellID = C_Spell and C_Spell.GetSpellIDForSpellIdentifier
            and C_Spell.GetSpellIDForSpellIdentifier(spell.name)
        local available = Enabled(spell.name)
            and (spell.talentEffect and KnowsDemonicBrand() or KnownSpell(spell))
        for _, spellID in ipairs(spell.ids) do
            includeSpellIDs[spellID] = true
        end
        if currentSpellID and not spell.talentEffect then
            includeSpellIDs[currentSpellID] = true
        end
        local groupKey = spell.group == 2
            and (spell.name == "Banish" and "banish" or "fear")
            or MAIN_KEYS[spell.slot]
        local anchor, x, iconSize, inMain, iconHeight = RowPlacement(groupKey, mainOrder, utilityOrder)
        if x and available
            and next(includeSpellIDs) then
            if not baseCreated[groupKey] then
                local assigned = WarlockHudAssignmentSpell
                    and WarlockHudAssignmentSpell(groupKey)
                local preview = assigned or spell
                local selected = profile.defaultDotIcons
                    and profile.defaultDotIcons[groupKey]
                if selected and not assigned and spell.group ~= 2 then
                    for _, candidate in ipairs(SPELLS) do
                        if candidate.slot == spell.slot
                            and candidate.name == selected then
                            preview = candidate
                            break
                        end
                    end
                end
                local previewID = C_Spell and C_Spell.GetSpellIDForSpellIdentifier
                    and C_Spell.GetSpellIDForSpellIdentifier(preview.name)
                    or preview.ids[1]
                local icon = anchor:CreateTexture(nil, "ARTWORK")
                icon:SetSize(iconSize, iconHeight)
                icon:SetPoint("CENTER", anchor, "CENTER", x, 0)
                icon:SetTexture(CastSpellTexture(preview, previewID)
                    or CastSpellTexture(spell, currentSpellID))
                icon:SetTexCoord(WarlockHudIconCoords(iconSize, iconHeight))
                if spell.group ~= 2 then
                    icon:SetDesaturated(profile.colorActiveDoTs ~= false)
                end
                icons[#icons + 1] = {
                    spell = spell, key = groupKey,
                    rangeSpell = spell.talentEffect and { name = "Searing Pain" }
                        or preview,
                    icon = icon, border = MakeBorder(anchor, x, iconSize, iconHeight),
                }
                baseCreated[groupKey] = true
            end

            (inMain and auraContainer or utilityAuras):AddAuraSlot(
                spell.name, "HARMFUL|PLAYER", {
                candidateFilters = {
                    includeSpellIDs = includeSpellIDs,
                },
                initializeFrame = function(button)
                    button:SetSize(iconSize, iconHeight)
                    button:ClearAllPoints()
                    button:SetPoint("CENTER", anchor, "CENTER", x, 0)
                    if spell.name == "Immolate" and groupBuffIcons.conflagrate then
                        local entry = groupBuffIcons.conflagrate
                        entry.immolateButtons[#entry.immolateButtons + 1] = button
                    end

                    local auraIcon = button:CreateTexture(nil, "ARTWORK")
                    auraIcon:SetAllPoints(button)
                    auraIcon:SetTexCoord(WarlockHudIconCoords(iconSize, iconHeight))
                    if spell.group ~= 2 then
                        auraIcon:SetDesaturated(profile.colorActiveDoTs == false)
                    end
                    button:SetIcon(auraIcon)
                    if spell.group ~= 2 then
                        -- Forever can supply a question-mark aura texture for a
                        -- custom effect. This slot represents one cast spell,
                        -- so its known cast texture can cover that placeholder
                        -- while Blizzard still owns visibility and duration.
                        local castTexture = CastSpellTexture(spell, currentSpellID)
                        if castTexture then
                            local castIcon = button:CreateTexture(nil, "OVERLAY")
                            castIcon:SetAllPoints(button)
                            castIcon:SetTexture(castTexture)
                            castIcon:SetTexCoord(WarlockHudIconCoords(iconSize, iconHeight))
                            castIcon:SetDesaturated(profile.colorActiveDoTs == false)
                        end
                    end

                    local cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
                    cooldown:SetAllPoints(button)
                    cooldown:SetDrawBling(false)
                    cooldown:SetDrawEdge(false)
                    if spell.group == 2 then
                        cooldown:SetHideCountdownNumbers(true)
                    else
                        cooldown:SetCountdownMillisecondsThreshold(
                            profile.dotTimerMilliseconds and 10 or 0)
                        cooldown:SetReverse(true)
                        if countdownFontReady and cooldown.SetCountdownFont then
                            cooldown:SetCountdownFont("WarlockHudTargetCountdownFont")
                        end
                    end
                    button:SetDurationCooldown(cooldown)
                    if spell.group ~= 2 and WarlockHudExpiryGlow then
                        WarlockHudExpiryGlow.Attach(button, spell.name)
                    end
                    if spell.talentEffect and button.SetApplicationCount then
                        -- Blizzard writes application counts directly to this
                        -- FontString, including while aura data is secret.
                        local count = button:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
                        count:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -2, 2)
                        WarlockHudFonts.Apply(count, profile, "fontIconSize", 14, "hudFontFace")
                        button:SetApplicationCount(count, {})
                    end
                end,
            })
            -- Advanced timing cues (refresh flash, EARLY tag) sit on the
            -- row's own anchor, never on the native aura button.
            if spell.group ~= 2 and WarlockHudTiming and WarlockHudTiming.AttachSlot then
                pcall(WarlockHudTiming.AttachSlot, groupKey, spell.name, anchor, x, iconSize, iconHeight)
            end
        end
    end
    -- Raid Tools: missing-curse warning and another Warlock's curse.
    if WarlockHudRaidTools and WarlockHudRaidTools.AddCurseSlots then
        local anchor, x, iconSize, inMain, iconHeight = RowPlacement("curse", mainOrder, utilityOrder)
        local ok, err = pcall(WarlockHudRaidTools.AddCurseSlots,
            inMain and auraContainer or utilityAuras, anchor, x, iconSize, iconHeight)
        if not ok then Report("Raid Tools curse slot failed: " .. tostring(err)) end
    end
    -- Bane pick: Doom or Agony badge on the Bane icon.
    if WarlockHudBanePick and WarlockHudBanePick.Attach then
        local anchor, x, iconSize, _, iconHeight = RowPlacement("bane", mainOrder, utilityOrder)
        local ok, err = pcall(WarlockHudBanePick.Attach, anchor, x, iconSize, iconHeight)
        if not ok then Report("Bane pick failed: " .. tostring(err)) end
    end
end

local function Build()
    if container then
        return
    end

    InitializeProfiles()
    if not IsAddonEnabled() then return end

    -- Build once at a safe time. The completed container can update in combat.
    if InCombatLockdown() or
        (C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret()) then
        return
    end
    LearnConsumables()

    if not C_AddOns or not C_AddOns.LoadAddOn then
        Report("C_AddOns.LoadAddOn is unavailable.")
        return
    end

    if not C_AddOns.IsAddOnLoaded("Blizzard_AuraContainer") then
        local loaded, reason = C_AddOns.LoadAddOn("Blizzard_AuraContainer")
        if not loaded then
            Report("Could not load Blizzard_AuraContainer: " .. tostring(reason))
            return
        end
    end

    hudRoot = CreateFrame("Frame", nil, UIParent)
    hudRoot:SetAllPoints(UIParent)
    hudRoot:SetFrameStrata(PlayerFrame and PlayerFrame:GetFrameStrata() or "LOW")
    hudRoot:SetFrameLevel(PlayerFrame and PlayerFrame:GetFrameLevel() or 1)
    for _, key in ipairs({ "main", "utility", "consumes", "buffs", "procs", "shards" }) do
        local mask = CreateFrame("Frame", nil, hudRoot)
        mask:SetAllPoints(UIParent)
        WarlockHudRowVisibility.masks[key] = mask
    end
    WarlockHudPrepareAssignmentFlash(WarlockHudRowVisibility.masks.main, ICON_SIZE)

    local auraContainer = CreateFrame("AuraContainer", nil,
        WarlockHudRowVisibility.masks.main, "CustomAuraContainerTemplate")
    if not auraContainer or type(auraContainer.AddAuraSlot) ~= "function" then
        Report("CustomAuraContainerTemplate is unavailable on this client.")
        return
    end
    local playerAuras = CreateFrame("AuraContainer", nil,
        WarlockHudRowVisibility.masks.buffs, "CustomAuraContainerTemplate")
    if not playerAuras or type(playerAuras.AddAuraSlot) ~= "function" then
        Report("Could not create the player buff container.")
        return
    end
    local consumeAuras = CreateFrame("AuraContainer", nil,
        WarlockHudRowVisibility.masks.consumes, "CustomAuraContainerTemplate")
    if not consumeAuras or type(consumeAuras.AddAuraSlot) ~= "function" then
        Report("Could not create the consumables aura container.")
        return
    end
    local petAuras = CreateFrame("AuraContainer", nil,
        WarlockHudRowVisibility.masks.buffs, "CustomAuraContainerTemplate")
    if not petAuras or type(petAuras.AddAuraSlot) ~= "function" then
        Report("Could not create the pet buff container.")
        return
    end
    local utilityAuras = CreateFrame("AuraContainer", nil,
        WarlockHudRowVisibility.masks.utility, "CustomAuraContainerTemplate")
    local procAuras = CreateFrame("AuraContainer", nil,
        WarlockHudRowVisibility.masks.procs, "CustomAuraContainerTemplate")
    if not utilityAuras or not procAuras then
        Report("Could not create the utility or proc aura container.")
        return
    end
    -- Native aura buttons cover their reminder glow within the HUD stratum.
    auraContainer:SetFrameLevel(hudRoot:GetFrameLevel() + 2)
    utilityAuras:SetFrameLevel(hudRoot:GetFrameLevel() + 2)
    playerAuras:SetFrameStrata(hudRoot:GetFrameStrata())
    playerAuras:SetFrameLevel(hudRoot:GetFrameLevel() + 2)
    consumeAuras:SetFrameStrata(hudRoot:GetFrameStrata())
    consumeAuras:SetFrameLevel(hudRoot:GetFrameLevel() + 2)
    petAuras:SetFrameStrata(hudRoot:GetFrameStrata())
    petAuras:SetFrameLevel(hudRoot:GetFrameLevel() + 2)
    procAuras:SetFrameStrata(hudRoot:GetFrameStrata())
    procAuras:SetFrameLevel(hudRoot:GetFrameLevel() + 2)
    WarlockHudRowVisibility.containers.utility = utilityAuras
    WarlockHudRowVisibility.containers.procs = procAuras
    WarlockHudRowVisibility.containers.pet = petAuras
    WarlockHudRowVisibility.containers.consumes = consumeAuras
    LearnWellFed()
    LearnBuffs()
    groupBuffIcons.demonLayoutVisible = WarlockHudRowVisibility.DemonLayoutNeeded()

    missingBar.built = profile.combinedMissingBar ~= false
    local mainOrder = missingBar.WithoutDemon(VisibleOrder(profile.mainOrder))
    local cooldownOrder = missingBar.WithoutDemon(VisibleOrder(profile.cooldownOrder))
    local buffOrder = VisibleOrder(profile.buffOrder)
    local consumeOrder = VisibleOrder(profile.consumeOrder)
    local procOrder = VisibleOrder(profile.procOrder)
    missingBar.buffs, missingBar.consumes = {}, {}
    local barOrder = buffOrder
    if missingBar.built then
        -- The combined bar tracks only buffs you cast on yourself: Demon
        -- Armor / Skin and Soul Link. Group buffs from other classes, and
        -- active-only buffs (sacrifices, Unending Breath), stay in the
        -- separate Buffs row.
        local selfCast = { armor = true, soullink = true }
        local remindable = {}
        for _, key in ipairs(buffOrder) do
            if selfCast[key] then
                remindable[#remindable + 1] = key
            end
        end
        -- Missing demon: no demon out and no Demonic Sacrifice buff.
        if KnownSpellID(688) == true and profile.enabled.demon ~= false then
            remindable[#remindable + 1] = "demon"
        end
        for _, stoneKey in ipairs({ "healthstone", "soulstone" }) do
            if missingBar.StoneShown(stoneKey) then
                remindable[#remindable + 1] = stoneKey
            end
        end
        buffOrder = remindable
        consumeState.size = BUFF_ICON_SIZE
        local shownKeys = {}
        for _, key in ipairs(buffOrder) do
            shownKeys[key] = true
            missingBar.buffs[#missingBar.buffs + 1] = key
        end
        for _, key in ipairs(consumeOrder) do
            shownKeys[key] = true
            missingBar.consumes[#missingBar.consumes + 1] = key
        end
        -- One saved order for the whole bar, mixing buffs and consumes.
        barOrder = {}
        for _, key in ipairs(profile.missingBarOrder or {}) do
            if shownKeys[key] then
                barOrder[#barOrder + 1] = key
                shownKeys[key] = nil
            end
        end
        for _, key in ipairs(missingBar.buffs) do
            if shownKeys[key] then barOrder[#barOrder + 1] = key end
        end
        for _, key in ipairs(missingBar.consumes) do
            if shownKeys[key] then barOrder[#barOrder + 1] = key end
        end
    end
    missingBar.order = barOrder
    local saved = profile
    local rowWidth = BuildMainAnchor(saved, mainOrder)

    local cooldownWidth = BuildCooldownAnchor(saved, cooldownOrder)

    BuildBuffAnchor(saved, barOrder)

    local consumeWidth = BuildConsumeAnchor(saved, consumeOrder)

    BuildProcAnchor(saved, procOrder)

    for _, stone in ipairs(STONES) do
        local anchor, x, iconSize, _, iconHeight = RowPlacement(
            stone.name == "Healthstone" and "healthstone" or "soulstone",
            mainOrder, cooldownOrder)
        if x then
        local icon = anchor:CreateTexture(nil, "ARTWORK")
        icon:SetSize(iconSize, iconHeight)
        icon:SetPoint("CENTER", anchor, "CENTER", x, 0)
        icon:SetTexture(C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(stone.defaultID))
        icon:SetTexCoord(WarlockHudIconCoords(iconSize, iconHeight))
        if stone.name == "Soulstone" then
            soulstoneLabel = anchor:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            soulstoneLabel:SetPoint("TOP", anchor, "BOTTOM", 0, -5)
            soulstoneLabel:SetWidth(220)
            soulstoneLabel:SetJustifyH("CENTER")
            WarlockHudFonts.Apply(soulstoneLabel, profile, "fontIconSize", 10, "hudFontFace")
        end
        local cooldown = CreateFrame("Cooldown", nil, anchor, "CooldownFrameTemplate")
        cooldown:SetAllPoints(icon)
        cooldown:SetDrawBling(false)
        cooldown:SetDrawEdge(false)
        ConfigureCooldownNumbers(cooldown)
        local border = MakeBorder(anchor, x, iconSize, iconHeight)
        local glow
        if stone.name == "Soulstone" then
            glow = MakeReminderGlow(anchor, x, border, iconSize, true, iconHeight)
            glow.pulseIcon = icon
        end
        itemIcons[#itemIcons + 1] = {
            stone = stone, icon = icon, border = border, cooldown = cooldown,
            glow = glow,
            readyGlow = stone.name ~= "Soulstone"
                and MakeReadyGlow(anchor, icon, iconSize, iconHeight) or nil,
        }
        end
    end

    local _, _, raceID = UnitRace("player")
    for index, racial in ipairs(RACIALS[raceID] or {}) do
        local anchor, x, iconSize, _, iconHeight = RowPlacement("racial" .. index, mainOrder, cooldownOrder)
        if x then
        local icon = anchor:CreateTexture(nil, "ARTWORK")
        icon:SetSize(iconSize, iconHeight)
        icon:SetPoint("CENTER", anchor, "CENTER", x, 0)
        icon:SetTexture(C_Spell.GetSpellTexture(racial[2]))
        icon:SetTexCoord(WarlockHudIconCoords(iconSize, iconHeight))
        local cooldown = CreateFrame("Cooldown", nil, anchor, "CooldownFrameTemplate")
        cooldown:SetAllPoints(icon)
        cooldown:SetDrawBling(false)
        cooldown:SetDrawEdge(false)
        ConfigureCooldownNumbers(cooldown)
        spellCooldownIcons[#spellCooldownIcons + 1] = {
            spellID = racial[2], icon = icon, cooldown = cooldown,
            border = MakeBorder(anchor, x, iconSize, iconHeight),
            readyGlow = MakeReadyGlow(anchor, icon, iconSize, iconHeight),
        }
        end
    end

    local conflagrateID = WarlockHudRowVisibility.ConflagrateSpellID()
    local conflagrateAnchor, conflagrateX, conflagrateSize, _, conflagrateHeight = RowPlacement(
        "conflagrate", mainOrder, cooldownOrder)
    if conflagrateID and conflagrateX then
        local icon = conflagrateAnchor:CreateTexture(nil, "ARTWORK")
        icon:SetSize(conflagrateSize, conflagrateHeight)
        icon:SetPoint("CENTER", conflagrateAnchor, "CENTER", conflagrateX, 0)
        icon:SetTexture(C_Spell.GetSpellTexture(conflagrateID))
        icon:SetTexCoord(WarlockHudIconCoords(conflagrateSize, conflagrateHeight))
        local cooldown = CreateFrame("Cooldown", nil, conflagrateAnchor, "CooldownFrameTemplate")
        cooldown:SetAllPoints(icon)
        cooldown:SetDrawBling(false)
        cooldown:SetDrawEdge(false)
        ConfigureCooldownNumbers(cooldown)
        spellCooldownIcons[#spellCooldownIcons + 1] = {
            spellID = conflagrateID, icon = icon, cooldown = cooldown,
            border = MakeBorder(conflagrateAnchor, conflagrateX, conflagrateSize, conflagrateHeight),
            readyGlow = MakeReadyGlow(conflagrateAnchor, icon, conflagrateSize, conflagrateHeight),
        }
        local glow = MakeReminderGlow(conflagrateAnchor, conflagrateX, nil,
            conflagrateSize, nil, conflagrateHeight)
        glow.pulseIcon = icon
        groupBuffIcons.conflagrate = {
            icon = icon, glow = glow, immolateButtons = {},
        }
        icon:SetDesaturated(true)
    end

    for _, spell in ipairs(WarlockHudPlayerEffects.WarlockCooldowns) do
        local spellID = WarlockCooldownSpellID(spell)
        local anchor, x, iconSize, _, iconHeight = RowPlacement(
            spell.key, mainOrder, cooldownOrder)
        if spellID and x then
            local icon = anchor:CreateTexture(nil, "ARTWORK")
            icon:SetSize(iconSize, iconHeight)
            icon:SetPoint("CENTER", anchor, "CENTER", x, 0)
            icon:SetTexture(C_Spell.GetSpellTexture(spellID))
            icon:SetTexCoord(WarlockHudIconCoords(iconSize, iconHeight))
            local cooldown = CreateFrame("Cooldown", nil, anchor,
                "CooldownFrameTemplate")
            cooldown:SetAllPoints(icon)
            cooldown:SetDrawBling(false)
            cooldown:SetDrawEdge(false)
            ConfigureCooldownNumbers(cooldown)
            spellCooldownIcons[#spellCooldownIcons + 1] = {
                spellID = spellID, icon = icon, cooldown = cooldown,
                border = MakeBorder(anchor, x, iconSize, iconHeight),
                readyGlow = MakeReadyGlow(anchor, icon, iconSize, iconHeight),
            }
        end
    end

    for _, petSpell in ipairs(WarlockHudPlayerEffects.PetCooldowns) do
        local spellID = PetSpellID(petSpell.name)
        local anchor, x, iconSize, _, iconHeight = RowPlacement(
            petSpell.key, mainOrder, cooldownOrder)
        if spellID and x then
            local icon = anchor:CreateTexture(nil, "ARTWORK")
            icon:SetSize(iconSize, iconHeight)
            icon:SetPoint("CENTER", anchor, "CENTER", x, 0)
            icon:SetTexture(C_Spell.GetSpellTexture(spellID))
            icon:SetTexCoord(WarlockHudIconCoords(iconSize, iconHeight))
            local cooldown = CreateFrame("Cooldown", nil, anchor,
                "CooldownFrameTemplate")
            cooldown:SetAllPoints(icon)
            cooldown:SetDrawBling(false)
            cooldown:SetDrawEdge(false)
            ConfigureCooldownNumbers(cooldown)
            spellCooldownIcons[#spellCooldownIcons + 1] = {
                spellID = spellID, icon = icon, cooldown = cooldown,
                border = MakeBorder(anchor, x, iconSize, iconHeight),
                readyGlow = MakeReadyGlow(anchor, icon, iconSize, iconHeight),
            }
        end
    end

    local demonAnchor, demonX, demonSize, _, demonHeight = RowPlacement("demon", mainOrder, cooldownOrder)
    if demonX then
        local icon = demonAnchor:CreateTexture(nil, "ARTWORK")
        icon:SetSize(demonSize, demonHeight)
        icon:SetPoint("CENTER", demonAnchor, "CENTER", demonX, 0)
        icon:SetTexture(C_Spell.GetSpellTexture(5500))
        icon:SetTexCoord(WarlockHudIconCoords(demonSize, demonHeight))
        local border = MakeBorder(demonAnchor, demonX, demonSize, demonHeight)
        local glow = MakeReminderGlow(demonAnchor, demonX, border,
            demonSize, true, demonHeight)
        glow.pulseIcon = icon
        groupBuffIcons.demonReminder = { icon = icon, border = border, glow = glow }
        icon:Hide()
        border:Hide()
    end

    -- The utility bar's Shards button replaces the standalone shard icon.
    if not missingBar.UtilityHasShards() then BuildShardRow(saved) end

    BuildTargetAuraSlots(auraContainer, utilityAuras, mainOrder, cooldownOrder, rowWidth)

    for _, key in ipairs(buffOrder) do
        local holder = CreateFrame("Frame", nil, rowFrames.buffAnchor)
        holder:SetSize(BUFF_ICON_SIZE, BUFF_ICON_SIZE)
        holder:SetPoint("CENTER", rowFrames.buffAnchor, "CENTER",
            Position(buffOrder, key, BUFF_ICON_SIZE), 0)
        groupBuffIcons.holders = groupBuffIcons.holders or {}
        groupBuffIcons.holders[key] = holder
    end
    if groupBuffIcons.holders and groupBuffIcons.holders.demon then
        missingBar.BuildDemonIcon(groupBuffIcons.holders.demon)
    end
    for _, stoneKey in ipairs({ "healthstone", "soulstone" }) do
        if groupBuffIcons.holders and groupBuffIcons.holders[stoneKey] then
            missingBar.BuildStoneIcon(groupBuffIcons.holders[stoneKey], stoneKey)
        end
    end
    local armorX = Position(buffOrder, "armor", BUFF_ICON_SIZE)
    if armorX then
    local armorHolder = groupBuffIcons.holders.armor
    local armorIcon = armorHolder:CreateTexture(nil, "ARTWORK")
    armorIcon:SetSize(BUFF_ICON_SIZE, BUFF_ICON_SIZE)
    armorIcon:SetPoint("CENTER", armorHolder, "CENTER")
    armorIcon:SetTexture(C_Spell.GetSpellTexture(
        C_Spell.GetSpellIDForSpellIdentifier("Demon Armor")
        or C_Spell.GetSpellIDForSpellIdentifier("Demon Skin") or 706))
    armorIcon:SetTexCoord(ICON_CROP, 1 - ICON_CROP, ICON_CROP, 1 - ICON_CROP)
    armorIcon:SetDesaturated(missingBar.ReminderDesaturated(profile.colorActiveBuffs))
    local armorBorder = MakeBorder(armorHolder, 0, BUFF_ICON_SIZE)
    armorGlow = missingBar.MakeBarGlow(armorHolder, 0, armorBorder, BUFF_ICON_SIZE)
    armorGlow.pulseIcon = armorIcon

    local armorIDs = {}
    for _, spellID in ipairs(ARMOR_IDS) do
        armorIDs[spellID] = true
    end
    for _, spellName in ipairs({ "Demon Armor", "Demon Skin" }) do
        local currentArmorID = C_Spell.GetSpellIDForSpellIdentifier(spellName)
        if currentArmorID then
            armorIDs[currentArmorID] = true
            local known = false
            for _, spellID in ipairs(ARMOR_IDS) do
                if spellID == currentArmorID then known = true break end
            end
            if not known then ARMOR_IDS[#ARMOR_IDS + 1] = currentArmorID end
        end
    end
    if not missingBar.built then
    playerAuras:AddAuraSlot("Demon Armor / Demon Skin", "HELPFUL|PLAYER", {
        candidateFilters = { includeSpellIDs = armorIDs },
        initializeFrame = function(button)
            button:SetSize(BUFF_ICON_SIZE, BUFF_ICON_SIZE)
            button:ClearAllPoints()
            button:SetPoint("CENTER", armorHolder, "CENTER")
            local auraIcon = button:CreateTexture(nil, "ARTWORK")
            auraIcon:SetAllPoints(button)
            auraIcon:SetDesaturated(profile.colorActiveBuffs == false)
            auraIcon:SetTexCoord(ICON_CROP, 1 - ICON_CROP, ICON_CROP, 1 - ICON_CROP)
            button:SetIcon(auraIcon)
            local cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
            cooldown:SetAllPoints(button)
            cooldown:SetDrawBling(false)
            cooldown:SetDrawEdge(false)
            cooldown:SetHideCountdownNumbers(true)
            cooldown:SetReverse(true)
            button:SetDurationCooldown(cooldown)
        end,
    })
    end
    end

    local consumeHolders = {}
    consumeState.holders = consumeHolders
    for index, key in ipairs(consumeOrder) do
        local holder = CreateFrame("Frame", nil, missingBar.built
            and rowFrames.buffAnchor or consumeState.anchor)
        holder:SetSize(consumeState.size, consumeState.size)
        holder:SetPoint("CENTER", consumeState.anchor, "LEFT",
            (index - 1) * (consumeState.size + ICON_SPACING)
                + consumeState.size / 2, 0)
        consumeHolders[key] = holder
    end
    local foodX = Position(consumeOrder, "wellfed", consumeState.size)
    if foodX then
        local foodHolder = consumeHolders.wellfed
        local foodIcon = foodHolder:CreateTexture(nil, "ARTWORK")
        foodIcon:SetSize(consumeState.size, consumeState.size)
        foodIcon:SetPoint("CENTER", foodHolder, "CENTER")
        foodIcon:SetTexture(C_Spell.GetSpellTexture(19705) or "Interface\\Icons\\INV_Misc_Food_15")
        foodIcon:SetTexCoord(ICON_CROP, 1 - ICON_CROP, ICON_CROP, 1 - ICON_CROP)
        foodIcon:SetDesaturated(missingBar.ReminderDesaturated(profile.colorActiveConsumes))
        local foodBorder = MakeBorder(foodHolder, 0, consumeState.size)
        wellFedGlow = missingBar.MakeBarGlow(foodHolder, 0, foodBorder, consumeState.size)
        wellFedGlow.pulseIcon = foodIcon
        if not missingBar.built then
        wellFedSlotCreated = true
        consumeAuras:AddAuraSlot("Well Fed", "HELPFUL", {
            candidateFilters = { includeSpellIDs = wellFedIDs },
            initializeFrame = function(button)
                button:SetSize(consumeState.size, consumeState.size)
                button:ClearAllPoints()
                button:SetPoint("CENTER", foodHolder, "CENTER")
                local auraIcon = button:CreateTexture(nil, "ARTWORK")
                auraIcon:SetAllPoints(button)
                auraIcon:SetDesaturated(profile.colorActiveConsumes == false)
                auraIcon:SetTexCoord(ICON_CROP, 1 - ICON_CROP, ICON_CROP, 1 - ICON_CROP)
                button:SetIcon(auraIcon)
                local cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
                cooldown:SetAllPoints(button)
                cooldown:SetDrawBling(false)
                cooldown:SetDrawEdge(false)
                cooldown:SetHideCountdownNumbers(true)
                cooldown:SetReverse(true)
                button:SetDurationCooldown(cooldown)
            end,
        })
        end
    end

    consumeState.glows = {}
    consumeState.slots = {}
    for _, effect in ipairs(consumeState.effects) do
        local holder = consumeHolders[effect.key]
        if holder then
            local icon = holder:CreateTexture(nil, "ARTWORK")
            icon:SetAllPoints(holder)
            icon:SetTexture(C_Item and C_Item.GetItemIconByID
                and C_Item.GetItemIconByID(effect.itemID)
                or C_Spell.GetSpellTexture(next(effect.ids)))
            icon:SetTexCoord(ICON_CROP, 1 - ICON_CROP, ICON_CROP, 1 - ICON_CROP)
            icon:SetDesaturated(missingBar.ReminderDesaturated(profile.colorActiveConsumes))
            local border = MakeBorder(holder, 0, consumeState.size)
            local glow = missingBar.MakeBarGlow(holder, 0, border, consumeState.size, true)
            glow.pulseIcon = icon
            consumeState.glows[effect.key] = glow
            if not missingBar.built then
            consumeState.slots[effect.key] = true
            consumeAuras:AddAuraSlot(effect.label, "HELPFUL|PLAYER", {
                candidateFilters = { includeSpellIDs = effect.ids },
                initializeFrame = function(button)
                    button:SetSize(consumeState.size, consumeState.size)
                    button:ClearAllPoints()
                    button:SetPoint("CENTER", holder, "CENTER")
                    local auraIcon = button:CreateTexture(nil, "ARTWORK")
                    auraIcon:SetAllPoints(button)
                    auraIcon:SetDesaturated(profile.colorActiveConsumes == false)
                    auraIcon:SetTexCoord(ICON_CROP, 1 - ICON_CROP,
                        ICON_CROP, 1 - ICON_CROP)
                    button:SetIcon(auraIcon)
                    local cooldown = CreateFrame("Cooldown", nil, button,
                        "CooldownFrameTemplate")
                    cooldown:SetAllPoints(button)
                    cooldown:SetDrawBling(false)
                    cooldown:SetDrawEdge(false)
                    cooldown:SetHideCountdownNumbers(true)
                    cooldown:SetReverse(true)
                    button:SetDurationCooldown(cooldown)
                end,
            })
            end
        end
    end
    local oilHolder = consumeHolders.wizardoil
    consumeState.oilIcon, consumeState.oilTexture = nil, nil
    consumeState.firestoneTexture, consumeState.spellstoneTexture = nil, nil
    consumeState.coating = nil
    consumeState.coatingCooldown, consumeState.coatingExpiresAt = nil, nil
    if oilHolder then
        oilHolder:EnableMouse(true)
        oilHolder:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            local coatingNames = { firestone = "Firestone", spellstone = "Spellstone" }
            GameTooltip:SetText(coatingNames[consumeState.coating] or "Weapon Stone")
            GameTooltip:AddLine("Tracks a Firestone or Spellstone on your weapon. Wizard Oil has its own icon.",
                1, 1, 1, true)
            if consumeState.coating == "firestone" then
                if consumeState.coatingExpiresAt then
                    local seconds = math.max(0, math.floor(
                        consumeState.coatingExpiresAt - GetTime()))
                    local hours = math.floor(seconds / 3600)
                    local minutes = math.floor((seconds % 3600) / 60)
                    local label = hours > 0 and (hours .. "h " .. minutes .. "m")
                        or (minutes .. "m " .. (seconds % 60) .. "s")
                    GameTooltip:AddLine("Remaining: about " .. label,
                        1, 1, 1, true)
                else
                    GameTooltip:AddLine("Remaining time unavailable.",
                        1, 1, 1, true)
                end
            else
                GameTooltip:AddLine("No HUD timer is shown for this weapon buff.",
                    1, 1, 1, true)
            end
            GameTooltip:Show()
        end)
        oilHolder:SetScript("OnLeave", function() GameTooltip:Hide() end)
        local oilIcon = oilHolder:CreateTexture(nil, "ARTWORK")
        oilIcon:SetAllPoints(oilHolder)
        oilIcon:SetTexture(C_Item and C_Item.GetItemIconByID
            and C_Item.GetItemIconByID(5522)
            or "Interface\\Icons\\INV_Misc_Gem_Sapphire_01")
        consumeState.oilIcon = oilIcon
        consumeState.oilTexture = oilIcon:GetTexture()
        consumeState.firestoneTexture = 134085
        consumeState.spellstoneTexture = C_Item and C_Item.GetItemIconByID
            and C_Item.GetItemIconByID(5522) or 136121
        local specStone = missingBar.PreferredStoneTexture()
        if specStone then oilIcon:SetTexture(specStone) end
        oilIcon:SetTexCoord(ICON_CROP, 1 - ICON_CROP, ICON_CROP, 1 - ICON_CROP)
        oilIcon:SetDesaturated(missingBar.ReminderDesaturated(profile.colorActiveConsumes))
        local coatingCooldown = CreateFrame("Cooldown", nil, oilHolder,
            "CooldownFrameTemplate")
        coatingCooldown:SetAllPoints(oilHolder)
        coatingCooldown:SetDrawSwipe(true)
        coatingCooldown:SetDrawBling(false)
        coatingCooldown:SetDrawEdge(false)
        coatingCooldown:SetHideCountdownNumbers(true)
        coatingCooldown:SetReverse(true)
        coatingCooldown:Hide()
        consumeState.coatingCooldown = coatingCooldown
        local oilBorder = MakeBorder(oilHolder, 0, consumeState.size)
        local oilGlow = missingBar.MakeBarGlow(oilHolder, 0, oilBorder,
            consumeState.size, true)
        oilGlow.pulseIcon = oilIcon
        consumeState.glows.wizardoil = oilGlow
    end
    if consumeHolders.weaponoil then missingBar.BuildWeaponOil(consumeHolders.weaponoil) end

    for _, buff in ipairs(BUFFS) do
        local x = Position(buffOrder, buff.key, BUFF_ICON_SIZE)
        if x then
            local holder = groupBuffIcons.holders[buff.key]
            for _, name in ipairs(buff.names) do
                local spellID = C_Spell.GetSpellIDForSpellIdentifier(name)
                if spellID then buffIDs[buff.key][spellID] = true end
            end
            local icon, border, glow
            if not buff.activeOnly then
                icon = holder:CreateTexture(nil, "ARTWORK")
                icon:SetSize(BUFF_ICON_SIZE, BUFF_ICON_SIZE)
                icon:SetPoint("CENTER", holder, "CENTER")
                icon:SetTexture(C_Spell.GetSpellTexture(buff.ids[1])
                    or (buff.key == "salv" and C_Spell.GetSpellTexture(buff.ids[2]))
                    or buff.iconTexture
                    or "Interface\\Icons\\INV_Misc_QuestionMark")
                icon:SetTexCoord(ICON_CROP, 1 - ICON_CROP, ICON_CROP, 1 - ICON_CROP)
                icon:SetDesaturated(missingBar.ReminderDesaturated(profile.colorActiveBuffs))
                border = MakeBorder(holder, 0, BUFF_ICON_SIZE)
                glow = missingBar.MakeBarGlow(holder, 0, border, BUFF_ICON_SIZE, true)
                glow.pulseIcon = icon
            elseif buff.key == "soullink" then
                icon = holder:CreateTexture(nil, "ARTWORK")
                icon:SetAllPoints(holder)
                icon:SetTexture(C_Spell.GetSpellTexture(19028)
                    or "Interface\\Icons\\Spell_Shadow_GatherShadows")
                icon:SetTexCoord(ICON_CROP, 1 - ICON_CROP, ICON_CROP, 1 - ICON_CROP)
                icon:SetDesaturated(missingBar.ReminderDesaturated(profile.colorActiveBuffs))
                border = MakeBorder(holder, 0, BUFF_ICON_SIZE)
                glow = missingBar.MakeBarGlow(holder, 0, border, BUFF_ICON_SIZE, true)
                glow.pulseIcon = icon
                groupBuffIcons.soulLinkReminder = { holder = holder, icon = icon,
                    border = border, glow = glow }
                icon:Hide()
                border:Hide()
            end
            groupBuffIcons[#groupBuffIcons + 1] = {
                buff = buff, icon = icon, border = border, glow = glow,
            }
            if not missingBar.built then
            buffSlotCreated[buff.key] = true
            ;(buff.key == "soullink" and petAuras or playerAuras):AddAuraSlot(buff.key, "HELPFUL", {
                candidateFilters = { includeSpellIDs = buffIDs[buff.key] },
                initializeFrame = function(button)
                    button:SetSize(BUFF_ICON_SIZE, BUFF_ICON_SIZE)
                    button:ClearAllPoints()
                    button:SetPoint("CENTER", holder, "CENTER")
                    local auraIcon = button:CreateTexture(nil, "ARTWORK")
                    auraIcon:SetAllPoints(button)
                    auraIcon:SetDesaturated(profile.colorActiveBuffs == false)
                    auraIcon:SetTexCoord(ICON_CROP, 1 - ICON_CROP, ICON_CROP, 1 - ICON_CROP)
                    button:SetIcon(auraIcon)
                    if buff.activeOnly then
                        MakeNativeButtonBorder(button, BUFF_ICON_SIZE)
                    end
                    local cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
                    cooldown:SetAllPoints(button)
                    cooldown:SetDrawBling(false)
                    cooldown:SetDrawEdge(false)
                    cooldown:SetHideCountdownNumbers(true)
                    cooldown:SetReverse(true)
                    button:SetDurationCooldown(cooldown)
                end,
            })
            end
        end
    end

    for _, key in ipairs(procOrder) do
        for _, proc in ipairs(PROCS) do
            if proc.key == key then
                local includeSpellIDs = {}
                for _, spellID in ipairs(proc.ids) do includeSpellIDs[spellID] = true end
                local currentID = C_Spell.GetSpellIDForSpellIdentifier(proc.name)
                if currentID then includeSpellIDs[currentID] = true end
                -- Gated procs (Decimation: only while Soul Fire is ready) get
                -- their own container.
                local container = WarlockHudProcGate
                    and WarlockHudProcGate.ContainerFor(proc.key, procAuras) or procAuras
                if profile.procStyle ~= "icons" and WarlockHudProcOverlay
                    and WarlockHudProcOverlay.Designs[proc.key] then
                    -- Overlay art around the character; the engine still
                    -- decides when the proc shows.
                    container:AddAuraSlot(proc.key, "HELPFUL", {
                        candidateFilters = { includeSpellIDs = includeSpellIDs },
                        initializeFrame = function(button)
                            WarlockHudProcOverlay.Init(button, proc.key)
                        end,
                    })
                else
                container:AddAuraGroup(proc.key, "HELPFUL", {
                    candidateFilters = { includeSpellIDs = includeSpellIDs },
                    maxFrameCount = 1,
                    layout = { groupSpacing = ICON_SPACING },
                    initializeFrame = function(button)
                        button:SetSize(PROC_ICON_SIZE, PROC_ICON_SIZE)
                        local auraIcon = button:CreateTexture(nil, "ARTWORK")
                        auraIcon:SetAllPoints(button)
                        auraIcon:SetTexCoord(ICON_CROP, 1 - ICON_CROP, ICON_CROP, 1 - ICON_CROP)
                        button:SetIcon(auraIcon)

                        local glow = CreateFrame("Frame", nil, button)
                        glow:SetSize(PROC_ICON_SIZE + 20, PROC_ICON_SIZE + 20)
                        glow:SetPoint("CENTER", button, "CENTER")
                        local glowTexture = glow:CreateTexture(nil, "OVERLAY")
                        glowTexture:SetAllPoints(glow)
                        glowTexture:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
                        glowTexture:SetBlendMode("ADD")
                        glowTexture:SetVertexColor(1, 0.72, 0.12, 1)
                        local pulse = glow:CreateAnimationGroup()
                        pulse:SetLooping("BOUNCE")
                        local fade = pulse:CreateAnimation("Alpha")
                        fade:SetFromAlpha(0.25)
                        fade:SetToAlpha(1)
                        fade:SetDuration(0.45)
                        pulse:Play()

                        local cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
                        cooldown:SetAllPoints(button)
                        cooldown:SetDrawBling(false)
                        cooldown:SetDrawEdge(false)
                        cooldown:SetHideCountdownNumbers(false)
                        cooldown:SetReverse(true)
                        button:SetDurationCooldown(cooldown)
                    end,
                })
                end
                break
            end
        end
    end

    missingBar.buttons = {}
    if missingBar.built then
        for _, key in ipairs(missingBar.buffs) do
            local holder = groupBuffIcons.holders and groupBuffIcons.holders[key]
            if holder then missingBar.MakeMissingBarButton(holder, key) end
        end
        for _, key in ipairs(missingBar.consumes) do
            local holder = consumeState.holders and consumeState.holders[key]
            if holder then missingBar.MakeMissingBarButton(holder, key) end
        end
    end

    playerAuras:SetSize(math.max(1, #buffOrder * BUFF_ICON_SIZE), BUFF_ICON_SIZE)
    playerAuras:SetPoint("CENTER", rowFrames.buffAnchor, "CENTER")
    consumeAuras:SetSize(consumeWidth, consumeState.size)
    consumeAuras:SetPoint("LEFT", consumeState.anchor, "LEFT")
    petAuras:SetSize(math.max(1, #buffOrder * BUFF_ICON_SIZE), BUFF_ICON_SIZE)
    petAuras:SetPoint("CENTER", rowFrames.buffAnchor, "CENTER")
    utilityAuras:SetSize(cooldownWidth, rowFrames.cooldownAnchor:GetHeight())
    utilityAuras:SetPoint("CENTER", rowFrames.cooldownAnchor, "CENTER")
    -- Native aura groups resize this container to the active proc count.
    -- Its center stays on the user's saved proc anchor.
    procAuras:SetPoint("CENTER", rowFrames.procAnchor, "CENTER")

    auraContainer:SetUnit("target")
    auraContainer:Show()
    auraContainer:UpdateAllAuras()
    utilityAuras:SetUnit("target")
    utilityAuras:Show()
    utilityAuras:UpdateAllAuras()
    playerAuras:SetUnit("player")
    playerAuras:Show()
    playerAuras:UpdateAllAuras()
    consumeAuras:SetUnit("player")
    consumeAuras:Show()
    consumeAuras:UpdateAllAuras()
    petAuras:SetUnit("pet")
    petAuras:Show()
    petAuras:UpdateAllAuras()
    procAuras:SetUnit("player")
    procAuras:Show()
    procAuras:UpdateAllAuras()
    playerAuraContainer = playerAuras
    consumeState.auraContainer = consumeAuras
    container = auraContainer
    UpdateVisualState()
    UpdateRange()
    UpdateStones()
    UpdateSpellCooldowns()
    WarlockHudRowVisibility.RefreshConflagrate()
    UpdateArmorGlow()
    UpdateWellFedGlow()
    UpdateConsumableGlows()
    UpdateGroupBuffs()
    WarlockHudRowVisibility.Update()
    WarlockHudPositionAssignmentHighlights()
    if WarlockHudBars then
        local ok, err = pcall(WarlockHudBars.Attach)
        if not ok then print("|cffff7a7aGrimoire:|r Mana bar failed: " .. tostring(err)) end
    end
end

local function Rebuild()
    if InCombatLockdown() or
        (C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret()) then
        return false
    end
    if hudRoot then hudRoot:Hide() end
    hudRoot = nil
    container = nil
    playerAuraContainer = nil
    consumeState.auraContainer = nil
    consumeState.glows, consumeState.slots = {}, nil
    consumeState.holders = nil
    if WarlockHudExpiryGlow then WarlockHudExpiryGlow.Reset() end
    if WarlockHudTiming then WarlockHudTiming.ResetSlots() end
    if WarlockHudProcGate then WarlockHudProcGate.Reset() end
    missingBar.testUntil, missingBar.testToken = nil, nil
    missingBar.buttons, missingBar.pendingLayout = {}, false
    wellFedSlotCreated = false
    buffSlotCreated = {}
    armorGlow = nil
    wellFedGlow = nil
    shardState.button, shardState.countText = nil, nil
    shardState.anchor, shardState.mover = nil, nil
    shardState.icon, shardState.glow = nil, nil
    rowFrames.hudAnchor, rowFrames.editMover, rowFrames.cooldownAnchor, rowFrames.cooldownMover = nil, nil, nil, nil
    soulstoneLabel = nil
    rowFrames.buffAnchor, rowFrames.buffMover = nil, nil
    consumeState.anchor, consumeState.mover = nil, nil
    rowFrames.procAnchor, rowFrames.procMover = nil, nil
    icons, itemIcons, spellCooldownIcons, groupBuffIcons = {}, {}, {}, {}
    WarlockHudRowVisibility.masks = {}
    WarlockHudRowVisibility.containers = {}
    assignmentFlashes = {}
    if not IsAddonEnabled() then
        pendingKnownRebuild = false
        pendingSpecRebuild = false
        pendingDemonRebuild = false
        if WarlockHudRefreshNameplates then WarlockHudRefreshNameplates() end
        return true
    end
    Build()
    if WarlockHudRefreshNameplates then WarlockHudRefreshNameplates() end
    if container then
        pendingKnownRebuild = false
        pendingSpecRebuild = false
        pendingDemonRebuild = false
        return true
    end
    return false
end

local function GetDemoIconTexture(key)
    local function Texture(icon)
        return icon and icon.GetTexture and icon:GetTexture()
    end

    -- Prefer the texture on the real HUD widget. Some icons are selected at
    -- build time (talents and assignments), while weapon coating can change
    -- its texture without rebuilding the HUD.
    if key == "wizardoil" then
        return Texture(consumeState.oilIcon)
    elseif key == "weaponoil" then
        local glow = consumeState.glows and consumeState.glows.weaponoil
        return Texture(glow and glow.pulseIcon)
    elseif key == "wellfed" then
        return Texture(wellFedGlow and wellFedGlow.pulseIcon)
    elseif key == "armor" then
        return Texture(armorGlow and armorGlow.pulseIcon)
    elseif key == "soulshards" then
        return Texture(shardState.icon)
    elseif key == "conflagrate" or key == "demon" then
        local entry = groupBuffIcons[key == "demon" and "demonReminder" or key]
        return Texture(entry and entry.icon)
    end

    for _, entry in ipairs(icons) do
        if entry.key == key then return Texture(entry.icon) end
    end
    for _, entry in ipairs(itemIcons) do
        local itemKey = entry.stone and entry.stone.name == "Healthstone"
            and "healthstone" or entry.stone and "soulstone"
        if itemKey == key then return Texture(entry.icon) end
    end
    for _, entry in ipairs(groupBuffIcons) do
        if entry.buff and entry.buff.key == key and entry.icon then
            return Texture(entry.icon)
        end
    end
    local consumeGlow = consumeState.glows and consumeState.glows[key]
    if consumeGlow then return Texture(consumeGlow.pulseIcon) end
end

function WarlockHudRefreshAssignmentIcons()
    if not profile then return end
    for _, entry in ipairs(icons) do
        if entry.key == "bane" or entry.key == "curse" then
            local preview = WarlockHudAssignmentSpell
                and WarlockHudAssignmentSpell(entry.key)
                or GetDotDefaultSpell(entry.key) or entry.spell
            entry.rangeSpell = preview
            local id = C_Spell and C_Spell.GetSpellIDForSpellIdentifier
                and C_Spell.GetSpellIDForSpellIdentifier(preview.name)
                or preview.ids[1]
            local texture = CastSpellTexture(preview, id)
            if texture then entry.icon:SetTexture(texture) end
        end
    end
    UpdateRange()
    WarlockHudPositionAssignmentHighlights()
end

function WarlockHudFlashAssignmentSlot(key, show)
    if key == "curse" or key == "bane" then
        activeAssignmentWarnings[key] = show and true or nil
    elseif not show then
        activeAssignmentWarnings.curse = nil
        activeAssignmentWarnings.bane = nil
    end
    WarlockHudPositionAssignmentHighlights()
end

local function UpdateSpecProfile()
    if not WarlockHudDB or not WarlockHudDB.autoSpecProfiles then return end
    local previous = WarlockHudDB.activeProfile
    InitializeProfiles()
    if WarlockHudDB.activeProfile ~= previous then
        if Rebuild() then
            pendingSpecRebuild = false
        else
            pendingSpecRebuild = true
        end
        return true
    end
end

events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
events:RegisterEvent("SPELLS_CHANGED")
events:RegisterEvent("PLAYER_TALENT_UPDATE")
-- Forever changes talents through C_Traits; these may not exist on every
-- client, so register them without erroring.
for _, name in ipairs({ "TRAIT_CONFIG_UPDATED", "CHARACTER_POINTS_CHANGED", "PLAYER_SPECIALIZATION_CHANGED" }) do
    pcall(events.RegisterEvent, events, name)
end
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_TARGET_CHANGED")
events:RegisterEvent("BAG_UPDATE_DELAYED")
events:RegisterEvent("BAG_UPDATE_COOLDOWN")
events:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
events:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player")
events:RegisterEvent("SPELL_UPDATE_COOLDOWN")
events:RegisterEvent("GROUP_ROSTER_UPDATE")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("ZONE_CHANGED_NEW_AREA")
events:RegisterUnitEvent("UNIT_AURA", "player", "pet")
events:RegisterUnitEvent("UNIT_PET", "player")
events:RegisterUnitEvent("UNIT_HEALTH", "pet")
local function RefreshFullVisualState()
    UpdateVisualState()
    UpdateArmorGlow()
    UpdateWellFedGlow()
    UpdateConsumableGlows()
    UpdateGroupBuffs()
    UpdateRowVisibility()
end

events:SetScript("OnEvent", function(_, event)
    -- Roster and aura events can arrive before PLAYER_LOGIN. Initialize the
    -- profile on the first event so those events cannot block HUD startup.
    if event == "PLAYER_LOGIN" or not profile then InitializeProfiles() end
    if not IsAddonEnabled() then return end
    if event == "ACTIVE_TALENT_GROUP_CHANGED" then
        if not UpdateSpecProfile() then
            if not Rebuild() then pendingKnownRebuild = true end
        end
        missingBar.TalentsChanged()
        return
    end
    if event == "SPELLS_CHANGED" or event == "PLAYER_TALENT_UPDATE"
        or event == "TRAIT_CONFIG_UPDATED" or event == "CHARACTER_POINTS_CHANGED"
        or event == "PLAYER_SPECIALIZATION_CHANGED" then
        if not Rebuild() then pendingKnownRebuild = true end
        missingBar.TalentsChanged()
        return
    end
    if event == "PLAYER_REGEN_ENABLED" then
        missingBar.inCombat = false
        if missingBar.talentsPending then missingBar.TalentsChanged() end
    end
    if event == "PLAYER_LOGIN" or event == "PLAYER_REGEN_ENABLED" then
        if pendingSpecRebuild or pendingKnownRebuild then
            if not Rebuild() then Build() end
        else
            Build()
        end
        -- Login can happen while native auras are still protected. Retry the
        -- guarded build when they become available instead of leaving an
        -- initialized addon with no HUD until another rebuild event occurs.
        if not container and (InCombatLockdown()
            or (C_Secrets and C_Secrets.ShouldAurasBeSecret
                and C_Secrets.ShouldAurasBeSecret())) then
            pendingKnownRebuild = true
        end
        RefreshFullVisualState()
        if event == "PLAYER_LOGIN" then
            local version = C_AddOns and C_AddOns.GetAddOnMetadata
                and C_AddOns.GetAddOnMetadata("Warlock_Hud", "Version") or "unknown"
            Report("v" .. version .. " loaded. Tracks Warlock spells, cooldowns, and buffs. Type /whub for settings.")
        end
    elseif event == "PLAYER_REGEN_DISABLED" then
        -- Secure bar buttons can still change during this event, so hide the
        -- combined bar and turn off its clicks before combat lockdown starts.
        missingBar.inCombat = true
        UpdateRowVisibility()
        RefreshFullVisualState()
    elseif event == "BAG_UPDATE_DELAYED" or event == "BAG_UPDATE_COOLDOWN" then
        UpdateStones()
        UpdateShardCount()
        UpdateConsumableGlows()
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        UpdateShardCount()
        UpdateConsumableGlows()
    elseif event == "UNIT_INVENTORY_CHANGED" then
        UpdateConsumableGlows()
    elseif event == "SPELL_UPDATE_COOLDOWN" then
        UpdateSpellCooldowns()
    elseif event == "UNIT_AURA" then
        UpdateArmorGlow()
        LearnWellFed()
        LearnConsumables()
        LearnBuffs()
        if playerAuraContainer then playerAuraContainer:UpdateAllAuras() end
        if WarlockHudRowVisibility.containers.pet then
            WarlockHudRowVisibility.containers.pet:UpdateAllAuras()
        end
        if WarlockHudRowVisibility.containers.procs then
            WarlockHudRowVisibility.containers.procs:UpdateAllAuras()
        end
        UpdateWellFedGlow()
        UpdateConsumableGlows()
        UpdateGroupBuffs()
        UpdateRowVisibility()
    elseif event == "UNIT_PET" or event == "UNIT_HEALTH" then
        if event == "UNIT_PET" and WarlockHudRowVisibility.containers.pet then
            WarlockHudRowVisibility.containers.pet:UpdateAllAuras()
        end
        UpdateGroupBuffs()
        if event == "UNIT_PET" then
            if not Rebuild() then pendingKnownRebuild = true end
        else
            UpdateRowVisibility()
        end
    elseif event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD"
        or event == "ZONE_CHANGED_NEW_AREA" then
        if event == "PLAYER_ENTERING_WORLD" then
            -- The active spec can be read wrong early in login.
            local procSpec = profile.procSpecActive
            local rebuilt = UpdateSpecProfile()
            WarlockHudProcSpecs.Apply(profile)
            if not rebuilt and profile.procSpecActive ~= procSpec and not Rebuild() then
                pendingKnownRebuild = true
            end
        end
        UpdateGroupBuffs()
    elseif event == "PLAYER_TARGET_CHANGED" and container then
        -- Target swaps are not aura changes on the previous target.
        container:UpdateAllAuras()
        WarlockHudRowVisibility.RefreshConflagrate()
        if WarlockHudRowVisibility.containers.utility then
            WarlockHudRowVisibility.containers.utility:UpdateAllAuras()
        end
        UpdateVisualState()
        UpdateRange()
    end
end)

local rangeElapsed = 0
events:SetScript("OnUpdate", function(_, elapsed)
    if not IsAddonEnabled() then return end
    rangeElapsed = rangeElapsed + elapsed
    if rangeElapsed >= 0.2 then
        rangeElapsed = 0
        if pendingSpecRebuild or pendingKnownRebuild or pendingDemonRebuild then Rebuild() end
        if container then
            if soulstoneLabel then
                local status = WarlockHudSoulstoneText and WarlockHudSoulstoneText()
                soulstoneLabel:SetText(status or "")
            end
            WarlockHudRowVisibility.RefreshConflagrate()
            UpdateVisualState()
            UpdateRange()
            UpdateStones()
            UpdateSpellCooldowns()
            if missingBar.pendingLayout and not InCombatLockdown() then
                LayoutMissingBar()
            end
            if rowFrames.editMover then
                local inEditMode = (EditModeManagerFrame and EditModeManagerFrame:IsShown())
                    or (WarlockHudPlace and WarlockHudPlace.Active())
                if inEditMode then
                    rowFrames.editMover:Show()
                    rowFrames.cooldownMover:Show()
                    -- The combined Missing Buffs bar stays empty while the
                    -- orb's fix-it row shows what is missing, so Edit Mode
                    -- leaves it out then.
                    local orbTakes = missingBar.built and WarlockHudLauncher
                        and WarlockHudLauncher.FixitsOn and WarlockHudLauncher.FixitsOn()
                    rowFrames.buffMover:SetShown(not orbTakes)
                    consumeState.mover:SetShown(not missingBar.built)
                    rowFrames.procMover:SetShown(not (WarlockHudProcOverlay and WarlockHudProcOverlay.Active()))
                    if shardState.mover then shardState.mover:Show() end
                else
                    rowFrames.editMover:Hide()
                    rowFrames.cooldownMover:Hide()
                    rowFrames.buffMover:Hide()
                    consumeState.mover:Hide()
                    rowFrames.procMover:Hide()
                    if shardState.mover then shardState.mover:Hide() end
                end
            end
            UpdateRowVisibility()
        end
    end
end)

SLASH_WARLOCKHUD1 = "/grim"
SLASH_WARLOCKHUD2 = "/grimoire"
-- The old name keeps working for existing macros.
SLASH_WARLOCKHUD3 = "/whud"

-- /grim help: the commands players use. Troubleshooting commands run as
-- /grim debug <command>, and are not listed here.
function WarlockHudSlashHelp()
    local lines = {
        { "", "open or close settings" },
        { "move", "move the HUD pieces on a grid (Done or Esc to finish)" },
        { "tour", "guided tour of Grimoire" },
        { "review", "open the last fight review" },
        { "summons", "open the summon queue" },
        { "assignments", "open Group Assignments" },
        { "dotbars", "show or hide DoT Bars (/grim mtd works too)" },
        { "trimshard", "trim one Soul Shard (macros: /grim [mod:alt] trimshard)" },
        { "shards", "shard count and bags" },
        { "cctest", "test the Banish and Fear timers" },
        { "tapstats", "TapWise lifetime stats (tapstats reset clears them)" },
        { "resetwindow", "move the settings window back to the middle" },
        { "debug", "troubleshooting report" },
    }
    print("|cffff7a7aGrimoire|r commands:")
    for _, line in ipairs(lines) do
        print("  |cff9482c9/grim" .. (line[1] ~= "" and (" " .. line[1]) or "") .. "|r - " .. line[2])
    end
end
local function DebugState()
    local db = WarlockHudDB
    local output = WarlockHudTraceHUD or Report
    if not C_Item or not C_Item.GetWeaponEnchantInfo then
        output("Weapon enchant probe: API unavailable.")
    else
        local ok, enchants = pcall(C_Item.GetWeaponEnchantInfo, 0)
        if not ok or (issecretvalue and issecretvalue(enchants))
            or type(enchants) ~= "table" then
            output("Weapon enchant probe: unavailable or restricted.")
        else
            local found = false
            for index, enchant in ipairs(enchants) do
                if issecretvalue and issecretvalue(enchant) then
                    output("Weapon enchant probe: entry " .. index .. " restricted.")
                elseif type(enchant) == "table" then
                    local present, enchantType, id, timeLeft = enchant.hasEnchant,
                        enchant.enchantType, enchant.enchantID, enchant.timeLeft
                    if issecretvalue and issecretvalue(present) then
                        output("Weapon enchant probe: entry " .. index .. " restricted.")
                    elseif present then
                        local function Field(value)
                            if issecretvalue and issecretvalue(value) then
                                return "restricted"
                            end
                            return type(value) == "number" and tostring(value)
                                or "unavailable"
                        end
                        output("Weapon enchant probe: entry " .. index
                            .. " type=" .. Field(enchantType)
                            .. " ID=" .. Field(id)
                            .. " timeLeft=" .. Field(timeLeft)
                            .. " combat=" .. tostring(InCombatLockdown()))
                        found = true
                    end
                end
            end
            if not found then output("Weapon enchant probe: no readable active enchant.") end
        end
    end
    if WarlockHudMultiTarget and WarlockHudMultiTarget.Debug then
        WarlockHudMultiTarget.Debug()
    end
    local auraSecret = C_Secrets and C_Secrets.ShouldAurasBeSecret
        and C_Secrets.ShouldAurasBeSecret()
    output("HUD: " .. (container and "built" or "not built")
        .. "; enabled: " .. tostring(IsAddonEnabled())
        .. "; pending rebuild: " .. tostring(pendingKnownRebuild
            or pendingSpecRebuild or pendingDemonRebuild)
        .. "; combat: " .. tostring(InCombatLockdown())
        .. "; secret auras: " .. tostring(auraSecret))
    output("Profile: " .. tostring(db and db.activeProfile or "unavailable")
        .. "; spec switching: " .. (db and db.autoSpecProfiles and "on" or "off"))
    if profile then
        for _, row in ipairs({
            { "Target DoTs", profile.mainOrder },
            { "Cooldowns", profile.cooldownOrder },
            { "Buffs", profile.buffOrder },
            { "Consumes", profile.consumeOrder },
            { "Procs", profile.procOrder },
        }) do
            local enabled = {}
            for _, key in ipairs(row[2]) do
                if Enabled(key) then enabled[#enabled + 1] = key end
            end
            output(row[1] .. ": " .. (#enabled > 0 and table.concat(enabled, ", ") or "none"))
        end
        local consumeStates, consumeSlots = {}, {}
        for _, key in ipairs(consumeState.keys) do
            consumeStates[#consumeStates + 1] = key .. "="
                .. (Enabled(key) and "on" or "off") .. "/remind-"
                .. (profile.consumeReminders[key] == true and "on" or "off")
            local glow = key == "wellfed" and wellFedGlow
                or consumeState.glows and consumeState.glows[key]
            local slotBuilt = key == "wellfed" and wellFedSlotCreated or glow ~= nil
            local glowShown = glow and glow.IsShown and glow:IsShown()
            consumeSlots[#consumeSlots + 1] = key .. "="
                .. (slotBuilt and "built" or "absent") .. "/glow-"
                .. (glowShown and "shown" or "hidden")
        end
        output("Consumes config: row="
            .. (profile.consumesEnabled ~= false and "on" or "off")
            .. "; " .. table.concat(consumeStates, ", "))
        output("Consumes slots: " .. table.concat(consumeSlots, ", "))
        local sacrificeStates = {}
        for _, key in ipairs(SACRIFICE_KEYS) do
            local buff = SACRIFICE_BUFFS[key]
            local ids = {}
            for _, spellID in ipairs(buff.ids) do
                ids[#ids + 1] = tostring(spellID)
            end
            local state = ReadDemonologyBuff(buff)
            local active = state == true and "active"
                or state == false and "inactive" or "unknown"
            local holder = groupBuffIcons.holders
                and groupBuffIcons.holders[key]
            sacrificeStates[#sacrificeStates + 1] = key .. "="
                .. (Enabled(key) and "on" or "off") .. "/"
                .. active .. "/slot-"
                .. (buffSlotCreated[key] and "built" or "absent")
                .. "/holder-" .. (holder and "built" or "absent")
                .. "/IDs-" .. table.concat(ids, ",")
        end
        output("Demonic Sacrifice: " .. table.concat(sacrificeStates, "; "))
    end
    output("Trackers: target " .. (container and "ready" or "not initialized")
        .. ", player " .. (playerAuraContainer and "ready" or "not initialized")
        .. "; rebuild pending: " .. ((pendingSpecRebuild or pendingKnownRebuild) and "yes" or "no"))
    if InCombatLockdown() then
        output("Target/range: unavailable during combat.")
    else
        local ok, attackable = pcall(function()
            return UnitExists("target") and not UnitIsDeadOrGhost("target")
                and UnitCanAttack("player", "target")
        end)
        if not ok or (issecretvalue and issecretvalue(attackable)) then
            output("Target/range: unavailable.")
        elseif not attackable then
            output("Target/range: no attackable target.")
        else
            local spell = icons[1] and icons[1].rangeSpell
            local rangeOK, inRange
            if spell and C_Spell and C_Spell.IsSpellInRange then
                rangeOK, inRange = pcall(C_Spell.IsSpellInRange, spell.name, "target")
            end
            local range = "unavailable"
            if rangeOK and (not issecretvalue or not issecretvalue(inRange)) then
                if inRange == true then range = "in range"
                elseif inRange == false then range = "out of range" end
            end
            output("Target: attackable; " .. (spell and spell.name or "spell")
                .. " range: " .. range)
        end
    end
    for _, spell in ipairs(SPELLS) do
        if Enabled(spell.name) then
            output("Tracked " .. spell.name .. " IDs: " .. table.concat(spell.ids, ", "))
        end
    end
end
SlashCmdList.WARLOCKHUD = function(message)
    -- Macro conditionals: /grim [mod:alt] trimshard or /grim trimshard [mod:alt].
    message = (message or ""):match("^%s*(.-)%s*$")
    if message:sub(1, 1) == "[" and SecureCmdOptionParse then
        message = SecureCmdOptionParse(message)
        if not message then return end
        message = message:match("^%s*(.-)%s*$")
    end
    local command, options = message:match("^(%S+)%s+(%[.*)$")
    if command and SecureCmdOptionParse then
        if not SecureCmdOptionParse(options) then return end
        message = command
    end
    if message == "help" or message == "?" then
        WarlockHudSlashHelp()
        return
    end
    -- /grim debug <command>: troubleshooting commands (they also still work
    -- without the prefix). /grim debug alone prints the debug report.
    message = message:match("^debug%s+(.+)$") or message
    if message == "petbuffs" then
        WarlockHudDebug.TracePetBuffs(Report)
        return
    end
    if message == "announceassignments" and WarlockHudAnnounceAssignments then
        WarlockHudAnnounceAssignments()
        return
    end
    if (message == "move" or message == "unlock") and WarlockHudPlace then
        WarlockHudPlace.Toggle()
        return
    end
    if message == "tour" and WarlockHudTour then
        WarlockHudTour.Start()
        return
    end
    if (message == "review" or message == "fightreview") and WarlockHudFightReview
        and WarlockHudFightReview.Toggle then
        WarlockHudFightReview.Toggle()
        return
    end
    if message == "assignments" and WarlockHudOpenAssignments then
        WarlockHudOpenAssignments()
        return
    end
    if message == "assignprobe" and WarlockHudAssignmentProbe then
        WarlockHudAssignmentProbe("show")
        return
    end
    if message == "assignprobe send" and WarlockHudAssignmentProbe then
        WarlockHudAssignmentProbe("send")
        return
    end
    if message == "assignprobe off" and WarlockHudAssignmentProbe then
        WarlockHudAssignmentProbe("off")
        return
    end
    if message == "summonqueue demo" and WarlockHudOpenSummonQueueDemo then
        WarlockHudOpenSummonQueueDemo()
        return
    end
    if (message == "summonqueue" or message == "summons")
        and WarlockHudOpenSummonQueue then
        WarlockHudOpenSummonQueue()
        return
    end
    if message == "summonqueue report" and WarlockHudSummonQueueReport then
        WarlockHudSummonQueueReport()
        return
    end
    if message == "stones" and WarlockHudShowStones then
        WarlockHudShowStones()
        return
    end
    if (message == "cctest" or message == "ccstatus") and WarlockHudRaidTools then
        if message == "cctest" then WarlockHudRaidTools.Test() end
        Report("Banish/Fear timers: " .. WarlockHudRaidTools.Status())
        local curseStatus = WarlockHudRaidTools.CurseStatus()
        Report("Curse warning: " .. (curseStatus or "armed."))
        return
    end
    if message == "trace" and WarlockHudOpenDebugTrace then
        WarlockHudOpenDebugTrace()
        return
    end
    if message == "targets" and WarlockHudMultiTarget
        and WarlockHudMultiTarget.PrintTargets then
        WarlockHudMultiTarget.PrintTargets()
        return
    end
    if (message == "mtd" or message == "dotbars") and WarlockHudMultiTarget
        and WarlockHudMultiTarget.Toggle then
        WarlockHudMultiTarget.Toggle()
        return
    end
    if message == "dotdebug" and WarlockHudMultiTarget
        and WarlockHudMultiTarget.ToggleDamageDebug then
        WarlockHudMultiTarget.ToggleDamageDebug()
        return
    end
    if message == "dotsnapshot" and WarlockHudMultiTarget
        and WarlockHudMultiTarget.DamageSnapshot then
        WarlockHudMultiTarget.DamageSnapshot()
        return
    end
    if message == "mtddebug" and WarlockHudMultiTarget
        and WarlockHudMultiTarget.PrintDebug then
        WarlockHudMultiTarget.PrintDebug()
        return
    end
    if (message == "unitprobe" or message == "unitprobe off")
        and WarlockHudMultiTarget and WarlockHudMultiTarget.Probe then
        WarlockHudMultiTarget.Probe(message == "unitprobe off" and "off" or "on")
        return
    end
    if message == "tradedebug" and WarlockHudToggleTradeDebug then
        WarlockHudToggleTradeDebug()
        return
    end
    if message == "soulstonedebug" and WarlockHudToggleSoulstoneDebug then
        WarlockHudToggleSoulstoneDebug()
        return
    end
    if message == "grimdebug" and WarlockHudToggleGrimoireDebug then
        WarlockHudToggleGrimoireDebug()
        return
    end
    if message == "debug" then
        if WarlockHudOpenDebugTrace then WarlockHudOpenDebugTrace() end
        DebugState()
        return
    end
    if message:match("^glowdebug") and WarlockHudExpiryGlow then
        WarlockHudExpiryGlow.Debug(message:match("^glowdebug%s+(%S+)"))
        return
    end
    if message == "stone" then
        WarlockHudStoneDebug()
        return
    end
    if message == "oil" then
        missingBar.OilDebug()
        return
    end
    if message == "demon" then
        missingBar.DemonDebug()
        return
    end
    if message == "missing" and WarlockHudLauncher and WarlockHudLauncher.Debug then
        WarlockHudLauncher.Debug()
        return
    end
    if message == "procgate" and WarlockHudProcGate then
        WarlockHudProcGate.Debug()
        return
    end
    if message == "shards" then
        ReportShardBags()
        return
    end
    if message == "trimshard" then
        WarlockHudTrimShard()
        return
    end
    if message == "testbar" then
        if not WarlockHudAPI.TestMissingBar(15) then
            Report("Turn on the combined missing bar first. The HUD must be built (out of combat).")
        end
        return
    end
    if message == "banedebug" and WarlockHudBanePick then
        for _, line in ipairs(WarlockHudBanePick.Debug()) do Report("Bane pick " .. line) end
        return
    end
    if message == "baneforget" and WarlockHudBanePick then
        WarlockHudBanePick.ForgetLearned()
        Report("Bane pick: learned kill times cleared.")
        return
    end
    if message == "uicheck" and WarlockHudSettingsWindow and WarlockHudSettingsWindow.CheckOverlaps then
        WarlockHudSettingsWindow.CheckOverlaps(function(line) Report("UI check: " .. line) end)
        return
    end
    if message == "tapdebug" and WarlockHudTapWise and WarlockHudTapWise.Debug then
        for _, line in ipairs(WarlockHudTapWise.Debug()) do Report("TapWise " .. line) end
        return
    end
    if message == "timingdebug" and WarlockHudTiming and WarlockHudTiming.Debug then
        for _, line in ipairs(WarlockHudTiming.Debug()) do Report("Timing " .. line) end
        return
    end
    if message == "lowmana" and WarlockHudLowMana then
        WarlockHudLowMana.Debug()
        return
    end
    if message == "lowmanatest" and WarlockHudLowMana then
        WarlockHudLowMana.Test()
        return
    end
    if message == "tips" and WarlockHudSettingsWindow then
        WarlockHudSettingsWindow.Open("tips")
        return
    end
    if (message == "tapstats" or message == "tapstats reset") and WarlockHudTapWise then
        if message == "tapstats reset" then WarlockHudTapWise.ResetStats() end
        Report("TapWise: " .. WarlockHudTapWise.StatsText())
        return
    end
    -- /grim settings or /grim options opens settings too (as /wk does).
    if message == "settings" or message == "options" or message == "config" then
        message = ""
    end
    if message == "resetwindow" and WarlockHudSettingsWindow then
        WarlockHudSettingsWindow.ResetPosition()
        WarlockHudSettingsWindow.Open()
        return
    end
    -- Anything else must name a settings page (/grim review opens a window,
    -- /grim summons ...); a typo says so instead of opening settings.
    if message ~= "" and WarlockHudSettingsWindow and WarlockHudSettingsWindow.HasPage
        and not WarlockHudSettingsWindow.HasPage(message) then
        Report("Unknown command \"" .. message .. "\". Type /grim help for the list.")
        return
    end
    if WarlockHudToggleSettings
        and WarlockHudToggleSettings(message ~= "" and message or nil) then
        return
    end
    Build()
    Report("Settings are unavailable; target tracker: "
        .. (container and "ready" or "not initialized"))
end

WarlockHudAPI = {
    Stones = STONES,
    -- "firestone", "spellstone", "oil", false (none) or nil (unreadable).
    ReadWeaponCoating = ReadWeaponCoating,
    FeatureSpellLearned = FeatureSpellLearned,
    IsAddonEnabled = IsAddonEnabled,
    SetAddonEnabled = SetAddonEnabled,
    InitializeProfiles = InitializeProfiles,
    ActiveTalentGroup = ActiveTalentGroup,
    MainKeys = MAIN_KEYS,
    GetMultiTargetEffectOrder = function()
        if not profile then return {} end
        local order = {}
        for _, row in ipairs({ profile.mainOrder, profile.cooldownOrder }) do
            for _, key in ipairs(VisibleOrder(row)) do
                if MAIN_KEY_SET[key] then order[#order + 1] = key end
            end
        end
        return order
    end,
    -- The keys a HUD row shows right now (known, enabled; stones and the
    -- missing demon leave Target DoTs and Cooldowns for the buff pop-outs).
    GetShownOrder = function(orderKey)
        if not profile or type(profile[orderKey]) ~= "table" then return {} end
        local order = VisibleOrder(profile[orderKey])
        if (orderKey == "mainOrder" or orderKey == "cooldownOrder") and missingBar.WithoutDemon then
            order = missingBar.WithoutDemon(order)
        end
        return order
    end,
    CooldownKeys = COOLDOWN_KEYS,
    WarlockCooldowns = WarlockHudPlayerEffects.WarlockCooldowns,
    PetCooldowns = WarlockHudPlayerEffects.PetCooldowns,
    PetSpellID = PetSpellID,
    BuffKeys = BUFF_KEYS,
    ConsumeKeys = consumeState.keys,
    MissingBarKeys = (function()
        local keys = { "armor", "soullink", "demon", "healthstone", "soulstone" }
        for _, key in ipairs(consumeState.keys) do keys[#keys + 1] = key end
        return keys
    end)(),
    Buffs = BUFFS,
    ProcKeys = PROC_KEYS,
    Procs = PROCS,
    Spells = SPELLS,
    DotDefaultSlots = DOT_DEFAULT_SLOTS,
    GetDotDefaultSpell = GetDotDefaultSpell,
    DefaultSummonKeywords = DEFAULT_SUMMON_KEYWORDS,
    NormalizeSummonKeywords = NormalizeSummonKeywords,
    Racials = RACIALS,
    GetProfile = function() return profile end,
    -- Shared with the utility bar.
    MissingBarAction = MissingBarAction,
    -- "firestone" or "spellstone": the stone the bar asks for, and the
    -- talent guess used when the Stones page is set to Automatic.
    PreferredStone = function() return PreferredStone() end,
    -- true when the sacrifice steps treat you as a Fire build (Sayaad
    -- sacrificed, Imp kept out); AutoFireBuild is the talent guess.
    FireBuild = function() return FireBuild() end,
    AutoFireBuild = function() return AutoFireBuild() end,
    AutoStone = function() return AutoStone() end,
    DemonPlanFor = function(key) return missingBar.DemonPlanFor(key) end,
    ScopeAllows = function(key) return missingBar.ScopeAllows(key) end,
    MissingStates = function() return missingBar.built and missingBar.states or nil end,
    -- Missing keys in the bar's order, after party/raid limits.
    MissingList = function() return missingBar.built and missingBar.visible or nil end,
    MissingNames = missingBar.NAMES,
    LayoutMissingBar = function() LayoutMissingBar() end,
    HighestKnownSpell = HighestKnownSpell,
    GetDemoAnchors = function()
        if not container or not hudRoot then return nil end
        return {
            root = hudRoot,
            main = rowFrames.hudAnchor,
            mainWidth = rowFrames.visibleMainWidth,
            utilityWidth = rowFrames.visibleUtilityWidth,
            utility = rowFrames.cooldownAnchor,
            buffs = rowFrames.buffAnchor,
            consumes = consumeState.anchor,
            procs = rowFrames.procAnchor,
            shards = shardState.anchor,
        }
    end,
    GetDemoIconTexture = GetDemoIconTexture,
    GetDB = function() return WarlockHudDB end,
    NormalizeProfile = NormalizeProfile,
    GetSoulShardCount = GetSoulShardCount,
    LargestSoulBag = WarlockHudShards.LargestSoulBag,
    RefreshShardWarning = UpdateShardCount,
    RefreshConsumableGlows = function()
        UpdateWellFedGlow()
        UpdateConsumableGlows()
    end,
    RefreshRowVisibility = UpdateRowVisibility,
    -- Shows every combined-bar icon as missing for a few seconds, or ends an
    -- active test. Returns false when the combined bar is not built.
    TestMissingBar = function(seconds)
        if not missingBar.built or not rowFrames.buffAnchor then return false end
        local token = {}
        local function Finish()
            if missingBar.testToken ~= token then return end
            missingBar.testUntil, missingBar.testToken = nil, nil
            UpdateArmorGlow()
            UpdateWellFedGlow()
            UpdateConsumableGlows()
            UpdateGroupBuffs()
            UpdateRowVisibility()
        end
        if missingBar.testUntil then
            missingBar.testToken = token
            Finish()
            return true
        end
        seconds = seconds or 15
        missingBar.testToken = token
        missingBar.testUntil = GetTime() + seconds
        LayoutMissingBar()
        UpdateRowVisibility()
        if C_Timer and C_Timer.After then C_Timer.After(seconds, Finish) end
        return true
    end,
    IsMissingBarTestActive = function() return missingBar.testUntil ~= nil end,
    RefreshCooldownVisibility = function()
        UpdateStones()
        UpdateSpellCooldowns()
    end,
    Rebuild = Rebuild,
}
