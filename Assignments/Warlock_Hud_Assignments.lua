-- Group assignments are deliberately temporary. Only personal display settings persist.
local api = WarlockHudAPI
local PREFIX = "WHUD_ASSIGN"
local TYPES = {
    curse = {
        { "NONE", "None" }, { "ELEMENTS", "Elements" },
        { "RECKLESSNESS", "Recklessness" }, { "WEAKNESS", "Weakness" },
        { "TONGUES", "Tongues" }, { "EXHAUSTION", "Exhaustion" },
    },
    bane = {
        { "NONE", "None" }, { "DOOM", "Doom" },
        { "AGONY", "Agony" }, { "HAVOC", "Havoc" },
    },
    control = { { "NONE", "None" } },
}
local RAID_ICONS = { "Star", "Circle", "Diamond", "Triangle",
    "Moon", "Square", "Cross", "Skull" }
for index, icon in ipairs(RAID_ICONS) do
    TYPES.control[#TYPES.control + 1] = { "ICON_" .. index, icon }
end
local SPELL_NAMES = {
    curse = {
        ELEMENTS = "Curse of the Elements", RECKLESSNESS = "Curse of Recklessness",
        WEAKNESS = "Curse of Weakness", TONGUES = "Curse of Tongues",
        EXHAUSTION = "Curse of Exhaustion",
    },
    bane = {
        DOOM = "Bane of Doom", AGONY = "Bane of Agony", HAVOC = "Bane of Havoc",
    },
}
local byGUID, roster, rosterByName, members = {}, {}, {}, {}
local assignments = {}
local wasGrouped = false
local pendingSnapshot
local requestAt, lastRequestAt, lastSnapshotAt = 0, -100, 0
local revision = 0
local requestRevision = 0
local registered = false
local lastCastGUID, lastCastID
local window, rowsFrame, compactRowsFrame, statusText, enableCheck, warningCheck
local rows, compactRows = {}, {}
local FULL_WIDTH, PREVIOUS_FULL_WIDTH, COMPACT_WIDTH = 930, 995, 340
local MAX_FULL_WIDTH, MAX_FULL_HEIGHT = 1200, 900
local NAME_COLUMN_WIDTH, ASSIGNMENT_COLUMN_WIDTH = 150, 180
local COLUMN_X = { curse = 165, bane = 345, control = 525, soulstone = 705 }
local events = CreateFrame("Frame")

local function SyncTrace(message)
    if WarlockHudTraceAssignment then
        WarlockHudTraceAssignment("SYNC", message)
    end
end

function WarlockHudAssignmentTraceState()
    if not WarlockHudTraceAssignment then return end
    WarlockHudTraceAssignment("STATE", "registered=" .. tostring(registered)
        .. " grouped=" .. tostring(wasGrouped) .. " revision=" .. revision
        .. " requestRevision=" .. requestRevision
        .. " requestAt=" .. requestAt
        .. " pending=" .. tostring(pendingSnapshot ~= nil), true)
    for _, row in ipairs(roster) do
        local state = assignments[row.guid] or {}
        WarlockHudTraceAssignment("STATE", row.name .. " " .. row.guid
            .. " curse=" .. tostring(state.curse or "NONE")
            .. " bane=" .. tostring(state.bane or "NONE")
            .. " control=" .. tostring(state.control or "NONE")
            .. " soulstone=" .. tostring(state.soulstone or "NONE"), true)
    end
    local target = WarlockHudSoulstoneAssignmentTarget()
    if WarlockHudSoulstoneAuraTraceState then
        WarlockHudSoulstoneAuraTraceState(target)
    end
    if WarlockHudSoulstoneWarningTraceState then
        WarlockHudSoulstoneWarningTraceState()
    end
end

local function Public(value)
    return value ~= nil and (not issecretvalue or not issecretvalue(value))
end

local function Say(message)
    print("|cff9482c9Grimoire:|r " .. message)
end

local function Profile()
    return api.GetProfile()
end

local function Enabled()
    local profile = Profile()
    return profile and api.IsAddonEnabled()
        and profile.assignmentsEnabled ~= false
end

local function NameKey(name)
    -- Forever can report the same sender with spaces where UnitName uses hyphens.
    return type(name) == "string" and name:lower():gsub("[%s%-]+", "") or nil
end

local function FullName(unit)
    local name, realm = UnitName(unit)
    if not Public(name) or type(name) ~= "string" then return nil end
    if Public(realm) and realm ~= "" then return name .. "-" .. realm end
    return name
end

local function DisplayName(name)
    return name and name:gsub("%-", " ") or "Unassigned"
end

local function AddRosterUnit(unit)
    local exists = UnitExists(unit)
    if not Public(exists) or not exists then return end
    local guid = UnitGUID(unit)
    local _, class = UnitClass(unit)
    local name = FullName(unit)
    if not Public(guid) or not Public(class)
        or not name or byGUID[guid] then return end
    local row = { guid = guid, name = name, unit = unit, class = class }
    byGUID[guid] = row
    members[#members + 1] = row
    if class == "WARLOCK" then roster[#roster + 1] = row end
    local full = NameKey(name)
    rosterByName[full] = row
    local short = NameKey(name:match("^[^-]+"))
    if rosterByName[short] == nil then
        rosterByName[short] = row
    elseif rosterByName[short] ~= row then
        rosterByName[short] = false
    end
end

local function RefreshRoster()
    local grouped = IsInGroup()
    local disbanded = wasGrouped and not grouped
    byGUID, roster, rosterByName, members = {}, {}, {}, {}
    AddRosterUnit("player")
    local raid = IsInRaid()
    local count = raid and GetNumGroupMembers()
        or (grouped and GetNumSubgroupMembers() or 0)
    for index = 1, count do
        AddRosterUnit((raid and "raid" or "party") .. index)
    end
    if disbanded then
        assignments, pendingSnapshot = {}, nil
    else
        for guid in pairs(assignments) do
            if not byGUID[guid] or byGUID[guid].class ~= "WARLOCK" then
                assignments[guid] = nil
            elseif assignments[guid].soulstone
                and assignments[guid].soulstone ~= "NONE"
                and not byGUID[assignments[guid].soulstone] then
                assignments[guid].soulstone = "NONE"
                assignments[guid].soulstoneBy = nil
            end
        end
    end
    wasGrouped = grouped
    table.sort(roster, function(a, b)
        if a.unit == "player" then return true end
        if b.unit == "player" then return false end
        return a.name < b.name
    end)
    table.sort(members, function(a, b)
        if a.unit == "player" then return true end
        if b.unit == "player" then return false end
        return a.name < b.name
    end)
    SyncTrace("roster grouped=" .. tostring(grouped) .. " warlocks="
        .. #roster .. " disbanded=" .. tostring(disbanded))
    return disbanded
end

local function SenderRow(sender)
    local key = NameKey(sender)
    local row = key and rosterByName[key]
    if row then return row end
    local short = key and key:match("^[^-]+")
    return short and rosterByName[short] or nil
end

local function OwnRow()
    local guid = UnitGUID("player")
    return Public(guid) and byGUID[guid] or nil
end

local function Channel()
    if LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then
        return "INSTANCE_CHAT"
    end
    if IsInRaid() then return "RAID" end
    if IsInGroup() then return "PARTY" end
    return nil
end

local function Send(parts)
    if not registered or not Enabled() then
        SyncTrace("send " .. tostring(parts[2]) .. " blocked registered="
            .. tostring(registered) .. " enabled=" .. tostring(Enabled()))
        return false
    end
    local channel = Channel()
    if not channel then
        SyncTrace("send " .. tostring(parts[2]) .. " blocked no channel")
        return false
    end
    local payload = table.concat(parts, "|")
    if #payload > 240 then
        SyncTrace("send " .. tostring(parts[2]) .. " blocked length=" .. #payload)
        return false
    end
    local ok, result = pcall(C_ChatInfo.SendAddonMessage, PREFIX, payload, channel)
    SyncTrace("send " .. tostring(parts[2]) .. " " .. channel
        .. " bytes=" .. #payload .. " ok=" .. tostring(ok and result ~= false))
    return ok and result ~= false
end

local function ValidKey(category, key)
    if category == "soulstone" then
        return key == "NONE" or (type(key) == "string" and byGUID[key] ~= nil)
    end
    if not TYPES[category] then return false end
    for _, choice in ipairs(TYPES[category]) do
        if choice[1] == key then return true end
    end
    return false
end

local function ControlKey(key)
    local index = type(key) == "string"
        and (key:match("^FEAR_(%d+)$")
            or key:match("^BANISH_(%d+)$"))
    if index then return "ICON_" .. index end
    return key
end

local function SaveAssignmentCache()
    local own = OwnRow()
    local db = api.GetDB and api.GetDB() or WarlockHudDB
    if not own or type(db) ~= "table" then return end
    local entries = {}
    for guid, state in pairs(assignments) do
        if byGUID[guid] and byGUID[guid].class == "WARLOCK" then
            entries[guid] = {
                curse = state.curse, bane = state.bane,
                control = state.control,
                soulstone = ValidKey("soulstone", state.soulstone) and state.soulstone or nil,
                curseBy = state.curseBy, baneBy = state.baneBy,
                controlBy = state.controlBy,
                soulstoneBy = state.soulstoneBy,
            }
        end
    end
    db.assignmentCache = { owner = own.guid, entries = entries }
end

local function RestoreAssignmentCache()
    local own = OwnRow()
    local db = api.GetDB and api.GetDB() or WarlockHudDB
    local cache = type(db) == "table" and db.assignmentCache
    if not own or type(cache) ~= "table" or cache.owner ~= own.guid
        or type(cache.entries) ~= "table" then return end
    for guid, state in pairs(cache.entries) do
        if byGUID[guid] and byGUID[guid].class == "WARLOCK"
            and type(state) == "table" then
            local restored = {}
            for _, category in ipairs({ "curse", "bane", "control", "soulstone" }) do
                local key = category == "control"
                    and ControlKey(state[category]) or state[category]
                if ValidKey(category, key) then
                    restored[category] = key
                    local author = state[category .. "By"]
                    if key ~= "NONE" and byGUID[author] then
                        restored[category .. "By"] = author
                    end
                end
            end
            if next(restored) then assignments[guid] = restored end
        end
    end
end

local function AssignedSpell(category, key)
    local name = SPELL_NAMES[category] and SPELL_NAMES[category][key]
    if not name then return nil end
    for _, spell in ipairs(api.Spells) do
        if spell.name == name then return spell end
    end
end

local function Known(spell)
    local checker = C_SpellBook and C_SpellBook.IsSpellKnown or IsPlayerSpell
    if not spell or not checker then return false end
    for _, id in ipairs(spell.ids) do
        local ok, known = pcall(checker, id)
        if ok and Public(known) and known then return true end
    end
    local resolver = C_Spell and C_Spell.GetSpellIDForSpellIdentifier
    if resolver then
        local ok, id = pcall(resolver, spell.name)
        if ok and Public(id) and id then
            local knownOK, known = pcall(checker, id)
            if knownOK and Public(known) and known then return true end
        end
    end
    return false
end

function WarlockHudAssignmentSpell(category)
    if not Enabled() then return nil end
    local own = OwnRow()
    local state = own and assignments[own.guid]
    local key = state and state[category]
    if not key or key == "NONE" then return nil end
    return AssignedSpell(category, key)
end

-- Your own assignment key for a category, such as "ELEMENTS", or "NONE".
function WarlockHudAssignmentKey(category)
    if not Enabled() then return "NONE" end
    local own = OwnRow()
    local state = own and assignments[own.guid]
    return state and state[category] or "NONE"
end

function WarlockHudSoulstoneAssignmentTarget()
    if not Enabled() then return nil end
    local own = OwnRow()
    local state = own and assignments[own.guid]
    local target = state and state.soulstone
    return target ~= "NONE" and target or nil
end

local function ClearWarning(category)
    if WarlockHudFlashAssignmentSlot then
        WarlockHudFlashAssignmentSlot(category, false)
    end
end

local function Changed(clearWarning)
    revision = revision + 1
    SyncTrace("state revision=" .. revision)
    SaveAssignmentCache()
    if clearWarning ~= false then ClearWarning() end
    if WarlockHudRefreshAssignmentIcons then WarlockHudRefreshAssignmentIcons() end
    if WarlockHudRefreshAssignedSoulstones then WarlockHudRefreshAssignedSoulstones() end
    if window and window:IsShown() and window.Refresh then window:Refresh() end
end

local function SetAssignment(guid, category, key, by)
    if category == "control" then key = ControlKey(key) end
    if not byGUID[guid] or byGUID[guid].class ~= "WARLOCK"
        or not ValidKey(category, key) then
        SyncTrace("SET rejected unknown member or key " .. tostring(category)
            .. "=" .. tostring(key))
        return false
    end
    local state = assignments[guid] or {}
    state[category] = key
    state[category .. "By"] = key ~= "NONE" and by or nil
    assignments[guid] = state
    SyncTrace("SET accepted " .. tostring(guid) .. " " .. category .. "=" .. key)
    Changed()
    return true
end

local function ClearAllAssignments()
    if not Enabled() or not OwnRow() then return end
    assignments, pendingSnapshot = {}, nil
    SyncTrace("CLEAR all assignments for " .. #roster .. " Warlocks")
    Changed()
    -- SET NONE keeps clients on the existing V1 protocol in sync.
    local own = OwnRow()
    for _, row in ipairs(roster) do
        Send({ "V1", "SET", row.guid, "curse", "NONE", own.guid })
        Send({ "V1", "SET", row.guid, "bane", "NONE", own.guid })
        Send({ "V1", "SET", row.guid, "control", "NONE", own.guid })
        Send({ "V1", "SET", row.guid, "soulstone", "NONE", own.guid })
    end
end

local function RequestSnapshot()
    local enabled, channel, own = Enabled(), Channel(), OwnRow()
    if not enabled or not channel or not own then
        SyncTrace("REQ skipped enabled=" .. tostring(enabled)
            .. " channel=" .. tostring(channel)
            .. " ownRow=" .. tostring(own ~= nil))
        return
    end
    local now = GetTime()
    if now - lastRequestAt < 2 then
        SyncTrace("REQ throttled age=" .. tostring(now - lastRequestAt))
        return
    end
    lastRequestAt, requestAt, requestRevision = now, now, revision
    SyncTrace("REQ start revision=" .. revision)
    Send({ "V1", "REQ", own.guid })
end

local function Snapshot()
    local own = OwnRow()
    if not own or not Channel() then
        SyncTrace("snapshot skipped no player or channel")
        return
    end
    local nonce = tostring(math.floor(GetTime() * 1000))
    if not Send({ "V1", "BEGIN", nonce, own.guid }) then return end
    local rows = 0
    for _, row in ipairs(roster) do
        local state = assignments[row.guid]
        if state and (state.curse or state.bane or state.control
            or state.soulstone) then
            rows = rows + 1
            Send({ "V1", "ROW", nonce, row.guid,
                state.curse or "NONE", state.bane or "NONE",
                state.curseBy or "0", state.baneBy or "0" })
            if state.soulstone and state.soulstone ~= "NONE" then
                Send({ "V1", "STONE", nonce, row.guid,
                    state.soulstone, state.soulstoneBy or "0" })
            end
            if state.control and state.control ~= "NONE" then
                Send({ "V1", "CONTROL", nonce, row.guid,
                    state.control, state.controlBy or "0" })
            end
        end
    end
    Send({ "V1", "END", nonce, own.guid })
    SyncTrace("snapshot sent nonce=" .. nonce .. " rows=" .. rows)
end

local function Fields(payload)
    if type(payload) ~= "string" or #payload > 240 then return nil end
    local fields = {}
    for field in (payload .. "|"):gmatch("(.-)|") do
        fields[#fields + 1] = field
        if #fields > 9 then return nil end
    end
    if fields[1] ~= "V1" then return nil end
    return fields
end

local function Receive(payload, sender)
    local fields = Fields(payload)
    local from = SenderRow(sender)
    if not fields or not from or not Enabled() then
        SyncTrace("receive rejected sender=" .. tostring(sender)
            .. " fields=" .. tostring(fields ~= nil)
            .. " rosterMatch=" .. tostring(from ~= nil)
            .. " enabled=" .. tostring(Enabled()))
        return
    end
    local action = fields[2]
    SyncTrace("receive " .. tostring(action) .. " from=" .. tostring(sender)
        .. " fields=" .. #fields)
    if action == "REQ" then
        if #fields ~= 3 or fields[3] ~= from.guid then
            SyncTrace("REQ rejected sender GUID mismatch")
            return
        end
        if not OwnRow() or not next(assignments) then
            SyncTrace("REQ ignored: no local assignments")
            return
        end
        local seen = lastSnapshotAt
        if C_Timer and C_Timer.After then
            C_Timer.After(0.4, function()
                if lastSnapshotAt == seen and byGUID[from.guid] then
                    Snapshot()
                else
                    SyncTrace("REQ response suppressed by newer snapshot or roster")
                end
            end)
        else
            SyncTrace("REQ cannot respond: timer unavailable")
        end
    elseif action == "SET" then
        if #fields ~= 6 or fields[6] ~= from.guid then
            SyncTrace("SET rejected sender GUID mismatch")
            return
        end
        SetAssignment(fields[3], fields[4], fields[5], from.guid)
    elseif action == "BEGIN" then
        if #fields ~= 4 or fields[4] ~= from.guid
            or #fields[3] > 20 or not fields[3]:match("^%d+$")
            or requestAt == 0 or GetTime() - requestAt > 8
            or revision ~= requestRevision then
            SyncTrace("BEGIN rejected requestAge="
                .. tostring(requestAt > 0 and GetTime() - requestAt or "none")
                .. " revision=" .. revision .. "/" .. requestRevision)
            return
        end
        pendingSnapshot = { nonce = fields[3], sender = from.guid,
            rows = {}, revision = revision }
        SyncTrace("BEGIN accepted nonce=" .. fields[3])
    elseif action == "ROW" then
        local pending = pendingSnapshot
        if #fields ~= 8 or not pending or pending.sender ~= from.guid
            or pending.nonce ~= fields[3] or not byGUID[fields[4]]
            or byGUID[fields[4]].class ~= "WARLOCK"
            or not ValidKey("curse", fields[5]) or not ValidKey("bane", fields[6])
            or (fields[7] ~= "0" and not byGUID[fields[7]])
            or (fields[8] ~= "0" and not byGUID[fields[8]]) then
            SyncTrace("ROW rejected pending=" .. tostring(pending ~= nil))
            return
        end
        local extra = pending.rows[fields[4]] or {}
        pending.rows[fields[4]] = {
            curse = fields[5], bane = fields[6],
            curseBy = fields[7] ~= "0" and fields[7] or nil,
            baneBy = fields[8] ~= "0" and fields[8] or nil,
            soulstone = extra.soulstone, soulstoneBy = extra.soulstoneBy,
            control = extra.control, controlBy = extra.controlBy,
        }
        SyncTrace("ROW accepted member=" .. fields[4])
    elseif action == "STONE" then
        local pending = pendingSnapshot
        if #fields ~= 6 or not pending or pending.sender ~= from.guid
            or pending.nonce ~= fields[3] or not byGUID[fields[4]]
            or byGUID[fields[4]].class ~= "WARLOCK"
            or not ValidKey("soulstone", fields[5])
            or (fields[6] ~= "0" and not byGUID[fields[6]]) then
            SyncTrace("STONE rejected pending=" .. tostring(pending ~= nil))
            return
        end
        local state = pending.rows[fields[4]] or {}
        state.soulstone = fields[5]
        state.soulstoneBy = fields[6] ~= "0" and fields[6] or nil
        pending.rows[fields[4]] = state
    elseif action == "CONTROL" then
        local pending = pendingSnapshot
        if #fields ~= 6 or not pending or pending.sender ~= from.guid
            or pending.nonce ~= fields[3] or not byGUID[fields[4]]
            or byGUID[fields[4]].class ~= "WARLOCK"
            or not ValidKey("control", ControlKey(fields[5]))
            or (fields[6] ~= "0" and not byGUID[fields[6]]) then
            SyncTrace("CONTROL rejected pending=" .. tostring(pending ~= nil))
            return
        end
        local state = pending.rows[fields[4]] or {}
        state.control = ControlKey(fields[5])
        state.controlBy = fields[6] ~= "0" and fields[6] or nil
        pending.rows[fields[4]] = state
    elseif action == "END" then
        local pending = pendingSnapshot
        if #fields ~= 4 or not pending or pending.sender ~= from.guid
            or pending.nonce ~= fields[3] or fields[4] ~= from.guid then
            SyncTrace("END rejected pending=" .. tostring(pending ~= nil))
            return
        end
        pendingSnapshot = nil
        if pending.revision ~= revision or revision ~= requestRevision then
            SyncTrace("END rejected revision=" .. revision .. "/"
                .. pending.revision .. "/" .. requestRevision)
            return
        end
        assignments = pending.rows
        lastSnapshotAt = GetTime()
        requestAt = 0
        local rows = 0
        for _ in pairs(assignments) do rows = rows + 1 end
        SyncTrace("END applied rows=" .. rows .. " from=" .. tostring(sender))
        Changed()
    else
        SyncTrace("unknown action=" .. tostring(action))
    end
end

function WarlockHudSetAssignment(guid, category, key)
    local own = OwnRow()
    if not Enabled() or not own then return end
    if SetAssignment(guid, category, key, own.guid) then
        Send({ "V1", "SET", guid, category, key, own.guid })
    end
end

local function Label(category, key)
    if category == "soulstone" then
        return byGUID[key] and DisplayName(byGUID[key].name) or "None"
    end
    for _, choice in ipairs(TYPES[category]) do
        if choice[1] == key then return choice[2] end
    end
    return "None"
end

local function WarningForCast(spellID, castGUID)
    if not Public(spellID) or type(spellID) ~= "number" then return end
    local profile = Profile()
    if not Enabled() or not profile or profile.assignmentWarnings == false then return end
    if Public(castGUID) and castGUID == lastCastGUID and spellID == lastCastID then return end
    lastCastGUID, lastCastID = Public(castGUID) and castGUID or nil, spellID
    local own = OwnRow()
    local state = own and assignments[own.guid]
    if not state then return end
    for category, names in pairs(SPELL_NAMES) do
        for key, name in pairs(names) do
            local spell = AssignedSpell(category, key)
            if spell then
                local matched = false
                for _, id in ipairs(spell.ids) do
                    if id == spellID then matched = true; break end
                end
                if not matched and C_Spell
                    and C_Spell.GetSpellIDForSpellIdentifier then
                    local ok, currentID = pcall(
                        C_Spell.GetSpellIDForSpellIdentifier, name)
                    matched = ok and Public(currentID) and currentID == spellID
                end
                if matched then
                    local expected = state[category]
                    if expected and expected ~= "NONE" then
                        ClearWarning(category)
                        if expected ~= key then
                            Say("Assigned " .. category .. ": " .. Label(category, expected)
                                .. "; you cast " .. Label(category, key) .. ".")
                            if WarlockHudFlashAssignmentSlot then
                                WarlockHudFlashAssignmentSlot(category, true)
                            end
                        end
                    end
                    return
                end
            end
        end
    end
end

local function PlayerStatus()
    local own = OwnRow()
    local state = own and assignments[own.guid]
    local messages = {}
    if not Enabled() then return "Assignments are disabled for this profile." end
    for category, names in pairs(SPELL_NAMES) do
        local key = state and state[category]
        if key and key ~= "NONE" then
            local spell = AssignedSpell(category, key)
            if not Known(spell) then
                messages[#messages + 1] = Label(category, key) .. ": Not known"
            elseif not WarlockHudSpecAuras.Tracked(Profile(), spell.name) then
                messages[#messages + 1] = Label(category, key) .. ": aura tracking disabled"
            end
        end
    end
    if #messages > 0 then return table.concat(messages, "  |  ") end
    if not Channel() then return "Solo choices are saved for this character." end
    if not registered then return "Group sync is unavailable on this client." end
    return "Any group member using Grimoire can edit assignments."
end

local function NewButton(parent, label, width, x, y, handler)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width, 23)
    button:SetPoint("TOPLEFT", x, y)
    button:SetText(label)
    button:SetScript("OnClick", handler)
    return button
end

local function NewDrop(parent, category, x)
    local drop = CreateFrame("Frame", nil, parent, "UIDropDownMenuTemplate")
    WarlockHudWindowChrome.TintDropdown(drop)
    drop:SetPoint("TOPLEFT", x, 3)
    UIDropDownMenu_SetWidth(drop, 145)
    UIDropDownMenu_Initialize(drop, function(_, level)
        if (level or 1) ~= 1 then return end
        local choices = TYPES[category]
        if category == "soulstone" then
            choices = { { "NONE", "None" } }
            for _, member in ipairs(members) do
                choices[#choices + 1] = { member.guid, DisplayName(member.name) }
            end
        end
        for _, choice in ipairs(choices) do
            local info = UIDropDownMenu_CreateInfo()
            info.text = choice[2]
            info.checked = drop.key == choice[1]
            info.func = function() WarlockHudSetAssignment(parent.guid, category, choice[1]) end
            UIDropDownMenu_AddButton(info, level)
        end
    end)
    return drop
end

local function NewRow(index)
    local row = CreateFrame("Frame", nil, rowsFrame)
    row:SetSize(FULL_WIDTH - 45, 58)
    row:SetPoint("TOPLEFT", 0, -(index - 1) * 59)
    row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    row.name:SetPoint("TOPLEFT", 4, -4)
    row.name:SetWidth(NAME_COLUMN_WIDTH)
    row.name:SetJustifyH("LEFT")
    row.highlight = row:CreateTexture(nil, "BACKGROUND")
    row.highlight:SetAllPoints(row)
    row.highlight:SetColorTexture(0.35, 0.3, 0.55, 0.25)
    row.by = {}
    for category, x in pairs(COLUMN_X) do
        local author = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        author:SetPoint("TOPLEFT", row, "TOPLEFT", x + 20, -31)
        author:SetWidth(ASSIGNMENT_COLUMN_WIDTH)
        author:SetHeight(20)
        author:SetJustifyH("LEFT")
        row.by[category] = author
    end
    row.curse = NewDrop(row, "curse", COLUMN_X.curse)
    row.bane = NewDrop(row, "bane", COLUMN_X.bane)
    row.control = NewDrop(row, "control", COLUMN_X.control)
    row.soulstone = NewDrop(row, "soulstone", COLUMN_X.soulstone)
    rows[index] = row
    return row
end

local function SpellTexture(category, key)
    if not key or key == "NONE" then return nil end
    local spell = AssignedSpell(category, key)
    local identifier = spell and spell.ids and spell.ids[1]
        or (SPELL_NAMES[category] and SPELL_NAMES[category][key])
    if not identifier or not C_Spell or not C_Spell.GetSpellTexture then return nil end
    local ok, texture = pcall(C_Spell.GetSpellTexture, identifier)
    return ok and Public(texture) and texture or nil
end

local function NewCompactRow(index)
    local row = CreateFrame("Frame", nil, compactRowsFrame)
    row:SetSize(COMPACT_WIDTH - 20, 22)
    row:SetPoint("TOPLEFT", 0, -(index - 1) * 23)
    row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.name:SetPoint("LEFT", 4, 0)
    row.name:SetWidth(92)
    row.name:SetJustifyH("LEFT")
    row.icons = {}
    local compactCenters = { curse = 136, bane = 184,
        control = 232, soulstone = 286 }
    for category, centerX in pairs(compactCenters) do
        local iconCategory = category
        local icon = CreateFrame("Frame", nil, row)
        icon:SetSize(18, 18)
        icon:SetPoint("CENTER", row, "LEFT", centerX - 10, 0)
        icon.texture = icon:CreateTexture(nil, "ARTWORK")
        icon.texture:SetAllPoints(icon)
        icon.texture:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        icon.text = icon:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        icon.text:SetPoint("CENTER")
        icon.text:SetText("—")
        icon:EnableMouse(true)
        icon:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            local title = iconCategory == "curse" and "Curse: "
                or iconCategory == "bane" and "Bane: "
                or iconCategory == "control" and "Control: "
                or "Soulstone: "
            GameTooltip:SetText(title .. Label(iconCategory, self.key or "NONE"))
            if iconCategory == "soulstone" and self.key ~= "NONE" then
                local status = WarlockHudSoulstoneAuraStatus
                    and WarlockHudSoulstoneAuraStatus(self.key)
                GameTooltip:AddLine(status == true and "Soulstone active"
                    or status == false and "Soulstone missing" or "Soulstone status unknown")
            end
            GameTooltip:Show()
        end)
        icon:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row.icons[iconCategory] = icon
    end
    compactRows[index] = row
    return row
end

local function MinimumFullHeight()
    return math.max(420, 200 + #roster * 59)
end

local function ApplyWindowMode()
    local profile = Profile()
    local compact = profile.assignmentWindowCompact == true
    window:SetResizable(not compact)
    rowsFrame:SetShown(not compact)
    compactRowsFrame:SetShown(compact)
    window.fullControls:SetShown(not compact)
    window.clearAssignments:SetShown(not compact)
    window.title:ClearAllPoints()
    if compact then
        window.title:SetWidth(COMPACT_WIDTH - 48)
        window.title:SetJustifyH("LEFT")
        window.title:SetPoint("TOPLEFT", window, "TOPLEFT", 9, -8)
    else
        window.title:SetWidth(math.max(1, window:GetWidth() - 48))
        window.title:SetJustifyH("LEFT")
        window.title:SetPoint("TOPLEFT", window, "TOPLEFT", 9, -8)
    end
    window.toggle:SetText(compact and "Expand" or "Compact")
    window.toggle:ClearAllPoints()
    window.clearAssignments:ClearAllPoints()
    if compact then
        window.toggle:SetPoint("BOTTOMRIGHT", -12, 10)
        window:SetSize(COMPACT_WIDTH, 102 + #roster * 23)
    else
        window.toggle:SetPoint("BOTTOMRIGHT", -30, 10)
        window.clearAssignments:SetPoint("BOTTOMLEFT", 335, 10)
        local savedWidth = profile.assignmentWindowWidth
        if savedWidth and math.abs(savedWidth - PREVIOUS_FULL_WIDTH) < 1 then
            savedWidth = nil
        end
        local width = math.max(FULL_WIDTH, savedWidth or FULL_WIDTH)
        width = math.min(MAX_FULL_WIDTH, width)
        local maxHeight = math.max(MAX_FULL_HEIGHT, MinimumFullHeight())
        local height = math.max(MinimumFullHeight(),
            profile.assignmentWindowHeight or MinimumFullHeight())
        height = math.min(maxHeight, height)
        if window.SetResizeBounds then
            window:SetResizeBounds(FULL_WIDTH, MinimumFullHeight(),
                MAX_FULL_WIDTH, maxHeight)
        elseif window.SetMinResize then
            window:SetMinResize(FULL_WIDTH, MinimumFullHeight())
            if window.SetMaxResize then
                window:SetMaxResize(MAX_FULL_WIDTH, maxHeight)
            end
        end
        window:SetSize(width, height)
        window.resizeGrip:Show()
    end
    window.resizeGrip:SetShown(not compact)
end

local function RefreshWindow()
    if not window then return end
    local own = OwnRow()
    local canEdit = own and Enabled()
    statusText:SetText(PlayerStatus())
    enableCheck:SetChecked(Enabled())
    warningCheck:SetChecked(Profile().assignmentWarnings ~= false)
    window.clearAssignments:SetEnabled(canEdit and true or false)
    for index, member in ipairs(roster) do
        local row = rows[index] or NewRow(index)
        row.guid = member.guid
        local state = assignments[member.guid] or {}
        local isLocal = own and member.guid == own.guid
        row.name:SetText(DisplayName(member.name) .. (isLocal and " (you)" or ""))
        row.highlight:SetShown(isLocal and true or false)
        local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS.WARLOCK
        row.name:SetTextColor(color and color.r or 0.58,
            color and color.g or 0.51, color and color.b or 0.79)
        local curseBy = state.curseBy and byGUID[state.curseBy]
        local baneBy = state.baneBy and byGUID[state.baneBy]
        local controlBy = state.controlBy and byGUID[state.controlBy]
        local stoneBy = state.soulstoneBy and byGUID[state.soulstoneBy]
        local stoneStatus = state.soulstone and state.soulstone ~= "NONE"
            and WarlockHudSoulstoneAuraStatus
            and WarlockHudSoulstoneAuraStatus(state.soulstone)
        local stoneText = stoneStatus == true and "Active"
            or stoneStatus == false and "Missing" or "Unknown"
        local stoneDetails = state.soulstone and state.soulstone ~= "NONE"
            and (stoneText .. " (by " .. DisplayName(stoneBy and stoneBy.name) .. ")")
            or "Unassigned"
        row.by.curse:SetText("By: " .. (curseBy and DisplayName(curseBy.name) or "-"))
        row.by.bane:SetText("By: " .. (baneBy and DisplayName(baneBy.name) or "-"))
        row.by.control:SetText("By: " .. (controlBy and DisplayName(controlBy.name) or "-"))
        row.by.soulstone:SetText(stoneDetails)
        for _, category in ipairs({ "curse", "bane", "control", "soulstone" }) do
            local drop = row[category]
            drop.key = state[category] or "NONE"
            UIDropDownMenu_SetText(drop, Label(category, drop.key))
            if canEdit then UIDropDownMenu_EnableDropDown(drop)
            else UIDropDownMenu_DisableDropDown(drop) end
        end
        row:Show()
    end
    for index = #roster + 1, #rows do rows[index]:Hide() end
    rowsFrame:SetHeight(math.max(58, #roster * 59))
    for index, member in ipairs(roster) do
        local row = compactRows[index] or NewCompactRow(index)
        local state = assignments[member.guid] or {}
        row.name:SetText(DisplayName(member.name))
        local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS.WARLOCK
        row.name:SetTextColor(color and color.r or 0.58,
            color and color.g or 0.51, color and color.b or 0.79)
        for _, category in ipairs({ "curse", "bane", "control", "soulstone" }) do
            local icon = row.icons[category]
            icon.key = state[category] or "NONE"
            local raidIndex = category == "control"
                and tonumber(icon.key:match("_(%d+)$"))
            local texture = category == "control" and raidIndex
                and "Interface\\TargetingFrame\\UI-RaidTargetingIcons"
                or category == "soulstone" and icon.key ~= "NONE"
                and C_Item and C_Item.GetItemIconByID
                and C_Item.GetItemIconByID(5232)
                or (category ~= "soulstone" and category ~= "control"
                    and SpellTexture(category, icon.key))
            icon.texture:SetTexture(texture)
            if raidIndex and SetRaidTargetIconTexture then
                SetRaidTargetIconTexture(icon.texture, raidIndex)
            elseif raidIndex then
                local left = ((raidIndex - 1) % 4) / 4
                local top = math.floor((raidIndex - 1) / 4) / 4
                icon.texture:SetTexCoord(left, left + 0.25, top, top + 0.25)
            else
                icon.texture:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            end
            icon.texture:SetShown(texture and true or false)
            icon.text:SetShown(not texture)
        end
        row:Show()
    end
    for index = #roster + 1, #compactRows do compactRows[index]:Hide() end
    compactRowsFrame:SetHeight(math.max(22, #roster * 23))
    ApplyWindowMode()
    window:Layout(window:GetWidth())
    for _, header in ipairs(window.compactHeaders) do
        header:SetShown(Profile().assignmentWindowCompact == true)
    end
    local channel = Channel()
    local destination = channel == "INSTANCE_CHAT" and "Instance"
        or channel == "RAID" and "Raid" or "Party"
    window.announce:SetText("Announce to " .. destination)
    window.announce:SetEnabled(channel and canEdit and true or false)
end

function WarlockHudAnnounceAssignments()
    local channel = Channel()
    if not channel then
        Say("Join a party, raid, or instance group before announcing assignments.")
        return
    end
    local lines = {}
    for _, row in ipairs(roster) do
        local state = assignments[row.guid] or {}
        lines[#lines + 1] = "Warlock assignments - " .. DisplayName(row.name) .. ": Curse "
            .. Label("curse", state.curse or "NONE") .. ", Bane "
            .. Label("bane", state.bane or "NONE") .. ", Fear/Banish "
            .. Label("control", state.control or "NONE") .. ", Soulstone "
            .. Label("soulstone", state.soulstone or "NONE")
    end
    if #lines == 0 then
        Say("No Warlocks are available to announce.")
        return
    end
    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then
        Say("Chat is locked right now (in combat in an instance). Announce again after the fight.")
        return
    end
    for _, line in ipairs(lines) do
        local sent = false
        if C_ChatInfo and C_ChatInfo.SendChatMessage then
            sent = pcall(C_ChatInfo.SendChatMessage, line, channel)
        end
        if not sent and SendChatMessage then
            pcall(SendChatMessage, line, channel)
        end
    end
end

local function PlaceColumnHeader(header, category)
    header:ClearAllPoints()
    header:SetPoint("TOPLEFT", 40 + COLUMN_X[category], -100)
    header:SetWidth(145)
    header:SetJustifyH("LEFT")
end

local function PositionAssignmentWindow()
    if not window then return end
    local profile = Profile()
    local scale = math.max(0.5, math.min(1,
        tonumber(profile.assignmentWindowScale) or 1))
    window:SetScale(scale)
    window:ClearAllPoints()
    if type(profile.assignmentWindowX) == "number"
        and type(profile.assignmentWindowY) == "number" then
        window:SetPoint("CENTER", UIParent, "BOTTOMLEFT",
            profile.assignmentWindowX * UIParent:GetWidth() / scale,
            profile.assignmentWindowY * UIParent:GetHeight() / scale)
    else
        window:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
end

function WarlockHudSetAssignmentWindowScale(value)
    local profile = Profile()
    if not profile then return end
    profile.assignmentWindowScale = math.max(0.5, math.min(1,
        tonumber(value) or 1))
    PositionAssignmentWindow()
end

local function CreateWindow()
    window = CreateFrame("Frame", "WarlockHudAssignmentsWindow", UIParent)
    window:SetSize(FULL_WIDTH, 420)
    window:SetFrameStrata("DIALOG")
    window:SetMovable(true)
    window:SetResizable(true)
    window:SetClampedToScreen(true)
    window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window.title = WarlockHudWindowChrome.Apply(window, "Assignments", function()
        Profile().assignmentWindowOpen = false
        window:Hide()
    end, 0.5)
    window.fullControls = {}
    function window.fullControls:SetShown(shown)
        for _, control in ipairs(self) do control:SetShown(shown) end
    end
    local profile = Profile()
    PositionAssignmentWindow()
    window:SetScript("OnDragStart", function(self) self:StartMoving() end)
    window:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local x, y = self:GetCenter()
        if x and y then
            Profile().assignmentWindowX = x / UIParent:GetWidth()
            Profile().assignmentWindowY = y / UIParent:GetHeight()
            PositionAssignmentWindow()
        end
    end)
    local subtitle = window:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    subtitle:SetPoint("TOPLEFT", 20, -37)
    subtitle:SetText("Anyone can assign. Solo choices are local. This window never casts spells.")
    window.fullControls[#window.fullControls + 1] = subtitle
    enableCheck = CreateFrame("CheckButton", nil, window, "UICheckButtonTemplate")
    enableCheck:SetPoint("TOPLEFT", 16, -55)
    enableCheck:SetScript("OnClick", function(self)
        Profile().assignmentsEnabled = self:GetChecked() and true or false
        if not Enabled() then ClearWarning() end
        Changed()
        if Enabled() then RequestSnapshot() end
    end)
    window.fullControls[#window.fullControls + 1] = enableCheck
    local enableLabel = window:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    enableLabel:SetPoint("LEFT", enableCheck, "RIGHT", 2, 0)
    enableLabel:SetText("Enable assignments")
    window.fullControls[#window.fullControls + 1] = enableLabel
    warningCheck = CreateFrame("CheckButton", nil, window, "UICheckButtonTemplate")
    warningCheck:SetPoint("TOPLEFT", 205, -55)
    warningCheck:SetScript("OnClick", function(self)
        Profile().assignmentWarnings = self:GetChecked() and true or false
        if Profile().assignmentWarnings == false then ClearWarning() end
    end)
    window.fullControls[#window.fullControls + 1] = warningCheck
    local warningLabel = window:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    warningLabel:SetPoint("LEFT", warningCheck, "RIGHT", 2, 0)
    warningLabel:SetText("Warn on wrong cast")
    window.fullControls[#window.fullControls + 1] = warningLabel
    local nameHeader = window:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    nameHeader:SetPoint("TOPLEFT", 24, -100)
    nameHeader:SetText("Warlock")
    window.fullControls[#window.fullControls + 1] = nameHeader
    local curseHeader = window:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    curseHeader:SetText("Curse")
    PlaceColumnHeader(curseHeader, "curse")
    window.fullControls[#window.fullControls + 1] = curseHeader
    local baneHeader = window:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    baneHeader:SetText("Bane")
    PlaceColumnHeader(baneHeader, "bane")
    window.fullControls[#window.fullControls + 1] = baneHeader
    local controlHeader = window:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    controlHeader:SetText("Fear / Banish")
    PlaceColumnHeader(controlHeader, "control")
    window.fullControls[#window.fullControls + 1] = controlHeader
    local stoneHeader = window:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    stoneHeader:SetText("Soulstone target")
    PlaceColumnHeader(stoneHeader, "soulstone")
    window.fullControls[#window.fullControls + 1] = stoneHeader
    rowsFrame = CreateFrame("Frame", nil, window)
    rowsFrame:SetPoint("TOPLEFT", 20, -120)
    rowsFrame:SetSize(FULL_WIDTH - 45, 58)
    compactRowsFrame = CreateFrame("Frame", nil, window)
    compactRowsFrame:SetPoint("TOPLEFT", 10, -45)
    compactRowsFrame:SetSize(COMPACT_WIDTH - 20, 22)
    local compactName = window:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    compactName:SetPoint("TOPLEFT", 16, -34)
    compactName:SetText("Name")
    local compactCurse = window:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    compactCurse:SetPoint("CENTER", window, "TOPLEFT", 136, -39)
    compactCurse:SetText("Curse")
    local compactBane = window:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    compactBane:SetPoint("CENTER", window, "TOPLEFT", 184, -39)
    compactBane:SetText("Bane")
    local compactControl = window:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    compactControl:SetPoint("CENTER", window, "TOPLEFT", 232, -39)
    compactControl:SetWidth(50)
    compactControl:SetJustifyH("CENTER")
    compactControl:SetText("Control")
    local compactStone = window:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    compactStone:SetPoint("CENTER", window, "TOPLEFT", 286, -39)
    compactStone:SetText("S. Stone")
    window.compactHeaders = { compactName, compactCurse, compactBane,
        compactControl, compactStone }
    statusText = window:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    statusText:SetPoint("BOTTOMLEFT", 22, 48)
    statusText:SetWidth(FULL_WIDTH - 45)
    statusText:SetHeight(24)
    statusText:SetJustifyH("LEFT")
    window.fullControls[#window.fullControls + 1] = statusText
    window.announce = NewButton(window, "Announce to Party", 160, 20, -390,
        WarlockHudAnnounceAssignments)
    window.announce:SetHeight(20)
    WarlockHudWindowChrome.StyleButton(window.announce)
    window.announce:ClearAllPoints()
    window.announce:SetPoint("BOTTOMLEFT", 20, 10)
    window.fullControls[#window.fullControls + 1] = window.announce
    local sync = NewButton(window, "Request Sync", 115, 210, -390, RequestSnapshot)
    WarlockHudWindowChrome.StyleButton(sync)
    sync:ClearAllPoints()
    sync:SetPoint("BOTTOMLEFT", 210, 10)
    window.fullControls[#window.fullControls + 1] = sync
    window.clearAssignments = NewButton(window, "Clear Assignments", 150, 335,
        -390, ClearAllAssignments)
    WarlockHudWindowChrome.StyleButton(window.clearAssignments)
    window.clearAssignments:ClearAllPoints()
    window.clearAssignments:SetPoint("BOTTOMLEFT", 335, 10)
    window.clearAssignments:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Clear Curse, Bane, Fear/Banish, and Soulstone assignments for every Warlock shown.")
        GameTooltip:Show()
    end)
    window.clearAssignments:SetScript("OnLeave", function() GameTooltip:Hide() end)
    window.toggle = NewButton(window, "Compact", 85, 0, 0, function()
        Profile().assignmentWindowCompact = not (Profile().assignmentWindowCompact == true)
        window:Refresh()
    end)
    window.toggle:SetSize(72, 19)
    WarlockHudWindowChrome.StyleButton(window.toggle)
    window.toggle:ClearAllPoints()
    window.toggle:SetPoint("BOTTOMRIGHT", -30, 10)
    window.resizeGrip = CreateFrame("Button", nil, window)
    window.resizeGrip:SetSize(18, 18)
    window.resizeGrip:SetPoint("BOTTOMRIGHT", -4, 4)
    window.resizeGrip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    window.resizeGrip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    window.resizeGrip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    window.resizeGrip:SetScript("OnMouseDown", function(_, button)
        if button == "LeftButton" then window:StartSizing("BOTTOMRIGHT") end
    end)
    window.resizeGrip:SetScript("OnMouseUp", function()
        window:StopMovingOrSizing()
        Profile().assignmentWindowWidth = window:GetWidth()
        Profile().assignmentWindowHeight = window:GetHeight()
    end)
    function window:Layout(width)
        local contentWidth = math.max(FULL_WIDTH - 45, width - 45)
        rowsFrame:SetWidth(contentWidth)
        statusText:SetWidth(contentWidth)
        for _, row in ipairs(rows) do
            row:SetWidth(contentWidth)
            row.name:SetWidth(NAME_COLUMN_WIDTH)
            row.curse:ClearAllPoints()
            row.curse:SetPoint("TOPLEFT", row, "TOPLEFT", COLUMN_X.curse, 3)
            row.bane:ClearAllPoints()
            row.bane:SetPoint("TOPLEFT", row, "TOPLEFT", COLUMN_X.bane, 3)
            row.control:ClearAllPoints()
            row.control:SetPoint("TOPLEFT", row, "TOPLEFT", COLUMN_X.control, 3)
            row.soulstone:ClearAllPoints()
            row.soulstone:SetPoint("TOPLEFT", row, "TOPLEFT", COLUMN_X.soulstone, 3)
        end
        PlaceColumnHeader(curseHeader, "curse")
        PlaceColumnHeader(baneHeader, "bane")
        PlaceColumnHeader(controlHeader, "control")
        PlaceColumnHeader(stoneHeader, "soulstone")
    end
    window:SetScript("OnSizeChanged", function(self, width) self:Layout(width) end)
    window.Refresh = RefreshWindow
    window:Hide()
end

function WarlockHudOpenAssignments()
    if not Profile() then api.InitializeProfiles() end
    RefreshRoster()
    local own = OwnRow()
    local state = own and assignments[own.guid]
    if state and ((state.curse and state.curse ~= "NONE")
        or (state.bane and state.bane ~= "NONE")
        or (state.control and state.control ~= "NONE")
        or (state.soulstone and state.soulstone ~= "NONE")) then
        Profile().assignmentWindowCompact = true
    end
    if not window then CreateWindow() end
    window:Refresh()
    Profile().assignmentWindowOpen = true
    window:Show()
end

events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("GROUP_ROSTER_UPDATE")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_TARGET_CHANGED")
events:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
events:RegisterEvent("CHAT_MSG_ADDON")
events:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_LOGIN" then
        if not Profile() then api.InitializeProfiles() end
        local register = C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix
        local ok, value
        if register then ok, value = pcall(register, PREFIX) end
        registered = ok and value ~= false and true or false
        SyncTrace("login prefix registered=" .. tostring(registered))
        RefreshRoster()
        if IsInGroup() then
            RestoreAssignmentCache()
        else
            -- A fresh solo login starts without assignments, even if the
            -- previous session saved a personal choice.
            assignments, pendingSnapshot = {}, nil
        end
        Changed()
        RequestSnapshot()
        if Profile() and Profile().assignmentWindowOpen then
            WarlockHudOpenAssignments()
        end
    elseif event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD" then
        SyncTrace("event " .. event)
        local disbanded = RefreshRoster()
        Changed(disbanded)
        if C_Timer and C_Timer.After then
            C_Timer.After(0.5, RequestSnapshot)
        end
    elseif event == "PLAYER_TARGET_CHANGED" then
        ClearWarning()
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local unit, castGUID, spellID = ...
        if unit == "player" then WarningForCast(spellID, castGUID) end
    elseif event == "CHAT_MSG_ADDON" then
        local prefix, payload, channel, sender = ...
        if prefix == PREFIX and Public(payload) and Public(sender) then
            SyncTrace("CHAT_MSG_ADDON channel=" .. tostring(channel)
                .. " sender=" .. tostring(sender) .. " bytes="
                .. tostring(type(payload) == "string" and #payload or "non-string"))
            Receive(payload, sender)
        end
    end
end)
