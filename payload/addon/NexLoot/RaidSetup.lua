-- NexLoot: Raid-Setup - die Aufstellung aus der Webapp im Spiel (Gruppen, Ersatzbank, eigene Gruppe), einladen, einteilen
-- (Teil der NexLoot-Dateien, Reihenfolge in NexLoot.toc. Gemeinsame Umgebung: siehe NexLoot.lua)
local _, ns = ...
setfenv(1, ns.E)
local pairs, ipairs, type, tostring, tonumber, pcall, math, string, table, format = pairs, ipairs, type, tostring, tonumber, pcall, math, string, table, format

---------------------------------------------------------------
-- 0.30: Raid-Setups. Offiziere planen sie in der Webapp; die Companion-App (ab 1.8) schreibt die veroeffentlichten
-- in WebData.lua. Das Addon eines Offiziers uebernimmt sie beim Laden und verteilt sie ueber die Gilde:
--   SUQ <at> <h>           beim Einloggen: "so neu ist mein Stand" - wer (Offizier / Raidleitung) einen neueren hat, schickt ihn
--   SUD <at> <i>/<n> <..>  der Stand in Teilen. Angenommen nur von Offizieren / Raidleitung (NL.CanWrite, wie die Datenbank).
-- at = Zeit der Datenbank (welcher Stand neuer ist), h = Pruefsumme des Inhalts (gleicher Inhalt: nichts schicken).
-- Ein neuer Stand ersetzt den alten ganz (geloeschte oder zurueckgezogene Setups fallen so weg).
--   NexLootDB.setups = { at, h, by = von wem, web = aus der Webapp, got = wann bekommen,
--     people = { [Name] = "KLASSE:Rolle" },
--     list = { { id, rev, title, size, starts, by, g = { {Name, ...}, ... }, bench = {...}, out = {...}, bf = Must-haves,
--       cats = Kategorien (0.41), rot = Rotation je Boss (0.59) } },
--     full = Stand mit Must-haves (0.39: aus der Webapp oder von einer NexLoot-Version ab 0.39),
--     lvl = wie vollstaendig (0.59: 4 = mit Rotation; 0.41: 3 = mit Kategorien, 2 = mit Must-haves, 1 = nur Gruppen) }
---------------------------------------------------------------
NL.SU_PART = 200      -- Zeichen pro Nachricht
NL.SU_MAX = 110 * 200 -- 0.59: hoechstens so viele Zeichen fuer alle Setups (Empfaenger nehmen bis 120 Teile)
NL.SU_SHOW = 6 * 3600 -- ein Setup bis 6 Stunden nach Raidbeginn zeigen
NL.suIn = {}          -- Teile, die noch nicht vollstaendig sind (pro Absender)
NL.ROLE_COLOR = { T = "59a6ff", H = "4ccf6a", D = "ff6464" }

-- Text fuer die Anzeige entschaerfen: keine WoW-Steuerzeichen (|c, |T, |H ...), keine Zeilenumbrueche
function NL.SuText(s, max)
  if type(s) ~= "string" then return nil end
  s = s:gsub("[%c|]", " "):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
  if s == "" then return nil end
  return NL.Utf8Cut(s, max or 80)
end
function NL.SuName(s)
  s = NL.SuText(s, 48)
  if not s then return nil end
  s = Canon((s:gsub("[,/~;:%%]", "")))
  return (s and s ~= "") and s or nil
