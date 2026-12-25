-- NexLoot: Optionen (Zahnrad): Farbschema, Fenstergroessen, Auto-Einladung, Wipe
-- (Teil der NexLoot-Dateien, Reihenfolge in NexLoot.toc. Gemeinsame Umgebung: siehe NexLoot.lua)
local _, ns = ...
setfenv(1, ns.E)
local pairs, ipairs, type, tostring, table, strtrim, wipe = pairs, ipairs, type, tostring, table, strtrim, wipe

-- 0.18: Optionen: Farbschema, Fenstergroessen ... (0.28: Seite im Hauptfenster, zwei Spalten wie im Entwurf:
-- links Allgemein + Gilde, rechts fuer Gildenmeister und Offiziere Loot (Pluendermeister) und Daten loeschen)
do
  local w, u, C = NL.Page("NexLootOptionsFrame", "opt"), {}, NL.C
  NL.optWin, NL.optUI = w, u
  local LX, RX, CW = 16, 392, 342 -- linke / rechte Spalte, Breite
  function u.Sec(parent, x, y, text) -- Abschnitt (kleine Grossbuchstaben)
    local fs = NL.Label(parent, "GameFontNormalSmall", text, "TOPLEFT", x, y)
    NL.SetTC(fs, C.faint)
    local ln = NL.Tint(parent:CreateTexture(nil, "ARTWORK"), C.line)
    ln:SetPoint("TOPLEFT", x, y - 13)
    ln:SetSize(CW, 1)
    return fs
  end
  function u.Row(parent, x, y, title, desc) -- Zeile: Titel + Beschreibung links, Knopf rechts (u.Ctl)
    local t = NL.Label(parent, "GameFontHighlight", title, "TOPLEFT", x, y)
    local d = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    d:SetPoint("TOPLEFT", x, y - 16)
    d:SetWidth(CW - 160)
    d:SetJustifyH("LEFT")
    NL.SetTC(d, C.dim)
    NL.SetT(d, desc)
    return t, d
  end
  function u.Ctl(b, x, y) b:SetPoint("TOPRIGHT", b:GetParent(), "TOPLEFT", x + CW, y - 6) return b end

  u.Sec(w, LX, -16, "ALLGEMEIN")
  u.Row(w, LX, -36, "Sprache", "Nur für dich; gespeicherte Daten bleiben gleich.")
  -- 0.27: Sprache (Deutsch / Englisch) - nur fuer dich; gespeicherte Daten bleiben gleich
  u.langEN = u.Ctl(FlatButton(w, "English", 70, 20), LX, -36)
  u.langEN:SetScript("OnClick", function() NL.SetLang("en") end)
  u.langDE = FlatButton(w, "Deutsch", 70, 20)
  u.langDE:SetPoint("RIGHT", u.langEN, "LEFT", 1, 0)
  u.langDE:SetScript("OnClick", function() NL.SetLang("de") end)
  u.Row(w, LX, -84, "Farbschema", "Färbt alle NexLoot-Fenster ein.")
  u.theme = u.Ctl(FlatButton(w, "", 150, 20), LX, -84)
  u.theme.label:SetWidth(140)
  u.theme:SetScript("OnClick", function()
    local cur, entries = NL.Theme(), {}
    for _, t in ipairs(NL.THEMES) do entries[#entries + 1] = { text = NL.ThemeLabel(t), value = t.key, active = t == cur } end
    NL.Dropdown(u.theme, entries, function(v) NL.SetTheme(v) end, { width = 180 })
  end)
  u.Row(w, LX, -132, "Fenstergröße", "Strg + Mausrad oder die Ecke unten rechts ziehen.")
  u.reset = u.Ctl(FlatButton(w, "Alle Fenster auf 100 %", 150, 20), LX, -132)
  u.reset:SetScript("OnClick", function()
    NL.SetAllScales(1)
    say("Alle NexLoot-Fenster: 100 % (wie die Spiel-Oberfläche).")
  end)
  -- 0.23: Minimap-Knopf an/aus
  u.Row(w, LX, -180, "Knopf an der Minimap", "Verschieben: den Knopf mit der Maus ziehen.")
  u.mm = u.Ctl(FlatButton(w, "an", 44, 20), LX, -180)
  u.mm:SetScript("OnClick", function() NL.ShowMinimapButton(not NL.MinimapShown()); NL.RefreshOptions() end)
  u.mm:Tip("ANCHOR_RIGHT", function() return "NexLoot-Knopf an der Minimap ein/aus", "Verschieben: den Knopf mit der Maus ziehen." end)
  -- 0.29: Rolle im Raid (fuer die Gildenuebersicht in der Webapp); 0.56.1: kommt aus dem Spec, nicht mehr einstellbar
  u.Row(w, LX, -228, "Meine Rolle im Raid", "Kommt aus deinem Spec (Talentbaum mit den meisten Punkten).")
  u.roText = w:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  u.Ctl(u.roText, LX, -228 + 3)
  u.roText:SetJustifyH("RIGHT")
  u.roSrc = w:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  u.roSrc:SetPoint("TOPRIGHT", u.roText, "BOTTOMRIGHT", 0, -2)
  u.roSrc:SetWidth(150)
  u.roSrc:SetJustifyH("RIGHT")
  u.roSrc:SetWordWrap(false)
  NL.SetTC(u.roSrc, C.dim)
  -- 0.38: Auto-Einladung (nur fuer dich): wer dir das Stichwort fluestert, bekommt eine Einladung
  u.Row(w, LX, -276, "Auto-Einladung", "Wer dir das Stichwort flüstert, wird eingeladen.")
  u.aiOn = u.Ctl(FlatButton(w, "aus", 44, 20), LX, -276)
  u.aiOn:SetScript("OnClick", function()
    local cfg = NL.AICfg()
    cfg.on = (not cfg.on) or nil
    say(NL.AIStatus())
    if cfg.on and not cfg.seen then -- beim ersten Einschalten: Stichwort und Einstellungen zeigen
      cfg.seen = true
      NL.ShowAutoInvite()
    end
    NL.RefreshAI()
  end)
  u.aiOn.tipKeep = true -- (0.61.2: Stand)
  u.aiOn:Tip("ANCHOR_RIGHT", function() return "Auto-Einladung an/aus", NL.AIStatus() end)
  u.aiSet = FlatButton(w, "", 112, 20)
  u.aiSet:SetPoint("RIGHT", u.aiOn, "LEFT", 1, 0)
  u.aiSet.label:SetWidth(104)
  u.aiSet.label:SetWordWrap(false)
  u.aiSet:SetScript("OnClick", function() NL.ShowAutoInvite() end)
  u.aiSet:Tip("ANCHOR_RIGHT", function() return "Auto-Einladung einstellen", "Stichwort, wer eingeladen wird, Schlachtzug." end)

  u.Sec(w, LX, -330, "GILDE · GILT FÜR ALLE")
  -- 0.26: Berechtigungen (vorher Knopf im Datenbank-Fenster)
  u.Row(w, LX, -350, "Berechtigungen", "Rollen für Gildenränge und einzelne Spieler.")
  u.rt = u.Ctl(FlatButton(w, "Wer darf was ...", 150, 20), LX, -350)
  u.rt:SetScript("OnClick", function() NL.Toggle(NL.rightsWin, w) end)
  -- 0.25: Namen und Farben der Auswahl beim Loot (gilt fuer alle)
  u.Row(w, LX, -398, "Loot-Auswahl", "Namen und Farben der Stufen, Extra DMG an/aus.")
  u.ch = u.Ctl(FlatButton(w, "Namen + Farben ...", 150, 20), LX, -398)
  u.ch:SetScript("OnClick", function() NL.Toggle(NL.choiceWin, w) end)
  u.gNote = w:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall") -- (0.38: rechts in der Abschnittszeile)
  u.gNote:SetPoint("TOPRIGHT", w, "TOPLEFT", LX + CW, -330)
  u.gNote:SetJustifyH("RIGHT")
  NL.SetT(u.gNote, "NexLoot verteilt Änderungen")
  -- 0.29: Willkommensnachricht (nur Offiziere, gilt nur fuer dich)
  u.welc = CreateFrame("Frame", nil, w)
  u.welc:SetAllPoints()
  u.welc:Hide()
  u.Row(u.welc, LX, -446, "Willkommensnachricht", "Neue Mitglieder einmal anflüstern (von dir aus).")
  u.wcOn = u.Ctl(FlatButton(u.welc, "aus", 44, 20), LX, -446)
  u.wcOn:SetScript("OnClick", function()
    local cfg = NL.WelcomeCfg()
    cfg.on = (not cfg.on) or nil
    if cfg.on then
      say("Willkommensnachricht an: Neue Mitglieder bekommen sie einmal (von dir oder einem anderen Offizier).")
      if not cfg.discord and not cfg.web then NL.ShowWelcome() end -- Links noch eintragen
    else
      say("Willkommensnachricht aus.")
    end
    NL.RefreshOptions()
  end)
  u.wcEdit = FlatButton(u.welc, "Text ...", 70, 20)
  u.wcEdit:SetPoint("RIGHT", u.wcOn, "LEFT", 1, 0)
  u.wcEdit:SetScript("OnClick", function() NL.ShowWelcome() end)

  -- 0.56.8: Consumables - nur fuer dich (alle): Erinnerung im Raid (Minuten = "Laeuft bald ab" der Pflichtliste), beim
  -- Bereitschaftscheck zeigen. Rechte Spalte: bei Offizieren unter "Loot", sonst oben (Loot und Wipe sehen nur Offiziere)
  u.cons = CreateFrame("Frame", nil, w)
  u.cons:SetSize(10, 10)
  local K = u.cons
  u.Sec(K, RX, -96, "CONSUMABLES · NUR FÜR DICH")
  u.Row(K, RX, -116, "Erinnerung im Raid", "Wenn dein Buff bald abläuft.")
  u.crOn = u.Ctl(FlatButton(K, "an", 44, 20), RX, -116)
  u.crOn:SetScript("OnClick", function()
    local db = NL.ConsDB()
    if db then if db.rem == false then db.rem = nil else db.rem = false end end
    NL.RefreshOptions()
  end)
  u.crOn:Tip("ANCHOR_RIGHT", function() return "Erinnerung im Raid an/aus",
    "In einer Schlachtzug-Instanz, außerhalb des Kampfes: Hinweis in der Mitte des Bildschirms und im Chat, wenn ein Pflicht-Buff (Fläschchen, Elixier, Essen, Waffe) weniger als die eingestellten Minuten hat - oder fehlt, nachdem er drin war (z. B. nach dem Tod). Je Buff einmal." end)
  u.crMinL = K:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  u.crMinL:SetPoint("RIGHT", u.crOn, "LEFT", -8, 0)
  NL.SetT(u.crMinL, "Min.")
  u.crMin = NL.EditBox(K, 30, 20, "GameFontHighlightSmall", 2)
  u.crMin:SetNumeric(true)
  u.crMin:SetPoint("RIGHT", u.crMinL, "LEFT", -5, 0)
  local function SaveMin(self)
    local db, v = NL.ConsDB(), tonumber(self:GetText())
    if db and v then db.warn = math.max(0, math.min(60, v)) end -- (wie „Läuft bald ab“ in der Pflichtliste)
    if NL.RefreshCons then NL.RefreshCons() end
  end
  u.crMin:SetScript("OnEnterPressed", function(self) SaveMin(self); self:ClearFocus(); NL.RefreshOptions() end)
  u.crMin:SetScript("OnEditFocusLost", SaveMin)
  u.Row(K, RX, -164, "Beim Bereitschaftscheck", "Fenster: was fehlt - ein Klick nimmt es.")
  u.rcOn = u.Ctl(FlatButton(K, "an", 44, 20), RX, -164)
  u.rcOn:SetScript("OnClick", function()
    local db = NL.ConsDB()
    if db then if db.rcme == false then db.rcme = nil else db.rcme = false end end
    NL.RefreshOptions()
  end)
  u.crSrc = K:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall") -- 0.56.9: woher deine Pflichtliste kommt
  u.crSrc:SetPoint("TOPLEFT", RX, -206)
  u.crSrc:SetWidth(CW)
  u.crSrc:SetJustifyH("LEFT")
  NL.SetTC(u.crSrc, C.faint)
  u.rcOn:Tip("ANCHOR_RIGHT", function() return "Beim Bereitschaftscheck an/aus",
    "Bei jedem Bereitschaftscheck im Raid: ein Fenster mit dem, was dir laut Pflichtliste fehlt oder bald abläuft. Ein Klick nimmt das Item aus deiner Tasche (im Kampf gesperrt). Liste oder Leiste: Knopf oben im Fenster. Von Hand: /nex check. Ist alles drin, kommt nichts." end)

  -- rechte Spalte: nur Gildenmeister und Offiziere
  u.right = CreateFrame("Frame", nil, w)
  u.right:SetAllPoints()
  u.right:Hide()
  local R = u.right
  -- 0.17: Loot (Pluendermeister) - die wichtigsten Schalter; alles Weitere im Fenster "Loot-Einstellungen"
  u.Sec(R, RX, -16, "LOOT · NUR ALS PLÜNDERMEISTER")
  -- 0.55: alles Weitere nur im Fenster "Loot-Einstellungen" (gilt erst nach "Ja" bei der Raid-Frage)
  u.Row(R, RX, -36, "Loot-Einstellungen", "Gelten nur nach „Ja“ zur Raid-Frage.")
  u.lMore = u.Ctl(FlatButton(R, "Loot-Einstellungen ...", 150, 20), RX, -36)
  u.lMore:SetScript("OnClick", function() NL.Toggle(NL.lootWin, NL.main) end)

  -- 0.20: Daten loeschen (Wipe) - nur Gildenmeister und Offiziere, mit Passwort
  u.wipe = CreateFrame("Frame", nil, R)
  u.wipe:SetAllPoints()
  u.wsel, u.wrange = {}, "all"
  function u.WText(x, y, font, width)
    local f = u.wipe:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    f:SetPoint("TOPLEFT", x, y)
    if width then f:SetWidth(width); f:SetJustifyH("LEFT") end
    return f
  end
  u.wHead = u.Sec(u.wipe, RX, -244, "DATEN LÖSCHEN (WIPE)")
  u.wSub = u.WText(RX + 140, -244, "GameFontDisableSmall")
  NL.SetT(u.wSub, "nur Gildenmeister und Offiziere")
  NL.SetT(u.WText(RX, -270), "Was:")
  u.wBtns = {}
  for i, x in ipairs({ { "H", "Historie" }, { "S", "Sessions" } }) do -- (0.56.6: ohne Coins - gibt es seit 0.50 nicht mehr)
    local b = FlatButton(u.wipe, x[2], 80, 22)
    b:SetPoint("TOPLEFT", RX + 80 + (i - 1) * 86, -266)
    b.wKey = x[1]
    b:SetScript("OnClick", function(self)
      u.wsel[self.wKey] = (not u.wsel[self.wKey]) or nil
      NL.RefreshOptions()
    end)
    u.wBtns[x[1]] = b
  end
  NL.SetT(u.WText(RX, -302), "Zeitraum:")
  u.wRange = FlatButton(u.wipe, "", CW - 80, 22)
  u.wRange:SetPoint("TOPLEFT", RX + 80, -298)
  u.wRange.label:SetWidth(CW - 90)
  u.wRange:SetScript("OnClick", function()
    local entries = {}
    for _, x in ipairs(NL.WIPE_RANGES) do entries[#entries + 1] = { text = x[2], value = x[1], active = x[1] == u.wrange } end
    NL.Dropdown(u.wRange, entries, function(v) u.wrange = v; NL.RefreshOptions() end, { width = CW - 80 })
  end)
  u.wInfo = u.WText(RX, -334, "GameFontHighlightSmall", CW)
  NL.SetT(u.WText(RX, -410), "Passwort:")
  u.wPw = NL.EditBox(u.wipe, 150, 22, "GameFontHighlight", 40)
  u.wPw:SetPoint("TOPLEFT", RX + 80, -406)
  if u.wPw.SetPassword then u.wPw:SetPassword(true) end -- Eingabe als Sternchen
  u.wGo = FlatButton(u.wipe, "Löschen", 96, 22)
  u.wGo:SetPoint("TOPLEFT", RX + 238, -406)
  u.wGo.danger = true
  u.wGo:Paint()
  u.wErr = u.WText(RX, -436, "GameFontHighlightSmall", CW)
  function u.Go()
    u.wErr:SetText("")
    if not CanEditDB(ME) then return end
    local what = {}
    for k in pairs(u.wsel) do what[k] = true end
    local pw = strtrim(u.wPw:GetText() or "")
    u.wPw:SetText("")
    u.wPw:ClearFocus()
    if not (what.H or what.S) then u.wErr:SetText(T("|cffff6060Bitte auswählen: Historie und/oder Sessions.|r")) return end
    if NL.PwHash(pw) ~= NL.WipeHash() then u.wErr:SetText(T("|cffff6060Falsches Passwort.|r")) return end
    if TEST.on then u.wErr:SetText(T("|cffff6060Im Testmodus nicht möglich.|r")) return end
    if session.host then u.wErr:SetText(T("|cffff6060Erst die laufende Session beenden.|r")) return end
    local p = NL.WipePlan(what, u.wrange)
    if not p.any then u.wErr:SetText(T("|cffff6060Nichts zu löschen.|r")) return end
    NL.Confirm("wipe", T("Wirklich löschen?\n\n%s\n\nGilt für alle (wird an alle verteilt).\n|cffff6060Das kann man nicht rückgängig machen.|r", table.concat(p.lines, "\n")),
      function()
      local ok, msg = NL.DoWipe(what, u.wrange)
      if ok then
        wipe(u.wsel)
        u.wErr:SetText(T("|cff55ff55Gelöscht.|r"))
      else
        u.wErr:SetText("|cffff6060" .. tostring(msg) .. "|r")
      end
      NL.RefreshOptions()
    end, nil, "NexLoot - Daten löschen", { yes = "Ja, löschen", no = "Abbrechen", cancel = true })
  end
  u.wGo:SetScript("OnClick", u.Go)
  u.wPw:SetScript("OnEnterPressed", u.Go)
  -- 0.23: Gildenmeister legt das Wipe-Passwort fest
  u.wSet = FlatButton(u.wipe, "Wipe-Passwort ändern (Gildenmeister)", 240, 22)
  u.wSet:SetPoint("TOPLEFT", RX, -462)
  u.wSet:SetScript("OnClick", function() NL.ShowPwDialog() end)
  u.pw = Window("NexLootWipePwFrame", 320, 196, "NexLoot - Wipe-Passwort")
  u.pw:SetPoint("CENTER", 0, 80)
  u.pw:SetFrameStrata("FULLSCREEN_DIALOG")
  function u.PwBox(y)
    local e = NL.EditBox(u.pw, 170, 22, "GameFontHighlight", 40)
    e:SetPoint("TOPLEFT", 136, y)
    if e.SetPassword then e:SetPassword(true) end
    return e
  end
  u.pwL1 = NL.Label(u.pw, "GameFontNormal", "Neues Passwort:", "TOPLEFT", 14, -48)
  u.pw1 = u.PwBox(-44)
  u.pwL2 = NL.Label(u.pw, "GameFontNormal", "Noch einmal:", "TOPLEFT", 14, -80)
  u.pw2 = u.PwBox(-76)
  u.pwErr = u.pw:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  u.pwErr:SetPoint("TOPLEFT", 14, -108)
  u.pwErr:SetWidth(292)
  u.pwErr:SetJustifyH("LEFT")
  u.pwOk = FlatButton(u.pw, "Speichern", 100, 24)
  u.pwOk:SetPoint("BOTTOMRIGHT", -14, 12)
  u.pwOk.active = true
  u.pwOk:Paint()
  u.pwNo = FlatButton(u.pw, "Abbrechen", 90, 24)
  u.pwNo:SetPoint("RIGHT", u.pwOk, "LEFT", -6, 0)
  u.pwNo:SetScript("OnClick", function() u.pw:Hide() end)
  function u.PwSave()
    local a, b = u.pw1:GetText() or "", u.pw2:GetText() or ""
    if strtrim(a) ~= strtrim(b) then u.pwErr:SetText(T("|cffff6060Die beiden Eingaben sind verschieden.|r")) return end
    local ok, msg = NL.SetWipePassword(a)
    if not ok then u.pwErr:SetText("|cffff6060" .. tostring(msg) .. "|r") return end
    u.pw:Hide()
    say("Wipe-Passwort geändert - gilt für alle Offiziere.")
    NL.RefreshOptions()
  end
  u.pwOk:SetScript("OnClick", u.PwSave)
  u.pw2:SetScript("OnEnterPressed", u.PwSave)
  u.pw1:SetScript("OnEnterPressed", function() u.pw2:SetFocus() end)
  function NL.ShowPwDialog()
    if not NL.IsGM(ME) then say("Das Wipe-Passwort legt der Gildenmeister fest.") return end
    u.pw1:SetText("")
    u.pw2:SetText("")
    u.pwErr:SetText(T("Gilt für alle Offiziere, sobald sie den neuen Stand haben."))
    NL.ShowNextTo(u.pw, w)
    u.pw1:SetFocus()
  end
  function NL.RefreshOptions()
    if not w:IsShown() then return end
    u.theme:SetLabel(NL.ThemeLabel(NL.Theme()))
    local mmOn = NL.MinimapShown()
    u.mm:SetLabel(mmOn and "an" or "aus")
    u.mm:SetActive(mmOn)
    u.langDE:SetActive(NL.lang == "de")
    u.langEN:SetActive(NL.lang == "en")
    local ro = NL.MyRole() -- 0.56.1: aus dem Spec
    local rc = (ro == "T" and { 0.35, 0.65, 1 }) or (ro == "H" and { 0.30, 0.81, 0.42 }) or (ro == "D" and { 1, 0.39, 0.39 }) or C.dim
    u.roText:SetText(NL.RoleText(ro))
    u.roText:SetTextColor(rc[1], rc[2], rc[3])
    u.roSrc:SetText(NL.MyRoleSource())
    local ai, aic = NL.AIOn(), NL.AICfg() -- 0.38: Auto-Einladung
    u.aiOn:SetLabel(ai and "an" or "aus")
    u.aiOn:SetActive(ai)
    u.aiSet:SetLabel(aic.who == "all" and "„%s“ · alle ..." or "„%s“ · Gilde ...", NL.AIKwText())
    local off = CanEditDB(ME) and NexLootDB ~= nil
    local gm = off and NL.IsGM(ME)
    u.cons:ClearAllPoints() -- 0.56.8: Offiziere: unter "Loot", sonst oben in der rechten Spalte
    u.cons:SetPoint("TOPLEFT", w, "TOPLEFT", 0, off and 0 or 80)
    local cr, rcm, cdb = NL.ConsRemindOn(), NL.ConsRcMeOn(), NL.ConsDB()
    u.crOn:SetLabel(cr and "an" or "aus")
    u.crOn:SetActive(cr)
    u.rcOn:SetLabel(rcm and "an" or "aus")
    u.rcOn:SetActive(rcm)
    if not u.crMin:HasFocus() then u.crMin:SetText(tostring((cdb and cdb.warn) or 5)) end
    local mk = NL.ConsMyProfile and NL.ConsMyProfile()
    if mk and NL.CONS_PROF[mk] then
      local from, own = NL.ConsFromText(mk), select(2, NL.ConsReq(mk))
      u.crSrc:SetText(T("Pflichtliste %s: %s", NL.ConsProfName(mk),
        own and (from or T("geändert")) or (from and T("Vorlage (zurückgesetzt %s)", from)) or T("Vorlage aus wowsims Forever")))
    else
      u.crSrc:SetText("")
    end
    local qb = NL.ConsQuietBy and NL.ConsQuietBy() -- 0.56.15: Raidleitung hat die Hinweise ausgeschaltet
    if qb == ME then u.crSrc:SetText(T("Im Raid ausgeschaltet - von dir als Raidleiter (/nex cons raid an)"))
    elseif qb then u.crSrc:SetText(T("Im Raid ausgeschaltet von %s (Raidleitung)", qb:match("^[^-]+") or qb)) end
    u.right:SetShown(off)
    u.welc:SetShown(off)
    if not off then return end
    local wc = NL.WelcomeOn()
    u.wcOn:SetLabel(wc and "an" or "aus")
    u.wcOn:SetActive(wc)
    u.wSet:SetShown(gm)
    for _, x in ipairs(NL.WIPE_RANGES) do if x[1] == u.wrange then u.wRange:SetLabel(x[2]) end end
    for k, b in pairs(u.wBtns) do b:SetActive(u.wsel[k] == true) end
    local lines
    if u.wsel.H or u.wsel.S then
      lines = NL.WipePlan(u.wsel, u.wrange).lines
    else
      lines = { T("|cff888888Erst auswählen, was gelöscht werden soll.|r") }
    end
    local last = NL.Wipes()[#NL.Wipes()]
    if last then
      lines[#lines + 1] = T("|cff888888Zuletzt: %s von %s - %s|r", date("%d.%m.%y %H:%M", last.at), last.by or "?", NL.WipeDesc(last))
    end
    local wp = NexLootDB.wpw
    if type(wp) == "table" and wp.by then
      lines[#lines + 1] = T("|cff888888Passwort festgelegt von %s (%s)|r", wp.by, date("%d.%m.%y", wp.at or 0))
    end
    u.wInfo:SetText(table.concat(lines, "\n"))
  end
  w:SetScript("OnShow", function() u.wErr:SetText(""); NL.RefreshOptions() end)
end
-- 0.38: Fenster "Auto-Einladung" (Optionen -> Auto-Einladung -> „inv“ ...): Stichwort, wer, Schlachtzug
do
  local d = Window("NexLootAutoInviteFrame", 400, 300, "NexLoot - Auto-Einladung")
  d:SetPoint("CENTER", 0, 60)
  d:SetFrameStrata("FULLSCREEN_DIALOG")
  NL.aiWin = d
  local u = {}
  d.ui = u
  local function Small(font, x, y, width)
    local f = d:CreateFontString(nil, "OVERLAY", font)
    f:SetPoint("TOPLEFT", x, y)
    f:SetWidth(width)
    f:SetJustifyH("LEFT")
    return f
  end
  u.intro = Small("GameFontHighlightSmall", 14, -42, 372)
  NL.SetT(u.intro, "Flüstert dir jemand genau dieses Wort, lädt NexLoot ihn in deine Gruppe ein. Groß- und Kleinschreibung ist egal.")
  u.l1 = NL.Label(d, "GameFontNormal", "Stichwort:", "TOPLEFT", 14, -86)
  u.kw = NL.EditBox(d, 160, 22, "GameFontHighlight", 40)
  u.kw:SetPoint("TOPLEFT", 120, -82)
  u.kw:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  u.kw:SetScript("OnTextChanged", function(self, user)
    if user then NL.AICfg().kw = self:GetText() or ""; if NL.RefreshOptions then NL.RefreshOptions() end end
  end)
  u.kw:SetScript("OnEditFocusLost", function() NL.AIKwDone() end)
  u.hint = Small("GameFontDisableSmall", 120, -108, 266)
  NL.SetT(u.hint, "Mehrere mit Komma, z. B.: inv, +")
  u.l2 = NL.Label(d, "GameFontNormal", "Wer:", "TOPLEFT", 14, -138)
  u.wG = FlatButton(d, "Nur Gilde", 90, 22)
  u.wG:SetPoint("TOPLEFT", 120, -134)
  u.wA = FlatButton(d, "Alle", 70, 22)
  u.wA:SetPoint("LEFT", u.wG, "RIGHT", -1, 0)
  u.wG:SetScript("OnClick", function() NL.AICfg().who = nil; NL.RefreshAI() end)
  u.wA:SetScript("OnClick", function() NL.AICfg().who = "all"; NL.RefreshAI() end)
  u.wA:Tip("ANCHOR_RIGHT", function() return "Alle", "Auch Spieler, die nicht in der Gilde sind." end)
  u.l3 = NL.Label(d, "GameFontNormal", "Schlachtzug:", "TOPLEFT", 14, -176)
  u.raid = FlatButton(d, "an", 44, 22)
  u.raid:SetPoint("TOPLEFT", 120, -172)
  u.raid:SetScript("OnClick", function()
    local c = NL.AICfg()
    if c.raid == false then c.raid = nil else c.raid = false end
    NL.RefreshAI()
  end)
  u.rHint = Small("GameFontHighlightSmall", 172, -170, 214)
  NL.SetT(u.rHint, "Ist die Gruppe voll, macht NexLoot sie zum Schlachtzug (nie im Dungeon).")
  u.note = Small("GameFontDisableSmall", 14, -212, 372)
  NL.SetT(u.note, "Einladen kann nur der Gruppenleiter (im Raid auch Assistenten). Wer schon in deiner Gruppe ist, bekommt keine Einladung.")
  u.on = FlatButton(d, "aus", 44, 24)
  u.on:SetPoint("BOTTOMLEFT", 14, 12)
  u.on:SetScript("OnClick", function()
    local c = NL.AICfg()
    c.on, c.seen = (not c.on) or nil, true
    NL.AIKwDone()
    say(NL.AIStatus())
    NL.RefreshAI()
  end)
  u.onL = NL.Label(d, "GameFontHighlight", "Auto-Einladung", "LEFT", u.on, "RIGHT", 8, 0)
  u.ok = FlatButton(d, "Fertig", 100, 24)
  u.ok:SetPoint("BOTTOMRIGHT", -14, 12)
  u.ok.active = true
  u.ok:Paint()
  u.ok:SetScript("OnClick", function() d:Hide() end)
  d:HookScript("OnHide", function() NL.AIKwDone() end)
  -- Stichwort fertig eingegeben: aufraeumen ("inv" = Standard, nicht speichern)
  function NL.AIKwDone()
    local c = NL.AICfg()
    local k = strtrim(tostring(c.kw or ""))
    if k == "" or k:lower() == NL.AI_KW then c.kw = nil else c.kw = k end
    if d:IsShown() and not u.kw:HasFocus() then u.kw:SetText(c.kw or NL.AI_KW) end
    if NL.RefreshOptions then NL.RefreshOptions() end
  end
  function NL.RefreshAI()
    if d:IsShown() then
      local c = NL.AICfg()
      u.wG:SetActive(c.who ~= "all")
      u.wA:SetActive(c.who == "all")
      local raid = c.raid ~= false
      u.raid:SetLabel(raid and "an" or "aus")
      u.raid:SetActive(raid)
      local on = NL.AIOn()
      u.on:SetLabel(on and "an" or "aus")
      u.on:SetActive(on)
    end
    if NL.RefreshOptions then NL.RefreshOptions() end
  end
  function NL.ShowAutoInvite()
    if not NexLootDB then return end
    local c = NL.AICfg()
    u.kw:SetText(type(c.kw) == "string" and c.kw or NL.AI_KW)
    NL.ShowNextTo(d, NL.main)
    NL.RefreshAI()
  end
end
-- 0.27: Sprache umstellen (gilt sofort, ohne /reload) und alle Fenster neu beschriften
function NL.SetLang(lang)
  if lang ~= "de" and lang ~= "en" then return false end
  if NexLootDB then NexLootDB.lang = lang end
  if NL.lang ~= lang then
    NL.lang = lang
    NL.Retext()
    NL.RefreshAll()
    say(T("Sprache: Deutsch"))
  elseif NL.RefreshOptions then
    NL.RefreshOptions()
  end
  return true
end
function NL.RefreshAll()
  NL.ApplyTheme() -- (malt neu und ruft Refresh, RefreshVote, RefreshDB, Uebergaben, Loot, Optionen)
  for _, f in ipairs({ NL.RefreshRights, NL.RefreshChoices, NL.RefreshVersions, NL.RefreshStart }) do
    if f then f() end
  end
  if NL.RefreshProfPage then NL.RefreshProfPage() end -- (0.36)
  if NL.RefreshMembers then NL.RefreshMembers() end -- (0.37)
end
