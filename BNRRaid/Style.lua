local _, BNR = ...

-- Look & feel in the spirit of Mastercraft: dark stone background, gold border, gold title plate,
-- red buttons, gold upper-case section headers. Only textures that ship with the game are used.

local Style = {}
BNR.Style = Style

Style.GOLD = { 1, 0.82, 0 }
Style.QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"

local FRAME_BACKDROP = {
    bgFile = "Interface\\FrameGeneral\\UI-Background-Rock",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border",
    tile = true, tileSize = 256, edgeSize = 24,
    insets = { left = 6, right = 6, top = 6, bottom = 6 },
}

local INSET_BACKDROP = {
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = false, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

local function applyBackdrop(frame, backdrop)
    if not frame.SetBackdrop and BackdropTemplateMixin then
        Mixin(frame, BackdropTemplateMixin)
    end
    if frame.SetBackdrop then
        frame:SetBackdrop(backdrop)
    end
end

function Style:itemIcon(itemOrLink)
    local itemID = type(itemOrLink) == "number" and itemOrLink or BNR:itemIDFromLink(itemOrLink)
    if not itemID then
        return self.QUESTION
    end
    -- GetItemInfoInstant works even when the item isn't cached yet
    local getInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if getInstant then
        local icon = select(5, getInstant(itemID))
        if icon then
            return icon
        end
    end
    local fromInfo = select(10, BNR.getItemInfo and BNR.getItemInfo(itemID))
    if fromInfo then
        return fromInfo
    end
    if C_Item and C_Item.GetItemIconByID then
        return C_Item.GetItemIconByID(itemID) or self.QUESTION
    end
    return self.QUESTION
end

-- 1 = binds when picked up (only those have the 4 hour trade window)
function Style:bindType(link)
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not getInfo or not link then
        return nil
    end
    return select(14, getInfo(link))
end

function Style:tooltip(owner, title, lines)
    owner:SetScript("OnEnter", function(self)
        local t = type(title) == "function" and title() or title
        local body = type(lines) == "function" and lines() or lines
        BNR:showTip(self, "ANCHOR_LEFT", t, body)
    end)
    owner:SetScript("OnLeave", function()
        BNR:hideTip()
    end)
end

function Style:itemTooltip(owner, getLink)
    owner:SetScript("OnEnter", function(self)
        local link = getLink(self)
        if link and link:find("|H") then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetHyperlink(link)
            GameTooltip:Show()
        end
    end)
    owner:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
end

-- Red button exactly like "Create" in the game's profession window:
-- three slices (left cap, stretched middle, right cap) of the game's own button art.
local BUTTON_UP = BNR.MEDIA .. "ButtonUp"
local BUTTON_DISABLED = BNR.MEDIA .. "ButtonDisabled"
local SLICES = {
    { 0, 28 / 128 },            -- left cap
    { 29 / 128, 55 / 128 },     -- middle (stretched)
    { 56 / 128, 84 / 128 },     -- right cap
}
local SLICE_BOTTOM = 84 / 128

local function threeSlice(button, layer, blend)
    local parts = {}
    for index = 1, 3 do
        local part = button:CreateTexture(nil, layer)
        part:SetTexCoord(SLICES[index][1], SLICES[index][2], 0, SLICE_BOTTOM)
        if blend then
            part:SetBlendMode(blend)
        end
        parts[index] = part
    end
    parts[1]:SetPoint("TOPLEFT")
    parts[1]:SetPoint("BOTTOMLEFT")
    parts[3]:SetPoint("TOPRIGHT")
    parts[3]:SetPoint("BOTTOMRIGHT")
    parts[2]:SetPoint("TOPLEFT", parts[1], "TOPRIGHT")
    parts[2]:SetPoint("BOTTOMRIGHT", parts[3], "BOTTOMLEFT")
    return parts
end

function Style:button(parent, text, width, onClick)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width, 22)
    local art = threeSlice(button, "BACKGROUND")
    local glow = threeSlice(button, "HIGHLIGHT", "ADD")

    local state = "up"
    local function paint()
        local file = state == "disabled" and BUTTON_DISABLED or BUTTON_UP
        local shade = state == "pressed" and 0.72 or 1
        local cap = math.floor((button:GetHeight() or 22) / 3 + 0.5) -- caps keep the art's shape
        cap = math.min(cap, (button:GetWidth() or width) / 2)
        local tint = button.tint
        for index = 1, 3 do
            art[index]:SetTexture(file)
            if tint then
                -- a gold / other colored button: the red art without its color, tinted
                art[index]:SetDesaturated(true)
                art[index]:SetVertexColor(tint[1] * shade, tint[2] * shade, tint[3] * shade)
            else
                art[index]:SetVertexColor(shade, shade, shade)
            end
            glow[index]:SetTexture(BUTTON_UP)
            glow[index]:SetAlpha(0.22)
        end
        art[1]:SetWidth(cap)
        art[3]:SetWidth(cap)
        glow[1]:SetWidth(cap)
        glow[3]:SetWidth(cap)
    end
    button:SetScript("OnSizeChanged", paint)
    button:SetScript("OnMouseDown", function(self) if self:IsEnabled() then state = "pressed" paint() end end)
    button:SetScript("OnMouseUp", function(self) state = self:IsEnabled() and "up" or "disabled" paint() end)
    button:SetScript("OnEnable", function() state = "up" paint() end)
    button:SetScript("OnDisable", function() state = "disabled" paint() end)

    button:SetNormalFontObject("BNRRP_GameFontNormal")
    button:SetHighlightFontObject("BNRRP_GameFontHighlight")
    button:SetDisabledFontObject("BNRRP_GameFontDisable")
    button:SetPushedTextOffset(1, -1)
    BNR:translating(button)
    button:SetText(text)
    button:SetScript("OnClick", onClick)
    function button:SetTint(r, g, b)
        self.tint = r and { r, g, b } or nil
        paint()
    end
    paint()
    return button
