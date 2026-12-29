local ADDON, ns = ...

-- This character's settings as one table, out and in again, for the suite
-- addon Forever UI, which knows us by this global. Our own storage stays
-- where it is; without the suite nothing here runs. Tested against the
-- suite: ForeverUI/tests/stories.lua.
local api = {}
_G[ADDON] = api

-- Raised when the table's shape changes.
local FORMAT = 1

-- "NEW": this account had no settings of ours before this login. First in
-- the TOC, so this handler comes before the ones that create the table.
local fresh = false
local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, _, name)
    if name ~= ADDON then return end
    self:UnregisterEvent("ADDON_LOADED")
    fresh = ForeverBuffWheelDB == nil
end)
function api.SettingsState() return fresh and "NEW" or "EXISTING" end

-- No named profiles: the suite has none to make here.
api.NoProfiles = true

-- Not in the export and never written by ApplySettings: the key, the
-- spell it casts in combat, and the language.
local KEPT = { key = true, combatKeys = true, fallbacks = true, fallback = true, language = true }

-- `account` holds what applies to every character. The suite asks before it
-- puts the account's part back.
function api.ExportSettings()
    local account = CopyTable(ns.AccountDB())
    for key in pairs(KEPT) do account[key] = nil end
    return { format = FORMAT, account = account }
end

-- The parts there are, at once. true, or nil and why not, with nothing changed.
function api.ApplySettings(data)
    if type(data) ~= "table" or data.format ~= FORMAT then return nil, "FORMAT" end
    if type(data.account) ~= "table" then return nil, "FORMAT" end
    if InCombatLockdown() then return nil, "COMBAT" end
    if data.account then
        local from, db = CopyTable(data.account), ns.AccountDB()
        for key in pairs(db) do
            if not KEPT[key] then db[key] = nil end
        end
        for key, value in pairs(from) do
            if not KEPT[key] then db[key] = value end
        end
        ns.LoadUI()
        if ns.RefreshOptions then ns.RefreshOptions() end
    end
    return true
end

-- Gives the key back until the next loading, or takes it again; nothing is stored.
function api.Mute(on)
    ns.muted = on
    ns.ApplyBinding()
end
