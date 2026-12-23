-- Row settings pages. Each page is built by Options/Warlock_Hud_Options.lua after shared controls exist.
WarlockHudOptionsRows = {}

local GRID_TOP = 10 -- OrderSection's title line sits this far into a Custom block

-- An icon grid (OrderSection) in a block of the builder b that moves with
-- the page layout.
local function Grid(context, b, parent, height, orderKey, keys, columns, cellWidth, onReset)
    local canvas, top = b:Canvas(height)
    parent = canvas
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
    b:Note("What's missing or running out pops out under the shard orb with a one-click fix (with the orb's pop-outs off, in the missing buffs bar). The check tracks an icon or not; click the word under it to choose where it counts (always, party or raid, raid only). Drag the grips to reorder.")

    b:Section("Tracked buffs and consumes")
    Grid(context, b, buffLayout, 190, "missingBarOrder", api.MissingBarKeys,
        math.ceil(#api.MissingBarKeys / 2), 50, function()
            ResetRowValues("buffSize", "missingBarOrder", {}, DefaultProfile())
            MarkChanged()
        end)

    -- Demon plan: what the Demon reminder asks for, per talent tree and
    -- for solo, party and raid.
    b:Section("Demon plan", "What the Demon reminder asks of you, for each talent tree when you're solo, in a party and in a raid. Changes apply out of combat.")
    local PLANS = {
        { key = "either", label = "Either" },
        { key = "sacrifice", label = "Sacrifice" },
        { key = "keep", label = "Keep a demon out" },
        { key = "off", label = "Off" },
    }
    local PLAN_TIP = "Either: a Demonic Sacrifice buff or any demon out is fine; it reminds you only when you have neither.\n"
        .. "Sacrifice: reminds you to summon the demon you sacrifice (the Imp for Shadow, the Succubus or Incubus for Fire) and to sacrifice it, until the buff is up. Then it stays quiet, since summoning would end the buff; with Demonic Pact, which keeps the buff, it reminds you to summon your demon after. Without Demonic Sacrifice learned it works as Either.\n"
        .. "Keep a demon out: reminds you whenever no demon is out; sacrifice buffs don't count. Any demon will do, unless you've picked one for this tree (Shift-click a demon in the Utility Bar's demon list): then it reminds you until that one is out.\n"
        .. "Off: no demon reminder."
    local function Refresh()
        if api.LayoutMissingBar then api.LayoutMissingBar() end
        if WarlockHudFixitsChanged then WarlockHudFixitsChanged() end
    end
    local function Plan(tree, kind, label)
        local key = tree .. "_" .. kind
        return { type = "dropdown", text = label, values = PLANS, tooltip = PLAN_TIP, rebuild = false,
            get = function()
                return api.DemonPlanFor and api.DemonPlanFor(key) or "either"
            end,
            set = function(value)
                local p = Profile()
                if type(p.demonPlans) ~= "table" then p.demonPlans = {} end
                p.demonPlans[key] = value
                -- (Saved here; the builder marks the change.)
                Refresh()
            end }
    end
    for _, tree in ipairs({ { "affliction", "Affliction" }, { "demonology", "Demonology" },
        { "destruction", "Destruction" } }) do
        b:Card(tree[2])
        b:Row(Plan(tree[1], "solo", "Solo"), Plan(tree[1], "party", "Party"))
        b:Row(Plan(tree[1], "raid", "Raid"), { type = "spacer" })
    end
    b:EndCard()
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
    b:Note("Procs show only while active. Turn one off to never show it. Sounds sets how loud Grimoire's alert sounds play, the Nightfall sound included.")
    b:Status(WarlockHudProcSpecs.StatusText, 2)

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
            tooltip = "WeakAuras-style designs around your character, using ForeverAuras' Power Auras art. Each proc's graphic, colour, position and scale are in its Advanced section (Show advanced options, General page). Off: a row of proc icons, moved with /grim move or Edit Mode.",
            get = OverlayMode,
            set = function(value) Profile().procStyle = value and "overlay" or "icons" end },
        { type = "either", options = {
            { type = "toggle", text = "Graphic drains as it runs out", key = "procArtTimer", default = true,
                hidden = IconMode,
                tooltip = "Uses each overlay graphic as a timer: full when the proc starts, gone when it ends." },
            { type = "slider", text = "Icon size", key = "procSize", min = 20, max = 64,
                hidden = OverlayMode, tooltip = "Move the icon row with /grim move or Edit Mode." },
        } })

    -- Alert sounds (Core/Warlock_Hud_AlertSound.lua): one volume for every
    -- Grimoire warning sound.
    local function QuietOff() return Profile().alertLoud == false end
    b:Section("Sounds", "Grimoire's alert sounds play on the game's Master channel, so the Sound Effects slider doesn't quiet them. Louder alert sounds lifts them over your master volume.",
        { { text = "Test sound", width = 100, onClick = function()
            if WarlockHudAlertSound then WarlockHudAlertSound.RaidWarning() end
        end, tooltip = "Plays the alert sound at the volume you picked." } })
    b:Row({ type = "toggle", text = "Louder alert sounds", key = "alertLoud", default = true, rebuild = false,
            tooltip = "The game has no volume per sound, so for the moment an alert plays Grimoire raises the master volume to the alert volume and turns music, effects, ambience and dialog down to match, so only the alert is louder. Your volumes come back 3 seconds later. Covers the Nightfall sound (Wrack timeline), buffs running out, low mana and crowd control. Off: alerts play at your master volume." },
        { type = "slider", text = "Alert volume %", key = "alertVolume", default = 60, min = 5, max = 100, step = 5,
            rebuild = false, hidden = QuietOff,
            onChange = function() if WarlockHudAlertSound then WarlockHudAlertSound.RaidWarning() end end,
            tooltip = "How loud alerts play, as a master volume. Only takes effect when it is above your own master volume (Esc > Options > Audio)." })

    -- Overlay mode: each proc's graphic, colour, position and scale.
    -- Positions start at the centre of the screen (0, 0).
    local overlay = WarlockHudProcOverlay
    if not overlay then return procLayout end
    local adv = WarlockHudOptionsAdvanced(procLayout, b, "Advanced: overlay graphics", OverlayMode)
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
                onChange = Changed,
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
                onChange = Changed,
                icon = function()
                    local art = overlay.Layers(key)[1]
                    return overlay.ArtPath .. art.art, art.color[1], art.color[2], art.color[3]
                end,
                format = function(value) return "#" .. value end,
                get = Art,
                set = function(value) Profile().procArt[key] = value end },
            { type = "dropdown", text = "Colour", values = colorValues, onChange = Changed,
                get = function() return Profile().procArtColor[key] end,
                set = function(value) Profile().procArtColor[key] = value end })
        adv:Row(Offset("procArtX", "X", "X offset"), Offset("procArtY", "Y", "Y offset"))
        adv:Row({ type = "slider", text = "Scale %", min = 50, max = 200, step = 5, width = 140,
                onChange = Changed,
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
