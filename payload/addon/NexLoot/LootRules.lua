-- NexLoot: Loot-Einstellungen (Pluendermeister), Host-Session sichern, Coin-Verfall
-- (Teil der NexLoot-Dateien, Reihenfolge in NexLoot.toc. Gemeinsame Umgebung: siehe NexLoot.lua)
local _, ns = ...
setfenv(1, ns.E)
local pairs, ipairs, next, type, tostring, tonumber, select, pcall, math, table, format, strtrim, wipe, strlower, strsub = pairs, ipairs, next, type, tostring, tonumber, select, pcall, math, table, format, strtrim, wipe, strlower, strsub

---------------------------------------------------------------
-- 0.17: Loot-Einstellungen (nur lokal, NexLootDB.loot) fuer den Pluendermeister
--   on = Auto-Loot an, q[2|3|4] = "none" | "me" | "de" | "player" (qto[q] = Spieler; altes "session" = "me"),
--   de = Entzauberer, deAuto / deEnd, rules = { { item = Name, id = Item-ID, to = Spieler oder "DE" }, ... }
---------------------------------------------------------------
NL.LOOT_DEFAULT = { [2] = "none", [3] = "me", [4] = "me" }
NL.LOOT_ACTIONS = { { "none", "nichts (selbst verteilen)" }, { "me", "an den Lootmaster (mich)" },
  { "de", "an den Entzauberer" }, { "player", "an Spieler ..." } }
NL.QNAMES = { [0] = "Grau", [1] = "Weiß", [2] = "Grün", [3] = "Blau", [4] = "Episch", [5] = "Legendär" }
NL.QHEX = { [0] = "9d9d9d", [1] = "ffffff", [2] = "1eff00", [3] = "0070dd", [4] = "a335ee", [5] = "ff8000" }
function NL.LootCfg()
  local L = NexLootDB and NexLootDB.loot
  if type(L) ~= "table" then
    L = {}
    if NexLootDB then NexLootDB.loot = L end
  end
  if type(L.q) ~= "table" then L.q = {} end
  if type(L.qto) ~= "table" then L.qto = {} end
  if type(L.rules) ~= "table" then L.rules = {} end
  if L.deEnd == nil then L.deEnd = true end
  return L
end
function NL.QAction(q)
  local a = NL.LootCfg().q[q] or NL.LOOT_DEFAULT[q] or "none"
  return (a == "session") and "me" or a -- 0.22: "an mich + Session" gibt es nicht mehr
end
function NL.QLabel(q) return format("|cff%s%s|r", NL.QHEX[q] or "ffffff", T(NL.QNAMES[q] or "?")) end
-- 0.20: Loot-Einstellungen gelten und aendern nur Gildenmeister und Offiziere
function NL.LootRights(quiet)
  if CanEditDB(ME) then return true end
  if quiet then return false end
  if IsInGuild and IsInGuild() and not next(NL.rankOf) then -- direkt nach dem Einloggen: Gildenliste fehlt noch
    RequestGuildRoster()
    say("Gildenliste wird noch geladen - bitte gleich noch einmal.")
  else
    say("Nur Gildenmeister und Offiziere können die Loot-Einstellungen ändern.")
  end
  return false
end
-- 0.61.0: Entzauberer aus dem Raid-Setup (Webapp: im Setup festgelegt, er muss im Raid sein) - ausser du hast ihn waehrend dieses
-- Raids selbst eingestellt oder ausgeschaltet (/nex entzauberer, Loot-Einstellungen; deAt = wann). -> Name, aus dem Setup?, Setup
function NL.DEInfo()
  if not CanEditDB(ME) then return nil end
  local L = NL.LootCfg()
  local de = (type(L.de) == "string" and L.de ~= "") and L.de or nil
  local su, e = nil, nil
  if NL.SetupDE then su, e = NL.SetupDE() end
  if su and not ((tonumber(L.deAt) or 0) >= (NL.RotWindow(e))) then return su, true, e end
  return de, false, nil
end
function NL.DEName() return (NL.DEInfo()) end
-- Ziel einer Regel: Spielername oder "DE" (der eingestellte Entzauberer)
function NL.LootTarget(to)
  if to == "DE" then return NL.DEName() end
  return (type(to) == "string" and to ~= "") and to or nil
end
-- Was passiert mit diesem Item? -> Art ("me" oder "to"), Ziel, per Item-Regel?
function NL.LootDecision(id, name, quality)
  local L = NL.LootCfg()
  local lname = name and strlower(name)
  for _, r in ipairs(L.rules) do -- Item-Regeln haben Vorrang (auch fuer graue/weisse Items)
    if (r.id and r.id == id) or (not r.id and lname and r.item and strlower(r.item) == lname) then
      local to = NL.LootTarget(r.to)
      if to then return (to == ME) and "me" or "to", to, true end
    end
  end
  quality = tonumber(quality)
  if not quality or quality < 2 then return nil end
  local q = math.min(quality, 4)
  local a = NL.QAction(q)
  if a == "me" then return "me", ME end
  local to = (a == "de" and NL.DEName()) or (a == "player" and NL.LootTarget(L.qto[q])) or nil
  if to then return (to == ME) and "me" or "to", to end
  return nil
end
-- Bin ich Pluendermeister? (Classic: GetLootMethod, neuere Clients: C_PartyInfo.GetLootMethod)
function NL.IsML()
  local m, pid, rid
  if C_PartyInfo and C_PartyInfo.GetLootMethod then m, pid, rid = C_PartyInfo.GetLootMethod()
  elseif GetLootMethod then m, pid, rid = GetLootMethod() end
  local master = (Enum and Enum.LootMethod and Enum.LootMethod.Masterlooter) or 2
  if m ~= "master" and m ~= master then return false end
  if pid == 0 then return true end
  if rid and UnitIsUnit then return UnitIsUnit("raid" .. rid, "player") and true or false end
  if pid and UnitIsUnit then return UnitIsUnit("party" .. pid, "player") and true or false end
  return false
end
function NL.LootThreshold()
  local t = (C_PartyInfo and C_PartyInfo.GetLootThreshold and C_PartyInfo.GetLootThreshold())
    or (GetLootThreshold and GetLootThreshold())
  return tonumber(t) or 2
