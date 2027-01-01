local _, BNR = ...

-- Language of the addon's own windows: English (default) or Vietnamese.
-- Vietnamese needs letters the game's English fonts don't have (ơ ư ạ ế ...), so in Vietnamese
-- every BNR RTR window uses its own font (Fira Sans, SIL Open Font License, Media\Fonts).
-- Chat lines (own chat window and raid / guild chat) use the players' chat font, so they are
-- written without accents ("Roll cho", "Da trao cho") so they show right on every screen.

BNR.FONT_VI = BNR.MEDIA .. "Fonts\\FiraSans-Medium.ttf"
BNR.FONT_VI_BOLD = BNR.MEDIA .. "Fonts\\FiraSans-SemiBold.ttf"
BNR.VI = BNR.VI or {}

BNR.LANGUAGES = {
    { code = "en", name = "English" },
    { code = "vi", name = "Tiếng Việt" },
}

function BNR:language()
    return (self.db and self.db.settings and self.db.settings.language) or "en"
end

-- English text in, the current language out (English when there is no translation)
function BNR.T(text)
    if type(text) ~= "string" or not BNR.db or BNR:language() ~= "vi" then
        return text
    end
    return BNR.VI[text] or text
end

-- Vietnamese without accents, for chat
local PLAIN = {
    ["à"] = "a", ["á"] = "a", ["ả"] = "a", ["ã"] = "a", ["ạ"] = "a", ["ă"] = "a", ["ằ"] = "a", ["ắ"] = "a", ["ẳ"] = "a", ["ẵ"] = "a", ["ặ"] = "a",
    ["â"] = "a", ["ầ"] = "a", ["ấ"] = "a", ["ẩ"] = "a", ["ẫ"] = "a", ["ậ"] = "a",
    ["è"] = "e", ["é"] = "e", ["ẻ"] = "e", ["ẽ"] = "e", ["ẹ"] = "e", ["ê"] = "e", ["ề"] = "e", ["ế"] = "e", ["ể"] = "e", ["ễ"] = "e", ["ệ"] = "e",
    ["ì"] = "i", ["í"] = "i", ["ỉ"] = "i", ["ĩ"] = "i", ["ị"] = "i",
    ["ò"] = "o", ["ó"] = "o", ["ỏ"] = "o", ["õ"] = "o", ["ọ"] = "o", ["ô"] = "o", ["ồ"] = "o", ["ố"] = "o", ["ổ"] = "o", ["ỗ"] = "o", ["ộ"] = "o",
    ["ơ"] = "o", ["ờ"] = "o", ["ớ"] = "o", ["ở"] = "o", ["ỡ"] = "o", ["ợ"] = "o",
    ["ù"] = "u", ["ú"] = "u", ["ủ"] = "u", ["ũ"] = "u", ["ụ"] = "u", ["ư"] = "u", ["ừ"] = "u", ["ứ"] = "u", ["ử"] = "u", ["ữ"] = "u", ["ự"] = "u",
    ["ỳ"] = "y", ["ý"] = "y", ["ỷ"] = "y", ["ỹ"] = "y", ["ỵ"] = "y", ["đ"] = "d",
    ["À"] = "A", ["Á"] = "A", ["Ả"] = "A", ["Ã"] = "A", ["Ạ"] = "A", ["Ă"] = "A", ["Ằ"] = "A", ["Ắ"] = "A", ["Ẳ"] = "A", ["Ẵ"] = "A", ["Ặ"] = "A",
    ["Â"] = "A", ["Ầ"] = "A", ["Ấ"] = "A", ["Ẩ"] = "A", ["Ẫ"] = "A", ["Ậ"] = "A",
    ["È"] = "E", ["É"] = "E", ["Ẻ"] = "E", ["Ẽ"] = "E", ["Ẹ"] = "E", ["Ê"] = "E", ["Ề"] = "E", ["Ế"] = "E", ["Ể"] = "E", ["Ễ"] = "E", ["Ệ"] = "E",
    ["Ì"] = "I", ["Í"] = "I", ["Ỉ"] = "I", ["Ĩ"] = "I", ["Ị"] = "I",
    ["Ò"] = "O", ["Ó"] = "O", ["Ỏ"] = "O", ["Õ"] = "O", ["Ọ"] = "O", ["Ô"] = "O", ["Ồ"] = "O", ["Ố"] = "O", ["Ổ"] = "O", ["Ỗ"] = "O", ["Ộ"] = "O",
    ["Ơ"] = "O", ["Ờ"] = "O", ["Ớ"] = "O", ["Ở"] = "O", ["Ỡ"] = "O", ["Ợ"] = "O",
    ["Ù"] = "U", ["Ú"] = "U", ["Ủ"] = "U", ["Ũ"] = "U", ["Ụ"] = "U", ["Ư"] = "U", ["Ừ"] = "U", ["Ứ"] = "U", ["Ử"] = "U", ["Ữ"] = "U", ["Ự"] = "U",
    ["Ỳ"] = "Y", ["Ý"] = "Y", ["Ỷ"] = "Y", ["Ỹ"] = "Y", ["Ỵ"] = "Y", ["Đ"] = "D",
}

