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
Deshalb gilt die Invariante, dass bei geschlossenem Rad IMMER der zuletzt
gewaehlte Buff im Attribut steht; im Kampf castet die Taste ihn direkt.
-----------------------------------------------------------------------------]]

local ADDON, ns = ...
local ui = ns.ui

local sqrt, deg, atan2, abs = math.sqrt, math.deg, math.atan2, math.abs
local BOOK = BOOKTYPE_SPELL or "spell"

local active      = false   -- die Klasse hat Buffs (Schurken nicht)
local open        = false
local previewMode = false
local visible     = {}
local selection
local centerX, centerY
local testMode    = false   -- /buffwheel clicktest
local knownSpells  = {}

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
-- Datenerhebung
-- --------------------------------------------------------------------------
--[[---------------------------------------------------------------------------
Zwischenschicht fuer Zauberbuch und Zauber.

TBC (2.5.6) bietet globale Funktionen, WoW Forever (1.60.x) dieselben Daten
unter C_SpellBook und C_Spell. Alles unten ist mit /fassung probe am laufenden
Client abgelesen:

    GetNumSpellTabs      -> C_SpellBook.GetNumSpellBookSkillLines
    GetSpellTabInfo      -> C_SpellBook.GetSpellBookSkillLineInfo
                            (Tabelle: itemIndexOffset, numSpellBookItems, name)
    GetSpellBookItemName -> C_SpellBook.GetSpellBookItemName(index, bank)
                            bank = Enum.SpellBookSpellBank.Player = 0
    GetSpellTexture      -> C_Spell.GetSpellTexture
    IsUsableSpell        -> C_Spell.IsSpellUsable

Die neuen C_Spell-Funktionen bekommen die ZAUBER-ID, nicht den Namen: Beim
Durchlauf des Zauberbuchs liefert GetSpellBookItemInfo sie gleich mit, also
wird sie gemerkt. So haengt nichts daran, ob die neuen Funktionen auch Namen
annehmen -- das waere eine Annahme gewesen.
-----------------------------------------------------------------------------]]
local Api = {}
local spellIDs = {}        -- Name -> Zauber-ID, beim Durchlauf gefuellt

local function hatBuch()
    return C_SpellBook
       and type(C_SpellBook.GetNumSpellBookSkillLines) == "function"
       and type(C_SpellBook.GetSpellBookItemName) == "function"
end

local function bank()
    return (Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player) or 0
end

function Api.SpellbookAvailable()
    if hatBuch() then return true end
    return type(GetNumSpellTabs) == "function"
       and type(GetSpellTabInfo) == "function"
       and type(GetSpellBookItemName) == "function"
end

-- Hoechste Zauber-ID je Name = hoechster gelernter Rang (falls das Buch
-- mehrere Raenge zeigt).
local function merkeID(name, id)
    if type(id) == "number" and (not spellIDs[name] or id > spellIDs[name]) then
        spellIDs[name] = id
    end
end

-- Ruft merke(name) fuer jeden Eintrag im Zauberbuch auf.
function Api.ScanSpellbook(merke)
    wipe(spellIDs)

    if hatBuch() then
        local b = bank()
        for i = 1, (C_SpellBook.GetNumSpellBookSkillLines() or 0) do
            local linie = C_SpellBook.GetSpellBookSkillLineInfo(i)
            if linie and linie.itemIndexOffset and linie.numSpellBookItems then
                for j = linie.itemIndexOffset + 1,
                        linie.itemIndexOffset + linie.numSpellBookItems do
                    local name = C_SpellBook.GetSpellBookItemName(j, b)
                    if name then
                        merke(name)
                        -- Zauber-ID gleich mitnehmen, wenn verfuegbar.
                        if type(C_SpellBook.GetSpellBookItemInfo) == "function" then
                            local info = C_SpellBook.GetSpellBookItemInfo(j, b)
                            if info then merkeID(name, info.spellID) end
                        end
                    end
                end
            end
        end
        return
    end

    if type(GetNumSpellTabs) ~= "function" then return end
    local BUCH = BOOKTYPE_SPELL or "spell"
    for tab = 1, (GetNumSpellTabs() or 0) do
        local _, _, offset, numSpells = GetSpellTabInfo(tab)
        if offset and numSpells then
            for i = offset + 1, offset + numSpells do
                local name = GetSpellBookItemName(i, BUCH)
                if name then
                    merke(name)
                    if type(GetSpellBookItemInfo) == "function" then
                        merkeID(name, select(2, GetSpellBookItemInfo(i, BUCH)))
                    end
                end
            end
        end
    end
end

