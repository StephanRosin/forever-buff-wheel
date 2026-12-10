-- Minimaler Nachbau der WoW-API, gerade genug, um ForeverBuffWheel zu laden und
-- zu treiben. Laeuft unter Lua 5.1, wie im Spiel (5.4 kennt kein math.atan2).

local M = { frames = {}, byName = {}, attributes = {}, chat = {}, bindings = {} }

-- Gueltige Event-Namen: empirisch aus allen installierten Addons gezogen.
-- LEARNED_SPELL_IN_TAB ist bewusst entfernt -- der echte Client 2.5.6 lehnt es ab.
M.knownEvents = {}
for line in io.lines("known-events.txt") do
    line = line:gsub("%s+$", "")
    if line ~= "" then M.knownEvents[line] = true end
end

local widget = {}
widget.__index = function(t, k)
    -- Interne Felder duerfen NICHT automatisch zu Funktionen werden, sonst
    -- schlaegt "self._events = self._events or {}" fehl.
    -- Nur CamelCase-Schluessel sind WoW-Widget-Methoden. Alles andere sind
    -- Datenfelder des Addons und muessen wie im Spiel nil liefern, sonst
    -- verdeckt der Mock echte Zustaende (z.B. "dragging").
    if type(k) ~= "string" or not k:match("^%u") then return nil end
    -- Jede nicht modellierte Widget-Methode ist ein No-op.
    local f = function() end
    rawset(t, k, f)
    return f
end

local function newWidget(name)
    local w = setmetatable({ _name = name, _scripts = {}, _events = {}, _shown = false }, widget)
    function w:GetName() return self._name end
    function w:SetScript(s, fn) self._scripts[s] = fn end
    function w:SetTexture(path) M.lastTexture = path end
    function w:SetColorTexture(...) M.lastTexture = "COLOR" end
    function w:AddMaskTexture(m) M.maskApplied = true; M.maskedTexture = self end
    function w:RemoveMaskTexture(m) M.maskApplied = false end
    function w:GetScript(s) return self._scripts[s] end
    function w:Show() self._shown = true end
    function w:Hide() self._shown = false end
    function w:SetShown(v) self._shown = not not v end
    function w:IsShown() return self._shown end
    function w:GetEffectiveScale() return 1 end
    function w:GetWidth() return 100 end
    -- Fuer das Optionsfenster: Masse muessen Zahlen sein.
    function w:GetHeight() return 20 end
    function w:GetStringWidth() return 50 end
    function w:GetVerticalScroll() return 0 end
    function w:GetFrameLevel() return 1 end
    function w:CreateTexture() return newWidget() end
    function w:CreateMaskTexture()
        local m = newWidget()
        M.masksCreated = (M.masksCreated or 0) + 1
        return m
    end
    function w:CreateFontString() return newWidget() end
    function w:SetAttribute(k, v) M.attributes[k] = v end
    function w:GetAttribute(k) return M.attributes[k] end
    function w:RegisterEvent(e)
        -- Der eigentliche Client wirft bei unbekannten Event-Namen einen Fehler
        -- und bricht damit die restliche Datei ab. Genau das muss der Mock
        -- nachbilden, sonst rutscht so ein Tippfehler durch.
        if not M.knownEvents[e] then
            error('Frame:RegisterEvent(): Attempt to register unknown event "' .. tostring(e) .. '"', 2)
        end
        self._events[e] = true
    end
    return w
end
M.newWidget = newWidget

function CreateFrame(_, name, _, _)
    local f = newWidget(name)
    table.insert(M.frames, f)
    if name then M.byName[name] = f end
    return f
end

UIParent = newWidget("UIParent")
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) table.insert(M.chat, m) end }
SlashCmdList = {}
BOOKTYPE_SPELL = "spell"

function wipe(t) for k in pairs(t) do t[k] = nil end return t end
C_Timer = { After = function(_, fn) M.pendingTimer = fn end }
C_EventUtils = { IsEventValid = function(e) return M.knownEvents[e] == true end }

-- Spielzustand, den die Tests umstellen
M.state = {
    class        = "PRIEST",
    known        = { ["Power Word: Fortitude"]=true, ["Prayer of Fortitude"]=true,
                     ["Shadow Protection"]=true, ["Divine Spirit"]=true,
                     ["Inner Fire"]=true },
    cursor       = { 0, 0 },
    inCombat     = false,
    unusable     = {},
}

function UnitClass() return "x", M.state.class end
function UnitFactionGroup() return M.state.faction or "Alliance" end
C_AddOns = { IsAddOnLoaded = function(name) return M.state.loaded and M.state.loaded[name] or false end }
M.state.ids, M.state.items = {}, {}
function GetItemCount(id) return M.state.items[id] or 0 end
function GetSpellBookItemInfo(i)
    return "SPELL", M.state.ids[GetSpellBookItemName(i)]
end
-- Vier Rueckgaben wie im Spiel; die vierte ist die Interface-Nummer.
M.build = { "2.5.6", "69110", "Aug 12 2026", 20506 }
function GetBuildInfo() return M.build[1], M.build[2], M.build[3], M.build[4] end
function M.setBuild(version, iface) M.build = { version, "0", "Jan 1 2026", iface } end

function GetTime() return 1000 end
function GetCursorPosition() return M.state.cursor[1], M.state.cursor[2] end
function InCombatLockdown() return M.state.inCombat end
function ClearOverrideBindings() M.bindings = {} end
function SetOverrideBindingClick(_, _, key, btn) M.bindings[key] = btn end
function GetSpellTexture(s) return "TEX:" .. s end
function GetSpellCooldown() return 0, 0 end
function IsUsableSpell(s) if M.state.unusable[s] then return false, false end return true, false end

-- Zauberbuch: ein Tab, alle bekannten Zauber
function GetNumSpellTabs() return 1 end
function GetSpellTabInfo() 
    local n = 0
    for _ in pairs(M.state.known) do n = n + 1 end
    return "Priester", "", 0, n
end
function GetSpellBookItemName(i)
    local list = {}
    for name in pairs(M.state.known) do list[#list+1] = name end
    table.sort(list)
    return list[i]
end

return M
