local _, ns = ...
local L = ns.L

-- The building blocks both windows share: the window itself with its own look, and the flat
-- controls of the options (slider, dropdown, checkbox, colour swatch, button) and a scroll area.

local EDGE_COLOUR = { 0.35, 0.35, 0.35, 0.8 }
local CONTROL_BG = { 0.12, 0.12, 0.12, 0.9 }
local CONTROL_EDGE = { 0.4, 0.4, 0.4, 1 }
local ACCENT = { 0.55, 0.75, 0.95, 1 }

-- The game's own background pictures. Each is checked when the list is built; one the client
-- does not have is left out. tile: repeated across the window instead of stretched.
ns.TEXTURES = {
    { key = "Solid" },
    { key = "None" },
    { key = "Dialog", path = "Interface\\DialogFrame\\UI-DialogBox-Background", tile = true },
    { key = "DialogDark", path = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark", tile = true },
    { key = "DialogGold", path = "Interface\\DialogFrame\\UI-DialogBox-Gold-Background", tile = true },
    { key = "LowHealth", path = "Interface\\FullScreenTextures\\LowHealth" },
    { key = "Marble", path = "Interface\\FrameGeneral\\UI-Background-Marble", tile = true },
    { key = "OutOfControl", path = "Interface\\FullScreenTextures\\OutOfControl" },
    { key = "Rock", path = "Interface\\FrameGeneral\\UI-Background-Rock", tile = true },
    { key = "Tabard", path = "Interface\\TabardFrame\\TabardFrameBackground" },
    { key = "Tooltip", path = "Interface\\Tooltips\\UI-Tooltip-Background", tile = true },
}

ns.STRATA = { "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG" }

local texturesByKey = {}
for _, info in ipairs(ns.TEXTURES) do
    texturesByKey[info.key] = info
end

-- A thin edge of four lines around a frame.
local function AddEdge(frame, colour)
    local function Line()
        local line = frame:CreateTexture(nil, "BORDER")
        line:SetColorTexture(unpack(colour))
        return line
    end
    local top, bottom, left, right = Line(), Line(), Line(), Line()
    top:SetPoint("TOPLEFT")
    top:SetPoint("TOPRIGHT")
    top:SetHeight(1)
    bottom:SetPoint("BOTTOMLEFT")
    bottom:SetPoint("BOTTOMRIGHT")
    bottom:SetHeight(1)
    left:SetPoint("TOPLEFT")
    left:SetPoint("BOTTOMLEFT")
    left:SetWidth(1)
    right:SetPoint("TOPRIGHT")
    right:SetPoint("BOTTOMRIGHT")
    right:SetWidth(1)
end

-- A flat, dark box behind a control.
local function AddControlBackground(frame)
    local bg = frame:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(unpack(CONTROL_BG))
    AddEdge(frame, CONTROL_EDGE)
end

-- Shows a tooltip with the setting's name, what it does and its default.
function ns.AddTooltip(frame, title, text, default)
    frame:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title, 1, 0.82, 0)
        if text then
            GameTooltip:AddLine(text, 1, 1, 1, true)
        end
        if default then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(L.Options.Default:format(default), 1, 0.82, 0, true)
        end
        GameTooltip:Show()
    end)
    frame:HookScript("OnLeave", function()
        GameTooltip:Hide()
    end)
end

