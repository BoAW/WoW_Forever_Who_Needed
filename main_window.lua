local _, ns = ...
local L = ns.L

-- The window with the tabs History and Options, opened with /whoneeded.

local WINDOW_WIDTH = 600
local WINDOW_HEIGHT = 540
local PADDING = 16
local TAB_TOP = 14
local PAGE_TOP = 62
local ROW_HEIGHT = 28
local LABEL_X = 8
local CONTROL_X = 250
local CONTROL_WIDTH = 220

local window, tabs, pages, selectedTab

------------------------------------------------------------------------------------------------
-- Tabs
------------------------------------------------------------------------------------------------

local function SelectTab(name)
    selectedTab = name
    for key, tab in pairs(tabs) do
        local chosen = key == name
        tab.underline:SetShown(chosen)
        tab.text:SetTextColor(chosen and 1 or 0.6, chosen and 1 or 0.6, chosen and 1 or 0.6)
        pages[key]:SetShown(chosen)
    end
end

local function CreateTab(name, text, previous)
    local tab = CreateFrame("Button", nil, window)
    tab.text = tab:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    tab.text:SetPoint("LEFT")
    tab.text:SetText(text)
    tab:SetSize(tab.text:GetStringWidth() + 4, 30)
    if previous then
        tab:SetPoint("LEFT", previous, "RIGHT", 28, 0)
    else
        tab:SetPoint("TOPLEFT", PADDING + 4, -TAB_TOP)
    end
    tab.underline = tab:CreateTexture(nil, "OVERLAY")
    tab.underline:SetColorTexture(1, 1, 1, 1)
    tab.underline:SetHeight(2)
    tab.underline:SetPoint("TOPLEFT", tab, "BOTTOMLEFT", 0, -2)
    tab.underline:SetPoint("TOPRIGHT", tab, "BOTTOMRIGHT", 0, -2)
    tab:SetScript("OnClick", function()
        SelectTab(name)
    end)
    tabs[name] = tab
    return tab
end

------------------------------------------------------------------------------------------------
-- History
------------------------------------------------------------------------------------------------

-- The history is shown in pages, so only a page of rolls is laid out on each change.
local ROLLS_PER_PAGE = 20

local historyScroll, historyEmpty, previousPage, nextPage, pageText
local entries = {}
local currentPage = 1

