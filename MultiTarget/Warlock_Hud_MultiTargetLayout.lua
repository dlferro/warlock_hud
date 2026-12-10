-- Multi-Target row compaction and scroll range.
WarlockHudMultiTargetLayout = {}

function WarlockHudMultiTargetLayout.New(getRows, dotSlots, iconSize, rowHeight,
    profile, getScrollFrames, markPending)
    local ICON_SIZE = iconSize
    -- rowHeight: a number, or a function (the Bars style makes rows taller).
    local function RowHeight()
        if type(rowHeight) == "function" then return rowHeight() end
        return rowHeight
    end
    local Profile = profile

    local function UpdateScrollRange(height, present)
        local scrollFrame, _, scrollBar = getScrollFrames()
        local viewportHeight = height - 57
        local maxScroll = math.max(0, present * RowHeight() - viewportHeight)
        scrollBar:SetMinMaxValues(0, maxScroll)
        scrollBar:SetShown(maxScroll > 0)
        if scrollBar:GetValue() > maxScroll then scrollBar:SetValue(maxScroll) end
        if maxScroll == 0 then scrollFrame:SetVerticalScroll(0) end
    end

    local function CompactRows(width, height, positionsOnly)
        local _, scrollContent = getScrollFrames()
        -- Reserve the narrow right gutter for the scrollbar so its track and
        -- arrow buttons never cover row content.
        local displayWidth = width - 20
        local healthWidth = displayWidth - 44
        local profile = Profile()
        local showIcons = (not profile or profile.multiDotShowIcons ~= false)
            and not WarlockHudMultiTargetBars.On(profile)
        local iconWidth = showIcons and (dotSlots() * (ICON_SIZE + 3) + 3) or 0
        local showExecute = profile and profile.enabled
            and profile.enabled.executeMarker ~= false
        local showExecute35 = profile and profile.enabled
            and profile.enabled.executeMarker35 ~= false
        local step = RowHeight()
        local present = 0
        for _, row in ipairs(getRows()) do
            if row.present and not row.clickable then present = present + 1 end
        end
        local activePosition, emptyPosition = 0, present
        for _, row in ipairs(getRows()) do
            local position
            if row.clickable then
                -- Rides on its secure button; the secure handler places it.
                position = row.position
            elseif row.present then
                activePosition = activePosition + 1
                position = activePosition
            else
                emptyPosition = emptyPosition + 1
                position = emptyPosition
            end
            if not positionsOnly then row.display:SetWidth(displayWidth) end
            if not row.clickable and (row.position ~= position or row.step ~= step) then
                local y = -(position - 1) * step
                if positionsOnly then
                    -- These display frames are created outside combat. Move only
                    -- an unprotected existing parent; never rebuild native auras.
                    local checked, protected = pcall(row.display.IsProtected, row.display)
                    if not checked or (issecretvalue and issecretvalue(protected))
                        or protected then
                        markPending()
                    else
                        local moved = pcall(row.display.SetPoint, row.display,
                            "TOPLEFT", scrollContent, "TOPLEFT", 0, y)
                        if moved then row.position, row.step = position, step
                        else markPending() end
                    end
                else
                    row.display:ClearAllPoints()
                    row.display:SetPoint("TOPLEFT", scrollContent, "TOPLEFT", 0, y)
                    row.position, row.step = position, step
                end
            end
            if not positionsOnly then
                row.name:SetWidth(math.max(42,
                    displayWidth - 45 - iconWidth))
                for _, segment in ipairs({ row.damageMarker, row.baneMarker,
                    row.siphonMarker, row.immolateMarker }) do
                    segment:SetWidth(healthWidth)
                end
                for _, tick in ipairs({ row.executeOutline, row.executeLine }) do
                    tick:ClearAllPoints()
                    tick:SetPoint("CENTER", row.healthBar, "LEFT", healthWidth * 0.2, 0)
                    tick:SetShown(showExecute)
                end
                for _, tick in ipairs({ row.execute35Outline, row.execute35Line }) do
                    tick:ClearAllPoints()
                    tick:SetPoint("CENTER", row.healthBar, "LEFT", healthWidth * 0.35, 0)
                    tick:SetShown(showExecute35)
                end
            end
        end
        UpdateScrollRange(height, present)
    end
    return CompactRows
end
