-- Settings previews: sample icons drawn over a HUD row so a feature can be
-- checked without real combat. They are plain textures with their own
-- timers; nothing reads or changes real auras, and they hide on their own.
local api = WarlockHudAPI
WarlockHudPreview = {}
local preview = WarlockHudPreview

local CROP = (1 - 1 / 1.3) / 2
local SPACING = 1
local active

local DOT_SPELLS = {
    corruption = "Corruption", bane = "Bane of Agony", curse = "Curse of the Elements",
    immolate = "Immolate", siphonlife = "Siphon Life", demonicbrand = "Demonic Brand",
}

local function Profile() return api and api.GetProfile and api.GetProfile() end

local function Stop()
    if active then active:Hide() end
    active = nil
    preview.heldKey, preview.heldPiece = nil, nil
end
preview.Stop = Stop

-- A row of sample icons centred on `anchor`. items: { texture, seconds, spellName }.
local function ShowRow(anchor, size, items, options)
    Stop()
    local frame = CreateFrame("Frame", nil, UIParent)
    frame:SetFrameStrata("HIGH")
    frame:SetSize(math.max(1, #items * (size + SPACING)), size)
    frame:SetPoint("CENTER", anchor, "CENTER")
    local started = GetTime()
    local longest = 0
    local entries = {}
    for index, item in ipairs(items) do
        local holder = CreateFrame("Frame", nil, frame)
        holder:SetSize(size, size)
        holder:SetPoint("CENTER", frame, "CENTER",
            (index - (#items + 1) / 2) * (size + SPACING), 0)
        local background = holder:CreateTexture(nil, "BACKGROUND")
        background:SetPoint("TOPLEFT", holder, "TOPLEFT", -1, 1)
        background:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", 1, -1)
        background:SetColorTexture(0, 0, 0, 1)
        local icon = holder:CreateTexture(nil, "ARTWORK")
        icon:SetAllPoints(holder)
        icon:SetTexCoord(CROP, 1 - CROP, CROP, 1 - CROP)
        icon:SetTexture(item.texture or "Interface\\Icons\\INV_Misc_QuestionMark")
        local cooldown = CreateFrame("Cooldown", nil, holder, "CooldownFrameTemplate")
        cooldown:SetAllPoints(holder)
        cooldown:SetDrawBling(false)
        cooldown:SetDrawEdge(false)
        cooldown:SetReverse(true)
        cooldown:SetCooldown(started, item.seconds)
        local overlay = holder:CreateTexture(nil, "OVERLAY")
        -- Proc look, also used by the DoT refresh pulse: a pulsing orange
        -- border around the icon.
        overlay:SetPoint("CENTER", holder, "CENTER")
        local glowSize = options.procGlow and size + 20 or size * 1.9
        overlay:SetSize(glowSize, glowSize)
        overlay:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
        overlay:SetVertexColor(1, 0.72, 0.12, 1)
        overlay:SetBlendMode("ADD")
        overlay:SetShown(options.procGlow and true or false)
        entries[#entries + 1] = { holder = holder, overlay = overlay, item = item }
        longest = math.max(longest, item.seconds)
    end
    local phase = 0
    frame:SetScript("OnUpdate", function(_, elapsed)
        local now = GetTime() - started
        phase = phase + elapsed
        local pulse = 0.65 + 0.35 * math.sin(phase * 8)
        for _, entry in ipairs(entries) do
            local remaining = entry.item.seconds - now
            entry.holder:SetShown(remaining > 0)
            if options.procGlow then
                entry.overlay:SetAlpha(pulse)
            elseif entry.item.window then
                local inWindow = remaining > 0 and remaining <= entry.item.window
                entry.overlay:SetShown(inWindow)
                entry.overlay:SetAlpha(pulse)
            end
        end
        if now > longest + 0.5 then Stop() end
    end)
    active = frame
    return true
end

-- Target DoTs: sample DoTs that run out one after another; each pulses in
-- its refresh window, as the real refresh pulse does.
function preview.DoTs()
    local anchors = api.GetDemoAnchors and api.GetDemoAnchors()
    local profile = Profile()
    if not anchors or not anchors.main or not profile then return false end
    local items, seconds = {}, 6
    for _, key in ipairs(profile.mainOrder or api.MainKeys or {}) do
        local spellName = DOT_SPELLS[key]
        if spellName and profile.enabled[key] ~= false then
            local window = WarlockHudExpiryGlow and WarlockHudExpiryGlow.RefreshSeconds
                and WarlockHudExpiryGlow.RefreshSeconds(spellName) or 1.8
            local texture = api.GetDemoIconTexture and api.GetDemoIconTexture(key)
                or C_Spell.GetSpellTexture(spellName)
            if profile.expiryGlow == false then window = nil end
            items[#items + 1] = { texture = texture, seconds = seconds,
                window = window, spellName = spellName }
            seconds = seconds + 1.5
        end
    end
    if #items == 0 then return false end
    return ShowRow(anchors.main, profile.mainSize or 48, items, {})
end

-- Proc overlays: each enabled proc's art around the character, one after
-- another.
local HOLD_SECONDS = 120

local function ProcOverlays(profile, onlyKey)
    Stop()
    local frame = CreateFrame("Frame", nil, UIParent)
    frame:SetAllPoints(UIParent)
    frame:SetFrameStrata("HIGH")
    local pieces = {}
    for _, key in ipairs(profile.procOrder or api.ProcKeys or {}) do
        if (onlyKey == nil and profile.enabled[key] ~= false or key == onlyKey)
            and WarlockHudProcOverlay.Designs[key] then
            local piece = CreateFrame("Frame", nil, frame)
            WarlockHudProcOverlay.Decorate(piece, key)
            -- Sample countdown where the real time-left text goes.
            local layer = WarlockHudProcOverlay.Layers(key)[1]
            local scale = WarlockHudProcOverlay.Scale(key)
            piece.timer = piece:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
            local font = piece.timer:GetFont()
            if font then piece.timer:SetFont(font, math.max(14, math.floor(18 * scale)), "OUTLINE") end
            piece.timer:SetTextColor(1, 1, 1, 1)
            piece.timer:SetPoint("TOP", piece, "CENTER", layer.x * scale,
                (layer.y + layer.h / 2 - layer.h * 0.12) * scale)
            piece:Hide()
            -- The offsets the art was built with, so a live slider drag
            -- can move it by the difference.
            piece.baseX = tonumber(profile.procArtX and profile.procArtX[key]) or 0
            piece.baseY = tonumber(profile.procArtY and profile.procArtY[key]) or 0
            piece.liveX, piece.liveY = piece.baseX, piece.baseY
            piece.scale = scale
            piece.liveScale = scale
            pieces[#pieces + 1] = piece
        end
    end
    if #pieces == 0 then frame:Hide() return false end
    local started = GetTime()
    if onlyKey then
        -- One proc held on screen until Show is pressed again (or two
        -- minutes pass), with a looping sample countdown.
        local piece = pieces[1]
        piece:Show()
        preview.heldKey, preview.heldPiece = onlyKey, piece
        frame:SetScript("OnUpdate", function()
            local elapsed = GetTime() - started
            if piece.timer then piece.timer:SetText(string.format("%.1f", 10 - (elapsed % 10))) end
            if piece.drainBar then piece.drainBar:SetValue((elapsed % 10) / 10) end
            if elapsed > HOLD_SECONDS then Stop() end
        end)
        active = frame
        return true
    end
    frame:SetScript("OnUpdate", function()
        local index = math.floor((GetTime() - started) / 3) + 1
        local left = 3 - ((GetTime() - started) % 3)
        for position, piece in ipairs(pieces) do
            piece:SetShown(position == index)
            if piece.timer then piece.timer:SetText(string.format("%.1f", left)) end
            if piece.drainBar then piece.drainBar:SetValue(1 - left / 3) end
        end
        if index > #pieces then Stop() end
    end)
    active = frame
    return true
end

-- One proc's overlay, for the graphic picker. It stays up; pressing Show
-- for the same proc again hides it.
function preview.ProcOverlay(key, restart)
    local profile = Profile()
    if not profile or not WarlockHudProcOverlay then return false end
    if not restart and preview.heldKey == key then
        Stop()
        return false
    end
    return ProcOverlays(profile, key)
end

-- Moves the held preview while an offset slider is dragged.
function preview.MoveProc(key, axis, value)
    local piece = preview.heldKey == key and preview.heldPiece
    if not piece then return end
    if axis == "X" then piece.liveX = value
    elseif axis == "Y" then piece.liveY = value
    else piece.liveScale = math.max(0.5, math.min(2, value)) end
    -- The art was built at piece.scale; frame scale stretches it to the
    -- live scale, and the anchor offset (in the piece's own units) moves it.
    local factor = piece.liveScale / piece.scale
    piece:SetScale(factor)
    piece:ClearAllPoints()
    piece:SetPoint("CENTER", UIParent, "CENTER",
        (piece.liveX - piece.baseX) * piece.scale,
        (piece.liveY - piece.baseY) * piece.scale)
end

-- Procs: each enabled proc with its pulsing border and countdown.
function preview.Procs()
    local anchors = api.GetDemoAnchors and api.GetDemoAnchors()
    local profile = Profile()
    if profile and profile.procStyle ~= "icons" and WarlockHudProcOverlay then
        return ProcOverlays(profile)
    end
    if not anchors or not anchors.procs or not profile then return false end
    local items, seconds = {}, 8
    for _, key in ipairs(profile.procOrder or api.ProcKeys or {}) do
        if profile.enabled[key] ~= false then
            for _, proc in ipairs(api.Procs or {}) do
                if proc.key == key then
                    items[#items + 1] = { texture = C_Spell.GetSpellTexture(proc.ids[1])
                        or C_Spell.GetSpellTexture(proc.name), seconds = seconds }
                    seconds = seconds + 2
                end
            end
        end
    end
    if #items == 0 then return false end
    return ShowRow(anchors.procs, profile.procSize or 32, items, { procGlow = true })
end
