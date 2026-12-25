---------------------------------------------------------------
-- NexLoot v0.56.17 - Loot Council
--
-- Regeln (0.50: Loot Council statt Nex-Coins):
--  * Spieler melden Bedarf: BiS > Upgrade > Offspec > Transmog > Passen, dazu eine Notiz. Die Reihenfolge sortiert
--    nur die Liste - gewuerfelt wird nicht mehr.
--  * Der Loot Council (Recht "Loot Council") sieht Antworten, getragene Items, Prio-Listen, Loot der letzten 4 Wochen
--    und Anwesenheit und stimmt ab (eine Stimme pro Item, Council.lua). Der Host (Pluendermeister) teilt zu: die
--    Mehrheit mit einem Klick, bei Gleichstand oder ohne Stimmen entscheidet er. Spieler sehen nur das Ergebnis.
--  * Nex-Coins gibt es nicht mehr. Die Staende bleiben gespeichert (NexLootDB.coins, Datenbank der Webapp), werden
--    aber weder angezeigt noch veraendert. Letzte Version mit Coins: 0.41.2.
--  * Historie (an alle synchronisiert): wer welches Item bekommen hat - Antwort als Schluessel, Council-Ergebnis als Grund.
--  * Host kann Antworten nachtraeglich aendern und ein Item neu oeffnen.
--  * Historie/Verwaltung aendern duerfen nur Gildenmeister + Offiziere
--    (und die Spieler aus ALWAYS_ALLOWED, egal welcher Rang).
--  * Ablauf: Bedarf melden (jeder sieht nur die Items) -> wenn alle geantwortet haben, oeffnet sich die Seite
--    "Loot Council" -> der Council stimmt ab -> der Host teilt zu. Wollte niemand das Item, ist es gleich erledigt.
--  * Munition fuer Jaeger: Knopf Boss/Trash, beim Bereitschaftscheck, optional automatisch (0.62.2, Ammo.lua).
--  * Farbschema „Obsidian“ mit leuchtendem Fensterrand und Akzentlinie (0.62.0, Widgets.lua), Glanz auf BiS (0.62.1, LootWindow.lua).
--  * Council-Fenster: wer beim Kill nicht dabei war, steht ganz oben (0.61.4, LootWindow.lua; 0.61.3: unten).
--  * Raid-Setup: Shift-Klick auf „Alle einladen“ laedt auch die Ersatzbank ein (0.61.3, RaidSetup.lua).
--  * Aufgeraeumt (0.61.2, Widgets.lua u. a.): Knopf-Tooltips nur mit Titel, weniger Hinweistexte, Coins raus.
--  * Wer spaeter in den Raid kommt, zeichnet sicher auf (0.61.1, Consumables.lua): Frage "an?" sofort, Antwort vor der Gildenliste
--    gemerkt, nach jedem Bosskampf sagt ein Offizier noch einmal "an".
--  * Kampf-Meldungen nachfordern (0.61.0, Consumables.lua): fehlt nach einem Bosskampf die Meldung eines Spielers, fragen die
--    Offiziere nach (CN) - jeder schickt seinen gespeicherten Kampf noch einmal. Instanz je Bosskampf.
--  * Raid-Setup (0.61.0, RaidSetup.lua): zweite Rolle je Boss, "Immer drin", Entzauberer aus dem Setup (LootRules.lua).
--  * Pflichtliste geaendert (0.60.4, Consumables.lua): gespeicherte Bosskaempfe werden beim Login neu ausgewertet - nur entlastend.
--  * Nebenhand (0.60.3, Consumables.lua): ohne Waffe in der Nebenhand (Zweihaender, Schild) zaehlt sie als drin.
--  * Notiz zur Antwort (0.60.2, VoteWindow.lua): bis 60 Zeichen (NL.VOTE_NOTE_MAX); die automatische Notiz beim automatischen
--    Passen bleibt beim Passen (nicht im Notizfeld, geht nicht mit einer anderen Antwort mit).
--  * Kampf-Meldungen (0.60.1, Consumables.lua): gehen mit mittlerer Prioritaet raus (nicht hinter der Abstimmung), „seit dem
--    Pull“ wird erst beim Senden gerechnet; Nachrichten, die WoW im Bosskampf sperrt, wartet NexLoot ab (NexLoot.lua, Pump).
--  * Nur wer beim Kill dabei war (0.60, Host.lua): Items, die beim Aufheben gebunden werden, sehen nur die Spieler, die beim
--    Kill im Raid und in der Instanz waren (nur denen kann man sie handeln).
--  * Prio-Listen (0.50, Prio.lua): jeder setzt bis zu 20 Items (bis 0.59: 10), die er sich wuenscht - alle sehen alle Listen.
--  * Forever-Namen: Spieler werden ueberall mit vollem Namen "Vorname Nachname"
--    erkannt (der Vorname allein ist in Forever nicht eindeutig).
--  * /nex test: Proberunde mit Testspielern, nur lokal (nichts wird gesendet/gespeichert).
--  * Auto-Uebergabe: handelt der Gewinner den Pluendermeister an, legt NexLoot
--    die gewonnenen Items automatisch ins Handelsfenster.
--  * Abstimmung mit Zeitlimit (VOTE_TIMEOUT): danach passt, wer nicht abgestimmt hat.
--  * Disconnect/Reload: beim Wiedereinloggen holt sich NexLoot den Stand vom Host.
--  * Korrektur nach der Zuteilung: Host aendert eine Antwort, das Item ist wieder offen.
--  * Ein Hauptfenster (0.28): links die Navigation (Loot Council, Uebergaben, Sessions, Datenbank, Optionen, Version),
--    rechts die Seite. Eigene Fenster bleiben nur Abstimmung und Dialoge.
--  * Raid-Setup (0.30): die Aufstellung aus der Webapp (Gruppen, Ersatzbank) im Spiel, einladen und einteilen.
--    Kommt ueber die Companion-App eines Offiziers (WebData.lua) und von dort ueber die Gilde zu allen.
--  * Berufe (0.31): NexLoot merkt sich die Rezepte beim Oeffnen des Berufsfensters, Suche "Wer kann ... herstellen?"
--    (Seite "Berufe", Recipes.lua). Offiziere geben sie ueber die Companion-App an die Webapp.
--    0.32: Suche beim Tippen, Uebersicht pro Beruf; alle merken sich die Listen, Offiziere geben fehlende weiter.
--  * Auto-Einladung (0.38, Optionen): wer dir ein Stichwort fluestert, bekommt eine Einladung (RaidSetup.lua).
--  * Must-have Buffs/Debuffs und Zuteilungen im Raid-Setup (0.39, aus der Webapp): Zeile "Im Raid", "Buffs & Debuffs"
--    (0.41.2: Must-haves mit Stern statt der Leiste), Aufgaben.
--  * Farbschema "WoW Classic" (0.40, Optionen): Rahmen, Hintergrund und Knoepfe mit den Texturen des Spiels (Widgets.lua).
--  * Einteilungen (0.56, Notes.lua): Fenster wie eine MRT-Notiz mit den Zuteilungen aus dem Raid-Setup und einer Notiz;
--    der Raidleiter zeigt es mit "Allen zeigen" allen im Raid (/nex note).
--  * Consumables (0.56, Consumables.lua, ConsWindow.lua, ConsData.lua): jeder prueft seine Buffs selbst und meldet sie,
--    Bosskaempfe (0.57.0: wer hatte beim Pull nicht alles drin - statt Uptime), Pflichtliste je Klasse und Spec (Vorlage aus
--    wowsims Forever) - /nex cons
--  * Was sich in welcher Version geaendert hat: CHANGELOG.txt
---------------------------------------------------------------
-- Alle Dateien von NexLoot teilen sich eine eigene Umgebung (ns.E): was eine Datei auf oberster Ebene anlegt
-- (z. B. "function Foo()" oder "NL = {}"), sehen alle anderen Dateien, ohne dass es in _G landet. Echte Globals sind
-- nur die Namen in GLOBALS. Alles andere (WoW-API, Lua) liest NexLoot wie gewohnt aus _G.
local _, ns = ...
local G = getfenv(1)
local GLOBALS = { NexLootDB = true, NexLootWebData = true, SLASH_NEXLOOT1 = true, SLASH_NEXLOOT2 = true }
local OWN = {} -- Namen, die NexLoot selbst gesetzt hat (auch wenn der Wert gerade nil ist)
local E = setmetatable({}, {
  __index = function(_, k) if OWN[k] then return nil end return G[k] end,
  __newindex = function(t, k, v) if GLOBALS[k] then G[k] = v else OWN[k] = true rawset(t, k, v) end end,
})
ns.E = E
setfenv(1, E)
local pairs, ipairs, next, type, tostring, tonumber, select, unpack, math, string, table, format, strsplit, wipe = pairs, ipairs, next, type, tostring, tonumber, select, unpack, math, string, table, format, strsplit, wipe

