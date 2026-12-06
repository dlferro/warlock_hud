-- Row settings pages. Each page is built by Options/Warlock_Hud_Options.lua after shared controls exist.
WarlockHudOptionsRows = {}

local GRID_TOP = 10 -- OrderSection's title line sits this far into a Custom block

-- An icon grid (OrderSection) in a Custom block of the builder b, drawn on
-- parent (the page or one of its ShowWhen layers).
local function Grid(context, b, parent, height, orderKey, keys, columns, cellWidth, onReset)
    b:Custom(height)
    local top = b.y + height + 6
    local stripX = 20 + math.floor((680 - columns * cellWidth) / 2)
    context.OrderSection(parent, "", orderKey, keys, top - GRID_TOP, columns, onReset,
        stripX, 68, true, true, cellWidth, cellWidth)
end

function WarlockHudOptionsRows.BuildBuffs(context)
    local api = context.api
    local Panel = context.Panel
    local ResetRowValues, DefaultProfile = context.ResetRowValues, context.DefaultProfile
    local Profile, MarkChanged = context.Profile, context.MarkChanged
    local UI = WarlockHudUI
    local function Combined() return WarlockHudOptionsModes.Combined() end
    local function Separate() return not Combined() end
    local function OrbOn() return WarlockHudOptionsModes.OrbFixits() end

    local buffLayout = Panel("Warlock HUD - Buffs & Consumes")
    local b = UI.Builder(buffLayout, -50)
    buffLayout.whudBuilder = b
    b:Note("Which buffs and consumes to track. With the shard orb's buff row on (General, the default), what's missing or running out shows under the orb, and only these still apply: the check on each icon (track it or not), right-click on an icon (always, party or raid, raid only) and Show consumes. The greyed settings style the old bar, which stays empty while the orb's row is on. Drag the grips to reorder.")

    b:Section("Display", nil, { { text = "Test bar", width = 90, onClick = function()
        if not api.TestMissingBar then return end
        if not api.TestMissingBar(15) then
            print("|cffff7a7aWarlock HUD:|r Turn on the combined bar first. The HUD must be built (out of combat).")
        end
    end, tooltip = "Shows Demon Armor / Skin, Soul Link, and every tracked consume in the combined bar as missing for 15 seconds. Click again to stop. Also: /whud testbar" } })
    b:Row({ type = "toggle", text = "One missing-only bar", key = "combinedMissingBar", default = true,
            tooltip = "On: one bar shows only your missing self-cast buffs (Demon Armor / Skin, Soul Link) and missing consumes, packed left to right. Group buffs from other players are not shown. Off: separate Buffs and Consumes rows with active timers. While auras are restricted in combat, the bar keeps the last readable state. With the shard orb's fix-it pop-outs on (General), the same items show in a row under the orb instead." },
        { type = "slider", text = "Icon size", key = "buffSize", min = 16, max = 64,
            disabled = function() return Combined() and OrbOn() end,
            tooltip = "Buffs row, and the combined bar. Not used by the orb's buff row." })
    b:Row({ type = "toggle", text = "Buffs row", key = "buffsEnabled", default = true, rebuild = false,
            disabled = Combined,
            tooltip = "Separate rows only. The row stays available in Edit Mode when hidden.",
            onChange = function()
                MarkChanged(false)
                if api.RefreshRowVisibility then api.RefreshRowVisibility() end
            end },
        { type = "toggle", text = "Colour when active", disabled = Combined,
            tooltip = "Separate rows only. On (default): colour when active, grey when missing. Off reverses the colours. Missing-buff pulses stay red. The combined bar always shows its icons in colour.",
            get = function() return Profile().colorActiveBuffs ~= false end,
            set = function(value) Profile().colorActiveBuffs = (not value) and false or nil end })
    b:Note("Combined bar: only self-cast buffs (Demon Armor / Skin, Soul Link) plus consumes. Group buffs, sacrifice buffs and Unending Breath show only in the separate Buffs row, where missing group buffs pulse when your group has the matching class. With the shard orb's fix-it pop-outs on (General), what's missing shows in a row under the orb instead and this bar stays empty; the tracker checks here still pick which consumes count.")

    -- Separate rows order the Buffs row; the combined bar has one order for
    -- its self-cast buffs and consumes together.
    b:Section("Icons")
    local separateBuffs = WarlockHudOptionsShowWhen(buffLayout, Separate)
    local combinedItems = WarlockHudOptionsShowWhen(buffLayout, Combined)
    local mark = b.y
    Grid(context, b, separateBuffs, 175, "buffOrder", api.BuffKeys, 8, 50, function()
        ResetRowValues("buffSize", "buffOrder", api.BuffKeys, DefaultProfile())
        Profile().colorActiveBuffs = nil
        MarkChanged()
    end)
    b.y = mark
    Grid(context, b, combinedItems, 190, "missingBarOrder", api.MissingBarKeys,
        math.ceil(#api.MissingBarKeys / 2), 50, function()
            ResetRowValues("buffSize", "missingBarOrder", {}, DefaultProfile())
            MarkChanged()
        end)
    return buffLayout
end

-- Built onto the Buffs & Consumes page, under the buffs (context.page).
function WarlockHudOptionsRows.BuildConsumes(context)
    local api = context.api
    local ResetRowValues = context.ResetRowValues
    local DefaultProfile, Profile, MarkChanged = context.DefaultProfile, context.Profile, context.MarkChanged
    local UI = WarlockHudUI
    local page = context.page
    local b = page.whudBuilder
    local function Combined() return WarlockHudOptionsModes.Combined() end
    local function OrbOn() return WarlockHudOptionsModes.OrbFixits() end
    local function ResetConsumes()
        local defaults = DefaultProfile()
        ResetRowValues("consumeSize", "consumeOrder", api.ConsumeKeys, defaults)
        for _, key in ipairs(api.ConsumeKeys) do
            Profile().enabled[key] = defaults.enabled[key]
        end
        Profile().consumeReminders = defaults.consumeReminders
        Profile().consumesEnabled = nil
        Profile().showOutOfCombat.consumes = nil
        Profile().colorActiveConsumes = nil
        MarkChanged()
    end

    b:Space(10)
    b:Section("Consumes", nil, { UI.ResetButton("Consumes", ResetConsumes) })
    b:Row({ type = "toggle", text = "Show consumes", key = "consumesEnabled", default = true, rebuild = false,
            tooltip = "The row stays movable in Edit Mode when hidden. In the combined bar, this hides consumes from the bar.",
            onChange = function()
                MarkChanged(false)
                if api.RefreshRowVisibility then api.RefreshRowVisibility() end
            end },
        { type = "toggle", text = "Colour when active", disabled = OrbOn,
            tooltip = "Bar and rows only. On (default): colour when active, grey when missing. Off reverses the colours.",
            get = function() return Profile().colorActiveConsumes ~= false end,
            set = function(value) Profile().colorActiveConsumes = (not value) and false or nil end })

    b:Section("Flash when missing", "Bar and rows only (greyed while the orb's buff row is on): these control flashing alerts. The icon checks control which trackers show. A reminder flashes only when its tracker is on and the effect is confirmed missing.")
    local reminders = {
        { "wellfed", "Well Fed" }, { "flask", "Flask" },
        { "spelldamage", "Spell Damage" }, { "shadow", "Shadow Damage" },
        { "fire", "Fire Damage" }, { "wizardoil", "Weapon Stone" },
        { "weaponoil", "Wizard Oil" }, { "manaregen", "Mana Regeneration" },
        { "owl", "Owl" }, { "wickedregen", "Wicked Regen" },
        { "greaterfortitude", "Greater Fortitude" }, { "phalanx", "Phalanx" },
        { "whale", "Whale" },
    }
    local cfgs = {}
    for _, option in ipairs(reminders) do
        local key = option[1]
        cfgs[#cfgs + 1] = { type = "toggle", text = option[2], rebuild = false, disabled = OrbOn,
            get = function() return Profile().consumeReminders[key] == true end,
            set = function(value) Profile().consumeReminders[key] = value end,
            onChange = function()
                MarkChanged(false)
                if api.RefreshConsumableGlows then api.RefreshConsumableGlows() end
            end }
    end
    for index = 1, #cfgs, 2 do b:Row(cfgs[index], cfgs[index + 1] or { type = "spacer" }) end

    -- The consume row's own size and order only apply to separate rows;
    -- the combined bar orders its consumes with the icons above.
    local separate = WarlockHudOptionsShowWhen(page, function() return not Combined() end)
    local sb = UI.Builder(separate, b.y)
    sb:Section("Consumes row", "Separate rows only. With the combined bar, consumes are ordered with the bar's icons above.")
    sb:Row({ type = "slider", text = "Icon size", key = "consumeSize", min = 16, max = 64 }, { type = "spacer" })
    Grid(context, sb, separate, 245, "consumeOrder", api.ConsumeKeys, 6, 74, function()
        local defaults = DefaultProfile()
        ResetRowValues("consumeSize", "consumeOrder", api.ConsumeKeys, defaults)
        for _, key in ipairs(api.ConsumeKeys) do
            Profile().enabled[key] = defaults.enabled[key]
        end
        Profile().consumeReminders = defaults.consumeReminders
        Profile().colorActiveConsumes = nil
        MarkChanged()
    end)
    return page
end

function WarlockHudOptionsRows.BuildProcs(context)
    local api = context.api
    local Panel, Profile, MarkChanged = context.Panel, context.Profile, context.MarkChanged
    local UI = WarlockHudUI
    local function OverlayMode() return Profile().procStyle ~= "icons" end
    local function IconMode() return not OverlayMode() end

    local procLayout = Panel("Warlock HUD - Procs")
    local b = UI.Builder(procLayout, -50)
    b:Note("Procs show only while active. Turn one off to never show it.")

    local function ProcName(key)
        for _, proc in ipairs(api.Procs or {}) do
            if proc.key == key then return proc.name end
        end
        return key
    end
    local function ProcIcon(key)
        for _, proc in ipairs(api.Procs or {}) do
            if proc.key == key then
                return C_Spell.GetSpellTexture(proc.ids[1]) or C_Spell.GetSpellTexture(proc.name)
            end
        end
    end

    b:Section("Procs")
    local toggles = {}
    for _, key in ipairs(api.ProcKeys) do
        toggles[#toggles + 1] = { type = "toggle", text = ProcName(key), icon = ProcIcon(key),
            get = function() return Profile().enabled[key] ~= false end,
            set = function(value) Profile().enabled[key] = value and true or false end }
    end
    for index = 1, #toggles, 2 do b:Row(toggles[index], toggles[index + 1] or { type = "spacer" }) end

    b:Section("Display", nil, { { text = "Test procs", width = 100, onClick = function()
        if not (WarlockHudPreview and WarlockHudPreview.Procs()) then
            print("|cffff7a7aWarlock HUD:|r The HUD must be built and a proc enabled to preview.")
        end
    end, tooltip = "Plays each enabled proc in turn, as it will appear." } })
    b:Row({ type = "toggle", text = "Overlays around your character",
            tooltip = "WeakAuras-style designs around your character, using ForeverAuras' Power Auras art. Choose each proc's graphic, colour, position and scale below. Off: a row of proc icons, placed in Edit Mode.",
            get = OverlayMode,
            set = function(value) Profile().procStyle = value and "overlay" or "icons" end },
        { type = "toggle", text = "Graphic drains as it runs out", key = "procArtTimer", default = true,
            disabled = IconMode,
            tooltip = "Uses each overlay graphic as a timer: full when the proc starts, gone when it ends." })
    b:Row({ type = "slider", text = "Icon size (icon row)", key = "procSize", min = 20, max = 64,
            disabled = OverlayMode, tooltip = "Only for the icon row. Move the row in Edit Mode." },
        { type = "spacer" })

    -- Overlay mode: each proc's graphic, colour, position and scale.
    -- Positions start at the centre of the screen (0, 0).
    local overlay = WarlockHudProcOverlay
    if not overlay then return procLayout end
    b:Note("Shift-click the arrows to step 10 graphics at a time. X and Y are offsets from the screen centre; drag a slider while Test is on to see it move.")
    local order = { "nightfall", "decimation", "powerinfusion", "soulharvest" }
    local names = { nightfall = "Shadow Trance", decimation = "Decimation",
        powerinfusion = "Power Infusion", soulharvest = "Soul Harvest" }
    local colorValues = { { key = nil, label = "Default" } }
    for _, color in ipairs(overlay.Colors) do
        colorValues[#colorValues + 1] = { key = color.key, label = color.label }
    end
    -- A held preview is rebuilt so it shows the new pick.
    local function Changed()
        MarkChanged()
        local held = WarlockHudPreview and WarlockHudPreview.heldKey
        if held and WarlockHudPreview.ProcOverlay then
            WarlockHudPreview.ProcOverlay(held, true)
        end
    end
    for _, key in ipairs(order) do
        local function Art() return tonumber(Profile().procArt[key]) or overlay.Designs[key][1].art end
        local function Offset(field, id, text)
            return { type = "slider", text = text, min = -400, max = 400, width = 140,
                disabled = IconMode, onChange = Changed,
                get = function() return tonumber(Profile()[field][key]) or 0 end,
                set = function(value) Profile()[field][key] = value ~= 0 and value or nil end,
                onDrag = function(value)
                    if WarlockHudPreview and WarlockHudPreview.MoveProc then
                        WarlockHudPreview.MoveProc(key, id, value)
                    end
                end }
        end
        b:Section(names[key], nil, {
            { text = "Test", width = 70, tooltip = "Shows this overlay until you click Test again.",
              onClick = function()
                if WarlockHudPreview and WarlockHudPreview.ProcOverlay then
                    WarlockHudPreview.ProcOverlay(key)
                end
            end },
            { text = "Reset to default", width = 130, tooltip = "Puts this overlay's position and scale back to default.",
              onClick = function()
                local p = Profile()
                p.procArtX[key], p.procArtY[key], p.procArtScale[key] = nil, nil, nil
                Changed()
            end },
        })
        b:Row({ type = "stepper", text = "Graphic", min = 1, max = overlay.ArtCount, wrap = true,
                disabled = IconMode, onChange = Changed,
                icon = function()
                    local art = overlay.Layers(key)[1]
                    return overlay.ArtPath .. art.art, art.color[1], art.color[2], art.color[3]
                end,
                format = function(value) return "#" .. value end,
                get = Art,
                set = function(value) Profile().procArt[key] = value end },
            { type = "dropdown", text = "Colour", values = colorValues, disabled = IconMode, onChange = Changed,
                get = function() return Profile().procArtColor[key] end,
                set = function(value) Profile().procArtColor[key] = value end })
        b:Row(Offset("procArtX", "X", "X offset"), Offset("procArtY", "Y", "Y offset"))
        b:Row({ type = "slider", text = "Scale %", min = 50, max = 200, step = 5, width = 140,
                disabled = IconMode, onChange = Changed,
                get = function()
                    local stored = tonumber(Profile().procArtScale[key])
                    return stored and math.floor(stored * 100 + 0.5) or 100
                end,
                set = function(value) Profile().procArtScale[key] = value ~= 100 and value / 100 or nil end,
                onDrag = function(value)
                    if WarlockHudPreview and WarlockHudPreview.MoveProc then
                        WarlockHudPreview.MoveProc(key, "S", value / 100)
                    end
                end },
            { type = "spacer" })
    end
    return procLayout
end
