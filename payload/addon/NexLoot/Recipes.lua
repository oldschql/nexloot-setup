-- NexLoot: Berufe und Rezepte (0.31-0.36) - erfassen, in der Gilde teilen, Suche "Wer kann ... herstellen?"
-- (Teil der NexLoot-Dateien, Reihenfolge in NexLoot.toc. Gemeinsame Umgebung: siehe NexLoot.lua)
local _, ns = ...
setfenv(1, ns.E)
local pairs, ipairs, next, type, tostring, tonumber, pcall, math, table, string, format, wipe = pairs, ipairs, next, type, tostring, tonumber, pcall, math, table, string, format, wipe

---------------------------------------------------------------
-- 0.31: Rezepte der Spieler
--  Das Spiel gibt die Rezepte nur heraus, solange das Berufsfenster offen ist. NexLoot merkt sie sich dann:
--    NexLootDB.myRecipes[Charakter][Beruf] = { s = Skill, at = Zeit der letzten Aenderung, h = Pruefsumme,
--                                              l = "i123,s456" (sortiert), n = { [Kennung] = Name } }
--  Kennung: i<ItemID> = hergestelltes Item, s<ZauberID> = Verzauberung (bzw. Rezept in neueren Spielversionen).
--  Rezepte kommen nur dazu (verlernen gibt es nicht); wer einen Beruf ablegt, verliert dessen Liste.
--  Jeder schickt seine Listen an die Gilde ("RC"), die Pruefsummen stehen zusaetzlich in "PI". Seit 0.32 merkt
--  sich jeder, was vorbeikommt (vorher nur Offiziere, Recht "Verwaltung", fuer Companion-App und Webapp):
--    NexLootDB.recipes[Name][Beruf] = { s, at, h, l, rt = empfangen }   NexLootDB.rnames[Kennung] = Name (Spielsprache)
--  Fehlt einem Offizier eine Liste oder ist sie alt, fragt er nach ("RCQ").
--  0.32: Wer einen Beruf in der Uebersicht waehlt, ruft dessen Listen ab ("RCP"): wer online ist, schickt seine,
--  ein Offizier die gespeicherten der anderen ("RCR"). Suche im Spiel: sofort in allem, was NexLoot kennt; nach
--  einer Tipp-Pause "RS" an die Gilde, wer passende Rezepte hat, antwortet ("RSA"), ein Offizier ergaenzt die,
--  die offline sind ("RSO").
---------------------------------------------------------------
NL.RC_CHUNK = 200       -- Bytes Rezeptliste pro Nachricht
NL.RC_RESEND = 300      -- Sekunden: dieselbe Liste hoechstens so oft an die Gilde
NL.RC_ASKED_GAP = 30    -- Sekunden: auf Nachfrage eines Offiziers (mehrere fragen gleichzeitig: einmal reicht)
NL.RC_ASK_EVERY = 600   -- Sekunden: ein Offizier fragt hoechstens so oft nach derselben Liste
NL.RS_WAIT = 6          -- Sekunden: so lange sammelt die Suche Antworten
NL.RS_MAX = 12          -- Treffer pro Spieler und Beruf in einer Antwort
NL.RSO_MAX = 15         -- Antworten eines Offiziers fuer Spieler, die offline sind
NL.TYPE_PAUSE = 0.8     -- Sekunden ohne Tippen, dann fragt die Suche die Gilde
NL.RCP_EVERY = 600      -- Sekunden: denselben Beruf hoechstens so oft abrufen
NL.RCP_WAIT = 8         -- Sekunden: so lange zeigt die Seite "fragt die Gilde"
NL.RELAY_EVERY = 60     -- Sekunden: ein Offizier gibt denselben Beruf hoechstens so oft weiter
NL.RC_RELAY_CHUNK = 150 -- Bytes Rezeptliste pro weitergegebener Nachricht (Kopf ist laenger)
NL.CRAFT_PROFS = { ALC = true, BS = true, ENC = true, ENG = true, LW = true, TAI = true, COO = true, FA = true, MIN = true } -- (0.33: ohne Juwelierskunst und Inschriftenkunde - gibt es in WoW Forever nicht)
NL.rcParts, NL.rcSentAt, NL.rcSentH, NL.rcAsked, NL.rcDue = {}, {}, {}, {}, {}

-- Kennung aus einem Link ("|Hitem:123|h", "|Henchant:456|h", "|Hspell:789|h")
function NL.RecipeLinkId(link)
  if type(link) ~= "string" then return nil end
  local i = link:match("|Hitem:(%d+)") or link:match("^item:(%d+)")
  if i then return "i" .. i end
  local s = link:match("|Henchant:(%d+)") or link:match("|Hspell:(%d+)") or link:match("^enchant:(%d+)") or link:match("^spell:(%d+)")
  if s then return "s" .. s end
end
local function IdLess(a, b)
  local ka, kb = a:sub(1, 1), b:sub(1, 1)
  if ka ~= kb then return ka < kb end
  return (tonumber(a:sub(2)) or 0) < (tonumber(b:sub(2)) or 0)
