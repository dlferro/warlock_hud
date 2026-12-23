-- Profile normalization is deliberately in one place. Keep saved keys and
-- migration order stable so old profiles and share codes retain their meaning.
WarlockHudProfile = { DefaultSummonKeywords = "123, sum, summ" }

-- Succubus and Incubus are both the Sayaad but have separate summon spells
-- and spell lists on Forever. profile.sayaadPick ("Succubus", the default,
-- or "Incubus") is the one every summon uses when both are learned.
function WarlockHudSayaadPick(profile)
    return type(profile) == "table" and profile.sayaadPick == "Incubus" and "Incubus" or "Succubus"
end

-- Drops the other Sayaad from a list of demon names when both are in it.
function WarlockHudFilterSayaad(names, profile)
    local hasSuccubus, hasIncubus = false, false
    for _, name in ipairs(names) do
        if name == "Succubus" then hasSuccubus = true end
        if name == "Incubus" then hasIncubus = true end
    end
    if not (hasSuccubus and hasIncubus) then return names end
    local drop = WarlockHudSayaadPick(profile) == "Incubus" and "Succubus" or "Incubus"
    local result = {}
    for _, name in ipairs(names) do
        if name ~= drop then result[#result + 1] = name end
    end
    return result
end

local function NormalizeOrder(order, defaults)
    local valid, seen, result = {}, {}, {}
    for _, key in ipairs(defaults) do valid[key] = true end
    if type(order) == "table" then
        for _, key in ipairs(order) do
            if valid[key] and not seen[key] then
                result[#result + 1] = key
                seen[key] = true
            end
        end
    end
    for _, key in ipairs(defaults) do
        if not seen[key] then result[#result + 1] = key end
    end
    return result
end

local function NormalizeTargetAndUtility(mainOrder, utilityOrder, mainDefaults, utilityDefaults)
    local valid, seen, main, utility = {}, {}, {}, {}
    for _, key in ipairs(mainDefaults) do valid[key] = true end
    for _, key in ipairs(utilityDefaults) do valid[key] = true end
    local function Append(source, result)
        if type(source) ~= "table" then return end
        for _, key in ipairs(source) do
            if valid[key] and not seen[key] then
                result[#result + 1] = key
                seen[key] = true
            end
        end
    end
    Append(mainOrder, main)
    Append(utilityOrder, utility)
    Append(mainDefaults, main)
    for index, key in ipairs(utilityDefaults) do
        if not seen[key] then
            local insertAt = #utility + 1
            for nextIndex = index + 1, #utilityDefaults do
                for position, existing in ipairs(utility) do
                    if existing == utilityDefaults[nextIndex] then
                        insertAt = position
                        break
                    end
                end
                if insertAt <= #utility then break end
            end
            table.insert(utility, insertAt, key)
            seen[key] = true
        end
    end
    return main, utility
end

local function OptionalFontSize(value, minimum, maximum)
    value = tonumber(value)
    if not value or value ~= value then return nil end
    return math.max(minimum, math.min(maximum, math.floor(value + 0.5)))
end

function WarlockHudProfile.NormalizeSummonKeywords(value)
    if type(value) ~= "string" or #value > 142 or value:match("^%s*,")
        or value:match(",%s*,") or value:match(",%s*$") then return nil end
    local words, seen = {}, {}
    for part in value:gmatch("[^,]+") do
        local word = part:match("^%s*(.-)%s*$")
        if #word < 1 or #word > 16 or not word:match("^[A-Za-z0-9]+$") then
            return nil
        end
        local key = word:lower()
        if not seen[key] then
            words[#words + 1] = word
            seen[key] = true
        end
        if #words > 8 then return nil end
    end
    return #words > 0 and table.concat(words, ", ") or nil
end

function WarlockHudProfile.CreateNormalizer(keys)
    local effects = WarlockHudEffects
    local normalizeKeywords = WarlockHudProfile.NormalizeSummonKeywords
    local defaultKeywords = WarlockHudProfile.DefaultSummonKeywords
    return function(p)
        if type(p) ~= "table" then p = {} end
        p.mainSize = math.max(16, math.min(96, tonumber(p.mainSize) or 48))
        p.dotTimerMilliseconds = p.dotTimerMilliseconds ~= false
        p.cooldownSize = math.max(16, math.min(64, tonumber(p.cooldownSize) or 24))
        if not p.shardLayoutAdjusted then
            if p.shardSize == nil or tonumber(p.shardSize) == 24 then
                p.shardSize = 32
            end
            p.shardLayoutAdjusted = true
        end
        p.shardSize = math.max(16, math.min(64, tonumber(p.shardSize) or 32))
        p.buffSize = math.max(16, math.min(64, tonumber(p.buffSize) or 24))
        p.buffsEnabled = p.buffsEnabled ~= false
        -- One packed bar of missing buffs and consumes. An explicit false keeps
        -- the separate Buffs and Consumes rows; their saved keys are unchanged.
        p.combinedMissingBar = p.combinedMissingBar ~= false
        -- Floating Grimoire button (Utility/Warlock_Hud_Launcher.lua).
        p.launcherEnabled = p.launcherEnabled ~= false
        p.launcherLocked = p.launcherLocked == true
        if type(p.launcherX) ~= "number" or type(p.launcherY) ~= "number" then
            p.launcherX, p.launcherY = nil, nil
        end
        -- New profiles show MTD; an explicit saved off choice stays off.
        p.multiDotEnabled = p.multiDotEnabled ~= false
        p.multiDotThreatIndicator = p.multiDotThreatIndicator ~= false
        p.multiDotDamageEnabled = p.multiDotDamageEnabled ~= false
        p.multiDotShowIcons = p.multiDotShowIcons ~= false
        -- Clickable rows (target / focus / spread-DoT click-casts).
        p.multiDotClickable = p.multiDotClickable ~= false
        p.multiDotClickCasts = p.multiDotClickCasts ~= false
        p.multiDotWindowScale = math.max(0.5,
            math.min(1, tonumber(p.multiDotWindowScale) or 1))
        p.assignmentWindowScale = math.max(0.5,
            math.min(1, tonumber(p.assignmentWindowScale) or 1))
        if type(p.summonQueueWindow) ~= "table" then
            p.summonQueueWindow = {}
        end
        p.summonQueueWindow.scale = math.max(0.5,
            math.min(1, tonumber(p.summonQueueWindow.scale) or 1))
        p.multiDotHideOutOfCombat = p.multiDotHideOutOfCombat == true
        local legacyMultiDotAlpha = tonumber(p.multiDotAlpha)
        p.multiDotBackgroundAlpha = math.max(0, math.min(1,
            tonumber(p.multiDotBackgroundAlpha) or legacyMultiDotAlpha or 1))
        p.multiDotBorderAlpha = math.max(0, math.min(1,
            tonumber(p.multiDotBorderAlpha) or 1))
        p.multiDotAlpha = nil
        p.multiDotScale = math.max(0.7, math.min(1.6, tonumber(p.multiDotScale) or 1))
        if not p.multiDotHealthLayoutVersion then
            p.multiDotWidth = math.max(350,
                tonumber(p.multiDotWidth) or 400 * p.multiDotScale)
            p.multiDotHealthLayoutVersion = 1
        end
        p.multiDotWidth = math.max(260, math.min(700,
            tonumber(p.multiDotWidth) or 420))
        p.multiDotHeight = math.max(150, math.min(800,
            tonumber(p.multiDotHeight) or 420 * p.multiDotScale))
        if not p.multiDotWindowSizeVersion then
            if p.multiDotWidth == 430 and p.multiDotHeight == 548 then
                p.multiDotWidth, p.multiDotHeight = 400, 420
            end
            p.multiDotWindowSizeVersion = 1
        end
        if p.multiDotWindowSizeVersion < 2 then
            if p.multiDotWidth == 400 then p.multiDotWidth = 420 end
            p.multiDotWindowSizeVersion = 2
        end
        if (tonumber(p.consumesSchemaVersion) or 0) < 1 then
            -- Well Fed keeps its existing enabled flag. Copy row preferences once;
            -- subsequent loads must not follow later Buffs changes.
            if p.consumeSize == nil then p.consumeSize = p.buffSize end
            if p.colorActiveConsumes == nil then p.colorActiveConsumes = p.colorActiveBuffs end
            if type(p.showOutOfCombat) == "table"
                and p.showOutOfCombat.consumes == nil then
                p.showOutOfCombat.consumes = p.showOutOfCombat.buffs
            end
            p.consumesSchemaVersion = 1
        end
        if type(p.enabled) ~= "table" then p.enabled = {} end
        -- Target DoT slots are no longer switched off from their icon tile:
        -- the tracked effects decide. Clear old tile switch-offs once.
        if not p.dotSlotTilesV1 and WarlockHudSpecAuras and WarlockHudSpecAuras.IsTargetSlot then
            for key, value in pairs(p.enabled) do
                if value == false and WarlockHudSpecAuras.IsTargetSlot(key) then p.enabled[key] = nil end
            end
            p.dotSlotTilesV1 = true
        end
        -- Tracked Auras follow the talent spec by default. A profile saved
        -- before this option that already unchecked a spec-chosen effect
        -- keeps its manual choices. p.enabled itself is never rewritten.
        if p.autoTrackedAuras == nil then
            local customized = false
            local presets = WarlockHudSpecAuras and WarlockHudSpecAuras.Presets
            for _, preset in pairs(presets or {}) do
                for name in pairs(preset) do
                    if p.enabled[name] == false then customized = true end
                end
            end
            p.autoTrackedAuras = not customized
        else
            p.autoTrackedAuras = p.autoTrackedAuras ~= false
        end
        -- Per-spec Target DoTs order, as comma-joined slot keys.
        if type(p.specMainOrder) ~= "table" then p.specMainOrder = {} end
        for key, value in pairs(p.specMainOrder) do
            if type(key) ~= "string" or type(value) ~= "string" or #value > 80 then
                p.specMainOrder[key] = nil
            end
        end
        if type(p.orderSpec) ~= "string" then p.orderSpec = nil end
        -- Per-spec additions and removals: "affliction:Drain Life" = true.
        if type(p.specAuraOverrides) ~= "table" then p.specAuraOverrides = {} end
        for key, value in pairs(p.specAuraOverrides) do
            if type(key) ~= "string" or type(value) ~= "boolean" then
                p.specAuraOverrides[key] = nil
            end
        end
        -- Lower ranks kept on purpose: "Spell Name:rank" = true.
        if type(p.downrankIgnore) ~= "table" then p.downrankIgnore = {} end
        for key, value in pairs(p.downrankIgnore) do
            if type(key) ~= "string" or value ~= true or not key:find(":%d+$") then
                p.downrankIgnore[key] = nil
            end
        end
        -- Raid Tools: curse warnings and Banish/Fear timers.
        for key, default in pairs({ raidCurseWarn = true, raidCurseOther = true,
            raidCurseCombatOnly = true, raidCurseGroupOnly = true,
            ccEnabled = true, ccLocked = false, ccSound = true, ccScreenWarning = true }) do
            if type(p[key]) ~= "boolean" then p[key] = default end
        end
        -- The Soulstone row left the timer window (its countdown is under the
        -- Soulstone icon now).
        p.ccSoulstone = nil
        if type(WarlockHudDB) == "table" then WarlockHudDB.soulstoneTimer = nil end
        for key, limits in pairs({ ccWarnSeconds = { 5, 1, 15 }, ccScale = { 100, 50, 200 } }) do
            p[key] = math.max(limits[2], math.min(limits[3],
                math.floor((tonumber(p[key]) or limits[1]) + 0.5)))
        end
        for _, key in ipairs({ "ccX", "ccY" }) do
            local value = tonumber(p[key])
            p[key] = value and math.max(0, math.min(1, value)) or nil
        end
        p.petHealthAlertEnabled = p.petHealthAlertEnabled ~= false
        local alertFrequency = tonumber(p.petHealthAlertFrequency) or 0.3
        p.petHealthAlertFrequency = math.max(0.15, math.min(1,
            math.floor(alertFrequency / 0.05 + 0.5) * 0.05))
        p.petHealthAlertMinAlpha = math.max(5, math.min(100,
            math.floor((tonumber(p.petHealthAlertMinAlpha) or 12) + 0.5)))
        p.petHealthAlertMaxAlpha = math.max(p.petHealthAlertMinAlpha, math.min(100,
            math.floor((tonumber(p.petHealthAlertMaxAlpha) or 100) + 0.5)))
        for _, key in ipairs({ "petHealthAlertColorR", "petHealthAlertColorG",
            "petHealthAlertColorB" }) do
            local channel = tonumber(p[key])
            p[key] = channel and math.max(0, math.min(1, channel))
                or (key == "petHealthAlertColorR" and 1
                    or key == "petHealthAlertColorG" and 0.015 or 0.015)
        end
        -- TapWise: Life Tap and DoT advice window.
        for key, default in pairs({ tapwiseEnabled = true,
            tapwiseShowTap = true, tapwiseShowWaste = true, tapwiseFightSummary = true,
            tapwiseHideWhenIdle = false,
            tapwiseMoveTap = true, tapwiseRestAdvice = true, banePickEnabled = true }) do
            if type(p[key]) ~= "boolean" then p[key] = default end
        end
        -- Advanced features (Timing/Warlock_Hud_Timing.lua): each on by default.
        for _, key in ipairs({ "advSmartTap", "advRefreshFlash", "advGapFiller", "advEndFight",
            "advFiveSecond", "advBuildTaps", "advReviewTiming", "advTips", "tipsHighlight",
            "tipsAfterReview" }) do
            if type(p[key]) ~= "boolean" then p[key] = true end
        end
        if p.advTapRule ~= "fixed" then p.advTapRule = "auto" end
        -- Expiry warning (Timing/Warlock_Hud_ExpiryAlert.lua): icon + name.
        for key, default in pairs({ expiryAlert = true, expiryAlertDots = true, expiryAlertBuffs = true }) do
            if type(p[key]) ~= "boolean" then p[key] = default end
        end
        p.expiryAlertDotSeconds = math.max(1, math.min(10, math.floor((tonumber(p.expiryAlertDotSeconds) or 3) + 0.5)))
        -- Pull & Burst page (Timing/Warlock_Hud_PullGuide.lua, WrackCut, PrePull).
        for key, default in pairs({ pullOpener = true, burstCue = true, burstTrinkets = true, burstPotion = true,
            burstMacroPotion = false, pullWrackCut = true, prePull = true, prePullPotion = true,
            prePullOnReady = true, prePullOnBoss = true }) do
            if type(p[key]) ~= "boolean" then p[key] = default end
        end
        if p.pullOpenerTargets ~= "elite" then p.pullOpenerTargets = "boss" end
        if type(p.pullOpenerOnReady) ~= "boolean" then p.pullOpenerOnReady = true end
        -- "Use in": always / group / raid. The pull cues default to raids.
        for key, default in pairs({ pullOpenerScope = "raid", burstScope = "raid", pullWrackCutScope = "raid",
            prePullScope = "raid", expiryAlertScope = "always" }) do
            if p[key] ~= "always" and p[key] ~= "group" and p[key] ~= "raid" then p[key] = default end
        end
        if p.burstTargets ~= "boss" and p.burstTargets ~= "any" then p.burstTargets = "elite" end
        if p.burstMacroFinisher ~= nil and p.burstMacroFinisher ~= "Wrack" and p.burstMacroFinisher ~= "Shadow Bolt"
            and p.burstMacroFinisher ~= "none" then p.burstMacroFinisher = nil end
        p.pullGuideSize = math.max(20, math.min(56, math.floor((tonumber(p.pullGuideSize) or 32) + 0.5)))
        p.pullWrackCutSeconds = math.max(0.5, math.min(4, tonumber(p.pullWrackCutSeconds) or 1))
        for _, key in ipairs({ "pullGuideX", "pullGuideY", "prePullX", "prePullY" }) do
            if p[key] ~= nil and type(p[key]) ~= "number" then p[key] = nil end
        end
        p.expiryAlertSize = math.max(20, math.min(64, math.floor((tonumber(p.expiryAlertSize) or 36) + 0.5)))
        if p.expiryAlertX ~= nil and type(p.expiryAlertX) ~= "number" then p.expiryAlertX = nil end
        if p.expiryAlertY ~= nil and type(p.expiryAlertY) ~= "number" then p.expiryAlertY = nil end
        -- Low mana warning (LowMana/Warlock_Hud_LowMana.lua).
        for key, default in pairs({ lowManaWarn = true, lowManaSound = true, lowManaFlash = true,
            lowManaCombatOnly = true }) do
            if type(p[key]) ~= "boolean" then p[key] = default end
        end
        p.lowManaPercent = math.max(5, math.min(90, math.floor((tonumber(p.lowManaPercent) or 20) + 0.5)))
        if type(p.lowManaSoundKey) ~= "string" then p.lowManaSoundKey = "raidwarning" end
        -- Louder alert sounds (Core/Warlock_Hud_AlertSound.lua, Procs page).
        if type(p.alertLoud) ~= "boolean" then p.alertLoud = true end
        p.alertVolume = math.max(5, math.min(100, math.floor((tonumber(p.alertVolume) or 60) + 0.5)))
        p.advEndFightHealth = math.max(5, math.min(50, math.floor((tonumber(p.advEndFightHealth) or 15) + 0.5)))
        -- TapWise text went from 11 to 10 px by default; move the old default.
        if not p.tapwiseFontV2 then
            if tonumber(p.tapwiseFontSize) == 11 then p.tapwiseFontSize = 10 end
            p.tapwiseFontV2 = true
        end
        -- TapWise became a single Life Tap signal; the DoT line is now an
        -- extra that starts off.
        p.tapwiseSignalV3 = true
        -- TapWise moved onto the mana bar: a smaller icon, no window.
        if not p.tapwiseBarV4 then
            p.tapwiseIconSize = 22
            p.tapwiseX, p.tapwiseY, p.tapwiseLocked, p.tapwiseShowDots = nil, nil, nil, nil
            p.tapwiseBarV4 = true
        end
        for key, limits in pairs({
            tapwiseCombatManaBelow = { 50, 10, 100 },
            tapwiseCombatHealthFloor = { 60, 10, 95 },
            tapwiseRestManaBelow = { 95, 10, 100 },
            tapwiseRestHealthFloor = { 35, 5, 95 },
            tapwiseTapMargin = { 10, 1, 40 },
            tapwiseFontSize = { 10, 8, 20 },
            tapwiseIconSize = { 22, 14, 48 },
            banePickSeconds = { 60, 15, 180 },
            banePickBossHealth = { 25, 5, 90 },
        }) do
            p[key] = math.max(limits[2], math.min(limits[3],
                math.floor((tonumber(p[key]) or limits[1]) + 0.5)))
        end
        for _, key in ipairs({ "tapwiseX", "tapwiseY" }) do
            local value = tonumber(p[key])
            p[key] = value and math.max(0, math.min(1, value)) or nil
        end
        -- The Wizard Oil slot split from the weapon slot; start it matching.
        if p.enabled.weaponoil == nil and p.enabled.wizardoil ~= nil then
            p.enabled.weaponoil = p.enabled.wizardoil
        end
        -- New categories stay opt-in even when an older share code omits them.
        for _, key in ipairs(keys.consume) do
            if key ~= "wellfed" and p.enabled[key] == nil then
                p.enabled[key] = false
            end
        end
        p.consumesSchemaVersion = 2
        if type(p.consumeReminders) ~= "table" then p.consumeReminders = {} end
        if p.consumeReminders.wellfed == nil then p.consumeReminders.wellfed = true end
        if p.consumeReminders.wizardoil == nil then p.consumeReminders.wizardoil = true end
        if p.consumeReminders.weaponoil == nil then p.consumeReminders.weaponoil = true end
        p.consumeSize = math.max(16, math.min(64, tonumber(p.consumeSize) or 24))
        p.procSize = math.max(20, math.min(64, tonumber(p.procSize) or 32))
        -- Procs show as overlay art around the character unless set to icons.
        if p.procStyle ~= "icons" then p.procStyle = "overlay" end
        -- Per-proc overlay graphic (Power Auras number) and colour picks.
        if type(p.procArt) ~= "table" then p.procArt = {} end
        if type(p.procArtColor) ~= "table" then p.procArtColor = {} end
        -- Per-proc position offsets for the overlay art, in pixels at full size.
        if type(p.procArtX) ~= "table" then p.procArtX = {} end
        if type(p.procArtY) ~= "table" then p.procArtY = {} end
        if type(p.procArtScale) ~= "table" then p.procArtScale = {} end
        -- Overlay art drains from the top as the proc runs out, unless off.
        if p.procArtTimer ~= false then p.procArtTimer = true end
        p.procOverlayScale = math.max(0.5, math.min(2, tonumber(p.procOverlayScale) or 1))
        p.utilityBarSize = math.max(16, math.min(64, tonumber(p.utilityBarSize) or 32))
        -- "orb": the Utility Bar fans out around the shard orb on click.
        -- "row": the original always-visible row.
        if p.utilityBarStyle ~= "row" then p.utilityBarStyle = "orb" end
        p.orbSize = math.max(28, math.min(72, tonumber(p.orbSize) or 42))
        -- Casting from the ring leaves it open unless you turn this on (it
        -- used to default on; profiles from then are switched off once).
        if not p.orbCloseAfterCastOptIn then
            p.orbCloseAfterCast = false
            p.orbCloseAfterCastOptIn = true
        end
        p.orbCloseAfterCast = p.orbCloseAfterCast == true
        -- The ring stays out all the time (default); off: the orb's click
        -- opens and closes it.
        p.orbRingAlwaysOpen = p.orbRingAlwaysOpen ~= false
        -- Seconds after the pointer leaves before the ring closes; 0 = off.
        p.orbAutoClose = math.max(0, math.min(60, tonumber(p.orbAutoClose) or 0))
        -- Utility buttons pinned in a row under the orb (demon, buffs, ...).
        if type(p.utilityPinned) ~= "table" then p.utilityPinned = {} end
        -- Expiring soon (Utility/Warlock_Hud_Expiring.lua).
        p.expiryEnabled = p.expiryEnabled ~= false
        p.expiryMinutes = math.max(1, math.min(30, tonumber(p.expiryMinutes) or 5))
        if type(p.expiryItems) ~= "table" then p.expiryItems = {} end
        -- Each kind's own time in minutes (0 off); missing: the page's time.
        if type(p.expiryItemMinutes) ~= "table" then p.expiryItemMinutes = {} end
        for key, value in pairs(p.expiryItemMinutes) do
            local minutes = tonumber(value)
            p.expiryItemMinutes[key] = minutes and math.max(0, math.min(30, minutes)) or nil
        end
        p.expiryPulse = p.expiryPulse ~= false
        p.expirySound = p.expirySound == true
        p.orbFixits = p.orbFixits ~= false
        -- Reminder quiet times and Unending Breath, as in Warlock Kit.
        p.orbFixitsMuteResting = p.orbFixitsMuteResting == true
        p.orbFixitBreath = p.orbFixitBreath ~= false
        p.orbShowCount = p.orbShowCount ~= false
        -- Target DoTs icons are wide and short to save room: mainSize is the
        -- width and mainHeight the height (never taller than wide).
        p.mainHeight = math.max(12, math.min(p.mainSize,
            tonumber(p.mainHeight) or math.floor(p.mainSize * 0.75 + 0.5)))
        -- Mana bar that sits on the Target DoTs row.
        p.manaBarEnabled = p.manaBarEnabled ~= false
        p.manaBarText = p.manaBarText ~= false
        p.manaBarHeight = math.max(6, math.min(30, tonumber(p.manaBarHeight) or 9))
        -- The old HUD cast bar (removed Dec 5) kept castBar* keys: drop them,
        -- and the old Blizzard cast bar tick toggle. The cast bar that came
        -- back (CastBar/Warlock_Hud_CastBar.lua) keeps its settings in cb* keys.
        for key in pairs(p) do
            if type(key) == "string" and key:sub(1, 7) == "castBar" then p[key] = nil end
        end
        if type(p.enabled) == "table" then p.enabled.channelTicks = nil end
        -- Text placement, sizes and offsets; nil means the built-in default.
        local function Choice(value, allowed)
            for _, item in ipairs(allowed) do if value == item then return value end end
            return nil
        end
        p.manaBarTextPos = Choice(p.manaBarTextPos, { "top", "center", "left", "right" })
        p.manaBarFontSize = OptionalFontSize(p.manaBarFontSize, 6, 24)
        for _, key in ipairs({ "manaBarTextX", "manaBarTextY" }) do
            p[key] = OptionalFontSize(p[key], -50, 50)
        end
        p.manaBarGap = OptionalFontSize(p.manaBarGap, -5, 20)
        -- Utility icons get a height too, so the block's rows share one shape.
        p.cooldownHeight = math.max(12, math.min(p.cooldownSize,
            tonumber(p.cooldownHeight) or p.cooldownSize))
        -- Utility row attached under Target DoTs as one block (default on).
        p.hudBlockLinked = p.hudBlockLinked ~= false
        if type(p.manaBarTexture) ~= "string" or #p.manaBarTexture > 120 then p.manaBarTexture = nil end
        if type(p.manaBarColor) ~= "string" or not p.manaBarColor:match("^%x%x%x%x%x%x$") then
            p.manaBarColor = nil
        end
        -- Once: switch to the reference block layout (Daniel's screenshot).
        if (tonumber(p.hudBlockVersion) or 0) < 1 then
            if WarlockHudBars and WarlockHudBars.ApplyReferenceLayout then
                WarlockHudBars.ApplyReferenceLayout(p)
            end
            p.hudBlockVersion = 1
        end
        -- Version 2: Utility icons back to small squares (24 px).
        if (tonumber(p.hudBlockVersion) or 0) < 2 then
            p.cooldownSize, p.cooldownHeight = 24, 24
            p.hudBlockVersion = 2
        end
        -- Which spec's DoT defaults apply: nil follows talents, or a forced tree.
        -- Weapon stone the bar asks for: nil follows the talents.
        if p.preferredStone ~= "firestone" and p.preferredStone ~= "spellstone" then
            p.preferredStone = nil
        end
        if p.dotSpec ~= "affliction" and p.dotSpec ~= "demonology"
            and p.dotSpec ~= "destruction" then
            p.dotSpec = nil
        end
        -- Demonic Sacrifice build: nil follows the talents.
        if p.sacrificeBuild ~= "fire" and p.sacrificeBuild ~= "shadow" then
            p.sacrificeBuild = nil
        end
        if p.sayaadPick ~= "Succubus" and p.sayaadPick ~= "Incubus" then
            p.sayaadPick = nil
        end
        -- Reagent restocking at vendors: off unless turned on.
        p.restockEnabled = p.restockEnabled == true
        if type(p.restockTargets) ~= "table" then p.restockTargets = {} end
        p.restockGoldCap = math.max(1, math.min(100, tonumber(p.restockGoldCap) or 5))
        local validFonts = { friz = true, arial = true, morpheus = true,
            nimrod = true, skurri = true }
        if not validFonts[p.fontFace] then p.fontFace = nil end
        -- Section fonts: nil follows the global font, "default" is Blizzard's.
        validFonts.default = true
        for _, key in ipairs({ "multiTargetFontFace", "hudFontFace", "tapwiseFontFace",
            "manaBarFontFace" }) do
            if not validFonts[p[key]] then p[key] = nil end
        end
        p.fontIconSize = OptionalFontSize(p.fontIconSize, 8, 24)
        p.fontTimerSize = OptionalFontSize(p.fontTimerSize, 8, 30)
        p.fontMultiTargetSize = OptionalFontSize(p.fontMultiTargetSize, 8, 18)
        p.fontMultiTargetTimerSize = OptionalFontSize(p.fontMultiTargetTimerSize, 8, 24)
        p.shardDestroyCount = nil
        p.shardKeepCount = math.max(0, math.min(64, math.floor(tonumber(p.shardKeepCount) or 8)))
        p.shardWarningsEnabled = p.shardWarningsEnabled ~= false
        p.shardWarnOverflow = p.shardWarnOverflow ~= false
        -- Yellow shard warning follows the largest equipped soul bag by default.
        p.shardHighFromBag = p.shardHighFromBag ~= false
        -- The delete click keeps a full soul bag by default.
        p.shardKeepFromBag = p.shardKeepFromBag ~= false
        if not p.shardWarningDefaultsV2 then
            if p.shardLowThreshold == 5 and p.shardHighThreshold == 20 then
                p.shardLowThreshold, p.shardHighThreshold = 4, 18
            end
            p.shardWarningDefaultsV2 = true
        end
        if not p.shardWarningDefaultsV3 then
            if p.shardLowThreshold == 4 and p.shardHighThreshold == 18 then
                p.shardHighThreshold = 24
            end
            p.shardWarningDefaultsV3 = true
        end
        p.shardLowThreshold = math.max(0, math.min(63,
            math.floor(tonumber(p.shardLowThreshold) or 4)))
        p.shardHighThreshold = math.max(p.shardLowThreshold + 1, math.min(64,
            math.floor(tonumber(p.shardHighThreshold) or 24)))
        p.mainOrder, p.cooldownOrder = NormalizeTargetAndUtility(
            p.mainOrder, p.cooldownOrder, effects.MainKeys, keys.cooldown)
        if not p.banishUtilityOrderV1 then
            local banishIndex, fearIndex
            for index, key in ipairs(p.cooldownOrder) do
                if key == "banish" then banishIndex = index end
                if key == "fear" then fearIndex = index end
            end
            if banishIndex and fearIndex and banishIndex ~= fearIndex + 1 then
                table.remove(p.cooldownOrder, banishIndex)
                for index, key in ipairs(p.cooldownOrder) do
                    if key == "fear" then
                        table.insert(p.cooldownOrder, index + 1, "banish")
                        break
                    end
                end
            end
            p.banishUtilityOrderV1 = true
        end
        local sacrificeKeys = { "burningshadow", "felstamina", "touchoffire", "felenergy" }
        local legacySacrificeEnabled
        if type(p.enabled) == "table" then
            legacySacrificeEnabled = p.enabled.sacrifice
        end
        if type(p.enabled) ~= "table" then p.enabled = {} end
        if legacySacrificeEnabled ~= nil then
            for _, key in ipairs(sacrificeKeys) do
                if p.enabled[key] == nil then p.enabled[key] = legacySacrificeEnabled end
            end
            p.enabled.sacrifice = nil
        end
        for _, key in ipairs(sacrificeKeys) do
            if p.enabled[key] == nil then p.enabled[key] = true end
        end
        if type(p.buffOrder) == "table" then
            local migratedOrder = {}
            for _, key in ipairs(p.buffOrder) do
                if key == "sacrifice" then
                    for _, sacrificeKey in ipairs(sacrificeKeys) do
                        migratedOrder[#migratedOrder + 1] = sacrificeKey
                    end
                else
                    migratedOrder[#migratedOrder + 1] = key
                end
            end
            p.buffOrder = migratedOrder
        end
        p.buffOrder = NormalizeOrder(p.buffOrder, keys.buff)
        p.consumeOrder = NormalizeOrder(p.consumeOrder, keys.consume)
        -- Elixir of the Mongoose (added later): off until ticked, raid-only like the other consumes.
        if not p.mongooseAddedV1 then
            if type(p.enabled) == "table" and p.enabled.mongoose == nil then p.enabled.mongoose = false end
            if type(p.missingBarScope) == "table" and p.missingBarScope.mongoose == nil then
                p.missingBarScope.mongoose = "raid"
            end
            p.mongooseAddedV1 = true
        end
        -- Once (Daniel asked): Greater Arcane, Shadow Power and Mongoose tracked as missing.
        if not p.raidElixirsOnV1 then
            if type(p.enabled) == "table" then
                p.enabled.spelldamage, p.enabled.shadow, p.enabled.mongoose = true, true, true
            end
            if type(p.consumeReminders) == "table" then
                p.consumeReminders.spelldamage, p.consumeReminders.shadow, p.consumeReminders.mongoose = true, true, true
            end
            p.raidElixirsOnV1 = true
        end
        -- The combined bar keeps its own order of self-cast buffs and consumes.
        -- New profiles start from the current Buffs and Consumes orders.
        local barDefaults = {}
        for _, key in ipairs(p.buffOrder) do
            if key == "armor" or key == "soullink" then
                barDefaults[#barDefaults + 1] = key
            end
        end
        barDefaults[#barDefaults + 1] = "demon"
        barDefaults[#barDefaults + 1] = "healthstone"
        barDefaults[#barDefaults + 1] = "soulstone"
        for _, key in ipairs(p.consumeOrder) do barDefaults[#barDefaults + 1] = key end
        p.missingBarOrder = NormalizeOrder(p.missingBarOrder, barDefaults)
        -- Utility bar button order.
        p.utilityBarOrder = NormalizeOrder(p.utilityBarOrder,
            { "ubshards", "ubdemon", "ubbuffs", "ubstones", "ubsacrifice", "ubsummon", "ubwindows" })
        -- Where each combined-bar item may show: "group" (party or raid) or
        -- "raid". Missing or unknown values mean always.
        if type(p.missingBarScope) ~= "table" then p.missingBarScope = {} end
        -- Seed once: raid consumes are raid-only; food and stones show in any
        -- group; self buffs and the demon stay always. Later edits are kept.
        if not p.missingBarScopeDefaultsV1 then
            for _, key in ipairs(keys.consume) do
                if p.missingBarScope[key] == nil then
                    p.missingBarScope[key] = key == "wellfed" and "group" or "raid"
                end
            end
            for _, key in ipairs({ "healthstone", "soulstone" }) do
                if p.missingBarScope[key] == nil then p.missingBarScope[key] = "group" end
            end
            p.missingBarScopeDefaultsV1 = true
        end
        -- Once: like Warlock Kit, your own stones and weapon coating remind
        -- you everywhere, solo too. Only the seeded defaults change; a
        -- scope picked later stays.
        if not p.missingBarScopeDefaultsV2 then
            local seeded = { wizardoil = "raid", weaponoil = "raid", healthstone = "group", soulstone = "group" }
            for key, scope in pairs(seeded) do
                if p.missingBarScope[key] == scope then p.missingBarScope[key] = nil end
            end
            p.missingBarScopeDefaultsV2 = true
        end
        for key, scope in pairs(p.missingBarScope) do
            if scope ~= "group" and scope ~= "raid" then p.missingBarScope[key] = nil end
        end
        -- Demon plan per talent tree (Warlock_Hud.lua missingBar.DemonPlan).
        -- Keys are tree_group ("affliction_raid"); bars127's one plan per
        -- tree (and its party-or-raid-only switch) becomes the three.
        if type(p.demonPlans) ~= "table" then p.demonPlans = {} end
        for _, tree in ipairs({ "affliction", "demonology", "destruction" }) do
            local old = p.demonPlans[tree]
            if old ~= nil then
                p.demonPlans[tree] = nil
                for _, kind in ipairs({ "solo", "party", "raid" }) do
                    local key = tree .. "_" .. kind
                    if p.demonPlans[key] == nil then
                        p.demonPlans[key] = (kind == "solo" and old == "sacrifice" and p.demonPlanGroupOnly)
                            and "either" or old
                    end
                end
            end
        end
        p.demonPlanGroupOnly = nil
        for key, value in pairs(p.demonPlans) do
            local tree, kind = tostring(key):match("^(%a+)_(%a+)$")
            if not (tree == "affliction" or tree == "demonology" or tree == "destruction")
                or not (kind == "solo" or kind == "party" or kind == "raid")
                or not (value == "sacrifice" or value == "keep" or value == "either" or value == "off") then
                p.demonPlans[key] = nil
            end
        end
        -- Last demon picked from the combined bar's demon popup.
        if type(p.missingBarDemon) ~= "string" then p.missingBarDemon = nil end
        -- Sacrifice and follow-up picks per build: fireSacrifice, fireFollow,
        -- shadowSacrifice, shadowFollow. The old single picks did not record
        -- the build they were made for, so they are dropped.
        p.missingBarSacrificeDemon, p.missingBarFollowDemon = nil, nil
        if type(p.missingBarDemonPicks) ~= "table" then p.missingBarDemonPicks = {} end
        for key, value in pairs(p.missingBarDemonPicks) do
            if type(value) ~= "string" or not (key == "fireSacrifice" or key == "fireFollow"
                or key == "shadowSacrifice" or key == "shadowFollow"
                or key == "affliction" or key == "demonology" or key == "destruction") then
                p.missingBarDemonPicks[key] = nil
            end
        end
        if type(p.showOutOfCombat) ~= "table" then p.showOutOfCombat = {} end
        -- Unending Breath is optional and its native button is anchored after
        -- the packed buffs, so keep its settings tile at that same right edge.
        for index, key in ipairs(p.buffOrder) do
            if key == "breath" then
                table.remove(p.buffOrder, index)
                break
            end
        end
        p.buffOrder[#p.buffOrder + 1] = "breath"
        p.procOrder = NormalizeOrder(p.procOrder, keys.proc)
        if type(p.defaultDotIcons) ~= "table" then p.defaultDotIcons = {} end
        for key, slot in pairs(effects.DefaultSlots) do
            local selected = p.defaultDotIcons[key]
            local valid = false
            for _, spell in ipairs(effects.Spells) do
                if spell.slot == slot and spell.group ~= 2 and spell.name == selected then
                    valid = true
                    break
                end
            end
            if not valid then p.defaultDotIcons[key] = nil end
        end
        if p.notificationChannel ~= "GROUP" then p.notificationChannel = "SELF" end
        -- Each announcement has its own channel. Automatic (or unset) becomes
        -- the channel it used to resolve to: Soulstone to group chat, the
        -- others to the old Send to group chat choice.
        if p.announceSummonChannel == nil or p.announceSummonChannel == "AUTO" then
            p.announceSummonChannel = "GROUP"
        end
        -- Summons now announce to group chat at the start of the cast. Profiles
        -- that were only printing it to their own chat (the old default) move
        -- to group chat once; a choice made after this is kept.
        if not p.summonAnnounceGroupMigrated then
            if p.announceSummonChannel == "SELF" then p.announceSummonChannel = "GROUP" end
            p.summonAnnounceGroupMigrated = true
        end
        if p.announceHealthstoneChannel == nil or p.announceHealthstoneChannel == "AUTO" then
            p.announceHealthstoneChannel = p.notificationChannel
        end
        if p.announceSoulstoneChannel == nil or p.announceSoulstoneChannel == "AUTO" then
            p.announceSoulstoneChannel = "GROUP"
        end
        if p.summonKeywords == nil then
            local legacy = normalizeKeywords(p.summonKeyword)
            p.summonKeywords = legacy and legacy ~= "123"
                and legacy or defaultKeywords
        end
        if not p.summonKeywordDefaultsV2 then
            if p.summonKeywords == "123, summ, taxi, sum, sumplz" then
                p.summonKeywords = defaultKeywords
            end
            p.summonKeywordDefaultsV2 = true
        end
        p.summonKeywords = normalizeKeywords(p.summonKeywords)
            or defaultKeywords
        p.summonKeyword = nil
        p.summonQueueEnabled = p.summonQueueEnabled ~= false
        p.summonAutoRemoveNearby = p.summonAutoRemoveNearby ~= false
        -- Requests older than this many minutes leave the queue (0 = never).
        p.summonExpireMinutes = math.max(0, math.min(30,
            math.floor(tonumber(p.summonExpireMinutes) or 10)))
        p.summonAutoOpen = p.summonAutoOpen ~= false
        p.summonGlow = p.summonGlow ~= false
        -- Fight review (Review/): recorded unless off; opens only when asked
        -- unless reviewOpen is BOSS or ALL.
        p.reviewEnabled = p.reviewEnabled ~= false
        if p.reviewOpen ~= "BOSS" and p.reviewOpen ~= "ALL" then p.reviewOpen = "MANUAL" end
        p.reviewMinSeconds = math.max(10, math.min(120, math.floor(tonumber(p.reviewMinSeconds) or 20)))
        p.reviewShowGrade = p.reviewShowGrade ~= false
        p.reviewChatLine = p.reviewChatLine == true
        -- One chat-summary switch (Fight Review page) drives both summaries.
        p.tapwiseFightSummary = p.reviewChatLine
        -- Custom announcement text ("" or nil = built-in sentence) and channel.
        -- GROUP (party, raid or instance chat) was missing here, so a saved
        -- Group chat choice was reset to AUTO, which only printed the line.
        local channels = { GROUP = true, PARTY = true, RAID = true, RAID_WARNING = true,
            WHISPER = true, SELF = true }
        for _, kind in ipairs({ "Summon", "Soulstone" }) do
            local textKey, channelKey = "announce" .. kind .. "Text", "announce" .. kind .. "Channel"
            if type(p[textKey]) ~= "string" or p[textKey]:match("^%s*$") then p[textKey] = nil
            else p[textKey] = p[textKey]:sub(1, 200) end
            if not channels[p[channelKey]] then p[channelKey] = "GROUP" end
        end
        if type(p.summonSources) ~= "table" then p.summonSources = {} end
        return p
    end
end