ADDON = ...
PREFIX = "NEXLOOT"
VERSION = "0.64.0"
ACK_GRACE = 4 -- Sekunden, die der Host nach dem Posten auf Rueckmeldungen wartet
ME = UnitName("player") or "?" -- wird nach dem Login auf "Vorname Nachname" gesetzt
UpdateME = nil

-- ===== KONFIGURATION: hier kannst du die Antworten aendern =====
-- prio: Reihenfolge im Council-Fenster (hoeher steht weiter oben). Reihenfolge der Liste = Reihenfolge der Knoepfe.
-- desc: Erklaerung am Knopf. (0.50 ohne Coins: "Nex-Coins" und "Raid OS" gibt es nicht mehr, siehe OLD_KEYS)
RESPONSES = {
  { key = "BIS",  label = "BiS",      prio = 5, upgrade = true, color = { 1.00, 0.82, 0.00 }, desc = "das beste Item für mich" },
  { key = "UP",   label = "Upgrade",  prio = 4, upgrade = true, color = { 0.30, 0.90, 0.40 }, desc = "besser als mein jetziges" },
  -- 0.56.18: an- und ausschaltbar (opt): Optionen -> Loot-Auswahl, /nex extradmg an|aus. Zaehlt nicht als "bekommen".
  { key = "XD",   label = "Extra DMG", prio = 3, opt = true, color = { 1.00, 0.45, 0.25 }, desc = "bringt mir zusätzlichen Schaden" },
  { key = "OS",   label = "Offspec",  prio = 2, color = { 0.35, 0.65, 1.00 }, desc = "für meine zweite Skillung" },
  { key = "TM",   label = "Transmog", prio = 1, color = { 0.85, 0.45, 0.95 }, desc = "nur fürs Aussehen" }, -- 0.25
  { key = "PASS", label = "Passen",   prio = 0, color = { 0.55, 0.55, 0.55 }, desc = "brauche ich nicht" },
}
-- Antworten aelterer Versionen (bis 0.41.2, mit Coins): so zaehlen sie im Council. In der Historie stehen sie weiter so da.
OLD_KEYS = { UPC = "UP", ROS = "OS" }
OLD_LABELS = { UPC = "Upgrade", ROS = "Raid OS" } -- (0.61.2: die alte Wahl „Nex-Coins“ heißt Upgrade)

-- Woechentlicher Coin-Verfall (0.50: keine Coins mehr - nur noch fuer alte Daten und Befehle)
DECAY_PERCENT = 10 -- Prozent, die jede Woche von ALLEN Coin-Staenden abgezogen werden
DECAY_WDAY = 4     -- Wochentag (Sonntag=1, Montag=2, Dienstag=3, Mittwoch=4, ...)

-- Berechtigung: Nur Gildenmeister und Offiziere duerfen Coins/Historie aendern
RESTRICT_TO_OFFICERS = true -- false = Pruefung ausschalten (jeder Host darf aendern)
OFFICER_MAX_RANK = 1        -- Gilden-Rangindex: 0 = Gildenmeister, 1 = Offizier, 2 = naechster Rang ...

-- Diese Spieler haben IMMER alle Rechte (Coins, Historie, Freigabe und Host),
-- egal welcher Gilden- oder Raidrang. Vor- und Nachname wie im Spiel angezeigt;
-- Gross-/Kleinschreibung, Leerzeichen und Bindestriche sind egal.
-- Mehrere Spieler: { "Izag Zag", "Anna Smith" }
-- WICHTIG: Alle in der Gilde brauchen dieselbe Liste, sonst lehnen ihre Addons ab.
ALWAYS_ALLOWED = { "Izag Zag" }

-- Zeit fuer die Abstimmung in Sekunden. Danach passen alle, die nicht abgestimmt haben.
-- Jedes neu gepostete Item startet die Zeit neu. 0 = kein Zeitlimit.
VOTE_TIMEOUT = 90
-- =============================================================
DAYNAMES = { "Sonntag", "Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag" }

