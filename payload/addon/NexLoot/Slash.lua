-- NexLoot: Slash-Befehle
-- (Teil der NexLoot-Dateien, Reihenfolge in NexLoot.toc. Gemeinsame Umgebung: siehe NexLoot.lua)
local _, ns = ...
setfenv(1, ns.E)
local pairs, ipairs, type, tonumber, math, string, table, format, wipe, strlower = pairs, ipairs, type, tonumber, math, string, table, format, wipe, strlower

---------------------------------------------------------------
-- Slash-Befehle
---------------------------------------------------------------
-- 0.22: nur die Befehle, die man auch nutzen darf (Offizier, Host, Rechte)
function Help()
  local off = CanEditDB(ME)
  local host = off or NL.Has(ME, "H") or (IsInGroup() and CanHost(ME))
  say(T("Befehle%s:", off and T(" (Offizier)") or (host and T(" (Raidleiter/Host)") or "")))
  say("/nex                          - Bedarf melden bzw. Seite „Loot Council“")
  say("/nex db                       - Datenbank (Spieler: Loot der letzten 4 Wochen, Historie)")
  say("/nex wishlist                 - deine Wunschliste (bis 20 Items, Shift-Klick) und wer was will")
  say("/nex sessions                 - Session-Datenbank (aktiv / geschlossen)")
  say("/nex officers                 - Wer darf die Historie ändern (Recht „Verwaltung“)?")
  say("/nex version                  - Versionen aller Spieler")
  say("/nex test                     - Proberunde mit Testspielern (nur für dich)")
  say("/nex optionen                 - Farbschema und Fenstergrößen (auch Zahnrad oben rechts)")
  say("/nex minimap                  - Minimap-Knopf an/aus (Linksklick: Vergabe, Rechtsklick: Datenbank)")
  say("/nex groesse 120              - alle NexLoot-Fenster 120 % der Spiel-Skalierung (ohne Zahl: 100 %)")
  say("/nex sprache en|de            - Sprache: Englisch / Deutsch (auch in den Optionen)")
  say("/nex rolle                    - deine Rolle im Raid (kommt aus deinem Spec)")
  say("/nex setup                    - Raid-Setup aus der Webapp: deine Gruppe, alle Gruppen, Ersatzbank")
  say("/nex note                     - Einteilungen: wer welchen Segen, Fluch, Seelenstein ... macht (wie eine MRT-Notiz)")
  say("/nex cons                     - Consumables: was du drin hast (Offiziere/Raidleitung: alle im Raid, Bosskämpfe)")
  say("/nex rekorde                  - Boss-Rekorde: eure Bestzeit pro Boss (test = Einblendung ansehen und verschieben)")
  say("/nex cons debug               - deine Buffs mit Zauber-ID - zeigt, was NexLoot erkennt (zum Testen)")
  say("/nex cons spec heilig         - dein Profil von Hand (sonst nach Rolle und Talenten; auto = wieder automatisch)")
  say("/nex check                    - Fenster: was dir laut Pflichtliste fehlt (Pflicht und optional) - ein Klick nimmt das Item")
  say("/nex essen                    - welcher Buff gerade als Essen zählt")
  say("/nex berufe [Suche]           - Berufe und Rezepte: Wer kann was herstellen? (z. B. /nex berufe kreuzfahrer)")
  say("/nex berufe verzauberkunst    - alle Rezepte eines Berufs in der Gilde und wer sie kann")
  say("/nex twinks [an|aus]          - deine Twinks der Gilde nennen (Berufe: „online als …“)")
  say("/nex ausrüstung               - deine Ausrüstung prüfen: Itemlevel, fehlende Verzauberungen")
  say("/nex gilde [Name]             - Mitglieder: Level, Rolle, Berufe, Ausrüstung aller in der Gilde")
  say("/nex autoinv [an|aus|Wort]     - Auto-Einladung: wer dir das Stichwort flüstert, wird eingeladen")
  say("/nex code 123456              - Code aus der Webapp („Das bin ich“): bestätigt, dass dir der Charakter gehört")
  if host then
    say("|cffffd100Session leiten:|r")
    say("/nex add [Item] [Item]...     - Items einstellen")
    say("/nex clear                    - Session beenden")
    say("/nex extradmg an|aus          - Knopf „Extra DMG“ beim Bedarf melden an/aus (für alle)")
    say("/nex zeit 120 | aus           - Zeit zum Antworten auf ein Item (Sekunden, auch „3 min“; aus = ohne Limit)")
    say("/nex pause  /  /nex weiter    - Zeit zum Antworten anhalten / weiterlaufen lassen (Host und Raidleiter)")
    say("/nex trades                   - Offene Übergaben mit Restzeit, \"Alle anschreiben\" (/nex trades clear = leeren)")
    say("/nex setup einladen [bank]    - alle aus den Gruppen des Raid-Setups einladen (mit „bank“ auch die Ersatzbank)")
    say("/nex setup einteilen          - im Raid: alle in ihre Gruppe aus dem Raid-Setup verschieben")
    say("/nex setup ansagen            - im Raid: die Zuteilungen (Flüche, Segen, Seelenstein ...) in den Raid-Chat")
    say("/nex note zeigen              - Einteilungen an alle im Raid schicken (bei allen geht das Fenster auf)")
    say("/nex cons liste               - Consumables-Pflichtliste je Klasse und Spec (Vorlage wowsims Forever)")
    say("/nex cons raid aus|an         - als Raidleiter: Consumables-Hinweise (Erinnerung, Bereitschaftscheck-Fenster) für alle aus/an")
    if NL.Has(ME, "T") then say("/nex übernehmen               - laufende Session weiterleiten, wenn der Host weg ist") end
  end
  if not off and (NL.Has(ME, "F") or NL.Has(ME, "G")) then -- 0.26: Rolle Raidleitung
    say("|cffffd100Raidleitung:|r")
    if NL.Has(ME, "F") then say("Loot Council: der Council stimmt ab - „An … zuteilen“ gibt das Item der Mehrheit, Rechtsklick auf einen Spieler einem anderen") end
  end
  if off then
    say("|cffffd100Offiziere:|r")
    say("Loot Council: der Council stimmt ab - „An … zuteilen“ gibt das Item der Mehrheit, Rechtsklick auf einen Spieler einem anderen")
    say("/nex history add Anna Smith [Item] - Item nachtragen")
    say("/nex history del 7            - Historie-Eintrag #7 löschen")
    say("/nex sync                     - Meine Datenbank erzwungen an alle senden")
    say("/nex hochladen                - jetzt hochladen (lädt die Oberfläche neu, die Companion-App bringt alles in die Webapp)")
    say("/nex loot                     - Loot-Einstellungen: Auto-Loot (Plündermeister), Entzauberer, Item-Regeln")
    say("/nex loot fragen              - die Raid-Frage „NexLoot verwenden?“ jetzt zeigen - mit „Ja“ gelten die Einstellungen")
    say("/nex loot aus                 - NexLoot für diesen Raid ausschalten (wieder Gruppenplündern)")
    say("/nex loot warum               - warum NexLoot beim Betreten eines Raids (nicht) fragt")
    say("/nex entzauberer Bob Stone    - Entzauberer festlegen (aus = keiner)")
    say("/nex löschen Anna Smith       - Spieler komplett löschen (Historie; auch X in der Datenbank, Reiter Spieler)")
    say("/nex wipe                     - Daten löschen: Historie / Sessions (mit Passwort; festlegen: Gildenmeister)")
    say("/nex willkommen [an|aus]      - Willkommensnachricht für neue Mitglieder (ohne an/aus: Text und Links)")
    say("/nex gilde status             - Stand der Gildenliste für die Webapp (Gildenübersicht, Meilensteine)")
    say("/nex setup sync               - Raid-Setups noch einmal an die Gilde schicken")
    say("Knopf „Session“ (neben Datenbank): alte Session nachträglich öffnen und Items zuteilen")
  end
  if NL.CanSetRights() then say("/nex rechte                   - Berechtigungen: wer darf was (Rollen, einzelne Spieler, Loot Council)") end