end

-- Gold upper-case header with a thin gold line under it
function Style:section(parent, text, width)
    local label = BNR:newText(parent, "GameFontNormal", "OVERLAY")
    label:SetText(text:upper())
    label:SetJustifyH("LEFT")
    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(1, 0.82, 0, 0.35)
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -3)
    line:SetWidth(width or 200)
    label.line = line
    return label
end

-- Brown header bar with gold text and a "-" / "+" on the right, like "Professions" in the game's Skills window.
-- onToggle(collapsed) makes it clickable.
local BAR_BACKDROP = {
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = false, edgeSize = 10,
    insets = { left = 2, right = 2, top = 2, bottom = 2 },
}

local function setGradient(texture, top, bottom)
    local ok = pcall(function()
        texture:SetColorTexture(1, 1, 1, 1)
        texture:SetGradient("VERTICAL", CreateColor(bottom[1], bottom[2], bottom[3], 1), CreateColor(top[1], top[2], top[3], 1))
    end)
    if not ok then
        texture:SetColorTexture(top[1], top[2], top[3], 1)
    end
end
Style.setGradient = setGradient

function Style:sectionBar(parent, width, height, onToggle)
    local bar = CreateFrame("Button", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    bar:SetSize(width, height or 26)
    applyBackdrop(bar, BAR_BACKDROP)
    if bar.SetBackdropColor then
        bar:SetBackdropColor(0, 0, 0, 0)
        bar:SetBackdropBorderColor(0.55, 0.42, 0.24, 1)
    end
    local bg = bar:CreateTexture(nil, "BACKGROUND")
    bg:SetPoint("TOPLEFT", 2, -2)
    bg:SetPoint("BOTTOMRIGHT", -2, 2)
    setGradient(bg, { 0.25, 0.17, 0.10 }, { 0.16, 0.11, 0.07 })
    bar.bg = bg -- (1.1.12: the sign-up bar turns green)
    local shine = bar:CreateTexture(nil, "BORDER")
    shine:SetPoint("TOPLEFT", 3, -3)
    shine:SetPoint("TOPRIGHT", -3, -3)
    shine:SetHeight(1)
    shine:SetColorTexture(0.79, 0.64, 0.35, 0.35)

    bar.text = BNR:newText(bar, "GameFontNormal", "OVERLAY")
    bar.text:SetPoint("LEFT", 12, 0)
    bar.text:SetJustifyH("LEFT")

    -- the "-" (and the "|" that makes it a "+")
    bar.dash = bar:CreateTexture(nil, "OVERLAY")
    bar.dash:SetSize(12, 3)
    bar.dash:SetPoint("RIGHT", -12, 0)
    bar.dash:SetColorTexture(1, 0.82, 0, 1)
    bar.plus = bar:CreateTexture(nil, "OVERLAY")
    bar.plus:SetSize(3, 12)
    bar.plus:SetPoint("CENTER", bar.dash, "CENTER")
    bar.plus:SetColorTexture(1, 0.82, 0, 1)
    bar.plus:Hide()

    function bar:SetCollapsed(collapsed)
        self.collapsed = collapsed
        self.plus:SetShown(collapsed and true or false)
    end
    if onToggle then
        bar:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        bar:SetScript("OnClick", function(self)
            self:SetCollapsed(not self.collapsed)
            onToggle(self.collapsed)
        end)
    else
        bar.dash:Hide()
        bar:EnableMouse(false)
    end
    return bar
end

-- Progress bar with a thin frame and centered text, like the reputation / skill bars
function Style:bar(parent, width, height)
    local holder = CreateFrame("Frame", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    holder:SetSize(width, height)
    applyBackdrop(holder, { bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 8, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
    if holder.SetBackdropColor then
        holder:SetBackdropColor(0.04, 0.035, 0.025, 1)
        holder:SetBackdropBorderColor(0.6, 0.54, 0.42, 1)
    end
    local status = CreateFrame("StatusBar", nil, holder)
    status:SetPoint("TOPLEFT", 2, -2)
    status:SetPoint("BOTTOMRIGHT", -2, 2)
    status:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    status:SetMinMaxValues(0, 1)
    holder.status = status
    holder.text = BNR:newText(status, "GameFontHighlightSmall", "OVERLAY")
    holder.text:SetPoint("CENTER", holder, "CENTER", 0, 0)
    function holder:SetBar(fraction, text, r, g, b)
        self.status:SetValue(math.max(0, math.min(1, fraction or 0)))
        self.status:SetStatusBarColor(r or 0.2, g or 0.6, b or 0.25)
        self.text:SetText(text or "")
    end
    return holder
end

-- Dark panel with a thin gold edge
function Style:inset(parent)
    if C_XMLUtil and C_XMLUtil.GetTemplateInfo and C_XMLUtil.GetTemplateInfo("InsetFrameTemplate") then
        return CreateFrame("Frame", nil, parent, "InsetFrameTemplate")
    end
    local panel = CreateFrame("Frame", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    applyBackdrop(panel, INSET_BACKDROP)
    if panel.SetBackdropColor then
        panel:SetBackdropColor(0, 0, 0, 0.45)
        panel:SetBackdropBorderColor(1, 0.82, 0, 0.55)
    end
    return panel
end

-- Icons that are not item icons: a speaker (sound). Atlas on new clients, old texture otherwise.
local SPECIAL_ICONS = {
    speaker = { atlas = { "chatframe-button-icon-speaker-on", "voicechat-icon-speaker" }, file = "Interface\\Common\\VoiceChat-Speaker", pad = true },
}

function Style:setIcon(texture, icon)
    local special = SPECIAL_ICONS[icon]
    if not special then
        texture:SetTexture(icon)
        texture:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        return
    end
    for _, atlas in ipairs(special.atlas) do
        if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) then
            texture:SetAtlas(atlas)
            return
        end
    end
    texture:SetTexture(special.file)
    texture:SetTexCoord(0, 1, 0, 1)
end

-- Square icon button for the tool bar. isOn() makes it a toggle with a green/red light.
function Style:iconButton(parent, size, icon, title, lines, onClick, isOn)
    local button = CreateFrame("Button", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    button:SetSize(size, size)
    applyBackdrop(button, { edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
    if button.SetBackdropBorderColor then
        button:SetBackdropBorderColor(1, 0.82, 0, 0.8)
    end
    local bg = button:CreateTexture(nil, "BACKGROUND")
    bg:SetPoint("TOPLEFT", 2, -2)
    bg:SetPoint("BOTTOMRIGHT", -2, 2)
    bg:SetColorTexture(0, 0, 0, 0.6)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetPoint("TOPLEFT", 3, -3)
    button.icon:SetPoint("BOTTOMRIGHT", -3, 3)
    Style:setIcon(button.icon, icon)
    button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")

    button.light = button:CreateTexture(nil, "OVERLAY")
    button.light:SetSize(10, 10)
    button.light:SetPoint("BOTTOMRIGHT", 1, -1)
    button.light:Hide()

    button.isOn = isOn
    function button:Refresh()
        if self.isOn then
            local on = self.isOn()
            self.light:SetTexture(on and "Interface\\COMMON\\Indicator-Green" or "Interface\\COMMON\\Indicator-Red")
            self.light:Show()
            self.icon:SetDesaturated(not on)
        end
    end

    button:SetScript("OnClick", function(self)
        onClick(self)
        self:Refresh()
        if BNR.tip and BNR.tip:IsOwned(self) then
            self:GetScript("OnEnter")(self)
        end
    end)
    Style:tooltip(button, title, function()
        local body = {}
        for _, line in ipairs(type(lines) == "function" and lines() or lines or {}) do
            table.insert(body, line)
        end
        if isOn then
            table.insert(body, BNR.T(isOn() and "|cff40ff40Currently ON|r  -  click to Off" or "|cffff6060Currently OFF|r  -  click to On"))
        end
        return body
    end)
    button:Refresh()
    return button
end

---------------------------------------------------------------------------
-- Window: gold title plate, minimize + close buttons in the top right.
-- frame.body holds the full layout, frame.compact the minimized layout.
---------------------------------------------------------------------------
local function hasTemplate(name)
    if C_XMLUtil and C_XMLUtil.GetTemplateInfo then
        return C_XMLUtil.GetTemplateInfo(name) ~= nil
    end
    return false
end

local function hasAtlas(name)
    return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name) ~= nil
end

-- Small red button with a "-" (minimize) or "+" (restore), like a window title bar
local function smallRedButton(parent, label, size)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(size, size)
    button:SetText(label)
    local fs = button:GetFontString()
    if fs then
        fs:SetFontObject(size >= 22 and "BNRRP_GameFontHighlightHuge" or "BNRRP_GameFontHighlightLarge")
        fs:ClearAllPoints()
        fs:SetPoint("CENTER", 0, 1)
    end
    return button
end
Style.smallRedButton = smallRedButton

-- Red square button with the arrow, like the game's Guild & Communities window.
-- "condense" = arrow in (make small), "expand" = arrow out (make big).
local function arrowButton(parent, kind, width, height)
    local atlas = kind == "condense" and "RedButton-Condense" or "RedButton-Expand"
    if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) then
        local button = CreateFrame("Button", nil, parent)
        button:SetSize(width, height)
        button:SetNormalAtlas(atlas)
        button:SetPushedAtlas(atlas .. "-pressed")
        if C_Texture.GetAtlasInfo(atlas .. "-disabled") then
            button:SetDisabledAtlas(atlas .. "-disabled")
        end
        button:SetHighlightAtlas("RedButton-Highlight", "ADD")
        return button
    end
    -- older clients: the old small / big window buttons
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width + 8, height + 8)
    button:SetNormalTexture(kind == "condense" and "Interface\\Buttons\\UI-Panel-SmallerButton-Up" or "Interface\\Buttons\\UI-Panel-BiggerButton-Up")
    button:SetPushedTexture(kind == "condense" and "Interface\\Buttons\\UI-Panel-SmallerButton-Down" or "Interface\\Buttons\\UI-Panel-BiggerButton-Down")
    button:SetHighlightTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Highlight", "ADD")
    return button
end

-- Compact view: its own small window (thin gold border, dark background, title, + and X)
local COMPACT_BACKDROP = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 14,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

local function buildCompact(frame)
    local compact = CreateFrame("Frame", nil, UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    applyBackdrop(compact, COMPACT_BACKDROP)
    if compact.SetBackdropColor then
        compact:SetBackdropColor(0.07, 0.05, 0.03, 0.94)
        compact:SetBackdropBorderColor(0.85, 0.68, 0.3, 1)
    end
    compact:SetSize(220, 60)
    compact:SetFrameStrata("DIALOG")
    compact:SetToplevel(true)
    compact:SetClampedToScreen(true)
    compact:SetMovable(true)
    compact:EnableMouse(true)
    compact:RegisterForDrag("LeftButton")
    compact:SetScript("OnDragStart", compact.StartMoving)
    compact:SetScript("OnDragStop", compact.StopMovingOrSizing)

    local bar = compact:CreateTexture(nil, "BORDER")
    bar:SetPoint("TOPLEFT", 4, -4)
    bar:SetPoint("TOPRIGHT", -4, -4)
    bar:SetHeight(18)
    bar:SetColorTexture(0.25, 0.17, 0.08, 0.9)
    compact.titleBar = bar

    compact.title = BNR:newText(compact, "GameFontNormalSmall", "OVERLAY")
    compact.title:SetPoint("LEFT", bar, "LEFT", 6, 0)
    compact.title:SetPoint("RIGHT", bar, "RIGHT", -46, 0)
    compact.title:SetJustifyH("LEFT")
    compact.title:SetWordWrap(false)

    compact.closeButton = CreateFrame("Button", nil, compact, "UIPanelCloseButton")
    compact.closeButton:SetSize(20, 20)
    compact.closeButton:SetPoint("RIGHT", bar, "RIGHT", 2, 0)
    compact.closeButton:SetScript("OnClick", function()
        frame.minimized = false
        compact:Hide()
        if frame.onClose then
            frame.onClose()
        end
    end)
    compact.restoreButton = arrowButton(compact, "expand", 20, 20)
    compact.restoreButton:SetPoint("RIGHT", compact.closeButton, "LEFT", 0, 0)
    compact.restoreButton:SetFrameLevel(compact.closeButton:GetFrameLevel() or compact:GetFrameLevel())
    compact.restoreButton:SetScript("OnClick", function()
        frame:SetMinimized(false)
    end)
    Style:tooltip(compact.restoreButton, "Full view", { "Show the full window again." })
    compact:Hide()
    return compact
end

-- Fold / unfold animation: a frame shaped like the window shrinks (or grows) into the other view,
-- which then fades in. The real windows switch right away; only the picture moves.
local ghost
local function ghostFrame()
    if ghost then
        return ghost
    end
    ghost = CreateFrame("Frame", nil, UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    ghost:SetFrameStrata("DIALOG")
    if ghost.SetBackdrop then
        ghost:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
                            insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        ghost:SetBackdropColor(0.09, 0.06, 0.04, 0.92)
        ghost:SetBackdropBorderColor(0.85, 0.68, 0.3, 1)
    end
    ghost:Hide()
    return ghost
end

local DURATION = 0.18

local function animateSwitch(from, to, right, top)
    if not UIParent.GetEffectiveScale or not from.GetEffectiveScale then
        return
    end
    local base = tonumber((UIParent:GetEffectiveScale()))
    local fromEff, toEff = tonumber((from:GetEffectiveScale())), tonumber((to:GetEffectiveScale()))
    if not base or not fromEff or not toEff or base <= 0 then
        return
    end
    local fromScale, toScale = fromEff / base, toEff / base
    local fw, fh = (tonumber((from:GetWidth())) or 0) * fromScale, (tonumber((from:GetHeight())) or 0) * fromScale
    local tw, th = (tonumber((to:GetWidth())) or 0) * toScale, (tonumber((to:GetHeight())) or 0) * toScale
    if fw <= 0 or tw <= 0 or not right or not top then
        return
    end
    local box = ghostFrame()
    if box.target and box.target ~= to then
        box.target:SetAlpha(1) -- an unfinished switch: show its window fully
    end
    box.target = to
    box:ClearAllPoints()
    box:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", right * fromScale, top * fromScale)
    box:SetSize(fw, fh)
    box:SetAlpha(1)
    box:Show()
    to:SetAlpha(0)
    local elapsed = 0
    box:SetScript("OnUpdate", function(self, step)
        elapsed = elapsed + step
        local t = math.min(1, elapsed / DURATION)
        local eased = 1 - (1 - t) * (1 - t) -- quick start, soft landing
        self:SetSize(fw + (tw - fw) * eased, fh + (th - fh) * eased)
        to:SetAlpha(t < 0.6 and 0 or (t - 0.6) / 0.4)
        if t >= 1 then
            self:SetScript("OnUpdate", nil)
            self:Hide()
            self.target = nil
            to:SetAlpha(1)
        end
    end)
end

local function setMinimized(frame, minimized)
    if frame.minimized == minimized and (frame:IsShown() or frame.compact:IsShown()) then
        return
    end
    local from = minimized and frame or frame.compact
    local to = minimized and frame.compact or frame
    local wasShown = from:IsShown()
    local right, top = from:GetRight(), from:GetTop()
    frame.minimized = minimized
    if minimized and not frame.onMinimize then
        frame.compact.title:SetText(frame.title:GetText() or "")
        frame.compact:SetSize(220, 28)
    end
    if right and top then
        -- the two views can have different sizes (scales): keep the same top right corner on screen
        local fromEff, toEff = tonumber((from:GetEffectiveScale())), tonumber((to:GetEffectiveScale()))
        local ratio = (fromEff and toEff and toEff > 0) and fromEff / toEff or 1
        to:ClearAllPoints()
        to:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", right * ratio, top * ratio)
    end
    to:Show()
    from:Hide()
    if frame.onMinimize then
        frame.onMinimize(minimized) -- lays out the new view, so its size is known for the animation
    end
    if wasShown then
        animateSwitch(from, to, right, top)
    end
end

-- Open / close whichever view (full or compact) the window is in
local function openWindow(frame)
    if frame.minimized then
        -- a compact view never placed yet (first open in a dungeon / in combat) has no position at all,
        -- so the game would not draw it: put it where the full window stands
        if frame.compact:GetNumPoints() == 0 then
            local right, top = frame:GetRight(), frame:GetTop()
            if right and top then
                frame.compact:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", right, top)
            else
                frame.compact:SetPoint("TOP", UIParent, "TOP", 0, -150)
            end
        end
        frame.compact:Show()
    else
        frame:Show()
    end
end

local function closeWindow(frame)
    frame:Hide()
    frame.compact:Hide()
end

local function isOpen(frame)
    return frame:IsShown() or frame.compact:IsShown()
end

-- The game's own window look (dark panel, thin gold trim, red X, round portrait).
-- Older clients without that template get a gold-border backdrop instead.
function Style:window(name, title, width, height, portrait)
    local modern = hasTemplate("PortraitFrameTemplate")
    local frame = CreateFrame("Frame", name, UIParent, modern and "PortraitFrameTemplate" or (BackdropTemplateMixin and "BackdropTemplate" or nil))
    frame:SetSize(width, height)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame.modern = modern

    if modern then
        frame.closeButton = frame.CloseButton
        frame.portraitFrame = frame.PortraitContainer or frame.portrait
        local text = (frame.TitleContainer and frame.TitleContainer.TitleText) or frame.TitleText
        frame.titleHolder = frame.TitleContainer or text
        frame.title = text or BNR:newText(frame, "GameFontNormal", "OVERLAY")
        if text then
            if text.SetFontObject then text:SetFontObject("BNRRP_GameFontNormal") end
            BNR:translating(text)
        end
        if not text then
            frame.title:SetPoint("TOP", 0, -5)
        end
        if frame.SetPortraitToAsset then
            pcall(frame.SetPortraitToAsset, frame, portrait or "Interface\\Icons\\INV_Misc_Bag_10")
        end
    else
        applyBackdrop(frame, FRAME_BACKDROP)
        if frame.SetBackdropColor then
            frame:SetBackdropColor(0.55, 0.55, 0.55, 1)
        end
        local shade = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
        shade:SetPoint("TOPLEFT", 6, -6)
        shade:SetPoint("BOTTOMRIGHT", -6, 6)
        shade:SetColorTexture(0, 0, 0, 0.45)
        frame.title = BNR:newText(frame, "GameFontNormal", "OVERLAY")
        frame.title:SetPoint("TOP", 0, -10)
        frame.titleHolder = frame.title
        frame.closeButton = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
        frame.closeButton:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, -2)
    end
    frame.title:SetText(title)
    frame.titleText = frame.title

    -- darker grey background than the game's default
    local darken = frame:CreateTexture(nil, "BACKGROUND", nil, 7)
    if frame.Bg then
        darken:SetAllPoints(frame.Bg)
    else
        darken:SetPoint("TOPLEFT", 6, -6)
        darken:SetPoint("BOTTOMRIGHT", -6, 6)
    end
    darken:SetColorTexture(0, 0, 0, 0.38)
    frame.darken = darken

    -- same size as the red X next to it
    local closeW, closeH = frame.closeButton:GetSize()
    frame.minButton = arrowButton(frame, "condense", closeW or 24, closeH or 24)
    frame.minButton:SetPoint("RIGHT", frame.closeButton, "LEFT", 0, 0)
    frame.minButton:Hide() -- BNR RTR doesn't use the compact view
    frame.minButton:SetFrameLevel(frame.closeButton:GetFrameLevel() or frame:GetFrameLevel())
    -- keep a long title away from the buttons
    frame.title:ClearAllPoints()
    local buttonsWidth = (closeW or 24) + 6
    if frame.TitleContainer then
        frame.title:SetPoint("LEFT", frame.TitleContainer, "LEFT", 4, 0)
        frame.title:SetPoint("RIGHT", frame.TitleContainer, "RIGHT", -buttonsWidth, 0)
    else
        local y = frame.modern and -12 or -14
        frame.title:SetPoint("LEFT", frame, "TOPLEFT", frame.modern and 60 or 16, y)
        frame.title:SetPoint("RIGHT", frame, "TOPRIGHT", -(2 * (closeW or 24) + 10), y)
    end
    frame.title:SetJustifyH("CENTER")
    frame.title:SetWordWrap(false)
    frame.minButton:SetScript("OnClick", function()
        frame:SetMinimized(not frame.minimized)
    end)
    Style:tooltip(frame.minButton, "Compact", { "Shrink this window so it doesn't block your screen during the raid.", "Click the arrow on the small window to get the full one back." })

    frame.body = CreateFrame("Frame", nil, frame)
    frame.body:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -24)
    frame.body:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)

    frame.compact = buildCompact(frame)
    frame.compact.owner = frame

    frame.SetMinimized = setMinimized
    frame.Open = openWindow
    frame.Close = closeWindow
    -- the red X hides the window itself: the game's own way goes through its panel manager, which a fight
    -- blocks (the X did nothing in combat, only Escape worked)
    frame.closeButton:SetScript("OnClick", function()
        if frame.onClose then
            pcall(frame.onClose)
        end
        frame:Close()
    end)
    frame.IsOpen = isOpen
    if name then
        table.insert(UISpecialFrames, name) -- Escape closes it
    end
    frame:Hide()
    return frame
end

-- No round portrait and no title text (the main window, its logo is there instead): the game's own frame with a plain corner
function Style:plainTop(frame)
    if frame.modern and ButtonFrameTemplate_HidePortrait then
        pcall(ButtonFrameTemplate_HidePortrait, frame)
    end
    if frame.portraitFrame then
        frame.portraitFrame:Hide()
    end
    frame.title:Hide()
end

-- Faint Blades N Roses emblem behind a window's content
function Style:watermark(parent, size, alpha)
    local mark = parent:CreateTexture(nil, "BACKGROUND", nil, 1)
    mark:SetTexture(BNR.MEDIA .. "Watermark")
    mark:SetSize(size, size)
    mark:SetAlpha(alpha or 0.1)
    return mark
end

-- Corner grip: drag to scale a window between 50% and 150% (like the map's resize corner).
-- The top left corner stays put. The scale is saved under BNR.db.settings.scales[key].
-- Resize grip in a bottom corner of a window (50% - 150%).
-- corner: "BOTTOMRIGHT" (the top left corner stays put) or "BOTTOMLEFT" (the top right corner stays put).
-- apply(scale) sets the scale; onStart / onStop(scale) run around the drag.
function Style:resizeGrip(target, corner, apply, onStart, onStop)
    local left = corner == "BOTTOMLEFT"
    local grip = CreateFrame("Button", nil, target)
    grip:SetSize(18, 18)
    grip:SetPoint(corner, target, corner, left and 4 or -4, 4)
    grip:SetFrameLevel((target:GetFrameLevel() or 1) + 30)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    if left then
        -- mirrored for the bottom left corner
        for _, texture in ipairs({ grip:GetNormalTexture(), grip:GetPushedTexture(), grip:GetHighlightTexture() }) do
            if texture and texture.SetTexCoord then
                texture:SetTexCoord(1, 0, 0, 1)
            end
        end
    end
    Style:tooltip(grip, "Drag: resize", { "Make this window smaller or bigger (50% - 150%)." })

    grip:SetScript("OnMouseDown", function()
        local startScale = target:GetScale()
        local es = target:GetEffectiveScale()
        local x0, top = left and target:GetRight() or target:GetLeft(), target:GetTop()
        if not x0 or not top then
            return
        end
        x0, top = x0 * es, top * es
        local startX = GetCursorPosition()
        local width = target:GetWidth() * es
        if onStart then onStart() end
        grip:SetScript("OnUpdate", function()
            local x = GetCursorPosition()
            local grow = left and (startX - x) or (x - startX)
            local scale = math.max(0.5, math.min(1.5, startScale * (width + grow) / width))
            apply(scale)
            local nes = target:GetEffectiveScale()
            target:ClearAllPoints()
            target:SetPoint(left and "TOPRIGHT" or "TOPLEFT", UIParent, "BOTTOMLEFT", x0 / nes, top / nes)
        end)
    end)
    grip:SetScript("OnMouseUp", function()
        grip:SetScript("OnUpdate", nil)
        if onStop then onStop(target:GetScale()) end
    end)
    return grip
end

-- Full view grip (the compact view gets its own, see Style:compactGrip)
function Style:scaleGrip(frame, key, corner)
    local function apply(scale)
        frame:SetScale(scale)
    end
    frame.ApplyScale = apply
    apply(BNR.db.settings.scales[key] or 1)
    local grip = Style:resizeGrip(frame, corner or "BOTTOMRIGHT", apply, nil, function(scale)
        BNR.db.settings.scales[key] = scale
        if frame.onRescale then
            frame.onRescale(scale)
        end
    end)
    frame.scaleGripButton = grip
    return grip
end

-- Compact view grip: its own size, remembered under key (starts at the full view's size)
function Style:compactGrip(frame, key, fullKey, corner, onStart, onStop)
    local compact = frame.compact
    local function apply(scale)
        compact:SetScale(scale)
    end
    compact.ApplyScale = apply
    local scales = BNR.db.settings.scales
    apply(scales[key] or scales[fullKey] or 1)
    local grip = Style:resizeGrip(compact, corner or "BOTTOMRIGHT", function(scale)
        if compact.onScale then compact.onScale(scale) else apply(scale) end
    end, onStart, function(scale)
        scales[key] = scale
        if onStop then onStop(scale) end
    end)
    compact.scaleGripButton = grip
    return grip
end

-- Scroll list whose scroll bar only shows when the list is longer than the view
function Style:scrollList(parent, width)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(width, 10)
    scroll:SetScrollChild(content)
    function scroll:SetContentHeight(height)
        content:SetHeight(math.max(10, height))
        local bar = rawget(self, "ScrollBar")
        if type(bar) == "table" and bar.SetShown then
            local needed = height > (self:GetHeight() or 0) + 1
            bar:SetShown(needed)
            if not needed then
                self:SetVerticalScroll(0)
            end
        end
    end
    return scroll, content
end

-- Class and role icons
local ROLE_COORDS = {
    TANK = { 0, 19 / 64, 22 / 64, 41 / 64 },
    HEALER = { 20 / 64, 39 / 64, 1 / 64, 20 / 64 },
    DAMAGER = { 20 / 64, 39 / 64, 22 / 64, 41 / 64 },
}

function Style:setRoleIcon(texture, role)
    local coords = role and ROLE_COORDS[role]
    if not coords then
        texture:Hide()
        return
    end
    texture:SetTexture("Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES")
    texture:SetTexCoord(unpack(coords))
    texture:Show()
end

function Style:setClassIcon(texture, class)
    local coords = class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
    if not coords then
        texture:Hide()
        return
    end
    texture:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")
    texture:SetTexCoord(unpack(coords))
    texture:Show()
end