RESP_BY_KEY = {}
for _, r in ipairs(RESPONSES) do RESP_BY_KEY[r.key] = r end
function NormKey(k) return OLD_KEYS[k] or k end -- 0.50: alte Antworten (Coins) -> neue
-- Historie-Eintraege ohne Item: C = Coins geaendert, CG = Coins fuer die Gruppe, V = Verfall, CD = Spieler geloescht
COIN_KEYS = { C = "Coins geändert", CG = "Coins für die Gruppe", V = "Verfall", CD = "Gelöscht" }
-- Loot ohne Wuerfeln: MAN = von Hand zugeteilt, DE = zum Entzaubern, AUTO = automatisch (Loot-Einstellungen)
function KeyLabel(key)
  if RESP_BY_KEY[key] then return RESP_BY_KEY[key].label end
  if OLD_LABELS[key] then return OLD_LABELS[key] end -- 0.50: alte Historie
  if key == "MAN" then return "Von Hand" end
  if key == "DE" then return "Zum Entzaubern" end
  if key == "AUTO" then return "Automatisch" end
  return COIN_KEYS[key] or tostring(key)
end
-- Bezeichnung fuer die Anzeige (KeyLabel bleibt deutsch: es landet in Ergebnissen und Sessions)
function KeyText(key) return T(KeyLabel(key)) end
function Hex(c) return format("|cff%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255) end

GetInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
GetIcon = (C_Item and C_Item.GetItemIconByID) or GetItemIcon

session = { host = nil, items = {} }
-- Testmodus (/nex test): Testspieler + eigene Coin-Tabelle, nichts geht an Gruppe oder Datenbank
TEST = { on = false, run = 0, players = {}, coins = {}, classes = {} }
sel = nil
hostNext = 0
seenRev = 0
lastFullSync = -1000 -- Zeitpunkt der letzten gesendeten/gesehenen Voll-Synchronisation
pending = nil
Refresh, RefreshDB, RefreshVote, OnAddonMsg = nil, nil, nil, nil
-- Funktionen ab 0.12 (Sessions, Uebergaben, Skalierung) liegen in dieser Tabelle - Lua erlaubt nur 200 locals
NL = {}
-- 0.56.18: Als "bekommen" (Loot der letzten 4 Wochen, Spieler-Liste, Uebersicht) zaehlt nur BiS und Upgrade - nicht Offspec,
-- Transmog, von Hand, automatisch oder zum Entzaubern
function NL.MainLoot(key) local r = RESP_BY_KEY[NormKey(key)] return (r ~= nil and r.upgrade == true) and true or false end
-- 0.56.18: Stufen, die man an- und ausschalten kann (opt, z. B. "Extra DMG"): an, wenn die Gilde ihr in der Loot-Auswahl
-- einen Namen gegeben hat (NexLootDB.choices.l[KEY]) - so kommt der Schalter ueber den Abgleich, die Companion-App und die
-- Webapp ohne neues Format an. Aeltere Versionen kennen die Stufe nicht.
function NL.RespOn(key)
  local r = RESP_BY_KEY[key]
  if not r then return false end
  if not r.opt then return true end
  local c = NexLootDB and NexLootDB.choices
  local l = type(c) == "table" and type(c.l) == "table" and c.l or {}
  return type(l[key]) == "string" and l[key] ~= ""
end
-- 0.27: Deutsch und Englisch. Die deutschen Texte sind die Schluessel, die englischen stehen in Locale_en.lua.
-- Sprache: wie das Spiel (deDE = Deutsch, sonst Englisch); NexLootDB.lang (Optionen) gilt, sobald die Daten geladen sind.
L_EN = ns.L_EN or {}
L_EN_RULES = ns.L_EN_RULES or {}
NL.lang = (GetLocale and GetLocale() == "deDE") and "de" or "en"
-- T("Text") / T("Text mit %s", wert): Text in der eingestellten Sprache (mit Werten wie bei format)
function T(s, ...)
  if NL.lang == "en" and s ~= nil then s = L_EN[s] or s end
  if select("#", ...) > 0 then return format(s, ...) end
  return s
end
-- Gespeicherte oder empfangene deutsche Texte (Historie, Ergebnisse, Sessions) nur fuer die Anzeige uebersetzen.
-- Die Daten selbst bleiben deutsch: Webapp, Companion-App und aeltere NexLoot-Versionen lesen sie so.
function NL.DT(s)
  if NL.lang ~= "en" or type(s) ~= "string" or s == "" then return s end
  if L_EN[s] then return L_EN[s] end
  for _, r in ipairs(L_EN_RULES) do s = s:gsub(r[1], r[2]) end
  return s
end
-- Texte in Fenstern merken, damit ein Sprachwechsel sie neu setzen kann (nur solange sie noch so dastehen)
NL.texts = {}
function NL.SetT(w, key, ...)
  local t = T(key, ...)
  w:SetText(t)
  if type(key) == "string" then NL.texts[w] = { key = key, n = select("#", ...), shown = t, ... } end
  return t
end
-- zusammengesetzte Texte: fn() baut den Text (wird beim Sprachwechsel neu aufgerufen)
function NL.SetTF(w, fn)
  local t = fn()
  w:SetText(t)
  NL.texts[w] = { fn = fn, shown = t }
  return t
end
function NL.Retext()
  for w, e in pairs(NL.texts) do
    if w:GetText() == e.shown then
      local t
      if e.fn then t = e.fn() else t = T(e.key, unpack(e, 1, e.n)) end
      w:SetText(t)
      e.shown = t
    end
  end
end
-- Beschriftung: Schrift, Text und Position in einem Aufruf (... = Argumente fuer SetPoint)
function NL.Label(parent, font, text, ...)
  local fs = parent:CreateFontString(nil, "OVERLAY", font)
  fs:SetPoint(...)
  NL.SetT(fs, text)
  return fs
end
NL.RESP_DEF = {} -- 0.25: Standard-Namen und -Farben (die Gilde kann sie aendern: NexLootDB.choices)
for _, r in ipairs(RESPONSES) do NL.RESP_DEF[r.key] = { label = r.label, color = r.color } end
NL.DECAY_HOUR, NL.DECAY_MIN = 5, 30 -- Uhrzeit des Coin-Verfalls (0.24: Mittwoch 5:30, wie die Datenbank)
NL.rankOf, NL.rankNames, NL.queued = {}, {}, {} -- Name -> Gildenrang, Rang -> Name, Items vor dem Session-Start
NL.queuedOwner = {} -- 0.51: Item-ID -> wer es in der Tasche hat (eingereihte Items aus dem Loot-Tracker)
NL.guildOnline = {} -- 0.23: wer aus der Gilde gerade online ist (Ersatzbank)
NL.rawName = {} -- 0.30: Name, wie ihn die Gildenliste schreibt ("Vorname-Nachname"; zum Einladen)
NL.versions, NL.classOf, NL.wq, NL.tradeLeft, NL.warned, NL.seen = {}, {}, {}, {}, {}, {} -- Versionen, Klassen, Fluestern, Handelszeit

---------------------------------------------------------------
-- Namen in WoW Forever
--  * Jeder Charakter hat Vor- und Nachnamen ("Izag Zag"); der Vorname allein
--    ist NICHT eindeutig ("Izag Zag" und "Izag One" sind zwei Spieler).
--  * Addon-Nachrichten kommen mit "Vorname Nachname" als Absender an,
--    UnitName()/UnitFullName() liefern Vorname und Nachname getrennt.
--  NexLoot verwendet deshalb ueberall den vollen Namen "Vorname Nachname".
---------------------------------------------------------------
function Plain(v) -- "Secret Values" (Kampf in Instanzen) nicht anfassen
  if v == nil then return nil end
  if issecretvalue and issecretvalue(v) then return nil end
  return v
end

-- Beliebige Schreibweise -> "Vorname Nachname" ("Izag-Zag", "Izag Zag-Realm", ...)
function Canon(n)
  n = Plain(n)
  if not n then return nil end
  n = tostring(n):gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " ")
  local base = n:match("^(%S+ %S+)%-")
  if base then return base end
  if not n:find(" ", 1, true) then n = n:gsub("%-", " ", 1) end
  return n
