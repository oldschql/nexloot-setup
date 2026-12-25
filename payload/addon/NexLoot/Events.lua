-- NexLoot: Auto-Uebergabe beim Handeln und Events
-- (Teil der NexLoot-Dateien, Reihenfolge in NexLoot.toc. Gemeinsame Umgebung: siehe NexLoot.lua)
local _, ns = ...
setfenv(1, ns.E)
local ipairs, pairs, type, tonumber, tostring, select, pcall, math = ipairs, pairs, type, tonumber, tostring, select, pcall, math

---------------------------------------------------------------
-- Auto-Uebergabe beim Handeln
--  Der Gewinner handelt den Pluendermeister an -> NexLoot legt seine gewonnenen
--  Items ins Handelsfenster. "Handeln" klickt der Pluendermeister selbst.
---------------------------------------------------------------
trade = { open = false, partner = nil, items = {}, counts = {}, locked = false, done = false }

-- 0.50.1: Handelspartner - voller Name ueber die Einheit "NPC"; geht das nicht (z. B. Secret Value), der Name oben im
-- Handelsfenster
function NL.TradePartner()
  local n = UnitKey("NPC")
  if n then return n end
  local fs = _G.TradeFrameRecipientNameText
  local t = fs and fs.GetText and Plain(fs:GetText())
  if type(t) == "string" and t ~= "" then return Canon(t) end
  return nil
end
-- 0.50.1: Name wie in den offenen Uebergaben (kommt nur der Vorname an: der eine Spieler mit diesem Vornamen)
function NL.MatchPending(partner)
  if not partner or not NexLootDB then return partner end
  for _, e in ipairs(PendingTrades()) do
    if e.name == partner then return partner end
  end
  if partner:find(" ", 1, true) then return partner end
  local seen, cand, n = {}, nil, 0
  for _, e in ipairs(PendingTrades()) do
    if not seen[e.name] and tostring(e.name):match("^(%S+)") == partner then seen[e.name], cand, n = true, e.name, n + 1 end
  end
  return (n == 1) and cand or partner
end



