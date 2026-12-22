local _, ns = ...
local L = ns.L

-- Shares a roll: the Share button on a roll opens a small window that sends the roll to a
-- whisper, your target, Say, a chat channel, the party, the raid or the guild, or shows it as
-- text to copy. The choice, Lines and Reverse are remembered.

local WINDOW_WIDTH = 260
local PADDING = 12
local CONTROL_WIDTH = WINDOW_WIDTH - 2 * PADDING
local TOP = 40
local LABEL_HEIGHT = 16
local GAP = 12
-- The item shared is shown under the title, and the controls come under it.
local ITEM_TOP = 38
local ITEM_SIZE = 20
local CONTROLS_TOP = ITEM_TOP + ITEM_SIZE + GAP

-- The game sends at most 255 characters in one chat line; a longer line is split.
local MAX_LINE_LENGTH = 255
local MIN_NAMES, MAX_NAMES = 1, 40

local COPY_WIDTH = 380
local COPY_HEIGHT = 220

local window, itemIcon, itemLink, dropdown, whisperLabel, whisperBox, linesLabel, linesBox, reverseBox, reverseLabel, sendButton
local copyWindow, copyScroll, copyBox

------------------------------------------------------------------------------------------------
-- Where the roll can go
------------------------------------------------------------------------------------------------

local function InGroup()
    if IsInGroup then
        return IsInGroup()
    end
    return (GetNumPartyMembers and GetNumPartyMembers() > 0) or (GetNumRaidMembers and GetNumRaidMembers() > 0)
end

local function InRaid()
    if IsInRaid then
        return IsInRaid()
    end
    return GetNumRaidMembers and GetNumRaidMembers() > 0
end

-- The name to whisper your target by, when the target is another player. On Forever, UnitName
-- gives the surname as its second value, so only the first value is used.
local function TargetName()
    if UnitExists("target") and UnitIsPlayer("target") and not UnitIsUnit("target", "player") then
        return (UnitName("target"))
    end
end