end

-- 0.23.1: Item-Tooltip - "NexLoot: zuletzt an <Name> (Datum, Wahl)" und wie oft das Item schon vergeben wurde
function NL.ItemIdOf(tt, data)
  local id = data and tonumber(data.id)
  if id then return id end
  if not (tt and tt.GetItem) then return nil end
  local _, link = tt:GetItem() -- (0.40.1: vorher "a and b and f()" - davon kommt nur der erste Wert an, link war immer leer)
  return link and tonumber(string.match(link, "item:(%d+)")) or nil
end
function NL.AddItemHistory(tt, data)
  if not (tt and tt.AddLine and NexLootDB and type(NexLootDB.history) == "table") then return end
  local id = NL.ItemIdOf(tt, data)
  if not id or id == 0 then return end
  local last, n = nil, 0
  for _, h in ipairs(NexLootDB.history) do
    if h.id == id and not NL.IsCoinKey(h.key) then
      n = n + 1
      if not last or (h.t or 0) >= (last.t or 0) then last = h end
    end
  end
  if last then
    tt:AddLine(T("|cff66ccffNexLoot:|r zuletzt an %s |cff999999(%s, %s)|r", NL.ColorName(last.name or "?"), date("%d.%m.%y", last.t or 0), KeyText(last.key)), 1, 1, 1)
    if n > 1 then tt:AddLine(T("|cff999999schon %dx vergeben|r", n)) end
  end
  local pr = NL.AddItemPrio and NL.AddItemPrio(tt, id) -- 0.50: wer es auf der Prio-Liste hat
  if (last or pr) and tt.Show then tt:Show() end