StaticPopupDialogs.WHO_NEEDED_CLEAR_HISTORY = {
    text = L.History.ClearConfirm,
    button1 = YES,
    button2 = NO,
    OnAccept = function()
        wipe(ns.db.history)
        ns.HistoryChanged()
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

local function CreateEntry(parent)
    local entry = CreateFrame("Frame", nil, parent)

    entry.header = entry:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    entry.header:SetPoint("TOPLEFT")
    entry.header:SetJustifyH("LEFT")

    entry.delete = CreateFrame("Button", nil, entry)
    entry.delete:SetSize(18, 18)
    entry.delete:SetPoint("TOPRIGHT", 0, 2)
    entry.delete:SetNormalFontObject("GameFontNormal")
    entry.delete:SetHighlightFontObject("GameFontHighlight")
    entry.delete:SetText("X")
    ns.AddTooltip(entry.delete, L.History.Delete)
    entry.delete:SetScript("OnClick", function()
        for i, roll in ipairs(ns.db.history) do
            if roll == entry.roll then
                table.remove(ns.db.history, i)
                break
            end
        end
        ns.HistoryChanged()
    end)

    entry.section = ns.CreateRollSection(entry)
    entry.section:SetPoint("TOPLEFT", 0, -18)
    return entry
end

local function UpdateHistory()
    if not window or not window:IsShown() or selectedTab ~= "history" then
        return
    end
    local history = ns.db.history
    local pageCount = math.max(1, math.ceil(#history / ROLLS_PER_PAGE))
    currentPage = math.max(1, math.min(currentPage, pageCount))
    previousPage:SetEnabled(currentPage > 1)
    nextPage:SetEnabled(currentPage < pageCount)
    pageText:SetText(L.History.PageOf:format(currentPage, pageCount))

    local first = (currentPage - 1) * ROLLS_PER_PAGE + 1
    local last = math.min(#history, first + ROLLS_PER_PAGE - 1)
    local content = historyScroll.content
    local width = content:GetWidth()
    local y = 0
    local shown = 0
    for index = first, last do
        local roll = history[index]
        shown = shown + 1
        local i = shown
        local entry = entries[i] or CreateEntry(content)
        entries[i] = entry
        entry.roll = roll
        entry:ClearAllPoints()
        entry:SetPoint("TOPLEFT", 0, -y)
        entry:SetWidth(width)
        entry.header:SetText(ns.FormatTime(roll.time or 0) .. "   " .. L.History.SeenBy:format(roll.character or "?"))
        local height = 18 + ns.FillRollSection(entry.section, roll, width)
        entry:SetHeight(height)
        entry:Show()
        y = y + height + 14
    end
    for i = shown + 1, #entries do
        entries[i]:Hide()
    end
    historyEmpty:SetShown(#history == 0)
    content:SetHeight(math.max(y, 1))
    historyScroll:Update()
end

local function CreateHistoryPage(page)
    local clear = ns.CreateButton(page, L.History.Clear, 140)
    clear:SetPoint("BOTTOMRIGHT", 0, 0)
    clear:SetScript("OnClick", function()
        StaticPopup_Show("WHO_NEEDED_CLEAR_HISTORY")
    end)

    local function TurnPage(step)
        currentPage = currentPage + step
        historyScroll:ScrollToTop()
        UpdateHistory()
    end

    previousPage = ns.CreateButton(page, "<", 28)
    previousPage:SetDisabledFontObject("GameFontDisable")
    previousPage:SetPoint("BOTTOMLEFT", 0, 0)
    previousPage:SetScript("OnClick", function()
        TurnPage(-1)
    end)

    pageText = page:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    pageText:SetPoint("LEFT", previousPage, "RIGHT", 10, 0)

    nextPage = ns.CreateButton(page, ">", 28)
    nextPage:SetDisabledFontObject("GameFontDisable")
    nextPage:SetPoint("LEFT", pageText, "RIGHT", 10, 0)
    nextPage:SetScript("OnClick", function()
        TurnPage(1)
    end)

    historyScroll = ns.CreateScrollArea(page)
    historyScroll:SetPoint("TOPLEFT", 0, 0)
    historyScroll:SetPoint("BOTTOMRIGHT", clear, "TOPRIGHT", 6, 10)
    historyScroll.content:SetWidth(WINDOW_WIDTH - 2 * PADDING - 12)

    historyEmpty = historyScroll.content:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    historyEmpty:SetPoint("TOPLEFT")
    historyEmpty:SetText(L.History.Empty)

    page:SetScript("OnShow", UpdateHistory)
end

------------------------------------------------------------------------------------------------
-- Options
------------------------------------------------------------------------------------------------

-- Things to show again when the page opens, so they match the saved settings.
local refreshers = {}

local function AddHeading(parent, y, text)
    local heading = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    heading:SetPoint("TOPLEFT", 0, -y)
    heading:SetText(text)
    return y + 30
end

-- A row with the name on the left and the control on the right. The tooltip over the name and
-- the control says what it does and its default.
local function AddRow(parent, y, label, control, tip, default)
    local hover = CreateFrame("Frame", nil, parent)
    hover:SetPoint("TOPLEFT", LABEL_X, -y)
    hover:SetSize(CONTROL_X - LABEL_X - 10, ROW_HEIGHT - 6)
    hover:EnableMouse(true)
    local text = hover:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("LEFT")
    text:SetText(label)
    ns.AddTooltip(hover, label, tip, default)

    control:SetPoint("TOPLEFT", CONTROL_X, -y - 1)
    ns.AddTooltip(control, label, tip, default)
    return y + ROW_HEIGHT
end

-- The rows for one window's look. noStrata leaves out Layer strata, for a window whose layer is fixed.
local function AddWindowRows(parent, y, key, apply, noStrata)
    local function Look()
        return ns.db.windows[key]
    end

    local textureOptions = {}
    for _, info in ipairs(ns.GetAvailableTextures()) do
        textureOptions[#textureOptions + 1] = { value = info.key, text = L.Textures[info.key] }
    end
    local texture = ns.CreateDropdown(parent, CONTROL_WIDTH, textureOptions, function(value)
        Look().texture = value
        apply()
    end)
    y = AddRow(parent, y, L.Options.Texture, texture, L.Options.TextureTip, L.Textures.Solid)

    local opacity
    local swatch
    swatch = ns.CreateSwatch(parent, function()
        local look = Look()
        ns.OpenColourPicker(look.r, look.g, look.b, look.alpha, function(r, g, b, alpha)
            look.r, look.g, look.b, look.alpha = r, g, b, alpha
            swatch:SetColour(r, g, b)
            opacity:SetValue(alpha)
            apply()
        end)
    end)
    y = AddRow(parent, y, L.Options.Colour, swatch, L.Options.ColourTip, L.Options.Black)

    opacity = ns.CreateSlider(parent, CONTROL_WIDTH, 0, 1, 0.01, function(value)
        Look().alpha = value
        apply()
    end)
    y = AddRow(parent, y, L.Options.Opacity, opacity, L.Options.OpacityTip, "0.80")

    local scale = ns.CreateSlider(parent, CONTROL_WIDTH, 0.5, 1.5, 0.01, function(value)
        Look().scale = value
        apply()
    end)
    y = AddRow(parent, y, L.Options.Scale, scale, L.Options.ScaleTip, "1.00")

    local strata
    if not noStrata then
        local strataOptions = {}
        for _, value in ipairs(ns.STRATA) do
            strataOptions[#strataOptions + 1] = { value = value, text = value }
        end
        strata = ns.CreateDropdown(parent, CONTROL_WIDTH, strataOptions, function(value)
            Look().strata = value
            apply()
        end)
        y = AddRow(parent, y, L.Options.Strata, strata, L.Options.StrataTip, "MEDIUM")
    end

    refreshers[#refreshers + 1] = function()
        local look = Look()
        texture:SetValue(look.texture)
        swatch:SetColour(look.r, look.g, look.b)
        opacity:SetValue(look.alpha)
        scale:SetValue(look.scale)
        if strata then
            strata:SetValue(look.strata)
        end
    end
    return y
end

local function CreateOptionsPage(page)
    local scroll = ns.CreateScrollArea(page)
    scroll:SetAllPoints()
    local content = scroll.content
    content:SetWidth(WINDOW_WIDTH - 2 * PADDING - 12)

    local y = 0
    y = AddHeading(content, y, L.Options.HistorySection)

    local autoDelete = ns.CreateCheckbox(content, function(checked)
        ns.db.autoDelete = checked
        if checked then
            ns.DeleteOldRolls()
            ns.HistoryChanged()
        end
    end)
    y = AddRow(content, y, L.Options.AutoDelete, autoDelete, L.Options.AutoDeleteTip, L.Options.On)

    local days = ns.CreateNumberBox(content, 60, function(value, box)
        if value then
            ns.db.autoDeleteDays = math.max(1, math.min(365, math.floor(value)))
            ns.DeleteOldRolls()
            ns.HistoryChanged()
        end
        box:SetText(ns.db.autoDeleteDays)
    end)
    y = AddRow(content, y, L.Options.Days, days, L.Options.DaysTip, "30")

    refreshers[#refreshers + 1] = function()
        autoDelete:SetChecked(ns.db.autoDelete)
        days:SetText(ns.db.autoDeleteDays)
    end

    y = AddHeading(content, y + 12, L.Options.RollWindow)
    y = AddWindowRows(content, y, "rolls", ns.UpdateRollWindowLook)

    y = AddHeading(content, y + 12, L.Options.MainWindow)
    y = AddWindowRows(content, y, "main", function()
        ns.ApplyWindowLook(window)
    end)

    -- Share roll always lies above the other windows, so it has no Layer strata. The copy window
    -- of Copy & Paste takes the same look.
    y = AddHeading(content, y + 12, L.Options.ShareWindow)
    y = AddWindowRows(content, y, "share", ns.UpdateShareWindowLook, true)

    content:SetHeight(y)
    page:SetScript("OnShow", function()
        for _, refresh in ipairs(refreshers) do
            refresh()
        end
        scroll:Update()
    end)
end

------------------------------------------------------------------------------------------------
-- The window
------------------------------------------------------------------------------------------------

local function CreateMainWindow()
    window = ns.CreateWindow("main", WINDOW_WIDTH, WINDOW_HEIGHT)
    tabs, pages = {}, {}

    for _, name in ipairs({ "history", "options" }) do
        local page = CreateFrame("Frame", nil, window)
        page:SetPoint("TOPLEFT", PADDING, -PAGE_TOP)
        page:SetPoint("BOTTOMRIGHT", -PADDING, PADDING)
        page:Hide()
        pages[name] = page
    end

    local historyTab = CreateTab("history", L.History.Tab)
    CreateTab("options", L.Options.Tab, historyTab)

    CreateHistoryPage(pages.history)
    CreateOptionsPage(pages.options)

    SelectTab("history")
end

function ns.ToggleMainWindow()
    if not window then
        CreateMainWindow()
    end
    window:SetShown(not window:IsShown())
end

ns.OnHistoryChanged(UpdateHistory)