end
short = Canon

-- Voller Name einer Einheit ("player", "raid3", "party1")
function UnitKey(unit)
  local first, second = UnitName(unit)
  first, second = Plain(first), Plain(second)
  if not first or first == "" or first == UNKNOWNOBJECT or first == "Unknown" then return nil end
  if second and second ~= "" then return first .. " " .. second end
  local full = GetUnitName and Plain(GetUnitName(unit, true))
  if full and full ~= "" then return Canon(full) end
  return first
end

-- Eigener voller Name
UpdateME = function()
  local function PlayerKey()
    local first, second
    if UnitFullName then first, second = UnitFullName("player") end
    first, second = Plain(first), Plain(second)
    local realm = GetNormalizedRealmName and GetNormalizedRealmName()
    if first and first ~= "" and first ~= UNKNOWNOBJECT and first ~= "Unknown"
       and second and second ~= "" and second ~= realm then
      return first .. " " .. second
    end
    return UnitKey("player")
  end
  local k = PlayerKey()
  if k then ME = k end
end
function say(text)
  if NL.quiet then return end -- (0.62.11: eine Nachricht wird nur noch einmal angewendet, siehe NL.SnapEnd)
  print("|cff66ccffNexLoot:|r " .. T(text))
end

-- Item-Namen merken (nur lokal; die Companion-App braucht sie fuer Webapp und Discord-Posts)
function RememberItem(id)
  if not (id and NexLootDB) then return end
  NexLootDB.items = NexLootDB.items or {}
  if NexLootDB.items[id] then return end
  local name, _, quality = GetInfo(id)
  if name and name ~= "" then NexLootDB.items[id] = { n = name, q = quality } end
end

-- Steht der Spieler auf der Liste ALWAYS_ALLOWED?
IsAlwaysAllowed = nil
do
  local function NormName(n) return (tostring(n or ""):lower():gsub("[%s%-']", "")) end
  local ALLOWED = {}
  for _, n in ipairs(ALWAYS_ALLOWED) do ALLOWED[NormName(n)] = true end
  IsAlwaysAllowed = function(name)
    local k = Canon(name)
    if not (k ~= nil and k ~= "" and ALLOWED[NormName(k)] == true) then return false end
    -- 0.23: nur fuer Mitglieder der eigenen Gilde (fuer andere Gilden mit dem Addon gilt das nicht)
    return k == ME or NL.rankOf[k] ~= nil
  end
end

---------------------------------------------------------------
-- Datenbank (wird an alle synchronisiert)
--   NexLootDB.coins   = { [Name] = Anzahl }
--   NexLootDB.history = { {t=, name=, id=, cost=, key=}, ... }  (alt -> neu)
--   NexLootDB.rev     = Versionsnummer
---------------------------------------------------------------
function Coins(name)
  if TEST.on and TEST.coins[name] then return TEST.coins[name] end
  return (NexLootDB and NexLootDB.coins[name]) or 0
end

function ApplyOp(op)
  local t = { strsplit(",", op) }
  local db = NexLootDB
  if t[1] == "B" and t[2] and tonumber(t[3]) then
    local v = math.floor(tonumber(t[3])) -- Minus nur durch Eingabe von Hand (Verfall/Gewinn bleiben >= 0)
    db.coins[t[2]] = v
  elseif t[1] == "H" and tonumber(t[2]) and t[3] and tonumber(t[4]) and tonumber(t[5]) and t[6] then
    if t[6] == "V" and NL.HasDecayAt(tonumber(t[2])) then return end -- denselben Verfall nicht doppelt eintragen
    db.history[#db.history + 1] = {
      t = tonumber(t[2]), name = t[3], id = tonumber(t[4]), cost = tonumber(t[5]), key = t[6], s = tonumber(t[7]),
      why = (t[8] and t[8] ~= "") and t[8] or nil,
    }
  elseif t[1] == "Q" then -- 0.23: Wipe-Passwort (nur vom Gildenmeister): Q,<Stand>,<Pruefsumme>,<Name>,<Zeit>
    NL.ApplyWipePw(t)
  elseif t[1] == "K" then -- 0.25: Namen und Farben der Auswahl (aeltere Versionen ignorieren "K")
    NL.ApplyChoicesOp(t)
  elseif t[1] == "P" then -- 0.22: wer hat "Coins fuer die Gruppe" bekommen? P,<zeit>,<kosten>,<Name/Name/...>
    NL.AttachPlayers(db.history, t)
  elseif t[1] == "S" then
    NL.ApplySessionOp(t)
  elseif t[1] == "SM" then -- 0.50: wer bei einer Session dabei war (Council.lua)
    NL.ApplyMemberOp(t)
  elseif t[1] == "J" then -- 0.50: Beitritt zur Gilde - Anwesenheit ab da (Council.lua)
    NL.ApplyJoinOp(t)
  elseif t[1] == "AF" then -- 0.50: Anwesenheit von Hand geaendert
    NL.ApplyFixOp(t)
  elseif t[1] == "MV" then -- 0.50: Reroll - alter Charakter zaehlt fuer den neuen
    NL.ApplyMoveOp(t)
  elseif t[1] == "R" and tonumber(t[2]) then
    local i = NL.HistFind(tonumber(t[2]), tonumber(t[3]), t[4], tonumber(t[5])) -- 0.62.11: genau der gemeinte Eintrag
    if tonumber(t[3]) then NL.histGone[t[3] .. "," .. tostring(t[4]) .. "," .. tostring(t[5])] = true end
    if i then NL.histGone[NL.HistKey(db.history[i])] = true; table.remove(db.history, i) end
  elseif t[1] == "W" and tonumber(t[2]) then
    db.lastDecay = math.max(db.lastDecay or 0, tonumber(t[2])) -- nie zurueck (sonst kaeme der Verfall ein zweites Mal)
  end