-- Die neuen Funktionen bevorzugt mit der ID ansprechen.
local function kennung(spell)
    return spellIDs[spell] or spell
end

-- Anzahl der Reagenzien fuer den hoechsten gelernten Rang; nil ohne Reagenz.
function Api.ReagentCount(spell, reagent)
    if not reagent then return nil end
    local item = reagent[spellIDs[spell]] or reagent.default
    local f = (C_Item and C_Item.GetItemCount) or GetItemCount
    if type(f) ~= "function" then return nil end
    local ok, n = pcall(f, item)
    return ok and n or 0
end

-- Zeigt die Abklingzeit des Zaubers (meist die globale) im Cooldown-Rahmen.
-- Forever gibt Start und Dauer als Secret; nur das Duration-Objekt darf an den
-- Rahmen, rechnen darf das Addon damit nicht.
function Api.ShowCooldown(cd, spell)
    if C_Spell and type(C_Spell.GetSpellCooldownDuration) == "function"
       and cd.SetCooldownFromDurationObject then
        local dur = C_Spell.GetSpellCooldownDuration(kennung(spell))
        if dur then cd:SetCooldownFromDurationObject(dur) else cd:Clear() end
        return
    end
    if type(GetSpellCooldown) == "function" then
        local start, duration = GetSpellCooldown(spell)
        if issecretvalue and (issecretvalue(start) or issecretvalue(duration)) then
            cd:Clear()      -- rechnen verboten, ein Duration-Objekt gibt es hier nicht
        elseif start and duration and duration > 0 then cd:SetCooldown(start, duration) else cd:Clear() end
    end
end

function Api.Texture(spell)
    if C_Spell and type(C_Spell.GetSpellTexture) == "function" then
        return C_Spell.GetSpellTexture(kennung(spell))
    end
    if type(GetSpellTexture) == "function" then return GetSpellTexture(spell) end
end

-- Einheitlich: usable, noMana.
function Api.IsUsable(spell)
    if C_Spell and type(C_Spell.IsSpellUsable) == "function" then
        return C_Spell.IsSpellUsable(kennung(spell))
    end
    if type(IsUsableSpell) == "function" then return IsUsableSpell(spell) end
    return true, false
end

ns.Api = Api      -- fuer die Tests

local function RefreshKnownSpells()
    wipe(knownSpells)
    -- Die Zwischenschicht kennt beide Fassungen und meldet sich still ab,
    -- wenn es gar kein lesbares Zauberbuch gibt.
    if not Api.SpellbookAvailable() then return end
    Api.ScanSpellbook(function(name) knownSpells[name] = true end)
end

-- Forever liefert manche Werte als "Secret": schon ein Vergleich wirft.
-- Was geheim ist, gilt hier als castbar; der Client lehnt notfalls selbst ab.
local function Plain(v)
    if issecretvalue and issecretvalue(v) then return nil end
    return v
end

-- Castbar oder nicht haengt nicht an der Abklingzeit: Forever gibt sie als
-- Secret zurueck, und ein Vergleich warf im Spiel. Angezeigt wird sie trotzdem
-- (Api.ShowCooldown).
local function Castable(spell)
    local usable, noMana = Api.IsUsable(spell)
    usable, noMana = Plain(usable), Plain(noMana)
    if usable == nil then return true end
    return (usable and not noMana) and true or false
end

-- Der erste gelernte Zauber eines Eintrags (Ice Armor vor Frost Armor).
local function FirstKnown(spells)
    for _, spell in ipairs(spells) do
        if knownSpells[spell] then return spell end
    end
end