-- The textures this client has. SetTexture tells whether the file was found; when it gives no
-- answer, the texture is kept.
local availableTextures
function ns.GetAvailableTextures()
    if availableTextures then
        return availableTextures
    end
    availableTextures = {}
    local probe = UIParent:CreateTexture(nil, "BACKGROUND")
    probe:Hide()
    for _, info in ipairs(ns.TEXTURES) do
        local found = true
        if info.path then
            found = probe:SetTexture(info.path) ~= false
        end
        if found then
            availableTextures[#availableTextures + 1] = info
        end
    end
    return availableTextures
end

-- Gives a window the texture, colour, opacity, scale and layer saved for it, or for the window it
-- takes its look from (lookKey).
function ns.ApplyWindowLook(window)
    local look = ns.db.windows[window.lookKey or window.key]
    local bg = window.background
    local info = texturesByKey[look.texture] or texturesByKey.Solid
    if info.key == "None" then
        bg:Hide()
    elseif info.key == "Solid" then
        -- The tint of an earlier texture would otherwise colour the solid one too.
        bg:SetVertexColor(1, 1, 1, 1)
        bg:SetColorTexture(look.r, look.g, look.b, look.alpha)
        bg:Show()
    else
        if info.tile then
            bg:SetTexture(info.path, "REPEAT", "REPEAT")
        else
            bg:SetTexture(info.path)
        end
        bg:SetHorizTile(info.tile and true or false)
        bg:SetVertTile(info.tile and true or false)
        bg:SetVertexColor(look.r, look.g, look.b, look.alpha)
        bg:Show()
    end
    window:SetScale(look.scale)
        window:SetFrameStrata(window.fixedStrata or look.strata)
end

local function SavePosition(window)
    local point, _, relativePoint, x, y = window:GetPoint(1)
    local look = ns.db.windows[window.key]
    look.point, look.relativePoint, look.x, look.y = point, relativePoint, x, y
end

-- A window in the addon's own look: a flat background, a thin edge and an X to close it. It can
-- be dragged, is never placed outside the screen and remembers where it was left. lookKey: the
-- window whose look it takes, for a small window with no look settings of its own. fixedStrata:
-- a layer the window always lies in instead of the one set, for a window opened from the others
-- that must lie above them.
function ns.CreateWindow(key, width, height, lookKey, fixedStrata)
    local window = CreateFrame("Frame", nil, UIParent)
    window.key = key
    window.lookKey = lookKey
    window.fixedStrata = fixedStrata
    window:SetSize(width, height)
    window:Hide()
    window:EnableMouse(true)
    window:SetToplevel(true)
    window:SetClampedToScreen(true)
    window:SetMovable(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", function(self)
        self:StartMoving()
    end)
    window:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        SavePosition(self)
    end)

    window.background = window:CreateTexture(nil, "BACKGROUND")
    window.background:SetAllPoints()
    AddEdge(window, EDGE_COLOUR)

    local look = ns.db.windows[key]
    if look.point then
        window:SetPoint(look.point, UIParent, look.relativePoint, look.x, look.y)
    else
        window:SetPoint("CENTER")
    end

    local close = CreateFrame("Button", nil, window)
    close:SetSize(22, 22)
    close:SetPoint("TOPRIGHT", -6, -6)
    close:SetNormalFontObject("GameFontNormalLarge")
    close:SetHighlightFontObject("GameFontHighlightLarge")
    close:SetText("X")
    close:SetScript("OnClick", function()
        if window.OnClose then
            window:OnClose()
        end
        window:Hide()
    end)
    window.closeButton = close

    ns.ApplyWindowLook(window)
    return window
end

-- A flat button with a text on it.
function ns.CreateButton(parent, text, width)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width or 120, 22)
    AddControlBackground(button)
    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 1, 1, 0.1)
    button:SetNormalFontObject("GameFontNormal")
    button:SetHighlightFontObject("GameFontHighlight")
    button:SetText(text)
    return button
end

-- A flat checkbox. onChange gets true or false.
function ns.CreateCheckbox(parent, onChange)
    local box = CreateFrame("CheckButton", nil, parent)
    box:SetSize(20, 20)
    AddControlBackground(box)
    local check = box:CreateTexture(nil, "ARTWORK")
    check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    check:SetPoint("TOPLEFT", -3, 3)
    check:SetPoint("BOTTOMRIGHT", 3, -3)
    box:SetCheckedTexture(check)
    box:SetScript("OnClick", function(self)
        onChange(self:GetChecked() and true or false)
    end)
    return box
