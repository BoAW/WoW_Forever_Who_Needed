local _, ns = ...
local L = ns.L

-- Reads the rolls: a roll that starts is saved in the history and shown in the roll window, and
-- the chat lines that say who chose Need, Greed or Pass put the names on it.

local WINDOW_WIDTH = 340
local MAX_HEIGHT = 520
local MIN_HEIGHT = 90
local PADDING = 12
local ICON_SIZE = 24

-- How long after a roll starts the choices are still read: the roll time and a minute more.
local EXTRA_SECONDS = 60

local CHOICES = { "need", "greed", "pass" }
ns.CHOICES = CHOICES

-- The choice names as the game's roll frame writes them, when the game has them.
local function ChoiceName(choice)
    if choice == "need" then
        return _G.NEED or L.Rolls.Need
    elseif choice == "greed" then
        return _G.GREED or L.Rolls.Greed
    end
    return _G.PASS or L.Rolls.Pass
end
ns.ChoiceName = ChoiceName

------------------------------------------------------------------------------------------------
-- Reading the chat lines
------------------------------------------------------------------------------------------------

-- Takes off the "[Loot]: " the game puts in front of the roll lines: a link to the loot history
-- (with any colour code before it), or the same as plain text. The game's text and the chat line
-- may not have it the same way, so it goes from both.
local function StripLootHistoryLink(text)
    text = text:gsub("^.-|HlootHistory:.-|h.-|h:%s*", "")
    text = text:gsub("^%[[^%]|]*%]:%s*", "")
    return text
end

