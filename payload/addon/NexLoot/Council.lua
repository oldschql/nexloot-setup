-- NexLoot: Loot Council (0.50) - Stimmen, Mehrheit, Loot der letzten 4 Wochen, Anwesenheit und die Uebersicht
-- der Seite "Loot Council", wenn keine Session laeuft
-- (Reihenfolge in NexLoot.toc. Gemeinsame Umgebung: siehe NexLoot.lua)
local _, ns = ...
setfenv(1, ns.E)
local pairs, ipairs, next, type, tostring, tonumber, math, string, table, format = pairs, ipairs, next, type, tostring, tonumber, math, string, table, format

---------------------------------------------------------------
-- Stimmen
--  * Abstimmen darf, wer das Recht "Loot Council" (V) hat - eine Stimme pro Item, nochmal klicken nimmt sie zurueck.
--  * CV <Item> <Spieler|->  an die Gruppe (wie alle Session-Nachrichten). Angezeigt werden die Stimmen nur dem Council,
--    dem Host und der Raidleitung; die Spieler sehen nur das Ergebnis ("Council 3:1").
--  * CVR <Item>  vom Host: Stimmen fuer das Item zuruecksetzen ("Neu abstimmen").
---------------------------------------------------------------
NL.LOOT_DAYS = 28 -- "Loot" und "Dabei": die letzten 4 Wochen

function NL.CanVote(name) return TEST.on or NL.Has(name or ME, "V") end
function NL.SeesVotes() return TEST.on or session.host == ME or NL.Has(ME, "V") or NL.Has(ME, "F") end
-- { [Kandidat] = Anzahl }, Stimmen insgesamt
function NL.Tally(it)
  local cnt, total = {}, 0
  for _, c in pairs(it and type(it.votes) == "table" and it.votes or {}) do
    if type(c) == "string" and c ~= "" then cnt[c] = (cnt[c] or 0) + 1; total = total + 1 end
  end
  return cnt, total
end
-- Mehrheit: wer allein die meisten Stimmen hat (nil bei Gleichstand oder ohne Stimmen), dazu Stimmen, Zweiter, gesamt
function NL.Majority(it)
  local cnt, total = NL.Tally(it)
  local best, bn, sn = nil, 0, 0
  for c, n in pairs(cnt) do
    if n > bn then best, sn, bn = c, bn, n
    elseif n == bn then best, sn = nil, n
    elseif n > sn then sn = n end
  end
  if best and bn > sn then return best, bn, sn, total end
  return nil, bn, sn, total
end
-- Ergebnis fuer Historie, Chat und Discord (deutsch gespeichert, Anzeige mit NL.DT): "Council 3:1" = 3 Stimmen fuer den
-- Gewinner, 1 fuer den Naechstbesten. Ohne Mehrheit fuer ihn hat der Pluendermeister entschieden.
function NL.CouncilText(it, name)
  local cnt, total = NL.Tally(it)
  if total == 0 then return "Plündermeister" end
  local mine, other = cnt[name] or 0, 0
  for c, n in pairs(cnt) do if c ~= name and n > other then other = n end end
  if mine > other then return format("Council %d:%d", mine, other) end
  return format("Plündermeister, %d:%d", mine, other)
end
function NL.CastVote(idx, cand)
  local it = session.items[idx]
  if not it or it.state == "done" or not cand then return end
  if not NL.CanVote(ME) then
    say("Abstimmen darf nur der Loot Council (Recht „Loot Council“, /nex rechte).")
    return
  end
  if type(it.votes) == "table" and it.votes[ME] == cand then cand = "-" end -- nochmal geklickt: Stimme zurueck
  SSend(format("CV\t%d\t%s", idx, cand))
end
function NL.ResetVotes(idx)
  local it = session.items[idx]
  if not it or session.host ~= ME or it.state == "done" then return end
  SSend("CVR\t" .. idx)
end
function NL.OnVote(who, a, b)
  local it = session.items[tonumber(a) or 0]
  if not it or it.state == "done" or not NL.CanVote(who) then return end
  if type(it.votes) ~= "table" then it.votes = {} end
  it.votes[who] = (b and b ~= "" and b ~= "-") and Canon(b) or nil
end
function NL.OnVoteReset(who, a)
  local it = session.items[tonumber(a) or 0]
  if it and who == session.host then it.votes = nil end