end

-- A flat box to write in.
local function CreateBox(parent, width)
    local box = CreateFrame("EditBox", nil, parent)
    box:SetSize(width, 20)
    box:SetAutoFocus(false)
    box:SetFontObject("GameFontHighlight")
    box:SetTextInsets(4, 4, 0, 0)
    AddControlBackground(box)
    return box
end

-- A box for a line of text. Enter and Escape leave the box.
function ns.CreateTextBox(parent, width)
    local box = CreateBox(parent, width)
    box:SetJustifyH("LEFT")
    box:SetScript("OnEnterPressed", box.ClearFocus)
    box:SetScript("OnEscapePressed", box.ClearFocus)
    return box
end

-- A box for a number. onChange gets the number when Enter is pressed or the box loses focus.
function ns.CreateNumberBox(parent, width, onChange)
    local box = CreateBox(parent, width)
    box:SetJustifyH("CENTER")
    local function Commit(self)
        local value = tonumber(self:GetText())
        onChange(value, self)
    end
    -- Enter saves, Escape puts the old value back, and clicking elsewhere saves. ClearFocus also
    -- fires OnEditFocusLost, so after Enter or Escape that one is skipped.
    local skipFocusLost = false
    box:SetScript("OnEditFocusGained", function(self)
        self.before = self:GetText()
    end)
    box:SetScript("OnEnterPressed", function(self)
        Commit(self)
        skipFocusLost = true
        self:ClearFocus()
    end)
    box:SetScript("OnEscapePressed", function(self)
        self:SetText(self.before or "")
        skipFocusLost = true
        self:ClearFocus()
    end)
    box:SetScript("OnEditFocusLost", function(self)
        if skipFocusLost then
            skipFocusLost = false
            return
        end
        Commit(self)
    end)
    return box
end

-- A flat slider with its value in a box beside it. SetValue shows a value without calling onChange.
function ns.CreateSlider(parent, width, minValue, maxValue, step, onChange)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(width, 20)

    local slider = CreateFrame("Slider", nil, holder)
    slider:SetOrientation("HORIZONTAL")
    slider:SetPoint("LEFT")
    slider:SetPoint("RIGHT", -56, 0)
    slider:SetHeight(16)
    slider:SetMinMaxValues(minValue, maxValue)
    slider:SetValueStep(step)
    if slider.SetObeyStepOnDrag then
        slider:SetObeyStepOnDrag(true)
    end
    local track = slider:CreateTexture(nil, "BACKGROUND")
    track:SetColorTexture(0.3, 0.3, 0.3, 1)
    track:SetPoint("LEFT")
    track:SetPoint("RIGHT")
    track:SetHeight(4)
    local thumb = slider:CreateTexture(nil, "OVERLAY")
    thumb:SetColorTexture(unpack(ACCENT))
    thumb:SetSize(8, 16)
    slider:SetThumbTexture(thumb)

    local box = ns.CreateNumberBox(holder, 50, function(value, self)
        if value then
            value = math.max(minValue, math.min(maxValue, value))
            holder:SetValue(value)
            onChange(value)
        else
            self:SetText(("%.2f"):format(slider:GetValue()))
        end
    end)
    box:SetPoint("RIGHT")

    local quiet = false
    slider:SetScript("OnValueChanged", function(_, value)
        value = math.floor(value / step + 0.5) * step
        box:SetText(("%.2f"):format(value))
        if not quiet then
            onChange(value)
        end
    end)

    function holder:SetValue(value)
        quiet = true
        slider:SetValue(value)
        box:SetText(("%.2f"):format(value))
        quiet = false
    end

    return holder
end

