--[[---------------------------------------------------------------------------
Input.lua -- Secure-Button, Tastenbelegung, Zustandsautomat, Kampflogik.

Uebernommen aus SummonWheel. Der Ablauf:

  Die eingestellte Taste (Standard: mittlere Maustaste) ist per
  SetOverrideBindingClick auf einen SecureActionButton gelegt, der auf
  Druecken UND Loslassen hoert.

  Druecken: PreClick leert die Attribute (der Druck castet nichts) und
  oeffnet das Rad. Halten: OnUpdate rechnet den Winkel. Loslassen: PreClick
  schreibt den gewaehlten Buff als Makro ins Attribut, der Secure-Handler
  castet ihn ueber typerelease, PostClick schliesst das Rad.

  Anders als in SummonWheel wird das Halten nicht per IsMouseButtonDown
  abgefragt: die Taste darf auch eine Tastaturtaste sein.

Kampf: Attribute und Bindings sind waehrend InCombatLockdown() gesperrt.
Deshalb gilt die Invariante, dass bei geschlossenem Rad IMMER der
Kampfzauber im Attribut steht (ns.CombatSpell: fest eingestellt oder der
zuletzt gewaehlte); im Kampf castet die Taste ihn direkt.
-----------------------------------------------------------------------------]]

local ADDON, ns = ...
local ui, L = ns.ui, ns.L

local sqrt, deg, atan2, abs = math.sqrt, math.deg, math.atan2, math.abs

local active      = false   -- die Klasse hat Buffs (Schurken nicht)
local open        = false
local previewMode = false
local visible     = {}
local selection
local centerX, centerY
local testMode    = false   -- /buffwheel clicktest

