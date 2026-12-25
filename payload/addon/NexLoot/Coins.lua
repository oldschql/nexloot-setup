-- NexLoot: Historie-Eintraege, Spieler loeschen, Session uebernehmen, Coins-Protokoll, Wipe
-- (Teil der NexLoot-Dateien, Reihenfolge in NexLoot.toc. Gemeinsame Umgebung: siehe NexLoot.lua)
local _, ns = ...
setfenv(1, ns.E)
local pairs, ipairs, next, type, tostring, tonumber, math, string, table, format, strtrim = pairs, ipairs, next, type, tostring, tonumber, math, string, table, format, strtrim

---------------------------------------------------------------
-- 0.15: Historie-Eintraege, Spieler loeschen, Session uebernehmen
---------------------------------------------------------------
function NL.IsCoinKey(key) return COIN_KEYS[key] ~= nil end
function NL.CleanWhy(text)
  local str = tostring(text or ""):gsub("[,;|\t\n\r]", " "):gsub("%s+", " ")
  str = strtrim(str)
  if #str > 60 then str = str:sub(1, 60):gsub("[\192-\255][\128-\191]*$", "") end
  return str
end
-- Historie-Operation: H,<zeit>,<name>,<item>,<kosten>,<art>[,<session>[,<grund>]]
function NL.HistOp(t, name, id, cost, key, sid, why)
  local op = format("H,%d,%s,%d,%d,%s", t, name, id or 0, cost or 0, key)
  why = why and NL.CleanWhy(why) or ""
  if sid or why ~= "" then op = op .. "," .. (sid and tostring(sid) or "") end
  if why ~= "" then op = op .. "," .. why end
  return op