end
do
  if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt, data) NL.AddItemHistory(tt, data) end)
  else
    for _, tt in ipairs({ GameTooltip, ItemRefTooltip }) do
      if tt and tt.HookScript then tt:HookScript("OnTooltipSetItem", function(self) NL.AddItemHistory(self) end) end
    end
  end
end

-- 0.23: Minimap-Knopf (Linksklick: Abstimmung bzw. Vergabe, Rechtsklick: Datenbank, ziehen: verschieben)
function NL.MiniCfg()
  if not NexLootDB then return {} end
  if type(NexLootDB.minimap) ~= "table" then NexLootDB.minimap = {} end
  return NexLootDB.minimap
end
function NL.MinimapShown() return NexLootDB ~= nil and NL.MiniCfg().hide ~= true end
do
  local b = Minimap and CreateFrame("Button", "NexLootMinimapButton", Minimap)
  NL.mmBtn = b
  if b then
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    if b.RegisterForDrag then b:RegisterForDrag("LeftButton") end
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    -- Ersatz, falls das Logo (neue Datei) erst nach einem Neustart des Spiels geladen wird: dunkler Kreis + "N"
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    b.bg:SetSize(26, 26)
    b.bg:SetPoint("CENTER")
    b.txt = b:CreateFontString(nil, "BORDER", "GameFontNormalLarge")
    b.txt:SetPoint("CENTER", 0, 1)
    b.txt:SetText("N")
    b.icon = b:CreateTexture(nil, "ARTWORK") -- das Logo (goldener Ring, "N") fuellt den ganzen Knopf
    b.icon:SetTexture("Interface\\AddOns\\NexLoot\\NexLoot-Icon")
    b.icon:SetAllPoints()
    b:SetScript("OnMouseDown", function() b.icon:SetVertexColor(0.75, 0.75, 0.75) end)
    b:SetScript("OnMouseUp", function() b.icon:SetVertexColor(1, 1, 1) end)
    function NL.PlaceMinimapButton()
      if b:GetParent() ~= Minimap then return end -- (0.37.2: ein Knopf-Sammler hat ihn in seine Leiste genommen)
      local a = math.rad(tonumber(NL.MiniCfg().pos) or 205)
      local r = ((Minimap:GetWidth() or 140) / 2) + 5
      b:ClearAllPoints()
      b:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
    end
    function NL.ShowMinimapButton(show)
      if NexLootDB then NL.MiniCfg().hide = (not show) or nil end
      if show then -- (0.37.2: Show/Hide statt SetShown - darauf achten Knopf-Sammler wie EllesmereUI)
        NL.PlaceMinimapButton()
        b:Show()
      else
        b:Hide()
      end
    end
    b:SetScript("OnClick", function(_, button)
      GameTooltip:Hide()
      if button == "RightButton" then NL.Toggle(dbf) return end
      if #VoteItems() > 0 then vote:SetShown(not vote:IsShown()) else NL.ToggleMain(frame) end
    end)
    b:SetScript("OnDragStart", function(self)
      if self:GetParent() ~= Minimap then return end -- (in der Leiste eines Knopf-Sammlers: der ordnet)
      self:SetScript("OnUpdate", function()
        local mx, my = Minimap:GetCenter()
        local px, py = GetCursorPosition()
        local sc = Minimap:GetEffectiveScale() or 1
        if not (mx and px) then return end
        NL.MiniCfg().pos = math.floor(math.deg(math.atan2(py / sc - my, px / sc - mx)) + 0.5) % 360
        NL.PlaceMinimapButton()
      end)
    end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    b:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_LEFT")
      GameTooltip:SetText("NexLoot")
      GameTooltip:AddLine(T((#VoteItems() > 0) and "Linksklick: Abstimmung" or "Linksklick: Vergabe"), 1, 1, 1)
      GameTooltip:AddLine(T("Rechtsklick: Datenbank"), 1, 1, 1)
      GameTooltip:AddLine(T("Ziehen: verschieben (aus: /nex minimap)"), 0.6, 0.6, 0.6)
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:Hide()
  else
    function NL.ShowMinimapButton() end
  end
end

---------------------------------------------------------------
-- 0.52: /nex code 123456 - der Code aus der Webapp („Das bin ich“) bestaetigt, dass dieser Charakter zum Discord-Konto
-- gehoert. Er geht ueber die Gilde an die Offiziere: Wer auf dem PC die Companion-App hat, merkt ihn sich
-- (NexLootDB.linkCodes, 7 Tage), die App bringt ihn beim naechsten Abgleich in die Webapp. Den Absender einer
-- Addon-Nachricht setzt der Server - einen Code fuer einen fremden Charakter kann so niemand schicken.
---------------------------------------------------------------
function NL.CompanionHere()
  if not NexLootDB then return false end
  local seen = math.max(tonumber(NL.webChecked) or 0, tonumber(NexLootDB.webSeenAt) or 0)
  return seen > 0 and (time() - seen) <= 14 * 86400
end
function NL.PruneLinkCodes()
  local lc = NexLootDB and NexLootDB.linkCodes
  if type(lc) ~= "table" then if NexLootDB then NexLootDB.linkCodes = nil end return end
  local now = time()
  for n, e in pairs(lc) do
    if type(n) ~= "string" or type(e) ~= "table" or not tonumber(e.t) or now - tonumber(e.t) > 7 * 86400 then lc[n] = nil end
  end
  if next(lc) == nil then NexLootDB.linkCodes = nil end
end
NL.SLASH.code = function(rest)
  local code = (rest or ""):gsub("[%s%-]", "")
  if not code:match("^%d%d%d%d%d%d$") then
    say("Benutzung: /nex code 123456 - den Code zeigt dir die Webapp unter „Meine Charaktere“, nachdem du „Das bin ich“ geklickt hast.")
    return
  end
  if not (IsInGuild and IsInGuild()) then say("Du bist in keiner Gilde - der Code geht an die Offiziere deiner Gilde.") return end
  NL.codeSent = { code = code, ok = false }
  Send("LC\t" .. code, false, "GUILD")
  say("Code gesendet - einen Moment …")
  C_Timer.After(8, function()
    local w = NL.codeSent
    if w and not w.ok and w.code == code then
      say("Gerade ist kein Offizier mit Companion-App online. Versuch es später noch einmal - oder ein Offizier gibt dich in der Webapp frei (Verwaltung).")
    end
  end)
end
NL.GUILD_MSG.LC = function(who, mine, _, a)
  local code = tostring(a or "")
  if not code:match("^%d%d%d%d%d%d$") or not NL.CompanionHere() then return end
  NL.PruneLinkCodes()
  NexLootDB.linkCodes = NexLootDB.linkCodes or {}
  NexLootDB.linkCodes[who] = { c = code, t = time() }
  Send("LCOK\t" .. who, true, "GUILD")
  if not mine then say(T("Code von %s für die Webapp gemerkt - die Companion-App bringt ihn nach deinem nächsten /reload oder Logout hin.", who)) end
end
NL.GUILD_MSG.LCOK = function(who, mine, _, a)
  if not a or Canon(a) ~= ME then return end
  local w = NL.codeSent
  if not w or w.ok then return end
  w.ok = true
  if mine then
    say("Code gemerkt - deine Companion-App bringt ihn nach dem nächsten /reload oder Logout in die Webapp.")
  else
    say(T("Code ist bei %s angekommen. Bestätigt wird, sobald dessen Companion-App abgleicht (nach seinem nächsten /reload oder Logout). In der Webapp siehst du es unter „Meine Charaktere“.", who))
  end
end

SLASH_NEXLOOT1 = "/nex"
SLASH_NEXLOOT2 = "/nexloot"
-- 0.30: Befehle aus anderen Dateien (z. B. /nex setup in RaidSetup.lua): NL.SLASH[befehl] = function(rest).
-- (Neue Befehle am besten hier eintragen: die Funktion unten ist fast an der Grenze von 256 Konstanten.)
NL.SLASH = NL.SLASH or {}
SlashCmdList["NEXLOOT"] = function(input)
  local cmd, rest = (input or ""):match("^(%S*)%s*(.-)$")
  cmd = cmd:lower()
  local ext = NL.SLASH[cmd]
  if ext then ext(rest) return end

  if cmd == "" then
    if #VoteItems() > 0 then
      vote:SetShown(not vote:IsShown())
    else
      NL.ToggleMain(frame)
    end

  elseif cmd == "db" then
    NL.Toggle(dbf)

  elseif cmd == "add" then
    local any = false
    for id in rest:gmatch("item:(%d+)") do
      if HostAddItem(tonumber(id)) then any = true end
    end
    if not any and tonumber(rest) then any = HostAddItem(tonumber(rest)) end
    if not any then say("Kein gültiges Item. Beispiel: /nex add [Item-Link]") end

  elseif cmd == "clear" then
    NL.EndSession()

  elseif cmd == "loot" then
    local a = rest:lower()
    if a == "aus" or a == "off" then -- 0.55: nur noch ausschalten (einschalten: ueber die Raid-Frage)
      if not NL.LootRights() then return end
      local was = NL.LootCfg().on
      NL.LootCfg().on = false
      if was then NL.LootOffRestore() end
      say("NexLoot |cffff6060aus|r - Gruppenplündern bleibt, bis jemand bei der Raid-Frage „Ja“ sagt.")
      if NL.RefreshLootWin then NL.RefreshLootWin() end
      Refresh()
      if NL.ConsUseSync then NL.ConsUseSync() end -- 0.58.0: dem Raid sagen (keine Consumables-Aufzeichnung mehr)
    elseif a == "warum" or a == "why" then -- 0.54: warum NexLoot beim Betreten eines Raids (nicht) fragt
      say("Raid-Frage:")
      for _, l in ipairs(NL.RaidAskWhy()) do say("  " .. l) end
    elseif a == "fragen" or a == "frage" or a == "ask" or a == "an" or a == "on" or a == "ein" then -- 0.53: Raid-Frage jetzt
      NL.RaidAskNow() -- (0.55: auch "an" - eingeschaltet wird nur ueber die Frage)
    else
      NL.Toggle(NL.lootWin)
    end

  elseif cmd == "entzauberer" or cmd == "de" or cmd == "disenchanter" or cmd == "dis" then
    NL.SetDE(rest)

  elseif cmd == "version" or cmd == "versions" or cmd == "versionen" then
    NL.Toggle(NL.versionWin)

  elseif cmd == "test" then
    StartTest()

  elseif cmd == "übernehmen" or cmd == "uebernehmen" or cmd == "Übernehmen" or cmd == "takeover" then
    NL.AskTakeOver()

  elseif cmd == "sprache" or cmd == "language" or cmd == "lang" then -- 0.27
    local l = strlower(rest or "")
    if l == "en" or l == "english" or l == "englisch" then NL.SetLang("en")
    elseif l == "de" or l == "deutsch" or l == "german" then NL.SetLang("de")
    else say(T("Sprache: /nex sprache en (Englisch) oder /nex sprache de (Deutsch)")) end

  elseif cmd == "groesse" or cmd == "größe" or cmd == "size" or cmd == "scale" then
    local pct = tonumber(rest:match("(%d+)"))
    NL.SetAllScales((pct or 100) / 100)
    say(T("Alle NexLoot-Fenster: %d %% (100 %% = genau wie die Spiel-Oberfläche). Einzeln: Strg + Mausrad oder die Ecke ziehen.",
      math.floor(NL.Scale(NL.main) * 100 + 0.5)))

  elseif cmd == "wipe" or cmd == "löschen" or cmd == "loeschen" or cmd == "delete" then
    if not RequireOfficer() then return end
    if cmd ~= "wipe" and rest ~= "" then -- /nex loeschen Name: Spieler komplett loeschen
      local n, err = ResolveName(rest)
      if not n then say(err) return end
      NL.AskDeletePlayer(n)
      return
    end
    if not NL.optWin:IsShown() then NL.Toggle(NL.optWin) end

  elseif cmd == "minimap" then
    NL.ShowMinimapButton(not NL.MinimapShown())
    say(NL.MinimapShown() and "Minimap-Knopf an." or "Minimap-Knopf aus (wieder an: /nex minimap).")
    if NL.RefreshOptions then NL.RefreshOptions() end

  elseif cmd == "optionen" or cmd == "options" or cmd == "einstellungen" or cmd == "settings" or cmd == "farbe" or cmd == "color" then
    if (cmd == "farbe" or cmd == "color") and rest ~= "" then
      for _, t in ipairs(NL.THEMES) do
        if strlower(t.label):find(strlower(rest), 1, true) == 1 or strlower(T(t.label)):find(strlower(rest), 1, true) == 1 or t.key == strlower(rest) then NL.SetTheme(t.key) return end
      end
    end
    NL.Toggle(NL.optWin)

  elseif cmd == "rolle" or cmd == "role" then -- 0.29; 0.56.1: kommt aus dem Spec, nicht mehr einstellbar
    if rest ~= "" then say("Einstellen geht nicht mehr - NexLoot nimmt die Rolle aus deinem Spec (Talentbaum mit den meisten Punkten).") end
    say(T("Deine Rolle im Raid: %s (aus: %s).", NL.RoleText(NL.MyRole()), NL.MyRoleSource()))

  elseif cmd == "willkommen" or cmd == "welcome" then -- 0.29
    if not RequireOfficer() then return end
    local r = rest:lower()
    if r == "an" or r == "on" or r == "aus" or r == "off" then
      NL.WelcomeCfg().on = (r == "an" or r == "on") or nil
      say(NL.WelcomeOn() and "Willkommensnachricht an: Neue Mitglieder bekommen sie einmal (von dir oder einem anderen Offizier)." or "Willkommensnachricht aus.")
      if NL.RefreshOptions then NL.RefreshOptions() end
    else
      NL.ShowWelcome()
    end

  elseif cmd == "gilde" or cmd == "guild" then -- 0.29
    say(NL.RosterStatus())


  elseif cmd == "trades" then
    PrunePendingTrades()
    if rest:lower() == "clear" then
      wipe(PendingTrades())
      say("Liste der offenen Übergaben geleert.")
      Refresh()
      return
    end
    NL.Toggle(NL.tradesWin)

  elseif cmd == "prio" or cmd == "wishlist" or cmd == "wunschliste" or cmd == "wl" then -- 0.50: Wunschliste (0.50.1: neuer Name)
    NL.ShowPage(NL.prioWin)

  elseif cmd == "sessions" or cmd == "session" then
    NL.ShowDB("sess")

  elseif cmd == "rechte" or cmd == "perms" or cmd == "rights" then
    NL.Toggle(NL.rightsWin)

  elseif cmd == "sync" then
    if not RequireOfficer() then return end
    NexLootDB.rev = NexLootDB.rev + 1
    seenRev = math.max(seenRev, NexLootDB.rev)
    FullSync(true)
    say("Datenbank wird an alle gesendet.")

  elseif cmd == "officers" then
    local names = {}
    for n in pairs(officers) do names[#names + 1] = n end
    table.sort(names)
    if not RESTRICT_TO_OFFICERS then
      say("Rangprüfung ist ausgeschaltet, jeder Host darf die Historie ändern.")
    else
      local list = (#names > 0) and table.concat(names, ", ") or T("noch keine Daten (Gildenliste lädt)")
      say(T("Berechtigt (Verwaltung): %s  - einstellen mit /nex rechte", list))
      if #ALWAYS_ALLOWED > 0 then say(T("Immer berechtigt (egal welcher Rang): %s", table.concat(ALWAYS_ALLOWED, ", "))) end
      say(CanEditDB(ME) and "Du darfst die Historie ändern." or "Du darfst die Historie NICHT ändern.")
    end

  elseif cmd == "discord" then -- 0.26.1: entfernt, die Companion-App postet die Raids nach Discord
    say("Den Discord-Modus gibt es nicht mehr: Die Companion-App postet die Raids jetzt selbst nach Discord.")

  elseif cmd == "decay" or cmd == "coins" then -- 0.50: keine Nex-Coins mehr
    say("Nex-Coins gibt es seit NexLoot 0.50 nicht mehr - die Stände bleiben gespeichert. Gelootet wird jetzt mit dem Loot Council.")

  elseif cmd == "history" or cmd == "hist" then
    local sub, arg = rest:match("^(%S*)%s*(.-)$")
    sub = sub:lower()

    if sub == "" then
      dbTab = "hist"
      dbf:Show()
      RefreshDB()

    elseif sub == "add" then
      if not RequireOfficer() then return end
      local raw, tail = arg:match("^([^%d|]-)%s+([%d|].*)$")
      if not raw then say("Benutzung: /nex history add Anna Smith [Item]") return end
      local name, err = ResolveName(raw)
      if not name then say(err) return end
      local id = tonumber(tail:match("item:(%d+)")) or tonumber(tail:match("^(%d+)"))
      if not id then say("Item fehlt. Beispiel: /nex history add Anna Smith [Item]") return end
      Commit({ format("H,%d,%s,%d,%d,%s", time(), name, id, 0, "MAN") }) -- 0.50: ohne Coins
      say(T("Nachgetragen: %s - Item %d.", name, id))

    elseif sub == "del" or sub == "delete" then
      if not RequireOfficer() then return end
      local i = tonumber(arg:match("^#?(%d+)"))
      if not i or not NexLootDB.history[i] then say("Eintrag nicht gefunden. Nummern stehen in der Historie (#).") return end
      Commit({ NL.HistRemOp(i) })
      say(T("Eintrag #%d gelöscht.", i))

    else
      Help()
    end

  else
    Help()
  end
end