end
-- Nachrichten des Council (eigene Tabelle: OnAddonMsg hat schon sehr viele Konstanten)
NL.LC_MSG = {
  CV = function(who, _, _, a, b) NL.OnVote(who, a, b) end,
  CVR = function(who, _, _, a) NL.OnVoteReset(who, a) end,
  TP = function(who, _, _, a, b) NL.OnVotePause(who, a, b) end, -- 0.56.18: Zeit anhalten / weiterlaufen lassen
  AX = function(who, _, _, a, b, c) NL.OnAway(who, a, b, c) end, -- 0.60.0: wer beim Kill nicht dabei war (kommt vor ADD)
}
-- Kuerzel fuer die Stimmen-Spalte: "Izag One" -> "IO" (auch mit Umlauten am Anfang)
function NL.Initials(name)
  local out = {}
  for w in tostring(name or "?"):gmatch("%S+") do
    out[#out + 1] = w:match("^[%z\1-\127\194-\244][\128-\191]*") or ""
    if #out == 2 then break end
  end
  return table.concat(out):upper()
end
-- Wer ist im Council? (Gildenmitglieder und einzelne Spieler mit dem Recht "Loot Council")
function NL.CouncilList()
  local set = {}
  for n in pairs(NL.rankOf) do if NL.Has(n, "V") then set[n] = true end end
  local p = NexLootDB and NexLootDB.perm
  for n in pairs(p and type(p.u) == "table" and p.u or {}) do if NL.Has(n, "V") then set[n] = true end end
  if NL.Has(ME, "V") then set[ME] = true end
  local list = {}
  for n in pairs(set) do list[#list + 1] = n end
  table.sort(list)
  return list
end

---------------------------------------------------------------
-- Loot der letzten 4 Wochen (Historie: 0.56.18 nur BiS und Upgrade) und Anwesenheit (Raidabende der Sessions)
---------------------------------------------------------------
NL.lootIdx, NL.attIdx = nil, nil
function NL.LootIndex()
  local db = NexLootDB
  if not db then return {} end
  local h = db.history
  local key = format("%d:%d:%d", #h, db.rev or 0, math.floor(time() / 600))
  if NL.lootIdx and NL.lootIdx.key == key then return NL.lootIdx.by end
  local by, cut = {}, time() - NL.LOOT_DAYS * 86400
  for _, e in ipairs(h) do
    if (e.t or 0) >= cut and e.id and e.id > 0 and e.name and NL.MainLoot(e.key) then
      local k = NL.MainOf(e.name) -- 0.50: Reroll - zaehlt beim neuen Charakter
      by[k] = by[k] or {}
      table.insert(by[k], e)
    end
  end
  NL.lootIdx = { key = key, by = by }
  return by
end
function NL.LootOf(name) return NL.LootIndex()[NL.MainOf(name)] or {} end
-- Raidabend = Datum der Session (Tageswechsel um 6 Uhr). Nur Sessions mit Teilnehmerliste zaehlen.
-- Dabei ist, wer an dem Abend in der Raidgruppe war (e.members) oder auf der Ersatzbank stand (laut Raid-Setup: e.bench,
-- aus der Coin-Zeit: "Coins fuer die Ersatzbank"). Offiziere koennen das je Abend aendern (e.fix, siehe NL.SetFix).
-- Neue Mitglieder: Abende vor dem Beitritt (NexLootDB.joined) zaehlen fuer sie nicht mit (ausser sie waren doch dabei).
-- Reroll: alles eines alten Charakters zaehlt beim neuen (NL.MainOf).
--   by[Name][Abend] = true (dabei) / "b" (Ersatzbank); auto = wie aufgezeichnet; fix[Name][Abend] = neueste Aenderung;
--   start[Abend] = Beginn, first[Abend] = erste Session, names[Abend] = Namen der Sessions, nfix[Name] = geaenderte Abende
function NL.AttIndex()
  if not NexLootDB then return { days = 0, by = {}, start = {}, auto = {}, fix = {}, first = {}, names = {}, nfix = {} } end
  local list = NL.Sessions()
  local key = format("%d:%d:%d", #list, NexLootDB.rev or 0, math.floor(time() / 600))
  if NL.attIdx and NL.attIdx.key == key and not NL.attDirty then return NL.attIdx end
  NL.attDirty = nil
  local days, first, names, auto, cut = {}, {}, {}, {}, time() - NL.LOOT_DAYS * 86400
  local function put(n, d, v)
    if type(n) ~= "string" or n == "" then return end
    n = NL.MainOf(n)
    auto[n] = auto[n] or {}
    if v == true or not auto[n][d] then auto[n][d] = v end
  end
  for _, e in ipairs(list) do
    local t = e.start or e.sid or 0
    if t >= cut and type(e.members) == "table" and next(e.members) then
      local d = date("%Y%m%d", t - 6 * 3600)
      if not days[d] or t < days[d] then days[d], first[d] = t, e end -- Beginn des Abends (frueheste Session)
      names[d] = names[d] or {}
      if e.name and e.name ~= "" then table.insert(names[d], e.name) end
      for n in pairs(e.members) do put(n, d, true) end
      for n in pairs(type(e.bench) == "table" and e.bench or {}) do put(n, d, "b") end -- 0.50: Ersatzbank zaehlt als dabei
    end
  end
  -- Ersatzbank aus der Coin-Zeit (bis 0.41.2: "Coins fuer die Ersatzbank" = Historie CG mit Spielerliste) zaehlt an
  -- diesen Abenden genauso
  for _, h in ipairs(type(NexLootDB.history) == "table" and NexLootDB.history or {}) do
    if h.key == "CG" and type(h.p) == "table" and type(h.why) == "string" and h.why:find("(Ersatzbank)", 1, true) and (h.t or 0) >= cut then
      local d = date("%Y%m%d", h.t - 6 * 3600)
      if days[d] then for _, n in ipairs(h.p) do put(n, d, "b") end end
    end
  end
  -- von Hand geaendert: je Spieler und Abend gilt die neueste Aenderung (an welcher Session des Abends sie auch haengt)
  local fix = {}
  for _, e in ipairs(list) do
    local t = e.start or e.sid or 0
    if t >= cut and type(e.fix) == "table" then
      local d = date("%Y%m%d", t - 6 * 3600)
      if days[d] then
        for n, o in pairs(e.fix) do
          if type(n) == "string" and type(o) == "table" and tonumber(o.v) then
            local k = NL.MainOf(n)
            fix[k] = fix[k] or {}
            local c = fix[k][d]
            if not c or (tonumber(o.at) or 0) > (tonumber(c.at) or 0) then fix[k][d] = o end
          end
        end
      end
    end
  end
  local by, nfix = {}, {}
  for n, m in pairs(auto) do
    by[n] = {}
    for d, v in pairs(m) do by[n][d] = v end
  end
  for n, m in pairs(fix) do
    for d, o in pairs(m) do
      local v = tonumber(o.v)
      if v == 0 or v == 1 or v == 2 then
        by[n] = by[n] or {}
        by[n][d] = (v == 1) or (v == 2 and "b") or nil
        nfix[n] = (nfix[n] or 0) + 1
      end
    end
    if by[n] and not next(by[n]) then by[n] = nil end
  end
  local nd = 0
  for _ in pairs(days) do nd = nd + 1 end
  NL.attIdx = { key = key, days = nd, by = by, start = days, auto = auto, fix = fix, first = first, names = names, nfix = nfix }
  return NL.attIdx
end
-- Prozent, Abende dabei, Abende, die fuer ihn zaehlen (nil, wenn es keine gibt), Beitritt (nur wenn er Abende
-- weglaesst), davon auf der Ersatzbank, davon von Hand geaendert
function NL.Attendance(name)
  local a = NL.AttIndex()
  if a.days == 0 then return nil, 0, 0 end
  name = NL.MainOf(name)
  local mine, j = a.by[name] or {}, NL.Joined(name)
  local n, tot, nb = 0, 0, 0
  for d, t0 in pairs(a.start) do
    if mine[d] then
      n, tot = n + 1, tot + 1
      if mine[d] == "b" then nb = nb + 1 end
    elseif not j or t0 >= j then
      tot = tot + 1
    end
  end
  if tot == 0 then return nil, 0, 0 end
  return math.floor(n * 100 / tot + 0.5), n, tot, (j and tot < a.days) and j or nil, nb, a.nfix[name] or 0
end
-- Zeilen fuer Tooltips (Council, Datenbank): Dabei, davon Ersatzbank, ab dem Beitritt
function NL.AddAttTip(name)
  local pct, have, days, joined, nb, nf = NL.Attendance(name)
  local from = NL.MovedFrom(NL.MainOf(name))
  if #from > 0 then GameTooltip:AddLine(T("Zählt mit: %s (alter Charakter)", table.concat(from, ", ")), 0.6, 0.6, 0.6, true) end
  if not pct then return end
  GameTooltip:AddLine(T("Dabei: %d von %d Raidabenden (%d %%)", have, days, pct), 0.8, 0.8, 0.8)
  if nb and nb > 0 then GameTooltip:AddLine(T("davon %d auf der Ersatzbank", nb), 0.6, 0.6, 0.6) end
  if nf and nf > 0 then GameTooltip:AddLine(T("%d × von Hand geändert", nf), 0.6, 0.6, 0.6) end
  if joined then GameTooltip:AddLine(T("Zählt erst ab dem Beitritt am %s", date("%d.%m.", joined)), 0.6, 0.6, 0.6) end
end

---------------------------------------------------------------
-- 0.50: Ersatzbank des Abends (Raid-Setup aus der Webapp): wer dort steht und nicht in der Raidgruppe war, zaehlt als
-- dabei. Der Host traegt sie beim Ende der Session ein (Teil der Anwesenheit, geht mit "SM" an alle).
---------------------------------------------------------------
function NL.SetupBench(t)
  local s, out = NexLootDB and NexLootDB.setups, {}
  if not t or type(s) ~= "table" or type(s.list) ~= "table" then return out end
  local d = date("%Y%m%d", t - 6 * 3600)
  for _, x in ipairs(s.list) do
    if type(x) == "table" and tonumber(x.starts) and date("%Y%m%d", tonumber(x.starts) - 6 * 3600) == d then
      for _, n in ipairs(type(x.bench) == "table" and x.bench or {}) do
        if type(n) == "string" and n ~= "" then out[n] = true end
      end
    end
  end
  return out
end
function NL.LogBench(e)
  if type(e) ~= "table" then return end
  local mem = type(e.members) == "table" and e.members or {}
  local b = type(e.bench) == "table" and e.bench or {}
  for n in pairs(NL.SetupBench(e.start or e.sid)) do b[n] = true end
  for n in pairs(b) do if mem[n] then b[n] = nil end end -- wer doch in der Gruppe war, zaehlt als Teilnehmer
  e.bench = next(b) and b or nil
end

---------------------------------------------------------------
-- 0.50: Beitritt zur Gilde (Anwesenheit ab da): NexLootDB.joined = { [Name] = Zeit }
--   Operation "J,<Name>,<Zeit>" (Abgleich wie alles andere; aeltere Versionen ignorieren sie). Bei zwei Werten gilt
--   der fruehere. Erkannt wird ein Beitritt bei Offizieren an der Gildenliste: wer in der neuen (vollstaendigen) steht
--   und in der letzten vollstaendigen nicht, ist neu. Das Spiel meldet einen Beitritt sofort (die Liste wird dann neu
--   geladen); wer beitritt, waehrend kein Offizier online ist, zaehlt ab dem naechsten Einloggen eines Offiziers.
--   Gemerkt in NexLootDB.joinQ (auch beim Ausloggen), eingetragen etwas spaeter - wer schon einen Eintrag hat (z. B.
--   von einem anderen Offizier), bekommt keinen neuen. Wer schon vorher in der Gilde war, hat keinen Eintrag: fuer
--   ihn zaehlen alle Abende. Ein Eintrag macht die Anwesenheit nie schlechter (Abende, an denen er dabei war, zaehlen immer).
---------------------------------------------------------------
function NL.Joined(name)
  local all = NexLootDB and type(NexLootDB.joined) == "table" and NexLootDB.joined or {}
  local j = tonumber(all[name])
  if not j then return nil end
  for _, o in ipairs(NL.MovedFrom(name)) do -- Reroll: der alte Charakter war schon da
    local x = tonumber(all[o])
    if not x then return nil end
    if x < j then j = x end
  end
  return j
end
function NL.ApplyJoinOp(t)
  local n, at = t[2], tonumber(t[3])
  if not (NexLootDB and type(n) == "string" and n ~= "" and at and at > 0) then return end
  if type(NexLootDB.joined) ~= "table" then NexLootDB.joined = {} end
  local old = tonumber(NexLootDB.joined[n])
  if not old or at < old then NexLootDB.joined[n] = math.floor(at); NL.attDirty = true end
end
-- aus NL.SnapRoster (Guild.lua): old = letzte gemerkte Gildenliste, m = neue, full = neue ist vollstaendig
function NL.RosterJoins(old, m, full, now)
  if not (full and type(old) == "table" and old.full and type(old.m) == "table" and next(old.m) and type(m) == "table") then return end
  local j, new, total = type(NexLootDB.joined) == "table" and NexLootDB.joined or {}, {}, 0
  for k in pairs(m) do
    total = total + 1
    if not old.m[k] and not j[k] then new[#new + 1] = k end
  end
  -- viele auf einmal (mehr als 10 und mehr als ein Zehntel der Gilde): eher eine unvollstaendige alte Liste als
  -- echte Beitritte - dann lieber nichts eintragen (ohne Eintrag zaehlen alle Abende, wie bisher)
  if #new == 0 or (#new > 10 and #new * 10 > total) then return end
  NexLootDB.joinQ = type(NexLootDB.joinQ) == "table" and NexLootDB.joinQ or {}
  for _, k in ipairs(new) do NexLootDB.joinQ[k] = NexLootDB.joinQ[k] or now end
  NL.FlushJoinsSoon()
end
function NL.FlushJoinsSoon(sec)
  if NL.joinLater or not (C_Timer and C_Timer.After) then return end
  NL.joinLater = true
  C_Timer.After(sec or (8 + math.random(0, 20)), function() NL.joinLater = nil; NL.FlushJoins() end)
end
function NL.FlushJoins()
  local q = NexLootDB and type(NexLootDB.joinQ) == "table" and NexLootDB.joinQ
  if not q or TEST.on or not CanEditDB(ME) then return end -- (die Liste bleibt, bis ein Offizier sie eintraegt)
  -- 0.62.11: gerade eingeloggt: erst den Abgleich abwarten (hoechstens 3 Minuten) - vielleicht hat es laengst jemand eingetragen
  if NL.reqRev and time() - (NL.dbLogin or 0) < 180 then NL.FlushJoinsSoon(30) return end
  local j, ops = type(NexLootDB.joined) == "table" and NexLootDB.joined or {}, {}
  for n, at in pairs(q) do
    if type(n) == "string" and n ~= "" and not j[n] and tonumber(at) and not n:find("[,;/|+]") then
      ops[#ops + 1] = format("J,%s,%d", n, math.floor(tonumber(at)))
    end
  end
  NexLootDB.joinQ = nil
  table.sort(ops)
  if #ops > 0 then Commit(ops) end
end
function NL.AllJoinOps()
  local ops = {}
  for n, at in pairs(NexLootDB and type(NexLootDB.joined) == "table" and NexLootDB.joined or {}) do
    if type(n) == "string" and tonumber(at) then ops[#ops + 1] = format("J,%s,%d", n, tonumber(at)) end
  end
  table.sort(ops)
  return ops
end

---------------------------------------------------------------
-- Wer war bei einer Session dabei - fuer alle (sonst kennt jeder nur die Sessions, bei denen er selbst war)
--   Operation "SM,<sid>,<host>,<Name/Name/...>" (mehrere, je hoechstens 190 Zeichen; aeltere Versionen ignorieren sie)
--   "+Name" = auf der Ersatzbank (0.50)
---------------------------------------------------------------
function NL.MemberOps(e)
  local names, mem = {}, type(e.members) == "table" and e.members or {}
  for n in pairs(mem) do
    if type(n) == "string" and not n:find("[,;/|+]") then names[#names + 1] = n end
  end
  for n in pairs(type(e.bench) == "table" and e.bench or {}) do
    if type(n) == "string" and not mem[n] and not n:find("[,;/|+]") then names[#names + 1] = "+" .. n end
  end
  table.sort(names)
  local ops, cur = {}, ""
  local head = format("SM,%d,%s,", e.sid or 0, e.host or "?")
  for _, n in ipairs(names) do
    if cur ~= "" and #head + #cur + #n + 1 > 190 then ops[#ops + 1] = head .. cur; cur = "" end
    cur = (cur == "") and n or (cur .. "/" .. n)
  end
  if cur ~= "" then ops[#ops + 1] = head .. cur end
  return ops
end
function NL.ApplyMemberOp(t)
  local sid, host = tonumber(t[2]), t[3]
  if not (sid and host and NexLootDB) then return end
  local e = NL.FindSession(host, sid)
  if not e then return end
  if type(e.members) ~= "table" then e.members = {} end
  for n in tostring(t[4] or ""):gmatch("[^/]+") do
    local b = n:match("^%+(.+)$")
    if b then -- Ersatzbank (nur, wer nicht in der Gruppe war)
      if not e.members[b] then e.bench = type(e.bench) == "table" and e.bench or {}; e.bench[b] = true end
    else
      e.members[n] = true
      if type(e.bench) == "table" then e.bench[n] = nil end
    end
  end
  NL.attDirty = true
end
-- Teilnehmer der Sessions der letzten 5 Wochen und Aenderungen von Hand (Voll-Abgleich)
function NL.AllMemberOps()
  local ops, cut = {}, time() - 35 * 86400
  for _, e in ipairs(NL.Sessions()) do
    if (e.start or e.sid or 0) >= cut and e.sid and e.host then
      for _, op in ipairs(NL.MemberOps(e)) do ops[#ops + 1] = op end
      for _, op in ipairs(NL.FixOps(e)) do ops[#ops + 1] = op end
    end
  end
  return ops
end
-- Voll-Abgleich: Operationen, die erst nach den Sessions angewendet werden (SM, AF), Beitritte (J), Rerolls (MV)
function NL.PendingOp(p, t)
  local k = (t[1] == "SM" and "sm") or (t[1] == "J" and "j") or (t[1] == "AF" and "af") or (t[1] == "MV" and "mv")
  if k then
    p[k] = p[k] or {}
    p[k][#p[k] + 1] = t
  end
end
function NL.FinishPending(p)
  for _, t in ipairs(p.sm or {}) do NL.ApplyMemberOp(t) end
  for _, t in ipairs(p.af or {}) do NL.ApplyFixOp(t) end
  for _, t in ipairs(p.j or {}) do NL.ApplyJoinOp(t) end
  for _, t in ipairs(p.mv or {}) do NL.ApplyMoveOp(t) end
end

---------------------------------------------------------------
-- 0.50: Anwesenheit von Hand aendern (Offiziere: Datenbank -> Spieler -> Rechtsklick -> "Anwesenheit ändern")
--   Je Raidabend und Spieler: 1 = dabei, 2 = Ersatzbank, 0 = nicht dabei (zaehlt als 0), -1 = wie aufgezeichnet (hebt
--   die Aenderung auf). Gespeichert an der ersten Session des Abends: e.fix[Name] = { v, at, by }.
--   Operation "AF,<sid>,<host>,<Name>,<v>,<at>,<von>" (aeltere Versionen ignorieren sie). Die neuere Aenderung gewinnt.
---------------------------------------------------------------
function NL.ApplyFixOp(t)
  local sid, host, n, v, at = tonumber(t[2]), t[3], t[4], tonumber(t[5]), tonumber(t[6])
  if not (NexLootDB and sid and host and type(n) == "string" and n ~= "" and v and at and at > 0) then return end
  if v ~= 0 and v ~= 1 and v ~= 2 and v ~= -1 then return end
  local e = NL.FindSession(host, sid)
  if not e then return end
  e.fix = type(e.fix) == "table" and e.fix or {}
  local o = e.fix[n]
  if type(o) == "table" then
    local oa = tonumber(o.at) or 0
    if oa > at or (oa == at and (tonumber(o.v) or -1) >= v) then return end
  end
  e.fix[n] = { v = v, at = math.floor(at), by = (t[7] and t[7] ~= "") and t[7] or nil }
  NL.attDirty = true
  if NL.attWin and NL.attWin:IsShown() then NL.RefreshAttWin() end
end
function NL.FixOps(e)
  local ops = {}
  for n, o in pairs(type(e.fix) == "table" and e.fix or {}) do
    if type(n) == "string" and type(o) == "table" and tonumber(o.v) and tonumber(o.at) and not n:find("[,;]") then
      ops[#ops + 1] = format("AF,%d,%s,%s,%d,%d,%s", e.sid or 0, e.host or "?", n, tonumber(o.v), tonumber(o.at), o.by or "")
    end
  end
  table.sort(ops)
  return ops
end
-- Abend d (aus NL.AttIndex) fuer name auf v setzen (-1 = wie aufgezeichnet)
function NL.SetFix(name, d, v)
  local a = NL.AttIndex()
  local e = a.first[d]
  if not (e and e.sid and e.host and name and not name:find("[,;]")) then return false end
  if TEST.on or not CanEditDB(ME) then say(T("Anwesenheit ändern dürfen nur Gildenmeister und Offiziere.")) return false end
  local o = a.fix[NL.MainOf(name)] and a.fix[NL.MainOf(name)][d]
  local at = math.max(time(), (o and tonumber(o.at) or 0) + 1)
  local ops = { format("AF,%d,%s,%s,%d,%d,%s", e.sid, e.host, NL.MainOf(name), v, at, ME) }
  Commit(ops)
  return true
end
-- Raidabende der letzten 4 Wochen fuer einen Spieler (neueste zuerst):
--   { d, t (Beginn), names = "Kern, Onyxia", auto = true/"b"/nil, fix = { v, at, by } oder nil, now = true/"b"/nil, before = vor dem Beitritt }
function NL.AttNights(name)
  local a, out = NL.AttIndex(), {}
  name = NL.MainOf(name)
  local j = NL.Joined(name)
  for d, t0 in pairs(a.start) do
    local f = a.fix[name] and a.fix[name][d]
    if f and tonumber(f.v) == -1 then f = nil end
    out[#out + 1] = { d = d, t = t0, names = table.concat(a.names[d] or {}, ", "), auto = a.auto[name] and a.auto[name][d],
      fix = f, now = a.by[name] and a.by[name][d], before = j ~= nil and t0 < j }
  end
  table.sort(out, function(x, y) return x.t > y.t end)
  return out
end

---------------------------------------------------------------
-- 0.50: Reroll - Loot und Anwesenheit eines alten Charakters zaehlen fuer den neuen (Offiziere: Datenbank -> Spieler ->
--   Rechtsklick -> "Auf neuen Charakter übertragen"). Die Historie bleibt, wie sie ist (mit dem alten Namen).
--   NexLootDB.moved[Alt] = { to = Neu, at, by }, to = "" hebt es auf. Operation "MV,<Alt>,<Neu>,<at>,<von>", die neuere gewinnt.
---------------------------------------------------------------
function NL.MainOf(name)
  local m = NexLootDB and NexLootDB.moved
  if type(name) ~= "string" or type(m) ~= "table" or not next(m) then return name end
  local n, seen = name, { [name] = true }
  for _ = 1, 8 do
    local x = m[n]
    local to = type(x) == "table" and x.to
    if type(to) ~= "string" or to == "" or seen[to] then break end
    seen[to] = true
    n = to
  end
  return n
end
-- alte Charaktere, die jetzt fuer name zaehlen
function NL.MovedFrom(name)
  local out, m = {}, NexLootDB and NexLootDB.moved
  if type(m) ~= "table" or not next(m) then return out end
  for old, x in pairs(m) do
    if old ~= name and type(x) == "table" and type(x.to) == "string" and x.to ~= "" and NL.MainOf(old) == name then out[#out + 1] = old end
  end
  table.sort(out)
  return out
end
function NL.ApplyMoveOp(t)
  local old, new, at = t[2], t[3] or "", tonumber(t[4])
  if not (NexLootDB and type(old) == "string" and old ~= "" and old ~= new and at and at > 0) then return end
  NexLootDB.moved = type(NexLootDB.moved) == "table" and NexLootDB.moved or {}
  local o = NexLootDB.moved[old]
  if type(o) == "table" then
    local oa = tonumber(o.at) or 0
    if oa > at or (oa == at and tostring(o.to or "") >= new) then return end
  end
  NexLootDB.moved[old] = { to = new, at = math.floor(at), by = (t[5] and t[5] ~= "") and t[5] or nil }
  NL.attDirty, NL.lootIdx = true, nil
  if NL.attWin and NL.attWin:IsShown() then NL.RefreshAttWin() end
end
function NL.AllMoveOps()
  local ops = {}
  for old, x in pairs(NexLootDB and type(NexLootDB.moved) == "table" and NexLootDB.moved or {}) do
    if type(old) == "string" and type(x) == "table" and tonumber(x.at) then
      ops[#ops + 1] = format("MV,%s,%s,%d,%s", old, tostring(x.to or ""), tonumber(x.at), x.by or "")
    end
  end
  table.sort(ops)
  return ops
end
-- old -> new (new = "" hebt es auf)
function NL.SetMove(old, new)
  if TEST.on or not CanEditDB(ME) then say(T("Übertragen dürfen nur Gildenmeister und Offiziere.")) return false end
  new = new or ""
  if type(old) ~= "string" or old == "" or old == new or old:find("[,;]") or new:find("[,;]") then return false end
  if new ~= "" and NL.MainOf(new) == old then return false end -- (sonst ein Kreis)
  local o = NexLootDB.moved and NexLootDB.moved[old]
  local at = math.max(time(), (type(o) == "table" and tonumber(o.at) or 0) + 1)
  Commit({ format("MV,%s,%s,%d,%s", old, new, at, ME) })
  return true
end

---------------------------------------------------------------
-- Testmodus: zwei der Testspieler sind der Council und stimmen ab, sobald die Antworten da sind
---------------------------------------------------------------
function NL.TestCouncil(idxs)
  if not TEST.on then return end
  for _, idx in ipairs(idxs) do
    local it = session.items[idx]
    local cands = {}
    for n, k in pairs(it and it.responses or {}) do
      if RESP_BY_KEY[k] and RESP_BY_KEY[k].prio > 0 then cands[#cands + 1] = n end
    end
    table.sort(cands)
    if #cands > 0 then
      for i = 1, 2 do
        local pl = TEST.players[i]
        if pl then
          NL.TestLater(TEST.run, 1 + i + math.random() * 3, format("CV\t%d\t%s", idx, cands[math.random(#cands)]), pl.name)
        end
      end
    end
  end
end

---------------------------------------------------------------
-- Seite "Loot Council" ohne Session: wer ist heute im Council, letzte Entscheidungen, wer seit 4 Wochen nichts bekam
---------------------------------------------------------------
do
  local C = NL.C
  local ov = CreateFrame("Frame", nil, frame)
  ov:SetPoint("TOPLEFT", 12, -12)
  ov:SetPoint("BOTTOMRIGHT", -12, 56)
  ov:Hide()
  NL.lcOv = ov
  local function FS(parent, font, x, y, w)
    local fs = parent:CreateFontString(nil, "OVERLAY", font)
    fs:SetPoint("TOPLEFT", x, y)
    if w then fs:SetWidth(w) end
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    return fs
  end
  ov.title = FS(ov, "GameFontNormalLarge", 2, -2)
  NL.SetT(ov.title, "Loot Council")
  ov.sub = FS(ov, "GameFontHighlightSmall", 2, -24, 700)
  NL.SetTC(ov.sub, C.dim)
  -- Council heute
  ov.cBox = Panel(ov, C.box, 1)
  ov.cBox:SetPoint("TOPLEFT", 0, -46)
  ov.cBox:SetPoint("TOPRIGHT", 0, -46)
  ov.cBox:SetHeight(50)
  ov.cHead = FS(ov.cBox, "GameFontNormalSmall", 10, -8)
  NL.SetTC(ov.cHead, C.faint)
  ov.cText = FS(ov.cBox, "GameFontHighlight", 10, -26, 560)
  ov.start = FlatButton(ov.cBox, "Session starten", 120, 24)
  ov.start:SetPoint("RIGHT", -10, 0)
  ov.start.active = true
  ov.start:Paint()
  ov.start:SetScript("OnClick", function() if RequireHost() then NL.ShowStartDialog() end end)
  -- zwei Kaesten: letzte Entscheidungen, seit 4 Wochen ohne Item
  local function Box(x, w, head)
    local b = Panel(ov, C.box, 1)
    b:SetPoint("TOPLEFT", x, -106)
    b:SetPoint("BOTTOMLEFT", x, 20)
    b:SetWidth(w)
    b.head = FS(b, "GameFontNormalSmall", 10, -8)
    NL.SetT(b.head, head)
    NL.SetTC(b.head, C.faint)
    b.rows = {}
    return b
  end
  ov.last = Box(0, 420, "ZULETZT VERGEBEN (BIS & UPGRADE)") -- (0.56.18: nur BiS und Upgrade)
  ov.none = Box(430, 296, "SEIT 4 WOCHEN OHNE ITEM")
  ov.foot = FS(ov, "GameFontDisableSmall", 2, 0, 720)
  ov.foot:ClearAllPoints()
  ov.foot:SetPoint("BOTTOMLEFT", 2, 2)
  NL.SetT(ov.foot, "PM = der Plündermeister hat entschieden (Gleichstand oder ohne Stimmen). Dabei = Raidabende der letzten 4 Wochen.")
  local function Row(b, i)
    local r = b.rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, b)
    r:SetSize(b:GetWidth() - 16, 20)
    r:SetPoint("TOPLEFT", 8, -26 - (i - 1) * 21)
    r.text = FS(r, "GameFontHighlightSmall", 2, -4, b:GetWidth() - 90)
    r.right = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.right:SetPoint("RIGHT", -2, 0)
    r.right:SetJustifyH("RIGHT")
    r:SetScript("OnEnter", function(self) if self.itemID then ItemTooltip(self, self.itemID) end end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b.rows[i] = r
    return r
  end
  NL.ovAsked = {}
  function NL.RefreshOverview()
    if not ov:IsShown() or not NexLootDB then return end
    ov.sub:SetText(CanHost(ME) and T("Keine Session aktiv. Items einstellen: Alt + Klick aufs Item oder /nex add [Item].")
      or T("Keine Session aktiv. Sobald Items eingestellt werden, geht das Fenster „Bedarf melden“ auf."))
    -- Council heute
    local list, inRaid, roster = NL.CouncilList(), 0, Roster()
    local parts = {}
    for _, n in ipairs(list) do
      local here = roster[n] ~= nil
      if here then inRaid = inRaid + 1 end
      parts[#parts + 1] = here and ColorName(n) or ("|cff888888" .. n .. "|r")
    end
    ov.cHead:SetText(T("COUNCIL HEUTE"))
    if #list == 0 then
      ov.cText:SetText(T("|cff888888Noch niemand - unter Berechtigungen (Zahnrad) das Recht „Loot Council“ vergeben.|r"))
    else
      local shown = {}
      for i = 1, math.min(#parts, 6) do shown[i] = parts[i] end
      local txt = table.concat(shown, ", ") .. ((#parts > 6) and format(" +%d", #parts - 6) or "")
      ov.cText:SetText(txt .. (IsInGroup() and T("   |cff888888· %d von %d in der Gruppe|r", inRaid, #list) or ""))
    end
    ov.start:SetShown(CanHost(ME) and not TEST.on)
    -- letzte Entscheidungen (Historie: neueste zuerst)
    local rows, h = 0, NexLootDB.history
    for i = #h, 1, -1 do
      local e = h[i]
      if rows >= 10 then break end
      if e.id and e.id > 0 and NL.MainLoot(e.key) then
        rows = rows + 1
        local r = Row(ov.last, rows)
        local _, link = GetInfo(e.id)
        if not link and not NL.ovAsked[e.id] and Item and Item.CreateFromItemID then
          NL.ovAsked[e.id] = true
          Item:CreateFromItemID(e.id):ContinueOnItemLoad(function() NL.RefreshOverview() end)
        end
        r.itemID = e.id
        r.text:SetText(format("%s  |cff888888»|r  %s", link or ("Item " .. e.id), ColorName(e.name)))
        local why = e.why and e.why:match("^Council (%d+:%d+)$")
        local how = why or ((e.why and e.why:find("^Plündermeister")) and "PM") or (e.key == "DE" and T("Entz.")) or ""
        r.right:SetText(format("|cffffd100%s|r  |cff888888%s|r", how, date("%d.%m. %H:%M", e.t or 0)))
        r:Show()
      end
    end
    if rows == 0 then
      rows = 1
      local r = Row(ov.last, 1)
      r.itemID = nil
      r.text:SetText(T("|cff888888Noch keine Items vergeben.|r"))
      r.right:SetText("")
      r:Show()
    end
    for i = rows + 1, #ov.last.rows do ov.last.rows[i]:Hide() end
    -- seit 4 Wochen ohne Item: wer in den letzten 4 Wochen dabei war, aber nichts bekommen hat (meiste Abende zuerst)
    local a, loot, cand = NL.AttIndex(), NL.LootIndex(), {}
    for n in pairs(a.by) do
      if not loot[n] and (not next(NL.rankOf) or NL.rankOf[n] ~= nil) then
        local pct, have = NL.Attendance(n)
        cand[#cand + 1] = { n = n, pct = pct or 0, have = have }
      end
    end
    table.sort(cand, function(x, y) if x.have ~= y.have then return x.have > y.have end return x.n < y.n end)
    local nr = 0
    for i = 1, math.min(#cand, 10) do
      nr = i
      local r = Row(ov.none, i)
      r.itemID = nil
      r.text:SetText(ColorName(cand[i].n))
      r.right:SetText(T("|cff888888%d %% dabei|r", cand[i].pct))
      r:Show()
    end
    if nr == 0 then
      nr = 1
      local r = Row(ov.none, 1)
      r.itemID = nil
      r.text:SetText(a.days == 0 and T("|cff888888Noch keine Raidabende mit Teilnehmerliste.|r") or T("|cff888888Alle haben etwas bekommen.|r"))
      r.right:SetText("")
      r:Show()
    end
    for i = nr + 1, #ov.none.rows do ov.none.rows[i]:Hide() end
  end
  ov:SetScript("OnShow", function() NL.RefreshOverview() end)
end

---------------------------------------------------------------
-- 0.50: Datenbank -> Spieler -> Rechtsklick: Historie, Anwesenheit (ansehen; Offiziere: aendern), Reroll uebertragen
---------------------------------------------------------------
function NL.PlayerMenu(anchor, name)
  name = NL.MainOf(name)
  local officer = CanEditDB(ME) and not TEST.on
  local e = { { text = ColorName(name), value = false }, { text = T("Historie anzeigen"), value = "hist" },
    { text = T(officer and "Anwesenheit ändern …" or "Anwesenheit ansehen …"), value = "att" } }
  if officer then
    e[#e + 1] = { text = T("Auf neuen Charakter übertragen …"), value = "move" }
    for _, o in ipairs(NL.MovedFrom(name)) do e[#e + 1] = { text = T("Übertragung von %s aufheben", o), value = "undo\t" .. o } end
  end
  NL.Dropdown(anchor, e, function(v)
    if v == "hist" then NL.CoinClick(name)
    elseif v == "att" then NL.ShowAttWin(name)
    elseif v == "move" then NL.AskMoveTarget(anchor, name)
    elseif type(v) == "string" and v:sub(1, 5) == "undo\t" then NL.AskUndoMove(v:sub(6), name) end
  end, { cursor = true, width = 260 })
end

-- Fenster "Anwesenheit": die Raidabende der letzten 4 Wochen eines Spielers, Offiziere koennen jeden Abend aendern
NL.ATT_ROWS = 14
local function AttState(v) if v == true then return 1 elseif v == "b" then return 2 end return 0 end
local function AttText(v, before)
  if v == true then return "|cff55ff55" .. T("dabei") .. "|r" end
  if v == "b" then return "|cff59a6ff" .. T("Ersatzbank") .. "|r" end
  if before then return "|cff888888" .. T("vor dem Beitritt") .. "|r" end
  return "|cffff6060" .. T("nicht dabei") .. "|r"
end
function NL.BuildAttWin()
  local w = Window("NexLootAttFrame", 520, 200, "NexLoot - Anwesenheit")
  w:SetPoint("CENTER", 0, 60)
  NL.attWin = w
  w.head = w:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  w.head:SetPoint("TOPLEFT", 14, -42)
  w.head:SetWidth(492)
  w.head:SetJustifyH("LEFT")
  w.sum = w:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  w.sum:SetPoint("TOPLEFT", 14, -62)
  w.sum:SetWidth(492)
  w.sum:SetJustifyH("LEFT")
  w.sum:SetWordWrap(false)
  w.sum2 = w:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall") -- alter Charakter, Beitritt
  w.sum2:SetPoint("TOPLEFT", 14, -78)
  w.sum2:SetWidth(492)
  w.sum2:SetJustifyH("LEFT")
  w.sum2:SetWordWrap(false)
  w.rows = {}
  for i = 1, NL.ATT_ROWS do
    local r = CreateFrame("Frame", nil, w)
    r:SetSize(492, 24)
    r.day = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.day:SetPoint("LEFT", 0, 0)
    r.day:SetWidth(46)
    r.day:SetJustifyH("LEFT")
    r.sess = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    r.sess:SetPoint("LEFT", 48, 0)
    r.sess:SetWidth(140)
    r.sess:SetJustifyH("LEFT")
    r.sess:SetWordWrap(false)
    r.stat = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.stat:SetPoint("LEFT", 194, 0)
    r.stat:SetWidth(220)
    r.stat:SetJustifyH("LEFT")
    r.stat:SetWordWrap(false)
    r.btn = FlatButton(r, "Ändern", 72, 20)
    r.btn:SetPoint("RIGHT", 0, 0)
    r.btn:SetScript("OnClick", function(self) NL.AttPick(self, r.night) end)
    r:Hide()
    w.rows[i] = r
  end
  w.foot = w:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  w.foot:SetWidth(492)
  w.foot:SetJustifyH("LEFT")
  w.foot:SetWordWrap(true)
  return w
end
function NL.ShowAttWin(name)
  local w = NL.attWin or NL.BuildAttWin()
  w.name = NL.MainOf(name)
  NL.RefreshAttWin()
  NL.ShowNextTo(w)
end
function NL.RefreshAttWin()
  local w = NL.attWin
  if not (w and w.name) then return end
  local name, officer = w.name, CanEditDB(ME) and not TEST.on
  local nights = NL.AttNights(name)
  local pct, have, tot, joined, nb, nf = NL.Attendance(name)
  w.head:SetText(ColorName(name))
  local parts, more = {}, {}
  if pct then parts[1] = T("Dabei: %d von %d Raidabenden (%d %%)", have, tot, pct) end
  if nb and nb > 0 then parts[#parts + 1] = T("davon %d auf der Ersatzbank", nb) end
  if nf and nf > 0 then parts[#parts + 1] = T("%d × von Hand geändert", nf) end
  local from = NL.MovedFrom(name)
  if #from > 0 then more[1] = T("Zählt mit: %s (alter Charakter)", table.concat(from, ", ")) end
  if joined then more[#more + 1] = T("Zählt erst ab dem Beitritt am %s", date("%d.%m.", joined)) end
  w.sum:SetText(#parts > 0 and table.concat(parts, " · ") or T("|cff888888Noch keine Raidabende mit Teilnehmerliste in den letzten 4 Wochen.|r"))
  w.sum2:SetText(table.concat(more, " · "))
  w.sum2:SetShown(#more > 0)
  local top = (#more > 0) and -100 or -84
  local shown = math.min(#nights, NL.ATT_ROWS)
  for i, r in ipairs(w.rows) do
    local x = nights[i]
    if x and i <= shown then
      r.night = x
      r.day:SetText(date("%d.%m.", x.t))
      r.sess:SetText(x.names ~= "" and x.names or "")
      local s = AttText(x.now, x.before)
      if x.fix then
        s = s .. "  |cff888888" .. T("(geändert%s)", x.fix.by and (" " .. T("von %s", (x.fix.by:match("^(%S+)") or x.fix.by))) or "") .. "|r"
      end
      r.stat:SetText(s)
      r.btn:SetShown(officer)
      r:ClearAllPoints()
      r:SetPoint("TOPLEFT", 14, top - (i - 1) * 25)
      r:Show()
    else
      r.night = nil
      r:Hide()
    end
  end
  local y = top - math.max(shown, 0) * 25 - 6
  w.foot:ClearAllPoints()
  w.foot:SetPoint("TOPLEFT", 14, y)
  NL.SetT(w.foot, officer and "Gilt für alle, auch in der Webapp. „Nicht dabei“ zählt den Abend als 0, „wie aufgezeichnet“ nimmt die Änderung zurück."
    or "Ändern können Gildenmeister und Offiziere (Rechtsklick in der Datenbank).")
  w:SetHeight(-y + 54)
end
-- Knopf "Ändern" an einem Abend
function NL.AttPick(btn, x)
  local w = NL.attWin
  if not (w and w.name and x) then return end
  local cur = x.fix and tonumber(x.fix.v) or nil
  local autoTxt = (x.auto == true and T("dabei")) or (x.auto == "b" and T("Ersatzbank")) or (x.before and T("vor dem Beitritt")) or T("nicht dabei")
  local e = {
    { text = "|cff55ff55" .. T("dabei") .. "|r", value = 1, active = cur == 1 },
    { text = "|cff59a6ff" .. T("Ersatzbank") .. "|r", value = 2, active = cur == 2 },
    { text = "|cffff6060" .. T("nicht dabei (zählt als 0)") .. "|r", value = 0, active = cur == 0 },
    { text = T("wie aufgezeichnet (%s)", autoTxt), value = -1, active = cur == nil },
  }
  NL.Dropdown(btn, e, function(v)
    if v == nil or v == false then return end
    if v == -1 and not x.fix then return end
    if v ~= -1 and x.fix and tonumber(x.fix.v) == v then return end
    if v ~= -1 and not x.fix and AttState(x.auto) == v then return end -- (schon so aufgezeichnet)
    if NL.SetFix(w.name, x.d, v) then NL.RefreshAttWin() end
  end, { width = 220, right = true })
end

-- Reroll: neuen Charakter waehlen (Twinks zuerst, dann die Gildenliste)
function NL.AskMoveTarget(anchor, old)
  local seen, twins, list = { [old] = true }, {}, {}
  local function ok(n) return type(n) == "string" and n ~= "" and not seen[n] and NL.MainOf(n) == n and NL.MainOf(n) ~= old end
  local via = NL.twinVia and NL.twinVia[old]
  for n in pairs((NL.twinsOf and (NL.twinsOf[old] or (via and NL.twinsOf[via]))) or {}) do if ok(n) then twins[#twins + 1] = n end end
  if via and ok(via) then twins[#twins + 1] = via end
  table.sort(twins)
  local e = { { text = T("|cffffd100Neuer Charakter für %s:|r", ColorName(old)), value = false } }
  for _, n in ipairs(twins) do seen[n] = true; e[#e + 1] = { text = ColorName(n) .. T(" |cff888888(Twink)|r"), value = n } end
  for n in pairs(NL.rankOf) do if ok(n) then list[#list + 1] = n end end
  table.sort(list)
  for _, n in ipairs(list) do e[#e + 1] = { text = ColorName(n), value = n } end
  if #e == 1 then say(T("Keine passenden Charaktere in der Gildenliste.")) return end
  NL.Dropdown(anchor, e, function(v) if v then NL.AskMove(old, v) end end, { cursor = true, width = 260 })
end
function NL.AskMove(old, new)
  NL.Confirm("move", T("Loot und Anwesenheit von %s zählen ab jetzt für %s.\n\n%s verschwindet aus den Listen, seine Einträge bleiben in der Historie stehen. Das gilt für alle, auch in der Webapp. Rückgängig: Rechtsklick auf %s.",
    ColorName(old), ColorName(new), old, new), function()
    if NL.SetMove(old, new) then say(T("%s zählt jetzt für %s.", ColorName(old), ColorName(new))) end
  end, nil, "NexLoot - Charakter übertragen", { yes = "Übertragen", no = "Abbrechen", cancel = true })
end
function NL.AskUndoMove(old, new)
  NL.Confirm("move", T("Übertragung aufheben? %s zählt dann wieder für sich, nicht mehr für %s.", ColorName(old), ColorName(new)), function()
    if NL.SetMove(old, "") then say(T("%s zählt wieder für sich.", ColorName(old))) end
  end, nil, "NexLoot - Charakter übertragen", { yes = "Aufheben", no = "Abbrechen", cancel = true })
end

---------------------------------------------------------------
-- 0.50: Hinweise im Council-Fenster (zweite Zeile, vor "trägt: ..."), nur bei Spielern, die das Item wollen:
--   "heute schon 1 Item" (Raidabend bis 6 Uhr, ohne Entzaubern; Reroll zaehlt mit), "neu seit 5 Tagen" (Beitritt in den
--   letzten 4 Wochen), "keine Wunschliste". Beim Durchsehen einer alten Session gibt es "heute" nicht.
---------------------------------------------------------------
NL.NEW_DAYS = 28
function NL.TodayWins(name, it)
  local now = time()
  local d0, me = date("%Y%m%d", now - 6 * 3600), NL.MainOf(name)
  local n, skip = 0, it and it.state == "done" and it.winner == name and it.id
  for _, h in ipairs(NexLootDB and type(NexLootDB.history) == "table" and NexLootDB.history or {}) do
    local t = h.t or 0
    if t > now - 2 * 86400 and h.id and h.id > 0 and h.name and not NL.IsCoinKey(h.key) and h.key ~= "DE"
       and NL.MainOf(h.name) == me and date("%Y%m%d", t - 6 * 3600) == d0 then
      if skip and h.id == skip then skip = nil else n = n + 1 end -- (das Item selbst zaehlt nicht)
    end
  end
  return n
end
-- 0.50.1: Marken im Council-Fenster (zweite Zeile): { short = "+1", long = "heute schon 1 Item", c = Farbe }.
-- Nur bei Spielern, die das Item wollen. tip = true: fuer den Tooltip auch "keine Wunschliste".
function NL.CandTags(it, name, tip)
  local key = it and type(it.responses) == "table" and it.responses[name]
  local r = key and RESP_BY_KEY[key]
  local out = {}
  if not (r and (r.prio or 0) > 0) then return out end
  local now = time()
  if not (NL.RetroItem and NL.RetroItem(sel)) then
    local n = NL.TodayWins(name, it)
    if n > 0 then
      out[#out + 1] = { short = "+" .. n, long = (n == 1) and T("heute schon 1 Item") or T("heute schon %d Items", n), c = { 1, 0.62, 0.25 } }
    end
  end
  local j = NL.Joined(NL.MainOf(name))
  if j and now >= j and now - j < NL.NEW_DAYS * 86400 then
    local d = math.floor((now - j) / 86400)
    out[#out + 1] = { short = T("neu"), c = { 0.35, 0.65, 1 },
      long = (d == 0 and T("neu seit heute")) or (d == 1 and T("neu seit 1 Tag")) or T("neu seit %d Tagen", d) }
  end
  if tip then
    local e = NL.PrioDB and NL.PrioDB()[name]
    if not (type(e) == "table" and type(e.l) == "table" and #e.l > 0) then
      out[#out + 1] = { long = T("keine Wunschliste"), c = { 0.62, 0.62, 0.62 } }
    end
  end
  return out
end
-- 0.50.1: was der Spieler am passenden Platz traegt (Item-Nummern, hoechstens 2)
function NL.CandEquipIds(it, name)
  local out, eq = {}, it and it.equip and it.equip[name]
  if not eq then return out end
  for id in string.gmatch(eq, "%d+") do
    id = tonumber(id)
    if #out < 2 then out[#out + 1] = id end
    if not GetInfo(id) and not NL.eqAsked[id] and Item and Item.CreateFromItemID then
      NL.eqAsked[id] = true
      Item:CreateFromItemID(id):ContinueOnItemLoad(function() Refresh() end)
    end
  end
  return out
end

-- Uebersicht statt Liste/Tabelle, wenn keine Session laeuft (Refresh ruft das bei jedem Neuaufbau)
function NL.ShowOv(on)
  local ws = { NL.sideHead, NL.fOpen, NL.fAll, sideScroll, NL.table, itemTitle, subTitle, subNote }
  for _, w in ipairs(ws) do w:SetShown(not on) end
  if on then
    NL.sideHint:Hide()
    bigIcon:Hide()
    NL.statusBox:Hide()
  end
  if NL.lcOv:IsShown() ~= on then NL.lcOv:SetShown(on) end
end
