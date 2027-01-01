---------------------------------------------------------------------------
-- BNR RTR - Big Raids: the raid leader (user, 1 Jan), a gold name card with a crown at the top of the tab, for everybody to see. The
-- guild master clicks it to pick. What was picked and its way through the guild: PointsSync.lua (BNR:bigLeader, bigSetLeader)
---------------------------------------------------------------------------
local _, BNR = ...

local UI = BNR.UI
local kit = UI.bigKit -- (the looks of the tab, UI_Points.lua)

local function T(text)
    return BNR.T(text)
end

function UI:buildBigLeader(big)
    local leader = CreateFrame("Button", nil, big)
    leader:SetSize(220, 28)
    local picture = leader:CreateTexture(nil, "BACKGROUND") -- (ours: hinh-nhap/nguon/ve-hinh-big5.py)
    picture:SetTexture(BNR.MEDIA .. "BigLeader")
    picture:SetSize(245, 61.25)
    picture:SetPoint("CENTER")
    local light = leader:CreateTexture(nil, "HIGHLIGHT")
    light:SetTexture(BNR.MEDIA .. "BigLeader")
    light:SetAllPoints(picture)
    light:SetBlendMode("ADD")
    light:SetAlpha(0.2)
    -- the name: nearly black on the gold; its shadow, just as dark and level with it, makes the thin letters bold
    leader.name = BNR:newText(leader, "GameFontNormal")
    leader.name:SetWordWrap(false)
    leader.name:SetTextColor(0.1, 0.03, 0)
    leader.name:SetShadowColor(0.1, 0.03, 0, 1)
    leader.name:SetShadowOffset(0.7, 0)
    leader.arrow = leader:CreateTexture(nil, "ARTWORK")
    leader.arrow:SetTexture(BNR.MEDIA .. "BigDown")
    leader.arrow:SetVertexColor(0.3, 0.13, 0.05)
    leader.arrow:SetSize(10, 10)
    leader.arrow:SetPoint("RIGHT", -14, 0)
    leader:SetScript("OnEnter", function(me)
        BNR:showTip(me, "ANCHOR_BOTTOM", T("Raid leader"), { T("Who leads the guild's raid. Picked by the guild master."),
            BNR:isGuildMaster() and { T("Click: pick somebody else"), 1, 0.82, 0 } or nil })
    end)
    leader:SetScript("OnLeave", function() BNR:hideTip() end)

    -- the guild master: type a name; nothing typed: the officers and raid leaders
    local pick = kit.plate(leader)
    kit.backdrop(pick, 0.05, 0.04, 0.06, 1)
    pick:SetPoint("TOPLEFT", leader, "BOTTOMLEFT", 0, 2)
    pick:SetFrameLevel((big:GetFrameLevel() or 1) + 50)
    pick:EnableMouse(true)
    pick:Hide()
    leader.pick, pick.rows = pick, {}
    local box = CreateFrame("EditBox", nil, pick, "InputBoxTemplate")
    box:SetSize(158, 18)
    box:SetPoint("TOPLEFT", 13, -8)
    box:SetAutoFocus(false)
    box:SetMaxLetters(40)
    if _G.BNRRP_GameFontHighlight then
        box:SetFontObject("BNRRP_GameFontHighlight")
    end
    BNR:keepReadable(box, true)
    box.hint = BNR:newText(box, "GameFontDisable")
    box.hint:SetPoint("LEFT", 4, 0)
    box.hint:SetText("Find a name...")
    pick.box = box
    function pick:Offer()
        local text = strtrim(box:GetText() or "")
        local list = {}
        for _, member in pairs(BNR.guild) do
            if text ~= "" or BNR:canPlan(member.name) then
                list[#list + 1] = { name = member.name, class = member.class }
            end
        end
        table.sort(list, function(a, b) return a.name < b.name end)
        if text ~= "" then
            list = BNR:bigSearch(list, text, 10)
        end
        local count = math.min(#list, 10) + 1
        for index = 1, math.max(count, #self.rows) do
            local row = self.rows[index]
            if not row then
                row = CreateFrame("Button", nil, self)
                row:SetSize(172, 20)
                row:SetPoint("TOPLEFT", 4, -30 - (index - 1) * 20)
                row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
                row.text = BNR:newText(row, "GameFontHighlightSmall")
                row.text:SetPoint("LEFT", 8, 0)
                row:SetScript("OnClick", function(me)
                    self:Hide()
                    BNR:bigSetLeader(big.key, me.who)
                end)
                self.rows[index] = row
            end
            local one = list[index - 1] -- (the first line: the guild master again)
            row.who = one and one.name
            row.text:SetText(one and BNR:colorName(one.name, one.class) or "|cffe8c870" .. T("The guild master") .. "|r")
            row:SetShown(index <= count)
        end
        self:SetSize(180, 36 + count * 20)
    end
    box:HookScript("OnTextChanged", function(me)
        me.hint:SetShown((me:GetText() or "") == "")
        pick:Offer()
    end)
    box:SetScript("OnEnterPressed", function(me)
        if strtrim(me:GetText() or "") ~= "" and pick.rows[2] and pick.rows[2]:IsShown() then
            pick.rows[2]:GetScript("OnClick")(pick.rows[2])
        end
    end)
    box:SetScript("OnEscapePressed", function() pick:Hide() end)
    pick:SetScript("OnHide", function() box:ClearFocus() end)
    leader:SetScript("OnClick", function()
        if pick:IsShown() then
            pick:Hide()
        elseif BNR:isGuildMaster() then
            BNR:hideTip()
            box:SetText("")
            pick:Offer()
            pick:Show()
        end
    end)
    return leader
end

function UI:paintBigLeader()
    local big = self.big
    local leader = big.leader
    local name, gm = BNR:bigLeader(big.key), BNR:isGuildMaster()
    leader.name:SetText(name or kit.DASH)
    leader.name:SetPoint("CENTER", gm and 6 or 12, 0) -- (between the medal and the end, or the arrow)
    kit.fitLine(leader.name, gm and 162 or 174, 1.08)
    leader.arrow:SetShown(gm)
    if not gm then
        leader.pick:Hide()
    end
end