local function Say(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cffa335eeForever Buff Wheel:|r " .. msg)
end

-- Diagnose, per /buffwheel debug umschaltbar.
local function Debug(msg)
    if ForeverBuffWheelDB and ForeverBuffWheelDB.debug then
        DEFAULT_CHAT_FRAME:AddMessage("|cff888888SW|r " .. msg)
    end
end

-- --------------------------------------------------------------------------
-- Der Secure-Button
-- --------------------------------------------------------------------------
local castButton = CreateFrame("Button", "ForeverBuffWheelCastButton", UIParent,
                               "SecureActionButtonTemplate")
castButton:SetSize(1, 1)
castButton:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
-- Beide funktionierenden SecureActionButtons in diesem Client -- LibActionButton
-- und Questies TrackerItemButton -- registrieren BEIDE Klickarten. Nur "AnyUp"
-- allein hat nicht gecastet.
castButton:RegisterForClicks("AnyDown", "AnyUp")

-- --------------------------------------------------------------------------
-- Zauberdaten -- alles ueber die Zauber-ID, alles aus dem Client
-- --------------------------------------------------------------------------
--[[ Config.lua nennt je Eintrag die IDs aller Raenge. Ob ein Rang gelernt ist,
der Name in der Sprache des Clients, Symbol, Abklingzeit und ob der Zauber
gerade geht: alles fragt der Client per ID (WoW Forever unter C_SpellBook
und C_Spell, TBC unter den alten globalen Namen). Eine ID, die der Client
nicht kennt, hat keinen Namen und faellt weg. So kommt das Addon ohne
englische Zaubernamen aus. Vorbild: Raid/BuffData.lua in Forever Unit Frames. ]]
local Api = {}

-- Forever liefert manche Werte als "Secret": schon ein Vergleich wirft.
local function Plain(v)
    if issecretvalue and issecretvalue(v) then return nil end
    return v
end

local function call(f, ...)
    if type(f) ~= "function" then return nil end
    local ok, a, b = pcall(f, ...)
    if ok then return a, b end
end

function Api.Known(id)
    local book = C_SpellBook
    local f = (book and book.IsSpellKnown) or IsPlayerSpell or IsSpellKnown
    return Plain(call(f, id)) == true
end

function Api.Name(id)
    local name = Plain(call(C_Spell and C_Spell.GetSpellName, id))
    if not name then name = Plain(call(GetSpellInfo, id)) end
    if type(name) == "string" and name ~= "" then return name end
end

-- Hoechster gelernter Rang der ersten Form, von der einer gelernt ist
-- (Ice Armor vor Frost Armor), oder nil.
function Api.HighestKnown(forms)
    for _, ids in ipairs(forms) do
        for i = #ids, 1, -1 do
            if Api.Known(ids[i]) then return ids[i] end
        end
    end
end

local function HasReagentEconomy()
    for _, id in ipairs(ns.reagentEconomy) do
        if Api.Known(id) then return true end
    end
    return false
end

-- nil blendet die Zahl aus. Mit Reagent Economy entfaellt nur die Warnung bei null.
function Api.ReagentCount(id, reagent)
    if not reagent then return nil end
    local item = reagent[id] or reagent.default
    local n = Plain(call((C_Item and C_Item.GetItemCount) or GetItemCount, item)) or 0
    if n == 0 and ns.groupBuffReagents[item] and HasReagentEconomy() then return nil end
    return n
end

-- Zeigt die Abklingzeit des Zaubers (meist die globale) im Cooldown-Rahmen.
-- Forever gibt Start und Dauer als Secret; nur das Duration-Objekt darf an den
-- Rahmen, rechnen darf das Addon damit nicht.
function Api.ShowCooldown(cd, id)
    if C_Spell and type(C_Spell.GetSpellCooldownDuration) == "function"
       and cd.SetCooldownFromDurationObject then
        local dur = C_Spell.GetSpellCooldownDuration(id)
        if dur then cd:SetCooldownFromDurationObject(dur) else cd:Clear() end
        return
    end
    if type(GetSpellCooldown) == "function" then
        local start, duration = GetSpellCooldown(id)
        if issecretvalue and (issecretvalue(start) or issecretvalue(duration)) then
            cd:Clear()      -- rechnen verboten, ein Duration-Objekt gibt es hier nicht
        elseif start and duration and duration > 0 then cd:SetCooldown(start, duration) else cd:Clear() end
    end
end

function Api.Texture(id)
    return call(C_Spell and C_Spell.GetSpellTexture, id) or call(GetSpellTexture, id)
end

-- Castbar oder nicht haengt nicht an der Abklingzeit: Forever gibt sie als
-- Secret zurueck, und ein Vergleich warf im Spiel. Was geheim ist, gilt als
-- castbar; der Client lehnt notfalls selbst ab.
function Api.Castable(id)
    local usable, noMana
    if C_Spell and type(C_Spell.IsSpellUsable) == "function" then
        usable, noMana = call(C_Spell.IsSpellUsable, id)
    else
        usable, noMana = call(IsUsableSpell, id)
    end
    usable, noMana = Plain(usable), Plain(noMana)
    if usable == nil then return true end
    return (usable and not noMana) and true or false
end

ns.Api = Api

-- Der Name, unter dem ein Eintrag in Optionen und Rad steht: der des
-- hoechsten gelernten Rangs, sonst der des ersten, den der Client kennt.
function ns.EntryName(forms)
    local id = Api.HighestKnown(forms)
    if id then return Api.Name(id) end
    for _, ids in ipairs(forms) do
        for _, i in ipairs(ids) do
            local name = Api.Name(i)
            if name then return name end
        end
    end
end

-- Was die Taste im Kampf castet: der fest eingestellte Zauber (hoechster
-- gelernter Rang), sonst der zuletzt gewaehlte. Ist der feste noch nicht
-- gelernt oder sein Name noch nicht geladen, gilt ebenfalls der letzte.
function ns.CombatSpell()
    local key = ns.CombatKey()
    for _, d in ipairs(key and ns.defaults or {}) do
        if d.key == key then
            local id = Api.HighestKnown(ns.FormsOf(d))
            local name = id and Api.Name(id)
            if name then return name end
        end
    end
    return ns.Fallback()
end

local function BuildVisible()
    wipe(visible)
    for _, e in ipairs(ns.Entries()) do
        local id = Api.HighestKnown(e.forms)
        local name = id and Api.Name(id)
        if name then
            visible[#visible + 1] = {
                key     = e.key,
                ring    = e.ring,
                angle   = e.angle,
                id      = id,
                spell   = name,     -- "/cast <Name>" castet den hoechsten Rang
                label   = name,
                texture = Api.Texture(id),
                showCooldown = function(cd) Api.ShowCooldown(cd, id) end,
                count   = Api.ReagentCount(id, e.reagent),
                usable  = Api.Castable(id),
            }
        end
    end
end

local function HasOuter()
    for _, e in ipairs(visible) do if e.ring == "o" then return true end end
    return false
end
ns.HasOuter = HasOuter

-- --------------------------------------------------------------------------
-- Auswahl -- rein ueber den Winkel, nie ueber die Icon-Position
-- --------------------------------------------------------------------------
local function UpdateSelection()
    local scale = UIParent:GetEffectiveScale()
    local x, y = GetCursorPosition()
    x, y = x / scale, y / scale

    local dx, dy = x - centerX, y - centerY
    local dist = sqrt(dx * dx + dy * dy)
    local outer = HasOuter()
    local reachEnd = (outer and ui.outerRadius or ui.radius) + ui.reach
    if dist < ui.deadZone or dist > reachEnd then
        selection = nil
        return
    end

    -- Ring nach Entfernung: hinter der Mitte zwischen beiden Ringen der aeussere.
    -- Ist der gewaehlte Ring leer, gilt der andere.
    local ring = (outer and dist > (ui.radius + ui.outerRadius) / 2) and "o" or "i"
    local any = false
    for _, e in ipairs(visible) do if e.ring == ring then any = true break end end
    if not any then ring = (ring == "o") and "i" or "o" end

    local angle = deg(atan2(dy, dx)) % 360
    local best, bestDiff
    for i, e in ipairs(visible) do
        if e.ring == ring then
            local d = abs(angle - e.angle) % 360
            if d > 180 then d = 360 - d end
            if (not bestDiff) or d < bestDiff then best, bestDiff = i, d end
        end
    end
    selection = best
end

-- --------------------------------------------------------------------------
-- Oeffnen und schliessen
-- --------------------------------------------------------------------------
local function OpenWheel()
    BuildVisible()

    local scale = UIParent:GetEffectiveScale()
    local x, y = GetCursorPosition()
    centerX, centerY = x / scale, y / scale

    selection    = nil
    open         = true

    ns.Wheel:Open(visible, centerX, centerY)
end

local function CloseWheel()
    open         = false
    previewMode  = false
    selection    = nil
    ns.Wheel:Close()
end

-- --------------------------------------------------------------------------
-- Der Treiber
-- --------------------------------------------------------------------------
local driver = CreateFrame("Frame")
driver:SetScript("OnUpdate", function(_, elapsed)
    if not active or testMode then return end

    if previewMode then
        UpdateSelection()
        ns.Wheel:Update(elapsed, selection)
        return
    end

    if open then
        UpdateSelection()
        ns.Wheel:Update(elapsed, selection)
    end
end)

-- --------------------------------------------------------------------------
-- Klickbehandlung
-- --------------------------------------------------------------------------
-- Warum ein MAKRO statt type="spell":
--
-- Gemessen im Spiel: type="spell" wird ausschliesslich beim DRUECKEN
-- ausgefuehrt. Fuer das Loslassen gibt es keine Spell-Aktion -- LibActionButton
-- schreibt genau das in einem Kommentar ("there is no corresponding action to
-- release a spell button, only 'actionrelease' exists").
--
-- Ein Makro laesst sich dagegen ueber "typerelease" auch beim Loslassen
-- ausloesen. Genau so macht es OPie (OPieCore.lua:610):
--     SetAttribute("pressAndHoldAction", 1)
--     SetAttribute("type", "macro")
--     SetAttribute("typerelease", "macro")
--     SetAttribute("macrotext", ...)
-- Deshalb casten wir per "/cast <Zauber>" statt ueber type="spell".
local function SetCastSpell(self, spell)
    if spell then
        self:SetAttribute("pressAndHoldAction", 1)
        self:SetAttribute("type",        "macro")
        self:SetAttribute("typerelease", "macro")
        self:SetAttribute("macrotext",   "/cast " .. spell)
    else
        self:SetAttribute("type",        nil)
        self:SetAttribute("typerelease", nil)
        self:SetAttribute("macrotext",   nil)
    end
end

castButton:SetScript("PreClick", function(self, button, down)
    Debug(("PreClick  button=%s down=%s open=%s selection=%s")
        :format(tostring(button), tostring(down), tostring(open), tostring(selection)))

    if testMode then
        Debug("  Testmodus -> Attribut unveraendert")
        return
    end

    if InCombatLockdown() then
        Debug("  im Kampf -> Attribut bleibt auf dem Fallback")
        return
    end

    -- Der Druck-Klick darf nichts ausloesen: sonst wuerde beim Druecken der
    -- noch gespeicherte Fallback gecastet, bevor ueberhaupt gewaehlt wurde.
    if down then
        SetCastSpell(self, nil)
        -- Eine gehaltene Tastaturtaste kann den Druck wiederholen.
        if not open then OpenWheel() end
        Debug("  Druck-Klick -> Attribut geleert, Rad offen")
        return
    end

    local entry = selection and visible[selection]
    if open and entry and entry.usable then
        SetCastSpell(self, entry.spell)
        ns.SetFallback(entry.spell)
        Debug("  -> caste " .. entry.spell)
    else
        SetCastSpell(self, nil)                     -- Abbruch: nichts casten
        Debug(("  -> kein Cast (entry=%s spell=%s usable=%s)"):format(
            entry and entry.key or "nil",
            entry and tostring(entry.spell) or "nil",
            entry and tostring(entry.usable) or "nil"))
    end
end)

castButton:SetScript("PostClick", function(self, button, down)
    Debug(("PostClick button=%s down=%s"):format(tostring(button), tostring(down)))
    if testMode then return end
    if down then return end
    CloseWheel()
    if InCombatLockdown() then return end
    SetCastSpell(self, ns.CombatSpell())
end)

-- --------------------------------------------------------------------------
-- Binding und Start
-- --------------------------------------------------------------------------
local function ApplyBinding()
    if InCombatLockdown() then return false end
    ClearOverrideBindings(castButton)
    local key = ns.BindingKey()
    if key then
        SetOverrideBindingClick(castButton, true, key, "ForeverBuffWheelCastButton", "LeftButton")
    end
    return true
end

local function RestoreFallbackAttribute()
    if InCombatLockdown() or not ns.CombatSpell() then return end
    SetCastSpell(castButton, ns.CombatSpell())
end
ns.ApplyCombatSpell = RestoreFallbackAttribute

-- RegisterEvent wirft bei einem unbekannten Event-Namen einen FEHLER und
-- bricht damit den gesamten Rest der Datei ab -- also auch SetScript("OnEvent")
-- und die Slash-Registrierung ganz unten. Genau daran ist v1.0.0 gescheitert:
-- "LEARNED_SPELL_IN_TAB" gibt es in 2.5.6 nicht. Das Addon sah dadurch geladen
-- aus, tat aber gar nichts.
--
-- Deshalb einzeln registrieren, abgesichert ueber C_EventUtils.IsEventValid,
-- wo vorhanden -- so macht es auch WeakAuras' LibRangeCheck -- mit pcall als
-- Rueckfall. Ein unbekanntes Event kostet dann hoechstens seine eigene
-- Funktion, nie das ganze Addon.
local unknownEvents = {}

local function SafeRegister(frame, ...)
    for i = 1, select("#", ...) do
        local ev = select(i, ...)
        local valid = true
        if C_EventUtils and C_EventUtils.IsEventValid then
            valid = C_EventUtils.IsEventValid(ev) and true or false
        end
        if not (valid and pcall(frame.RegisterEvent, frame, ev)) then
            unknownEvents[#unknownEvents + 1] = ev
        end
    end
end

local events = CreateFrame("Frame")
-- SPELLS_CHANGED deckt auch das Erlernen neuer Zauber ab; ein zusaetzliches
-- LEARNED_SPELL_IN_TAB braucht es dafuer nicht.
SafeRegister(events, "PLAYER_LOGIN", "PLAYER_REGEN_ENABLED", "SPELL_UPDATE_COOLDOWN")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        ForeverBuffWheelDB = ForeverBuffWheelDB or {}
        local _, class = UnitClass("player")
        ns.SetClass(class)
        active = #ns.defaults > 0
        if not active then
            driver:SetScript("OnUpdate", nil)
            return
        end

        if ForeverBuffWheelDB.backdropStyle then
            ns.ui.backdropStyle = ForeverBuffWheelDB.backdropStyle
        end

        RestoreFallbackAttribute()
        local bound = ApplyBinding()

        if not bound then Say(L.MSG_BIND_FAILED) end
        if not ns.Wheel then
            Say("|cffff4040Wheel.lua wurde nicht geladen.|r")
        end
        if #unknownEvents > 0 then
            Say("|cffffd000Unbekannte Events uebersprungen:|r " .. table.concat(unknownEvents, ", "))
        end

    elseif event == "PLAYER_REGEN_ENABLED" then
        if active then
            RestoreFallbackAttribute()
            ApplyBinding()
        end

    elseif event == "SPELL_UPDATE_COOLDOWN" then
        if open then ns.Wheel:RefreshCooldowns() end
    end
end)

-- --------------------------------------------------------------------------
-- Slash-Befehle
-- --------------------------------------------------------------------------
-- "/sw" NICHT verwenden: das ist Blizzards Stoppuhr (SLASH_STOPWATCH2) und
-- verdeckt jede Addon-Registrierung auf demselben Kuerzel.
SLASH_FOREVERBUFFWHEEL1 = "/buffwheel"
SLASH_FOREVERBUFFWHEEL2 = "/bwheel"
SlashCmdList["FOREVERBUFFWHEEL"] = function(msg)
    msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")

    if not active then
        Say(L.MSG_NO_BUFFS)
        return
    end

    if msg == "" then
        ns.Window.Toggle()
        return
    end

    if msg == "show" then
        -- Vorschau zum Ausrichten, ohne die Maustaste zu halten.
        OpenWheel()
        previewMode = true
        C_Timer.After(4, CloseWheel)
        Say(L.MSG_PREVIEW)
        return
    end

    if msg == "clicktest" then
        testMode = not testMode
        if testMode then
            local spell
            for _, e in ipairs(ns.defaults) do
                local id = Api.HighestKnown(ns.FormsOf(e))
                spell = id and Api.Name(id)
                if spell then break end
            end
            SetCastSpell(castButton, spell)
            Say("Testmodus AN -- Rad ist abgeschaltet, Attribut fest auf: " .. tostring(spell))
            Say("Mittlere Maustaste druecken, kurz halten, loslassen.")
            Say("Wichtig: Wurde gecastet? Und wenn ja, BEIM DRUECKEN oder BEIM LOSLASSEN?")
        else
            Say("Testmodus aus.")
            RestoreFallbackAttribute()
        end
        return
    end

    local style = msg:match("^backdrop%s+(%a+)$")
    if style then
        if style ~= "mask" and style ~= "texture" and style ~= "none" then
            Say("moeglich: mask, texture, none")
            return
        end
        ForeverBuffWheelDB.backdropStyle = style
        if ns.Wheel and ns.Wheel.SetBackdropStyle then ns.Wheel:SetBackdropStyle(style) end
        Say("Hintergrund: " .. style)
        return
    end

    if msg == "debug" then
        ForeverBuffWheelDB.debug = not ForeverBuffWheelDB.debug
        Say(ForeverBuffWheelDB.debug and L.MSG_DEBUG_ON or L.MSG_DEBUG_OFF)
        return
    end

    if msg == "fassung" then
        for _, zeile in ipairs(ns.Fassung()) do Say(zeile) end
        return
    end

    if msg == "status" then
        BuildVisible()
        Say(L.STATUS_KEY:format(ns.BindingKey() or L.KEY_NONE))
        local race, class, sex = select(2, UnitRace("player")), select(2, UnitClass("player")), UnitSex("player")
        local path = ns.PortraitPath(race, class, sex)
        Say(path and L.STATUS_PORTRAIT:format(path:match("[^\\]+$"))
            or L.STATUS_NO_PORTRAIT:format(tostring(race), tostring(class)))
        Say(L.STATUS_COUNT:format(#visible, tostring(ns.CombatSpell() or "-")))
        for _, e in ipairs(visible) do
            Say(("  %s  (%s)  %s"):format(e.label, ns.SlotLabel(e.ring .. e.angle),
                e.usable and L.STATUS_READY or L.STATUS_BLOCKED))
        end
        return
    end

    Say(L.SLASH_HELP)
end

-- [Options] Zugriff fuer das Optionsfenster; die Anwenden-Funktionen sind
-- lokal, das Optionsfenster liegt aber in einer eigenen Datei desselben Addons.
-- Welche Spiel-APIs braucht das Rad, und gibt es sie in der laufenden Fassung?
-- Fuer den ersten Start auf einer fremden Fassung (WoW Forever, 1.60.x).
--
-- Die Eintraege werden ueber Zauber-IDs gefunden; was der Client nicht kennt
-- oder was nicht gelernt ist, erscheint nicht.
function ns.Fassung()
    local zeilen = {}
    local iface = select(4, GetBuildInfo())
    zeilen[#zeilen + 1] = ("Spielfassung %s, Interface %s"):format(
        tostring((GetBuildInfo())), tostring(iface))

    -- Zauberbuch und Zauber gibt es je nach Fassung global oder in
    -- Namensraeumen -- beides gilt als vorhanden.
    local paare = {
        { "Gelernt",     "C_SpellBook.IsSpellKnown",              "IsPlayerSpell" },
        { "Zaubername",  "C_Spell.GetSpellName",                  "GetSpellInfo" },
        { "Symbol",      "C_Spell.GetSpellTexture",               "GetSpellTexture" },
        { "Abklingzeit", "C_Spell.GetSpellCooldownDuration",      "GetSpellCooldown" },
        { "Reagenzien",  "C_Item.GetItemCount",                   "GetItemCount" },
        { "Verwendbar",  "C_Spell.IsSpellUsable",                 "IsUsableSpell" },
    }
    local function hat(pfad)
        local ziel = _G
        for teil in pfad:gmatch("[^.]+") do
            if type(ziel) ~= "table" then return false end
            ziel = ziel[teil]
        end
        return type(ziel) == "function"
    end
    local noetig = {
        "UnitClass",
        "GetCursorPosition", "GetTime",
    }
    local fehlt = 0
    for _, e in ipairs(paare) do
        local n, a = hat(e[2]), hat(e[3])
        if not (n or a) then fehlt = fehlt + 1 end
        zeilen[#zeilen + 1] = ("  %-14s %s"):format(e[1],
            n and "Namensraum" or (a and "global (aeltere Fassung)" or "|cffff5555FEHLT|r"))
    end

    for _, name in ipairs(noetig) do
        local da = type(_G[name]) == "function"
        if not da then fehlt = fehlt + 1 end
        zeilen[#zeilen + 1] = ("  %-22s %s"):format(name, da and "da" or "|cffff5555FEHLT|r")
    end

    -- Welche Eintraege das Rad in dieser Fassung anbieten kann; abgesichert,
    -- damit die Diagnose nicht an der fehlenden Funktion stirbt, die sie melden soll.
    local ok = fehlt == 0 and pcall(function()
        local da, weg, fremd = {}, {}, {}
        for _, e in ipairs(ns.defaults) do
            local forms = ns.FormsOf(e)
            local ziel = Api.HighestKnown(forms) and da or (ns.EntryName(forms) and weg or fremd)
            ziel[#ziel + 1] = e.key
        end
        zeilen[#zeilen + 1] = "gelernt:       " .. (#da > 0 and table.concat(da, ", ") or "(keiner)")
        zeilen[#zeilen + 1] = "nicht gelernt: " .. (#weg > 0 and table.concat(weg, ", ") or "(keiner)")
        zeilen[#zeilen + 1] = "Client kennt nicht: " .. (#fremd > 0 and table.concat(fremd, ", ") or "(keiner)")
    end)
    if not ok then zeilen[#zeilen + 1] = "Zauber nicht lesbar -- Liste der Buffs entfaellt." end

    zeilen[#zeilen + 1] = (fehlt == 0)
        and "Alles Noetige vorhanden."
        or ("%d Funktion(en) fehlen -- das Rad bleibt leer."):format(fehlt)

    -- Woher die Einstellungen dieser Sitzung stammen. In der Forever-Beta
    -- kommen sie aus dem CVar-Speicher, weil der Client keine
    -- SavedVariables wiederherstellt. Steht hier eines Tages "aus den
    -- SavedVariables", hat Blizzard es behoben und der Umweg kann weg.
    if ns.HerkunftZeile then
        zeilen[#zeilen + 1] = ns.HerkunftZeile()
    end

    return zeilen
end

-- Beim Sammel-Addon anmelden (siehe Fassung.lua).
_G.FassungRegistry = _G.FassungRegistry or {}
_G.FassungRegistry["ForeverBuffWheel"] = function() return ns.Fassung() end

ns.ApplyBinding = ApplyBinding
