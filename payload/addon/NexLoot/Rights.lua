-- NexLoot: Rechte, Namen der Auswahl-Knoepfe, Versionen, Handelszeit, Webapp-Daten
-- (Teil der NexLoot-Dateien, Reihenfolge in NexLoot.toc. Gemeinsame Umgebung: siehe NexLoot.lua)
local _, ns = ...
setfenv(1, ns.E)
local pairs, ipairs, next, type, tostring, tonumber, pcall, math, string, table, format, strtrim = pairs, ipairs, next, type, tostring, tonumber, pcall, math, string, table, format, strtrim

---------------------------------------------------------------
-- Rechte pro Gildenrang und einzelne Spieler (/nex rechte). Aendern darf, wer "Berechtigungen" hat;
-- alle Clients gleichen die Rechte ab (PERM, ab 0.26 dazu PERMU fuer einzelne Spieler).
-- H = Session leiten, S = Antworten sehen, V = Loot Council (abstimmen, sieht die Antworten; 0.50), F = Zuteilen,
-- C = Session beenden, T = Session uebernehmen, E = Verwaltung (Historie, Loot-Einstellungen, Wipe, alte Sessions),
-- R = Berechtigungen (auch Namen + Farben der Auswahl). G (Raid-Punkte = Coins fuer die Gruppe) gibt es seit 0.50 nicht mehr.
---------------------------------------------------------------
NL.FLAGS = {
  { key = "H", label = "Session leiten", short = "Session\nleiten" },
  { key = "S", label = "Antworten sehen", short = "Antworten\nsehen" },
  { key = "V", label = "Loot Council", short = "Loot\nCouncil" }, -- 0.50: abstimmen (sieht auch die Antworten)
  { key = "F", label = "Zuteilen", short = "Zuteilen" }, -- 0.26 (0.50: ohne Freigeben)
  { key = "C", label = "Session beenden", short = "Session\nbeenden" },
  { key = "T", label = "Session übernehmen", short = "Session\nübernehmen" }, -- 0.25
  { key = "E", label = "Verwaltung", short = "Verwaltung" },
  { key = "R", label = "Berechtigungen", short = "Berech-\ntigungen" },
}
NL.ALL = "HSFCTGERV" -- (G bleibt fuer alte Einstellungen erhalten, V = Loot Council ist neu)
-- 0.26: Rollen = feste Buendel von Rechten
NL.ROLES = {
  { key = "M", label = "Mitglied", short = "Mitglied", hex = "a9a5b4", flags = "",
    desc = "meldet Bedarf, sieht das Ergebnis", sum = "meldet Bedarf" },
  { key = "L", label = "Raidleitung", short = "Raid-\nleitung", hex = "40d9cc", flags = "HSFCTG",
    desc = "leitet Sessions, teilt zu (Plündermeister)", sum = "Sessions, Zuteilen" },
  { key = "O", label = "Offizier", short = "Offizier", hex = "b98cff", flags = "HSFCTGE",
    desc = "+ Historie, Loot-Einstellungen, Daten löschen", sum = "Raids + Verwaltung" },
  { key = "G", label = "Gildenleitung", short = "Gilden-\nleitung", hex = "ffd100", flags = "HSFCTGER",
    desc = "+ Namen der Auswahl, Berechtigungen ändern", sum = "alles, auch Berechtigungen" },
}
NL.MAX_USERS = 25 -- (0.50: auch die einzelnen Council-Mitglieder)
-- Rechte in fester Reihenfolge, ohne doppelte/unbekannte Buchstaben
function NL.CanonFlags(f)
  f = type(f) == "string" and f or ""
  local out = {}
  for c in NL.ALL:gmatch(".") do if f:find(c, 1, true) then out[#out + 1] = c end end
  return table.concat(out)
end
function NL.RoleOf(f)
  f = (NL.CanonFlags(f):gsub("V", "")) -- 0.50: "Loot Council" gehoert zu keiner Rolle
  for _, r in ipairs(NL.ROLES) do if r.flags == f then return r end end
end
function NL.FlagsText(f)
  local t = {}
  for _, fl in ipairs(NL.FLAGS) do if (f or ""):find(fl.key, 1, true) then t[#t + 1] = T(fl.label) end end
  return (#t > 0) and table.concat(t, ", ") or T("keine Rechte")
end
-- einzelne Spieler (0.26): perm.u = { [Name] = Rechte } - zusaetzlich zu den Rechten des Rangs
function NL.UserFlags(name)
  local p = NexLootDB and NexLootDB.perm
  local u = p and type(p.u) == "table" and p.u
  return (u and name and type(u[name]) == "string") and u[name] or ""
end
function NL.UserHas(name, flag)
  name = Canon(name)
  return name ~= nil and NL.UserFlags(name):find(flag, 1, true) ~= nil
end
-- Standard: Gildenmeister und Offiziere duerfen alles (wie ALWAYS_ALLOWED), alle anderen nichts
function NL.DefaultFlags(rank)
  if rank == 0 or rank <= OFFICER_MAX_RANK then return NL.ALL end
  return ""
end
function NL.RankFlags(rank)
  if rank == nil then return "" end
  if rank == 0 then return NL.ALL end -- der Gildenmeister hat immer alle Rechte
  local p = NexLootDB and NexLootDB.perm
  if p and p.r and p.r[rank] then
    local f = p.r[rank]
    if not p.v and f:find("E", 1, true) then f = f .. "HCR" end -- Einstellung aus 0.13: wer Coins aendern durfte, darf jetzt alles
    -- 0.25: "Session uebernehmen" gibt es erst jetzt - aeltere Einstellung: die Offiziersraenge (mit Rechten) bekommen es
    if (tonumber(p.v) or 0) < 3 and rank <= OFFICER_MAX_RANK and f ~= "" and not f:find("T", 1, true) then f = f .. "T" end
    -- 0.26: "Freigeben & zuteilen" und "Raid-Punkte verteilen" waren bisher Teil von "Coins & Freigabe"
    if (tonumber(p.v) or 0) < 4 and f:find("E", 1, true) then f = f .. "FG" end
    return f
  end
  return NL.DefaultFlags(rank)
end
function NL.Has(name, flag)
  name = Canon(name)
  if not name then return false end
  if IsAlwaysAllowed(name) then return true end
  local rank = NL.rankOf[name]
  if name == ME and IsGuildLeader and IsGuildLeader() then rank = 0 end
  if rank ~= nil and NL.RankFlags(rank):find(flag, 1, true) then return true end
  if NL.UserFlags(name):find(flag, 1, true) then return true end -- 0.26: einzeln vergeben
  if flag == "S" then return NL.Has(name, "V") end -- 0.50: der Loot Council sieht die Antworten
  return false
end
function NL.CanSetRights() return NL.Has(ME, "R") end
-- darf Aenderungen an der Datenbank schicken (Verwaltung, Zuteilen, Raid-Punkte)
function NL.CanWrite(name)
  if CanEditDB(name) then return true end
  if not RESTRICT_TO_OFFICERS then return true end
  return NL.Has(name, "F") or NL.Has(name, "G")
end
NL.RIGHT_MSG = {
  F = "Zuteilen darf nur, wer das Recht „Zuteilen“ hat (Rolle Raidleitung oder höher).",
  G = "Raid-Punkte verteilen darf nur, wer das Recht „Raid-Punkte verteilen“ hat (Rolle Raidleitung oder höher).",
}
function NL.RequireRight(flag)
  if not RESTRICT_TO_OFFICERS or NL.Has(ME, flag) then return true end
  say(NL.RIGHT_MSG[flag] or "Dafür fehlt dir das Recht.")
  return false
end
-- vertrauenswuerdig auch ohne Rechte-Einstellung: ALWAYS_ALLOWED, Gildenmeister, Offiziersraenge
function NL.BaseTrusted(name)
  name = Canon(name)
  if not name then return false end
  if IsAlwaysAllowed(name) or (NL.gm ~= nil and NL.gm == name) then return true end
  if name == ME and IsGuildLeader and IsGuildLeader() then return true end
  local rank = NL.rankOf[name]
  return rank ~= nil and rank <= OFFICER_MAX_RANK
end
function NL.PermRev()
  local p = NexLootDB and NexLootDB.perm
  return p and p.rev or 0
end
-- ch = nil: an die Gruppe, ch = "GUILD": an die Gilde, all = an beide
function NL.SendPerm(ch, all)
  local p = NexLootDB and NexLootDB.perm
  if not (p and p.rev) then return end
  local parts = {}
  for i = 1, 9 do parts[#parts + 1] = i .. ":" .. ((p.r and p.r[i]) or "") end
  local msg = format("PERM\t%d\t%s\t%s\t%d\t%d", p.rev, p.by or "?", table.concat(parts, ","), p.at or 0, p.v or 0)
  -- 0.26: einzelne Spieler in eigenen Nachrichten (PERMU, aeltere Versionen ignorieren sie)
  local ents, chunks, cur = {}, {}, ""
  for n, f in pairs(type(p.u) == "table" and p.u or {}) do if type(f) == "string" and f ~= "" then ents[#ents + 1] = n .. "=" .. f end end
  table.sort(ents)
  for _, e in ipairs(ents) do
    if cur ~= "" and #cur + #e + 1 > 200 then chunks[#chunks + 1] = cur; cur = "" end
    cur = (cur == "") and e or (cur .. ";" .. e)
  end
  chunks[#chunks + 1] = cur
  local msgs = { msg }
  for i, c in ipairs(chunks) do msgs[#msgs + 1] = format("PERMU\t%d\t%d\t%d\t%s", p.rev, i, #chunks, c) end
  for _, m in ipairs(msgs) do
    if all then
      if GroupChannel() then Send(m, true) end
      if IsInGuild and IsInGuild() then Send(m, true, "GUILD") end
    elseif ch or GroupChannel() then
      Send(m, true, ch)
    end
  end
end
-- 0.26: Teile der Liste "einzelne Spieler" sammeln; fertig + passender Stand -> uebernehmen
function NL.ReceivePermU(sender, rev, i, n, entries)
  if not (rev and i and n and NexLootDB) or n < 1 or n > 30 or i < 1 or i > n then return end
  local acc = NL.permU
  if not acc or acc.rev ~= rev or acc.n ~= n then acc = { rev = rev, n = n, parts = {}, got = 0 }; NL.permU = acc end
  if not acc.parts[i] then acc.parts[i] = { entries or "", Canon(sender) }; acc.got = acc.got + 1 end
  NL.ApplyPermU()
end
function NL.ApplyPermU()
  local acc, p = NL.permU, NexLootDB and NexLootDB.perm
  if not (acc and p and p.rev == acc.rev and acc.got >= acc.n) then return end
  local u = {}
  for j = 1, acc.n do
    local part = acc.parts[j]
    -- vom Autor selbst oder von einem Offizier weitergereicht (wie PERM)
    if part[2] ~= Canon(p.by) and not CanEditDB(part[2]) then NL.permU = nil return end
    for name, f in tostring(part[1]):gmatch("([^;=]+)=(%u*)") do
      local k, c = Canon(name), NL.CanonFlags(f)
      if k and c ~= "" then u[k] = c end
    end
  end
  p.u = next(u) and u or nil
  NL.permU = nil
  UpdateOfficers()
  if NL.RefreshRights then NL.RefreshRights() end
end
function NL.ReceivePerm(sender, rev, by, data, at, v)
  if not (rev and by and data and NexLootDB) then return end
  if NL.PermRev() >= rev then return end
  local author = Canon(by)
  if not IsAlwaysAllowed(author) and not next(NL.rankOf) then
    NL.pendingPerm = { sender, rev, by, data, at, v } -- Gildenliste noch nicht da: spaeter pruefen
    return
  end
  -- Autor braucht das Recht "Rechte aendern" (Gildenmeister / ALWAYS_ALLOWED haben es immer)
  if not (IsAlwaysAllowed(author) or (NL.gm ~= nil and NL.gm == author) or NL.Has(author, "R")) then return end
  -- direkt vom Gildenmeister, oder von einem Offizier weitergereicht
  if Canon(sender) ~= author and not CanEditDB(sender) then return end
  local r = {}
  for k, f in string.gmatch(data, "(%d+):(%u*)") do r[tonumber(k)] = f end
  local old = NexLootDB.perm
  local vn = (tonumber(v) or 0) > 0 and tonumber(v) or nil
  NexLootDB.perm = { rev = rev, by = author, at = tonumber(at) or 0, r = r, v = vn }
  -- 0.26: aeltere Version hat nur die Raenge geaendert - einzelne Spieler bleiben; neuere schickt sie mit (PERMU)
  if (vn or 0) < 4 and old and type(old.u) == "table" then NexLootDB.perm.u = old.u end
  UpdateOfficers()
  NL.ApplyPermU()
end
function NL.SaveRights(edit)
  if not NL.CanSetRights() then
    say("Dir fehlt das Recht „Berechtigungen ändern“.")
    return
  end
  -- edit = { r = { [Rang] = Rechte }, u = { [Name] = Rechte } } (0.26) oder nur die Raenge (alt)
  local src = (type(edit) == "table" and type(edit.r) == "table") and edit.r or edit
  local r, u = {}, {}
  for i = 1, 9 do r[i] = NL.CanonFlags(src and src[i]) end
  if type(edit) == "table" and type(edit.u) == "table" then
    for n, f in pairs(edit.u) do
      local k, c = Canon(n), NL.CanonFlags(f)
      if k and c ~= "" then u[k] = c end
    end
  end
  NexLootDB.perm = { rev = NL.PermRev() + 1, by = ME, at = time(), r = r, u = next(u) and u or nil, v = 4 }
  UpdateOfficers()
  NL.SendPerm(nil, true)
  say("Berechtigungen gespeichert und an alle gesendet.")
end

---------------------------------------------------------------
-- 0.25: Namen und Farben der Auswahl-Knoepfe - gilt fuer alle; aendern darf, wer "Berechtigungen aendern" darf.
--   Operation "K,<Stand>,<Zeit>,<von>,<KEY~Name~rrggbb^KEY~Name~rrggbb...>" (nur Abweichungen vom Standard)
---------------------------------------------------------------
NL.CHOICE_COLORS = { "ffd100", "ff8c1a", "ff4d4d", "ff66cc", "d973f2", "59a6ff", "40d9cc", "4de666", "b3e64d", "e6e6e6", "8c8c8c" }
function NL.RGBHex(c) return format("%02x%02x%02x", math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5)) end
function NL.HexRGB(h)
  h = type(h) == "string" and h:lower():match("^#?(%x%x%x%x%x%x)$")
  if not h then return nil end
  return { tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255, tonumber(h:sub(5, 6), 16) / 255 }
end
function NL.CleanChoice(str)
  str = tostring(str or ""):gsub("[,;|~%^\t\n\r=]", " "):gsub("%s+", " ")
  str = strtrim(str)
  if #str > 20 then str = str:sub(1, 20):gsub("[\192-\255][\128-\191]*$", "") end
  return str
end
function NL.ChoicesRev()
  local c = NexLootDB and NexLootDB.choices
  return type(c) == "table" and tonumber(c.rev) or 0
end
function NL.ChoicesOp(c)
  local parts = {}
  for _, r in ipairs(RESPONSES) do
    local l = c.l and c.l[r.key]
    local h = c.c and c.c[r.key]
    if l or h then parts[#parts + 1] = format("%s~%s~%s", r.key, NL.CleanChoice(l or ""), h or "") end
  end
  return format("K,%d,%d,%s,%s", c.rev or 0, c.at or 0, c.by or "", table.concat(parts, "^"))
end
function NL.ParseChoices(spec)
  local l, cc = {}, {}
  for part in tostring(spec or ""):gmatch("[^%^]+") do
    local k, name, hex = part:match("^(%u+)~([^~]*)~(%x*)$")
    if k and RESP_BY_KEY[k] then
      name = NL.CleanChoice(name)
      if name ~= "" then l[k] = name end
      if NL.HexRGB(hex) then cc[k] = hex:lower() end
    end
  end
  return l, cc
end
function NL.ApplyChoicesOp(t)
  local rev, at, by = tonumber(t[2]), tonumber(t[3]) or 0, Canon(t[4])
  if not (NexLootDB and rev and by) then return end
  local cur = NexLootDB.choices
  if type(cur) == "table" then -- neuerer Stand gewinnt (gleich: spaetere Zeit)
    local cr, ca = tonumber(cur.rev) or 0, tonumber(cur.at) or 0
    if rev < cr or (rev == cr and at <= ca) then return end
  end
  if not next(NL.rankOf) and by ~= ME and not IsAlwaysAllowed(by) then NL.pendingK = t return end -- Gildenliste fehlt noch
  if not (NL.IsGM(by) or NL.Has(by, "R")) then return end
  local l, cc = NL.ParseChoices(t[5])
  NexLootDB.choices = { rev = rev, at = at, by = by, l = l, c = cc }
  NL.UseChoices()
end
-- Namen/Farben auf die Knoepfe anwenden (Standard, wo die Gilde nichts eingestellt hat)
function NL.UseChoices()
  local c = NexLootDB and NexLootDB.choices
  local l = type(c) == "table" and type(c.l) == "table" and c.l or {}
  local cc = type(c) == "table" and type(c.c) == "table" and c.c or {}
  for _, r in ipairs(RESPONSES) do
    local d = NL.RESP_DEF[r.key]
    r.label = (type(l[r.key]) == "string" and l[r.key] ~= "" and l[r.key]) or d.label
    r.color = NL.HexRGB(cc[r.key]) or d.color
  end
  if NL.RefreshChoiceUI then NL.RefreshChoiceUI() end
end
-- 0.56.18: eine an-/ausschaltbare Stufe schalten (Slash-Befehl), der Rest der Loot-Auswahl bleibt
function NL.SetRespOn(key, on)
  local edit = {}
  for _, r in ipairs(RESPONSES) do
    edit[r.key] = { l = T(r.label), c = NL.RGBHex(r.color), on = NL.RespOn(r.key) }
    local cur = NexLootDB and NexLootDB.choices and NexLootDB.choices.l and NexLootDB.choices.l[r.key]
    if cur then edit[r.key].l = cur end
  end
  if edit[key] then edit[key].on = on and true or false end
  return NL.SaveChoices(edit)
end
function NL.SaveChoices(edit)
  if TEST.on then return false, T("Im Testmodus nicht möglich.") end
  if not NexLootDB or not NL.CanSetRights() then return false, T("Ändern kann nur, wer „Berechtigungen ändern“ darf.") end
  local l, cc = {}, {}
  for _, r in ipairs(RESPONSES) do
    local e = (edit and edit[r.key]) or {}
    local d = NL.RESP_DEF[r.key]
    local name = NL.CleanChoice(e.l)
    if r.opt then -- 0.56.18: an = mit Namen (auch dem Standard), aus = ohne
      if e.on then l[r.key] = (name ~= "" and name ~= T(d.label)) and name or d.label end
    elseif name ~= "" and name ~= d.label and name ~= T(d.label) then l[r.key] = name end -- (0.27: auch die uebersetzte Standard-Bezeichnung)
    if NL.HexRGB(e.c) and e.c ~= NL.RGBHex(d.color) then cc[r.key] = e.c end
  end
  Commit({ NL.ChoicesOp({ rev = NL.ChoicesRev() + 1, at = time(), by = ME, l = l, c = cc }) })
  return true
end

---------------------------------------------------------------
-- Versionen: jeder meldet seine Version (VER), Hosts fluestern Spieler mit alter Version an
---------------------------------------------------------------
function NL.VerNum(v)
  local a, b, c = tostring(v or ""):match("^(%d+)%.(%d+)%.?(%d*)")
  if not a then return 0 end
  return tonumber(a) * 1000000 + tonumber(b) * 1000 + (tonumber(c) or 0)
end
function NL.SetVersion(name, v)
  name = Canon(name)
  if not name or not v or v == "" then return end
  NL.versions[name] = { v = v, t = time() }
  if NexLootDB then -- 0.61.0: gemerkt (hoechstens 400, 120 Tage) - die Companion-App meldet sie der Webapp (Verwaltung)
    local m = type(NexLootDB.vers) == "table" and NexLootDB.vers or {}
    NexLootDB.vers = m
    m[name] = { v = tostring(v):sub(1, 20), t = time() }
  end
  if NL.RefreshVersions then NL.RefreshVersions() end
end
function NL.PruneVersions()
  local m = NexLootDB and NexLootDB.vers
  if type(m) ~= "table" then return end
  local now, list = time(), {}
  for n, x in pairs(m) do
    if type(x) ~= "table" or not tonumber(x.t) or now - x.t > 120 * 86400 or type(n) ~= "string" then m[n] = nil
    else list[#list + 1] = { n, x.t } end
  end
  if #list > 400 then
    table.sort(list, function(a, b) return a[2] < b[2] end)
    for i = 1, #list - 400 do m[list[i][1]] = nil end
  end
end
C_Timer.After(20, function() pcall(NL.PruneVersions) end)
-- 0.63.0: Gibt es eine neuere Version? Zaehlt erst, wenn drei andere sie (oder eine noch neuere) haben - sonst meldet der Testbau eines
-- Einzelnen ein Update, das es noch gar nicht gibt. Gemerkte Versionen gelten zwei Wochen, so geht es auch, wenn gerade kaum jemand
-- online ist. Gibt den Text der Version zurueck (aus Zahlen gebaut, nichts Fremdes) und wie viele sie haben.
NL.VER_NEED = 3
function NL.VerText(n) return ("%d.%d.%d"):format(math.floor(n / 1000000), math.floor(n / 1000) % 1000, n % 1000) end
function NL.NewerVersion()
  if TEST.on then return nil end
  local mine, have, list = NL.VerNum(VERSION), {}, {}
  local function add(name, v)
    local n = NL.VerNum(v)
    if n > mine and n < 1000000000 and name ~= ME and (have[name] or 0) < n then have[name] = n end
  end
  for name, x in pairs(NexLootDB and type(NexLootDB.vers) == "table" and NexLootDB.vers or {}) do
    if type(x) == "table" and tonumber(x.t) and time() - x.t < 14 * 86400 then add(name, x.v) end
  end
  for name, x in pairs(NL.versions) do add(name, x.v) end
  for _, n in pairs(have) do list[#list + 1] = n end
  if #list < NL.VER_NEED then return nil end
  table.sort(list, function(a, b) return a > b end)
  local best, cnt = list[NL.VER_NEED], 0
  for _, n in ipairs(list) do if n >= best then cnt = cnt + 1 end end
  return NL.VerText(best), cnt
end
-- Hinweis im Chat (je Version hoechstens einmal am Tag) und oben im Fenster
function NL.VerHint()
  NL.verWait = nil
  local v = NL.NewerVersion()
  if NL.RefreshVerText then NL.RefreshVerText(v) end
  if not v or not NexLootDB then return end
  if NL.EncounterOn and NL.EncounterOn() then NL.VerHintSoon(60) return end -- (nicht mitten im Bosskampf)
  local day, h = date("%Y-%m-%d"), NexLootDB.verHint
  if type(h) == "table" and h.v == v and h.d == day then return end
  NexLootDB.verHint = { v = v, d = day }
  say(T("|cffffb547Es gibt eine neue Version:|r NexLoot %s (du hast %s). Bitte in der CurseForge-App aktualisieren, danach /reload.", v, VERSION))
end
function NL.VerHintSoon(sec)
  if NL.verWait then return end
  NL.verWait = true
  C_Timer.After(sec or 8, function() NL.VerHint() end)
end
function NL.QueryVersions(force)
  NL.SetVersion(ME, VERSION)
  if not force and GetTime() - (NL.lastVerQ or -1000) < 60 then return end
  NL.lastVerQ = GetTime()
  if GroupChannel() then Send("VER\t" .. VERSION .. "\t1", true) end
  if IsInGuild and IsInGuild() then Send("VER\t" .. VERSION .. "\t1", true, "GUILD") end
end
function NL.AnswerVersion(channel)
  local viaGuild = (channel == "GUILD")
  if viaGuild then
    if GetTime() - (NL.lastVerG or -1000) < 120 then return end
    NL.lastVerG = GetTime()
  end
  C_Timer.After(0.5 + math.random() * 3, function()
    if viaGuild then Send("VER\t" .. VERSION .. "\t0", true, "GUILD") elseif GroupChannel() then Send("VER\t" .. VERSION .. "\t0", true) end
  end)
end
-- Alle bekannten Versionen: { name, v, old, newer, none }. Versionen vor 0.14 antworten nicht auf VER:
-- wer in der Gruppe NexLoot-Nachrichten schickt, aber 10 Sek. nach unserer Abfrage keine Version
-- gemeldet hat, hat eine alte Version. Gruppenmitglieder ganz ohne Nachricht: kein NexLoot / unbekannt.
function NL.KnownVersions()
  local list, done, mine, group = {}, {}, NL.VerNum(VERSION), Roster()
  local probed = NL.lastVerQ ~= nil and GetTime() - NL.lastVerQ >= 10
  for name, info in pairs(NL.versions) do
    local n = NL.VerNum(info.v)
    done[name] = true
    list[#list + 1] = { name = name, v = info.v, old = n < mine, newer = n > mine }
  end
  for name in pairs(NL.seen) do
    if not done[name] and probed and group[name] then
      done[name] = true
      list[#list + 1] = { name = name, old = true }
    end
  end
  if not TEST.on then
    for name in pairs(group) do
      if not done[name] then list[#list + 1] = { name = name, none = true } end
    end
  end
  table.sort(list, function(x, y)
    local a, b = x.old and 0 or (x.none and 2 or 1), y.old and 0 or (y.none and 2 or 1)
    if a ~= b then return a < b end
    return x.name < y.name
  end)
  return list
end
-- Spieler mit alter Version anfluestern (all = alle bekannten, sonst nur die Gruppe und 1x am Tag)
function NL.WarnOldVersions(all)
  if TEST.on or not NexLootDB then return 0 end
  local n, today, group = 0, date("%Y-%m-%d"), Roster()
  NexLootDB.verWarned = NexLootDB.verWarned or {}
  for _, e in ipairs(NL.KnownVersions()) do
    if e.old and e.name ~= ME and (all or group[e.name]) and (all or NexLootDB.verWarned[e.name] ~= today) then
      NexLootDB.verWarned[e.name] = today
      NL.Whisper(e.name, T("[NexLoot] Du hast %s - aktuell ist NexLoot %s. Bitte updaten, sonst fehlen dir neue Funktionen.",
        e.v and ("NexLoot " .. e.v) or T("eine alte NexLoot-Version"), VERSION))
      n = n + 1
    end
  end
  return n
end

-- Fluestern mit beiden denkbaren Namensformen ("Vorname-Nachname" / "Vorname Nachname"), eins nach dem anderen
-- any = jede Bestaetigung an diesen Spieler zaehlt (0.29: Willkommensnachricht, ohne "[NexLoot]" vorne)
function NL.Whisper(name, text, any)
  if not name or not text then return end
  NL.wq[#NL.wq + 1] = { name = Canon(name) or name, text = NL.Utf8Cut(text, 255), try = 0, any = any }
  NL.PumpWhisper()
end
function NL.PumpWhisper()
  if NL.wBusy or #NL.wq == 0 then return end
  if NL.ChatLocked() then -- 0.62.11: im Bosskampf: danach
    if not NL.wLater then NL.wLater = true; C_Timer.After(5, function() NL.wLater = nil; NL.PumpWhisper() end) end
    return
  end
  local w = NL.wq[1]
  local hyphen = (w.name:gsub(" ", "-", 1))
  local forms = (hyphen == w.name) and { w.name }
    or ((NL.whisperForm == "space") and { w.name, hyphen } or { hyphen, w.name })
  w.try = w.try + 1
  local target = forms[w.try]
  if not target then
    table.remove(NL.wq, 1)
    return NL.PumpWhisper()
  end
  NL.wBusy, w.ok = w, false
  NL.ChatSend(w.text, "WHISPER", nil, target)
  C_Timer.After(1.5, function()
    NL.wBusy = nil
    if w.ok then
      NL.whisperForm = target:find(" ", 1, true) and "space" or "hyphen"
      table.remove(NL.wq, 1)
    end
    NL.PumpWhisper()
  end)
end
function NL.WhisperSeen(text, target)
  local w = NL.wBusy
  if not w then return end
  local same = (w.text == text)
  if not same and target then -- 0.25: Links kommen evtl. leicht veraendert zurueck - dann zaehlt der Empfaenger
    local t = Canon(target)
    same = t ~= nil and t == w.name and type(text) == "string" and (w.any or text:find("[NexLoot]", 1, true) == 1)
  end
  if same then w.ok = true end
end

---------------------------------------------------------------
-- Handelszeit: wie lange ist ein Item noch handelbar? (Tooltip der Tasche lesen)
---------------------------------------------------------------
function NL.ParseDuration(d)
  local sec, found = 0, false
  for num, unit in tostring(d):gmatch("(%d+)%s*([^%d%s]*)") do
    local u, n = unit:lower(), tonumber(num)
    found = true
    if u:find("^h") or u:find("^st") then sec = sec + n * 3600
    elseif u:find("^se") or u:find("^s$") then sec = sec + n
    else sec = sec + n * 60 end
  end
  return found and sec or nil
end
function NL.TradePattern()
  if NL.tradePat then return NL.tradePat end
  local g = BIND_TRADE_TIME_REMAINING or "You may trade this item with players that were also eligible to loot this item for the next %s."
  NL.tradePat = g:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%s", "(.+)")
  return NL.tradePat
end
-- 0.28.2: C_TooltipInfo sucht ColorMixin in der Umgebung des Aufrufers. NexLoot laeuft in ns.E (dort steht es nicht
-- direkt) -> Fehler "unable to find mixin or metatable (ColorMixin)". Darum Aufruf ueber eine Funktion mit _G.
local tipBagItem = setfenv(function(bag, slot)
  local data = C_TooltipInfo.GetBagItem(bag, slot) -- (kein "return f()": bei einem Tail-Call waere diese Funktion nicht mehr der Aufrufer)
  return data
end, _G)
function NL.SlotTradeLeft(bag, slot)
  local lines = {}
  local ok, data = false, nil
  if C_TooltipInfo and C_TooltipInfo.GetBagItem then ok, data = pcall(tipBagItem, bag, slot) end
  if ok and data then
    for _, l in ipairs(data.lines or {}) do lines[#lines + 1] = l.leftText end
  elseif CreateFrame and GameTooltip then -- (aeltere Clients, oder wenn der Aufruf oben scheitert)
    if not NL.scanTip then
      NL.scanTip = CreateFrame("GameTooltip", "NexLootScanTip", nil, "GameTooltipTemplate")
    end
    local tip = NL.scanTip
    tip:SetOwner(UIParent, "ANCHOR_NONE")
    tip:ClearLines()
    tip:SetBagItem(bag, slot)
    for i = 1, (tip:NumLines() or 0) do
      local fs = _G["NexLootScanTipTextLeft" .. i]
      lines[#lines + 1] = fs and fs:GetText()
    end
  end
  local pat = NL.TradePattern()
  for _, t in ipairs(lines) do
    local d = t and t:match(pat)
    if d then return NL.ParseDuration(d) end
  end
end
-- kleinste Restzeit eines Items in den eigenen Taschen (nil = nicht da / nicht handelbar)
function NL.TradeLeft(itemID)
  if not (C_Container and C_Container.GetContainerNumSlots) then return nil end
  local best
  for bag = 0, (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) do
    for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info and info.itemID == itemID then
        local left = NL.SlotTradeLeft(bag, slot)
        if left and (not best or left < best) then best = left end
      end
    end
  end
  return best
end
function NL.FmtLeft(sec)
  sec = math.max(0, math.floor(sec))
  if sec >= 3600 then return T("%d:%02d Std.", math.floor(sec / 3600), math.floor(sec % 3600 / 60)) end
  return T("%d Min.", math.max(1, math.ceil(sec / 60)))
end
-- Restzeiten der offenen Uebergaben merken (fuer das Uebergaben-Fenster)
function NL.UpdateTradeTimes()
  if not NexLootDB then return end
  local now = GetTime()
  for _, e in ipairs(PendingTrades()) do
    local left = NL.TradeLeft(e.id)
    NL.tradeLeft[e.id] = left and { left = left, at = now } or nil
  end
end
function NL.CachedLeft(id)
  local c = NL.tradeLeft[id]
  return c and math.max(0, c.left - (GetTime() - c.at)) or nil
end
-- alle 30 Sek.: unter 15 Min. Warnfenster + Fluestern an den Gewinner, unter 5 Min. alle 30 Sek. erinnern
function NL.TradeCheck()
  if not NexLootDB or TEST.on then return end
  NL.UpdateTradeTimes()
  local now, alerts = GetTime(), {}
  for _, e in ipairs(PendingTrades()) do
    local left = NL.CachedLeft(e.id)
    if left then
      local key = e.name .. ":" .. e.id .. ":" .. (e.t or 0)
      local w = NL.warned[key] or {}
      NL.warned[key] = w
      local _, link = GetInfo(e.id)
      link = link or ("Item " .. e.id)
      if left <= 900 and not w.popup then
        w.popup, w.last = true, now
        alerts[#alerts + 1] = T("%s  ->  %s  |cffff6060noch %s handelbar|r", link, NL.ColorName(e.name), NL.FmtLeft(left))
        NL.Whisper(e.name, T("[NexLoot] Bitte hol %s bei mir ab - nur noch %s handelbar!", link, NL.FmtLeft(left)))
      elseif left <= 300 and now - (w.last or 0) >= 29 and not NL.ChatLocked() then
        w.last = now
        NL.Whisper(e.name, T("[NexLoot] Letzte Chance: %s ist nur noch %s handelbar - bitte jetzt anhandeln!", link, NL.FmtLeft(left)))
      end
    end
  end
  -- eigene, noch nicht vergebene Items einer laufenden Session
  for idx, it in pairs(session.items) do
    if it.state ~= "done" and ((session.host == ME and not it.owner) or it.owner == ME) then
      local left = NL.TradeLeft(it.id)
      local key = "s:" .. (session.sid or 0) .. ":" .. idx
      if left and left <= 900 and not NL.warned[key] then
        NL.warned[key] = { popup = true }
        local _, link = GetInfo(it.id)
        alerts[#alerts + 1] = T("%s  |cffff6060noch nicht vergeben - nur noch %s handelbar|r", link or ("Item " .. it.id), NL.FmtLeft(left))
      end
    end
  end
  if #alerts > 0 and NL.ShowTradeAlert then NL.ShowTradeAlert(alerts) end
  if NL.RefreshTrades then NL.RefreshTrades() end
end
-- Button "Alle anschreiben": jeder mit offenem Loot bekommt einen Whisper
function NL.WhisperAllPending()
  local byName, order = {}, {}
  for _, e in ipairs(PendingTrades()) do
    if not byName[e.name] then byName[e.name] = {}; order[#order + 1] = e.name end
    table.insert(byName[e.name], e.id)
  end
  for _, n in ipairs(order) do NL.Whisper(n, NL.LootCallText(byName[n])) end
  return #order
end
-- 0.25: immer genau EINE Nachricht - mit Item-Links, wenn sie hineinpassen, sonst nur die Namen
function NL.LootCallText(ids)
  local head = T("[NexLoot] Bitte hol deinen Loot bei mir ab (einfach anhandeln):")
  local links, names = {}, {}
  for _, id in ipairs(ids) do
    local nm, l = GetInfo(id)
    links[#links + 1] = l or ("Item " .. id)
    names[#names + 1] = nm or ("Item " .. id)
  end
  local msg = head .. " " .. table.concat(links, " ")
  if #msg <= 255 then return msg end
  msg = head .. " " .. table.concat(names, ", ")
  if #msg <= 255 then return msg end
  local out = head
  for i, nm in ipairs(names) do
    local add = ((i == 1) and " " or ", ") .. nm
    local left = #names - i
    local tail = (left > 0) and T(" ... und %d weitere", left) or ""
    if #out + #add + #tail > 255 then return out .. T(" ... und %d weitere", #names - i + 1) end
    out = out .. add
  end
  return out
end

---------------------------------------------------------------
-- Webapp: die Companion-App schreibt WebData.lua (NexLootWebData). Ist der Stand neuer als unserer,
-- wird er beim Laden uebernommen und dann ganz normal im Spiel an die anderen verteilt.
---------------------------------------------------------------
function NL.ApplyWebData()
  local w = NexLootWebData
  NexLootWebData = nil
  if type(w) == "table" and NexLootDB and NL.ApplyWebSetups then NL.ApplyWebSetups(w.setups) end -- 0.30: Raid-Setups (Companion-App 1.8)
  if type(w) == "table" and NexLootDB and NL.ApplyWebPrio then NL.ApplyWebPrio(w.prio) end -- 0.50: Prio-Listen (Companion-App 1.13)
  if type(w) == "table" and NexLootDB and NL.ApplyWebCons then NL.ApplyWebCons(w.cons) end -- 0.56.11: Pflichtliste (Companion-App 1.16)
  if type(w) == "table" and NexLootDB and NL.ApplyWebRec then NL.ApplyWebRec(w.rec) end -- 0.64.0: Boss-Rekorde (Companion-App 1.22.4)
  if type(w) ~= "table" or not tonumber(w.rev) or not NexLootDB then return end
  NL.webChecked = tonumber(w.checkedAt)
  -- 0.51.1: merken, dass auf diesem PC eine Companion-App laeuft - ein Addon-Update ersetzt WebData.lua durch die leere Datei
  if NL.webChecked then NexLootDB.webSeenAt = math.max(tonumber(NexLootDB.webSeenAt) or 0, NL.webChecked) end
  -- baseRev: unser Stand, den die Companion-App zuletzt gesehen hat. Haben wir seitdem im Spiel etwas
  -- geaendert, wird nichts ueberschrieben - die Companion-App gleicht erst ab.
  local changed = tonumber(w.baseRev) and (NexLootDB.rev or 0) > tonumber(w.baseRev)
  if tonumber(w.rev) > (NexLootDB.rev or 0) and changed then NL.webSkipped = tonumber(w.rev) end
  if tonumber(w.rev) > (NexLootDB.rev or 0) and not changed and type(w.coins) == "table" and type(w.history) == "table" then
    local coins, hist = {}, {}
    for n, v in pairs(w.coins) do
      if type(n) == "string" and tonumber(v) then coins[n] = math.floor(tonumber(v)) end
    end
    for _, h in ipairs(w.history) do
      if type(h) == "table" and tonumber(h.t) and h.name and tonumber(h.id) and tonumber(h.cost) and h.key then
        hist[#hist + 1] = { t = tonumber(h.t), name = h.name, id = tonumber(h.id), cost = tonumber(h.cost), key = h.key,
          s = tonumber(h.s), why = (type(h.why) == "string" and h.why ~= "") and NL.CleanWhy(h.why) or nil, p = NL.ReadPlayers(h.p) }
      end
    end
    NexLootDB.coins, NexLootDB.history, NexLootDB.rev = coins, hist, tonumber(w.rev)
    if tonumber(w.lastDecay) and tonumber(w.lastDecay) > (NexLootDB.lastDecay or 0) then NexLootDB.lastDecay = tonumber(w.lastDecay) end
    seenRev = math.max(seenRev, NexLootDB.rev)
    NL.webApplied = NexLootDB.rev
  end
  -- 0.25: Namen/Farben der Auswahl aus der Webapp (neuerer Stand)
  local ch = w.choices
  if type(ch) == "table" and tonumber(ch.rev) and tonumber(ch.rev) > NL.ChoicesRev() then
    local l, cc = {}, {}
    for k, v in pairs(type(ch.l) == "table" and ch.l or {}) do
      if RESP_BY_KEY[k] and type(v) == "string" and NL.CleanChoice(v) ~= "" then l[k] = NL.CleanChoice(v) end
    end
    for k, v in pairs(type(ch.c) == "table" and ch.c or {}) do if RESP_BY_KEY[k] and NL.HexRGB(v) then cc[k] = v:lower() end end
    NexLootDB.choices = { rev = tonumber(ch.rev), at = tonumber(ch.at) or 0, by = type(ch.by) == "string" and ch.by or "?", l = l, c = cc }
  end
  for _, m in ipairs(NL.ReadWipes(w.wipes)) do NL.AddWipe(m) end
  NL.PruneWipedSessions()
  for _, e in ipairs(type(w.sessions) == "table" and w.sessions or {}) do
    if type(e) == "table" and tonumber(e.sid) and e.host then
      NL.ApplySessionOp({ "S", tostring(e.sid), e.host, tostring(e.start or 0), tostring(e.stop or 0), e.name or "",
        tostring(e.at or 0) })
    end
  end
  local p = w.perm
  if type(p) == "table" and tonumber(p.rev) and tonumber(p.rev) > NL.PermRev() and type(p.r) == "table" then
    local r = {}
    for k, f in pairs(p.r) do if tonumber(k) and type(f) == "string" then r[tonumber(k)] = f end end
    local u = {}
    for n, f in pairs(type(p.u) == "table" and p.u or {}) do
      local k, c = Canon(n), NL.CanonFlags(f)
      if k and c ~= "" then u[k] = c end
    end
    NexLootDB.perm = { rev = tonumber(p.rev), by = p.by, at = tonumber(p.at) or 0, r = r, v = tonumber(p.v), u = next(u) and u or nil }
  end
end

-- 0.56.18: /nex extradmg an|aus - Stufe "Extra DMG" fuer alle an- oder ausschalten (wer "Berechtigungen aendern" darf)
NL.SLASH = NL.SLASH or {}
NL.SLASH.extradmg = function(rest)
  local a = strtrim((rest or ""):lower())
  local on
  if a == "an" or a == "on" or a == "ein" then on = true elseif a == "aus" or a == "off" then on = false end
  if on == nil then
    say(T("„Extra DMG“ ist %s. Schalten: /nex extradmg an  bzw.  /nex extradmg aus (oder Optionen -> Loot-Auswahl).",
      NL.RespOn("XD") and T("an") or T("aus")))
    return
  end
  local ok, err = NL.SetRespOn("XD", on)
  if ok then say(on and "„Extra DMG“ ist jetzt an - für alle (ab NexLoot 0.56.18)." or "„Extra DMG“ ist jetzt aus.") else say(err) end
end
NL.SLASH.xdmg = NL.SLASH.extradmg
