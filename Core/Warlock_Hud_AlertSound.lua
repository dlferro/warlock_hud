-- Alert sounds: every Grimoire warning sound (Nightfall, buffs running out,
-- low mana, crowd control) plays through here, on the Master channel.
--
-- The game has no per-sound volume, and a Master-channel sound is only as
-- loud as the game's master volume. With "Louder alert sounds" on (Procs
-- page), Grimoire lifts the master volume to the alert volume you pick for
-- the moment the sound plays, and turns music, effects, ambience and dialog
-- down by the same ratio, so nothing but the alert gets louder. Your own
-- volumes come back a few seconds later. They are also put back at logout,
-- and on the next load if a /reload cut the restore short.
WarlockHudAlertSound = {}
local alert = WarlockHudAlertSound

local MASTER = "Sound_MasterVolume"
local OTHERS = { "Sound_SFXVolume", "Sound_MusicVolume", "Sound_AmbienceVolume", "Sound_DialogVolume" }
local HOLD = 3 -- seconds the alert volume stays up

local saved       -- the player's own volumes while the alert volume is up
local restoreAt = 0

local function Profile()
    return WarlockHudAPI and WarlockHudAPI.GetProfile and WarlockHudAPI.GetProfile()
end

local function Get(name)
    local getter = (C_CVar and C_CVar.GetCVar) or GetCVar
    if not getter then return nil end
    local ok, value = pcall(getter, name)
    return ok and tonumber(value) or nil
end

local function Set(name, value)
    local setter = (C_CVar and C_CVar.SetCVar) or SetCVar
    if not setter then return false end
    local ok = pcall(setter, name, string.format("%.4f", value))
    return ok
end

-- Puts the player's own volumes back.
local function Restore()
    if not saved then return end
    for name, value in pairs(saved) do Set(name, value) end
    saved = nil
    if WarlockHudDB then WarlockHudDB.alertSoundRestore = nil end
end
alert.Restore = Restore

-- The volume (0-1) alerts play at, or nil to leave the game's volume alone.
function alert.Target(p)
    p = p or Profile()
    if not p or p.alertLoud == false then return nil end
    return math.max(0.05, math.min(1, (tonumber(p.alertVolume) or 60) / 100))
end

local function Boost(target)
    if saved then return true end -- already up: just keep it up longer
    local master = Get(MASTER)
    if not master or master >= target or master <= 0 then return false end
    saved = { [MASTER] = master }
    for _, name in ipairs(OTHERS) do saved[name] = Get(name) end
    -- Written down first, so a /reload mid-alert still gets them back.
    if WarlockHudDB then
        local copy = {}
        for name, value in pairs(saved) do copy[name] = value end
        WarlockHudDB.alertSoundRestore = copy
    end
    if not Set(MASTER, target) then Restore() return false end
    local ratio = master / target
    for _, name in ipairs(OTHERS) do
        if saved[name] then Set(name, saved[name] * ratio) end
    end
    return true
end

local function ScheduleRestore()
    restoreAt = GetTime() + HOLD
    if not C_Timer then Restore() return end
    C_Timer.After(HOLD + 0.05, function()
        if saved and GetTime() >= restoreAt then Restore() end
    end)
end

-- Plays a sound kit (or sound ID) as an alert.
function alert.Play(kit)
    if not PlaySound or not kit then return end
    local target = alert.Target()
    local soundOn = Get("Sound_EnableAllSound")
    if target and soundOn ~= 0 and Boost(target) then ScheduleRestore() end
    pcall(PlaySound, kit, "Master")
end

-- The raid warning, the sound most alerts use.
function alert.RaidWarning()
    alert.Play((SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959)
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_LOGOUT")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGOUT" then
        Restore()
    elseif WarlockHudDB and type(WarlockHudDB.alertSoundRestore) == "table" then
        -- A /reload cut the last restore short.
        saved = WarlockHudDB.alertSoundRestore
        Restore()
    end
end)
