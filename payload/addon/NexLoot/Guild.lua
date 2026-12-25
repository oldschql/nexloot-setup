-- NexLoot: Gilde - Gildenliste fuer die Webapp, eigene Infos (Rolle, Talente, Berufe), Ausruestung, Willkommensnachricht,
-- Seite "Mitglieder" (0.37)
-- (Teil der NexLoot-Dateien, Reihenfolge in NexLoot.toc. Gemeinsame Umgebung: siehe NexLoot.lua)
local _, ns = ...
setfenv(1, ns.E)
local pairs, ipairs, next, type, tostring, tonumber, select, pcall, math, table, strtrim = pairs, ipairs, next, type, tostring, tonumber, select, pcall, math, table, strtrim

---------------------------------------------------------------
-- 0.29: Gildenliste fuer die Webapp (Gildenuebersicht, Meilensteine bei Discord)
--  Offiziere (Recht "Verwaltung") merken sich die Gildenliste in NexLootDB.rosters[Gildenname]
--  (pro Gilde: ein Twink in einer anderen Gilde ueberschreibt nichts):
--    { at = Zeit, full = vollstaendig, by = wer, n = Anzahl, m = { [Name] = { l, c, r, ri, on, lo, lt } } }
--    l = Level, c = Klasse, r/ri = Rang, on = online, lo = zuletzt online, lt = seit wann auf diesem Level
--  Die Companion-App laedt sie beim naechsten Speichern (Ausloggen, /reload) hoch. Die Datenbank erkennt,
--  wer Level 40, 45 oder 60 erreicht hat (genau einmal, auch wenn mehrere Offiziere hochladen).
---------------------------------------------------------------
NL.ROSTER_EVERY = 120 -- Sekunden: so oft fragt NexLoot (als Offizier) die Gildenliste neu an
NL.MINFO_DAYS = 90    -- Spieler-Infos von Ehemaligen nach so vielen Tagen vergessen
NL.ROSTER_DAYS = 60   -- Gildenlisten anderer Gilden (Twinks) nach so vielen Tagen vergessen

function NL.GuildName()
  local g = GetGuildInfo and Plain((GetGuildInfo("player")))
  if type(g) == "string" and g ~= "" then return g end
end

-- zuletzt online (Unix-Zeit): online = jetzt, sonst aus "vor x Jahren/Monaten/Tagen/Stunden"
function NL.LastOnline(i, online, now)
  if online then return now end
  if not GetGuildRosterLastOnline then return nil end
  local ok, y, mo, d, h = pcall(GetGuildRosterLastOnline, i)
  if not ok then return nil end
  y, mo, d, h = tonumber(Plain(y)), tonumber(Plain(mo)), tonumber(Plain(d)), tonumber(Plain(h))
  if not (y or mo or d or h) then return nil end
  return now - (((y or 0) * 365 + (mo or 0) * 30 + (d or 0)) * 86400 + (h or 0) * 3600)
end

function NL.RosterKeeper()
  return NexLootDB ~= nil and IsInGuild ~= nil and IsInGuild() and CanEditDB(ME)
end

-- Gildenliste merken (hoechstens alle 15 Sekunden; force = sofort, z. B. beim Ausloggen)
function NL.SnapRoster(force)
  if not (GetNumGuildMembers and GetGuildRosterInfo) or not NL.RosterKeeper() then return end
  local t = GetTime()
  if not force and t - (NL.rosterSnapT or -1000) < 15 then
    if not NL.rosterLater then
      NL.rosterLater = true
      C_Timer.After(16, function() NL.rosterLater = nil; NL.SnapRoster() end)
    end
    return
  end
  local total = tonumber((GetNumGuildMembers())) or 0
  local g = NL.GuildName()
  if total <= 0 or not g then return end
  NL.rosterSnapT = t
  local now = time()
  NexLootDB.rosters = type(NexLootDB.rosters) == "table" and NexLootDB.rosters or {}
  local old = NexLootDB.rosters[g]
  local om = (type(old) == "table" and type(old.m) == "table") and old.m or {}
  local m, n = {}, 0
  for i = 1, total do
    local name, rankName, rankIndex, level, _, _, _, _, online, _, classFile = GetGuildRosterInfo(i)
    local k = name and Canon(name)
    if k then
      n = n + 1
      local e = { l = tonumber(Plain(level)) or 0, ri = tonumber(Plain(rankIndex)) }
      local c, r = Plain(classFile), Plain(rankName)
      if type(c) == "string" and c ~= "" then e.c = c end
      if type(r) == "string" and r ~= "" then e.r = r end
      if Plain(online) then e.on = true end
      e.lo = NL.LastOnline(i, e.on, now)
      local p = om[k]
      if type(p) == "table" then
        if p.l ~= e.l then e.lt = now else e.lt = p.lt end
      end
      m[k] = e
    end
  end
  if n == 0 then return end
  NexLootDB.rosters[g] = { at = now, full = (n == total) or nil, by = ME, m = m, n = n }
  NL.RosterJoins(old, m, n == total, now) -- 0.50: wer neu in der Gilde ist (Anwesenheit ab dem Beitritt, Council.lua)
  for k, r in pairs(NexLootDB.rosters) do
    if k ~= g and (type(r) ~= "table" or (tonumber(r.at) or 0) < now - NL.ROSTER_DAYS * 86400) then NexLootDB.rosters[k] = nil end
  end
  if n == total and type(NexLootDB.minfo) == "table" then -- Ehemalige: Infos irgendwann vergessen
    for who, e in pairs(NexLootDB.minfo) do
      if not m[who] and (type(e) ~= "table" or (tonumber(e.ia) or 0) < now - NL.MINFO_DAYS * 86400) then NexLootDB.minfo[who] = nil end
    end
    if type(NexLootDB.recipes) == "table" then -- 0.31: ihre Rezepte auch (gleiche Frist: ohne Infos keine Rezepte)
      for who in pairs(NexLootDB.recipes) do
        if not m[who] and not NexLootDB.minfo[who] then NexLootDB.recipes[who] = nil end
      end
    end
    if type(NexLootDB.gear) == "table" then -- 0.35: und ihre Ausruestung
      for who in pairs(NexLootDB.gear) do
        if not m[who] and not NexLootDB.minfo[who] then NexLootDB.gear[who] = nil end
      end
    end
  end
end

function NL.RosterTick()
  if NL.RosterKeeper() then RequestGuildRoster() end
end

---------------------------------------------------------------
-- 0.29: eigene Infos fuer die Gildenuebersicht: Rolle (waehlt jeder selbst), Talente, Berufe.
--  Jeder schickt sie an die Gilde ("PI"); Offiziere merken sie sich (NexLootDB.minfo) fuer die Companion-App,
--  ab 0.37 alle (Seite "Mitglieder").
--  NexLootDB.minfo = { [Name] = { ro = T/H/D, t = "21/30/0", sp = Baum mit den meisten Punkten, p = { ALC = 150 }, ia = Zeit } }
--  "PIQ": ein Offizier ist gerade online gekommen und fragt alle nach ihren Infos.
---------------------------------------------------------------
local PROF_ID = { [171] = "ALC", [164] = "BS", [333] = "ENC", [202] = "ENG", [182] = "HER", [165] = "LW", [186] = "MIN",
  [393] = "SKI", [197] = "TAI", [185] = "COO", [129] = "FA", [356] = "FIS" } -- (0.33: ohne Juwelierskunst und Inschriftenkunde)
local PROF_NAME = { -- Name der Fertigkeit (englisch, deutsch; klein geschrieben) -> Kuerzel
  ["alchemy"] = "ALC", ["alchemie"] = "ALC", ["blacksmithing"] = "BS", ["schmiedekunst"] = "BS",
  ["enchanting"] = "ENC", ["verzauberkunst"] = "ENC", ["engineering"] = "ENG", ["ingenieurskunst"] = "ENG",
  ["herbalism"] = "HER", ["kräuterkunde"] = "HER", ["leatherworking"] = "LW", ["lederverarbeitung"] = "LW",
  ["mining"] = "MIN", ["bergbau"] = "MIN", ["skinning"] = "SKI", ["kürschnerei"] = "SKI",
  ["tailoring"] = "TAI", ["schneiderei"] = "TAI", ["cooking"] = "COO", ["kochkunst"] = "COO",
  ["first aid"] = "FA", ["erste hilfe"] = "FA", ["fishing"] = "FIS", ["angeln"] = "FIS",
  ["smelting"] = "MIN", ["verhüttung"] = "MIN", -- 0.31: Berufsfenster beim Verhuetten (Rezepte)
}
local PROF_ORDER = { "ALC", "BS", "ENC", "ENG", "HER", "LW", "MIN", "SKI", "TAI", "COO", "FA", "FIS" }
NL.PROF_ID, NL.PROF_NAME = PROF_ID, PROF_NAME

function NL.MyProfs()
  local out = {}
  if GetProfessions and GetProfessionInfo then -- neuere Spielversionen: mit Nummer der Fertigkeit (unabhaengig von der Sprache)
    local ok, p1, p2, p3, p4, p5, p6 = pcall(GetProfessions)
    if ok then
      for _, idx in pairs({ p1, p2, p3, p4, p5, p6 }) do
        local ok2, name, _, rank, _, _, _, line = pcall(GetProfessionInfo, idx)
        local key = ok2 and (PROF_ID[tonumber(line) or 0] or (type(name) == "string" and PROF_NAME[name:lower()]))
        if key and tonumber(rank) then out[key] = tonumber(rank) end
      end
    end
  end
  if not next(out) and GetNumSkillLines and GetSkillLineInfo then
    for i = 1, (tonumber(GetNumSkillLines()) or 0) do
      local name, header, _, rank = GetSkillLineInfo(i)
      local key = not header and type(name) == "string" and PROF_NAME[name:lower()]
      if key and tonumber(rank) then out[key] = tonumber(rank) end
    end
  end
  return NL.TwoPrimaries(out)
end
-- 0.37.1: Ein Charakter hat hoechstens 2 Hauptberufe. Meldet das Spiel mehr (nach dem Verlernen manchmal noch den alten
-- Beruf, bis zum Neuladen), entscheiden die Zauber der Berufe: wer einen Beruf verlernt, verliert sie sofort.
-- Nur wenn das eindeutig ist (genau 2 bestaetigt), sonst bleibt es, wie das Spiel es meldet.
NL.PROF_SPELLS = { ALC = { 2259, 3101, 3464, 11611 }, BS = { 2018, 3100, 3538, 9785 }, ENC = { 7411, 7412, 7413, 13920 },
  ENG = { 4036, 4037, 4038, 12656 }, HER = { 2366, 2368, 3570, 11993, 2383 }, LW = { 2108, 3104, 3811, 10662 },
  MIN = { 2575, 2576, 3564, 10248, 2656, 2580 }, SKI = { 8613, 8617, 8618, 10768 }, TAI = { 3908, 3909, 3910, 12180 } }
-- true = kennt einen Zauber des Berufs, false = keinen, nil = laesst sich nicht pruefen
function NL.KnowsProf(key)
  local f = IsPlayerSpell or IsSpellKnown or (C_SpellBook and C_SpellBook.IsSpellKnown)
  local l = NL.PROF_SPELLS[key]
  if not (f and l) then return nil end
  for _, id in ipairs(l) do
    local ok, v = pcall(f, id)
    if not ok then return nil end
    if v then return true end
  end
  return false