function BNR.plain(text)
    if type(text) ~= "string" or not text:find("[\128-\255]") then
        return text
    end
    return (text:gsub("[\192-\247][\128-\191]*", function(char) return PLAIN[char] or char end))
end

-- For chat: translated, then without accents
function BNR.TC(text)
    return BNR.plain(BNR.T(text))
end

---------------------------------------------------------------------------
-- Fonts: BNR RTR's own copies of the game's font objects. English = same as the game,
-- Vietnamese = Fira Sans at the same size.
---------------------------------------------------------------------------
local FONTS = {
    GameFontNormal = false, GameFontHighlight = false, GameFontDisable = false,
    GameFontNormalSmall = false, GameFontHighlightSmall = false, GameFontDisableSmall = false,
    NumberFontNormal = false, GameFontNormalLarge = true, GameFontHighlightLarge = true, GameFontHighlightHuge = true,
    GameTooltipText = false, GameTooltipHeaderText = true, ChatFontNormal = false,
}
BNR.fontObjects = {}

local function makeFonts()
    if not CreateFont then
        return
    end
    for name in pairs(FONTS) do
        if not BNR.fontObjects[name] then
            BNR.fontObjects[name] = CreateFont("BNRRP_" .. name)
        end
    end
end
makeFonts()

-- always Fira (the "Tiếng Việt" entry of the language menu)
BNR.alwaysViFont = CreateFont and CreateFont("BNRRP_AlwaysVietnamese")
-- (1.1.11) small and bold (the leader on the raid cards): Fira bold in Vietnamese; the game's font has no bold,
-- so in English it is the game's small font with an outline (thicker strokes)
BNR.boldSmallFont = CreateFont and CreateFont("BNRRP_BoldSmall")
-- (1.2.5) headings over a picture: a size up, bold, outlined in both languages
BNR.boldHeadFont = CreateFont and CreateFont("BNRRP_BoldHead")

function BNR:applyFonts()
    local vi = self:language() == "vi"
    for name, bold in pairs(FONTS) do
        local font, original = self.fontObjects[name], _G[name]
        if font and original then
            font:CopyFontObject(original)
            if vi then
                local _, size, flags = original:GetFont()
                if font:SetFont(bold and self.FONT_VI_BOLD or self.FONT_VI, size or 12, flags or "") == false then
                    font:CopyFontObject(original) -- font file not loaded yet (the game needs a restart after an update)
                    self.fontMissing = true
                end
            end
        end
    end
    if self.alwaysViFont and GameFontHighlight then
        self.alwaysViFont:CopyFontObject(GameFontHighlight)
        local _, size, flags = GameFontHighlight:GetFont()
        self.alwaysViFont:SetFont(self.FONT_VI, size or 12, flags or "")
    end
    if self.boldSmallFont and GameFontNormalSmall then
        self.boldSmallFont:CopyFontObject(GameFontNormalSmall)
        local file, size = GameFontNormalSmall:GetFont()
        if not (vi and self.boldSmallFont:SetFont(self.FONT_VI_BOLD, size or 10, "") ~= false) then
            self.boldSmallFont:SetFont(file, size or 10, "OUTLINE")
        end
    end
    if self.boldHeadFont and GameFontNormal then
        self.boldHeadFont:CopyFontObject(GameFontNormal)
        local file, size = GameFontNormal:GetFont()
        if not (vi and self.boldHeadFont:SetFont(self.FONT_VI_BOLD, size or 12, "OUTLINE") ~= false) then
            self.boldHeadFont:SetFont(file, size or 12, "OUTLINE")
        end
    end
