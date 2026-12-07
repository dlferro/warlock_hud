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

    local buffLayout = Panel("Grimoire - Buffs & Consumes")
    local b = UI.Builder(buffLayout, -50)
    buffLayout.whudBuilder = b
    b:Note("Which of your buffs and consumes Grimoire watches. When one is missing or about to run out, it pops out under the shard orb with a one-click fix. The check on an icon tracks it or not; right-click an icon (or click the word under it) to choose where it counts: always, in a party or raid, or in raids only. Drag the grips to reorder.")

    b:Section("Tracked buffs and consumes")
    Grid(context, b, buffLayout, 190, "missingBarOrder", api.MissingBarKeys,
        math.ceil(#api.MissingBarKeys / 2), 50, function()
            ResetRowValues("buffSize", "missingBarOrder", {}, DefaultProfile())
            MarkChanged()
        end)
    return buffLayout
end

-- Built onto the Buffs & Consumes page, under the buffs (context.page).
function WarlockHudOptionsRows.BuildConsumes(context)
    local api = context.api
    local Profile, MarkChanged = context.Profile, context.MarkChanged
    local page = context.page
    local b = page.whudBuilder

    b:Space(10)
    b:Section("Consumes")
    b:Row({ type = "toggle", text = "Track consumes", key = "consumesEnabled", default = true, rebuild = false,
            tooltip = "Off: food, flasks, elixirs and weapon coatings never pop out, whatever their checks above say.",
            onChange = function()
                MarkChanged(false)
                if api.RefreshRowVisibility then api.RefreshRowVisibility() end
            end },
        { type = "spacer" })
    return page
end

function WarlockHudOptionsRows.BuildProcs(context)
    local api = context.api
    local Panel, Profile, MarkChanged = context.Panel, context.Profile, context.MarkChanged
    local UI = WarlockHudUI
    local function OverlayMode() return Profile().procStyle ~= "icons" end
    local function IconMode() return not OverlayMode() end

    local procLayout = Panel("Grimoire - Procs")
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
            print("|cffff7a7aGrimoire:|r The HUD must be built and a proc enabled to preview.")
        end
    end, tooltip = "Plays each enabled proc in turn, as it will appear." } })
    b:Row({ type = "toggle", text = "Overlays around your character",
            tooltip = "WeakAuras-style designs around your character, using ForeverAuras' Power Auras art. Each proc's graphic, colour, position and scale are in its Advanced section (Show advanced options, General page). Off: a row of proc icons, placed in Edit Mode.",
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
    local adv = WarlockHudOptionsAdvanced(procLayout, b, "Advanced: overlay graphics")
    adv:Note("Shift-click the arrows to step 10 graphics at a time. X and Y are offsets from the screen centre; drag a slider while Test is on to see it move.")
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
        adv:Section(names[key], nil, {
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
        adv:Row({ type = "stepper", text = "Graphic", min = 1, max = overlay.ArtCount, wrap = true,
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
        adv:Row(Offset("procArtX", "X", "X offset"), Offset("procArtY", "Y", "Y offset"))
        adv:Row({ type = "slider", text = "Scale %", min = 50, max = 200, step = 5, width = 140,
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