-- A list to choose one value from. options: { { value = ..., text = ... }, ... }, or a function
-- giving them, called each time the list opens, for a list that changes. An option with
-- disabled = true is grey and cannot be chosen. onSelect gets the value chosen. SetValue shows a
-- value without calling onSelect.
function ns.CreateDropdown(parent, width, options, onSelect)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width, 20)
    AddControlBackground(button)
    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 1, 1, 0.08)
    local text = button:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("LEFT", 6, 0)
    text:SetPoint("RIGHT", -20, 0)
    text:SetJustifyH("LEFT")
    local arrow = button:CreateTexture(nil, "OVERLAY")
    arrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
    arrow:SetRotation(-math.pi / 2)
    arrow:SetSize(14, 14)
    arrow:SetPoint("RIGHT", -4, 0)

    -- The list hangs on UIParent, so a scroll area around the dropdown does not cut it off; it
    -- takes the dropdown's scale when it opens.
    local list = CreateFrame("Frame", nil, UIParent)
    list:SetFrameStrata("FULLSCREEN_DIALOG")
    list:SetToplevel(true)
    list:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -1)
    list:SetWidth(width)
    list:EnableMouse(true)
    list:Hide()
    local listBg = list:CreateTexture(nil, "BACKGROUND")
    listBg:SetAllPoints()
    listBg:SetColorTexture(0.08, 0.08, 0.08, 0.97)
    AddEdge(list, CONTROL_EDGE)

    local function CurrentOptions()
        if type(options) == "function" then
            return options()
        end
        return options
    end

    -- The rows are made as needed and used again when the list is built anew.
    local current
    local rows = {}
    local function BuildRows()
        local built = CurrentOptions()
        for i, option in ipairs(built) do
            local row = rows[i]
            if not row then
                row = CreateFrame("Button", nil, list)
                row:SetHeight(18)
                row:SetPoint("TOPLEFT", 2, -2 - (i - 1) * 18)
                row:SetPoint("TOPRIGHT", -2, -2 - (i - 1) * 18)
                local rowHighlight = row:CreateTexture(nil, "HIGHLIGHT")
                rowHighlight:SetAllPoints()
                rowHighlight:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.25)
                row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
                row.text:SetPoint("LEFT", 6, 0)
                row:SetScript("OnClick", function(self)
                    list:Hide()
                    button:SetValue(self.value)
                    onSelect(self.value)
                end)
                rows[i] = row
            end
            row.value = option.value
            row.text:SetText(option.text)
            row:SetEnabled(not option.disabled)
            if option.disabled then
                row.text:SetTextColor(0.5, 0.5, 0.5)
            else
                row.text:SetTextColor(1, 1, 1)
            end
            row:Show()
        end
        for i = #built + 1, #rows do
            rows[i]:Hide()
        end
        list:SetHeight(#built * 18 + 4)
    end
    BuildRows()

    -- Closes the list when the mouse is pressed anywhere outside it.
    list:SetScript("OnShow", function(self)
        self:SetScale(button:GetEffectiveScale() / UIParent:GetEffectiveScale())
        pcall(self.RegisterEvent, self, "GLOBAL_MOUSE_DOWN")
    end)
    list:SetScript("OnHide", function(self)
        self:UnregisterAllEvents()
    end)
    list:SetScript("OnEvent", function(self)
        if not self:IsMouseOver() and not button:IsMouseOver() then
            self:Hide()
        end
    end)

    button:SetScript("OnClick", function()
        if not list:IsShown() then
            BuildRows()
        end
        list:SetShown(not list:IsShown())
    end)
    button:SetScript("OnHide", function()
        list:Hide()
    end)

    function button:SetValue(value)
        current = value
        for _, option in ipairs(CurrentOptions()) do
            if option.value == value then
                text:SetText(option.text)
                return
            end
        end
        text:SetText(tostring(value))
    end

    function button:GetValue()
        return current
    end

    return button
end

-- Opens the game's colour picker with opacity. onChange gets r, g, b and alpha while the colour
-- is chosen, and the old ones back when the picker is cancelled.
function ns.OpenColourPicker(r, g, b, alpha, onChange)
    local function Apply()
        local newR, newG, newB = ColorPickerFrame:GetColorRGB()
        local newAlpha
        if ColorPickerFrame.GetColorAlpha then
            newAlpha = ColorPickerFrame:GetColorAlpha()
        elseif OpacitySliderFrame then
            -- The older picker gives how see-through the colour is, not how solid.
            newAlpha = 1 - OpacitySliderFrame:GetValue()
        else
            newAlpha = alpha
        end
        onChange(newR, newG, newB, newAlpha)
    end
    local function Cancel()
        onChange(r, g, b, alpha)
    end

    if ColorPickerFrame.SetupColorPickerAndShow then
        ColorPickerFrame:SetupColorPickerAndShow({
            r = r, g = g, b = b,
            opacity = alpha,
            hasOpacity = true,
            swatchFunc = Apply,
            opacityFunc = Apply,
            cancelFunc = Cancel,
        })
    else
        ColorPickerFrame:Hide()
        ColorPickerFrame.hasOpacity = true
        ColorPickerFrame.opacity = 1 - alpha
        ColorPickerFrame.previousValues = { r, g, b, alpha }
        ColorPickerFrame.func = Apply
        ColorPickerFrame.opacityFunc = Apply
        ColorPickerFrame.cancelFunc = Cancel
        ColorPickerFrame:SetColorRGB(r, g, b)
        ColorPickerFrame:Show()
    end
end

-- A square showing a colour; a click calls onClick.
function ns.CreateSwatch(parent, onClick)
    local swatch = CreateFrame("Button", nil, parent)
    swatch:SetSize(36, 20)
    AddEdge(swatch, CONTROL_EDGE)
    local colour = swatch:CreateTexture(nil, "ARTWORK")
    colour:SetPoint("TOPLEFT", 2, -2)
    colour:SetPoint("BOTTOMRIGHT", -2, 2)
    swatch:SetScript("OnClick", onClick)
    function swatch:SetColour(r, g, b)
        colour:SetColorTexture(r, g, b, 1)
    end
    return swatch
end

-- A scroll area: content is the frame to put things in. Call area:Update() after changing the
-- content's height. Scrolled with the mouse wheel or the thin bar on the right.
function ns.CreateScrollArea(parent)
    local area = CreateFrame("ScrollFrame", nil, parent)
    local content = CreateFrame("Frame", nil, area)
    content:SetSize(1, 1)
    area:SetScrollChild(content)
    area.content = content

    local bar = CreateFrame("Slider", nil, area)
    bar:SetOrientation("VERTICAL")
    bar:SetPoint("TOPRIGHT", area, "TOPRIGHT", 0, 0)
    bar:SetPoint("BOTTOMRIGHT", area, "BOTTOMRIGHT", 0, 0)
    bar:SetWidth(6)
    local track = bar:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints()
    track:SetColorTexture(0.25, 0.25, 0.25, 0.6)
    local thumb = bar:CreateTexture(nil, "OVERLAY")
    thumb:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.8)
    thumb:SetSize(6, 30)
    bar:SetThumbTexture(thumb)
    bar:SetMinMaxValues(0, 0)
    bar:SetValue(0)
    bar:SetScript("OnValueChanged", function(_, value)
        area:SetVerticalScroll(value)
    end)

    area:EnableMouseWheel(true)
    area:SetScript("OnMouseWheel", function(_, delta)
        bar:SetValue(bar:GetValue() - delta * 40)
    end)
    area:SetScript("OnSizeChanged", function(self, width)
        content:SetWidth(width - 12)
        self:Update()
    end)

    function area:Update()
        local range = math.max(0, content:GetHeight() - self:GetHeight())
        bar:SetMinMaxValues(0, range)
        bar:SetShown(range > 0)
        if bar:GetValue() > range then
            bar:SetValue(range)
        end
    end

    function area:ScrollToTop()
        bar:SetValue(0)
    end

    return area
end