end

---------------------------------------------------------------------------
-- Texts that translate themselves: SetText takes the English text and shows the current language.
-- Switching the language shows every one of them again.
---------------------------------------------------------------------------
BNR.texts = setmetatable({}, { __mode = "k" })

-- (1.2.1, user, 24 Dec) English screens: a raid name or note typed in Vietnamese showed boxes, the game's fonts lack
-- those letters. Such a text gets the Vietnamese font at the same size; the next text without them gets the game's back.
BNR.readable = setmetatable({}, { __mode = "k" }) -- the regions looked after

-- letters past Latin-1 (đ ă ơ ư, ạ ế ợ...); é, ö in names are in the game's fonts
function BNR.needsViFont(text)
    return type(text) == "string" and (text:find("[\196-\198][\128-\191]") or text:find("\225[\186\187]")) ~= nil
end

function BNR:fitFont(region, text)
    if region.bnrOwnFont or not region.GetFontObject or not region.GetFont then
        return -- (the letters have Vietnamese fonts of their own)
    end
    local need = self:language() ~= "vi" and BNR.needsViFont(text)
    local own = region.bnrFont
    if not own then
        if not need then
            return -- never needed it: it simply follows its font object
        end
        local object = region:GetFontObject()
        local _, size, flags = region:GetFont()
        if not (object and object.GetFont and size) then
            return
        end
        local name = object.GetName and object:GetName()
        own = { object = object, size = size, flags = flags or "",
                bold = type(name) == "string" and FONTS[(name:gsub("^BNRRP_", ""))] }
    end
    -- From its first Vietnamese text on, this region's font is set by hand each time: giving it the same font object
    -- again does nothing in the game, so the Vietnamese font stayed after switching to English (user, 24 Dec)
    local file = need and (own.bold and self.FONT_VI_BOLD or self.FONT_VI) or own.object:GetFont()
    if file and file ~= region:GetFont() and region:SetFont(file, own.size, own.flags) ~= false then
        region.bnrFont = own
    end
end

-- a text shown as typed (not translated), or a box people type in (typed = true)
function BNR:keepReadable(region, typed)
    self.readable[region] = true
    if typed then
        region:HookScript("OnTextChanged", function(box)
            BNR:fitFont(box, box:GetText())
        end)
    else
        local setText = region.SetText
        region.SetText = function(text, words)
            BNR:fitFont(text, words)
            return setText(text, words)
        end
    end
    return region
end

function BNR:translating(region)
    if not region or region.bnrTranslating then
        return region
    end
    region.bnrTranslating = true
    local setText = region.SetText
    region.SetText = function(self, text)
        self.bnrRaw = text
        local shown = BNR.T(text)
        BNR:fitFont(self, shown)
        return setText(self, shown)
    end
    BNR.texts[region] = true
    return region
end

-- parent:CreateFontString(nil, layer, template) with BNR RTR's font and translation
function BNR:newText(parent, template, layer)
    local fontString = parent:CreateFontString(nil, layer or "OVERLAY", "BNRRP_" .. (template or "GameFontNormal"))
    return self:translating(fontString)
end

function BNR:fontName(template)
    return "BNRRP_" .. template
end

---------------------------------------------------------------------------
-- Tooltip for BNR RTR's own text (the game tooltip keeps the game's font)
---------------------------------------------------------------------------
function BNR:tooltip()
    if not self.tip and CreateFrame then
        self.tip = CreateFrame("GameTooltip", "BNRRPTooltip", UIParent, "GameTooltipTemplate")
    end
    return self.tip
end