end
-- Name aus der Pluendermeister-Liste -> "Vorname Nachname" (manche Clients liefern nur den Vornamen)
function NL.CandKey(cname)
  local k = Canon(cname)
  if not k or k == "" then return nil end
  if k:find(" ", 1, true) then return k end
  local hit
  for _, u in ipairs(GroupUnits()) do
    local key = IsMe(u) and ME or UnitKey(u)
    if key and (key == k or key:match("^(%S+)") == k) then
      if hit and hit ~= key then return nil end -- Vorname nicht eindeutig
      hit = key
    end
  end
  return hit or k
end
function NL.LootCandidate(slot, name)
  if not GetMasterLootCandidate or not name then return nil end
  for i = 1, 40 do
    local c = GetMasterLootCandidate(slot, i)
    if c and NL.CandKey(c) == name then return i end
  end
end
function NL.LootStatus()
  local who
  if not IsInGroup() then
    who = T("Allein: NexLoot plündert für dich (zum Ausprobieren).")
  elseif NL.IsML() then
    who = T("|cff55ff55Du bist Plündermeister.|r Plündermeister-Schwelle: %s", NL.QLabel(NL.LootThreshold()))
  else
    who = T("|cffff6060Du bist nicht Plündermeister|r - NexLoot verteilt nur als Plündermeister.")
  end
  return NL.LootCfg().on and who or T("|cff888888Aus - gilt erst nach „Ja“ bei der Raid-Frage.|r") -- 0.55
end

-- Beute-Fenster geht auf: alles mit einer Regel nacheinander verteilen (Pluendermeister oder allein)
NL.lootPending = {}
function NL.OnLootOpened()
  wipe(NL.lootPending)
  NL.lootGen = (NL.lootGen or 0) + 1 -- alte, noch geplante Vergaben (Fenster zu und wieder auf) zaehlen nicht
  local L = NL.LootCfg()
  if not L.on or TEST.on or not GetNumLootItems or not CanEditDB(ME) then return end
  local ml = NL.IsML()
  if IsInGroup() and not ml then
    if not NL.lootHint then
      NL.lootHint = true
      say("Auto-Loot ist an, aber du bist nicht Plündermeister - NexLoot verteilt nichts. (/nex loot)")
    end
    return
  end
  local thr, list = NL.LootThreshold(), {}
  for slot = 1, GetNumLootItems() do
    local link = GetLootSlotLink and GetLootSlotLink(slot)
    local id = link and tonumber(link:match("item:(%d+)"))
    if id then
      local _, name, _, _, quality, locked, quest = GetLootSlotInfo(slot)
      if type(quality) ~= "number" then quality = select(3, GetInfo(id)) end
      quality = tonumber(quality) or 0
      if locked ~= true and quest ~= true then
        local kind, to, rule = NL.LootDecision(id, name or (GetInfo(id)), quality)
        if kind then
          list[#list + 1] = { slot = slot, id = id, link = link, q = quality, kind = kind, to = to, rule = rule,
            ml = ml and quality >= thr, gen = NL.lootGen }
        end
      end
    end
  end
  for i, e in ipairs(list) do -- eins nach dem anderen (der Server mag keine Vergabe-Salven)
    if not e.ml then -- landet ohnehin bei mir - auch wenn WoW (automatisches Pluendern) schneller ist
      e.fallback = (e.kind == "to") or nil
      NL.lootPending[e.slot] = e
    end
    C_Timer.After(0.1 + (i - 1) * 0.3, function() NL.LootOne(e) end)
  end
end
function NL.LootOne(e)
  if not NL.lootOpen or e.gen ~= NL.lootGen then return end
  local link = GetLootSlotLink(e.slot)
  if not link or tonumber(link:match("item:(%d+)")) ~= e.id then return end -- schon weg
  local target = (e.kind == "to") and e.to or ME
  if e.ml then
    local i = NL.LootCandidate(e.slot, target)
    if not i and target ~= ME then
      e.fallback = true -- geht nicht direkt (nicht berechtigt / nicht da): zu mir, Uebergabe vormerken
      i = NL.LootCandidate(e.slot, ME)
    end
    if not i then
      say(T("%s: Plündermeister-Vergabe nicht möglich - bitte von Hand.", e.link))
      return
    end
    NL.lootPending[e.slot] = e
    GiveMasterLoot(e.slot, i)
  else -- unter der Schwelle / allein: selbst pluendern (fuer andere: Uebergabe vormerken)
    NL.lootPending[e.slot] = e
    LootSlot(e.slot)
  end
end
function NL.OnLootSlotCleared(slot)
  local e = slot and NL.lootPending[slot]
  if not e then return end
  NL.lootPending[slot] = nil
  local big = e.rule or e.q >= 3 -- Gruene ohne Regel: nur kurz im eigenen Chat
  if e.kind == "to" then
    local de = (e.to == NL.DEName())
    if e.fallback then
      AddPendingTrade(e.to, e.id, time())
      say(T("%s liegt bei dir (für %s, ging nicht direkt) - handelt er dich an, liegt es im Handelsfenster.", e.link, NL.ColorName(e.to)))
      if UnitOf(e.to) then NL.Whisper(e.to, T("[NexLoot] %s ist für dich - bitte %s anhandeln.", e.link, ME)) end
    elseif not big then
      say(format("%s -> %s%s", e.link, NL.ColorName(e.to), de and T(" (zum Entzaubern)") or ""))
    end
    if big then
      Announce(strsub(format("[NexLoot] %s -> %s (%s)", e.link, e.to, de and T("zum Entzaubern") or T("automatisch")), 1, 250))
      if CanEditDB(ME) then Commit({ NL.HistOp(time(), e.to, e.id, 0, de and "DE" or "AUTO", session.sid) }) end
    end
  end
  Refresh()
end
function NL.OnLootClosed()
  NL.lootOpen = false
  local n = 0
  for _ in pairs(NL.lootPending) do n = n + 1 end
  wipe(NL.lootPending)
  if n > 0 then say(T("%d Item(s) wurden nicht automatisch verteilt (Tasche voll?) - bitte prüfen.", n)) end
end
-- 0.18: Schwelle passend zu den Einstellungen: die niedrigste Qualitaet, mit der NexLoot etwas tut
function NL.WantThreshold()
  for q = 2, 4 do if NL.QAction(q) ~= "none" then return q end end
