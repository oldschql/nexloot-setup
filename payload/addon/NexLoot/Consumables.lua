-- NexLoot: Consumables - jeder Client prueft seine eigenen Buffs (Flaeschchen, Elixiere, Essen, Waffe, Extras wie Jujus),
-- haelt im Bosskampf fest, was beim Pull drin war und was im Kampf auslief, und meldet das dem Raid. Offiziere und Raidleitung
-- sehen alle im Fenster "Consumables" (ConsWindow.lua) und vergleichen mit der Pflichtliste je Klasse und Spec (Vorlage aus
-- wowsims Forever, ConsData.lua). Die Sessions (Raidabende) mit den Bosskaempfen bleiben gespeichert (0.57.0: statt Uptime
-- "nicht voll" je Pull - die Companion-App bringt sie in die Webapp).
-- (Teil der NexLoot-Dateien, Reihenfolge in NexLoot.toc. Gemeinsame Umgebung: siehe NexLoot.lua)
local _, ns = ...
setfenv(1, ns.E)
local pairs, ipairs, type, tostring, tonumber, pcall, math, table, format, wipe, strsplit =
  pairs, ipairs, type, tostring, tonumber, pcall, math, table, format, wipe, strsplit

---------------------------------------------------------------
-- Nachrichten (an den Raid, Prefix NEXLOOT):
--   CS 1 <Profil> <aktiv> <Tasche>   eigener Stand: aktiv = "Item:Min" (Flaeschchen, Elixiere, Extras), "S[Item]:Min" Essen,
--                                     "W[Item]:Min" Waffe, "O[Item]:Min" Nebenhand; Tasche = "Item:Anzahl" (Traenke, Sprengstoff ...)
--   CU 1 <Boss> <lebend> <Sek> <benutzt> <ok> <Name>   nach einem Bosskampf: Sekunden am Leben, je Schluessel die Sekunden mit
--                                     dem Buff ("Item:Sek", "S:Sek", "W:Sek", "O:Sek"), benutzte Traenke/Sprengstoff ("Item:Anzahl")
--   CQ                               Offizier / Raidleitung: "schickt euren Stand"
--   CV 1 <Nr> <Teil>/<Teile> <Item:Anzahl,...>   0.56.2: Vorrat in den eigenen Taschen (alle Consumables aus ConsData.lua) -
--                                     bei Aenderung (hoechstens alle 30 s, nicht im Kampf) und auf Nachfrage (CQ)
--   CX 1|0                           0.56.15: Raidleiter: Consumables-Hinweise fuer den ganzen Raid aus (1) / wieder an (0)
--   CP 1 <Boss> <seit Pull> <lebend> <beim Pull> <lief aus> <Name>   0.57.0: nach einem Bosskampf: was beim Pull drin war
--                                     (Schluessel wie bei CS, ohne Minuten) und was im Kampf auslief ("Schluessel:Sekunde", nur
--                                     solange man lebte). Offiziere und Raidleitung werten damit aus, wer beim Pull nicht alle
--                                     Pflicht-Buffs drin hatte (Fenster "Consumables" -> "Bosskämpfe", Webapp).
--                                     0.58.0: + <Spec beim Pull> <1 = beim Pull tot>; CU + <Sekunden seit dem Pull>
--   CR 1|0|?                         0.58.0: NexLoot ist in diesem Raid an (1) / aus (0) - von Offizieren und dem Gildenmeister
--                                     mit Auto-Loot (Raid-Frage mit Ja); ? = wer neu im Raid ist, fragt nach. Bosskaempfe werden
--                                     nur aufgezeichnet, wenn NexLoot im Raid an ist (NL.ConsTrackOn).
-- NexLootDB.cons = { req = { [Profil] = { slots, at } } (eigene Pflichtliste, sonst die Vorlage), warn = Minuten, rcw = beim
--   Bereitschaftscheck anfluestern, learn = { [Aura] = Essen-Item }, me = eigenes Profil (von Hand),
--   sess = { { id, last, inst, b = { { e = Boss, n = Name, t = Start, d = Dauer, ok, p = { [Name] = { a, s, u } } } } } } }
--   (0.57.0: b.st = Pull in Serverzeit; p[Name].pk = was beim Pull drin war, go = was im Kampf auslief, ev = Auswertung
--   { m = fehlte beim Pull { "Art|Gruppe|Name|Symbol", ... }, x = lief aus { [Platz] = Sekunde }, pr = Profil, ap = ungefaehr:
--   aeltere Version ohne Stand beim Pull }; s.v = Zaehler fuer Aenderungen)
--   (0.56.2: stock = { [Art] = "Vorrat knapp" unter so vielen Stueck in der Tasche } fuer F, E, S, W, J; 0 = aus)
--   (0.56.3: Rollen haben eine eigene Gruppe "Scroll <Gruppe>" - sie stapeln mit den Elixieren; v563 = Listen aufgeteilt)
--   (0.56.8: rem = false: keine Erinnerung im Raid, rcme = false: beim Bereitschaftscheck nichts zeigen - Standard: beides an)
--   (0.56.10: rcMode = "bar": Bereitschaftscheck-Fenster als Leiste; rcPos = { list, bar } Position je Ansicht - ConsReady.lua)
--   (0.56.13: jeder Platz darf einen eigenen Namen haben (n). Nimmt man aus einem Platz der Vorlage ein Item heraus, bekommt er
--   seine eigene Item-Liste (own, c) wie eine eigene Kategorie - Art, Gruppe und Name bleiben. "Eigene Kategorie" (+ Eigene
--   Kategorie) ist nur ein Platz mit own ohne Gruppe, Art Elixier oder Extra: NL.ConsCustom)
--   (0.56.15: rlq = true: als Raidleiter die Hinweise fuer den ganzen Raid aus; quiet = Name des Raidleiters, der sie bei
--   einem selbst ausgeschaltet hat - gilt, solange er Raidleiter ist, und bis man den Raid verlaesst)
--   (0.58.0: use = { [Name] = Zeit } - wer NexLoot in diesem Raid verwendet (CR 1), bis man den Raid verlaesst; shortOff = true:
--   Pulls unter 20 s zaehlen mit; je Kampf p[Name].pr = Spec beim Pull, pro = Spec von einem Offizier festgelegt, dead = beim
--   Pull tot)
--   (0.63.0: Munition ist eine eigene Art der Pflichtliste, "A" - nur fuer Jaeger. Im Stand (CS, CP) steht "A<Item>": was im
--   Munitionsplatz liegt, "A0": nichts. Aeltere Versionen melden nichts und lesen darueber hinweg - dann ist sie "unbekannt" und fehlt
--   nicht. Live zaehlt auch, was nur in der Tasche ist (zwischen den Bossen liegt oft die billige drin); beim Pull muss sie anliegen.)
---------------------------------------------------------------
NL.CONS, NL.CONS_AURA, NL.CONS_ENCH, NL.CONS_EAT, NL.CONS_COUNT, NL.CONS_GITEMS = {}, {}, {}, {}, {}, {}
NL.CONS_VAURA = {} -- (0.56.13: Buffs von Feuer-/Zauberstein & Co. - nur wo kein Flaeschchen/Elixier/Extra denselben hat)
for id, r in pairs(NL.CONS_RAW or {}) do
  local c = { id = id, k = r[1], b = r[2], l = r[3], g = r[4], e = r[5], n = r[6] }
  NL.CONS[id] = c
  if c.b and (c.k == "F" or c.k == "E" or c.k == "J") and (not NL.CONS_AURA[c.b] or id < NL.CONS_AURA[c.b]) then NL.CONS_AURA[c.b] = id end
  if c.b and c.k == "V" then NL.CONS_VAURA[c.b] = (NL.CONS_VAURA[c.b] and NL.CONS_VAURA[c.b] < id) and NL.CONS_VAURA[c.b] or id end
  if c.e and (c.k == "W" or c.k == "V") and (not NL.CONS_ENCH[c.e] or id < NL.CONS_ENCH[c.e]) then NL.CONS_ENCH[c.e] = id end
  if c.b and c.k == "S" then NL.CONS_EAT[c.b] = id end
  if c.k == "P" or c.k == "X" or c.k == "C" then NL.CONS_COUNT[#NL.CONS_COUNT + 1] = id end
  if c.g then
    local t = NL.CONS_GITEMS[c.g] or {}
    t[#t + 1] = id
    NL.CONS_GITEMS[c.g] = t
  end
end
-- 0.56.6: Elixiere mit zwei Werten zaehlen auch in ihrer zweiten Gruppe (wie in den Vorlagen): ein neuer Platz "Beweglichkeit"
-- bekommt den Mungo dazu - sonst waere er neben "Kritische Treffer" nie zu erfuellen (die beiden stapeln nicht)
for _, x in ipairs({ { 13452, "Agility" }, { 250351, "Strength" }, { 250329, "Armor" }, { 250336, "Mana Regeneration" } }) do
  if NL.CONS[x[1]] and NL.CONS_GITEMS[x[2]] then table.insert(NL.CONS_GITEMS[x[2]], x[1]) end
end
-- 0.56.13: Feuer- und Zauberstein sind in WoW Forever Waffen-Aufwertungen, die zusaetzlich zum Oel wirken - falls das Spiel sie als
-- Buff zeigt, zaehlen sie so (sonst ueber die Waffe, siehe NL.ConsSlotMatch). Flaeschchen, Elixiere und Extras gehen vor.
for b, id in pairs(NL.CONS_VAURA) do if not NL.CONS_AURA[b] then NL.CONS_AURA[b] = id end end
table.sort(NL.CONS_COUNT)
NL.CONS_RAW = nil
-- 0.60.0: Items im Katalog ohne bekannten Buff (neu in WoW Forever, z. B. Warmed Rumsey Rum with Cream): der Buff ist der
-- Benutzen-Zauber des Items - sobald das Spiel die Item-Daten hat (beim Einloggen angefordert, dann GET_ITEM_INFO_RECEIVED)
NL.consNoBuff = {}
for id, c in pairs(NL.CONS) do if not c.b and (c.k == "F" or c.k == "E" or c.k == "J" or c.k == "S") then NL.consNoBuff[id] = true end end
function NL.ConsResolveBuffs(only)
  local left = 0
  for id in pairs(NL.consNoBuff) do
    local c, sid = NL.CONS[id], nil
    if not only or only == id then
      if C_Item and C_Item.GetItemSpell then local ok, _, s = pcall(C_Item.GetItemSpell, id); if ok then sid = tonumber(s) end end
      if not sid and GetItemSpell then local ok, _, s = pcall(GetItemSpell, id); if ok then sid = tonumber(s) end end
    end
    if sid and sid > 0 and c then
      c.b = sid
      NL.consNoBuff[id] = nil
      if c.k == "S" then NL.CONS_EAT[sid] = NL.CONS_EAT[sid] or id
      elseif not NL.CONS_AURA[sid] or id < NL.CONS_AURA[sid] then NL.CONS_AURA[sid] = id end
    else
      left = left + 1
      if not only and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    end
  end
  return left
end
do
  local f = CreateFrame("Frame")
  f:RegisterEvent("PLAYER_LOGIN")
  pcall(f.RegisterEvent, f, "GET_ITEM_INFO_RECEIVED")
  f:SetScript("OnEvent", function(self, ev, id)
    if ev == "GET_ITEM_INFO_RECEIVED" and not NL.consNoBuff[tonumber(id) or 0] then return end
    if NL.ConsResolveBuffs((ev == "GET_ITEM_INFO_RECEIVED") and tonumber(id) or nil) == 0 then self:UnregisterAllEvents() end
  end)
end
NL.CONS_PROF = {}
for i, p in ipairs(NL.CONS_PROFILES or {}) do
  p.o = i
  NL.CONS_PROF[p.key] = p
end
NL.CONS_CLASS_ORDER = { WARRIOR = 1, PALADIN = 2, HUNTER = 3, ROGUE = 4, PRIEST = 5, SHAMAN = 6, MAGE = 7, WARLOCK = 8, DRUID = 9 }
NL.CONS_ROLE_ORDER = { T = 1, H = 2, D = 3 }
-- Gruppen (wowsims) auf Deutsch
NL.CONS_GDE = {
  ["Critical Strike"] = "Kritische Treffer", ["Strength"] = "Stärke", ["Agility"] = "Beweglichkeit", ["Attack Power"] = "Angriffskraft",
  ["Spell Power"] = "Zaubermacht", ["Shadow Spell Power"] = "Schattenmacht", ["Fire Spell Power"] = "Feuermacht",
  ["Frost Spell Power"] = "Frostmacht", ["Nature Spell Power"] = "Naturmacht", ["Holy Spell Power"] = "Heiligmacht",
  ["Healing"] = "Heilung", ["Mana Regeneration"] = "Manaregeneration", ["Health"] = "Gesundheit", ["Armor"] = "Rüstung",
  ["Health Regeneration"] = "Gesundheitsregeneration", ["Intellect"] = "Intelligenz", ["Spirit"] = "Willenskraft",
  ["Stamina"] = "Ausdauer", ["Shadow Resistance"] = "Schattenwiderstand", ["Physical Damage"] = "Waffenschaden",
  ["Zanza"] = "Zanza", ["Rum"] = "Rum", ["Hit food"] = "Trefferessen",
}
NL.CONS_KIND = { F = "Fläschchen", E = "Elixier", S = "Essen", W = "Waffe", O = "Nebenhand", J = "Extra", A = "Munition" } -- (0.63.0: A)
-- Buffs vom Essen: alle, die in den Spieldaten von WoW Forever "Well Fed" heissen (0.62.11: vollstaendig), dazu die wenigen mit
-- eigenem Namen; ausserdem jeder Buff namens "Satt" / "Well Fed" und was NexLoot beim Essen lernt (nur, wenn er wie das Essen heisst)
NL.CONS_FOODAURA = {}
for _, id in ipairs({ 19705, 19706, 19708, 19709, 19710, 19711, 24799, 24870, 25694, 25941, 1225778, 1225779, 1225780, 1225782,
  1248406, 1248420, 1248421, 1248422, 1248688, 1249519, 1249520, 1249521, 1249523, 1249907, 1249926, 1249927, 1283082, 1294007,
  1302064, 1319310,
  18125, 18141, 18191, 18192, 18193, 18194, 22730, 23697, 25661 }) do NL.CONS_FOODAURA[id] = true end
NL.consSt, NL.consVis = {}, {} -- gemeldeter Stand je Spieler (CS) / sichtbare Buffs von Spielern ohne NexLoot (nur Offiziere)

local function Has(list, x)
  for _, v in ipairs(list or {}) do if v == x then return true end end
  return false
end
NL.ConsHas = Has
local function SpellName(id)
  if C_Spell and C_Spell.GetSpellName then
    local ok, n = pcall(C_Spell.GetSpellName, id)
    if ok and type(n) == "string" and n ~= "" then return n end
  end
  if C_Spell and C_Spell.GetSpellInfo then
    local ok, i = pcall(C_Spell.GetSpellInfo, id)
    if ok and type(i) == "table" and type(i.name) == "string" and i.name ~= "" then return i.name end
  end
  if GetSpellInfo then
    local ok, n = pcall(GetSpellInfo, id)
    if ok and type(n) == "string" and n ~= "" then return n end
  end
end
local function Count(id)
  local f = (C_Item and C_Item.GetItemCount) or GetItemCount
  if not f then return 0 end
  local ok, n = pcall(f, id)
  return ok and tonumber(Plain(n)) or 0
end

function NL.ConsDB()
  if not NexLootDB then return nil end
  local c = NexLootDB.cons
  if type(c) ~= "table" then
    c = {}
    NexLootDB.cons = c
  end
  if type(c.req) ~= "table" then c.req = {} end
  if type(c.sess) ~= "table" then c.sess = {} end
  if type(c.learn) ~= "table" then c.learn = {} end
  -- falsch gelernte Essen-Buffs einmal vergessen (0.62.9: fremde Buffs; 0.62.11: auch eigene, z. B. Seelenstaerke des Priesters)
  if not c.v6211 then c.v6211 = true; c.v629 = true; c.learn = {} end
  if type(c.stock) ~= "table" then c.stock = {} end -- 0.56.2
  if type(c.warn) ~= "number" or c.warn < 0 or c.warn > 60 then c.warn = 5 end
  if not c.v563 then -- 0.56.3: Rollen aus den Elixier-Plaetzen gespeicherter Listen in eigene Plaetze
    c.v563 = true
    NL.ConsSplitScrolls(c.req)
    NL.ConsJujuGroups(c.req)
  end
  return c
end
-- 0.56.3: Rollen stapeln mit Elixieren. Ein gespeicherter Elixier-Platz mit Rollen darin wird geteilt: die Elixiere bleiben
-- (Pflicht wie vorher), die Rollen bekommen einen eigenen Platz dahinter (optional). Nur Rollen: der Platz wird der Rollen-Platz.
local function IsScroll(id)
  local x = NL.CONS[id]
  return x and type(x.g) == "string" and x.g:find("^Scroll ") ~= nil
end
function NL.ConsSplitScrolls(req)
  for _, r in pairs(type(req) == "table" and req or {}) do
    local sl = type(r) == "table" and r.slots
    if type(sl) == "table" then
      local i = 1
      while i <= #sl do
        local s = sl[i]
        local step = 1
        if type(s) == "table" and s.k == "E" and type(s.g) == "string" and not s.g:find("^Scroll ") and type(s.i) == "table" then
          local keep, sc = {}, {}
          for _, id in ipairs(s.i) do
            if IsScroll(id) then sc[#sc + 1] = id else keep[#keep + 1] = id end
          end
          if #sc > 0 then
            local sg = NL.CONS[sc[1]].g
            local has = false
            for _, t in ipairs(sl) do if type(t) == "table" and t.g == sg then has = true end end
            if #keep == 0 then
              if has then
                table.remove(sl, i)
                step = 0
              else
                s.g, s.i, s.p = sg, sc, sc[1]
              end
            else
              s.i = keep
              if IsScroll(s.p) then s.p = keep[1] end
              if not has then
                table.insert(sl, i + 1, { k = "E", g = sg, p = sc[1], i = sc, on = false })
                step = 2
              end
            end
          end
        end
        i = i + step
      end
    end
  end
end
-- 0.56.3: Juju Power, Juju Might, Moorwurzel einzeln in gespeicherten Listen -> wie in der Vorlage ein Platz ihrer Gruppe (nach
-- Wowhead: Staerke, Angriffskraft, Waffenschaden - eins davon reicht). Gibt es den Platz der Gruppe schon, zaehlt das Juju dort mit.
function NL.ConsJujuGroups(req)
  for _, r in pairs(type(req) == "table" and req or {}) do
    local sl = type(r) == "table" and r.slots
    if type(sl) == "table" then
      local i = 1
      while i <= #sl do
        local s, step = sl[i], 1
        local id = type(s) == "table" and s.k == "J" and not s.g and type(s.i) == "table" and #s.i == 1 and s.i[1]
        local x = id and NL.CONS[id]
        local g = x and x.g
        if type(g) == "string" and g ~= "Zanza" and g ~= "Rum" and not g:find("^Scroll ") then
          local into
          for _, t in ipairs(sl) do
            if t ~= s and type(t) == "table" and type(t.g) == "string" then
              for part in t.g:gmatch("[^+]+") do if part == g then into = t end end
            end
          end
          if into then
            if type(into.i) == "table" and #into.i > 0 and not Has(into.i, id) then into.i[#into.i + 1] = id end
            if s.on then into.on = true end
            table.remove(sl, i)
            step = 0
          else
            s.g = g
            local more = {}
            for _, y in ipairs(NL.CONS_GITEMS[g] or {}) do
              local cy = NL.CONS[y]
              if y ~= id and cy and cy.l >= x.l - 15 then more[#more + 1] = y end
            end
            table.sort(more, function(a, b) if NL.CONS[a].l ~= NL.CONS[b].l then return NL.CONS[a].l > NL.CONS[b].l end return a < b end)
            for _, y in ipairs(more) do s.i[#s.i + 1] = y end
          end
        end
        i = i + step
      end
    end
  end
end
function NL.ConsName(id)
  local n = GetInfo and Plain((GetInfo(id)))
  if type(n) == "string" and n ~= "" then return n end
  if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
  local c = NL.CONS[id]
  return c and c.n or ("Item " .. tostring(id))
end
function NL.ConsIcon(id)
  local ok, i = pcall(GetIcon or function() end, id)
  return (ok and i) or 134400
end
function NL.ConsGroupName(g)
  local out = {}
  for part in tostring(g or ""):gmatch("[^+]+") do
    part = (part:gsub("^Scroll ", ""))
    out[#out + 1] = (NL.lang == "en") and part or (NL.CONS_GDE[part] or part)
  end
  return table.concat(out, " / ")
end
-- 0.56.3: Rollen heissen wie die Items im Spiel (ohne Rang)
NL.CONS_SCROLL = { Strength = { "Rolle der Stärke", "Scroll of Strength" }, Agility = { "Rolle der Beweglichkeit", "Scroll of Agility" },
  Intellect = { "Rolle der Intelligenz", "Scroll of Intellect" }, Spirit = { "Rolle der Willenskraft", "Scroll of Spirit" },
  Stamina = { "Rolle der Ausdauer", "Scroll of Stamina" }, Armor = { "Rolle des Schutzes", "Scroll of Protection" } }
function NL.ConsScrollName(g)
  local b = (tostring(g or ""):gsub("^Scroll ", ""))
  local x = NL.CONS_SCROLL[b]
  if x then return (NL.lang == "en") and x[2] or x[1] end
  return ((NL.lang == "en") and "Scroll: " or "Rolle: ") .. NL.ConsGroupName(b)
end
-- Name eines Platzes der Pflichtliste: "Fläschchen", "Elixier: Heilung", "Juju Power", "Zanza"
function NL.ConsSlotName(s)
  if type(s.n) == "string" and s.n ~= "" then return s.n end -- 0.56.6: eigener Name (0.56.13: jeder Platz darf einen haben)
  return NL.ConsSlotAutoName(s)
end
-- 0.56.13: der Name ohne eigenen Namen - aus Art und Gruppe (wie in der Vorlage)
function NL.ConsSlotAutoName(s)
  if s.k == "E" and s.g and s.g:find("^Scroll ") then return NL.ConsScrollName(s.g) end -- 0.56.3
  if s.k == "E" and s.g then return T("Elixier: %s", NL.ConsGroupName(s.g)) end
  if s.k == "J" then
    if s.g then return NL.ConsGroupName(s.g) end
    return NL.ConsName(s.p)
  end
  return T(NL.CONS_KIND[s.k] or tostring(s.k))
end
-- kurz fuers Fluestern: "Fläschchen", "Heilung", "Essen", "Juju Power"
function NL.ConsSlotShort(s)
  if type(s.n) == "string" and s.n ~= "" then return s.n end -- 0.56.13: umbenannt
  if s.k == "E" and s.g and not s.g:find("^Scroll ") then return NL.ConsGroupName(s.g) end
  return NL.ConsSlotName(s)
end
function NL.ConsProfName(key, cls)
  local p = NL.CONS_PROF[key or ""]
  if not p then return T("unbekannt") end
  local c = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[p.c] or p.c
  local s = (NL.lang == "en") and p.en or p.de
  if s == c or NL.PURE_DPS[p.c] then return c end
  if cls == false then return s end
  return format("%s (%s)", c, s)
end

---------------------------------------------------------------
-- Pflichtliste: eigene (NexLootDB.cons.req) oder die Vorlage aus ConsData.lua
---------------------------------------------------------------
local function CopySlot(s)
  local i, c = {}, nil
  for k, v in ipairs(s.i or {}) do i[k] = v end
  if s.c then c = {}; for k, v in ipairs(s.c) do c[k] = v end end
  return { k = s.k, g = s.g, p = s.p, i = i, on = s.on and true or false, n = s.n, own = s.own, c = c }
end
-- 0.60.4: Stand der Pflichtliste eines Profils (Zeit der letzten Aenderung; Vorlage: 0)
function NL.ConsReqVer(key)
  local db = NL.ConsDB()
  local r = db and db.req[key or ""]
  return (type(r) == "table" and tonumber(r.at)) or 0
end
function NL.ConsReq(key)
  local db = NL.ConsDB()
  local r = db and db.req[key or ""]
  if type(r) == "table" and type(r.slots) == "table" then return r.slots, true end
  local p = NL.CONS_PROF[key or ""]
  return p and p.slots or {}, false
end
function NL.ConsEditReq(key)
  local db = NL.ConsDB()
  if not (db and NL.CONS_PROF[key or ""]) then return nil end
  local r = db.req[key]
  if not (type(r) == "table" and type(r.slots) == "table") then
    local sl = {}
    for i, s in ipairs(NL.CONS_PROF[key].slots) do sl[i] = CopySlot(s) end
    r = { slots = sl }
    db.req[key] = r
  end
  r.at, r.by = NL.Now(), ME -- 0.56.9: Zeit des Servers (gleich fuer alle) und wer - die Liste geht an alle
  NL.ConsShareMark(key)
  return r.slots
end
-- 0.56.9: zurueck zur Vorlage = Eintrag ohne Plaetze, aber mit Zeit (damit es auch bei allen anderen zurueckgeht)
function NL.ConsResetReq(key)
  local db = NL.ConsDB()
  if not db then return end
  local keys = {}
  if key then keys[1] = key else for k in pairs(db.req) do keys[#keys + 1] = k end end
  for _, k in ipairs(keys) do
    db.req[k] = { at = NL.Now(), by = ME }
    NL.ConsShareMark(k)
  end
end
-- Wer hat die Liste dieser Spec zuletzt eingestellt? by, at (nil = nie geaendert)
function NL.ConsReqFrom(key)
  local db = NL.ConsDB()
  local r = db and db.req[key or ""]
  if type(r) == "table" and tonumber(r.at) then return r.by, tonumber(r.at) end
end
function NL.ConsFromText(key) -- "von Izag, 09.12. 08:40" oder nil
  local by, at = NL.ConsReqFrom(key)
  if not at then return nil end
  return T("von %s, %s", by and (by:match("^[^-]+") or by) or "?", date("%d.%m. %H:%M", at))
end

---------------------------------------------------------------
-- 0.56.9: Pflichtliste fuer alle. Stellt ein Offizier sie ein, geht jede geaenderte Spec an die Gruppe und die Gilde (4 s nach
-- der letzten Aenderung); alle mit NexLoot uebernehmen sie, wenn sie neuer ist als ihre (je Spec, Zeit des Servers) - auch die
-- anderen Offiziere. Angenommen wird nur von Offizieren (wie beim Datenbank-Abgleich). Offiziere schicken die Liste ausserdem,
-- wenn sie in einen Raid kommen oder jemand dazukommt (hoechstens alle 2 Min.), und einmal nach dem Einloggen an die Gilde.
-- Nachricht: "CPL	<Klasse:Spec>	<Zeit>	<von>	<Teil>	<Teile>	<Text>", 0 Teile = Vorlage. Text: Plaetze mit "~" getrennt,
-- je Platz k^g^p^Pflicht^eigene^Name^Items^alle Items (Items mit Kommas).
---------------------------------------------------------------
NL.consShare = { dirty = {}, parts = {}, seen = {}, last = 0, said = {} }
local function Fields(str, sep) local t = {} for x in (str .. sep):gmatch("(.-)" .. sep:gsub("%p", "%%%0")) do t[#t + 1] = x end return t end
local function SlotStr(s)
  local n = (type(s.n) == "string") and s.n:gsub("[~%^,\t|]", " ") or ""
  return table.concat({ s.k or "", s.g or "", s.p and tostring(s.p) or "", s.on and "1" or "0", s.own and "1" or "0", n,
    table.concat(s.i or {}, ","), s.own and table.concat(s.c or {}, ",") or "" }, "^")
end
local function Ids(x)
  local t = {}
  for v in (x or ""):gmatch("%d+") do if #t < 60 then t[#t + 1] = tonumber(v) end end
  return t
end
local function ParseList(text)
  local slots = {}
  for _, str in ipairs(Fields(text, "~")) do
    local f = Fields(str, "^")
    if not ((f[1] or ""):match("^[EJFSWOA]$") and #f >= 8) or #slots >= 40 then return nil end
    local s = { k = f[1], g = (f[2] ~= "" and f[2]:sub(1, 60)) or nil, p = tonumber(f[3]), on = f[4] == "1", i = Ids(f[7]) }
    if f[5] == "1" then s.own, s.c = true, Ids(f[8]) end
    if f[6] ~= "" then s.n = NL.Utf8Cut(f[6], 60) end -- (0.62.11: ein Umlaut am Ende bleibt - "Menü" kam als "Men" an)
    slots[#slots + 1] = s
  end
  return slots
end
NL.ConsShareParse = ParseList
local function ShareMsgs(key)
  local db = NL.ConsDB()
  local r = db and db.req[key]
  if not (type(r) == "table" and tonumber(r.at) and NL.CONS_PROF[key]) then return nil end
  local head = format("CPL\t%s\t%d\t%s", key, r.at, r.by or ME)
  if type(r.slots) ~= "table" then return { head .. "\t1\t0\t" } end -- Vorlage
  local all = {}
  for i, s in ipairs(r.slots) do all[i] = SlotStr(s) end
  local text, parts, i = table.concat(all, "~"), {}, 1
  while i <= #text do -- je Nachricht hoechstens 160 Bytes Text (WoW: 255 je Nachricht), nicht mitten in einem Zeichen trennen
    local j = math.min(#text, i + 159)
    while j < #text and j > i and text:byte(j + 1) >= 128 and text:byte(j + 1) < 192 do j = j - 1 end
    parts[#parts + 1] = text:sub(i, j)
    i = j + 1
  end
  if #parts == 0 then parts[1] = "" end
  local msgs = {}
  for n, p in ipairs(parts) do msgs[n] = format("%s\t%d\t%d\t%s", head, n, #parts, p) end
  return msgs
end
local function Unqueue(key) -- noch nicht gesendete Teile einer aelteren Fassung dieser Spec weglassen
  local pre = "CPL\t" .. key .. "\t"
  for i = #lowQueue, 1, -1 do
    local m = lowQueue[i]
    if m.tries == 0 and m.msg:sub(1, #pre) == pre then table.remove(lowQueue, i) end
  end
end
-- keys: Liste der Specs; ch: "GROUP" = nur Gruppe, "GUILD" = nur Gilde, nil = beide. Gibt die Zahl der Nachrichten zurueck.
function NL.ConsShareSend(keys, ch)
  if not (NexLootDB and CanEditDB(ME)) or TEST.on then return 0 end
  local grp, gld = (ch ~= "GUILD") and GroupChannel() ~= nil, (ch ~= "GROUP") and IsInGuild and IsInGuild()
  if not (grp or gld) then return 0 end
  local n = 0
  for _, key in ipairs(keys) do
    local msgs = ShareMsgs(key)
    if msgs then
      if not ch then Unqueue(key) end
      for _, m in ipairs(msgs) do
        if grp then Send(m, true) end
        if gld then Send(m, true, "GUILD") end
        n = n + 1
      end
      local _, at = NL.ConsReqFrom(key)
      NL.consShare.seen[key] = { at = at or 0, t = GetTime() }
    end
  end
  return n
end
-- alle Specs mit eigener Liste oder Zeit (auch Vorlage); ohne force nicht, was ein anderer Offizier seit since (Standard: 2 Min.)
-- schon geschickt hat
function NL.ConsShareAll(ch, force, since)
  local db = NL.ConsDB()
  if not db then return 0 end
  local keys = {}
  since = since or (GetTime() - 120)
  for k, r in pairs(db.req) do
    if type(r) == "table" and tonumber(r.at) and NL.CONS_PROF[k] then
      local seen = NL.consShare.seen[k]
      if force or not (seen and seen.at >= r.at and seen.t >= since) then keys[#keys + 1] = k end
    end
  end
  table.sort(keys)
  return NL.ConsShareSend(keys, ch)
end
-- geaendert: 4 s nach der letzten Aenderung an Gruppe und Gilde (nur Offiziere)
local function Flush()
  local s = NL.consShare
  local wait = 4 - (GetTime() - s.last)
  if wait > 0 then C_Timer.After(wait + 0.05, Flush) return end
  s.timer = nil
  local keys = {}
  for k in pairs(s.dirty) do keys[#keys + 1] = k end
  wipe(s.dirty)
  table.sort(keys)
  NL.ConsShareSend(keys)
end
function NL.ConsShareMark(key)
  if not (NexLootDB and key and CanEditDB(ME)) then return end
  local s = NL.consShare
  s.dirty[key], s.last = true, GetTime()
  if not s.timer then
    s.timer = true
    C_Timer.After(4, Flush)
  end
end
-- Knopf "An alle senden": deine ganze Liste (alle Specs, auch Vorlagen) bekommt jetzt die Zeit und geht an Gruppe und Gilde -
-- damit wird sie die von allen, auch die der anderen Offiziere
function NL.ConsShareNow()
  local db = NL.ConsDB()
  if not (db and CanEditDB(ME)) or TEST.on then return 0 end
  local now = NL.Now()
  for k in pairs(NL.CONS_PROF) do
    local r = db.req[k]
    if type(r) == "table" then r.at, r.by = now, ME else db.req[k] = { at = now, by = ME } end
  end
  return NL.ConsShareAll(nil, true)
end
function NL.ConsOnShare(who, mine, msg)
  if mine then return end
  local _, key, at, by, i, n, part = strsplit("\t", msg, 7)
  at, i, n = tonumber(at), tonumber(i), tonumber(n)
  if not (key and NL.CONS_PROF[key] and at and i and n and n >= 0 and n <= 40 and (n == 0 or (i >= 1 and i <= n))) then return end
  if at > NL.Now() + 600 or not CanEditDB(who) then return end -- nur von Offizieren; nicht aus der Zukunft
  local db = NL.ConsDB()
  if not db then return end
  local s = NL.consShare
  for id, b in pairs(s.parts) do if GetTime() - b.t > 120 then s.parts[id] = nil end end -- (unvollstaendig liegengeblieben)
  local cur = db.req[key]
  local curAt = (type(cur) == "table" and tonumber(cur.at)) or 0
  if at >= curAt then s.seen[key] = { at = at, t = GetTime() } end -- (ein anderer Offizier schickt sie gerade)
  if at <= curAt then return end
  local slots = false
  if n > 0 then
    local id = who .. "\t" .. key .. "\t" .. at
    local b = s.parts[id]
    if not b then b = { n = n, got = 0, p = {}, t = GetTime() }; s.parts[id] = b end
    if b.n ~= n then return end
    if not b.p[i] then b.p[i], b.got = part or "", b.got + 1 end
    if b.got < b.n then return end
    s.parts[id] = nil
    slots = ParseList(table.concat(b.p, "", 1, b.n))
    if not slots then return end
  end
  by = (by and by ~= "") and by or who
  db.req[key] = slots and { slots = slots, at = at, by = by } or { at = at, by = by }
  if key == NL.ConsMyProfile() and GetTime() - (s.said[key] or -1000) > 300 then -- (nicht bei jeder Aenderung)
    s.said[key] = GetTime()
    say(T("Pflichtliste für %s kommt jetzt von %s.", NL.ConsProfName(key), by:match("^[^-]+") or by))
  end
  if NL.RefreshConsList then NL.RefreshConsList() end
  if NL.RefreshCons then NL.RefreshCons() end
  if NL.RefreshOptions then NL.RefreshOptions() end
end
NL.ANY_MSG = NL.ANY_MSG or {}
NL.ANY_MSG.CPL = function(who, mine, msg) NL.ConsOnShare(who, mine, msg) end
-- 0.56.11: Pflichtliste aus der Webapp. Die Companion-App eines Offiziers (ab 1.16) schreibt Specs, die in der Webapp neuer
-- sind, in WebData.lua (cons = { [Klasse:Spec] = { at, by, slots } }, ohne slots = Vorlage). Beim Laden uebernommen, wenn
-- neuer als unsere; die Plaetze werden geprueft wie beim Empfang. Danach gehen sie wie jede Aenderung an alle: 45 s nach dem
-- Einloggen die ganze Liste an die Gilde (s. u.), 50 s danach diese Specs noch einmal an Gruppe und Gilde.
local function WebIds(x)
  local t = {}
  for _, v in ipairs(type(x) == "table" and x or {}) do
    v = tonumber(v)
    if v and v > 0 and v < 1e9 and #t < 60 then t[#t + 1] = math.floor(v) end
  end
  return t
end
local function WebSlots(list) -- nil = ungueltig
  if type(list) ~= "table" then return nil end
  local out = {}
  for _, s in ipairs(list) do
    if type(s) ~= "table" or #out >= 40 then return nil end
    local k = type(s.k) == "string" and s.k:match("^[EJFSWOA]$")
    if not k then return nil end
    local c = { k = k, p = tonumber(s.p), on = s.on == true, i = WebIds(s.i) }
    if type(s.g) == "string" and s.g ~= "" and #s.g <= 60 and not s.g:find("[~%^,|%c]") then c.g = s.g end
    if s.own == true then c.own, c.c = true, WebIds(s.c) end
    if type(s.n) == "string" then
      local n = strtrim((s.n:gsub("[~%^,|%c]", " ")))
      if n ~= "" then c.n = NL.Utf8Cut(n, 60) end
    end
    out[#out + 1] = c
  end
  return out
end
NL.ConsWebSlots = WebSlots
function NL.ApplyWebCons(wc)
  local db = type(wc) == "table" and NL.ConsDB()
  if not db then return 0 end
  local keys, lim = {}, NL.Now() + 600
  for key, x in pairs(wc) do
    local at = type(x) == "table" and tonumber(x.at)
    local cur = db.req[key]
    local curAt = (type(cur) == "table" and tonumber(cur.at)) or 0
    if NL.CONS_PROF[key] and at and at > curAt and at <= lim then
      local slots = (x.slots ~= nil) and WebSlots(x.slots) or nil
      if x.slots == nil or slots then
        local by = (type(x.by) == "string" and strtrim(x.by) ~= "") and NL.Utf8Cut(strtrim(x.by), 60) or "Webapp"
        db.req[key] = slots and { slots = slots, at = at, by = by } or { at = at, by = by }
        keys[#keys + 1] = key
      end
    end
  end
  table.sort(keys)
  NL.consWeb = keys
  if #keys == 0 then return 0 end
  C_Timer.After(12, function() -- (im Chat erst, wenn er da ist)
    local names = {}
    for i, k in ipairs(keys) do if i <= 4 then names[#names + 1] = NL.ConsProfName(k) end end
    if #keys > 4 then names[#names + 1] = T("+%d weitere", #keys - 4) end
    say(T("Pflichtliste aus der Webapp übernommen: %s.", table.concat(names, ", ")))
  end)
  C_Timer.After(50, function() if NexLootDB and CanEditDB(ME) then NL.ConsShareSend(keys) end end)
  return #keys
end
do -- Offiziere: im Raid, wenn jemand Neues dazukommt (8 s danach, weitere Offiziere je 30 s spaeter, hoechstens jede Minute; was ein
   -- anderer Offizier seitdem schon geschickt hat, nicht noch einmal), und einmal nach dem Einloggen an die Gilde
  local f, lastGroup, pending, lastNew, loginDone, known = CreateFrame("Frame"), -1000, false, 0, false, {}
  local function NewMember() -- jemand im Raid, der vorher nicht da war?
    local cur, new = {}, false
    for i = 1, (GetNumGroupMembers and GetNumGroupMembers()) or 0 do
      local n = GetRaidRosterInfo(i)
      n = n and (Canon(n) or n)
      if n then
        cur[n] = true
        if not known[n] then new = true end
      end
    end
    known = cur
    return new
  end
  local function MyTurn() -- Offiziere im Raid nacheinander (alphabetisch, 30 s Abstand): der naechste sieht, was schon kam
    local offs = {}
    for i = 1, (GetNumGroupMembers and GetNumGroupMembers()) or 0 do
      local n, _, _, _, _, _, _, online = GetRaidRosterInfo(i)
      n = n and (Canon(n) or n)
      if n and online ~= false and CanEditDB(n) then offs[#offs + 1] = n end
    end
    table.sort(offs)
    for i, n in ipairs(offs) do if n == ME then return i - 1 end end
    return 0
  end
  f:RegisterEvent("GROUP_ROSTER_UPDATE")
  f:RegisterEvent("PLAYER_ENTERING_WORLD")
  f:SetScript("OnEvent", function(_, ev)
    if not NexLootDB then return end
    if ev == "PLAYER_ENTERING_WORLD" and not loginDone then -- (0.56.11: auch wenn der Rang beim Einloggen noch nicht bekannt ist)
      loginDone = true
      C_Timer.After(45, function() if NexLootDB and CanEditDB(ME) then NL.ConsShareAll("GUILD") end end)
    end
    if not CanEditDB(ME) then return end
    if not (IsInRaid and IsInRaid()) then known = {} return end
    if not NewMember() then return end
    lastNew = GetTime()
    if pending then return end
    pending = true
    C_Timer.After(math.max(8 + MyTurn() * 30 + math.random() * 4, lastGroup + 60 - GetTime()), function()
      pending = false
      if IsInRaid() and CanEditDB(ME) then
        lastGroup = GetTime()
        NL.ConsShareAll("GROUP", false, lastNew)
      end
    end)
  end)
end
-- 0.56.6: eigene Kategorie (s.own, Name s.n, alle je hinzugefuegten Items s.c, davon zaehlen s.i): lauter Elixiere = Spalte
-- Elixiere, sonst Extras. Leer zaehlt sie nicht (siehe ConsEval).
-- 0.56.13: own haben auch Plaetze der Vorlage, aus denen ein Item herausgenommen wurde (mit Gruppe oder Flaeschchen) - die
-- behalten ihre Art. Eigene Kategorie = own ohne Gruppe, Elixier oder Extra.
function NL.ConsCustom(s)
  return (s and s.own and not s.g and (s.k == "E" or s.k == "J")) and true or false
end
-- Items ganz herausnehmen: in eigenen Kategorien und Plaetzen mit Flaeschchen, Elixieren, Extras - 0.56.14: bei Essen, Waffe und
-- Nebenhand, wenn dort bestimmte festgelegt sind (sonst zaehlt jedes)
function NL.ConsCanRemove(s)
  if not s then return false end
  if s.k == "S" or s.k == "W" or s.k == "O" then return #(s.i or {}) > 0 end
  return (s.k == "E" or s.k == "J" or s.k == "F" or s.k == "A")
end
local function OwnKind(s)
  if not NL.ConsCustom(s) then return end -- (0.56.13: Plaetze der Vorlage behalten ihre Art)
  local e = #(s.c or {}) > 0
  for _, id in ipairs(s.c or {}) do if not (NL.CONS[id] and NL.CONS[id].k == "E") then e = false end end
  s.k = e and "E" or "J"
end
-- passt ein Item der Art k in den Platz s? (Elixiere/Extras/eigene: alles mit Buff; Flaeschchen, Essen, Waffe: nur ihre Art)
-- 0.56.13: in Elixiere/Extras/eigene auch Steine und Oele (z. B. Feuerstein: in WoW Forever zusaetzlich zum Zauberoel)
local function Fits(s, k)
  if s.k == "S" then return k == "S" end
  if s.k == "W" or s.k == "O" then return k == "W" end
  if s.k == "F" then return k == "F" end
  if s.k == "A" then return k == "A" end -- 0.63.0
  return k == "E" or k == "J" or k == "F" or k == "W"
end
-- 0.56.14: Essen, Waffe, Nebenhand, wo jedes zaehlt: ein Item dazu = festlegen ("fest") - dann zaehlen nur noch die Items der
-- Zeile (was vorher als Beispiel dort stand, bleibt dabei). Flaeschchen: alle stehen schon in der Zeile ("schon").
-- 0.58.1: Essen zaehlt immer jedes - die Items der Zeile sind dort der Vorschlag (Bereitschaftscheck: "Essen").
local function Into(sl, idx, id, auto)
  local s = sl[idx]
  local fix = #s.i == 0 and not s.own and (s.k == "S" or s.k == "W" or s.k == "O")
  local any = #s.i == 0 and not s.own and s.k == "F" -- (jedes zaehlt)
  local how = (any or Has(s.i, id)) and "schon" or "dazu"
  if fix then
    if s.p and s.p ~= id and NL.CONS[s.p] then s.i[#s.i + 1] = s.p end
    how = "fest"
  end
  if how ~= "schon" then s.i[#s.i + 1] = id end
  if s.own then
    s.c = s.c or {}
    if not Has(s.c, id) then s.c[#s.c + 1] = id end
    if not s.p then s.p = id end
    OwnKind(s)
  end
  local wasOn = s.on
  if auto then s.on = true end
  return true, s, idx, how, auto and not wasOn
end
-- Item zur Pflichtliste ("Dazu"). idx = Ziel-Platz (0.56.6: Auswahl "in:"); ohne: automatisch - Elixier oder Extra mit Gruppe in
-- den Platz seiner Gruppe (0.56.6: Elixier oder Extra, z. B. Elixier der Riesen zu Juju Power), Extra ohne Gruppe in seinen Platz,
-- Flaeschchen/Essen/Waffe in den Platz der Art; gibt es keinen: neuer Platz. Automatisch wird der Platz Pflicht.
-- Ergebnis: true, Platz, Index, "neu"/"dazu"/"schon", jetzt Pflicht - oder false, Grund ("unbekannt", "gezaehlt", "passt", "keine"), Platz
function NL.ConsAddItem(key, id, idx)
  local c = NL.CONS[id or 0]
  if not c then return false, "unbekannt" end
  if c.k == "P" or c.k == "X" or c.k == "C" then return false, "gezaehlt" end
  local sl = NL.ConsEditReq(key)
  if not sl then return false, "keine" end
  local k = c.k
  if k == "V" then k = "W" end
  if k == "A" and NL.CONS_PROF[key or ""] and NL.CONS_PROF[key].c ~= "HUNTER" then return false, "jaeger" end -- 0.63.0
  if idx then
    if not sl[idx] then return false, "keine" end
    if not Fits(sl[idx], k) then return false, "passt", sl[idx] end
    return Into(sl, idx, id, false)
  end
  if k == "E" or (k == "J" and c.g) then
    for i, s in ipairs(sl) do
      if (s.k == "E" or s.k == "J") and s.g then -- (0.56.13: auch mit eigener Item-Liste; eigene Kategorien haben keine Gruppe)
        for part in s.g:gmatch("[^+]+") do
          if part == c.g then return Into(sl, i, id, true) end
        end
      end
    end
    for i, s in ipairs(sl) do if (s.k == "E" or s.k == "J") and Has(s.i, id) then return Into(sl, i, id, true) end end
    local s = { k = k, g = c.g, p = id, i = {}, on = true }
    for _, x in ipairs(NL.CONS_GITEMS[c.g] or {}) do
      local cx = NL.CONS[x]
      if x == id or (cx and cx.l >= c.l - 15) then s.i[#s.i + 1] = x end
    end
    table.sort(s.i, function(a, b) if a == id or b == id then return a == id end return a < b end)
    sl[#sl + 1] = s
    return true, s, #sl, "neu", false
  end
  if k == "J" then
    for i, s in ipairs(sl) do if (s.k == "J" or s.k == "E") and Has(s.i, id) then return Into(sl, i, id, true) end end
    local s = { k = "J", p = id, i = { id }, on = true }
    sl[#sl + 1] = s
    return true, s, #sl, "neu", false
  end
  for i, s in ipairs(sl) do
    if s.k == k and not NL.ConsCustom(s) then return Into(sl, i, id, true) end
  end
  local s = { k = k, p = id, i = {}, on = true }
  if k == "A" then s.i, s.own, s.c = { id }, true, { id } end -- 0.63.0: Munition - es zaehlt nur, was hier steht
  sl[#sl + 1] = s
  return true, s, #sl, "neu", false
end
-- 0.56.6: eigene Kategorie anlegen (Pflicht; solange sie leer ist, zaehlt sie nicht), umbenennen, ein Item ganz herausnehmen
function NL.ConsNewCategory(key, name)
  local sl = NL.ConsEditReq(key)
  if not sl then return nil end
  sl[#sl + 1] = { k = "J", n = name or T("Neue Kategorie"), own = true, i = {}, c = {}, on = true }
  return #sl
end
-- 0.56.13: jeden Platz umbenennen; leer (oder der Name der Vorlage) = wieder der Name der Vorlage. Eine eigene Kategorie braucht
-- einen Namen. Unveraendert: nichts (die Spec gilt dann nicht als geaendert).
function NL.ConsRenameSlot(key, idx, name)
  local cur = NL.ConsReq(key)[idx]
  if not cur then return false end
  name = strtrim(tostring(name or ""))
  local custom = NL.ConsCustom(cur)
  if name == "" and custom then return false end
  local n = (name ~= "") and NL.Utf8Cut(name, 40) or nil
  if n and not custom and n == NL.ConsSlotAutoName(cur) then n = nil end
  if n == ((type(cur.n) == "string" and cur.n ~= "") and cur.n or nil) then return false end
  local sl = NL.ConsEditReq(key)
  local s = sl and sl[idx]
  if not s then return false end
  s.n = n
  return true
end
-- 0.56.7: Platz verschieben (Pflichtliste, Zeile ziehen): from -> to, die anderen ruecken nach. Die Reihenfolge gilt auch im
-- Fenster Consumables (dort Pflicht zuerst, sonst wie in der Liste).
function NL.ConsMoveSlot(key, from, to)
  local sl = NL.ConsEditReq(key)
  if not (sl and sl[from] and sl[to]) or from == to then return false end
  table.insert(sl, to, table.remove(sl, from))
  return true
end
-- 0.56.13: auch aus Plaetzen der Vorlage (Flaeschchen, Elixiere, Extras): der Platz bekommt seine eigene Item-Liste - was er
-- bisher zeigte, ohne dieses Item (zaehlte jedes Flaeschchen, zaehlen jetzt alle gezeigten). Dort muss eins zaehlen (sonst den
-- Platz mit x entfernen) - eine eigene Kategorie darf leer werden (zaehlt dann nicht). Ergebnis: true oder false, "letztes"
function NL.ConsRemoveItem(key, idx, id)
  local cur = NL.ConsReq(key)[idx]
  if not (cur and NL.ConsCanRemove(cur)) then return false end
  if cur.k == "S" or cur.k == "W" or cur.k == "O" then -- 0.56.14: Festgelegtes heraus; keins mehr = wieder jedes (true, "jedes")
    if not Has(cur.i, id) then return false end
    local sl = NL.ConsEditReq(key)
    local s = sl and sl[idx]
    if not s then return false end
    for j = #s.i, 1, -1 do if s.i[j] == id then table.remove(s.i, j) end end
    if s.c then for j = #s.c, 1, -1 do if s.c[j] == id then table.remove(s.c, j) end end end
    return true, (#s.i == 0) and "jedes" or nil
  end
  local cands = NL.ConsSlotCands(key, cur)
  if not Has(cands, id) then return false end
  if not NL.ConsCustom(cur) then
    local left = 0
    for _, x in ipairs((#(cur.i or {}) == 0) and cands or cur.i) do if x ~= id then left = left + 1 end end
    if left == 0 then return false, "letztes" end
  end
  local sl = NL.ConsEditReq(key)
  local s = sl and sl[idx]
  if not s then return false end
  if not s.own then -- aus der Vorlage: eigene Item-Liste
    s.own, s.c = true, {}
    for _, x in ipairs(cands) do s.c[#s.c + 1] = x end
    if #s.i == 0 then for _, x in ipairs(cands) do s.i[#s.i + 1] = x end end
  end
  for _, t in ipairs({ s.i, s.c or {} }) do
    for j = #t, 1, -1 do if t[j] == id then table.remove(t, j) end end
  end
  if s.p == id then s.p = s.i[1] or (s.c and s.c[1]) end
  OwnKind(s)
  return true
end

-- 0.56.4: Kandidaten eines Platzes (fuer raus/rein in der Pflichtliste): was die Vorlage dort erlaubt und was gerade drin ist,
-- dazu die Items der Gruppe ab 15 Stufen unter dem besten. Flaeschchen: alle (das der Vorlage zuerst). Sonst nur, was drin ist.
local function ByLvl(a, b)
  local la, lb = NL.CONS[a].l or 0, NL.CONS[b].l or 0
  if la ~= lb then return la > lb end
  return a < b
end
function NL.ConsSlotCands(key, s)
  local out, seen = {}, {}
  local function add(id) if id and NL.CONS[id] and not seen[id] then seen[id] = true; out[#out + 1] = id end end
  if s.own then -- 0.56.6: eigene Kategorie - was hinzugefuegt wurde
    for _, id in ipairs(s.c or {}) do add(id) end
    for _, id in ipairs(s.i or {}) do add(id) end
    return out
  end
  if s.k == "F" then
    add(s.p)
    local fl = {}
    for id, c in pairs(NL.CONS) do if c.k == "F" then fl[#fl + 1] = id end end
    table.sort(fl, ByLvl)
    for _, id in ipairs(fl) do add(id) end
    return out
  end
  if not s.g then
    for _, id in ipairs(s.i or {}) do add(id) end
    if #out == 0 then add(s.p) end
    return out
  end
  local p = NL.CONS_PROF[key or ""]
  for _, t in ipairs(p and p.slots or {}) do
    if t.k == s.k and t.g == s.g then for _, id in ipairs(t.i) do add(id) end end
  end
  for _, id in ipairs(s.i or {}) do add(id) end
  local best = 0
  for _, id in ipairs(out) do best = math.max(best, NL.CONS[id].l or 0) end
  local more = {}
  for part in s.g:gmatch("[^+]+") do
    for _, id in ipairs(NL.CONS_GITEMS[part] or {}) do
      if not seen[id] and (NL.CONS[id].l or 0) >= best - 15 then more[#more + 1] = id end
    end
  end
  table.sort(more, ByLvl)
  for _, id in ipairs(more) do add(id) end
  return out
end
-- 0.56.4: ein Item eines Platzes raus oder rein (only = nur noch dieses). Mindestens eins muss zaehlen. Flaeschchen: sind alle
-- drin, zaehlt wieder jedes (leere Liste).
function NL.ConsToggleItem(key, idx, id, only)
  local sl = NL.ConsEditReq(key)
  local s = sl and sl[idx]
  if not (s and type(s.i) == "table") then return false end
  local cands = NL.ConsSlotCands(key, s)
  local cur, n = {}, 0
  for _, x in ipairs((#s.i == 0) and cands or s.i) do if not cur[x] then cur[x] = true; n = n + 1 end end
  if only then
    cur = { [id] = true }
  elseif cur[id] then
    if n <= 1 then return false, "letztes" end
    cur[id] = nil
  else
    cur[id] = true
  end
  local new = {}
  for _, x in ipairs(cands) do if cur[x] then new[#new + 1] = x; cur[x] = nil end end
  for x in pairs(cur) do new[#new + 1] = x end
  if s.k == "F" and not s.own and #new >= #cands then new = {} end
  s.i = new
  if #new > 0 and not Has(new, s.p) then s.p = new[1] end
  return true
end
-- 0.56.4: "Nur die besten": je Platz nur das beste Item - das erste der Liste (die Vorlage nimmt das von wowsims), bei
-- zusammengelegten Plaetzen (Feuer- und Frostmacht) das beste je Gruppe. Flaeschchen, Essen und Waffe bleiben, wie sie sind.
function NL.ConsOnlyBest(key)
  local sl = NL.ConsEditReq(key)
  for _, s in ipairs(sl or {}) do
    if (s.k == "E" or s.k == "J") and not NL.ConsCustom(s) and type(s.i) == "table" and #s.i > 1 then -- (0.56.6: eigene Kategorien nicht)
      local keep, parts = {}, {}
      for part in tostring(s.g or ""):gmatch("[^+]+") do parts[#parts + 1] = part end
      if #parts <= 1 then
        keep[1] = Has(s.i, s.p) and s.p or s.i[1]
      else
        for _, part in ipairs(parts) do
          local best
          for _, id in ipairs(s.i) do
            local x = NL.CONS[id]
            if x and x.g == part and (not best or id == s.p or (best ~= s.p and (x.l or 0) > (NL.CONS[best].l or 0))) then best = id end
          end
          if best and not Has(keep, best) then keep[#keep + 1] = best end
        end
        if #keep == 0 then keep[1] = Has(s.i, s.p) and s.p or s.i[1] end
      end
      s.i = keep
      if not Has(keep, s.p) then s.p = keep[1] end
    end
  end
end

---------------------------------------------------------------
-- Profil (Klasse + Spec): Rolle aus dem Raid-Setup, sonst die gemeldete Rolle, sonst der Talentbaum mit den meisten Punkten
---------------------------------------------------------------
NL.CONS_TABS = {
  WARRIOR = { "WARRIOR:DPS", "WARRIOR:DPS", "WARRIOR:TANK" }, PALADIN = { "PALADIN:HOLY", "PALADIN:TANK", "PALADIN:DPS" },
  PRIEST = { "PRIEST:HEAL", "PRIEST:HEAL", "PRIEST:DPS" }, SHAMAN = { "SHAMAN:ELE", "SHAMAN:ENH", "SHAMAN:HEAL" },
  DRUID = { "DRUID:BAL", "DRUID:CAT", "DRUID:HEAL" },
}
NL.CONS_DEF = { WARRIOR = "WARRIOR:DPS", PALADIN = "PALADIN:HOLY", PRIEST = "PRIEST:HEAL", SHAMAN = "SHAMAN:HEAL", DRUID = "DRUID:HEAL",
  HUNTER = "HUNTER:DPS", ROGUE = "ROGUE:DPS", MAGE = "MAGE:DPS", WARLOCK = "WARLOCK:DPS" }
function NL.ConsProfileFor(cls, role, tab)
  if not (cls and NL.CONS_DEF[cls]) then return nil end
  if NL.PURE_DPS[cls] then return cls .. ":DPS" end
  if role == "H" then
    if cls == "PALADIN" then return "PALADIN:HOLY" end
    if cls == "PRIEST" or cls == "SHAMAN" or cls == "DRUID" then return cls .. ":HEAL" end
  elseif role == "T" then
    if cls == "WARRIOR" or cls == "PALADIN" then return cls .. ":TANK" end
    if cls == "DRUID" then return "DRUID:BEAR" end
  elseif role == "D" then
    if cls == "WARRIOR" or cls == "PALADIN" or cls == "PRIEST" then return cls .. ":DPS" end
    if cls == "SHAMAN" then return (tab == 2) and "SHAMAN:ENH" or "SHAMAN:ELE" end
    if cls == "DRUID" then return (tab == 1) and "DRUID:BAL" or "DRUID:CAT" end
  end
  local t = NL.CONS_TABS[cls]
  return (t and tab and t[tab]) or NL.CONS_DEF[cls]
end
function NL.ConsRoleOf(n)
  local s = NexLootDB and NexLootDB.setups
  local pp = type(s) == "table" and type(s.people) == "table" and s.people[n] or nil
  local r = type(pp) == "string" and pp:match(":([THD])$") or nil
  if r then return r end
  if n == ME and NL.MyRole then
    r = NL.MyRole()
    if r then return r end
  end
  local mi = NexLootDB and type(NexLootDB.minfo) == "table" and NexLootDB.minfo[n]
  r = type(mi) == "table" and mi.ro or nil
  return (r == "T" or r == "H" or r == "D") and r or nil
end
function NL.ConsMyProfile()
  local db = NL.ConsDB()
  if db and type(db.me) == "string" and NL.CONS_PROF[db.me] then return db.me end
  local _, cls = UnitClass("player")
  local t = NL.MyTalents and NL.MyTalents()
  return NL.ConsProfileFor(cls, NL.ConsRoleOf(ME), NL.BestTab(t))
end
-- Profil eines anderen: gemeldet (CS), sonst Klasse + Rolle + gemeldete Talente
function NL.ConsProfOf(name)
  if name == ME then return NL.ConsMyProfile() end
  local st = NL.consSt[name]
  if st and st.prof then return st.prof end
  local mi = NexLootDB and type(NexLootDB.minfo) == "table" and NexLootDB.minfo[name]
  return NL.ConsProfileFor(NL.ClassFor(name), NL.ConsRoleOf(name), NL.BestTab(type(mi) == "table" and mi.t or nil))
end

---------------------------------------------------------------
-- Eigene Buffs lesen. Ergebnis: { [Schluessel] = { id = Item, x = Ablauf (time()), k = Art } }, lesbar (false: Werte im Kampf
-- geheim). Schluessel: Item-ID (Flaeschchen, Elixiere, Extras), "S" Essen, "W" Waffe, "O" Nebenhand (Stein/Oel), 0.58.1: "Y"
-- Haupthand, "Z" Nebenhand (Gift, Feuerstein, Zauberstein, Rolle - in WoW Forever zusaetzlich zu Stein/Oel).
---------------------------------------------------------------
local function AuraAt(unit, i)
  if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
    local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HELPFUL")
    if not ok then return false end
    if a == nil then return nil end
    if type(a) ~= "table" then return false end
    return a.name, a.spellId, a.expirationTime, a.sourceUnit -- (0.62.9: Quelle - fuers Lernen des Essen-Buffs)
  end
  local f = UnitAura or UnitBuff
  if not f then return false end
  local ok, name, _, _, _, _, exp, src, _, _, sid = pcall(f, unit, i, "HELPFUL")
  if not ok then return false end
  return name, sid, exp, src
end
local function WellFed()
  if NL.consWF then return NL.consWF end
  local t = { ["Satt"] = true, ["Well Fed"] = true }
  for _, id in ipairs({ 19705, 24799 }) do
    local n = SpellName(id)
    if n then t[n] = true end
  end
  NL.consWF = t
  return t
end
function NL.ConsScanUnit(unit)
  local act, readable = {}, true
  local now, unow = GetTime(), time()
  local wf, db = WellFed(), NL.ConsDB()
  local learn = db and db.learn or {}
  for i = 1, 40 do
    local name, sid, exp = AuraAt(unit, i)
    if name == false then readable = false break end
    if name == nil then break end
    sid, name, exp = Plain(sid), Plain(name), Plain(exp)
    if not sid then
      readable = false
    else
      local x = (type(exp) == "number" and exp > 0) and (unow + math.floor(exp - now + 0.5)) or nil
      local gx = (type(exp) == "number" and exp > 0) and exp or nil
      local id = NL.CONS_AURA[sid]
      if id then
        act[id] = { id = id, x = x, gx = gx, k = NL.CONS[id].k }
      elseif learn[sid] or NL.CONS_FOODAURA[sid] or (type(name) == "string" and wf[name]) then
        local fid = tonumber(learn[sid])
        if not act.S or (x and act.S.x and x > act.S.x) then act.S = { id = fid, x = x, gx = gx, k = "S", a = sid } end
      end
    end
  end
  return act, readable
end
-- Oel, Stein oder Gift auf Haupt- und Nebenhand. 0.56.6: WoW Forever hat dafuer C_PaperDollInfo.GetTemporaryEnchantmentInfo -
-- GetWeaponEnchantInfo gibt es dort nur mit "loadDeprecationFallbacks" (ohne stand die Waffe bei allen als "fehlt").
-- 0.58.1: In WoW Forever traegt eine Waffe Stein/Oel (Temporary) und dazu Gift, Feuerstein, Zauberstein oder Rolle (Imbue). Seit
-- dem Patch vom 03.11. meldet GetTemporaryEnchantmentInfo auch diese - aber nur eine je Waffe, beim Schurken oft das Gift: dann
-- stand der Stein als "fehlt". C_Item.GetWeaponEnchantInfo liefert alle (so zeigt sie auch das Spiel oben bei den Buffs).
-- Ergebnis: lesbar (true; false: im Kampf geheim; nil: nicht abfragbar), { { h = "W"/"O", imb = Gift & Co.?, e = Verzauberung,
-- ms = Restzeit in ms }, ... }
local function EnchTypes()
  local t = Enum and Enum.ItemEnchantType
  return tonumber(t and t.Temporary) or 2, tonumber(t and t.Imbue) or 3, tonumber(t and t.Permanent) or 1, tonumber(t and t.None) or 0
end
local function Secret(...)
  if not issecretvalue then return false end
  for i = 1, select("#", ...) do if issecretvalue((select(i, ...))) then return true end end
  return false
end
local function ImbueByItem(e) -- (ohne Angabe der Art: Gift, Feuerstein, Zauberstein und Rollen stehen im Katalog als V)
  local id = e and NL.CONS_ENCH[e]
  return (id and NL.CONS[id] and NL.CONS[id].k == "V") and true or false
end
local function WeaponEnchants()
  local out = {}
  local all = C_Item and C_Item.GetWeaponEnchantInfo
  if all then
    local tmp, imb, perm, none = EnchTypes()
    for _, h in ipairs({ { "W", 0 }, { "O", 1 } }) do -- (Enum.WeaponSlot: MainHand, OffHand)
      local ok, list = pcall(all, h[2])
      if not ok then return nil, out end
      if Secret(list) then return false, out end
      if type(list) == "table" then
        local okL, res = pcall(function()
          for _, x in pairs(list) do
            if type(x) == "table" then
              local has, typ, ms, e = x.hasEnchant, x.enchantType, x.timeLeft, x.enchantID
              if Secret(has, typ, ms, e) then return "secret" end
              typ, e = tonumber(typ), tonumber(e)
              if has and typ ~= perm and typ ~= none then
                local im
                if typ == imb then im = true elseif typ == tmp then im = false else im = ImbueByItem(e) end
                out[#out + 1] = { h = h[1], imb = im, e = e, ms = tonumber(ms) }
              end
            end
          end
        end)
        if not okL then return nil, out end
        if res == "secret" then return false, out end
      end
    end
    return true, out
  end
  local get = C_PaperDollInfo and C_PaperDollInfo.GetTemporaryEnchantmentInfo
  if get then
    for _, h in ipairs({ { "W", 16 }, { "O", 17 } }) do
      local ok, x = pcall(get, h[2])
      if not ok then return nil, out end
      if Secret(x) then return false, out end
      if type(x) == "table" then
        local e, ms = x.enchantID, x.remainingTimeMs
        if Secret(e, ms) then return false, out end
        e = tonumber(e)
        out[#out + 1] = { h = h[1], imb = ImbueByItem(e), e = e, ms = tonumber(ms) }
      end
    end
    return true, out
  end
  if GetWeaponEnchantInfo then
    local r = { pcall(GetWeaponEnchantInfo) }
    if not r[1] then return nil, out end
    local hasM, expM, idM, hasO, expO, idO = r[2], r[3], r[5], r[6], r[7], r[9]
    if Secret(hasM, expM, idM, hasO, expO, idO) then return false, out end
    if hasM then out[#out + 1] = { h = "W", imb = ImbueByItem(tonumber(idM)), e = tonumber(idM), ms = tonumber(expM) } end
    if hasO then out[#out + 1] = { h = "O", imb = ImbueByItem(tonumber(idO)), e = tonumber(idO), ms = tonumber(expO) } end
    return true, out
  end
  return nil, out
end
NL.ConsWeaponEnchants = WeaponEnchants
-- 0.60.3: Waffe in dieser Hand (16 Haupthand, 17 Nebenhand)? false: leer, Schild, Gegenstand fuer die Schildhand
function NL.ConsHandWeapon(slot)
  local id = GetInventoryItemID and Plain(GetInventoryItemID("player", slot))
  if not id then return false end
  local info = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
  if not info then return true end
  local ok, _, _, _, loc, _, cls = pcall(info, id)
  if not ok then return true end
  if loc == "INVTYPE_SHIELD" or loc == "INVTYPE_HOLDABLE" then return false end
  if cls ~= nil and cls ~= 2 then return false end
  return true
end
function NL.IsHunter() -- 0.63.0
  if not UnitClass then return false end
  local _, cls = UnitClass("player")
  return cls == "HUNTER"
end
-- Stein/Oel unter W (Haupthand) / O (Nebenhand), Gift & Co. unter Y / Z. Hat eine Hand nur Gift & Co., steht es auch unter W / O -
-- so sahen es die Versionen bis 0.58.0 (auch deren Offiziere werten damit richtig aus). Unbekanntes Gift & Co.: id = 0 (zaehlt
-- nur, wo jedes zaehlt); unbekannter Stein / unbekanntes Oel: id = nil (zaehlt - z. B. neue Steine in WoW Forever).
function NL.ConsScanSelf()
  local act, readable = NL.ConsScanUnit("player")
  local ok, list = WeaponEnchants()
  if ok == false then readable = false end -- 0.56.5: Waffe im Kampf geheim
  if ok then
    local unow, now = time(), GetTime()
    for _, w in ipairs(list) do
      local ms = (w.ms and w.ms > 0) and w.ms or nil
      local id = NL.CONS_ENCH[w.e or -1]
      if w.imb and not id then id = 0 end
      local k = w.imb and ((w.h == "W") and "Y" or "Z") or w.h
      local a = { id = id, x = ms and (unow + math.floor(ms / 1000 + 0.5)) or nil, gx = ms and (now + ms / 1000) or nil, k = k, e = w.e }
      local b = act[k]
      if not b or (a.x or 1e12) > (b.x or 1e12) then act[k] = a end
    end
    for h, m in pairs({ W = "Y", O = "Z" }) do
      local y = act[m]
      if y and not act[h] then act[h] = { id = y.id, x = y.x, gx = y.gx, k = h, e = y.e } end
    end
  end
  -- 0.60.3: keine Waffe in der Nebenhand (Zweihandwaffe, Schild, Gegenstand fuer die Schildhand): die Nebenhand zaehlt als drin.
  -- Gemeldet wie ein unbekannter Stein ohne Ablauf ("O") - so werten es auch Offiziere mit aelterer Version richtig aus.
  if not act.O and not act.Z and not NL.ConsHandWeapon(17) then act.O = { k = "O", noW = true } end
  if NL.IsHunter() and NL.AmmoSlot then -- 0.63.0 (im Kampf nicht lesbar: der letzte bekannte Stand)
    local id, sec = NL.AmmoSlot()
    if not sec then NL.consAmmo = tonumber(id) or 0 end
    if NL.consAmmo then act.A = { k = "A", id = NL.consAmmo } end
  end
  return act, readable
end

---------------------------------------------------------------
-- Eigenen Stand melden (CS): nur im Raid; neu, wenn etwas dazukommt, wegfaellt oder erneuert wird (hoechstens alle 10 s),
-- sofort beim Bereitschaftscheck und auf Nachfrage (CQ)
---------------------------------------------------------------
function NL.ConsOff() local db = NL.ConsDB() return db ~= nil and db.off == true end
local function KeyOf(k, a)
  if type(k) == "number" then return tostring(k) end
  return k .. (a.id and tostring(a.id) or "")
end
function NL.ConsStatusMsg(act)
  act = act or NL.ConsScanSelf()
  local unow, keys, parts = time(), {}, {}
  for k in pairs(act) do keys[#keys + 1] = k end
  table.sort(keys, function(a, b) -- (0.62.11: Essen und Waffe zuerst - wird der Text zu lang, faellt hinten etwas weg)
    local la, lb = type(a) == "string", type(b) == "string"
    if la ~= lb then return la end
    return tostring(a) < tostring(b)
  end)
  for _, k in ipairs(keys) do
    local a = act[k]
    parts[#parts + 1] = KeyOf(k, a) .. ":" .. (a.x and tostring(math.max(0, math.ceil((a.x - unow) / 60))) or "")
  end
  local msg = "CS\t1\t" .. (NL.ConsMyProfile() or "") .. "\t" .. table.concat(parts, ",")
  while #msg > 200 and #parts > 0 do
    table.remove(parts)
    msg = "CS\t1\t" .. (NL.ConsMyProfile() or "") .. "\t" .. table.concat(parts, ",")
  end
  local bag = ""
  for _, id in ipairs(NL.CONS_COUNT) do
    local n = Count(id)
    if n > 0 then
      local x = id .. ":" .. math.min(n, 999)
      if #msg + #bag + #x + 2 > 250 then break end
      bag = (bag == "") and x or (bag .. "," .. x)
    end
  end
  return msg .. "\t" .. bag
end
local function Changed(a, b)
  if not b then return true end
  for k, v in pairs(a) do
    local w = b[k]
    if not w or w.id ~= v.id then return true end
    if (v.x or 0) - (w.x or 0) > 90 or (w.x or 0) - (v.x or 0) > 90 then return true end
  end
  for k in pairs(b) do if not a[k] then return true end end
  return false
end
NL.consLast, NL.consLastAt, NL.consWait = nil, -1000, false
function NL.ConsSend(force, prio)
  if not (NexLootDB and IsInRaid and IsInRaid()) or NL.ConsOff() then return false end
  if TEST and TEST.on then return false end
  local act, readable = NL.ConsScanSelf()
  if not readable and not force then return false end
  if readable then
    NL.consMe = { act = act, at = time(), prof = NL.ConsMyProfile() }
  else -- 0.58.2: im Kampf geheim (nur auf Nachfrage): den letzten lesbaren Stand melden und ihn nicht durch den geheimen ersetzen
    local m, unow = {}, time() -- (sonst fehlte beim naechsten Pull im Kampf alles, und die Offiziere saehen einen leeren Stand)
    for k, a in pairs(NL.consMe and type(NL.consMe.act) == "table" and NL.consMe.act or {}) do
      if not (a.x and a.x <= unow) then m[k] = a end
    end
    for k, a in pairs(act) do m[k] = a end
    act = m
  end
  if not force and not Changed(act, NL.consLast) then return false end
  if not force and GetTime() - NL.consLastAt < 10 then
    if not NL.consWait then
      NL.consWait = true
      C_Timer.After(10 - (GetTime() - NL.consLastAt) + 0.1, function() NL.consWait = false; NL.ConsSend() end)
    end
    return false
  end
  NL.consLast, NL.consLastAt = act, GetTime()
  Send(NL.ConsStatusMsg(act), prio or true)
  return true
end
NL.consDirty = false
function NL.ConsSoon(sec)
  if NL.consDirty then return end
  NL.consDirty = true
  C_Timer.After(sec or 2, function()
    NL.consDirty = false
    if InCombatLockdown and InCombatLockdown() then return end -- (im Kampf: nach dem Kampf)
    NL.ConsSend()
  end)
end

---------------------------------------------------------------
-- 0.56.2: Vorrat in den Taschen. In fremde Taschen schauen geht nicht - jeder zaehlt seine eigenen Consumables und meldet sie
-- (CV): bei Aenderung hoechstens alle 30 s, nicht im Kampf, auf Nachfrage (CQ) sofort. Knapp = weniger Stueck als
-- NexLootDB.cons.stock je Art (nur Pflicht-Plaetze).
---------------------------------------------------------------
NL.CONS_STOCK_KINDS = { "F", "E", "S", "W", "J" }
NL.CONS_STOCK_DEF = { F = 2, E = 3, S = 5, W = 3, J = 2, A = 200 } -- (0.63.0: Munition fest unter 200 Stueck)
NL.consBag, NL.consBagPend = {}, {} -- gemeldeter Vorrat je Spieler { at, c = { [Item] = Anzahl } } / noch nicht ganz angekommen
function NL.ConsStockNeed(k)
  if k == "O" then k = "W" end
  local db = NL.ConsDB()
  local v = db and tonumber(db.stock[k])
  if v == nil then v = NL.CONS_STOCK_DEF[k] end
  return math.max(0, math.floor(v or 0))
end
-- eigene Taschen: jedes Consumable aus dem Katalog (neu gezaehlt nach Taschen-Aenderungen, sonst hoechstens alle 30 s)
NL.consMyBag, NL.consMyBagAt, NL.consBagDirty = nil, -1000, true
function NL.ConsBagScan()
  if NL.consMyBag and not NL.consBagDirty and GetTime() - NL.consMyBagAt < 30 then return NL.consMyBag end
  local t = {}
  local hunter = NL.IsHunter()
  for id, c in pairs(NL.CONS) do
    if c.k ~= "A" or hunter then
      local n = Count(id)
      if n > 0 then t[id] = n end
    end
  end
  NL.consMyBag, NL.consMyBagAt, NL.consBagDirty = t, GetTime(), false
  return t
end
-- wie viele Stueck fuer einen Platz: die erlaubten Items - ohne Liste jedes Item dieser Art (Waffe: Steine, Oele, Gifte; 0.58.1:
-- Essen immer jedes)
function NL.ConsSlotBag(s, bag)
  if not bag then return nil end
  local n = 0
  if #(s.i or {}) == 0 or s.k == "S" then
    local w = (s.k == "W" or s.k == "O")
    for id, c in pairs(bag) do
      local x = NL.CONS[id]
      if x and (x.k == s.k or (w and (x.k == "W" or x.k == "V"))) then n = n + (tonumber(c) or 0) end
    end
  else
    for _, id in ipairs(s.i) do n = n + (tonumber(bag[id]) or 0) end
  end
  return n
end
-- Meldung in Teilen zu hoechstens 200 Zeichen Inhalt (Addon-Nachrichten: 255 Zeichen)
function NL.ConsBagMsgs(bag, seq)
  local ids = {}
  for id in pairs(bag) do ids[#ids + 1] = id end
  table.sort(ids)
  local parts, cur, len = {}, {}, 0
  for _, id in ipairs(ids) do
    local x = id .. ":" .. math.min(bag[id], (NL.CONS[id] and NL.CONS[id].k == "A") and 9999 or 999)
    if len + #x > 200 and #cur > 0 then
      parts[#parts + 1] = table.concat(cur, ",")
      cur, len = {}, 0
    end
    cur[#cur + 1] = x
    len = len + #x + 1
  end
  if #cur > 0 or #parts == 0 then parts[#parts + 1] = table.concat(cur, ",") end
  while #parts > 6 do table.remove(parts) end
  local out = {}
  for i, p in ipairs(parts) do out[i] = "CB\t1\t" .. seq .. "\t" .. i .. "/" .. #parts .. "\t" .. p end -- (0.56.18: vorher "CV")
  return out
end
local function SameBag(a, b)
  if not (a and b) then return false end
  for k, v in pairs(a) do if b[k] ~= v then return false end end
  for k in pairs(b) do if a[k] == nil then return false end end
  return true
end
-- force = auch ohne Aenderung (Nachfrage), now = ohne die 30 s Pause (Bereitschaftscheck, nur bei Aenderung)
NL.consBagLast, NL.consBagAt, NL.consBagWait, NL.consBagSeq = nil, -1000, false, nil
function NL.ConsBagSend(force, now)
  if not (NexLootDB and IsInRaid and IsInRaid()) or NL.ConsOff() then return false end
  if TEST and TEST.on then return false end
  if InCombatLockdown and InCombatLockdown() then return false end -- (nach dem Kampf: PLAYER_REGEN_ENABLED)
  if force or now then NL.consBagDirty = true end -- (Nachfrage, Bereitschaftscheck: frisch zaehlen)
  local bag = {}
  for id, n in pairs(NL.ConsBagScan()) do -- (0.63.0: Munition auf 100 gerundet - sonst waere nach jedem Kampf etwas zu melden)
    bag[id] = (NL.CONS[id].k == "A" and n > 100) and math.floor(n / 100) * 100 or n
  end
  if not force and SameBag(bag, NL.consBagLast) then return false end
  if not force and not now and GetTime() - NL.consBagAt < 30 then
    if not NL.consBagWait then
      NL.consBagWait = true
      C_Timer.After(30 - (GetTime() - NL.consBagAt) + 0.1, function() NL.consBagWait = false; NL.ConsBagSend() end)
    end
    return false
  end
  NL.consBagSeq = ((NL.consBagSeq or math.random(0, 999)) + 1) % 1000
  NL.consBagLast, NL.consBagAt = bag, GetTime()
  for _, m in ipairs(NL.ConsBagMsgs(bag, NL.consBagSeq)) do Send(m, true) end
  return true
end
NL.consBagSoonAt = nil
function NL.ConsBagSoon(sec)
  NL.consBagDirty = true
  if NL.consBagSoonAt then return end
  NL.consBagSoonAt = GetTime()
  C_Timer.After(sec or 4, function()
    NL.consBagSoonAt = nil
    NL.ConsBagSend()
  end)
end
function NL.ConsOnBag(who, mine, msg)
  if mine then return end
  local f = { strsplit("\t", msg) }
  if tonumber(f[2]) ~= 1 then return end
  local seq = tonumber(f[3])
  local i, n = tostring(f[4] or ""):match("^(%d+)/(%d+)$")
  i, n = tonumber(i), tonumber(n)
  if not (seq and i and n and n >= 1 and n <= 6 and i >= 1 and i <= n) then return end
  local p = NL.consBagPend[who]
  if not p or p.seq ~= seq then
    p = { seq = seq, n = n, got = {}, k = 0, c = {} }
    NL.consBagPend[who] = p
  end
  if p.got[i] then return end
  p.got[i] = true
  p.k = p.k + 1
  for id, c in tostring(f[5] or ""):gmatch("(%d+):(%d+)") do
    id = tonumber(id)
    if NL.CONS[id] then p.c[id] = tonumber(c) end
  end
  if p.k >= p.n then -- (bis alle Teile da sind, gilt der alte Stand)
    NL.consBag[who] = { at = time(), c = p.c }
    NL.consBagPend[who] = nil
    if NL.ConsRefreshSoon then NL.ConsRefreshSoon() end
  end
end

---------------------------------------------------------------
-- 0.58.0: Bosskaempfe nur aufzeichnen, wenn NexLoot im Raid verwendet wird: ein Offizier oder der Gildenmeister hat die Raid-Frage
-- "NexLoot fuer diesen Raid verwenden?" mit Ja beantwortet (oder Auto-Loot war schon an - LootRules.lua). Er meldet das dem Raid
-- (CR 1, ausgeschaltet: CR 0; wer dazukommt, bekommt es noch einmal; wer neu im Raid ist und nichts weiss, fragt: CR ?). Bei Nein,
-- ohne Offizier mit NexLoot und in fremden Raids wird nichts aufgezeichnet. Die eigenen Hinweise (Erinnerung, /nex check,
-- Bereitschaftscheck) und der Stand fuer die Ansicht "Jetzt" laufen weiter. Gemerkt (auch ueber /reload): NexLootDB.cons.use.
-- 0.61.1: Wer spaeter dazukam, blieb manchmal "aus" (am 16.12. fehlten so von einem Spieler drei Bosse): die Frage (CR ?) wartete
-- hinter dem Datenabgleich und einer offenen Abstimmung, und die Antwort eines Offiziers ging verloren, solange die eigene Gildenliste
-- noch nicht geladen war. Jetzt: Frage sofort ("mid"), Antwort bis zur Gildenliste gemerkt, und nach jedem Bosskampf sagt ein Offizier
-- mit NexLoot noch einmal "an" - spaetestens ab dem naechsten Boss wird aufgezeichnet.
---------------------------------------------------------------
function NL.ConsUseMine()
  local L = NL.LootCfg and NL.LootCfg()
  return (L and L.on and IsInRaid and IsInRaid() and CanEditDB(ME)) and true or false
end
-- wer verwendet NexLoot in diesem Raid? (Name, ich: ME; nil: niemand - dann keine Aufzeichnung)
function NL.ConsUseBy()
  if not (IsInRaid and IsInRaid()) then return nil end
  if NL.ConsUseMine() then return ME end
  local db = NL.ConsDB()
  if not (db and type(db.use) == "table") then return nil end
  local now = time()
  for who, at in pairs(db.use) do
    if type(at) == "number" and now - at < 12 * 3600 and UnitOf(who) then return who end
  end
  return nil
end
function NL.ConsTrackOn() return NL.ConsUseBy() ~= nil end
function NL.ConsUseSay()
  if NL.ConsTrackOn() then say("Consumables: die Bosskämpfe in diesem Raid werden aufgezeichnet (NexLoot ist an).")
  else say("Consumables: in diesem Raid werden keine Bosskämpfe aufgezeichnet (NexLoot ist aus).") end
end
-- eigenen Stand melden, wenn er sich geaendert hat (announce: auch im Chat sagen - nach der Raid-Frage)
NL.consUseSent, NL.consUseAt = nil, -1000
function NL.ConsUseSync(announce)
  if not (IsInRaid and IsInRaid()) then NL.consUseSent = nil return end
  local on, was = NL.ConsUseMine(), NL.consUseSent
  if on ~= (was == true) then
    NL.consUseSent, NL.consUseAt = on, GetTime()
    Send("CR\t" .. (on and "1" or "0"), "mid")
    if was ~= nil then announce = true end
    if NL.ConsRefreshSoon then NL.ConsRefreshSoon() end
  end
  if announce == true then NL.ConsUseSay() end
end
function NL.ConsUseSoon(sec) -- jemand kommt dazu oder fragt: nach ein paar Sekunden noch einmal, hoechstens alle 10 s
  if NL.consUseWait or not NL.ConsUseMine() then return end
  NL.consUseWait = true
  C_Timer.After(math.max(sec or 3, 10 - (GetTime() - NL.consUseAt)), function()
    NL.consUseWait = false
    if not NL.ConsUseMine() then return end
    NL.consUseSent, NL.consUseAt = true, GetTime()
    Send("CR\t1", "mid")
  end)
end
function NL.ConsUseAsk() -- neu im Raid (oder neu geladen) und nichts bekannt: nachfragen
  if not (IsInRaid and IsInRaid()) or NL.ConsTrackOn() then return end
  Send("CR\t?", "mid") -- 0.61.1: sofort (bis 0.61.0 "low": hinter dem Datenabgleich, und waehrend einer Abstimmung gar nicht)
end
function NL.ConsOnUse(who, mine, msg)
  if mine then return end
  local v = select(2, strsplit("\t", msg))
  if v == "?" then
    if NL.ConsUseMine() then NL.ConsUseSoon(1 + math.random(0, 20) / 10) end
    return
  end
  if v ~= "1" and v ~= "0" then return end
  -- 0.61.1: kam, bevor die eigene Gildenliste geladen war (gerade eingeloggt): merken - UpdateOfficers wertet es aus, sobald sie da ist
  if not CanEditDB(who) and UnitOf(who) and not next(NL.rankOf) then
    NL.consUsePend = type(NL.consUsePend) == "table" and NL.consUsePend or {}
    NL.consUsePend[who] = { msg = msg, at = time() }
    if RequestGuildRoster then pcall(RequestGuildRoster) end
    return
  end
  if not (CanEditDB(who) and UnitOf(who)) then return end -- (nur Offiziere und der Gildenmeister aus der eigenen Gruppe)
  if v == "1" then NL.consUseSeen = GetTime() end -- 0.61.1: ein Offizier hat es eben gesagt (nach dem Kampf muss es keiner mehr)
  local db = NL.ConsDB()
  if not db then return end
  if type(db.use) ~= "table" then db.use = {} end
  local was = NL.ConsTrackOn()
  db.use[who] = (v == "1") and time() or nil
  local now = NL.ConsTrackOn()
  if was ~= now then
    if NL.ConsCanView() then
      local nm = who:match("^[^-]+") or who
      if now then say(T("Consumables: %s verwendet NexLoot in diesem Raid - die Bosskämpfe werden aufgezeichnet.", nm))
      else say(T("Consumables: %s hat NexLoot ausgeschaltet - keine Aufzeichnung der Bosskämpfe mehr.", nm)) end
    end
    if NL.ConsRefreshSoon then NL.ConsRefreshSoon() end
  end
end
-- 0.61.1: Nach jedem Bosskampf sagt ein Offizier mit NexLoot noch einmal, dass NexLoot an ist (CR 1) - wer es verpasst hat, zeichnet
-- ab dem naechsten Boss auf. Nur einer: jeder wartet zufaellig 4-12 s; hat es bis dahin ein anderer gesagt (oder man selbst in der
-- letzten Minute), entfaellt es.
NL.consUseSeen = -1000
function NL.ConsUseAfterFight()
  if not NL.ConsUseMine() then return end
  C_Timer.After(4 + math.random(0, 80) / 10, function()
    if not NL.ConsUseMine() then return end
    local now = GetTime()
    if now - (NL.consUseSeen or -1000) < 60 or now - (NL.consUseAt or -1000) < 60 then return end
    NL.consUseSent, NL.consUseAt = true, now
    Send("CR\t1", "mid")
  end)
end

---------------------------------------------------------------
-- Bosskampf: jede Sekunde - lebt der Spieler? welche Buffs hat er? Sind die Werte im Kampf geheim, gilt der letzte lesbare Stand
-- (abgelaufen = weg, nach dem Tod bleiben Flaeschchen und Waffe). Benutzte Traenke/Sprengstoff: Anzahl in den Taschen vorher - nachher.
---------------------------------------------------------------
NL.consFight = nil
-- 0.61.0: Instanz je Bosskampf (bis 0.60.4 eine je Raidabend - Onyxia nach Hyjal stand unter Hyjal). Name in der Sprache des Spiels,
-- dazu die ID (gleich in jeder Sprache - die Meldungen schicken die ID; den Namen dazu kennt man, wenn man selbst dort war).
function NL.ConsInstNow()
  if not GetInstanceInfo then return nil, nil end
  local name, typ, _, _, _, _, _, id = GetInstanceInfo()
  name, typ, id = Plain(name), Plain(typ), tonumber(Plain(id))
  if typ ~= "raid" and typ ~= "party" then return nil, nil end
  name = (type(name) == "string" and name ~= "") and name or nil
  id = (id and id > 0) and math.floor(id) or nil
  local db = NL.ConsDB()
  if db and name and id then
    db.inm = type(db.inm) == "table" and db.inm or {}
    db.inm[id] = name
  end
  return name, id
end
function NL.ConsInstName(iid)
  local name, id = NL.ConsInstNow()
  iid = tonumber(iid)
  if not (iid and iid > 0) then return name, id end -- (aeltere Version beim Absender: die eigene Instanz)
  iid = math.floor(iid)
  if id == iid then return name, iid end
  local db = NL.ConsDB()
  local known = db and type(db.inm) == "table" and db.inm[iid]
  if type(known) == "string" and known ~= "" then return known, iid end
  if GetRealZoneText then
    local ok, z = pcall(GetRealZoneText, iid)
    z = ok and Plain(z) or nil
    if type(z) == "string" and z ~= "" then return z, iid end
  end
  return nil, iid
end
-- 0.61.0: wer beim Pull im Raid und im selben Gebiet ist (online) - fuer das Nachfordern fehlender Meldungen (nur Offiziere/Raidleitung)
function NL.ConsPullRoster()
  if not (IsInRaid and IsInRaid() and GetRaidRosterInfo) then return nil end
  local rows, myZone = {}, nil
  for i = 1, (GetNumGroupMembers() or 0) do
    local u = "raid" .. i
    local k = IsMe(u) and ME or UnitKey(u)
    local rn, _, _, _, _, _, z, online = GetRaidRosterInfo(i)
    if not k and Plain(rn) then k = Canon(Plain(rn)) end
    z = Plain(z)
    z = (type(z) == "string" and z ~= "") and z or nil
    if k then
      rows[#rows + 1] = { k, z, Plain(online) ~= false }
      if k == ME then myZone = z end
    end
  end
  local out = {}
  for _, r in ipairs(rows) do
    if r[1] ~= ME and r[3] and (not myZone or not r[2] or r[2] == myZone) then out[#out + 1] = r[1] end
  end
  return out
end
function NL.ConsFightStart(enc, name)
  if not (NexLootDB and IsInRaid and IsInRaid()) then return end
  if not NL.ConsTrackOn() then return end -- 0.58.0: nur, wenn NexLoot in diesem Raid an ist
  if NL.consFight then NL.ConsFightEnd() end
  local f = { enc = tonumber(Plain(enc)) or 0, name = Plain(name), t0 = time(), g0 = GetTime(), alive = 0, secs = {}, bag0 = {}, n = 0 }
  for _, id in ipairs(NL.CONS_COUNT) do
    local c = Count(id)
    if c > 0 then f.bag0[id] = c end
  end
  local act, ok = NL.ConsScanSelf()
  f.st0 = NL.Now() -- 0.57.0: Pull in Serverzeit (bei allen Offizieren gleich - fuer die Webapp)
  f.pr = NL.ConsMyProfile() -- 0.58.0: Spec beim Pull (die Offiziere werten mit der Pflichtliste dieser Spec aus)
  f.d0 = (UnitIsDeadOrGhost and Plain(UnitIsDeadOrGhost("player"))) and true or nil -- 0.58.0: beim Pull tot (zaehlt nicht)
  f.pull, f.gone, f.away = NL.ConsPullState(act, ok), {}, {} -- 0.57.0: was beim Pull drin war, was im Kampf auslief
  -- 0.58.2: War man beim Pull schon im Kampf (Buffs geheim - z. B. der Tank, oder wer vor dem Boss schon zaubert), rechnet der Kampf
  -- mit dem Stand beim Pull weiter (dem letzten lesbaren, bis zur bekannten Restzeit). Bisher mit dem geheimen, also leeren: dann
  -- stand im Hinweis "lief im Kampf aus" alles "nach 0:00", obwohl es den ganzen Kampf drin war.
  f.proj = ok and act or f.pull
  f.inm, f.iid = NL.ConsInstNow() -- 0.61.0: Instanz je Bosskampf
  if NL.ConsCanView() then f.ros = NL.ConsPullRoster() end -- 0.61.0: wer dabei ist (fehlende Meldungen nachfordern)
  NL.consFight = f
  f.tk = C_Timer.NewTicker(1, NL.ConsSample)
end
function NL.ConsSample()
  local f = NL.consFight
  if not f then return end
  f.n = f.n + 1
  if f.n > 3 * 3600 then return NL.ConsFightEnd() end
  local dead = UnitIsDeadOrGhost and Plain(UnitIsDeadOrGhost("player"))
  if dead then
    f.died, f.dd = true, true -- (dd: einmal tot - was danach fehlt, ist mit dem Tod verloren und zaehlt nicht als ausgelaufen)
    return
  end
  local act, ok = NL.ConsScanSelf()
  if ok then
    f.proj, f.died = act, nil
  else
    local now = GetTime()
    for k, a in pairs(f.proj or {}) do -- (0.56.5: auch die Waffe; was lesbar ist, gilt)
      if not act[k] and (not a.gx or a.gx > now) and (not f.died or a.k == "F" or a.k == "W" or a.k == "O" or a.k == "Y" or a.k == "Z") then act[k] = a end
    end
  end
  f.alive = f.alive + 1
  if f.n <= 15 and f.pull and f.pull.A and act.A then -- 0.63.0: wechselt der Jaeger kurz nach dem Pull auf bessere Munition, zaehlt die
    local x, y = NL.AMMO_BY[act.A.id or 0], NL.AMMO_BY[f.pull.A.id or 0]
    if x and (not y or x.d > y.d) then f.pull.A = act.A end
  end
  for k in pairs(act) do if k ~= "A" then f.secs[k] = (f.secs[k] or 0) + 1 end end
  if f.pull and not f.dd then -- 0.57.0: lief ein Buff vom Pull im Kampf aus? (3 s am Stueck weg)
    for k in pairs(f.pull) do
      if not f.gone[k] and k ~= "A" then
        if act[k] then
          f.away[k] = nil
        else
          f.away[k] = (f.away[k] or 0) + 1
          if f.away[k] >= 3 then f.gone[k] = math.max(0, f.alive - 3) end
        end
      end
    end
  end
  local wid = {} -- 0.56.13: auch je Stein/Oel auf der Waffe (fuer Kategorien mit einem bestimmten, z. B. Feuerstein)
  for _, h in ipairs({ "W", "O", "Y", "Z" }) do -- (0.58.1: auch Gift & Co.)
    local id = act[h] and act[h].id
    if id and id > 0 and not act[id] and not wid[id] then wid[id] = true; f.secs[id] = (f.secs[id] or 0) + 1 end
  end
end
function NL.ConsFightEnd(enc, name, success)
  local f = NL.consFight
  if not f then return end
  NL.consFight = nil
  if f.tk then f.tk:Cancel() end
  local used = {}
  for _, id in ipairs(NL.CONS_COUNT) do
    local was, now = f.bag0[id] or 0, Count(id)
    if was > now then used[id] = was - now end
  end
  if time() - f.t0 < 5 and not next(used) then return end -- (gleich wieder vorbei: zaehlt nicht; 0.58.0: Kampfzeit - wer frueh starb, zaehlt)
  local rec = { e = f.enc, n = f.name or Plain(name), t = f.t0, d = math.max(0, math.floor(GetTime() - f.g0 + 0.5)), ok = (Plain(success) == 1 or Plain(success) == true) or nil,
    a = f.alive, s = f.secs, u = used }
  rec.st, rec.pk, rec.go = f.st0, NL.ConsPullKeys(f.pull), NL.ConsGoneKeys(f.gone, f.pull) -- 0.57.0
  rec.am = f.pull and f.pull.A and KeyOf("A", f.pull.A) or nil -- 0.63.0: Munition beim Pull
  rec.at, rec.pr, rec.dead = f.t0, f.pr, f.d0 -- 0.58.0: Pull-Zeitpunkt, Spec, beim Pull tot
  rec.i, rec.iid = f.inm, f.iid -- 0.61.0
  if f.d0 then rec.pk, rec.go, rec.am = "", "", nil end
  NL.ConsStore(ME, rec)
  NL.ConsSendPull(rec) -- 0.57.0: zuerst der Stand beim Pull
  NL.ConsSendUptime(rec)
  if f.ros and #f.ros > 0 then NL.ConsAskLater({ e = f.enc, t = f.t0, n = rec.n, ros = f.ros, k = 1 }) end -- 0.61.0
  if NL.ConsCanView() then pcall(NL.ConsFightsMerge, NL.ConsSession(false)) end -- 0.58.0
  if NL.ConsRefreshSoon then NL.ConsRefreshSoon() end
  return rec
end
-- 0.58.0: frei gelassen (Geist) oder Gebiet gewechselt, waehrend der Kampf noch offen ist: gleich melden (das Ende des Kampfs
-- bekommt man dann oft nicht mehr mit - bis 0.57 kam die Meldung erst beim naechsten Pull)
-- 0.62.11: IsEncounterInProgress heisst in WoW Forever C_InstanceEncounter.IsEncounterInProgress. Mit dem alten Namen galt der Kampf immer
-- als vorbei: wer mitten im Kampf wiederbelebt wurde, bei dem endete die Aufzeichnung in dem Moment.
function NL.EncounterOn()
  local f = (C_InstanceEncounter and C_InstanceEncounter.IsEncounterInProgress) or IsEncounterInProgress
  if not f then return false end
  local ok, v = pcall(f)
  return ok and Plain(v) and true or false
end
function NL.ConsFightGone()
  local f = NL.consFight
  if not f then return end
  local ghost = UnitIsGhost and Plain(UnitIsGhost("player"))
  if ghost or not NL.EncounterOn() then NL.ConsFightEnd() end
end
-- 0.57.0: Stand beim Pull und was im Kampf auslief (CP)
-- 0.61.0: dahinter Dauer des Kampfs, Instanz-ID und "r" = nachgereicht (auf Nachfrage, CN). Aeltere Versionen lesen nur bis zum 10. Feld.
-- (Bis 0.60.4 galt "seit dem Pull" auch als Dauer - kam eine Meldung spaet an, war der Kampf zu lang.)
function NL.ConsSendPull(rec, re)
  if not (IsInRaid and IsInRaid()) or NL.ConsOff() or (TEST and TEST.on) then return end
  local go = {}
  for x in tostring(rec.go or ""):gmatch("[^,]+") do go[#go + 1] = x end
  local tail = "\t" .. math.max(0, math.floor(tonumber(rec.d) or 0)) .. "\t" .. (tonumber(rec.iid) or "") .. "\t" .. (re and "r" or "")
  local am = (type(rec.am) == "string" and rec.am ~= "") and rec.am or nil -- 0.63.0 (aeltere Versionen lesen darueber hinweg)
  local function Build()
    return "CP\t1\t" .. (rec.e or 0) .. "\t" .. math.max(0, time() - (rec.t or time())) .. "\t" .. (rec.a or 0) .. "\t" ..
      tostring(rec.pk or "") .. (am and (((rec.pk or "") ~= "" and "," or "") .. am) or "") .. "\t" .. table.concat(go, ",") .. "\t" .. NL.Utf8Cut(NL.SuEnc(rec.n or ""), 40) ..
      "\t" .. tostring(rec.pr or "") .. "\t" .. (rec.dead and "1" or "") .. tail -- 0.58.0: Spec beim Pull, beim Pull tot
  end
  local msg = Build()
  while #msg > 250 and #go > 0 do
    table.remove(go)
    msg = Build()
  end
  if #msg > 250 and am then am = nil; msg = Build() end
  if #msg > 250 then return end -- (sehr viele Buffs - dann nur CU, ungefaehr)
  -- 0.60.1: nicht mehr hinter der Loot-Abstimmung (mid statt low), und „seit dem Pull“ erst beim Senden - vorher kam die Meldung
  -- nach einer langen Abstimmung zu spaet an (zaehlte als eigener Kampf) oder ging im naechsten Bosskampf verloren
  Send(msg, "mid", nil, function()
    local m = Build()
    while #m > 250 and #go > 0 do
      table.remove(go)
      m = Build()
    end
    return (#m <= 250) and m or nil
  end)
end
function NL.ConsSendUptime(rec, re)
  if not (IsInRaid and IsInRaid()) or NL.ConsOff() or (TEST and TEST.on) then return end
  local s, u = {}, {}
  for k, v in pairs(rec.s or {}) do s[#s + 1] = tostring(k) .. ":" .. v end
  for id, n in pairs(rec.u or {}) do u[#u + 1] = id .. ":" .. n end
  table.sort(s)
  table.sort(u)
  local tail = "\t" .. math.max(0, math.floor(tonumber(rec.d) or 0)) .. "\t" .. (tonumber(rec.iid) or "") .. "\t" .. (re and "r" or "") -- 0.61.0
  local function Build()
    return "CU\t1\t" .. (rec.e or 0) .. "\t" .. (rec.a or 0) .. "\t" .. table.concat(s, ",") .. "\t" .. table.concat(u, ",") .. "\t" ..
      (rec.ok and "1" or "0") .. "\t" .. NL.Utf8Cut(NL.SuEnc(rec.n or ""), 40) .. "\t" .. math.max(0, time() - (rec.t or time())) .. tail -- 0.58.0: seit dem Pull
  end
  local msg = Build()
  while #msg > 250 and (#u > 0 or #s > 0) do
    if #u > 0 then table.remove(u) else table.remove(s) end
    msg = Build()
  end
  Send(msg, "mid", nil, function() -- 0.60.1: wie CP (mid, Text beim Senden)
    local m = Build()
    while #m > 250 and (#u > 0 or #s > 0) do
      if #u > 0 then table.remove(u) else table.remove(s) end
      m = Build()
    end
    return m
  end)
end

---------------------------------------------------------------
-- Sessions (Raidabende): eine neue, wenn der letzte Bosskampf ueber 4 Stunden her ist. Offiziere / Raidleitung speichern alle
-- im Raid, alle anderen nur sich selbst. Hoechstens 8 Sessions.
---------------------------------------------------------------
function NL.ConsSession(create)
  local db = NL.ConsDB()
  if not db then return nil end
  local s, now = db.sess[#db.sess], time()
  if type(s) == "table" and now - (s.last or s.id or 0) < 4 * 3600 then return s end
  if not create then return nil end
  local inst = GetInstanceInfo and Plain((GetInstanceInfo())) or nil
  s = { id = now, last = now, inst = type(inst) == "string" and inst or nil, b = {} }
  db.sess[#db.sess + 1] = s
  while #db.sess > 8 do table.remove(db.sess, 1) end
  return s
end
-- Eintrag eines Bosskampfs. 0.57.0: derselbe Kampf, wenn Boss gleich und das Ende nah ist (alle melden direkt nach dem Kampf;
-- te = Ende, hier: jetzt). Bis 0.56.18 nach dem Start (2 Minuten) - zwei schnelle Pulls desselben Bosses wurden zu einem.
function NL.ConsBoss(s, enc, name, t, dur, te)
  te = te or time()
  for i = #s.b, math.max(1, #s.b - 5), -1 do
    local b = s.b[i]
    if b.e == enc then
      local be = b.te or ((b.t or 0) + (b.d or 0))
      if math.abs(be - te) <= 30 then return b end
    end
  end
  local b = { e = enc, n = name, t = t, p = {}, te = te }
  s.b[#s.b + 1] = b
  return b
end
-- 0.58.0: Eintrag nach dem Pull-Zeitpunkt (at; jeder schickt mit, wie lange der Pull her ist): derselbe Boss, +-20 s. Ohne Zeit
-- (aeltere Versionen): nach dem Ende wie 0.57.0. rec.b: Eintrag schon bekannt (CU direkt nach dem CP desselben Spielers).
function NL.ConsBossAt(s, rec)
  if rec.b then return rec.b end
  if not rec.at then return NL.ConsBoss(s, rec.e, rec.n, rec.t or (time() - (rec.d or 0)), rec.d) end
  for i = #s.b, math.max(1, #s.b - 15), -1 do
    local b = s.b[i]
    if type(b) == "table" and b.e == rec.e and math.abs((b.t or 0) - rec.at) <= 20 then return b end
  end
  local b = { e = rec.e, n = rec.n, t = rec.at, p = {}, te = rec.at + (rec.d or 0) }
  s.b[#s.b + 1] = b
  return b
end
NL.consCPLast = {}
function NL.ConsStore(who, rec)
  local s = NL.ConsSession(true)
  if not s then return end
  s.last = time()
  local b = NL.ConsBossAt(s, rec)
  if (not b.n or b.n == "") and rec.n and rec.n ~= "" then b.n = rec.n end
  b.d = math.max(b.d or 0, rec.d or 0)
  if rec.ok then b.ok = true end
  if rec.i and not b.i then b.i = rec.i end -- 0.61.0: Instanz je Bosskampf
  if rec.iid and not b.iid then b.iid = rec.iid end
  if rec.st and not b.st then b.st = rec.st end -- 0.57.0
  local p = type(b.p[who]) == "table" and b.p[who] or {} -- 0.57.0: zusammen mit dem Stand beim Pull (CP), egal was zuerst kommt
  p.a, p.s, p.u = rec.a, rec.s or {}, rec.u or {}
  if rec.pk then p.pk, p.go, p.am = rec.pk, rec.go, rec.am end -- (0.63.0: am)
  if rec.pr and NL.CONS_PROF[rec.pr] then p.pr = rec.pr end -- 0.58.0
  if rec.dead then p.dead = true end
  b.p[who] = p
  NL.ConsEvalFight(b, who)
  s.v = (s.v or 0) + 1
end
-- 0.57.0: Stand beim Pull eines anderen (CP)
function NL.ConsStorePull(who, rec)
  local s = NL.ConsSession(true)
  if not s then return end
  s.last = time()
  local b = NL.ConsBossAt(s, rec) -- 0.58.0: nach dem Pull-Zeitpunkt
  if (not b.n or b.n == "") and rec.n and rec.n ~= "" then b.n = rec.n end
  b.d = math.max(b.d or 0, rec.d or 0)
  if rec.i and not b.i then b.i = rec.i end -- 0.61.0: Instanz je Bosskampf
  if rec.iid and not b.iid then b.iid = rec.iid end
  local p = type(b.p[who]) == "table" and b.p[who] or {}
  p.pk, p.go, p.am = rec.pk, rec.go, rec.am -- (0.63.0: am)
  if not p.a then p.a = rec.a end
  if rec.pr and NL.CONS_PROF[rec.pr] then p.pr = rec.pr end -- 0.58.0: Spec beim Pull
  p.dead = rec.dead or nil
  b.p[who] = p
  NL.consCPLast[who] = { e = rec.e, b = b, at = time() }
  NL.ConsEvalFight(b, who)
  s.v = (s.v or 0) + 1
end

---------------------------------------------------------------
-- Empfangen
---------------------------------------------------------------
function NL.ConsCanView()
  return (CanEditDB(ME) or (IsInGroup() and NL.IsRaidLead and NL.IsRaidLead()) or IsAlwaysAllowed(ME)) and true or false
end
local function ParseAct(list, unow)
  local act = {}
  for _, x in ipairs(NL.Split(list or "", ",")) do
    local key, m = x:match("^([%dSWOYZA]%d*):(%d*)$")
    if key then
      local xp = (m ~= "") and (unow + tonumber(m) * 60) or nil
      local L, id = key:match("^([SWOYZA])(%d*)$")
      if L then
        act[L] = { id = tonumber(id), x = xp, k = L }
      else
        local n = tonumber(key)
        local c = n and NL.CONS[n]
        if c then act[n] = { id = n, x = xp, k = c.k } end
      end
    end
  end
  return act
end
function NL.ConsOnStatus(who, mine, msg)
  local f = { strsplit("\t", msg) }
  if tonumber(f[2]) ~= 1 then return end
  local unow = time()
  local st = { at = unow, prof = NL.CONS_PROF[f[3] or ""] and f[3] or nil, act = ParseAct(f[4], unow), bag = {} }
  for id, n in tostring(f[5] or ""):gmatch("(%d+):(%d+)") do st.bag[tonumber(id)] = tonumber(n) end
  NL.consSt[who] = st
  NL.consVis[who] = nil
  if NL.ConsRefreshSoon then NL.ConsRefreshSoon() end
end
function NL.ConsOnUptime(who, mine, msg)
  if mine or not NL.ConsCanView() or not NL.ConsTrackOn() then return end -- (0.58.0: nur, wenn NexLoot im Raid an ist)
  local f = { strsplit("\t", msg) }
  if tonumber(f[2]) ~= 1 then return end
  local rec = { e = tonumber(f[3]) or 0, a = tonumber(f[4]) or 0, s = {}, u = {}, ok = (f[7] == "1") or nil, n = NL.SuDec(f[8] or "") }
  for k, v in tostring(f[5] or ""):gmatch("([%dSWOYZ]+):(%d+)") do rec.s[tonumber(k) or k] = tonumber(v) end
  for k, v in tostring(f[6] or ""):gmatch("(%d+):(%d+)") do rec.u[tonumber(k)] = tonumber(v) end
  local fight = NL.consFight
  rec.d = (fight and fight.enc == rec.e) and (time() - fight.t0) or nil
  rec.t = time() - (rec.d or (rec.a + 5))
  local ago = tonumber(f[9]) -- 0.58.0: seit dem Pull (aeltere Versionen: fehlt)
  local dur = tonumber(f[10]) -- 0.61.0: Dauer des Kampfs (eine spaete oder nachgereichte Meldung macht ihn nicht laenger)
  rec.i, rec.iid = NL.ConsInstName(f[11])
  if ago then
    rec.at, rec.t, rec.d = time() - ago, time() - ago, (dur and dur > 0) and dur or ago
  else
    local cp = NL.consCPLast[who] -- (gerade kam der Stand beim Pull desselben Spielers: gleicher Kampf)
    if cp and cp.e == rec.e and time() - cp.at <= 10 then rec.b = cp.b end
  end
  NL.ConsStore(who, rec)
  if NL.ConsRefreshSoon then NL.ConsRefreshSoon() end
end
-- 0.57.0: Stand beim Pull (CP) - nur Offiziere und Raidleitung werten aus
function NL.ConsOnPull(who, mine, msg)
  if mine or not NL.ConsCanView() or not NL.ConsTrackOn() then return end -- (0.58.0: nur, wenn NexLoot im Raid an ist)
  local f = { strsplit("\t", msg) }
  if tonumber(f[2]) ~= 1 then return end
  local ago = math.max(0, tonumber(f[4]) or 0)
  local dur = tonumber(f[11]) -- 0.61.0: Dauer des Kampfs, Instanz
  local inm, iid = NL.ConsInstName(f[12])
  local pk, go, am = {}, {}, nil
  for x in tostring(f[6] or ""):gmatch("[^,]+") do
    if x:match("^A%d+$") then am = x elseif x:match("^[%dSWOYZ]%d*$") then pk[#pk + 1] = x end -- (0.63.0: Munition fuer sich)
  end
  for x in tostring(f[7] or ""):gmatch("[^,]+") do if x:match("^[%dSWOYZ]%d*:%d+$") then go[#go + 1] = x end end
  NL.ConsStorePull(who, { e = tonumber(f[3]) or 0, d = (dur and dur > 0) and dur or ago, t = time() - ago, at = time() - ago, a = tonumber(f[5]) or 0,
    pk = table.concat(pk, ","), am = am, go = table.concat(go, ","), n = NL.SuDec(f[8] or ""), pr = NL.CONS_PROF[f[9] or ""] and f[9] or nil,
    dead = (f[10] == "1") or nil, i = inm, iid = iid }) -- 0.58.0 (0.61.0: Dauer, Instanz)
  if NL.ConsRefreshSoon then NL.ConsRefreshSoon() end
end
NL.consAsked = -1000
function NL.ConsOnQuery(who, mine)
  if mine or not (CanHost(who) or CanEditDB(who)) then return end
  if GetTime() - NL.consAsked < 5 then return end
  NL.consAsked = GetTime()
  C_Timer.After(math.random(1, 30) / 10, function() NL.ConsSend(true); NL.ConsBagSend(true) end) -- (0.56.2: + Vorrat)
end
function NL.ConsAsk()
  if not (IsInRaid and IsInRaid()) then say("Abfragen geht nur im Raid.") return end
  Send("CQ", "mid")
  NL.ConsSend(true, "mid")
  NL.ConsBagSend(true) -- 0.56.2
end
NL.X_MSG = NL.X_MSG or {}
NL.X_MSG.CS = function(who, mine, msg) NL.ConsOnStatus(who, mine, msg) end
NL.X_MSG.CU = function(who, mine, msg) NL.ConsOnUptime(who, mine, msg) end
NL.X_MSG.CP = function(who, mine, msg) NL.ConsOnPull(who, mine, msg) end -- 0.57.0
NL.X_MSG.CQ = function(who, mine) NL.ConsOnQuery(who, mine) end

---------------------------------------------------------------
-- 0.61.0: Fehlende Kampf-Meldungen nachfordern. Offiziere und die Raidleitung merken sich beim Pull, wer im Raid und im selben
-- Gebiet ist. 25 s, 1:30 und 4 Minuten nach dem Kampf (nie waehrend eines Bosskampfs - dann sperrt WoW die Nachrichten) fragen sie bei
-- denen nach, deren Meldung fehlt (Stand beim Pull oder Kampfwerte): "CN\t1\t<Boss-ID>\t<Sekunden seit dem Pull>\t<Name,Name,...>"
-- ("CR" ist seit 0.58.0 schon vergeben: NexLoot in diesem Raid an/aus).
-- Jeder speichert seinen eigenen Kampf und schickt ihn noch einmal (an den Raid - alle Offiziere bekommen ihn). Gefragt wird nur, wer
-- NexLoot ab 0.61.0 hat (aeltere koennen nicht antworten; ohne NexLoot: keine Meldung). Fragt gerade ein anderer Offizier nach
-- demselben Kampf, setzt man eine Runde aus. Am 16.12. fehlten so bei Old Gloomlurker alle bis auf 3 (Meldungen verloren).
---------------------------------------------------------------
NL.CONS_ASK_AT = { 25, 90, 240 } -- (Sekunden nach dem Kampf)
NL.CONS_ASK_VER = "0.61.0"
NL.consAskSeen, NL.consResent = {}, {}
function NL.ConsAskLater(q)
  local at = NL.CONS_ASK_AT[q.k]
  if not at then return end
  q.end0 = q.end0 or time()
  C_Timer.After(math.max(1, q.end0 + at - time()), function()
    local ok, err = pcall(NL.ConsAskRun, q)
    if not ok and geterrorhandler then geterrorhandler()(err) end
  end)
end
-- kann er antworten? (NexLoot ab 0.61.0 - jetzt gemeldet oder fruher gemerkt)
function NL.ConsCanResend(n)
  local v = NL.versions[n] and NL.versions[n].v
  if not v and NexLootDB and type(NexLootDB.vers) == "table" and type(NexLootDB.vers[n]) == "table" then v = NexLootDB.vers[n].v end
  return v ~= nil and NL.VerNum(v) >= NL.VerNum(NL.CONS_ASK_VER)
end
-- Eintrag des Kampfs in der eigenen Session (Boss, Pull-Zeit +-20 s)
function NL.ConsFindFight(e, at, who)
  local db = NL.ConsDB()
  local sess = db and db.sess or {}
  for si = #sess, math.max(1, #sess - 1), -1 do
    local s = sess[si]
    local bl = type(s) == "table" and type(s.b) == "table" and s.b or {}
    for i = #bl, math.max(1, #bl - 40), -1 do
      local b = bl[i]
      if type(b) == "table" and b.e == e and math.abs((tonumber(b.t) or 0) - at) <= 20 and type(b.p) == "table" and (not who or type(b.p[who]) == "table") then
        return b
      end
    end
  end
  return nil
end
function NL.ConsAskRun(q)
  if not (NexLootDB and IsInRaid and IsInRaid()) or not NL.ConsCanView() or not NL.ConsTrackOn() then return end
  if NL.EncounterOn() or NL.consFight then -- (Bosskampf: danach)
    q.wait = (q.wait or 0) + 1
    if q.wait <= 120 then C_Timer.After(10, function() pcall(NL.ConsAskRun, q) end) end
    return
  end
  local now = time()
  for _, x in ipairs(NL.consAskSeen) do -- ein anderer Offizier fragt gerade nach demselben Kampf: diese Runde aussetzen
    if x.e == q.e and math.abs(x.at - q.t) <= 20 and now - x.when < 45 then
      q.k = q.k + 1
      return NL.ConsAskLater(q)
    end
  end
  local b = NL.ConsFindFight(q.e, q.t)
  if not b then return end
  local raid, miss = Roster(), {}
  for _, n in ipairs(q.ros or {}) do
    local p = b.p[n]
    if raid[n] and not (type(p) == "table" and p.pk and p.s) and NL.ConsCanResend(n) then miss[#miss + 1] = n end
  end
  if #miss > 0 then
    NL.ConsAskSend(q, miss)
    if not q.told then
      q.told = true
      say(T("Bosskampf %s: Meldung fehlt von %s - nachgefragt.", q.n or ("#" .. q.e), table.concat(miss, ", ")))
    end
  end
  q.k = q.k + 1
  if #miss > 0 then NL.ConsAskLater(q) end
end
function NL.ConsAskSend(q, names)
  local head = "CN\t1\t" .. q.e .. "\t" .. math.max(0, time() - q.t) .. "\t"
  local cur = ""
  for _, n in ipairs(names) do
    local x = NL.SuEnc(n)
    if cur ~= "" and #head + #cur + 1 + #x > 250 then
      Send(head .. cur, "mid")
      cur = ""
    end
    cur = (cur == "") and x or (cur .. "," .. x)
  end
  if cur ~= "" then Send(head .. cur, "mid") end
end
-- Nachfrage: bin ich gemeint, schicke ich meinen gespeicherten Kampf noch einmal (je Kampf hoechstens 3x, nicht oefter als alle 45 s)
function NL.ConsOnAsk(who, mine, msg)
  if mine then return end
  local f = { strsplit("\t", msg) }
  if tonumber(f[2]) ~= 1 then return end
  local e, ago = tonumber(f[3]), tonumber(f[4])
  if not (e and ago) then return end
  local at = time() - ago
  NL.consAskSeen[#NL.consAskSeen + 1] = { e = e, at = at, when = time() }
  while #NL.consAskSeen > 20 do table.remove(NL.consAskSeen, 1) end
  local meant = false
  for _, x in ipairs(NL.Split(f[5] or "", ",")) do if x ~= "" and NL.SuDec(x) == ME then meant = true break end end
  if not meant or NL.ConsOff() then return end
  local b = NL.ConsFindFight(e, at, ME)
  if not b then return end
  local pend = "\t1\t" .. e .. "\t" -- (die Meldung wartet noch bei mir - z. B. Sperre im Bosskampf: geht ohnehin raus)
  for _, m in ipairs(midQueue or {}) do
    local x = type(m) == "table" and m.msg
    if type(x) == "string" and (x:sub(1, 2) == "CP" or x:sub(1, 2) == "CU") and x:sub(3, 2 + #pend) == pend then return end
  end
  local key = e .. "@" .. tostring(b.t)
  local last = NL.consResent[key]
  if last and (last.n >= 3 or time() - last.at < 45) then return end
  NL.consResent[key] = { n = (last and last.n or 0) + 1, at = time() }
  local p = b.p[ME]
  local rec = { e = b.e, n = b.n, t = b.t, d = b.d, ok = b.ok, a = p.a, s = p.s, u = p.u, pk = p.pk, am = p.am, go = p.go, pr = p.pr, dead = p.dead, iid = b.iid }
  C_Timer.After(math.random(0, 20) / 10, function()
    NL.ConsSendPull(rec, true)
    NL.ConsSendUptime(rec, true)
  end)
end
NL.X_MSG.CN = function(who, mine, msg) NL.ConsOnAsk(who, mine, msg) end
NL.X_MSG.CR = function(who, mine, msg) NL.ConsOnUse(who, mine, msg) end -- 0.58.0: NexLoot in diesem Raid an/aus
NL.X_MSG.CB = function(who, mine, msg) NL.ConsOnBag(who, mine, msg) end -- 0.56.2: Vorrat (0.56.18: eigener Name)
NL.X_MSG.CV = function(who, mine, msg) NL.ConsOnBag(who, mine, msg) end -- Vorrat von Spielern mit 0.56.2 bis 0.56.17 (Messages.lua
-- trennt ihn von den Stimmen des Council)
NL.X_MSG.CX = function(who, mine, msg) NL.ConsOnQuiet(who, mine, msg) end -- 0.56.15: Raidleitung: Hinweise aus/an

-- Offiziere: sichtbare Buffs der Spieler ohne NexLoot (ausserhalb des Kampfs, Waffen sieht man nicht)
function NL.ConsScanOthers()
  if not (IsInRaid and IsInRaid()) or (InCombatLockdown and InCombatLockdown()) then return end
  local unow = time()
  for _, u in ipairs(GroupUnits()) do
    if not IsMe(u) then
      local n = UnitKey(u)
      local st = n and NL.consSt[n]
      local seen = not UnitIsVisible or Plain(UnitIsVisible(u)) -- (zu weit weg: Buffs nicht lesbar - lieber unbekannt als "fehlt")
      if n and seen and (not st or unow - st.at > 3 * 3600) then
        local act = NL.ConsScanUnit(u)
        NL.consVis[n] = { at = unow, act = act }
      end
    end
  end
end

---------------------------------------------------------------
-- Auswerten: je Platz der Pflichtliste ok / low (laeuft bald ab) / miss (fehlt) / off (keine Pflicht, nicht da) / unk (unbekannt)
---------------------------------------------------------------
function NL.ConsSlotMatch(s, act)
  if not act then return nil end
  if s.k == "A" then return (act.A and (act.A.id or 0) > 0 and Has(s.i, act.A.id)) and act.A or nil end -- 0.63.0: was anliegt
  if s.k == "S" then return act.S end -- 0.58.1: jedes Essen (Satt) zaehlt wieder - die Items des Platzes sind nur der Vorschlag
  if s.k == "W" or s.k == "O" then
    -- 0.58.1: auf dieser Hand Stein/Oel (W/O) oder Gift & Co. (Y/Z): wo jedes zaehlt, irgendeins - sonst eins aus der Liste
    -- (ein unbekannter Stein / ein unbekanntes Oel zaehlt auch)
    local best
    for _, k in ipairs((s.k == "W") and { "W", "Y" } or { "O", "Z" }) do
      local a = act[k]
      if a and (#(s.i or {}) == 0 or (k == s.k and not a.id) or (a.id and Has(s.i, a.id))) and (not best or (a.x or 1e12) > (best.x or 1e12)) then
        best = a
      end
    end
    return best
  end
  local best
  if s.k == "F" then
    for _, a in pairs(act) do
      if a.k == "F" and (#(s.i or {}) == 0 or Has(s.i, a.id)) and (not best or (a.x or 1e12) > (best.x or 1e12)) then best = a end
    end
    return best
  end
  for _, id in ipairs(s.i or {}) do
    local a = act[id]
    local c = NL.CONS[id]
    if c and (c.k == "W" or c.k == "V") then -- 0.56.13: Stein/Oel in einer Kategorie (z. B. Feuerstein): auf einer der Waffen
      for _, h in ipairs({ "W", "O", "Y", "Z" }) do -- (0.58.1: auch Gift & Co. neben Stein/Oel)
        local w = act[h]
        if w and w.id == id and (not a or (w.x or 1e12) > (a.x or 1e12)) then a = w end
      end
    end
    if a and (not best or (a.x or 1e12) > (best.x or 1e12)) then best = a end
  end
  return best
end
-- 0.63.0: steht in der Liste nichts fuer die Waffe dieses Jaegers (z. B. nur Pfeile, und er hat ein Gewehr)? Dann zaehlt der Platz nicht
function NL.ConsAmmoNA(s, act)
  local t = act and act.A and NL.AmmoType(act.A.id)
  if not t then return false end
  for _, id in ipairs(s.i or {}) do if NL.AmmoType(id) == t then return false end end
  return true
end
-- 0.63.0: Munition live: was anliegt, sonst was in der Tasche ist (zweites Ergebnis true: dabei, aber nicht angelegt; drittes true:
-- unbekannt, aeltere Version). kind = nur Pfeile ("A") oder Kugeln ("B") - die eigene Waffe
function NL.ConsAmmoState(s, act, bag, kind)
  local a = NL.ConsSlotMatch(s, act)
  if a then return a end
  if NL.ConsAmmoNA(s, act) then return nil, false, true end
  for _, id in ipairs(s.i or {}) do
    local x = NL.AMMO_BY and NL.AMMO_BY[id]
    if bag and (tonumber(bag[id]) or 0) > 0 and not (kind and x and x.k ~= kind) then return { k = "A", id = id }, true end
  end
  return nil, false, act ~= nil and act.A == nil
end
local function SlotSecs(s, sec)
  if s.k == "S" or s.k == "W" or s.k == "O" then return sec[s.k] or 0 end
  local best = 0
  if s.k == "F" then
    for k, v in pairs(sec) do
      local c = type(k) == "number" and NL.CONS[k]
      if c and c.k == "F" and (#(s.i or {}) == 0 or Has(s.i, k)) and v > best then best = v end
    end
    return best
  end
  for _, id in ipairs(s.i or {}) do
    local v = sec[id]
    if v and v > best then best = v end
  end
  return best
end
---------------------------------------------------------------
-- 0.57.0: Bosskaempfe statt Uptime. Jeder Pull ist ein Bosskampf (Kill oder Wipe). "Nicht voll": beim Pull fehlte ein
-- Pflicht-Platz der Pflichtliste des Spielers (Klasse und Spec). Was im Kampf auslief (solange er lebte), ist nur ein Hinweis.
-- Wer beim Pull tot war, hat keinen Eintrag (zaehlt nicht).
---------------------------------------------------------------
-- Platz als Text: "Art|Gruppe|Name|Symbol" (in jeder Spielsprache gleich - fuer die Webapp)
function NL.ConsSlotDesc(s)
  local n = (type(s.n) == "string" and s.n ~= "") and (s.n:gsub("[|;,]", "/")) or ""
  return tostring(s.k) .. "|" .. (s.g or "") .. "|" .. n .. "|" .. (tonumber(s.p) and tostring(s.p) or "")
end
function NL.ConsDescSlot(d) -- (nur zum Anzeigen)
  local k, g, n, p = tostring(d or ""):match("^([^|]*)|([^|]*)|([^|]*)|?([^|]*)$")
  return { k = k or "?", g = (g and g ~= "") and g or nil, n = (n and n ~= "") and n or nil, p = tonumber(p) }
end
function NL.ConsDescShort(d) return NL.ConsSlotShort(NL.ConsDescSlot(d)) end
function NL.ConsDescName(d) return NL.ConsSlotName(NL.ConsDescSlot(d)) end
-- Stand beim Pull: lesbar - so; im Kampf geheim - der letzte lesbare Stand von davor (ohne Abgelaufenes)
function NL.ConsPullState(act, ok)
  local src, out, unow = {}, {}, time()
  for k, a in pairs(act or {}) do src[k] = a end
  if not ok and NL.consMe and type(NL.consMe.act) == "table" then
    for k, a in pairs(NL.consMe.act) do if src[k] == nil then src[k] = a end end
  end
  for k, a in pairs(src) do if not (a.x and a.x <= unow) then out[k] = a end end
  return out
end
-- (0.63.0: ohne die Munition - Companion App bis 1.22.2 und Datenbank davor verwerfen sonst die ganze Liste)
function NL.ConsPullKeys(pull)
  local l = {}
  for k, a in pairs(pull or {}) do if k ~= "A" then l[#l + 1] = KeyOf(k, a) end end
  table.sort(l)
  return table.concat(l, ",")
end
function NL.ConsGoneKeys(gone)
  local l = {}
  for k, sec in pairs(gone or {}) do l[#l + 1] = tostring(k) .. ":" .. math.floor(sec) end
  table.sort(l)
  return table.concat(l, ",")
end
-- ein Kampf eines Spielers: { m = { Platz, ... } fehlte beim Pull, x = { [Platz] = Sekunde } lief aus, ap = ungefaehr } oder nil
function NL.ConsFightEval(p, slots)
  if type(p) ~= "table" then return nil end
  local req = {}
  for _, s in ipairs(slots or {}) do
    if s.on and not (s.own and #(s.i or {}) == 0) then req[#req + 1] = s end
  end
  local ev = { m = {}, x = {}, q = #req } -- (0.61.0: q = so viele Pflicht-Plaetze - fuer die Quote in der Discord-Zusammenfassung)
  if type(p.pk) == "string" then
    local pk = p.pk .. ((type(p.am) == "string" and p.am ~= "") and ("," .. p.am) or "") -- (0.63.0: Munition steht fuer sich)
    local act = ParseAct((pk:gsub("([^,]+)", "%1:")), time())
    local go = {}
    for k, v in tostring(p.go or ""):gmatch("([%dSWOYZ]+):(%d+)") do go[tonumber(k) or k] = tonumber(v) end
    for _, s in ipairs(req) do
      local a = NL.ConsSlotMatch(s, act)
      if s.k == "A" and not a and (not act.A or NL.ConsAmmoNA(s, act)) then
        ev.q = ev.q - 1 -- 0.63.0: Munition nicht gemeldet (aeltere Version) oder nichts fuer seine Waffe in der Liste: zaehlt nicht
      elseif not a then
        ev.m[#ev.m + 1] = NL.ConsSlotDesc(s)
      else
        local key = (a.k == "S" or a.k == "W" or a.k == "O" or a.k == "Y" or a.k == "Z") and a.k or a.id
        if key ~= nil and go[key] then ev.x[NL.ConsSlotDesc(s)] = go[key] end
      end
    end
  elseif type(p.s) == "table" and (tonumber(p.a) or 0) > 0 then -- (aeltere Version ohne Stand beim Pull: fehlte den ganzen Kampf)
    ev.ap = true
    for _, s in ipairs(req) do
      if s.k == "A" then ev.q = ev.q - 1 elseif SlotSecs(s, p.s) == 0 then ev.m[#ev.m + 1] = NL.ConsSlotDesc(s) end
    end
  else
    return nil
  end
  return ev
end
-- 0.58.0: Spec eines Kampfs - von einem Offizier festgelegt (pro), beim Pull gemeldet (pr), sonst die beim ersten Auswerten
function NL.ConsFightProf(p, who)
  if type(p) == "table" then
    if type(p.pro) == "string" and NL.CONS_PROF[p.pro] then return p.pro end
    if type(p.pr) == "string" and NL.CONS_PROF[p.pr] then return p.pr end
    if type(p.pr0) == "string" and NL.CONS_PROF[p.pr0] then return p.pr0 end -- (so war es vor dem ersten Festlegen ausgewertet)
    if type(p.ev) == "table" and type(p.ev.pr) == "string" and NL.CONS_PROF[p.ev.pr] then return p.ev.pr end
  end
  return NL.ConsProfOf(who)
end
function NL.ConsEvalFight(b, who)
  local p = b and b.p and b.p[who]
  if type(p) ~= "table" then return nil end
  if p.dead then p.ev = nil return nil end -- 0.58.0: beim Pull tot - zaehlt nicht
  local prof = NL.ConsFightProf(p, who)
  local ev = NL.ConsFightEval(p, (NL.ConsReq(prof)))
  if ev then ev.pr, ev.rv = prof, NL.ConsReqVer(prof) end -- (0.60.4: mit welchem Stand der Pflichtliste)
  p.ev = ev
  return ev
end
-- 0.60.4: Pflichtliste seit der Auswertung geaendert? Dann neu auswerten - aber nur entlastend: was jetzt zaehlt (z. B. ein weiteres
-- Flaeschchen), fehlt nicht mehr; Plaetze, die neu dazukamen, fehlen nachtraeglich nicht (es zaehlt, was vorher gefehlt hat).
-- -> true, wenn sich etwas geaendert hat
function NL.ConsFightReeval(b, who)
  local p = b and b.p and b.p[who]
  if type(p) ~= "table" or type(p.ev) ~= "table" or p.dead then return false end
  local prof = NL.ConsFightProf(p, who)
  local ver = NL.ConsReqVer(prof)
  if p.ev.rv == ver and p.ev.pr == prof then return false end
  local old = p.ev
  local ev = NL.ConsFightEval(p, (NL.ConsReq(prof)))
  if not ev then old.rv = ver return false end
  local had = {}
  for _, d in ipairs(old.m or {}) do had[(tostring(d):match("^([^|]*|[^|]*|[^|]*)")) or d] = true end
  local m = {}
  for _, d in ipairs(ev.m or {}) do if had[(tostring(d):match("^([^|]*|[^|]*|[^|]*)")) or d] then m[#m + 1] = d end end
  ev.m, ev.pr, ev.rv = m, prof, ver
  if ev.x and old.x then -- (Hinweise „lief aus“ auch nur fuer Plaetze, die es vorher schon gab)
    local x = {}
    for d, sec in pairs(ev.x) do if old.x[d] ~= nil then x[d] = sec end end
    ev.x = x
  end
  p.ev = ev
  return #m ~= #(old.m or {})
end
-- 0.58.0: Pulls unter 20 s zaehlen nicht (Schalter im Fenster, Standard: an); Boss eines Eintrags
function NL.ConsShortOn() local db = NL.ConsDB() return not (db and db.shortOff) end
function NL.ConsIsShort(b) return (tonumber(b and b.d) or 0) > 0 and b.d < 20 end
function NL.ConsBossKey(b) return (tonumber(b.e) or 0) ~= 0 and tostring(b.e) or ("n:" .. tostring(b.n or "?")) end
-- 0.58.0: Spec fuer einen Spieler festlegen (Offiziere; nachtraeglich, z. B. fuer Abende vor 0.58) - fuer die Kaempfe in fights
-- (Liste von Eintraegen), prof = nil: wie gemeldet
function NL.ConsSetFightSpec(sess, fights, who, prof)
  local n = 0
  for _, b in ipairs(fights or {}) do
    local p = type(b) == "table" and type(b.p) == "table" and b.p[who]
    if type(p) == "table" and not p.dead then
      if not p.pr and not p.pr0 then -- (aeltere Abende ohne gemeldete Spec: merken, womit ausgewertet war - fuer "wie gemeldet")
        p.pr0 = (type(p.ev) == "table" and NL.CONS_PROF[p.ev.pr or ""] and p.ev.pr) or NL.ConsProfOf(who)
      end
      p.pro = (prof and NL.CONS_PROF[prof]) and prof or nil
      NL.ConsEvalFight(b, who)
      n = n + 1
    end
  end
  if n > 0 and type(sess) == "table" then sess.v = (sess.v or 0) + 1 end
  return n
end
-- 0.58.0: aufraeumen - bis 0.56 landete, wer bei einem Wipe frueh tot war, manchmal in einem eigenen Eintrag (ohne Dauer, nach dem
-- Ende des Kampfs gekommen). So ein Eintrag gehoert zum Pull davor: derselbe Boss, bis 3 Minuten nach dessen Ende, niemand doppelt,
-- gleich ausgegangen (Kill/Wipe).
function NL.ConsFightsMerge(s)
  if type(s) ~= "table" or type(s.b) ~= "table" then return 0 end
  local n, again = 0, true
  while again do
    again = false
    local l = {}
    for _, b in ipairs(s.b) do if type(b) == "table" and type(b.p) == "table" then l[#l + 1] = b end end
    table.sort(l, function(x, y) return (x.t or 0) < (y.t or 0) end)
    for k = 2, #l do
      local x = l[k]
      if (tonumber(x.d) or 0) == 0 then
        local y
        for j = k - 1, 1, -1 do if l[j].e == x.e then y = l[j] break end end
        if y and (x.t or 0) - (y.t or 0) <= (tonumber(y.d) or 0) + 180 and (x.ok and true or false) == (y.ok and true or false) then
          local dup = false
          for name in pairs(x.p) do if y.p[name] then dup = true break end end
          if not dup then
            for name, p in pairs(x.p) do y.p[name] = p end
            for i = #s.b, 1, -1 do if s.b[i] == x then table.remove(s.b, i) end end
            n, again = n + 1, true
            break
          end
        end
      end
    end
  end
  if n > 0 then s.v = (s.v or 0) + 1 end
  return n
end
-- Bosskaempfe eines Abends: Liste (jeder Pull einzeln, nach Zeit) und je Spieler { n, bad, miss = { [Platz] = Anzahl }, ran,
-- cells = { [Kampf] = Auswertung }, list = { { b, ev } nicht voll } }. Aeltere Eintraege ohne Auswertung: hier ausgewertet.
-- 0.58.0: boss = nur dieser Boss (NL.ConsBossKey), Pulls unter 20 s zaehlen nicht (wenn eingeschaltet). Drittes Ergebnis: wie
-- viele kurze Pulls weggelassen wurden. Je Spieler zusaetzlich: dead = { [Kampf] = true } (beim Pull tot), specs = { Profil, ... }.
NL.consFCache = setmetatable({}, { __mode = "k" })
function NL.ConsSessionFights(sess, boss)
  if type(sess) ~= "table" then return {}, {}, 0 end
  local short = NL.ConsShortOn()
  local ck = tostring(boss or "") .. (short and "|s" or "|")
  local cc = NL.consFCache[sess]
  local c = cc and cc[ck]
  if c and c.v == (sess.v or 0) and GetTime() - c.at < 30 then return c.fights, c.per, c.short end
  local fights, per, nShort = {}, {}, 0
  for _, b in ipairs(sess.b or {}) do
    if type(b) == "table" and type(b.p) == "table" and (boss == nil or NL.ConsBossKey(b) == boss) then
      if short and NL.ConsIsShort(b) then nShort = nShort + 1 else fights[#fights + 1] = b end
    end
  end
  table.sort(fights, function(a, b) return (a.t or 0) < (b.t or 0) end)
  for _, b in ipairs(fights) do
    for name, p in pairs(b.p) do
      if type(p) == "table" and p.dead then -- 0.58.0: beim Pull tot
        local o = per[name] or { n = 0, bad = 0, miss = {}, ran = {}, cells = {}, list = {}, dead = {}, specs = {} }
        per[name] = o
        o.dead[b] = true
      end
      local ev = type(p) == "table" and not p.dead and (p.ev or NL.ConsFightEval(p, (NL.ConsReq(NL.ConsFightProf(p, name))))) or nil
      if ev then
        local o = per[name]
        if not o then
          o = { n = 0, bad = 0, miss = {}, ran = {}, cells = {}, list = {}, dead = {}, specs = {} }
          per[name] = o
        end
        o.n = o.n + 1
        o.cells[b] = ev
        local pr = ev.pr or NL.ConsFightProf(p, name) -- 0.58.0: Specs in diesen Kaempfen (in der Reihenfolge)
        if pr and o.specs[#o.specs] ~= pr then
          local seen = false
          for _, x in ipairs(o.specs) do if x == pr then seen = true end end
          if not seen then o.specs[#o.specs + 1] = pr end
        end
        if #ev.m > 0 then
          o.bad = o.bad + 1
          o.list[#o.list + 1] = { b = b, ev = ev }
          for _, d in ipairs(ev.m) do local k = NL.ConsDescShort(d); o.miss[k] = (o.miss[k] or 0) + 1 end
        end
        for d in pairs(ev.x or {}) do local k = NL.ConsDescShort(d); o.ran[k] = (o.ran[k] or 0) + 1 end
      end
    end
  end
  NL.consFCache[sess] = cc or {}
  NL.consFCache[sess][ck] = { v = sess.v or 0, at = GetTime(), fights = fights, per = per, short = nShort }
  return fights, per, nShort
end
-- 0.58.0: Bosse eines Abends (Reihenfolge des ersten Pulls): { key, n = Name, pulls, kill, short }
function NL.ConsSessionBosses(sess)
  local l, by = {}, {}
  if type(sess) ~= "table" then return l end
  local sorted = {}
  for _, b in ipairs(sess.b or {}) do if type(b) == "table" and type(b.p) == "table" then sorted[#sorted + 1] = b end end
  table.sort(sorted, function(a, b) return (a.t or 0) < (b.t or 0) end)
  local short = NL.ConsShortOn()
  for _, b in ipairs(sorted) do
    local k = NL.ConsBossKey(b)
    local x = by[k]
    if not x then x = { key = k, n = b.n, pulls = 0, kill = false, short = 0 }; by[k] = x; l[#l + 1] = x end
    if short and NL.ConsIsShort(b) then x.short = x.short + 1 else x.pulls = x.pulls + 1 end
    if b.ok then x.kill = true end
    if (not x.n or x.n == "") and b.n then x.n = b.n end
  end
  return l
end
function NL.ConsFightsOf(name, sess)
  local _, per = NL.ConsSessionFights(sess or NL.ConsSession(false))
  return per[name]
end
-- "Essen 3× · Nebenhand 1×"
function NL.ConsMostText(map, max, sep)
  local l = {}
  for k, v in pairs(map or {}) do l[#l + 1] = { k = k, v = v } end
  table.sort(l, function(a, b) if a.v ~= b.v then return a.v > b.v end return a.k < b.k end)
  local out = {}
  for i = 1, math.min(#l, max or 99) do out[#out + 1] = l[i].k .. " " .. l[i].v .. "×" end
  return table.concat(out, sep or " · ")
end
-- Bossname kurz fuer den Spaltenkopf (wdt Pixel): "Bandalar, Summit Guardian" -> "Bandalar"
function NL.ConsBossShort(name, wdt)
  local s = tostring(name or "?"):gsub(",.*$", "")
  s = s:gsub("^[Tt]he ", ""):gsub("^Old ", ""):gsub("^Der ", ""):gsub("^Die ", ""):gsub("^Das ", "")
  local max = math.max(3, math.floor((wdt or 60) / 6))
  if #s <= max then return s end
  local first = s:match("^(%S+)") or s
  if #first <= max then return first end
  return NL.Utf8Cut(first, max - 1) .. "."
end
-- anfluestern, was bei einem Pull gefehlt hat (Klick auf ein Feld)
function NL.ConsFightWhisper(name, b, ev)
  local l = {}
  for _, d in ipairs(ev and ev.m or {}) do l[#l + 1] = NL.ConsDescName(d) end
  if #l == 0 then return false end
  local txt = T("Beim Pull von %s (%s) fehlte dir: %s.", tostring(b.n or "?"), date("%H:%M", b.t or time()), table.concat(l, ", "))
  if name == ME then say(txt) else NL.Whisper(name, "[NexLoot] " .. txt); say(T("%s angeflüstert.", name)) end
  return true
end
-- der Abend im Raid-Chat: wer nicht immer voll war und was am haeufigsten fehlte
function NL.ConsFightsReport(sess, boss)
  if not (IsInRaid and IsInRaid()) then say("Das geht nur im Raid.") return end
  local fights, per = NL.ConsSessionFights(sess, boss)
  if #fights == 0 then say(T("Noch keine Bosskämpfe an diesem Abend.")) return end
  local l = {}
  for n, o in pairs(per) do if o.bad > 0 then l[#l + 1] = { n = n, o = o } end end
  table.sort(l, function(a, b) if a.o.bad ~= b.o.bad then return a.o.bad > b.o.bad end return a.n < b.n end)
  local head = "[NexLoot] " .. (boss and (#fights == 1 and T("Consumables, %s, 1 Pull:", NL.Utf8Cut(tostring(fights[1].n or "?"), 40))
    or T("Consumables, %s, %d Pulls:", NL.Utf8Cut(tostring(fights[1].n or "?"), 40), #fights))
    or T("Consumables, %d Bosskämpfe:", #fights)) .. " " -- 0.58.0: auch fuer einen Boss
  if #l == 0 then NL.ChatSend(head .. T("alle hatten beim Pull immer alle Pflicht-Buffs drin."), "RAID") return end
  local lines, cur = {}, head .. T("nicht immer voll -")
  for _, x in ipairs(l) do
    local part = " " .. (x.n:match("^(%S+)") or x.n) .. " " .. x.o.bad .. "/" .. x.o.n .. " (" .. NL.ConsMostText(x.o.miss, 2, ", ") .. ");"
    if #cur + #part > 240 then lines[#lines + 1] = cur; cur = "[NexLoot]" .. part else cur = cur .. part end
  end
  lines[#lines + 1] = cur
  NL.annGen = (NL.annGen or 0) + 1
  local gen = NL.annGen
  NL.ChatSend(lines[1], "RAID")
  for i = 2, math.min(#lines, 6) do
    C_Timer.After((i - 1) * (NL.ANN_GAP or 0.25), function()
      if gen == NL.annGen and IsInRaid() then NL.ChatSend(lines[i], "RAID") end
    end)
  end
  return lines
end
-- nach dem Login einmal: aeltere Bosskaempfe (vor 0.57.0) auswerten, damit die Companion-App sie in die Webapp bringt
function NL.ConsFightsMigrate()
  local db = NL.ConsDB()
  if not db then return 0 end
  local n = 0
  for _, sess in ipairs(db.sess or {}) do -- 0.58.0: erst geteilte Pulls zusammenlegen (einmal je Abend)
    if type(sess) == "table" and not sess.m58 then NL.ConsFightsMerge(sess); sess.m58 = true end
  end
  for _, sess in ipairs(db.sess or {}) do
    for _, b in ipairs(type(sess) == "table" and sess.b or {}) do
      for who, p in pairs(type(b) == "table" and type(b.p) == "table" and b.p or {}) do
        if type(p) == "table" and p.ev == nil and NL.ConsEvalFight(b, who) then n = n + 1
        elseif type(p) == "table" and NL.ConsFightReeval(b, who) then n = n + 1 end -- 0.60.4: Pflichtliste geaendert
      end
    end
  end
  return n
end
C_Timer.After(30, function() if NexLootDB then pcall(NL.ConsFightsMigrate) end end)
function NL.ConsEval(name)
  local prof = NL.ConsProfOf(name)
  local st = NL.consSt[name]
  if name == ME then
    local act, ok = NL.ConsScanSelf()
    st = (ok or not NL.consMe) and { act = act, at = time(), prof = prof } or NL.consMe
  end
  local vis = (not st) and NL.consVis[name] or nil
  local act = (st and st.act) or (vis and vis.act) or nil
  local slots = {}
  for _, s in ipairs((NL.ConsReq(prof))) do -- (0.56.6: leere eigene Kategorie zaehlt nicht)
    if not (s.own and #(s.i or {}) == 0) then slots[#slots + 1] = s end
  end
  local warn = (NL.ConsDB() or {}).warn or 5
  local unow = time()
  local res = { name = name, prof = prof, nl = st ~= nil, vis = vis ~= nil, cells = {}, miss = 0, low = 0, missing = {}, lows = {}, st = st,
    short = 0, shorts = {} }
  -- 0.56.2: Vorrat in der Tasche (eigener: gezaehlt, andere: gemeldet; aeltere Versionen melden mit CS nur Traenke & Co.)
  local bg = (name == ME) and { c = NL.ConsBagScan() } or NL.consBag[name]
  res.bag = (bg and bg.c) or (st and st.bag) or nil
  res.bagFull = bg ~= nil
  for _, s in ipairs(slots) do
    local a, swap, unk
    if s.k == "A" then -- 0.63.0
      a, swap, unk = NL.ConsAmmoState(s, act, res.bag, name == ME and NL.AmmoKind and NL.AmmoKind() or nil)
      if not a and not res.bagFull then unk = true end -- (Vorrat noch nicht gemeldet: vielleicht ist die gute in der Tasche)
    else a = NL.ConsSlotMatch(s, act) end
    if a and a.x and a.x <= unow then a = nil end
    local state
    if not act then
      state = "unk"
    elseif a then
      state = (a.x and a.x - unow < warn * 60) and "low" or "ok"
    elseif unk or ((s.k == "W" or s.k == "O") and not st) then
      state = s.on and "unk" or "off"
    else
      state = s.on and "miss" or "off"
    end
    if s.on then
      if swap then res.swap = (res.swap or 0) + 1 end -- 0.63.0
      if state == "miss" then
        res.miss = res.miss + 1
        res.missing[#res.missing + 1] = s
      elseif state == "low" then
        res.low = res.low + 1
        res.lows[#res.lows + 1] = { s = s, a = a }
      end
    end
    local nb = res.bagFull and NL.ConsSlotBag(s, res.bag) or nil
    local short = false
    if nb and s.on then
      local need = NL.ConsStockNeed(s.k)
      if need > 0 and nb < need then
        short = true
        res.short = res.short + 1
        res.shorts[#res.shorts + 1] = { s = s, n = nb, need = need }
      end
    end
    res.cells[#res.cells + 1] = { s = s, a = a, st = state, n = nb, short = short, swap = swap or nil } -- (swap: dabei, nicht angelegt)
  end
  res.fs = NL.ConsFightsOf(name) -- 0.57.0: Bosskaempfe heute (statt Uptime)
  local sess = NL.ConsSession(false)
  local lastB = sess and sess.b[#sess.b]
  res.used = lastB and lastB.p[name] and lastB.p[name].u or nil
  return res
end
-- "Fläschchen, Elixier (Heilung)" / "Essen (3 Min.)"
function NL.ConsMissText(res)
  local m = {}
  for _, s in ipairs(res.missing) do m[#m + 1] = NL.ConsSlotShort(s) end
  return table.concat(m, ", ")
end
function NL.ConsLowText(res)
  local unow, m = time(), {}
  for _, l in ipairs(res.lows) do
    m[#m + 1] = T("%s (%d Min.)", NL.ConsSlotShort(l.s), math.max(0, math.ceil(((l.a.x or unow) - unow) / 60)))
  end
  return table.concat(m, ", ")
end
function NL.ConsRaidNames()
  local out = {}
  for _, u in ipairs(GroupUnits()) do
    local n = IsMe(u) and ME or UnitKey(u)
    if n then out[#out + 1] = n end
  end
  return out
end
-- jedem im Raid, fuer den text(Auswertung) etwas liefert, das anfluestern (sich selbst: im Chat); Anzahl
local function WhisperEach(text)
  local n = 0
  for _, name in ipairs(NL.ConsRaidNames()) do
    local txt = text(NL.ConsEval(name))
    if txt then
      if name == ME then say(txt) else NL.Whisper(name, "[NexLoot] " .. txt) end
      n = n + 1
    end
  end
  return n
end
-- Fehlende anfluestern (Knopf, Bereitschaftscheck): nur wem eine Pflicht fehlt oder bald ablaeuft
function NL.ConsWhisperMissing(quiet)
  local n = WhisperEach(function(res)
    if res.miss == 0 and res.low == 0 then return nil end
    local parts = {}
    if res.miss > 0 then parts[#parts + 1] = T("Dir fehlt: %s.", NL.ConsMissText(res)) end
    if res.low > 0 then parts[#parts + 1] = T("Läuft bald ab: %s.", NL.ConsLowText(res)) end
    return table.concat(parts, " ")
  end)
  if not quiet then say(T("%d Spieler angeflüstert.", n)) end
  return n
end
-- 0.56.2: "Fläschchen 1 (mind. 2), Essen 0 (mind. 5)"
function NL.ConsShortText(res)
  local m = {}
  for _, x in ipairs(res.shorts) do m[#m + 1] = T("%s %d (mind. %d)", NL.ConsSlotShort(x.s), x.n, x.need) end
  return table.concat(m, ", ")
end
-- 0.56.2: knappen Vorrat anfluestern (Knopf): wer von einem Pflicht-Consumable weniger in der Tasche hat als eingestellt
function NL.ConsWhisperShort()
  local n = WhisperEach(function(res) return res.short > 0 and T("Dein Vorrat ist knapp: %s. Bitte auffüllen.", NL.ConsShortText(res)) or nil end)
  say(T("%d Spieler angeflüstert.", n))
  return n
end
function NL.ConsRaidReport()
  if not (IsInRaid and IsInRaid()) then say("Das geht nur im Raid.") return end
  local lines = {}
  for _, name in ipairs(NL.ConsRaidNames()) do
    local res = NL.ConsEval(name)
    if res.miss > 0 then lines[#lines + 1] = NL.Utf8Cut(name .. ": " .. NL.ConsMissText(res), 230) end
  end
  if #lines == 0 then
    NL.ChatSend("[NexLoot] " .. T("Consumables: alle Pflicht-Buffs sind drin."), "RAID")
    return
  end
  table.insert(lines, 1, "[NexLoot] " .. T("Consumables - es fehlt:"))
  NL.annGen = (NL.annGen or 0) + 1
  local gen = NL.annGen
  NL.ChatSend(lines[1], "RAID")
  for i = 2, math.min(#lines, 16) do
    C_Timer.After((i - 1) * (NL.ANN_GAP or 0.25), function()
      if gen == NL.annGen and IsInRaid() then NL.ChatSend(lines[i], "RAID") end
    end)
  end
  return lines
end
-- eigener Stand im Chat (fuer alle: /nex cons)
function NL.ConsSelfReport()
  local res = NL.ConsEval(ME)
  say(T("Consumables (%s):", NL.ConsProfName(res.prof)))
  local unow = time()
  for _, c in ipairs(res.cells) do
    if c.s.on or c.a then
      local tx
      if c.st == "ok" or c.st == "low" then
        tx = (c.a.x and T("noch %d Min.", math.max(0, math.ceil((c.a.x - unow) / 60))) or T(c.s.k ~= "A" and "drin" or (c.swap and "nicht angelegt" or "angelegt")))
        if c.st == "low" or c.swap then tx = "|cffffa026" .. tx .. "|r" else tx = "|cff4ccf6a" .. tx .. "|r" end
      elseif c.st == "miss" then
        tx = "|cffff6a6a" .. T("fehlt") .. "|r"
      else
        tx = "|cff8a8699" .. T("keine Pflicht") .. "|r"
      end
      if c.n then -- 0.56.2: Vorrat in der Tasche
        tx = tx .. " · " .. (c.short and "|cffffa026" or "") .. T("%d in der Tasche", c.n) .. (c.short and "|r" or "")
      end
      say("  " .. NL.ConsSlotName(c.s) .. ": " .. tx)
    end
  end
  local fs = res.fs -- 0.57.0
  if fs and fs.n > 0 then
    say(T("Bosskämpfe heute: %d von %d nicht voll", fs.bad, fs.n) .. ((fs.bad > 0) and (" - " .. T("fehlte: %s", NL.ConsMostText(fs.miss))) or ""))
  end
end
-- Diagnose: alle eigenen Buffs mit Zauber-ID und wie NexLoot sie einordnet (fuer Tests im Spiel)
function NL.ConsDebug()
  say(T("Deine Buffs (Zauber-ID -> NexLoot):"))
  local now, db = GetTime(), NL.ConsDB()
  for i = 1, 40 do
    local name, sid, exp = AuraAt("player", i)
    if not name then break end
    sid, name = Plain(sid), Plain(name)
    local id = sid and NL.CONS_AURA[sid]
    local what = id and (NL.CONS_KIND[NL.CONS[id].k] and T(NL.CONS_KIND[NL.CONS[id].k]) or NL.CONS[id].k) .. ": " .. NL.ConsName(id) or nil
    if not what and sid and ((db and db.learn[sid]) or NL.CONS_FOODAURA[sid] or (name and WellFed()[name])) then what = T("Essen") end
    exp = Plain(exp)
    say(format("  %s (%s)%s -> %s", tostring(name or "?"), tostring(sid or "?"),
      (type(exp) == "number" and exp > 0) and format(" %d Min.", math.ceil((exp - now) / 60)) or "", what or T("nicht erkannt")))
  end
  local ok, list = WeaponEnchants() -- 0.58.1: alle je Hand (Stein/Oel und Gift & Co.)
  if ok == false then say(T("  Waffen: im Kampf nicht lesbar")) end
  for _, w in ipairs(list or {}) do
    local id = NL.CONS_ENCH[w.e or -1]
    say(T("  %s: Verzauberung %s (%s) -> %s", T((w.h == "W") and "Waffe" or "Nebenhand"), tostring(w.e or "?"),
      T(w.imb and "Gift & Co." or "Stein/Öl"), id and NL.ConsName(id) or T("nicht erkannt")))
  end
  if ok and #list == 0 then say(T("  Waffen: nichts drauf")) end
  say(T("Profil: %s", NL.ConsProfName(NL.ConsMyProfile())))
end

---------------------------------------------------------------
-- Essen lernen: isst man ein bekanntes Essen, gehoert der neue "Satt"-Buff in den naechsten 40 Sekunden zu diesem Item.
-- 0.62.11: gelernt wird nur ein Buff, der sicher vom Essen ist (heisst "Satt", steht in der Liste oder heisst wie das Essen). Bis
-- 0.62.10 galt jeder neue lange Buff von dir selbst - segnete sich ein Priester beim Essen, zaehlte ab da Seelenstaerke als Essen.
---------------------------------------------------------------
NL.consEat = nil
local function AuraIds()
  local t = {}
  for i = 1, 40 do
    local name, sid = AuraAt("player", i)
    if not name then break end
    sid = Plain(sid)
    if sid then t[sid] = true end
  end
  return t
end
-- 0.62.9: /nex essen - welcher Buff gerade als Essen zaehlt
function NL.ConsFoodWhy()
  local wf, db, now = WellFed(), NL.ConsDB(), GetTime()
  local learn = (db and db.learn) or {}
  for i = 1, 40 do
    local name, sid, exp = AuraAt("player", i)
    if not name then break end
    sid, name, exp = Plain(sid), Plain(name), Plain(exp)
    if sid then
      local how = (NL.CONS_FOODAURA[sid] and "bekannt") or (type(name) == "string" and wf[name] and "Name") or (learn[sid] and "gelernt") or nil
      if how then
        local m = (type(exp) == "number" and exp > 0) and math.max(0, math.ceil((exp - now) / 60)) or nil
        return T("Als Essen zählt: %s (%d)%s – %s.", tostring(name), sid, m and T(", noch %d Min.", m) or "", T(how == "gelernt" and "beim Essen gelernt" or how == "Name" and "heißt „Satt“" or "Essen-Buff"))
      end
    end
  end
  local n = 0 for _ in pairs(learn) do n = n + 1 end
  return T("Kein Essen-Buff erkannt – Essen fehlt.") .. (n > 0 and (" " .. T("(%d gelernte Essen-Buffs)", n)) or "")
end
function NL.ConsOnCast(spell)
  spell = Plain(spell)
  local id = spell and NL.CONS_EAT[spell]
  if not id then return end
  NL.consEat = { id = id, at = GetTime(), before = AuraIds() }
end
function NL.ConsLearnCheck()
  local e = NL.consEat
  if not e then return end
  if GetTime() - e.at > 40 then NL.consEat = nil return end
  local now = GetTime()
  for i = 1, 40 do
    local name, sid, exp, src = AuraAt("player", i)
    if not name then break end
    sid, exp, src, name = Plain(sid), Plain(exp), Plain(src), Plain(name)
    local food = sid and (NL.CONS_FOODAURA[sid] or (type(name) == "string" and (WellFed()[name] or name == NL.RecipeName("i" .. e.id))))
    if food and (src == nil or src == "player") and not e.before[sid] and not NL.CONS_AURA[sid] and sid ~= NL.CONS[e.id].b and type(exp) == "number" and exp - now >= 240 then
      local db = NL.ConsDB()
      if db then db.learn[sid] = e.id end
      NL.consEat = nil
      return sid
    end
  end
end

---------------------------------------------------------------
-- Ereignisse (eigener Rahmen: Fehler hier stoeren den Loot nicht)
---------------------------------------------------------------
---------------------------------------------------------------
-- 0.56.8: Erinnerung fuer dich (Optionen, an/aus): in einer Schlachtzug-Instanz, ausserhalb des Kampfes und lebend - laeuft ein
-- eigener Pflicht-Buff bald ab (unter NexLootDB.cons.warn Min.: einmal je Buff) oder fehlt einer, der eben noch drin war (z. B. nach
-- dem Tod): Hinweis in der Mitte des Bildschirms und im Chat. Beim Bereitschaftscheck (an/aus): was fehlt oder bald ablaeuft
-- (0.56.10: in einem Fenster, ein Klick nimmt das Item - ConsReady.lua).
-- Grundlage ist die Pflichtliste auf diesem PC (bei Mitgliedern die Vorlage).
---------------------------------------------------------------
function NL.ConsRemindOn() local db = NL.ConsDB() return db ~= nil and db.rem ~= false end
function NL.ConsRcMeOn() local db = NL.ConsDB() return db ~= nil and db.rcme ~= false end
-- 0.56.15: Der Raidleiter schaltet die Hinweise fuer den ganzen Raid aus (Erinnerung im Raid, Fenster beim Bereitschaftscheck) -
-- bei allen mit NexLoot ab 0.56.15, auch bei sich selbst, solange er Raidleiter ist. /nex check von Hand geht weiter, der Stand
-- wird weiter gemeldet (die Uebersicht der Raidleitung bleibt). Wer es gerade ausgeschaltet hat (Name), sonst nil:
function NL.ConsQuietBy()
  local db = NL.ConsDB()
  if not (db and IsInRaid and IsInRaid()) then return nil end
  local lead = NL.GroupLeader and NL.GroupLeader()
  if not lead then return nil end
  if lead == ME then return db.rlq and ME or nil end
  return (db.quiet == lead) and lead or nil
end
function NL.ConsQuiet() return NL.ConsQuietBy() ~= nil end
NL.consQuietAt = -1000
function NL.ConsQuietSend(force) -- (nur als Raidleiter; ohne force nur, wenn aus)
  local db = NL.ConsDB()
  if not (db and IsInRaid and IsInRaid() and UnitIsGroupLeader and UnitIsGroupLeader("player")) then return false end
  if not (force or db.rlq) then return false end
  NL.consQuietAt = GetTime()
  Send("CX\t" .. (db.rlq and "1" or "0"), "mid")
  return true
end
function NL.ConsQuietSoon() -- jemand kommt dazu: nach 3 s, hoechstens alle 10 s
  if NL.consQuietWait then return end
  NL.consQuietWait = true
  C_Timer.After(math.max(3, 10 - (GetTime() - NL.consQuietAt)), function() NL.consQuietWait = false; NL.ConsQuietSend(false) end)
end
function NL.ConsQuietSet(off)
  local db = NL.ConsDB()
  if not db then return false end
  db.rlq = off and true or nil
  NL.ConsQuietSend(true)
  local L = NL.consListUI
  if L and L.w and L.w:IsShown() and NL.RefreshConsList then NL.RefreshConsList() end
  if NL.RefreshOptions then pcall(NL.RefreshOptions) end
  return true
end
-- 0.56.17: was der Schalter gerade bewirkt (Chat) - fuer /nex cons raid und den Knopf in der Pflichtliste
function NL.ConsQuietSay()
  local db = NL.ConsDB()
  if not (db and db.rlq) then say("Consumables-Hinweise für den Raid: an.")
  elseif IsInRaid() and UnitIsGroupLeader("player") then say("Consumables-Hinweise für deinen Raid: aus - bei allen mit NexLoot ab 0.56.15 (/nex cons raid an = wieder an).")
  else say("Consumables-Hinweise für den Raid: aus - gilt, sobald du Raidleiter bist (/nex cons raid an = wieder an).") end
end
function NL.ConsOnQuiet(who, mine, msg)
  if mine then return end
  local db = NL.ConsDB()
  local u = UnitOf(who)
  if not (db and u and UnitIsGroupLeader(u)) then return end -- (nur vom Raidleiter)
  local off = select(2, strsplit("\t", msg)) == "1"
  if off == (db.quiet == who) then return end
  db.quiet = off and who or nil
  local nm = who:match("^[^-]+") or who
  if off then say(T("%s (Raidleitung) hat die Consumables-Hinweise für den Raid ausgeschaltet - /nex check geht weiter.", nm))
  else say(T("%s (Raidleitung) hat die Consumables-Hinweise für den Raid wieder eingeschaltet.", nm)) end
  if NL.RefreshOptions then pcall(NL.RefreshOptions) end
end
NL.consRemAt, NL.consRemHad = setmetatable({}, { __mode = "k" }), {} -- je Platz: Ablaufzeit, an die erinnert wurde / war drin
function NL.ConsNotice(text) -- im Chat und in der Mitte des Bildschirms (wie eine Schlachtzugwarnung, nur bei dir)
  say(text)
  local ci = ChatTypeInfo and ChatTypeInfo.RAID_WARNING
  local col, msg, shown = (ci and ci.r) and ci or { r = 1, g = 0.82, b = 0 }, "NexLoot: " .. text, false
  if RaidWarningUtil and RaidWarningUtil.AddMessage then -- WoW Forever (RaidNotice_AddMessage gibt es dort nur als Altlast)
    shown = pcall(RaidWarningUtil.AddMessage, msg, col)
  elseif RaidNotice_AddMessage and RaidWarningFrame then
    shown = pcall(RaidNotice_AddMessage, RaidWarningFrame, msg, col)
  end
  if not shown and UIErrorsFrame and UIErrorsFrame.AddMessage then UIErrorsFrame:AddMessage(msg, 1, 0.82, 0) end
end
local function RemindNow()
  if not (IsInRaid and IsInRaid()) then return false end
  local inst, kind = false, nil
  if IsInInstance then inst, kind = IsInInstance() end
  if not (inst and kind == "raid") then return false end
  if (InCombatLockdown and InCombatLockdown()) or (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) then return false end
  return true
end
local function MarkLows(res) -- an diese Buffs ist erinnert (oder sie stehen beim Bereitschaftscheck da)
  for _, l in ipairs(res.lows) do if l.a and l.a.x then NL.consRemAt[l.s] = l.a.x end end
end
function NL.ConsRemindCheck()
  if not (NexLootDB and NL.ConsRemindOn() and RemindNow()) or NL.ConsQuiet() then return end -- (0.56.15: Raidleitung: aus)
  local res, unow, soon, gone, has = NL.ConsEval(ME), time(), {}, {}, {}
  for _, l in ipairs(res.lows) do
    local x, prev = l.a and l.a.x, NL.consRemAt[l.s]
    if x and (not prev or math.abs(x - prev) > 90) then -- (neuer Buff: viel spaetere Ablaufzeit)
      soon[#soon + 1] = T("%s (%d Min.)", NL.ConsSlotShort(l.s), math.max(0, math.ceil((x - unow) / 60)))
    end
  end
  MarkLows(res)
  for _, c in ipairs(res.cells) do
    if c.s.on and (c.st == "ok" or c.st == "low") then has[c.s] = true end
    if c.st ~= "low" then NL.consRemAt[c.s] = nil end -- (neu gebufft oder weg: wird er wieder knapp, wieder erinnern)
  end
  for _, s in ipairs(res.missing) do if NL.consRemHad[s] then gone[#gone + 1] = NL.ConsSlotShort(s) end end
  NL.consRemHad = has
  if #gone > 0 then NL.ConsNotice(T("Jetzt fehlt: %s.", table.concat(gone, ", "))) end
  if #soon > 0 then NL.ConsNotice(T("Läuft bald ab: %s.", table.concat(soon, ", "))) end
  return #soon + #gone
end
function NL.ConsReadyCheckSelf(timeLeft, initiator)
  if not (NexLootDB and NL.ConsRcMeOn() and IsInRaid and IsInRaid()) or NL.ConsQuiet() then return end -- (0.56.15)
  local res = NL.ConsEval(ME)
  MarkLows(res)
  local swap = (res.swap or 0) > 0 and not (NL.AmmoAuto and NL.AmmoAuto()) -- 0.63.0: Boss-Munition dabei, aber nicht angelegt
  if res.miss == 0 and res.low == 0 and not swap then return end
  local parts = {}
  if res.miss > 0 then parts[#parts + 1] = T("Dir fehlt: %s.", NL.ConsMissText(res)) end
  if res.low > 0 then parts[#parts + 1] = T("Läuft bald ab: %s.", NL.ConsLowText(res)) end
  if swap then parts[#parts + 1] = T("Boss-Munition nicht angelegt.") end
  -- 0.56.10: ein Fenster statt des Textes in der Mitte (ein Klick nimmt das Item, ConsReady.lua); die Zeile im Chat bleibt.
  -- Im Kampf geht ein Fenster mit sicheren Knoepfen nicht auf - dann wie bisher.
  local text = table.concat(parts, " ")
  if NL.RcOpen and NL.RcOpen(timeLeft, nil, initiator) then say(text) else NL.ConsNotice(text) end
  return res
end
do -- alle 15 s nachsehen (Zeit vergeht auch ohne Ereignis); nach dem Kampf gleich
  local function Tick()
    pcall(NL.ConsRemindCheck)
    pcall(NL.ConsUseSync) -- 0.58.0: Auto-Loot an/aus (egal auf welchem Weg) dem Raid melden
    C_Timer.After(15, Tick)
  end
  C_Timer.After(20, Tick)
end

NL.consRC = -1000
function NL.ConsOnReadyCheck(timeLeft, initiator)
  NL.ConsSend(true, "mid")
  NL.ConsBagSend(false, true) -- 0.56.2: Vorrat, wenn er sich geaendert hat
  NL.ConsReadyCheckSelf(timeLeft, initiator) -- 0.56.8: dir selbst zeigen, was fehlt oder bald ablaeuft (0.56.10: im Fenster)
  local db = NL.ConsDB()
  if not (db and db.rcw and UnitIsGroupLeader and UnitIsGroupLeader("player") and IsInRaid()) then return end
  if GetTime() - NL.consRC < 300 then return end
  NL.consRC = GetTime()
  C_Timer.After(4, function() NL.ConsScanOthers(); NL.ConsWhisperMissing(true) end)
end
do
  local cf = CreateFrame("Frame")
  for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "GROUP_ROSTER_UPDATE", "READY_CHECK", "ENCOUNTER_START", "ENCOUNTER_END",
    "UNIT_INVENTORY_CHANGED", "PLAYER_REGEN_ENABLED", "UNIT_SPELLCAST_SUCCEEDED", "BAG_UPDATE_DELAYED", "PLAYER_ALIVE" }) do
    pcall(cf.RegisterEvent, cf, e)
  end
  if cf.RegisterUnitEvent then pcall(cf.RegisterUnitEvent, cf, "UNIT_AURA", "player") else pcall(cf.RegisterEvent, cf, "UNIT_AURA") end
  local inRaid, wasLead, nGroup = false, false, 0
  cf:SetScript("OnEvent", function(_, event, a1, a2, a3, a4, a5)
    if not NexLootDB then return end
    if event == "UNIT_AURA" then
      if a1 ~= "player" then return end
      if NL.consEat then NL.ConsLearnCheck() end
      NL.ConsSoon(2)
    elseif event == "UNIT_INVENTORY_CHANGED" then
      if a1 == "player" then NL.ConsSoon(3) end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
      if a1 == "player" then NL.ConsOnCast(a3) end
    elseif event == "ENCOUNTER_START" then
      NL.ConsFightStart(a1, a2)
    elseif event == "ENCOUNTER_END" then
      NL.ConsFightEnd(a1, a2, a5)
      NL.ConsUseAfterFight() -- 0.61.1
    elseif event == "PLAYER_ALIVE" then -- 0.58.0: frei gelassen (Geist): den Kampf gleich melden
      if NL.consFight then NL.ConsFightGone() end
    elseif event == "READY_CHECK" then
      NL.ConsOnReadyCheck(a2, a1) -- (a1: wer ihn gestartet hat, a2: Sekunden bis zum Ende)
    elseif event == "PLAYER_REGEN_ENABLED" then
      NL.ConsSoon(3)
      C_Timer.After(2, function() pcall(NL.ConsRemindCheck) end) -- 0.56.8: Erinnerung nach dem Kampf
      NL.ConsBagSoon(5) -- 0.56.2: Vorrat nach dem Kampf
    elseif event == "BAG_UPDATE_DELAYED" then
      NL.ConsBagSoon(4) -- 0.56.2
    else -- Betreten, Gruppe
      local now = IsInRaid and IsInRaid() or false
      if now and not inRaid then
        NL.consLast = nil; NL.ConsSoon(6); NL.consBagLast = nil; NL.ConsBagSoon(8)
        C_Timer.After(8 + math.random(0, 40) / 10, NL.ConsUseAsk) -- 0.58.0: ist NexLoot hier an? (wenn es niemand gesagt hat;
        C_Timer.After(40 + math.random(0, 40) / 10, NL.ConsUseAsk) -- noch einmal, falls die Gildenliste eben noch fehlte)
        -- (0.61.1: eine Antwort vor der Gildenliste wird ohnehin gemerkt; nach jedem Bosskampf sagt es ein Offizier noch einmal)
      end
      if not now and inRaid then
        wipe(NL.consSt); wipe(NL.consVis); wipe(NL.consBag); wipe(NL.consBagPend)
        local db = NL.ConsDB()
        if db then db.quiet = nil; db.use = nil end -- 0.56.15: Raid verlassen - die Hinweise gelten wieder (0.58.0: + an/aus)
        NL.consUseSent = nil
      end
      if not now and event == "PLAYER_ENTERING_WORLD" then -- 0.58.0: eingeloggt ohne Raid - an/aus vom letzten Mal vergessen
        local db = NL.ConsDB()
        if db then db.use = nil end
      end
      -- 0.58.0: verwende ich NexLoot hier, dem Raid sagen (auch nach /reload); kommt jemand dazu: noch einmal
      local ng = now and GetNumGroupMembers and GetNumGroupMembers() or 0
      if now and CanEditDB(ME) then
        if NL.consUseSent == nil then
          if not NL.consUseSyncWait then
            NL.consUseSyncWait = true
            C_Timer.After(2, function() NL.consUseSyncWait = nil; pcall(NL.ConsUseSync) end)
          end
        elseif inRaid and ng > nGroup then NL.ConsUseSoon() end
      end
      nGroup = ng
      inRaid = now
      -- 0.56.15: Raidleiter: wird man es (auch nach /reload), gleich sagen, ob die Hinweise aus sind (oder wieder an); kommt
      -- jemand dazu und sie sind aus: noch einmal
      local lead = now and UnitIsGroupLeader and UnitIsGroupLeader("player") and true or false
      if lead and not wasLead then C_Timer.After(2, function() NL.ConsQuietSend(true) end)
      elseif lead then NL.ConsQuietSoon() end
      wasLead = lead
      if event == "PLAYER_ENTERING_WORLD" and NL.consFight then -- (0.58.0: auch im Raid - z. B. als Geist zum Friedhof)
        if not now then NL.ConsFightEnd() else NL.ConsFightGone() end
      end
    end
  end)
end

---------------------------------------------------------------
-- /nex cons
---------------------------------------------------------------
function NL.ConsCmd(rest)
  rest = strtrim((rest or ""):lower())
  if rest == "debug" or rest == "buffs" then return NL.ConsDebug() end
  if rest == "liste" or rest == "list" then
    if not NL.ConsCanView() then say("Die Pflichtliste ändern nur Offiziere und die Raidleitung.") return end
    return NL.ShowConsList and NL.ShowConsList()
  end
  if rest == "aus" or rest == "off" then
    local db = NL.ConsDB()
    if db then db.off = true end
    say("Consumables: dein Stand wird nicht mehr gemeldet (/nex cons an = wieder an).")
    return
  end
  if rest == "an" or rest == "on" then
    local db = NL.ConsDB()
    if db then db.off = nil end
    NL.consLast = nil
    NL.ConsSend(true)
    NL.consBagLast = nil
    NL.ConsBagSend(true)
    say("Consumables: dein Stand wird wieder gemeldet.")
    return
  end
  if rest == "fragen" or rest == "ask" then return NL.ConsAsk() end
  local rq = rest:match("^raid%s*(.*)$") -- 0.56.15: als Raidleiter die Hinweise fuer alle aus/an
  if rq then
    NL.ConsDB() -- (legt die Einstellungen an, falls noch nicht da)
    if rq == "aus" or rq == "off" then NL.ConsQuietSet(true)
    elseif rq == "an" or rq == "on" then NL.ConsQuietSet(false) end
    return NL.ConsQuietSay()
  end
  if rest:match("^spec") or rest:match("^profil") then
    local k = strtrim((rest:gsub("^%S+", "")))
    local db = NL.ConsDB()
    if k == "" or k == "auto" then
      if db then db.me = nil end
    else
      local _, cls = UnitClass("player")
      local found
      for _, p in ipairs(NL.CONS_PROFILES) do
        if p.c == cls and (p.key:lower():find(k, 1, true) or p.de:lower():find(k, 1, true) or p.en:lower():find(k, 1, true)) then found = p.key break end
      end
      if not found then
        local list = {}
        for _, p in ipairs(NL.CONS_PROFILES) do if p.c == cls then list[#list + 1] = (NL.lang == "en") and p.en or p.de end end
        say(T("Unbekannt. Für deine Klasse: %s, auto", table.concat(list, ", ")))
        return
      end
      if db then db.me = found end
    end
    NL.consLast = nil
    NL.ConsSend(true)
    say(T("Profil: %s", NL.ConsProfName(NL.ConsMyProfile())))
    return
  end
  if NL.ConsCanView() and NL.ShowCons then return NL.ShowCons() end
  NL.ConsSelfReport()
end
NL.SLASH = NL.SLASH or {}
NL.SLASH["cons"] = NL.ConsCmd
NL.SLASH["consumables"] = NL.ConsCmd
NL.SLASH["buffs"] = NL.ConsCmd