-- After AddLine calls: lines in BNR RTR's font
function BNR:fixTooltipFonts(tip)
    tip = tip or self.tip
    if not tip or not tip.NumLines then
        return
    end
    local name = tip:GetName()
    if not name then
        return
    end
    for index = 1, tip:NumLines() or 0 do
        local left, right = _G[name .. "TextLeft" .. index], _G[name .. "TextRight" .. index]
        local font = index == 1 and "BNRRP_GameTooltipHeaderText" or "BNRRP_GameTooltipText"
        -- (a new font resets the colour: a line the tooltip makes for the first time would turn white)
        for _, line in ipairs({ left, right }) do
            if line and line.SetFontObject then
                local r, g, b, a = line:GetTextColor()
                line:SetFontObject(font)
                local need = self:language() ~= "vi" and BNR.needsViFont(line:GetText())
                if need or line.bnrByHand then -- (once set by hand, always: see fitFont)
                    local file, size, flags = _G[font]:GetFont()
                    line:SetFont(need and (index == 1 and self.FONT_VI_BOLD or self.FONT_VI) or file, size or 12, flags or "")
                    line.bnrByHand = true
                end
                if r then
                    line:SetTextColor(r, g, b, a)
                end
            end
        end
    end
end

-- Show BNR RTR's tooltip: title (gold) + lines (white, wrapped)
function BNR:showTip(owner, anchor, title, lines, below)
    local tip = self:tooltip()
    if not tip then
        return
    end
    if below then
        tip:SetOwner(owner, "ANCHOR_NONE")
        tip:ClearAllPoints()
        tip:SetPoint("TOPLEFT", below, "BOTTOMLEFT", 0, -2)
    else
        tip:SetOwner(owner, anchor or "ANCHOR_LEFT")
    end
    if title then
        tip:AddLine(BNR.T(title), 1, 0.82, 0)
    end
    for _, line in ipairs(lines or {}) do
        if type(line) == "table" then
            tip:AddLine(BNR.T(line[1]), line[2], line[3], line[4], line[5])
        elseif line then
            tip:AddLine(BNR.T(line), 1, 1, 1, true)
        end
    end
    self:fixTooltipFonts(tip)
    tip:Show()
    self:fixTooltipFonts(tip)
    -- a solid background: a button behind it doesn't tint its lines
    if type(tip.NineSlice) == "table" and tip.NineSlice.SetCenterColor then
        tip.NineSlice:SetCenterColor(0.04, 0.04, 0.06, 0.97)
    elseif tip.SetBackdropColor then
        tip:SetBackdropColor(0.04, 0.04, 0.06, 0.97)
    end
    if tip.bnrSolid then
        tip.bnrSolid:Hide() -- (one tooltip for the whole addon: only for who asks, see solidTip)
    end
end