end
-- Als Gruppenleiter mit Auto-Loot: mich zum Pluendermeister machen und die Schwelle setzen (nur wenn noetig).
-- Wird nur beim Einschalten, beim Aendern der Einstellungen und beim Gruppenstart/Leiterwechsel aufgerufen -
-- stellt man danach selbst etwas um, bleibt das so.
function NL.ApplyLootSettings()
  local L = NL.LootCfg()
  if not L.on or L.setML == false or TEST.on or not IsInGroup() or not CanEditDB(ME) then return false end
  if not (UnitIsGroupLeader and UnitIsGroupLeader("player")) then return false end
  local want = NL.WantThreshold()
  if not want then return false end
  local ml = NL.IsML()
  if not ml then NL.SetMasterLooter(1) end
  local thr = NL.LootThreshold() ~= want
  if thr then -- (pcall: falls eine Client-Version die Funktion anders erwartet, kein Lua-Fehler)
    local ok = C_PartyInfo and C_PartyInfo.SetLootThreshold and pcall(C_PartyInfo.SetLootThreshold, want)
    if not ok and SetLootThreshold then pcall(SetLootThreshold, want) end
  end
  if thr or not ml then
    say(T("Plündern für Auto-Loot: Plündermeister du, Schwelle %s%s.", NL.QLabel(want),
      (want > 2) and T(" (Grüne plündert jeder selbst)") or ""))
  end
  return true