end
function NL.TwoPrimaries(out)
  local n, gone = 0, {}
  for k in pairs(out) do
    if NL.PRIMARY_PROFS[k] then
      n = n + 1
      if NL.KnowsProf(k) == false then gone[#gone + 1] = k end
    end
  end
  if n > 2 and n - #gone == 2 then for _, k in ipairs(gone) do out[k] = nil end end
  return out
end
-- Beruf gelernt oder verlernt: gleich melden (sonst wegen der vielen Skillpunkte hoechstens alle 10 Minuten)
-- und die Rezeptliste eines verlernten Berufs vergessen
NL.profKeys = nil
function NL.ProfKeys(p)
  local keys = {}
  for k in pairs(p or NL.MyProfs()) do keys[#keys + 1] = k end
  table.sort(keys)
  return table.concat(keys, ",")
end
function NL.OnSkillLines()
  local s = NL.ProfKeys()
  if NL.profKeys and s ~= "" and s ~= NL.profKeys then
    C_Timer.After(5, function() if NL.PruneOwnRecipes then NL.PruneOwnRecipes() end end) -- (zuerst: dann stimmt "PI")
    NL.InfoSoon(6)
  else
    NL.InfoSoon(600)
  end
  if s ~= "" then NL.profKeys = s end
end

-- Talentpunkte pro Baum ("21/30/0") und der Name des Baums mit den meisten Punkten
local function TabName(tab)
  if not GetTalentTabInfo then return nil end
  local ok, a, b = pcall(GetTalentTabInfo, tab)
  if not ok then return nil end
  if type(a) == "number" then a = b end -- neuere Spielversionen: id, name, ...
  if type(a) == "string" and a ~= "" then return a end
end
-- 0.56.6: WoW Forever hat die alten Talent-Funktionen (GetNumTalentTabs, GetTalentInfo ...) nicht mehr. Dort laufen Talente ueber
-- C_Traits: eine Konfiguration mit einem Baum, darin je Talentbaum eine Gruppe (Reihenfolge wie im Talentfenster) mit den
-- ausgegebenen Punkten. Ergebnis: Konfiguration, Baum, Gruppen, Punkte je Gruppe - oder nil.
function NL.TraitTalents()
  local CT, SI = C_Traits, C_SpecializationInfo
  if not (CT and CT.GetConfigInfo and CT.GetGroupDisplayInfoByTreeID and CT.GetGroupCurrencyInfo) then return nil end
  local cfg
  if SI and SI.GetCombatConfigIDForSpecGroup then
    local okg, g = pcall(SI.GetActiveSpecGroup or function() return 1 end)
    local ok, c = pcall(SI.GetCombatConfigIDForSpecGroup, (okg and tonumber(g)) or 1)
    cfg = ok and tonumber(c) or nil
  end
  if not cfg and C_ClassTalents and C_ClassTalents.GetActiveConfigID then
    local ok, c = pcall(C_ClassTalents.GetActiveConfigID)
    cfg = ok and tonumber(c) or nil
  end
  local okc, ci = pcall(CT.GetConfigInfo, cfg)
  local tree = okc and type(ci) == "table" and type(ci.treeIDs) == "table" and ci.treeIDs[1] or nil
  if not tree then return nil end
  local okd, groups = pcall(CT.GetGroupDisplayInfoByTreeID, tree)
  if not (okd and type(groups) == "table" and #groups > 0) then return nil end
  local ids = {}
  for i, g in ipairs(groups) do ids[i] = g.groupID end
  local okp, cur = pcall(CT.GetGroupCurrencyInfo, cfg, ids)
  local spent = {}
  for _, gi in ipairs((okp and type(cur) == "table") and cur or {}) do
    local c1 = type(gi) == "table" and type(gi.currencyInfos) == "table" and gi.currencyInfos[1]
    if c1 then spent[gi.traitNodeGroupID] = tonumber(Plain(c1.spent)) or 0 end
  end
  local pts = {}
  for i = 1, math.min(#groups, 3) do pts[i] = spent[groups[i].groupID] or 0 end
  return cfg, tree, groups, pts
end
function NL.MyTalents()
  if not (GetNumTalentTabs and GetNumTalents and GetTalentInfo) then -- 0.56.6: WoW Forever
    local _, _, groups, pts = NL.TraitTalents()
    if not pts then return nil end
    local best, bestTab = 0, nil
    for i, v in ipairs(pts) do if v > best then best, bestTab = v, i end end
    local nm = bestTab and groups[bestTab].displayName
    return table.concat(pts, "/"), (type(nm) == "string" and nm ~= "") and nm or nil
  end
  local tabs = math.min(tonumber(GetNumTalentTabs()) or 0, 4)
  if tabs <= 0 then return nil end
  local pts, best, bestTab = {}, 0, nil
  for tab = 1, tabs do
    local sum = 0
    for i = 1, (tonumber(GetNumTalents(tab)) or 0) do
      local rank = select(5, GetTalentInfo(tab, i))
      sum = sum + (tonumber(rank) or 0)
    end
    pts[#pts + 1] = sum
    if sum > best then best, bestTab = sum, tab end
  end
  return table.concat(pts, "/"), bestTab and TabName(bestTab) or nil
end

-- hoechstens n Bytes, ohne ein UTF-8-Zeichen zu zerschneiden
function NL.Utf8Cut(s, n)
  if #s <= n then return s end
  while n > 0 and s:byte(n + 1) and s:byte(n + 1) >= 128 and s:byte(n + 1) < 192 do n = n - 1 end
  return s:sub(1, n)
end

-- 0.56.1: Die Rolle im Raid kommt aus dem Spec (Talentbaum mit den meisten Punkten) - einstellen kann man sie nicht mehr
-- (so steht beim Twink die Rolle des Twinks, nicht die des Mains). Reine Schadensklassen: immer Schaden. Wilder Kampf (Baer oder
-- Katze steht nicht in den Talenten) und Charaktere ohne Talente: die Rolle aus dem Raid-Setup der Webapp, sonst keine.
NL.SPEC_ROLE = { WARRIOR = { "D", "D", "T" }, PALADIN = { "H", "T", "D" }, HUNTER = { "D", "D", "D" }, ROGUE = { "D", "D", "D" },
  PRIEST = { "H", "H", "D" }, SHAMAN = { "D", "D", "H" }, MAGE = { "D", "D", "D" }, WARLOCK = { "D", "D", "D" }, DRUID = { "D", false, "H" } }
NL.PURE_DPS = { HUNTER = true, ROGUE = true, MAGE = true, WARLOCK = true } -- (wie die Webapp: immer Schaden)
-- Talentbaum mit den meisten Punkten (1-3) aus "a/b/c" (auch "a/b/c#..."); nil = keine Talente
function NL.BestTab(t)
  local s = type(t) == "string" and t:match("^([%d/]+)")
  if not s then return nil end
  local best, bi, i = 0, nil, 0
  for v in s:gmatch("%d+") do
    i = i + 1
    v = tonumber(v) or 0
    if v > best then best, bi = v, i end
  end
  return bi
end
-- Rolle aus Klasse und Talentpunkten; nil = nicht eindeutig oder keine Talente
function NL.SpecRole(cls, t)
  if NL.PURE_DPS[cls or ""] then return "D" end
  local tr, bi = NL.SPEC_ROLE[cls or ""], NL.BestTab(t)
  return tr and bi and tr[bi] or nil
end
function NL.MyRole()
  if not ME then return nil end
  local _, cls = UnitClass("player")
  local r = NL.SpecRole(cls, (NL.MyTalents()))
  if r then return r end
  local s = NexLootDB and NexLootDB.setups
  local pp = type(s) == "table" and type(s.people) == "table" and s.people[ME] or nil
  return type(pp) == "string" and pp:match(":([THD])$") or nil
end
-- woher die Rolle kommt (Optionen, /nex rolle): "Heilig 31/20/0", "Raid-Setup", ...
function NL.MyRoleSource()
  local _, cls = UnitClass("player")
  local t, sp = NL.MyTalents()
  if NL.SpecRole(cls, t) then
    if NL.PURE_DPS[cls or ""] and not (t and t:match("[1-9]")) then return T("Klasse") end
    return (sp and sp ~= "" and (sp .. " ") or "") .. tostring(t or ""):match("^([%d/]*)")
  end
  if NL.MyRole() then return T("Raid-Setup der Webapp") end
  local tab = t and tostring(t):match("^([%d/]+)")
  if cls == "DRUID" and tab then return T("Wilder Kampf: Bär oder Katze steht nicht in den Talenten") end
  return T("noch keine Talente")
end
function NL.RoleText(r)
  if r == "T" then return T("Tank") elseif r == "H" then return T("Heiler") elseif r == "D" then return T("Schaden") end
  return T("keine")
end

-- Nachricht mit den eigenen Infos; profs = Tabelle (fuer das eigene Merken)
function NL.InfoMsg()
  local t, sp = NL.MyTalents()
  local rt = t and NL.MyRaidTalents and NL.MyRaidTalents() -- 0.39: Raid-Talente (was wirklich geskillt ist) hinten an: "0/21/30#05/ff"
  if rt then t = t .. "#" .. rt end
  local profs = NL.MyProfs()
  local pr = {}
  for _, k in ipairs(PROF_ORDER) do if profs[k] then pr[#pr + 1] = k .. ":" .. profs[k] end end
  sp = NL.Utf8Cut((tostring(sp or ""):gsub("[\t\n|]", " ")), 30)
  local rh = NL.MyRecipeHashes and NL.MyRecipeHashes() or "" -- 0.31: Pruefsummen der Rezeptlisten (aeltere Versionen lesen das nicht)
  local gh = NL.MyGearHash and NL.MyGearHash() or "" -- 0.35: Pruefsumme der Ausruestung
  return "PI\t" .. (NL.MyRole() or "") .. "\t" .. (t or "") .. "\t" .. sp .. "\t" .. table.concat(pr, ",") .. "\t" .. rh .. "\t" .. gh, profs, t, sp
end

-- Infos an die Gilde: nur wenn sie sich geaendert haben oder die letzte Nachricht aelter als minAge Sekunden ist
NL.infoSent, NL.infoSentAt = nil, -100000
function NL.SendInfo(minAge)
  if not (NexLootDB and IsInGuild and IsInGuild()) or not ME or ME == "?" then return false end
  local msg, profs, t, sp = NL.InfoMsg()
  NL.StoreInfo(ME, NL.MyRole(), t, sp, profs) -- (als Offizier: die eigenen gleich merken)
  if next(profs) then NL.profKeys = NL.ProfKeys(profs) end -- (0.37.1: Stand fuer "Beruf gelernt/verlernt")
  if msg == NL.infoSent and GetTime() - NL.infoSentAt < (minAge or math.huge) then return false end
  NL.infoSent, NL.infoSentAt = msg, GetTime()
  Send(msg, true, "GUILD")
  return true
end
-- gleich senden (Rolle/Talente geaendert) bzw. spaeter (Berufe steigen beim Leveln oft): ein Termin, der frueheste gilt
function NL.InfoSoon(delay)
  local due = GetTime() + delay
  if NL.infoDue and NL.infoDue <= due then return end
  NL.infoDue = due
  C_Timer.After(delay, function()
    if not NL.infoDue or GetTime() < NL.infoDue - 0.01 then return end
    NL.infoDue = nil
    NL.SendInfo()
  end)
end
-- Antwort auf "PIQ": etwas verteilt, damit nicht alle gleichzeitig senden
function NL.AnswerInfo()
  if NL.piqWait then return end
  NL.piqWait = true
  C_Timer.After(3 + math.random(0, 37), function() NL.piqWait = nil; NL.SendInfo(60) end) -- (0.31: 60 statt 600 s - ein zweiter Offizier soll auch alles bekommen)
end
-- als Offizier nach dem Einloggen: alle Online-Mitglieder nach ihren Infos fragen
function NL.AskInfo()
  if NL.RosterKeeper() and not NL.piqSent then
    NL.piqSent = true
    Send("PIQ", true, "GUILD")
  end
end

-- ia = wann zuletzt gehoert (ohne Angabe: jetzt; weitergegeben von einem Offizier: dessen Stand)
-- 0.56.1: Rolle eines Mitglieds aus Klasse (Gildenliste) und Talenten; nil = Klasse unbekannt oder Talente nicht eindeutig
function NL.InfoSpecRole(who, t)
  local cls = NL.classOf[who] or (NexLootDB and type(NexLootDB.classes) == "table" and NexLootDB.classes[who]) or nil
  return cls and NL.SpecRole(cls, t) or nil
end
function NL.StoreInfo(who, ro, t, sp, p, ia)
  if not (who and NexLootDB) then return end -- (0.37: alle - vorher nur Offiziere)
  NexLootDB.minfo = type(NexLootDB.minfo) == "table" and NexLootDB.minfo or {}
  local e = { ia = tonumber(ia) or time(), p = type(p) == "table" and p or {} }
  if ro == "T" or ro == "H" or ro == "D" then e.ro = ro end
  if type(t) == "string" and t:match("^%d+/%d+") then e.t = t:sub(1, 20) end
  e.ro = NL.InfoSpecRole(who, e.t) or e.ro -- 0.56.1: aus den Talenten - auch von Spielern mit aelterem NexLoot (da konnte man die Rolle noch waehlen)
  if type(sp) == "string" and sp ~= "" then e.sp = NL.Utf8Cut(sp, 30) end
  NexLootDB.minfo[who] = e
  NL.MembersSoon()
end
function NL.ReceiveInfo(who, ro, t, sp, pr, rh, gh)
  if not (NexLootDB and who) then return end
  local p = {}
  for k, v in tostring(pr or ""):gmatch("([A-Z][A-Z][A-Z]?):(%d+)") do p[k] = tonumber(v) end
  NL.StoreInfo(who, ro, t, sp, p)
  if NL.CheckTaskTalents then NL.CheckTaskTalents() end -- 0.39: eingeteilt, aber nicht geskillt?
  if not NL.RosterKeeper() then return end -- (nachfragen tun nur Offiziere)
  if rh and NL.CheckRecipeHashes then NL.CheckRecipeHashes(who, rh, p) end -- 0.31: Rezepte (fehlt eine Liste: nachfragen)
  if gh and gh ~= "" and NL.CheckGearHash then NL.CheckGearHash(who, gh) end -- 0.35: Ausruestung
end

-- 0.31: nach dem Ende einer Session gleich hochladen - fuer Offiziere, auf deren PC die Companion-App laeuft
function NL.OfferUpload()
  if (TEST and TEST.on) or not NexLootDB or not CanEditDB(ME) then return end
  local seen = math.max(tonumber(NL.webChecked) or 0, tonumber(NexLootDB.webSeenAt) or 0) -- (0.51.1: auch nach einem Update)
  local age = (seen > 0) and (time() - seen) or nil
  if not age or age > 14 * 86400 then return end -- (keine Companion-App auf diesem PC)
  C_Timer.After(2, function()
    if InCombatLockdown and InCombatLockdown() then return end
    say("Hochladen: Knopf „Jetzt hochladen“ oder /reload eingeben.")
    NL.ShowUpload("Die Session ist beendet. Jetzt hochladen?\n\nDafür lädt NexLoot die Oberfläche neu (wie /reload). Danach bringt die Companion-App die Session in die Webapp und nach Discord.")
  end)
end
-- 0.50.1: "Jetzt hochladen" ist ein sicherer Knopf mit dem Makro /reload. Direkt aus dem Addon (ReloadUI) laesst
-- WoW Forever das Neuladen nicht zu - der Knopf tat bis 0.50.0 nichts. Ein Fenster mit sicherem Knopf darf im Kampf
-- nicht auf- oder zugehen: es geht nur ausserhalb auf und schliesst sich, sobald ein Kampf beginnt.
do
  local w
  local function Build()
    w = Window("NexLootUploadFrame", 400, 150, "NexLoot - Hochladen")
    w:SetPoint("CENTER", 0, 140)
    w:SetFrameStrata("FULLSCREEN_DIALOG")
    w.txt = w:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    w.txt:SetPoint("TOPLEFT", 14, -42)
    w.txt:SetWidth(372)
    w.txt:SetJustifyH("LEFT")
    local ok, go = pcall(FlatButton, w, "Jetzt hochladen", 150, 24, nil, "SecureActionButtonTemplate")
    if ok and go and go.SetAttribute then
      go:SetAttribute("type", "macro")
      go:SetAttribute("macrotext", "/reload")
      go:RegisterForClicks("AnyUp", "AnyDown") -- (je nach Einstellung "Aktion beim Drücken" loest Blizzard auf ab oder auf)
    else -- (ohne sicheren Knopf: /reload ins Chatfenster schreiben - Enter laedt neu)
      go = FlatButton(w, "Jetzt hochladen", 150, 24)
      go:SetScript("OnClick", function()
        w:Hide()
        local open = (ChatFrameUtil and ChatFrameUtil.OpenChat) or ChatFrame_OpenChat
        if open then open("/reload") end
        say("Jetzt Enter drücken - dann lädt die Oberfläche neu.")
      end)
    end
    go:SetPoint("BOTTOMRIGHT", -18, 10)
    go.active = true
    go:Paint()
    local later = FlatButton(w, "Später", 110, 24)
    later:SetPoint("RIGHT", go, "LEFT", -6, 0)
    later:SetScript("OnClick", function() w:Hide() end)
    local cf = CreateFrame("Frame")
    cf:RegisterEvent("PLAYER_REGEN_DISABLED") -- (kommt kurz bevor die Kampfsperre beginnt)
    cf:SetScript("OnEvent", function() if w:IsShown() then w:Hide() end end)
    NL.uploadWin, NL.uploadBtn = w, go
  end
  function NL.ShowUpload(text)
    if InCombatLockdown and InCombatLockdown() then say("Im Kampf geht das nicht - danach noch einmal.") return end
    local ok = pcall(function()
      if not w then Build() end
      w.txt:SetText(T(text))
      w:SetHeight(math.max(140, (w.txt:GetStringHeight() or 60) + 96))
      w:Show()
      if w.Raise then w:Raise() end
    end)
    if not ok or not (w and w:IsShown()) then -- 0.51.1: Notfall - einfache Abfrage, /reload kommt ins Chatfenster
      NL.Confirm("upload", text, function()
        local open = (ChatFrameUtil and ChatFrameUtil.OpenChat) or ChatFrame_OpenChat
        if open then open("/reload") end
        say("Jetzt Enter drücken - dann lädt die Oberfläche neu.")
      end, nil, "NexLoot - Hochladen", { yes = "Jetzt hochladen", no = "Später" })
    end
  end
end
NL.SLASH = NL.SLASH or {}
NL.SLASH["hochladen"] = function()
  if not CanEditDB(ME) then say("Hochladen kann nur ein Offizier, auf dessen PC die Companion-App läuft.") return end
  NL.ShowUpload("Jetzt hochladen?\n\nDafür lädt NexLoot die Oberfläche neu (wie /reload). Danach bringt die Companion-App den Stand in die Webapp.")
end
NL.SLASH["upload"] = NL.SLASH["hochladen"]

-- Stand fuer /nex gilde
function NL.RosterStatus()
  local g = NL.GuildName()
  local r = NexLootDB and type(NexLootDB.rosters) == "table" and g and NexLootDB.rosters[g]
  if not NL.RosterKeeper() then return T("Die Gildenliste für die Webapp merken sich nur Offiziere (Recht „Verwaltung“).") end
  if type(r) ~= "table" or not r.at then return T("Noch keine Gildenliste - sie kommt gleich (Gildenfenster öffnen hilft).") end
  local info = 0
  for _ in pairs(NexLootDB.minfo or {}) do info = info + 1 end
  return T("Gildenliste: %d Mitglieder (Stand %s), Infos (Rolle, Talente, Berufe) von %d Spielern. Die Companion-App lädt sie beim nächsten Speichern hoch (Ausloggen oder /reload).",
    tonumber(r.n) or 0, date("%H:%M", r.at), info)
end

---------------------------------------------------------------
-- 0.29: Willkommensnachricht - wer neu in die Gilde kommt, bekommt einmal eine Fluesternachricht.
--  Schicken tut sie ein Offizier, der das in den Optionen eingeschaltet hat. Sind mehrere online,
--  melden sich alle ("WQ") und der alphabetisch erste schickt. Nach 30 Tagen darf es wieder eine geben
--  (wer austritt und gleich wiederkommt, bekommt keine zweite).
--  NexLootDB.welcome = { on, discord, web, text } (nur fuer dich), NexLootDB.welcomed = { [Name] = Zeit }
---------------------------------------------------------------
NL.WELCOME_DAYS = 30
NL.wClaims = {}
function NL.WelcomeCfg()
  NexLootDB.welcome = NexLootDB.welcome or {}
  return NexLootDB.welcome
end
function NL.WelcomeOn() return NexLootDB ~= nil and type(NexLootDB.welcome) == "table" and NexLootDB.welcome.on == true end
function NL.WelcomeDefault()
  return T("Willkommen bei {gilde}, {name}! Schön, dass du da bist. · Discord: {discord} · Loot und Wunschlisten: {webapp} · Bitte installiere das Addon NexLoot (CurseForge) - damit läuft bei uns die Loot-Vergabe.")
end

-- ein Stueck Text in Nachrichten zu hoechstens max Bytes (an Leerzeichen trennen)
local function SplitWords(s, max, out)
  local cur = ""
  for word in s:gmatch("%S+") do
    while #word > max do -- (ein einzelnes Wort ist laenger: hart trennen, aber nicht mitten im UTF-8-Zeichen)
      local cut = max
      while cut > 1 and word:byte(cut + 1) and word:byte(cut + 1) >= 128 and word:byte(cut + 1) < 192 do cut = cut - 1 end
      if cur ~= "" then out[#out + 1] = cur; cur = "" end
      out[#out + 1] = word:sub(1, cut)
      word = word:sub(cut + 1)
    end
    if cur == "" then cur = word
    elseif #cur + 1 + #word <= max then cur = cur .. " " .. word
    else out[#out + 1] = cur; cur = word end
  end
  if cur ~= "" then out[#out + 1] = cur end
end

-- Nachrichten fuer einen Spieler: {name} = Vorname, {gilde} (bzw. {guild}), {discord}, {webapp}.
-- Teile (mit " · " getrennt), deren Link leer ist, fallen weg. Rueckgabe: Liste (je hoechstens 255 Bytes)
function NL.WelcomeLines(name, cfg)
  cfg = cfg or NL.WelcomeCfg()
  local text = type(cfg.text) == "string" and strtrim(cfg.text) or ""
  if text == "" then text = NL.WelcomeDefault() end
  local first = tostring(name or ""):match("^(%S+)") or ""
  local g = NL.GuildName() or ""
  local vals = { name = first, gilde = g, guild = g, discord = strtrim(tostring(cfg.discord or "")), webapp = strtrim(tostring(cfg.web or "")) }
  local parts = {}
  for part in (text .. " · "):gmatch("(.-) · ") do
    local empty = false
    local out = part:gsub("{(%a+)}", function(k)
      local v = vals[k:lower()]
      if v == nil then return nil end
      if v == "" then empty = true end
      return v
    end)
    out = strtrim(out)
    if not empty and out ~= "" then parts[#parts + 1] = out end
  end
  local lines, cur, MAX, SEP = {}, "", 255, " · "
  for _, p in ipairs(parts) do
    if #p > MAX then
      if cur ~= "" then lines[#lines + 1] = cur end
      SplitWords(p, MAX, lines)
      cur = table.remove(lines) or "" -- (am letzten Stueck darf noch etwas dran)
    elseif cur == "" then cur = p
    elseif #cur + #SEP + #p <= MAX then cur = cur .. SEP .. p
    else lines[#lines + 1] = cur; cur = p end
  end
  if cur ~= "" then lines[#lines + 1] = cur end
  return lines
end

---------------------------------------------------------------
-- 0.34: Twinks - Charaktere desselben WoW-Accounts (NexLootDB gilt fuer alle Charaktere eines Accounts).
--  NexLootDB.myChars[Name] = { g = Gilde, at = zuletzt eingeloggt }; dazu kommen alle, von denen es eigene
--  Rezepte gibt (NexLootDB.myRecipes). Wer online ist, nennt der Gilde seine Twinks in derselben Gilde
--  ("TW\tName\tName ..."); wer einloggt, fragt einmal alle ("TWQ"). Gemerkt wird das nur, solange der
--  Absender online ist: NL.twinsOf[Absender] = { [Twink] = true }, NL.twinVia[Twink] = Absender.
--  /nex twinks aus: die eigenen Twinks nicht nennen.
---------------------------------------------------------------
NL.twinsOf, NL.twinVia = {}, {}
NL.TW_MAX = 240 -- Bytes pro Nachricht
NL.twSentAt = -100000
function NL.RememberMe()
  if not (NexLootDB and ME and ME ~= "?") then return end
  NexLootDB.myChars = type(NexLootDB.myChars) == "table" and NexLootDB.myChars or {}
  NexLootDB.myChars[ME] = { g = NL.GuildName(), at = time() }
end
-- eigene Twinks in dieser Gilde (laut Gildenliste), ohne den gerade gespielten
function NL.MyTwinks()
  local t, seen = {}, {}
  if not (NexLootDB and next(NL.rankOf)) then return t end
  local function add(n)
    if type(n) == "string" and n ~= ME and not seen[n] and NL.rankOf[n] ~= nil then seen[n] = true; t[#t + 1] = n end
  end
  for n in pairs(type(NexLootDB.myChars) == "table" and NexLootDB.myChars or {}) do add(n) end
  for n in pairs(type(NexLootDB.myRecipes) == "table" and NexLootDB.myRecipes or {}) do add(n) end
  table.sort(t)
  return t
end
function NL.MyTwinSet()
  local s = {}
  for _, n in ipairs(NL.MyTwinks()) do s[n] = true end
  return s
end
function NL.TwinsHidden() return NexLootDB ~= nil and NexLootDB.twinsHide == true end
function NL.SendTwins(force)
  if not (NexLootDB and IsInGuild and IsInGuild()) or not ME or ME == "?" then return false end
  local msg = "TW"
  if not NL.TwinsHidden() then
    for _, n in ipairs(NL.MyTwinks()) do
      if #msg + 1 + #n > NL.TW_MAX then break end
      msg = msg .. "\t" .. n
    end
  end
  if msg == "TW" and not NL.twSaid and not force then return false end -- (nichts zu sagen und nie etwas gesagt)
  if not force and msg == NL.twSent and GetTime() - NL.twSentAt < 60 then return false end
  NL.twSent, NL.twSentAt = msg, GetTime()
  NL.twSaid = NL.twSaid or msg ~= "TW"
  Send(msg, true, "GUILD")
  return true
end
-- Antwort auf "TWQ" (jemand ist gerade online gekommen): etwas verteilt, damit nicht alle gleichzeitig senden
function NL.AnswerTwins()
  if NL.twqWait or NL.TwinsHidden() or #NL.MyTwinks() == 0 then return end
  NL.twqWait = true
  C_Timer.After(2 + math.random(0, 13), function() NL.twqWait = nil; NL.SendTwins(true) end) -- (auch wenn gerade erst gesagt: der Neue war da nicht online)
end
-- nach dem Einloggen, sobald die Gildenliste da ist: selbst sagen und einmal fragen
function NL.TwinsAfterLogin()
  if not (NexLootDB and IsInGuild and IsInGuild()) or not ME or ME == "?" or not next(NL.rankOf) then return end
  NL.RememberMe()
  if NL.twLoginDone then return end
  NL.twLoginDone = true
  C_Timer.After(3 + math.random(0, 4), function()
    NL.SendTwins()
    Send("TWQ", true, "GUILD")
  end)
end
function NL.OnTwins(who, ...)
  if not who or who == ME then return end
  local old = NL.twinsOf[who]
  if old then for n in pairs(old) do if NL.twinVia[n] == who then NL.twinVia[n] = nil end end end
  local set
  for i = 1, select("#", ...) do
    local n = select(i, ...)
    n = type(n) == "string" and Canon(n) or nil
    if n and n ~= "" and n ~= who and #n <= 48 then
      set = set or {}
      set[n] = true
      NL.twinVia[n] = who
    end
  end
  NL.twinsOf[who] = set
  if NL.RefreshProf then NL.RefreshProf() end
  NL.MembersSoon()
end
-- Ist jemand ueber einen Twink online? Gibt den Charakter zurueck, der gerade online ist (ME bei eigenen Twinks).
function NL.OnlineVia(who, myset)
  if not who or NL.guildOnline[who] then return nil end
  local v = NL.twinVia[who]
  if v and NL.guildOnline[v] and NL.twinsOf[v] and NL.twinsOf[v][who] then return v end
  if (myset or NL.MyTwinSet())[who] then return ME end
  return nil
end
NL.SLASH = NL.SLASH or {}
NL.SLASH["twinks"] = function(rest)
  rest = strlower(strtrim(rest or ""))
  if rest == "aus" or rest == "off" then
    NexLootDB.twinsHide = true
    NL.SendTwins(true)
    say("Deine Twinks werden nicht mehr genannt.")
  elseif rest == "an" or rest == "on" then
    NexLootDB.twinsHide = nil
    NL.SendTwins(true)
    say("Deine Twinks werden wieder genannt (bei den Berufen: „online als …“).")
  else
    local l = NL.MyTwinks()
    say(T("Deine Twinks in der Gilde: %s", #l > 0 and table.concat(l, ", ") or T("keine")) .. (NL.TwinsHidden() and T(" (nicht genannt - /nex twinks an)") or ""))
  end
end
NL.SLASH["twink"] = NL.SLASH["twinks"]

-- 0.34: "X ist jetzt online/offline" (Gildenmitglieder): sofort uebernehmen, nicht erst mit der naechsten Gildenliste
local function SysPattern(f, fallback)
  f = type(f) == "string" and f or fallback
  return "^" .. f:gsub("[%^%$%(%)%.%[%]%*%+%-%?%%]", "%%%0"):gsub("%%%%s", "(.-)") .. "$"
end
function NL.OnlinePatterns()
  if not NL.onPat then
    NL.onPat = SysPattern(ERR_FRIEND_ONLINE_SS, "|Hplayer:%s|h[%s]|h has come online.")
    NL.offPat = SysPattern(ERR_FRIEND_OFFLINE_S, "%s has gone offline.")
  end
  return NL.onPat, NL.offPat
end
local function NameOf(s)
  s = tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("[%[%]]", "")
  return Canon(s)
end
function NL.OnOnlineMsg(text)
  local onP, offP = NL.OnlinePatterns()
  local who, on = text:match(onP), true
  if not who then who, on = text:match(offP), false end
  if not who then return false end
  local n = NameOf(who)
  if not n or NL.rankOf[n] == nil then return true end -- (Freund, nicht in der Gilde)
  NL.guildOnline[n] = on or nil
  if not on and NL.twinsOf[n] then -- weg: seine Twinks sind es auch
    for t in pairs(NL.twinsOf[n]) do if NL.twinVia[t] == n then NL.twinVia[t] = nil end end
    NL.twinsOf[n] = nil
  end
  if NL.RefreshProf then NL.RefreshProf() end
  NL.MembersSoon()
  NL.RosterSoon(3)
  return true
end
-- Gildenliste bald neu anfordern (das Spiel nimmt das hoechstens alle paar Sekunden an)
function NL.RosterSoon(delay)
  if NL.rosterDue then return end
  NL.rosterDue = true
  C_Timer.After(delay or 3, function() NL.rosterDue = nil; RequestGuildRoster() end)
end

---------------------------------------------------------------
-- 0.35: Ausruestung fuer die Webapp (Reiter Gilde, Raid-Planer) und /nex ausruestung
--  Jeder liest die eigene Ausruestung: angelegte Items mit Itemlevel, Seltenheit und Verzauberung. NexLoot merkt sie
--  sich account-weit (auch die der Twinks): NexLootDB.myGear[Charakter] = { at = letzte Aenderung, h = Pruefsumme,
--  l = Liste, seen = zuletzt gelesen }. Liste: "Platz:Item:Verzauberung:Itemlevel:Seltenheit[:Zufallswert],..."
--  (Plaetze 1-18 ohne Hemd; Zufallswert = "... des Affen" usw.). Aendert sie sich, geht sie an die Gilde
--  ("GR\tZeit\tTeil/Teile\tListe"); die Pruefsumme steht zusaetzlich in "PI".
--  Offiziere (Recht "Verwaltung") merken sie sich fuer die Companion-App (0.37: alle, fuer die Seite "Mitglieder"):
--    NexLootDB.gear[Name] = { at, h, l, rt = zuletzt bestaetigt }   NexLootDB.gearAt = Zeit der letzten Aenderung
--  Fehlt einem Offizier eine Liste oder ist sie anders, fragt er nach ("GRQ\tName\tName ...").
--  Namen in der Spielsprache des Offiziers: Items wie bei den Rezepten (NexLootDB.rnames "i123"), Verzauberungen
--  in NexLootDB.enames ("e1900" = Text aus dem Tooltip, z. B. "Kreuzfahrer").
---------------------------------------------------------------
NL.GEAR_SLOTS = { 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17, 18 }
-- Plaetze, fuer die es in WoW Forever Verzauberungen gibt (Halskette, Umhang, Brust, Armschiene, Handschuhe, Stiefel,
-- Waffe, Schild bzw. Nebenhand) - nur dort heisst es "keine Verzauberung"
-- Plaetze, die man in WoW Forever verzaubern kann (0.38.1: auch Kopf und Beine; Nebenhand auch ohne Schild/Waffe)
NL.GEAR_ENCH = { [1] = true, [2] = true, [15] = true, [5] = true, [9] = true, [10] = true, [7] = true, [8] = true, [16] = true, [17] = true }
NL.SLOT_LABEL = { [1] = "Kopf", [2] = "Hals", [3] = "Schultern", [15] = "Rücken", [5] = "Brust", [9] = "Handgelenke", [10] = "Hände",
  [6] = "Taille", [7] = "Beine", [8] = "Füße", [11] = "Finger", [12] = "Finger", [13] = "Schmuck", [14] = "Schmuck",
  [16] = "Waffenhand", [17] = "Schildhand", [18] = "Distanz" }
NL.GR_CHUNK = 200      -- Bytes Liste pro Nachricht
NL.GR_RESEND = 60      -- Sekunden: von selbst hoechstens so oft
NL.GR_ASKED_GAP = 30   -- Sekunden: auf Nachfrage (fragen mehrere Offiziere gleichzeitig: einmal reicht)
NL.GR_ASK_EVERY = 600  -- Sekunden: ein Offizier fragt hoechstens so oft nach derselben Liste
NL.grParts, NL.grAsked, NL.grAskList = {}, {}, {}
NL.grSentAt = -100000
local GEAR_TOKEN = "^(%d+):%d+:%d+:%d+:%d+$"
local GEAR_TOKEN_R = "^(%d+):%d+:%d+:%d+:%d+:%-?%d+$"

-- ein Item als "Platz:Item:Verzauberung:Itemlevel:Seltenheit[:Zufallswert]" (aus dem Item-Link)
function NL.GearToken(slot, link, il, q)
  local s = type(link) == "string" and link:match("item:([%-%d:]+)")
  if not s then return nil end
  local f = {}
  for part in (s .. ":"):gmatch("([^:]*):") do f[#f + 1] = part end
  local id = tonumber(f[1])
  if not id or id <= 0 then return nil end
  local ench, rand = math.max(0, math.floor(tonumber(f[2]) or 0)), math.floor(tonumber(f[7]) or 0)
  il = math.max(0, math.min(9999, math.floor(tonumber(il) or 0)))
  q = math.max(0, math.min(9, math.floor(tonumber(q) or 0)))
  local t = format("%d:%d:%d:%d:%d", slot, id, ench, il, q)
  if rand ~= 0 then t = t .. ":" .. rand end
  return t
end
local function ItemLevelOf(link)
  local il
  if GetDetailedItemLevelInfo then
    local ok, v = pcall(GetDetailedItemLevelInfo, link)
    if ok then il = tonumber(Plain(v)) end
  end
  if not il and C_Item and C_Item.GetDetailedItemLevelInfo then
    local ok, v = pcall(C_Item.GetDetailedItemLevelInfo, link)
    if ok then il = tonumber(Plain(v)) end
  end
  if not il and GetInfo then
    local ok, _, _, _, v = pcall(GetInfo, link)
    if ok then il = tonumber(Plain(v)) end
  end
  return il
end
local function QualityOf(slot, link)
  local q
  if GetInventoryItemQuality then
    local ok, v = pcall(GetInventoryItemQuality, "player", slot)
    if ok then q = tonumber(Plain(v)) end
  end
  if not q and GetInfo then
    local ok, _, _, v = pcall(GetInfo, link)
    if ok then q = tonumber(Plain(v)) end
  end
  return q
end
-- eigene Ausruestung: Liste und ob noch etwas fehlt (Itemlevel/Seltenheit kommen manchmal erst etwas spaeter)
function NL.MyGear()
  if not GetInventoryItemLink then return nil end
  local t, unsure = {}, false
  for _, slot in ipairs(NL.GEAR_SLOTS) do
    local ok, link = pcall(GetInventoryItemLink, "player", slot)
    link = ok and Plain(link) or nil
    if type(link) == "string" then
      local il, q = ItemLevelOf(link), QualityOf(slot, link)
      if not il or not q then unsure = true end
      local tok = NL.GearToken(slot, link, il, q)
      if tok then t[#t + 1] = tok end
    end
  end
  return table.concat(t, ","), unsure
end
function NL.MyGearHash()
  local e = NexLootDB and type(NexLootDB.myGear) == "table" and NexLootDB.myGear[ME]
  return type(e) == "table" and type(e.h) == "string" and e.h or ""
end
-- etwas an- oder abgelegt: lesen, wenn eine Weile Ruhe ist (ein ganzes Set wechseln = viele Meldungen)
function NL.GearSoon(delay)
  NL.grTok = (NL.grTok or 0) + 1
  local tok = NL.grTok
  C_Timer.After(delay or 8, function() if tok == NL.grTok then NL.ScanGear() end end)
end
function NL.ScanGear()
  if not (NexLootDB and ME and ME ~= "?") then return false end
  if InCombatLockdown and InCombatLockdown() then NL.GearSoon(15) return false end -- (im Kampf nicht: lieber danach)
  local l, unsure = NL.MyGear()
  if not l or l == "" then return false end
  if unsure and (NL.grRetry or 0) < 3 then
    NL.grRetry = (NL.grRetry or 0) + 1
    NL.GearSoon(10)
    return false
  end
  NL.grRetry = 0
  NexLootDB.myGear = type(NexLootDB.myGear) == "table" and NexLootDB.myGear or {}
  local e = NexLootDB.myGear[ME]
  local changed = not (type(e) == "table" and e.l == l and tonumber(e.at))
  if changed then e = { at = time(), l = l, h = NL.RecipeHash(l) } end
  e.seen = time()
  NexLootDB.myGear[ME] = e
  NL.StoreGear(ME, e.at, e.l) -- (die eigene gleich mit: Offiziere fuer die Webapp, 0.37: alle fuer die Seite "Mitglieder")
  if changed then NL.SendGear() end
  return changed
end
-- an die Gilde; asked = ein Offizier hat nachgefragt (kuerzere Sperre)
function NL.SendGear(asked)
  if not (NexLootDB and ME and ME ~= "?" and IsInGuild and IsInGuild()) then return false end
  local e = type(NexLootDB.myGear) == "table" and NexLootDB.myGear[ME]
  if type(e) ~= "table" or type(e.l) ~= "string" or e.l == "" or not tonumber(e.at) then return false end
  local now = GetTime()
  local since = now - NL.grSentAt
  if since < (asked and NL.GR_ASKED_GAP or NL.GR_RESEND) then
    if NL.grSentH == e.h then return false end -- (eben erst geschickt)
    if not asked then -- (schon wieder geaendert: etwas spaeter, dann den neuesten Stand)
      if not NL.grLater then
        NL.grLater = true
        C_Timer.After(NL.GR_RESEND - since + 1, function() NL.grLater = nil; NL.SendGear() end)
      end
      return false
    end
  end
  NL.grSentAt, NL.grSentH = now, e.h
  local parts, cur = {}, ""
  for tok in e.l:gmatch("[^,]+") do
    if cur ~= "" and #cur + 1 + #tok > NL.GR_CHUNK then parts[#parts + 1] = cur; cur = "" end
    cur = (cur == "") and tok or (cur .. "," .. tok)
  end
  parts[#parts + 1] = cur
  for i, p in ipairs(parts) do Send(format("GR\t%d\t%d/%d\t%s", tonumber(e.at), i, #parts, p), true, "GUILD") end
  return true
end
-- Teil einer Liste empfangen (0.37: alle merken sie sich; tag "R" = von einem Offizier weitergegeben, rt = dessen Stand)
function NL.OnGear(who, at, part, data, tag, rt)
  if not (NexLootDB and who) or who == ME then return end
  local i, n = tostring(part or ""):match("^(%d+)/(%d+)$")
  i, n, at = tonumber(i), tonumber(n), tonumber(at)
  if not (i and n and at and n >= 1 and n <= 8 and i >= 1 and i <= n) then return end
  local now = GetTime()
  for k, p in pairs(NL.grParts) do if now - p.t > 120 then NL.grParts[k] = nil end end -- (unvollstaendige Reste)
  local k = (tag or "") .. who .. "\t" .. at
  local p = NL.grParts[k]
  if not p or p.n ~= n then p = { n = n, got = {}, cnt = 0 }; NL.grParts[k] = p end
  p.t = now
  if p.got[i] == nil then p.got[i] = tostring(data or ""); p.cnt = p.cnt + 1 end
  if p.cnt < p.n then return end
  NL.grParts[k] = nil
  local all = {}
  for j = 1, p.n do if p.got[j] ~= "" then all[#all + 1] = p.got[j] end end
  NL.StoreGear(who, at, table.concat(all, ","), rt)
end
-- eine Liste merken (0.37: alle); rt = wann sie zuletzt stimmte (ohne Angabe: jetzt)
function NL.StoreGear(who, at, list, rt)
  at = tonumber(at)
  if not (who and NexLootDB and at and at > 0 and type(list) == "string") then return false end
  local toks, slots = {}, {}
  for tok in list:gmatch("[^,]+") do
    local s = tonumber(tok:match(GEAR_TOKEN) or tok:match(GEAR_TOKEN_R))
    if s and s >= 1 and s <= 19 and not slots[s] and #toks < 19 then slots[s] = true; toks[#toks + 1] = tok end
  end
  if #toks == 0 then return false end
  local l = table.concat(toks, ",")
  rt = tonumber(rt) or time()
  NexLootDB.gear = type(NexLootDB.gear) == "table" and NexLootDB.gear or {}
  local old = NexLootDB.gear[who]
  if type(old) == "table" then
    if (tonumber(old.at) or 0) > at then return false end -- (aelterer Stand)
    if old.l == l and tonumber(old.at) == at then
      if rt > (tonumber(old.rt) or 0) then old.rt = rt end -- (nichts Neues, aber bestaetigt)
      return false
    end
  end
  NexLootDB.gear[who] = { at = at, h = NL.RecipeHash(l), l = l, rt = rt }
  NexLootDB.gearAt = time()
  NL.QueueGearNames(l)
  NL.MembersSoon()
  return true
end
-- "PI" mit Pruefsumme: stimmt sie, ist die gemerkte Liste bestaetigt - sonst nachfragen
function NL.CheckGearHash(who, gh)
  if not NL.RosterKeeper() or not who or who == ME or type(gh) ~= "string" or not gh:match("^%w+$") then return end
  local e = type(NexLootDB.gear) == "table" and NexLootDB.gear[who] or nil
  if type(e) == "table" and e.h == gh then e.rt = time(); return end
  NL.AskGear(who)
end
-- nachfragen: ein paar Sekunden sammeln, dann alle in einer Nachricht ("GRQ\tName\tName ...")
function NL.AskGear(who)
  local now = GetTime()
  if NL.grAsked[who] and now - NL.grAsked[who] < NL.GR_ASK_EVERY then return end
  NL.grAsked[who] = now
  NL.grAskList[#NL.grAskList + 1] = who
  if NL.grAskDue then return end
  NL.grAskDue = true
  C_Timer.After(3, function()
    NL.grAskDue = nil
    local msg = "GRQ"
    for _, n in ipairs(NL.grAskList) do
      if #msg + 1 + #n > 240 then Send(msg, true, "GUILD"); msg = "GRQ" end
      msg = msg .. "\t" .. n
    end
    if msg ~= "GRQ" then Send(msg, true, "GUILD") end
    wipe(NL.grAskList)
  end)
end
function NL.OnGearAsk(msg)
  for n in tostring(msg or ""):gmatch("\t([^\t]+)") do
    if n == ME then NL.SendGear(true); return end
  end
end

-- Namen (Offiziere, fuer die Webapp): Items wie bei den Rezepten, Verzauberungen aus dem Tooltip des Items
NL.enQueue, NL.enTry = {}, {}
function NL.EnchantNames()
  if NL.RecipeNamesLang then NL.RecipeNamesLang() end -- (andere Spielsprache: auch die Verzauberungen neu)
  NexLootDB.enames = type(NexLootDB.enames) == "table" and NexLootDB.enames or {}
  return NexLootDB.enames
end
function NL.QueueGearNames(l)
  if not (NexLootDB and type(l) == "string") then return end
  local items, en = {}, NL.EnchantNames()
  for tok in l:gmatch("[^,]+") do
    local _, id, ench = tok:match("^(%d+):(%d+):(%d+)")
    if id then
      items["i" .. id] = true
      local k = "e" .. ench
      if ench ~= "0" and not en[k] and not NL.enTry[k] then
        NL.enTry[k] = 0
        NL.enQueue[#NL.enQueue + 1] = { k = k, e = tonumber(ench), i = tonumber(id) }
      end
    end
  end
  if NL.QueueRecipeNames and NL.RosterKeeper() then NL.QueueRecipeNames(items) end -- (Itemnamen fuer die Webapp; die Seite "Mitglieder" fragt das Spiel)
  if #NL.enQueue > 0 and not NL.enTicker then NL.enTicker = C_Timer.NewTicker(0.7, NL.ResolveEnchantNames) end
end
function NL.ResolveEnchantNames()
  local left, done, got = {}, 0, false
  for _, q in ipairs(NL.enQueue) do
    if done < 4 then
      done = done + 1
      local ok, txt = pcall(NL.EnchantText, q.i, q.e)
      if ok and txt then NL.EnchantNames()[q.k] = txt; NL.enTry[q.k] = nil; got = true
      else
        NL.enTry[q.k] = (NL.enTry[q.k] or 0) + 1
        if NL.enTry[q.k] < 10 then left[#left + 1] = q end -- (sonst beim naechsten Login neu)
      end
    else
      left[#left + 1] = q
    end
  end
  NL.enQueue = left
  if #left == 0 and NL.enTicker then NL.enTicker:Cancel(); NL.enTicker = nil end
  if got then NL.MembersSoon() end
end
-- Zeilen eines Item-Tooltips: ohne Fenster, wo das Spiel das kann, sonst ein unsichtbarer Tooltip
local function TipLines(link)
  if C_TooltipInfo and C_TooltipInfo.GetHyperlink then
    local ok, d = pcall(C_TooltipInfo.GetHyperlink, link)
    if ok and type(d) == "table" and type(d.lines) == "table" then
      local out = {}
      for _, ln in ipairs(d.lines) do
        if type(ln) == "table" and type(ln.leftText) == "string" and ln.leftText ~= "" then out[#out + 1] = { t = ln.leftText, ty = ln.type } end
      end
      return out
    end
  end
  if not NL.scanTip then
    local ok, f = pcall(CreateFrame, "GameTooltip", "NexLootScanTip", nil, "GameTooltipTemplate")
    if not ok or not f then return nil end
    NL.scanTip = f
  end
  local tip = NL.scanTip
  tip:SetOwner(WorldFrame, "ANCHOR_NONE")
  tip:ClearLines()
  if not pcall(tip.SetHyperlink, tip, link) then return nil end
  local out = {}
  for i = 1, (tonumber(tip:NumLines()) or 0) do
    local fs = _G["NexLootScanTipTextLeft" .. i]
    local s = fs and fs.GetText and fs:GetText()
    if type(s) == "string" and s ~= "" then out[#out + 1] = { t = s } end
  end
  tip:Hide()
  return out
end
function NL.EnchantClean(s)
  s = strtrim((tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "")))
  if type(ENCHANTED_TOOLTIP_LINE) == "string" then -- (neuere Spielversionen: "Verzaubert: ...")
    local x = s:match(SysPattern(ENCHANTED_TOOLTIP_LINE))
    if x and x ~= "" then s = strtrim(x) end
  end
  if s == "" then return nil end
  return NL.Utf8Cut(s, 80)
end
-- Text einer Verzauberung: die Zeile, die das Item mit Verzauberung mehr hat als ohne
function NL.EnchantText(item, ench)
  item, ench = tonumber(item), tonumber(ench)
  if not (item and ench and ench > 0) then return nil end
  if GetInfo and not GetInfo(item) then
    if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, item) end
    return nil
  end
  local a = TipLines("item:" .. item .. ":" .. ench)
  if not a or #a == 0 then return nil end
  local et = Enum and Enum.TooltipDataLineType and Enum.TooltipDataLineType.ItemEnchantmentPermanent
  if et then for _, x in ipairs(a) do if x.ty == et then return NL.EnchantClean(x.t) end end end
  local b = TipLines("item:" .. item)
  if not b or #b == 0 then return nil end
  local cnt = {}
  for _, x in ipairs(b) do cnt[x.t] = (cnt[x.t] or 0) + 1 end
  for _, x in ipairs(a) do
    if (cnt[x.t] or 0) > 0 then cnt[x.t] = cnt[x.t] - 1 else return NL.EnchantClean(x.t) end
  end
end

-- nach dem Einloggen: eigene Ausruestung lesen, die der eigenen Twinks mitnehmen und fehlende Namen holen (0.37: alle)
function NL.GearAfterLogin()
  if not NexLootDB then return end
  NL.ScanGear()
  for who, e in pairs(type(NexLootDB.myGear) == "table" and NexLootDB.myGear or {}) do
    if who ~= ME and NL.rankOf[who] ~= nil and type(e) == "table" and type(e.l) == "string" and tonumber(e.at) then
      NL.StoreGear(who, tonumber(e.at), e.l, tonumber(e.seen) or tonumber(e.at))
    end
  end
  for _, e in pairs(type(NexLootDB.gear) == "table" and NexLootDB.gear or {}) do
    if type(e) == "table" then NL.QueueGearNames(e.l) end
  end
end

-- /nex ausruestung: die eigene pruefen
function NL.GearCheckText(l)
  local sum, n, miss = 0, 0, {}
  for tok in tostring(l or ""):gmatch("[^,]+") do
    local s, id, ench, il = tok:match("^(%d+):(%d+):(%d+):(%d+)")
    s, il = tonumber(s), tonumber(il)
    if il and il > 0 then sum, n = sum + il, n + 1 end
    if s and ench == "0" and NL.GearNeedsEnchant(s, tonumber(id)) then miss[#miss + 1] = T(NL.SLOT_LABEL[s] or "?") end
  end
  local avg = n > 0 and math.floor(sum / n + 0.5) or 0
  return T("Deine Ausrüstung: Ø Itemlevel %d · %s", avg, #miss == 0 and T("alles verzaubert") or T("ohne Verzauberung: %s", table.concat(miss, ", "))), #miss, avg
end
NL.SLASH = NL.SLASH or {}
NL.SLASH["ausruestung"] = function()
  local l = NL.MyGear()
  if not l or l == "" then say("Keine Ausrüstung gefunden.") return end
  say((NL.GearCheckText(l)))
  say("Sie steht auch in der Webapp (Reiter Gilde und Raid-Planer).")
  NL.ScanGear()
end
NL.SLASH["ausrüstung"], NL.SLASH["gear"], NL.SLASH["equipment"] = NL.SLASH["ausruestung"], NL.SLASH["ausruestung"], NL.SLASH["ausruestung"]

---------------------------------------------------------------
-- 0.37: Seite "Mitglieder" fuer alle. Infos ("PI") und Ausruestung ("GR") merken sich jetzt alle, nicht nur Offiziere.
--  Was einem fehlt (z. B. von allen, die gerade offline sind), schickt ein Offizier. Damit nur das Noetige unterwegs
--  ist, kommt jedes Gildenmitglied nach seinem Namen in eines von 32 Faechern; verglichen wird je Fach eine
--  Pruefsumme (Infos: Rolle, Talente, Berufe - Ausruestung: Pruefsumme der Liste):
--   "GIQ\tKennung\tInfos (32 x 3)\tAusruestung (32 x 3)\tda seit (Sek.)"  die Seite "Mitglieder" fragt
--   "GIR\tKennung\tName^Alter^Rolle^Talente^Baum^Berufe\t..."            ein Offizier: Infos (Alter in Sekunden;
--                                                                         ohne Eintrag = alles schon bekannt)
--   "GRR\tKennung\tName\tZeit\tAlter\tTeil/Teile\tListe"                 ein Offizier: Ausruestung (Alter: zuletzt bestaetigt)
--  Angenommen wird das nur von Offizieren (Recht "Verwaltung"); alle in der Gilde merken es sich. Sind mehrere
--  Offiziere online, schickt der alphabetisch erste (die anderen sehen das und lassen es). Antwortet keiner: "PIQ" (alle,
--  die online sind, nennen ihre Infos); die Ausruestung fragt die Seite beim Anklicken direkt ("GRQ").
--  Offiziere fragen einmal nach dem Einloggen die anderen Offiziere - so gleichen sich ihre Daten mit der Zeit an.
---------------------------------------------------------------
NL.GI_BUCKETS = 32
NL.GI_ASK_EVERY = 120   -- Sekunden: hoechstens so oft fragt die Seite "Mitglieder" die Offiziere
NL.GI_WAIT = 10         -- Sekunden: so lange zeigt die Seite "fragt die Offiziere …" (danach: "PIQ", falls keiner antwortet)
NL.GI_RESEND = 60       -- Sekunden: ein unveraendertes Fach nicht nochmal an jemanden, der beim letzten Mal schon online war
NL.GI_MAX = 250         -- Bytes pro Nachricht "GIR"
NL.GR_RELAY_CHUNK = 160 -- Bytes Liste pro Nachricht "GRR" (der Kopf mit Name und Zeiten ist laenger als bei "GR")
NL.giSentI, NL.giSentG = {}, {} -- [Fach] = { t = wann geschickt, h = Pruefsumme damals (nil: von einem anderen Offizier) }
NL.giAskedAt = -100000
NL.giSince = GetTime() -- (seit wann laeuft NexLoot: was davor geschickt wurde, hat dieser Client nicht gehoert)

local function Djb(s)
  local h = 5381
  for i = 1, #s do h = (h * 33 + s:byte(i)) % 2147483647 end
  return h
end
local B36 = "0123456789abcdefghijklmnopqrstuvwxyz"
local function Base36x3(h)
  h = h % 46656
  local a, b, c = math.floor(h / 1296), math.floor(h / 36) % 36, h % 36
  return B36:sub(a + 1, a + 1) .. B36:sub(b + 1, b + 1) .. B36:sub(c + 1, c + 1)
end
function NL.GIBucket(who) return Djb(tostring(who)) % NL.GI_BUCKETS + 1 end
local function Clean(s, n) return NL.Utf8Cut((tostring(s or ""):gsub("[%^\t\n|]", " ")), n) end
-- Infos als Zeile (bei allen gleich, daraus wird die Pruefsumme): "Rolle^Talente^Baum^ALC:300,BS:137"
function NL.InfoLine(e)
  local pr, p = {}, type(e.p) == "table" and e.p or {}
  for _, k in ipairs(PROF_ORDER) do
    local v = tonumber(p[k])
    if v then pr[#pr + 1] = k .. ":" .. math.floor(v) end
  end
  local ro = (e.ro == "T" or e.ro == "H" or e.ro == "D") and e.ro or ""
  local t = (type(e.t) == "string" and e.t:match("^%d+/%d+")) and Clean(e.t, 20) or ""
  return ro .. "^" .. t .. "^" .. Clean(e.sp, 30) .. "^" .. table.concat(pr, ",")
end
-- Pruefsummen je Fach (nur, wer in der Gilde ist): Infos und Ausruestung, je 3 Zeichen ("---" = leer).
-- Summe statt Reihenfolge: haengt nicht davon ab, wie das Spiel Namen sortiert.
function NL.InfoDigest()
  local si, sg = {}, {}
  for who, e in pairs(type(NexLootDB.minfo) == "table" and NexLootDB.minfo or {}) do
    if type(e) == "table" and NL.rankOf[who] ~= nil then
      local b = NL.GIBucket(who)
      si[b] = ((si[b] or 0) + Djb(who .. "^" .. NL.InfoLine(e))) % 2147483647
    end
  end
  for who, e in pairs(type(NexLootDB.gear) == "table" and NexLootDB.gear or {}) do
    if type(e) == "table" and type(e.h) == "string" and NL.rankOf[who] ~= nil then
      local b = NL.GIBucket(who)
      sg[b] = ((sg[b] or 0) + Djb(who .. "^" .. e.h)) % 2147483647
    end
  end
  local di, dg = {}, {}
  for b = 1, NL.GI_BUCKETS do
    di[b] = si[b] and Base36x3(si[b]) or "---"
    dg[b] = sg[b] and Base36x3(sg[b]) or "---"
  end
  return di, dg
end

-- die Seite "Mitglieder" fragt die Offiziere; force = ohne Sperre, officer = ein Offizier fragt die anderen (nach dem Einloggen)
NL.giPull = nil
function NL.PullMembers(force, officer)
  if not (NexLootDB and IsInGuild and IsInGuild()) or not ME or ME == "?" or not next(NL.rankOf) then return false end
  if NL.RosterKeeper() ~= (officer == true) or session.host then return false end -- (waehrend einer Session antworten die Offiziere nicht)
  local now = GetTime()
  if not force and now - NL.giAskedAt < NL.GI_ASK_EVERY then return false end
  NL.giAskedAt = now
  local _, profs, t, sp = NL.InfoMsg() -- (die eigenen Infos aktuell, sonst schickt der Offizier sie zurueck)
  NL.StoreInfo(ME, NL.MyRole(), t, sp, profs)
  local di, dg = NL.InfoDigest()
  local id = tostring(math.random(100000, 999999))
  local pull = { id = id, at = now, got = 0 }
  NL.giPull = pull
  Send("GIQ\t" .. id .. "\t" .. table.concat(di) .. "\t" .. table.concat(dg) .. "\t" .. math.floor(now - NL.giSince), true, "GUILD")
  C_Timer.After(NL.GI_WAIT, function()
    if pull.got == 0 then NL.AskOnlineInfo() end -- (kein Offizier mit NexLoot ab 0.37 online)
    NL.MembersSoon()
  end)
  NL.MembersSoon()
  return true
end
function NL.MembersBusy()
  local p = NL.giPull
  return p ~= nil and p.got == 0 and GetTime() - p.at < NL.GI_WAIT
end
-- ohne Antwort: wer online ist und noch keine Infos hat - einmal pro Login alle fragen ("PIQ")
function NL.AskOnlineInfo()
  if NL.piqAsked or not NexLootDB or NL.RosterKeeper() or session.host then return false end
  local mi = type(NexLootDB.minfo) == "table" and NexLootDB.minfo or {}
  for who in pairs(NL.guildOnline) do
    if who ~= ME and type(mi[who]) ~= "table" then
      NL.piqAsked = true
      Send("PIQ", true, "GUILD")
      return true
    end
  end
  return false
end

-- Offizier: Faecher, die beim Fragenden anders aussehen, gleich schicken (mehrere Anfragen kurz nacheinander: eine Antwort).
-- Nicht nochmal, was gerade erst geschickt wurde, als der Fragende schon online war (kommt noch an bzw. hilft nicht).
NL.giJob = nil
function NL.OnInfoQuery(who, reqid, di, dg, up)
  if who == ME or not NL.RosterKeeper() or session.host or type(reqid) ~= "string" or reqid == "" or not next(NL.rankOf) then return end
  local mi, mg = NL.InfoDigest()
  local now = GetTime()
  local since = now - (tonumber(up) or 0) -- (seit da hoert der Fragende mit)
  local function Fresh(x, h) return x ~= nil and (x.h == nil or x.h == h) and x.t > since and now - x.t < NL.GI_RESEND end
  local job = NL.giJob or { info = {}, gear = {}, ids = {}, id = reqid }
  di, dg = tostring(di or ""), tostring(dg or "")
  for b = 1, NL.GI_BUCKETS do
    if mi[b] ~= "---" and mi[b] ~= di:sub(b * 3 - 2, b * 3) and not Fresh(NL.giSentI[b], mi[b]) then job.info[b] = true end
    if mg[b] ~= "---" and mg[b] ~= dg:sub(b * 3 - 2, b * 3) and not Fresh(NL.giSentG[b], mg[b]) then job.gear[b] = true end
  end
  job.ids[reqid] = true
  if NL.giJob then return end
  NL.giJob = job
  C_Timer.After(NL.RelayDelay(), function() NL.RunInfoRelay(job) end)
end
-- Wartezeit vor der Antwort: der alphabetisch erste Offizier, der online ist, nach 1-2 s, der zweite nach 3,5-4,5 s ...
-- (die anderen sehen die erste Antwort und lassen es)
function NL.RelayDelay()
  local list = {}
  for n in pairs(officers) do if n == ME or NL.guildOnline[n] then list[#list + 1] = n end end
  table.sort(list)
  local pos = 1
  for i, n in ipairs(list) do if n == ME then pos = i end end
  return 1 + (math.min(pos, 5) - 1) * 2.5 + math.random()
end
function NL.RunInfoRelay(job)
  if NL.giJob == job then NL.giJob = nil end
  if job.cancel or session.host or not NL.RosterKeeper() then return end
  local now, tnow, head = GetTime(), time(), "GIR\t" .. job.id
  local msg, sent = head, false
  local mi = type(NexLootDB.minfo) == "table" and NexLootDB.minfo or {}
  local names = {}
  for who, e in pairs(mi) do if type(e) == "table" and NL.rankOf[who] ~= nil and job.info[NL.GIBucket(who)] then names[#names + 1] = who end end
  table.sort(names)
  for _, who in ipairs(names) do
    local e = mi[who]
    local ent = who .. "^" .. math.max(0, math.floor(tnow - (tonumber(e.ia) or tnow))) .. "^" .. NL.InfoLine(e)
    if #head + 1 + #ent <= NL.GI_MAX then
      if #msg + 1 + #ent > NL.GI_MAX then Send(msg, true, "GUILD"); sent = true; msg = head end
      msg = msg .. "\t" .. ent
    end
  end
  local hi, hg = NL.InfoDigest()
  for b in pairs(job.info) do NL.giSentI[b] = { t = now, h = hi[b] } end
  local gr = type(NexLootDB.gear) == "table" and NexLootDB.gear or {}
  names = {}
  for who, e in pairs(gr) do
    if type(e) == "table" and type(e.l) == "string" and e.l ~= "" and tonumber(e.at) and NL.rankOf[who] ~= nil and job.gear[NL.GIBucket(who)] then names[#names + 1] = who end
  end
  table.sort(names)
  if msg ~= head or (not sent and #names == 0) then Send(msg, true, "GUILD") end -- (nichts Neues: leere Antwort - der Fragende weiss, dass einer da ist)
  for _, who in ipairs(names) do
    local e = gr[who]
    local age = math.max(0, math.floor(tnow - (tonumber(e.rt) or tonumber(e.at))))
    local parts, cur = {}, ""
    for tok in e.l:gmatch("[^,]+") do
      if cur ~= "" and #cur + 1 + #tok > NL.GR_RELAY_CHUNK then parts[#parts + 1] = cur; cur = "" end
      cur = (cur == "") and tok or (cur .. "," .. tok)
    end
    if cur ~= "" then parts[#parts + 1] = cur end
    for i, p in ipairs(parts) do
      Send(format("GRR\t%s\t%s\t%d\t%d\t%d/%d\t%s", job.id, who, tonumber(e.at), age, i, #parts, p), true, "GUILD")
    end
  end
  for b in pairs(job.gear) do NL.giSentG[b] = { t = now, h = hg[b] } end
end
-- Antwort eines Offiziers gesehen: ein anderer Offizier antwortet schon (selbst nichts schicken) bzw. die eigene Frage
-- ist angekommen (auch wenn er sie mit einer anderen zusammen beantwortet)
local function RelaySeen(from, reqid)
  if from == ME or not CanEditDB(from) then return false end
  local job = NL.giJob
  if job and reqid and job.ids[reqid] then job.cancel = true; NL.giJob = nil end
  local p = NL.giPull
  if p and (p.id == reqid or GetTime() - p.at < NL.GI_WAIT) then p.got = p.got + 1 end
  return true
end
function NL.OnInfoRelay(from, msg)
  local f = { strsplit("\t", msg) }
  if not RelaySeen(from, f[2]) or not NexLootDB then return end
  local tnow, now, n = time(), GetTime(), 0
  NexLootDB.minfo = type(NexLootDB.minfo) == "table" and NexLootDB.minfo or {}
  for i = 3, #f do
    local who, age, ro, t, sp, pr = strsplit("^", f[i])
    age = tonumber(age)
    if type(who) == "string" and who ~= "" and #who <= 48 and who ~= ME and age and pr then
      NL.giSentI[NL.GIBucket(who)] = { t = now } -- (ein anderer Offizier hat dieses Fach gerade geschickt)
      local ia = tnow - age
      local old = NexLootDB.minfo[who]
      if not (type(old) == "table" and (tonumber(old.ia) or 0) >= ia) then
        local p = {}
        for k, v in pr:gmatch("([A-Z][A-Z][A-Z]?):(%d+)") do p[k] = tonumber(v) end
        NL.StoreInfo(who, ro, t, sp, p, ia)
        n = n + 1
      end
    end
  end
  if n > 0 then NL.MembersSoon() end
end
function NL.OnGearRelay(from, reqid, owner, at, age, part, data)
  if not RelaySeen(from, reqid) or type(owner) ~= "string" or owner == "" or owner == ME or #owner > 48 then return end
  NL.giSentG[NL.GIBucket(owner)] = { t = GetTime() }
  age = tonumber(age)
  NL.OnGear(owner, at, part, data, "R", age and (time() - age) or nil)
end

-- Ehemalige (und Spieler anderer Gilden, z. B. von Twinks) nach 90 Tagen vergessen - Offiziere machen das in SnapRoster
function NL.PruneMemberData()
  if not (NexLootDB and next(NL.rankOf)) or NL.RosterKeeper() then return end
  local old = time() - NL.MINFO_DAYS * 86400
  for _, k in ipairs({ "minfo", "gear" }) do
    local t = NexLootDB[k]
    if type(t) == "table" then
      for who, e in pairs(t) do
        if who ~= ME and NL.rankOf[who] == nil and (type(e) ~= "table" or (tonumber(e.ia) or tonumber(e.rt) or tonumber(e.at) or 0) < old) then t[who] = nil end
      end
    end
  end
end

-- Muster fuer "%s ist der Gilde beigetreten." (Text des Spiels, in jeder Sprache)
function NL.JoinPattern()
  if NL.joinPat then return NL.joinPat end
  local f = type(ERR_GUILD_JOIN_S) == "string" and ERR_GUILD_JOIN_S or "%s has joined the guild."
  NL.joinPat = "^" .. f:gsub("[%^%$%(%)%.%[%]%*%+%-%?%%]", "%%%0"):gsub("%%%%s", "(.+)") .. "$"
  return NL.joinPat
end

function NL.OnSystemMsg(text)
  text = Plain(text)
  if type(text) ~= "string" or not NexLootDB then return end
  if NL.inv then NL.OnInviteSys(text) end -- 0.30: Einladen aus dem Raid-Setup ("Spieler nicht gefunden")
  if NL.OnOnlineMsg(text) then return end -- 0.34
  local who = text:match(NL.JoinPattern())
  if not who then return end
  who = who:match("|Hplayer:([^|:]+)") or who
  who = who:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("[%[%]]", "")
  local name = Canon(who)
  if name and name ~= "" and name ~= ME then NL.OnJoin(name) end
end

-- voller Name aus der Gildenliste (falls das Spiel nur den Vornamen nennt)
function NL.FullMemberName(name)
  if name:find(" ", 1, true) or not (GetNumGuildMembers and GetGuildRosterInfo) then return name end
  local hit
  for i = 1, (tonumber((GetNumGuildMembers())) or 0) do
    local n = Canon((GetGuildRosterInfo(i)))
    if n and n:match("^(%S+)") == name then
      if hit then return name end
      hit = n
    end
  end
  return hit or name
end

-- Anmeldungen fuer eine Willkommensnachricht (Schluessel = Name wie im Hinweis des Spiels; nach 2 Minuten vergessen)
local function Claim(name)
  local c = NL.wClaims[name]
  if c and GetTime() - c.at > 120 then c = nil end
  if not c then c = { by = {}, at = GetTime() }; NL.wClaims[name] = c end
  return c
end
local function WelcomedRecently(name)
  local last = tonumber(NexLootDB.welcomed[name])
  return last ~= nil and time() - last < NL.WELCOME_DAYS * 86400
end
function NL.OnJoin(name)
  RequestGuildRoster()
  if not (NL.WelcomeOn() and CanEditDB(ME)) or TEST.on then return end
  NexLootDB.welcomed = NexLootDB.welcomed or {}
  if WelcomedRecently(name) or WelcomedRecently(NL.FullMemberName(name)) then return end
  local c = Claim(name)
  if c.sent or c.mine then return end
  c.by[ME], c.mine = true, true
  Send("WQ\t" .. name, nil, "GUILD")
  C_Timer.After(6, function() NL.WelcomeDecide(name) end)
end
-- ein Offizier meldet sich fuer die Willkommensnachricht an name
function NL.OnWelcomeClaim(who, name)
  name = Canon(name)
  if not (who and name and NexLootDB) then return end
  Claim(name).by[who] = true
  if who ~= ME then
    NexLootDB.welcomed = NexLootDB.welcomed or {}
    NexLootDB.welcomed[name] = NexLootDB.welcomed[name] or time()
  end
end
function NL.WelcomeDecide(name)
  local c = NL.wClaims[name]
  if not c or c.sent then return end
  local list = {}
  for n in pairs(c.by) do list[#list + 1] = n end
  table.sort(list)
  local target = NL.FullMemberName(name)
  NexLootDB.welcomed = NexLootDB.welcomed or {}
  NexLootDB.welcomed[name], NexLootDB.welcomed[target] = time(), time()
  c.sent = true
  if list[1] ~= ME then return end
  for _, line in ipairs(NL.WelcomeLines(target)) do NL.Whisper(target, line, true) end
  say(T("Willkommensnachricht an %s geschickt.", ColorName(target)))
end

-- beim Laden: alte Eintraege aufraeumen
function NL.InitGuild()
  local now = time()
  if type(NexLootDB.welcomed) == "table" then
    for n, t in pairs(NexLootDB.welcomed) do
      if type(t) ~= "number" or now - t > 2 * NL.WELCOME_DAYS * 86400 then NexLootDB.welcomed[n] = nil end
    end
  end
  NexLootDB.roles = nil -- 0.56.1: die Rolle kommt aus dem Spec (fruehere eigene Angaben weg)
  if type(NexLootDB.minfo) == "table" then -- 0.56.1: gemerkte Rollen der anderen aus deren Talenten (Angaben aelterer Versionen)
    for who, e in pairs(NexLootDB.minfo) do
      if type(e) == "table" then e.ro = NL.InfoSpecRole(who, e.t) or e.ro end
    end
  end
  if NexLootDB.joined ~= nil and type(NexLootDB.joined) ~= "table" then NexLootDB.joined = nil end -- 0.50
  if type(NexLootDB.joinQ) == "table" and next(NexLootDB.joinQ) then NL.FlushJoinsSoon(45) -- beim Ausloggen erkannt
  else NexLootDB.joinQ = nil end
end

-- Fenster: Willkommensnachricht einrichten (Optionen -> Willkommensnachricht -> Text ...)
do
  local d = Window("NexLootWelcomeFrame", 460, 320, "NexLoot - Willkommensnachricht")
  d:SetPoint("CENTER", 0, 60)
  d:SetFrameStrata("FULLSCREEN_DIALOG")
  NL.welcomeWin = d
  local u = {}
  d.ui = u
  local function Small(font, x, y, width)
    local f = d:CreateFontString(nil, "OVERLAY", font)
    f:SetPoint("TOPLEFT", x, y)
    f:SetWidth(width)
    f:SetJustifyH("LEFT")
    return f
  end
  u.intro = Small("GameFontHighlightSmall", 14, -42, 432)
  NL.SetT(u.intro, "Wer neu in die Gilde kommt, bekommt einmal diese Flüsternachricht - von dir oder einem anderen Offizier, der sie eingeschaltet hat (nie doppelt).")
  local function Box(y, max)
    local e = NL.EditBox(d, 314, 22, "GameFontHighlightSmall", max)
    e:SetPoint("TOPLEFT", 132, y)
    e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    e:SetScript("OnTextChanged", function() if NL.WelcomePreview then NL.WelcomePreview() end end)
    return e
  end
  u.l1 = NL.Label(d, "GameFontNormal", "Discord-Link:", "TOPLEFT", 14, -88)
  u.discord = Box(-84, 120)
  u.l2 = NL.Label(d, "GameFontNormal", "Webapp-Link:", "TOPLEFT", 14, -120)
  u.web = Box(-116, 120)
  u.l3 = NL.Label(d, "GameFontNormal", "Text:", "TOPLEFT", 14, -152)
  u.text = Box(-148, 500)
  u.hint = Small("GameFontDisableSmall", 132, -176, 314)
  NL.SetT(u.hint, "Platzhalter: {name} = Vorname, {gilde}, {discord}, {webapp}. Teile mit leerem Link (getrennt mit ·) fallen weg.")
  u.l4 = NL.Label(d, "GameFontNormal", "Vorschau:", "TOPLEFT", 14, -206)
  u.pv = Small("GameFontHighlightSmall", 132, -206, 314)
  u.pvN = Small("GameFontDisableSmall", 14, -222, 110)
  u.save = FlatButton(d, "Speichern", 100, 24)
  u.save:SetPoint("BOTTOMRIGHT", -14, 12)
  u.save.active = true
  u.save:Paint()
  u.no = FlatButton(d, "Abbrechen", 90, 24)
  u.no:SetPoint("RIGHT", u.save, "LEFT", -6, 0)
  u.no:SetScript("OnClick", function() d:Hide() end)
  u.test = FlatButton(d, "An mich schicken", 128, 24)
  u.test:SetPoint("BOTTOMLEFT", 14, 12)
  u.def = FlatButton(d, "Standardtext", 100, 24)
  u.def:SetPoint("LEFT", u.test, "RIGHT", 6, 0)
  local function Fields()
    local txt = strtrim(u.text:GetText() or "")
    if txt == NL.WelcomeDefault() then txt = "" end -- Standardtext nicht speichern (folgt der Sprache)
    return { discord = strtrim(u.discord:GetText() or ""), web = strtrim(u.web:GetText() or ""), text = txt }
  end
  function NL.WelcomePreview()
    if not d:IsShown() then return end
    local lines = NL.WelcomeLines(ME, Fields())
    u.pv:SetText(table.concat(lines, "\n\n"))
    if #lines > 1 then NL.SetT(u.pvN, "(%d Nachrichten)", #lines) else NL.SetT(u.pvN, "(1 Nachricht)") end
  end
  u.def:SetScript("OnClick", function() u.text:SetText(NL.WelcomeDefault()); NL.WelcomePreview() end)
  u.test:SetScript("OnClick", function()
    for _, line in ipairs(NL.WelcomeLines(ME, Fields())) do NL.Whisper(ME, line, true) end
  end)
  u.save:SetScript("OnClick", function()
    local f, cfg = Fields(), NL.WelcomeCfg()
    cfg.discord = f.discord ~= "" and f.discord or nil
    cfg.web = f.web ~= "" and f.web or nil
    cfg.text = f.text ~= "" and f.text or nil
    d:Hide()
    say(cfg.on and "Willkommensnachricht gespeichert - ist eingeschaltet." or "Willkommensnachricht gespeichert - einschalten in den Optionen.")
    if NL.RefreshOptions then NL.RefreshOptions() end
  end)
  function NL.ShowWelcome()
    if not CanEditDB(ME) then say("Die Willkommensnachricht richten Offiziere ein.") return end
    local cfg = NL.WelcomeCfg()
    u.discord:SetText(cfg.discord or "")
    u.web:SetText(cfg.web or "")
    u.text:SetText((type(cfg.text) == "string" and cfg.text ~= "") and cfg.text or NL.WelcomeDefault())
    NL.ShowNextTo(d, NL.main)
    NL.WelcomePreview()
  end
end

---------------------------------------------------------------
-- 0.37: Seite "Mitglieder" im Hauptfenster (fuer alle) - die Gildenliste wie in der Webapp: Level, Rolle, Berufe,
--  Ø Itemlevel, online. Rechts der gewaehlte Charakter: Berufe, Talente und die Ausruestung mit Verzauberungen.
--  Daten: Gildenliste des Spiels, NexLootDB.minfo (Infos) und NexLootDB.gear (Ausruestung), eigene Charaktere frisch.
--  Gemerkt wird nur die Sortierung: NexLootDB.memView = { sort = Spalte, rev = umgekehrt }
---------------------------------------------------------------
NL.PRIMARY_PROFS = { ALC = true, BS = true, ENC = true, ENG = true, HER = true, LW = true, MIN = true, SKI = true, TAI = true }
NL.SECONDARY_PROFS = { "COO", "FA", "FIS" }
NL.ROLE_HEX = { T = "79a8ff", H = "62d36e", D = "ff8a7a" }
-- Klassensymbole (Interface\WorldStateFrame\Icons-Classes), falls das Spiel CLASS_ICON_TCOORDS nicht kennt
NL.CLASS_TC = { WARRIOR = { 0, 0.25, 0, 0.25 }, MAGE = { 0.25, 0.49609375, 0, 0.25 }, ROGUE = { 0.49609375, 0.7421875, 0, 0.25 },
  DRUID = { 0.7421875, 0.98828125, 0, 0.25 }, HUNTER = { 0, 0.25, 0.25, 0.5 }, SHAMAN = { 0.25, 0.49609375, 0.25, 0.5 },
  PRIEST = { 0.49609375, 0.7421875, 0.25, 0.5 }, WARLOCK = { 0.7421875, 0.98828125, 0.25, 0.5 }, PALADIN = { 0, 0.25, 0.5, 0.75 } }
-- leere Plaetze wie im Charakterfenster (Interface\Paperdoll\UI-PaperDoll-Slot-...)
NL.SLOT_TEX = { [1] = "Head", [2] = "Neck", [3] = "Shoulder", [15] = "Chest", [5] = "Chest", [9] = "Wrists", [10] = "Hands",
  [6] = "Waist", [7] = "Legs", [8] = "Feet", [11] = "Finger", [12] = "Finger", [13] = "Trinket", [14] = "Trinket",
  [16] = "MainHand", [17] = "SecondaryHand", [18] = "Ranged" }
NL.GEAR_LEFT, NL.GEAR_RIGHT = { 1, 2, 3, 15, 5, 9, 10 }, { 6, 7, 8, 11, 12, 13, 14 }

-- wie lange her; hours = nur volle Stunden bekannt (zuletzt online laut Gildenliste)
function NL.AgoText(sec, hours)
  sec = math.max(0, tonumber(sec) or 0)
  if hours and sec < 3600 then return T("vor <1 Std.") end
  if sec < 60 then return T("gerade eben") end
  if sec < 3600 then return T("vor %d Min.", math.floor(sec / 60)) end
  if sec < 86400 then return T("vor %d Std.", math.floor(sec / 3600)) end
  if sec < 45 * 86400 then return T("vor %d Tg.", math.floor(sec / 86400)) end
  return T("vor %d Mon.", math.floor(sec / (30 * 86400)))
end
function NL.ClassHex(c)
  local x = c and RAID_CLASS_COLORS and RAID_CLASS_COLORS[c]
  if not x then return "|cffe9e6f0" end
  return format("|cff%02x%02x%02x", x.r * 255, x.g * 255, x.b * 255)
end
-- Ausruestung: Liste -> { [Platz] = { s, id, e = Verzauberung, il, q, r = Zufallswert } }
function NL.ParseGear(l)
  local t = {}
  for tok in tostring(l or ""):gmatch("[^,]+") do
    local s, id, e, il, q, r = tok:match("^(%d+):(%d+):(%d+):(%d+):(%d+):?(%-?%d*)$")
    s = tonumber(s)
    if s and not t[s] then t[s] = { s = s, id = tonumber(id), e = tonumber(e) or 0, il = tonumber(il) or 0, q = tonumber(q) or 1, r = tonumber(r) } end
  end
  return t
end
-- Fehlt hier eine Verzauberung? (0.38.1: in WoW Forever lassen sich auch Nebenhand-Gegenstaende verzaubern -
-- die Ausnahme aus 0.37 ist weg; id bleibt fuer spaetere Ausnahmen)
function NL.GearNeedsEnchant(s, id)
  return NL.GEAR_ENCH[s] == true
end
-- Ø Itemlevel (ohne Itemlevel 0), Anzahl ohne Verzauberung, Tabelle der Plaetze
function NL.GearSummary(l)
  local g = NL.ParseGear(l)
  local sum, n, miss = 0, 0, 0
  for s, x in pairs(g) do
    if x.il > 0 then sum, n = sum + x.il, n + 1 end
    if x.e == 0 and NL.GearNeedsEnchant(s, x.id) then miss = miss + 1 end
  end
  return (n > 0) and math.floor(sum / n + 0.5) or nil, miss, g
end
function NL.GearItemString(x) return format("item:%d:%d:0:0:0:0:%d", x.id, x.e or 0, x.r or 0) end
function NL.ItemIcon(id)
  local t
  if C_Item and C_Item.GetItemIconByID then local ok, v = pcall(C_Item.GetItemIconByID, id); if ok then t = Plain(v) end end
  if not t and GetItemIcon then local ok, v = pcall(GetItemIcon, id); if ok then t = Plain(v) end end
  return t or NL.ICON_UNKNOWN or "Interface\\Icons\\INV_Misc_QuestionMark"
end
-- Infos eines Mitglieds (der eigene Charakter frisch aus dem Spiel)
function NL.MemberInfo(who)
  local e = NexLootDB and type(NexLootDB.minfo) == "table" and NexLootDB.minfo[who]
  e = type(e) == "table" and e or nil
  if who ~= ME then return e end
  local t, sp = NL.MyTalents()
  local p = NL.MyProfs()
  if not next(p) and e and type(e.p) == "table" then p = e.p end
  return { ro = NL.MyRole(), t = t or (e and e.t), sp = sp or (e and e.sp), p = p, ia = time() }
end
-- Ausruestung: die neueste aus NexLootDB.gear (alle) und NexLootDB.myGear (eigene Charaktere)
function NL.MemberGear(who)
  local a = NexLootDB and type(NexLootDB.gear) == "table" and NexLootDB.gear[who]
  local b = NexLootDB and type(NexLootDB.myGear) == "table" and NexLootDB.myGear[who]
  a = (type(a) == "table" and type(a.l) == "string" and a.l ~= "") and a or nil
  b = (type(b) == "table" and type(b.l) == "string" and b.l ~= "") and b or nil
  if b and (not a or (tonumber(b.at) or 0) >= (tonumber(a.at) or 0)) then return { l = b.l, at = b.at, rt = b.seen or b.at, own = true } end
  return a
end
function NL.MemberRole(info, class)
  local r = info and NL.SpecRole(class, info.t) -- 0.56.1: aus den Talenten (auch bei Infos aelterer Versionen)
  if r then return r, false end
  r = info and info.ro
  if r == "T" or r == "H" or r == "D" then return r, false end
  if NL.PURE_DPS[class or ""] then return "D", true end
  return nil, false
end
-- Hauptberufe, hoechster Skill zuerst
function NL.TopProfs(p)
  local t = {}
  for k, v in pairs(type(p) == "table" and p or {}) do
    if NL.PRIMARY_PROFS[k] and tonumber(v) then t[#t + 1] = { k = k, v = tonumber(v) } end
  end
  table.sort(t, function(a, b) if a.v ~= b.v then return a.v > b.v end return a.k < b.k end)
  return t
end
-- neu zeichnen, hoechstens alle 0,3 s (Antworten der Offiziere kommen kurz hintereinander)
function NL.MembersSoon()
  if not NL.RefreshMembers or NL.mbSoon or not (NL.membersWin and NL.membersWin:IsShown()) then return end
  NL.mbSoon = true
  C_Timer.After(0.3, function() NL.mbSoon = nil; NL.RefreshMembers() end)
end
local SORT_DESC = { name = false, lv = true, ro = false, pr = true, il = true, on = false }
local ROLE_ORD = { T = 1, H = 2, D = 3 }
function NL.MemView()
  local v = NexLootDB and NexLootDB.memView
  if type(v) ~= "table" then
    v = {}
    if NexLootDB then NexLootDB.memView = v end
  end
  if SORT_DESC[v.sort] == nil then v.sort = "on" end
  if v.rev ~= true then v.rev = nil end
  return v
end
function NL.MemSortDesc(v)
  local d = SORT_DESC[v.sort]
  if v.rev then return not d end
  return d
end
-- alle in der Gilde (Gildenliste des Spiels) mit dem, was NexLoot ueber sie weiss
function NL.MemberList()
  local list, by, on = {}, {}, 0
  if not (NexLootDB and IsInGuild and IsInGuild() and GetNumGuildMembers and GetGuildRosterInfo) then return list, by, 0 end
  local now = time()
  local myset = NL.MyTwinSet()
  for i = 1, (tonumber((GetNumGuildMembers())) or 0) do
    local name, rankName, rankIndex, level, className, zone, note, _, online, _, classFile = GetGuildRosterInfo(i)
    local who = name and Canon(name)
    if who and not by[who] then
      local m = { who = who, l = tonumber(Plain(level)) or 0, rank = Plain(rankName), ri = tonumber(Plain(rankIndex)), cn = Plain(className),
        c = Plain(classFile), zone = Plain(zone), note = Plain(note), on = (Plain(online) and true or false) or who == ME }
      if not m.on then m.lo = NL.LastOnline(i, false, now); m.via = NL.OnlineVia(who, myset) end
      m.info = NL.MemberInfo(who)
      m.gear = NL.MemberGear(who)
      m.ro, m.rog = NL.MemberRole(m.info, m.c)
      m.profs = NL.TopProfs(m.info and m.info.p)
      m.pmax = m.profs[1] and m.profs[1].v or nil
      if m.gear then m.il, m.miss = NL.GearSummary(m.gear.l) end
      local s = { who, m.cn or "", m.rank or "" }
      if m.ro and not m.rog then s[#s + 1] = NL.RoleText(m.ro) end
      for k in pairs(m.info and type(m.info.p) == "table" and m.info.p or {}) do s[#s + 1] = NL.ProfLabel(k) end
      m.search = NL.Lower(table.concat(s, "\n"))
      m.lname = NL.Lower(who)
      list[#list + 1] = m
      by[who] = m
      if m.on then on = on + 1 end
    end
  end
  return list, by, on
end
function NL.SortMembers(list)
  local v = NL.MemView()
  local key, desc, now = v.sort, NL.MemSortDesc(v), time()
  for _, m in ipairs(list) do
    local x
    if key == "name" then x = m.lname
    elseif key == "lv" then x = m.l
    elseif key == "ro" then x = m.ro and (ROLE_ORD[m.ro] + (m.rog and 3 or 0)) or nil
    elseif key == "pr" then x = m.pmax
    elseif key == "il" then x = m.il
    elseif m.on then x = 0
    elseif m.via then x = 1
    else x = 2 + math.max(0, now - (m.lo or 0)) / 1e10 end -- (online, als Twink online, dann zuletzt online)
    m.sv = x
  end
  table.sort(list, function(a, b)
    local x, y = a.sv, b.sv
    if (x == nil) ~= (y == nil) then return x ~= nil end -- (ohne Wert immer unten)
    if x ~= y then
      if desc then return x > y end
      return x < y
    end
    if a.l ~= b.l then return a.l > b.l end
    return a.lname < b.lname
  end)
end

do
  local C = NL.C
  local w = NL.Page("NexLootGuildFrame", "guild")
  NL.membersWin = w
  local u = { q = "", cls = "", offset = 0, asked = {}, all = {}, shown = {} }
  NL.membersUI = u
  local ROWS, RH = 17, 21
  local ZEBRA = { 0.118, 0.110, 0.157 }
  local DOT = "|TInterface\\FriendsFrame\\StatusIcon-Online:9:9:0:0|t "
  local NONE = "|cff57526a–|r"
  u.head = NL.Label(w, "GameFontNormalLarge", "Gilde", "TOPLEFT", 14, -14)
  NL.HeadColor(u.head)
  u.sub = w:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  u.sub:SetPoint("TOPLEFT", 14, -38)
  u.sub:SetWidth(720)
  u.sub:SetJustifyH("LEFT")
  u.sub:SetWordWrap(false)
  NL.SetTC(u.sub, C.dim)
  -- Suche: Name, Klasse, Rang, Rolle, Beruf
  u.box = NL.EditBox(w, 186, 24, "GameFontHighlight", 40)
  u.box:SetPoint("TOPLEFT", 14, -60)
  u.box:SetTextInsets(22, 6, 0, 0)
  u.lupe = u.box:CreateTexture(nil, "OVERLAY")
  u.lupe:SetSize(12, 12)
  u.lupe:SetPoint("LEFT", 7, 0)
  u.lupe:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
  u.lupe:SetVertexColor(0.6, 0.58, 0.67)
  u.hint = u.box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  u.hint:SetPoint("LEFT", 22, 0)
  NL.SetT(u.hint, "Name, Klasse, Beruf …")
  NL.SetTC(u.hint, C.faint)
  local function Hint() u.hint:SetShown((u.box:GetText() or "") == "" and not u.box:HasFocus()) end
  u.box:SetScript("OnEditFocusGained", Hint)
  u.box:SetScript("OnEditFocusLost", Hint)
  u.box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  u.box:SetScript("OnTextChanged", function(self)
    Hint()
    local q = NL.Lower(strtrim(self:GetText() or ""))
    if q == u.q then return end
    u.q, u.offset = q, 0
    NL.RefreshMembers()
  end)
  -- Knopf mit Pfeil (wie bei den Berufen)
  local function DropButton(text, bw, bh)
    local b = FlatButton(w, text, bw, bh)
    b.label:ClearAllPoints()
    b.label:SetPoint("LEFT", 9, 0)
    b.label:SetPoint("RIGHT", -22, 0)
    b.label:SetJustifyH("LEFT")
    b.label:SetWordWrap(false)
    b.arrow = b:CreateTexture(nil, "OVERLAY")
    b.arrow:SetSize(9, 8)
    b.arrow:SetPoint("RIGHT", -8, -1)
    b.arrow:SetTexture("Interface\\Buttons\\UI-SortArrow")
    b.arrow:SetTexCoord(0, 0.5625, 0, 1)
    b.arrow:SetVertexColor(0.6, 0.58, 0.67)
    return b
  end
  u.clsBtn = DropButton("Alle Klassen", 132, 24)
  u.clsBtn:SetPoint("LEFT", u.box, "RIGHT", 8, 0)
  u.onBtn = FlatButton(w, "nur online", 112, 24)
  u.onBtn:SetPoint("LEFT", u.clsBtn, "RIGHT", 8, 0)
  u.onBtn:SetScript("OnClick", function(self) u.online = not u.online; self:SetActive(u.online); u.offset = 0; NL.RefreshMembers() end)
  function NL.SetMemberClass(c)
    u.cls, u.offset = c or "", 0
    NL.RefreshMembers()
  end
  u.clsBtn:SetScript("OnClick", function(self)
    local cnt, keys, cn = {}, {}, u.cnames or {}
    for _, m in ipairs(u.all) do
      if m.c then
        if not cnt[m.c] then cnt[m.c] = 0; keys[#keys + 1] = m.c end
        cnt[m.c] = cnt[m.c] + 1
      end
    end
    table.sort(keys, function(a, b) return (cn[a] or a) < (cn[b] or b) end)
    local entries = { { text = T("Alle Klassen"), value = "", active = u.cls == "" } }
    for _, c in ipairs(keys) do
      entries[#entries + 1] = { text = NL.ClassHex(c) .. (cn[c] or c) .. "|r |cff8a8a8a(" .. cnt[c] .. ")|r", value = c, active = u.cls == c }
    end
    NL.Dropdown(self, entries, NL.SetMemberClass, { width = 170 })
  end)

  -- Liste (Mausrad blaettert, Strg + Mausrad aendert die Fenstergroesse)
  u.list = Panel(w, C.box, 1)
  u.list:SetPoint("TOPLEFT", 14, -92)
  u.list:SetSize(446, 390)
  u.list:EnableMouseWheel(true)
  u.list:SetScript("OnMouseWheel", function(self, delta)
    if NL.WheelScale(self, delta) then return end
    u.offset = (u.offset or 0) - delta * 3
    NL.RefreshMembers()
  end)
  u.track = u.list:CreateTexture(nil, "ARTWORK")
  u.track:SetPoint("TOPRIGHT", -3, -25)
  u.track:SetSize(4, ROWS * RH)
  u.track:SetColorTexture(1, 1, 1, 0.05)
  u.thumb = u.list:CreateTexture(nil, "OVERLAY")
  u.thumb:SetWidth(4)
  u.thumb:SetColorTexture(1, 1, 1, 0.25)
  u.empty = u.list:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  u.empty:SetPoint("CENTER", 0, -10)
  u.empty:SetWidth(400)
  NL.SetTC(u.empty, C.dim)
  -- Spaltenkoepfe: Klick sortiert, noch ein Klick dreht um
  local COLS = { { "name", "NAME", 9, 136 }, { "lv", "LV", 148, 22, true }, { "ro", "ROLLE", 178, 50 },
    { "pr", "BERUFE", 230, 98 }, { "il", "Ø IL", 330, 28, true }, { "on", "ONLINE", 364, 66 } }
  u.cols = {}
  for _, c in ipairs(COLS) do
    local b = CreateFrame("Button", nil, u.list)
    b:SetPoint("TOPLEFT", 4 + c[3] - 2, -4)
    b:SetSize(c[4] + 4, 18)
    b.key, b.right = c[1], c[5]
    b.label = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    if b.right then b.label:SetPoint("RIGHT", -2, 0) else b.label:SetPoint("LEFT", 2, 0) end
    NL.SetT(b.label, c[2])
    b.arrow = b:CreateTexture(nil, "OVERLAY")
    b.arrow:SetSize(8, 7)
    b.arrow:SetTexture("Interface\\Buttons\\UI-SortArrow")
    b.arrow:Hide()
    b:SetScript("OnClick", function(self) NL.SetMemberSort(self.key) end)
    b:SetScript("OnEnter", function(self)
      self.hover = true
      NL.PaintMemberCols()
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText(T("Klick: danach sortieren · noch ein Klick: umgekehrt"), 1, 1, 1)
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function(self) self.hover = false; NL.PaintMemberCols(); GameTooltip:Hide() end)
    u.cols[#u.cols + 1] = b
  end
  u.colLine = NL.Tint(u.list:CreateTexture(nil, "ARTWORK"), C.line)
  u.colLine:SetPoint("TOPLEFT", 4, -22)
  u.colLine:SetPoint("TOPRIGHT", -10, -22)
  u.colLine:SetHeight(1)
  function NL.PaintMemberCols()
    local v = NL.MemView()
    local down = not v.rev -- (Pfeil nach unten: wie vorgesehen, z. B. online zuerst; nach oben: umgekehrt)
    for _, b in ipairs(u.cols) do
      local on = (b.key == v.sort)
      if on then NL.SetTC(b.label, C.text) elseif b.hover then b.label:SetTextColor(0.85, 0.83, 0.9) else NL.SetTC(b.label, C.faint) end
      b.arrow:SetShown(on)
      if on then
        b.arrow:SetTexCoord(0, 0.5625, down and 0 or 1, down and 1 or 0)
        b.arrow:SetVertexColor(0.85, 0.83, 0.9)
        b.arrow:ClearAllPoints()
        if b.right then b.arrow:SetPoint("RIGHT", b.label, "LEFT", -3, 0) else b.arrow:SetPoint("LEFT", b.label, "RIGHT", 3, 0) end
      end
    end
  end
  function NL.SetMemberSort(k)
    if SORT_DESC[k] == nil then return end
    local v = NL.MemView()
    if v.sort == k then v.rev = (not v.rev) or nil else v.sort, v.rev = k, nil end
    u.offset = 0
    NL.RefreshMembers()
  end
  -- Zeilen
  local function Cell(row, x, wd, right, font)
    local f = row:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    f:SetPoint("LEFT", x, 0)
    f:SetWidth(wd)
    f:SetJustifyH(right and "RIGHT" or "LEFT")
    f:SetWordWrap(false)
    return f
  end
  u.rows = {}
  for r = 1, ROWS do
    local row = CreateFrame("Button", nil, u.list, "BackdropTemplate")
    row:SetPoint("TOPLEFT", 4, -25 - (r - 1) * RH)
    row:SetPoint("TOPRIGHT", -10, -25 - (r - 1) * RH)
    row:SetHeight(RH)
    row:SetBackdrop({ bgFile = WHITE }) -- (0.37.2: ohne Rand)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row.stripe = row:CreateTexture(nil, "OVERLAY")
    row.stripe:SetPoint("TOPLEFT")
    row.stripe:SetPoint("BOTTOMLEFT")
    row.stripe:SetWidth(2)
    row.stripe:Hide()
    row.name = Cell(row, 9, 136, false, "GameFontHighlight")
    row.lv = Cell(row, 148, 22, true)
    row.ro = Cell(row, 178, 50)
    row.pr = Cell(row, 230, 98)
    row.il = Cell(row, 330, 28, true)
    row.on = Cell(row, 364, 66)
    row:SetScript("OnEnter", function(self) self.hover = true; NL.PaintMemberRow(self); NL.MemberTip(self) end)
    row:SetScript("OnLeave", function(self) self.hover = false; NL.PaintMemberRow(self); GameTooltip:Hide() end)
    row:SetScript("OnClick", function(self, button)
      local m = self.m
      if not m then return end
      if button == "RightButton" then
        if m.who ~= ME then NL.TellCrafter({ who = m.via and m.via ~= ME and m.via or m.who }) end
      else
        NL.SelectMember(m.who)
      end
    end)
    row:Hide()
    u.rows[r] = row
  end
  function NL.PaintMemberRow(row)
    local sel = row.m ~= nil and row.m.who == u.sel
    if sel then NL.SetBG(row, C.sel) elseif row.hover then NL.SetBG(row, C.hover) else NL.SetBG(row, row.z and ZEBRA or C.box) end
    if sel then row.stripe:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 1) end
    row.stripe:SetShown(sel)
  end
  local function RoleCell(m)
    if not m.ro then return NONE end
    if m.rog then return "|cff8a8494" .. NL.RoleText(m.ro) .. "|r" end
    return "|cff" .. NL.ROLE_HEX[m.ro] .. NL.RoleText(m.ro) .. "|r"
  end
  local function ProfCell(m)
    local s = {}
    for i = 1, math.min(2, #m.profs) do
      local p = m.profs[i]
      s[#s + 1] = "|TInterface\\Icons\\" .. (NL.PROF_ICON[p.k] or "INV_Misc_QuestionMark") .. ":14:14:0:0:64:64:5:59:5:59|t |cff9a94ab" .. p.v .. "|r"
    end
    return (#s > 0) and table.concat(s, "   ") or NONE
  end
  local function OnCell(m)
    if m.on then return "|cff4ccf6a" .. T("online") .. "|r" end
    if m.via == ME then return "|cffd9b860" .. T("dein Twink") .. "|r" end
    if m.via then return "|cff4ccf6a" .. T("als %s", NL.ViaShort(m.via)) .. "|r" end
    if m.lo then return "|cff8a8a8a" .. NL.AgoText(time() - m.lo, true) .. "|r" end
    return "|cff8a8a8a" .. T("offline") .. "|r"
  end
  function NL.MemberTip(row)
    local m = row.m
    if not m then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetText(NL.ClassHex(m.c) .. m.who .. "|r")
    GameTooltip:AddLine(T("Level %d %s · %s", m.l, m.cn or "?", m.rank or "?"), 0.8, 0.8, 0.8)
    if m.on then GameTooltip:AddLine(T("online") .. ((m.zone and m.zone ~= "") and (" · " .. m.zone) or ""), 0.3, 0.81, 0.42)
    elseif m.via then GameTooltip:AddLine(T("online als %s", NL.ViaLong(m.via)), 0.3, 0.81, 0.42)
    elseif m.lo then GameTooltip:AddLine(T("zuletzt online %s", NL.AgoText(time() - m.lo, true)), 0.6, 0.6, 0.6) end
    if m.note and m.note ~= "" then GameTooltip:AddLine(T("Notiz: %s", m.note), 1, 0.82, 0, true) end
    GameTooltip:AddLine((m.who ~= ME and m.via ~= ME) and T("Klick: Details rechts · Rechtsklick: anflüstern") or T("Klick: Details rechts"), 0.6, 0.58, 0.67)
    GameTooltip:Show()
  end

  -- rechts: der gewaehlte Charakter
  local d = Panel(w, C.box, 1)
  d:SetPoint("TOPLEFT", 470, -60)
  d:SetSize(266, 422)
  u.det = d
  d.ib = CreateFrame("Frame", nil, d, "BackdropTemplate")
  d.ib:SetSize(36, 36)
  d.ib:SetPoint("TOPLEFT", 10, -10)
  d.ib:SetBackdrop(FLAT)
  d.ib:SetBackdropColor(0, 0, 0, 1)
  NL.SetBD(d.ib, C.line2)
  d.ic = d.ib:CreateTexture(nil, "ARTWORK")
  d.ic:SetPoint("TOPLEFT", 1, -1)
  d.ic:SetPoint("BOTTOMRIGHT", -1, 1)
  local function Line(font, x, y, wd, c)
    local f = d:CreateFontString(nil, "OVERLAY", font)
    f:SetPoint("TOPLEFT", x, y)
    f:SetWidth(wd)
    f:SetJustifyH("LEFT")
    f:SetWordWrap(false)
    if c then NL.SetTC(f, c) end
    return f
  end
  d.name = Line("GameFontNormalLarge", 54, -10, 202)
  d.l2 = Line("GameFontHighlightSmall", 54, -30, 202, C.dim)
  d.l3 = Line("GameFontHighlightSmall", 54, -44, 202, C.dim)
  -- Hauptberufe als Kaesten, darunter Talente und Nebenberufe
  d.chips = {}
  for i = 1, 2 do
    local b = CreateFrame("Button", nil, d, "BackdropTemplate")
    b:SetHeight(20)
    b:SetBackdrop(FLAT)
    b.ic = b:CreateTexture(nil, "ARTWORK")
    b.ic:SetSize(16, 16)
    b.ic:SetPoint("LEFT", 2, 0)
    b.ic:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.v = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.v:SetPoint("RIGHT", -6, 0)
    NL.SetTC(b.v, C.dim)
    b.t = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.t:SetPoint("LEFT", 22, 0)
    b.t:SetPoint("RIGHT", b.v, "LEFT", -4, 0)
    b.t:SetJustifyH("LEFT")
    b.t:SetWordWrap(false)
    b:SetScript("OnEnter", function(self) NL.ProfChipTip(self) end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:Hide()
    d.chips[i] = b
  end
  d.noInfo = Line("GameFontHighlightSmall", 10, -58, 246, C.faint)
  d.noInfo:SetWordWrap(true)
  d.more = Line("GameFontHighlightSmall", 10, -82, 246, C.dim)
  d.moreHit = CreateFrame("Frame", nil, d)
  d.moreHit:SetPoint("TOPLEFT", 8, -78)
  d.moreHit:SetSize(250, 16)
  d.moreHit:EnableMouse(true)
  d.moreHit:SetScript("OnEnter", function(self) NL.MemberInfoTip(self) end)
  d.moreHit:SetScript("OnLeave", function() GameTooltip:Hide() end)
  d.sep1 = NL.Tint(d:CreateTexture(nil, "ARTWORK"), C.line)
  d.sep1:SetPoint("TOPLEFT", 10, -98)
  d.sep1:SetSize(246, 1)
  d.avg = Line("GameFontHighlightSmall", 10, -104, 92, C.dim)
  d.miss = Line("GameFontHighlightSmall", 102, -104, 104)
  d.age = d:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  d.age:SetPoint("TOPRIGHT", -10, -104)
  d.age:SetWidth(60)
  d.age:SetJustifyH("RIGHT")
  d.age:SetWordWrap(false)
  NL.SetTC(d.age, C.faint)
  d.sumHit = CreateFrame("Frame", nil, d)
  d.sumHit:SetPoint("TOPLEFT", 8, -100)
  d.sumHit:SetSize(250, 16)
  d.sumHit:EnableMouse(true)
  d.sumHit:SetScript("OnEnter", function(self) NL.GearSumTip(self) end)
  d.sumHit:SetScript("OnLeave", function() GameTooltip:Hide() end)
  -- Ausruestung wie beim Betrachten: links Kopf bis Haende, rechts Taille bis Schmuck, darunter die Waffen
  local function GearSlot(x, y)
    local s = CreateFrame("Button", nil, d)
    s:SetPoint("TOPLEFT", x, y)
    s:SetSize(119, 27)
    s.ib = CreateFrame("Frame", nil, s, "BackdropTemplate")
    s.ib:SetSize(27, 27)
    s.ib:SetPoint("LEFT", 0, 0)
    s.ib:SetBackdrop(FLAT)
    s.ib:SetBackdropColor(0, 0, 0, 1)
    s.tex = s.ib:CreateTexture(nil, "ARTWORK")
    s.tex:SetPoint("TOPLEFT", 1, -1)
    s.tex:SetPoint("BOTTOMRIGHT", -1, 1)
    s.badge = s.ib:CreateTexture(nil, "ARTWORK", nil, 2) -- (Itemlevel unten rechts)
    s.badge:SetPoint("BOTTOMRIGHT", -1, 1)
    s.badge:SetColorTexture(0, 0, 0, 0.75)
    s.ilv = s.ib:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    s.ilv:SetPoint("BOTTOMRIGHT", -1, 2)
    s.markBg = s.ib:CreateTexture(nil, "ARTWORK", nil, 3) -- (gelbe Ecke: keine Verzauberung)
    s.markBg:SetPoint("TOPLEFT", 0, 0)
    s.markBg:SetSize(9, 9)
    s.markBg:SetColorTexture(0, 0, 0, 1)
    s.mark = s.ib:CreateTexture(nil, "OVERLAY")
    s.mark:SetPoint("TOPLEFT", 1, -1)
    s.mark:SetSize(7, 7)
    s.mark:SetColorTexture(1, 0.82, 0, 1)
    s.n = s:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    s.n:SetPoint("TOPLEFT", 32, -2)
    s.n:SetWidth(87)
    s.n:SetJustifyH("LEFT")
    s.n:SetWordWrap(false)
    s.e = s:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    s.e:SetPoint("TOPLEFT", 32, -15)
    s.e:SetWidth(87)
    s.e:SetJustifyH("LEFT")
    s.e:SetWordWrap(false)
    s:SetScript("OnEnter", function(self) NL.GearSlotTip(self) end)
    s:SetScript("OnLeave", function() GameTooltip:Hide() end)
    s:SetScript("OnClick", function(self) NL.GearSlotClick(self) end)
    return s
  end
  d.slots = {}
  for i = 1, 7 do
    d.slots[NL.GEAR_LEFT[i]] = GearSlot(10, -120 - (i - 1) * 29)
    d.slots[NL.GEAR_RIGHT[i]] = GearSlot(137, -120 - (i - 1) * 29)
  end
  d.sep2 = NL.Tint(d:CreateTexture(nil, "ARTWORK"), C.line)
  d.sep2:SetPoint("TOPLEFT", 10, -325)
  d.sep2:SetSize(246, 1)
  d.slots[16] = GearSlot(10, -331)
  d.slots[17] = GearSlot(137, -331)
  d.slots[18] = GearSlot(10, -360)
  d.gearMsg = d:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  d.gearMsg:SetPoint("TOPLEFT", 10, -126)
  d.gearMsg:SetWidth(246)
  d.gearMsg:SetJustifyH("LEFT")
  NL.SetTC(d.gearMsg, C.dim)
  d.foot = Line("GameFontHighlightSmall", 10, -402, 246, C.faint)
  NL.SetT(d.foot, "Maus über ein Item: Tooltip · Shift-Klick: in den Chat")

  function NL.ProfChipTip(b)
    GameTooltip:SetOwner(b, "ANCHOR_BOTTOM")
    GameTooltip:SetText(NL.ProfLabel(b.key) .. " " .. tostring(b.val))
    if NL.CRAFT_PROFS[b.key] then
      local r = (b.who == ME or NL.MyTwinSet()[b.who]) and NexLootDB.myRecipes or NexLootDB.recipes
      r = type(r) == "table" and r[b.who]
      local e = type(r) == "table" and r[b.key]
      local n = 0
      for _ in tostring(type(e) == "table" and e.l or ""):gmatch("[^,]+") do n = n + 1 end
      if n > 0 then GameTooltip:AddLine(T("%d Rezepte bekannt - wer was kann: Seite „Berufe“", n), 1, 1, 1, true)
      else GameTooltip:AddLine(T("Rezepte noch nicht bekannt"), 0.6, 0.6, 0.6) end
    end
    GameTooltip:Show()
  end
  function NL.MemberInfoTip(f)
    local m = d.m
    local info = m and m.info
    if not info then return end
    GameTooltip:SetOwner(f, "ANCHOR_BOTTOM")
    GameTooltip:SetText(m.who)
    if info.t and info.t ~= "" then GameTooltip:AddLine(T("Talente: %s", (info.t:match("^[%d/]+") or info.t) .. ((info.sp and info.sp ~= "") and (" (" .. info.sp .. ")") or "")), 1, 1, 1) end
    local p = type(info.p) == "table" and info.p or {}
    for _, k in ipairs(NL.SECONDARY_PROFS) do
      if tonumber(p[k]) then GameTooltip:AddLine(NL.ProfLabel(k) .. " |cff9a94ab" .. p[k] .. "|r", 1, 1, 1) end
    end
    if m.who ~= ME and tonumber(info.ia) then GameTooltip:AddLine(T("Stand: %s", NL.AgoText(time() - tonumber(info.ia))), 0.6, 0.58, 0.67) end
    GameTooltip:Show()
  end
  function NL.GearSumTip(f)
    local m = d.m
    local g = m and m.gear
    if not g then return end
    GameTooltip:SetOwner(f, "ANCHOR_BOTTOM")
    GameTooltip:SetText(T("Ausrüstung"))
    if tonumber(g.at) then GameTooltip:AddLine(T("zuletzt geändert: %s", date("%d.%m. %H:%M", tonumber(g.at))), 1, 1, 1) end
    if not g.own and tonumber(g.rt) then GameTooltip:AddLine(T("zuletzt gesehen: %s", NL.AgoText(time() - tonumber(g.rt))), 1, 1, 1) end
    GameTooltip:AddLine(T("Gelbe Ecke: keine Verzauberung"), 1, 0.82, 0, true)
    GameTooltip:Show()
  end
  function NL.GearSlotTip(s)
    local x = s.item
    GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
    if not x then
      GameTooltip:SetText(T(NL.SLOT_LABEL[s.slot] or "?"))
      GameTooltip:AddLine(T("nichts angelegt"), 0.6, 0.6, 0.6)
    elseif not pcall(GameTooltip.SetHyperlink, GameTooltip, NL.GearItemString(x)) then
      GameTooltip:SetText(NL.RecipeName("i" .. x.id) or ("item:" .. x.id))
    end
    if x and x.e == 0 and NL.GearNeedsEnchant(s.slot, x.id) then GameTooltip:AddLine(T("keine Verzauberung"), 1, 0.82, 0) end
    GameTooltip:Show()
  end
  function NL.GearSlotClick(s)
    local x = s.item
    if not x or not (IsModifiedClick and IsModifiedClick("CHATLINK")) then return end
    local _, link = GetInfo(NL.GearItemString(x))
    NL.ChatInsert(link)
  end
  function NL.ShowGearSlot(s, slot, x, en)
    s.slot, s.item = slot, x
    if not x then
      s.ib:SetBackdropBorderColor(0.2, 0.19, 0.27, 1)
      s.tex:SetTexture("Interface\\Paperdoll\\UI-PaperDoll-Slot-" .. (NL.SLOT_TEX[slot] or "Chest"))
      s.tex:SetTexCoord(0, 1, 0, 1)
      s.tex:SetVertexColor(0.5, 0.5, 0.55)
      s.badge:Hide()
      s.ilv:SetText("")
      s.mark:Hide()
      s.markBg:Hide()
      s.n:SetText("|cff57526a" .. T("nichts angelegt") .. "|r")
      s.e:SetText("|cff6f6a80" .. T(NL.SLOT_LABEL[slot] or "?") .. "|r")
      return
    end
    local q = x.q or 1
    local c = NL.REC_QRGB[q] or NL.REC_QRGB[1]
    if q <= 1 then s.ib:SetBackdropBorderColor(0.33, 0.32, 0.37, 1) else s.ib:SetBackdropBorderColor(c[1], c[2], c[3], 1) end
    s.tex:SetTexture(NL.ItemIcon(x.id))
    s.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    s.tex:SetVertexColor(1, 1, 1)
    if x.il > 0 then
      s.ilv:SetText(x.il)
      s.badge:SetSize(math.floor((s.ilv:GetStringWidth() or 12) + 3), 10)
      s.badge:Show()
    else
      s.ilv:SetText("")
      s.badge:Hide()
    end
    local rn = type(NexLootDB.rnames) == "table" and NexLootDB.rnames or {}
    local name = NL.RecipeName("i" .. x.id) or rn["i" .. x.id] -- (fragt das Spiel; kommt evtl. erst vom Server)
    s.n:SetText(name and ("|cff" .. NL.RecipeTextHex(q) .. name .. "|r") or ("|cff8a8a8a" .. T("wird geladen …") .. "|r"))
    local need = (x.e == 0) and NL.GearNeedsEnchant(slot, x.id)
    s.mark:SetShown(need)
    s.markBg:SetShown(need)
    if x.e > 0 then s.e:SetText("|cff4ccf6a" .. (en["e" .. x.e] or T("verzaubert")) .. "|r")
    elseif need then s.e:SetText("|cffe0b43a" .. T("keine Verzauberung") .. "|r")
    else s.e:SetText("|cff6f6a80" .. T(NL.SLOT_LABEL[slot] or "?") .. "|r") end
  end
  -- zwei Kaesten nebeneinander: zu breit -> der breitere wird gekuerzt
  local function ChipWidths(a, b)
    if not b then return math.min(a, 246) end
    if a + b + 6 <= 246 then return a, b end
    if a <= 120 then return a, 240 - a end
    if b <= 120 then return 240 - b, b end
    return 120, 120
  end
  function NL.ShowMember(m)
    d.m = m
    if not m then d:Hide() return end
    d:Show()
    local tc = (CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[m.c]) or NL.CLASS_TC[m.c]
    if tc then
      d.ic:SetTexture("Interface\\WorldStateFrame\\Icons-Classes")
      d.ic:SetTexCoord(tc[1], tc[2], tc[3], tc[4])
    else
      d.ic:SetTexture(NL.ICON_UNKNOWN)
      d.ic:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    end
    d.name:SetText(NL.ClassHex(m.c) .. m.who .. "|r")
    d.l2:SetText(T("Level %d %s · %s", m.l, m.cn or "", m.rank or ""))
    local st
    if m.on then st = DOT .. "|cff4ccf6a" .. T("online") .. "|r"
    elseif m.via then st = DOT .. "|cff4ccf6a" .. T("online als %s", NL.ViaLong(m.via)) .. "|r"
    elseif m.lo then st = T("zuletzt online %s", NL.AgoText(time() - m.lo, true))
    else st = T("offline") end
    d.l3:SetText(m.ro and (st .. " · " .. T("Rolle: %s", RoleCell(m))) or st)
    if m.ro and (d.l3:GetStringWidth() or 0) > 202 then d.l3:SetText(st .. " · " .. RoleCell(m)) end -- (zu lang: ohne "Rolle:")
    -- Berufe, Talente
    local info, first = m.info, m.who:match("^(%S+)") or m.who
    local prim = m.profs or {}
    local n = math.min(2, #prim)
    local wd = {}
    for i = 1, 2 do
      local b, p = d.chips[i], prim[i]
      if p and i <= n then
        b.key, b.val, b.who = p.k, p.v, m.who
        b.ic:SetTexture("Interface\\Icons\\" .. (NL.PROF_ICON[p.k] or "INV_Misc_QuestionMark"))
        b.t:SetText(NL.ProfLabel(p.k))
        b.v:SetText(p.v)
        NL.SetBG(b, C.btn)
        NL.SetBD(b, C.line2)
        wd[i] = math.floor((b.t:GetStringWidth() or 60) + (b.v:GetStringWidth() or 18) + 34)
      else
        b:Hide()
      end
    end
    local w1, w2 = ChipWidths(wd[1] or 0, wd[2])
    if n >= 1 then d.chips[1]:SetWidth(w1); d.chips[1]:ClearAllPoints(); d.chips[1]:SetPoint("TOPLEFT", 10, -56); d.chips[1]:Show() end
    if n >= 2 then d.chips[2]:SetWidth(w2); d.chips[2]:ClearAllPoints(); d.chips[2]:SetPoint("TOPLEFT", 16 + w1, -56); d.chips[2]:Show() end
    local parts = {}
    if info then
      if type(info.t) == "string" and info.t ~= "" then parts[#parts + 1] = T("Talente %s", info.t:match("^[%d/]+") or info.t) .. ((info.sp and info.sp ~= "") and (" (" .. info.sp .. ")") or "") end
      local sec = 0
      for _, k in ipairs(NL.SECONDARY_PROFS) do if type(info.p) == "table" and tonumber(info.p[k]) then sec = sec + 1 end end
      if sec > 0 then parts[#parts + 1] = (sec == 1) and T("+1 Nebenberuf") or T("+%d Nebenberufe", sec) end
      d.noInfo:SetText(n == 0 and T("Keine Hauptberufe") or "")
    else
      d.noInfo:SetText(T("Noch keine Infos - kommen, sobald %s mit NexLoot online ist.", first))
    end
    d.more:SetText(table.concat(parts, " · "))
    d.moreHit:SetShown(info ~= nil)
    -- Ausruestung
    local g = m.gear and NL.ParseGear(m.gear.l)
    if g and next(g) then
      d.avg:SetWidth(92)
      NL.QueueGearNames(m.gear.l) -- (Namen der Verzauberungen in der eigenen Spielsprache)
      local en = type(NexLootDB.enames) == "table" and NexLootDB.enames or {}
      d.avg:SetText(T("Ø Itemlevel %s", "|cffffffff" .. (m.il or "–") .. "|r"))
      d.miss:SetText((m.miss or 0) > 0 and ("|cffffd100" .. T("%d ohne Verzauberung", m.miss) .. "|r") or ("|cff4ccf6a" .. T("alles verzaubert") .. "|r"))
      d.age:SetText(NL.AgoText(time() - (tonumber(m.gear.rt) or tonumber(m.gear.at) or time())))
      for slot, s in pairs(d.slots) do NL.ShowGearSlot(s, slot, g[slot], en); s:Show() end
      d.sep2:Show()
      d.foot:Show()
      d.gearMsg:Hide()
      d.sumHit:Show()
    else
      d.avg:SetText(T("Ausrüstung: noch nicht bekannt"))
      d.avg:SetWidth(246)
      d.miss:SetText("")
      d.age:SetText("")
      for _, s in pairs(d.slots) do s:Hide() end
      d.sep2:Hide()
      d.foot:Hide()
      d.sumHit:Hide()
      local txt
      if m.who == ME then txt = T("Deine Ausrüstung liest NexLoot gleich nach dem Einloggen - einen Moment.")
      elseif u.asked[m.who] and GetTime() - u.asked[m.who] < 15 then txt = T("%s ist online - NexLoot fragt nach …", first)
      elseif m.on then txt = T("%s ist online, hat aber noch kein NexLoot ab 0.35 - oder antwortet gerade nicht.", first)
      else txt = T("Kommt, sobald %s mit NexLoot online ist.", first) end
      d.gearMsg:SetText(txt)
      d.gearMsg:Show()
    end
  end
  -- auswaehlen; online und Ausruestung unbekannt: direkt nachfragen ("GRQ", hoechstens alle 10 Minuten)
  function NL.MemberNeeds(who)
    if not who or who == ME or not NL.guildOnline[who] or NL.MemberGear(who) then return end
    if NL.grAsked[who] and GetTime() - NL.grAsked[who] < NL.GR_ASK_EVERY then return end
    u.asked[who] = GetTime()
    NL.AskGear(who)
    C_Timer.After(16, NL.MembersSoon)
  end
  function NL.SelectMember(who, scroll)
    u.sel = who
    if scroll then u.scrollTo = who end
    NL.MemberNeeds(who)
    NL.RefreshMembers()
  end

  function NL.RefreshMembers()
    if not w:IsShown() or not NexLootDB then return end
    local all, by, on = NL.MemberList()
    u.all = all
    local cn = {}
    for _, m in ipairs(all) do if m.c and m.cn then cn[m.c] = m.cn end end
    u.cnames = cn
    local g = NL.GuildName()
    u.head:SetText(g and T("Gilde %s", g) or T("Gilde"))
    u.clsBtn:SetLabel(u.cls == "" and "Alle Klassen" or (cn[u.cls] or u.cls))
    local list = {}
    for _, m in ipairs(all) do
      if (not u.online or m.on) and (u.cls == "" or m.c == u.cls) and (u.q == "" or m.search:find(u.q, 1, true)) then list[#list + 1] = m end
    end
    NL.SortMembers(list)
    u.shown = list
    if not (u.sel and by[u.sel]) then u.sel = (by[ME] and ME) or (list[1] and list[1].who) or nil end
    local maxOff = math.max(0, #list - ROWS)
    if u.scrollTo then
      for i, m in ipairs(list) do
        if m.who == u.scrollTo and (i <= (u.offset or 0) or i > (u.offset or 0) + ROWS) then u.offset = i - math.floor(ROWS / 2) end
      end
      u.scrollTo = nil
    end
    u.offset = math.min(math.max(0, u.offset or 0), maxOff)
    for r = 1, ROWS do
      local row, m = u.rows[r], list[u.offset + r]
      row.m = m
      if m then
        row.z = ((u.offset + r) % 2 == 0)
        row.name:SetText(NL.ClassHex(m.c) .. m.who .. "|r" .. ((m.who == ME) and ("  |cff6f6a80" .. T("(du)") .. "|r") or ""))
        row.lv:SetText(m.l > 0 and ("|cff9a94ab" .. m.l .. "|r") or NONE)
        row.ro:SetText(RoleCell(m))
        row.pr:SetText(ProfCell(m))
        row.il:SetText(m.il and ("|cffe9e6f0" .. m.il .. "|r") or NONE)
        row.on:SetText(OnCell(m))
        NL.PaintMemberRow(row)
        row:Show()
      else
        row:Hide()
      end
    end
    if #list > ROWS then
      local th = math.max(12, ROWS * RH * ROWS / #list)
      u.thumb:SetHeight(th)
      u.thumb:ClearAllPoints()
      u.thumb:SetPoint("TOPRIGHT", u.list, "TOPRIGHT", -3, -25 - (ROWS * RH - th) * (u.offset / maxOff))
      u.thumb:Show()
      u.track:Show()
    else
      u.thumb:Hide()
      u.track:Hide()
    end
    u.empty:SetShown(#list == 0)
    if #list == 0 then
      if not (IsInGuild and IsInGuild()) then NL.SetT(u.empty, "Du bist in keiner Gilde.")
      elseif #all == 0 then NL.SetT(u.empty, "Die Gildenliste wird geladen …")
      elseif u.online and u.q == "" and u.cls == "" then NL.SetT(u.empty, "Gerade ist niemand online.")
      else NL.SetT(u.empty, "Niemand gefunden.") end
    end
    local s = (#list < #all) and T("%d von %d Mitgliedern", #list, #all) or T("%d Mitglieder", #all)
    s = s .. " · |cff4ccf6a" .. T("%d online", on) .. "|r · "
    if NL.MembersBusy() then s = s .. T("fragt die Offiziere …")
    else s = s .. T("Name anklicken: rechts alles zu diesem Charakter (Berufe, Ausrüstung, Verzauberungen).") end
    u.sub:SetText(s)
    NL.PaintMemberCols()
    NL.ShowMember(u.sel and by[u.sel])
  end
  w:SetScript("OnShow", function()
    RequestGuildRoster() -- (wer ist gerade online - auch alle 30 s, solange die Seite offen ist)
    if not u.rosterTick and C_Timer.NewTicker then
      u.rosterTick = C_Timer.NewTicker(30, function() if w:IsShown() then RequestGuildRoster() end end)
    end
    NL.PullMembers()
    NL.RefreshMembers()
    NL.MemberNeeds(u.sel)
  end)
  w:SetScript("OnHide", function() if u.rosterTick then u.rosterTick:Cancel(); u.rosterTick = nil end end)
  -- Itemnamen kommen manchmal erst vom Server; Gildenliste neu (online/offline); nach dem Einloggen aufraeumen und abgleichen
  local ef = CreateFrame("Frame")
  for _, e in ipairs({ "GET_ITEM_INFO_RECEIVED", "GUILD_ROSTER_UPDATE", "PLAYER_LOGIN" }) do pcall(ef.RegisterEvent, ef, e) end
  ef:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
      C_Timer.After(70, NL.PruneMemberData)
      C_Timer.After(90, function() NL.PullMembers(true, true) end) -- (Offiziere: einmal die anderen Offiziere fragen)
    else
      NL.MembersSoon()
    end
  end)
  -- /nex gilde [Name], /nex mitglieder [Name]: Seite oeffnen (mit Name: suchen, ein Treffer = gleich auswaehlen)
  function NL.OpenMembers(rest)
    NL.ShowPage(w)
    rest = strtrim(rest or "")
    if rest == "" then return end
    u.box:SetText(rest)
    u.q = NL.Lower(rest)
    NL.RefreshMembers()
    if #u.shown == 1 then NL.SelectMember(u.shown[1].who, true) end
  end
end
NL.SLASH = NL.SLASH or {}
NL.SLASH["mitglieder"] = function(rest) NL.OpenMembers(rest) end
NL.SLASH["members"] = NL.SLASH["mitglieder"]
NL.SLASH["gilde"] = function(rest)
  if strlower(strtrim(rest or "")) == "status" then say(NL.RosterStatus()) return end -- (Offiziere: Stand fuer die Webapp)
  NL.OpenMembers(rest)
end
NL.SLASH["guild"] = NL.SLASH["gilde"]