-- Turns one of the game's texts, such as "%s has selected Need for: %s", into a pattern. A text
-- may give the places as %1$s and %2$s in another order, so the order of the captures is kept:
-- order[i] is which of the text's places the i-th capture is. %s becomes any text, %d a number.
local function MakePattern(text)
    local order = {}
    -- The text may start with the link to the loot history ("|HlootHistory:%d|h[%s]|h: "); it is
    -- taken off here and from each chat line, so only the name, the choice and the item are left.
    text = StripLootHistoryLink(text)
    local marked = text:gsub("%%(%d)%$([sd])", function(n, kind)
        order[#order + 1] = tonumber(n)
        return kind == "d" and "\002" or "\001"
    end)
    marked = marked:gsub("%%([sd])", function(kind)
        order[#order + 1] = #order + 1
        return kind == "d" and "\002" or "\001"
    end)
    marked = marked:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
    marked = marked:gsub("\001", "(.+)")
    marked = marked:gsub("\002", "(%%d+)")
    return "^" .. marked .. "$", order
end

-- The game's texts the addon reads, in the order they are tried. kind: what the line tells;
-- choice: the choice it means; args: what each of the text's places holds, in the game's order.
-- A text about yourself has no name; the name is yours. An automatic pass comes before the plain
-- pass, whose pattern would otherwise take it.
local MESSAGES = {
    { "LOOT_ROLL_PASSED_SELF_AUTO", kind = "choice", choice = "pass", args = { "item" } },
    { "LOOT_ROLL_PASSED_AUTO", kind = "choice", choice = "pass", args = { "name", "item" } },
    { "LOOT_ROLL_PASSED_AUTO_FEMALE", kind = "choice", choice = "pass", args = { "name", "item" } },
    { "LOOT_ROLL_NEED_SELF", kind = "choice", choice = "need", args = { "item" } },
    { "LOOT_ROLL_GREED_SELF", kind = "choice", choice = "greed", args = { "item" } },
    { "LOOT_ROLL_PASSED_SELF", kind = "choice", choice = "pass", args = { "item" } },
    { "LOOT_ROLL_NEED", kind = "choice", choice = "need", args = { "name", "item" } },
    { "LOOT_ROLL_GREED", kind = "choice", choice = "greed", args = { "name", "item" } },
    -- "Everyone passed on: %s" says no one rolled; it comes before the plain pass, whose pattern
    -- would otherwise read "Everyone" as a name.
    { "LOOT_ROLL_ALL_PASSED", kind = "allPassed", args = { "item" } },
    { "LOOT_ROLL_PASSED", kind = "choice", choice = "pass", args = { "name", "item" } },
    -- "Need Roll - %d for %s by %s"
    { "LOOT_ROLL_ROLLED_NEED", kind = "rolled", args = { "number", "item", "name" } },
    { "LOOT_ROLL_ROLLED_GREED", kind = "rolled", args = { "number", "item", "name" } },
    { "LOOT_ROLL_YOU_WON", kind = "won", args = { "item" } },
    { "LOOT_ROLL_WON", kind = "won", args = { "name", "item" } },
}

-- Built once, from the texts this client has.
local patterns = {}
for _, message in ipairs(MESSAGES) do
    local text = _G[message[1]]
    if type(text) == "string" then
        local pattern, order = MakePattern(text)
        patterns[#patterns + 1] = { pattern = pattern, order = order, message = message }
    end
end

-- Reads a chat line. Gives what it tells (kind) and a table with name, item, number and choice,
-- or nothing when it is none of the lines the addon reads.
local function ReadLine(line)
    line = StripLootHistoryLink(line)
    for _, entry in ipairs(patterns) do
        local captures = { line:match(entry.pattern) }
        if captures[1] then
            local message = entry.message
            local info = { choice = message.choice }
            for i, place in ipairs(entry.order) do
                local role = message.args[place]
                if role then
                    info[role] = captures[i]
                end
            end
            info.name = info.name or ns.GetCharacterName()
            info.number = tonumber(info.number)
            return message.kind, info
        end
    end
end

local function ItemId(link)
    return link and tonumber(link:match("|Hitem:(%d+)"))
end

------------------------------------------------------------------------------------------------
-- The rolls going on
------------------------------------------------------------------------------------------------

-- Rolls still taking choices, oldest first. Each is the same table as its entry in the history.
local openRolls = {}
-- When each open roll stops taking choices. Kept apart from the roll, so it is not saved.
local expiresAt = {}
-- The rolls shown in the roll window, newest first.
local shown = {}

local function HasChosen(roll, name)
    for _, choice in ipairs(CHOICES) do
        for _, chosen in ipairs(roll[choice]) do
            if chosen == name then
                return true
            end
        end
    end
    return false
end

local function RemoveExpired()
    local now = GetTime()
    for i = #openRolls, 1, -1 do
        if expiresAt[openRolls[i]] < now then
            expiresAt[openRolls[i]] = nil
            table.remove(openRolls, i)
        end
    end
end

-- The roll a choice belongs to: the oldest open roll of the same item that the player has not
-- yet chosen on. Two of the same item can be rolled on at once, and the chat line does not say
-- which; this way each player's choice goes to the first one they have not chosen on.
local function FindRoll(itemId, name)
    for _, roll in ipairs(openRolls) do
        if roll.itemId == itemId and not HasChosen(roll, name) then
            return roll
        end
    end
    -- A roll whose link the game did not have yet when it started takes the first choice that
    -- fits no other roll; the chat line's link then fills it in.
    for _, roll in ipairs(openRolls) do
        if not roll.itemId and not HasChosen(roll, name) then
            return roll, true
        end
    end
end

-- The roll a number belongs to: the oldest open roll of the item that the player chose on and
-- has no number on yet.
local function FindRollForNumber(itemId, name)
    for _, roll in ipairs(openRolls) do
        if roll.itemId == itemId and HasChosen(roll, name) and not (roll.numbers and roll.numbers[name]) then
            return roll
        end
    end
end

-- The roll a winner belongs to: the oldest open roll of the item with no winner yet, first one
-- the winner rolled a number on.
local function FindRollForWinner(itemId, name)
    for _, roll in ipairs(openRolls) do
        if roll.itemId == itemId and not roll.winner and roll.numbers and roll.numbers[name] then
            return roll
        end
    end
    for _, roll in ipairs(openRolls) do
        if roll.itemId == itemId and not roll.winner then
            return roll
        end
    end
end

------------------------------------------------------------------------------------------------
-- The roll window
------------------------------------------------------------------------------------------------

local window, scroll, emptyText
local sections = {}

local function CreateSection(parent)
    local section = CreateFrame("Frame", nil, parent)

    -- When the roll started, in grey above the item. Not used in the history, whose entries show
    -- the time in their own heading.
    section.time = section:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    section.time:SetPoint("TOPLEFT", 0, 0)
    section.time:SetJustifyH("LEFT")

    local iconButton = CreateFrame("Button", nil, section)
    iconButton:SetSize(ICON_SIZE, ICON_SIZE)
    section.iconButton = iconButton
    section.icon = iconButton:CreateTexture(nil, "ARTWORK")
    section.icon:SetAllPoints()

    -- Opens the share window for this roll. Placed beside the icon in FillRollSection.
    section.share = ns.CreateButton(section, L.Share.Button, 52)
    section.share:SetHeight(18)
    ns.AddTooltip(section.share, L.Share.Button, L.Share.ButtonTip)
    section.share:SetScript("OnClick", function()
        if section.roll then
            ns.OpenShareWindow(section.roll, section)
        end
    end)

    section.link = section:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    section.link:SetPoint("LEFT", iconButton, "RIGHT", 6, 0)
    section.link:SetPoint("RIGHT", section.share, "LEFT", -6, 0)
    section.link:SetJustifyH("LEFT")
    section.link:SetWordWrap(false)

    iconButton:SetScript("OnEnter", function(self)
        if section.itemLink then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetHyperlink(section.itemLink)
            GameTooltip:Show()
        end
    end)
    iconButton:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    -- The lines under the item: a heading for each choice, and under it a line for each name with
    -- the number rolled in a column to the right. Made as needed and used again.
    section.rows = {}
    return section
end

local LINE_HEIGHT = 16
local NAME_INDENT = 14
local NUMBER_WIDTH = 40
local HEADING_COLOUR = "|cffffd100"
local WINNER_COLOUR = "|cff40ff40"

local function GetRow(section, i)
    local row = section.rows[i]
    if not row then
        row = {}
        row.name = section:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.name:SetJustifyH("LEFT")
        row.name:SetWordWrap(false)
        row.number = section:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.number:SetJustifyH("RIGHT")
        row.number:SetWidth(NUMBER_WIDTH)
        section.rows[i] = row
    end
    return row
end

-- The names under one choice of a roll, each as { name = ..., number = ... }: the highest number
-- first, and names without a number after them in the order they chose. reverse turns both
-- round: the lowest number first, and the last to choose first among those without a number.
function ns.SortedNames(roll, choice, reverse)
    local rolled = roll.numbers or {}
    local withNumber, withoutNumber = {}, {}
    for _, name in ipairs(roll[choice]) do
        local entry = { name = name, number = rolled[name] }
        if entry.number then
            withNumber[#withNumber + 1] = entry
        else
            withoutNumber[#withoutNumber + 1] = entry
        end
    end
    -- table.sort is not stable, so names with the same number keep the order they chose by index.
    for i, entry in ipairs(withNumber) do
        entry.index = i
    end
    table.sort(withNumber, function(a, b)
        if a.number ~= b.number then
            if reverse then
                return a.number < b.number
            end
            return a.number > b.number
        end
        return a.index < b.index
    end)
    local names = withNumber
    if reverse then
        for i = #withoutNumber, 1, -1 do
            names[#names + 1] = withoutNumber[i]
        end
    else
        for _, entry in ipairs(withoutNumber) do
            names[#names + 1] = entry
        end
    end
    return names
end

-- Fills a section with a roll and gives the section's height for the given width. Under each
-- choice in gold come the names, one on each line, or a dash for none; the winner's name and
-- number are green. showTime puts the date and time the roll started above the item.
function ns.FillRollSection(section, roll, width, showTime)
    section:SetWidth(width)
    section.roll = roll
    section.itemLink = roll.link
    section.icon:SetTexture(roll.texture or "Interface\\Icons\\INV_Misc_QuestionMark")
    section.link:SetText(roll.link or "?")

    local y = 0
    if showTime and roll.time then
        section.time:SetText(ns.FormatTime(roll.time))
        section.time:Show()
        y = LINE_HEIGHT
    else
        section.time:Hide()
    end
    section.iconButton:ClearAllPoints()
    section.iconButton:SetPoint("TOPLEFT", 0, -y)
    section.share:ClearAllPoints()
    section.share:SetPoint("TOPRIGHT", section, "TOPRIGHT", 0, -y - (ICON_SIZE - 18) / 2)

    local count = 0
    y = y + ICON_SIZE + 4
    local function AddLine(indent, name, number)
        count = count + 1
        local row = GetRow(section, count)
        row.name:ClearAllPoints()
        row.name:SetPoint("TOPLEFT", indent, -y)
        row.name:SetWidth(width - indent - NUMBER_WIDTH - 4)
        row.name:SetText(name)
        row.name:Show()
        row.number:ClearAllPoints()
        row.number:SetPoint("TOPRIGHT", section, "TOPRIGHT", -4, -y)
        row.number:SetText(number or "")
        row.number:Show()
        y = y + LINE_HEIGHT
    end

    for _, choice in ipairs(CHOICES) do
        AddLine(0, HEADING_COLOUR .. ChoiceName(choice) .. ":|r")
        for _, entry in ipairs(ns.SortedNames(roll, choice)) do
            local name = entry.name
            local number = entry.number and tostring(entry.number)
            if name == roll.winner then
                AddLine(NAME_INDENT, WINNER_COLOUR .. name .. "|r", number and (WINNER_COLOUR .. number .. "|r"))
            else
                AddLine(NAME_INDENT, name, number)
            end
        end
        if #roll[choice] == 0 then
            AddLine(NAME_INDENT, "-")
        end
        y = y + 2
    end
    for i = count + 1, #section.rows do
        section.rows[i].name:Hide()
        section.rows[i].number:Hide()
    end

    section:SetHeight(y)
    return y
end

ns.CreateRollSection = CreateSection

local function UpdateRollWindow()
    if not window or not window:IsShown() then
        return
    end
    local content = scroll.content
    local width = content:GetWidth()
    local y = 0
    for i, roll in ipairs(shown) do
        local section = sections[i] or CreateSection(content)
        sections[i] = section
        section:ClearAllPoints()
        section:SetPoint("TOPLEFT", 0, -y)
        local height = ns.FillRollSection(section, roll, width, true)
        section:Show()
        y = y + height + 10
    end
    for i = #shown + 1, #sections do
        sections[i]:Hide()
    end
    emptyText:SetShown(#shown == 0)
    if #shown == 0 then
        y = emptyText:GetStringHeight() + 4
    end
    content:SetHeight(math.max(y, 1))

    -- The window grows with its rolls up to a height, and scrolls beyond it.
    local top = 40
    local height = math.max(MIN_HEIGHT, math.min(MAX_HEIGHT, top + y + PADDING))
    window:SetHeight(height)
    scroll:Update()
end

local function CreateRollWindow()
    window = ns.CreateWindow("rolls", WINDOW_WIDTH, MIN_HEIGHT)
    ns.rollWindow = window

    local title = window:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", PADDING, -10)
    title:SetText(L.Rolls.Title)

    ns.AddTooltip(window.closeButton, L.Rolls.Close, L.Rolls.CloseTip)

    scroll = ns.CreateScrollArea(window)
    scroll:SetPoint("TOPLEFT", PADDING, -40)
    scroll:SetPoint("BOTTOMRIGHT", -PADDING + 6, PADDING)
    scroll.content:SetWidth(WINDOW_WIDTH - 2 * PADDING - 6)

    emptyText = scroll.content:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    emptyText:SetPoint("TOPLEFT")
    emptyText:SetPoint("RIGHT")
    emptyText:SetJustifyH("LEFT")
    emptyText:SetText(L.Rolls.NoRolls)

    window:SetScript("OnShow", UpdateRollWindow)
    -- Closing the window with X or the command empties its list; the rolls stay in the history.
    -- Not done on OnHide, which also runs when the whole interface is hidden (Alt+Z, a cinematic).
    function window:OnClose()
        wipe(shown)
    end
end

function ns.ToggleRollWindow()
    if not window then
        CreateRollWindow()
    end
    if window:IsShown() then
        window:OnClose()
        window:Hide()
    else
        window:Show()
    end
end

function ns.UpdateRollWindowLook()
    if window then
        ns.ApplyWindowLook(window)
    end
end

------------------------------------------------------------------------------------------------
-- Events
------------------------------------------------------------------------------------------------

-- The item's icon by its id; newer clients have it in C_Item, older ones as GetItemIcon.
local function ItemIcon(itemId)
    if not itemId then
        return nil
    end
    if C_Item and C_Item.GetItemIconByID then
        return C_Item.GetItemIconByID(itemId)
    end
    return _G.GetItemIcon and _G.GetItemIcon(itemId)
end

-- Saves a new roll in the history and the open rolls, and shows it at the top of the roll window.
local function AddRoll(link, texture, rollTime)
    local roll = {
        time = time(),
        character = ns.GetCharacterName(),
        link = link,
        itemId = ItemId(link),
        texture = texture,
        need = {},
        greed = {},
        pass = {},
    }
    RemoveExpired()
    expiresAt[roll] = GetTime() + (tonumber(rollTime) or 60000) / 1000 + EXTRA_SECONDS
    openRolls[#openRolls + 1] = roll
    table.insert(ns.db.history, 1, roll)
    ns.DeleteOldRolls()
    table.insert(shown, 1, roll)

    if not window then
        CreateRollWindow()
    end
    if window:IsShown() then
        UpdateRollWindow()
    else
        window:Show()
    end
    ns.HistoryChanged()
    return roll
end

local function OnRollStarted(rollId, rollTime)
    local link = GetLootRollItemLink(rollId)
    local texture = GetLootRollItemInfo(rollId)
    AddRoll(link, texture or ItemIcon(ItemId(link)), rollTime)
end

local function OnChoice(name, choice, item)
    local itemId = ItemId(item)
    local roll, fillLink = FindRoll(itemId, name)
    if roll and fillLink and itemId then
        roll.link = item
        roll.itemId = itemId
        roll.texture = roll.texture or ItemIcon(itemId)
    elseif not roll then
        -- An item the game passed on for you gets no roll frame, so the choices of the others
        -- are the first sign of it; the roll is made from the chat line's link.
        if not itemId then
            return
        end
        roll = AddRoll(item, ItemIcon(itemId))
    end
    table.insert(roll[choice], name)
    return true
end

local function OnNumber(name, number, item)
    local roll = FindRollForNumber(ItemId(item), name)
    if not roll or not number then
        return false
    end
    roll.numbers = roll.numbers or {}
    roll.numbers[name] = number
    return true
end

local function OnWinner(name, item)
    local roll = FindRollForWinner(ItemId(item), name)
    if not roll then
        return false
    end
    roll.winner = name
    return true
end

local function OnChatLoot(message)
    local kind, info = ReadLine(message)
    -- Everyone passing adds nothing: each player's own pass has already been read.
    if not kind or kind == "allPassed" then
        return
    end
    RemoveExpired()
    local changed
    if kind == "choice" then
        changed = OnChoice(info.name, info.choice, info.item)
    elseif kind == "rolled" then
        changed = OnNumber(info.name, info.number, info.item)
    else
        changed = OnWinner(info.name, info.item)
    end
    if changed then
        UpdateRollWindow()
        ns.HistoryChanged()
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("START_LOOT_ROLL")
events:RegisterEvent("CHAT_MSG_LOOT")
events:SetScript("OnEvent", function(_, event, ...)
    if not ns.db then
        return
    end
    if event == "START_LOOT_ROLL" then
        OnRollStarted(...)
    else
        OnChatLoot(...)
    end
end)
