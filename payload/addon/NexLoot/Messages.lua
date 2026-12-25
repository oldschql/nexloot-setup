-- NexLoot: Nachrichten empfangen
-- (Teil der NexLoot-Dateien, Reihenfolge in NexLoot.toc. Gemeinsame Umgebung: siehe NexLoot.lua)
local _, ns = ...
setfenv(1, ns.E)
local ipairs, next, tonumber, select, math, string, strsplit, wipe = ipairs, next, tonumber, select, math, string, strsplit, wipe

---------------------------------------------------------------
-- Nachrichten empfangen
---------------------------------------------------------------
-- Nachrichten, die nur ueber die Gilde kommen (ohne Neuaufbau der Fenster danach): cmd -> Funktion(who, mine, msg, a, b, c)
-- (eigene Tabelle: OnAddonMsg ist sonst zu gross - Lua 5.1 mag nicht mehr als 256 Konstanten in einer Funktion)
NL.GUILD_MSG = {
  PI = function(who, _, msg, a, b, c) local f = { strsplit("\t", msg) }; NL.ReceiveInfo(who, a, b, c, f[5], f[6], f[7]) end, -- 0.29: Infos (0.31: + Rezept-Pruefsummen, 0.35: + Ausruestung)
  PIQ = function(_, mine) if not mine then NL.AnswerInfo() end end,
  WQ = function(who, _, _, a) NL.OnWelcomeClaim(who, a) end, -- 0.29: Willkommensnachricht
  SUQ = function(who, mine, _, a, b, c) if not mine then NL.OnSetupQuery(who, a, b, c) end end, -- 0.30: Raid-Setups (0.39: c = "L")
  SUD = function(who, mine, _, a, b, c) if not mine then NL.OnSetupData(who, a, b, c) end end,
  RC = function(who, mine, msg) if not mine then NL.OnRecipes(who, select(2, strsplit("\t", msg))) end end, -- 0.31: Rezepte
  RCQ = function(_, _, _, a, b) if a == ME then NL.SendRecipes(b, false, true) end end,
  RS = function(who, mine, _, a, b) if not mine then NL.OnRecipeSearch(who, a, b) end end,
  RSA = function(who, _, msg) NL.OnRecipeAnswer(who, select(2, strsplit("\t", msg))) end,
  RCP = function(who, mine, _, a, b) if not mine then NL.OnRecipePull(who, a, b) end end, -- 0.32: Beruf abrufen
  RCR = function(who, mine, msg) if not mine then NL.OnRecipeRelay(who, select(2, strsplit("\t", msg))) end end,
  RSO = function(who, mine, msg) if not mine then NL.OnRecipeOffline(who, select(2, strsplit("\t", msg))) end end,
  TW = function(who, mine, msg) if not mine then NL.OnTwins(who, select(2, strsplit("\t", msg))) end end, -- 0.34: Twinks
  TWQ = function(_, mine) if not mine then NL.AnswerTwins() end end,
  GR = function(who, mine, msg) if not mine then NL.OnGear(who, select(2, strsplit("\t", msg))) end end, -- 0.35: Ausruestung
  GRQ = function(_, mine, msg) if not mine then NL.OnGearAsk(msg) end end,
  GIQ = function(who, mine, msg) if not mine then NL.OnInfoQuery(who, select(2, strsplit("\t", msg))) end end, -- 0.37: Seite "Mitglieder"
  GIR = function(who, mine, msg) if not mine then NL.OnInfoRelay(who, msg) end end,
  GRR = function(who, mine, msg) if not mine then NL.OnGearRelay(who, select(2, strsplit("\t", msg))) end end,
}
function OnAddonMsg(prefix, msg, channel, sender)
  if prefix ~= PREFIX or not sender or not NexLootDB then return end
  local cmd, a, b, c = strsplit("\t", msg)
  if cmd == "ID" then -- unser eigenes Echo? Dann ist der Absender unser voller Name
    if idToken and a == idToken then
      idConfirmed = true
      local k = Canon(sender)
      if k and k ~= ME then ME = k; Refresh(); RefreshVote() end
    end
    return
  end
  local who = Canon(sender)
  if not who then return end
  local mine = (who == ME)
  if not mine and not NL.seen[who] then NL.seen[who] = GetTime() end
  if snap then NL.SnapNote(cmd, a, msg, channel, sender) end -- 0.62.11: kam, waehrend der Stand der Session uebertragen wird
  local am = NL.ANY_MSG and NL.ANY_MSG[cmd] -- 0.56.9: aus der Gruppe und der Gilde (Pflichtliste, Consumables.lua)
  if am then
    local ok, err = pcall(am, who, mine, msg, channel)
    if not ok and geterrorhandler then geterrorhandler()(err) end
    return
  end
  local gm = NL.GUILD_MSG[cmd] -- 0.29: Infos, Willkommen; 0.30: Raid-Setups (siehe oben)
  if gm then
    if channel == "GUILD" then gm(who, mine, msg, a, b, c) end
    return
  end
  local xm = NL.X_MSG and NL.X_MSG[cmd] -- 0.56: Einteilungen (Notes.lua) und Consumables (Consumables.lua), nur aus der Gruppe
  -- 0.56.18: "CV" war doppelt vergeben - Stimme des Council (seit 0.50: CV <Item> <Spieler|->) und Vorrat der Consumables
  -- (0.56.2 bis 0.56.17: CV 1 <Nr> <i/n> <Daten>, ab 0.56.18 heisst er CB). Bis 0.56.17 landeten deshalb alle Stimmen beim
  -- Vorrat und kamen nie an. Jetzt nach dem Aufbau trennen: nur der Vorrat hat an vierter Stelle "i/n".
  if cmd == "CV" and not (c and c:match("^%d+/%d+$")) then xm = nil end
  if xm then
    if channel ~= "GUILD" then
      local ok, err = pcall(xm, who, mine, msg, a, b, c)
      if not ok and geterrorhandler then geterrorhandler()(err) end -- (ein Fehler dort stoert den Loot nicht)
    end
    return
  end
  local lc = NL.LC_MSG and NL.LC_MSG[cmd] -- 0.50: Stimmen des Loot Council (Council.lua)
  if lc then
    if channel ~= "GUILD" then lc(who, mine, msg, a, b, c) end
    NL.SaveSession()
    Refresh()
    return
  end

  if cmd == "ADD" then
    if session.host and session.host ~= who then return end
    -- der Host einer laufenden Session darf weitermachen, auch wenn er nicht mehr Leiter/Assistent ist
    if not (TEST.on and mine) and not CanHost(sender) and session.host ~= who then return end
    local idx, id = tonumber(a), tonumber(b)
    if not idx or not id then return end
    local fresh = not session.host
    if session.items[idx] then
      -- Host hat neu geladen (/reload) und zaehlt wieder ab 1: alte Session verwerfen
      session.items = {}
      sel = nil
      NexLootFrame:Hide()
      fresh = true
    end
    if fresh then
      session.since, session.snapAt = GetTime(), nil -- 0.62.11
      session.sid = tonumber(c) or NL.NewSid(who)
      local nm, _, sh = select(5, strsplit("\t", msg))
      session.shost = (sh and sh ~= "" and Canon(sh) ~= who) and Canon(sh) or nil
      session.name = (nm and nm ~= "") and nm or NL.SessionName(session.shost or who, session.sid)
      NL.newSid, NL.newName, NL.newShost = nil, nil, nil
      if NL.ended then -- Ansicht der letzten (beendeten) Session schliessen
        NL.ended = nil
        NexLootFrame:Hide()
      end
    end
    session.host = who
    if not mine then NL.AddGap(idx) end -- 0.62.11: fehlt ein Item davor (Ladebildschirm, gerade eingeloggt)?
    local own = select(6, strsplit("\t", msg))
    own = (own and own ~= "") and Canon(own) or nil
    session.items[idx] = { id = id, responses = {}, acks = {}, state = "vote", posted = GetTime(), owner = own }
    NL.TakeAway(idx, session.items[idx], who) -- 0.60.0: wer beim Kill nicht dabei war (AX kam vorher)
    NL.LogItem(idx, id)
    if own == ME and not mine and NL.addReq and NL.addReq[id] then
      NL.addReq[id] = nil
      say("Dein Item ist jetzt in der Session - der Gewinner holt es bei dir ab.")
    end
    if fresh and mine and not TEST.on then
      NL.QueryVersions(true)
      C_Timer.After(15, function() NL.WarnOldVersions(false) end) -- Spieler mit alter Version anfluestern
    end
    RememberItem(id)
    -- 0.56.18: die Zeit kommt vom Host (8. Feld; aeltere Hosts: VOTE_TIMEOUT). Jedes neue Item startet sie neu; laeuft
    -- gerade noch eine angehaltene Abstimmung, bleibt sie angehalten (mit der vollen Zeit).
    local vt = tonumber((select(8, strsplit("\t", msg))))
    vt = vt and math.max(0, math.min(3600, math.floor(vt))) or VOTE_TIMEOUT
    session.vt = vt
    local otherOpen = false
    for i, x in pairs(session.items) do if i ~= idx and x.state == "vote" then otherOpen = true end end
    if not otherOpen then session.pauseLeft = nil end
    if vt > 0 and session.pauseLeft then
      session.pauseLeft, session.deadline = vt, nil
    elseif vt > 0 then
      session.deadline = GetTime() + vt
      if mine then C_Timer.After(vt + 0.1, HostCheckTimeout) end
    else
      session.deadline, session.pauseLeft = nil, nil
    end
    local away = NL.IsAway(session.items[idx], ME) -- 0.60.0: nicht beim Kill - kein Fenster, keine Meldung
    if not away then QueueAck(idx) end
    if SOUNDKIT and SOUNDKIT.READY_CHECK and not away then PlaySound(SOUNDKIT.READY_CHECK) end
    if fresh then NL.wearCache = {} end -- 0.56.18: neue Session - neu pruefen (z. B. neu gelernte Waffenart)
    NL.VoteAutoShow() -- 0.56.18: nur, wenn ein Item dabei ist, das ich tragen oder benutzen kann

  elseif cmd == "ACK" then -- Spieler hat das Addon und die Items bekommen
    if b and b ~= "" then NL.SetVersion(who, b) end
    for idx in string.gmatch(a or "", "%d+") do
      local it = session.items[tonumber(idx)]
      if it and not NL.IsAway(it, who) then it.acks[who] = true end
    end
    HostCheckReady()

  elseif cmd == "RESP" then -- Antwort (nur waehrend der Abstimmung); 0.23: + getragene Items und Notiz
    local it = session.items[tonumber(a) or 0]
    b = NormKey(b) -- 0.50: Antworten aelterer Versionen ("Nex-Coins", "Raid OS")
    if it and it.state == "vote" and RESP_BY_KEY[b] and not NL.IsAway(it, who) then -- (0.60.0: nicht beim Kill: zaehlt nicht)
      if who == ME and it.sending then -- 0.54.2: eigene Antwort zurueck (angezeigt war sie schon)
        if it.sending ~= b then return end -- (eine aeltere - die neuere ist noch unterwegs und bleibt stehen)
        it.sending = nil
      end
      it.responses[who] = b
      it.acks[who] = true
      NL.SetExtra(it, who, c, select(5, strsplit("\t", msg)))
      HostCheckReady()
    end

  elseif cmd == "RDY" then -- Host: Abstimmung fuer diese Items beendet
    if who ~= session.host then return end
    local changed, ready = false, {}
    for idx in string.gmatch(a or "", "%d+") do
      local it = session.items[tonumber(idx)]
      if it and it.state == "vote" then it.state = "ready"; changed = true; ready[#ready + 1] = tonumber(idx) end
    end
    if mine then -- 0.50: wollte niemand das Item, ist es gleich erledigt; im Testmodus stimmt der Test-Council ab
      for _, i in ipairs(ready) do HostResolve(i) end
      NL.TestCouncil(ready)
    end
    if changed and #VoteItems() == 0 then
      NexLootVoteFrame:Hide()
      sel = nil
      if not NL.AllAway(ready) then NexLootFrame:Show() end -- (0.60.0: nur Items, bei deren Kill ich nicht dabei war: zu lassen)
    end

  elseif cmd == "SET" then -- Host aendert Antwort eines Spielers
    if who ~= session.host then return end
    local it = session.items[tonumber(a) or 0]
    if it and it.state ~= "done" and b then
      if c == "NONE" then it.responses[b] = nil
      elseif RESP_BY_KEY[NormKey(c)] then it.responses[b] = NormKey(c) end
    end

  elseif cmd == "RR" then -- Wuerfe
    if who ~= session.host then return end
    local it = session.items[tonumber(a) or 0]
    if it then
      it.rolls = it.rolls or {}
      for name, roll, bonus in string.gmatch(b or "", "([^:,]+):(%d+):(%-?%d+)") do -- Bonus kann negativ sein (Minus-Coins)
        it.rolls[name] = { roll = tonumber(roll), bonus = tonumber(bonus) }
      end
    end

  elseif cmd == "ROL" then -- Host hat ausgewuerfelt: a = Item, b = Vorschlag, c = Gesamt, 5. Feld = Anzahl Gleichstand
    if who ~= session.host then return end
    local it = session.items[tonumber(a) or 0]
    if it and it.state ~= "done" then
      it.state = "rolled"
      it.suggest = (b and b ~= "" and b ~= "-") and b or nil
      it.tie = (tonumber((select(5, strsplit("\t", msg)))) or 1) > 1
      it.resolving = nil
      it.winner, it.result = nil, nil
    end

  elseif cmd == "RES" then
    if who ~= session.host then return end
    local it = session.items[tonumber(a) or 0]
    if it then
      it.unsent = nil -- (0.62.11: angekommen)
      it.winner = b
      it.result = c or "?"
      it.state = "done"
      it.resolving = nil
      it.suggest, it.tie = nil, nil
      NL.LogResult(tonumber(a), b, c or "?")
      local holder = it.owner or who
      if not TEST.on and it.owner == ME and not mine and b and b ~= "-" and b ~= ME and not NL.quiet then
        AddPendingTrade(b, it.id, time()) -- wir haben das Item eingestellt: Uebergabe liegt bei uns
      end
      -- 0.50.1: "?" = der Host hat das Item nicht in der Tasche. Habe ich es frisch gelootet, melde ich mich (HAVE) und
      -- handle es selbst; wer es hat, steht gleich fest (OWN) - erst dann bekommt der Gewinner die Nachricht.
      local seek = select(5, strsplit("\t", msg)) == "?"
      local lvl = (seek and not mine and not TEST.on and not it.owner and b and b ~= "-" and not NL.quiet) and NL.HoldLevel(it.id) or 0
      if lvl > 0 then
        it.claim = true
        if b ~= ME then AddPendingTrade(b, it.id, time()) end
        Send(format("HAVE\t%d\t%d\t%d", tonumber(a), it.id, lvl))
      end
      if seek then holder = ME end -- (keine Nachricht an den Gewinner, bis OWN kommt)
      if b == ME and holder ~= ME and not TEST.on and c and c:find("(zum Entzaubern)", 1, true) then
        local _, wlink = GetInfo(it.id)
        say(T("|cffa335ee%s ist zum Entzaubern für dich.|r Zum Abholen %s anhandeln - das Item liegt dann automatisch im Handelsfenster.",
          wlink or ("Item " .. it.id), holder))
      elseif b == ME and holder ~= ME and not TEST.on then
        local _, wlink = GetInfo(it.id)
        say(T("|cff55ff55Du hast %s gewonnen!|r Zum Abholen %s anhandeln - das Item liegt dann automatisch im Handelsfenster.",
          wlink or ("Item " .. it.id), holder))
      end
    end

  elseif cmd == "HAVE" then -- 0.50.1: "das Item liegt bei mir" (Antwort auf RES ... ?) - nur der Host
    if session.host ~= ME or mine then return end
    local idx = tonumber(a)
    local it = idx and session.items[idx]
    if not (it and it.seek and tonumber(b) == it.id) then return end
    -- 0.51.1: melden sich mehrere, gewinnt, wer es am sichersten hat (kurz auf weitere Meldungen warten)
    local lvl = tonumber(c) or 2 -- (0.50.1/0.51.0 melden sich nur mit Handelszeit oder frischem Loot)
    local s = it.seek
    if not s.best or lvl > s.best.lvl then s.best = { who = who, lvl = lvl } end
    if not s.picking then
      s.picking = true
      C_Timer.After(1.5, function() NL.SeekPick(idx, it) end)
    end

  elseif cmd == "OWN" then -- 0.50.1: bei wem das Item liegt (nach RES ... ?)
    if who ~= session.host then return end
    local it = session.items[tonumber(a) or 0]
    local own = b and b ~= "" and Canon(b) or nil
    if not (it and own) then return end
    it.owner = own
    if it.claim and own ~= ME and it.winner and it.winner ~= ME then RemovePendingTrade(it.winner, it.id) end
    it.claim = nil
    if TEST.on or not it.winner or it.winner == "-" then return end
    local _, wlink = GetInfo(it.id)
    wlink = wlink or ("Item " .. it.id)
    if it.winner == ME and own == ME then
      if not mine then say(T("|cff55ff55Du hast %s gewonnen!|r Es liegt schon in deiner Tasche.", wlink)) end
    elseif it.winner == ME then
      if it.result and it.result:find("(zum Entzaubern)", 1, true) then
        say(T("|cffa335ee%s ist zum Entzaubern für dich.|r Zum Abholen %s anhandeln - das Item liegt dann automatisch im Handelsfenster.", wlink, own))
      else
        say(T("|cff55ff55Du hast %s gewonnen!|r Zum Abholen %s anhandeln - das Item liegt dann automatisch im Handelsfenster.", wlink, own))
      end
    elseif own == ME and not mine then
      say(T("%s liegt bei dir: %s holt es ab - beim Handeln liegt es automatisch im Handelsfenster.", wlink, NL.ColorName(it.winner)))
    end

  elseif cmd == "REO" then
    if who ~= session.host then return end
    local it = session.items[tonumber(a) or 0]
    if it then
      it.seek, it.unsent = nil, nil -- 0.50.1: (Suche nach dem, der das Item hat, abbrechen; eigene Meldung zuruecknehmen)
      if it.claim and it.winner and it.winner ~= "-" then RemovePendingTrade(it.winner, it.id) end
      it.claim = nil
      if it.owner == ME and not mine and it.winner and it.winner ~= "-" then RemovePendingTrade(it.winner, it.id) end
      it.result, it.winner, it.rolls, it.suggest, it.tie = nil, nil, nil, nil, nil
      it.votes = nil -- 0.50: der Council stimmt neu ab
      it.state = "ready"
      NL.LogResult(tonumber(a), nil, nil)
    end

  elseif cmd == "CLR" then
    NL.SnapClosed(who) -- 0.62.11
    if who ~= session.host and (TEST.on or not NL.Has(who, "C")) then return end
    if session.host == ME and not mine then say(T("%s hat die Session beendet.", NL.ColorName(who))) end
    NL.LogClose()
    if mine or session.host == ME then NL.ForgetSession() end
    if mine and not TEST.on and NL.CanWrite(ME) then -- Ende der Session fuer alle in der Datenbank
      local e = NL.LogSession(false)
      if e then
        NL.LogMembers(e)
        NL.LogBench(e) -- 0.50: Ersatzbank aus dem Raid-Setup des Abends zaehlt als dabei
        local ops = { NL.SessionOp(e.sid, e.host, e.start, e.stop or time(), e.name, time()) }
        for _, op in ipairs(NL.MemberOps(e)) do ops[#ops + 1] = op end -- 0.50: wer dabei war (Anwesenheit im Council)
        Commit(ops)
      end
    end
    -- 0.31: danach gleich hochladen (Offiziere mit Companion-App) - wenn in der Session etwas passiert ist
    local upload = not TEST.on and next(session.items) ~= nil
    -- bei den anderen bleibt das Fenster offen und zeigt die beendete Session
    local keepOpen = not mine and not TEST.on and next(session.items) ~= nil
      and (NL.main:IsShown() or NexLootVoteFrame:IsShown())
    if keepOpen then NL.ended = { items = session.items, host = session.host, name = session.name, sid = session.sid } end
    session.host = nil
    session.items = {}
    session.deadline = nil
    session.pauseLeft, session.vt = nil, nil -- 0.56.18
    session.sid, session.name, NL.newSid, NL.newName = nil, nil, nil, nil
    session.shost, session.prev, NL.newShost, NL.takeHint = nil, nil, nil, nil
    sel = nil
    hostNext = 0
    if TEST.on then
      TEST.on = false
      TEST.players, TEST.coins, TEST.classes = {}, {}, {}
      say("Testmodus beendet.")
    end
    NexLootVoteFrame:Hide()
    if upload then NL.OfferUpload() end
    if keepOpen then -- (Hauptfenster auf einer anderen Seite: dort bleiben, die Vergabe zeigt dann die beendete Session)
      if NL.main:IsShown() and NL.curPage ~= NexLootFrame then Refresh() else NexLootFrame:Show() end
    elseif NL.main:IsShown() then
      Refresh() -- 0.50.1: das Fenster bleibt offen, nur die Session ist zu (bis 0.50.0 ging es beim Host zu)
    end

  elseif cmd == "SREQ" then -- jemand braucht den Stand (Disconnect/Reload/Wiederbeitritt)
    if mine or TEST.on then return end
    NL.TellTaken(who)
    if session.host == ME and next(session.items) then
      C_Timer.After(0.3, function() SendSnapshot(who) end)
    elseif a == ME and session.host ~= ME then
      Send("SS\t" .. who .. "\tX", "mid") -- "ich habe diese Session nicht mehr"
    elseif session.host and session.host == who and next(session.items) then
      -- der Host selbst hat neu geladen: ein Gruppenmitglied hilft aus (nur eins)
      -- 0.62.11: wer den Stand eben erst selbst geholt hat, wartet laenger - er weiss nicht mehr als der Host
      local asked, late = GetTime(), session.snapAt and GetTime() - session.snapAt < 600
      C_Timer.After((late and 4 or 0.5) + math.random() * 2, function()
        if (snapSeen[who] or 0) < asked then SendSnapshot(who) end
      end)
    end

  elseif cmd == "SS" then -- Stand der Session (Antwort auf SREQ)
    local p = { strsplit("\t", msg) }
    local target, kind = p[2], p[3]
    if kind == "B" and target then snapSeen[target] = GetTime() end
    if target ~= ME then return end
    if snap then snap.last = GetTime() end
    if kind == "X" then
      if session.host == who and not TEST.on then
        session.host, session.items, session.deadline, sel = nil, {}, nil, nil
        session.pauseLeft, session.vt = nil, nil
        NexLootFrame:Hide()
        NexLootVoteFrame:Hide()
      end
      return
    end
    if kind == "B" then
      local host = p[4]
      if not ((who == host and CanHost(sender)) or host == ME) then return end
      if session.host and session.host ~= host then return end
      local sid = tonumber(p[7])
      if not NL.SnapFresh(host, sid) then snap = nil return end -- 0.62.11: diese Session ist inzwischen zu Ende
      snap = { at = GetTime(), last = GetTime(), later = {}, from = who, host = host, left = tonumber(p[5]) or -1, maxIdx = tonumber(p[6]) or 0, names = {}, items = {},
        sid = (sid and sid > 0) and sid or nil, name = (p[8] and p[8] ~= "") and p[8] or nil,
        shost = (p[9] and p[9] ~= "") and p[9] or nil, paused = p[10] == "P", vt = tonumber(p[11]) } -- (0.56.18: Pause, Zeit)
      NL.SnapWatch(snap) -- 0.62.11: bricht die Uebertragung ab, noch einmal fragen
    elseif snap and snap.from == who then
      if kind == "N" then
        local i = tonumber(p[4]) or 1
        for n in string.gmatch(p[5] or "", "[^;]+") do snap.names[i] = n; i = i + 1 end
      elseif kind == "I" then
        local idx = tonumber(p[4])
        if idx then
          snap.items[idx] = { id = tonumber(p[5]), state = p[6], responses = {}, acks = {},
            posted = GetTime() - ACK_GRACE, owner = (p[7] and p[7] ~= "") and p[7] or nil,
            suggest = (p[8] and p[8] ~= "") and p[8] or nil }
        end
      elseif kind == "X" then
        snap = nil
      elseif kind == "E" then
        NL.SnapEnd()
      else
        local it = snap.items[tonumber(p[4]) or 0]
        if it and kind == "R" then
          for i, k in string.gmatch(p[5] or "", "(%d+):(%u*)") do
            local n = snap.names[tonumber(i)]
            if n then
              it.acks[n] = true
              k = NormKey(k)
              if RESP_BY_KEY[k] then it.responses[n] = k end
            end
          end
        elseif it and kind == "L" then
          it.rolls = it.rolls or {}
          for i, r, bo in string.gmatch(p[5] or "", "(%d+):(%d+):(%-?%d+)") do
            local n = snap.names[tonumber(i)]
            if n then it.rolls[n] = { roll = tonumber(r), bonus = tonumber(bo) } end
          end
        elseif it and kind == "W" then
          it.winner, it.result = p[5], p[6]
        elseif it and kind == "T" then
          for i, eq, nt in string.gmatch(p[5] or "", "(%d+):([%d/]*):([^;]*)") do
            local n = snap.names[tonumber(i)]
            if n then NL.SetExtra(it, n, eq, nt) end
          end
        elseif it and kind == "A" then -- 0.60.0: wer beim Kill nicht dabei war
          it.kt, it.away = tonumber(p[5]), type(it.away) == "table" and it.away or {}
          for n in string.gmatch(p[6] or "", "[^;]+") do it.away[n] = true end
        elseif it and kind == "V" then -- 0.50: Stimmen des Council
          it.votes = it.votes or {}
          for i, j in string.gmatch(p[5] or "", "(%d+):(%d+)") do
            local v, cn = snap.names[tonumber(i)], snap.names[tonumber(j)]
            if v and cn then it.votes[v] = cn end
          end
        end
      end
    end
    return

  elseif cmd == "HI" then -- ein Host ist nach Disconnect/Reload zurueck
    if not mine then NL.TellTaken(who) end
    if not mine and (not session.host or (session.host == who and NL.HasGap())) and not TEST.on and GetTime() - (NL.lastHi or -1000) > 10 then -- (0.62.11: auch, wenn Items fehlen)
      NL.lastHi = GetTime()
      lastSReq = -1000
      C_Timer.After(0.5 + math.random() * 2, function() RequestSession(true) end)
    end

  elseif cmd == "D" then
    if mine or not NL.CanWrite(sender) then return end -- 0.26: auch Raidleitung (Zuteilen, Raid-Punkte)
    local rev = tonumber(a)
    if not rev then return end
    if rev == NexLootDB.rev + 1 then
      for op in string.gmatch(b or "", "[^;]+") do ApplyOp(op) end
      NexLootDB.rev = rev
      NL.LogD(rev, b) -- 0.62.11
      DrainBuffer()
    elseif rev > NexLootDB.rev + 1 then
      -- Luecke: aufheben und nach dem Abgleich in der richtigen Reihenfolge anwenden
      if not dBuffer[rev] then
        if dBufferCount >= 500 then wipe(dBuffer); dBufferCount = 0 end
        dBuffer[rev] = b or ""
        dBufferCount = dBufferCount + 1
      elseif dBuffer[rev] ~= (b or "") then -- 0.62.11: zwei Aenderungen mit derselben Nummer
        NL.dAlt[rev] = NL.dAlt[rev] or {}
        if #NL.dAlt[rev] < 10 then table.insert(NL.dAlt[rev], b or "") end
      end
      if not pending then RequestSync() end
    else
      NL.MergeD(rev, b) -- 0.62.11: gleichzeitig eingetragen? Was fehlt, ergaenzen
    end
    seenRev = math.max(seenRev, rev)

  elseif cmd == "REQ" then
    if mine then return end
    local theirRev = tonumber(a) or 0
    local viaGuild = (channel == "GUILD") -- Anfrage ohne Gruppe: gezielt ueber die Gilde antworten
    local wait = (NL.BaseTrusted(ME) and 1 or 4.5) + math.random() * 3
    if CanEditDB(ME) and NexLootDB.rev > theirRev then
      local asked = GetTime()
      C_Timer.After(wait, function()
        -- nur antworten, wenn seit der Anfrage kein anderer Offizier (oder wir selbst) schon gesendet hat
        if lastFullSync < asked and (not viaGuild or (NL.syncSentTo[who] or 0) < asked) then
          FullSync(false, viaGuild and "GUILD" or nil, viaGuild and who or nil)
        end
      end)
    elseif CanEditDB(ME) and NL.PermRev() > (tonumber(b) or 0) then
      C_Timer.After(wait, function() NL.SendPerm(viaGuild and "GUILD" or nil) end)
    end

  elseif cmd == "TAKE" then -- a = bisheriger Host, b = Session-Kennung
    local old, sid = a and Canon(a), tonumber(b)
    if TEST.on or not old or not sid or session.sid ~= sid then return end
    if not NL.Has(who, "T") then return end -- 0.25: nur mit dem Recht "Session uebernehmen"
    if session.host == old then
      NL.ApplyTake(old, who)
    elseif session.prev == old and session.host and session.host ~= who and who < session.host then
      NL.ApplyTake(old, who) -- zwei haben gleichzeitig uebernommen: der alphabetisch erste leitet
    end

  elseif cmd == "VER" then -- Versionsabfrage (b = "1") bzw. Antwort
    NL.SetVersion(who, a)
    if not mine and NL.VerNum(a) > NL.VerNum(VERSION) then NL.VerHintSoon() end -- 0.63.0: Hinweis auf die neue Version
    if b == "1" and not mine then NL.AnswerVersion(channel) end

  elseif cmd == "ADDREQ" then -- jemand mit Recht "Session leiten" stellt ein Item in unsere Session
    local id = tonumber(a)
    if mine or session.host ~= ME or TEST.on or not id then return end
    if NL.Has(who, "H") or CanHost(sender) then
      local _, l = GetInfo(id)
      HostAddItem(id, who)
      say(T("%s hat %s in die Session gestellt (liegt bei %s).", NL.ColorName(who), l or ("Item " .. id), who))
    else -- 0.51.1: ohne das Recht "Session leiten" stimmt der Host zu
      NL.AskAddReq(who, id)
    end

  elseif cmd == "PERM" then -- Rechte pro Gildenrang
    if mine then return end
    NL.ReceivePerm(sender, tonumber(a), b, c, select(5, strsplit("\t", msg)))

  elseif cmd == "PERMU" then -- 0.26: einzelne Spieler (Teil b von c)
    if mine then return end
    NL.ReceivePermU(sender, tonumber(a), tonumber(b), tonumber(c), select(5, strsplit("\t", msg)))

  elseif cmd == "SB" or cmd == "FSB" then -- Voll-Sync Beginn (SB = neues Format mit Teil-Zaehler)
    if not mine and not CanEditDB(sender) and NL.PermRev() == 0 and not NL.syncRetry then
      NL.syncRetry = true
      C_Timer.After(8, function() lastReq = 0; RequestSync() end)
    end
    if mine or not CanEditDB(sender) then return end
    local target = select(5, strsplit("\t", msg))
    if (tonumber(a) or 0) >= NexLootDB.rev and NL.BaseTrusted(who) then
      -- (0.22) ein gezielter Abgleich fuer jemand anderen zaehlt nur fuer den - sonst bekaeme der Naechste keinen
      if target and target ~= "" then NL.syncSentTo[Canon(target)] = GetTime() else lastFullSync = GetTime() end
    end
    if target and target ~= "" and Canon(target) ~= ME then return end -- gezielter Abgleich fuer jemand anderen
    pending = { at = time(), newer = (tonumber(a) or 0) > NexLootDB.rev, from = who, rev = tonumber(a) or 0, force = (b == "1"), coins = {}, hist = {}, sess = {}, wipes = {},
      expect = (cmd == "SB") and tonumber(c) or nil, got = {}, count = 0 }
    seenRev = math.max(seenRev, pending.rev)

  elseif cmd == "SD" or cmd == "FSD" then
    if mine or not pending or pending.from ~= who then return end
    if cmd == "SD" then
      local n = tonumber(a)
      if not n or pending.got[n] then return end
      pending.got[n] = true
      pending.count = pending.count + 1
    end
    for op in string.gmatch(b or "", "[^;]+") do
      local t = { strsplit(",", op) }
      if t[1] == "B" and tonumber(t[3]) then
        pending.coins[t[2]] = tonumber(t[3])
      elseif t[1] == "H" and tonumber(t[2]) and tonumber(t[4]) and tonumber(t[5]) and t[6] then
        pending.hist[#pending.hist + 1] = {
          t = tonumber(t[2]), name = t[3], id = tonumber(t[4]), cost = tonumber(t[5]), key = t[6], s = tonumber(t[7]),
          why = (t[8] and t[8] ~= "") and t[8] or nil, -- Grund auch beim Voll-Abgleich behalten
        }
      elseif t[1] == "W" and tonumber(t[2]) then
        pending.decay = tonumber(t[2])
      elseif t[1] == "S" and pending.sess then
        pending.sess[#pending.sess + 1] = t
      elseif t[1] == "X" and pending.wipes then
        local m = NL.ParseWipe(t)
        if m then pending.wipes[#pending.wipes + 1] = m end
      elseif t[1] == "P" then
        pending.pl = pending.pl or {}
        pending.pl[#pending.pl + 1] = t
      elseif t[1] == "Q" then
        pending.q = t
      elseif t[1] == "K" then -- 0.25: Namen/Farben der Auswahl
        pending.k = t
      else
        NL.PendingOp(pending, t) -- 0.50: SM (wer bei einer Session dabei war)
      end
    end

  elseif cmd == "SE" or cmd == "FSE" then
    if mine or not pending or pending.from ~= who then return end
    local complete = (pending.expect == nil) or (pending.count == pending.expect)
    if not complete then
      -- Teile fehlen: nichts ueberschreiben, spaeter neu anfragen
      lastReq = 0
      C_Timer.After(5, RequestSync)
    else
      NL.TakeSync(pending) -- (0.62.11: NexLoot.lua)
      for _, t in ipairs(pending.pl or {}) do NL.AttachPlayers(NexLootDB.history, t) end -- Spielerlisten ergaenzen
      if pending.q then NL.ApplyWipePw(pending.q) end -- Wipe-Passwort (neuer Stand gewinnt)
      if pending.k then NL.ApplyChoicesOp(pending.k) end -- 0.25: Namen/Farben der Auswahl (neuer Stand gewinnt)
      for _, m in ipairs(pending.wipes or {}) do -- Wipe-Marker immer zusammenfuehren (neu: Hinweis im Chat)
        if NL.AddWipe(m) and m.by and m.by ~= ME and time() - m.at < 3 * 86400 then
          say(T("%s hat Daten gelöscht: %s.", NL.ColorName(m.by), NL.WipeDesc(m)))
        end
      end
      NL.PruneWipedSessions()
      for _, t in ipairs(pending.sess or {}) do NL.ApplySessionOp(t) end -- Sessions immer zusammenfuehren
      NL.FinishPending(pending) -- 0.50: Teilnehmer der Sessions
    end
    pending = nil
    DrainBuffer()
  end

  NL.SaveSession()
  Refresh()
  RefreshVote()
  RefreshDB()
end