end
function NL.SuNames(v, max)
  local out, seen = {}, {}
  if type(v) ~= "table" then return out end
  for _, n in ipairs(v) do
    local k = NL.SuName(n)
    if k and not seen[k] and #out < max then
      seen[k] = true
      out[#out + 1] = k
    end
  end
  return out
end
function NL.SuGroups(size) return math.max(1, math.min(8, math.floor((tonumber(size) or 20) / 5 + 0.5))) end

-- 0.41: Kategorien (Webapp 0.41, wie bei Raid-Helper), z. B. "Gruppe 1" = Gruppen 1+2, "Gruppe 2" = 3+4, "Flex" = 5. Jede ist ein
-- eigener Run (eigener Raid im Spiel): Einladen, Einteilen und Ansagen gelten fuer eine Kategorie. Die Gruppen behalten ihre Nummern
-- (im Raid von "Gruppe 2" stehen die Spieler in den Gruppen 3 und 4 - wie im Planer). e.cats = { { g = erste Gruppe, n = Name }, ... }
-- (Gruppen vor der ersten Kategorie: n = ""), ohne Kategorien nil. Must-haves je Kategorie: e.bf[i].oc = { vorhanden in 1, 2, ... }.
NL.SU_LVL = 5 -- wie vollstaendig ein Stand ist: 5 = mit zweiter Rolle je Boss, Immer drin, Entzauberer (0.61), 4 = mit Rotation je Boss (0.59),
-- 3 = mit Kategorien (0.41), 2 = mit Must-haves (0.39), 1 = nur Gruppen
function NL.SuLvl(s)
  if type(s) ~= "table" then return 1 end
  return tonumber(s.lvl) or (s.full and 2) or 1
end
function NL.SuCats(v, ng)
  if type(v) ~= "table" then return nil end
  local seen, out = {}, {}
  for _, c in ipairs(v) do
    local g = type(c) == "table" and tonumber(c.g) or nil
    g = g and math.floor(g)
    if g and g >= 1 and g <= ng and not seen[g] then
      seen[g] = true
      out[#out + 1] = { g = g, n = NL.SuText(c.n, 40) or "" }
    end
  end
  if #out == 0 then return nil end
  table.sort(out, function(a, b) return a.g < b.g end)
  if out[1].g > 1 then table.insert(out, 1, { g = 1, n = "" }) end
  return out
end
-- Gruppen der Kategorie k: erste, letzte (ohne Kategorien / ohne k: alle Gruppen)
function NL.SuRange(e, k)
  local ng, cs = NL.SuGroups(e.size), e.cats
  if not (cs and k and cs[k]) then return 1, ng end
  return cs[k].g, cs[k + 1] and (cs[k + 1].g - 1) or ng
end
-- Kategorie der Gruppe i bzw. des Spielers n (ohne Kategorien: nil)
function NL.SuCatAt(e, i)
  if not (e.cats and i) then return nil end
  for k = #e.cats, 1, -1 do if i >= e.cats[k].g then return k end end
end
function NL.SuCatOf(e, n)
  local w, i = NL.SuWhere(e, n)
  if w == "g" then return NL.SuCatAt(e, i) end
end
function NL.SuCatName(e, k)
  local c = e and e.cats and k and e.cats[k]
  if not c then return nil end
  return (c.n ~= "") and c.n or T("Kategorie %d", k)
end
-- Titel fuer Meldungen: "Geschmolzener Kern" bzw. "Geschmolzener Kern · Gruppe 2"
function NL.SuTitle(e, k)
  local cn = NL.SuCatName(e, k)
  return cn and (e.title .. " · " .. cn) or e.title
end
-- wer steht in den Gruppen der Kategorie k (ohne: in allen Gruppen)? -> { [Name] = true }
function NL.SuInCat(e, k)
  local set, a, b = {}, NL.SuRange(e, k)
  for i = a, b do for _, n in ipairs(e.g[i] or {}) do set[n] = true end end
  return set
end

-- Stand pruefen und vereinheitlichen (aus WebData.lua oder aus der Gilde)
-- 0.59: Rotation je Boss (Webapp 0.57, Companion-App 1.20): e.rot = { b = { { e = Encounter-ID (0: von Hand eingetragen), n = Boss },
-- ... }, o = { { wer bei diesem Boss raus ist }, ... } } - hoechstens 30 Bosse, je Boss hoechstens 40 Namen; ohne Bosse nil
-- 0.61.0: dazu r = { [Boss-Nr.] = { [Name] = "T"/"H"/"D" } } - wer dort seine zweite Rolle spielt (Webapp 0.58.6, „Comp je Boss“) - und
-- fx = { Namen } - immer drin (Raidlead, Pluendermeister ...)
function NL.SuRoles(v)
  if type(v) ~= "table" then return nil end
  local out, n = {}, 0
  for k, r in pairs(v) do
    local nm = NL.SuName(k)
    if nm and (r == "T" or r == "H" or r == "D") and n < 40 then out[nm] = r; n = n + 1 end
  end
  return (n > 0) and out or nil
end
function NL.SuRot(v)
  if type(v) ~= "table" or type(v.b) ~= "table" then return nil end
  local out, os = { b = {}, o = {} }, type(v.o) == "table" and v.o or {}
  local rs = type(v.r) == "table" and v.r or {} -- 0.61.0
  for i, b in ipairs(v.b) do
    local n = type(b) == "table" and NL.SuText(b.n, 60) or nil
    if n and #out.b < 30 then
      local e = tonumber(b.e) or 0
      out.b[#out.b + 1] = { e = (e > 0 and e < 1e8) and math.floor(e) or 0, n = n }
      out.o[#out.b] = NL.SuNames(os[i], 40)
      local rr = NL.SuRoles(rs[i])
      if rr then out.r = out.r or {}; out.r[#out.b] = rr end
    end
  end
  local fx = NL.SuNames(v.fx, 10)
  if #fx > 0 then out.fx = fx end
  return (#out.b > 0) and out or nil
end
function NL.NormSetups(w)
  if type(w) ~= "table" or not tonumber(w.at) then return nil end
  local out = { at = math.floor(tonumber(w.at)), h = (type(w.h) == "string" and w.h:match("^%x+$")) and w.h:sub(1, 16) or "",
    list = {}, people = {}, full = (w.full == true) or nil,
    lvl = tonumber(w.lvl) and math.max(1, math.min(9, math.floor(tonumber(w.lvl)))) or nil } -- (0.41)
  for _, e in ipairs(type(w.list) == "table" and w.list or {}) do
    if type(e) == "table" and tonumber(e.id) and #out.list < 8 then
      local size = math.floor(tonumber(e.size) or 20)
      if size < 5 or size > 40 then size = 40 end
      local s = { id = math.floor(tonumber(e.id)), rev = math.floor(tonumber(e.rev) or 0), size = size, title = NL.SuText(e.title, 80) or "?",
        starts = tonumber(e.starts) and math.floor(tonumber(e.starts)) or nil, by = NL.SuText(e.by, 48), g = {},
        bench = NL.SuNames(e.bench, 60), out = NL.SuNames(e.out, 60), bf = NL.SuBuffs(e.bf), -- 0.39: Must-haves, Zuteilungen
        de = NL.SuName(e.de) } -- 0.61.0: Entzauberer (Webapp 0.59.0)
      local gs = type(e.g) == "table" and e.g or {}
      for i = 1, NL.SuGroups(size) do s.g[i] = NL.SuNames(gs[i], 5) end
      s.cats = NL.SuCats(e.cats, NL.SuGroups(size)) -- 0.41: Kategorien
      s.rot = NL.SuRot(e.rot) -- 0.59: Rotation je Boss
      for _, b in ipairs(s.bf or {}) do -- (vorhanden je Kategorie: nur, wenn es genau zu den Kategorien passt)
        if b.oc and not (s.cats and #b.oc == #s.cats) then b.oc = nil end
      end
      out.list[#out.list + 1] = s
    end
  end
  for n, v in pairs(type(w.people) == "table" and w.people or {}) do
    local k = NL.SuName(n)
    local c, r
    if type(v) == "string" then c, r = v:match("^(%u*):([THD]?)$") end
    if k and c then out.people[k] = c .. ":" .. r end
  end
  table.sort(out.list, function(a, b)
    if (a.starts or 9e9) ~= (b.starts or 9e9) then return (a.starts or 9e9) < (b.starts or 9e9) end
    return a.id < b.id
  end)
  return out
end

-- Uebertragung: Datensaetze mit ";", Felder mit "~", Gruppen mit "/", Namen mit ","; Texte und Namen %-kodiert
function NL.SuEnc(s) return (tostring(s or ""):gsub("[%%~;,/: %c|]", function(c) return format("%%%02X", c:byte()) end)) end
function NL.SuDec(s) return (tostring(s or ""):gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)) end
function NL.Split(s, sep) -- wie strsplit, aber leere Felder bleiben erhalten
  local out, i = {}, 1
  while true do
    local j = s:find(sep, i, true)
    if not j then
      out[#out + 1] = s:sub(i)
      return out
    end
    out[#out + 1] = s:sub(i, j - 1)
    i = j + #sep
  end
end
local function EncNames(l)
  local t = {}
  for _, n in ipairs(l or {}) do t[#t + 1] = NL.SuEnc(n) end
  return table.concat(t, ",")
end
local function DecNames(s)
  local t = {}
  for _, x in ipairs(NL.Split(s or "", ",")) do if x ~= "" then t[#t + 1] = NL.SuDec(x) end end
  return t
end
-- 0.41: Kategorien "1:Gruppe%201,3:Gruppe%202" (erste Gruppe : Name)
function NL.EncCats(cs)
  local t = {}
  for _, c in ipairs(cs or {}) do t[#t + 1] = c.g .. ":" .. NL.SuEnc(c.n or "") end
  return table.concat(t, ",")
end
function NL.DecCats(s)
  local out = {}
  for _, x in ipairs(NL.Split(s or "", ",")) do
    local g, n = x:match("^(%d+):(.*)$")
    if g then out[#out + 1] = { g = tonumber(g), n = NL.SuDec(n) } end
  end
  return out
end
-- 0.59: Rotation "663:Lucifron:Name%201,Name%202/664:Magmadar:..." (Encounter-ID : Boss : wer raus ist)
function NL.EncRot(r)
  local t = {}
  for i, b in ipairs(r and r.b or {}) do t[#t + 1] = (b.e or 0) .. ":" .. NL.SuEnc(b.n) .. ":" .. EncNames(r.o[i]) end
  return table.concat(t, "/")
end
function NL.DecRot(s)
  local r = { b = {}, o = {} }
  for _, x in ipairs(NL.Split(s or "", "/")) do
    local e, n, o = x:match("^(%d*):([^:]*):(.*)$")
    if e then
      r.b[#r.b + 1] = { e = tonumber(e) or 0, n = NL.SuDec(n) }
      r.o[#r.b] = DecNames(o)
    end
  end
  return r
end
-- 0.61.0: zweite Rolle je Boss und Immer drin - eigener Datensatz "Q~<Setup>~Name:H,Name:T/(Boss 2)/...~<Immer drin>" (aeltere Versionen
-- ueberspringen ihn). nil = nichts davon
function NL.EncRoles(r)
  if type(r) ~= "table" then return nil end
  local t, any = {}, false
  for i = 1, #(r.b or {}) do
    local l = {}
    for n, x in pairs(r.r and r.r[i] or {}) do l[#l + 1] = NL.SuEnc(n) .. ":" .. x end
    table.sort(l)
    if #l > 0 then any = true end
    t[i] = table.concat(l, ",")
  end
  local fx = EncNames(r.fx)
  if not any and fx == "" then return nil end
  return table.concat(t, "/") .. "~" .. fx
end
function NL.DecRoles(rot, s, fx)
  if type(rot) ~= "table" or type(rot.b) ~= "table" then return end
  local parts = NL.Split(s or "", "/")
  for i = 1, #rot.b do
    local m, any = {}, false
    for _, x in ipairs(NL.Split(parts[i] or "", ",")) do
      local n, r = x:match("^([^:]+):([THD])$")
      if n then m[NL.SuDec(n)] = r; any = true end
    end
    if any then rot.r = rot.r or {}; rot.r[i] = m end
  end
  local l = DecNames(fx)
  if #l > 0 then rot.fx = l end
end
function NL.EncodeSetups(s)
  local recs = { "V1~" .. (s.h or "") }
  -- 0.39: "X~2" = dieser Stand hat die Must-haves (Datensaetze "B"); 0.41: "X~3" = auch die Kategorien (Datensaetze "C").
  -- 0.59: "X~4" = auch die Rotation je Boss (Datensaetze "R"). Aeltere Versionen ueberspringen, was sie nicht kennen.
  if s.full then recs[2] = "X~" .. math.max(2, math.min(NL.SuLvl(s), NL.SU_LVL)) end
  for _, e in ipairs(s.list) do
    local gs = {}
    for i = 1, NL.SuGroups(e.size) do gs[i] = EncNames(e.g[i]) end
    recs[#recs + 1] = table.concat({ "S", e.id, e.rev or 0, e.size, e.starts or "", NL.SuEnc(e.title), NL.SuEnc(e.by or ""),
      table.concat(gs, "/"), EncNames(e.bench), EncNames(e.out) }, "~")
    if e.bf then recs[#recs + 1] = "B~" .. e.id .. "~" .. NL.EncBuffs(e.bf) end
    if e.cats then recs[#recs + 1] = "C~" .. e.id .. "~" .. NL.EncCats(e.cats) end
    if e.rot then recs[#recs + 1] = "R~" .. e.id .. "~" .. NL.EncRot(e.rot) end -- 0.59
    local qr = e.rot and NL.EncRoles(e.rot) -- 0.61.0: zweite Rolle je Boss, Immer drin
    if qr then recs[#recs + 1] = "Q~" .. e.id .. "~" .. qr end
    if e.de then recs[#recs + 1] = "D~" .. e.id .. "~" .. NL.SuEnc(e.de) end -- 0.61.0: Entzauberer
  end
  local names, pp = {}, {}
  for n in pairs(s.people or {}) do names[#names + 1] = n end
  table.sort(names)
  for _, n in ipairs(names) do pp[#pp + 1] = NL.SuEnc(n) .. ":" .. s.people[n] end
  recs[#recs + 1] = "P~" .. table.concat(pp, ",")
  local out = table.concat(recs, ";")
  if #out > NL.SU_MAX then -- 0.59: zu lang (sehr viele Bosse und Namen): ohne die Rotation (steht weiter in der Webapp)
    local t = {}
    for _, r in ipairs(recs) do
      if r:sub(1, 2) == "X~" then t[#t + 1] = "X~" .. math.min(3, tonumber(r:sub(3)) or 3) -- 0.60.0: dann nicht als vollstaendig melden
      elseif r:sub(1, 2) ~= "R~" and r:sub(1, 2) ~= "Q~" then t[#t + 1] = r end
    end
    out = table.concat(t, ";")
  end
  return out
end
function NL.DecodeSetups(at, payload)
  local recs = NL.Split(payload or "", ";")
  local h = recs[1] and recs[1]:match("^V1~(%x*)$")
  if not h then return nil end -- (anderes Format: kommt von einer neueren NexLoot-Version)
  local w = { at = at, h = h, list = {}, people = {} }
  local bfs, cats, rots, full, lvl = {}, {}, {}, false, nil
  local qs, des = {}, {} -- 0.61.0
  for k = 2, #recs do
    local f = NL.Split(recs[k], "~")
    if f[1] == "S" and #f >= 10 then
      local g = {}
      for i, x in ipairs(NL.Split(f[8], "/")) do g[i] = DecNames(x) end
      w.list[#w.list + 1] = { id = tonumber(f[2]), rev = tonumber(f[3]), size = tonumber(f[4]), starts = tonumber(f[5]),
        title = NL.SuDec(f[6]), by = NL.SuDec(f[7]), g = g, bench = DecNames(f[9]), out = DecNames(f[10]) }
    elseif f[1] == "P" then
      for _, x in ipairs(NL.Split(f[2] or "", ",")) do
        local n, c, r = x:match("^([^:]+):(%u*):([THD]?)$")
        if n then w.people[NL.SuDec(n)] = c .. ":" .. r end
      end
    elseif f[1] == "B" and #f >= 3 then -- 0.39: Must-haves, Zuteilungen
      bfs[tonumber(f[2]) or -1] = NL.DecBuffs(f[3])
    elseif f[1] == "C" and #f >= 3 then -- 0.41: Kategorien
      cats[tonumber(f[2]) or -1] = NL.DecCats(f[3])
    elseif f[1] == "R" and #f >= 3 then -- 0.59: Rotation je Boss
      rots[tonumber(f[2]) or -1] = NL.DecRot(f[3])
    elseif f[1] == "Q" and #f >= 3 then -- 0.61.0: zweite Rolle je Boss, Immer drin
      qs[tonumber(f[2]) or -1] = { f[3], f[4] }
    elseif f[1] == "D" and #f >= 3 then -- 0.61.0: Entzauberer
      des[tonumber(f[2]) or -1] = NL.SuDec(f[3])
    elseif f[1] == "X" then
      full, lvl = true, tonumber(f[2])
    end
  end
  for _, e in ipairs(w.list) do
    e.bf, e.cats, e.rot = bfs[e.id], cats[e.id], rots[e.id]
    local q = qs[e.id]
    if q and e.rot then NL.DecRoles(e.rot, q[1], q[2]) end -- 0.61.0
    e.de = des[e.id]
  end
  w.full, w.lvl = full, lvl
  return NL.NormSetups(w)
end

-- Wo steht ein Spieler im Setup? -> "g", Gruppe / "bench" / "out" / nil
function NL.SuWhere(e, n)
  for i, g in ipairs(e.g or {}) do for _, x in ipairs(g) do if x == n then return "g", i end end end
  for _, x in ipairs(e.bench or {}) do if x == n then return "bench" end end
  for _, x in ipairs(e.out or {}) do if x == n then return "out" end end
end
local function Place(e, n)
  local w, i = NL.SuWhere(e, n)
  return w and (w .. (i or "")) or "-"
end
-- Termin kurz: "Mi., 09.12. 20:00" (englisch: "Wed 09.12. 20:00")
function NL.SuWhen(e)
  if not e.starts then return T("ohne Termin") end
  local d = T(DAYNAMES[tonumber(date("%w", e.starts)) + 1] or "")
  if NL.lang == "en" then return format("%s %s", d:sub(1, 3), date("%d.%m. %H:%M", e.starts)) end
  return format("%s., %s", d:sub(1, 2), date("%d.%m. %H:%M", e.starts))
end
-- Setups, die noch kommen (oder gerade laufen) - 0.54: mit deinen Aenderungen an den Gruppen (Ziehen und Ablegen)
function NL.UpcomingSetups()
  local s, out, now = NexLootDB and NexLootDB.setups, {}, time()
  if type(s) ~= "table" or type(s.list) ~= "table" then return out end
  for _, e in ipairs(s.list) do
    if not e.starts or e.starts > now - NL.SU_SHOW then out[#out + 1] = NL.SuApply(e) end
  end
  return out
end

---------------------------------------------------------------
-- 0.54: Gruppen im Spiel umstellen - Spieler ziehen und ablegen: auf einen Spieler = tauschen, in eine Gruppe mit Platz
-- oder auf die Ersatzbank = verschieben. Gilt nur bei dir (Anzeige, "Alle einladen", "Gruppen einteilen"), bis das
-- Setup neu veroeffentlicht wird oder du "Zuruecksetzen" klickst. Webapp, Discord und die anderen sehen weiter das
-- veroeffentlichte Setup. (Die Zeile "Im Raid" kommt aus der Webapp und bleibt.)
-- NexLootDB.suEdit[id] = { rev = Stand des Setups, g = { {Namen}, ... }, bench = { Namen }, at = Zeit }
---------------------------------------------------------------
local function CopyL(l) local o = {} for i, x in ipairs(l or {}) do o[i] = x end return o end
local function SetOf(lists)
  local s, n = {}, 0
  for _, l in ipairs(lists) do for _, x in ipairs(l or {}) do if not s[x] then s[x], n = true, n + 1 end end end
  return s, n
end
local function SameSet(a, b)
  local sa, na = SetOf({ a })
  local sb, nb = SetOf({ b })
  if na ~= nb or #(a or {}) ~= #(b or {}) then return false end
  for x in pairs(sa) do if not sb[x] then return false end end
  return true
end
-- gespeicherte Aenderung zu diesem Setup - nur zum selben Stand und mit denselben Spielern, sonst nil
function NL.SuEditOf(e)
  local m = NexLootDB and NexLootDB.suEdit
  local x = type(m) == "table" and e and e.id and m[e.id]
  if type(x) ~= "table" or x.rev ~= e.rev or type(x.g) ~= "table" or type(x.bench) ~= "table" or #x.g ~= #e.g then return nil end
  local orig, mine, no, nm = { e.bench }, { x.bench }, #e.bench, #x.bench
  for i = 1, #e.g do
    if type(x.g[i]) ~= "table" or #x.g[i] > 5 then return nil end
    orig[#orig + 1], mine[#mine + 1] = e.g[i], x.g[i]
    no, nm = no + #e.g[i], nm + #x.g[i]
  end
  if no ~= nm then return nil end
  local sa, na = SetOf(orig)
  local sb, nb = SetOf(mine)
  if na ~= nb then return nil end
  for n in pairs(sa) do if not sb[n] then return nil end end
  return x
end
-- Setup mit deinen Aenderungen (Kopie: .edited, .orig = das veroeffentlichte); ohne Aenderung: e selbst
function NL.SuApply(e)
  local x = NL.SuEditOf(e)
  if not x then return e end
  local c = {}
  for k, v in pairs(e) do c[k] = v end
  c.g, c.bench, c.edited, c.orig = {}, CopyL(x.bench), true, e
  for i = 1, #x.g do c.g[i] = CopyL(x.g[i]) end
  return c
end
-- umstellen duerfen Offiziere, die Raidleitung und im Raid der Raidleiter und seine Assistenten
function NL.SuCanEdit() return (NL.CanWrite(ME) or (IsInRaid() and NL.IsRaidLead())) and true or false end
-- Spieler n ablegen: to = { kind = "g", i = Gruppe [, r = Platz eines Spielers] } oder { kind = "bench" [, r] }
-- -> true (geaendert) / false, Grund ("full": Gruppe voll)
function NL.SuDrop(e, n, to)
  if not (e and n and to) then return false end
  local base = e.orig or e
  local g, bench = {}, CopyL(e.bench)
  for i = 1, #e.g do g[i] = CopyL(e.g[i]) end
  local src, fr
  for i = 1, #g do for r, x in ipairs(g[i]) do if x == n then src, fr = g[i], r end end end
  for r, x in ipairs(bench) do if x == n then src, fr = bench, r end end
  local dst = (to.kind == "bench") and bench or g[to.i or 0]
  if not (src and dst) then return false end
  if to.r and dst[to.r] then -- auf einen Spieler: tauschen
    if dst[to.r] == n then return false end
    src[fr], dst[to.r] = dst[to.r], n
  else -- in eine Gruppe mit Platz oder auf die Ersatzbank
    if src == dst then return false end
    if to.kind ~= "bench" and #dst >= 5 then return false, "full" end
    table.remove(src, fr)
    dst[#dst + 1] = n
  end
  NL.SuSaveEdit(base, g, bench)
  return true
end
function NL.SuSaveEdit(e, g, bench)
  NexLootDB.suEdit = type(NexLootDB.suEdit) == "table" and NexLootDB.suEdit or {}
  local same = SameSet(e.bench, bench)
  for i = 1, #e.g do if not SameSet(e.g[i], g[i]) then same = false end end
  NexLootDB.suEdit[e.id] = (not same) and { rev = e.rev, g = g, bench = bench, at = time() } or nil
end
function NL.SuReset(id)
  if NexLootDB and type(NexLootDB.suEdit) == "table" then NexLootDB.suEdit[id] = nil end
end
-- neuer Stand (Webapp oder Gilde): Aenderungen zu Setups, die es nicht mehr gibt oder die neu veroeffentlicht sind, weg
function NL.SuPruneEdits()
  local m, s = NexLootDB and NexLootDB.suEdit, NexLootDB and NexLootDB.setups
  if type(m) ~= "table" then return end
  local by = {}
  for _, e in ipairs(type(s) == "table" and type(s.list) == "table" and s.list or {}) do by[e.id] = e end
  for id in pairs(m) do
    local e = by[id]
    if not e or not NL.SuEditOf(e) then
      m[id] = nil
      if e then say(T("Raid-Setup „%s“ ist neu veröffentlicht - deine Änderungen an den Gruppen gelten nicht mehr.", e.title)) end
    end
  end
end

-- Neueren Stand speichern. Rueckgabe: nil (nicht neuer) oder die eigenen Plaetze vorher (fuer NL.SetupNotice)
function NL.StoreSetups(s, from, web)
  if not (s and NexLootDB) then return nil end
  local cur = type(NexLootDB.setups) == "table" and NexLootDB.setups or nil
  -- (0.39: gleicher Stand nur, wenn unserer ohne Must-haves kam - von einer aelteren Version - und dieser sie hat; 0.41: ebenso
  -- ohne / mit Kategorien)
  if cur and ((tonumber(cur.at) or 0) > s.at or ((tonumber(cur.at) or 0) == s.at and NL.SuLvl(cur) >= NL.SuLvl(s))) then return nil end
  local old = { h = cur and cur.h or nil }
  if cur and type(cur.list) == "table" then
    for _, e in ipairs(cur.list) do
      if type(e) == "table" and e.id then
        old[e.id] = Place(e, ME)
        old["t" .. e.id] = table.concat(NL.SuTasks(e, ME), ", ")
        old["r" .. e.id] = NL.RotMine(e, true) -- 0.59
      end
    end
  end
  -- 0.60.0: Stand ohne Rotation (von einer aelteren NexLoot- oder Companion-Version): Setups, die sich nicht geaendert haben
  -- (gleiche ID, gleicher Stand rev), behalten die Rotation, die wir schon haben - vorher verschwand sie dadurch bei allen
  -- (0.61.0: ebenso die zweite Rolle je Boss, Immer drin und den Entzauberer - Stand von einer Version vor 0.61)
  if cur and type(cur.list) == "table" and NL.SuLvl(s) < NL.SU_LVL then
    local had = {}
    for _, e in ipairs(cur.list) do if type(e) == "table" and e.id then had[e.id] = e end end
    for _, e in ipairs(s.list) do
      local o = had[e.id]
      if o and o.rev == e.rev then
        if not e.rot and o.rot then e.rot = o.rot
        elseif e.rot and type(o.rot) == "table" and not e.rot.r and not e.rot.fx and #e.rot.b == #(o.rot.b or {}) then e.rot.r, e.rot.fx = o.rot.r, o.rot.fx end
        if not e.de and o.de then e.de = o.de end
      end
    end
  end
  s.by, s.web, s.got = from, web or nil, time()
  NexLootDB.setups = s
  NL.SuPruneEdits() -- 0.54: deine Aenderungen an den Gruppen - zu neu veroeffentlichten Setups nicht mehr
  if NL.RefreshSetup then NL.RefreshSetup() end
  if NL.UpdateMain then NL.UpdateMain() end
  return old
end
-- Hinweise im Chat: nur fuer Setups, in denen sich der eigene Platz oder die eigene Aufgabe (0.39) geaendert hat
function NL.SetupNotice(old)
  local s, lines, now = NexLootDB and NexLootDB.setups, {}, time()
  if type(old) ~= "table" or type(s) ~= "table" or (old.h and old.h == s.h) then return lines end
  for _, e in ipairs(s.list) do
    if not e.starts or e.starts > now - 3600 then
      local pc = Place(e, ME) ~= (old[e.id] or "-")
      local tk = table.concat(NL.SuTasks(e, ME), ", ")
      local tc = tk ~= (old["t" .. e.id] or "")
      local rk = NL.RotMine(e, true) -- 0.59: eigene Rotation geaendert (oder neu)
      local rc = rk ~= "" and rk ~= (old["r" .. e.id] or "")
      if pc or tc or rc then
        local txt
        if pc then
          local w, i = NL.SuWhere(e, ME)
          local k = (w == "g") and NL.SuCatAt(e, i) or nil -- 0.41: mit Kategorie
          txt = (k and T("du bist in „%s“, Gruppe %d", NL.SuCatName(e, k), i)) or (w == "g" and T("du bist in Gruppe %d", i)) or (w == "bench" and T("du bist auf der Ersatzbank"))
            or (w == "out" and T("du stehst bei „Nicht dabei“")) or T("du bist nicht mehr eingeteilt")
        end
        if tc then
          local tt = (tk ~= "") and T("deine Aufgabe: %s", tk) or T("keine Aufgabe mehr")
          txt = txt and (txt .. ", " .. tt) or tt
        end
        if rc then txt = txt and (txt .. ", " .. rk) or rk end
        lines[#lines + 1] = T("Raid-Setup „%s“ (%s): %s.", e.title, NL.SuWhen(e), txt) .. " " .. T("Ansehen: /nex setup")
      end
    end
  end
  return lines
end
-- aus WebData.lua (Companion-App): beim Laden. Die Hinweise kommen nach dem Einloggen (dann steht der volle Name fest).
function NL.ApplyWebSetups(ws)
  local s = NL.NormSetups(ws)
  if s then s.full, s.lvl = true, s.lvl or 2 end -- (aus der Webapp: alles, was die Companion-App liefert - ab 1.12 mit Kategorien, lvl = 3)
  local old = s and NL.StoreSetups(s, nil, true)
  if old then NL.suNew, NL.suOld = true, old end
end

---------------------------------------------------------------
-- 0.59: Rotation je Boss. Offiziere legen in der Webapp (Raid-Setup) fest, wer bei welchem Boss raus ist; alle sehen es auf der
-- Seite "Raid-Setup" ("Rotation") und in der Zeile "Du:". Wer dabei ist: alle in den Gruppen und auf der Ersatzbank, ohne die,
-- die bei diesem Boss raus sind. Getoetete Bosse merkt sich NexLoot (NexLootDB.rotKills = { { e, n, t }, ... }, 3 Tage): im
-- Zeitfenster des Setups (2 Stunden vor bis 10 Stunden nach Raidbeginn) sind sie abgehakt, der erste andere ist "als Naechstes".
---------------------------------------------------------------
function NL.RotRoster(e)
  local out, seen = {}, {}
  local function add(n) if n and not seen[n] then seen[n] = true; out[#out + 1] = n end end
  for i = 1, NL.SuGroups(e.size) do for _, n in ipairs(e.g and e.g[i] or {}) do add(n) end end
  for _, n in ipairs(e.bench or {}) do add(n) end
  return out
end
-- wer bei Boss i drin ist / raus ist (nur aus den Gruppen und der Ersatzbank)
function NL.RotSplit(e, i, roster)
  local isOut, ins, outs = {}, {}, {}
  for _, n in ipairs(e.rot and e.rot.o[i] or {}) do isOut[n] = true end
  for _, n in ipairs(roster or NL.RotRoster(e)) do
    if isOut[n] then outs[#outs + 1] = n else ins[#ins + 1] = n end
  end
  return ins, outs
end
-- 0.61.0: zweite Rolle je Boss (laut Rotation) und Hauptrolle (laut Setup)
NL.ROLE_NAME = { T = "Tank", H = "Heiler", D = "Schaden" }
function NL.RoleText(r) return T(NL.ROLE_NAME[r] or "?") end
function NL.SuMainRole(n)
  local s = NexLootDB and NexLootDB.setups
  local v = type(s) == "table" and type(s.people) == "table" and s.people[n]
  return type(v) == "string" and v:match("^%u*:([THD])$") or nil
end
-- 0.61.0: Entzauberer laut Raid-Setup (Webapp): aus dem Setup, das gerade laeuft (2 Std. vor bis 10 Std. nach Beginn) und die meisten
-- aus dem Raid hat. Er muss im Raid sein. -> Name, Setup oder nil
function NL.SetupDE()
  if not (NexLootDB and IsInRaid and IsInRaid()) then return nil end
  local raid, best, score = Roster(), nil, -1
  for _, e in ipairs(NL.UpcomingSetups()) do
    if e.de and raid[e.de] and NL.RotLive(e) then
      local sc = 0
      for _, x in ipairs(NL.RotRoster(e)) do if raid[x] then sc = sc + 1 end end
      if sc > score then best, score = e, sc end
    end
  end
  if best then return best.de, best end
  return nil
end
function NL.RotWindow(e)
  if e.starts then return e.starts - 2 * 3600, e.starts + 10 * 3600 end
  local now = time()
  return now - 10 * 3600, now + 60
end
function NL.RotLive(e)
  local a, z = NL.RotWindow(e)
  local now = time()
  return now >= a and now <= z
end
-- 0.59.1: Bossname vergleichen (von Hand eingetragen, ohne ID): klein, ohne Satzzeichen und Fuellwoerter. Passt, wenn gleich, wie
-- vor dem Komma ("Bandalar" = "Bandalar, Summit Guardian") oder wenn jedes Wort (ab 3 Buchstaben) darin vorkommt ("Battalion" in
-- "Time-Lost Battalion") - oder andersherum. Wie in der Webapp (rotFit2), die solchen Bossen beim Speichern die ID gibt.
local ROT_STOP = { the = true, of = true, ["and"] = true, der = true, die = true, das = true, und = true, von = true }
local function RotWords(s)
  local t = {}
  s = tostring(s or ""):lower():gsub("'", ""):gsub("\226\128\153", "")
  for w in s:gmatch("[%w\128-\255]+") do if not ROT_STOP[w] then t[#t + 1] = w end end
  return t
end
function NL.RotFit(typed, full)
  local a, b = RotWords(typed), RotWords(full)
  if #a == 0 or #b == 0 then return false end
  local sa = table.concat(a, " ")
  if sa == table.concat(b, " ") or sa == table.concat(RotWords(tostring(full):match("^([^,]*)")), " ") then return true end
  local function within(x, y) -- jedes Wort von x (ab 3 Buchstaben) kommt in y vor
    local has = {}
    for _, w in ipairs(y) do has[w] = true end
    for _, w in ipairs(x) do if #w < 3 or not has[w] then return false end end
    return true
  end
  return within(a, b) or within(b, a) -- (auch andersherum: "Nythus the Dreambound" ~ "Nythus")
end
function NL.RotKilled(e, b)
  local l = NexLootDB and type(NexLootDB.rotKills) == "table" and NexLootDB.rotKills or {}
  local a, z = NL.RotWindow(e)
  for _, k in ipairs(l) do
    local t = type(k) == "table" and tonumber(k.t) or 0
    if t >= a and t <= z then
      if (b.e or 0) > 0 then -- (mit ID: nur ueber die ID - gleich in jeder Sprache)
        if tonumber(k.e) == b.e then return true end
      elseif type(k.n) == "string" and NL.RotFit(b.n, k.n) then -- 0.59.1: ohne ID auch mit kurzem Namen
        return true
      end
    end
  end
  return false
end
function NL.RotOnKill(enc, name)
  if not NexLootDB then return end
  local e, n = tonumber(Plain(enc)), Plain(name)
  if not (e and e > 0) then e = nil end
  if type(n) ~= "string" or n == "" then n = nil end
  if not (e or n) then return end
  local now, keep = time(), {}
  for _, k in ipairs(type(NexLootDB.rotKills) == "table" and NexLootDB.rotKills or {}) do
    if type(k) == "table" and (tonumber(k.t) or 0) > now - 3 * 86400 then
      if now - (tonumber(k.t) or 0) < 120 and ((e and k.e == e) or (n and k.n == n)) then return end -- (ENCOUNTER_END und BOSS_KILL)
      keep[#keep + 1] = k
    end
  end
  keep[#keep + 1] = { e = e, n = n, t = now }
  while #keep > 80 do table.remove(keep, 1) end
  NexLootDB.rotKills = keep
  if NL.RefreshSetup then NL.RefreshSetup() end
  NL.RotWhisperSoon(e, n) -- 0.60.0: Wechsel anfluestern (Raidleiter)
end
do
  local f = CreateFrame("Frame")
  pcall(f.RegisterEvent, f, "ENCOUNTER_END")
  pcall(f.RegisterEvent, f, "BOSS_KILL")
  f:SetScript("OnEvent", function(_, event, a1, a2, a3, a4, a5)
    if event == "BOSS_KILL" then pcall(NL.RotOnKill, a1, a2) return end
    local ok = Plain(a5)
    if ok == 1 or ok == true then pcall(NL.RotOnKill, a1, a2) end
  end)
end
---------------------------------------------------------------
-- 0.60.0: Wechsel anfluestern. Nach einem Kill fluestert der Raidleiter alle an, die laut Rotation beim naechsten Boss wechseln:
-- „Du bist raus“ (beim getoeteten Boss drin, beim naechsten raus) bzw. „Du kommst rein“ (andersherum). Naechster Boss = der erste
-- noch nicht getoetete in der Reihenfolge der Rotation. Das Setup: eins, das gerade laeuft, eine Rotation mit diesem Boss hat
-- und mit den meisten aus dem Raid. Erst nach dem Kampf (und wenn WoW wieder Chat-Nachrichten erlaubt). Aus: Schalter auf der
-- Seite „Raid-Setup“ (NexLootDB.rotWhisper = false); nicht, wenn „NexLoot verwenden?“ mit Nein beantwortet ist.
---------------------------------------------------------------
function NL.RotWhisperOn() return not (NexLootDB and NexLootDB.rotWhisper == false) end
function NL.RotSwapPlan(enc, name)
  local ke, kn = tonumber(Plain(enc)), Plain(name)
  if type(kn) ~= "string" or kn == "" then kn = nil end
  local raid, best, bi, score = Roster(), nil, nil, -1
  for _, e in ipairs(NL.UpcomingSetups()) do
    if type(e.rot) == "table" and type(e.rot.b) == "table" and NL.RotLive(e) then
      local hit
      for i, b in ipairs(e.rot.b) do
        if (b.e or 0) > 0 then
          if ke and b.e == ke then hit = i break end
        elseif kn and NL.RotFit(b.n, kn) then hit = i break end
      end
      if hit then
        local sc = 0
        for _, x in ipairs(NL.RotRoster(e)) do if raid[x] then sc = sc + 1 end end
        if sc > score then best, bi, score = e, hit, sc end
      end
    end
  end
  if not best then return nil end
  local j
  for k, b in ipairs(best.rot.b) do
    if k ~= bi and not NL.RotKilled(best, b) then j = k break end
  end
  if not j then return nil end
  local roster = NL.RotRoster(best)
  local insI, insJ = NL.RotSplit(best, bi, roster), NL.RotSplit(best, j, roster)
  local inI, inJ, goOut, comeIn = {}, {}, {}, {}
  for _, x in ipairs(insI) do inI[x] = true end
  for _, x in ipairs(insJ) do inJ[x] = true; if not inI[x] then comeIn[#comeIn + 1] = x end end
  for _, x in ipairs(insI) do if not inJ[x] then goOut[#goOut + 1] = x end end
  return best, bi, j, goOut, comeIn
end
function NL.RotWhisperSwaps(enc, name)
  if not (NexLootDB and NL.RotWhisperOn() and IsInRaid and IsInRaid() and UnitIsGroupLeader and UnitIsGroupLeader("player")) then return end
  if NL.RaidSaidNo and NL.RaidSaidNo() then return end
  local e, bi, j, goOut, comeIn = NL.RotSwapPlan(enc, name)
  if not e then return end
  -- 0.61.0: mit der zweiten Rolle (laut Rotation) - wer reinkommt, erfaehrt als was; wer drin bleibt, aber die Rolle wechselt, auch
  local rj, ri = (e.rot.r and e.rot.r[j]) or {}, (e.rot.r and e.rot.r[bi]) or {}
  local came, roleCh = {}, {}
  for _, x in ipairs(comeIn) do came[x] = true end
  for _, x in ipairs((NL.RotSplit(e, j, NL.RotRoster(e)))) do
    if not came[x] and (rj[x] or ri[x]) and rj[x] ~= ri[x] then roleCh[#roleCh + 1] = x end
  end
  table.sort(roleCh)
  if #goOut == 0 and #comeIn == 0 and #roleCh == 0 then return end
  local bn = e.rot.b[j].n or "?"
  for _, x in ipairs(goOut) do if x ~= ME then NL.Whisper(x, T("[NexLoot] Wechsel für %s: Du bist raus.", bn)) end end
  for _, x in ipairs(comeIn) do
    if x ~= ME then
      if rj[x] then NL.Whisper(x, T("[NexLoot] Wechsel für %s: Du kommst rein - als %s.", bn, NL.RoleText(rj[x])))
      else NL.Whisper(x, T("[NexLoot] Wechsel für %s: Du kommst rein.", bn)) end
    end
  end
  local rl = {}
  for _, x in ipairs(roleCh) do
    local nr = rj[x] or NL.SuMainRole(x)
    rl[#rl + 1] = x .. " " .. (nr and T("als %s", NL.RoleText(nr)) or T("(Hauptrolle)"))
    if x ~= ME then
      if rj[x] then NL.Whisper(x, T("[NexLoot] Wechsel für %s: Du bleibst drin - jetzt als %s.", bn, NL.RoleText(rj[x])))
      elseif nr then NL.Whisper(x, T("[NexLoot] Wechsel für %s: Du bleibst drin - wieder als %s.", bn, NL.RoleText(nr)))
      else NL.Whisper(x, T("[NexLoot] Wechsel für %s: Du bleibst drin - wieder in deiner Hauptrolle.", bn)) end
    end
  end
  local inT = {}
  for _, x in ipairs(comeIn) do inT[#inT + 1] = rj[x] and (x .. " (" .. T("als %s", NL.RoleText(rj[x])) .. ")") or x end
  say(T("Wechsel für %s angeflüstert - raus: %s · rein: %s", bn,
    #goOut > 0 and table.concat(goOut, ", ") or T("niemand"), #inT > 0 and table.concat(inT, ", ") or T("niemand"))
    .. ((#rl > 0) and (" · " .. T("Rolle: %s", table.concat(rl, ", "))) or ""))
end
function NL.RotWhisperSoon(enc, name, tries)
  tries = tries or 0
  C_Timer.After((tries == 0) and 3 or 2, function()
    local busy = (InCombatLockdown and InCombatLockdown())
      or (C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown())
    if busy and tries < 45 then return NL.RotWhisperSoon(enc, name, tries + 1) end
    local ok, err = pcall(NL.RotWhisperSwaps, enc, name)
    if not ok and geterrorhandler then geterrorhandler()(err) end
  end)
end

---------------------------------------------------------------
-- 0.60.0: Welcher Boss hat welches Item gedroppt? Fuer „Setup zusammenstellen“ in der Webapp (0.58): wer ein Item von einem Boss noch
-- auf der Wishlist hat, ist bei dem Boss drin. Der Vergabezeitpunkt reicht dafuer nicht (Loot wird oft gesammelt verteilt) - also
-- beim Oeffnen des Beute-Fensters, bis 10 Minuten nach einem Kill: Items ab Rar von der Quelle, die der Boss ist. Erkannt an der
-- gemerkten NPC-ID (oder Truhe) des Bosses - oder daran, dass sie mindestens 2 epische Items hat (dann wird sie gemerkt).
--   NexLootDB.bossLoot = { [Encounter-ID] = { n = Boss, i = Instanz, it = { [Item] = { c = bei so vielen Kills, t0, t, k = letzter Kill } } } }
--   NexLootDB.bossNpc = { ["npc<ID>" / "go<ID>"] = Encounter-ID }
-- Die Companion-App (ab 1.21) laedt es hoch (nexloot_comp.sql).
---------------------------------------------------------------
NL.BL_WIN = 600
function NL.LastKill()
  local l = NexLootDB and type(NexLootDB.rotKills) == "table" and NexLootDB.rotKills or {}
  local k = l[#l]
  if type(k) == "table" and tonumber(k.e) and (tonumber(k.t) or 0) > time() - NL.BL_WIN then return k end
  return nil
end
function NL.LootSrcKey(guid)
  if type(guid) ~= "string" then return nil end
  local kind, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
  if not kind then return nil end
  return ((kind == "GameObject") and "go" or "npc") .. id
end
function NL.BossLootAdd(k, items)
  NexLootDB.bossLoot = type(NexLootDB.bossLoot) == "table" and NexLootDB.bossLoot or {}
  local all, e, now = NexLootDB.bossLoot, math.floor(tonumber(k.e)), time()
  local b = all[e]
  if type(b) ~= "table" then
    local n = 0
    for _ in pairs(all) do n = n + 1 end
    if n >= 200 then return end
    b = {}
    all[e] = b
  end
  b.n = (type(k.n) == "string" and k.n) or b.n
  if not b.i then b.i = GetInstanceInfo and Plain((GetInstanceInfo())) or nil end
  b.it = type(b.it) == "table" and b.it or {}
  for _, id in ipairs(items) do
    local x = b.it[id]
    if type(x) ~= "table" then
      local n = 0
      for _ in pairs(b.it) do n = n + 1 end
      if n < 60 then x = { c = 0, t0 = now }; b.it[id] = x end
    end
    if x and x.k ~= k.t then x.c, x.t, x.k = (tonumber(x.c) or 0) + 1, now, k.t end -- (einmal je Kill, auch nach /reload)
  end
end
function NL.BossLootScan()
  local k = NL.LastKill()
  if not (k and NexLootDB and GetNumLootItems) then return end
  local src = {}
  for slot = 1, GetNumLootItems() do
    local link = GetLootSlotLink and Plain(GetLootSlotLink(slot))
    local id = type(link) == "string" and tonumber(link:match("item:(%d+)"))
    if id then
      local _, _, _, _, q, _, quest = GetLootSlotInfo(slot)
      q = tonumber(Plain(q)) or 0
      local key = NL.LootSrcKey(GetLootSourceInfo and Plain((GetLootSourceInfo(slot)))) or "?"
      local s = src[key] or { items = {}, epic = 0 }
      src[key] = s
      if Plain(quest) ~= true and q >= 3 then
        s.items[#s.items + 1] = id
        if q >= 4 then s.epic = s.epic + 1 end
      end
    end
  end
  NexLootDB.bossNpc = type(NexLootDB.bossNpc) == "table" and NexLootDB.bossNpc or {}
  for key, s in pairs(src) do
    local known = key ~= "?" and NexLootDB.bossNpc[key] == k.e
    if #s.items > 0 and (known or s.epic >= 2) then
      if key ~= "?" and s.epic >= 2 then NexLootDB.bossNpc[key] = k.e end
      NL.BossLootAdd(k, s.items)
    end
  end
end

-- eigene Rotation als Text ("Rotation: raus bei Lucifron, Magmadar"); plain: ohne Farben (Hinweis im Chat). Nicht in den Gruppen
-- und nicht auf der Ersatzbank oder keine Rotation: ""
function NL.RotMine(e, plain)
  local r = e and e.rot
  if not r then return "" end
  local inR = false
  for _, n in ipairs(NL.RotRoster(e)) do if n == ME then inR = true break end end
  if not inR then return "" end
  local outs = {}
  for i, b in ipairs(r.b) do
    for _, n in ipairs(r.o[i] or {}) do
      if n == ME then outs[#outs + 1] = NL.ConsBossShort and NL.ConsBossShort(b.n, 120) or b.n break end
    end
  end
  local txt, col
  if #outs == 0 then txt, col = T("Rotation: überall dabei"), "55ff55"
  elseif #outs == #r.b then txt, col = T("Rotation: bei keinem Boss dabei"), "ff6060"
  else
    local l = {}
    for j = 1, math.min(4, #outs) do l[j] = outs[j] end
    txt, col = T("Rotation: raus bei %s", table.concat(l, ", ") .. ((#outs > 4) and (" +" .. (#outs - 4)) or "")), "ff6060"
  end
  -- 0.61.0: zweite Rolle - "als Heiler bei Gloomlurker, Kathris"
  local byRole, order = {}, {}
  for i, b in ipairs(r.b) do
    local x = r.r and r.r[i] and r.r[i][ME]
    if x then
      if not byRole[x] then byRole[x] = {}; order[#order + 1] = x end
      local l = byRole[x]
      l[#l + 1] = NL.ConsBossShort and NL.ConsBossShort(b.n, 120) or b.n
    end
  end
  for _, x in ipairs(order) do
    local l, k = byRole[x], {}
    for j = 1, math.min(3, #l) do k[j] = l[j] end
    txt = txt .. " · " .. T("als %s bei %s", NL.RoleText(x), table.concat(k, ", ") .. ((#l > 3) and (" +" .. (#l - 3)) or ""))
  end
  if plain then return txt end
  return "  ·  |cff" .. col .. txt .. "|r"
end

---------------------------------------------------------------
-- 0.39: Must-have Buffs und Debuffs, Zuteilungen. Die Gilde legt in der Webapp fest, was in jeden Raid gehoert; im
-- Raid-Planer teilen Offiziere zu (Hexer X -> Tollkuehnheit, Schamane Y -> Windzorn, Seelenstein auf Heiler Z).
-- Die Companion-App (ab 1.11) schreibt es pro Setup in WebData.lua: e.bf = { { id, m = Must-have, ok = im Raid
-- vorhanden, a = { { n = Name, g = { Gruppen }, t = Ziel } } } }. Verteilt wird es mit den Setups (Datensatz "B";
-- aeltere Versionen ueberspringen ihn). Katalog wie in der Webapp (index.html: RB, RB_CATS) - Reihenfolge, Abschnitte (c),
-- asg = zuteilbar (Debuffs, raidweite Totems, Schlachtruf, Segen ...), tgt = auf einen Spieler (Ziel), party = wirkt in WoW Forever nur
-- auf die eigene Gruppe, grp = nach Gruppen aufteilbar (in WoW Forever keine: Buffs wirken raidweit).
---------------------------------------------------------------
NL.RB = {
  { id = "int", k = "b", i = "spell_holy_magicalsentry", de = "Arkane Intelligenz", en = "Arcane Intellect", sd = "Int", se = "Intellect", c = 1 },
  { id = "fort", k = "b", i = "spell_holy_wordfortitude", de = "Machtwort: Seelenstärke", en = "Power Word: Fortitude", sd = "Seelenstärke", se = "Fortitude", c = 1 },
  { id = "spirit", k = "b", i = "spell_holy_divinespirit", de = "Göttlicher Willen", en = "Divine Spirit", sd = "Willen", se = "Spirit", c = 1 },
  { id = "sprot", k = "b", i = "spell_shadow_antishadow", de = "Schattenschutz", en = "Shadow Protection", sd = "Schattenschutz", se = "Shadow Prot.", c = 1 },
  { id = "motw", k = "b", i = "spell_nature_regeneration", de = "Mal der Wildnis", en = "Mark of the Wild", sd = "Mal der Wildnis", se = "Mark", c = 1 },
  { id = "kings", k = "b", i = "spell_magic_magearmor", de = "Segen der Könige", en = "Blessing of Kings", sd = "Könige", se = "Kings", c = 2, asg = true },
  { id = "might", k = "b", i = "spell_holy_fistofjustice", de = "Segen der Macht", en = "Blessing of Might", sd = "Macht", se = "Might", c = 2, asg = true },
  { id = "wisdom", k = "b", i = "spell_holy_sealofwisdom", de = "Segen der Weisheit", en = "Blessing of Wisdom", sd = "Weisheit", se = "Wisdom", c = 2, asg = true },
  { id = "lotp", k = "b", i = "spell_nature_unyeildingstamina", de = "Rudelführer / Mondkin-Aura", en = "Leader of the Pack / Moonkin Aura", sd = "Rudelführer / Mondkin", se = "LotP / Moonkin", c = 3 },
  { id = "tsa", k = "b", i = "ability_trueshot", de = "Aura des Volltreffers", en = "Trueshot Aura", sd = "Volltreffer", se = "Trueshot", c = 3 },
  { id = "bs", k = "b", i = "ability_warrior_battleshout", de = "Schlachtruf", en = "Battle Shout", sd = "Schlachtruf", se = "Battle Shout", c = 4, asg = true },
  { id = "wf", k = "b", i = "spell_nature_windfury", de = "Totem des Windzorns", en = "Windfury Totem", sd = "Windzorn", se = "Windfury", c = 5, asg = true },
  { id = "goa", k = "b", i = "spell_nature_invisibilitytotem", de = "Totem der luftgleichen Anmut", en = "Grace of Air Totem", sd = "Anmut", se = "Grace of Air", c = 5, asg = true },
  { id = "soe", k = "b", i = "spell_nature_earthbindtotem", de = "Totem der Erdstärke", en = "Strength of Earth Totem", sd = "Erdstärke", se = "Strength of Earth", c = 5, asg = true },
  { id = "mtt", k = "b", i = "spell_frost_summonwaterelemental", de = "Totem der Manaflut", en = "Mana Tide Totem", sd = "Manaflut", se = "Mana Tide", c = 5, party = true },
  { id = "insp", k = "b", i = "spell_holy_layonhands", de = "Inspiration", en = "Inspiration", sd = "Inspiration", se = "Inspiration", c = 6 },
  { id = "ah", k = "b", i = "spell_nature_undyingstrength", de = "Ahnenheilung", en = "Ancestral Healing", sd = "Ahnenheilung", se = "Ancestral Healing", c = 6 },
  -- 0.56.6: WoW Forever, Schatten-Talent: Willenskraft +15 % fuer die eigene Gruppe (zwei Schattenpriester in einer Gruppe stapeln nicht)
  { id = "dinsp", k = "b", i = "spell_warlock_demonsoul", de = "Dunkle Inspiration", en = "Dark Inspiration", sd = "Dunkle Inspiration", se = "Dark Inspiration", c = 6, party = true },
  { id = "pi", k = "b", i = "spell_holy_powerinfusion", de = "Seele der Macht", en = "Power Infusion", sd = "Seele der Macht", se = "Power Infusion", c = 7, tgt = true, asg = true },
  { id = "innerv", k = "b", i = "spell_nature_lightning", de = "Anregen", en = "Innervate", sd = "Anregen", se = "Innervate", c = 7, tgt = true, asg = true },
  { id = "soulstone", k = "b", i = "spell_shadow_soulgem", de = "Seelenstein", en = "Soulstone", sd = "Seelenstein", se = "Soulstone", c = 7, tgt = true, asg = true },
  { id = "fw", k = "b", i = "spell_holy_excorcism", de = "Furchtzauberschutz", en = "Fear Ward", sd = "Furchtzauberschutz", se = "Fear Ward", c = 7, tgt = true, asg = true },
  { id = "coe", k = "d", i = "spell_shadow_chilltouch", de = "Fluch der Elemente", en = "Curse of the Elements", sd = "Elemente", se = "Elements", c = 8, asg = true },
  { id = "cot", k = "d", i = "spell_shadow_curseoftounges", de = "Fluch der Sprachen", en = "Curse of Tongues", sd = "Sprachen", se = "Tongues", c = 8, asg = true },
  { id = "cow", k = "d", i = "spell_shadow_curseofmannoroth", de = "Fluch der Schwäche", en = "Curse of Weakness", sd = "Schwäche", se = "Weakness", c = 8, asg = true },
  { id = "sunder", k = "d", i = "ability_warrior_sunder", de = "Rüstung zerreißen / schwächen", en = "Sunder Armor / Expose Armor", sd = "Zerreißen / Schwächen", se = "Sunder / Expose", c = 9, asg = true },
  -- 0.56.13: Staubwolke (Begleiter) stapelt nicht mit Feenfeuer / Fluch der Tollkuehnheit - ein Eintrag (frueher "dust")
  { id = "ff", k = "d", i = "spell_nature_faeriefire", de = "Feenfeuer / Fluch der Tollkühnheit / Staubwolke", en = "Faerie Fire / Curse of Recklessness / Dust Cloud",
    sd = "Feenfeuer / Tollkühnheit / Staubwolke", se = "Faerie Fire / Recklessness / Dust Cloud", c = 9, asg = true },
  { id = "demo", k = "d", i = "ability_warrior_warcry", de = "Demoralisierender Ruf / Brüllen", en = "Demoralizing Shout / Roar", sd = "Demoralisieren", se = "Demoralize", c = 10, asg = true },
  { id = "screech", k = "d", i = "ability_hunter_pet_bat", de = "Demoralisierendes Kreischen (Begleiter)", en = "Demoralizing Screech (pet)", sd = "Kreischen", se = "Screech", c = 10, asg = true },
  { id = "vind", k = "d", i = "spell_holy_vindication", de = "Rechtfertigung (Vindication)", en = "Vindication", sd = "Rechtfertigung", se = "Vindication", c = 10, asg = true },
  { id = "tc", k = "d", i = "spell_nature_thunderclap", de = "Donnerknall", en = "Thunder Clap", sd = "Donnerknall", se = "Thunder Clap", c = 11, asg = true },
  { id = "is", k = "d", i = "spell_nature_insectswarm", de = "Insektenschwarm", en = "Insect Swarm", sd = "Insektenschwarm", se = "Insect Swarm", c = 12, asg = true },
  { id = "scorpid", k = "d", i = "ability_hunter_criticalshot", de = "Stich des Skorpids", en = "Scorpid Sting", sd = "Skorpidstich", se = "Scorpid Sting", c = 12, asg = true },
  { id = "jow", k = "d", i = "spell_holy_righteousnessaura", de = "Richturteil der Weisheit", en = "Judgement of Wisdom", sd = "Urteil: Weisheit", se = "Judgement: Wisdom", c = 13, asg = true },
  { id = "jol", k = "d", i = "spell_holy_healingaura", de = "Richturteil des Lichts", en = "Judgement of Light", sd = "Urteil: Licht", se = "Judgement: Light", c = 13, asg = true },
  { id = "jotc", k = "d", i = "spell_holy_holysmite", de = "Richturteil des Kreuzfahrers", en = "Judgement of the Crusader", sd = "Urteil: Kreuzfahrer", se = "Judgement: Crusader", c = 13, asg = true },
  { id = "hm", k = "d", i = "ability_hunter_snipershot", de = "Mal des Jägers", en = "Hunter's Mark", sd = "Mal des Jägers", se = "Hunter's Mark", c = 14, asg = true },
}
-- Reihenfolge der Raid-Talente in der Meldung "Punkte#geskillt/geprueft" (wie RB_TALBITS in der Webapp - nie umstellen, nur anhaengen)
NL.RB_TALBITS = { "lotp", "tsa", "insp", "pi", "mtt", "ah", "vind", "is", "dinsp" }
-- fruehere Kennungen (vor dem Zusammenlegen) -> heutige
NL.RB_ALIAS = { cor = "ff", ea = "sunder", moonkin = "lotp", dust = "ff" } -- (0.56.13: + Staubwolke; Segen des Lichts faellt weg)
NL.RB_BY = {}
for i, b in ipairs(NL.RB) do
  b.o = i
  NL.RB_BY[b.id] = b
end

-- Must-haves / Zuteilungen eines Setups pruefen (aus WebData.lua oder aus der Gilde); nichts Brauchbares: nil
function NL.SuBuffs(v)
  if type(v) ~= "table" then return nil end
  local out, seen = {}, {}
  for _, x in ipairs(v) do
    local id = type(x) == "table" and type(x.id) == "string" and x.id or nil
    if id and #id <= 16 and id:match("^[a-z0-9]+$") and not seen[id] and #out < 60 then
      seen[id] = true
      local b = { id = id, m = (x.m == true) or nil, ok = (x.ok == true) or nil }
      if type(x.oc) == "table" and #x.oc >= 1 and #x.oc <= 8 then -- 0.41: vorhanden je Kategorie
        b.oc = {}
        for k = 1, #x.oc do b.oc[k] = (x.oc[k] == true) end
      end
      local al, an = {}, {}
      for _, y in ipairs(type(x.a) == "table" and x.a or {}) do
        local n = type(y) == "table" and NL.SuName(y.n) or nil
        if n and not an[n] and #al < 40 then -- (0.41: hoechstens 5 je Kategorie, bis zu 8 Kategorien)
          an[n] = true
          local g, gs = {}, {}
          for _, v in ipairs(type(y.g) == "table" and y.g or {}) do
            v = tonumber(v)
            if v and v >= 1 and v <= 8 and v == math.floor(v) and not gs[v] then
              gs[v] = true
              g[#g + 1] = v
            end
          end
          table.sort(g)
          al[#al + 1] = { n = n, g = (#g > 0) and g or nil, t = NL.SuName(y.t) }
        end
      end
      if #al > 0 then b.a = al end
      out[#out + 1] = b
    end
  end
  return (#out > 0) and out or nil
end

-- Uebertragung (Datensatz "B~<Setup>~..."): Eintraege mit ",", Felder mit ":" (Kennung : m/o : Zuteilungen [: 0.41 je Kategorie
-- vorhanden "101"]), Zuteilungen mit "/", jede Name@Gruppen@Ziel (Gruppen mit "."); Namen %-kodiert wie sonst, dazu "@" und "."
local function BEnc(s) return (NL.SuEnc(s):gsub("[@%.]", function(c) return format("%%%02X", c:byte()) end)) end
function NL.EncBuffs(bf)
  local t = {}
  for _, b in ipairs(bf or {}) do
    local as = {}
    for _, a in ipairs(b.a or {}) do as[#as + 1] = BEnc(a.n) .. "@" .. table.concat(a.g or {}, ".") .. "@" .. BEnc(a.t or "") end
    local oc = ""
    if b.oc then
      local o = {}
      for k, v in ipairs(b.oc) do o[k] = v and "1" or "0" end
      oc = ":" .. table.concat(o)
    end
    t[#t + 1] = b.id .. ":" .. (b.m and "m" or "") .. (b.ok and "o" or "") .. ":" .. table.concat(as, "/") .. oc
  end
  return table.concat(t, ",")
end
function NL.DecBuffs(s)
  local out = {}
  for _, x in ipairs(NL.Split(s or "", ",")) do
    local f = NL.Split(x, ":")
    if f[1] ~= "" and #f >= 3 then
      local b = { id = f[1], m = f[2]:find("m", 1, true) and true or nil, ok = f[2]:find("o", 1, true) and true or nil, a = {} }
      for _, y in ipairs(NL.Split(f[3], "/")) do
        local p = NL.Split(y, "@")
        if p[1] ~= "" then
          local g = {}
          for _, v in ipairs(NL.Split(p[2] or "", ".")) do g[#g + 1] = tonumber(v) end
          b.a[#b.a + 1] = { n = NL.SuDec(p[1]), g = g, t = (p[3] and p[3] ~= "") and NL.SuDec(p[3]) or nil }
        end
      end
      if f[4] and f[4]:match("^[01]+$") then -- 0.41: je Kategorie vorhanden
        b.oc = {}
        for ch in f[4]:gmatch("[01]") do b.oc[#b.oc + 1] = (ch == "1") end
      end
      out[#out + 1] = b
    end
  end
  return out
end

function NL.RbName(b) return (NL.lang == "en") and b.en or b.de end
function NL.RbShort(b) return (NL.lang == "en") and b.se or b.sd end
-- { 1, 2, 3, 5 } -> "Gr. 1–3, 5"
function NL.RbGr(g)
  local out, i = {}, 1
  while g and i <= #g do
    local j = i
    while j < #g and g[j + 1] == g[j] + 1 do j = j + 1 end
    out[#out + 1] = (j > i) and (g[i] .. "–" .. g[j]) or tostring(g[i])
    i = j + 1
  end
  return T("Gr. %s", table.concat(out, ", "))
end
-- wer: "Varek Aschenherz", "Ilvara Sternfeuer (Gr. 1–2)", "Varek Aschenherz auf Lyria Morgentau"
function NL.RbWho(b, a)
  local s = a.n .. ((a.g and b.grp) and (" (" .. NL.RbGr(a.g) .. ")") or "")
  return (a.t and b.tgt) and T("%s auf %s", s, a.t) or s
end
-- eigene Aufgabe: "Fluch der Elemente", "Arkane Intelligenz (Gr. 1–2)", "Seelenstein auf Lyria Morgentau"
function NL.RbTask(b, a)
  local s = NL.RbName(b) .. ((a.g and b.grp) and (" (" .. NL.RbGr(a.g) .. ")") or "")
  return (a.t and b.tgt) and T("%s auf %s", s, a.t) or s
end
function NL.SuFirst(n) n = tostring(n or ""); return n:match("^(%S+)") or n end
-- Eintraege eines Setups in der Reihenfolge des Katalogs: { { b = Katalog, x = Eintrag } } (unbekannte Kennungen fallen weg,
-- fruehere werden umgesetzt; Zuteilungen nur, wo es etwas zuzuteilen gibt)
function NL.SuBf(e)
  local out, seen = {}, {}
  for _, x in ipairs(e and e.bf or {}) do
    local id = NL.RB_ALIAS[x.id] or x.id
    local b = NL.RB_BY[id]
    if b and not seen[id] then
      seen[id] = #out + 1
      if x.a and not b.asg then x = { id = id, m = x.m, ok = x.ok } end
      out[#out + 1] = { b = b, x = x }
    elseif b then -- 0.56.13: zwei fruehere Eintraege sind jetzt einer (Staubwolke -> Feenfeuer): Pflicht, vorhanden, Zuteilungen zusammen
      local p, a, an = out[seen[id]], {}, {}
      for _, y in ipairs(p.x.a or {}) do if not an[y.n] then an[y.n] = true; a[#a + 1] = y end end
      if b.asg then for _, y in ipairs(x.a or {}) do if not an[y.n] then an[y.n] = true; a[#a + 1] = y end end end
      p.x = { id = id, m = (p.x.m or x.m) or nil, ok = (p.x.ok or x.ok) or nil, oc = p.x.oc, a = (#a > 0) and a or nil }
    end
  end
  table.sort(out, function(p, q) return p.b.o < q.b.o end)
  return out
end
-- Aufgaben eines Spielers im Setup (Texte); warn: mit "(nicht geskillt!)", wo das gemeldete Talent fehlt
function NL.SuTasks(e, n, warn)
  local out = {}
  for _, p in ipairs(NL.SuBf(e)) do
    for _, a in ipairs(p.x.a or {}) do
      if a.n == n then
        out[#out + 1] = NL.RbTask(p.b, a) .. ((warn and NL.SuSkilled(n, p.b) == false) and (" |cffff5555(" .. T("nicht geskillt!") .. ")|r" .. warn) or "")
      end
    end
  end
  return out
end

-- 0.39: Raid-Talente - was jemand wirklich geskillt hat (z. B. Rechtfertigung als Vergelter meist nicht). Jeder meldet es mit den
-- Talentpunkten: "0/21/30#05/ff" (hex: Bits geskillt / Bits geprueft, Reihenfolge NL.RB_TALBITS wie in der Webapp). Erkannt am
-- Namen des Talents = Name des Zaubers in der Spielsprache (GetSpellInfo), so passt es in jeder Sprache.
NL.RB_TALSPELLS = { lotp = { 17007, 24858 }, tsa = { 19506 }, insp = { 14892 }, pi = { 10060 }, mtt = { 16190 }, ah = { 16176 }, vind = { 9452 }, is = { 5570 },
  dinsp = { 1326159 } }
local function SpellName(id)
  if C_Spell and C_Spell.GetSpellInfo then
    local ok, i = pcall(C_Spell.GetSpellInfo, id)
    if ok and type(i) == "table" and type(i.name) == "string" and i.name ~= "" then return i.name end
  end
  if GetSpellInfo then
    local ok, n = pcall(GetSpellInfo, id)
    if ok and type(n) == "string" and n ~= "" then return n end
  end
end
function NL.MyRaidTalents()
  local old, cfg, tree = GetNumTalentTabs and GetNumTalents and GetTalentInfo
  if not old then -- 0.56.6: WoW Forever - Talente ueber C_Traits
    cfg, tree = NL.TraitTalents()
    if not (cfg and C_Traits.GetTreeNodes and C_Traits.GetNodeInfo and C_Traits.GetEntryInfo and C_Traits.GetDefinitionInfo) then return nil end
  end
  local names, checked, has, any = {}, {}, {}, false
  for k, id in ipairs(NL.RB_TALBITS) do
    for _, sid in ipairs(NL.RB_TALSPELLS[id] or {}) do
      local n = SpellName(sid)
      if n then names[n], checked[k], any = k, true, true end
    end
  end
  if not any then return nil end
  if old then
    for tab = 1, math.min(tonumber(GetNumTalentTabs()) or 0, 4) do
      for i = 1, (tonumber(GetNumTalents(tab)) or 0) do
        local ok, name, _, _, _, rank = pcall(GetTalentInfo, tab, i)
        local k = ok and name and names[name]
        if k and (tonumber(rank) or 0) > 0 then has[k] = true end
      end
    end
  else -- (Knoten mit Punkten -> Zauber -> Name)
    local ok, nodes = pcall(C_Traits.GetTreeNodes, tree)
    for _, nid in ipairs((ok and type(nodes) == "table") and nodes or {}) do
      local okn, ni = pcall(C_Traits.GetNodeInfo, cfg, nid)
      if okn and type(ni) == "table" and (tonumber(ni.activeRank) or tonumber(ni.currentRank) or 0) > 0 then
        local eid = (type(ni.activeEntry) == "table" and ni.activeEntry.entryID) or (type(ni.entryIDs) == "table" and ni.entryIDs[1]) or nil
        local oke, ei = pcall(C_Traits.GetEntryInfo, cfg, eid)
        local okd, di = pcall(C_Traits.GetDefinitionInfo, oke and type(ei) == "table" and ei.definitionID or nil)
        local sid = okd and type(di) == "table" and (di.spellID or di.overriddenSpellID) or nil
        local k = sid and names[SpellName(sid) or ""]
        if k then has[k] = true end
      end
    end
  end
  local h, c = 0, 0
  for k = 1, #NL.RB_TALBITS do
    if checked[k] then c = c + 2 ^ (k - 1) end
    if has[k] then h = h + 2 ^ (k - 1) end
  end
  return format("%02x/%02x", h, c)
end
-- Hat <n> das Talent fuer den Eintrag b geskillt? true / false / nil (braucht kein Talent, nicht gemeldet, aeltere Version)
function NL.SuSkilled(n, b)
  local k
  for i, id in ipairs(NL.RB_TALBITS) do if id == b.id then k = i end end
  if not k then return nil end
  local t
  if n == ME then
    t = "#" .. (NL.MyRaidTalents() or "")
  else
    local mi = NexLootDB and type(NexLootDB.minfo) == "table" and NexLootDB.minfo[n]
    t = type(mi) == "table" and mi.t or nil
  end
  local hs, cs = tostring(t or ""):match("#(%x+)/(%x+)$")
  if not hs then return nil end
  local h, c, v = tonumber(hs, 16), tonumber(cs, 16), 2 ^ (k - 1)
  if math.floor(c / v) % 2 == 0 then return nil end
  return math.floor(h / v) % 2 == 1
end
-- Im Raid (Raidleiter / Assistent): Hinweis im Chat, wenn jemand aus dem Raid fuer etwas eingeteilt ist, das er laut seiner
-- Meldung nicht geskillt hat - einmal pro Spieler und Aufgabe (nach dem Umskillen wieder)
NL.skWarned = {}
function NL.CheckTaskTalents()
  if not (IsInRaid and IsInRaid() and NL.IsRaidLead()) or NL.skWait then return end
  NL.skWait = true
  C_Timer.After(2, function()
    NL.skWait = nil
    local e = NL.CurrentSetup and NL.CurrentSetup()
    if not (e and IsInRaid() and NL.IsRaidLead()) then return end
    local inRaid = NL.GroupNames()
    for _, p in ipairs(NL.SuBf(e)) do
      for _, a in ipairs(p.x.a or {}) do
        local key = e.id .. "|" .. a.n .. "|" .. p.b.id
        if inRaid[a.n] and NL.SuSkilled(a.n, p.b) == false then
          if not NL.skWarned[key] then
            NL.skWarned[key] = true
            say(T("Achtung: %s ist für „%s“ eingeteilt, hat es laut NexLoot aber nicht geskillt.", a.n, NL.RbName(p.b)))
          end
        else
          NL.skWarned[key] = nil
        end
      end
    end
  end)
end
-- 0.41: Eintraege fuer Kategorie k (ohne Kategorien / ohne k: alle): vorhanden = in dieser Kategorie (oc; fehlt das: im ganzen
-- Setup), Zuteilungen nur an Spieler aus dieser Kategorie
function NL.SuBfC(e, k)
  local bf = NL.SuBf(e)
  if not (e and k and e.cats and e.cats[k]) then return bf end
  local inC, out = NL.SuInCat(e, k), {}
  for _, p in ipairs(bf) do
    local x = p.x
    local y = { id = x.id, m = x.m, ok = x.ok }
    if x.oc then y.ok = x.oc[k] or nil end
    if x.a then
      local al = {}
      for _, a in ipairs(x.a) do if inC[a.n] then al[#al + 1] = a end end
      if #al > 0 then y.a = al end
    end
    out[#out + 1] = { b = p.b, x = y }
  end
  return out
end
function NL.SuHasTasks(e, k)
  for _, p in ipairs(NL.SuBfC(e, k)) do if p.x.a and #p.x.a > 0 then return true end end
  return false
end
-- "Aufgaben ansagen": alle Zuteilungen in den Raid-Chat (0.41: nur Kategorie k). 0.53.1: jede Zuteilung in einer eigenen
-- Zeile (vorher hintereinander), mit kurzem Abstand - ein neuer Klick bricht eine laufende Ansage ab
NL.annGen = 0
NL.ANN_GAP = 0.25
function NL.AnnounceTasks(e, k)
  if not e then return end
  if not IsInRaid() then say("Aufgaben ansagen geht nur im Raid.") return end
  local parts = {}
  for _, p in ipairs(NL.SuBfC(e, k)) do
    if p.x.a and #p.x.a > 0 then
      local ws = {}
      for _, a in ipairs(p.x.a) do ws[#ws + 1] = NL.RbWho(p.b, a) end
      parts[#parts + 1] = NL.Utf8Cut(NL.RbShort(p.b) .. ": " .. table.concat(ws, ", "), 230)
    end
  end
  if #parts == 0 then say("Im Setup ist niemand für etwas eingeteilt.") return end
  for _, p in ipairs(NL.SuBfC(e, k)) do -- (nur fuer dich: wer laut Meldung nicht geskillt hat)
    for _, a in ipairs(p.x.a or {}) do
      if NL.SuSkilled(a.n, p.b) == false then say(T("Achtung: %s ist für „%s“ eingeteilt, hat es laut NexLoot aber nicht geskillt.", a.n, NL.RbName(p.b))) end
    end
  end
  local lines = { "[NexLoot] " .. T("Aufgaben:") }
  for _, p in ipairs(parts) do lines[#lines + 1] = p end
  NL.annGen = NL.annGen + 1
  local gen = NL.annGen
  NL.ChatSend(lines[1], "RAID")
  for i = 2, #lines do
    C_Timer.After((i - 1) * NL.ANN_GAP, function()
      if gen == NL.annGen and IsInRaid() then NL.ChatSend(lines[i], "RAID") end
    end)
  end
  return lines
end

---------------------------------------------------------------
-- Verteilen ueber die Gilde
---------------------------------------------------------------
function NL.SuTrusted(name) return NL.CanWrite(name) end
-- in Teile von hoechstens NL.SU_PART Bytes, ohne ein UTF-8-Zeichen (Umlaute) zu zerschneiden
function NL.SuParts(payload)
  local parts, i = {}, 1
  while i <= #payload do
    local j = math.min(#payload, i + NL.SU_PART - 1)
    while j > i and j < #payload do
      local b = payload:byte(j + 1)
      if b < 128 or b >= 192 then break end
      j = j - 1
    end
    parts[#parts + 1] = payload:sub(i, j)
    i = j + 1
  end
  if #parts == 0 then parts[1] = "" end
  return parts
end
function NL.PushSetups()
  local s = NexLootDB and NexLootDB.setups
  if type(s) ~= "table" or not tonumber(s.at) or not (IsInGuild and IsInGuild()) or not NL.SuTrusted(ME) then return false end
  local parts = NL.SuParts(NL.EncodeSetups(s))
  for i, p in ipairs(parts) do Send(format("SUD\t%d\t%d/%d\t%s", s.at, i, #parts, p), true, "GUILD") end
  NL.suPushedT = GetTime()
  return true
end
-- beim Einloggen: eigenen Stand nennen (wer einen neueren hat, schickt ihn)
function NL.AskSetups()
  if not (NexLootDB and IsInGuild and IsInGuild()) then return end
  local s = type(NexLootDB.setups) == "table" and NexLootDB.setups or nil
  -- (0.39: "L" = ohne Must-haves; 0.41: "L2" = ohne Kategorien - wer einen vollstaendigeren Stand hat, schickt ihn)
  local lv = s and NL.SuLvl(s) or NL.SU_LVL
  Send(format("SUQ\t%d\t%s\t%s", s and tonumber(s.at) or 0, s and s.h or "", (lv <= 1) and "L" or (lv < NL.SU_LVL) and ("L" .. lv) or ""), true, "GUILD")
end
-- Frage beantworten. Reihenfolge unter den Offizieren / der Raidleitung, die gerade online sind (alphabetisch): der erste
-- antwortet nach einer Sekunde, jeder weitere 2 Sekunden spaeter - hat bis dahin ein anderer diesen oder einen neueren Stand
-- geschickt, nicht noch einmal. Mehrere Fragen kurz nacheinander: eine Antwort, hoechstens alle 20 Sekunden.
function NL.OnSetupQuery(who, at, h, lite)
  local s = NexLootDB.setups
  if type(s) ~= "table" or not tonumber(s.at) or not NL.SuTrusted(ME) then return end
  -- (0.39: "L" = er hat den Stand ohne Must-haves; 0.41: "L2" = ohne Kategorien - wir haben einen vollstaendigeren?)
  local their = (lite == "L") and 1 or tonumber(tostring(lite or ""):match("^L(%d)$")) or NL.SU_LVL
  local a, up = tonumber(at) or 0, NL.SuLvl(s) > their
  if s.at < a or (s.at == a and not up) or (h and h ~= "" and h == s.h and not up) or NL.suPlan then return end
  local asked, rank = GetTime(), 0
  for n in pairs(NL.guildOnline) do
    if n < ME and n ~= who and NL.SuTrusted(n) then rank = rank + 1 end
  end
  local wait = math.max(1 + math.min(rank, 8) * 2 + math.random() * 0.5, (NL.suPushedT or -1000) + 20 - asked)
  NL.suPlan = true
  C_Timer.After(wait, function()
    NL.suPlan = nil
    local cur = NexLootDB.setups
    if type(cur) ~= "table" or not tonumber(cur.at) then return end
    if (NL.suSeen or 0) >= cur.at and (NL.suSeenT or -1000) >= asked and (NL.suSeenLvl or 1) >= NL.SuLvl(cur) then return end
    NL.PushSetups()
  end)
end
function NL.OnSetupData(who, at, part, piece)
  at = tonumber(at)
  local i, n = tostring(part or ""):match("^(%d+)/(%d+)$")
  i, n = tonumber(i), tonumber(n)
  if not at or not i or not n or n < 1 or n > 120 or i < 1 or i > n then return end
  if not NL.SuTrusted(who) then return end
  if i == 1 and at >= (NL.suSeen or 0) then -- (jemand hat gerade geschickt; 0.39/0.41: wie vollstaendig?)
    NL.suSeen, NL.suSeenT = at, GetTime()
    NL.suSeenLvl = tonumber(tostring(piece or ""):match(";X~(%d)")) or 1
  end
  local cur = NexLootDB.setups
  if type(cur) == "table" and ((tonumber(cur.at) or 0) > at or ((tonumber(cur.at) or 0) == at and NL.SuLvl(cur) >= NL.SU_LVL)) then return end
  local b = NL.suIn[who]
  if not b or b.at ~= at or b.n ~= n then
    b = { at = at, n = n, parts = {}, got = 0 }
    NL.suIn[who] = b
  end
  if not b.parts[i] then -- (fehlende Teile kommen mit der naechsten Antwort desselben Absenders nach)
    b.parts[i] = piece or ""
    b.got = b.got + 1
  end
  if b.got < n then return end
  NL.suIn[who] = nil
  local s = NL.DecodeSetups(at, table.concat(b.parts))
  local old = s and NL.StoreSetups(s, who)
  if old then for _, l in ipairs(NL.SetupNotice(old)) do say(l) end end
  -- 0.60.0: der Stand kam ohne Rotation (aeltere Version beim Absender) - einmal nachfragen, ob ihn ein anderer Offizier
  -- vollstaendig hat (der antwortet dann, wie beim Einloggen)
  if old and NL.SuLvl(s) < NL.SU_LVL and NL.suReask ~= at then
    NL.suReask = at
    C_Timer.After(20 + math.random() * 10, NL.AskSetups)
  end
end

---------------------------------------------------------------
-- Einladen ("Alle einladen") und Gruppen einteilen (wie im Setup)
---------------------------------------------------------------
function NL.IsRaidLead() return (UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")) and true or false end
function NL.CanInvite() return NL.CanWrite(ME) or NL.Has(ME, "H") or (IsInRaid() and NL.IsRaidLead()) end
-- wer ist in meiner Gruppe (auch im Testmodus die echte Gruppe)
function NL.GroupNames()
  local set = { [ME] = true }
  for _, unit in ipairs(GroupUnits()) do
    local k = IsMe(unit) and ME or UnitKey(unit)
    if k then set[k] = true end
  end
  return set
end
-- Name fuers Einladen: wie in der Gildenliste ("Vorname-Nachname"); klappt das nicht, mit Leerzeichen
function NL.InviteName(n, space)
  if space then return n end
  local raw = NL.rawName and NL.rawName[n]
  if type(raw) == "string" and raw ~= "" then return raw end
  return (n:gsub(" ", "-", 1))
end
function NL.SendInvite(target)
  local f = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
  if f then pcall(f, target) end
end
function NL.StartInvites(e, k, bench) -- (0.41 k: nur diese Kategorie; 0.61.3 bench: dazu die Ersatzbank - Shift-Klick)
  if not e then say("Kein Raid-Setup.") return end
  if not NL.CanInvite() then say("Einladen dürfen Offiziere und die Raidleitung.") return end
  if IsInRaid() and not NL.IsRaidLead() then say("Einladen kann im Raid nur der Raidleiter oder ein Assistent.") return end
  if IsInGroup() and not IsInRaid() and not UnitIsGroupLeader("player") then say("Einladen kann nur der Gruppenleiter.") return end
  local have = NL.GroupNames()
  local todo, off, seen = {}, {}, {}
  local function take(n)
    if type(n) ~= "string" or n == "" or have[n] or seen[n] then return end
    seen[n] = true
    if NL.rankOf[n] ~= nil and not NL.guildOnline[n] then off[#off + 1] = n else todo[#todo + 1] = n end
  end
  local ga, gb = NL.SuRange(e, k)
  for i = ga, gb do
    for _, n in ipairs(e.g[i] or {}) do take(n) end
  end
  if bench then for _, n in ipairs(e.bench or {}) do take(n) end end -- 0.61.3: Shift-Klick - die Ersatzbank auch
  if #todo == 0 then
    if #off > 0 then say(T("Alle anderen aus dem Setup sind offline: %s", table.concat(off, ", ")))
    elseif bench then say("Alle aus dem Setup samt Ersatzbank sind schon in der Gruppe.")
    else say("Alle aus den Gruppen des Setups sind schon in der Gruppe.") end
    return
  end
  NL.inv = { queue = todo, sent = {}, tried = {}, space = {}, form = {}, done = {}, failed = {}, at = GetTime() }
  say((bench and T("Lade %d Spieler aus „%s“ samt Ersatzbank ein …", #todo, NL.SuTitle(e, k)) or T("Lade %d Spieler aus „%s“ ein …", #todo, NL.SuTitle(e, k))) ..
    ((#off > 0) and T(" (offline: %s)", table.concat(off, ", ")) or ""))
  NL.InvitePump()
end
-- Einladungen in Etappen: allein hoechstens 4 (eine Gruppe hat 5 Plaetze), dann zum Raid machen, dann den Rest
function NL.InvitePump()
  local v = NL.inv
  if not v then return end
  if GetTime() - v.at > 180 then NL.inv = nil return end
  local have = NL.GroupNames()
  local pending = 0
  for n, t in pairs(v.sent) do
    if have[n] or GetTime() - t > 65 then v.sent[n] = nil else pending = pending + 1 end
  end
  for i = #v.queue, 1, -1 do if have[v.queue[i]] then table.remove(v.queue, i) end end
  if #v.queue == 0 then
    if pending == 0 then
      NL.inv = nil
      if #v.failed > 0 then say(T("Nicht gefunden (Name prüfen): %s", table.concat(v.failed, ", "))) end
    end
    return
  end
  local size = IsInGroup() and GetNumGroupMembers() or 1
  if v.auto and IsInGroup() and not (UnitIsGroupLeader("player") or (IsInRaid() and NL.IsRaidLead())) then
    if #v.queue > 0 then say(T("Auto-Einladung: nicht eingeladen, du bist nicht mehr Gruppenleiter: %s", table.concat(v.queue, ", "))) end
    NL.inv = nil
    return
  end
  -- (0.38: bei der Auto-Einladung nur, wenn eingestellt und nicht im Dungeon - NL.AIRaidOK)
  if IsInGroup() and not IsInRaid() and size + pending + #v.queue > 5 and (not v.auto or NL.AIRaidOK()) then
    if UnitIsGroupLeader("player") then
      local f = (C_PartyInfo and C_PartyInfo.ConvertToRaid) or ConvertToRaid
      if f then pcall(f) end
    end
    return -- (weiter, sobald die Gruppe ein Raid ist: GROUP_ROSTER_UPDATE)
  end
  local room = (IsInRaid() and 40 or 5) - size - pending
  if v.auto and room <= 0 and pending == 0 then -- 0.38: Auto-Einladung, und die Gruppe ist voll
    say(T("Auto-Einladung: Gruppe voll - nicht eingeladen: %s", table.concat(v.queue, ", ")))
    NL.inv = nil
    return
  end
  while #v.queue > 0 and room > 0 do
    local n = table.remove(v.queue, 1)
    local sp = v.space[n]
    if sp == nil then sp = NL.invSpace == true end -- (welche Form der Server zuletzt wollte)
    local target = NL.InviteName(n, sp)
    if v.raw and v.raw[n] and not v.done[n] then target = v.raw[n] end -- (0.38: Auto-Einladung - zuerst wie geschrieben)
    v.sent[n], v.tried[target], v.form[n] = GetTime(), n, sp
    v.done[n] = v.done[n] or {}
    v.done[n][sp and "s" or "h"] = true
    NL.SendInvite(target)
    room = room - 1
  end
end
-- "Spieler ... nicht gefunden" (Text des Spiels): mit der anderen Namensform noch einmal
function NL.InvitePatterns()
  if NL.invPats then return NL.invPats end
  NL.invPats = {}
  for _, f in ipairs({ ERR_BAD_PLAYER_NAME_S, ERR_CHAT_PLAYER_NOT_FOUND_S }) do
    if type(f) == "string" and f:find("%s", 1, true) then
      NL.invPats[#NL.invPats + 1] = "^" .. f:gsub("[%^%$%(%)%.%[%]%*%+%-%?%%]", "%%%0"):gsub("%%%%s", "(.+)") .. "$"
    end
  end
  return NL.invPats
end
function NL.OnInviteSys(text)
  local v = NL.inv
  if not (v and type(text) == "string") then return end
  if NL.OnInviteGone(text) then return end -- (0.38: abgelehnt / schon in einer Gruppe)
  local bad
  for _, p in ipairs(NL.InvitePatterns()) do bad = bad or text:match(p) end
  local n = bad and v.tried[bad]
  if not n then return end
  v.sent[n], v.tried[bad] = nil, nil
  local sp = v.form[n] == true
  -- laut Gildenliste online, aber "nicht gefunden": der Server will die andere Form - ab jetzt zuerst die (bis /reload)
  if NL.guildOnline[n] then NL.invSpace = not sp end
  local d = v.done[n] or {}
  if not d[sp and "h" or "s"] and NL.InviteName(n, true) ~= NL.InviteName(n, false) then
    v.space[n] = not sp
    table.insert(v.queue, 1, n)
  else
    v.failed[#v.failed + 1] = n
  end
  C_Timer.After(0.2, NL.InvitePump) -- (war das die letzte Einladung: Ergebnis melden)
end

-- 0.38: Einladung "weg" (abgelehnt / schon in einer Gruppe): Platz gleich wieder frei (sonst erst nach 65 Sekunden)
function NL.InviteGonePatterns()
  if NL.invGone then return NL.invGone end
  NL.invGone = {}
  for _, f in ipairs({ ERR_DECLINE_GROUP_S, ERR_ALREADY_IN_GROUP_S }) do
    if type(f) == "string" and f:find("%s", 1, true) then
      NL.invGone[#NL.invGone + 1] = "^" .. f:gsub("[%^%$%(%)%.%[%]%*%+%-%?%%]", "%%%0"):gsub("%%%%s", "(.+)") .. "$"
    end
  end
  return NL.invGone
end
-- Name aus einem Hinweis des Spiels -> wen wir eingeladen haben (auch wenn dort nur der Vorname steht)
function NL.SentKey(v, who)
  who = who:match("|Hplayer:([^|:]+)") or who
  who = who:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("[%[%]]", "")
  local n = Canon(who)
  if not n then return nil end
  if v.sent[n] then return n end
  local hit
  for k in pairs(v.sent) do
    if k:match("^(%S+)") == n then
      if hit then return nil end
      hit = k
    end
  end
  return hit
end
function NL.OnInviteGone(text)
  local v = NL.inv
  if not v then return false end
  for _, p in ipairs(NL.InviteGonePatterns()) do
    local who = text:match(p)
    if who then
      local n = NL.SentKey(v, who)
      if n then
        v.sent[n] = nil
        C_Timer.After(0.2, NL.InvitePump)
      end
      return true
    end
  end
  return false
end

---------------------------------------------------------------
-- 0.38: Auto-Einladung - wer dir ein Stichwort fluestert (z. B. "inv"), bekommt eine Einladung.
--  Nur fuer dich (Optionen -> Auto-Einladung): NexLootDB.autoinv = { on, kw = "inv, +" (ohne: "inv"),
--  who = "all" (ohne: nur die Gilde), raid = false (volle Gruppe NICHT zum Schlachtzug machen), seen }
--  Eingeladen wird ueber dieselbe Pumpe wie "Alle einladen" (Namensformen, hoechstens 4 vor dem Schlachtzug).
---------------------------------------------------------------
NL.AI_KW = "inv"
NL.aiNoted = {}
function NL.AICfg()
  if not NexLootDB then return {} end
  if type(NexLootDB.autoinv) ~= "table" then NexLootDB.autoinv = {} end
  return NexLootDB.autoinv
end
function NL.AIOn() return NexLootDB ~= nil and type(NexLootDB.autoinv) == "table" and NexLootDB.autoinv.on == true end
-- Stichwoerter (mit Komma getrennt, klein geschrieben)
function NL.AIWords()
  local kw = NL.AICfg().kw
  if type(kw) ~= "string" or strtrim(kw) == "" then kw = NL.AI_KW end
  local out = {}
  for w in kw:gmatch("[^,]+") do
    w = strtrim(w):lower()
    if w ~= "" then out[#out + 1] = w end
  end
  if #out == 0 then out[1] = NL.AI_KW end
  return out
end
function NL.AIKwText() return table.concat(NL.AIWords(), ", ") end
-- Ist die Fluesternachricht genau ein Stichwort? (Gross/klein egal; Leerzeichen und ! ? . am Ende zaehlen nicht)
local function Bare(s) return (strtrim(s):lower():gsub("[%s!%?%.]+$", "")) end
function NL.AIMatch(text)
  if type(text) ~= "string" then return false end
  local s = Bare(text)
  if s == "" then return false end
  for _, w in ipairs(NL.AIWords()) do
    if s == w or s == Bare(w) then return true end
  end
  return false
end
function NL.AIStatus()
  if not NL.AIOn() then return T("Auto-Einladung aus.") end
  return T("Auto-Einladung an: Wer dir „%s“ flüstert, wird eingeladen - %s.", NL.AIKwText(),
    NL.AICfg().who == "all" and T("alle") or T("nur aus der Gilde"))
end
-- volle Gruppe zum Schlachtzug machen? (abschaltbar; nie in einem Dungeon - dort darf kein Schlachtzug sein)
function NL.AIRaidOK()
  if NL.AICfg().raid == false then return false end
  local inst, typ = IsInInstance()
  return not (inst and typ == "party")
end
-- Hinweis im Chat, hoechstens einmal pro Minute und Spieler
local function Note(n, text, ...)
  local last = NL.aiNoted[n]
  if last and GetTime() - last < 60 then return end
  NL.aiNoted[n] = GetTime()
  say(T(text, ...))
end
-- CHAT_MSG_WHISPER (Events.lua)
function NL.OnWhisper(text, sender, flags)
  if not NL.AIOn() then return end
  text, sender = Plain(text), Plain(sender)
  if type(sender) ~= "string" or flags == "GM" or not NL.AIMatch(text) then return end
  NL.AutoInvite(sender)
end
function NL.AutoInvite(raw, again)
  if again and not NL.AIOn() then return end -- (inzwischen ausgeschaltet)
  local n = Canon(raw)
  if not n or n == "" or n == ME or NL.GroupNames()[n] then return end -- (schon in der Gruppe: nichts zu tun)
  if NL.AICfg().who ~= "all" and NL.rankOf[n] == nil then
    if not again and IsInGuild and IsInGuild() and not next(NL.rankOf) then -- Gildenliste noch nicht geladen
      RequestGuildRoster()
      C_Timer.After(3, function() NL.AutoInvite(raw, true) end)
      return
    end
    Note(n, "Auto-Einladung: %s ist nicht in der Gilde - keine Einladung (Optionen: „Alle“).", n)
    return
  end
  if IsInRaid() and not NL.IsRaidLead() then
    Note(n, "Auto-Einladung: %s möchte in die Gruppe - einladen kann im Raid nur der Raidleiter oder ein Assistent.", n)
    return
  end
  if IsInGroup() and not IsInRaid() and not UnitIsGroupLeader("player") then
    Note(n, "Auto-Einladung: %s möchte in die Gruppe - einladen kann nur der Gruppenleiter.", n)
    return
  end
  local v = NL.inv
  if not v then
    v = { queue = {}, sent = {}, tried = {}, space = {}, form = {}, done = {}, failed = {}, at = GetTime(), auto = true }
    NL.inv = v
  end
  v.at = GetTime() -- (laeuft weiter, solange Anfragen kommen)
  if v.sent[n] and GetTime() - v.sent[n] <= 65 then return end -- (Einladung steht noch aus)
  v.sent[n] = nil
  for _, q in ipairs(v.queue) do if q == n then return end end
  -- zuerst genau der Name, mit dem er geschrieben hat ("Vorname Nachname" oder "Vorname-Nachname", ohne Realm);
  -- kennt der Server den nicht, versucht es die Pumpe mit der anderen Form (wie bei "Alle einladen")
  local two = raw:match("^[^%s%-]+[%s%-][^%s%-]+$") and raw or nil
  v.raw = v.raw or {}
  v.raw[n], v.done[n] = two, nil
  v.space[n] = two and (raw:find(" ", 1, true) ~= nil) or nil
  v.queue[#v.queue + 1] = n
  NL.InvitePump()
  NL.AITick()
end
-- solange eine Auto-Einladung wartet oder aussteht: alle 5 Sekunden weiter (abgelaufene Einladungen, freie Plaetze)
function NL.AITick()
  local v = NL.inv
  if not (v and v.auto) or v.tick then return end
  v.tick = true
  C_Timer.After(5, function()
    v.tick = nil
    if NL.inv ~= v then return end
    NL.InvitePump()
    if NL.inv == v and (#v.queue > 0 or next(v.sent)) then NL.AITick() end
  end)
end
-- /nex autoinv [an | aus | Stichwort]
function NL.AutoInvCmd(rest)
  if not NexLootDB then return end
  rest = strtrim(rest or "")
  local r, cfg = rest:lower(), NL.AICfg()
  if r == "" then cfg.on = (not cfg.on) or nil
  elseif r == "an" or r == "on" then cfg.on = true
  elseif r == "aus" or r == "off" then cfg.on = nil
  else cfg.kw, cfg.on = rest, true end
  say(NL.AIStatus())
  if NL.RefreshAI then NL.RefreshAI() elseif NL.RefreshOptions then NL.RefreshOptions() end
end
NL.SLASH = NL.SLASH or {}
NL.SLASH["autoinv"], NL.SLASH["autoinvite"], NL.SLASH["autoeinladung"] = NL.AutoInvCmd, NL.AutoInvCmd, NL.AutoInvCmd

-- Raid: wer ist in welcher Gruppe?
function NL.RaidState()
  local idx, cur, cnt, names = {}, {}, {}, {}
  for g = 1, 8 do cnt[g] = 0 end
  for i = 1, GetNumGroupMembers() do
    local name, _, sub = GetRaidRosterInfo(i)
    local k = Canon(name)
    sub = tonumber(Plain(sub))
    if k and sub and cnt[sub] then
      idx[k], cur[k] = i, sub
      cnt[sub] = cnt[sub] + 1
      names[#names + 1] = k
    end
  end
  table.sort(names)
  return idx, cur, cnt, names
end
-- ein Schritt: wer nicht in seiner Gruppe ist, kommt hinein - ist sie voll, macht dort einer Platz, der nicht
-- hineingehoert (in seine eigene Gruppe, in eine freie Gruppe ausserhalb des Setups oder per Tausch). false = fertig
function NL.SortStep(v)
  local idx, cur, cnt, names = NL.RaidState()
  for _, k in ipairs(names) do
    local g = v.want[k]
    if g and cur[k] ~= g and cnt[g] < 5 then SetRaidSubgroup(idx[k], g) return true end
  end
  for _, k in ipairs(names) do
    local g = v.want[k]
    if g and cur[k] ~= g then
      for _, b in ipairs(names) do
        if cur[b] == g and v.want[b] ~= g then
          local wb = v.want[b]
          if wb and cnt[wb] < 5 then SetRaidSubgroup(idx[b], wb) return true end
          if not wb then
            for f = 8, 1, -1 do
              if not v.planned[f] and cnt[f] < 5 then SetRaidSubgroup(idx[b], f) return true end
            end
          end
          SwapRaidSubgroup(idx[k], idx[b])
          return true
        end
      end
    end
  end
  return false
end
function NL.StartSort(e, k) -- (0.41 k: nur diese Kategorie - die Gruppen behalten ihre Nummern)
  if not e then say("Kein Raid-Setup.") return end
  if not IsInRaid() then say("Gruppen einteilen geht nur im Raid.") return end
  if not NL.IsRaidLead() then say("Gruppen einteilen kann nur der Raidleiter oder ein Assistent.") return end
  local want, planned = {}, {}
  local ga, gb = NL.SuRange(e, k)
  for i = ga, gb do
    planned[i] = true
    for _, n in ipairs(e.g[i] or {}) do want[n] = i end
  end
  NL.sorting = { want = want, planned = planned, steps = 0, tick = 0, title = NL.SuTitle(e, k) }
  NL.SortNext()
end
function NL.SortNext()
  local v = NL.sorting
  if not v then return end
  v.tick, v.wait = v.tick + 1, nil
  if not IsInRaid() or not NL.IsRaidLead() then NL.sorting = nil return end
  v.steps = v.steps + 1
  if v.steps <= 60 and NL.SortStep(v) then
    local t = v.tick
    C_Timer.After(1.5, function() if NL.sorting == v and v.tick == t then NL.SortNext() end end) -- (falls kein GROUP_ROSTER_UPDATE kommt)
    return
  end
  NL.sorting = nil
  local _, cur = NL.RaidState()
  local miss, wrong = {}, 0
  for n, g in pairs(v.want) do
    if not cur[n] then miss[#miss + 1] = n elseif cur[n] ~= g then wrong = wrong + 1 end
  end
  table.sort(miss)
  if wrong > 0 then say(T("Gruppen eingeteilt - %d Spieler ließen sich nicht verschieben.", wrong))
  else say(T("Gruppen eingeteilt wie im Setup „%s“.", v.title)) end
  if #miss > 0 then say(T("Noch nicht im Raid: %s", table.concat(miss, ", "))) end
  if NL.RefreshSetup then NL.RefreshSetup() end
end
-- Gruppe hat sich geaendert (Events.lua): Einladungen weiter, naechster Schritt beim Einteilen, Seite auffrischen
function NL.OnSetupRoster()
  if NL.inv and not NL.invWait then
    NL.invWait = true
    C_Timer.After(0.5, function() NL.invWait = nil; NL.InvitePump() end)
  end
  local v = NL.sorting
  if v and not v.wait then
    v.wait = true
    C_Timer.After(0.3, function() if NL.sorting == v then NL.SortNext() end end)
  end
  if NL.CheckTaskTalents then NL.CheckTaskTalents() end -- 0.39: eingeteilt, aber nicht geskillt?
  if NL.RefreshSetup then NL.RefreshSetup() end
end
-- /nex setup [sync | einladen | einteilen | ansagen]
function NL.SetupCmd(rest)
  local r = tostring(rest or ""):lower()
  if r == "sync" then
    if not NL.CanWrite(ME) then say("Raid-Setups verteilen dürfen nur Offiziere und die Raidleitung.") return end
    if #NL.UpcomingSetups() == 0 then
      say("Kein Raid-Setup zum Verteilen. Die Setups kommen über die Companion-App ins Spiel (nach /reload).")
    elseif NL.PushSetups() then
      say("Raid-Setups werden an die Gilde geschickt.")
    end
  elseif r == "einladen" or r == "invite" or r:match("^einladen%s+bank$") or r:match("^invite%s+bench$") then -- (0.41: mit Kategorien
    local e = NL.CurrentSetup()                                                   -- die auf der Seite gewaehlte, sonst deine)
    NL.StartInvites(e, NL.CurrentCat(e), r:find("%s") ~= nil) -- 0.61.3: „bank“ - die Ersatzbank auch
  elseif r == "einteilen" or r == "sort" then
    local e = NL.CurrentSetup()
    NL.StartSort(e, NL.CurrentCat(e))
  elseif r == "ansagen" or r == "announce" then
    local e = NL.CurrentSetup()
    NL.AnnounceTasks(e, NL.CurrentCat(e))
  else
    NL.ToggleMain(NL.setupWin)
  end
end
NL.SLASH = NL.SLASH or {}
NL.SLASH.setup, NL.SLASH.aufstellung, NL.SLASH.lineup = NL.SetupCmd, NL.SetupCmd, NL.SetupCmd

---------------------------------------------------------------
-- Seite "Raid-Setup" im Hauptfenster
---------------------------------------------------------------
do
  local C = NL.C
  local w = NL.Page("NexLootSetupFrame", "setup")
  NL.setupWin = w
  local u = {}
  NL.setupUI = u
  local GW, GH, GAP, ROW, TOP = 174, 112, 8, 16, -108
  local function FS(font, x, y, width, color)
    local fs = w:CreateFontString(nil, "OVERLAY", font)
    fs:SetPoint("TOPLEFT", x, y)
    if width then
      fs:SetWidth(width)
      fs:SetJustifyH("LEFT")
      fs:SetWordWrap(false)
    end
    if color then NL.SetTC(fs, color) end
    return fs
  end
  u.head = FS("GameFontNormalLarge", 14, -14, 540)
  NL.HeadColor(u.head)
  u.sub = FS("GameFontHighlightSmall", 14, -38, 500, C.dim)
  u.mine = FS("GameFontHighlight", 14, -56, 720)
  u.counts = FS("GameFontHighlightSmall", 14, -78, 720)
  u.classes = FS("GameFontHighlightSmall", 14, -92, 720, C.dim)
  u.nextB = FlatButton(w, ">", 26, 22)
  u.nextB:SetPoint("TOPRIGHT", -12, -12)
  u.pos = w:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  u.pos:SetPoint("RIGHT", u.nextB, "LEFT", -8, 0)
  NL.SetTC(u.pos, C.dim)
  u.prevB = FlatButton(w, "<", 26, 22)
  u.prevB:SetPoint("RIGHT", u.pos, "LEFT", -8, 0)
  -- 0.56: Einteilungen (Fenster wie eine MRT-Notiz, an alle) und Consumables (Offiziere / Raidleitung)
  u.noteB = FlatButton(w, "Einteilungen", 100, 20)
  u.noteB:SetPoint("TOPRIGHT", -12, -38)
  u.noteB:SetScript("OnClick", function() NL.ShowNote() end)
  u.noteB:Tip("ANCHOR_TOP", function() return "Einteilungen", "Fenster mit allen Zuteilungen (Segen, Flüche, Seelenstein ...) und einer Notiz - der Raidleiter kann es allen im Raid zeigen." end)
  u.consB = FlatButton(w, "Consumables", 100, 20)
  u.consB:SetPoint("RIGHT", u.noteB, "LEFT", -6, 0)
  u.consB:SetScript("OnClick", function() NL.ShowCons() end)
  u.consB:Tip("ANCHOR_TOP", function() return "Consumables", "Wer hat Fläschchen, Elixiere, Essen, Waffe drin - und wer hatte beim Pull nicht alles drin (Bosskämpfe). Für Offiziere und die Raidleitung." end)
  u.boxes = {}
  for i = 1, 8 do
    local b = Panel(w, C.box, 1)
    b:SetSize(GW, GH)
    b:SetPoint("TOPLEFT", 14 + ((i - 1) % 4) * (GW + GAP), TOP - math.floor((i - 1) / 4) * (GH + GAP))
    b.head = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    b.head:SetPoint("TOPLEFT", 8, -7)
    NL.SetTC(b.head, C.faint)
    b.cnt = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.cnt:SetPoint("TOPRIGHT", -8, -7)
    NL.SetTC(b.cnt, C.faint)
    b.rows = {}
    for r = 1, 5 do
      local row = CreateFrame("Frame", nil, b, "BackdropTemplate")
      row:SetSize(GW - 10, ROW)
      row:SetPoint("TOPLEFT", 5, -24 - (r - 1) * (ROW + 1))
      row:SetBackdrop(FLAT)
      row.mark = row:CreateTexture(nil, "OVERLAY") -- schon in deiner Gruppe
      row.mark:SetPoint("TOPLEFT")
      row.mark:SetPoint("BOTTOMLEFT")
      row.mark:SetWidth(2)
      row.mark:SetColorTexture(C.green[1], C.green[2], C.green[3], 0.9)
      row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      row.name:SetPoint("LEFT", 6, 0)
      row.name:SetWidth(GW - 34)
      row.name:SetJustifyH("LEFT")
      row.name:SetWordWrap(false)
      row.role = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      row.role:SetPoint("RIGHT", -6, 0)
      -- 0.54: ziehen und ablegen (row.p: der Spieler auf diesem Platz)
      row:EnableMouse(true)
      row:RegisterForDrag("LeftButton")
      row:SetScript("OnDragStart", function(self) if self.p then NL.SuDragStart(self.p) end end)
      row:SetScript("OnDragStop", function() NL.SuDragStop() end)
      row:SetScript("OnEnter", function(self)
        if not (self.p and NL.SuCanEdit()) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.p)
        GameTooltip:AddLine(T("Ziehen: tauschen oder verschieben"), C.dim[1], C.dim[2], C.dim[3], true)
        GameTooltip:Show()
      end)
      row:SetScript("OnLeave", function() GameTooltip:Hide() end)
      b.rows[r] = row
    end
    u.boxes[i] = b
  end
  u.benchHead = w:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  NL.SetTC(u.benchHead, C.faint)
  u.bench = w:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  u.bench:SetPoint("TOPLEFT", u.benchHead, "BOTTOMLEFT", 0, -4)
  u.bench:SetWidth(720)
  u.bench:SetJustifyH("LEFT")
  u.outHead = w:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  u.outHead:SetPoint("TOPLEFT", u.bench, "BOTTOMLEFT", 0, -10)
  NL.SetTC(u.outHead, C.faint)
  u.out = w:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  u.out:SetPoint("TOPLEFT", u.outHead, "BOTTOMLEFT", 0, -4)
  -- 0.54: Ziehen und Ablegen - die Ersatzbank als einzelne Namen (fuer alle, die umstellen duerfen), Bereich zum Ablegen,
  -- Name am Mauszeiger, Rahmen um das Ziel
  u.benchBox = CreateFrame("Frame", nil, w)
  u.benchBox:Hide()
  u.chips = {}
  u.ghost = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
  u.ghost:SetFrameStrata("TOOLTIP")
  u.ghost:SetSize(120, 18)
  u.ghost:SetBackdrop(FLAT)
  NL.SetBG(u.ghost, C.btn)
  u.ghost:SetBackdropBorderColor(1, 0.82, 0, 0.9)
  u.ghost.text = u.ghost:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  u.ghost.text:SetPoint("LEFT", 6, 0)
  u.ghost:Hide()
  u.hl = CreateFrame("Frame", nil, w, "BackdropTemplate")
  u.hl:SetBackdrop({ edgeFile = WHITE, edgeSize = 2 })
  u.hl:SetBackdropBorderColor(1, 0.82, 0, 0.95)
  u.hl:SetFrameLevel(w:GetFrameLevel() + 30)
  u.hl:Hide()
  u.out:SetWidth(720)
  u.out:SetJustifyH("LEFT")
  u.inviteB = FlatButton(w, "Alle einladen", 120, 22)
  u.inviteB:SetPoint("BOTTOMLEFT", 14, 12)
  u.sortB = FlatButton(w, "Gruppen einteilen", 130, 22)
  u.sortB:SetPoint("LEFT", u.inviteB, "RIGHT", 6, 0)
  u.info = w:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  u.info:SetPoint("BOTTOMRIGHT", -14, 18)
  u.info:SetJustifyH("RIGHT")
  NL.SetTC(u.info, C.faint)
  u.empty = w:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  u.empty:SetPoint("CENTER", 0, 30)
  u.empty:SetWidth(520)
  NL.SetTC(u.empty, C.dim)
  -- 0.39: "Buffs & Debuffs" (Uebersicht statt der Gruppen), "Aufgaben ansagen". 0.41.2: statt der Must-have-Leiste eine Zeile
  -- „Im Raid“ wie der Kopf der Uebersicht in der Webapp (Must-haves x/y, was fehlt, Buffs, Debuffs); die Must-haves stehen mit
  -- Stern (Zielmarkierung) in der Uebersicht, fehlt eins: rot
  local STAR = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:0|t"
  u.bfHead = FS("GameFontNormalSmall", 14, TOP - 6, 734 - 118 - 16)
  NL.SetTC(u.bfHead, C.faint)
  u.ovB = FlatButton(w, "Buffs & Debuffs", 118, 22)
  u.ovB:SetPoint("TOPRIGHT", -12, TOP)
  u.ovP = CreateFrame("Frame", nil, w)
  u.ovP:SetPoint("TOPLEFT", 14, TOP - 30)
  u.ovP:SetSize(734, 300)
  u.ovH = {}
  for k = 1, 2 do
    local fs = u.ovP:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("TOPLEFT", (k - 1) * 372, 0)
    NL.SetTC(fs, C.faint)
    u.ovH[k] = fs
  end
  u.ovLeg = u.ovP:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  u.ovLeg:SetPoint("TOPLEFT", 0, -268)
  u.ovLeg:SetWidth(720)
  u.ovLeg:SetJustifyH("LEFT")
  NL.SetTC(u.ovLeg, C.faint)
  NL.SetT(u.ovLeg, "%s = Must-have", STAR) -- (0.61.2: kurz)
  u.ovR = {}
  -- 0.59: Rotation je Boss - Liste statt der Gruppen (Knopf neben "Buffs & Debuffs")
  u.rotB = FlatButton(w, "Rotation", 130, 22)
  u.rotB:Hide()
  u.rotP = CreateFrame("Frame", nil, w)
  u.rotP:SetSize(720, 320)
  u.rotP:Hide()
  u.rotH = u.rotP:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  u.rotH:SetPoint("TOPLEFT", 0, 0)
  NL.SetTC(u.rotH, C.faint)
  u.rotLeg = u.rotP:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  u.rotLeg:SetWidth(720)
  u.rotLeg:SetJustifyH("LEFT")
  NL.SetTC(u.rotLeg, C.faint)
  NL.SetT(u.rotLeg, "") -- (0.61.2: ohne Erklärung)
  u.rotWh = FlatButton(u.rotP, "Wechsel anflüstern", 130, 16) -- 0.60.0: nach dem Kill (Raidleiter)
  u.rotWh:SetPoint("TOPRIGHT", 0, 3)
  u.rotWh:SetScript("OnClick", function()
    if NL.RotWhisperOn() then NexLootDB.rotWhisper = false else NexLootDB.rotWhisper = nil end
    u.rotWh:SetActive(NL.RotWhisperOn())
  end)
  u.rotWh:Tip("ANCHOR_TOP", function()
    return "Wechsel anflüstern", "Nach jedem Boss-Kill flüstert NexLoot - nur beim Raidleiter - alle an, die laut Rotation beim nächsten Boss wechseln: „Du bist raus“ bzw. „Du kommst rein“. Klick: an/aus."
  end)
  u.rotR = {}
  u.annB = FlatButton(w, "Aufgaben ansagen", 130, 22)
  u.annB:SetPoint("LEFT", u.sortB, "RIGHT", 6, 0)
  u.resetB = FlatButton(w, "Zurücksetzen", 104, 22) -- 0.54: deine Aenderungen an den Gruppen verwerfen
  u.resetB:Hide()
  -- 0.41: Kategorien (getrennte Runs): ein Reiter je Kategorie ueber den Gruppen; gewaehlt ist zuerst die eigene
  u.cat, u.tabs = {}, {}
  local function Tab(j)
    local t = u.tabs[j]
    if t then return t end
    t = FlatButton(w, "", 80, 20)
    t:SetScript("OnClick", function(self)
      local e = NL.CurrentSetup()
      if e then u.cat[e.id] = self.k end
      NL.RefreshSetup()
    end)
    t:Tip("ANCHOR_TOP", function(self)
      local e = NL.CurrentSetup()
      local cn = e and NL.SuCatName(e, self.k)
      if not cn then return nil end
      return cn, "Eigener Run (eigener Raid im Spiel): „Alle einladen“, „Gruppen einteilen“ und „Aufgaben ansagen“ gelten nur für diese Kategorie."
    end)
    u.tabs[j] = t
    return t
  end
  -- Tooltip zu einem Eintrag: Name, Must-have, vorhanden / fehlt, wer zugeteilt ist
  local function BfTip(owner)
    local p = owner.p
    if not p then return end
    local b, x = p.b, p.x or {}
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(NL.RbName(b))
    if x.m then GameTooltip:AddLine(T("Must-have der Gilde"), C.dim[1], C.dim[2], C.dim[3]) end
    if x.ok then GameTooltip:AddLine(T("Im Raid: vorhanden"), C.green[1], C.green[2], C.green[3])
    else GameTooltip:AddLine(T("Im Raid: fehlt - niemand in den Gruppen kann das."), C.red[1], C.red[2], C.red[3], true) end
    for _, a in ipairs(x.a or {}) do
      local txt = T("Zugeteilt: %s", NL.RbWho(b, a)) .. ((a.n == ME) and ("  " .. T("(du)")) or "")
      if NL.SuSkilled(a.n, b) == false then GameTooltip:AddLine(txt .. " - " .. T("nicht geskillt!"), C.red[1], C.red[2], C.red[3], true)
      else GameTooltip:AddLine(txt, 1, 0.82, 0, true) end
    end
    GameTooltip:Show()
  end
  local function PaintIcon(tex, b, ok)
    tex:SetTexture("Interface\\Icons\\" .. b.i)
    tex:SetDesaturated(not ok)
    tex:SetAlpha(ok and 1 or 0.45)
  end
  -- Breite eines Textes ohne die Breite der Schrift-Zeile (0.41.2: Stern hinter dem Namen, Spalte „wer“)
  local function TextW(fs, dflt)
    local w = fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth()
    return tonumber(w) or dflt
  end
  local function OvRow(i)
    local r = u.ovR[i]
    if r then return r end
    r = CreateFrame("Frame", nil, u.ovP)
    r:SetSize(178, 15)
    r.tex = r:CreateTexture(nil, "ARTWORK")
    r.tex:SetSize(13, 13)
    r.tex:SetPoint("LEFT", 0, 0)
    r.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.who = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.who:SetPoint("RIGHT", -4, 0)
    r.who:SetJustifyH("RIGHT")
    r.who:SetWordWrap(false)
    r.who:SetTextColor(1, 0.82, 0)
    r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.name:SetPoint("LEFT", r.tex, "RIGHT", 5, 0)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r.star = r:CreateTexture(nil, "OVERLAY") -- 0.41.2: Must-have (hinter dem Namen)
    r.star:SetSize(10, 10)
    r.star:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_1")
    r.star:Hide()
    r:EnableMouse(true)
    r:SetScript("OnEnter", BfTip)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    u.ovR[i] = r
    return r
  end
  -- Uebersicht: Buffs links, Debuffs rechts, je zwei Spalten (Abschnitte bleiben zusammen)
  local function FillOverview(bf)
    local byId, i = {}, 0
    for _, p in ipairs(bf) do byId[p.b.id] = p.x end
    for s, k in ipairs({ "b", "d" }) do
      local list, okn = {}, 0
      for _, b in ipairs(NL.RB) do if b.k == k then list[#list + 1] = b end end
      local colI, y, cat, n = 0, -16, nil, 0
      for _, b in ipairs(list) do
        if cat ~= nil and b.c ~= cat then
          if colI == 0 and n >= #list / 2 then colI, y = 1, -16 else y = y - 5 end
        end
        cat, n, i = b.c, n + 1, i + 1
        local x = byId[b.id]
        local ok = (x and x.ok) and true or false
        local must = (x and x.m) and true or false -- 0.41.2: Must-have - Stern hinter dem Namen, fehlt es: rot
        if ok then okn = okn + 1 end
        local r = OvRow(i)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", (s - 1) * 372 + colI * 186, y)
        r.p = { b = b, x = x }
        PaintIcon(r.tex, b, ok)
        local who, mine = {}, false
        for _, a in ipairs(x and x.a or {}) do
          who[#who + 1] = NL.SuFirst(a.n) .. ((a.t and b.tgt) and (" > " .. NL.SuFirst(a.t)) or "") .. ((NL.SuSkilled(a.n, b) == false) and "|cffff5555!|r" or "")
          if a.n == ME then mine = true end
        end
        r.who:SetText(table.concat(who, ", "))
        -- (0.41.2: Spalte „wer“ nur so breit wie ihr Text, hoechstens 66 - mehr Platz fuer den Namen und seinen Stern)
        local ww = (#who > 0) and math.min(66, math.ceil(TextW(r.who, 66)) + 1) or 0
        r.who:SetWidth(math.max(1, ww))
        local nw = 178 - 18 - ((#who > 0) and (ww + 6) or 4) - (must and 13 or 0)
        r.name:SetWidth(nw)
        r.name:SetText(NL.RbName(b))
        if must and not ok then r.name:SetTextColor(1, 0.33, 0.33) -- (rot wie das „!“ bei nicht geskillt; NL.SetTC faerbt nur Grautoene)
        elseif mine then r.name:SetTextColor(1, 0.82, 0)
        else NL.SetTC(r.name, ok and C.text or C.faint) end
        r.star:SetShown(must)
        if must then -- (direkt hinter dem Text; zu lang: hinter dem gekuerzten)
          r.star:ClearAllPoints()
          r.star:SetPoint("LEFT", r.name, "LEFT", math.min(nw, math.ceil(TextW(r.name, nw))) + 3, 0)
        end
        r:Show()
        y = y - 15
      end
      u.ovH[s]:SetText(format("%s  |cffffffff%d/%d|r", T((k == "b") and "BUFFS" or "DEBUFFS"), okn, #list))
    end
    for j = i + 1, #u.ovR do u.ovR[j]:Hide() end
  end
  -- Zeile „Im Raid“ und Umschalter; Rueckgabe: wo die Gruppen anfangen, ob die Uebersicht zu sehen ist (0.41: je Kategorie k, ab
  -- Hoehe base). 0.41.2: ohne Must-have-Leiste - wie der Kopf von „Im Raid“ in der Webapp: Must-haves x/y (fehlt eins: rot, mit
  -- den ersten Namen), Buffs, Debuffs; die Must-haves selbst stehen mit Stern in der Uebersicht
  local function RefreshBuffs(e, k, base)
    local bf = NL.SuBfC(e, k)
    local has = #bf > 0
    if not has then u.ov = false end
    local rot = e.rot -- 0.59: Rotation je Boss (Knopf links neben "Buffs & Debuffs"; ohne Must-haves allein in der Zeile)
    if not rot then u.rot = false end
    if u.rot then u.ov = false end
    local ov = u.ov == true
    u.bfHead:ClearAllPoints()
    u.bfHead:SetPoint("TOPLEFT", 14, base - 6)
    u.ovB:ClearAllPoints()
    u.ovB:SetPoint("TOPRIGHT", -12, base)
    u.ovP:ClearAllPoints()
    u.ovP:SetPoint("TOPLEFT", 14, base - 30)
    u.bfHead:SetShown(has)
    u.ovB:SetShown(has)
    u.ovB:SetLabel(ov and "Gruppen" or "Buffs & Debuffs")
    u.rotB:ClearAllPoints()
    if has then u.rotB:SetPoint("RIGHT", u.ovB, "LEFT", -6, 0) else u.rotB:SetPoint("TOPRIGHT", -12, base) end
    u.rotB:SetShown(rot ~= nil)
    local rw = 0
    if rot then
      if u.rot then u.rotB:SetLabel("Gruppen")
      elseif #rot.b == 1 then u.rotB:SetLabel("Rotation (1 Boss)")
      else u.rotB:SetLabel("Rotation (%d Bosse)", #rot.b) end
      rw = math.max(96, math.floor((tonumber(u.rotB.label:GetStringWidth()) or 80) + 24))
      u.rotB:SetWidth(rw)
    end
    u.bfHead:SetWidth(734 - 118 - 16 - (rot and (rw + 6) or 0))
    local byId, n, all, mh, mt, miss = {}, { b = 0, d = 0 }, { b = 0, d = 0 }, 0, 0, {}
    for _, p in ipairs(bf) do byId[p.b.id] = p.x end
    for _, b in ipairs(NL.RB) do
      local x = byId[b.id]
      local ok = (x and x.ok) and true or false
      all[b.k] = all[b.k] + 1
      if ok then n[b.k] = n[b.k] + 1 end
      if x and x.m then
        mt = mt + 1
        if ok then mh = mh + 1 else miss[#miss + 1] = NL.RbShort(b) end
      end
    end
    local parts = { T("IM RAID") }
    if mt > 0 then
      local more = ""
      if #miss > 0 then
        local l = {}
        for j = 1, math.min(3, #miss) do l[j] = miss[j] end
        more = "  " .. T("fehlt: %s", table.concat(l, ", ") .. ((#miss > 3) and (" +" .. (#miss - 3)) or ""))
      end
      parts[#parts + 1] = format("%s |cff%s%d/%d%s|r", T("Must-haves"), (#miss == 0) and "55ff55" or "ff5555", mh, mt, more)
    end
    parts[#parts + 1] = format("%s |cffffffff%d/%d|r", T("Buffs"), n.b, all.b)
    parts[#parts + 1] = format("%s |cffffffff%d/%d|r", T("Debuffs"), n.d, all.d)
    u.bfHead:SetText(table.concat(parts, "  ·  "))
    u.ovP:SetShown(ov)
    if ov then FillOverview(bf) end
    return (has or rot) and (base - 30) or base, ov
  end
  local detail = { u.head, u.sub, u.mine, u.counts, u.classes, u.benchHead, u.bench, u.outHead, u.out, u.info }

  -- Name in Klassenfarbe; wer laut Gildenliste offline ist, grau
  local function Who(n, cls)
    if NL.rankOf[n] ~= nil and not NL.guildOnline[n] then return "|cff8a8a8a" .. n .. "|r" end
    local c = cls and RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls]
    if c then return format("|cff%02x%02x%02x%s|r", c.r * 255, c.g * 255, c.b * 255, n) end
    return ColorName(n)
  end
  -- Klasse und Rolle: aus dem Setup (Webapp), sonst was NexLoot kennt; reine Schadensklassen ohne Angabe = Schaden
  local function Person(people, n)
    local c, r = tostring(people[n] or ""):match("^(%u*):([THD]?)$")
    if not c or c == "" then c = NL.classOf[n] or (NexLootDB.classes and NexLootDB.classes[n]) end
    if not r or r == "" then
      local mi = type(NexLootDB.minfo) == "table" and NexLootDB.minfo[n]
      r = (type(mi) == "table" and mi.ro) or (n == ME and NL.MyRole()) or nil
      if r ~= "T" and r ~= "H" and r ~= "D" then r = nil end
    end
    local guess = false
    if not r and c and NL.PURE_DPS[c] then r, guess = "D", true end
    return c, r, guess
  end
  -- Namensliste (Ersatzbank, nicht dabei); zu lang: "… und 5 weitere"
  local function Names(list, people, budget)
    local t, used = {}, 0
    for k, n in ipairs(list) do
      if k > 1 and used + #n > budget then
        t[#t + 1] = T("… und %d weitere", #list - k + 1)
        break
      end
      used = used + #n + 2
      t[#t + 1] = (n == ME) and ("|cffffd100> " .. n .. "|r") or Who(n, (Person(people, n)))
    end
    return (#t > 0) and table.concat(t, ", ") or T("niemand")
  end
  -- 0.54: wohin wird gerade gezogen? -> Ziel ({ kind, i, r }), Rahmen dafuer
  local function DropTarget()
    for _, b in ipairs(u.boxes) do
      if b:IsShown() and b.gi and b:IsMouseOver() then
        for r, row in ipairs(b.rows) do
          if row.p and row:IsMouseOver() then return { kind = "g", i = b.gi, r = r }, row end
        end
        return { kind = "g", i = b.gi }, b
      end
    end
    for _, c in ipairs(u.chips) do
      if c:IsShown() and c.p and c:IsMouseOver() then return { kind = "bench", r = c.r }, c end
    end
    if u.benchBox:IsShown() and u.benchBox:IsMouseOver() then return { kind = "bench" }, u.benchBox end
  end
  u.ghost:SetScript("OnUpdate", function(self)
    local x, y = GetCursorPosition()
    local sc = UIParent:GetEffectiveScale()
    self:ClearAllPoints()
    self:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x / sc + 14, y / sc - 8)
    local _, f = DropTarget()
    if f then
      u.hl:ClearAllPoints()
      u.hl:SetPoint("TOPLEFT", f, "TOPLEFT", -2, 2)
      u.hl:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 2, -2)
      u.hl:Show()
    else
      u.hl:Hide()
    end
  end)
  function NL.SuDragStart(n)
    if not NL.SuCanEdit() then return end
    u.drag = n
    GameTooltip:Hide()
    u.ghost.text:SetText(n)
    u.ghost:SetWidth(math.max(60, math.floor((u.ghost.text:GetStringWidth() or 60) + 14)))
    u.ghost:Show()
  end
  function NL.SuDragStop()
    local n = u.drag
    u.drag = nil
    u.ghost:Hide()
    u.hl:Hide()
    if not n then return end
    local to = DropTarget()
    local e = NL.CurrentSetup()
    if not (e and to) then return end
    local _, why = NL.SuDrop(e, n, to)
    if why == "full" then say("Die Gruppe ist voll (5 Spieler) - zum Tauschen auf einen Spieler ziehen.") end
    NL.RefreshSetup()
  end
  -- Ersatzbank als einzelne Namen zum Ziehen (hoechstens 2 bzw. 3 Zeilen, dann "… und 5 weitere")
  local function Chip(i)
    local c = u.chips[i]
    if c then return c end
    c = CreateFrame("Frame", nil, w, "BackdropTemplate")
    c:SetHeight(16)
    c:SetBackdrop(FLAT)
    NL.SetBG(c, C.btn)
    c:SetBackdropBorderColor(0, 0, 0, 0)
    c.text = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    c.text:SetPoint("LEFT", 5, 0)
    c.text:SetWordWrap(false)
    c:EnableMouse(true)
    c:RegisterForDrag("LeftButton")
    c:SetScript("OnDragStart", function(self) if self.p then NL.SuDragStart(self.p) end end)
    c:SetScript("OnDragStop", function() NL.SuDragStop() end)
    u.chips[i] = c
    return c
  end
  local function BenchChips(list, people, lines)
    for _, c in ipairs(u.chips) do c:Hide(); c.p = nil end
    local x, y, line = 0, 0, 1
    for j, n in ipairs(list) do
      local c = Chip(j)
      c.p, c.r = n, j
      c.text:SetText((n == ME) and ("|cffffd100> " .. n .. "|r") or Who(n, (Person(people, n))))
      local cw = math.floor((c.text:GetStringWidth() or 40) + 10)
      if x > 0 and x + cw > 720 then x, y, line = 0, y - 18, line + 1 end
      if line > lines then -- kein Platz mehr: der Rest als Text am Anfang der naechsten Zeile
        c.p = nil
        c.text:SetText(T("… und %d weitere", #list - j + 1))
        cw = math.floor((c.text:GetStringWidth() or 40) + 10)
        c:SetBackdropColor(0, 0, 0, 0)
      else
        NL.SetBG(c, C.btn)
      end
      c:SetWidth(cw)
      c:ClearAllPoints()
      c:SetPoint("TOPLEFT", u.benchHead, "BOTTOMLEFT", x, -4 + y)
      c:Show()
      x = x + cw + 4
      if not c.p then break end
    end
    return line
  end
  -- welches Setup ist gerade zu sehen?
  function NL.CurrentSetup()
    local list = NL.UpcomingSetups()
    for i, e in ipairs(list) do if e.id == u.id then return e, i, list end end
    return list[1], 1, list
  end
  -- 0.41: gewaehlte Kategorie (Reiter) - zuerst die, in der du stehst; ohne Kategorien nil
  function NL.CurrentCat(e)
    if not (e and e.cats) then return nil end
    local k = u.cat[e.id]
    if k and e.cats[k] then return k end
    return NL.SuCatOf(e, ME) or 1
  end

  -- 0.59: Rotation je Boss - eine Zeile je Boss: abgehakt / als Naechstes, Boss, wer raus ist, wie viele drin sind. Viele Bosse:
  -- zwei Spalten. Namen kurz (Vorname, ausser er kommt zweimal vor), in Klassenfarbe, du in Gold
  local function RotTip(owner)
    local p = owner.p
    if not p then return end
    GameTooltip:SetOwner(owner, "ANCHOR_NONE") -- (unter der Zeile, bei den Namen - rechts daneben waere bei 720 Breite ausserhalb)
    GameTooltip:ClearAllPoints()
    GameTooltip:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", owner.tipX or 100, -2)
    GameTooltip:SetText(T("%s - %d drin", p.b.n, #p.ins))
    if p.killed then GameTooltip:AddLine(T("Heute getötet"), C.green[1], C.green[2], C.green[3]) end
    GameTooltip:AddLine(T("Drin: %s", p.inT), 1, 1, 1, true)
    GameTooltip:AddLine(T("Raus: %s", p.outT), C.dim[1], C.dim[2], C.dim[3], true)
    -- 0.60: Wechsel gegenueber dem Boss davor (beim ersten: gegenueber den Gruppen)
    if p.comeT then GameTooltip:AddLine(T(p.first and "Kommt rein (von der Ersatzbank): %s" or "Kommt rein (beim Boss davor raus): %s", p.comeT), 0.3, 0.9, 0.4, true) end
    if p.goT then GameTooltip:AddLine(T(p.first and "Geht raus (aus den Gruppen): %s" or "Geht raus (beim Boss davor drin): %s", p.goT), 1, 0.4, 0.4, true) end
    if p.rlT then GameTooltip:AddLine(T("Zweite Rolle: %s", p.rlT), 0.45, 0.75, 1, true) end -- 0.61.0
    if p.fxT then GameTooltip:AddLine(T("Immer drin: %s", p.fxT), C.dim[1], C.dim[2], C.dim[3], true) end
    GameTooltip:Show()
  end
  local function RotRow(i)
    local r = u.rotR[i]
    if r then return r end
    r = CreateFrame("Frame", nil, u.rotP, "BackdropTemplate")
    r:SetBackdrop(FLAT)
    local function fs(just)
      local x = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      x:SetJustifyH(just)
      x:SetWordWrap(false)
      return x
    end
    r.st, r.name, r.outs, r.cnt = fs("LEFT"), fs("LEFT"), fs("LEFT"), fs("RIGHT")
    r:EnableMouse(true)
    r:SetScript("OnEnter", function(self) RotTip(self) end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    u.rotR[i] = r
    return r
  end
  local OK_ICON = "|TInterface\\RaidFrame\\ReadyCheck-Ready:12:12|t"
  local function FillRotation(e, people, top, show)
    u.rotP:SetShown(show)
    if not show then return end
    local r = e.rot
    u.rotP:ClearAllPoints()
    u.rotP:SetPoint("TOPLEFT", 14, top)
    local roster = NL.RotRoster(e)
    local first = {}
    for _, n in ipairs(roster) do local f = NL.SuFirst(n); first[f] = (first[f] or 0) + 1 end
    local function nm(n, short)
      local s = (short and first[NL.SuFirst(n)] == 1) and NL.SuFirst(n) or n
      if n == ME then return "|cffffd100" .. s .. "|r" end
      local c = Person(people, n)
      local col = c and RAID_CLASS_COLORS and RAID_CLASS_COLORS[c]
      return col and format("|cff%02x%02x%02x%s|r", col.r * 255, col.g * 255, col.b * 255, s) or s
    end
    local function list(l, short)
      local t = {}
      for _, n in ipairs(l) do t[#t + 1] = nm(n, short) end
      return (#t > 0) and table.concat(t, ", ") or ("|cff8a8a8a" .. T("niemand") .. "|r")
    end
    u.rotH:SetText(T("ROTATION JE BOSS · %d SPIELER · JE BOSS %d DRIN", #roster, e.size))
    u.rotWh:SetActive(NL.RotWhisperOn()) -- 0.60.0
    u.rotWh:SetShown((CanEditDB(ME) or (UnitIsGroupLeader and UnitIsGroupLeader("player"))) and true or false)
    local n, live, nx = #r.b, NL.RotLive(e), nil
    local avail = top + 452 - 18 -- (Platz unter der Ueberschrift bis ueber die Knoepfe unten)
    local cols = (n * 21 > avail) and 2 or 1
    local per = math.ceil(n / cols)
    local step = math.max(15, math.min(21, math.floor(avail / math.max(1, per))))
    local cw = (cols == 2) and 355 or 720 -- (rechts buendig mit den Gruppen)
    local nx0, ow = (cols == 2) and 22 or 100, (cols == 2) and 52 or 74
    local bw = (cols == 2) and 112 or 160 -- (0.60: 160 statt 180 - Platz fuer „rein:“)
    local prevIn = {} -- 0.60: wer beim Boss davor drin war; vor dem ersten Boss: wer in den Gruppen steht
    for gi = 1, NL.SuGroups(e.size) do for _, x in ipairs(e.g and e.g[gi] or {}) do prevIn[x] = true end end
    for i, b in ipairs(r.b) do
      local row = RotRow(i)
      local c, j = math.floor((i - 1) / per), (i - 1) % per
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", c * (cw + 10), -18 - j * step)
      row:SetSize(cw, step - 1)
      row.st:ClearAllPoints(); row.st:SetPoint("LEFT", 6, 0); row.st:SetWidth(nx0 - 8)
      row.name:ClearAllPoints(); row.name:SetPoint("LEFT", nx0, 0); row.name:SetWidth(bw)
      row.outs:ClearAllPoints(); row.outs:SetPoint("LEFT", nx0 + bw + 6, 0); row.outs:SetWidth(cw - nx0 - bw - 6 - ow - 8)
      row.cnt:ClearAllPoints(); row.cnt:SetPoint("RIGHT", -6, 0); row.cnt:SetWidth(ow)
      local ins, outs = NL.RotSplit(e, i, roster)
      local comeIn, goOut, nowIn = {}, {}, {} -- 0.60: wer reinkommt / neu rausgeht
      for _, x in ipairs(ins) do nowIn[x] = true; if not prevIn[x] then comeIn[#comeIn + 1] = x end end
      for _, x in ipairs(outs) do if prevIn[x] then goOut[#goOut + 1] = x end end
      prevIn = nowIn
      local killed = live and NL.RotKilled(e, b)
      local isNext = live and not killed and not nx
      if isNext then nx = i end
      if killed then row.st:SetText(OK_ICON .. ((cols == 2) and "" or (" |cff4ce666" .. T("getötet") .. "|r")))
      elseif isNext and cols == 1 then row.st:SetText("|cffffd100" .. T("als Nächstes") .. "|r")
      else row.st:SetText("") end
      row.name:SetText(b.n)
      NL.SetTC(row.name, killed and C.faint or C.text)
      local rl = r.r and r.r[i] or nil -- 0.61.0: zweite Rolle bei diesem Boss
      local function withRole(l, short)
        local t = {}
        for _, x in ipairs(l) do t[#t + 1] = nm(x, short) .. ((rl and rl[x]) and ("|cff73bfff (" .. T("als %s", NL.RoleText(rl[x])) .. ")|r") or "") end
        return (#t > 0) and table.concat(t, ", ") or ("|cff8a8a8a" .. T("niemand") .. "|r")
      end
      local sw = (#comeIn > 0) and ("  |cff8a8a8a·|r  |cff4ce666" .. T("rein:") .. "|r " .. withRole(comeIn, true))
        or ((#goOut > 0) and ("  |cff8a8a8a·  " .. T("rein:") .. " " .. T("niemand") .. "|r") or ("  |cff8a8a8a·  " .. T("kein Wechsel") .. "|r"))
      local came, stay, rlAll = {}, {}, {}
      for _, x in ipairs(comeIn) do came[x] = true end
      for _, x in ipairs(ins) do
        if rl and rl[x] then
          rlAll[#rlAll + 1] = x .. " " .. T("als %s", NL.RoleText(rl[x]))
          if not came[x] then stay[#stay + 1] = nm(x, true) .. " |cff73bfff" .. T("als %s", NL.RoleText(rl[x])) .. "|r" end
        end
      end
      if #stay > 0 then sw = sw .. "  |cff8a8a8a·|r  " .. table.concat(stay, ", ") end
      row.outs:SetText("|cff8a8a8a" .. T("raus:") .. "|r " .. list(outs, true) .. sw)
      row.outs:SetAlpha(killed and 0.55 or 1)
      local d = #ins - e.size
      row.cnt:SetText(format("|cff%s%s|r", (d == 0) and "4ce666" or (d > 0) and "ffd100" or "ff6060", T("%d drin", #ins)))
      if isNext then
        row:SetBackdropColor(1, 0.82, 0, 0.12)
        row:SetBackdropBorderColor(1, 0.82, 0, 0.7)
      else
        NL.SetBG(row, C.btn)
        row:SetBackdropBorderColor(0, 0, 0, 0)
      end
      row.p, row.tipX = { b = b, ins = ins, inT = list(ins), outT = list(outs), killed = killed, first = (i == 1),
        comeT = (#comeIn > 0) and list(comeIn) or nil, goT = (#goOut > 0) and list(goOut) or nil,
        rlT = (#rlAll > 0) and table.concat(rlAll, ", ") or nil, fxT = (r.fx and #r.fx > 0) and list(r.fx) or nil }, nx0 + bw + 6
      row:Show()
    end
    for j = n + 1, #u.rotR do u.rotR[j]:Hide(); u.rotR[j].p = nil end
    local ly = 18 + per * step + 6
    u.rotLeg:SetText((r.fx and #r.fx > 0) and T("Immer drin: %s.", table.concat(r.fx, ", ")) or "") -- 0.61.0 (0.61.2: ohne Erklärung)
    u.rotLeg:ClearAllPoints()
    u.rotLeg:SetPoint("TOPLEFT", 0, -ly)
    u.rotLeg:SetShown(ly + 14 <= avail + 18)
  end
  function NL.RefreshSetup()
    if not w:IsShown() or not NexLootDB then return end
    if u.consB then u.consB:SetShown(NL.ConsCanView and NL.ConsCanView() or false) end -- 0.56
    local e, idx, list = NL.CurrentSetup()
    local s = NexLootDB.setups
    if not e then
      for _, x in ipairs(detail) do x:Hide() end
      for _, b in ipairs(u.boxes) do b:Hide() end
      for _, b in ipairs({ u.prevB, u.nextB, u.inviteB, u.sortB, u.annB, u.ovB, u.bfHead, u.ovP, u.rotB, u.rotP }) do b:Hide() end
      for _, t in ipairs(u.tabs) do t:Hide() end
      u.pos:Hide()
      u.empty:Show()
      NL.SetT(u.empty, "Noch kein Raid-Setup. Offiziere planen die Setups in der Webapp (Reiter „Raids“). Veröffentlichte kommen über die Companion-App eines Offiziers ins Spiel.")
      return
    end
    u.id = e.id
    u.empty:Hide()
    for _, x in ipairs(detail) do x:Show() end
    local people = s.people or {}
    local have = IsInGroup() and NL.GroupNames() or nil
    u.head:SetText(e.title)
    u.sub:SetText(T("%s · %d Spieler · geplant von %s", NL.SuWhen(e), e.size, e.by or "?")
      .. (e.edited and ("  ·  |cffffd100" .. T("von dir umgestellt") .. "|r") or "")) -- 0.54
    local wme, gi = NL.SuWhere(e, ME)
    local myk = (wme == "g") and NL.SuCatAt(e, gi) or nil -- 0.41: mit Kategorie
    local tasks = NL.SuTasks(e, ME, "|cffffd100") -- 0.39: eigene Aufgaben (Fluch, Segen, Seelenstein auf ...; nicht geskillt: rot)
    u.mine:SetText(T("Du: %s", (wme == "g" and ("|cff55ff55" .. (myk and T("%s · Gruppe %d", NL.SuCatName(e, myk), gi) or T("Gruppe %d", gi)) .. "|r"))
      or (wme == "bench" and ("|cffffd100" .. T("Ersatzbank") .. "|r"))
      or (wme == "out" and ("|cffff6060" .. T("nicht dabei") .. "|r")) or ("|cff9a94ab" .. T("nicht eingeteilt") .. "|r"))
      .. NL.RotMine(e) -- 0.59: Rotation
      .. ((#tasks > 0) and ("    |cffffd100" .. T("Aufgabe: %s", table.concat(tasks, ", ")) .. "|r") or ""))
    -- 0.41: Kategorien - Reiter, die gewaehlte bestimmt Gruppen, Zaehler, Must-haves und die Knoepfe
    local k = NL.CurrentCat(e)
    local ga, gb = NL.SuRange(e, k)
    local base, tx = TOP, 14
    for j = 1, math.max(e.cats and #e.cats or 0, #u.tabs) do
      local c = e.cats and e.cats[j]
      if c then
        local t = Tab(j)
        local a, b = NL.SuRange(e, j)
        local cnt = 0
        for i = a, b do cnt = cnt + #(e.g[i] or {}) end
        t.k = j
        t.label:SetText(format("%s  %d/%d", NL.SuCatName(e, j), cnt, (b - a + 1) * 5))
        local tw = math.max(72, math.floor((t.label:GetStringWidth() or 60) + 26))
        t:SetWidth(tw)
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", tx, TOP)
        tx = tx + tw + 6
        t:SetActive(j == k)
        t:Show()
      elseif u.tabs[j] then
        u.tabs[j]:Hide()
      end
    end
    if e.cats then base = TOP - 28 end
    -- Zaehler (nur die Gruppen, mit Kategorien die gewaehlte): Spieler, Rollen, Klassen
    local ng = gb - ga + 1
    local n, rc, cc, inGrp = 0, { T = 0, H = 0, D = 0, Q = 0 }, {}, 0
    for i = ga, gb do
      for _, p in ipairs(e.g[i] or {}) do
        local c, r = Person(people, p)
        n = n + 1
        rc[r or "Q"] = rc[r or "Q"] + 1
        if c then cc[c] = (cc[c] or 0) + 1 end
        if have and have[p] then inGrp = inGrp + 1 end
      end
    end
    local parts = { format("|cffffffff%d/%d|r", n, e.cats and ng * 5 or e.size) }
    for _, r in ipairs({ "T", "H", "D" }) do parts[#parts + 1] = format("|cff%s%s %d|r", NL.ROLE_COLOR[r], NL.RoleText(r), rc[r]) end
    if rc.Q > 0 then parts[#parts + 1] = T("ohne Angabe %d", rc.Q) end
    if have then parts[#parts + 1] = T(IsInRaid() and "%d davon im Raid" or "%d davon in deiner Gruppe", inGrp) end
    u.counts:SetText(table.concat(parts, "  ·  "))
    local cl, ct = {}, {}
    for c in pairs(cc) do cl[#cl + 1] = c end
    table.sort(cl, function(a, b) if cc[a] ~= cc[b] then return cc[a] > cc[b] end return a < b end)
    for _, c in ipairs(cl) do
      local col = RAID_CLASS_COLORS and RAID_CLASS_COLORS[c]
      local nm = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[c]) or c
      ct[#ct + 1] = col and format("|cff%02x%02x%02x%s %d|r", col.r * 255, col.g * 255, col.b * 255, nm, cc[c]) or format("%s %d", nm, cc[c])
    end
    u.classes:SetText(table.concat(ct, "  ·  "))
    -- 0.39: Zeile „Im Raid“ (0.41.2, vorher die Must-have-Leiste), "Buffs & Debuffs" statt der Gruppen
    local top, ov = RefreshBuffs(e, k, base)
    -- 0.59: Rotation statt der Gruppen (Gruppen, Ersatzbank und „Nicht dabei“ ausblenden wie bei der Uebersicht)
    local rv = u.rot == true and e.rot ~= nil
    FillRotation(e, people, top, rv)
    if rv then ov = true end
    -- Gruppen (0.41: die der gewaehlten Kategorie, mit ihren Nummern)
    for j, b in ipairs(u.boxes) do
      local i = ga + j - 1
      if i > gb or ov then
        b:Hide()
      else
        b:Show()
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 14 + ((j - 1) % 4) * (GW + GAP), top - math.floor((j - 1) / 4) * (GH + GAP))
        local g = e.g[i] or {}
        b.gi = i -- 0.54: Ziel beim Ablegen
        b.head:SetText(T("GRUPPE %d", i))
        b.cnt:SetText(format("%d/5", #g))
        for r, row in ipairs(b.rows) do
          local p = g[r]
          row.p = p -- 0.54: ziehen
          if p then
            local c, ro, guess = Person(people, p)
            row.name:SetText(Who(p, c))
            row.role:SetText(ro and format("|cff%s%s|r", NL.ROLE_COLOR[ro], NL.RoleText(ro):sub(1, 1)) or "")
            row.role:SetAlpha(guess and 0.55 or 1)
            row.mark:SetShown(have ~= nil and have[p] == true)
            if p == ME then
              row:SetBackdropColor(1, 0.82, 0, 0.12)
              row:SetBackdropBorderColor(1, 0.82, 0, 0.7)
            else
              NL.SetBG(row, C.btn)
              row:SetBackdropBorderColor(0, 0, 0, 0)
            end
          else
            row.name:SetText("")
            row.role:SetText("")
            row.mark:Hide()
            row:SetBackdropColor(0, 0, 0, 0)
            NL.SetBD(row, C.line)
          end
        end
      end
    end
    -- Ersatzbank und "nicht dabei" unter den Gruppen (bei 40 Spielern wenig Platz: kuerzer)
    local budget = (ng > 4) and 230 or 520
    u.benchHead:ClearAllPoints()
    u.benchHead:SetPoint("TOPLEFT", 14, top - math.ceil(ng / 4) * (GH + GAP) - 4)
    -- 0.54: wer umstellen darf, sieht die Ersatzbank als einzelne Namen zum Ziehen
    local edit = NL.SuCanEdit() and not ov
    u.benchHead:SetText(T("ERSATZBANK (%d)", #e.bench)
      .. (edit and ("    |cff8a8a8a" .. T("Spieler ziehen: tauschen oder verschieben (nur bei dir)") .. "|r") or ""))
    u.bench:SetText(Names(e.bench, people, budget))
    u.outHead:SetText(T("NICHT DABEI (%d)", #e.out))
    u.out:SetText(Names(e.out, people, budget))
    u.outHead:SetShown(#e.out > 0 and not ov)
    u.out:SetShown(#e.out > 0 and not ov)
    u.benchHead:SetShown(not ov)
    u.outHead:ClearAllPoints()
    if edit and #e.bench > 0 then
      local lines = BenchChips(e.bench, people, (ng > 4) and 2 or 3)
      u.bench:Hide()
      u.benchBox:ClearAllPoints()
      u.benchBox:SetPoint("TOPLEFT", u.benchHead, "TOPLEFT", -4, 4)
      u.benchBox:SetSize(728, 26 + lines * 18)
      u.benchBox:Show()
      u.outHead:SetPoint("TOPLEFT", u.benchHead, "BOTTOMLEFT", 0, -10 - lines * 18)
    else
      BenchChips({}, people, 0)
      u.bench:SetShown(not ov)
      u.benchBox:ClearAllPoints()
      u.benchBox:SetPoint("TOPLEFT", u.benchHead, "TOPLEFT", -4, 4)
      u.benchBox:SetSize(728, 40)
      u.benchBox:SetShown(edit)
      u.outHead:SetPoint("TOPLEFT", u.bench, "BOTTOMLEFT", 0, -10)
    end
    -- Blaettern, Knoepfe, Stand
    for _, x in ipairs({ u.prevB, u.nextB, u.pos }) do x:SetShown(#list > 1) end
    u.pos:SetText(format("%d / %d", idx, #list))
    u.prevB:SetEnabled(idx > 1)
    u.nextB:SetEnabled(idx < #list)
    u.inviteB:SetShown(NL.CanInvite())
    u.sortB:SetShown(IsInRaid() and NL.IsRaidLead())
    u.annB:SetShown(IsInRaid() and NL.IsRaidLead() and NL.SuHasTasks(e, k))
    u.resetB:ClearAllPoints() -- 0.54: neben dem letzten sichtbaren Knopf
    local last = (u.annB:IsShown() and u.annB) or (u.sortB:IsShown() and u.sortB) or (u.inviteB:IsShown() and u.inviteB) or nil
    if last then u.resetB:SetPoint("LEFT", last, "RIGHT", 6, 0) else u.resetB:SetPoint("BOTTOMLEFT", 14, 12) end
    u.resetB:SetShown(e.edited == true)
    u.info:SetText(s.web and T("Stand %s · aus der Webapp", date("%d.%m. %H:%M", s.at)) or T("Stand %s · von %s", date("%d.%m. %H:%M", s.at), s.by or "?"))
  end
  local function Go(d)
    local _, idx, list = NL.CurrentSetup()
    local e = list[math.max(1, math.min(#list, idx + d))]
    u.id = e and e.id
    NL.RefreshSetup()
  end
  u.prevB:SetScript("OnClick", function() Go(-1) end)
  u.nextB:SetScript("OnClick", function() Go(1) end)
  u.inviteB:SetScript("OnClick", function() local e = NL.CurrentSetup(); NL.StartInvites(e, NL.CurrentCat(e), IsShiftKeyDown()) end) -- (0.61.3: Shift - mit Ersatzbank)
  u.sortB:SetScript("OnClick", function() local e = NL.CurrentSetup(); NL.StartSort(e, NL.CurrentCat(e)) end)
  u.inviteB.tipKeep = true -- 0.61.3: kurz, aber wieder mit Zeile (Shift-Klick findet man sonst nicht)
  u.inviteB:Tip("ANCHOR_TOP", function()
    local e = NL.CurrentSetup()
    local cn = NL.SuCatName(e, NL.CurrentCat(e))
    if cn then return "Alle einladen", T("Nur „%s“, ohne Ersatzbank. Shift-Klick: mit Ersatzbank.", cn) end
    return "Alle einladen", "Ohne Ersatzbank. Shift-Klick: mit Ersatzbank."
  end)
  u.sortB:Tip("ANCHOR_TOP", function()
    local e = NL.CurrentSetup()
    local cn = NL.SuCatName(e, NL.CurrentCat(e))
    local ed = (e and e.edited) and ("\n" .. T("Mit deinen Änderungen - so, wie die Gruppen oben stehen.")) or "" -- 0.54
    if cn then return "Gruppen einteilen", T("Verschiebt alle aus „%s“ im Raid in ihre Gruppe aus dem Setup (als Raidleiter oder Assistent).", cn) .. ed end
    return "Gruppen einteilen", T("Verschiebt alle im Raid in ihre Gruppe aus dem Setup (als Raidleiter oder Assistent).") .. ed
  end)
  u.annB:SetScript("OnClick", function() local e = NL.CurrentSetup(); NL.AnnounceTasks(e, NL.CurrentCat(e)) end)
  u.resetB:SetScript("OnClick", function() -- 0.54
    local e = NL.CurrentSetup()
    if e then NL.SuReset(e.id) end
    NL.RefreshSetup()
  end)
  u.resetB:Tip("ANCHOR_TOP", function() return "Zurücksetzen", "Deine Änderungen an den Gruppen verwerfen - wieder wie im veröffentlichten Setup." end)
  u.annB:Tip("ANCHOR_TOP", function() return "Aufgaben ansagen", "Schreibt die Zuteilungen aus dem Setup in den Raid-Chat (wer welchen Fluch und Segen macht, Seelenstein auf wen ...)." end)
  u.ovB:SetScript("OnClick", function() u.ov = not u.ov; if u.ov then u.rot = false end; NL.RefreshSetup() end)
  u.rotB:SetScript("OnClick", function() u.rot = not u.rot; if u.rot then u.ov = false end; NL.RefreshSetup() end) -- 0.59
  u.rotB:Tip("ANCHOR_LEFT", function()
    if u.rot then return "Gruppen", "Zurück zu den Gruppen." end
    return "Rotation", "Wer bei welchem Boss drin ist - geplant in der Webapp (Raid-Setup). Heute getötete Bosse sind abgehakt, der nächste ist markiert."
  end)
  u.ovB:Tip("ANCHOR_LEFT", function()
    if u.ov then return "Gruppen", "Zurück zu den Gruppen." end
    return "Buffs & Debuffs", "Alle Buffs und Debuffs im Raid, die Must-haves mit Stern (rot = fehlt). Hell = vorhanden, grau = fehlt, gold = wer dafür eingeteilt ist."
  end)
  w:SetScript("OnShow", function() NL.RefreshSetup() end)
end