end
-- 0.22: Spielerliste zu "Coins fuer die Gruppe": P,<zeit>,<kosten>,<Name/Name/...> (aufgeteilt, damit jede Nachricht passt)
function NL.PlayerOps(t, cost, names)
  local ops, cur = {}, ""
  local head = format("P,%d,%d,", t, cost or 0)
  for _, n in ipairs(names) do
    if cur ~= "" and #head + #cur + #n + 1 > 180 then ops[#ops + 1] = head .. cur; cur = "" end
    cur = (cur == "") and n or (cur .. "/" .. n)
  end
  if cur ~= "" then ops[#ops + 1] = head .. cur end
  return ops
end
function NL.AttachPlayers(hist, t)
  local tt, cost = tonumber(t[2]), tonumber(t[3])
  if not tt or not t[4] or t[4] == "" then return end
  for i = #hist, 1, -1 do
    local h = hist[i]
    if h.t == tt and h.key == "CG" and (cost == nil or h.cost == cost) then
      h.p = type(h.p) == "table" and h.p or {}
      local have = {}
      for _, n in ipairs(h.p) do have[n] = true end
      for n in string.gmatch(t[4], "[^/]+") do if not have[n] then h.p[#h.p + 1] = n; have[n] = true end end
      table.sort(h.p)
      return
    end
  end
end
function NL.ReadPlayers(list)
  if type(list) ~= "table" then return nil end
  local out = {}
  for _, n in ipairs(list) do if type(n) == "string" and n ~= "" then out[#out + 1] = n end end
  return (#out > 0) and out or nil
end
-- Gehoert der Eintrag zu diesem Spieler? (auch: hat "Coins fuer die Gruppe" bekommen)
function NL.HistHas(h, name)
  if h.name == name then return true end
  for _, n in ipairs(type(h.p) == "table" and h.p or {}) do if n == name then return true end end
  return false
end
function NL.HasDecayAt(t)
  local h = NexLootDB and NexLootDB.history or {}
  for i = #h, math.max(1, #h - 30), -1 do if h[i].key == "V" and h[i].t == t then return true end end
  return false
end
-- Spieler komplett loeschen (0.21): Coins und alle Historie-Eintraege. Kein eigener Befehl im Protokoll:
-- Stand + 1 und Voll-Abgleich, so uebernehmen es auch aeltere Versionen.
function NL.HistCount(name)
  local n = 0
  for _, h in ipairs(NexLootDB and NexLootDB.history or {}) do if h.name == name then n = n + 1 end end
  return n
end
function NL.DeletePlayer(name)
  if TEST.on or not RequireOfficer() or not NexLootDB or not name then return false end
  local had = NexLootDB.coins[name]
  if had == nil and NL.HistCount(name) == 0 then return false end
  NexLootDB.coins[name] = nil
  local keep = {}
  for _, h in ipairs(NexLootDB.history) do if h.name ~= name then keep[#keep + 1] = h end end
  NexLootDB.history = keep
  NexLootDB.rev = NexLootDB.rev + 1
  NL.dlog, NL.dbBase = {}, time() -- (0.62.11)
  seenRev = math.max(seenRev, NexLootDB.rev)
  if IsInGuild and IsInGuild() then FullSync(false, "GUILD") else FullSync(false) end
  Refresh()
  RefreshVote()
  RefreshDB()
  return true
end

---------------------------------------------------------------
-- 0.20: Wipe-Marker (NexLootDB.wipes): wer wann was geloescht hat. Werden mit allen abgeglichen
--   Operation "X,<Zeit>,<von>,<bis>,<HS>,<all|6m|1d>,<Name>" (C = Coins, nur noch in alten Markern). Eine Session mit Start in [von, bis], die seit
--   dem Wipe nicht mehr geaendert wurde, wird nicht wieder angelegt (auch wenn sie von aelteren Versionen kommt).
---------------------------------------------------------------
NL.WIPE_PW = 358342189 -- Passwort (nur als Pruefsumme)
function NL.PwHash(str)
  local h = 7
  for i = 1, #str do h = (h * 31 + str:byte(i)) % 2147483647 end
  return h
end
-- 0.23: Wipe-Passwort legt der Gildenmeister fest (NexLootDB.wpw = { rev, h, by, at }); sonst das alte Standard-Passwort
function NL.WipeHash()
  local p = NexLootDB and NexLootDB.wpw
  return (type(p) == "table" and tonumber(p.h)) or NL.WIPE_PW
end
function NL.IsGM(name)
  name = Canon(name)
  if not name then return false end
  if IsAlwaysAllowed(name) or (NL.gm ~= nil and NL.gm == name) then return true end
  return name == ME and IsGuildLeader and IsGuildLeader() and true or false
end
function NL.WipePwOp(p)
  return format("Q,%d,%d,%s,%d", p.rev or 0, p.h or 0, p.by or "", p.at or 0)
end
function NL.ApplyWipePw(t)
  local rev, h, by, at = tonumber(t[2]), tonumber(t[3]), t[4], tonumber(t[5])
  if not (NexLootDB and rev and h and by and by ~= "") then return end
  local cur = NexLootDB.wpw
  if type(cur) == "table" then -- neuerer Stand gewinnt (gleich: spaetere Zeit, dann groessere Pruefsumme)
    local cr, ca, ch = tonumber(cur.rev) or 0, tonumber(cur.at) or 0, tonumber(cur.h) or 0
    if rev < cr or (rev == cr and ((at or 0) < ca or ((at or 0) == ca and h <= ch))) then return end
  end
  if not next(NL.rankOf) and Canon(by) ~= ME then NL.pendingQ = t return end -- Gildenliste fehlt noch: spaeter pruefen
  if not NL.IsGM(by) then return end
  NexLootDB.wpw = { rev = rev, h = h, by = Canon(by), at = at or 0 }
  if NL.RefreshOptions then NL.RefreshOptions() end
end
function NL.SetWipePassword(pw)
  if not NexLootDB or TEST.on then return false, T("Im Testmodus nicht möglich.") end
  if not NL.IsGM(ME) then return false, T("Das Wipe-Passwort legt der Gildenmeister fest.") end
  pw = strtrim(tostring(pw or ""))
  if #pw < 4 then return false, T("Mindestens 4 Zeichen.") end
  local cur = NexLootDB.wpw
  local rev = ((type(cur) == "table" and tonumber(cur.rev)) or 0) + 1
  Commit({ NL.WipePwOp({ rev = rev, h = NL.PwHash(pw), by = ME, at = time() }) })
  return true
end
function NL.Wipes()
  if not NexLootDB then return {} end
  if type(NexLootDB.wipes) ~= "table" then NexLootDB.wipes = {} end
  return NexLootDB.wipes
end
function NL.WipeOp(m)
  return format("X,%d,%d,%d,%s,%s,%s", m.at, m.from, m.to, m.what or "", m.r or "", m.by or "")
end
function NL.ParseWipe(t)
  local at, from, to = tonumber(t[2]), tonumber(t[3]), tonumber(t[4])
  if not (at and from and to) then return nil end
  local by = t[7] and t[7] ~= "" and t[7] or nil
  return { at = at, from = from, to = to, what = tostring(t[5] or ""), r = (t[6] and t[6] ~= "") and t[6] or nil, by = by }
end
function NL.ReadWipes(list)
  local out = {}
  for _, x in ipairs(type(list) == "table" and list or {}) do
    if type(x) == "table" and tonumber(x.at) and tonumber(x.from) and tonumber(x.to) then
      out[#out + 1] = { at = tonumber(x.at), from = tonumber(x.from), to = tonumber(x.to), what = tostring(x.what or ""),
        r = type(x.r) == "string" and x.r or nil, by = type(x.by) == "string" and x.by or nil }
    end
  end
  return out
end
function NL.HasWipe(m)
  for _, x in ipairs(NL.Wipes()) do
    if x.at == m.at and x.from == m.from and x.to == m.to and x.what == m.what then return true end
  end
  return false
end
function NL.AddWipe(m)
  if not NexLootDB or NL.HasWipe(m) then return false end
  local list = NL.Wipes()
  list[#list + 1] = m
  table.sort(list, function(x, y) return x.at < y.at end)
  while #list > 20 do table.remove(list, 1) end
  return true
end
function NL.WipeDesc(m)
  local parts = {}
  if m.what:find("H", 1, true) then parts[#parts + 1] = T("Historie") end
  if m.what:find("S", 1, true) then parts[#parts + 1] = T("Sessions") end
  local r = (m.r == "6m" and T("älter als 6 Monate")) or (m.r == "1d" and T("letzte 24 Std. zurückgesetzt"))
    or (m.r == "s" and T("eine Session")) or T("alles")
  return format("%s (%s)", table.concat(parts, ", "), r)
end
-- laufende Session (eigene oder die, in der wir sind) wird nie geloescht
function NL.SessActive(host, sid)
  return session.host ~= nil and (session.shost or session.host) == host and session.sid == sid
end
function NL.SessWiped(start, sid, at, host)
  if host and NL.SessActive(host, sid) then return false end
  local st = (start and start > 0) and start or sid or 0
  for _, m in ipairs(NL.Wipes()) do
    if m.what:find("S", 1, true) and st >= m.from and st <= m.to and (at or 0) <= m.at then return true end
  end
  return false
end
function NL.PruneWipedSessions()
  if not NexLootDB then return 0 end
  local list, n = NL.Sessions(), 0
  for i = #list, 1, -1 do
    local e = list[i]
    if NL.SessWiped(e.start, e.sid, e.at or e.start or e.sid, e.host) then table.remove(list, i); n = n + 1 end
  end
  return n
end

-- Was wuerde geloescht? what = { H = true, S = true }, r = "all" | "6m" | "1d" (0.56.6: ohne Coins)
NL.WIPE_RANGES = { { "all", "Alles" }, { "6m", "Älter als 6 Monate" }, { "1d", "1 Tag zurücksetzen (letzte 24 Std.)" } }
function NL.WipeHit(t, p)
  t = tonumber(t) or 0
  if p.r == "6m" then return t < p.to end
  if p.r == "1d" then return t >= p.from end
  return true
end
function NL.WipePlan(what, r)
  local now = time()
  local p = { what = what, r = r, now = now, h = 0, s = 0, lines = {} }
  if r == "6m" then p.from, p.to = 0, now - 183 * 86400
  elseif r == "1d" then p.from, p.to = now - 86400, now
  else p.from, p.to = 0, now end
  if not NexLootDB then return p end
  if what.S then
    for _, e in ipairs(NL.Sessions()) do
      local st = (e.start and e.start > 0) and e.start or e.sid or 0
      if st >= p.from and st <= p.to and not NL.SessActive(e.host, e.sid) then p.s = p.s + 1 end
    end
  end
  if what.H then for _, h in ipairs(NexLootDB.history) do if NL.WipeHit(h.t, p) then p.h = p.h + 1 end end end
  local L = p.lines
  if r == "all" then
    if what.H then L[#L + 1] = T("Historie: alle %d Einträge", p.h) end
    if what.S then L[#L + 1] = T("Sessions: alle %d", p.s) end
  elseif r == "6m" then
    local d = date("%d.%m.%y", p.to)
    if what.H then L[#L + 1] = T("Historie: %d Einträge vor dem %s", p.h, d) end
    if what.S then L[#L + 1] = T("Sessions: %d vor dem %s", p.s, d) end
  else
    local d = date("%d.%m. %H:%M", p.from)
    if what.H then L[#L + 1] = T("Historie: %d Einträge seit %s", p.h, d) end
    if what.S then L[#L + 1] = T("Sessions: %d seit %s", p.s, d) end
  end
  p.any = p.h > 0 or p.s > 0
  return p
end
-- Ausfuehren (Passwort ist schon geprueft): lokal loeschen, Marker, Stand + 1 und Voll-Abgleich an alle
function NL.DoWipe(what, r)
  if TEST.on then return false, T("Im Testmodus nicht möglich.") end
  if not NexLootDB or not CanEditDB(ME) then return false, T("Nur Gildenmeister und Offiziere können Daten löschen.") end
  if session.host then return false, T("Erst die laufende Session beenden.") end
  local p = NL.WipePlan(what, r)
  if not p.any then return false, T("Nichts zu löschen.") end
  local db, now = NexLootDB, p.now
  if what.H then
    local keep = {}
    for _, h in ipairs(db.history) do if not NL.WipeHit(h.t, p) then keep[#keep + 1] = h end end
    db.history = keep
  end
  local m = { at = now, from = p.from, to = p.to, r = r, by = ME, what = (what.H and "H" or "") .. (what.S and "S" or "") }
  NL.AddWipe(m)
  NL.PruneWipedSessions()
  db.rev = db.rev + 1
  NL.dlog, NL.dbBase = {}, now -- (0.62.11: nichts Aelteres mehr ergaenzen)
  seenRev = math.max(seenRev, db.rev)
  if IsInGuild and IsInGuild() then FullSync(true, "GUILD") else FullSync(true) end
  Refresh()
  RefreshVote()
  RefreshDB()
  say(T("Daten gelöscht: %s. Wird an alle verteilt (Stand %d).", NL.WipeDesc(m), db.rev))
  return true, p
end

-- 0.56.18: eine einzelne Session loeschen (samt der Items, die dort vergeben wurden). Ein Wipe-Marker genau fuer ihren Start
-- (wie ein Wipe): so loeschen sie auch die anderen Offiziere, die Companion-App und damit die Webapp - und keiner spielt sie
-- wieder ein. Wird die Session danach noch einmal geaendert (nachtraeglich), gilt sie wieder.
function NL.DeleteSession(e)
  if TEST.on then return false, T("Im Testmodus nicht möglich.") end
  if not NexLootDB or not CanEditDB(ME) then return false, T("Nur Gildenmeister und Offiziere können Daten löschen.") end
  if not e or NL.SessActive(e.host, e.sid) then return false, T("Die laufende Session kann man nicht löschen - erst beenden.") end
  local db, now = NexLootDB, time()
  local st = ((tonumber(e.start) or 0) > 0) and tonumber(e.start) or tonumber(e.sid) or 0
  local keep, nh = {}, 0
  for _, h in ipairs(db.history) do
    if not NL.IsCoinKey(h.key) and NL.InSession(h, e) then nh = nh + 1 else keep[#keep + 1] = h end
  end
  db.history = keep
  local m = { at = math.max(now, (tonumber(e.at) or 0) + 1), from = st, to = st, r = "s", by = ME, what = "S" }
  NL.AddWipe(m)
  NL.PruneWipedSessions()
  if NL.openSession == e then NL.openSession = nil end
  if NL.fSession == e then NL.fSession = nil end
  if NL.ended and NL.ended.retro == e then NL.ended = nil end
  db.rev = db.rev + 1
  NL.dlog, NL.dbBase = {}, now -- (0.62.11: nichts Aelteres mehr ergaenzen)
  seenRev = math.max(seenRev, db.rev)
  if IsInGuild and IsInGuild() then FullSync(true, "GUILD") else FullSync(true) end
  Refresh()
  RefreshVote()
  RefreshDB()
  say(T("Session gelöscht: %s (dazu %d Einträge in der Historie). Wird an alle verteilt (Stand %d).", NL.SessLabel(e), nh, db.rev))
  return true
end

-- Ist der Host weg (nicht mehr in der Gruppe oder offline)?
function NL.HostGone()
  local h = session.host
  if not h or h == ME or TEST.on or not IsInGroup() then return false end
  local u = UnitOf(h)
  if not u then return true end
  return (UnitIsConnected and not UnitIsConnected(u)) and true or false
end
function NL.CanTakeOver()
  return session.host ~= nil and session.host ~= ME and not NL.ended and NL.Has(ME, "T") and NL.HostGone() -- 0.25: Recht "Session uebernehmen"
end
-- Wir (oder ein anderer) leiten ab jetzt die laufende Session
function NL.ApplyTake(old, new)
  session.prev = old
  session.shost = session.shost or old
  session.host = new
  for _, it in pairs(session.items) do
    if not it.owner then it.owner = old end -- die Items des alten Hosts liegen weiter in seiner Tasche
    it.resolving = nil
  end
  if new == ME then
    for idx in pairs(session.items) do if idx > hostNext then hostNext = idx end end
    for _, it in pairs(session.items) do if it.state == "vote" then it.rdySent = nil end end
    if session.deadline then C_Timer.After(math.max(0, session.deadline - GetTime()) + 0.1, HostCheckTimeout) end
    C_Timer.After(1, HostCheckReady)
    NL.SaveSession()
    say(T("Du leitest jetzt die Session von %s. Seine Items bleiben bei ihm - die Gewinner holen sie dort ab.", NL.ColorName(old)))
  elseif old == ME then
    NL.ForgetSession()
    NL.takeTrades = true
    lastSReq = -1000
    C_Timer.After(1, function() RequestSession(true) end)
    say(T("%s hat deine Session übernommen (du warst weg). Deine Items bleiben bei dir - die Gewinner holen sie bei dir ab.", NL.ColorName(new)))
  else
    say(T("%s leitet jetzt die Session von %s.", NL.ColorName(new), NL.ColorName(old)))
  end
  NL.takeHint = nil
  Refresh()
  RefreshVote()
end
-- Der alte Host meldet sich zurueck (HI/SREQ): ihm sagen, dass wir uebernommen haben
function NL.TellTaken(who)
  if session.host ~= ME or not session.prev or session.prev ~= who or TEST.on then return end
  if GetTime() - (NL.lastTake or -1000) < 3 then return end
  NL.lastTake = GetTime()
  Send(format("TAKE\t%s\t%d", who, session.sid or 0))
end
-- Hinweis fuer alle, die uebernehmen duerfen, wenn der Host weg ist (alle 30 Sek. geprueft)
function NL.CheckHostGone()
  if NL.CanTakeOver() then
    if not NL.takeHint then
      NL.takeHint = true
      say(T("|cffffd100Der Host %s ist nicht mehr da.|r Mit „Übernehmen“ im Vergabe-Fenster (oder /nex übernehmen) leitest du die Session weiter.",
        NL.ColorName(session.host)))
      if NexLootFrame:IsShown() then Refresh() end
    end
  elseif NL.takeHint and not NL.HostGone() then
    NL.takeHint = nil
  end
end