function OnTradeShow()
  local function FindBagItem(itemID, used)
    if not (C_Container and C_Container.GetContainerNumSlots) then return nil end
    local lastBag = NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
    for bag = 0, lastBag do
      for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
        local key = bag .. ":" .. slot
        if not used[key] then
          local info = C_Container.GetContainerItemInfo(bag, slot)
          if info and info.itemID == itemID and not info.isLocked then return bag, slot, key end
        end
      end
    end
  end
  local function FreeTradeSlot()
    for s = 1, (MAX_TRADABLE_ITEMS or 6) do
      if not GetTradePlayerItemLink(s) then return s end
    end
  end
  trade.open, trade.items, trade.counts, trade.locked, trade.done = true, {}, {}, false, false
  trade.partner = NL.MatchPending(NL.TradePartner())
  if not NexLootDB or not trade.partner then return end
  PrunePendingTrades()
  local wanted = {}
  for _, e in ipairs(PendingTrades()) do
    if e.name == trade.partner then wanted[#wanted + 1] = e end
  end
  if #wanted == 0 then return end
  local used, todo = {}, {}
  for _, e in ipairs(wanted) do
    local bag, slot, key = FindBagItem(e.id, used)
    if bag then
      used[key] = true
      todo[#todo + 1] = { bag = bag, slot = slot }
    end
  end
  if #todo == 0 then
    say(T("%s hat bei dir Items gewonnen, aber sie liegen nicht in deinen Taschen.", trade.partner))
    return
  end
  for i, q in ipairs(todo) do
    C_Timer.After(0.3 + (i - 1) * 0.3, function()
      if not trade.open then return end
      local ts = FreeTradeSlot()
      if not ts then return end
      ClearCursor()
      C_Container.PickupContainerItem(q.bag, q.slot)
      ClickTradeButton(ts)
    end)
  end
  say(T("%d gewonnene(s) Item(s) für %s ins Handelsfenster gelegt - bitte prüfen und 'Handeln' klicken.", #todo, trade.partner))
end

-- 0.56.18: steckt jedes Item aus a (so oft) auch in b?
local function SubList(a, b)
  local n = {}
  for _, id in ipairs(b) do n[id] = (n[id] or 0) + 1 end
  for _, id in ipairs(a) do
    if (n[id] or 0) == 0 then return false end
    n[id] = n[id] - 1
  end
  return true
end
-- accepted (TRADE_ACCEPT_UPDATE): true = einer von beiden hat "Handeln" geklickt
function SnapshotTrade(accepted)
  local items = {}
  for s = 1, (MAX_TRADABLE_ITEMS or 6) do
    local link = Plain(GetTradePlayerItemLink(s))
    local id = link and tonumber(tostring(link):match("item:(%d+)"))
    if id then items[#items + 1] = id end
  end
  if accepted ~= nil then trade.locked = accepted end
  -- 0.50.1: Nach dem Handeln leert das Spiel das Fenster, bevor "Handel abgeschlossen" kommt - bis 0.50.0 waren die
  -- gemerkten Items dann weg und die Uebergabe blieb offen. Hat einer "Handeln" geklickt, bleibt die Liste stehen.
  -- 0.56.18: Das Spiel leert das Fenster Platz fuer Platz (zwei Items: erst eins, dann keins). Bis 0.56.17 blieb dabei nur
  -- das letzte gemerkt - von zwei gehandelten Items ging nur eins aus den offenen Uebergaben. Solange einer "Handeln"
  -- geklickt hat, wird die Liste darum nicht mehr kuerzer (nimmt jemand ein Item heraus, setzt das Spiel "Handeln" zurueck -
  -- dann gilt wieder, was im Fenster liegt).
  if trade.locked and SubList(items, trade.items) then return end
  trade.items, trade.counts = items, {}
  for _, id in ipairs(items) do trade.counts[id] = trade.counts[id] or NL.BagCount(id) end
end

function OnTradeComplete()
  if trade.done or not NexLootDB then return end
  trade.done = true
  local partner, n, who = trade.partner, 0, nil
  local first = partner and partner:match("^(%S+)")
  for _, id in ipairs(trade.items) do
    local got = partner and RemovePendingTrade(partner, id) and partner
    if not got then -- 0.50.1: Name nicht lesbar oder anders geschrieben: die eine offene Uebergabe dieses Items
      local hit, cnt = nil, 0
      for _, e in ipairs(PendingTrades()) do
        if e.id == id and (not first or tostring(e.name):match("^(%S+)") == first) then hit, cnt = e, cnt + 1 end
      end
      if cnt == 1 and RemovePendingTrade(hit.name, hit.id, hit.t) then got = hit.name end
    end
    if got then n, who = n + 1, got end
  end
  if n > 0 then say(T("%d Item(s) an %s übergeben.", n, who)) end
  trade.items, trade.counts = {}, {}
  Refresh()
end

-- 0.50.1: Kam "Handel abgeschlossen" nicht an: nach dem Schliessen in den Taschen nachsehen. Fehlt dort etwas, das im
-- Handelsfenster lag (und einer hatte "Handeln" geklickt), ist der Handel durch.
function NL.TradeClosed()
  trade.open = false
  if trade.done or not trade.locked or #trade.items == 0 then return end
  local function Check()
    if trade.done or trade.open then return end
    for id, before in pairs(trade.counts) do
      if NL.BagCount(id) < before then OnTradeComplete() return end
    end
  end
  C_Timer.After(1.5, Check)
  C_Timer.After(5, Check)
end

---------------------------------------------------------------
-- Events
---------------------------------------------------------------
ev = CreateFrame("Frame")
wasInGroup = false
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("CHAT_MSG_ADDON")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("GROUP_ROSTER_UPDATE")
ev:RegisterEvent("GUILD_ROSTER_UPDATE")
ev:RegisterEvent("TRADE_SHOW")
ev:RegisterEvent("TRADE_CLOSED")
ev:RegisterEvent("TRADE_PLAYER_ITEM_CHANGED")
ev:RegisterEvent("TRADE_ACCEPT_UPDATE")
ev:RegisterEvent("UI_INFO_MESSAGE")
ev:RegisterEvent("PLAYER_LOGOUT")
for _, e in ipairs({ "LOOT_OPENED", "LOOT_SLOT_CLEARED", "LOOT_CLOSED", "PARTY_LOOT_METHOD_CHANGED", "PARTY_LEADER_CHANGED" }) do
  pcall(ev.RegisterEvent, ev, e) -- Auto-Loot (Pluendermeister)
end
pcall(ev.RegisterEvent, ev, "CHAT_MSG_WHISPER_INFORM") -- eigenes Fluestern: kam "Alle anschreiben" an?
pcall(ev.RegisterEvent, ev, "CHAT_MSG_LOOT") -- 0.50.1: eigener Loot (wer ein Item in der Tasche hat)
pcall(ev.RegisterEvent, ev, "CHAT_MSG_WHISPER") -- 0.38: Auto-Einladung (Stichwort gefluestert)
pcall(ev.RegisterEvent, ev, "PLAYER_REGEN_ENABLED") -- 0.53: Raid-Frage nach dem Kampf
-- 0.29: Gilde (Willkommensnachricht, eigene Infos fuer die Gildenuebersicht)
for _, e in ipairs({ "CHAT_MSG_SYSTEM", "CHARACTER_POINTS_CHANGED", "PLAYER_TALENT_UPDATE", "ACTIVE_TALENT_GROUP_CHANGED", "TRAIT_CONFIG_UPDATED", "SKILL_LINES_CHANGED",
  "PLAYER_EQUIPMENT_CHANGED", "UNIT_INVENTORY_CHANGED" }) do -- (0.35: Ausruestung)
  pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event, ...)
  if event == "ADDON_LOADED" then
    if ... ~= ADDON then return end
    UpdateME()
    NexLootDB = NexLootDB or {}
    NexLootDB.coins = NexLootDB.coins or {}
    NexLootDB.history = NexLootDB.history or {}
    NexLootDB.rev = NexLootDB.rev or 0
    NexLootDB.trades = NexLootDB.trades or {}
    NexLootDB.items = NexLootDB.items or {}
    NexLootDB.sessions = NexLootDB.sessions or {}
    NexLootDB.classes = NexLootDB.classes or {}
    if not NexLootDB.lastDecay then NexLootDB.lastDecay = LastBoundary() end
    NexLootDB.discord = nil -- 0.26.1: alte Einstellung des Discord-Modus aufraeumen
    if (NexLootDB.lang == "de" or NexLootDB.lang == "en") and NexLootDB.lang ~= NL.lang then -- 0.27: Sprache aus den Optionen
      NL.lang = NexLootDB.lang
      NL.Retext()
    end
    NexLootDB.undo = nil -- 0.56.6: Coins-Protokoll (nur fuer "1 Tag zuruecksetzen" der Coins) gibt es nicht mehr
    NL.InitGuild() -- 0.29
    NL.ApplyWebData()
    NL.UseChoices()
    NL.ApplyScales()
    NL.ApplyTheme(true)
    seenRev = NexLootDB.rev
    NL.dbLogin, NL.loginRev = time(), NexLootDB.rev
    NL.dbBase = time() -- 0.62.11: unser Stand ist hoechstens so alt wie dieses Einloggen (siehe NL.MergeOp)
    C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
    NL.ShowMinimapButton(NL.MinimapShown()) -- (0.37.2: schon jetzt, nicht erst beim Einloggen - fuer Knopf-Sammler)
  elseif event == "PLAYER_LOGIN" then
    UpdateME()
    Refresh()
    NL.ShowMinimapButton(NL.MinimapShown()) -- 0.23
    if NL.webApplied then
      say(T("Neuer Stand aus der Webapp übernommen (Stand %d) - wird an alle verteilt.", NL.webApplied))
      C_Timer.After(12, function() -- an die Gilde (bzw. Gruppe) weitergeben; nimmt nur, wer einen aelteren Stand hat
        if CanEditDB(ME) then FullSync(false, (IsInGuild and IsInGuild()) and "GUILD" or nil) end
      end)
    end
    if NL.webSkipped then
      say("|cffffd100Webapp-Stand nicht übernommen:|r Du hast seit dem letzten Abgleich im Spiel etwas geändert. "
        .. "Die Companion-App gleicht das beim nächsten Speichern ab (Ausloggen oder /reload).")
    end
    C_Timer.After(20, function() -- Offiziere mit Companion-App: lief der Abgleich in letzter Zeit?
      local age = NL.webChecked and (time() - NL.webChecked)
      if age and age > 12 * 3600 and CanEditDB(ME) then
        say(T("|cffffd100Companion-App:|r letzter Abgleich mit der Webapp vor %s. Läuft sie? Ohne sie fehlen dir evtl. "
          .. "Änderungen anderer Offiziere. (Nutzt du sie nicht mehr: WebData.lua im NexLoot-Ordner löschen.)",
          age >= 172800 and T("%d Tagen", math.floor(age / 86400)) or T("%d Std.", math.floor(age / 3600))))
      end
    end)
    C_Timer.NewTicker(30, function() NL.TradeCheck(); NL.CheckHostGone() end)
    -- 0.29: Gildenliste (Offiziere) regelmaessig auffrischen; eigene Infos an die Gilde; Offiziere fragen alle nach ihren Infos
    C_Timer.NewTicker(NL.ROSTER_EVERY, NL.RosterTick)
    C_Timer.After(30 + math.random(0, 30), function() NL.SendInfo(0) end)
    C_Timer.After(45, NL.AskInfo)
    C_Timer.After(20, NL.GearAfterLogin) -- 0.35: eigene Ausruestung (vor den Infos: deren Pruefsumme steht darin)
    -- 0.30: Raid-Setups - neuer Stand aus der Webapp: Hinweis, an die Gilde; alle fragen nach dem neuesten Stand
    if NL.suOld then
      for _, l in ipairs(NL.SetupNotice(NL.suOld)) do say(l) end
      NL.suOld = nil
    end
    if NL.suNew then
      NL.suNew = nil
      C_Timer.After(15, NL.PushSetups)
    end
    C_Timer.After(25 + math.random(0, 20), NL.AskSetups)
  elseif event == "CHAT_MSG_ADDON" then
    local prefix, msg, channel, sender = ...
    OnAddonMsg(prefix, msg, channel, sender)
  elseif event == "CHAT_MSG_WHISPER_INFORM" then
    local text = Plain((...))
    if type(text) == "string" and NL.wBusy then NL.WhisperSeen(text, Plain((select(2, ...)))) end -- (0.29: auch ohne "[NexLoot]" vorne)
  elseif event == "CHAT_MSG_WHISPER" then -- 0.38: Auto-Einladung
    local text, sender, _, _, _, flags = ...
    NL.OnWhisper(text, sender, flags)
  elseif event == "CHAT_MSG_LOOT" then
    NL.OnLootMsg((...))
  elseif event == "CHAT_MSG_SYSTEM" then
    NL.OnSystemMsg((...))
  elseif event == "CHARACTER_POINTS_CHANGED" or event == "PLAYER_TALENT_UPDATE" or event == "ACTIVE_TALENT_GROUP_CHANGED" or event == "TRAIT_CONFIG_UPDATED" then
    NL.InfoSoon(5)
  elseif event == "SKILL_LINES_CHANGED" then
    NL.OnSkillLines() -- (Berufe steigen oft: hoechstens alle 10 Minuten; 0.37.1: gelernt/verlernt gleich)
  elseif event == "PLAYER_EQUIPMENT_CHANGED" or event == "UNIT_INVENTORY_CHANGED" then -- 0.35: Ausruestung (auch neu verzaubert)
    if event == "PLAYER_EQUIPMENT_CHANGED" or (...) == "player" then NL.GearSoon(8) end
  elseif event == "PLAYER_LOGOUT" then
    NL.SnapRoster(true) -- 0.29: Gildenliste fuer die Companion-App (Offiziere)
    NL.SaveSession() -- WoW schreibt NexLootDB direkt danach auf die Platte
  elseif event == "LOOT_OPENED" then
    NL.lootOpen = true
    if NL.BossLootScan then pcall(NL.BossLootScan) end -- 0.60.0: welcher Boss hat was gedroppt (fuer die Webapp)
    NL.OnLootOpened()
    NL.TrackLootWindow() -- 0.51: Loot-Tracker
  elseif event == "LOOT_SLOT_CLEARED" then
    NL.OnLootSlotCleared((...))
  elseif event == "LOOT_CLOSED" then
    NL.OnLootClosed()
  elseif event == "PARTY_LOOT_METHOD_CHANGED" then
    if NL.RefreshLootWin then NL.RefreshLootWin() end
    NL.RaidAskSoon(1) -- 0.53: zum Pluendermeister gemacht? (Raid-Frage)
  elseif event == "PARTY_LEADER_CHANGED" then -- neu Gruppenleiter: Auto-Loot-Einstellungen anwenden
    C_Timer.After(1, function() if UnitIsGroupLeader("player") then NL.ApplyLootSettings() end end)
    NL.RaidAskSoon(2) -- 0.53: neuer Raidleiter (Raid-Frage)
  elseif event == "TRADE_SHOW" then
    OnTradeShow()
  elseif event == "TRADE_PLAYER_ITEM_CHANGED" then
    SnapshotTrade()
  elseif event == "TRADE_ACCEPT_UPDATE" then
    local p, t = ...
    SnapshotTrade((p == 1 or t == 1 or p == true or t == true) and true or false)
  elseif event == "TRADE_CLOSED" then
    NL.TradeClosed()
  elseif event == "UI_INFO_MESSAGE" then
    local kind, text = ...
    kind, text = Plain(kind), Plain(text)
    if (LE_GAME_ERR_TRADE_COMPLETE and kind == LE_GAME_ERR_TRADE_COMPLETE) or (ERR_TRADE_COMPLETE and text == ERR_TRADE_COMPLETE) then
      OnTradeComplete()
    end
  elseif event == "GUILD_ROSTER_UPDATE" then
    if (...) then NL.RosterSoon(2) end -- 0.34: das Spiel meldet eine Aenderung (wie die Gildenliste von Blizzard)
    UpdateOfficers()
    NL.TwinsAfterLogin()
    NL.SnapRoster() -- 0.29
    Refresh()
    if NL.RefreshSetup then NL.RefreshSetup() end -- 0.30: wer ist online
    if NL.raidAskWait == "roster" then NL.RaidAskSoon(1) end -- 0.53: Raid-Frage wartete auf die Gildenliste
  elseif event == "PLAYER_ENTERING_WORLD" or event == "GROUP_ROSTER_UPDATE" then
    local isLogin, isReload = ...
    local joined = IsInGroup() and not wasInGroup
    if wasInGroup and not IsInGroup() then -- 0.53: Gruppe verlassen (2 s spaeter noch einmal geprueft)
      C_Timer.After(2, function() if not IsInGroup() then NL.RaidAskGroupEnd() end end)
    end
    wasInGroup = IsInGroup()
    if joined and event == "GROUP_ROSTER_UPDATE" then -- neue Gruppe: Pluendermeister + Schwelle (Auto-Loot)
      C_Timer.After(3, NL.ApplyLootSettings)
    end
    if event == "PLAYER_ENTERING_WORLD" and (isLogin or isReload) then
      C_Timer.After(1, function() UpdateME(); NL.RestoreSession() end) -- eigene Session nach Disconnect/Reload
      C_Timer.After(6, function() UpdateME(); NL.RestoreSession() end)
    end
    if event == "PLAYER_ENTERING_WORLD" and (isLogin or isReload) then NL.LootOnValid() end -- 0.55: nur nach "Ja"
    if event == "PLAYER_ENTERING_WORLD" and isLogin then -- 0.53: eingeloggt und in keiner Gruppe: Auto-Loot aus
      C_Timer.After(10, function() if not IsInGroup() and not wasInGroup then NL.RaidAskGroupEnd(true) end end)
    end
    if (event == "PLAYER_ENTERING_WORLD" and (isLogin or isReload)) or (event == "GROUP_ROSTER_UPDATE" and joined) then
      -- 0.62.11: immer nachfragen - auch wenn in den 4 Sekunden schon ein Item kam (dann fehlten alle Items davor)
      C_Timer.After(4, function() RequestSession(true) end) -- laufende Loot-Session holen
      C_Timer.After(8, function() NL.QueryVersions() end)    -- Versionen der anderen abfragen
      NL.VerHintSoon(20) -- 0.63.0: neuere Version? (auch aus dem Gemerkten)
    end
    UpdateME()
    C_Timer.After(3, SendIdentityCheck)
    if event == "PLAYER_ENTERING_WORLD" then RequestGuildRoster() end
    C_Timer.After(5, RequestSync)
    if event == "GROUP_ROSTER_UPDATE" then
      if session.host then NL.LogMembers() end -- neu dazugekommen: gehoert zur Session
      HostCheckReady() -- jemand hat die Gruppe verlassen: evtl. haben jetzt alle abgestimmt
      RefreshVote()
      C_Timer.After(2, NL.CheckHostGone)
      NL.OnSetupRoster() -- 0.30: Raid-Setup (Einladen, Gruppen einteilen, Seite)
    end
    NL.RaidAskSoon(2) -- 0.53: Raid betreten oder Gruppe geaendert: "NexLoot fuer diesen Raid verwenden?"
  elseif event == "PLAYER_REGEN_ENABLED" then -- 0.53: Raid-Frage wartete auf das Kampfende
    if NL.raidAskWait == "combat" then NL.RaidAskSoon(1) end
  end
end)

-- Alt-Klick auf Items im Inventar (nur Host, nur wenn das Fenster offen ist)
if HandleModifiedItemClick then
  hooksecurefunc("HandleModifiedItemClick", function(link)
    if link and IsAltKeyDown() and (frame:IsShown() or vote:IsShown()) and (CanHost(ME) or (session.host and session.host ~= ME)) then
      local id = tonumber(link:match("item:(%d+)"))
      if id then HostAddItem(id) end
    end
  end)
end
