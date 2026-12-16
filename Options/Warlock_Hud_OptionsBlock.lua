-- HUD Block settings page: the mana bar, Target DoTs and Utility row as one
-- stacked unit. The cast bar has its own page (Warlock_Hud_OptionsCastBar.lua).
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

    b:Note("Mana bar, Target DoTs and Cooldowns stacked as one block. Move it by dragging Target DoTs in Edit Mode or /grim move. The cast bar and its ticks are on the Cast Bar page, Wrack on the Wrack page.")

    b:Section("Layout")
    b:Row(
        { type = "toggle", text = "Attach Cooldowns row", key = "hudBlockLinked", default = true,
          tooltip = "On: the Cooldowns row sits right under Target DoTs and moves with it. Off: the Cooldowns row has its own position again (move it with /grim move or Edit Mode)." },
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

    b:Buttons({
        { text = "Cast Bar settings", width = 150,
          tooltip = "Grimoire's cast bar and its channel ticks. The Wrack guide has its own page.",
          onClick = function() WarlockHudSettingsWindow.Open("castbar") end },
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
    local adv = WarlockHudOptionsAdvanced(panel, b)
    adv:Row({ type = "slider", text = "Target DoT height", key = "mainHeight", default = 36, min = 12, max = 96,
            tooltip = "Never taller than the icon is wide." },
        { type = "slider", text = "Cooldown height", key = "cooldownHeight", default = 24, min = 12, max = 64,
            tooltip = "Never taller than the icon is wide." })
    return panel
end