end

function Chunks(ops)
  local list, chunk = {}, ""
  for _, op in ipairs(ops) do
    if chunk ~= "" and #chunk + #op + 1 > 200 then
      list[#list + 1] = chunk
      chunk = ""
    end
    chunk = (chunk == "") and op or (chunk .. ";" .. op)
  end
  if chunk ~= "" then list[#list + 1] = chunk end
  return list
end

---------------------------------------------------------------
-- Kommunikation
---------------------------------------------------------------
function GroupChannel()
  local inst = LE_PARTY_CATEGORY_INSTANCE
    or (Enum and Enum.PartyCategory and Enum.PartyCategory.Instance)
  if inst and IsInGroup(inst) then return "INSTANCE_CHAT" end
  if IsInRaid() then return "RAID" end
  if IsInGroup() then return "PARTY" end
end

-- WoW erlaubt pro Prefix 10 Nachrichten am Stueck, danach 1 pro Sekunde.
-- Gedrosselte Nachrichten bleiben in der Warteschlange und werden spaeter erneut gesendet.
-- queue = Loot/Coins (eilig), midQueue = Wiederherstellung nach Disconnect, lowQueue = Datenbank-Abgleich
queue, midQueue, lowQueue, ticker = {}, {}, {}, nil
SAMR = Enum and Enum.SendAddonMessageResult
RETRY = {
  [(SAMR and SAMR.AddonMessageThrottle) or 3] = true,
  [(SAMR and SAMR.ChannelThrottle) or 8] = true,
  [(SAMR and SAMR.AddOnMessageLockdown) or 11] = true,
}
pauseUntil = 0
LOCKDOWN = (SAMR and SAMR.AddOnMessageLockdown) or 11 -- 0.60.1
function Pump()
  local group = GroupChannel()
  if not group then -- nicht (mehr) in einer Gruppe: Gruppen-Nachrichten verwerfen, Gilden-Nachrichten bleiben
    for _, q in ipairs({ queue, midQueue, lowQueue }) do
      for i = #q, 1, -1 do if not q[i].ch then table.remove(q, i) end end
    end
  end
  if GetTime() >= pauseUntil then
    local q = (#queue > 0) and queue or ((#midQueue > 0) and midQueue or lowQueue) -- Loot hat immer Vorrang
    -- 0.54.2: waehrend der Abstimmung wartet der Datenabgleich - WoW laesst pro Addon nur 10 Nachrichten am Stueck durch,
    -- danach 1 pro Sekunde; die Antworten (BiS, Upgrade ...) sollen nicht dahinter warten
    if q == lowQueue and NL.VoteOpen and NL.VoteOpen() then q = {} end
    local m = q[1]
    if m then
      if m.build then -- 0.60.1: Text erst jetzt bauen (z. B. „seit dem Pull“ stimmt dann auch nach einer Wartezeit)
        local ok, s = pcall(m.build)
        if ok and type(s) == "string" and #s <= 255 then m.msg = s end
        if ok and s == false then table.remove(q, 1) return end -- 0.62.11: ueberholt (z. B. Stand einer beendeten Session) - weglassen
      end
      local res = C_ChatInfo.SendAddonMessage(PREFIX, m.msg, m.ch or group)
      -- 0.60.1: Sperre im Bosskampf (AddOnMessageLockdown) zaehlt nicht als Versuch - abwarten (hoechstens 15 Minuten) statt die
      -- Nachricht nach 2 Minuten wegzuwerfen
      if res == LOCKDOWN then m.lock = (m.lock or 0) + 1 else m.tries = m.tries + 1 end
      if (RETRY[res] or res == false) and m.tries < 120 and (m.lock or 0) < 900 then
        pauseUntil = GetTime() + 1
      else
        table.remove(q, 1)
      end
    end
  end
  if #queue == 0 and #midQueue == 0 and #lowQueue == 0 and ticker then
    ticker:Cancel()
    ticker = nil
  end
end

-- low = true: Datenbank-Abgleich (darf warten), low = "mid": Wiederherstellung nach Disconnect
-- ch = "GUILD": an die Gilde statt an die Gruppe (Abgleich ohne Gruppe)
-- build (0.60.1): Funktion, die den Text beim Senden neu baut (msg ist dann nur der erste Stand)
function Send(msg, low, ch, build)
  if type(msg) ~= "string" or #msg > 255 then return end -- 0.60: WoW nimmt hoechstens 255 Zeichen - eine laengere Nachricht nicht in die Warteschlange
  if not ch and not GroupChannel() then
    OnAddonMsg(PREFIX, msg, "LOCAL", ME) -- Solo-Test
    return
  end
  local q = (low == "mid") and midQueue or (low and lowQueue or queue)
  q[#q + 1] = { msg = msg, tries = 0, ch = ch, build = build }
  if not ticker then
    ticker = C_Timer.NewTicker(0.25, Pump)
    Pump()
  end
end

-- 0.54.2: eilige Nachricht, die eine noch wartende mit demselben Anfang ersetzt (z. B. "RESP\t3\t": umgeklickt - nur die
-- letzte Wahl geht raus). Eine gedrosselte, noch nicht gesendete Nachricht darf auch ersetzt werden.
function SSendLatest(msg, key)
  if TEST.on or not GroupChannel() then return SSend(msg) end
  for _, m in ipairs(queue) do
    if not m.ch and m.msg:sub(1, #key) == key then
      m.msg, m.tries = msg, 0
      return
    end
  end
  Send(msg)
end
function NL.VoteOpen()
  for _, it in pairs(session.items or {}) do if it.state == "vote" then return true end end
  return false
end

-- Session-Nachrichten (Items, Stimmen, Ergebnisse): im Testmodus nur lokal
function SSend(msg)
  if TEST.on then
    OnAddonMsg(PREFIX, msg, "LOCAL", ME)
    return
  end
  Send(msg)
end

-- 0.56.6: Chat senden. WoW Forever hat dafuer C_ChatInfo.SendChatMessage - SendChatMessage gibt es dort nur, wenn im Spiel
-- "loadDeprecationFallbacks" an ist (sonst gab es beim Klick einen Fehler). true = abgeschickt
-- 0.62.11: Im Bosskampf laesst WoW Forever Addons nicht in den Chat schreiben (C_ChatInfo.InChatMessagingLockdown) - die Nachricht (Loot-Ansage,
-- Fluestern wegen der Handelszeit ...) geht dann raus, sobald es wieder geht (hoechstens 15 Minuten spaeter)
function NL.ChatLocked()
  local f = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
  if not f then return false end
  local ok, v = pcall(f)
  return ok and Plain(v) and true or false
end
NL.chatQ = {}
function NL.ChatFlush()
  if NL.ChatLocked() then C_Timer.After(3, NL.ChatFlush) return end
  local m = table.remove(NL.chatQ, 1)
  if m and GetTime() - m.at < 900 and (m[2] == "WHISPER" or m[2] == "GUILD" or GroupChannel()) then NL.ChatSend(m[1], m[2], m[3], m[4], true) end
  if #NL.chatQ > 0 then C_Timer.After(0.6, NL.ChatFlush) else NL.chatWait = nil end
end
function NL.ChatSend(msg, chatType, lang, target, now)
  local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
  if not send then return false end
  if not now and (NL.chatWait or NL.ChatLocked()) then
    if #NL.chatQ < 40 then NL.chatQ[#NL.chatQ + 1] = { msg, chatType, lang, target, at = GetTime() } end
    if not NL.chatWait then NL.chatWait = true; C_Timer.After(3, NL.ChatFlush) end
    return true
  end
  send(msg, chatType, lang, target)
  return true
end
function Announce(text)
  text = T(text)
  if TEST.on then
    say("|cffff6060[Test]|r " .. text)
    return
  end
  local ch = GroupChannel()
  if not (ch and NL.ChatSend(text, ch)) then say(text) end
end

-- Sicherheitsnetz: eine eigene Nachricht mit Zufallswert senden; kommt sie zurueck,
-- steht im Absender genau der Name, unter dem uns die anderen sehen.
idToken, idConfirmed, idSentAt = nil, false, -1000
function SendIdentityCheck()
  if idConfirmed or GetTime() - idSentAt < 60 then return end
  if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return end
  local ch = GroupChannel() or ((IsInGuild and IsInGuild()) and "GUILD" or nil)
  if not ch then return end
  idSentAt = GetTime()
  idToken = tostring(math.random(100000, 999999)) .. tostring(math.floor(GetTime() * 1000) % 100000)
  C_ChatInfo.SendAddonMessage(PREFIX, "ID\t" .. idToken, ch)
end

-- Gruppen-Einheiten ("player", "raid1".., "party1"..)
function GroupUnits()
  local units = { "player" }
  if IsInRaid() then
    for i = 1, GetNumGroupMembers() do units[#units + 1] = "raid" .. i end
  elseif IsInGroup() then
    for i = 1, GetNumSubgroupMembers() do units[#units + 1] = "party" .. i end
  end
  return units
end

function IsMe(unit)
  return unit == "player" or (UnitIsUnit and UnitIsUnit(unit, "player")) and true or false
end

-- Einheit eines Gruppenmitglieds anhand des vollen Namens
function UnitOf(key)
  key = Canon(key)
  if not key then return nil end
  if key == ME then return "player" end
  for _, u in ipairs(GroupUnits()) do
    if not IsMe(u) and UnitKey(u) == key then return u end
  end
end

-- Raidleiter/Assistent? (geprueft ueber die Gruppen-Einheit, nicht ueber den Namen)
function CanHost(sender)
  local key = Canon(sender)
  if not IsInGroup() then return key == ME end
  if IsAlwaysAllowed(key) then return true end
  if NL.Has(key, "H") then return true end -- Rang mit Recht "Session leiten"
  local u = UnitOf(key)
  if not u then return false end
  return (UnitIsGroupLeader(u) or UnitIsGroupAssistant(u)) and true or false
end

officers = {}
-- officers = alle mit dem Recht "Verwaltung" (Gildenrang oder einzeln, siehe /nex rechte)
function UpdateOfficers()
  wipe(officers)
  wipe(NL.rankOf)
  wipe(NL.guildOnline)
  NL.gm = nil
  if not (IsInGuild and IsInGuild() and GetNumGuildMembers and GetGuildRosterInfo) then return end
  for i = 1, GetNumGuildMembers() do
    local name, rankName, rankIndex, _, _, _, _, _, online, _, classFile = GetGuildRosterInfo(i)
    local k = name and Canon(name)
    if k and classFile and classFile ~= "" then
      NL.classOf[k] = classFile
      if NexLootDB and NexLootDB.classes then NexLootDB.classes[k] = classFile end
    end
    if k then NL.guildOnline[k], NL.rawName[k] = online and true or nil, Plain(name) end
    if k and rankIndex then
      NL.rankOf[k] = rankIndex
      if rankName and rankName ~= "" then NL.rankNames[rankIndex] = rankName end
      if rankIndex == 0 then NL.gm = k end
      if NL.RankFlags(rankIndex):find("E", 1, true) then officers[k] = true end
    end
  end
  local pu = NexLootDB and NexLootDB.perm and NexLootDB.perm.u -- 0.26: einzelne Spieler
  if type(pu) == "table" then for n, f in pairs(pu) do if type(f) == "string" and f:find("E", 1, true) then officers[n] = true end end end
  if NL.pendingQ and next(NL.rankOf) then -- 0.23: Wipe-Passwort kam, bevor die Gildenliste geladen war
    local q = NL.pendingQ
    NL.pendingQ = nil
    NL.ApplyWipePw(q)
  end
  if NL.pendingK and next(NL.rankOf) then -- 0.25: Auswahl-Namen kamen, bevor die Gildenliste geladen war
    local k = NL.pendingK
    NL.pendingK = nil
    NL.ApplyChoicesOp(k)
  end
  if NL.pendingPerm and next(NL.rankOf) then -- Rechte kamen, bevor die Gildenliste geladen war
    local p = NL.pendingPerm
    NL.pendingPerm = nil
    NL.ReceivePerm(p[1], p[2], p[3], p[4], p[5], p[6])
  end
  if NL.consUsePend and next(NL.rankOf) then -- 0.61.1: NexLoot im Raid an/aus (CR) kam, bevor die Gildenliste geladen war
    local p = NL.consUsePend
    NL.consUsePend = nil
    for who, x in pairs(p) do
      if type(x) == "table" and time() - (tonumber(x.at) or 0) < 900 and NL.ConsOnUse then pcall(NL.ConsOnUse, who, false, x.msg) end
    end
  end
end

function RequestGuildRoster()
  if not (IsInGuild and IsInGuild()) then return end
  if C_GuildInfo and C_GuildInfo.GuildRoster then
    C_GuildInfo.GuildRoster()
  elseif GuildRoster then
    GuildRoster()
  end
end

-- Darf dieser Spieler Coins/Historie aendern? (Recht "Verwaltung": Rang oder einzeln, 0.26)
function CanEditDB(name)
  if IsAlwaysAllowed(name) then return true end
  if not RESTRICT_TO_OFFICERS then return true end
  name = Canon(name)
  if name == ME and IsGuildLeader and IsGuildLeader() then return true end
  return (officers[name] or (NL.UserHas and NL.UserHas(name, "E"))) and true or false
end

function Roster()
  local set = { [ME] = true }
  if TEST.on then -- im Testmodus: nur du + Testspieler
    for _, pl in ipairs(TEST.players) do set[pl.name] = true end
    return set
  end
  for _, u in ipairs(GroupUnits()) do
    local k = IsMe(u) and ME or UnitKey(u)
    if k then set[k] = true end
  end
  return set
end

-- Getippten Namen einem bekannten Spieler zuordnen:
-- "izag zag" / "Izag-Zag" -> "Izag Zag", "Anna" -> "Anna Smith" (wenn eindeutig)

function ResolveName(input)
  local function KnownNames()
    local set = Roster()
    for n in pairs(NexLootDB.coins) do set[n] = true end
    for n in pairs(officers) do set[n] = true end
    if IsInGuild and IsInGuild() and GetNumGuildMembers and GetGuildRosterInfo then
      for i = 1, GetNumGuildMembers() do
        local n = Canon((GetGuildRosterInfo(i)))
        if n then set[n] = true end
      end
    end
    return set
  end
  local n = Canon(input)
  if not n or n == "" then return nil, T("Name fehlt.") end
  local low, known = n:lower(), KnownNames()
  for k in pairs(known) do
    if k:lower() == low then return k end
  end
  if not n:find(" ", 1, true) then
    local hits = {}
    for k in pairs(known) do
      if (k:lower():match("^(%S+)")) == low then hits[#hits + 1] = k end
    end
    table.sort(hits)
    if #hits == 1 then return hits[1] end
    if #hits > 1 then
      return nil, T("'%s' ist nicht eindeutig (%s) - bitte Vor- und Nachnamen angeben.", n, table.concat(hits, ", "))
    end
    return nil, T("Spieler '%s' unbekannt - bitte Vor- und Nachnamen angeben (z. B. Anna Smith).", n)
  end
  return (n:gsub("(%S)(%S*)", function(a, b) return a:upper() .. b:lower() end))
end

---------------------------------------------------------------
-- 0.62.11: Zwei tragen gleichzeitig etwas ein (z. B. der Host teilt zu, ein Offizier ausserhalb des Raids meldet einen Beitritt): beide
-- Aenderungen haben dieselbe Nummer (rev). Bisher galt bei jedem nur die, die zuerst ankam - in einem Teil der Datenbanken fehlte dann ein
-- Item. Jetzt merkt sich NexLoot die letzten Aenderungen mit Text und ergaenzt, was fehlt (MergeD). Jede Aenderung kommt ueber die Gruppe
-- und die Gilde - derselbe Text ist nur die zweite Kopie.
-- Geloescht wird mit "R,<Nr.>,<Zeit>,<Name>,<Item>": die Nummer allein (aeltere Versionen) traf nach so etwas den falschen Eintrag.
---------------------------------------------------------------
NL.dlog, NL.dAlt, NL.histGone = {}, {}, {}
function NL.HistKey(h) return format("%s,%s,%s", tostring(h.t), tostring(h.name), tostring(h.id)) end
-- Eintrag an die Stelle, an die er nach der Zeit gehoert (bei allen dieselbe Reihenfolge)
function NL.HistInsert(e)
  local h = NexLootDB.history
  local p = #h
  local function Less(a, b)
    if a.t ~= b.t then return (a.t or 0) < (b.t or 0) end
    if a.name ~= b.name then return tostring(a.name) < tostring(b.name) end
    return (a.id or 0) < (b.id or 0)
  end
  while p >= 1 and Less(e, h[p]) do p = p - 1 end
  table.insert(h, p + 1, e)
end
function NL.HistRemOp(i)
  local h = NexLootDB.history[i]
  if not h then return "R," .. i end
  return format("R,%d,%d,%s,%d", i, h.t or 0, h.name or "", h.id or 0)
end
function NL.HistFind(i, t, name, id)
  local h = NexLootDB.history
  if not (t and name and id) then return h[i] and i or nil end
  local function Is(x) return x and x.t == t and x.name == name and x.id == id end
  if Is(h[i]) then return i end
  for k = #h, 1, -1 do if Is(h[k]) then return k end end
  return nil
end
function NL.LogD(rev, text)
  NL.dlog[rev] = NL.dlog[rev] or {}
  NL.dlog[rev][text or ""] = true
  NL.dlog[rev - 300] = nil
end
-- sure: wir kennen eine andere Aenderung mit derselben Nummer. Sonst (gerade eingeloggt oder ganzen Stand geholt) koennte es auch eine
-- spaete Kopie von etwas sein, das wir schon haben und das seitdem geloescht wurde: dann nur, was juenger ist als unser Stand (dbBase)
NL.dbBase = 0
function NL.MergeOp(op, sure)
  local t = { strsplit(",", op) }
  if t[1] == "H" then
    local at, name, id = tonumber(t[2]), t[3], tonumber(t[4])
    if not (at and name and id) or NL.histGone[t[2] .. "," .. name .. "," .. t[4]] or NL.HistFind(0, at, name, id) then return end
    if not sure and at <= NL.dbBase then return end
    local n = #NexLootDB.history
    ApplyOp(op)
    if #NexLootDB.history > n then NL.HistInsert(table.remove(NexLootDB.history)) end
  elseif t[1] == "R" then
    if tonumber(t[3]) then ApplyOp(op) end
  elseif t[1] ~= "B" then
    ApplyOp(op) -- (Beitritte, Sessions, Teilnehmer ...: doppelt schadet nicht, der neuere Stand gewinnt)
  end
end
function NL.MergeD(rev, text)
  local l = NL.dlog[rev]
  if l and l[text or ""] then return end
  NL.LogD(rev, text)
  for op in string.gmatch(text or "", "[^;]+") do NL.MergeOp(op, l ~= nil) end
end

-- Ganzen Stand uebernehmen (SE), wenn er neuer ist. 0.62.11:
--  * die eigenen Eintraege der letzten 10 Minuten kommen danach wieder dazu (bisher gingen sie verloren, wenn der Absender sie nicht kannte)
--  * ist unsere Nummer waehrend des Abgleichs genauso hoch geworden (selbst etwas eingetragen, oder die naechste Aenderung kam an),
--    fehlte bisher fuer immer, was die anderen in unserer Abwesenheit eingetragen hatten. Jetzt wird es ergaenzt.
NL.ownD, NL.reqRev, NL.reqAt = {}, nil, 0
function NL.TakeSync(p)
  local db, now = NexLootDB, time()
  local own = {}
  for _, o in ipairs(NL.ownD) do if now - o.at < 600 then own[#own + 1] = o end end
  local behind, asked = p.newer, NL.reqRev and p.rev > NL.reqRev and now - NL.reqAt < 900
  if asked then for _, o in ipairs(own) do if o.at >= NL.reqAt then behind = true end end end
  if p.force or p.rev > db.rev then
    db.coins, db.history = p.coins, p.hist
    db.rev = p.rev
    if p.decay and p.decay > 0 then db.lastDecay = math.max(db.lastDecay or 0, p.decay) end
    NL.dlog, NL.dbBase, NL.reqRev = {}, p.at or now, nil
    if p.force then NL.ownD = {} return end
    for _, o in ipairs(own) do for op in o.text:gmatch("[^;]+") do NL.MergeOp(op, true) end end
  elseif behind or asked then
    local has = {}
    for _, x in ipairs(p.hist) do has[NL.HistKey(x)] = true end
    for i = behind and #db.history or 0, 1, -1 do -- aus der Zeit vor dem Einloggen und dort nicht mehr dabei: inzwischen geloescht
      local x = db.history[i]
      if (x.t or 0) <= NL.dbBase and not has[NL.HistKey(x)] then table.remove(db.history, i) end
    end
    for _, x in ipairs(p.hist) do
      if not NL.histGone[NL.HistKey(x)] and not NL.HistFind(0, x.t, x.name, x.id) then NL.HistInsert(x) end
    end
    NL.reqRev = nil
  end
end

function Commit(ops)
  if TEST.on then -- Testmodus: nur Test-Coins aendern, nichts speichern oder senden
    for _, op in ipairs(ops) do
      local t = { strsplit(",", op) }
      if t[1] == "B" and tonumber(t[3]) then TEST.coins[t[2]] = tonumber(t[3]) end
    end
    Refresh()
    RefreshVote()
    return
  end
  for _, op in ipairs(ops) do ApplyOp(op) end
  local guild = IsInGuild and IsInGuild()
  for _, chunk in ipairs(Chunks(ops)) do
    NexLootDB.rev = NexLootDB.rev + 1
    seenRev = math.max(seenRev, NexLootDB.rev)
    NL.LogD(NexLootDB.rev, chunk) -- 0.62.11
    NL.ownD[#NL.ownD + 1] = { at = time(), text = chunk }
    if #NL.ownD > 60 then table.remove(NL.ownD, 1) end
    local msg = format("D\t%d\t%s", NexLootDB.rev, chunk)
    if GroupChannel() or not guild then Send(msg) end -- an die Gruppe (allein: nur lokal)
    if guild then Send(msg, true, "GUILD") end        -- und an die ganze Gilde, damit alle Online-Spieler aktuell bleiben
  end
  RefreshDB()
  Refresh()
end

-- ch = "GUILD" + target: gezielter Abgleich ueber die Gilde (nur target uebernimmt ihn)
NL.syncSentTo = {} -- 0.22: gezielter Abgleich (ueber die Gilde) an wen, wann
function FullSync(force, ch, target)
  if target and target ~= "" then NL.syncSentTo[Canon(target)] = GetTime() else lastFullSync = GetTime() end
  local db = NexLootDB
  local ops = {}
  for n, c in pairs(db.coins) do ops[#ops + 1] = format("B,%s,%d", n, c) end
  for _, h in ipairs(db.history) do
    ops[#ops + 1] = NL.HistOp(h.t, h.name, h.id, h.cost, h.key, h.s, h.why)
    if type(h.p) == "table" and #h.p > 0 then for _, op in ipairs(NL.PlayerOps(h.t, h.cost, h.p)) do ops[#ops + 1] = op end end
  end
  ops[#ops + 1] = format("W,%d", db.lastDecay or 0)
  for _, m in ipairs(NL.Wipes()) do ops[#ops + 1] = NL.WipeOp(m) end -- 0.20 (aeltere Versionen ignorieren "X")
  if type(db.wpw) == "table" and db.wpw.h then ops[#ops + 1] = NL.WipePwOp(db.wpw) end -- 0.23
  if type(db.choices) == "table" and tonumber(db.choices.rev) then ops[#ops + 1] = NL.ChoicesOp(db.choices) end -- 0.25
  for _, op in ipairs(NL.SessionOps()) do ops[#ops + 1] = op end
  for _, op in ipairs(NL.AllMemberOps()) do ops[#ops + 1] = op end -- 0.50: Anwesenheit
  for _, op in ipairs(NL.AllJoinOps()) do ops[#ops + 1] = op end -- 0.50: Beitritte
  for _, op in ipairs(NL.AllMoveOps()) do ops[#ops + 1] = op end -- 0.50: Rerolls
  local chunks = Chunks(ops)
  NL.SendPerm(ch)
  Send(format("SB\t%d\t%d\t%d\t%s", db.rev, force and 1 or 0, #chunks, target or ""), true, ch)
  for i, chunk in ipairs(chunks) do
    Send(format("SD\t%d\t%s", i, chunk), true, ch)
  end
  Send(format("SE\t%d", db.rev), true, ch)
end

-- Aenderungen (D), die vor einem laufenden Abgleich ankommen, merken statt verwerfen
dBuffer, dBufferCount = {}, 0
function DrainBuffer()
  for r in pairs(dBuffer) do
    if r <= NexLootDB.rev then dBuffer[r] = nil; dBufferCount = dBufferCount - 1 end
  end
  while dBuffer[NexLootDB.rev + 1] do
    local r = NexLootDB.rev + 1
    for op in string.gmatch(dBuffer[r], "[^;]+") do ApplyOp(op) end
    NL.LogD(r, dBuffer[r]) -- 0.62.11
    dBuffer[r] = nil
    dBufferCount = dBufferCount - 1
    NexLootDB.rev = r
    for _, x in ipairs(NL.dAlt[r] or {}) do NL.MergeD(r, x) end
    NL.dAlt[r] = nil
  end
end

lastReq = 0
-- in der Gruppe ueber die Gruppe, sonst ueber die Gilde (z. B. direkt nach dem Einloggen)
function RequestSync()
  local ch
  if not IsInGroup() then
    if not (IsInGuild and IsInGuild()) then return end
    ch = "GUILD"
  end
  if GetTime() - lastReq < 60 then return end
  lastReq = GetTime()
  -- 0.62.11 (siehe NL.TakeSync): die erste Anfrage nach dem Einloggen nennt den Stand vom Einloggen - auch wenn wir seitdem schon selbst
  -- etwas eingetragen haben (sonst saehe es so aus, als waeren wir auf dem neuesten Stand)
  local base, at = NexLootDB.rev, time()
  if NL.loginRev and NL.loginRev < base then base, at = NL.loginRev, NL.dbLogin or at end
  NL.loginRev = nil
  if not NL.reqRev or time() - NL.reqAt > 900 then NL.reqRev, NL.reqAt = base, at end
  Send("REQ\t" .. base .. "\t" .. NL.PermRev(), true, ch)
end