local function BuildVisible()
    wipe(visible)
    for _, e in ipairs(ns.Entries()) do
        local spell = FirstKnown(e.spells)
        if spell then
            visible[#visible + 1] = {
                key     = e.key,
                ring    = e.ring,
                angle   = e.angle,
                spell   = spell,
                label   = spell,
                texture = Api.Texture(spell),
                showCooldown = function(cd) Api.ShowCooldown(cd, spell) end,
                count   = Api.ReagentCount(spell, e.reagent),
                usable  = Castable(spell),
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
    RefreshKnownSpells()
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
    SetCastSpell(self, ns.Fallback())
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
    if InCombatLockdown() or not ns.Fallback() then return end
    SetCastSpell(castButton, ns.Fallback())
end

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
SafeRegister(events, "PLAYER_LOGIN", "PLAYER_REGEN_ENABLED", "SPELLS_CHANGED", "SPELL_UPDATE_COOLDOWN")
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

        RefreshKnownSpells()
        RestoreFallbackAttribute()
        local bound = ApplyBinding()

        if not bound then Say("Tastenbelegung fehlgeschlagen.") end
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

    else -- SPELLS_CHANGED
        if active then RefreshKnownSpells() end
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
        Say("fuer diese Klasse gibt es keine Buffs.")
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
        Say("Vorschau fuer 4 Sekunden.")
        return
    end

    if msg == "clicktest" then
        testMode = not testMode
        if testMode then
            RefreshKnownSpells()
            local spell
            for _, e in ipairs(ns.defaults) do
                spell = FirstKnown(ns.SpellsOf(e))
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
        Say("Diagnose: " .. (ForeverBuffWheelDB.debug and "an" or "aus"))
        return
    end

    if msg == "fassung" then
        for _, zeile in ipairs(ns.Fassung()) do Say(zeile) end
        return
    end

    if msg == "status" then
        RefreshKnownSpells()
        BuildVisible()
        -- Entscheidet, ob Secure-Aktionen beim Druecken oder beim Loslassen
        -- ausgefuehrt werden. Bartender4 bietet dieselbe Einstellung an.
        local keyDown = GetCVar and GetCVar("ActionButtonUseKeyDown")
        Say(("ActionButtonUseKeyDown = %s  -> Aktion beim %s")
            :format(tostring(keyDown),
                    (keyDown == "1") and "DRUECKEN" or "LOSLASSEN"))
        Say(("%d Eintraege sichtbar, Fallback: %s")
            :format(#visible, tostring(ns.Fallback())))
        for _, e in ipairs(visible) do
            Say(("  %-11s %3d Grad  %s"):format(
                e.key, e.angle, e.usable and "castbar" or "gesperrt"))
        end
        return
    end

    Say("/buffwheel (Optionen) | show | status | debug | clicktest | fassung")
end

-- [Options] Zugriff fuer das Optionsfenster; die Anwenden-Funktionen sind
-- lokal, das Optionsfenster liegt aber in einer eigenen Datei desselben Addons.
-- Welche Spiel-APIs braucht das Rad, und gibt es sie in der laufenden Fassung?
-- Fuer den ersten Start auf einer fremden Fassung (WoW Forever, 1.60.x).
--
-- Fuer das Rad selbst ist wenig zu befuerchten: Die Eintraege werden ueber den
-- ZAUBERNAMEN im Zauberbuch gesucht, nicht ueber Zauber-IDs. Was nicht gelernt
-- ist, erscheint nicht.
function ns.Fassung()
    local zeilen = {}
    local iface = select(4, GetBuildInfo())
    zeilen[#zeilen + 1] = ("Spielfassung %s, Interface %s"):format(
        tostring((GetBuildInfo())), tostring(iface))

    -- Zauberbuch und Zauber gibt es je nach Fassung global oder in
    -- Namensraeumen -- beides gilt als vorhanden.
    local paare = {
        { "Zauberbuch",  "C_SpellBook.GetNumSpellBookSkillLines", "GetNumSpellTabs" },
        { "Zaubername",  "C_SpellBook.GetSpellBookItemName",      "GetSpellBookItemName" },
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
        "GetCursorPosition", "IsMouseButtonDown", "GetTime",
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

    zeilen[#zeilen + 1] = ("  %-22s %s"):format("BOOKTYPE_SPELL",
        BOOKTYPE_SPELL and tostring(BOOKTYPE_SPELL) or 'fehlt -- Rueckfall "spell"')

    -- Welche Eintraege das Rad in dieser Fassung anbieten kann.
    --
    -- Abgesichert: RefreshKnownSpells liest das Zauberbuch, und genau die dafuer
    -- noetigen Funktionen koennen ja fehlen -- dann wuerde ausgerechnet die
    -- Diagnose abstuerzen, die den Ausfall melden soll. Der Gesamtlauf hat
    -- diesen Fall gefunden, weil der Test eine Funktion entfernt hat.
    if fehlt == 0 and pcall(RefreshKnownSpells) then
        local da, weg = {}, {}
        for _, e in ipairs(ns.defaults) do
            local ziel = FirstKnown(ns.SpellsOf(e)) and da or weg
            ziel[#ziel + 1] = e.key
        end
        zeilen[#zeilen + 1] = "gelernt:       " .. (#da > 0 and table.concat(da, ", ") or "(keiner)")
        zeilen[#zeilen + 1] = "nicht gelernt: " .. (#weg > 0 and table.concat(weg, ", ") or "(keiner)")
    else
        zeilen[#zeilen + 1] = "Zauberbuch nicht lesbar -- Liste der Buffs entfaellt."
    end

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

ns.api = { RefreshKnownSpells = function() return RefreshKnownSpells() end }
ns.ApplyBinding = ApplyBinding