-- The numbered chat channels you are in, such as 1. General. GetChannelList gives the number and
-- name of each, and on some clients also whether it is turned off, so the values are read by type.
local function Channels()
    local values = { GetChannelList() }
    local count = select("#", GetChannelList())
    local channels = {}
    local i = 1
    while i <= count do
        local id, name = values[i], values[i + 1]
        if type(id) == "number" and type(name) == "string" then
            channels[#channels + 1] = { id = id, name = name }
            i = i + 2
        else
            i = i + 1
        end
    end
    return channels
end

local CHANNEL_PREFIX = "CHANNEL:"

-- The channel's number now, or nothing when you are no longer in it. A channel is saved by its
-- name, as its number can change.
local function ChannelNumber(name)
    local id = GetChannelName(name)
    if id and id > 0 then
        return id
    end
end

-- Whether the roll can be sent to the choice now.
local function CanUse(value)
    if value == "WHISPER" then
        return whisperBox and strtrim(whisperBox:GetText()) ~= ""
    elseif value == "WHISPER_TARGET" then
        return TargetName() ~= nil
    elseif value == "PARTY" then
        return InGroup()
    elseif value == "RAID" then
        return InRaid()
    elseif value == "GUILD" then
        return IsInGuild()
    elseif value == "COPY" or value == "SAY" then
        return true
    elseif value and value:sub(1, #CHANNEL_PREFIX) == CHANNEL_PREFIX then
        return ChannelNumber(value:sub(#CHANNEL_PREFIX + 1)) ~= nil
    end
    return false
end

-- The choices in the list, made each time it opens; one that cannot be used now is grey. Whisper
-- stays open, as its name is written after choosing it.
local function Options()
    local options = {
        { value = "WHISPER", text = L.Share.Whisper },
        { value = "WHISPER_TARGET", text = L.Share.WhisperTarget, disabled = not CanUse("WHISPER_TARGET") },
        { value = "COPY", text = L.Share.Copy },
        { value = "SAY", text = L.Share.Say },
    }
    for _, channel in ipairs(Channels()) do
        options[#options + 1] = { value = CHANNEL_PREFIX .. channel.name, text = channel.id .. ". " .. channel.name }
    end
    options[#options + 1] = { value = "PARTY", text = L.Share.Party, disabled = not CanUse("PARTY") }
    options[#options + 1] = { value = "RAID", text = L.Share.Raid, disabled = not CanUse("RAID") }
    options[#options + 1] = { value = "GUILD", text = L.Share.Guild, disabled = not CanUse("GUILD") }
    return options
end

------------------------------------------------------------------------------------------------
-- The text
------------------------------------------------------------------------------------------------

-- A name as it is sent: with the number rolled, and "(won)" after the winner.
local function NamePart(roll, entry)
    local part = entry.name
    if entry.number then
        part = part .. " " .. entry.number
    end
    if entry.name == roll.winner then
        part = part .. " (" .. L.Share.Won .. ")"
    end
    return part
end

-- The whole roll in one line, for a chat channel such as General, which takes only one message
-- at a time: "[item] Greed: name 97 (won), name 67 - Pass: name". A choice no one made is left
-- out, and so are names that do not fit in the line the game allows. The choices are not parted
-- by "|", which the game reads as the start of a code and refuses.
local function BuildOneLine(roll, count, reverse)
    local line = roll.link or "?"
    local separator = " "
    for _, choice in ipairs(ns.CHOICES) do
        local names = ns.SortedNames(roll, choice, reverse)
        if names[1] then
            local heading = separator .. ns.ChoiceName(choice) .. ": "
            local first = NamePart(roll, names[1])
            if #line + #heading + #first > MAX_LINE_LENGTH then
                break
            end
            line = line .. heading .. first
            separator = " - "
            for n = 2, math.min(count, #names) do
                local part = ", " .. NamePart(roll, names[n])
                if #line + #part > MAX_LINE_LENGTH then
                    break
                end
                line = line .. part
            end
        end
    end
    return { line }
end

-- The lines to send: the item, and a line for each of Need, Greed and Pass with up to count names.
-- A line longer than the game allows goes on in a new line. plain gives the item's name in
-- brackets instead of the link, for text to paste outside the game.
local function BuildLines(roll, count, reverse, plain)
    local item = roll.link or "?"
    if plain and roll.link then
        item = roll.link:match("|h(%[.-%])|h") or roll.link
    end
    local lines = { item }
    for _, choice in ipairs(ns.CHOICES) do
        local line = ns.ChoiceName(choice) .. ": "
        local names = ns.SortedNames(roll, choice, reverse)
        if #names == 0 then
            lines[#lines + 1] = line .. "-"
        else
            local first = true
            for i = 1, math.min(count, #names) do
                local part = NamePart(roll, names[i])
                if first then
                    line = line .. part
                    first = false
                elseif #line + 2 + #part > MAX_LINE_LENGTH then
                    lines[#lines + 1] = line
                    line = part
                else
                    line = line .. ", " .. part
                end
            end
            lines[#lines + 1] = line
        end
    end
    return lines
end

------------------------------------------------------------------------------------------------
-- The copy window
------------------------------------------------------------------------------------------------

local function UpdateCopyHeight()
    copyScroll.content:SetHeight(math.max(copyBox:GetHeight(), 1))
    copyScroll:Update()
end

local function CreateCopyWindow()
    copyWindow = ns.CreateWindow("copy", COPY_WIDTH, COPY_HEIGHT, "share", "DIALOG")

    local title = copyWindow:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", PADDING, -10)
    title:SetText(L.Share.CopyTitle)

    local hint = copyWindow:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    hint:SetPoint("BOTTOMLEFT", PADDING, PADDING)
    hint:SetPoint("BOTTOMRIGHT", -PADDING, PADDING)
    hint:SetJustifyH("LEFT")
    hint:SetText(L.Share.CopyHint)

    copyScroll = ns.CreateScrollArea(copyWindow)
    copyScroll:SetPoint("TOPLEFT", PADDING, -TOP)
    copyScroll:SetPoint("BOTTOMRIGHT", -PADDING + 6, PADDING + 24)
    copyScroll.content:SetWidth(COPY_WIDTH - 2 * PADDING - 6)

    copyBox = CreateFrame("EditBox", nil, copyScroll.content)
    copyBox:SetMultiLine(true)
    copyBox:SetAutoFocus(false)
    copyBox:SetFontObject("ChatFontNormal")
    copyBox:SetPoint("TOPLEFT")
    copyBox:SetPoint("TOPRIGHT")
    copyBox:SetScript("OnEscapePressed", function()
        copyWindow:Hide()
    end)
    -- The text is only to copy: anything typed puts it back, all marked.
    copyBox:SetScript("OnTextChanged", function(self, userInput)
        if userInput then
            self:SetText(copyWindow.text or "")
            self:HighlightText()
        end
        UpdateCopyHeight()
    end)
    copyBox:SetScript("OnSizeChanged", UpdateCopyHeight)
end

local function ShowCopyText(text)
    if not copyWindow then
        CreateCopyWindow()
    end
    copyWindow.text = text
    copyBox:SetText(text)
    copyWindow:Show()
    copyWindow:Raise()
    copyScroll:ScrollToTop()
    copyBox:SetFocus()
    copyBox:HighlightText()
end

------------------------------------------------------------------------------------------------
-- The share window
------------------------------------------------------------------------------------------------

local function ClampNames(value)
    return math.max(MIN_NAMES, math.min(MAX_NAMES, math.floor(value)))
end

local function UpdateSendButton()
    local target = ns.db.share.target
    sendButton:SetText(target == "COPY" and L.Share.ShowText or L.Share.Send)
    sendButton:SetEnabled(CanUse(target))
end

-- Places the controls under each other; the name field is only there when Whisper is chosen.
local function Layout()
    local y = CONTROLS_TOP + 20 + GAP
    local whisper = ns.db.share.target == "WHISPER"
    whisperLabel:SetShown(whisper)
    whisperBox:SetShown(whisper)
    if whisper then
        whisperLabel:SetPoint("TOPLEFT", PADDING, -y)
        y = y + LABEL_HEIGHT
        whisperBox:SetPoint("TOPLEFT", PADDING, -y)
        y = y + 20 + GAP
    end
    linesLabel:SetPoint("TOPLEFT", PADDING, -y)
    y = y + LABEL_HEIGHT
    linesBox:SetPoint("TOPLEFT", PADDING, -y)
    y = y + 20 + GAP
    reverseBox:SetPoint("TOPLEFT", PADDING, -y)
    y = y + 20 + GAP
    sendButton:SetPoint("TOPLEFT", PADDING, -y)
    y = y + 22 + PADDING
    window:SetHeight(y)
    UpdateSendButton()
end

-- Sends the roll, or shows it to copy. Every line goes in the same click, as the game only lets
-- an addon write in Say or a public channel such as General right after a click. A channel takes
-- only one message at a time, so there the roll goes in one line.
local function Send()
    local roll = window.roll
    local settings = ns.db.share
    local count = tonumber(linesBox:GetText())
    if count then
        settings.lines = ClampNames(count)
    end
    linesBox:SetText(settings.lines)

    local target = settings.target
    if not roll or not CanUse(target) then
        return
    end
    if target == "COPY" then
        ShowCopyText(table.concat(BuildLines(roll, settings.lines, settings.reverse, true), "\n"))
        return
    end

    local chatType, channel = target, nil
    if target == "WHISPER" then
        chatType, channel = "WHISPER", strtrim(whisperBox:GetText())
    elseif target == "WHISPER_TARGET" then
        chatType, channel = "WHISPER", TargetName()
    elseif target:sub(1, #CHANNEL_PREFIX) == CHANNEL_PREFIX then
        chatType, channel = "CHANNEL", ChannelNumber(target:sub(#CHANNEL_PREFIX + 1))
    end
    local lines
    if chatType == "CHANNEL" then
        lines = BuildOneLine(roll, settings.lines, settings.reverse)
    else
        lines = BuildLines(roll, settings.lines, settings.reverse)
    end
    for _, line in ipairs(lines) do
        SendChatMessage(line, chatType, nil, channel)
    end
end

-- A label above a control, with a tooltip on both saying what the control does.
local function CreateLabel(text, control, tip, default)
    local label = window:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetText(text)
    if tip then
        ns.AddTooltip(control, text, tip, default)
    end
    return label
end

local function CreateShareWindow()
    -- Its own look, set on the Options tab; always above the other windows it opens from.
    window = ns.CreateWindow("share", WINDOW_WIDTH, 200, nil, "DIALOG")

    local title = window:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", PADDING, -10)
    title:SetText(L.Share.Title)

    -- The icon and link of the item shared; the mouse over them shows the item's tooltip.
    local item = CreateFrame("Button", nil, window)
    item:SetPoint("TOPLEFT", PADDING, -ITEM_TOP)
    item:SetSize(CONTROL_WIDTH, ITEM_SIZE)
    itemIcon = item:CreateTexture(nil, "ARTWORK")
    itemIcon:SetSize(ITEM_SIZE, ITEM_SIZE)
    itemIcon:SetPoint("LEFT")
    itemLink = item:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    itemLink:SetPoint("LEFT", itemIcon, "RIGHT", 6, 0)
    itemLink:SetPoint("RIGHT")
    itemLink:SetJustifyH("LEFT")
    itemLink:SetWordWrap(false)
    item:SetScript("OnEnter", function(self)
        if window.roll and window.roll.link then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetHyperlink(window.roll.link)
            GameTooltip:Show()
        end
    end)
    item:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    dropdown = ns.CreateDropdown(window, CONTROL_WIDTH, Options, function(value)
        ns.db.share.target = value
        Layout()
    end)
    dropdown:SetPoint("TOPLEFT", PADDING, -CONTROLS_TOP)

    whisperBox = ns.CreateTextBox(window, CONTROL_WIDTH)
    whisperBox:SetScript("OnTextChanged", UpdateSendButton)
    whisperLabel = CreateLabel(L.Share.WhisperName, whisperBox)

    linesBox = ns.CreateNumberBox(window, 50, function(value, box)
        if value then
            ns.db.share.lines = ClampNames(value)
        end
        box:SetText(ns.db.share.lines)
    end)
    linesLabel = CreateLabel(L.Share.Lines, linesBox, L.Share.LinesTip, "5")

    reverseBox = ns.CreateCheckbox(window, function(checked)
        ns.db.share.reverse = checked
    end)
    ns.AddTooltip(reverseBox, L.Share.Reverse, L.Share.ReverseTip, L.Share.Off)
    reverseLabel = window:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    reverseLabel:SetPoint("LEFT", reverseBox, "RIGHT", 8, 0)
    reverseLabel:SetText(L.Share.Reverse)

    sendButton = ns.CreateButton(window, L.Share.Send, CONTROL_WIDTH)
    sendButton:SetDisabledFontObject("GameFontDisable")
    sendButton:SetScript("OnClick", Send)

    -- What can be used changes with the target, the group, the guild and the channels.
    for _, event in ipairs({ "PLAYER_TARGET_CHANGED", "GROUP_ROSTER_UPDATE", "PARTY_MEMBERS_CHANGED",
        "RAID_ROSTER_UPDATE", "PLAYER_GUILD_UPDATE", "CHANNEL_UI_UPDATE" }) do
        pcall(window.RegisterEvent, window, event)
    end
    window:SetScript("OnEvent", function(self)
        if self:IsShown() then
            UpdateSendButton()
        end
    end)
end

-- The addon window a frame lies in: the first frame up from it that is one of the windows.
local function OwnerWindow(frame)
    while frame and not frame.key do
        frame = frame:GetParent()
    end
    return frame
end

-- Windows the share window has been opened from. Each closes the share window when it closes
-- itself; when the whole interface is hidden (Alt+Z), the share window hides with it and is not
-- closed.
local hookedOwners = {}

local function CloseWithOwner(owner)
    if hookedOwners[owner] then
        return
    end
    hookedOwners[owner] = true
    owner:HookScript("OnHide", function(self)
        if window.owner == self and UIParent:IsShown() then
            window:Hide()
        end
    end)
end

-- Opens the share window for a roll, from a frame in the roll window or the history; open
-- already, it shares the new roll instead. It closes with the window it was opened from.
function ns.OpenShareWindow(roll, from)
    if not window then
        CreateShareWindow()
    end
    local owner = OwnerWindow(from)
    window.owner = owner
    if owner then
        CloseWithOwner(owner)
    end
    local settings = ns.db.share
    window.roll = roll
    itemIcon:SetTexture(roll.texture or "Interface\\Icons\\INV_Misc_QuestionMark")
    itemLink:SetText(roll.link or "?")
    dropdown:SetValue(settings.target)
    linesBox:SetText(settings.lines)
    reverseBox:SetChecked(settings.reverse)
    Layout()
    window:Show()
    window:Raise()
end

function ns.UpdateShareWindowLook()
    if window then
        ns.ApplyWindowLook(window)
    end
    if copyWindow then
        ns.ApplyWindowLook(copyWindow)
    end
end
