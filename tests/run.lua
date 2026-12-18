local M = dofile("wowmock.lua")

local ns = {}
for _, f in ipairs({ "Locales/enUS.lua", "Core.lua", "Config.lua", "Wheel.lua", "Input.lua" }) do
    local chunk, err = loadfile(ADDONDIR .. "/" .. f)
    if not chunk then error("Laden fehlgeschlagen: " .. f .. ": " .. tostring(err)) end
    chunk("ForeverBuffWheel", ns)
end

local events, driver
for _, f in ipairs(M.frames) do
    if f._events and f._events["SPELL_UPDATE_COOLDOWN"] then events = f end
    if f:GetScript("OnUpdate") then driver = f end
end
local button = M.byName["ForeverBuffWheelCastButton"]
assert(events and driver and button, "Frames fehlen")
events:GetScript("OnEvent")(events, "PLAYER_LOGIN")

local pass, fail = 0, 0
local function check(label, got, want)
    if got == want then pass = pass + 1 else
        fail = fail + 1
        print(("  FAIL %-36s -> %s (erwartet: %s)"):format(label, tostring(got), tostring(want)))
    end
end

-- Cooldown-Rahmen mitschreiben (das Rad baut sie beim ersten Oeffnen).
local cds, textOnCooldown = {}, false
local echtesCreateFrame = CreateFrame
CreateFrame = function(kind, ...)
    local f = echtesCreateFrame(kind, ...)
    if kind == "Cooldown" then
        cds[#cds + 1] = f
        function f:SetCooldown(s, d) self.cd = s .. "/" .. d end
        function f:SetCooldownFromDurationObject(o) self.cd = o end
        function f:Clear() self.cd = nil end
        -- Ein Cooldown-Rahmen blendet sich ohne Abklingzeit aus: kein Text darauf.
        function f:CreateFontString() textOnCooldown = true; return M.newWidget() end
    end
    return f
end

local CX, CY = 500, 500
-- Druecken am Mittelpunkt, Zeiger um (dx, dy) ziehen, loslassen; gibt den gecasteten Zauber.
local function flick(dx, dy)
    M.state.cursor = { CX, CY }
    button:GetScript("PreClick")(button, "LeftButton", true)
    button:GetScript("PostClick")(button, "LeftButton", true)
    M.state.cursor = { CX + dx, CY + dy }
    driver:GetScript("OnUpdate")(driver, 0.016)
    button:GetScript("PreClick")(button, "LeftButton", false)
    local mt = M.attributes.macrotext
    button:GetScript("PostClick")(button, "LeftButton", false)
    return mt and mt:match("^/cast (.+)$")
end

check("Standardtaste", M.bindings.BUTTON3, "ForeverBuffWheelCastButton")

-- Oben Gruppe, unten Einzelziel
check("oben links",  flick(-70, 70),  "Prayer of Fortitude")
check("unten links", flick(-70, -70), "Power Word: Fortitude")
check("unten",       flick(0, -100),  "Divine Spirit")
check("unten rechts", flick(70, -70), "Shadow Protection")
-- Prayer of Spirit nicht gelernt: oben faellt auf den Nachbarn
check("oben ohne Prayer of Spirit", flick(-5, 100) ~= "Prayer of Spirit", true)
check("rechts = Inner Fire", flick(100, 0), "Inner Fire")
check("Mitte = Abbruch", flick(5, 5), nil)

-- Druecken castet nie, auch nicht den Fallback
M.state.cursor = { CX, CY }
button:GetScript("PreClick")(button, "LeftButton", true)
check("Druck leert macrotext", M.attributes.macrotext, nil)
button:GetScript("PreClick")(button, "LeftButton", false)
button:GetScript("PostClick")(button, "LeftButton", false)
check("Fallback = letzter Buff", M.attributes.macrotext, "/cast Inner Fire")

-- Fester Kampfzauber: das Rad castet weiter, was gewaehlt wird, die Taste
-- steht danach aber auf dem festen Zauber.
ns.SetCombatKey("fort")
ns.ApplyCombatSpell()
check("fest: sofort im Attribut", M.attributes.macrotext, "/cast Power Word: Fortitude")
check("fest: Rad castet die Wahl", flick(100, 0), "Inner Fire")
check("fest: danach wieder der feste", M.attributes.macrotext, "/cast Power Word: Fortitude")
check("fest: letzter Buff gemerkt", ns.Fallback(), "Inner Fire")
ns.SetCombatKey("prayerSpirit")   -- nicht gelernt: der zuletzt gewaehlte
check("fest, nicht gelernt: letzter", ns.CombatSpell(), "Inner Fire")
ns.SetCombatKey(nil)
ns.ApplyCombatSpell()
check("zuletzt gewaehlt: wieder Inner Fire", M.attributes.macrotext, "/cast Inner Fire")

-- Abschalten
ns.SetBuffEnabled("fort", false)
check("abgeschaltet nicht waehlbar", flick(-70, -70) ~= "Power Word: Fortitude", true)
ns.SetBuffEnabled("fort", true)

-- Platz tauschen
ns.SetBuffSlot("fort", "i0")
check("neuer Platz rechts", flick(100, 0), "Power Word: Fortitude")
check("getauscht: Inner Fire", ns.BuffSlot("innerFire"), "i225")
ns.SetBuffSlot("fort", "i270")
check("getauscht: Divine Spirit", ns.BuffSlot("spirit"), "i0")
check("getauscht: Fortitude unten", flick(0, -100), "Power Word: Fortitude")

-- Taste aendern / entfernen
ForeverBuffWheelDB.key = "SHIFT-F"
ns.ApplyBinding()
check("neue Taste", M.bindings["SHIFT-F"], "ForeverBuffWheelCastButton")
check("alte Taste frei", M.bindings.BUTTON3, nil)
ForeverBuffWheelDB.key = false
ns.ApplyBinding()
check("keine Taste", next(M.bindings), nil)

-- Forever: geheime Werte aus IsUsableSpell werfen bei jedem Vergleich
local SECRET = setmetatable({}, { __lt = function() error("secret") end, __le = function() error("secret") end })
issecretvalue = function(v) return v == SECRET end
local echt = IsUsableSpell
IsUsableSpell = function() return SECRET, SECRET end
GetSpellCooldown = function() return SECRET, SECRET end
ForeverBuffWheelDB.key = "BUTTON3"
check("Secret: castet trotzdem", flick(-70, -70), "Inner Fire")
IsUsableSpell, issecretvalue = echt, nil

-- GCD im Rad: alter Client ueber GetSpellCooldown, Forever ueber das Duration-Objekt
GetSpellCooldown = function() return 1000, 1.5 end
M.state.cursor = { CX, CY }
button:GetScript("PreClick")(button, "LeftButton", true)
check("GCD alt: Rahmen gefuellt", cds[1] and cds[1].cd, "1000/1.5")
local DAUER = {}
C_Spell = { GetSpellCooldownDuration = function() return DAUER end }
events:GetScript("OnEvent")(events, "SPELL_UPDATE_COOLDOWN")
check("GCD Forever: Duration-Objekt", cds[1].cd, DAUER)
C_Spell = nil
GetSpellCooldown = function() return 0, 0 end
events:GetScript("OnEvent")(events, "SPELL_UPDATE_COOLDOWN")
check("kein GCD: Rahmen leer", cds[1].cd, nil)
button:GetScript("PreClick")(button, "LeftButton", false)
button:GetScript("PostClick")(button, "LeftButton", false)

-- Reagenzien je Rang: Prayer of Fortitude R1 Holy Candle, R2 Sacred Candle
M.state.items[17028], M.state.items[17029] = 7, 42
M.state.ids["Prayer of Fortitude"] = 21562
local Api = ns.Api
local function zaehle(key)
    for _, d in ipairs(ns.defaults) do
        if d.key == key then return Api.ReagentCount(Api.HighestKnown(ns.FormsOf(d)), d.reagent) end
    end
end
check("PoF Rang 1: Holy Candle", zaehle("prayerFort"), 7)
M.state.ids["Prayer of Fortitude"] = 21564
check("PoF Rang 2: Sacred Candle", zaehle("prayerFort"), 42)
check("Einzelbuff ohne Reagenz", zaehle("fort"), nil)
M.state.items[17029] = nil
check("keine Kerzen: 0", zaehle("prayerFort"), 0)

-- Forever: Reagent Economy gilt fuer die rote Null der Gruppenbuffs.
local gelernt = 1225503
C_SpellBook = { IsSpellKnown = function(id) return id == gelernt or IsPlayerSpell(id) end }
check("Talent: keine rote Null", zaehle("prayerFort"), nil)
M.state.items[17029] = 5
check("Talent: Vorrat sichtbar", zaehle("prayerFort"), 5)
M.state.items = {}
gelernt = 1262636   -- nur der mitgelernte Zauber ist bekannt
check("Talent: Teilzauber", zaehle("prayerFort"), nil)
for _, klasse in ipairs({ "PRIEST", "MAGE", "DRUID", "PALADIN" }) do
    for _, d in ipairs(ns.classBuffs[klasse]) do
        if d.reagent then
            local n = Api.ReagentCount(d.ids[1], d.reagent)
            local reise = d.key:match("^portal") or d.key:match("^teleport")
            check("Talent: " .. d.key, n, reise and 0 or nil)
        end
    end
end
gelernt = nil
check("Talent verlernt: wieder 0", zaehle("prayerFort"), 0)
C_SpellBook = nil

-- Hoechster Rang, Name aus dem Client, unbekannte ID faellt weg
check("hoechster Rang", Api.HighestKnown({ { 1243, 1244, 10938 } }), 10938)
check("Name aus dem Client", Api.Name(10938), "Power Word: Fortitude")
check("unbekannte ID: kein Name", Api.Name(999999), nil)
check("unbekannte Form: Eintrag fehlt", ns.EntryName({ { 999999 } }), nil)

check("kein Text am Cooldown-Rahmen", textOnCooldown, false)

-- Alter Fallback aus 0.5.x gehoert dem Priester
ForeverBuffWheelDB.fallbacks, ForeverBuffWheelDB.fallback = nil, "Inner Fire"
check("alter Fallback uebernommen", ns.Fallback(), "Inner Fire")
check("alter Fallback geraeumt", ForeverBuffWheelDB.fallback, nil)

-- Im Kampf oeffnet nichts und das Attribut bleibt
M.state.inCombat = true
local vorher = M.attributes.macrotext
button:GetScript("PreClick")(button, "LeftButton", true)
check("Kampf: Attribut bleibt", M.attributes.macrotext, vorher)
check("Kampf: Rad zu", ns.Wheel:IsShown() and true or false, false)
M.state.inCombat = false

-- Wahlweise Buffs (Wards): anfangs aus, eingeschaltet im Rad.
local function inWheel(key)
    for _, e in ipairs(ns.Entries()) do if e.key == key then return true end end
    return false
end
ns.SetClass("MAGE")
check("Fire Ward anfangs aus", ns.BuffEnabled("fireWard"), false)
check("Fire Ward nicht im Rad", inWheel("fireWard"), false)
check("Arcane Intellect weiter an", ns.BuffEnabled("arcaneIntellect"), true)
ns.SetBuffEnabled("fireWard", true)
check("Fire Ward eingeschaltet im Rad", inWheel("fireWard"), true)
ns.SetClass("PRIEST")

print(("%d ok, %d fehlgeschlagen"):format(pass, fail))
os.exit(fail == 0 and 0 or 1)
