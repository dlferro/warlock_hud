-- HUD Block settings page: the mana bar, Target DoTs and Utility row as one
-- stacked unit. The cast bar comes from EllesmereUI.
-- Built by Options/Warlock_Hud_Options.lua.
WarlockHudOptionsBlock = {}

function WarlockHudOptionsBlock.Build(context)
    local Panel, Profile, MarkChanged = context.Panel, context.Profile, context.MarkChanged
    local bars = WarlockHudBars
    local UI = WarlockHudUI

    local panel = Panel("Warlock HUD - HUD Block")
    local b = UI.Builder(panel, -50)

    -- Bar looks restyle at once, without a HUD rebuild, so they also apply
    -- in combat.
    local function Restyle()
        if bars and bars.Attach then pcall(bars.Attach) end
        MarkChanged(false)
    end
    local function ManaOff() return Profile().manaBarEnabled == false end
    local function Mana(cfg) cfg.onChange = cfg.onChange or Restyle; cfg.disabled = cfg.disabled or ManaOff; return cfg end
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
        { type = "button", text = "Reference layout", button = "Apply", width = 90,
          tooltip = "Sets every size from your Target DoT icon width to match the reference screenshot: DoT icons 3:4 tall, small square Cooldown icons and a thin mana bar.",
          onClick = function()
              bars.ApplyReferenceLayout(Profile())
              MarkChanged()
          end })

    b:Section("Icon sizes")
    b:Row({ type = "slider", text = "Target DoT width", key = "mainSize", default = 48, min = 16, max = 96 },
        { type = "slider", text = "Target DoT height", key = "mainHeight", default = 36, min = 12, max = 96,
          tooltip = "Never taller than the icon is wide." })
    b:Row({ type = "slider", text = "Cooldown width", key = "cooldownSize", default = 24, min = 16, max = 64 },
        { type = "slider", text = "Cooldown height", key = "cooldownHeight", default = 24, min = 12, max = 64,
          tooltip = "Never taller than the icon is wide." })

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
                 tooltip = "Font for the mana value. Global follows the font on the General page." }),
          Mana(SizeSlider("Font size", "manaBarFontSize", AutoManaSize,
              "Size of the mana value. Until you change it, it follows the bar height.")))

    b:Buttons({
        UI.ResetButton("HUD Block", function()
            local p = Profile()
            p.hudBlockLinked = true
            p.manaBarEnabled, p.manaBarText, p.manaBarTextPos = true, true, nil
            p.manaBarTexture, p.manaBarColor, p.manaBarFontFace = nil, nil, nil
            p.hudFontFace, p.fontIconSize, p.fontTimerSize = nil, nil, nil
            for _, key in ipairs({ "manaBarFontSize", "manaBarTextX", "manaBarTextY", "manaBarGap" }) do
                p[key] = nil
            end
            bars.ApplyReferenceLayout(p)
            MarkChanged()
        end),
    })
    return panel
end
