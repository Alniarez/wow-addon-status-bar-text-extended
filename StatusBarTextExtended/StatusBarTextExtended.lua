local ADDON_NAME = ...

local DEBUG = AlniDev and AlniDev.debug[ADDON_NAME] or false

local REFRESH_INTERVAL = 30

local experienceBars = {}
local lastSeenXP

local function DebugPrint(...)
    if DEBUG then print("|cff33ff99" .. ADDON_NAME .. ":|r", ...) end
end

-- 13K, 100.2K, 1.5M
local function FormatShortNumber(n)
    local text
    if n >= 1e6 then
        text = string.format("%.1fM", n / 1e6)
    elseif n >= 1e3 then
        text = string.format("%.1fK", n / 1e3)
    else
        return tostring(math.floor(n))
    end
    return (text:gsub("%.0([KM])$", "%1"))
end

local function AddGainedXPToSession()
    local session = StatusBarTextExtendedDB.session
    local xp, total, level = UnitXP("player"), UnitXPMax("player"), UnitLevel("player")
    if lastSeenXP and session then
        local gained
        if level == lastSeenXP.level then
            gained = xp - lastSeenXP.xp
        elseif level == lastSeenXP.level + 1 then
            gained = lastSeenXP.total - lastSeenXP.xp + xp
        end
        if gained and gained > 0 then
            session.gained = session.gained + gained
        end
    end
    lastSeenXP = { xp = xp, total = total, level = level }
end

local function GetExperienceText()
    local current, total = UnitXP("player"), UnitXPMax("player")
    if not (current and total and total > 0) then
        return nil
    end
    local text = string.format("XP: %s/%s (%d%%)", FormatShortNumber(current), FormatShortNumber(total),
        math.ceil(current / total * 100))
    text = text .. "  to level: " .. FormatShortNumber(total - current)
    local rested = GetXPExhaustion and GetXPExhaustion()
    if rested and rested > 0 then
        text = text .. string.format("  rested: %s (%d%%)", FormatShortNumber(rested),
            math.floor(rested / total * 100))
    end
    local session = StatusBarTextExtendedDB.session
    if session and session.gained > 0 then
        local hours = math.max(time() - session.start, 60) / 3600
        text = text .. string.format("  session: %s (%s/h)", FormatShortNumber(session.gained),
            FormatShortNumber(session.gained / hours))
    end
    return text
end

local function RewriteExperienceBars()
    local text = GetExperienceText()
    if not text then
        return
    end
    for _, bar in ipairs(experienceBars) do
        bar.OverlayFrame.Text:SetText(text)
    end
end

local function RewriteReputationBar(bar)
    local name, value, max = bar.name, bar.value, bar.max
    if type(name) ~= "string" or not name:find("%d", 1, true) or not (value and max and max > 0) then
        return
    end
    bar.OverlayFrame.Text:SetText(name:format(value, max) .. string.format(" (%d%%)", math.floor(value / max * 100)))
end

local function HasBarText(bar)
    return bar and bar.UpdateCurrentText and bar.OverlayFrame and bar.OverlayFrame.Text
end

local function HookStatusBars()
    local barsEnum = StatusTrackingBarInfo and StatusTrackingBarInfo.BarsEnum
    if not barsEnum then
        return
    end
    for _, container in ipairs({ MainStatusTrackingBarContainer, SecondaryStatusTrackingBarContainer }) do
        local containerBars = container and container.bars
        if containerBars then
            local experience = containerBars[barsEnum.Experience]
            if HasBarText(experience) then
                table.insert(experienceBars, experience)
                hooksecurefunc(experience, "UpdateCurrentText", RewriteExperienceBars)
            end
            local reputation = barsEnum.Reputation and containerBars[barsEnum.Reputation]
            if HasBarText(reputation) and reputation.Update then
                hooksecurefunc(reputation, "Update", RewriteReputationBar)
                hooksecurefunc(reputation, "UpdateCurrentText", RewriteReputationBar)
                RewriteReputationBar(reputation)
            end
        end
    end
    DebugPrint("experience bars hooked:", #experienceBars)
end

local events = {}

function events.PLAYER_ENTERING_WORLD(isInitialLogin)
    if isInitialLogin or not StatusBarTextExtendedDB.session then
        StatusBarTextExtendedDB.session = { start = time(), gained = 0 }
    end
    lastSeenXP = nil
    AddGainedXPToSession()
    RewriteExperienceBars()
end

function events.PLAYER_XP_UPDATE()
    AddGainedXPToSession()
    RewriteExperienceBars()
end

events.UPDATE_EXHAUSTION = RewriteExperienceBars
events.PLAYER_UPDATE_RESTING = RewriteExperienceBars

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(self, event, ...)
    if event ~= "ADDON_LOADED" then
        events[event](...)
        return
    end
    if ... ~= ADDON_NAME then
        return
    end
    self:UnregisterEvent("ADDON_LOADED")
    StatusBarTextExtendedDB = StatusBarTextExtendedDB or {}
    HookStatusBars()
    for name in pairs(events) do
        self:RegisterEvent(name)
    end
    C_Timer.NewTicker(REFRESH_INTERVAL, RewriteExperienceBars)
end)
