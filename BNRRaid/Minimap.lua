local _, BNR = ...

-- Minimap icon: click opens the raid planner, drag moves it around the minimap.
-- A small number shows how many upcoming raids you haven't answered yet.

local RADIUS = 80

local function placeButton(button)
    local angle = math.rad(BNR.db.settings.minimapAngle or 200)
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * RADIUS, math.sin(angle) * RADIUS)
end

function BNR:unansweredCount()
    local count = 0 -- (in test mode too: the fake raids' letters count, to try it)
    for _, event in ipairs(self:eventList()) do
        -- (1.1.9: only the letters waiting for an answer - not the raids you haven't signed up for)
        if event.time > self:now() and self:myOpenQuestion(event) then
            count = count + 1
        end
    end
    return count
end

BNR:whenLoaded(function()
    if not Minimap then
        return
    end
    local button = CreateFrame("Button", "BNRRaidMinimapButton", Minimap)
    button:SetSize(31, 31)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local icon = button:CreateTexture(nil, "BACKGROUND")
    icon:SetSize(21, 21)
    icon:SetPoint("TOPLEFT", 7, -6) -- the middle of the round border, not of the button
    icon:SetTexture(BNR.MEDIA .. "LogoMinimap")
    icon:SetTexCoord(0, 1, 0, 1)

    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    local badge = button:CreateTexture(nil, "OVERLAY", nil, 2)
    badge:SetSize(14, 14)
    badge:SetPoint("TOPRIGHT", -1, -1)
    badge:SetColorTexture(0.8, 0.1, 0.1, 1)
    local count = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    count:SetPoint("CENTER", badge, "CENTER", 0, 0)
    button.badge, button.count = badge, count

    button:SetScript("OnClick", function()
        BNR.UI:toggleMain()
    end)
    button:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local px, py = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            px, py = px / scale, py / scale
            BNR.db.settings.minimapAngle = math.deg(math.atan2(py - my, px - mx))
            placeButton(self)
        end)
    end)
    button:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
    end)
    button:SetScript("OnEnter", function(self)
        local lines = {}
        for index, event in ipairs(BNR:upcomingList()) do
            if index > 5 then
                break
            end
            local mine = BNR:mySignup(event)
            table.insert(lines, { ("%s - %s  %s"):format(event.title, BNR:whenText(event.time), mine and BNR:stateText(BNR:stateOf(event, mine)) or "|cff909090" .. BNR.T("Not signed up") .. "|r"), 1, 1, 1 })
        end
        if #lines == 0 then
            table.insert(lines, { BNR.T("No raids planned yet."), 0.7, 0.7, 0.7 })
        end
        local waiting = BNR:unansweredCount()
        if waiting > 0 then
            table.insert(lines, { " ", 1, 1, 1 })
            table.insert(lines, { BNR.T("Red number: raid invitations waiting for your answer (%d)"):format(waiting), 1, 0.35, 0.3 })
        end
        table.insert(lines, { " ", 1, 1, 1 })
        table.insert(lines, { BNR.T("Click: open the raid planner"), 0.7, 0.7, 0.7 })
        table.insert(lines, { BNR.T("Drag: move this icon"), 0.7, 0.7, 0.7 })
        BNR:showTip(self, "ANCHOR_LEFT", "Blades and Roses Ready to Raid (BNR RTR)", lines)
    end)
    button:SetScript("OnLeave", function()
        BNR:hideTip()
    end)

    placeButton(button)
    BNR.minimapButton = button
    BNR:updateBadge()
end)

function BNR:updateBadge()
    local button = self.minimapButton
    if not button then
        return
    end
    local count = self:unansweredCount()
    button.badge:SetShown(count > 0)
    button.count:SetShown(count > 0)
    button.count:SetText(count)
end

BNR:onRefresh(function()
    BNR:updateBadge()
end)
