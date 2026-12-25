-- NexLoot: Host: Session leiten, Items zuteilen, offene Uebergaben
-- (Teil der NexLoot-Dateien, Reihenfolge in NexLoot.toc. Gemeinsame Umgebung: siehe NexLoot.lua)
local _, ns = ...
setfenv(1, ns.E)
local pairs, ipairs, type, math, table, format, strsub = pairs, ipairs, type, math, table, format, strsub

---------------------------------------------------------------
-- Host-Logik
---------------------------------------------------------------
function RequireHost()
  if CanHost(ME) then return true end
  say("Nur Raidleiter/Assistenten können das.")
  return false
end

function RequireOfficer()
  if CanEditDB(ME) then return true end
  say("Nur Gildenmeister und Offiziere können Coins und Historie ändern.")
  return false
end

---------------------------------------------------------------
-- Auto-Uebergabe: gewonnene Items, die noch gehandelt werden muessen
-- (liegt nur beim Pluendermeister, wird nicht an andere gesendet)
---------------------------------------------------------------
function PendingTrades()
  NexLootDB.trades = NexLootDB.trades or {}
  return NexLootDB.trades
end
function AddPendingTrade(name, id, t)
  local list = PendingTrades()
  list[#list + 1] = { name = name, id = id, t = t or time() }
end
function RemovePendingTrade(name, id, t)
  local list = PendingTrades()
  for i = #list, 1, -1 do
    local e = list[i]
    if e.name == name and e.id == id and (not t or e.t == t) then
      table.remove(list, i)
      return true
    end
  end
  return false
end
function HasPendingTrade(name, id)
  for _, e in ipairs(PendingTrades()) do
    if e.name == name and e.id == id then return true end
  end
  return false
end
-- 0.50.1: Anzahl eines Items in den eigenen Taschen (Items im Handelsfenster liegen bis zum Abschluss noch dort)
function NL.BagCount(itemID)
  if not (C_Container and C_Container.GetContainerNumSlots) then return 0 end
  local n = 0
  for bag = 0, (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) do
    for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info and info.itemID == itemID then n = n + (info.stackCount or 1) end
    end
  end
  return n
end
-- 0.50.1: wie viele offene Uebergaben es fuer dieses Item schon gibt (die Exemplare sind dann schon vergeben)
function NL.PendingCount(itemID)
  local n = 0
  for _, e in ipairs(PendingTrades()) do if e.id == itemID then n = n + 1 end end
  return n
end
-- 0.50.1: Liegt dieses Item in meiner Tasche (und ist noch nicht vergeben)? 0.51.1: wie sicher - 3 = Handelszeit laeuft
-- (gebunden beim Aufheben), 2 = in den letzten 3 Std. selbst gelootet, 1 = nur in der Tasche (ab Gruen; z. B. eine Lockbox
-- von vorhin), 0 = nein. Melden sich mehrere, nimmt der Host den sichersten.
function NL.HoldLevel(itemID)
  if not NexLootDB or NL.BagCount(itemID) <= NL.PendingCount(itemID) then return 0 end
  if NL.TradeLeft and NL.TradeLeft(itemID) then return 3 end
  local t = type(NexLootDB.myLoot) == "table" and NexLootDB.myLoot[itemID]
  if t and time() - t < 3 * 3600 then return 2 end
  local q = select(3, GetInfo(itemID))
  return (q and q >= 2) and 1 or 0
end
-- 0.50.1: eigener Loot aus dem Chat ("Ihr erhaltet Beute: [Item]") - fuer NL.HoldLevel
-- 0.51: auch der Loot der anderen ("X bekommt Beute: [Item]") - fuer den Loot-Tracker
local lootPats, otherPats
local function LootPat(g) return "^" .. g:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%s", "(.+)"):gsub("%%d", "%%d+") .. "$" end
function NL.OnLootMsg(text)
  text = Plain(text)
  if type(text) ~= "string" or not NexLootDB then return end
  if not lootPats then
    lootPats, otherPats = {}, {}
    for _, g in ipairs({ LOOT_ITEM_SELF, LOOT_ITEM_SELF_MULTIPLE, LOOT_ITEM_PUSHED_SELF, LOOT_ITEM_PUSHED_SELF_MULTIPLE }) do
      if type(g) == "string" then lootPats[#lootPats + 1] = LootPat(g) end
    end
    for _, g in ipairs({ LOOT_ITEM, LOOT_ITEM_MULTIPLE }) do
      if type(g) == "string" then otherPats[#otherPats + 1] = LootPat(g) end
    end
  end
  for _, pat in ipairs(lootPats) do
    local link = text:match(pat)
    local id = link and tonumber(link:match("item:(%d+)"))
    if id then
      local l, now = type(NexLootDB.myLoot) == "table" and NexLootDB.myLoot or {}, time()
      for k, t in pairs(l) do if now - t > 6 * 3600 then l[k] = nil end end
      l[id] = now
      NexLootDB.myLoot = l
      if IsInRaid and IsInRaid() then -- 0.54.1: im Raid gelootet (in den Taschen hervorheben, bis es verteilt ist)
        local rl = type(NexLootDB.raidLoot) == "table" and NexLootDB.raidLoot or {}
        for k, t in pairs(rl) do if now - t > 6 * 3600 then rl[k] = nil end end
        rl[id] = now
        NexLootDB.raidLoot = rl
      end
      if NL.TrackDrop then NL.TrackDrop(id, link, ME) end
      return
    end
  end
  for _, pat in ipairs(otherPats) do
    local who, link = text:match(pat)
    local id = link and tonumber(link:match("item:(%d+)"))
    who = who and Canon(who)
    if id and who then
      if who ~= ME and NL.TrackDrop then NL.TrackDrop(id, link, who) end
      return
    end
  end
end
function PrunePendingTrades() -- nach 24 Stunden automatisch verwerfen
  local list, cutoff = PendingTrades(), time() - 24 * 3600
  for i = #list, 1, -1 do
    if (list[i].t or 0) < cutoff then table.remove(list, i) end
  end
end

-- 0.51.1: Anfragen von Spielern ohne das Recht "Session leiten" - eine Abfrage fuer alle, die gerade warten
NL.addReqs = {}
function NL.AskAddReq(who, id)
  table.insert(NL.addReqs, { who = who, id = id })
  local lines = {}
  for i, r in ipairs(NL.addReqs) do
    if i > 8 then lines[#lines + 1] = T("... und %d weitere", #NL.addReqs - 8) break end
    local _, l = GetInfo(r.id)
    lines[#lines + 1] = (l or ("Item " .. r.id)) .. T("  |cff888888bei %s|r", NL.ColorName(r.who))
  end
  NL.Confirm("addreq", T("Diese Items sollen in die Session (sie bleiben bei den Spielern, die sie einstellen):\n%s\n\nAnnehmen?",
    table.concat(lines, "\n")), function()
      local list = NL.addReqs
      NL.addReqs = {}
      if session.host ~= ME then return end
      for _, r in ipairs(list) do HostAddItem(r.id, r.who) end
    end, function() NL.addReqs = {} end, "NexLoot - Items einstellen", { yes = "Annehmen", no = "Ablehnen" })
end

-- owner: wer das Item in der Tasche hat (bei Items, die ein anderer in unsere Session stellt)
-- 0.60.0: lootT = wann es gelootet wurde (Loot-Tracker); kt = Kill (false: keinem Kill zuordnen) - siehe NL.SendKillInfo
function HostAddItem(itemID, owner, lootT, kt)
  if session.host and session.host ~= ME then
    -- laufende Session eines anderen Hosts: dort einstellen (nach Ja/Nein). 0.51.1: jeder - ohne das Recht "Session
    -- leiten" muss der Host zustimmen
    if TEST.on then
      say(T("Es läuft bereits eine Session von %s.", session.host))
      return false
    end
    NL.AskAddToSession(itemID)
    return true
  end
  -- der Host einer laufenden Session darf weitermachen, auch wenn er nach einem
  -- Disconnect nicht mehr Raidleiter/Assistent ist
  if session.host ~= ME and not RequireHost() then return false end
  if not session.host and not TEST.on and not NL.newSid then
    -- neue Session: erst nach dem Namen fragen (oder eine alte Session fortsetzen)
    NL.queued[#NL.queued + 1] = itemID
    if owner then NL.queuedOwner[itemID] = owner end -- 0.51: (Loot-Tracker: wer es gelootet hat)
    if lootT then NL.queuedT[itemID] = lootT end -- 0.60.0: (wann - fuer den Kill)
    NL.ShowStartDialog()
    return true
  end
  if not session.host then NL.newSid = NL.newSid or NL.NewSid(ME) end
  hostNext = hostNext + 1
  NL.SendKillInfo(hostNext, itemID, owner, lootT, kt) -- 0.60.0: vorher - wer beim Kill nicht dabei war
  SSend(format("ADD\t%d\t%d\t%d\t%s\t%s\t%s\t%d", hostNext, itemID, session.sid or NL.newSid or time(),
    NL.CleanName(session.name or NL.newName or ""), owner or "", session.shost or NL.newShost or "", NL.VoteTime())) -- (0.56.18: Zeit)
  return true
end

---------------------------------------------------------------
-- 0.60.0: Nur wer beim Kill dabei war, sieht das Item. Was beim Aufheben gebunden wird, kann man nur denen handeln, die beim
-- Kill im Raid und in der Instanz waren. Beim Kill merkt sich NexLoot, wer im Raid im selben Gebiet war wie man selbst.
-- Stellt der Host ein solches Item ein, das bis 10 Minuten nach einem Kill gelootet wurde, geht vorher
-- "AX <Nr> <Kill> <Name;Name;...>" an alle: wer jetzt im Raid ist, aber beim Kill nicht dabei war. Die bekommen kein Fenster,
-- melden sich nicht (ACK), ihre Antworten zaehlen nicht und der Host wartet nicht auf sie. Wer spaeter dazukommt, steht im
-- Stand der Session (SS ... A). Aeltere Versionen kennen AX nicht (bei ihnen wie bisher).
--   NexLootDB.killRoster = { { t = Zeit, e = Encounter-ID, n = Boss, p = { [Name] = true } }, ... } (12 Std., hoechstens 20)
---------------------------------------------------------------
NL.KILL_WIN = 600
NL.queuedT = NL.queuedT or {}
function NL.KillList()
  return NexLootDB and type(NexLootDB.killRoster) == "table" and NexLootDB.killRoster or {}
end
function NL.KillSnap(enc, name)
  if not (NexLootDB and IsInRaid and IsInRaid() and GetRaidRosterInfo) then return false end
  local e, n = tonumber(Plain(enc)), Plain(name)
  if not (e and e > 0) then e = nil end
  if type(n) ~= "string" or n == "" then n = nil end
  local rows, myZone = {}, nil
  for i = 1, (GetNumGroupMembers() or 0) do
    local u = "raid" .. i
    local k = IsMe(u) and ME or UnitKey(u)
    local rn, _, _, _, _, _, z = GetRaidRosterInfo(i)
    if not k and Plain(rn) then k = Canon(rn) end
    z = Plain(z)
    z = (type(z) == "string" and z ~= "") and z or nil
    if k then
      rows[#rows + 1] = { k, z }
      if k == ME then myZone = z end
    end
  end
  if #rows == 0 then return false end
  local p, cnt = {}, 0
  for _, r in ipairs(rows) do
    if not myZone or not r[2] or r[2] == myZone then p[r[1]] = true; cnt = cnt + 1 end
  end
  if cnt < math.min(5, #rows) then for _, r in ipairs(rows) do p[r[1]] = true end end -- (Gebiete passen nicht: lieber alle)
  local now, keep, hit = time(), {}, nil
  for _, k in ipairs(NL.KillList()) do
    if type(k) == "table" and type(k.p) == "table" and (tonumber(k.t) or 0) > now - 12 * 3600 then
      if not hit and now - (tonumber(k.t) or 0) < 120 and ((e and k.e == e) or (n and k.n == n)) then hit = k end
      keep[#keep + 1] = k
    end
  end
  if hit then -- (ENCOUNTER_END und BOSS_KILL: ein Kill)
    for nm in pairs(p) do hit.p[nm] = true end
  else
    keep[#keep + 1] = { t = now, e = e, n = n, p = p }
  end
  while #keep > 20 do table.remove(keep, 1) end
  NexLootDB.killRoster = keep
  return true
end
do
  local f = CreateFrame("Frame")
  pcall(f.RegisterEvent, f, "ENCOUNTER_END")
  pcall(f.RegisterEvent, f, "BOSS_KILL")
  f:SetScript("OnEvent", function(_, event, a1, a2, _, _, a5)
    local ok = Plain(a5)
    if event ~= "BOSS_KILL" and not (ok == 1 or ok == true) then return end
    local done, got = pcall(NL.KillSnap, a1, a2)
    if not (done and got) then C_Timer.After(3, function() pcall(NL.KillSnap, a1, a2) end) end -- (im Kampf evtl. noch geheim)
  end)
end
-- Kill zu einem Loot-Zeitpunkt: der letzte davor, hoechstens 10 Minuten her
function NL.KillFor(t)
  t = tonumber(t) or time()
  local best
  for _, k in ipairs(NL.KillList()) do
    local kt = tonumber(k.t) or 0
    if type(k.p) == "table" and kt <= t + 5 and t - kt <= NL.KILL_WIN and (not best or kt > (tonumber(best.t) or 0)) then best = k end
  end
  return best
end
function NL.KillByT(kt)
  kt = tonumber(kt)
  for _, k in ipairs(NL.KillList()) do if kt and tonumber(k.t) == kt and type(k.p) == "table" then return k end end
  return nil
end
-- nur, was beim Aufheben gebunden wird (BoE, beim Benutzen, ohne Bindung: kann jeder bekommen); unbekannt zaehlt als gebunden
function NL.KillBound(itemID)
  local bt = tonumber(Plain((select(14, GetInfo(itemID)))))
  return not (bt == 0 or bt == 2 or bt == 3)
end
-- wer jetzt im Raid ist und beim Kill nicht dabei war, dazu wer schon vorher als nicht dabei galt (sortiert)
function NL.AwayList(k, old)
  local set, l = {}, {}
  if k and type(k.p) == "table" then
    for n in pairs(Roster()) do if not k.p[n] then set[n] = true end end
  end
  for n in pairs(type(old) == "table" and old or {}) do set[n] = true end
  for n in pairs(set) do l[#l + 1] = n end
  table.sort(l)
  return l
end
function NL.IsAway(it, name)
  return (name and type(it) == "table" and type(it.away) == "table" and it.away[name]) and true or false
end
function NL.SendKillInfo(idx, itemID, owner, lootT, kt)
  if TEST.on or kt == false or not NexLootDB or not NL.KillBound(itemID) then return end
  local k = kt and NL.KillByT(kt)
  if not k then
    local t = lootT or (not owner and type(NexLootDB.myLoot) == "table" and NexLootDB.myLoot[itemID]) or time()
    k = NL.KillFor(t)
  end
  if not k then return end
  local chunks = Chunks(NL.AwayList(k))
  if #chunks == 0 then chunks[1] = "" end
  for _, ch in ipairs(chunks) do SSend(format("AX\t%d\t%d\t%s", idx, k.t, ch)) end
end
-- AX kommt vor ADD (gleicher Absender): erst merken, ADD nimmt es (NL.TakeAway)
NL.axPend = {}
function NL.OnAway(who, a, b, c)
  local idx, kt = tonumber(a), tonumber(b)
  if not (idx and kt) or (session.host and session.host ~= who) then return end
  local p = NL.axPend[idx]
  if not (p and p.who == who and p.kt == kt and GetTime() - p.at < 30) then
    p = { who = who, kt = kt, at = GetTime(), set = {} }
    NL.axPend[idx] = p
  end
  for n in string.gmatch(c or "", "[^;]+") do p.set[n] = true end
end
function NL.TakeAway(idx, it, who)
  local p = NL.axPend[idx]
  NL.axPend[idx] = nil
  if not (p and it and p.who == who and GetTime() - p.at < 30) then return end
  it.kt, it.away = p.kt, p.set
  if p.set[ME] and who ~= ME then NL.AwayNotice() end
end
function NL.AwayNotice()
  NL.awayN = (NL.awayN or 0) + 1
  if NL.awaySay then return end
  NL.awaySay = true
  C_Timer.After(1.5, function()
    NL.awaySay = nil
    local n = NL.awayN or 0
    NL.awayN = 0
    if n > 0 then
      say(T("%d Item(s) in der Session bekommst du nicht angezeigt: Du warst beim Kill nicht dabei - gebundene Items kann man nur denen handeln, die dabei waren. Ansehen: /nex, dann „Alle zeigen“.", n))
    end
  end)
end
-- RDY: sind alle diese Items fuer mich „nicht dabei“? (dann die Vergabe nicht aufmachen)
function NL.AllAway(list)
  if #list == 0 then return false end
  for _, idx in ipairs(list) do if not NL.IsAway(session.items[idx], ME) then return false end end
  return true
end

-- 0.50: kein Wuerfeln mehr. Wollte niemand das Item (alle passen), schliesst der Host es gleich ab: "Kein Interesse"
-- bzw. an den Entzauberer (Loot-Einstellungen, "automatisch"). Sonst stimmt der Council ab und der Host teilt zu.
function NL.BestPrio(it)
  local best = 0
  for _, key in pairs(it.responses or {}) do
    local r = RESP_BY_KEY[key]
    if r and r.prio > best then best = r.prio end
  end
  return best
end
function HostResolve(idx)
  local it = session.items[idx]
  if not it or it.state ~= "ready" or session.host ~= ME or it.resolving or NL.BestPrio(it) > 0 then return end
  if not TEST.on and RESTRICT_TO_OFFICERS and not NL.Has(ME, "F") then return end
  it.resolving = true -- Schutz gegen Doppelklick, bis das Ergebnis (RES) zurueckkommt
  C_Timer.After(10, function() it.resolving = nil end)
  RememberItem(it.id)
  it.award = nil
  local de = NL.DEName() -- niemand wollte es: auf Wunsch gleich an den Entzauberer (Loot-Einstellungen)
  if de and NL.LootCfg().deAuto then
    it.resolving = nil
    if NL.HostAssign(idx, de, "DE") then return end
    it.resolving = true
  end
  SSend(format("RES\t%d\t-\tKein Interesse", idx))
end

-- 0.50: Was passiert, wenn der Host das Item <name> zuteilt? (Antwort und Council-Ergebnis - keine Coins mehr)
function NL.AssignPlan(it, name, mode)
  local key = it.responses[name]
  local r = key and RESP_BY_KEY[key]
  local p = { name = name, r = r, lost = 0, coins = 0,
    key = (r and r.key ~= "PASS") and r.key or "MAN",
    label = (r and r.key ~= "PASS") and r.label or "von Hand zugeteilt" }
  p.council = NL.CouncilText(it, name)
  if mode == "DE" then p.key, p.label, p.council = "DE", "zum Entzaubern", "" end -- zum Entzaubern: ohne Council
  return p
end
-- Ergebnis "Name (BiS, Council 3:1)" - deutsch fuer die Daten (Sessions, Webapp, Discord), Anzeige ueber NL.DT
function NL.ResultText(p)
  if p.council ~= "" then return format("%s (%s, %s)", p.name, p.label, p.council) end
  return format("%s (%s)", p.name, p.label)
end
-- Kurzfassung in der eingestellten Sprache (Chat, Knopf, Menue): "BiS, Council 3:1"
function NL.PlanShort(p)
  local t = T(p.label)
  if p.council ~= "" then t = t .. ", " .. NL.DT(p.council) end
  return t
end
NL.PlanText = NL.PlanShort
function NL.CanAssign(it)
  return it ~= nil and (it.state == "ready" or it.state == "rolled" or (it.state == "done" and (not it.winner or it.winner == "-")))
end
-- Item zuteilen: Historie, Uebergabe, Ansage im Chat (mode "DE": zum Entzaubern)
function NL.HostAssign(idx, name, mode)
  local it = session.items[idx]
  if not it or not name or session.host ~= ME or it.resolving or not NL.CanAssign(it) then return false end
  if not TEST.on and not NL.RequireRight("F") then return false end
  it.resolving = true
  C_Timer.After(10, function() it.resolving = nil end)
  local p = NL.AssignPlan(it, name, mode)
  local _, link = GetInfo(it.id)
  link = link or ("item:" .. it.id)
  RememberItem(it.id)
  Announce(strsub(format("[NexLoot] %s -> %s (%s)", link, name, T(p.label)), 1, 250)) -- 0.62.8: im Raid nur BiS / Upgrade usw., ohne Council und Stimmen
  local now = time()
  Commit({ NL.HistOp(now, name, it.id, 0, p.key, session.sid, (p.council ~= "") and p.council or nil) })
  it.award = { name = name, lost = 0, t = now }
  -- Uebergabe merkt sich, wer das Item in der Tasche hat (Host oder wer es eingestellt hat)
  local seek = ""
  if not TEST.on and (it.owner or ME) == ME then
    if NL.BagCount(it.id) > NL.PendingCount(it.id) then
      if name ~= ME then AddPendingTrade(name, it.id, now) end
    else -- 0.50.1: nicht in unserer Tasche - wer es frisch gelootet hat, meldet sich (HAVE) und handelt es selbst
      seek = "?"
      it.seek = { name = name, t = now }
      C_Timer.After(6, function() NL.SeekDone(idx, it) end)
    end
  end
  local res = NL.ResultText(p)
  if not TEST.on then -- 0.62.11: gleich hier eintragen (nicht erst, wenn die eigene Nachricht zurueckkommt) - sonst war das Item nach einem
    it.winner, it.result, it.state, it.suggest, it.tie = name, res, "done", nil, nil -- /reload dazwischen noch offen und die Historie doppelt
    it.unsent = "RES"
    NL.LogResult(idx, name, res)
  end
  SSend(format("RES\t%d\t%s\t%s\t%s", idx, name, res, seek))
  return true
end
-- 0.50.1: Hat sich niemand gemeldet, bleibt die Uebergabe wie bisher beim Host (z. B. liegt das Item noch in der Leiche)
function NL.SeekPick(idx, it) -- 0.51.1: der sicherste, der sich gemeldet hat
  if session.host ~= ME or session.items[idx] ~= it or not (it.seek and it.seek.best) then return end
  local who = it.seek.best.who
  it.seek = nil
  it.owner = who
  SSend(format("OWN\t%d\t%s", idx, who))
end
function NL.SeekDone(idx, it)
  if session.host ~= ME or session.items[idx] ~= it or not it.seek then return end
  if it.seek.best then NL.SeekPick(idx, it) return end
  local s = it.seek
  it.seek = nil
  if s.name ~= ME then AddPendingTrade(s.name, it.id, s.t) end
  SSend(format("OWN\t%d\t%s", idx, ME))
  local _, link = GetInfo(it.id)
  say(T("%s liegt nicht in deiner Tasche, und sonst hat sich niemand gemeldet - die Übergabe steht bei dir unter „Übergaben“.",
    link or ("Item " .. it.id)))
  Refresh()
end

-- "Zuteilen" teilt direkt zu
function NL.AskAssign(idx, name, mode)
  if NexLootDB then NexLootDB.askAssign = nil end -- alte Einstellung aufraeumen
  NL.HostAssign(idx, name, mode)
end

-- Item neu oeffnen: Ergebnis rueckgaengig machen (Coins zurueck, Historie-Eintrag weg)
-- Vergabe zurueckdrehen: Coins zurueck, Historie-Eintrag und offene Uebergabe weg.
-- Gibt die alte Vergabe zurueck und ob die Uebergabe noch offen war.
function UndoAward(it)
  it.seek = nil -- 0.50.1: (Suche nach dem, der das Item hat, abbrechen)
  local a = it.award
  if not a and not TEST.on and it.winner and it.winner ~= "-" then
    -- nach einem Reload des Hosts: Vergabe aus der Historie rekonstruieren
    local h = NexLootDB.history
    for i = #h, 1, -1 do
      if h[i].id == it.id and h[i].name == it.winner and (not h[i].s or h[i].s == session.sid) then -- (0.62.11: nur aus dieser Session)
        a = { name = h[i].name, lost = h[i].cost, t = h[i].t }
        break
      end
    end
  end
  local hadTrade = false
  if a then
    hadTrade = RemovePendingTrade(a.name, it.id, a.t)
    local ops = {}
    if a.lost > 0 then ops[#ops + 1] = format("B,%s,%d", a.name, Coins(a.name) + a.lost) end
    local h = NexLootDB.history
    for i = #h, 1, -1 do
      if h[i].t == a.t and h[i].name == a.name and h[i].id == it.id then
        ops[#ops + 1] = NL.HistRemOp(i)
        break
      end
    end
    if #ops > 0 then Commit(ops) end
    it.award = nil
  end
  return a, hadTrade
end

-- 0.25: Item aus dem frueheren Teil einer fortgesetzten Session neu oeffnen: alte Vergabe zuruecknehmen
-- (Coins zurueck, Historie-Eintrag weg) und das Item neu zur Abstimmung stellen
function NL.ReopenOld(key)
  local items = NL.ViewItems()
  local it = items and items[key]
  if not (it and it.old) or session.host ~= ME or not NexLootDB then return end
  if not TEST.on and not NL.RequireRight("F") then return end
  local e = NL.FindSession(session.shost or session.host, session.sid)
  local h, ops = NexLootDB.history, {}
  local _, link = GetInfo(it.id)
  link = link or ("item:" .. it.id)
  if it.winner and it.winner ~= "-" then
    for i = #h, 1, -1 do
      local x = h[i]
      if x.id == it.id and x.name == it.winner and not NL.IsCoinKey(x.key) and (not e or NL.InSession(x, e)) then
        if (x.cost or 0) > 0 then ops[#ops + 1] = format("B,%s,%d", x.name, Coins(x.name) + x.cost) end
        ops[#ops + 1] = NL.HistRemOp(i)
        if not RemovePendingTrade(x.name, x.id, x.t) and x.name ~= ME then
          say(T("|cffff6060Achtung:|r %s wurde evtl. schon an %s gehandelt - bitte selbst klären.", link, x.name))
        end
        break
      end
    end
  end
  if #ops > 0 then Commit(ops) end
  if e and it.ridx then e.items[it.ridx] = nil end
  Announce(strsub(T("[NexLoot] %s (früherer Teil der Session) wurde neu geöffnet.", link), 1, 250))
  sel = nil
  HostAddItem(it.id, nil, nil, it.kt or false) -- (0.60.0: frueherer Teil - keinem neuen Kill zuordnen)
  Refresh()
end

-- 0.25.1: Item einer nachtraeglich geoeffneten Session (bzw. frueherer Teil einer fortgesetzten): Item + Session-Eintrag
function NL.RetroItem(k)
  if k == nil or not NexLootDB then return nil end
  if NL.ended and NL.ended.retro and not session.host then
    local it = NL.ended.items[k]
    if it then return it, NL.ended.retro end
  elseif session.host == ME and type(k) == "string" then
    local items = NL.ViewItems()
    local it = items and items[k]
    if it and it.old then return it, NL.FindSession(session.shost or session.host, session.sid) end
  end
  return nil
end
-- Session-Eintrag: geaendert (eine schon beendete Session bekommt eine neue Endzeit - die Companion-App postet dann
-- bei Discord eine Korrektur)
function NL.RetroTouch(e, ops)
  if not (e and e.stop) then return end
  local now = time()
  e.stop = math.max(e.stop + 1, now) -- (immer spaeter als vorher)
  e.at = math.max((e.at or 0) + 1, now)
  ops[#ops + 1] = NL.SessionOp(e.sid, e.host, e.start, e.stop, e.name, e.at)
end
function NL.RetroSave(it, e)
  if not e then return end
  local idx = it.ridx
  if not idx then -- Item nur aus der Historie: eigener Eintrag (weit hinter den Nummern einer laufenden Session)
    idx = 10000
    for k in pairs(e.items) do if type(k) == "number" and k >= idx then idx = k + 1 end end
    it.ridx = idx
  end
  local x = e.items[idx] or { id = it.id }
  e.items[idx] = x
  x.w, x.r = it.winner, it.result
  NL.SaveDetail(x, it)
end
-- alte Vergabe zuruecknehmen (Coins zurueck, Historie-Eintrag weg) - Operationen an ops anhaengen
function NL.RetroUndo(it, e, ops)
  local w = it.winner
  it.winner, it.result = nil, nil
  if not w or w == "-" then return end
  local h = NexLootDB.history
  for i = #h, 1, -1 do
    local x = h[i]
    if x.id == it.id and x.name == w and not NL.IsCoinKey(x.key) and (not e or NL.InSession(x, e)) then
      if (x.cost or 0) > 0 then ops[#ops + 1] = format("B,%s,%d", x.name, Coins(x.name) + x.cost) end
      ops[#ops + 1] = NL.HistRemOp(i)
      -- 0.50.1: offene Uebergabe an den alten Gewinner weg - dann liegt das Item noch bei uns (fuer die neue Zuteilung)
      if x.name == ME or RemovePendingTrade(x.name, x.id, x.t) or RemovePendingTrade(x.name, x.id) then
        it.held = true
      else
        it.held = false
        local _, link = GetInfo(it.id)
        say(T("|cffff6060Achtung:|r %s wurde evtl. schon an %s gehandelt - bitte selbst klären.", link or ("item:" .. it.id), x.name))
      end
      return
    end
  end
end
-- 0.50: neu auswerten: wollte es niemand, ist es erledigt ("Kein Interesse"), sonst wartet es auf die Zuteilung
function NL.RetroResolve(it)
  for n, k in pairs(it.responses) do it.responses[n] = NormKey(k) end
  it.suggest, it.tie, it.rolls = nil, nil, nil
  if NL.BestPrio(it) == 0 then
    it.state, it.winner, it.result = "done", "-", "Kein Interesse"
    return
  end
  it.state, it.winner, it.result = "ready", nil, nil
end
-- Antwort nachtraeglich korrigieren: alte Vergabe zurueck, neu auswerten (zugeteilt wird danach von Hand)
function NL.RetroCorrect(k, name, key)
  local it, e = NL.RetroItem(k)
  if not it or not name or TEST.on or not RequireOfficer() then return end
  local hadWinner = it.winner ~= nil and it.winner ~= "-"
  local ops = {}
  NL.RetroUndo(it, e, ops)
  if key == "NONE" then it.responses[name] = nil else it.responses[name] = key end
  NL.RetroResolve(it, name)
  if hadWinner or #ops > 0 then NL.RetroTouch(e, ops) end
  if #ops > 0 then Commit(ops) end
  NL.RetroSave(it, e)
  local _, link = GetInfo(it.id)
  say(T("Nachträglich korrigiert (%s): %s jetzt „%s“%s.", link or ("Item " .. it.id), NL.ColorName(name),
    (key == "NONE") and T("keine Antwort") or KeyText(key),
    (it.state == "ready") and T(" - jetzt neu zuteilen (Rechtsklick auf einen Spieler)") or T(" - niemand will es")))
  Refresh()
  RefreshDB()
end
-- 0.56.18: nachtraeglich umverteilen - ein schon vergebenes Item direkt an einen anderen Spieler oder zum Entzaubern
-- (bis 0.56.17: erst die Antwort des Gewinners auf "Passen" korrigieren, dann neu zuteilen)
function NL.RetroReassign(k, name, mode)
  local it, e = NL.RetroItem(k)
  if not it or not name or TEST.on or not RequireOfficer() then return false end
  if not (it.state == "done" and it.winner and it.winner ~= "-") then return NL.RetroAssign(k, name, mode) end
  if it.winner == name and mode ~= "DE" then return false end
  local ops = {}
  NL.RetroUndo(it, e, ops)
  it.state = "ready"
  if #ops > 0 then Commit(ops) end
  return NL.RetroAssign(k, name, mode)
end
-- nachtraeglich zuteilen (mode "DE": zum Entzaubern): Historie wie beim normalen Zuteilen, ohne Ansage im Chat
function NL.RetroAssign(k, name, mode)
  local it, e = NL.RetroItem(k)
  if not it or not name or TEST.on or not RequireOfficer() or not NL.CanAssign(it) then return false end
  local p = NL.AssignPlan(it, name, mode)
  if mode ~= "DE" then p.council = "nachträglich" end -- (ohne Council: ein Offizier hat es spaeter zugeteilt)
  local now = time()
  local ops = { NL.HistOp(now, name, it.id, 0, p.key, e and e.sid, (p.council ~= "") and p.council or nil) }
  NL.RetroTouch(e, ops)
  Commit(ops)
  it.winner = name
  it.result = NL.ResultText(p)
  it.state, it.suggest, it.tie = "done", nil, nil
  -- 0.50.1: liegt das Item (noch) bei uns, kommt es unter "Übergaben" - auch beim Umverteilen von X auf Y
  local held = it.held
  if held == nil then held = NL.BagCount(it.id) > 0 end
  it.held = nil
  local queued = held and name ~= ME
  if queued then AddPendingTrade(name, it.id, now) end
  NL.RetroSave(it, e)
  local _, link = GetInfo(it.id)
  if queued then
    say(T("Nachträglich: %s -> %s (%s). Steht jetzt unter „Übergaben“.", link or ("Item " .. it.id), NL.ColorName(name), NL.PlanShort(p)))
  elseif name == ME then
    say(T("Nachträglich: %s -> %s (%s).", link or ("Item " .. it.id), NL.ColorName(name), NL.PlanShort(p)))
  else
    say(T("Nachträglich: %s -> %s (%s). Die Übergabe bitte selbst klären.", link or ("Item " .. it.id), NL.ColorName(name), NL.PlanShort(p)))
  end
  Refresh()
  RefreshDB()
  return true
end

function HostReopen(idx)
  local it = session.items[idx]
  if not it or (it.state ~= "done" and it.state ~= "rolled") or session.host ~= ME then return end
  if not TEST.on and not NL.RequireRight("F") then return end
  local wasDone = (it.state == "done")
  if wasDone then UndoAward(it) end
  if not TEST.on then -- 0.62.11: gleich hier (wie beim Korrigieren) - die Historie ist schon geaendert
    it.result, it.winner, it.rolls, it.suggest, it.tie, it.votes, it.state = nil, nil, nil, nil, nil, nil, "ready"
    it.unsent = "REO"
    NL.LogResult(idx, nil, nil)
  end
  SSend("REO\t" .. idx)
  if wasDone then -- war schon vergeben: im Chat bekanntgeben
    local _, rlink = GetInfo(it.id)
    Announce(strsub(T("[NexLoot] %s wurde neu geöffnet.", rlink or ("item:" .. it.id)), 1, 250))
  end
end

-- Korrektur nach der Zuteilung (Spieler hat sich verklickt): alte Vergabe zurueck, Antwort aendern - das Item ist
-- wieder offen (Council stimmt neu ab, der Host teilt neu zu)
function HostCorrect(idx, name, key)
  local it = session.items[idx]
  if not it or (it.state ~= "done" and it.state ~= "rolled") or session.host ~= ME or not name then return end
  if not TEST.on and not NL.RequireRight("F") then return end
  local a, hadTrade
  if it.state == "done" then a, hadTrade = UndoAward(it) end
  if a and not TEST.on and a.name ~= ME and not hadTrade and (it.owner or ME) == ME then
    say(T("|cffff6060Achtung:|r Das Item wurde schon an %s gehandelt - bitte selbst klären.", a.name))
  end
  -- sofort lokal anwenden (die Echos von REO/SET aendern spaeter dasselbe)
  it.result, it.winner, it.rolls, it.state, it.suggest = nil, nil, nil, "ready", nil
  if key == "NONE" then it.responses[name] = nil else it.responses[name] = key end
  SSend("REO\t" .. idx)
  SSend(format("SET\t%d\t%s\t%s", idx, name, key))
  local _, link = GetInfo(it.id)
  local label = (key == "NONE") and T("keine Antwort") or KeyText(key)
  Announce(strsub(T("[NexLoot] Korrektur bei %s: %s jetzt '%s'.", link or ("item:" .. it.id), name, label), 1, 250))
  HostResolve(idx) -- (wollte es danach niemand mehr: gleich erledigt)
end

---------------------------------------------------------------
-- 0.54.1: Raid-Loot in den Taschen hervorheben - was du noch uebergeben oder verteilen musst:
--   gold: Uebergabe offen (jemand hat es gewonnen, es liegt noch bei dir) - Tooltip: fuer wen, wie lange noch handelbar
--   blau: noch zu verteilen - in der laufenden Session noch nicht vergeben, oder im Raid gelootet (ab der Qualitaet des
--         Loot-Trackers, letzte 6 Stunden; nur Offiziere) und nicht an dich vergeben
-- Rahmen in den Taschen von WoW; mit Taschen-Addons (Bagnon ...) nur die Zeile im Tooltip.
---------------------------------------------------------------
local glowAt, glowMap = -10, {}
function NL.BagLootMap()
  local now = GetTime()
  if now - glowAt < 0.5 then return glowMap end
  glowAt = now
  local m = {}
  if NexLootDB then
    for _, e in ipairs(PendingTrades()) do if e.id and not m[e.id] then m[e.id] = { k = "trade", n = e.name } end end
    for _, it in pairs(session.items or {}) do
      if it.id and not m[it.id] and it.state ~= "done" and ((session.host == ME and not it.owner) or it.owner == ME) then
        m[it.id] = { k = "dist" }
      end
    end
    local rl = NexLootDB.raidLoot
    if type(rl) == "table" and next(rl) and CanEditDB(ME) then
      local t0, won, minQ, h = time(), {}, (NL.TrackQ and NL.TrackQ()) or 4, NexLootDB.history or {}
      for i = #h, math.max(1, #h - 400), -1 do -- schon an dich vergeben (gewonnen)?
        local x = h[i]
        if x and x.name == ME and x.id then won[x.id] = math.max(won[x.id] or 0, x.t or 0) end
      end
      for id, t in pairs(rl) do
        if not m[id] and t0 - t <= 6 * 3600 and (won[id] or 0) < t - 60 then
          local q = select(3, GetInfo(id))
          if q and q >= minQ then m[id] = { k = "dist", raid = true } end
        end
      end
    end
  end
  glowMap = m
  return m
end
local function BagItemID(bag, slot)
  if not (C_Container and bag and slot) then return nil end
  if C_Container.GetContainerItemID then return C_Container.GetContainerItemID(bag, slot) end
  local info = C_Container.GetContainerItemInfo and C_Container.GetContainerItemInfo(bag, slot)
  return info and info.itemID
end
local function Glow(btn, s)
  local g = btn.nlGlow
  if not s then
    if g then g:Hide() end
    return
  end
  if not g then
    g = btn:CreateTexture(nil, "OVERLAY")
    g:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    g:SetBlendMode("ADD")
    g:SetPoint("CENTER")
    local w = btn:GetWidth() or 37
    if w < 20 then w = 37 end
    g:SetSize(w * 1.8, w * 1.8)
    btn.nlGlow = g
  end
  if s.k == "trade" then g:SetVertexColor(1, 0.82, 0, 1) else g:SetVertexColor(0.3, 0.8, 1, 1) end
  g:Show()
end
local function BagFrames()
  local out = {}
  for i = 1, (NUM_CONTAINER_FRAMES or 13) do
    local f = _G["ContainerFrame" .. i]
    if f then out[#out + 1] = f end
  end
  return out
end
function NL.BagGlowUpdate()
  local m = NL.BagLootMap()
  for i, f in ipairs(BagFrames()) do
    if f:IsShown() then
      local name = (f.GetName and f:GetName()) or ("ContainerFrame" .. i)
      local items = (type(f.Items) == "table") and f.Items or nil
      for j = 1, 40 do
        local b = (items and items[j]) or _G[name .. "Item" .. j]
        if not b then break end
        if b:IsShown() then
          local bag = (b.GetBagID and b:GetBagID()) or f:GetID()
          local id = BagItemID(bag, b:GetID())
          Glow(b, id and m[id] or nil)
        elseif b.nlGlow then
          b.nlGlow:Hide()
        end
      end
    end
  end
end
function NL.BagGlowTip(tip, bag, slot)
  local id = BagItemID(bag, slot)
  local s = id and NL.BagLootMap()[id]
  if not s then return end
  if s.k == "trade" then
    local left = NL.CachedLeft and NL.CachedLeft(id)
    tip:AddLine("NexLoot: " .. T("für %s - Übergabe offen", s.n) .. (left and ("  " .. T("(noch %s handelbar)", NL.FmtLeft(left))) or ""),
      1, 0.82, 0, true)
  else
    tip:AddLine("NexLoot: " .. T(s.raid and "im Raid gelootet - noch nicht verteilt" or "in der Session - noch nicht vergeben"), 0.3, 0.8, 1, true)
  end
  tip:Show()
end
do -- Taschen auf: sofort, Taschen geaendert: sofort, sonst jede Sekunde, solange eine Tasche offen ist
  local drv, acc = CreateFrame("Frame"), 0
  NL.bagDrv = drv
  drv:RegisterEvent("BAG_UPDATE_DELAYED")
  drv:SetScript("OnEvent", function() glowAt = -10; NL.BagGlowUpdate() end)
  drv:SetScript("OnUpdate", function(_, el)
    acc = acc + (el or 0)
    if acc < 1 then return end
    acc = 0
    for _, f in ipairs(BagFrames()) do
      if f:IsShown() then NL.BagGlowUpdate() return end
    end
  end)
  for _, f in ipairs(BagFrames()) do
    if f.HookScript then f:HookScript("OnShow", function() C_Timer.After(0, NL.BagGlowUpdate) end) end
  end
  if GameTooltip and GameTooltip.SetBagItem and hooksecurefunc then
    hooksecurefunc(GameTooltip, "SetBagItem", function(tip, bag, slot) NL.BagGlowTip(tip, bag, slot) end)
  end
end
