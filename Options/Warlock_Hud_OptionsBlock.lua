-- HUD Block settings page: the mana bar, Target DoTs and Utility row as one
-- stacked unit. The cast bar comes from EllesmereUI.
-- Built by Options/Warlock_Hud_Options.lua.
WarlockHudOptionsBlock = {}

function WarlockHudOptionsBlock.Build(context)
    local Panel, Profile, MarkChanged = context.Panel, context.Profile, context.MarkChanged
    local bars = WarlockHudBars
    local UI = WarlockHudUI

    local panel = Panel("Grimoire - HUD Block")
    local b = UI.Builder(panel, -50)

    -- Bar looks restyle at once, without a HUD rebuild, so they also apply
    -- in combat.
    local function Restyle()
        if bars and bars.Attach then pcall(bars.Attach) end
        MarkChanged(false)
    end
    local function ManaOff() return Profile().manaBarEnabled == false end
    local function Mana(cfg) cfg.onChange = cfg.onChange or Restyle; cfg.hidden = cfg.hidden or ManaOff; return cfg end
    local function Offsets(xKey, yKey)
        return {
            { type = "slider", text = "X offset", key = xKey, default = 0, min = -50, max = 50, onChange = Restyle },
            { type = "slider", text = "Y offset", key = yKey, default = 0, min = -50, max = 50, onChange = Restyle },
        }
    end
    -- Text sizes left unset follow the bar height, as the bars draw them.
    local function AutoManaSize()
        local p = Profile()
        return math.max(9, math.min(16, ((p and p.manaBarHeight) or 9) + 3))
    end
    local function SizeSlider(text, key, auto, tooltip)
        return { type = "slider", text = text, min = 6, max = 24, tooltip = tooltip,
            get = function()
                local p = Profile()
                return p and p[key] or auto()
            end,
            set = function(value) Profile()[key] = value end,
            onChange = Restyle }
    end
    local function TextCog(title, sizeKey, xKey, yKey)
        local rows = { SizeSlider("Text size", sizeKey, AutoManaSize) }
        for _, row in ipairs(Offsets(xKey, yKey)) do rows[#rows + 1] = row end
        return { title = title, rows = rows }
    end

    b:Note("Mana bar, Target DoTs and Cooldowns stacked as one block. The cast bar comes from EllesmereUI. Move it by dragging Target DoTs in Edit Mode.")

    b:Section("Layout")
    b:Row(
        { type = "toggle", text = "Attach Cooldowns row", key = "hudBlockLinked", default = true,
          tooltip = "On: the Cooldowns row sits right under Target DoTs and moves with it. Off: the Cooldowns row has its own Edit Mode position again." },
        { type = "spacer" })

    b:Section("Icon sizes")
    -- One size each; the heights follow (DoTs 3:4, Cooldowns square) and
    -- can be set apart under Advanced.
    b:Row({ type = "slider", text = "Target DoT size", key = "mainSize", default = 48, min = 16, max = 96,
            tooltip = "Icon width; the height follows at 3:4 (Advanced sets it apart).",
            onChange = function()
                local p = Profile()
                p.mainHeight = math.floor(p.mainSize * 0.75 + 0.5)
                MarkChanged()
            end },
        { type = "slider", text = "Cooldown size", key = "cooldownSize", default = 24, min = 16, max = 64,
            tooltip = "Square icons (Advanced sets the height apart).",
            onChange = function()
                local p = Profile()
                p.cooldownHeight = p.cooldownSize
                MarkChanged()
            end })

    b:Section("Icon text")
    b:Row({ type = "slider", text = "Count size", key = "fontIconSize", default = 12, min = 8, max = 24,
            tooltip = "Stack counts, the shard count and the Soulstone label." },
        { type = "slider", text = "Countdown size", key = "fontTimerSize", default = 14, min = 8, max = 30,
          tooltip = "Countdown numbers on Target DoTs and Cooldown icons." })
    b:Row({ type = "font", text = "Font", key = "hudFontFace", global = true,
            tooltip = "Global follows the font on the General page." },
        { type = "spacer" })

    b:Section("Mana bar")
    b:Row(
        { type = "toggle", text = "Show mana bar", key = "manaBarEnabled", default = true,
          tooltip = "Forever hides your mana numbers in combat; the bar still fills from the hidden value.",
          swatch = { key = "manaBarColor", fallback = bars.DefaultManaColor, title = "Mana bar colour", onChange = Restyle },
          cog = { title = "Mana bar spacing", rows = {
              { type = "slider", text = "Gap above Target DoTs", key = "manaBarGap", default = 0,
                min = -5, max = 20, onChange = function() MarkChanged() end },
          } } },
        Mana({ type = "slider", text = "Height", key = "manaBarHeight", default = 9, min = 6, max = 30,
               onChange = function() MarkChanged() end }))
    b:Row(
        Mana({ type = "texture", text = "Bar texture", key = "manaBarTexture",
               colorKey = "manaBarColor", fallbackColor = bars.DefaultManaColor }),
        Mana({ type = "dropdown", text = "Mana text",
               values = {
                   { key = "none", label = "None" }, { key = "top", label = "Top edge" },
                   { key = "center", label = "Center" }, { key = "left", label = "Left" },
                   { key = "right", label = "Right" },
               },
               get = function()
                   local p = Profile()
                   if p.manaBarText == false then return "none" end
                   return p.manaBarTextPos or "top"
               end,
               set = function(value)
                   local p = Profile()
                   p.manaBarText = value ~= "none"
                   if value ~= "none" then p.manaBarTextPos = value end
               end,
               cog = TextCog("Mana text", "manaBarFontSize", "manaBarTextX", "manaBarTextY", 12) }))
    b:Row(Mana({ type = "font", text = "Font", key = "manaBarFontFace", global = true,
                 hidden = function() return ManaOff() or Profile().manaBarText == false end,
                 tooltip = "Font for the mana value. Global follows the font on the General page. Its size and position are in the Mana text cog." }),
          { type = "spacer" })

    -- Marks over EllesmereUI's (or the game's) cast bar while you channel.
    -- They are read live, so nothing needs a rebuild.
    local function Saved() MarkChanged(false) end
    local function TicksOff() return Profile().castTicks == false end
    b:Section("Cast bar ticks")
    b:Row(
        { type = "toggle", text = "Channel tick marks", key = "castTicks", default = true, onChange = Saved,
          tooltip = "A mark where each tick of Drain Life, Drain Soul, Drain Mana, Health Funnel, Hellfire, Rain of Fire and Wrack lands. Marks move in with pushback." },
        { type = "toggle", text = "Gold last tick", key = "castTicksGold", default = true, onChange = Saved,
          hidden = TicksOff, tooltip = "The last tick before the channel ends is wider and gold." })
    b:Row(
        { type = "toggle", text = "Wrack bonus ticks", key = "wrackBonus", default = true, onChange = Saved,
          tooltip = "While you channel Wrack, a mark for each extra tick of your Corruption, Siphon Life and Bane of Agony, in its colour. Yellow with ! when it lands too close to Wrack's end to be sure; a stub past the end shows ticks lost unless you recast in time." },
        { type = "toggle", text = "Wrack gaps", key = "wrackGaps", default = true, onChange = Saved,
          tooltip = "A band over each stretch of a global cooldown or more with no bonus tick, with the seconds left in it." })
    b:Row(
        { type = "toggle", text = "Nightfall over next gap", key = "wrackNightfall", default = true, onChange = Saved,
          tooltip = "While Shadow Bolt is instant, its icon sits over the next gap and that gap turns gold." },
        { type = "toggle", text = "Bonus tick count", key = "wrackCount", default = true, onChange = Saved,
          tooltip = "Landed / due by the bar, and in orange how many pushback cost." })
    b:Row(
        { type = "toggle", text = "Bane of Agony stages", key = "wrackAgonyStages", default = true, onChange = Saved,
          tooltip = "Each Bane of Agony bonus tick shows its stage, 1 to 3: it hits harder as it runs." },
        { type = "spacer" })
    b:Buttons({ { text = "Test Wrack", width = 120,
        tooltip = "Runs a 6 second sample Wrack, with a pushback hit, on a bar over your cast bar. Also /grimticks.",
        onClick = function() if WarlockHudCastTicks then WarlockHudCastTicks.Test() end end } })

    b:Buttons({
        UI.ResetButton("HUD Block", function()
            local p = Profile()
            p.hudBlockLinked = true
            p.manaBarEnabled, p.manaBarText, p.manaBarTextPos = true, true, nil
            p.manaBarTexture, p.manaBarColor, p.manaBarFontFace = nil, nil, nil
            p.hudFontFace, p.fontIconSize, p.fontTimerSize = nil, nil, nil
            for _, key in ipairs({ "manaBarFontSize", "manaBarTextX", "manaBarTextY", "manaBarGap",
                    "castTicks", "castTicksGold", "wrackBonus", "wrackGaps", "wrackNightfall",
                    "wrackCount", "wrackAgonyStages" }) do
                p[key] = nil
            end
            bars.ApplyReferenceLayout(p)
            MarkChanged()
        end),
    })
    local adv = WarlockHudOptionsAdvanced(panel, b)
    adv:Row({ type = "slider", text = "Target DoT height", key = "mainHeight", default = 36, min = 12, max = 96,
            tooltip = "Never taller than the icon is wide." },
        { type = "slider", text = "Cooldown height", key = "cooldownHeight", default = 24, min = 12, max = 64,
            tooltip = "Never taller than the icon is wide." })
    return panel
end