end
-- Menge -> sortierte Liste "i1,i2,s3"
function NL.RecipeList(set)
  local t = {}
  for id in pairs(set) do t[#t + 1] = id end
  table.sort(t, IdLess)
  return table.concat(t, ",")
end
-- kurze Pruefsumme einer Liste (Basis 36)
function NL.RecipeHash(list)
  local h = 5381
  for i = 1, #list do h = (h * 33 + list:byte(i)) % 2147483647 end
  local d, s = "0123456789abcdefghijklmnopqrstuvwxyz", ""
  repeat
    local r = h % 36
    s = d:sub(r + 1, r + 1) .. s
    h = math.floor(h / 36)
  until h == 0
  return s
end
-- klein schreiben, auch Umlaute (string.lower kennt nur A-Z): "Überragende" -> "überragende"
function NL.Lower(s)
  return (tostring(s or ""):lower():gsub("\195([\128-\158])", function(c)
    local b = c:byte()
    if b == 151 then return "\195" .. c end -- (Malzeichen)
    return "\195" .. string.char(b + 32)
  end))
end
local function ProfKey(name)
  if type(name) ~= "string" then return nil end
  return NL.PROF_NAME[strtrim(name):lower()]
end
-- 0.57.0: zu welchem Beruf ein Rezept gehoert, laut Spiel ("ALC" ...). nil = weiss das Spiel nicht (aeltere Spielversion,
-- Item-Kennung "i123"). Gemerkt wird nur, was das Spiel sicher sagt.
NL.rcProfOf = {}
function NL.RecipeProfOf(id)
  local rid = tonumber(type(id) == "string" and id:match("^s(%d+)$") or nil)
  local C = C_TradeSkillUI
  if not (rid and type(C) == "table") then return nil end
  if NL.rcProfOf[rid] then return NL.rcProfOf[rid] end
  local key
  if C.GetTradeSkillLineForRecipe then
    local ok, ts, name, parent = pcall(C.GetTradeSkillLineForRecipe, rid)
    if ok then key = NL.PROF_ID[tonumber(parent) or 0] or NL.PROF_ID[tonumber(ts) or 0] or ProfKey(name) end
  end
  if not key and C.GetProfessionInfoByRecipeID then
    local ok, p = pcall(C.GetProfessionInfoByRecipeID, rid)
    if ok and type(p) == "table" then
      key = NL.PROF_ID[tonumber(p.parentProfessionID) or 0] or NL.PROF_ID[tonumber(p.professionID) or 0]
        or ProfKey(p.parentProfessionName) or ProfKey(p.professionName)
    end
  end
  if key and NL.CRAFT_PROFS[key] then NL.rcProfOf[rid] = key; return key end
  return nil
end

---------------------------------------------------------------
-- Erfassen (beim Oeffnen des Berufsfensters)
---------------------------------------------------------------
-- klassisches Berufsfenster (GetTradeSkill...): Rueckgabe Beruf, Skill, Kennungen, Namen, zugeklappt?
local function ScanTradeSkill()
  if not (GetTradeSkillLine and GetNumTradeSkills and GetTradeSkillInfo) then return end
  if IsTradeSkillLinked and IsTradeSkillLinked() then return end -- (fremdes Berufsfenster)
  local ok, name, rank = pcall(GetTradeSkillLine)
  local key = ok and ProfKey(name)
  if not key then return end
  local ids, names, collapsed = {}, {}, false
  for i = 1, (tonumber(GetNumTradeSkills()) or 0) do
    local n, kind, _, expanded = GetTradeSkillInfo(i)
    if kind == "header" or kind == "subheader" then
      if not expanded then collapsed = true end
    elseif n then
      local id = NL.RecipeLinkId(GetTradeSkillItemLink and GetTradeSkillItemLink(i))
        or NL.RecipeLinkId(GetTradeSkillRecipeLink and GetTradeSkillRecipeLink(i))
      if id then ids[#ids + 1] = id; names[id] = n end
    end
  end
  local cb = TradeSkillFrameAvailFilterCheckButton -- ("nur herstellbare" angehakt: es fehlen Rezepte)
  if type(cb) == "table" and cb.GetChecked and cb:GetChecked() then collapsed = true end
  return key, tonumber(rank), ids, names, collapsed
end
-- Verzauberkunst im klassischen Spiel: eigenes Fenster (GetCraft...). Das gibt es auch fuer die Wildtierausbildung der Jaeger.
local function ScanCraft()
  if not (GetNumCrafts and GetCraftInfo) then return end
  local name, rank
  if GetCraftDisplaySkillLine then
    local ok, a, b = pcall(GetCraftDisplaySkillLine)
    if ok then name, rank = a, b end
  end
  if not name and GetCraftName then
    local ok, a = pcall(GetCraftName)
    if ok then name = a end
  end
  local key = ProfKey(name)
  if not key then return end
  local ids, names, collapsed = {}, {}, false
  for i = 1, (tonumber(GetNumCrafts()) or 0) do
    local n, _, kind, _, expanded = GetCraftInfo(i)
    if kind == "header" then
      if not expanded then collapsed = true end
    elseif n then
      local id = NL.RecipeLinkId(GetCraftItemLink and GetCraftItemLink(i)) or NL.RecipeLinkId(GetCraftRecipeLink and GetCraftRecipeLink(i))
      if id then ids[#ids + 1] = id; names[id] = n end
    end
  end
  return key, tonumber(rank), ids, names, collapsed
end
-- neuere Spielversionen (C_TradeSkillUI): alle gelernten Rezepte, unabhaengig von Filtern
local function ScanModern()
  local C = C_TradeSkillUI
  if not (C and C.GetAllRecipeIDs and C.GetRecipeInfo) then return end
  for _, f in ipairs({ "IsTradeSkillLinked", "IsTradeSkillGuild", "IsNPCCrafting" }) do
    if C[f] then
      local ok, v = pcall(C[f])
      if ok and v then return end
    end
  end
  local key, rank
  if C.GetBaseProfessionInfo then
    local ok, p = pcall(C.GetBaseProfessionInfo)
    if ok and type(p) == "table" then
      key = NL.PROF_ID[tonumber(p.professionID) or 0] or ProfKey(p.professionName)
      rank = tonumber(p.skillLevel)
    end
  end
  if not key and C.GetTradeSkillLine then
    local ok, a, b, c = pcall(C.GetTradeSkillLine)
    if ok then key = NL.PROF_ID[tonumber(a) or 0] or ProfKey(b); rank = rank or tonumber(c) end
  end
  if not key then return end
  local ok, all = pcall(C.GetAllRecipeIDs)
  if not ok or type(all) ~= "table" then return end
  local ids, names = {}, {}
  for _, rid in ipairs(all) do
    local ok2, info = pcall(C.GetRecipeInfo, rid)
    if ok2 and type(info) == "table" and info.learned then
      local id = "s" .. tostring(rid)
      local pk = NL.RecipeProfOf(id) -- 0.57.0: gehoert laut Spiel zu einem anderen Beruf - war noch vom vorigen Fenster da
      if not pk or pk == key then
        ids[#ids + 1] = id
        names[id] = info.name
      end
    end
  end
  return key, rank, ids, names, false
end

-- eigene Rezepte merken: nur dazu (zugeklappte Kategorien oder Filter verstecken Rezepte, verlernen gibt es nicht)
function NL.StoreOwnRecipes(key, rank, ids, names, partial)
  if not (NexLootDB and ME and ME ~= "?" and NL.CRAFT_PROFS[key]) or type(ids) ~= "table" or #ids == 0 then return false end
  NexLootDB.myRecipes = type(NexLootDB.myRecipes) == "table" and NexLootDB.myRecipes or {}
  local mine = type(NexLootDB.myRecipes[ME]) == "table" and NexLootDB.myRecipes[ME] or {}
  NexLootDB.myRecipes[ME] = mine
  local e = type(mine[key]) == "table" and mine[key] or {}
  e.n = type(e.n) == "table" and e.n or {}
  local set, added = {}, 0
  for id in tostring(e.l or ""):gmatch("[^,]+") do set[id] = true end
  for _, id in ipairs(ids) do
    if not set[id] then set[id] = true; added = added + 1 end
    if type(names[id]) == "string" and names[id] ~= "" then e.n[id] = names[id] end
  end
  if rank and rank > 0 then e.s = rank end
  if added > 0 or not e.at then
    e.l = NL.RecipeList(set)
    e.h = NL.RecipeHash(e.l)
    e.at = time()
  end
  e.seen = time()
  mine[key] = e
  NL.KeepRecipeNames(e.n) -- (Namen fuer die Suche)
  local fixed = NL.FixOwnRecipeDupes() -- 0.57.0: Rezepte, die auch in einem anderen Beruf stehen
  if fixed[key] then added = added + 1 end
  for k in pairs(fixed) do if k ~= key then NL.RecipesChanged(k); if NL.RosterKeeper() then NL.StoreRecipes(ME, k, mine[k].s, mine[k].at, mine[k].l) end end end
  if NL.RosterKeeper() then NL.StoreRecipes(ME, key, e.s, e.at, e.l) end -- (als Offizier: auch fuer die Webapp)
  if partial and not NL.rcHint then
    NL.rcHint = true
    say("Im Berufsfenster sind Kategorien zugeklappt oder gefiltert. Alles aufklappen, dann merkt sich NexLoot alle Rezepte.")
  end
  if added > 0 then NL.RecipesChanged(key) end
  NL.RefreshProf()
  return added > 0
end

-- Berufsfenster offen: kurz warten (das Spiel schickt mehrere Events), dann erfassen
function NL.ScanRecipesSoon(which)
  NL.rcScan = NL.rcScan or {}
  if NL.rcScan[which] then return end
  NL.rcScan[which] = true
  C_Timer.After(0.6, function()
    NL.rcScan[which] = nil
    NL.ScanRecipes(which)
  end)
end
function NL.ScanRecipes(which)
  local scans = (which == "craft") and { ScanCraft } or { ScanModern, ScanTradeSkill }
  for _, f in ipairs(scans) do
    local ok, key, rank, ids, names, partial = pcall(f)
    if ok and key then NL.StoreOwnRecipes(key, rank, ids, names, partial) end
  end
end

-- Beruf abgelegt: dessen Liste vergessen (und den Offizieren sagen).
-- Vorsicht: im Fertigkeiten-Fenster versteckt eine zugeklappte Kopfzeile ihre Berufe. Darum nur, wenn aus
-- derselben Gruppe (Hauptberufe / sekundaere Fertigkeiten) mindestens ein anderer Beruf zu sehen ist.
NL.PROF_GROUP = { ALC = 1, BS = 1, ENC = 1, ENG = 1, HER = 1, LW = 1, MIN = 1, SKI = 1, TAI = 1, COO = 2, FA = 2, FIS = 2 }
function NL.PruneOwnRecipes()
  local mine = NexLootDB and type(NexLootDB.myRecipes) == "table" and NexLootDB.myRecipes[ME]
  if type(mine) ~= "table" then return end
  local profs, seen = NL.MyProfs(), {}
  for k in pairs(profs) do if NL.PROF_GROUP[k] then seen[NL.PROF_GROUP[k]] = true end end
  for key in pairs(mine) do
    if not profs[key] and seen[NL.PROF_GROUP[key] or 0] then
      mine[key] = nil
      NL.SendRecipes(key, true)
      if NL.RosterKeeper() then NL.StoreRecipes(ME, key, 0, time(), "") end
    end
  end
end

-- Pruefsummen der eigenen Listen fuer "PI": "ENC:1a2b,TAI:3c4d"
function NL.MyRecipeHashes()
  local mine = NexLootDB and type(NexLootDB.myRecipes) == "table" and NexLootDB.myRecipes[ME]
  if type(mine) ~= "table" then return "" end
  local keys = {}
  for k, e in pairs(mine) do if type(e) == "table" and e.h then keys[#keys + 1] = k end end
  table.sort(keys)
  for i, k in ipairs(keys) do keys[i] = k .. ":" .. mine[k].h end
  return table.concat(keys, ",")
end

---------------------------------------------------------------
-- An die Gilde geben und bei den Offizieren merken
---------------------------------------------------------------
function NL.RecipesChanged(key)
  NL.rcDue[key] = true
  C_Timer.After(10, function()
    for k in pairs(NL.rcDue) do NL.SendRecipes(k) end
    wipe(NL.rcDue)
  end)
end
-- eine Liste an die Gilde ("RC\tBeruf\tSkill\tZeit\tTeil/Teile\tKennungen"); leere Liste = Beruf abgelegt
-- force: auf jeden Fall; asked: ein Offizier hat nachgefragt (kuerzere Sperre)
function NL.SendRecipes(key, force, asked)
  if not (NexLootDB and ME and ME ~= "?" and IsInGuild and IsInGuild()) then return false end
  local mine = type(NexLootDB.myRecipes) == "table" and NexLootDB.myRecipes[ME]
  local e = type(mine) == "table" and mine[key] or nil
  local h = e and e.h or ""
  local now = GetTime()
  local gap = asked and NL.RC_ASKED_GAP or NL.RC_RESEND
  if not force and NL.rcSentAt[key] and now - NL.rcSentAt[key] < gap and NL.rcSentH[key] == h then return false end
  if asked and not (e and e.l) then return false end -- (gefragt, aber hier gibt es die Liste nicht mehr - z. B. neu installiert)
  NL.rcSentAt[key], NL.rcSentH[key] = now, h
  local parts, cur = {}, ""
  for id in tostring(e and e.l or ""):gmatch("[^,]+") do
    if cur ~= "" and #cur + 1 + #id > NL.RC_CHUNK then parts[#parts + 1] = cur; cur = "" end
    cur = (cur == "") and id or (cur .. "," .. id)
  end
  parts[#parts + 1] = cur
  local at = e and tonumber(e.at) or time()
  for i, p in ipairs(parts) do
    Send(format("RC\t%s\t%d\t%d\t%d/%d\t%s", key, e and tonumber(e.s) or 0, at, i, #parts, p), true, "GUILD")
  end
  return true
end
-- Teil einer Liste empfangen (0.32: alle merken sich die Listen; tag "R" = von einem Offizier weitergegeben)
function NL.OnRecipes(who, key, skill, at, part, data, tag)
  if not (NexLootDB and IsInGuild and IsInGuild()) or type(key) ~= "string" or not NL.CRAFT_PROFS[key] or who == ME then return end
  if not tag then for _, job in pairs(NL.rcJobs or {}) do if job.key == key then job.seen[who] = true end end end -- (schickt sie selbst)
  local i, n = tostring(part or ""):match("^(%d+)/(%d+)$")
  i, n, at = tonumber(i), tonumber(n), tonumber(at)
  if not (i and n and at and n >= 1 and n <= 80 and i >= 1 and i <= n) then return end
  local now = GetTime()
  for k, p in pairs(NL.rcParts) do if now - p.t > 300 then NL.rcParts[k] = nil end end -- (unvollstaendige Reste)
  local k = (tag or "") .. who .. "\t" .. key .. "\t" .. at
  local p = NL.rcParts[k]
  if not p then p = { n = n, got = {}, cnt = 0 }; NL.rcParts[k] = p end
  p.t = now
  if p.got[i] == nil then p.got[i] = tostring(data or ""); p.cnt = p.cnt + 1 end
  if p.cnt < p.n then return end
  NL.rcParts[k] = nil
  local all = {}
  for j = 1, p.n do if p.got[j] ~= "" then all[#all + 1] = p.got[j] end end
  NL.StoreRecipes(who, key, tonumber(skill), at, table.concat(all, ","))
end
function NL.StoreRecipes(who, key, skill, at, list)
  if not (who and NexLootDB and NL.CRAFT_PROFS[key] and tonumber(at)) then return false end
  at = tonumber(at)
  NexLootDB.recipes = type(NexLootDB.recipes) == "table" and NexLootDB.recipes or {}
  local r = type(NexLootDB.recipes[who]) == "table" and NexLootDB.recipes[who] or {}
  local old = r[key]
  if type(old) == "table" and (tonumber(old.at) or 0) > at then return false end -- (aelterer Stand)
  local set, any = {}, false
  for id in tostring(list or ""):gmatch("[^,]+") do
    if id:match("^[is]%d+$") then set[id] = true; any = true end
  end
  if any then
    local l = NL.RecipeList(set)
    local s, h = (skill and skill > 0) and skill or nil, NL.RecipeHash(l)
    if type(old) == "table" and old.h == h and old.s == s and tonumber(old.at) == at then old.rt = time(); return false end -- (nichts Neues)
    r[key] = { s = s, at = at, h = h, l = l, rt = time() }
    NL.QueueRecipeNames(set)
    NexLootDB.recipes[who] = r
    NL.FixRecipeDupes(who, r) -- 0.57.0 (h bleibt die Pruefsumme des Absenders: sonst fragten Offiziere immer wieder nach)
  elseif old == nil then
    return false
  else
    r[key] = nil
  end
  NexLootDB.recipes[who] = next(r) and r or nil
  NexLootDB.recipesAt = time()
  NL.RefreshProf()
  return true
end
---------------------------------------------------------------
-- 0.57.0: Ein Rezept gehoert zu genau einem Beruf. WoW Forever gab beim Wechsel des Berufsfensters manchmal die Rezepte des
-- vorher offenen Berufs mit; die standen dann zusaetzlich beim neuen Beruf (z. B. Schneiderei unter Alchemie). Steht eine
-- Kennung bei einem Spieler in mehreren Berufen, bleibt sie nur in einem: laut Spiel, sonst wo die meisten anderen Spieler
-- sie haben, sonst in der aelteren Liste. (Die Webapp macht dasselbe beim Lesen, nexloot_rezepte_0547.sql.)
---------------------------------------------------------------
-- wie viele andere Spieler die Kennung in diesem Beruf haben
function NL.RecipeVotes(id, key, who)
  local n, pat = 0, "," .. id .. ","
  local function Add(l) if type(l) == "string" and ("," .. l .. ","):find(pat, 1, true) then n = n + 1 end end
  for name, r in pairs(type(NexLootDB.recipes) == "table" and NexLootDB.recipes or {}) do
    if name ~= who and type(r) == "table" and type(r[key]) == "table" then Add(r[key].l) end
  end
  local mine = type(NexLootDB.myRecipes) == "table" and NexLootDB.myRecipes or {}
  for name, r in pairs(mine) do
    if name ~= who and type(r) == "table" and type(r[key]) == "table" and not (type(NexLootDB.recipes) == "table"
      and type(NexLootDB.recipes[name]) == "table" and NexLootDB.recipes[name][key]) then Add(r[key].l) end
  end
  return n
end
-- lists = { [Beruf] = { l = "...", at = Zeit } } eines Spielers. Rueckgabe: { [Beruf] = { [Kennung] = true } } zum Entfernen
function NL.RecipeDupes(who, lists)
  local where, drop = {}, {}
  for key, e in pairs(lists) do
    if NL.CRAFT_PROFS[key] and type(e) == "table" and type(e.l) == "string" then
      for id in e.l:gmatch("[^,]+") do
        local t = where[id]
        if t then t[#t + 1] = key else where[id] = { key } end
      end
    end
  end
  for id, keys in pairs(where) do
    if #keys > 1 then
      table.sort(keys)
      local keep = NL.RecipeProfOf(id)
      local found = false
      for _, k in ipairs(keys) do if k == keep then found = true end end
      if not found then
        local bestV, bestAt
        keep = nil
        for _, k in ipairs(keys) do
          local v, at = NL.RecipeVotes(id, k, who), tonumber(lists[k].at) or 0
          if not keep or v > bestV or (v == bestV and at < bestAt) then keep, bestV, bestAt = k, v, at end
        end
      end
      for _, k in ipairs(keys) do
        if k ~= keep then
          drop[k] = drop[k] or {}
          drop[k][id] = true
        end
      end
    end
  end
  return drop
end
local function Without(l, ids)
  local set = {}
  for id in tostring(l or ""):gmatch("[^,]+") do if not ids[id] then set[id] = true end end
  return NL.RecipeList(set)
end
-- eigene Listen bereinigen: neue Zeit und Pruefsumme (die bereinigte Liste geht an die Gilde). Rueckgabe: { [Beruf] = true }
function NL.FixOwnRecipeDupes()
  local mine = NexLootDB and type(NexLootDB.myRecipes) == "table" and NexLootDB.myRecipes[ME]
  local fixed = {}
  if type(mine) ~= "table" then return fixed end
  for key, ids in pairs(NL.RecipeDupes(ME, mine)) do
    local e = mine[key]
    e.l = Without(e.l, ids)
    e.h = NL.RecipeHash(e.l)
    e.at = time()
    fixed[key] = true
  end
  return fixed
end
-- Listen eines anderen bereinigen (Zeit und Pruefsumme des Absenders bleiben). Rueckgabe: etwas geaendert?
function NL.FixRecipeDupes(who, r)
  if type(r) ~= "table" then return false end
  local any = false
  for key, ids in pairs(NL.RecipeDupes(who, r)) do
    local e = r[key]
    e.l = Without(e.l, ids)
    if e.l == "" then r[key] = nil end
    any = true
  end
  if any then NexLootDB.recipesAt = time() end
  return any
end
-- nach dem Login einmal alles bereinigen, was schon gespeichert ist
function NL.RecipeDupeSweep()
  if not NexLootDB then return 0 end
  local n = 0
  for k in pairs(NL.FixOwnRecipeDupes()) do
    n = n + 1
    NL.RecipesChanged(k)
    local e = NexLootDB.myRecipes[ME][k]
    if NL.RosterKeeper() then NL.StoreRecipes(ME, k, e.s, e.at, e.l) end
  end
  for who, r in pairs(type(NexLootDB.recipes) == "table" and NexLootDB.recipes or {}) do
    if who ~= ME and NL.FixRecipeDupes(who, r) then
      n = n + 1
      if not next(r) then NexLootDB.recipes[who] = nil end
    end
  end
  if n > 0 then NL.RefreshProf() end
  return n
end

-- "PI" mit Pruefsummen: fehlt eine Liste oder ist sie anders, nachfragen.
-- Gespeicherte Listen fallen nur weg, wenn der Beruf in "PI" fehlt (abgelegt) - nicht, wenn der Spieler sie
-- bloss nicht mehr hat (neu installiert): dann bleibt die alte Liste, bis er das Berufsfenster wieder oeffnet.
function NL.CheckRecipeHashes(who, rh, profs)
  if not NL.RosterKeeper() or type(rh) ~= "string" or who == ME then return end
  local have = type(NexLootDB.recipes) == "table" and NexLootDB.recipes[who] or nil
  local named = {}
  for key, h in rh:gmatch("([A-Z][A-Z][A-Z]?):(%w+)") do
    named[key] = true
    local e = type(have) == "table" and have[key] or nil
    if NL.CRAFT_PROFS[key] and not (type(e) == "table" and e.h == h) then NL.AskRecipes(who, key) end
  end
  if type(have) == "table" and type(profs) == "table" then
    local seen = {}
    for k in pairs(profs) do if NL.PROF_GROUP[k] then seen[NL.PROF_GROUP[k]] = true end end
    for key in pairs(have) do
      if not named[key] and not profs[key] and seen[NL.PROF_GROUP[key] or 0] then have[key] = nil; NexLootDB.recipesAt = time() end
    end
    if not next(have) then NexLootDB.recipes[who] = nil end
  end
end
function NL.AskRecipes(who, key)
  local k, now = who .. "\t" .. key, GetTime()
  if NL.rcAsked[k] and now - NL.rcAsked[k] < NL.RC_ASK_EVERY then return end
  NL.rcAsked[k] = now
  Send("RCQ\t" .. who .. "\t" .. key, true, "GUILD")
end

-- Namen fuer die Suche (und bei Offizieren fuer die Webapp): Items kommen manchmal erst vom Server, daher nach und nach.
-- NexLootDB.rnLang: Sprache der Namen (GetLocale); die Companion-App gibt sie mit an die Webapp.
NL.rnQueue, NL.rnTry = {}, {}
function NL.RecipeNamesLang()
  local lang = GetLocale and GetLocale() or "enUS"
  if NexLootDB.rnLang ~= lang then NexLootDB.rnames = {}; NexLootDB.enames = nil; NexLootDB.rnLang = lang end -- (andere Spielsprache: alle neu; 0.35: Verzauberungen auch)
  NexLootDB.rnames = type(NexLootDB.rnames) == "table" and NexLootDB.rnames or {}
  return NexLootDB.rnames
end
function NL.KeepRecipeNames(n)
  local rn = NL.RecipeNamesLang()
  for id, name in pairs(type(n) == "table" and n or {}) do
    if type(name) == "string" and name ~= "" and type(id) == "string" and id:match("^[is]%d+$") then rn[id] = name end
  end
end
function NL.QueueRecipeNames(set)
  local rn = NL.RecipeNamesLang()
  for id in pairs(set) do
    if not rn[id] and not NL.rnTry[id] then NL.rnQueue[#NL.rnQueue + 1] = id; NL.rnTry[id] = 0 end
  end
  if #NL.rnQueue > 0 and not NL.rnTicker then NL.rnTicker = C_Timer.NewTicker(0.5, NL.ResolveRecipeNames) end
end
function NL.RecipeName(id)
  local n = tonumber(tostring(id):sub(2))
  if not n then return nil end
  if id:sub(1, 1) == "s" then
    local name = GetSpellInfo and GetSpellInfo(n)
    if not name and C_Spell and C_Spell.GetSpellName then name = C_Spell.GetSpellName(n) end
    return name
  end
  local name -- (0.35.1: C_Item - in WoW Forever gibt es GetItemInfo nicht mehr als globale Funktion)
  if C_Item and C_Item.GetItemNameByID then
    local ok, v = pcall(C_Item.GetItemNameByID, n)
    if ok and type(Plain(v)) == "string" and v ~= "" then name = v end
  end
  if not name and GetInfo then
    local ok, v = pcall(GetInfo, n)
    if ok and type(Plain(v)) == "string" and v ~= "" then name = v end
  end
  if not name and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, n) end
  return name
end
function NL.ResolveRecipeNames()
  local done, left, again = 0, {}, {}
  for _, id in ipairs(NL.rnQueue) do
    if done < 10 then
      done = done + 1
      local name = NL.RecipeName(id)
      if name then NexLootDB.rnames[id] = name; NL.rnTry[id] = nil
      else
        NL.rnTry[id] = (NL.rnTry[id] or 0) + 1
        if NL.rnTry[id] < 12 then again[#again + 1] = id end -- (0.35.1: hinten anstellen - der Server schickt Items nach und nach; nach 12 Versuchen aufgeben, beim naechsten Login neu)
      end
    else
      left[#left + 1] = id
    end
  end
  for _, id in ipairs(again) do left[#left + 1] = id end
  NL.rnQueue = left
  if #left == 0 and NL.rnTicker then NL.rnTicker:Cancel(); NL.rnTicker = nil end
end
-- nach dem Login: Rezepte der eigenen Twinks in dieser Gilde mitnehmen (gleicher Account, NexLootDB gilt fuer
-- alle Charaktere - die Twinks schicken ihre Listen sonst nur, wenn gerade jemand online ist)
function NL.ImportAltRecipes()
  if not (NexLootDB and IsInGuild and IsInGuild() and type(NexLootDB.myRecipes) == "table") then return 0 end
  local g = NL.GuildName()
  local r = g and type(NexLootDB.rosters) == "table" and NexLootDB.rosters[g]
  local m = type(r) == "table" and type(r.m) == "table" and r.m or nil
  if not m and next(NL.rankOf) then m = {}; for k in pairs(NL.rankOf) do m[k] = true end; for k in pairs(NL.rawName) do m[k] = true end end
  if not m then return 0 end
  local n = 0
  for who, profs in pairs(NexLootDB.myRecipes) do
    if who ~= ME and m[who] and type(profs) == "table" then
      for key, e in pairs(profs) do
        if type(e) == "table" and e.l and tonumber(e.at) and NL.StoreRecipes(who, key, tonumber(e.s), tonumber(e.at), e.l) then
          n = n + 1
          NL.KeepRecipeNames(e.n)
        end
      end
    end
  end
  return n
end
-- nach dem Login: fehlende Namen nachholen (0.32: alle, fuer die Suche)
function NL.RecipeNamesAfterLogin()
  if not NexLootDB then return end
  for _, e in pairs(type(NexLootDB.myRecipes) == "table" and type(NexLootDB.myRecipes[ME]) == "table" and NexLootDB.myRecipes[ME] or {}) do
    if type(e) == "table" then NL.KeepRecipeNames(e.n) end
  end
  if type(NexLootDB.recipes) ~= "table" then return end
  local set = {}
  for _, r in pairs(NexLootDB.recipes) do
    if type(r) == "table" then
      for _, e in pairs(r) do
        if type(e) == "table" then for id in tostring(e.l or ""):gmatch("[^,]+") do set[id] = true end end
      end
    end
  end
  NL.QueueRecipeNames(set)
end

---------------------------------------------------------------
-- Suche "Wer kann ... herstellen?" (0.32: alles, was NexLoot kennt, sofort; die Gilde erst nach einer Tipp-Pause)
---------------------------------------------------------------
NL.rnLower = {} -- Kennung -> Name klein (nur fuer diese Sitzung)
function NL.RecipeNameFast(id)
  local rn = NexLootDB and NexLootDB.rnames
  local n = type(rn) == "table" and rn[id] or nil
  if n then return n end
  n = NL.RecipeName(id)
  if n and type(rn) == "table" then rn[id] = n end
  return n
end
local function LowerName(id)
  local l = NL.rnLower[id]
  if l then return l end
  local n = NL.RecipeNameFast(id)
  if not n then return nil end
  l = NL.Lower(n)
  NL.rnLower[id] = l
  return l
end
function NL.MatchOwnRecipes(q)
  local mine = NexLootDB and type(NexLootDB.myRecipes) == "table" and NexLootDB.myRecipes[ME]
  local out = {}
  if type(mine) ~= "table" then return out end
  for key, e in pairs(mine) do
    if type(e) == "table" and type(e.n) == "table" then
      for id, name in pairs(e.n) do
        if type(name) == "string" and NL.Lower(name):find(q, 1, true) then out[#out + 1] = { key = key, s = e.s, id = id, name = name } end
      end
    end
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end
-- Treffer aus Antworten der Gilde (die eigenen und gespeicherten Listen kommen direkt aus NL.RecipeView)
local function AddHit(who, key, skill, id, live)
  local s = NL.search
  if not s then return end
  local k = who .. "\t" .. id
  local h = s.seen[k]
  if h then
    if live then h.live = true end
    return
  end
  h = { who = who, key = key, s = tonumber(skill), id = id, live = live }
  s.seen[k] = h
  s.hits[#s.hits + 1] = h
end
function NL.CleanQuery(q)
  q = strtrim((NL.Lower(q):gsub("[%c|]", " ")))
  return strtrim(NL.Utf8Cut(q, 40))
end
-- die Gilde fragen ("RS"); wer online ist und passende Rezepte hat, antwortet, ein Offizier ergaenzt die,
-- die offline sind. Ist die neue Suche nur genauer als die letzte (mehr Buchstaben), reicht die alte Antwort.
function NL.SearchRecipes(q)
  if not NexLootDB then return false end
  q = NL.CleanQuery(q)
  if #q < 3 then return false, T("Bitte mindestens 3 Buchstaben eingeben.") end
  local s, now = NL.search, GetTime()
  if s and s.q == q and now - s.at < 30 then return true end
  if s and s.done and not s.capped and now - s.at < 120 and q:find(s.q, 1, true) then
    s.q2 = q -- (genauer: die Treffer von eben gelten weiter)
    return true
  end
  local id = tostring(math.random(100000, 999999))
  NL.search = { q = q, id = id, at = now, hits = {}, seen = {} }
  if IsInGuild and IsInGuild() then Send("RS\t" .. id .. "\t" .. q, false, "GUILD") end
  C_Timer.After(NL.RS_WAIT, function()
    if NL.search and NL.search.id == id then NL.search.done = true; NL.RefreshProf() end
  end)
  NL.RefreshProf()
  return true
end
-- jemand sucht: in den eigenen Rezepten nachsehen und antworten (etwas verteilt).
-- Offiziere ergaenzen danach die gespeicherten Rezepte derer, die offline sind ("RSO", nur einer: wer zuerst).
function NL.OnRecipeSearch(who, id, q)
  if who == ME or type(q) ~= "string" or #q < 3 or type(id) ~= "string" then return end
  q = NL.Lower(q)
  local hits = NL.MatchOwnRecipes(q)
  if #hits > 0 then
    local by, order = {}, {}
    for _, h in ipairs(hits) do
      if not by[h.key] then by[h.key] = { s = h.s, ids = {} }; order[#order + 1] = h.key end
      local l = by[h.key].ids
      if #l < NL.RS_MAX then l[#l + 1] = h.id end
    end
    C_Timer.After(0.3 + math.random() * 1.5, function()
      for _, key in ipairs(order) do
        local b = by[key]
        Send(format("RSA\t%s\t%s\t%s\t%d\t%s", who, id, key, tonumber(b.s) or 0, table.concat(b.ids, ",")), false, "GUILD")
      end
    end)
  end
  if NL.RosterKeeper() and not session.host and type(NexLootDB.recipes) == "table" then
    NL.rsoSeen = NL.rsoSeen or {}
    C_Timer.After(1 + math.random() * 2, function()
      if NL.rsoSeen[id] then return end -- (ein anderer Offizier antwortet schon)
      local sent = 0
      for owner, r in pairs(NexLootDB.recipes) do
        if owner ~= who and owner ~= ME and NL.guildOnline[owner] ~= true and type(r) == "table" then
          for key, e in pairs(r) do
            local ids = {}
            for rid in tostring(type(e) == "table" and e.l or ""):gmatch("[^,]+") do
              if #ids < NL.RS_MAX then
                local l = LowerName(rid)
                if l and l:find(q, 1, true) then ids[#ids + 1] = rid end
              end
            end
            if #ids > 0 and sent < NL.RSO_MAX then
              sent = sent + 1
              Send(format("RSO\t%s\t%s\t%s\t%s\t%d\t%s", who, id, owner, key, tonumber(e.s) or 0, table.concat(ids, ",")), true, "GUILD")
            end
          end
        end
      end
    end)
  end
end
function NL.OnRecipeAnswer(from, asker, id, key, skill, list)
  local s = NL.search
  if asker ~= ME or not s or s.id ~= id or from == ME or not NL.CRAFT_PROFS[key or ""] then return end
  local n = 0
  for rid in tostring(list or ""):gmatch("[^,]+") do
    if rid:match("^[is]%d+$") then AddHit(from, key, skill, rid, true); n = n + 1 end
  end
  if n >= NL.RS_MAX then s.capped = true end
  NL.RefreshProf()
end
-- ein Offizier ergaenzt Rezepte von jemandem, der offline ist
function NL.OnRecipeOffline(from, asker, id, owner, key, skill, list)
  NL.rsoSeen = NL.rsoSeen or {}
  NL.rsoSeen[id or ""] = true
  local s = NL.search
  if asker ~= ME or not s or s.id ~= id or not CanEditDB(from) or owner == ME or not NL.CRAFT_PROFS[key or ""] then return end
  local n = 0
  for rid in tostring(list or ""):gmatch("[^,]+") do
    if rid:match("^[is]%d+$") then AddHit(owner, key, skill, rid, false); n = n + 1 end
  end
  if n >= NL.RS_MAX then s.capped = true end
  NL.RefreshProf()
end

---------------------------------------------------------------
-- 0.32: Rezepte eines Berufs abrufen ("RCP"). Wer den Beruf hat und online ist, schickt seine Liste.
-- Ein Offizier schickt danach die gespeicherten Listen der anderen ("RCR", nur einer: wer zuerst).
-- Alle in der Gilde merken sich, was dabei vorbeikommt.
---------------------------------------------------------------
NL.rcPulled, NL.rcJobs, NL.rcRelayAt = {}, {}, {}
function NL.PullRecipes(key)
  if not (IsInGuild and IsInGuild()) or not NL.CRAFT_PROFS[key] or NL.RosterKeeper() then return false end -- (Offiziere haben alles)
  local now = GetTime()
  if NL.rcPulled[key] and now - NL.rcPulled[key] < NL.RCP_EVERY then return false end
  NL.rcPulled[key] = now
  NL.rcPulling = { key = key, at = now }
  Send("RCP\t" .. tostring(math.random(100000, 999999)) .. "\t" .. key, true, "GUILD")
  C_Timer.After(NL.RCP_WAIT, function() NL.RefreshProf() end)
  NL.RefreshProf()
  return true
end
function NL.OnRecipePull(who, reqid, key)
  if who == ME or type(reqid) ~= "string" or not NL.CRAFT_PROFS[key or ""] then return end
  local mine = type(NexLootDB.myRecipes) == "table" and NexLootDB.myRecipes[ME]
  if type(mine) == "table" and type(mine[key]) == "table" and mine[key].l then
    C_Timer.After(0.2 + math.random() * 1.3, function() NL.SendRecipes(key, false, true) end)
  end
  if not NL.RosterKeeper() or session.host or type(NexLootDB.recipes) ~= "table" then return end
  local now = GetTime()
  if NL.rcRelayAt[key] and now - NL.rcRelayAt[key] < NL.RELAY_EVERY then return end -- (gerade erst geschickt)
  local job = { id = reqid, key = key, who = who, seen = {} }
  NL.rcJobs[reqid] = job
  C_Timer.After(3.5 + math.random() * 2, function() NL.RunRelay(job) end)
end
function NL.RunRelay(job)
  NL.rcJobs[job.id] = nil
  if job.cancel or session.host then return end
  NL.rcRelayAt[job.key] = GetTime()
  for owner, r in pairs(NexLootDB.recipes) do
    local e = type(r) == "table" and r[job.key]
    if owner ~= ME and owner ~= job.who and not job.seen[owner] and type(e) == "table" and e.l and tonumber(e.at) then
      local parts, cur = {}, ""
      for id in e.l:gmatch("[^,]+") do
        if cur ~= "" and #cur + 1 + #id > NL.RC_RELAY_CHUNK then parts[#parts + 1] = cur; cur = id
        else cur = (cur == "") and id or (cur .. "," .. id) end
      end
      if cur ~= "" then parts[#parts + 1] = cur end
      for i, part in ipairs(parts) do
        Send(format("RCR\t%s\t%s\t%s\t%d\t%d\t%d/%d\t%s", job.id, owner, job.key, tonumber(e.s) or 0, tonumber(e.at), i, #parts, part), true, "GUILD")
      end
    end
  end
end
-- ein Offizier gibt eine gespeicherte Liste weiter (nur von Offizieren angenommen)
function NL.OnRecipeRelay(from, reqid, owner, key, skill, at, part, data)
  local job = NL.rcJobs[reqid or ""]
  if job then job.cancel = true end -- (ein anderer Offizier ist schneller)
  if from == ME or not CanEditDB(from) or type(owner) ~= "string" or owner == "" or owner == ME then return end
  NL.OnRecipes(owner, key, skill, at, part, data, "R")
end

---------------------------------------------------------------
-- Was NexLoot kennt: eigene Listen, gespeicherte Listen der anderen, Antworten auf die letzte Suche.
-- -> hits["Beruf\tKennung"] = { key, id, c = { { who, online, s } } }, makers[Name] = online?
---------------------------------------------------------------
function NL.RecipeView(q, prof, onlineOnly)
  q, prof = q or "", prof or ""
  local hits, makers = {}, {}
  local function add(key, id, who, online, skill, via)
    local k = key .. "\t" .. id
    local h = hits[k]
    if not h then h = { key = key, id = id, c = {}, by = {} }; hits[k] = h end
    local c = h.by[who]
    if c then
      if online and (not c.online or (c.via and not via)) then c.online, c.via = true, via end
      if skill and (not c.s or skill > c.s) then c.s = skill end
      return
    end
    c = { who = who, online = online and true or false, s = tonumber(skill), via = online and via or nil } -- (0.34: via = online als Twink)
    h.by[who] = c
    h.c[#h.c + 1] = c
    makers[who] = makers[who] or c.online
  end
  local function want(key, online) return (prof == "" or key == prof) and (not onlineOnly or online) end
  local function match(id) if q == "" then return true end local l = LowerName(id) return l ~= nil and l:find(q, 1, true) ~= nil end
  local mine = NexLootDB and type(NexLootDB.myRecipes) == "table" and NexLootDB.myRecipes[ME]
  for key, e in pairs(type(mine) == "table" and mine or {}) do
    if type(e) == "table" and NL.CRAFT_PROFS[key] and want(key, true) then
      for id in tostring(e.l or ""):gmatch("[^,]+") do if match(id) then add(key, id, ME, true, e.s) end end
    end
  end
  local mi = NexLootDB and type(NexLootDB.minfo) == "table" and NexLootDB.minfo or {}
  local myset = NL.MyTwinSet and NL.MyTwinSet() or {}
  for who, r in pairs(NexLootDB and type(NexLootDB.recipes) == "table" and NexLootDB.recipes or {}) do
    if who ~= ME and type(r) == "table" then
      local online = NL.guildOnline[who] == true
      local via = not online and NL.OnlineVia and NL.OnlineVia(who, myset) or nil
      online = online or via ~= nil
      local info = mi[who]
      for key, e in pairs(r) do
        if type(e) == "table" and NL.CRAFT_PROFS[key] and want(key, online) then
          local sk = type(info) == "table" and type(info.p) == "table" and tonumber(info.p[key]) or nil
          if tonumber(e.s) and (not sk or tonumber(e.s) > sk) then sk = tonumber(e.s) end -- (0.37: der hoehere)
          for id in tostring(e.l or ""):gmatch("[^,]+") do if match(id) then add(key, id, who, online, sk, via) end end
        end
      end
    end
  end
  local s = NL.search
  if q ~= "" and s and q:find(s.q, 1, true) then
    for _, h in ipairs(s.hits) do
      local online = h.live or NL.guildOnline[h.who] == true
      local via = not online and NL.OnlineVia and NL.OnlineVia(h.who, myset) or nil
      online = online or via ~= nil
      if want(h.key, online) then
        local l = LowerName(h.id)
        if not l or l:find(q, 1, true) then add(h.key, h.id, h.who, online, h.s, via) end
      end
    end
  end
  return hits, makers
end
-- Reihenfolge der Berufe: Hauptberufe vor Kochen und Erster Hilfe, sonst nach Namen
function NL.ProfOrder()
  local l = {}
  for key in pairs(NL.CRAFT_PROFS) do l[#l + 1] = key end
  table.sort(l, function(a, b)
    local ga, gb = NL.PROF_GROUP[a] or 1, NL.PROF_GROUP[b] or 1
    if ga ~= gb then return ga < gb end
    return NL.ProfLabel(a) < NL.ProfLabel(b)
  end)
  return l
end
-- Zeilen fuer die Liste: Kopfzeilen (Beruf, bei Verzauberungen nach Teil), darunter die Rezepte.
-- 0.36: sort = "q" (Seltenheit, beste zuerst), "name" (A-Z) oder "online" (was gerade jemand herstellen kann, zuerst).
-- Ist ein Beruf gewaehlt (ohne Teile wie bei Verzauberungen), gibt es Kopfzeilen je Seltenheit bzw. online/offline.
function NL.RecipeRows(hits, prof, sort)
  sort = sort or "name"
  local byKey = {}
  for _, h in pairs(hits) do
    h.name = NL.RecipeNameFast(h.id)
    h.q = h.q or NL.RecipeQuality(h.id)
    local l = byKey[h.key] or {}
    byKey[h.key] = l
    l[#l + 1] = h
    table.sort(h.c, function(a, b)
      if a.online ~= b.online then return a.online end
      if (a.via ~= nil) ~= (b.via ~= nil) then return b.via ~= nil end -- (selbst online vor "online als Twink")
      if (a.s or 0) ~= (b.s or 0) then return (a.s or 0) > (b.s or 0) end
      return a.who < b.who
    end)
    h.on = h.c[1] ~= nil and h.c[1].online or false -- (online steht vorne: der erste reicht)
  end
  local rows = {}
  for _, key in ipairs(NL.ProfOrder()) do
    local l = byKey[key]
    if l then
      local dash = 0
      for _, h in ipairs(l) do if h.name and h.name:find(" - ", 2, true) then dash = dash + 1 end end
      local grouped = dash >= 4 and dash * 2 >= #l
      for _, h in ipairs(l) do
        local i = grouped and h.name and h.name:find(" - ", 2, true)
        h.grp, h.short = i and h.name:sub(1, i - 1) or "", i and h.name:sub(i + 3) or nil
      end
      local split = prof ~= "" and not grouped and sort ~= "name"
      local function part(h) if sort == "q" then return h.q end return h.on and 1 or 0 end
      table.sort(l, function(a, b)
        if grouped and a.grp ~= b.grp then
          if a.grp == "" or b.grp == "" then return b.grp == "" end
          return a.grp < b.grp
        end
        if sort == "q" and a.q ~= b.q then return a.q > b.q end
        if sort == "online" and a.on ~= b.on then return a.on end
        local na, nb = a.name or ("~" .. a.id), b.name or ("~" .. b.id)
        if na ~= nb then return na < nb end
        return a.id < b.id
      end)
      local cnt = {}
      if split then for _, h in ipairs(l) do local p = part(h); cnt[p] = (cnt[p] or 0) + 1 end end
      local last
      for _, h in ipairs(l) do
        local head, hq, hn
        if split then
          local p = part(h)
          if sort == "q" then head, hq = T(NL.REC_QNAMES[p] or "Gewöhnlich"), p
          else head = (p == 1) and T("Gerade online") or T("Offline") end
          hn = cnt[p]
        else
          local g = grouped and h.grp or ""
          head = (prof == "") and NL.ProfLabel(key) or nil
          if g ~= "" then head = head and (head .. " · " .. g) or g
          elseif grouped and prof ~= "" then head = T("Weitere") end
        end
        if head and head ~= last then rows[#rows + 1] = { kind = "head", text = head, q = hq, n = hn }; last = head end
        rows[#rows + 1] = { kind = "rec", h = h }
      end
    end
  end
  return rows
end
-- 0.36: Beispiele fuer ausgeblendete Rezepte (die zwei ersten nach Namen, fuer den Tooltip der Seltenheit)
function NL.RecipeExample(ex, q, id)
  local n = NL.RecipeNameFast(id)
  if not n then return end
  local e = ex[q] or {}
  ex[q] = e
  if not e[1] or n < e[1] then
    if e[1] ~= n then e[2] = e[1] end
    e[1] = n
  elseif n ~= e[1] and (not e[2] or n < e[2]) then
    e[2] = n
  end
end
-- Uebersicht: alle Herstellungsberufe mit Anzahl Rezepte, Hersteller und wer online ist.
-- 0.36: ohne ausgeblendete Seltenheiten (hide); dazu: alle Rezepte, Anzahl je Seltenheit, Beispiele der ausgeblendeten
function NL.RecipeOverview(onlineOnly, hide)
  local hits = NL.RecipeView("", "", onlineOnly)
  local per, qn, qex, all = {}, {}, {}, 0
  for _, h in pairs(hits) do
    local q = NL.RecipeQuality(h.id)
    local p = per[h.key] or { n = 0, all = 0, who = {} }
    per[h.key] = p
    p.all = p.all + 1
    qn[q] = (qn[q] or 0) + 1
    all = all + 1
    if hide and hide[q] then
      NL.RecipeExample(qex, q, h.id)
    else
      p.n = p.n + 1
      for _, c in ipairs(h.c) do p.who[c.who] = p.who[c.who] or c.online end
    end
  end
  local rows, total, makers = {}, 0, {}
  for _, key in ipairs(NL.ProfOrder()) do
    local p = per[key] or { n = 0, all = 0, who = {} }
    local m, on = 0, 0
    for who, online in pairs(p.who) do m = m + 1; makers[who] = true; if online then on = on + 1 end end
    rows[#rows + 1] = { kind = "prof", key = key, n = p.n, all = p.all, makers = m, online = on }
    total = total + p.n
  end
  local nm = 0
  for _ in pairs(makers) do nm = nm + 1 end
  return rows, total, nm, all, qn, qex
end

---------------------------------------------------------------
-- Seite "Berufe" im Hauptfenster
---------------------------------------------------------------
function NL.ProfLabel(key)
  local names = { ALC = "Alchemie", BS = "Schmiedekunst", ENC = "Verzauberkunst", ENG = "Ingenieurskunst", LW = "Lederverarbeitung",
    TAI = "Schneiderei", COO = "Kochkunst", FA = "Erste Hilfe", MIN = "Bergbau",
    HER = "Kräuterkunde", SKI = "Kürschnerei", FIS = "Angeln" }
  return T(names[key] or key)
end
-- 0.33: Seltenheit der Rezepte in WoW Forever (Daten von Wowhead, Stand 25.11.2026): Rezept (Zauber-Kennung) -> Qualitaet.
-- Hergestellte Items in ihrer Item-Qualitaet, Verzauberungen in der Qualitaet ihrer Formel; fehlt = gewoehnlich (weiss).
NL.REC_QUALITY = "2:2153,2158,2159,2160,2161,2162,2163,2164,2166,2167,2168,2169,2386,2389,2395,2397,2399,2401,2402,2403,2658,2661,2662,2664,2666,2667,2668,2670,2672,2673,2739,2740,2741,2742,3292,3293,3294,3295,3296,3297,3308,3319,3321,3323,3324,3325,3328,3330,3331,3333,3334,3336,3491,3492,3493,3494,3495,3496,3497,3498,3500,3501,3502,3503,3504,3505,3506,3507,3511,3513,3515,3753,3756,3759,3760,3761,3762,3763,3764,3765,3766,3767,3768,3769,3771,3772,3773,3774,3775,3776,3777,3779,3840,3841,3842,3843,3844,3845,3847,3848,3849,3850,3851,3852,3854,3856,3857,3858,3859,3860,3861,3863,3864,3868,3914,3925,3934,3936,3939,3940,3949,3952,3954,3956,3966,4096,4097,6517,6518,6521,6661,6690,6692,6702,6703,6704,6705,7126,7133,7135,7147,7149,7151,7153,7156,7223,7408,7443,7623,7624,7629,7630,7633,7639,7643,7766,7776,7782,7786,7817,7859,7863,7867,7953,7954,8322,8367,8467,8758,8760,8762,8764,8766,8772,8774,8780,8782,8784,8786,8789,8791,8793,8795,8797,8799,8802,8804,8880,8895,9064,9065,9068,9070,9072,9074,9145,9146,9147,9148,9149,9193,9194,9195,9196,9197,9198,9201,9202,9206,9207,9208,9269,9811,9813,9814,9818,9820,9916,9926,9928,9931,9933,9935,9937,9939,9945,9950,9952,9957,9959,9961,9964,9966,9968,9970,9972,9979,9980,9983,9985,9986,9987,9993,9995,9997,10001,10005,10009,10013,10098,10490,10499,10507,10509,10511,10516,10518,10520,10525,10529,10531,10533,10542,10544,10546,10548,10552,10554,10556,10558,10560,10562,10564,10566,10568,10570,10572,10574,11479,11480,11643,12046,12047,12048,12049,12050,12052,12053,12055,12056,12059,12060,12066,12069,12071,12072,12073,12074,12076,12078,12081,12082,12084,12086,12088,12259,12260,12587,12594,12595,12596,12607,12614,12615,12616,12617,12618,12621,12717,12718,12758,12897,12903,12905,12907,13380,13419,13464,13522,13536,13612,13617,13620,13646,13653,13655,13687,13689,13698,13817,13841,13846,13868,13882,13898,13915,13931,13933,13945,13947,14293,14807,14809,14810,14930,14932,15293,15295,15972,15973,16642,16643,16644,16645,16646,16647,16648,16649,16651,16652,16653,16654,16656,16657,16658,16659,16662,16663,16664,16665,16725,16726,16730,16731,16732,16969,16971,16984,17187,17559,17560,17561,17562,17563,17564,17565,17566,17632,18402,18403,18404,18406,18407,18408,18409,18410,18411,18412,18413,18414,18415,18416,18417,18418,18419,18420,18421,18423,18424,18434,18437,18438,18439,18441,18442,18444,18445,18446,18449,18450,18451,18453,19048,19049,19051,19052,19053,19055,19059,19063,19064,19065,19066,19070,19071,19072,19073,19074,19075,19076,19081,19082,19083,19087,19088,19091,19092,19098,19100,19101,19102,19103,19104,19666,19667,19668,19669,19792,19794,19800,19819,19825,20008,20009,20010,20011,20012,20013,20014,20016,20020,20023,20024,20025,20028,20029,20030,20031,20033,20034,20035,20036,21913,21931,21943,22757,22813,22815,23079,23129,23486,23489,24940,26085,27658,27659,27660,27724,27725,28327,435964,435966,448624,1213622,1213626,1225762,1225763,1226207,1226208,1226209,1248458,1248459,1248460,1248461,1248497,1248498,1248500,1248505,1248509,1248510,1248511,1248515,1248528,1248599,1248607,1248636,1248645,1248661,1248665,1248668,1248757,1248760,1248805,1249019,1249057,1249058,1249059,1249060,1249071,1249630,1249631,1249632,1249633,1249634,1249637,1252232,1252233,1252234,1252235,1252236,1252282,1252283,1252284,1252285,1252286,1252287,1252288,1252289,1252290,1252291,1252292,1252293,1252294,1252335,1252336,1252337,1252338,1252339,1252340,1252341,1252342,1252343,1252351,1252352,1252353,1252354,1252355,1252356,1252357,1252358,1252359,1252360,1252361,1252365,1254965,1254966,1254971,1254972,1254973,1254974,1254975,1254976,1254977,1254978,1254979,1254980,1254981,1254990,1254991,1254992,1254993,1254998,1254999,1255017,1255018,1255019,1255020,1255021,1255022,1255023,1255024,1255025,1255026,1255027,1255028,1255029,1255030,1255041,1255042,1255048,1255049,1255073,1255074,1255095,1255096,1255103,1255123,1255124,1257425,1257432,1257433,1257434,1257435,1257442,1257462,1257463,1257464,1257472,1257485,1257486,1257487,1257488,1257489,1257490,1257491,1257493,1257494,1266932,1266933,1266934,1266935,1266936,1266938,1266939,1266940,1266941,1266942,1266943,1286792,1293088,1293559,1293560,1293561,1293562,1294054,1301421,1301422,1301423,1301424,1301425,1301426,1301427,1301428,1301429,1301430,1301431,1301432,1301433,1301434,1301435,1301436,1301437,1301438,1301439,1301440,1301441,1301442,1301443,1301444,1301445,1301446,1301447,1301448,1301449,1301450,1301451,1301452,1301453,1301454,1301455,1301456,1301457,1301458,1301459,1301460,1301461,1301462,1301463,1301464,1301465,1301466,1301468,1301469,1301526,1301527,1301528,1301529,1301530,1301531,1301532,1301533,1301534,1301535,1301536,1301537,1301538,1301539,1301540,1301541,1302161,1302598,1306126,1308178,1308179,1308180,1308183,1308184,1308185,1308186,1317279,1317958,1317959,1317960,1317961,1317962,1317963,1328948|3:2675,3508,3770,3778,3855,3862,7955,8770,9954,9974,10003,10007,10011,10015,10619,10621,10630,10632,10647,10650,12067,12070,12092,12622,15292,15294,15296,15596,16650,16655,16660,16661,16667,16724,16728,16742,16744,16745,16970,16973,16978,16983,16985,16988,16990,16991,16992,16993,16994,16995,18422,18436,18440,18447,18448,18452,18455,19050,19054,19060,19061,19062,19067,19068,19077,19078,19079,19080,19084,19085,19086,19089,19090,19093,19094,19095,19097,19107,19435,19796,19830,19833,20032,20890,20897,22711,22727,22749,22750,22793,22867,22868,22869,22870,22902,22921,22922,22923,23077,23081,23082,23399,23628,23629,23632,23633,23662,23663,23664,23665,23703,23704,23705,23706,24091,24092,24093,24121,24122,24123,24124,24125,24136,24137,24138,24139,24140,24141,24266,24356,24357,24654,24655,24846,24847,24848,24849,24850,24851,24901,24902,24903,24912,24913,24914,25072,25073,25074,25078,25079,25080,25083,25084,25086,26086,26279,27585,27588,28210,28472,28473,28474,28480,28481,28482,435827,435910,435956,1219577,1219578,1219579,1219580,1219581,1219587,1220623,1220624,1227723,1231164,1248640,1248650,1248703,1248739,1248745,1248748,1248752,1248754,1248755,1248974,1249006,1249015,1249061,1249064,1249069,1249070,1249107,1249112,1249114,1249128,1249152,1249154,1252229,1252230,1252231,1252237,1252238,1252239,1252240,1252241,1252242,1252243,1252244,1252245,1252246,1252247,1252248,1252249,1252250,1252251,1252252,1252253,1252254,1252255,1252256,1252257,1252258,1252259,1252260,1252261,1252262,1252263,1252264,1252265,1252266,1252267,1252268,1252269,1252270,1252271,1252272,1252273,1252274,1252275,1252276,1252277,1252278,1252279,1252280,1252281,1252295,1252296,1252297,1252298,1252299,1252300,1252301,1252302,1252303,1252304,1252305,1252306,1252307,1252308,1252309,1252310,1252311,1252312,1252313,1252314,1252315,1252316,1252317,1252318,1252319,1252320,1252321,1252322,1252323,1252324,1252325,1252326,1252327,1252328,1252329,1252330,1252331,1252332,1252333,1252334,1252344,1252345,1252346,1252362,1252363,1252364,1252366,1252367,1252368,1254982,1254983,1254984,1254985,1254986,1254987,1254988,1254989,1254994,1254995,1254996,1254997,1255000,1255001,1255002,1255003,1255004,1255005,1255006,1255007,1255008,1255009,1255010,1255011,1255031,1255032,1255033,1255034,1255035,1255036,1255037,1255038,1255039,1255040,1255043,1255044,1255045,1255046,1255047,1255050,1255051,1255052,1255053,1255054,1255055,1255056,1255057,1255058,1255059,1255060,1255061,1255062,1255063,1255064,1255065,1255066,1255067,1255068,1255069,1255070,1255071,1255075,1255076,1255077,1255078,1255079,1255080,1255081,1255082,1255083,1255084,1255085,1255086,1255087,1255088,1255089,1255090,1255091,1255092,1255093,1255097,1255098,1255099,1255100,1255101,1255102,1255104,1255105,1255106,1255107,1255108,1255109,1255110,1255111,1255112,1255113,1255114,1255115,1255116,1255117,1255118,1255119,1255120,1255121,1255125,1255126,1255127,1255128,1255129,1255130,1255131,1255132,1255133,1255134,1255135,1255136,1255137,1255138,1255139,1255140,1255141,1255142,1255143,1255144,1255145,1255146,1257368,1257369,1257370,1257371,1257372,1257373,1257374,1257375,1257376,1257377,1257378,1257379,1257380,1257381,1257382,1257383,1257384,1257385,1257386,1257387,1257388,1257389,1257390,1257391,1257392,1257393,1257394,1257395,1257396,1257397,1257398,1257399,1257400,1257401,1257402,1257403,1257404,1257405,1257406,1257407,1257408,1257409,1257410,1257411,1257413,1257414,1257415,1257416,1257417,1257418,1257419,1257420,1257421,1257422,1257423,1257424,1257426,1257427,1257428,1257429,1257430,1257431,1257436,1257437,1257438,1257439,1257440,1257441,1257444,1257445,1257446,1257447,1257448,1257449,1257450,1257451,1257452,1257453,1257454,1257455,1257456,1257457,1257458,1257459,1257460,1257461,1257466,1257467,1257468,1257469,1257470,1257471,1257473,1257474,1257475,1257476,1257477,1257478,1257479,1257480,1257481,1257482,1257483,1257484,1266925,1266937,1297120,1297121,1297122,1297123,1297124,1297125,1297126,1297127,1297128,1297129,1297130,1297131,1297132,1297133,1297134,1297135,1297136,1297137,1297138,1297139,1297140,1297141,1297142,1297143,1306532,1306546,1317964|4:16729,16741,16746,18454,18456,18457,18458,20848,20849,20853,20854,20855,20872,20873,20874,20876,21161,22759,22795,22797,22866,22926,22927,22928,23636,23637,23638,23639,23650,23652,23653,23666,23667,23707,23708,23709,23710,24399,24703,26087,27586,27587,27589,27590,27829,27830,27832,28205,28207,28208,28209,28219,28220,28221,28222,28223,28224,28242,28243,28244,1227724,1252347,1252348,1252349,1252350,1254967,1254968,1254969,1254970,1255012,1255013,1255014,1255015,1255016,1292920,1292921,1292923,1292924,1292925,1292926,1292927,1292928,1292929,1292930,1292931,1292932,1292933,1292934,1292935,1292936,1292937,1292938,1292939,1292940,1292941,1292942,1292943,1292944,1292945,1292946,1292947,1292948,1292949,1292950,1292951,1292952,1292953,1292954,1292955,1292956,1292957,1292958,1292959,1292960,1292961,1292962,1292963,1292964,1292965,1292966,1292967,1292968,1292969,1292970,1292971,1292972,1292973,1292974,1292975,1292976,1292977,1292978,1292979,1292980,1292981,1292982,1292983,1292984,1292985,1292986,1292987,1292988,1293849,1293850,1299914,1299915,1299916,1299917,1306520,1306521,1306522,1306523,1306524,1306525,1306526,1306527,1306528,1306529,1306530,1306531,1306533,1306534,1306535,1306536,1306537,1306538,1306539,1306540,1306541,1306542,1306543,1306544,1306545,1306547|5:22967"
-- 0.36.1: Symbole der Rezepte in WoW Forever (Daten von Wowhead, Stand 26.11.2026): Symbol:Zauber-Kennungen|...
-- Das Spiel gibt fuer Herstellungs-Zauber nur ein Platzhalter-Symbol heraus; das Berufsfenster zeigt das des Items.
NL.REC_ICONS = "10prof_portabletable_alchemy01:1263078|10prof_table_tailoring01:1263032|ability_creature_poison_02:1259341|ability_druid_nourish:1306524|ability_hunter_pet_gorilla:26011|ability_mage_improvedpolymorph:1266913|ability_rogue_sprint:9964|achievement_bg_killflagcarriers_grabflag_capit:1286792|achievement_cooking_masteroftheoven:1263067|inv_10_alchemy2_quenchingfluid_color1:1259345|inv_10_alchemy2_quenchingfluid_color2:1259342|inv_10_alchemy2_quenchingfluid_color3:1259344|inv_10_alchemy2_quenchingfluid_color4:1259343|inv_10_alchemy_incenseholder_color1:1263001|inv_10_enchanting2_magicswirl_bronze:1230643|inv_10_inscription_runedwrithebark_color1:1306532|inv_10_misc_dragonorb_color1:1249070|inv_10_skinning_leather_rarehide_color1:1263031|inv_10_specialization_professionbook_engineering_color1:1263083|inv_ability_totemicshaman_surgingtotem:1306523|inv_alchemy_80_potion02blue:1251752|inv_alchemy_80_potion02yellow:1251753|inv_alchemy_90_cauldron:1263005|inv_ammo_arrow_06:1293849|inv_ammo_bullet_01:12596,12621|inv_ammo_bullet_02:3920,3930,3947|inv_ammo_bullet_03:19800|inv_ammo_bullet_06:1293850|inv_ammo_firetar:7213|inv_axe_03:9995|inv_axe_04:1252366|inv_axe_05:16970,17041|inv_axe_06:21913|inv_axe_09:16994,1252361|inv_axe_12:16969,16991,20897,23653|inv_axe_14:9993|inv_axe_17:2741,3500|inv_axe_21:9987|inv_axe_23:2738|inv_axe_2h_raidhyjalc60_d_01:1306534|inv_banner_01:10531|inv_banner_03:1229504,1263425|inv_battery_01:12591|inv_battery_02:12584,1293088|inv_belt_01:3778,16647|inv_belt_02:2661,4097,6702|inv_belt_03:2666,3766,3775,19070,19092,1255021,1257445,1297124|inv_belt_04:3753,3763,8772,1255033,1255049,1255142,1257469|inv_belt_05:8776,1255141|inv_belt_06:3767,3864,9206,12903,1255078,1255137,1255139,1306541,1308178,1308179|inv_belt_07:1257466|inv_belt_08:1252308,1252323,1257444|inv_belt_09:3779,7955,23662,23703,1257447,1297127|inv_belt_11:16645,23632,1252341|inv_belt_13:20872,23710,1252309,1252324|inv_belt_14:24902|inv_belt_15:18402,1252263,1297130|inv_belt_16:18410,23628,27585,27588,1255031,1255138,1257462|inv_belt_17:3774,28474,1252262,1252264,1254985|inv_belt_18:1297136|inv_belt_20:1252305,1252320,1297133|inv_belt_22:8766,1252266,1254984,1254998|inv_belt_23:19072,1252265|inv_belt_24:8797,10507,23709,1255140|inv_belt_25:3863,1255079,1297121|inv_belt_26:22921,1255075|inv_belt_29:1252307,1252322|inv_belt_30:16643|inv_belt_31:22866|inv_belt_32:23707,1257470|inv_belt_33:1297139|inv_belt_34:1257448,1297142,1308180|inv_belt_37a:1252306,1252321,1255077,1257468|inv_belt_37b:1255035,1255080,1257449|inv_belt_37c:1254982|inv_belt_38b:1254978|inv_belt_39a:1255076,1257467|inv_belt_39c:1254983,1257446,1257464|inv_belt_43:1255034,1255081,1257369,1257388,1257391,1257471|inv_belt_43a:1255032,1257368,1257389,1257392|inv_belt_43b:1257393|inv_belt_43c:1257390|inv_belt_cloth_skybornec60_b_01:1301442,1301466|inv_belt_leather_raiddruidhyjalc60_d_01:1306526|inv_belt_leather_skybornec60_b_01:1301430,1301454|inv_belt_leather_skybornec60_b_02:1301436,1301460|inv_belt_mail_skybornec60_b_01:1301424,1301448|inv_blacksmith_anvil:1263041|inv_blacksmith_leystonehoofplates_orange:1286796|inv_blacksmithing_70_demonsteelbar:1317279|inv_blacksmithingalloys_red:1263071|inv_boot_cloth_raidmagehyjalc60_d_01:1292944|inv_boot_cloth_raidpriesthyjalc60_d_01:1292960,1292964|inv_boot_cloth_raidwarlockhyjalc60_d_01:1292980|inv_boot_cloth_skybornec60_b_01:1301444,1301469|inv_boot_leather_raiddruidhyjalc60_d_01:1292924,1292928,1292932,1292936|inv_boot_leather_raidroguehyjalc60_d_01:1292968|inv_boot_leather_skybornec60_b_01:1301432,1301456|inv_boot_leather_skybornec60_b_02:1301438,1301462|inv_boot_mail_raidhunterhyjalc60_d_01:1292940|inv_boot_mail_raidshamanhyjalc60_d_01:1292972,1292976,1299917|inv_boot_mail_skybornec60_b_01:1301426,1301450|inv_boot_plate_raidpaladinhyjalc60_d_01:1292948,1292952,1292956|inv_boot_plate_raidwarriorhyjalc60_d_01:1292984,1292988|inv_boots_01:3319,3331,3334,3513,3515,7817,9979,1252231,1252232,1302598|inv_boots_02:12905|inv_boots_03:3856|inv_boots_04:2149,1255045|inv_boots_05:2161,2167,3855,3860,10554,10558,12045,12073,12082,12088,18423,18437,19066,19435,24903,1255063,1255145,1257374,1257481,1257482|inv_boots_06:2158,1297128|inv_boots_07:9207,10566,19063,20853,1257472,1257480,1297131|inv_boots_08:9208,22922|inv_boots_09:2386,2401,3845,3847,1255121|inv_boots_chain_01:1252253|inv_boots_chain_02:1252255,1254994|inv_boots_chain_03:1252252,1252254,1252283,1255116|inv_boots_chain_04:1254972,1255009|inv_boots_chain_05:1252256,1255008,1255028,1255117|inv_boots_chain_06:1254971,1255042,1255047|inv_boots_chain_07:1254999|inv_boots_chain_08:24399|inv_boots_chain_10:23629|inv_boots_chain_11:1252229,1297134|inv_boots_chain_12:1254996,1254997,1255118,1297137|inv_boots_chain_13:1254995|inv_boots_christmas01:44953|inv_boots_cloth_01:1257371,1297125|inv_boots_cloth_02:24093,1257372,1257428|inv_boots_cloth_03:23664,1255043,1255143,1257370,1257427,1257484|inv_boots_cloth_04:28473,1255120,1297122|inv_boots_cloth_05:1257373|inv_boots_cloth_06:1257430,1257479|inv_boots_cloth_07:1255119|inv_boots_cloth_08:23705,1257375,1257426|inv_boots_cloth_11:1257483|inv_boots_cloth_14:1255060,1255061,1255144|inv_boots_cloth_17:1257490|inv_boots_cloth_19:1255064,1306542|inv_boots_cloth_20:1255062|inv_boots_cloth_21:1254979,1257429|inv_boots_cloth_22:1257432|inv_boots_cloth_25purple:1255046|inv_boots_cloth_26:1257431|inv_boots_cloth_29:1255103|inv_boots_leather_05red:1255146|inv_boots_leather_12:1255048|inv_boots_leather_cataclysm_b_02:1255044|inv_boots_mail_15v2:1255010,1255011|inv_boots_plate_01:9818,9968,16657,16665,1252230|inv_boots_plate_02:1252291,1306537|inv_boots_plate_03:16656,1252336|inv_boots_plate_05:1252299,1252314|inv_boots_plate_07:1297143|inv_boots_plate_08:16652,1297140|inv_boots_plate_09:20855|inv_boots_plate_19v1:1252297,1252312|inv_boots_plate_19v2:1252295,1252310|inv_boots_plate_19v3:1252298,1252313|inv_boots_plate_20v1:1252296,1252311|inv_box_01:8334|inv_box_birdcage_01:1266920|inv_bracer_02:1255000,1306530|inv_bracer_03:2663,2664|inv_bracer_04:9065|inv_bracer_05:6705,22923,24846|inv_bracer_06:3501,9202,10518|inv_bracer_07:2672,9201,9937,19052,20874,24123,28209,28221,28224,28244,1255050|inv_bracer_08:9059|inv_bracer_09:10533,19048,22759,1257435|inv_bracer_10:3777,7223|inv_bracer_11:19065|inv_bracer_12:3776,3841,24849|inv_bracer_13:16644,1257459,1257487,1257491|inv_bracer_14:1252332|inv_bracer_15:23399|inv_bracer_19:16649,1252339|inv_bracer_20b:1257461|inv_bracer_21b:1252333,1257460|inv_bracer_21c:1255053,1255054|inv_bracer_22:1255052|inv_bracer_22a:1252334,1255019,1255051,1257457|inv_bracer_22c:1252330|inv_bracer_23a:1252331,1254991,1257458|inv_bracer_23b:1255022,1257456|inv_bracer_25:1255002|inv_bracer_28a:1252284|inv_bracer_30:1254980|inv_bracer_31:1255001|inv_bracer_31a:1255003|inv_bracer_cloth_skybornec60_b_01:1301440,1301464|inv_bracer_leather_skybornec60_b_01:1301428,1301452|inv_bracer_leather_skybornec60_b_02:1301434,1301458|inv_bracer_mail_skybornec60_b_01:1301422,1301446|inv_camelot_camping_welcomingcampfire:1229737,1283400,1291341|inv_cask_02:11456|inv_chest-_cloth_skybornec60_b_01:1301439,1301463|inv_chest_chain:3321,3508,12260|inv_chest_chain_04:19077|inv_chest_chain_06:3511,19050,19054,1252282,1254975|inv_chest_chain_07:10650,16746,1252237,1252239,1252267,1252269|inv_chest_chain_08:2670,1252240,1252270|inv_chest_chain_09:2673,9197,1252236,1252238,1252241,1252268,1252271|inv_chest_chain_10:19104|inv_chest_chain_11:28242|inv_chest_chain_12:6703,6704,10511,16650|inv_chest_chain_14:9813,22813,22815,24136|inv_chest_chain_15:19051|inv_chest_chain_16:15293|inv_chest_chain_17:27587,27590|inv_chest_christmas01:44950|inv_chest_christmas02:44958|inv_chest_cloth_02:8770,1257378,1257408|inv_chest_cloth_03:18404,1257377,1257407|inv_chest_cloth_04:7624,12091,18406,18407,22902|inv_chest_cloth_06:8784,10544|inv_chest_cloth_07:18408,24091|inv_chest_cloth_08:18403,18447,28207,28219|inv_chest_cloth_09:18451|inv_chest_cloth_13:2403,12050|inv_chest_cloth_14:8786|inv_chest_cloth_16:8789|inv_chest_cloth_17:6690,1306540|inv_chest_cloth_18:2389,23666|inv_chest_cloth_20:1257486|inv_chest_cloth_21:7623,12077|inv_chest_cloth_23:7633|inv_chest_cloth_24:7643|inv_chest_cloth_25:8802,10520,12069|inv_chest_cloth_26:18414,1257381,1257411|inv_chest_cloth_29:6692|inv_chest_cloth_31:18456|inv_chest_cloth_32:1257376,1257406|inv_chest_cloth_37:3859,7630|inv_chest_cloth_38:12055,18457|inv_chest_cloth_39:2399|inv_chest_cloth_40:7629|inv_chest_cloth_42:12070|inv_chest_cloth_45:24940|inv_chest_cloth_46:18446|inv_chest_cloth_48:1257379,1257409|inv_chest_cloth_49:18436|inv_chest_cloth_51:18458,1257380,1257410|inv_chest_cloth_55:26407|inv_chest_cloth_56:26403|inv_chest_fur:2395,1255014,1255131|inv_chest_leather_01:1255097,1255101,1255133|inv_chest_leather_02:10525,24848,1255098,1255099,1255102|inv_chest_leather_03:2169,9196,10499,12048,24121,1255132|inv_chest_leather_04:4096,6661,19068|inv_chest_leather_06:10647,19086|inv_chest_leather_07:19076,19081,19102,24124,1255024,1255100,1255136|inv_chest_leather_08:3772,3773,19079,1255015,1255030,1255135|inv_chest_leather_09:2160,3761,8322|inv_chest_leather_10:2166,3762,1255134|inv_chest_leather_skybornec60_b_01:1301427,1301451|inv_chest_leather_skybornec60_b_02:1301433,1301457|inv_chest_mail_17v1:1254974|inv_chest_mail_skybornec60_b_01:1301421,1301445|inv_chest_plate01:1252289|inv_chest_plate03:2667,1252343|inv_chest_plate04:9788,9974|inv_chest_plate05:8367,9916|inv_chest_plate06:16667,19085,19098,24914|inv_chest_plate07:19095,24851,28480|inv_chest_plate08:15296,16642,24139,24703|inv_chest_plate09:28222,1252350|inv_chest_plate10:9959,9972,16663,16745|inv_chest_plate11:16731,1252344|inv_chest_plate15:2675|inv_chest_plate16:16648|inv_chest_wolf:2163,7126|inv_cooking_80_majorfeast:1262978|inv_crate_01:3928|inv_crate_02:19814|inv_crate_05:3965|inv_crate_06:3932|inv_crown_01:12092,16659,28481,1257400,1257401,1257402,1257403,1257404,1257405,1257413,1257414,1257415,1257416,1257417,1257418|inv_crown_02:1257494|inv_drink_04:21144|inv_drink_12:7836|inv_drink_14:23787|inv_drink_15:13028,1249957,1249958,1249959,1249960,1249961,1249962|inv_drink_15_color01:1249966|inv_drink_15_color03:1249964|inv_drink_15_color04:1249968|inv_drink_17:15861,15906,18243,18245,20626|inv_drink_19:15865,15910|inv_drink_21:1249963|inv_drink_21_color01:1249965|inv_drink_21_color04:1249967|inv_drink_milk_05:9513|inv_egg_03:8604|inv_egg_04:3376|inv_egg_05:19567,22704|inv_elemental_mote_mana:1245320|inv_enchant_formulagood_01:7443,7766,7771,7776,7782,7786,7859,7863,7867,13380,13419,13464,13522,13536,13612,13617,13620,13646,13653,13655,13687,13689,13698,13817,13841,13846,13868,13882,13898,13915,13931,13933,13945,13947,20008,20009,20010,20011,20012,20013,20014,20016,20020,20023,20024,20025,20028,20029,20030,20031,20033,20034,20035,20036,21931,1213622,1213626,1248458,1248459,1248460,1248497,1248498,1248500,1248510,1248511,1248528,1248599,1248607,1248636,1248645,1248661,1248665,1248668,1248757,1248760,1248805,1249019,1249057,1249058,1249059,1249060,1249071,1294054,1328948|inv_enchant_formulasuperior_01:20032,22749,22750,25072,25073,25074,25078,25079,25080,25083,25084,25086,1219577,1219578,1219579,1219580,1219581,1219587,1220623,1220624,1231164,1248640|inv_enchanting_modifiedcraftingreagent_indigo:1263082|inv_eng_bottledelements:1263056|inv_eng_mechanicalboomerang:1266925|inv_engineering_90_scope_blue:1306546|inv_engineering_loosetrigger:1266921|inv_fabric_linen_02:2963|inv_fabric_mageweave_03:3865|inv_fabric_moonrag_01:18560|inv_fabric_purplefire_02:18401|inv_fabric_silk_03:3839|inv_fabric_wool_03:2964|inv_gauntlets_03:16655|inv_gauntlets_04:3323,1252351|inv_gauntlets_05:2164,3325,3333,3336,3756,3764,3765,3771,3840,3843,3852,7156,7954,8804,9072,9074,9145,9148,10509,12053,18411,18412,18413,26279,1252234|inv_gauntlets_06:18454,28205,28220|inv_gauntlets_09:12071|inv_gauntlets_10:10619,1255129|inv_gauntlets_11:24847,24850,1252260,1252353,1252363,1257473,1306531|inv_gauntlets_12:24655,1252261,1255127,1297132|inv_gauntlets_13:1257438,1297135|inv_gauntlets_14:1255066|inv_gauntlets_15:1252258,1255039|inv_gauntlets_16:8782,19087,1257382,1257441|inv_gauntlets_17:3854,22869,1255040,1255041,1257383,1257474,1297123|inv_gauntlets_18:9146,12067,1255068,1255071,1297120|inv_gauntlets_19:3868,12066,22867,22868,1254987,1257384,1257475|inv_gauntlets_20:1255065,1257386,1257478|inv_gauntlets_21:18415,21943,1255038,1255130,1257387,1257463,1257477|inv_gauntlets_22:8780,23637,23708,1252301,1252316,1255067,1255070|inv_gauntlets_23:9149,19053,1257440|inv_gauntlets_24:3770,10542,19064,1255126,1255128,1257434,1297129|inv_gauntlets_25:18417,1254986,1297126|inv_gauntlets_26:16654,19084,20849,23704,1252257,1252259,1252303,1252318|inv_gauntlets_27:9928,24912,1255027,1257385,1257439|inv_gauntlets_28:28223,28243,1252294,1306538|inv_gauntlets_29:9954,11643,23633,1252287,1252337,1254989,1255036,1257436,1297141|inv_gauntlets_30:10630,16661,16741,1252304,1252319,1252338,1254977,1254988,1255037,1257437|inv_gauntlets_31:9820,9950,19049,19055,24122,24138,27589,1297138|inv_gauntlets_32:22711,1257476|inv_gauntlets_50:1252302,1252317|inv_gauntlets_51:1252300,1252315,1255069|inv_gauntlets_60:1255125|inv_gizmo_01:3944,3957,3971|inv_gizmo_02:3942,20219|inv_gizmo_03:3926,15255|inv_gizmo_04:19791|inv_gizmo_06:12755|inv_gizmo_07:3952,19815,1266939|inv_gizmo_08:12759|inv_gizmo_09:12899|inv_gizmo_bronzeframework_01:3953|inv_gizmo_electrifiedether:1266935|inv_gizmo_felironbomb:435964,435966|inv_gizmo_goblingtonkcontroller:1226206,1302161|inv_gizmo_hardenedadamantitetube:1226209,1266926|inv_gizmo_mithrilcasing_01:12599|inv_gizmo_mithrilcasing_02:435910,1266917|inv_gizmo_pipe_01:3938|inv_gizmo_pipe_02:3924|inv_gizmo_pipe_04:19795|inv_gizmo_rocketboot_01:8895|inv_gizmo_rocketbootextreme:1266941|inv_glove_cloth_raidmagehyjalc60_d_01:1292942|inv_glove_cloth_raidpriesthyjalc60_d_01:1292958,1292962|inv_glove_cloth_raidwarlockhyjalc60_d_01:1292978|inv_glove_cloth_skybornec60_b_01:1301441,1301465|inv_glove_leather_raiddruidhyjalc60_d_01:1292921,1292926,1292930,1292934|inv_glove_leather_raidroguehyjalc60_d_01:1292966|inv_glove_leather_skybornec60_b_01:1301429,1301453|inv_glove_leather_skybornec60_b_02:1301435,1301459|inv_glove_mail_raidhunterhyjalc60_d_01:1292938|inv_glove_mail_raidshamanhyjalc60_d_01:1292970,1292974,1299915|inv_glove_mail_skybornec60_b_01:1301423,1301447|inv_glove_plate_raidpaladinhyjalc60_d_01:1292946,1292950,1292954|inv_glove_plate_raidwarriorhyjalc60_d_01:1292982,1292986|inv_hammer_03:1252357|inv_hammer_04:3297,3495,16993|inv_hammer_05:6518,16973|inv_hammer_06:16984|inv_hammer_07:3494|inv_hammer_08:27830|inv_hammer_09:15292,16988|inv_hammer_10:1252362|inv_hammer_17:10009|inv_hammer_18:7408,9985,10003|inv_hammer_19:23650|inv_hammer_20:1317962,1317963,1317964|inv_hammer_23:17040|inv_hammer_unique_sulfuras:21161|inv_helm_armor_buckledhat_b_01_blue:1255017|inv_helm_cloth_skybornec60_b_01:1301532,1301540|inv_helm_leather_skybornec60_b_01:1301530,1301536|inv_helm_leather_skybornec60_b_02:1301528,1301538|inv_helm_mail_skybornec60_b_01:1301526,1301534|inv_helmet_02:16742|inv_helmet_03:3502,9935,16726|inv_helmet_04:10621|inv_helmet_08:3963,10632,20854|inv_helmet_09:1254968,1254969|inv_helmet_10:9970,9980,10546,24913,1252346|inv_helmet_13:16724|inv_helmet_15:10490,1255093,1255106|inv_helmet_20:10570,19088|inv_helmet_22:16658,23636,1252348|inv_helmet_23:16653|inv_helmet_24:16728,1252342,1255090|inv_helmet_25:9814,12717|inv_helmet_26:1255088,1257493|inv_helmet_27:3858,12086|inv_helmet_29:8760,12081,1255105,1257433|inv_helmet_30:12059,1255089|inv_helmet_31:3857,1255013,1255109|inv_helmet_32:1255016,1255092|inv_helmet_33:1255025,1255091,1255104,1255108|inv_helmet_34:18442,1254976|inv_helmet_35:9961,1252292|inv_helmet_36:3503,16729,1252250,1252280|inv_helmet_37:1252251,1252281|inv_helmet_38:1252248,1252278|inv_helmet_39:1252247,1252249,1252277,1252279,1252286,1254992|inv_helmet_40:10552|inv_helmet_44:3966,12622,24357|inv_helmet_47:3934,3940,3956,12587,12594,12607,12615,12618,12897,19794,19825,24356,1308183,1308184,1308185,1308186|inv_helmet_48:2162,9058,1255107|inv_helmet_49:12617,12758,12907|inv_helmet_58:28472|inv_helmet_60:12718|inv_helmet_63:18450|inv_ingot_01:2658|inv_ingot_02:2657|inv_ingot_03:3308,11479|inv_ingot_04:3973|inv_ingot_05:3304|inv_ingot_06:10097|inv_ingot_07:16153|inv_ingot_08:10098,11480|inv_ingot_bronze:2659|inv_ingot_eternium:17180|inv_ingot_iron:3307|inv_ingot_livingsteel:1249637|inv_ingot_mithril:14891|inv_ingot_steel:3569|inv_ingot_thorium:22967|inv_inscription_inkcerulean01:1249630|inv_inscription_inkgreen01:1249632|inv_inscription_inkpurple02:1249631|inv_inscription_papyrus:1249634|inv_jewelcrafting_delicatecopperwire:1266914|inv_jewelry_amulet_07:19819|inv_kilt_cloth_01:1255083|inv_kilt_cloth_04v4:1255085|inv_mace_01:2737|inv_mace_02:16983|inv_mace_08:2740,3296|inv_mace_107:435956|inv_mace_15:10001,1252355|inv_mace_1h_blacksmithing_b_01_black:1263073|inv_mace_1h_raidhyjalc60_d_01:1306535|inv_mechagon_spareparts:15633|inv_misc_ammo_bullet_01:8243,9062|inv_misc_ammo_gunpowder_01:19788|inv_misc_armorkit_01:7221|inv_misc_armorkit_02:9939|inv_misc_armorkit_05:22727|inv_misc_armorkit_07:10487,1255073,1255074|inv_misc_armorkit_09:19058,1254965,1254966|inv_misc_armorkit_12:8768|inv_misc_armorkit_15:2165,1255123,1255124|inv_misc_armorkit_16:3780,1255095,1255096|inv_misc_armorkit_17:2108,2152,3104,3811,10662|inv_misc_armorkit_20:16651|inv_misc_bag_01:3755,1257412,1257443,1257465,1257492,1257495|inv_misc_bag_02:6686|inv_misc_bag_05:1317958|inv_misc_bag_07:3813|inv_misc_bag_07_black:6695,1317961|inv_misc_bag_07_green:6693|inv_misc_bag_09:9194|inv_misc_bag_09_black:14932,1317959|inv_misc_bag_10:3757,5244|inv_misc_bag_10_black:12065,1317960|inv_misc_bag_10_green:3758|inv_misc_bag_10_red:6688,12079|inv_misc_bag_13:18455|inv_misc_bag_14:18445|inv_misc_bag_19:18405,1302604|inv_misc_bag_22:1227723|inv_misc_bag_26_spellfire:1227724|inv_misc_bag_30:1257013,1257017|inv_misc_bag_bigbagofenchantments:27660|inv_misc_bag_cenarionherbbag:27724|inv_misc_bag_corefelclothbag:26087,1306545|inv_misc_bag_enchantedmageweave:27658|inv_misc_bag_enchantedrunecloth:27659|inv_misc_bag_felclothbag:26086|inv_misc_bag_satchelofcenarius:27725|inv_misc_bag_soulbag:26085|inv_misc_bandage_01:7928|inv_misc_bandage_02:7929|inv_misc_bandage_05:1259347|inv_misc_bandage_06:1259348|inv_misc_bandage_09:1259349|inv_misc_bandage_11:18629,19082,1230117|inv_misc_bandage_12:18630|inv_misc_bandage_13:19071|inv_misc_bandage_14:3277|inv_misc_bandage_15:3275|inv_misc_bandage_17:3278|inv_misc_bandage_18:3276|inv_misc_bandage_19:10840|inv_misc_bandage_20:10841|inv_misc_bandana_01:8762,12072,18452|inv_misc_bandana_03:12084,18444,1306527|inv_misc_bell_01:1266912|inv_misc_birdbeck_02:2545|inv_misc_bomb_01:3937,3967,1266908,1266918,1317270|inv_misc_bomb_02:12603,1266922|inv_misc_bomb_03:23069|inv_misc_bomb_04:12754,15628|inv_misc_bomb_05:3950,19799,1266930|inv_misc_bomb_06:3919,3931,3946,8339,12586,23070,1266905,1266911,1266916,1266927|inv_misc_bomb_07:12619|inv_misc_bomb_08:3962,19790,1266929|inv_misc_bomb_09:3923,3941,1266906,1266910|inv_misc_book_13:1248754,1306522|inv_misc_bowl_01:2543,2547,3372,3373,3400,6416,6417,1250155,1250158,1294014|inv_misc_cape_01:22927,1306543|inv_misc_cape_02:3861,10562,22926|inv_misc_cape_03:7153,10574|inv_misc_cape_04:3862,9198|inv_misc_cape_05:19093|inv_misc_cape_06:22870|inv_misc_cape_07:2397,3760|inv_misc_cape_10:2159,2168,2402,18409|inv_misc_cape_11:6521,12616,18420,1266923|inv_misc_cape_13:1306544|inv_misc_cape_14:2387,3844|inv_misc_cape_16:28208|inv_misc_cape_17:28210|inv_misc_cape_18:18418,18422|inv_misc_cape_20:22928|inv_misc_claw_deepcrab_purple:1270635|inv_misc_clothscrap_01:1266938|inv_misc_dust_01:3918|inv_misc_dust_02:3929|inv_misc_dust_06:3945|inv_misc_enggizmos_01:1266933|inv_misc_enggizmos_02:23077,1266932|inv_misc_enggizmos_03:26443,1226208|inv_misc_enggizmos_04:23081,1266940|inv_misc_enggizmos_06:1266936,1266937|inv_misc_enggizmos_07:23486|inv_misc_enggizmos_08:23129|inv_misc_enggizmos_09:23079|inv_misc_enggizmos_10:9273,1266934|inv_misc_enggizmos_11:23078|inv_misc_enggizmos_12:23489,424641|inv_misc_enggizmos_13:23096,1230656|inv_misc_enggizmos_14:1266919|inv_misc_enggizmos_16:23082,1226207,1266943|inv_misc_enggizmos_20:28327|inv_misc_enggizmos_swissarmy:1266924|inv_misc_fish_01:18238|inv_misc_fish_02:20916|inv_misc_fish_03:18242|inv_misc_fish_04:7828,1319313|inv_misc_fish_05:6415|inv_misc_fish_06:18241|inv_misc_fish_07:7751|inv_misc_fish_13:18240|inv_misc_fish_19:18244|inv_misc_fish_20:18247,25704|inv_misc_fish_21:25954|inv_misc_fish_22:1247741|inv_misc_fish_24:7752|inv_misc_fish_27:7827|inv_misc_fish_30:7755|inv_misc_fish_32:7753|inv_misc_fish_69:1252566|inv_misc_flute_01:1245287|inv_misc_food_06:15933|inv_misc_food_08:2544|inv_misc_food_10:2542,3377,6413|inv_misc_food_115_condorsoup:1250144|inv_misc_food_117_heartysoup:1225762|inv_misc_food_122_steak:1250142|inv_misc_food_124_skewer:1250152|inv_misc_food_13:8607|inv_misc_food_14:3399|inv_misc_food_15:2550,3102,3413,18260|inv_misc_food_154_fish_77green:1295805|inv_misc_food_16:2548,2549,1295834|inv_misc_food_17:6418|inv_misc_food_18:2538,2540,3398,4094|inv_misc_food_26:9271|inv_misc_food_35:1225760|inv_misc_food_46:15935|inv_misc_food_47:3370,3397,15853,18246,22480,1250151|inv_misc_food_48:2546,2795,15856,15915|inv_misc_food_49:3371,15863,1250149|inv_misc_food_50:15855|inv_misc_food_60:6414|inv_misc_food_62:21143|inv_misc_food_63:22761,1225763|inv_misc_food_64:24418,24801|inv_misc_food_65:2539,2541,25659|inv_misc_food_66:21175|inv_misc_food_68:6412,1250156|inv_misc_food_72:6419|inv_misc_food_84_roastclefthoof:1225758|inv_misc_food_88_ravagernuggets:1225759|inv_misc_food_cooked_braisedturtle:1250145|inv_misc_food_cooked_fishcake:1250157,1270633|inv_misc_food_legion_fighterchow:1250147|inv_misc_food_legion_saltpeppershank:1250154|inv_misc_food_legion_spicedribroast:1250150|inv_misc_food_meat_cooked_01:1250148|inv_misc_food_meat_cooked_05:1250143|inv_misc_food_meat_cooked_06:1250146|inv_misc_food_meat_cooked_07:1250153|inv_misc_gear_06:3922|inv_misc_gem_01:1240943,1240944,1240945,1240946,1240947,1240950,1240951,1240953,1240954,1240955,1240956,1240957,1240958,1240961,1240962,1240964,1240965,1240966,1240967,1240968,1240969,1240972,1240973,1240976,1240977,1240979,1240980,1240981,1240982,1240985,1240986,1240988|inv_misc_gem_bloodstone_01:15596|inv_misc_gem_diamond_01:1249114|inv_misc_gem_ruby_01:1249112|inv_misc_gem_sapphire_01:1249107|inv_misc_giftwrap_03:1266907|inv_misc_head_dragon_01:3969,12624,19830|inv_misc_idol_04:1306525|inv_misc_key_03:19666|inv_misc_key_08:19669|inv_misc_key_11:19668|inv_misc_key_13:19667|inv_misc_leatherscrap_01:1229432|inv_misc_leatherscrap_02:22331|inv_misc_leatherscrap_03:2881|inv_misc_leatherscrap_05:20648|inv_misc_leatherscrap_07:20649|inv_misc_leatherscrap_08:20650|inv_misc_leatherscrap_11:1266909|inv_misc_magnet:1266942|inv_misc_missilelarge_blue:26420|inv_misc_missilelarge_green:26421|inv_misc_missilelarge_purple:1319157|inv_misc_missilelarge_red:26422|inv_misc_missilelarge_white:1319158|inv_misc_missilelarge_yellow:1319159|inv_misc_missilelargecluster_blue:26426|inv_misc_missilelargecluster_green:26427|inv_misc_missilelargecluster_purple:1319163|inv_misc_missilelargecluster_red:26428|inv_misc_missilelargecluster_white:1319164|inv_misc_missilelargecluster_yellow:1319165|inv_misc_missilesmall_blue:26416|inv_misc_missilesmall_green:26417|inv_misc_missilesmall_purple:1319154|inv_misc_missilesmall_red:26418|inv_misc_missilesmall_white:1319155|inv_misc_missilesmall_yellow:1319156|inv_misc_missilesmallcluster_blue:26423|inv_misc_missilesmallcluster_green:26424|inv_misc_missilesmallcluster_purple:1319160|inv_misc_missilesmallcluster_red:26425|inv_misc_missilesmallcluster_white:1319161|inv_misc_missilesmallcluster_yellow:1319162|inv_misc_monsterclaw_02:1252358|inv_misc_monsterclaw_03:1252367|inv_misc_monsterhead_03:18239,19793|inv_misc_monsterhead_04:8238|inv_misc_monsterscales_03:7953,9070,10656|inv_misc_net_01:12902|inv_misc_note_01:7793,20015,20017,20026,23799,23800,23801,23802,23803,23804,25081,25082,27837|inv_misc_orb_01:7222,11459|inv_misc_orb_02:17632|inv_misc_orb_04:1248748|inv_misc_orb_blue:1248745|inv_misc_pelt_bear_01:10482|inv_misc_pelt_bear_02:3817|inv_misc_pelt_bear_03:19047|inv_misc_pelt_wolf_01:3816|inv_misc_pelt_wolf_02:3818|inv_misc_plant_02:1228088|inv_misc_pocketwatch_01:9269|inv_misc_pocketwatch_02:3961|inv_misc_potiona2:1251733|inv_misc_potiona3:1251745,1262996|inv_misc_potiona6:1251739|inv_misc_potionsetc:1251730|inv_misc_potionsete:1251742|inv_misc_potionsetf:1251736|inv_misc_powder_black:12585|inv_misc_powder_iron:1262975|inv_misc_punchcards_white:1266893|inv_misc_quiver_01:9060|inv_misc_quiver_02:9193|inv_misc_quiver_07:14930|inv_misc_rune_05:17181|inv_misc_rune_06:1230161|inv_misc_screwdriver_02:12590|inv_misc_shell_01:6500|inv_misc_shell_02:6499|inv_misc_slime_01:7934,7935|inv_misc_spyglass_01:6458|inv_misc_spyglass_02:3959,3977,3978,3979,12597,12620,22793|inv_misc_stonetablet_05:17187|inv_misc_thread_eternium:435827|inv_misc_throwingball_01:23190|inv_misc_urn_01:3933,3972|inv_misc_wrench_01:7430|inv_mushroom_11:1248752|inv_musket_01:3960,11454,12589,12716,13240,1266915|inv_musket_04:26442|inv_pant_cloth_raidmagehyjalc60_d_01:1292941|inv_pant_cloth_raidpriesthyjalc60_d_01:1292957,1292961|inv_pant_cloth_raidwarlockhyjalc60_d_01:1292977|inv_pant_cloth_skybornec60_b_01:1301443,1301468|inv_pant_leather_raiddruidhyjalc60_d_01:1292920,1292925,1292929,1292933|inv_pant_leather_raidroguehyjalc60_d_01:1292965|inv_pant_leather_skybornec60_b_01:1301431,1301455|inv_pant_leather_skybornec60_b_02:1301437,1301461|inv_pant_mail_raidhunterhyjalc60_d_01:1292937|inv_pant_mail_raidshamanhyjalc60_d_01:1292969,1292973,1299914|inv_pant_mail_skybornec60_b_01:1301425,1301449|inv_pant_plate_raidpaladinhyjalc60_d_01:1292945,1292949,1292953|inv_pant_plate_raidwarriorhyjalc60_d_01:1292981,1292985|inv_pants_01:3850,12089,18441,19074,1255084,1255112,1257394,1257419|inv_pants_02:3759,7133,7147,9064,9068,10556,10560,12047,19073,19091,1255082|inv_pants_03:2662,2668,3324,9933,9957,16725,19107,1252233|inv_pants_04:3507,9931,9945,12259,16662,16730,16732,16744,20876,27829|inv_pants_05:3506,19060,19078,1255086|inv_pants_06:3851,3914,8799,12060,18419,18434,19059,23667,1255110,1255115,1257396,1257421,1257488|inv_pants_07:3842,9195|inv_pants_08:8758,18424,1257395,1257420|inv_pants_09:7135,12049,18421,18438,18439,19067,1257425|inv_pants_10:1255018,1255111,1257398,1257423|inv_pants_11:10548,12044,12046,12052,1257397,1257422|inv_pants_12:7149,10568,19075,19083|inv_pants_13:18440|inv_pants_14:10572,1255114|inv_pants_cloth_01:1257399,1257424|inv_pants_cloth_05:24901|inv_pants_cloth_08:1306528|inv_pants_cloth_14:24092|inv_pants_leather_01:1255113|inv_pants_leather_19:1255087|inv_pants_leather_21:1255029|inv_pants_leather_26:1255012|inv_pants_mail_05:1252242,1252244,1252272,1252274|inv_pants_mail_09:1254970,1254993|inv_pants_mail_10:1252275|inv_pants_mail_13:1252246,1252276,1252285|inv_pants_mail_15:24654,1254973|inv_pants_mail_16:1252243,1252273|inv_pants_mail_17:1252245|inv_pants_mail_36:1254967|inv_pants_plate_02:1252347|inv_pants_plate_04:1252340|inv_pants_plate_10:1252345|inv_pants_plate_15:1306539|inv_pants_plate_16:1252293|inv_pants_plate_21:24140,1252349|inv_pants_wolf:2153,19080,19097|inv_poison_mindnumbing:11473,24266,25124|inv_potion_01:3453,6501,7754,11452|inv_potion_02:2332|inv_potion_04:6624|inv_potion_05:22808|inv_potion_06:3171,7259|inv_potion_07:24367|inv_potion_08:3172|inv_potion_09:7255|inv_potion_10:8240,11465|inv_potion_100:25130|inv_potion_103:25126|inv_potion_104:25128|inv_potion_105:25129|inv_potion_106:1245246|inv_potion_107:1250791|inv_potion_109:17573|inv_potion_11:11451|inv_potion_113:1250793|inv_potion_114:1250794|inv_potion_115:1250795|inv_potion_116:1250796|inv_potion_12:3174|inv_potion_120:11453|inv_potion_126:1250789|inv_potion_128:1250780|inv_potion_13:7258,7841|inv_potion_137:24365|inv_potion_139:1250781|inv_potion_14:11468|inv_potion_150:1250782|inv_potion_16:7257|inv_potion_160:1250800|inv_potion_161:1250799|inv_potion_163:1250797|inv_potion_164:1250786|inv_potion_165:1250787|inv_potion_166:1250777|inv_potion_168:1250790|inv_potion_17:7179|inv_potion_18:3448|inv_potion_19:1251748|inv_potion_20:3454,17575|inv_potion_21:6618|inv_potion_22:17576|inv_potion_23:3449,17578|inv_potion_24:6617,17574|inv_potion_25:11464|inv_potion_26:17634|inv_potion_27:11477|inv_potion_28:11466|inv_potion_29:17555|inv_potion_30:11461|inv_potion_31:17572|inv_potion_32:17571|inv_potion_33:1251751|inv_potion_34:11458|inv_potion_35:4508|inv_potion_36:12609,1244645|inv_potion_37:1244646|inv_potion_38:7837,1244647|inv_potion_39:1244648|inv_potion_40:17557,1231583|inv_potion_41:17552,17637|inv_potion_42:2334|inv_potion_43:3450,1250801|inv_potion_44:7256,1250783,1250802|inv_potion_45:1250784|inv_potion_47:22732|inv_potion_48:11476,17638|inv_potion_49:1244431|inv_potion_50:1244432|inv_potion_51:1244433|inv_potion_52:1244434|inv_potion_53:11460,11478,1244435|inv_potion_54:1244436|inv_potion_55:7845|inv_potion_56:2329|inv_potion_57:3188|inv_potion_58:1250798|inv_potion_59:11472|inv_potion_62:3175,17635,26277|inv_potion_63:7183|inv_potion_64:3177|inv_potion_65:11450|inv_potion_66:17554|inv_potion_67:4942|inv_potion_68:17551|inv_potion_69:17570|inv_potion_70:2331|inv_potion_71:3173|inv_potion_72:3452|inv_potion_73:11448|inv_potion_74:17553|inv_potion_76:17580,21923|inv_potion_77:1245250|inv_potion_78:3170|inv_potion_79:3176|inv_potion_80:3451|inv_potion_82:24368|inv_potion_83:15833,17577,24366|inv_potion_91:3230|inv_potion_92:2333,1244421|inv_potion_93:11449|inv_potion_94:11467|inv_potion_95:2335|inv_potion_97:17636,1250792|inv_potion_98:25125|inv_potion_99:25127|inv_potionc_1:1293560|inv_potionc_3:1293561|inv_potionc_4:1293562|inv_potionc_5:1293559|inv_potiond_2:1251731|inv_potiond_3:1251737|inv_potiond_6:1251743|inv_potione_2:1251747|inv_potione_4:1251734|inv_potione_6:1251740|inv_potionf_1:1251738|inv_potionf_3:1251744|inv_potionf_4:1251732|inv_qiraj_carapaceoldgod:1266928|inv_relics_idolofferocity:1249128|inv_relics_libramofgrace:1306521|inv_relics_libramofhope:1249006,1249152|inv_relics_totemofrage:1249015|inv_relics_totemofrebirth:1249154|inv_robotpet:1263034|inv_rod_enchantedadamantite:1249069|inv_scroll_03:12715|inv_scroll_05:12895|inv_scroll_09:448624|inv_shield_08:3968|inv_shield_1h_raidhyjalc60_d_01:1306536|inv_shield_22:27586|inv_shirt_02:3915|inv_shirt_04:8764,8791|inv_shirt_05:2385|inv_shirt_08:3871,12085,18416|inv_shirt_09:12056|inv_shirt_12:8465,8467|inv_shirt_13:7639|inv_shirt_16:3872|inv_shirt_black_01:3870,3873,12093|inv_shirt_blue_01:2394,7892|inv_shirt_green_01:2396,7893,21945|inv_shirt_grey_01:2406|inv_shirt_orange_01:12061,12064|inv_shirt_purple_01:12075|inv_shirt_red_01:2392,3866,8489,12080|inv_shirt_white_01:2393,8483|inv_shirt_yellow_01:3869|inv_shoulder_01:19094,24141|inv_shoulder_02:16646,18448,1257451|inv_shoulder_03:1252327,1254981|inv_shoulder_04:10564|inv_shoulder_05:3328,19090,1257455,1257485|inv_shoulder_06:3848,9147,19062,1255057|inv_shoulder_07:10516,19100|inv_shoulder_08:3768,7151,1255004,1255020|inv_shoulder_09:3330,3504,3505,3849,9952,15295,1252235,1255023,1257454,1257489|inv_shoulder_10:1252335,1306529|inv_shoulder_12:3769,9966,1252326,1255006|inv_shoulder_13:19101,23665,1252325|inv_shoulder_14:1254990|inv_shoulder_15:19103,24137|inv_shoulder_17:1255055,1255059|inv_shoulder_18:8774,10529,19061,19089,28482,1255007|inv_shoulder_19:23663|inv_shoulder_20:16660,1252328|inv_shoulder_21:18449|inv_shoulder_22:9926,1252329,1257450|inv_shoulder_23:8793,9811,12078,16664,18453,20848,20873,24125,1255005,1257452|inv_shoulder_25:12074,12076,1255026,1255056,1257442,1257453|inv_shoulder_26:23706|inv_shoulder_27:8795|inv_shoulder_28:1252288|inv_shoulder_29:1252290|inv_shoulder_cloth_raidmagehyjalc60_d_01:1292943|inv_shoulder_cloth_raidwarlockhyjalc60_d_01:1292979|inv_shoulder_cloth_skybornec60_b_01:1301533,1301541|inv_shoulder_l_mail_raidhunterhyjalc60_d_01:1292939|inv_shoulder_leather_raiddruidhyjalc60_d_01:1292923,1292927,1292931,1292935|inv_shoulder_leather_raidroguehyjalc60_d_01:1292967|inv_shoulder_leather_skybornec60_b_01:1301531,1301537|inv_shoulder_leather_skybornec60_b_02:1301529,1301539|inv_shoulder_mail_raidshamanhyjalc60_d_01:1292971,1292975,1299916|inv_shoulder_mail_skybornec60_b_01:1301527,1301535|inv_shoulder_plate_raidpaladinhyjalc60_d_01:1292947,1292951,1292955|inv_shoulder_plate_raidwarriorhyjalc60_d_01:1292983,1292987|inv_shoulder_r_cloth_raidpriesthyjalc60_d_01:1292959,1292963|inv_shoulders_mail_warfrontsforsaken_d_01:1255058|inv_sigil_freya:446243|inv_spear_05:3958,1252352,1252364,1252368|inv_spear_07:10011|inv_spear_08:23639,1252354|inv_staff_01:7795,7818|inv_staff_02:14293,14809|inv_staff_07:14807|inv_staff_10:13628,14379|inv_staff_11:13702,14380|inv_staff_13:1249061|inv_staff_14:1249064|inv_staff_18:23071|inv_staff_19:20201,1248703|inv_staff_31:1248739|inv_staff_goldfeathered_01:7421|inv_stone_02:22757|inv_stone_grindingstone_01:3320,1230171|inv_stone_grindingstone_02:3326|inv_stone_grindingstone_03:3337|inv_stone_grindingstone_04:9920|inv_stone_grindingstone_05:16639|inv_stone_sharpeningstone_01:2660|inv_stone_sharpeningstone_02:2665|inv_stone_sharpeningstone_03:2674|inv_stone_sharpeningstone_04:9918|inv_stone_sharpeningstone_05:16641|inv_stone_weightstone_01:3115|inv_stone_weightstone_02:3116|inv_stone_weightstone_03:3117|inv_stone_weightstone_04:9921|inv_stone_weightstone_05:16640|inv_sword_04:2742|inv_sword_05:3497|inv_sword_07:16985,1306533|inv_sword_10:9997|inv_sword_11:16992|inv_sword_14:3292|inv_sword_17:16995|inv_sword_19:10015|inv_sword_20:3492,9986|inv_sword_21:9983|inv_sword_23:1252359|inv_sword_25:3496,9787|inv_sword_26:2739|inv_sword_30:10005,16978|inv_sword_36:3493|inv_sword_39:16990,23652|inv_sword_40:10007|inv_sword_41:17039|inv_sword_48:20890|inv_sword_51:27832|inv_tailoring_80_tidespraylinen:1263080|inv_tailoring_modifiedcraftingreagent_orange:1263079|inv_throwingaxe_01:3294|inv_throwingaxe_02:3293|inv_throwingaxe_05:3498|inv_torch_lit:1306520|inv_wand_03:1248461|inv_wand_04:1248509|inv_wand_05:1248505|inv_wand_07:14810,1248650|inv_wand_09:20051|inv_wand_14:1248515|inv_weapon_halberd_02:15294|inv_weapon_halberd_11:16971|inv_weapon_rifle_03:3925,19833|inv_weapon_rifle_05:22795,1306547|inv_weapon_rifle_06:3954|inv_weapon_rifle_07:3936,3939,3949,12595,12614,19792|inv_weapon_rifle_08:19796|inv_weapon_shortblade_01:1252365|inv_weapon_shortblade_04:3491|inv_weapon_shortblade_05:3295,6517,15972,15973,1252356,1252360|inv_weapon_shortblade_09:1245321|inv_weapon_shortblade_12:23638|inv_weapon_shortblade_14:8880,10013|item_elementiumbar:1306126|spell_arcane_manatap:1230564|spell_arcane_portaldarnassus:22797|spell_fire_fire:818,25146|spell_fire_fireball02:23066|spell_fire_flameblades:2656|spell_fire_flamebolt:12908|spell_fire_selfdestruct:12760,20222|spell_fire_volcano:10658,17559|spell_frost_chainsofice:7224|spell_frost_windwalkon:21940|spell_holy_greaterheal:7418,7420,7426,7428,7454,7457,7745,7748,7779,7788,7857,7861,13378,13421,13485,13501,13503,13529,13538,13607,13622,13626,13631,13635,13637,13640,13642,13644,13648,13657,13659,13661,13663,13693,13695,13700,13746,13794,13815,13822,13836,13858,13887,13890,13905,13917,13935,13937,13939,13941,13943,13948,1217189|spell_holy_holybolt:23507|spell_holy_removecurse:13262|spell_holy_sealofsacrifice:3273,3274,7924,10846,1240927,1240928,1240929,1240930|spell_ice_magicdamage:23067|spell_magic_polymorphchicken:12906|spell_nature_abolishmagic:17566,23068|spell_nature_acid_01:17561,17563|spell_nature_earthbind:17562|spell_nature_earthquake:2580|spell_nature_natureswrath:1248974|spell_nature_nullward:10660|spell_nature_polymorph:3955|spell_nature_strengthofearthtotem02:17560,17565|spell_shadow_detectinvisibility:23080|spell_shadow_mindbomb:19831,1266931|spell_shadow_sealofkings:28461,28462,28463,429348,435906,435908,435958,446179,446188,446191,446193,446194,446195,446226,446236,446237,446238,446851,448085,1255241,1270632|spell_shadow_shadetruesight:17564|spell_shaman_totemrecall:1248755|temp:2365,435610,435960,435969,435971,1250775,1308182|trade_alchemy:2259,3101,3464,11611,1249633|trade_alchemy_dpotion_a12:1250788|trade_alchemy_dpotion_a17:1250779|trade_alchemy_dpotion_a22:1250785|trade_alchemy_dpotion_a25:1250778|trade_alchemy_dpotion_c26:1251749|trade_alchemy_dpotion_d12:1250776,1251735|trade_alchemy_dpotion_d13:1251741|trade_alchemy_dpotion_d14:1251729|trade_blacksmithing:2018,3100,3538,9785|trade_engineering:4036,4037,4038,12656,1226210,1226211,1226212,1226213,1235230,1235244|trade_engraving:7411,7412,7413,13920|trade_mining:2575,2576,3564,10248|trade_tailoring:3908,3909,3910,12180,1224609,1224636,1224637,1224638,1224639"
function NL.RecipeIconName(id)
  if not NL.recIc then
    NL.recIc = {}
    for ic, l in NL.REC_ICONS:gmatch("([^:|]+):([%d,]+)") do
      for n in l:gmatch("%d+") do NL.recIc[n] = ic end
    end
  end
  id = tostring(id or "")
  if id:sub(1, 1) ~= "s" then return nil end
  return NL.recIc[id:sub(2)]
end
local QHEX = { [0] = "9d9d9d", [1] = "ffffff", [2] = "1eff00", [3] = "0070dd", [4] = "a335ee", [5] = "ff8000" }
function NL.RecipeQuality(id)
  if not NL.recQ then
    NL.recQ = {}
    for q, l in NL.REC_QUALITY:gmatch("(%d):([%d,]+)") do
      for n in l:gmatch("%d+") do NL.recQ[n] = tonumber(q) end
    end
  end
  id = tostring(id or "")
  if id:sub(1, 1) == "s" then return NL.recQ[id:sub(2)] or 1 end
  local n = tonumber(id:sub(2))
  local q = n and GetInfo and select(3, GetInfo(n)) -- (Items aelterer Spielversionen: so weit bekannt)
  return tonumber(q) or 1
end
-- 0.36: Seltenheiten wie im Spiel (Schlecht ... Legendaer); Rar als Schrift etwas heller (auf dunklem Grund lesbar)
NL.REC_QNAMES = { [0] = "Schlecht", [1] = "Gewöhnlich", [2] = "Selten", [3] = "Rar", [4] = "Episch", [5] = "Legendär" }
local QTXTHEX = { [3] = "2f8ef0" }
local function HexRGB(h) return tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255, tonumber(h:sub(5, 6), 16) / 255 end
local QRGB = {}
for q, h in pairs(QHEX) do QRGB[q] = { HexRGB(h) } end
NL.REC_QRGB = QRGB
local function QTextHex(q) return QTXTHEX[q] or QHEX[q] or "ffffff" end
NL.RecipeTextHex = QTextHex
-- Grossbuchstaben auch fuer Umlaute (strupper kennt nur A-Z)
local function UpperDE(s) return (strupper(s):gsub("ä", "Ä"):gsub("ö", "Ö"):gsub("ü", "Ü")) end
-- feine Linie, die nach rechts ausblendet (aeltere Spielversionen: einfarbig)
local function LineColor(t, r, g, b, a)
  t:SetColorTexture(1, 1, 1, 1)
  local ok = false
  if CreateColor and t.SetGradient then ok = pcall(t.SetGradient, t, "HORIZONTAL", CreateColor(r, g, b, a), CreateColor(r, g, b, 0)) end
  if not ok and t.SetGradientAlpha then ok = pcall(t.SetGradientAlpha, t, "HORIZONTAL", r, g, b, a, r, g, b, 0) end
  if not ok then t:SetColorTexture(r, g, b, a * 0.6) end
end
-- 0.36: Symbol eines Rezepts, sonst Fragezeichen. 0.36.1: zuerst aus der Tabelle (Symbol des hergestellten Items) -
-- das Spiel liefert fuer Herstellungs-Zauber nur einen Platzhalter; fuer Items (i...) deren Symbol aus dem Spiel
NL.recIcon = {}
NL.ICON_UNKNOWN = "Interface\\Icons\\INV_Misc_QuestionMark"
function NL.RecipeIcon(id)
  id = tostring(id or "")
  local t = NL.recIcon[id]
  if t then return t end
  local n = tonumber(id:sub(2))
  if not n then return NL.ICON_UNKNOWN end
  local nm = NL.RecipeIconName(id)
  if nm then
    t = "Interface\\Icons\\" .. nm
  elseif id:sub(1, 1) == "s" then
    if C_Spell and C_Spell.GetSpellTexture then local ok, v = pcall(C_Spell.GetSpellTexture, n); if ok then t = Plain(v) end end
    if not t and GetSpellTexture then local ok, v = pcall(GetSpellTexture, n); if ok then t = Plain(v) end end
    if not t and GetSpellInfo then local ok, _, _, v = pcall(GetSpellInfo, n); if ok then t = Plain(v) end end
  else
    if C_Item and C_Item.GetItemIconByID then local ok, v = pcall(C_Item.GetItemIconByID, n); if ok then t = Plain(v) end end
    if not t and GetItemIcon then local ok, v = pcall(GetItemIcon, n); if ok then t = Plain(v) end end
  end
  if not t then return NL.ICON_UNKNOWN end -- (nicht merken: kommt evtl. noch vom Server)
  NL.recIcon[id] = t
  return t
end
-- 0.36: Symbole der Berufe (Uebersicht)
NL.PROF_ICON = { ALC = "Trade_Alchemy", BS = "Trade_BlackSmithing", ENC = "Trade_Engraving", ENG = "Trade_Engineering",
  LW = "Trade_LeatherWorking", TAI = "Trade_Tailoring", COO = "INV_Misc_Food_15", FA = "Spell_Holy_SealOfSacrifice", MIN = "Trade_Mining",
  HER = "Trade_Herbalism", SKI = "INV_Misc_Pelt_Wolf_01", FIS = "Trade_Fishing" } -- (0.37: Sammelberufe und Angeln fuer die Seite "Mitglieder")
-- 0.36: Ansicht der Berufe-Seite, gespeichert (gilt fuer alle Charaktere des Accounts):
--   NexLootDB.recView = { sort = "q" | "name" | "online", hide = { [Seltenheit] = true } }
function NL.RecView()
  local v = NexLootDB and NexLootDB.recView
  if type(v) ~= "table" then
    v = {}
    if NexLootDB then NexLootDB.recView = v end
  end
  if v.sort ~= "name" and v.sort ~= "online" then v.sort = "q" end
  if type(v.hide) ~= "table" then v.hide = {} end
  return v
end
function NL.ViaShort(v) return (v == ME) and T("du") or (tostring(v):match("^(%S+)") or tostring(v)) end
function NL.ViaLong(v) return (v == ME) and T("du") or tostring(v) end
function NL.RecipeHyperlink(id)
  local n = tostring(id):sub(2)
  if id:sub(1, 1) == "i" then return "item:" .. n end
  return "spell:" .. n
end
-- neu zeichnen, hoechstens alle 0,2 s (beim Abrufen kommen viele Listen kurz hintereinander)
function NL.RefreshProf()
  if not NL.RefreshProfPage or NL.rcRefreshSoon then return end
  NL.rcRefreshSoon = true
  C_Timer.After(0.2, function() NL.rcRefreshSoon = nil; NL.RefreshProfPage() end)
end
local function Plural(n, one, many) return (n == 1) and T(one) or T(many, n) end
local function Counts(n, m) return Plural(n, "1 Rezept", "%d Rezepte") .. " · " .. Plural(m, "1 Hersteller", "%d Hersteller") end

do
  local C = NL.C
  local w = NL.Page("NexLootProfFrame", "prof")
  NL.profWin = w
  local u = { q = "", prof = "", offset = 0 }
  NL.profUI = u
  local ROWS, RH = 12, 22 -- (0.36: eine Zeile weniger - darueber stehen jetzt Seltenheiten und Sortieren)
  local ZEBRA = { 0.118, 0.110, 0.157 } -- (0.36: jede zweite Zeile etwas heller)
  local GREY_LINE = { 0.545, 0.522, 0.627 }
  u.head = NL.Label(w, "GameFontNormalLarge", "Berufe und Rezepte", "TOPLEFT", 14, -14)
  NL.HeadColor(u.head)
  u.sub = NL.Label(w, "GameFontHighlightSmall", "Wer kann was herstellen? Tippen genügt. Rezept anklicken: alle, die es können. Farbig = online (auch als Twink), grau = offline.", "TOPLEFT", 14, -38)
  u.sub:SetWidth(720)
  u.sub:SetJustifyH("LEFT")
  NL.SetTC(u.sub, C.dim)
  -- Suchfeld (0.36: mit Lupe und Hinweis, solange es leer ist)
  u.box = NL.EditBox(w, 230, 24, "GameFontHighlight", 40)
  u.box:SetPoint("TOPLEFT", 14, -60)
  u.box:SetTextInsets(22, 6, 0, 0)
  u.lupe = u.box:CreateTexture(nil, "OVERLAY")
  u.lupe:SetSize(12, 12)
  u.lupe:SetPoint("LEFT", 7, 0)
  u.lupe:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
  u.lupe:SetVertexColor(0.6, 0.58, 0.67)
  u.hint = u.box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  u.hint:SetPoint("LEFT", 22, 0)
  NL.SetT(u.hint, "Rezept suchen …")
  NL.SetTC(u.hint, C.faint)
  local function Hint() u.hint:SetShown((u.box:GetText() or "") == "" and not u.box:HasFocus()) end
  u.box:SetScript("OnEditFocusGained", Hint)
  u.box:SetScript("OnEditFocusLost", Hint)
  u.box:SetScript("OnEnterPressed", function(self) self:ClearFocus(); NL.SearchRecipes(u.q) end)
  u.box:SetScript("OnTextChanged", function(self)
    Hint()
    local q = NL.CleanQuery(self:GetText() or "")
    if q == u.q then return end
    u.q, u.offset = q, 0
    NL.RefreshProfPage()
    -- die Gilde erst fragen, wenn kurz nicht mehr getippt wird (sonst eine Nachricht pro Buchstabe)
    u.typed = (u.typed or 0) + 1
    local n = u.typed
    if #q >= 3 then C_Timer.After(NL.TYPE_PAUSE, function() if u.typed == n and u.q == q then NL.SearchRecipes(q) end end) end
  end)
  -- 0.36: Knopf mit Pfeil, der eine Auswahlliste oeffnet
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
  u.profBtn = DropButton("Alle Berufe", 180, 24)
  u.profBtn:SetPoint("LEFT", u.box, "RIGHT", 8, 0)
  u.onlineBtn = FlatButton(w, "nur online", 90, 24)
  u.onlineBtn:SetPoint("LEFT", u.profBtn, "RIGHT", 8, 0)
  u.onlineBtn:SetScript("OnClick", function(self) u.online = not u.online; self:SetActive(u.online); u.offset = 0; NL.RefreshProfPage() end)
  u.status = w:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  u.status:SetPoint("LEFT", u.onlineBtn, "RIGHT", 10, 0)
  u.status:SetPoint("RIGHT", w, "RIGHT", -14, 0)
  u.status:SetJustifyH("RIGHT")
  u.status:SetWordWrap(false)
  NL.SetTC(u.status, C.dim)
  function NL.SetProfFilter(key)
    u.prof, u.offset = key or "", 0
    u.profBtn:SetLabel(u.prof == "" and "Alle Berufe" or NL.ProfLabel(u.prof))
    if u.prof ~= "" then NL.PullRecipes(u.prof) end
    NL.RefreshProfPage()
  end
  u.profBtn:SetScript("OnClick", function(self)
    local rows = NL.RecipeOverview(u.online)
    local entries = { { text = T("Alle Berufe"), value = "", active = u.prof == "" } }
    for _, r in ipairs(rows) do
      entries[#entries + 1] = { text = format("%s |cff8a8a8a(%d)|r", NL.ProfLabel(r.key), r.n), value = r.key, active = u.prof == r.key }
    end
    NL.Dropdown(self, entries, NL.SetProfFilter, { width = 190 })
  end)

  -- 0.36: Seltenheiten ein-/ausblenden (Klick auf den Kasten) - gespeichert in NexLootDB.recView.hide
  u.qLabel = NL.Label(w, "GameFontHighlightSmall", "Seltenheit", "TOPLEFT", 14, -98)
  NL.SetTC(u.qLabel, C.faint)
  local QRGB, QTextHex = NL.REC_QRGB, NL.RecipeTextHex
  local function QText(q) local h = QTextHex(q); return tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255, tonumber(h:sub(5, 6), 16) / 255 end
  local function PaintChip(b)
    NL.FlatLook(b) -- (0.40: auch im Classic-Look flach, in der Farbe der Seltenheit)
    local c = QRGB[b.q] or QRGB[1]
    if b.off then
      NL.SetBG(b, b.hover and C.hover or C.box)
      NL.SetBD(b, b.hover and C.line2 or C.line)
      local g = b.hover and 0.56 or 0.42
      b.label:SetTextColor(g, g * 0.95, g * 1.12)
      b.sw:SetBackdropColor(0, 0, 0, 0)
      b.sw:SetBackdropBorderColor(0.42, 0.40, 0.48, 1)
    else
      local white = (b.q == 1)
      b:SetBackdropColor(c[1], c[2], c[3], b.hover and (white and 0.16 or 0.22) or (white and 0.06 or 0.10))
      b:SetBackdropBorderColor(c[1], c[2], c[3], b.hover and 0.8 or (white and 0.32 or 0.45))
      b.label:SetTextColor(QText(b.q))
      b.sw:SetBackdropColor(c[1], c[2], c[3], 1)
      b.sw:SetBackdropBorderColor(0, 0, 0, 0.6)
    end
  end
  local function Recipes(n) return (n == 1) and T("1 Rezept") or T("%d Rezepte", n or 0) end
  local function ChipTip(b)
    local name = T(NL.REC_QNAMES[b.q] or "?")
    GameTooltip:SetOwner(b, "ANCHOR_NONE")
    GameTooltip:ClearAllPoints()
    GameTooltip:SetPoint("TOPLEFT", b, "BOTTOMLEFT", 0, -2)
    if b.off then
      GameTooltip:SetText(T("%s: ausgeblendet", name), 1, 0.82, 0)
      local ex, line = u.qex and u.qex[b.q], Recipes(b.n)
      if ex and ex[1] then line = line .. ", " .. T("z. B. %s", ex[2] and (ex[1] .. ", " .. ex[2]) or ex[1]) end
      GameTooltip:AddLine(line, 1, 1, 1, true)
      GameTooltip:AddLine(T("Klick: wieder anzeigen"), 0.3, 0.81, 0.42)
    else
      local r, g, bl = QText(b.q)
      GameTooltip:SetText(name .. ": " .. Recipes(b.n), r, g, bl)
      GameTooltip:AddLine(T("Klick: ausblenden"), 0.3, 0.81, 0.42)
    end
    GameTooltip:AddLine(T("Bleibt gespeichert, auch nach /reload."), 0.6, 0.58, 0.67)
    GameTooltip:Show()
  end
  u.chips = {}
  for q = 5, 0, -1 do
    local b = FlatButton(w, "", 60, 21)
    b.q = q
    b.label:ClearAllPoints()
    b.label:SetPoint("LEFT", 21, 0)
    b.label:SetWordWrap(false)
    b.sw = CreateFrame("Frame", nil, b, "BackdropTemplate")
    b.sw:SetSize(8, 8)
    b.sw:SetPoint("LEFT", 8, 0)
    b.sw:SetBackdrop(FLAT)
    b.Paint = PaintChip
    b:SetScript("OnClick", function(self) NL.ToggleRecipeQuality(self.q); if self.hover then ChipTip(self) end end)
    b:SetScript("OnEnter", function(self) self.hover = true; self:Paint(); ChipTip(self) end)
    b:SetScript("OnLeave", function(self) self.hover = false; self:Paint(); GameTooltip:Hide() end)
    b:Paint()
    b:Hide()
    u.chips[#u.chips + 1] = b
  end
  function NL.ToggleRecipeQuality(q)
    local v = NL.RecView()
    v.hide[q], u.offset = (not v.hide[q]) or nil, 0
    NL.RefreshProfPage()
  end
  -- 0.36: Sortieren - gespeichert in NexLootDB.recView.sort
  local SORTS = { { "q", "Seltenheit", "Seltenheit (beste zuerst)" }, { "name", "Name (A-Z)", "Name (A-Z)" }, { "online", "Online zuerst", "Online zuerst" } }
  local function SortLabel(k) for _, s in ipairs(SORTS) do if s[1] == k then return s[2] end end return SORTS[1][2] end
  u.sortBtn = DropButton("Seltenheit", 150, 22)
  u.sortBtn:SetPoint("TOPRIGHT", -14, -92)
  u.sortLabel = w:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  u.sortLabel:SetPoint("RIGHT", u.sortBtn, "LEFT", -8, 0)
  NL.SetT(u.sortLabel, "Sortieren")
  NL.SetTC(u.sortLabel, C.faint)
  function NL.SetRecipeSort(k)
    if k ~= "q" and k ~= "name" and k ~= "online" then return end
    NL.RecView().sort, u.offset = k, 0
    NL.RefreshProfPage()
  end
  u.sortBtn:SetScript("OnClick", function(self)
    local cur, entries = NL.RecView().sort, {}
    for _, s in ipairs(SORTS) do entries[#entries + 1] = { text = T(s[3]), value = s[1], active = cur == s[1] } end
    NL.Dropdown(self, entries, NL.SetRecipeSort, { width = 180, right = true })
  end)

  -- Liste (Mausrad blaettert, Strg + Mausrad aendert die Fenstergroesse)
  u.list = Panel(w, C.box, 1)
  u.list:SetPoint("TOPLEFT", 14, -122)
  u.list:SetPoint("TOPRIGHT", -14, -122)
  u.list:SetHeight(ROWS * RH + 8)
  u.list:EnableMouseWheel(true)
  u.list:SetScript("OnMouseWheel", function(self, delta)
    if NL.WheelScale(self, delta) then return end
    u.offset = (u.offset or 0) - delta * 3
    NL.RefreshProfPage()
  end)
  u.track = u.list:CreateTexture(nil, "ARTWORK")
  u.track:SetPoint("TOPRIGHT", -3, -4)
  u.track:SetSize(4, ROWS * RH)
  u.track:SetColorTexture(1, 1, 1, 0.05)
  u.thumb = u.list:CreateTexture(nil, "OVERLAY")
  u.thumb:SetWidth(4)
  u.thumb:SetColorTexture(1, 1, 1, 0.25)
  u.rows = {}
  for r = 1, ROWS do
    local row = CreateFrame("Button", nil, u.list, "BackdropTemplate")
    row:SetPoint("TOPLEFT", 4, -4 - (r - 1) * RH)
    row:SetPoint("TOPRIGHT", -10, -4 - (r - 1) * RH)
    row:SetHeight(RH)
    row:SetBackdrop({ bgFile = WHITE }) -- (0.37.2: ohne Rand)
    row.bgc = C.box
    -- 0.36: Symbol mit Rand in der Farbe der Seltenheit
    row.icon = CreateFrame("Frame", nil, row, "BackdropTemplate")
    row.icon:SetSize(20, 20)
    row.icon:SetPoint("LEFT", 5, 0)
    row.icon:SetBackdrop(FLAT)
    row.icon:SetBackdropColor(0, 0, 0, 1)
    row.tex = row.icon:CreateTexture(nil, "ARTWORK")
    row.tex:SetPoint("TOPLEFT", 1, -1)
    row.tex:SetPoint("BOTTOMRIGHT", -1, 1)
    row.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    row.icon:Hide()
    row.line = row:CreateTexture(nil, "ARTWORK") -- (Kopfzeilen: feine Linie)
    row.line:SetHeight(1)
    row.line:Hide()
    row.bar = row:CreateTexture(nil, "OVERLAY") -- (unter der Maus: Streifen links in der Farbe der Seltenheit)
    row.bar:SetPoint("TOPLEFT", 0, 0)
    row.bar:SetPoint("BOTTOMLEFT", 0, 0)
    row.bar:SetWidth(2)
    row.bar:Hide()
    row.a = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.a:SetPoint("LEFT", 34, 0)
    row.a:SetWidth(230)
    row.a:SetJustifyH("LEFT")
    row.a:SetWordWrap(false)
    row.b = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.b:SetPoint("LEFT", 272, 0)
    row.b:SetWidth(270)
    row.b:SetJustifyH("LEFT")
    row.b:SetWordWrap(false)
    row.tell = FlatButton(row, "Anflüstern", 90, 18)
    row.tell:SetPoint("RIGHT", -2, 0)
    row.tell:SetScript("OnClick", function(self) NL.TellCrafterOf(self:GetParent().rowData, self) end)
    row.n = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall") -- 0.33: "+2 weitere" (Klick zeigt alle)
    row.n:SetPoint("RIGHT", row.tell, "LEFT", -6, 0)
    row.n:SetWidth(64)
    row.n:SetJustifyH("RIGHT")
    row.n:SetWordWrap(false)
    row:SetScript("OnEnter", function(self)
      local d = self.rowData
      if not d or d.kind == "head" then return end
      NL.SetBG(self, C.hover)
      if d.kind ~= "rec" then return end
      local h = d.h
      local c = QRGB[h.q or 1] or QRGB[1]
      self.bar:SetColorTexture(c[1], c[2], c[3], 1)
      self.bar:Show()
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      local ok = pcall(GameTooltip.SetHyperlink, GameTooltip, NL.RecipeHyperlink(h.id))
      if not ok then GameTooltip:SetText(h.name or h.id) end
      GameTooltip:AddLine(" ")
      GameTooltip:AddLine(T("Können das:"), 1, 0.82, 0)
      for i, c in ipairs(h.c) do
        if i > 12 then GameTooltip:AddLine(T("… und %d weitere", #h.c - 12), 0.6, 0.6, 0.6) break end
        local name = (c.who == ME) and T("du") or c.who
        local sk = c.s and (" " .. c.s) or ""
        if c.online then GameTooltip:AddLine((c.who == ME and name or ColorName(c.who)) .. "|cff9a94ab" .. sk .. "|r  |cff4ccf6a" .. (c.via and T("online als %s", NL.ViaLong(c.via)) or T("online")) .. "|r")
        else GameTooltip:AddLine("|cff8a8a8a" .. name .. sk .. "|r") end
      end
      GameTooltip:AddLine(T("Klick: alle, die das können · Shift-Klick: in den Chat"), 0.6, 0.58, 0.67)
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function(self) NL.SetBG(self, self.bgc or C.box); self.bar:Hide(); GameTooltip:Hide() end)
    row:SetScript("OnClick", function(self)
      local d = self.rowData
      if not d then return end
      if d.kind == "prof" then NL.SetProfFilter(d.key)
      elseif d.kind == "rec" and IsModifiedClick and IsModifiedClick("CHATLINK") then NL.LinkRecipe(d.h)
      elseif d.kind == "rec" then GameTooltip:Hide(); NL.CraftersMenu(d.h, self.b) end -- 0.33: alle, die es koennen
    end)
    row:Hide()
    u.rows[r] = row
  end
  u.empty = u.list:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  u.empty:SetPoint("CENTER", 0, 0)
  u.empty:SetWidth(620)
  NL.SetTC(u.empty, C.dim)
  u.more = w:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  u.more:SetPoint("TOPLEFT", u.list, "BOTTOMLEFT", 2, -4)
  NL.SetTC(u.more, C.faint)
  u.prev = FlatButton(w, "<", 26, 20)
  u.prev:SetPoint("TOPRIGHT", u.list, "BOTTOMRIGHT", -32, -4)
  u.next = FlatButton(w, ">", 26, 20)
  u.next:SetPoint("LEFT", u.prev, "RIGHT", 6, 0)
  u.prev:SetScript("OnClick", function() u.offset = (u.offset or 0) - ROWS; NL.RefreshProfPage() end)
  u.next:SetScript("OnClick", function() u.offset = (u.offset or 0) + ROWS; NL.RefreshProfPage() end)

  -- eigene Berufe
  u.mineHead = NL.Label(w, "GameFontNormalSmall", "DEINE BERUFE", "TOPLEFT", u.list, "BOTTOMLEFT", 0, -30)
  NL.SetTC(u.mineHead, C.faint)
  u.mine = w:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  u.mine:SetPoint("TOPLEFT", u.mineHead, "BOTTOMLEFT", 0, -4)
  u.mine:SetWidth(720)
  u.mine:SetJustifyH("LEFT")
  u.keep = w:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  u.keep:SetPoint("BOTTOMLEFT", 14, 12)
  u.keep:SetWidth(720)
  u.keep:SetJustifyH("LEFT")
  NL.SetTC(u.keep, C.faint)

  function NL.MyProfsText()
    local profs = NL.MyProfs()
    local mine = NexLootDB and type(NexLootDB.myRecipes) == "table" and NexLootDB.myRecipes[ME] or {}
    local parts = {}
    for _, key in ipairs({ "ALC", "BS", "ENC", "ENG", "LW", "TAI", "COO", "FA", "MIN" }) do
      if profs[key] then
        local e = type(mine) == "table" and mine[key]
        local n = 0
        for _ in tostring(type(e) == "table" and e.l or ""):gmatch("[^,]+") do n = n + 1 end
        if n > 0 then parts[#parts + 1] = T("%s %d: |cffffffff%d Rezepte|r", NL.ProfLabel(key), profs[key], n)
        else parts[#parts + 1] = T("%s %d: |cffffd100noch nicht erfasst - Berufsfenster einmal öffnen|r", NL.ProfLabel(key), profs[key]) end
      end
    end
    if #parts == 0 then return T("Keine Herstellungsberufe.") end
    return table.concat(parts, "   ·   ")
  end
  -- Hersteller in einer Zeile: online zuerst (in Klassenfarbe, 0.36: mit gruenem Punkt), offline grau, hoechstens 3
  local DOT = "|TInterface\\FriendsFrame\\StatusIcon-Online:9:9:0:0|t "
  local function Makers(h)
    local parts = {}
    for i, c in ipairs(h.c) do
      if i > 3 then break end -- (0.33: "+N weitere" steht rechts daneben, row.n)
      local sk = c.s and (" |cff9a94ab" .. c.s .. "|r") or ""
      if c.who == ME then parts[#parts + 1] = "|cffffd100" .. T("du") .. "|r" .. sk
      elseif c.online then parts[#parts + 1] = DOT .. ColorName(c.who) .. sk .. (c.via and (" |cff4ccf6a(" .. NL.ViaShort(c.via) .. ")|r") or "")
      else parts[#parts + 1] = "|cff8a8a8a" .. c.who .. (c.s and (" " .. c.s) or "") .. "|r" end
    end
    return table.concat(parts, "    ")
  end
  local function Busy()
    local now = GetTime()
    local s, p = NL.search, NL.rcPulling
    if s and not s.done and u.q ~= "" and u.q:find(s.q, 1, true) then return true end
    if p and p.key == u.prof and now - p.at < NL.RCP_WAIT then return true end
    return false
  end
  -- 0.36: Kaesten der Seltenheiten (nur die, die vorkommen oder ausgeblendet sind); zu eng: ohne "Seltenheit"
  local function LayoutChips(qn, hide)
    local shown, total = {}, 0
    for _, b in ipairs(u.chips) do
      local n = qn[b.q] or 0
      if n > 0 or hide[b.q] then
        b.off, b.n = hide[b.q] and true or false, n
        b.label:SetText(T(NL.REC_QNAMES[b.q] or "?") .. "  |cff" .. (b.off and "5d586b" or "9a94ab") .. n .. "|r")
        b:SetWidth(math.floor((b.label:GetStringWidth() or 40) + 31))
        shown[#shown + 1] = b
        total = total + b:GetWidth() + 6
      else
        b:Hide()
      end
    end
    local ww = w:GetWidth() or 0
    if ww < 300 then ww = 750 end
    local room = ww - 14 - 150 - 8 - (u.sortLabel:GetStringWidth() or 50) - 16 - 14
    local withLabel = #shown > 0 and total + (u.qLabel:GetStringWidth() or 60) + 8 <= room
    u.qLabel:SetShown(withLabel)
    for i, b in ipairs(shown) do
      b:ClearAllPoints()
      if i > 1 then b:SetPoint("LEFT", shown[i - 1], "RIGHT", 6, 0)
      elseif withLabel then b:SetPoint("LEFT", u.qLabel, "RIGHT", 8, 0)
      else b:SetPoint("TOPLEFT", w, "TOPLEFT", 14, -92) end
      b:Paint()
      b:Show()
    end
  end
  function NL.RefreshProfPage()
    if not w:IsShown() or not NexLootDB then return end
    local v = NL.RecView()
    local list, nR, nM, all, qn, qex
    if u.q == "" and u.prof == "" then
      list, nR, nM, all, qn, qex = NL.RecipeOverview(u.online, v.hide)
    else
      local hits = NL.RecipeView(u.q, u.prof, u.online)
      local shown, makers = {}, {}
      nR, nM, all, qn, qex = 0, 0, 0, {}, {}
      for k, h in pairs(hits) do
        local q = NL.RecipeQuality(h.id)
        h.q = q
        qn[q] = (qn[q] or 0) + 1
        all = all + 1
        if v.hide[q] then
          NL.RecipeExample(qex, q, h.id)
        else
          shown[k] = h
          nR = nR + 1
          for _, c in ipairs(h.c) do makers[c.who] = true end
        end
      end
      for _ in pairs(makers) do nM = nM + 1 end
      list = NL.RecipeRows(shown, u.prof, v.sort)
    end
    u.qn, u.qex = qn, qex
    LayoutChips(qn, v.hide)
    u.sortBtn:SetLabel(SortLabel(v.sort))
    -- Streifen: jede zweite Zeile etwas heller (nach jeder Kopfzeile neu, beim Blaettern gleich)
    local z = 0
    for _, d in ipairs(list) do
      if d.kind == "head" then z = 0 else d.z = (z % 2 == 1); z = z + 1 end
    end
    local maxOff = math.max(0, #list - ROWS)
    u.offset = math.min(math.max(0, u.offset or 0), maxOff)
    for r = 1, ROWS do
      local row, d = u.rows[r], list[u.offset + r]
      row.rowData = d
      if d then
        row.tell:Hide()
        row.n:SetText("")
        row.line:Hide()
        row.bar:Hide()
        row.a:ClearAllPoints()
        row.bgc = d.z and ZEBRA or C.box
        if d.kind == "head" then
          row.icon:Hide()
          row.a:SetPoint("LEFT", 8, -3)
          row.a:SetText("|cff" .. (d.q and QTextHex(d.q) or "8b85a0") .. UpperDE(d.text) .. "|r" .. (d.n and ("  |cff6f6a80" .. d.n .. "|r") or ""))
          row.b:SetText("")
          local c = d.q and QRGB[d.q] or GREY_LINE
          row.line:ClearAllPoints()
          row.line:SetPoint("LEFT", row, "LEFT", 16 + (row.a:GetStringWidth() or 0), -3)
          row.line:SetPoint("RIGHT", row, "RIGHT", -6, -3)
          LineColor(row.line, c[1], c[2], c[3], d.q and 0.55 or 0.3)
          row.line:Show()
          row:EnableMouse(false)
        elseif d.kind == "prof" then
          row:EnableMouse(true)
          row.a:SetPoint("LEFT", 34, 0)
          row.tex:SetTexture("Interface\\Icons\\" .. (NL.PROF_ICON[d.key] or "INV_Misc_QuestionMark"))
          row.icon:SetBackdropBorderColor(0.33, 0.32, 0.37, 1)
          row.icon:Show()
          row.a:SetText(NL.ProfLabel(d.key))
          if d.n == 0 and (d.all or 0) > 0 then
            row.b:SetText("|cff8a8a8a" .. ((d.all == 1) and T("1 Rezept ausgeblendet") or T("%d Rezepte ausgeblendet", d.all)) .. "|r")
          elseif d.n == 0 then
            row.b:SetText("|cff8a8a8a" .. T("noch nichts bekannt - anklicken, NexLoot fragt die Gilde") .. "|r")
          else
            row.b:SetText("|cff9a94ab" .. Counts(d.n, d.makers) .. "|r" .. (d.online > 0 and ("  |cff4ccf6a" .. T("%d online", d.online) .. "|r") or ""))
          end
        else
          row:EnableMouse(true)
          row.a:SetPoint("LEFT", 34, 0)
          local h = d.h
          local q = h.q or NL.RecipeQuality(h.id)
          h.q = q
          local c = QRGB[q] or QRGB[1]
          row.tex:SetTexture(NL.RecipeIcon(h.id))
          if q <= 1 then row.icon:SetBackdropBorderColor(0.33, 0.32, 0.37, 1) else row.icon:SetBackdropBorderColor(c[1], c[2], c[3], 0.9) end
          row.icon:Show()
          local name = h.short or h.name
          row.a:SetText(name and ("|cff" .. QTextHex(q) .. name .. "|r") or ("|cff8a8a8a" .. T("wird geladen …") .. "|r"))
          row.b:SetText(Makers(h))
          row.n:SetText(#h.c > 3 and ("|cff9a94ab" .. T("+%d weitere", #h.c - 3) .. "|r") or "")
          local any = false
          for _, x in ipairs(h.c) do if x.online and x.who ~= ME and x.via ~= ME then any = true break end end
          row.tell:SetShown(any)
        end
        NL.SetBG(row, row.bgc)
        row:Show()
      else
        row:Hide()
      end
    end
    -- Bildlaufleiste
    if #list > ROWS then
      local th = math.max(12, ROWS * RH * ROWS / #list)
      u.thumb:SetHeight(th)
      u.thumb:ClearAllPoints()
      u.thumb:SetPoint("TOPRIGHT", u.list, "TOPRIGHT", -3, -4 - (ROWS * RH - th) * (u.offset / maxOff))
      u.thumb:Show(); u.track:Show()
    else
      u.thumb:Hide(); u.track:Hide()
    end
    local busy = Busy()
    u.empty:SetShown(#list == 0)
    if #list == 0 then
      if u.q ~= "" and #u.q < 3 and not next((NL.RecipeView(u.q, u.prof, false))) then NL.SetT(u.empty, "Weiter tippen …")
      elseif all > 0 then NL.SetT(u.empty, "Alles ausgeblendet. Klick oben auf eine Seltenheit, um sie wieder anzuzeigen.")
      elseif busy then NL.SetT(u.empty, "NexLoot fragt die Gilde …")
      elseif u.online then NL.SetT(u.empty, "Gerade ist niemand online, der so ein Rezept kann.")
      elseif u.q ~= "" then NL.SetT(u.empty, "Nichts gefunden. Gesucht wird in allem, was NexLoot kennt, und bei allen, die online sind (in deren Spielsprache).")
      else NL.SetT(u.empty, "Noch keine Rezepte für %s bekannt.", NL.ProfLabel(u.prof)) end
    end
    local st = (all > nR) and (T("%d von %d Rezepten", nR, all) .. " · " .. Plural(nM, "1 Hersteller", "%d Hersteller")) or Counts(nR, nM)
    u.status:SetText(st .. (busy and ("  |cff9a94ab" .. T("· fragt die Gilde …") .. "|r") or ""))
    u.more:SetText(#list > ROWS and T("Zeilen %d-%d von %d · Mausrad zum Blättern", u.offset + 1, math.min(#list, u.offset + ROWS), #list) or "")
    u.prev:SetShown(#list > ROWS)
    u.next:SetShown(#list > ROWS)
    u.prev:SetEnabled(u.offset > 0)
    u.next:SetEnabled(u.offset < maxOff)
    u.mine:SetText(NL.MyProfsText())
    local n = 0
    for who in pairs(type(NexLootDB.recipes) == "table" and NexLootDB.recipes or {}) do if who ~= ME then n = n + 1 end end
    if NL.RosterKeeper() then
      u.keep:SetText(T("Rezepte von %d Spielern", n)) -- (0.61.2: kurz)
    else
      u.keep:SetText(T("Rezepte von %d Spielern", n))
    end
  end
  w:SetScript("OnShow", function()
    if u.prof ~= "" then NL.PullRecipes(u.prof) end
    RequestGuildRoster() -- 0.34: wer ist gerade online (auch alle 30 s, solange die Seite offen ist)
    if not u.rosterTick and C_Timer.NewTicker then
      u.rosterTick = C_Timer.NewTicker(30, function() if w:IsShown() then RequestGuildRoster() end end)
    end
    NL.RefreshProfPage()
  end)
  w:SetScript("OnHide", function() if u.rosterTick then u.rosterTick:Cancel(); u.rosterTick = nil end end)
end

-- Anfluestern (Name wie im Spiel: "Vorname-Nachname" oder mit Leerzeichen, was eben funktioniert)
function NL.TellCrafter(h)
  if not h or h.who == ME then return end
  local target = (NL.whisperForm == "space") and h.who or (NL.rawName[h.who] or h.who:gsub(" ", "-", 1))
  NL.ChatTell(target)
end
-- Knopf "Anfluestern" einer Zeile: einer online -> gleich; mehrere -> Auswahl
function NL.TellCrafterOf(d, anchor)
  if not d or d.kind ~= "rec" then return end
  local on, seen = {}, {}
  for _, c in ipairs(d.h.c) do
    local to = c.via or c.who -- (0.34: online als Twink: den Twink anfluestern)
    if c.online and c.who ~= ME and to ~= ME and not seen[to] then seen[to] = true; on[#on + 1] = { who = to, c = c } end
  end
  if #on == 1 then NL.TellCrafter(on[1]) return end
  if #on == 0 then return end
  local entries = {}
  for _, x in ipairs(on) do
    local c = x.c
    entries[#entries + 1] = { text = ColorName(c.who) .. (c.s and (" |cff9a94ab" .. c.s .. "|r") or "") .. (c.via and (" |cff4ccf6a" .. T("als %s", c.via) .. "|r") or ""), value = x.who }
  end
  NL.Dropdown(anchor, entries, function(v) NL.TellCrafter({ who = v }) end, { width = 190 })
end
-- 0.33: Klick auf ein Rezept: alle, die es koennen (online zuerst); Name anklicken = anfluestern
function NL.CraftersMenu(h, anchor)
  if not h or type(h.c) ~= "table" or #h.c == 0 then return end
  local entries, byWho = {}, {}
  for _, c in ipairs(h.c) do
    local sk = c.s and (" |cff9a94ab" .. c.s .. "|r") or ""
    local text
    if c.who == ME then text = "|cffffd100" .. T("du") .. "|r" .. sk
    elseif c.online then text = ColorName(c.who) .. sk .. "  |cff4ccf6a" .. (c.via and T("online als %s", NL.ViaLong(c.via)) or T("online")) .. "|r"
    else text = "|cff8a8a8a" .. c.who .. (c.s and (" " .. c.s) or "") .. "  " .. T("offline") .. "|r" end
    entries[#entries + 1] = { text = text, value = c.who }
    byWho[c.who] = c
  end
  NL.Dropdown(anchor, entries, function(v)
    local c = byWho[v]
    if not c or c.who == ME then return end
    if c.via == ME then say(T("%s ist dein Twink.", c.who))
    elseif c.via then NL.TellCrafter({ who = c.via })
    elseif c.online then NL.TellCrafter(c) else say(T("%s ist gerade offline.", c.who)) end
  end, { width = 260 })
end
-- Shift-Klick: Rezept in den Chat
function NL.LinkRecipe(h)
  local link
  local n = tonumber(h.id:sub(2))
  if h.id:sub(1, 1) == "i" then link = GetInfo and select(2, GetInfo(n))
  else
    local f = (C_Spell and C_Spell.GetSpellLink) or GetSpellLink
    if f then local ok, v = pcall(f, n); if ok then link = v end end
  end
  NL.ChatInsert(link)
end

---------------------------------------------------------------
-- Events und Befehle
---------------------------------------------------------------
-- 0.32: Listen von Ehemaligen nach 90 Tagen ohne neue Nachricht vergessen
function NL.PruneOldRecipes()
  if not (NexLootDB and type(NexLootDB.recipes) == "table" and next(NL.rankOf)) then return end
  local old = time() - 90 * 86400
  for who, r in pairs(NexLootDB.recipes) do
    if who ~= ME and not NL.rankOf[who] and type(r) == "table" then
      for key, e in pairs(r) do
        if type(e) ~= "table" or (tonumber(e.rt) or tonumber(e.at) or 0) < old then r[key] = nil end
      end
      if not next(r) then NexLootDB.recipes[who] = nil end
    end
  end
end
do
  local f = CreateFrame("Frame")
  for _, e in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_UPDATE", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_DATA_SOURCE_CHANGED",
    "CRAFT_SHOW", "CRAFT_UPDATE", "GET_ITEM_INFO_RECEIVED", "PLAYER_LOGIN" }) do
    pcall(f.RegisterEvent, f, e)
  end
  f:SetScript("OnEvent", function(_, event)
    if event == "CRAFT_SHOW" or event == "CRAFT_UPDATE" then
      NL.ScanRecipesSoon("craft")
    elseif event == "GET_ITEM_INFO_RECEIVED" then
      if NL.profWin and NL.profWin:IsShown() and not NL.rcRedraw then
        NL.rcRedraw = true
        C_Timer.After(0.3, function() NL.rcRedraw = nil; NL.RefreshProf() end)
      end
    elseif event == "PLAYER_LOGIN" then
      C_Timer.After(60, function() NL.PruneOwnRecipes(); NL.ImportAltRecipes(); NL.PruneOldRecipes(); NL.RecipeNamesAfterLogin(); NL.RecipeDupeSweep() end)
    else
      NL.ScanRecipesSoon("ts")
    end
  end)
end

NL.SLASH = NL.SLASH or {}
local function OpenProf(rest)
  NL.ShowPage(NL.profWin)
  rest = strtrim(rest or "")
  local key
  for k in pairs(NL.CRAFT_PROFS) do if NL.Lower(NL.ProfLabel(k)) == NL.Lower(rest) then key = k end end
  if key then -- "/nex berufe verzauberkunst": den Beruf zeigen
    NL.profUI.box:SetText("")
    NL.SetProfFilter(key)
  elseif rest ~= "" then
    NL.profUI.box:SetText(rest)
    NL.SearchRecipes(rest)
  end
end
NL.SLASH["berufe"], NL.SLASH["beruf"], NL.SLASH["rezepte"], NL.SLASH["rezept"] = OpenProf, OpenProf, OpenProf, OpenProf
NL.SLASH["professions"], NL.SLASH["recipes"], NL.SLASH["recipe"], NL.SLASH["craft"] = OpenProf, OpenProf, OpenProf, OpenProf
