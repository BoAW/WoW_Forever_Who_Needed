local addonName, ns = ...

-- The saved settings and history, the slash command, and the deleting of old rolls.

ns.WINDOW_DEFAULTS = {
    texture = "Solid",
    r = 0, g = 0, b = 0,
    alpha = 0.8,
    scale = 1,
    strata = "MEDIUM",
}

local DEFAULTS = {
    autoDelete = true,
    autoDeleteDays = 30,
}

-- What the share window remembers: where the roll goes, how many names under each choice, and
-- whether the lowest numbers come first.
local SHARE_DEFAULTS = {
    target = "WHISPER",
    lines = 5,
    reverse = false,
}

local SECONDS_PER_DAY = 24 * 60 * 60

-- Fills in every setting a saved table lacks, so a newer version finds all it needs.
local function FillDefaults(target, defaults)
    for key, value in pairs(defaults) do
        if target[key] == nil then
            target[key] = value
        end
    end
end

-- On Forever, UnitName gives the surname as its second value; several characters can share a
-- first name, so the full name is what tells them apart.
function ns.GetCharacterName()
    local first, surname = UnitName("player")
    if type(surname) == "string" and surname ~= "" then
        return first .. " " .. surname
    end
    return first
end

-- Reads one of the game clock's settings. A setting the client does not have gives the default.
local function ClockSetting(name, default)
    local value = GetCVar and GetCVar(name)
    if value == nil then
        return default
    end
    return value == "1"
end

-- How far the server's clock is from yours, in seconds: the difference between the two clocks
-- now, rounded to a quarter of an hour.
local function ServerOffset()
    local serverHour, serverMinute = GetGameTime()
    local now = date("*t")
    local minutes = (serverHour * 60 + serverMinute) - (now.hour * 60 + now.min)
    if minutes > 720 then
        minutes = minutes - 1440
    elseif minutes < -720 then
        minutes = minutes + 1440
    end
    return math.floor(minutes / 15 + 0.5) * 15 * 60
end

-- Date and time of a saved roll, as the game clock shows time: 24 hours ("21:42") or AM/PM
-- ("9:42 PM") after its 24 Hour Mode, and the server's time when Use Local Time is off.
function ns.FormatTime(seconds)
    if not ClockSetting("timeMgrUseLocalTime", true) then
        seconds = seconds + ServerOffset()
    end
    local day = date("%Y-%m-%d", seconds)
    if ClockSetting("timeMgrUseMilitaryTime", true) then
        return day .. " " .. date("%H:%M", seconds)
    end
    local hour = tonumber(date("%H", seconds))
    local suffix = hour < 12 and (_G.TIMEMANAGER_AM or "AM") or (_G.TIMEMANAGER_PM or "PM")
    hour = hour % 12
    if hour == 0 then
        hour = 12
    end
    return day .. " " .. hour .. date(":%M", seconds) .. " " .. suffix
end

-- Deletes saved rolls older than the chosen number of days, when that is turned on.
function ns.DeleteOldRolls()
    local db = ns.db
    if not db.autoDelete then
        return
    end
    local oldest = time() - db.autoDeleteDays * SECONDS_PER_DAY
    for i = #db.history, 1, -1 do
        if (db.history[i].time or 0) < oldest then
            table.remove(db.history, i)
        end
    end
end

-- Things to update when the history changes; each window adds its own.
local historyListeners = {}

function ns.OnHistoryChanged(func)
    historyListeners[#historyListeners + 1] = func
end

function ns.HistoryChanged()
    for _, func in ipairs(historyListeners) do
        func()
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, name)
    if name ~= addonName then
        return
    end
    self:UnregisterEvent("ADDON_LOADED")

    WhoNeededDB = WhoNeededDB or {}
    local db = WhoNeededDB
    FillDefaults(db, DEFAULTS)
    db.history = db.history or {}
    db.share = db.share or {}
    FillDefaults(db.share, SHARE_DEFAULTS)
    db.windows = db.windows or {}
    -- The share and copy windows only save where they are; they take the roll window's look.
    for _, key in ipairs({ "rolls", "main", "share", "copy" }) do
        db.windows[key] = db.windows[key] or {}
        FillDefaults(db.windows[key], ns.WINDOW_DEFAULTS)
    end
    ns.db = db

    ns.DeleteOldRolls()
end)

SLASH_WHONEEDED1 = "/whoneeded"
SlashCmdList.WHONEEDED = function(message)
    local command = strtrim(message or ""):lower()
    if command == "rolls" then
        ns.ToggleRollWindow()
    else
        ns.ToggleMainWindow()
    end
end