-- After showTip: nothing shows through (the game's own tooltip background is see-through, whatever its colour)
function BNR:solidTip()
    local tip = self.tip
    if not tip or not tip.CreateTexture then
        return
    end
    if not tip.bnrSolid then
        tip.bnrSolid = tip:CreateTexture(nil, "BACKGROUND", nil, -8)
        tip.bnrSolid:SetPoint("TOPLEFT", 3, -3)
        tip.bnrSolid:SetPoint("BOTTOMRIGHT", -3, 3)
        tip.bnrSolid:SetColorTexture(0.04, 0.04, 0.06, 1)
    end
    tip.bnrSolid:Show()
end

function BNR:hideTip()
    if self.tip then
        self.tip:Hide()
    end
end

---------------------------------------------------------------------------
-- Small game popups (Yes / No): BNR RTR's text and font while ours is up, the game's again after
---------------------------------------------------------------------------
local function popupParts(popup)
    local parts = { popup.text or popup.Text }
    for index = 1, 4 do
        local button = popup["button" .. index] or (popup.ButtonContainer and popup.ButtonContainer["Button" .. index])
        if button and button.GetFontString then
            table.insert(parts, button:GetFontString())
        end
    end
    return parts
end

function BNR:popupFontOn(popup)
    if not popup then
        return
    end
    local vi = self:language() == "vi"
    popup.bnrFonts = {}
    for _, part in ipairs(popupParts(popup)) do
        if part and part.GetFont and (vi or (part.GetText and BNR.needsViFont(part:GetText()))) then
            local file, size, flags = part:GetFont()
            popup.bnrFonts[part] = { file, size, flags }
            part:SetFont(self.FONT_VI, size or 13, flags or "")
        end
    end
end

function BNR:popupFontOff(popup)
    if not popup or not popup.bnrFonts then
        return
    end
    for part, font in pairs(popup.bnrFonts) do
        if font[1] then
            part:SetFont(font[1], font[2], font[3])
        end
    end
    popup.bnrFonts = nil
end

-- StaticPopup_Show with the texts in the current language
function BNR:popup(name, english, button1, button2, button3, ...)
    local dialog = StaticPopupDialogs[name]
    if not dialog then
        return
    end
    dialog.text = BNR.T(english)
    dialog.button1 = BNR.T(button1 or "Yes")
    dialog.button2 = button2 ~= false and BNR.T(button2 or "No") or nil -- false: one button only
    if button3 then
        dialog.button3 = BNR.T(button3)
    end
    if not dialog.bnrHooked then
        dialog.bnrHooked = true
        -- "Yes" is checked again when it is pressed: the same guild's data as when the question was asked
        -- (not another guild / the Lab), and the dialog's own check (dialog.stillValid(data): the raid still
        -- there, still allowed...). Something changed meanwhile: nothing is done, and the player is told.
        local onAccept = dialog.OnAccept
        if onAccept then
            dialog.OnAccept = function(popup, data, ...)
                if popup and popup.bnrStore and popup.bnrStore ~= BNR:store() then
                    BNR:print("|cffff8040" .. BNR.T("Things changed meanwhile: nothing was done.") .. "|r")
                    return
                end
                if dialog.stillValid and not dialog.stillValid(data) then
                    BNR:print("|cffff8040" .. BNR.T("Things changed meanwhile: nothing was done.") .. "|r")
                    return
                end
                return onAccept(popup, data, ...)
            end
        end
        local onShow, onHide = dialog.OnShow, dialog.OnHide
        dialog.OnShow = function(popup, ...)
            BNR:popupFontOn(popup)
            if onShow then return onShow(popup, ...) end
        end
        dialog.OnHide = function(popup, ...)
            BNR:popupFontOff(popup)
            if onHide then return onHide(popup, ...) end
        end
    end
    local popup = StaticPopup_Show(name, ...)
    if popup then
        popup.bnrStore = self:store()
    end
    return popup
end

-- an open question whose raid went away meanwhile (cancelled by someone else...) closes by itself
-- (only the dialogs that say so: closeWhenInvalid)
BNR:onRefresh(function()
    if not StaticPopup_Visible then
        return
    end
    for name, dialog in pairs(StaticPopupDialogs) do
        if dialog.closeWhenInvalid and dialog.stillValid then
            -- (the game returns the dialog's NAME first, then the dialog: reading .data from the name gave nil,
            -- so every such question closed at the next refresh, a second or two after it opened)
            local first, second = StaticPopup_Visible(name)
            local popup = type(second) == "table" and second or (type(first) == "table" and first) or nil
            if popup and not dialog.stillValid(popup.data) then
                StaticPopup_Hide(name)
            end
        end
    end
end)

---------------------------------------------------------------------------
-- Switching
---------------------------------------------------------------------------
function BNR:setLanguage(code)
    if code ~= "en" and code ~= "vi" then
        return
    end
    self.db.settings.language = code
    self:applyFonts()
    for region in pairs(self.texts) do
        if region.bnrRaw ~= nil then
            region:SetText(region.bnrRaw)
        end
    end
    for region in pairs(self.readable) do
        self:fitFont(region, region:GetText())
    end
    if self.UI and self.UI.refreshEditor then
        self.UI:refreshEditor() -- (the raid form isn't one of the pages refreshAll paints)
    end
    self:refreshAll()
    self:print(code == "vi" and "Ngon ngu: Tieng Viet." or "Language: English.")
    if code == "vi" and self.fontMissing then
        self:print("|cffff4040Font tieng Viet chua duoc nap: thoat game mo lai (khong chi /reload).|r")
    end
end

BNR:applyFonts() -- English copies right away, so nothing is ever without a font
BNR:whenLoaded(function()
    BNR:applyFonts()
end)