end
-- Pluendermeister setzen: welche Namensform der Server will, ist nicht sicher -> nacheinander probieren
function NL.SetMasterLooter(try)
  local hyphen, first = (ME:gsub(" ", "-", 1)), ME:match("^(%S+)")
  local forms = (NL.whisperForm == "space") and { ME, hyphen, first } or { hyphen, ME, first }
  local list, seen = {}, {}
  for _, n in ipairs(forms) do if n and not seen[n] then seen[n] = true; list[#list + 1] = n end end
  local name = list[try]
  if not name then
    say("|cffff6060Plündermeister konnte nicht gesetzt werden|r - bitte im Gruppenmenü selbst einstellen.")
    return
  end
  local method = (Enum and Enum.LootMethod and Enum.LootMethod.Masterlooter) or 2
  local ok = C_PartyInfo and C_PartyInfo.SetLootMethod and pcall(C_PartyInfo.SetLootMethod, method, name)
  if not ok and SetLootMethod then ok = pcall(SetLootMethod, "master", name) end
  if not ok then return end
  C_Timer.After(1.5, function()
    if IsInGroup() and UnitIsGroupLeader("player") and not NL.IsML() then NL.SetMasterLooter(try + 1) end
  end)
end

-- 0.55: Einschalten nur ueber die Raid-Frage - jetzt zeigen (Knopf "NexLoot: aus", /nex loot fragen)
function NL.RaidAskNow()
  if not NL.LootRights() then return end
  local key, iname = NL.RaidInstance()
  local mode, leader = NL.RaidAskMode()
  NL.RaidAskShow(key or "test", iname or T("Raid (Test)"), mode or "lead", leader)
end
-- 0.55: Auto-Loot gilt nur, wenn es bei der Raid-Frage mit "Ja" eingeschaltet wurde (L.asked: ja, oder "an" = war beim
-- Betreten des naechsten Raids derselben Gruppe noch an). Sonst (z. B. von Hand in einer alten Version) beim Laden aus.
function NL.LootOnValid()
  local L = NL.LootCfg()
  if not L.on then return end
  local a = L.asked
  if type(a) == "table" and (a.a == "ja" or a.a == "an") then return end
  L.on = false
end
-- 0.54.2: Auto-Loot aus -> als Gruppenleiter wieder Gruppenpluendern, Schwelle Gruen (Standard von WoW). Nur, wenn du selbst
-- Pluendermeister bist - hat der Gruppenleiter jemand anderen eingestellt, bleibt das.
function NL.LootOffRestore()
  if TEST.on or not IsInGroup() or not NL.IsML() then return false end
  if not (UnitIsGroupLeader and UnitIsGroupLeader("player")) then
    say("Auto-Loot aus. Gruppenplündern einstellen kann nur der Gruppenleiter.")
    return false
  end
  local method = (Enum and Enum.LootMethod and (Enum.LootMethod.Group or Enum.LootMethod.Grouploot)) or 3
  local ok = C_PartyInfo and C_PartyInfo.SetLootMethod and pcall(C_PartyInfo.SetLootMethod, method)
  if not ok and SetLootMethod then ok = pcall(SetLootMethod, "group") end
  if not ok then return false end
  C_Timer.After(1, function() -- (die Schwelle erst, wenn der Wechsel durch ist)
    if not (IsInGroup() and UnitIsGroupLeader("player")) or NL.IsML() then return end
    local done = C_PartyInfo and C_PartyInfo.SetLootThreshold and pcall(C_PartyInfo.SetLootThreshold, 2)
    if not done and SetLootThreshold then pcall(SetLootThreshold, 2) end
  end)
  say("Auto-Loot aus: wieder Gruppenplündern (Schwelle Grün).")
  return true
end

---------------------------------------------------------------
-- 0.53: Raid-Frage. Betritt ein Gildenmeister oder Offizier mit seinem Schlachtzug eine Raid-Instanz (oder einen
-- Dungeon, in den ein Schlachtzug darf, z. B. UBRS - das Spiel fuehrt ihn als Dungeon), fragt NexLoot einmal: "NexLoot fuer diesen Raid verwenden?" Gefragt wird, wer die Loot-Einstellungen auch anwenden kann:
--   lead: du bist Raidleiter - Ja: Auto-Loot an, du wirst Pluendermeister, Schwelle wie eingestellt (ApplyLootSettings)
--   ml:   der Raidleiter hat dich zum Pluendermeister gemacht - Ja: Auto-Loot an
--   help: Gildenraid, der Raidleiter hat keine Loot-Rechte - Ja: Auto-Loot an, den Pluendermeister stellt er ein
-- Ist der Raidleiter selbst Offizier, fragt NexLoot nur ihn (und wen er zum Pluendermeister macht).
-- Nein (auch das X): es bleibt alles, wie es ist - in dieser Instanz meldet sich auch der Loot-Tracker nicht.
-- Die Antwort gilt fuer die Instanz bis zum Ende der Gruppe (hoechstens 12 Stunden): L.asked = { map, at, a }.
-- Mit der Frage (L.ask, Standard: an) gilt Auto-Loot nur fuer die Gruppe - wer sie verlaesst, hat es wieder aus.
---------------------------------------------------------------
function NL.AskOn() return true end -- 0.55: immer (der Schalter "Beim Betreten eines Raids fragen" ist weg)
-- in einer Raid-Instanz (oder mit dem Schlachtzug in einem Dungeon wie UBRS)? -> Schluessel (Instanz-ID) und Name
function NL.RaidInstance()
  if not IsInInstance then return nil end
  local inst, typ = IsInInstance()
  if not inst or (typ ~= "raid" and typ ~= "party") then return nil end -- (nicht: Schlachtfeld, Arena)
  if typ == "party" and not (IsInRaid and IsInRaid()) then return nil end
  local name, id
  if GetInstanceInfo then
    local n, _, _, _, _, _, _, i = GetInstanceInfo()
    name, id = n, i
  end
  return tostring(id or name or "raid"), name
end
function NL.GroupLeader()
  for _, u in ipairs(GroupUnits()) do
    if UnitIsGroupLeader(u) then return IsMe(u) and ME or UnitKey(u) end
  end
end
-- wer ist Pluendermeister? (voller Name, nil: keiner)
function NL.MLName()
  local m, pid, rid
  if C_PartyInfo and C_PartyInfo.GetLootMethod then m, pid, rid = C_PartyInfo.GetLootMethod()
  elseif GetLootMethod then m, pid, rid = GetLootMethod() end
  local master = (Enum and Enum.LootMethod and Enum.LootMethod.Masterlooter) or 2
  if m ~= "master" and m ~= master then return nil end
  local u = (pid == 0 and "player") or (rid and ("raid" .. rid)) or (pid and ("party" .. pid)) or nil
  if not u then return nil end
  if IsMe(u) then return ME end
  return UnitKey(u)
end
function NL.RaidAsked()
  local L = NL.LootCfg()
  local a = L.asked
  if type(a) ~= "table" then return nil end
  if math.abs(time() - (tonumber(a.at) or 0)) > 12 * 3600 then L.asked = nil return nil end
  return a
end
-- in dieser Raid-Instanz mit Nein geantwortet? (dann auch kein Loot-Tracker)
function NL.RaidSaidNo()
  local a = NL.RaidAsked()
  if not a or a.a ~= "nein" then return false end
  local key = NL.RaidInstance()
  return key ~= nil and key == a.map
end
-- Wen fragen? -> "lead" / "ml" / "help" (nil: mich nicht), Name des Raidleiters
function NL.RaidAskMode()
  if not CanEditDB(ME) then return nil end
  if UnitIsGroupLeader("player") then return "lead", ME end
  local leader = NL.GroupLeader()
  if NL.IsML() then return "ml", leader end
  if leader and NL.rankOf[leader] ~= nil and not CanEditDB(leader) then return "help", leader end
  return nil, leader
end
function NL.RaidAskSoon(sec)
  if NL.raidAskT then return end
  NL.raidAskT = true
  C_Timer.After(sec or 2, function() NL.raidAskT = nil; NL.RaidAskCheck() end)
end
function NL.RaidAskCheck()
  NL.raidAskWait = nil
  if not NexLootDB or TEST.on or not NL.AskOn() then return end
  local key, iname = NL.RaidInstance()
  if not key or not (IsInRaid and IsInRaid()) then
    if NL.RaidAskHide then NL.RaidAskHide() end
    return
  end
  local a = NL.RaidAsked()
  if a and a.map == key then return end
  if IsInGuild and IsInGuild() and not next(NL.rankOf) then -- direkt nach dem Einloggen: Gildenliste fehlt noch
    NL.raidAskWait = "roster"
    RequestGuildRoster()
    return
  end
  local mode, leader = NL.RaidAskMode()
  if not mode then
    if NL.RaidAskHide then NL.RaidAskHide() end
    return
  end
  local L = NL.LootCfg()
  if L.on then -- Auto-Loot ist schon an: nichts zu fragen
    L.asked = { map = key, at = time(), a = "an" }
    say("Auto-Loot ist an: NexLoot verteilt in diesem Raid nach deinen Loot-Einstellungen. Aus: /nex loot aus")
    return
  end
  if InCombatLockdown and InCombatLockdown() then NL.raidAskWait = "combat" return end -- danach: PLAYER_REGEN_ENABLED
  if NL.RaidAskShow then NL.RaidAskShow(key, iname, mode, leader) end
end
-- 0.54: /nex loot warum - warum NexLoot hier (nicht) fragt (Zeilen fuer den Chat)
function NL.RaidAskWhy()
  local L, lines = NL.LootCfg(), {}
  local inst, typ = false, "none"
  if IsInInstance then inst, typ = IsInInstance() end
  local iname = GetInstanceInfo and (GetInstanceInfo()) or nil
  local raid = (IsInRaid and IsInRaid()) and true or false
  local key = NL.RaidInstance()
  local a = NL.RaidAsked()
  local mode, leader = NL.RaidAskMode()
  local lead = UnitIsGroupLeader("player") and true or false
  lines[#lines + 1] = T("Frage beim Betreten eines Raids: %s", T(NL.AskOn() and "an" or "aus"))
  lines[#lines + 1] = T("Ort: %s", inst and ((iname or "?") .. " (" .. tostring(typ) .. ")") or T("keine Instanz"))
  lines[#lines + 1] = T("Gruppe: %s", raid and T("Schlachtzug") or (IsInGroup() and T("5er-Gruppe") or T("keine")))
  lines[#lines + 1] = T("Offizier oder Gildenmeister: %s", T(CanEditDB(ME) and "ja" or "nein"))
  lines[#lines + 1] = T("Raidleiter: %s", lead and T("du") or (leader or "?"))
  lines[#lines + 1] = T("Auto-Loot: %s", T(L.on and "an" or "aus"))
  if NL.ConsTrackOn then lines[#lines + 1] = T("Bosskämpfe (Consumables) aufzeichnen: %s", T(NL.ConsTrackOn() and "an" or "aus")) end -- 0.58.0
  local why
  if TEST.on then why = "der Test-Modus ist an."
  elseif not NL.AskOn() then why = "die Frage ist ausgeschaltet (/nex loot)."
  elseif not inst or (typ ~= "raid" and typ ~= "party") then why = "du bist in keiner Raid-Instanz."
  elseif not raid then why = "ihr seid kein Schlachtzug - Gruppe in Schlachtzug umwandeln."
  elseif a and a.map == key then
    why = (a.a == "ja" and "für diesen Raid schon mit Ja beantwortet.") or (a.a == "nein" and "für diesen Raid schon mit Nein beantwortet.")
      or "Auto-Loot war beim Betreten schon an."
  elseif IsInGuild and IsInGuild() and not next(NL.rankOf) then why = "die Gildenliste lädt noch - gleich noch einmal versuchen."
  elseif not CanEditDB(ME) then why = "gefragt werden nur Offiziere und der Gildenmeister."
  elseif not mode then why = "der Raidleiter ist Offizier - gefragt wird er."
  elseif L.on then why = "Auto-Loot ist schon an."
  elseif InCombatLockdown and InCombatLockdown() then why = "im Kampf - die Frage kommt nach dem Kampf."
  end
  if why then
    lines[#lines + 1] = "|cffff8080" .. T("NexLoot fragt nicht: %s", T(why)) .. "|r"
  else
    lines[#lines + 1] = "|cff55ff55" .. T("NexLoot fragt - die Frage erscheint gleich.") .. "|r"
    NL.RaidAskSoon(1)
  end
  return lines
end
-- Antwort aus dem Fenster der Raid-Frage
function NL.RaidAnswer(yes, key, mode, leader)
  local L = NL.LootCfg()
  L.asked = { map = key, at = time(), a = yes and "ja" or "nein" }
  if yes then
    L.on = true
    NL.ApplyLootSettings() -- als Raidleiter: Pluendermeister + Schwelle (sagt selbst, was es umgestellt hat)
    if mode == "help" then
      local want = NL.WantThreshold()
      say(T("Auto-Loot an. Bitte %s, dich zum Plündermeister zu machen%s - dann verteilt NexLoot.", NL.ColorName(leader or "?"),
        want and T(" (Schwelle %s)", NL.QLabel(want)) or ""))
    else
      say("NexLoot ist für diesen Raid an (Auto-Loot). Nach der Gruppe geht Auto-Loot wieder aus.")
    end
  else
    say("NexLoot: In diesem Raid bleibt alles, wie es ist. Doch einschalten: /nex loot an")
  end
  if NL.RefreshLootWin then NL.RefreshLootWin() end
  Refresh()
  if NL.ConsUseSync then NL.ConsUseSync(true) end -- 0.58.0: Consumables nur aufzeichnen, wenn NexLoot im Raid an ist
end
-- Gruppe verlassen (login: beim Einloggen in keiner Gruppe): Antwort vergessen, Auto-Loot wieder aus
function NL.RaidAskGroupEnd(login)
  local L = NL.LootCfg()
  L.asked = nil
  if NL.RaidAskHide then NL.RaidAskHide() end
  if not NL.AskOn() or not L.on then return end
  L.on = false
  if CanEditDB(ME) then
    say(login and "Auto-Loot ist aus - beim Betreten eines Raids fragt NexLoot, ob du es verwenden willst."
      or "Gruppe verlassen: Auto-Loot ist wieder aus - im nächsten Raid fragt NexLoot wieder.")
  end
  if NL.RefreshLootWin then NL.RefreshLootWin() end
  Refresh()
end

-- /nex entzauberer [Name | aus]
function NL.SetDE(text)
  if not NL.LootRights() then return end
  text = strtrim(text or "")
  local L = NL.LootCfg()
  if text == "" then
    local cur, fromSetup, e = NL.DEInfo()
    if fromSetup then -- 0.61.0
      say(T("Entzauberer heute laut Raid-Setup „%s“: %s  (ändern: /nex entzauberer Name)", e.title or "?", NL.ColorName(cur)))
      return
    end
    say(L.de and T("Entzauberer: %s  (ändern: /nex entzauberer Name, aus: /nex entzauberer aus)", NL.ColorName(L.de))
      or "Kein Entzauberer eingestellt - /nex entzauberer Name")
    return
  end
  L.deAt = time() -- 0.61.0: selbst eingestellt - gilt in diesem Raid vor dem Raid-Setup
  local low = strlower(text)
  if low == "aus" or low == "keiner" or low == "-" or low == "off" or low == "none" then
    L.de = nil
    say("Kein Entzauberer mehr eingestellt.")
  else
    local n, err = ResolveName(text)
    if not n then say(err) return end
    L.de = n
    say(T("Entzauberer: %s - bekommt Items, die niemand will.", NL.ColorName(n)))
  end
  if NL.RefreshLootWin then NL.RefreshLootWin() end
  Refresh()
end

-- Session-Ende: Items, die niemand bekommen hat (niemand wollte sie), dem Entzauberer anbieten
function NL.Leftovers()
  local left, open = {}, {}
  for idx, it in pairs(session.items) do
    if it.state ~= "vote" and not it.resolving and NL.CanAssign(it) then
      local want = false
      for _, key in pairs(it.responses) do
        local r = RESP_BY_KEY[key]
        if r and r.prio > 0 then want = true end
      end
      if it.state == "done" or not want then left[#left + 1] = idx else open[#open + 1] = idx end
    end
  end
  table.sort(left)
  table.sort(open)
  return left, open
end
function NL.AskEndDE()
  local de, L = NL.DEName(), NL.LootCfg()
  if not de or not L.deEnd or not (TEST.on or CanEditDB(ME)) then return false end
  local left, open = NL.Leftovers()
  if #left == 0 then return false end
  local function Links(list)
    local out = {}
    for i, idx in ipairs(list) do
      if i > 8 then out[#out + 1] = T("... und %d weitere", #list - 8) break end
      local it = session.items[idx]
      local _, l = GetInfo(it.id)
      out[#out + 1] = (l or ("Item " .. it.id)) .. (it.suggest and T("  |cff888888(Vorschlag: %s)|r", it.suggest) or "")
    end
    return table.concat(out, "\n")
  end
  local text = T("Diese Items hat niemand bekommen:\n%s\n\nZum Entzaubern an %s geben?", Links(left), NL.ColorName(de))
  if #open > 0 then
    text = text .. T("\n\n|cffffd100Noch nicht zugeteilt (es gab Interessenten) - bleibt offen:|r\n%s", Links(open))
  end
  local sid = session.sid
  local function Finish()
    if session.host == ME and session.sid == sid then
      NL.ForgetSession()
      SSend("CLR")
    end
  end
  NL.Confirm("endde", text, function()
    if session.host ~= ME or session.sid ~= sid then return end
    local n = 0
    for _, idx in ipairs(left) do
      if session.items[idx] and NL.HostAssign(idx, de, "DE") then n = n + 1 end
    end
    if n > 0 then say(T("%d Item(s) zum Entzaubern an %s.", n, NL.ColorName(de))) end
    Finish()
  end, Finish, "NexLoot - Session beenden", { yes = "Entzaubern + beenden", no = "Nur beenden", cancel = true })
  return true
end

---------------------------------------------------------------
-- 0.51: Loot-Tracker - was im Raid droppt (Beute-Fenster des Pluendermeisters bzw. Raidleiters, Loot der anderen im Chat),
-- kommt ab der eingestellten Qualitaet in ein kleines Fenster: ein Klick, und es ist in der Session. Wer es gelootet hat,
-- steht dabei - er handelt es dann selbst (siehe NL.HoldLevel).
---------------------------------------------------------------
NL.drops, NL.dropKeys = {}, {}
function NL.TrackQ()
  local q = tonumber(NL.LootCfg().endQ)
  return (q and q >= 2 and q <= 5) and q or 4
end
function NL.TrackOn() return NL.LootCfg().trk ~= false end
function NL.LinkQuality(link)
  local hex = type(link) == "string" and link:match("|c%x%x(%x%x%x%x%x%x)")
  if not hex then return nil end
  hex = hex:lower()
  for q, h in pairs(NL.QHEX) do if h == hex then return q end end
  return nil
end
-- wer bekommt das Fenster: der Host der laufenden Session, sonst Pluendermeister oder Raidleiter
function NL.TrackMe()
  if TEST.on or not NexLootDB or not NL.TrackOn() or not (IsInGroup and IsInGroup()) then return false end
  if session.host then return session.host == ME end
  if NL.RaidSaidNo() then return false end -- 0.53: "NexLoot verwenden?" in diesem Raid mit Nein beantwortet
  if not NL.MasterLootOn() then return false end -- 0.54.2: ohne Pluendermeister (z. B. Gruppenpluendern) kein Tracker
  return (NL.IsML() or (UnitIsGroupLeader and UnitIsGroupLeader("player"))) and CanHost(ME) and true or false
end
-- 0.54.2: ist ueberhaupt Pluendermeister-Pluendern eingestellt (egal wer)?
function NL.MasterLootOn()
  local m
  if C_PartyInfo and C_PartyInfo.GetLootMethod then m = C_PartyInfo.GetLootMethod()
  elseif GetLootMethod then m = GetLootMethod() end
  local master = (Enum and Enum.LootMethod and Enum.LootMethod.Masterlooter) or 2
  return (m == "master" or m == master) and true or false
end
function NL.TrackDrop(id, link, from, q, key)
  if not id or not NL.TrackMe() then return end
  q = q or select(3, GetInfo(id)) or NL.LinkQuality(link)
  if not q or q < NL.TrackQ() then return end
  local now = time()
  if key then
    if NL.dropKeys[key] then return end
    NL.dropKeys[key] = now
  else -- (Chat: eigenes Pluendern nach dem Beute-Fenster nicht doppelt)
    for _, d in ipairs(NL.drops) do if d.id == id and d.from == from and now - d.t < 600 then return end end
  end
  for _, it in pairs(session.items) do -- schon in der Session (z. B. vom Pluendermeister zugeteilt)
    if it.id == id and (it.state ~= "done" or it.winner == from) then return end
  end
  NL.drops[#NL.drops + 1] = { id = id, link = link, from = from, t = now }
  RememberItem(id)
  NL.ShowDrops()
end
-- Beute-Fenster (Pluendermeister / Raidleiter): alles ab der Qualitaet, ausser Quest-Items
function NL.TrackLootWindow()
  if not GetNumLootItems or not NL.TrackMe() then return end
  local seen = {}
  for slot = 1, GetNumLootItems() do
    local link = GetLootSlotLink and GetLootSlotLink(slot)
    local id = link and tonumber(link:match("item:(%d+)"))
    if id then
      local _, _, _, _, quality, _, quest = GetLootSlotInfo(slot)
      if quest ~= true then
        seen[id] = (seen[id] or 0) + 1
        local src = GetLootSourceInfo and Plain((GetLootSourceInfo(slot)))
        local key = (src and tostring(src) or ("w" .. tostring(NL.lootGen or 0))) .. ":" .. id .. ":" .. seen[id]
        NL.TrackDrop(id, link, ME, tonumber(quality), key)
      end
    end
  end
end
function NL.AddDrops(i)
  local list = {}
  if i then
    list[1] = table.remove(NL.drops, i)
  else
    for _, d in ipairs(NL.drops) do list[#list + 1] = d end
    wipe(NL.drops)
  end
  for _, d in ipairs(list) do
    if d then HostAddItem(d.id, (d.from and d.from ~= ME) and d.from or nil, d.t) end -- (0.60.0: wann gelootet - fuer den Kill)
  end
  NL.ShowDrops()
end
function NL.ShowDrops()
  local w = NL.dropWin
  if not w then
    if #NL.drops == 0 then return end
    w = Window("NexLootDropsFrame", 380, 140, "NexLoot - Gedroppt")
    w:SetPoint("TOP", 0, -140)
    w.rows = {}
    w.info = w:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    w.info:SetPoint("TOPLEFT", 14, -40)
    w.info:SetWidth(352)
    w.info:SetJustifyH("LEFT")
    w.all = FlatButton(w, "Alle in die Session", 150, 24)
    w.all.active = true
    w.all:Paint()
    w.all:SetPoint("BOTTOMRIGHT", -14, 10)
    w.all:SetScript("OnClick", function() NL.AddDrops() end)
    w.skip = FlatButton(w, "Verwerfen", 90, 24)
    w.skip:SetPoint("RIGHT", w.all, "LEFT", -6, 0)
    w.skip:SetScript("OnClick", function() wipe(NL.drops); w:Hide() end)
    -- 0.54.1: minimieren - nur die Titelleiste mit der Anzahl, neue Items klappen es nicht wieder auf
    w.min = FlatButton(w.header, "–", 22, 22)
    w.min:SetPoint("RIGHT", w.close, "LEFT", -4, 0)
    w.min:SetScript("OnClick", function()
      NexLootDB.dropMin = (not NexLootDB.dropMin) or nil
      NL.ShowDrops()
    end)
    w.min:Tip("ANCHOR_TOP", function() return NexLootDB.dropMin and "Aufklappen" or "Minimieren" end)
    NL.dropWin = w
  end
  local n = math.min(#NL.drops, 8)
  for i = 1, n do
    local r = w.rows[i]
    if not r then
      r = CreateFrame("Button", nil, w)
      r:SetSize(352, 22)
      r:SetPoint("TOPLEFT", 14, -60 - (i - 1) * 24)
      r.icon = r:CreateTexture(nil, "ARTWORK")
      r.icon:SetSize(18, 18)
      r.icon:SetPoint("LEFT", 0, 0)
      r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
      r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      r.text:SetPoint("LEFT", 24, 0)
      r.text:SetWidth(296)
      r.text:SetJustifyH("LEFT")
      r.text:SetWordWrap(false)
      r.add = FlatButton(r, "+", 24, 20)
      r.add:SetPoint("RIGHT", 0, 0)
      r.add:SetScript("OnClick", function(self) if self.i then NL.AddDrops(self.i) end end)
      r.add:Tip("ANCHOR_TOP", function() return "In die Session" end)
      r:SetScript("OnEnter", function(self) if self.id then ItemTooltip(self, self.id) end end)
      r:SetScript("OnLeave", function() GameTooltip:Hide() end)
      w.rows[i] = r
    end
    local d = NL.drops[i]
    r.id, r.add.i = d.id, i
    r.icon:SetTexture(GetIcon(d.id))
    local _, link = GetInfo(d.id)
    r.text:SetText((link or d.link or ("Item " .. d.id)) .. ((d.from and d.from ~= ME) and T("  |cff888888bei %s|r", NL.ColorName(d.from)) or ""))
    r:Show()
  end
  for i = n + 1, #w.rows do w.rows[i]:Hide() end
  if #NL.drops == 0 then w:Hide() return end
  local txt = (session.host == ME) and T("%d neue(s) Item(s) - ein Klick, und sie sind in der Session.", #NL.drops)
    or T("%d neue(s) Item(s) - „Alle in die Session“ startet eine neue Session.", #NL.drops)
  if #NL.drops > 8 then txt = txt .. " " .. T("+%d weitere", #NL.drops - 8) end
  w.info:SetText(txt)
  if NexLootDB and NexLootDB.dropMin then -- 0.54.1: minimiert
    for i = 1, #w.rows do w.rows[i]:Hide() end
    w.info:Hide()
    w.all:Hide()
    w.skip:Hide()
    w.title:SetText(T("NexLoot - Gedroppt") .. format(" (%d)", #NL.drops))
    w.min:SetLabel("+")
    w:SetSize(250, 32)
  else
    w.info:Show()
    w.all:Show()
    w.skip:Show()
    w.title:SetText(T("NexLoot - Gedroppt"))
    w.min:SetLabel("–")
    w:SetSize(380, 60 + n * 24 + 44)
  end
  if not w:IsShown() then w:Show() end
end
NL.SLASH = NL.SLASH or {}
NL.SLASH["drops"] = function() -- (0.54.1: klappt das Fenster auch wieder auf)
  if #NL.drops == 0 then say("Keine neuen Items.") return end
  if NexLootDB then NexLootDB.dropMin = nil end
  NL.ShowDrops()
end
NL.SLASH["gedroppt"] = NL.SLASH["drops"]

-- Vergabe-Fenster: laufende Session oder (bei den anderen) die gerade beendete
function NL.ViewItems()
  if next(session.items) or not NL.ended then
    local old = session.host and NL.OldItems()
    if old and #old > 0 then -- 0.22.1: Items aus dem frueheren Teil (Schluessel "o1", "o2", ... - nur zum Ansehen)
      local view = {}
      for k, v in pairs(session.items) do view[k] = v end
      for i, it in ipairs(old) do view["o" .. i] = it end
      return view, session.host, false
    end
    return session.items, session.host, false
  end
  return NL.ended.items, NL.ended.host, true
end
-- 0.22.1: was in einer fortgesetzten Session schon vorher verteilt wurde (eigene Aufzeichnung + Historie der Session)
function NL.OldItems()
  if not session.sid or not NexLootDB then return nil end
  local e = NL.FindSession(session.shost or session.host, session.sid)
  if not e then return nil end
  local out, seen, cur, idxs = {}, {}, {}, {}
  for _, it in pairs(session.items) do if it.winner then cur[it.id .. ":" .. it.winner] = true end end
  for idx, x in pairs(e.items or {}) do
    if type(idx) == "number" and not session.items[idx] and type(x) == "table" and x.id then idxs[#idxs + 1] = idx end
  end
  table.sort(idxs)
  local function add(id, w, r, ridx, x)
    out[#out + 1] = NL.LoadDetail({ id = id, state = "done", winner = w, result = r or (w and w ~= "-" and w) or "Kein Interesse",
      acks = {}, old = true, ridx = ridx }, x)
  end
  for _, idx in ipairs(idxs) do
    local x = e.items[idx]
    add(x.id, x.w, x.r, idx, x)
    if x.w then seen[x.id .. ":" .. x.w] = true end
  end
  for _, h in ipairs(NexLootDB.history) do
    local k = h.id .. ":" .. tostring(h.name)
    if h.s == e.sid and not NL.IsCoinKey(h.key) and not seen[k] and not cur[k] then
      seen[k] = true
      add(h.id, h.name, format("%s (%s%s)", h.name, KeyLabel(h.key), h.why and (", " .. h.why) or "")) -- (0.61.2: ohne Coins)
    end
  end
  return out
end

---------------------------------------------------------------
-- Host-Session sichern und nach Disconnect / Reload / Neustart zurueckholen.
-- WoW speichert NexLootDB beim Ausloggen, Reload und Verbindungsabbruch; zusaetzlich
-- hilft ein Gruppenmitglied mit seinem Stand aus (Stimmen, die in der Zwischenzeit kamen).
---------------------------------------------------------------
NL.TEST_VOTES = { "BIS", "UP", "UP", "UP", "OS", "OS", "TM", "PASS", "PASS" } -- grobe Verteilung (0.50 ohne Coins)
function NL.TestLater(run, delay, msg, from)
  C_Timer.After(delay, function()
    if TEST.on and TEST.run == run then OnAddonMsg(PREFIX, msg, "LOCAL", from) end
  end)
end

function NL.SaveSession()
  if not (NexLootDB and session.host == ME and next(session.items)) then return end
  local sv = NexLootDB.session
  if not sv or sv.items ~= session.items then sv = {}; NexLootDB.session = sv end
  sv.host, sv.items, sv.next, sv.sid, sv.at, sv.name = ME, session.items, hostNext, session.sid, time(), session.name
  sv.shost, sv.prev = session.shost, session.prev
  sv.left = session.deadline and math.max(0, math.floor(session.deadline - GetTime())) or -1
  if session.pauseLeft then sv.left = math.floor(session.pauseLeft) end -- 0.56.18
  sv.paused, sv.vt = session.pauseLeft and true or nil, session.vt
  sv.test = TEST.on and { players = TEST.players, coins = TEST.coins, classes = TEST.classes } or nil
end
-- Unsere Session ist beendet: nichts mehr wiederherstellen
function NL.ForgetSession()
  if NexLootDB and NexLootDB.session and Canon(NexLootDB.session.host) == ME then NexLootDB.session = nil end
end

function NL.RestoreSession()
  local sv = NexLootDB and NexLootDB.session
  if not sv or session.host or Canon(sv.host) ~= ME then return false end -- (anderer Charakter: Session bleibt gespeichert)
  local maxAge = sv.test and 1800 or 6 * 3600
  if type(sv.items) ~= "table" or not next(sv.items) or time() - (sv.at or 0) > maxAge then
    NexLootDB.session = nil
    return false
  end
  session.host, session.items, session.sid, session.name = ME, sv.items, sv.sid, sv.name
  NL.restoredAt = GetTime() -- 0.62.11
  session.shost, session.prev = sv.shost, sv.prev
  hostNext = math.max(hostNext, tonumber(sv.next) or 0)
  local voting = false
  for _, it in pairs(session.items) do
    it.resolving, it.requested = nil, nil
    it.responses, it.acks = it.responses or {}, it.acks or {}
    it.posted = GetTime() - ACK_GRACE
    if it.state == "vote" then
      voting = true
      it.rdySent = nil -- RDY evtl. nicht mehr rausgegangen: neu entscheiden
    end
  end
  if sv.test then
    TEST.on, TEST.run = true, TEST.run + 1
    TEST.players, TEST.coins, TEST.classes = sv.test.players or {}, sv.test.coins or {}, sv.test.classes or {}
    for idx, it in pairs(session.items) do
      if it.state == "vote" then
        for _, pl in ipairs(TEST.players) do
          if not it.responses[pl.name] then
            local key = NL.TEST_VOTES[math.random(#NL.TEST_VOTES)]
            NL.TestLater(TEST.run, 1 + math.random() * 5, "RESP\t" .. idx .. "\t" .. key, pl.name)
          end
        end
      end
    end
  end
  session.vt = tonumber(sv.vt)
  if voting and (tonumber(sv.left) or -1) >= 0 and sv.paused then -- 0.56.18: angehalten bleibt angehalten
    session.pauseLeft, session.deadline = math.max(15, sv.left), nil
  elseif voting and (tonumber(sv.left) or -1) >= 0 then
    -- Restzeit weiterlaufen lassen, aber mindestens 15 Sek., damit Stimmen aus der Gruppe nachkommen
    local left = math.max(15, sv.left - math.max(0, time() - (sv.at or time())))
    session.deadline = GetTime() + left
    C_Timer.After(left + 0.1, HostCheckTimeout)
  end
  NL.LogSync()
  NL.SaveSession()
  sel = nil
  if voting then NexLootVoteFrame:Show() else NexLootFrame:Show() end
  Refresh()
  RefreshVote()
  say(TEST.on and "Testmodus-Session wiederhergestellt."
    or "Deine Loot-Session wurde wiederhergestellt - du kannst sie ganz normal weiterführen.")
  if not TEST.on and IsInGroup() then
    -- 0.62.11: kurz vor dem Neuladen zugeteilt oder neu geoeffnet, und die Nachricht ging nicht mehr raus: jetzt nachholen
    C_Timer.After(3, function()
      for idx, it in pairs(session.host == ME and session.items or {}) do
        if it.unsent == "RES" and it.state == "done" and it.winner then
          SSend(format("RES\t%d\t%s\t%s\t", idx, it.winner, it.result or "?"))
        elseif it.unsent == "REO" and it.state == "ready" then SSend("REO\t" .. idx) end
        it.unsent = nil
      end
    end)
    Send("HI") -- "bin wieder da": wer die Session in der Zwischenzeit verloren hat, fragt nach
    C_Timer.After(2, function() RequestSession(true) end)
  end
  C_Timer.After(1, HostCheckReady)
  return true
end

---------------------------------------------------------------
-- Stichtag des woechentlichen Coin-Verfalls (Mittwoch 5:30, ab 0.24 macht ihn die Datenbank). 0.50: keine Nex-Coins mehr -
-- NexLoot merkt sich den Stichtag nur noch fuer den Abgleich (lastDecay).
---------------------------------------------------------------
function LastBoundary()
  local now = time()
  local d = date("*t", now)
  local back = (d.wday - DECAY_WDAY) % 7
  local b = time({ year = d.year, month = d.month, day = d.day - back, hour = NL.DECAY_HOUR, min = NL.DECAY_MIN, sec = 0 })
  if b > now then b = time({ year = d.year, month = d.month, day = d.day - back - 7, hour = NL.DECAY_HOUR, min = NL.DECAY_MIN, sec = 0 }) end
  return b
end
