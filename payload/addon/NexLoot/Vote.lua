-- NexLoot: Abstimmung, Testmodus, Wiederherstellen nach Disconnect, Sessions
-- (Teil der NexLoot-Dateien, Reihenfolge in NexLoot.toc. Gemeinsame Umgebung: siehe NexLoot.lua)
local _, ns = ...
setfenv(1, ns.E)
local pairs, ipairs, next, type, tostring, tonumber, select, math, table, format, strtrim, wipe = pairs, ipairs, next, type, tostring, tonumber, select, math, table, format, strtrim, wipe

---------------------------------------------------------------
-- Abstimmung
--  * Jeder Client meldet sich per ACK, sobald er ein Item bekommen hat.
--  * Ein Item ist fertig abgestimmt, wenn alle Spieler mit Addon, die es
--    bekommen haben und noch in der Gruppe sind, eine Antwort gewaehlt haben.
--  * Der Host entscheidet das und schickt RDY an alle.
---------------------------------------------------------------
function ItemsInState(want)
  local list = {}
  for idx, it in pairs(session.items) do
    if (want == "vote") == (it.state == "vote") then list[#list + 1] = idx end
  end
  table.sort(list)
  return list
end
function VoteItems() return ItemsInState("vote") end   -- noch in Abstimmung
function OpenItems() return ItemsInState("open") end   -- im Vergabe-Fenster (ready + done)

function MissingVoters(it, members)
  local missing = {}
  for name in pairs(it.acks) do
    if members[name] and not it.responses[name] and not NL.IsAway(it, name) then missing[#missing + 1] = name end
  end
  table.sort(missing)
  return missing
end

ackPending, ackScheduled = {}, false
function QueueAck(idx)
  ackPending[#ackPending + 1] = idx
  if ackScheduled then return end
  ackScheduled = true
  C_Timer.After(1, function()
    ackScheduled = false
    if #ackPending > 0 then
      SSend("ACK\t" .. table.concat(ackPending, ",") .. "\t" .. VERSION)
      wipe(ackPending)
    end
  end)
end

-- Alle Items einer Runde werden gemeinsam fertig: erst wenn fuer JEDES offene Item
-- alle Stimmen da sind, geht die Vergabe auf (bis dahin kann jeder seine Wahl aendern).
readyCheckScheduled = false
function HostCheckReady()
  if session.host ~= ME then return end
  -- 0.62.11: gerade neu geladen: erst die Antworten holen, die in der Zwischenzeit kamen (SREQ, siehe ApplySnapshot) - hoechstens 10 s
  local rest = NL.restoredAt and 10 - (GetTime() - NL.restoredAt) or 0
  if rest > 0 and not TEST.on and IsInGroup() and GetNumGroupMembers and GetNumGroupMembers() > 1 then
    if not NL.restoreWait then
      NL.restoreWait = true
      C_Timer.After(rest + 0.1, function() NL.restoreWait = nil; HostCheckReady() end)
    end
    return
  end
  local now, members = GetTime(), Roster()
  local list, waitFor = {}, nil
  for idx, it in pairs(session.items) do
    if it.state == "vote" and not it.rdySent then
      local age = now - (it.posted or now)
      if age < ACK_GRACE then
        waitFor = math.max(waitFor or 0, ACK_GRACE - age)
      elseif not next(it.acks) or #MissingVoters(it, members) > 0 then
        return -- es fehlen noch Stimmen
      end
      list[#list + 1] = idx
    end
  end
  if waitFor then
    if not readyCheckScheduled then
      readyCheckScheduled = true
      C_Timer.After(waitFor + 0.1, function() readyCheckScheduled = false; HostCheckReady() end)
    end
    return
  end
  if #list > 0 then
    table.sort(list)
    for _, idx in ipairs(list) do session.items[idx].rdySent = true end
    SSend("RDY\t" .. table.concat(list, ","))
  end
end

---------------------------------------------------------------
-- Testmodus: Proberunde mit erfundenen Spielern (nur lokal)
---------------------------------------------------------------
function StartTest()
  local TEST_PLAYERS = {
    { "Mira Eichenlaub", "DRUID" }, { "Torvak Steinfaust", "WARRIOR" }, { "Lysa Morgentau", "PRIEST" },
    { "Fenja Nachtwind", "ROGUE" }, { "Gorm Eisenhut", "PALADIN" }, { "Selma Funkenflug", "MAGE" },
    { "Ravik Dornwald", "HUNTER" }, { "Nela Sturmglut", "SHAMAN" }, { "Varis Aschenruf", "WARLOCK" },
  }
  local TEST_VOTES = NL.TEST_VOTES
  if session.host and not TEST.on then
    say("Es läuft gerade eine echte Session - erst beenden (/nex clear).")
    return
  end
  session.host, session.items, sel, hostNext = nil, {}, nil, 0
  session.pauseLeft, session.vt = nil, nil
  TEST.on, TEST.run = true, TEST.run + 1
  TEST.players, TEST.coins, TEST.classes = {}, {}, {}
  local run = TEST.run

  -- 6 zufaellige Testspieler
  local pool = {}
  for i, pl in ipairs(TEST_PLAYERS) do pool[i] = pl end
  for i = 1, 6 do
    local pl = table.remove(pool, math.random(#pool))
    TEST.players[i] = { name = pl[1] }
    TEST.classes[pl[1]] = pl[2] -- (0.50: die ersten beiden sind der Test-Council, siehe NL.TestCouncil)
  end

  -- Test-Items: deine ausgeruesteten Gegenstaende (gibt es garantiert im Spiel)
  local ids, seen = {}, {}
  for _, slot in ipairs({ 1, 5, 16, 15, 7, 10, 3, 6 }) do
    local id = GetInventoryItemID and GetInventoryItemID("player", slot)
    if id and not seen[id] then
      seen[id] = true
      ids[#ids + 1] = id
      if #ids == 3 then break end
    end
  end
  if #ids == 0 then ids = { 6948 } end

  local idxs = {}
  for _, id in ipairs(ids) do
    hostNext = hostNext + 1
    idxs[#idxs + 1] = hostNext
    SSend(format("ADD\t%d\t%d", hostNext, id))
  end

  -- Testspieler melden sich und stimmen zeitversetzt ab
  for i, pl in ipairs(TEST.players) do
    NL.TestLater(run, 0.5 + i * 0.2, "ACK\t" .. table.concat(idxs, ",") .. "\t" .. VERSION, pl.name)
    for n, idx in ipairs(idxs) do
      local key = TEST_VOTES[math.random(#TEST_VOTES)]
      if n == 1 and i >= 3 and i <= 4 then key = "BIS" end -- beim ersten Item zwei mit BiS (der Council hat etwas zu tun)
      NL.TestLater(run, 2 + math.random() * 8, "RESP\t" .. idx .. "\t" .. key, pl.name)
    end
  end
  say("|cffff6060Testmodus|r: 6 Testspieler melden in den nächsten Sekunden Bedarf, zwei davon sind der Council. Melde selbst "
    .. "Bedarf - dann öffnet sich die Seite „Loot Council“. Nichts davon wird gespeichert oder an die Gruppe gesendet. Ende: /nex clear")
end

-- Host beendet die Abstimmung vorzeitig (z. B. wenn jemand AFK ist)
function HostEndVoting(sure)
  if session.host ~= ME then return end
  local list = VoteItems()
  if #list == 0 then return end
  if not sure then -- 0.50.1: antwortet noch jemand? Erst nachfragen
    local members, missing, names = Roster(), {}, {}
    for _, idx in ipairs(list) do
      for _, n in ipairs(MissingVoters(session.items[idx], members)) do missing[n] = true end
    end
    for n in pairs(missing) do names[#names + 1] = n end
    if #names > 0 then
      table.sort(names)
      local shown = {}
      for i = 1, math.min(#names, 8) do shown[i] = NL.ColorName(names[i]) end
      if #names > 8 then shown[#shown + 1] = T("+%d weitere", #names - 8) end
      NL.Confirm("endvote", T("Noch nicht alle haben geantwortet (%d): %s\n\nTrotzdem beenden? Wer nicht geantwortet hat, passt.",
        #names, table.concat(shown, ", ")), function() HostEndVoting(true) end, nil, "NexLoot - Antworten beenden",
        { yes = "Trotzdem beenden", no = "Weiter warten", cancel = true })
      return
    end
  end
  for _, idx in ipairs(list) do session.items[idx].rdySent = true end
  SSend("RDY\t" .. table.concat(list, ","))
end

---------------------------------------------------------------
-- 0.56.18: Zeit zum Antworten
--  * einstellbar (Loot-Einstellungen, /nex zeit): gilt fuer Sessions, die man selbst leitet. Der Host schickt sie mit jedem
--    Item mit (ADD, 8. Feld); aeltere Versionen zeigen weiter 90 Sek., entscheidend ist der Host.
--  * anhalten / weiterlaufen lassen: Host und Raidleiter (TP 1|0 <Restzeit>). Angehalten laeuft nichts ab; ein neues Item
--    waehrend der Pause bekommt die volle Zeit und bleibt angehalten.
---------------------------------------------------------------
NL.VOTE_TIMES = { 30, 45, 60, 90, 120, 180, 300, 0 }
function NL.VoteTime()
  local v = NexLootDB and type(NexLootDB.loot) == "table" and tonumber(NexLootDB.loot.vt)
  if v == nil then return VOTE_TIMEOUT end
  return math.max(0, math.min(3600, math.floor(v)))
end
function NL.VoteTimeText(v)
  v = tonumber(v) or 0
  if v <= 0 then return T("ohne Zeitlimit") end
  if v >= 120 and v % 60 == 0 then return T("%d Min.", v / 60) end
  return T("%d Sek.", v)
end
function NL.SetVoteTime(v)
  v = tonumber(v)
  if not v then return false end
  NL.LootCfg().vt = math.max(0, math.min(3600, math.floor(v)))
  if NL.RefreshLootWin then NL.RefreshLootWin() end
  return true
end
-- anhalten darf der Host der Session und der Raidleiter (Krone)
function NL.CanPauseVote(name)
  name = name or ME
  if TEST.on then return name == ME end
  if not session.host then return false end
  if name == session.host then return true end
  local u = UnitOf(name)
  return (u and UnitIsGroupLeader(u)) and true or false
end
-- laeuft gerade eine Zeit, die man anhalten (oder weiterlaufen lassen) kann?
function NL.VoteTimed() return (session.deadline ~= nil or session.pauseLeft ~= nil) and NL.VoteOpen() end
-- on: true = anhalten, false = weiter, nil = umschalten
function NL.VotePause(on)
  if not (session.host and NL.VoteOpen()) then say("Gerade läuft keine Abstimmung.") return false end
  if not NL.CanPauseVote(ME) then say("Die Zeit anhalten können nur der Host der Session und der Raidleiter.") return false end
  if on == nil then on = not session.pauseLeft end
  local left
  if on then
    if session.pauseLeft then return false end
    if not session.deadline then say("Diese Abstimmung hat kein Zeitlimit.") return false end
    left = session.deadline - GetTime()
  else
    if not session.pauseLeft then return false end
    left = session.pauseLeft
  end
  SSend(format("TP\t%d\t%d", on and 1 or 0, math.max(1, math.ceil(left))))
  return true
end
function NL.OnVotePause(who, a, b)
  local left = tonumber(b)
  if not (session.host and left and NL.CanPauseVote(who)) then return end
  left = math.max(1, math.min(3600, math.floor(left)))
  local nm = tostring(who):match("^%S+") or who
  if a == "1" then
    if session.pauseLeft or not NL.VoteOpen() then return end
    session.pauseLeft, session.deadline = left, nil
    say(T("%s hat die Zeit zum Antworten angehalten (noch %d Sek.).", nm, left))
  elseif a == "0" then
    if not session.pauseLeft then return end
    session.pauseLeft, session.deadline = nil, GetTime() + left
    if session.host == ME then C_Timer.After(left + 0.1, HostCheckTimeout) end
    say(T("%s lässt die Zeit zum Antworten weiterlaufen (noch %d Sek.).", nm, left))
  end
  if RefreshVote then RefreshVote() end
end
NL.SLASH = NL.SLASH or {}
NL.SLASH.zeit = function(rest)
  local a = strtrim((rest or ""):lower())
  if a == "" then
    say(T("Zeit zum Antworten: %s (für Sessions, die du leitest). Ändern: /nex zeit 120 - ohne Limit: /nex zeit aus.",
      NL.VoteTimeText(NL.VoteTime())))
    return
  end
  if not NL.LootRights() then return end
  local v = (a == "aus" or a == "off" or a == "0") and 0 or tonumber(a:match("^(%d+)"))
  if v and a:match("min") then v = v * 60 end
  if not v or (v > 0 and v < 10) then say("Beispiel: /nex zeit 120 (Sekunden), /nex zeit 3 min oder /nex zeit aus.") return end
  NL.SetVoteTime(v)
  say(T("Zeit zum Antworten: %s - gilt ab dem nächsten Item.", NL.VoteTimeText(NL.VoteTime())))
end
NL.SLASH.time = NL.SLASH.zeit
NL.SLASH.timer = NL.SLASH.zeit
NL.SLASH.pause = function() NL.VotePause(true) end
NL.SLASH.anhalten = NL.SLASH.pause
NL.SLASH.weiter = function() NL.VotePause(false) end
NL.SLASH.resume = NL.SLASH.weiter

-- Zeitlimit: nach der eingestellten Zeit beendet der Host die Abstimmung automatisch
function HostCheckTimeout()
  if session.host ~= ME or not session.deadline then return end
  local list = {}
  for idx, it in pairs(session.items) do
    if it.state == "vote" and not it.rdySent then list[#list + 1] = idx end
  end
  if #list == 0 then return end
  local left = session.deadline - GetTime()
  if left > 0.05 then
    C_Timer.After(left + 0.1, HostCheckTimeout)
    return
  end
  table.sort(list)
  local members, missing = Roster(), {}
  for _, idx in ipairs(list) do
    session.items[idx].rdySent = true
    for _, n in ipairs(MissingVoters(session.items[idx], members)) do missing[n] = true end
  end
  local names = {}
  for n in pairs(missing) do names[#names + 1] = n end
  table.sort(names)
  SSend("RDY\t" .. table.concat(list, ",") .. "\tT")
  local who = (#names > 0) and T(" Ohne Antwort (passen): %s", table.concat(names, ", ")) or ""
  say(T("Zeit abgelaufen (%d Sek.).%s", session.vt or VOTE_TIMEOUT, who)) -- nur fuer den Host, nicht im Raid-Chat
end

---------------------------------------------------------------
-- Wiederherstellen nach Disconnect / Reload
--  Wer ohne Session einloggt und in einer Gruppe ist, fragt nach (SREQ).
--  Der Host schickt den aktuellen Stand (Items, Stimmen, Wuerfe, Ergebnisse,
--  Restzeit). Hat der Host selbst neu geladen, hilft ein Gruppenmitglied aus.
---------------------------------------------------------------
snap, snapSeen, lastSReq = nil, {}, -1000

-- force: auch nachfragen, wenn schon eine Session da ist (z. B. nach Gruppen-Wiederbeitritt)
function RequestSession(force)
  if TEST.on or not IsInGroup() then return end
  if session.host and not force then return end
  if GetTime() - lastSReq < 30 then return end
  lastSReq = GetTime()
  SSend("SREQ\t" .. (session.host or ""))
end

-- 0.62.11: Der Stand wird erst gebaut, wenn er wirklich rausgeht (vorher beim Anstehen: was bis dahin passierte, fehlte darin), und
-- einer nach dem anderen. Endet die Session zwischendurch, geht der Rest nicht mehr raus.
function SendSnapshot(target)
  if TEST.on or not session.host or not next(session.items) or not GroupChannel() then return end
  snapSeen[target] = GetTime()
  for i = #midQueue, 1, -1 do -- (ein aelterer Stand fuer ihn, der noch wartet, ist ueberholt)
    if midQueue[i].snap == target then table.remove(midQueue, i) end
  end
  local h0, sid0 = session.host, session.sid
  local function Same() return session.host == h0 and session.sid == sid0 and next(session.items) ~= nil end
  local head = { msg = "SS\t" .. target .. "\t?", tries = 0, snap = target, head = true }
  head.build = function()
    if not Same() then return false end
    for i = #midQueue, 1, -1 do
      local m = midQueue[i]
      if m ~= head and m.snap == target then table.remove(midQueue, i) -- (gedrosselt und noch einmal dran: neu bauen)
      elseif m ~= head and m.snap and not m.head then -- gerade geht ein anderer Stand raus: hinten anstellen
        midQueue[#midQueue + 1] = head
        return false
      end
    end
    local first, lines = NL.SnapLines(target)
    for _, t in ipairs(lines) do
      midQueue[#midQueue + 1] = { msg = t, tries = 0, snap = target, build = function() return Same() and t or false end }
    end
    return first
  end
  midQueue[#midQueue + 1] = head
  if not ticker then
    ticker = C_Timer.NewTicker(0.25, Pump)
    Pump()
  end
end
-- -> erste Zeile ("B"), { alle weiteren } - so, wie die Session gerade ist
function NL.SnapLines(target)
  local pre, first, out = "SS\t" .. target .. "\t", nil, {}
  local function S(m) if not first then first = m else out[#out + 1] = m end end
  local names, index, keys = {}, {}, {}
  local function add(n)
    if n and not index[n] then names[#names + 1] = n; index[n] = #names end
  end
  for idx, it in pairs(session.items) do
    keys[#keys + 1] = idx
    for n in pairs(it.acks) do add(n) end
    for n in pairs(it.responses) do add(n) end
    if it.rolls then for n in pairs(it.rolls) do add(n) end end
    for v, c in pairs(type(it.votes) == "table" and it.votes or {}) do add(v); add(c) end -- 0.50: Stimmen des Council
  end
  table.sort(keys)
  local left = session.deadline and math.max(0, math.floor(session.deadline - GetTime())) or -1
  if session.pauseLeft then left = math.floor(session.pauseLeft) end -- (0.56.18: angehalten - "P" dahinter)
  S(pre .. "B\t" .. session.host .. "\t" .. left .. "\t" .. keys[#keys] .. "\t" .. (session.sid or 0)
    .. "\t" .. NL.CleanName(session.name or "") .. "\t" .. (session.shost or "") .. "\t" .. (session.pauseLeft and "P" or "")
    .. "\t" .. (session.vt or ""))
  local start = 1
  for _, ch in ipairs(Chunks(names)) do
    S(pre .. "N\t" .. start .. "\t" .. ch)
    start = start + select(2, ch:gsub(";", ";")) + 1
  end
  for _, idx in ipairs(keys) do
    local it = session.items[idx]
    S(format("%sI\t%d\t%d\t%s\t%s\t%s", pre, idx, it.id, it.state, it.owner or "", it.suggest or ""))
    if it.kt then -- 0.60.0: wer beim Kill nicht dabei war (neu gerechnet: auch wer seitdem dazukam)
      local chs = Chunks(NL.AwayList(NL.KillByT(it.kt), it.away))
      if #chs == 0 then chs[1] = "" end
      for _, ch in ipairs(chs) do S(format("%sA\t%d\t%d\t%s", pre, idx, it.kt, ch)) end
    end
    local list = {}
    for n in pairs(it.acks) do list[#list + 1] = index[n] .. ":" .. (it.responses[n] or "") end
    for n, k in pairs(it.responses) do
      if not it.acks[n] then list[#list + 1] = index[n] .. ":" .. k end
    end
    for _, ch in ipairs(Chunks(list)) do S(format("%sR\t%d\t%s", pre, idx, ch)) end
    list = {} -- 0.23: getragene Items und Notizen
    for n in pairs(it.responses) do
      local eq, nt = it.equip and it.equip[n], it.notes and it.notes[n]
      if (eq or nt) and index[n] then list[#list + 1] = format("%d:%s:%s", index[n], eq or "", nt or "") end
    end
    for _, ch in ipairs(Chunks(list)) do S(format("%sT\t%d\t%s", pre, idx, ch)) end
    if it.rolls then
      list = {}
      for n, r in pairs(it.rolls) do list[#list + 1] = format("%d:%d:%d", index[n], r.roll, r.bonus) end
      for _, ch in ipairs(Chunks(list)) do S(format("%sL\t%d\t%s", pre, idx, ch)) end
    end
    if type(it.votes) == "table" and next(it.votes) then -- 0.50: Stimmen des Council
      list = {}
      for v, c in pairs(it.votes) do if index[v] and index[c] then list[#list + 1] = index[v] .. ":" .. index[c] end end
      for _, ch in ipairs(Chunks(list)) do S(format("%sV\t%d\t%s", pre, idx, ch)) end
    end
    if it.state == "done" then
      S(format("%sW\t%d\t%s\t%s", pre, idx, it.winner or "-", it.result or "?"))
    end
  end
  S(pre .. "E")
  return first, out
end

---------------------------------------------------------------
-- 0.62.11: Der Stand einer Session (SS) braucht bei vielen Items bis zu einer Minute (WoW drosselt Addon-Nachrichten). Was in der
-- Zeit passiert, ist schneller da und wurde am Ende vom aelteren Stand ueberschrieben: ein neues Item verschwand wieder, Antworten
-- und Ergebnisse fehlten, das Abstimmungsfenster blieb offen. Jetzt merkt sich NexLoot diese Nachrichten (SnapNote) und wendet sie
-- danach noch einmal an (SnapEnd). Ein Stand aus einer inzwischen beendeten Session gilt nicht mehr (SnapClosed, sid).
---------------------------------------------------------------
NL.SNAP_LATER = { RESP = true, ACK = true, RDY = true, SET = true, RR = true, ROL = true, RES = true, REO = true, OWN = true, CV = true,
  CVR = true, TP = true }
function NL.SnapNote(cmd, a, msg, channel, sender)
  local l = NL.SNAP_LATER[cmd] and channel ~= "GUILD" and snap and snap.later
  if not l or #l >= 400 or GetTime() - snap.at > 300 then return end
  local i = (cmd ~= "TP") and tonumber(a) or nil
  l[#l + 1] = { msg = msg, ch = channel, from = sender, i = i, known = session.host ~= nil and (i == nil or session.items[i] ~= nil) }
end
-- Beginn der Uebertragung: false = aus einer Session, die seit der Anfrage beendet wurde
function NL.SnapFresh(host, sid)
  local c = NL.snapClosed
  return not (c and sid and c.sid == sid and c.host == host and c.at >= lastSReq)
end
function NL.SnapClosed(who)
  if snap and (snap.host == who or NL.Has(who, "C")) then
    NL.snapClosed = { sid = snap.sid, host = snap.host, at = GetTime() }
    snap = nil
  end
  if session.host and (session.host == who or NL.Has(who, "C")) then
    NL.snapClosed = { sid = session.sid, host = session.host, at = GetTime() }
  end
end
-- bricht die Uebertragung ab (der Absender ist weg): noch einmal fragen, hoechstens dreimal
function NL.SnapWatch(sn)
  C_Timer.After(5, function()
    if snap ~= sn then return end
    if GetTime() - sn.last < ((sn.host == ME) and 10 or 45) then return NL.SnapWatch(sn) end
    snap = nil
    NL.snapTry = (NL.snapTry or 0) + 1
    if NL.snapTry <= 3 then lastSReq = -1000; RequestSession(true) end
  end)
end
function NL.SnapEnd()
  NL.snapTry = 0
  local later = snap and snap.later or {}
  local kept = ApplySnapshot()
  if not kept then return end
  for _, m in ipairs(later) do
    if not (m.i and kept[m.i]) then
      NL.quiet = m.known or nil -- (schon beim Eintreffen verarbeitet: nichts noch einmal sagen oder senden)
      local ok, err = pcall(OnAddonMsg, PREFIX, m.msg, m.ch, m.from)
      NL.quiet = nil
      if not ok and geterrorhandler then geterrorhandler()(err) end
    end
  end
end
-- 0.62.11: Der Host zaehlt die Items durch. Kommt Nr. 5, und Nr. 4 fehlt, haben wir etwas verpasst (Ladebildschirm, gerade
-- eingeloggt): den Stand holen - bis zu 5 Minuten lang (der Host kann gerade selbst weg sein; kommt er zurueck, meldet er sich mit HI)
function NL.HasGap()
  local top = 0
  for i in pairs(session.items) do if i > top then top = i end end
  for i = 1, top - 1 do if not session.items[i] then return true end end
  return false
end
function NL.AddGap(idx)
  if TEST.on or idx <= 1 or session.items[idx - 1] or NL.gapAsk then return end
  NL.gapAsk = true
  local tries = 0
  local function Ask()
    if not NL.HasGap() or not session.host or session.host == ME or tries >= 10 then NL.gapAsk = nil return end
    tries = tries + 1
    if not snap then RequestSession(true) end
    C_Timer.After(31, Ask) -- (nachfragen geht hoechstens alle 30 s)
  end
  C_Timer.After(2, Ask)
end
-- -> nil: nicht uebernommen, sonst { [Nr.] = true } mit den Items, die waehrend der Uebertragung neu dazukamen
function ApplySnapshot()
  local STATE_RANK = { vote = 1, ready = 2, rolled = 3, done = 4 }
  local sn = snap
  snap = nil
  if not sn or not next(sn.items) then return end
  if session.host and session.host ~= sn.host then return end
  local at, kept = sn.at or GetTime(), {}
  if session.host and sn.sid and session.sid and sn.sid ~= session.sid then
    -- 0.62.11: Stand einer anderen Session. Unsere ist neuer als die Anfrage (oder ein Mitglied hilft dem Host aus): weglassen -
    -- sonst haetten wir das Ende der alten verpasst: neu anfangen
    if sn.from ~= sn.host or (session.since or 0) >= lastSReq then return end
    session.host, session.items, session.sid, session.shost, session.prev, session.name = nil, {}, nil, nil, nil, nil
    session.deadline, session.pauseLeft, session.vt = nil, nil, nil
  end
  local had = (session.host ~= nil)
  if not session.host then
    session.host, session.items, session.since, session.snapAt = sn.host, {}, at, at
    session.sid = sn.sid or NL.ResumeSid(sn.host) or NL.NewSid(sn.host)
    session.shost = sn.shost
    session.name = sn.name or NL.SessionName(sn.shost or sn.host, session.sid)
  elseif sn.shost and not session.shost then
    session.shost = sn.shost
  end
  -- Kommt der Stand vom Host selbst, ist er massgeblich (korrigiert Veraltetes, z. B. nach
  -- Gruppen-Wiederbeitritt). Hilft ein Mitglied dem Host aus, wird nur ergaenzt.
  local authoritative = (sn.from == sn.host)
  local changed = 0
  for idx, it in pairs(sn.items) do
    local cur = session.items[idx]
    if not cur then
      session.items[idx] = it
      changed = changed + 1
    elseif authoritative then
      it.requested = cur.requested
      if cur.sending and it.state == "vote" then it.sending = cur.sending; it.responses[ME] = cur.responses[ME] end -- (0.62.11: eigene Antwort noch unterwegs)
      session.items[idx] = it
      changed = changed + 1
    elseif (STATE_RANK[it.state] or 0) > (STATE_RANK[cur.state] or 0) then
      cur.state, cur.winner, cur.result, cur.suggest = it.state, it.winner, it.result, it.suggest
      NL.MergeExtra(cur, it)
      if it.rolls then cur.rolls = it.rolls end
      changed = changed + 1
    elseif sn.host == ME and (cur.state == "vote" or (cur.state == "ready" and NL.restoredAt and GetTime() - NL.restoredAt < 60))
      and (it.state == "vote" or it.state == "ready") then -- (0.62.11: auch, wenn die Zeit eben ablief)
      -- wir sind der Host und waren kurz weg: Stimmen aus der Zwischenzeit uebernehmen
      for n, k in pairs(it.responses) do
        if cur.responses[n] ~= k then cur.responses[n] = k; changed = changed + 1 end
      end
      for n in pairs(it.acks) do
        if not cur.acks[n] then cur.acks[n] = true; changed = changed + 1 end
      end
      NL.MergeExtra(cur, it, true)
    end
    if cur and not authoritative and type(it.away) == "table" and type(cur.away) ~= "table" then cur.kt, cur.away = it.kt, it.away end -- 0.60.0
    if cur and not authoritative and type(it.votes) == "table" then -- 0.50: Stimmen aus der Zwischenzeit ergaenzen
      cur.votes = type(cur.votes) == "table" and cur.votes or {}
      for v, c in pairs(it.votes) do if cur.votes[v] == nil then cur.votes[v] = c; changed = changed + 1 end end
    end
  end
  if authoritative then
    for idx, cur in pairs(session.items) do
      if not sn.items[idx] then -- (0.62.11: ein Item, das waehrend der Uebertragung dazukam, bleibt)
        if (cur.posted or 0) >= at then kept[idx] = true else session.items[idx] = nil; changed = changed + 1 end
      end
    end
    if next(kept) then -- (das neue Item hat die Zeit neu gestartet - die stimmt schon)
    elseif sn.paused and sn.left >= 0 then
      session.pauseLeft, session.deadline = sn.left, nil
    else
      session.pauseLeft = nil
      session.deadline = (sn.left >= 0) and (at + sn.left) or nil -- (0.62.11: ab dem Beginn der Uebertragung)
    end
  elseif not had and not session.deadline and not session.pauseLeft and sn.left >= 0 then -- (0.62.11: nur, wenn wir selbst nichts mehr wussten)
    if sn.paused then session.pauseLeft = sn.left else session.deadline = GetTime() + sn.left end
  end
  if sn.vt then session.vt = sn.vt end
  if NL.takeTrades then -- unsere Session wurde uebernommen: fuer unsere Items die Uebergaben merken
    NL.takeTrades = nil
    for _, it in pairs(session.items) do
      if it.owner == ME and it.state == "done" and it.winner and it.winner ~= "-" and it.winner ~= ME
        and not HasPendingTrade(it.winner, it.id) then
        AddPendingTrade(it.winner, it.id, time())
      end
    end
  end
  if sn.host == ME and not authoritative and changed > 0 and NL.restoredAt then
    -- 0.62.11: wer sich den Stand schon geholt hat, bevor uns jemand ausgeholfen hat, bekommt ihn noch einmal vollstaendig
    local t0 = NL.restoredAt
    NL.restoredAt = nil
    for who, t in pairs(snapSeen) do
      if who ~= ME and t >= t0 and UnitOf(who) then C_Timer.After(1, function() SendSnapshot(who) end) end
    end
  end
  if changed == 0 then return kept end
  sel = nil
  if sn.host == ME then
    hostNext = math.max(hostNext, sn.maxIdx)
    if session.deadline then C_Timer.After(math.max(0, sn.left) + 0.1, HostCheckTimeout) end
    C_Timer.After(1, HostCheckReady)
  end
  local voting = VoteItems()
  if #voting > 0 then
    for _, idx in ipairs(voting) do QueueAck(idx) end
    NL.VoteAutoShow() -- 0.56.18
  else
    NexLootVoteFrame:Hide()
    NexLootFrame:Show()
  end
  NL.LogSync()
  NL.SaveSession()
  Refresh()
  RefreshVote()
  if not had then say("Loot-Session wiederhergestellt.") end
  return kept
end

---------------------------------------------------------------
-- Session-Datenbank (nur lokal): jede Loot-Session mit Host, Items, Gewinnern und Status
--   NexLootDB.sessions = { {sid=, host=, start=, stop=, items = {[idx] = {id=, w=, r=}}}, ... }
---------------------------------------------------------------
NL.SESSIONS_MAX = 40
function NL.Sessions()
  NexLootDB.sessions = NexLootDB.sessions or {}
  return NexLootDB.sessions
end
-- Eintrag der laufenden Session (create = anlegen, falls es ihn noch nicht gibt)
function NL.LogSession(create)
  if TEST.on or not NexLootDB or not session.host then return nil end
  session.sid = session.sid or NL.NewSid(session.host)
  local rh = session.shost or session.host -- fortgesetzte/uebernommene Session: Eintrag des ersten Hosts
  local list = NL.Sessions()
  for i = #list, 1, -1 do
    local e = list[i]
    if e.host == rh and e.sid == session.sid then return e end
  end
  if not create then return nil end
  local e = { sid = session.sid, host = rh, start = time(), at = time(), items = {}, name = session.name }
  list[#list + 1] = e
  while #list > NL.SESSIONS_MAX do table.remove(list, 1) end
  return e
end
function NL.LogItem(idx, id)
  local e = NL.LogSession(true)
  if not e then return end
  if e.stop then e.stop, e.at = nil, time() end -- alte Session wird fortgesetzt
  if session.name and session.name ~= "" then e.name = session.name end
  if idx and id then e.items[idx] = { id = id } end
  NL.LogMembers(e)
end
-- 0.21: wer war dabei? (alle in der Gruppe, solange die Session laeuft - nur lokal)
function NL.LogMembers(e)
  e = e or NL.LogSession(false)
  if not e then return end
  if type(e.members) ~= "table" then e.members = {} end
  for n in pairs(Roster()) do e.members[n] = true end
end
function NL.LogResult(idx, winner, result)
  local e = idx and NL.LogSession(false)
  if not e then return end
  local x = e.items[idx]
  if not x and session.items[idx] then
    x = { id = session.items[idx].id }
    e.items[idx] = x
  end
  if x then
    x.w, x.r = winner, result
    local it = session.items[idx]
    if it and winner then NL.SaveDetail(x, it) elseif not winner then x.a, x.ro, x.nt = nil, nil, nil end
  end
end
-- 0.25.1: Antworten, Wuerfe und Notizen eines Items in den Session-Eintrag (fuer "nachtraeglich oeffnen")
function NL.SaveDetail(x, it)
  local a, ro, nt = {}, {}, {}
  for n, k in pairs(it.responses or {}) do if RESP_BY_KEY[k] then a[n] = k end end
  for n, v in pairs(it.rolls or {}) do if type(v) == "table" and v.roll then ro[n] = { v.roll, v.bonus or 0 } end end
  for n, v in pairs(it.notes or {}) do if type(v) == "string" and v ~= "" then nt[n] = v end end
  x.a, x.ro, x.nt = next(a) and a or nil, next(ro) and ro or nil, next(nt) and nt or nil
  local v = {} -- 0.50: Stimmen des Council (Webapp: Verlauf mit Stimmen, nur fuer Offiziere)
  for n, c in pairs(type(it.votes) == "table" and it.votes or {}) do if type(c) == "string" then v[n] = c end end
  x.v = next(v) and v or nil
  x.sg = (it.state == "rolled") and it.suggest or nil -- nachtraeglich korrigiert, noch nicht zugeteilt
end
-- ... und zurueck ins Item (Ansicht)
function NL.LoadDetail(it, x)
  it.responses, it.rolls, it.notes = {}, {}, {}
  if type(x) ~= "table" then return it end
  for n, k in pairs(type(x.a) == "table" and x.a or {}) do k = NormKey(k); if RESP_BY_KEY[k] then it.responses[n] = k end end
  if type(x.v) == "table" then it.votes = {}; for n, c in pairs(x.v) do it.votes[n] = c end end
  for n, v in pairs(type(x.ro) == "table" and x.ro or {}) do
    if type(v) == "table" and tonumber(v[1]) then it.rolls[n] = { roll = tonumber(v[1]), bonus = tonumber(v[2]) or 0 } end
  end
  for n, v in pairs(type(x.nt) == "table" and x.nt or {}) do if type(v) == "string" then it.notes[n] = v end end
  if x.sg and not x.w then it.state, it.suggest = "rolled", x.sg end
  return it
end
function NL.LogClose()
  local e = NL.LogSession(false)
  if e then e.stop, e.at = time(), time() end
end
-- nach dem Wiederherstellen: Eintrag anlegen/ergaenzen
function NL.LogSync()
  local e = NL.LogSession(true)
  if not e then return end
  for idx, it in pairs(session.items) do
    local x = e.items[idx]
    if not x then x = { id = it.id }; e.items[idx] = x end
    if it.state == "done" then x.w, x.r = it.winner, it.result else x.w, x.r = nil, nil end
  end
end
-- Session-ID einer noch nicht beendeten Session dieses Hosts (fuer Hosts ohne Session-ID, < 0.12)
function NL.ResumeSid(host)
  if not NexLootDB then return nil end
  local list = NL.Sessions()
  for i = #list, 1, -1 do
    local e = list[i]
    if e.host == host and not e.stop and time() - (e.start or 0) < 12 * 3600 then return e.sid end
  end
end
function NL.NewSid(host)
  local sid = time()
  if NexLootDB then
    for _, e in ipairs(NL.Sessions()) do
      if e.host == host and (e.sid or 0) >= sid then sid = e.sid + 1 end
    end
  end
  return sid
end
function NL.SessionStatus(e)
  if e.stop then return "geschlossen" end
  if (session.shost or session.host) == e.host and session.sid == e.sid and next(session.items) then return "aktiv" end
  return "offen" -- vom Host (noch) nicht beendet
end

---------------------------------------------------------------
-- Sessions fuer alle: Name, Start und Ende werden wie Coins/Historie abgeglichen
--   Operation "S,<sid>,<host>,<start>,<ende oder 0>,<name>,<geaendert>"
---------------------------------------------------------------
function NL.CleanName(str)
  str = tostring(str or ""):gsub("[,;|\t\n\r]", " "):gsub("%s+", " ")
  str = strtrim(str)
  if #str > 40 then str = str:sub(1, 40):gsub("[\192-\255][\128-\191]*$", "") end
  return str
end
function NL.FindSession(host, sid)
  local list = NL.Sessions()
  for i = #list, 1, -1 do
    if list[i].sid == sid and list[i].host == host then return list[i] end
  end
end
function NL.SessionName(host, sid)
  local e = host and sid and NL.FindSession(host, sid)
  return e and e.name or nil
end
function NL.SessLabel(e)
  return format("%s (%s)", (e.name and e.name ~= "") and e.name or T("ohne Namen"), date("%d.%m.%y", e.start or e.sid or 0))
end
function NL.SessionOp(sid, host, start, stop, name, at)
  return format("S,%d,%s,%d,%d,%s,%d", sid, host, start or 0, stop or 0, NL.CleanName(name or ""), at or time())
end
function NL.SessionOps()
  local ops = {}
  for _, e in ipairs(NL.Sessions()) do
    if e.sid and e.host then ops[#ops + 1] = NL.SessionOp(e.sid, e.host, e.start, e.stop, e.name, e.at or e.start) end
  end
  return ops
end
function NL.ApplySessionOp(t)
  local sid, host = tonumber(t[2]), t[3]
  if not sid or not host or host == "" or not NexLootDB then return end
  if NL.SessWiped(tonumber(t[4]), sid, tonumber(t[7]) or 0, host) then return end -- 0.20: geloescht (Wipe)
  local e = NL.FindSession(host, sid)
  if not e then
    e = { sid = sid, host = host, items = {} }
    local list = NL.Sessions()
    list[#list + 1] = e
    table.sort(list, function(x, y) return (x.start or x.sid or 0) < (y.start or y.sid or 0) end)
    while #list > NL.SESSIONS_MAX do table.remove(list, 1) end
  end
  local start, stop, name, at = tonumber(t[4]), tonumber(t[5]), t[6], tonumber(t[7]) or 0
  if start and start > 0 then e.start = e.start and math.min(e.start, start) or start end
  if name and name ~= "" and (not e.name or (e.at or 0) <= at) then e.name = name end
  if (e.at or 0) > at then return end -- wir haben schon einen neueren Stand
  e.at = at
  if stop and stop > 0 then
    e.stop = stop
  elseif not ((session.shost or session.host) == host and session.sid == sid) then
    e.stop = nil
  end
end
-- Gehoert ein Historie-Eintrag zu dieser Session?
function NL.InSession(h, e)
  if h.s then return h.s == e.sid end
  if h.t < (e.start or 0) - 60 or h.t > (e.stop or time()) + 60 then return false end
  for _, x in pairs(e.items) do
    if x.id == h.id and x.w == h.name then return true end
  end
  return false
end
-- Items + Gewinner einer Session (eigene Aufzeichnung, ergaenzt um die abgeglichene Historie)
function NL.SessionRows(e)
  local rows, seen = {}, {}
  local idxs = {}
  for idx in pairs(e.items) do idxs[#idxs + 1] = idx end
  table.sort(idxs, function(x, y) return (tonumber(x) or 0) < (tonumber(y) or 0) end)
  for _, idx in ipairs(idxs) do
    local x = e.items[idx]
    rows[#rows + 1] = { id = x.id, w = x.w, r = x.r, x = x, idx = idx }
    if x.w then seen[x.id .. ":" .. x.w] = true end
  end
  if NexLootDB then
    for _, h in ipairs(NexLootDB.history) do
      if h.s == e.sid and not NL.IsCoinKey(h.key) and not seen[h.id .. ":" .. h.name] then
        rows[#rows + 1] = { id = h.id, w = h.name,
          r = format("%s (%s%s)", h.name, KeyLabel(h.key), h.why and (", " .. h.why) or "") } -- (0.61.2: ohne Coins)
      end
    end
  end
  return rows
end
