-- HUD Block settings page: the mana bar, Target DoTs, Utility row and cast
-- bar as one stacked unit, laid out like EllesmereUI's Cast Bar page.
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
    local function CastOff() return Profile().castBarEnabled == false end
    local function Mana(cfg) cfg.onChange = cfg.onChange or Restyle; cfg.disabled = cfg.disabled or ManaOff; return cfg end
    local function Cast(cfg) cfg.onChange = cfg.onChange or Restyle; cfg.disabled = cfg.disabled or CastOff; return cfg end
    local function Offsets(xKey, yKey)
        return {
            { type = "slider", text = "X offset", key = xKey, default = 0, min = -50, max = 50, onChange = Restyle },
            { type = "slider", text = "Y offset", key = yKey, default = 0, min = -50, max = 50, onChange = Restyle },
        }
    end
    -- Text sizes left unset follow the bar height, as the bars draw them.
    local function AutoCastSize()
        local p = Profile()
        return math.max(8, math.min(16, ((p and p.castBarHeight) or 21) - 6))
    end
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
    local function TextCog(title, sizeKey, xKey, yKey, sizeDefault)
        local auto = sizeKey == "manaBarFontSize" and AutoManaSize or AutoCastSize
        local rows = { SizeSlider("Text size", sizeKey, auto) }
        for _, row in ipairs(Offsets(xKey, yKey)) do rows[#rows + 1] = row end
        return { title = title, rows = rows }
    end

    b:Note("Mana bar, Target DoTs, Utility row and cast bar stacked as one block. Move it by dragging Target DoTs in Edit Mode. Icon sizes are on Rows & Layout.")

    b:Section("Layout")
    b:Row(
        { type = "toggle", text = "Attach Utility row", key = "hudBlockLinked", default = true,
          tooltip = "On: the Utility row sits right under Target DoTs and moves with it. Off: the Utility row has its own Edit Mode position again." },
        { type = "button", text = "Reference layout", button = "Apply", width = 90,
          tooltip = "Sets every size from your Target DoT icon width to match the reference screenshot: DoT icons 3:4 tall, small square Utility icons, a thin mana bar and a cast bar two-thirds of an icon tall.",
          onClick = function()
              bars.ApplyReferenceLayout(Profile())
              MarkChanged()
          end })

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

    b:Section("Cast bar")
    b:Row(
        { type = "toggle", text = "Show cast bar", key = "castBarEnabled", default = true,
          tooltip = "Spell icon, name and time under the block. Blizzard's own cast bar is not changed.",
          swatch = { key = "castBarColor", fallback = bars.DefaultCastColor, title = "Cast bar colour", onChange = Restyle },
          cog = { title = "Cast bar spacing", rows = {
              { type = "slider", text = "Gap below the block", key = "castBarGap", default = 8,
                min = -5, max = 40, onChange = Restyle },
          } } },
        Cast({ type = "slider", text = "Height", key = "castBarHeight", default = 21, min = 10, max = 40 }))
    b:Row(
        Cast({ type = "color", text = "Cast colour", key = "castBarColor", fallback = bars.DefaultCastColor,
               tooltip = "Colour of the bar while you cast. Right-click the square for the default." }),
        Cast({ type = "color", text = "Channel colour", key = "castBarChannelColor", fallback = bars.DefaultCastColor,
               tooltip = "Colour of the bar while you channel (Drain Life, Hellfire...). Until you pick one, channels use the cast colour." }))
    b:Row(
        Cast({ type = "toggle", text = "Match block width", key = "castBarMatchWidth", default = true,
               tooltip = "On: the cast bar is as wide as Target DoTs. Off: use the Width setting." }),
        Cast({ type = "slider", text = "Width", key = "castBarWidth", default = 240, min = 80, max = 600,
               disabled = function() return CastOff() or Profile().castBarMatchWidth ~= false end }))
    b:Row(
        Cast({ type = "texture", text = "Bar texture", key = "castBarTexture",
               colorKey = "castBarColor", fallbackColor = bars.DefaultCastColor }),
        Cast({ type = "toggle", text = "Show spell icon", key = "castBarIcon", default = true }))
    b:Row(
        Cast({ type = "dropdown", text = "Spell text", key = "castBarSpellText", default = "left",
               values = {
                   { key = "none", label = "None" }, { key = "left", label = "Left" },
                   { key = "center", label = "Center" }, { key = "right", label = "Right" },
               },
               cog = TextCog("Spell text", "castBarFontSize", "castBarSpellTextX", "castBarSpellTextY", 14) }),
        Cast({ type = "dropdown", text = "Duration text", key = "castBarTimeText", default = "right",
               values = {
                   { key = "none", label = "None" }, { key = "right", label = "Right" },
                   { key = "left", label = "Left" },
               },
               cog = TextCog("Duration text", "castBarTimeFontSize", "castBarTimeTextX", "castBarTimeTextY", 14) }))
    b:Row(
        Cast({ type = "toggle", text = "Show total duration", key = "castBarTotalTime", default = true,
               tooltip = "On: elapsed / total (1.2 / 2.5). Off: time left (1.3)." }),
        Cast({ type = "font", text = "Font", key = "castBarFontFace", global = true,
               tooltip = "Font for the spell name, time and latency. Global follows the font on the General page." }))
    b:Row(
        Cast(SizeSlider("Spell text size", "castBarFontSize", AutoCastSize,
            "Size of the spell name. Until you change it, it follows the bar height.")),
        Cast(SizeSlider("Duration text size", "castBarTimeFontSize", AutoCastSize,
            "Size of the cast time. Until you change it, it follows the bar height.")))

    b:Section("Channel ticks")
    b:Row(
        Cast({ type = "toggle", text = "Show channel ticks", key = "castBarTicks", default = true,
               tooltip = "While you channel Drain Life, Drain Soul, Drain Mana, Health Funnel, Hellfire or Rain of Fire, a mark shows at each damage tick.",
               swatch = { key = "castBarTickColor", fallback = "ffffff", title = "Tick colour", onChange = Restyle } }),
        Cast({ type = "toggle", text = "Gold last tick", key = "castBarLastTick", default = true,
               tooltip = "The mark of the last tick before the channel ends is wider and gold: once the bar passes it, you can recast or move on without losing a tick.",
               disabled = function() return CastOff() or Profile().castBarTicks == false end }))

    b:Section("Latency")
    b:Row(
        Cast({ type = "toggle", text = "Latency overlay", key = "castBarLatency", default = true,
               tooltip = "Red end of the bar: your world latency. Pressing the next spell once the bar reaches the red part queues it without a gap." }),
        Cast({ type = "toggle", text = "Latency text", key = "castBarLatencyText", default = true,
               tooltip = "Your latency after the cast time, in brackets: 1.2 / 2.5 (45ms).",
               disabled = function() return CastOff() or Profile().castBarLatency == false end }))

    b:Buttons({
        { text = "Test cast bar", width = 130, onClick = function()
            if not (bars and bars.TestCast(2.5)) then
                print("|cffff7a7aWarlock HUD:|r The HUD must be built and the cast bar on to test it.")
            end
        end },
        { text = "Test channel", width = 120, onClick = function()
            if not (bars and bars.TestChannel and bars.TestChannel(5)) then
                print("|cffff7a7aWarlock HUD:|r The HUD must be built and the cast bar on to test it.")
            end
        end },
        UI.ResetButton("HUD Block", function()
            local p = Profile()
            p.hudBlockLinked = true
            p.manaBarEnabled, p.manaBarText, p.manaBarTextPos = true, true, nil
            p.castBarEnabled, p.castBarLatency, p.castBarLatencyText = true, true, true
            p.castBarMatchWidth, p.castBarWidth, p.castBarIcon, p.castBarTotalTime = true, 240, true, true
            p.castBarSpellText, p.castBarTimeText = nil, nil
            p.castBarTicks, p.castBarLastTick, p.castBarTickColor = true, true, nil
            p.castBarChannelColor = nil
            p.manaBarTexture, p.castBarTexture, p.manaBarColor, p.castBarColor = nil, nil, nil, nil
            p.manaBarFontFace, p.castBarFontFace = nil, nil
            for _, key in ipairs({ "manaBarFontSize", "castBarFontSize", "castBarTimeFontSize",
                "manaBarTextX", "manaBarTextY", "castBarSpellTextX", "castBarSpellTextY",
                "castBarTimeTextX", "castBarTimeTextY", "manaBarGap", "castBarGap" }) do
                p[key] = nil
            end
            bars.ApplyReferenceLayout(p)
            MarkChanged()
        end),
    })
    return panel
end
