"use strict";
// Oberfläche des NexLoot Setup. Spricht nur mit dem Programm auf diesem PC (siehe LocalServer.cs).
var TOKEN = (/(?:^|[#&])t=([A-Za-z0-9]+)/.exec(location.hash) || [])[1] || "";
try { if (TOKEN) sessionStorage.setItem("t", TOKEN); else TOKEN = sessionStorage.getItem("t") || ""; } catch (e) { /* egal */ }
history.replaceState(null, "", "/");
var S = null, shown = "", EN = false, err = "", busy = false, self = {}, lost = 0, form = {}, copied = "";
var $ = function (id) { return document.getElementById(id); };
function L(de, en) { return EN ? en : de; }
function esc(s) { return String(s == null ? "" : s).replace(/[&<>"']/g, function (c) { return "&#" + c.charCodeAt(0) + ";"; }); }
function api(what, args) {
  return fetch("/api/" + what, { method: "POST", headers: { "X-NexLoot": TOKEN, "Content-Type": "application/json" }, body: JSON.stringify(args || {}) })
    .then(function (r) { return r.json().then(function (j) { if (!r.ok) throw Object.assign(new Error(j.error || "HTTP " + r.status), { id: j.id || "", said: true }); lost = 0; return j; }); });
}
function act(what, args) { // Klick: ausführen, Fehler unter dem Formular zeigen
  if (busy) return Promise.resolve(); busy = true; err = ""; self.bad = ""; draw();
  return api(what, args).then(function (j) { busy = false; take(j); }, function (e) { busy = false; err = e.said ? e.message : L("Das Setup-Programm antwortet nicht.", "The setup program does not respond."); self.bad = e.id || ""; draw(); var b = document.querySelector('[aria-invalid="true"]') || $("err"); if (b) b.focus(); });
}
function take(j) { if (!j || !j.page) return; S = j; EN = S.ui === "en"; document.documentElement.lang = S.ui; if (S.page !== shown) { err = ""; self = {}; form = {}; copied = ""; } draw(); }
function poll() {
  if (busy) return;
  api("state").then(take, function (e) { if (!e.said && ++lost > 4) gone(L("Das NexLoot Setup ist beendet. Du kannst dieses Fenster schließen.", "NexLoot Setup has ended. You can close this window.")); });
}
function gone(t) { $("gone").textContent = t; $("gone").hidden = false; clearInterval(poll.t); }

// ---- Bausteine
function head(t, lead) { return "<div><h1>" + esc(t) + "</h1>" + (lead ? '<p class="lead">' + lead + "</p>" : "") + "</div>"; }
function btn(t, a, c, x) { return '<button type="button" class="btn ' + (c || "") + '" data-a="' + a + '"' + (x || "") + ">" + esc(t) + "</button>"; }
function foot(next, ready, back) {
  return '<div class="foot">' + (back === false ? "" : btn(L("Zurück", "Back"), "back")) + (next ? btn(busy ? L("Einen Moment …", "One moment …") : next, "next", "right " + (ready && !busy ? "gold" : "off"), busy ? " aria-disabled=\"true\"" : "") : "") + "</div>";
}
function errBox(e) { return '<div id="err" tabindex="-1" role="alert"' + (e ? ' class="err"' : "") + ">" + esc(e || "") + "</div>"; }
function row(t, s, right, full) { return '<li><div class="t"><b>' + esc(t) + "</b><span>" + s + "</span></div>" + (right || "") + (full ? '<div class="full">' + full + "</div>" : "") + "</li>"; }
function st(ok, t) { return '<span class="st ' + (ok === true ? "ok" : ok === false ? "bad" : "wait") + '" role="status">' + (ok === true ? "✓ " : "") + esc(t) + "</span>"; }
function selfForm(k, ph) { // falls das Erkennen nicht klappt: selbst einfügen
  if (self.open !== k) return '<button type="button" class="link" data-a="self" data-k="' + k + '">' + esc(L("Selbst einfügen", "Paste it yourself")) + "</button>";
  return '<div class="self"><input type="text" id="self" autocomplete="off" spellcheck="false" aria-label="' + esc(ph) + '" placeholder="' + esc(ph) + '" value="' + esc(form.self || "") + '" data-f="self">' + btn(L("Übernehmen", "Apply"), "selfgo") + "</div>";
}
function field(id, lab, val, list) {
  var bad = self.bad === id ? ' aria-invalid="true" aria-describedby="err"' : "", v = form[id] == null ? val : form[id];
  return '<div class="fld"><label for="f_' + id + '">' + esc(lab) + "</label>" + (list ? '<select id="f_' + id + '" data-f="' + id + '"' + bad + ">" + list.map(function (o) { return '<option value="' + esc(o[0]) + '"' + (o[0] === v ? " selected" : "") + ">" + esc(o[1]) + "</option>"; }).join("") + "</select>"
    : '<input type="text" id="f_' + id + '" data-f="' + id + '" autocomplete="off" spellcheck="false" value="' + esc(v) + '"' + bad + ">") + "</div>";
}
function val(id, def) { return form[id] == null ? def : form[id]; }
function wowBox() {
  var w = S.wow.sel, l = S.wow.list, t;
  if (!w) t = S.wow.searched ? st(false, L("nicht gefunden", "not found")) : st(null, L("wird gesucht …", "searching …"));
  else t = !w.addon ? st(true, L("gefunden, Addon wird installiert", "found, addon will be installed")) : S.wow.newer ? st(true, L("gefunden, Addon wird aktualisiert", "found, addon will be updated")) : st(true, L("gefunden, Addon ist aktuell", "found, addon is up to date"));
  var many = l.length > 1 ? '<div class="full"><select id="f_wow" data-f="wow" aria-label="' + esc(L("WoW-Ordner", "WoW folder")) + '">' + l.map(function (x, i) { return '<option value="' + i + '"' + (w && x.dir === w.dir && x.account === w.account ? " selected" : "") + ">" + esc(x.dir.split(/[\\/]/).pop() + ", " + L("Konto", "account") + " " + x.account + (x.char ? ", " + x.char : "")) + "</option>"; }).join("") + "</select></div>" : "";
  return '<ul class="box list"><li><div class="t"><b>' + esc(L("WoW-Ordner", "WoW folder")) + '</b><span class="' + (w ? "mono" : "") + '">' + esc(w ? w.dir : S.wow.searched ? L("Wähle den Ordner „World of Warcraft“ selbst aus.", "Select the “World of Warcraft” folder yourself.") : "") + "</span></div>" + t + btn(L("Ändern", "Change"), "browse", "s") + many + "</li></ul>";
}

// ---- Seiten
var REGION = [["eu", "EU"], ["us", "US"], ["kr", "KR"], ["tw", "TW"]], SERVER = [["normal", "Normal"], ["pvp", "PvP"], ["roleplay", "Roleplay"], ["roleplay-pvp", "Roleplay PvP"]];
var P = {
  start: function () {
    var s = S.saved, b = function (m, t, x, c) { return '<button type="button" class="' + (c || "") + '" data-a="start" data-k="' + m + '"><span><b>' + esc(t) + "</b><span>" + esc(x) + "</span></span></button>"; };
    return head(L("NexLoot für deine Gilde", "NexLoot for your guild"), esc(L("Am Ende hast du das Addon, eine eigene Webseite und eine eigene Datenbank. Alles ist verbunden und gehört nur euch.", "You end up with the addon, your own website and your own database. Everything is connected and belongs only to you."))) +
      '<nav class="pick" aria-label="' + esc(L("Was möchtest du tun?", "What would you like to do?")) + '">' + (s ? b("resume", L("Weitermachen mit ", "Continue with ") + s.guild, L("Du warst noch nicht fertig. Es geht dort weiter, wo du aufgehört hast.", "You were not finished yet. Continue where you left off."), "main") : "") +
      b("new", L("Neu einrichten", "New setup"), L("Für Gildenleiter. Schritt für Schritt bis zur fertigen Seite.", "For guild leaders. Step by step to the finished site."), s ? "" : "main") +
      b("code", L("Ich habe einen Verbindungscode", "I have a connection code"), L("Für Offiziere. Installiert nur die Companion-App.", "For officers. Installs only the companion app.")) +
      b("update", L("Aktualisieren", "Update"), L("Bringt Webseite und Datenbank auf den neuesten Stand. Eure Daten bleiben.", "Brings website and database up to date. Your data stays.")) + "</nav>" + errBox(err) +
      '<div class="foot"><span class="note">' + esc(L("Du brauchst nur eine E-Mail-Adresse und Discord. Die Konten für Datenbank und Webseite legst du unterwegs an, sie sind kostenlos.", "All you need is an email address and Discord. You create the free accounts for database and website along the way.")) + "</span></div>";
  },
  gilde: function () {
    var g = S.g, sv = SERVER.some(function (x) { return x[0] === g.server; }) ? SERVER : SERVER.concat([[g.server, g.server]]);
    return head(L("Deine Gilde", "Your guild"), esc(S.wow.sel && S.wow.sel.char ? L("Charakter und Server hat NexLoot in deinem WoW-Ordner gefunden. Stimmt etwas nicht, ändere es einfach.", "NexLoot found character and server in your WoW folder. If something is wrong, just change it.") : L("Trage ein, für wen NexLoot eingerichtet wird.", "Enter who NexLoot is being set up for."))) +
      '<div class="grid">' + field("guild", L("Name der Gilde", "Guild name"), g.guild) + field("char", L("Dein Charakter", "Your character"), g.char) + field("region", "Region", g.region, REGION) + field("server", "Server", g.server, sv) + field("lang", L("Sprache der Webseite", "Website language"), g.lang, [["de", "Deutsch"], ["en", "English"]]) + "</div>" + wowBox() + errBox(err) +
      foot(L("Weiter", "Next"), !!val("guild", g.guild).trim());
  },
  db: function () {
    var d = S.db, up = S.mode === "update";
    var paid = d.orgs.some(function (o) { return o.id === d.org && o.plan && o.plan !== "free"; });
    var orgs = !up && d.key && !d.pr && (d.orgs.length > 1 || d.orgs.some(function (o) { return o.plan !== "free"; })) ? '<div class="fld"><label for="f_org">' + esc(L("Organisation bei Supabase", "Supabase organization")) + '</label><select id="f_org" data-f="org">' + d.orgs.map(function (o) { return '<option value="' + esc(o.id) + '"' + (o.id === d.org ? " selected" : "") + ">" + esc(o.name + (o.plan === "free" ? L(" (kostenlos)", " (free)") : o.plan ? L(" (Tarif " + o.plan + ", kostet extra)", " (plan " + o.plan + ", costs extra)") : "")) + "</option>"; }).join("") + '<option value="neu"' + (d.org === "neu" ? " selected" : "") + ">" + esc(L("Neue Organisation anlegen (kostenlos)", "Create a new organization (free)")) + "</option></select></div>" +
      (paid ? '<p class="err">' + esc(L("Diese Organisation hat einen Bezahl-Tarif. Dort kostet jedes weitere Projekt Geld, meist etwa 10 Dollar im Monat. Kostenlos geht es mit einer neuen Organisation.", "This organization is on a paid plan. Every additional project there costs money, usually about 10 dollars a month. A new organization is free.")) + "</p>" : "") : "";
    var inst = up && d.key && S.inst.length ? '<div class="fld"><label for="f_inst">' + esc(L("Eure Gilde", "Your guild")) + '</label><select id="f_inst" data-f="inst">' + S.inst.map(function (o) { var id = o.id + "/" + o.guild; return '<option value="' + esc(id) + '"' + (val("inst", "") === id ? " selected" : "") + ">" + esc((o.guild || o.name) + (o.site ? " (" + o.site.replace(/^https:\/\//, "") + ")" : "")) + "</option>"; }).join("") + "</select></div>" : "";
    return head(up ? L("Eure Datenbank aktualisieren", "Update your database") : L("Eure Datenbank", "Your database"), esc(up ? L("Dafür braucht NexLoot noch einmal einen Schlüssel von Supabase. Melde dich dort mit demselben Konto an wie beim Einrichten.", "NexLoot needs a Supabase key once more. Sign in there with the same account as during setup.") : L("Hier liegen Loot, Raids und Wunschlisten. Sie läuft bei Supabase in deinem eigenen Konto, der kostenlose Tarif reicht.", "This is where loot, raids and wishlists are stored. It runs at Supabase in your own account, the free plan is enough."))) +
      '<ol class="box list">' + row(up ? L("Bei Supabase anmelden", "Sign in to Supabase") : L("Konto anlegen oder anmelden", "Create an account or sign in"), esc(L("Geht mit E-Mail oder GitHub.", "Works with email or GitHub.")), d.key ? st(true, L("erledigt", "done")) : btn(L("Supabase öffnen", "Open Supabase"), "open", "s", ' data-k="sb"')) +
      row(L("Schlüssel erstellen und kopieren", "Create and copy a key"), esc(L("Auf der Seite „Generate new token“ anklicken, als Namen „NexLoot“ eingeben, erstellen und dann „Copy“.", "On the page click “Generate new token”, enter “NexLoot” as the name, create it, then click “Copy”.")), d.key ? st(true, L("erledigt", "done")) : btn(L("Seite öffnen", "Open page"), "open", "gold", ' data-k="sbkey"')) +
      row(L("NexLoot erkennt den Schlüssel von selbst", "NexLoot detects the key automatically"), d.key ? '<span class="mono">' + esc(d.key) + "</span>" : esc(L("Einfügen musst du nichts, kopieren genügt.", "No need to paste anything, copying is enough.")), d.busy === "key" ? st(null, L("wird geprüft …", "checking …")) : d.key ? st(true, L("erkannt", "detected")) : st(null, L("wartet …", "waiting …")), d.key ? (d.pr && !up ? "" : '<button type="button" class="link" data-a="forget" data-k="sb">' + esc(L("Anderen Schlüssel nehmen", "Use another key")) + "</button>") : selfForm("sb", "sbp_…")) + "</ol>" +
      orgs + inst + errBox(err || d.err) + '<p class="note">' + esc(L("Der Schlüssel bleibt auf deinem PC. Am Ende zeigt dir NexLoot, wie du ihn wieder löschst.", "The key stays on your PC. At the end NexLoot shows you how to delete it again.")) + "</p>" + foot(L("Weiter", "Next"), !!d.key && (!up || S.inst.length > 0));
  },
  web: function () {
    var w = S.web, up = S.mode === "update", n = val("site", w.name), f = n === w.freeName ? w.free : "";
    var addr = up ? "" : row(L("Adresse eurer Seite", "Address of your site"), esc(w.url ? L("Die Adresse gehört jetzt euch.", "The address is now yours.") : L("Kurz und leicht zu merken, zum Beispiel der Name eurer Gilde.", "Short and easy to remember, for example your guild’s name.")), "", '<div class="addr"><input type="text" id="f_site" data-f="site" aria-label="' + esc(L("Adresse eurer Seite", "Address of your site")) + '" autocomplete="off" spellcheck="false" value="' + esc(n) + '"' + (w.url ? " disabled" : "") + (self.bad === "taken" || self.bad === "bad" ? ' aria-invalid="true"' : "") + "><span>.netlify.app</span>" +
      (w.url ? st(true, L("angelegt", "created")) : f === "free" ? st(true, L("noch frei", "available")) : f === "taken" ? st(false, L("schon vergeben", "already taken")) : f === "bad" ? st(false, L("nur a bis z, 0 bis 9 und Bindestrich", "only a to z, 0 to 9 and hyphens")) : f === "busy" ? st(null, L("wird geprüft …", "checking …")) : "") + "</div>");
    return head(up ? L("Eure Webseite aktualisieren", "Update your website") : L("Eure Webseite", "Your website"), esc(up ? L("Auch hier braucht NexLoot noch einmal einen Schlüssel, diesmal von Netlify.", "NexLoot needs a key here as well, this time from Netlify.") : L("Hier sieht jeder aus der Gilde Loot, Raids und Setups, am PC und als App am Handy. Sie läuft kostenlos bei Netlify.", "This is where everyone in the guild sees loot, raids and setups, on the PC and as an app on the phone. It runs free of charge at Netlify."))) +
      '<ol class="box list">' + row(up ? L("Bei Netlify anmelden", "Sign in to Netlify") : L("Konto anlegen oder anmelden", "Create an account or sign in"), esc(L("Geht mit E-Mail oder GitHub.", "Works with email or GitHub.")), w.key ? st(true, L("erledigt", "done")) : btn(L("Netlify öffnen", "Open Netlify"), "open", "s", ' data-k="nl"')) +
      row(L("Schlüssel erstellen und kopieren", "Create and copy a key"), w.key ? '<span class="mono">' + esc(w.key) + "</span>" : esc(L("Auf der Seite „New access token“ anklicken, als Namen „NexLoot“ eingeben, „Generate token“ und dann kopieren.", "On the page click “New access token”, enter “NexLoot” as the name, click “Generate token”, then copy it.")), w.busy === "key" ? st(null, L("wird geprüft …", "checking …")) : w.key ? st(true, L("erkannt", "detected")) : btn(L("Seite öffnen", "Open page"), "open", "gold", ' data-k="nlkey"'), w.key ? (w.url && !up ? "" : '<button type="button" class="link" data-a="forget" data-k="nl">' + esc(L("Anderen Schlüssel nehmen", "Use another key")) + "</button>") : selfForm("nl", "nfp_…")) + addr + "</ol>" +
      errBox(err || w.err) + foot(up ? L("Jetzt aktualisieren", "Update now") : L("Weiter", "Next"), !!w.key && (up || !!w.url || f !== "taken" && f !== "bad"));
  },
  discord: function () {
    var d = S.dc, o = S.other;
    return head(L("Anmelden mit Discord", "Sign in with Discord"), esc(L("Deine Leute melden sich auf der Webseite mit Discord an. Dafür legst du einmal eine Anwendung bei Discord an. Das ist der einzige Teil mit etwas Handarbeit.", "Your people sign in to the website with Discord. For this you create an application at Discord once. This is the only part that needs a bit of manual work."))) +
      '<ol class="box list">' + row(L("Anwendung anlegen", "Create an application"), esc(L("Oben rechts „New Application“ anklicken, den Namen eurer Gilde eingeben, „Create“.", "Click “New Application” at the top right, enter your guild’s name, then “Create”.")), btn(L("Discord öffnen", "Open Discord"), "open", d.id ? "s" : "gold", ' data-k="dc"')) +
      row(L("Diese Adresse eintragen", "Enter this address"), esc(L("Links auf „OAuth2“, bei „Redirects“ auf „Add Redirect“, einfügen und unten speichern.", "Click “OAuth2” on the left, “Add Redirect” under “Redirects”, paste it and save at the bottom.")) + '<br><span class="mono">' + esc(d.redirect) + "</span>", btn(copied === "redirect" ? L("Kopiert", "Copied") : L("Kopieren", "Copy"), "copy", "s", ' data-k="redirect"')) +
      row(L("„Client ID“ kopieren", "Copy the “Client ID”"), d.id ? '<span class="mono">' + esc(d.id) + "</span>" : esc(L("Steht auf derselben Seite. NexLoot erkennt sie von selbst.", "It is on the same page. NexLoot detects it automatically.")), d.id ? st(true, L("erkannt", "detected")) : st(null, L("wartet …", "waiting …")), d.id ? '<button type="button" class="link" data-a="forget" data-k="dcid">' + esc(L("Andere nehmen", "Use another one")) + "</button>" : selfForm("dcid", "Client ID")) +
      row(L("„Client Secret“ kopieren", "Copy the “Client Secret”"), esc(L("Direkt daneben: erst „Reset Secret“ anklicken und bestätigen, dann „Copy“.", "Right next to it: click “Reset Secret” and confirm, then “Copy”.")), d.busy ? st(null, L("wird geprüft …", "checking …")) : d.ok ? st(true, L("passt", "matches")) : d.secret ? st(true, L("erkannt", "detected")) : st(null, L("wartet …", "waiting …")), d.secret ? "" : selfForm("dcsec", "Client Secret")) + "</ol>" +
      (o ? '<label class="chk"><input type="checkbox" data-f="takeover"' + (S.takeOver ? " checked" : "") + "><span>" + esc(L("Die Companion-App auf diesem PC läuft schon für „" + o + "“. Hier anhaken, wenn sie auf „" + S.g.guild + "“ umgestellt werden soll. Sonst bleibt sie, wie sie ist.", "The companion app on this PC already runs for “" + o + "”. Check this to switch it to “" + S.g.guild + "”. Otherwise it stays as it is.")) + "</span></label>" : "") +
      errBox(err || d.err) + foot(S.run.done ? L("Weiter", "Next") : L("Alles einrichten", "Set everything up"), d.ok);
  },
  code: function () {
    var c = S.code, g = S.g;
    return head(L("Companion-App für Offiziere", "Companion app for officers"), esc(L("Den Code bekommst du von deinem Gildenleiter. Er beginnt mit „NEXLOOT1:“.", "You get the code from your guild leader. It starts with “NEXLOOT1:”."))) + '<ol class="box list">' +
      row(L("Verbindungscode kopieren", "Copy the connection code"), c.ok ? esc(L("Gilde: ", "Guild: ") + c.guild) : esc(L("Einfach kopieren, NexLoot erkennt ihn von selbst.", "Just copy it, NexLoot detects it automatically.")), c.ok ? st(true, L("gültig", "valid")) : st(null, L("wartet …", "waiting …")), c.ok ? "" : selfForm("code", "NEXLOOT1:…")) + "</ol>" +
      '<div class="grid">' + field("char", L("Dein Name", "Your name"), g.char || (S.wow.sel ? S.wow.sel.char : "")) + "</div>" + wowBox() +
      (S.other ? '<p class="note">' + esc(L("Die Companion-App auf diesem PC läuft bisher für „" + S.other + "“ und wird umgestellt.", "The companion app on this PC currently runs for “" + S.other + "” and will be switched.")) + "</p>" : "") + errBox(err || c.err) + foot(L("Einrichten", "Set up"), c.ok && !!S.wow.sel);
  },
  run: function () {
    var r = S.run, n = r.steps.filter(function (s) { return s.state === "ok" || s.state === "skip"; }).length, all = r.steps.length || 1;
    var t = r.done ? L("Alles eingerichtet", "Everything is set up") : r.err ? L("Hier hakt es", "Something got stuck") : L("Jetzt läuft alles von selbst", "Now everything runs by itself");
    var x = r.done ? L("Die Prüfung hat geklappt: Datenbank, Webseite und Anmeldung antworten.", "The check passed: database, website and sign-in respond.") : r.err ? L("Was schon fertig ist, bleibt fertig.", "What is already finished stays finished.") : L("Lass das Fenster offen, du musst nichts mehr tun.", "Leave this window open, there is nothing left for you to do.");
    if (r.done && S.mode === "code") x = L("Die Companion-App läuft und ist mit eurer Gilde verbunden.", "The companion app is running and connected to your guild.");
    return head(t, esc(x)) + '<div class="bar" role="progressbar" aria-label="' + esc(L("Fortschritt", "Progress")) + '" aria-valuemin="0" aria-valuemax="' + all + '" aria-valuenow="' + n + '"><i style="width:' + Math.max(3, Math.round(n / all * 100)) + '%"></i></div><ol class="box jobs">' +
      r.steps.map(function (s) { var k = { ok: ["fin", "✓", L("fertig", "done")], skip: ["", "–", L("übersprungen", "skipped")], run: ["run", "›", L("läuft …", "running …")], err: ["err2", "!", L("Fehler", "error")] }[s.state] || ["", "·", ""]; return '<li class="' + k[0] + '"><span class="m">' + k[1] + '</span><span class="n">' + esc(s.name) + (s.info ? "<small>" + esc(s.info) + "</small>" : "") + '</span><span class="e">' + k[2] + "</span></li>"; }).join("") + "</ol>" +
      errBox(err || r.err) + '<div class="foot">' + (r.err && !r.on ? btn(L("Zurück", "Back"), "back") + btn(L("Nochmal versuchen", "Try again"), "retry", "gold right") : btn(L("Weiter", "Next"), "next", "right " + (r.done ? "gold" : "off"))) + "</div>";
  },
  extras: function () {
    var X = S.x;
    function card(k, name, text, steps, ready) {
      var x = X[k], open = X.open === k && x.state !== "ok";
      return '<section class="box card' + (open ? " open" : "") + '"><h2>' + esc(name) + "</h2><p>" + esc(text) + "</p>" + (open ? "<ol>" + steps + "</ol>" + (x.err ? '<div class="err" role="alert">' + esc(x.err) + "</div>" : "") : "") + '<div class="do">' +
        (x.state === "ok" ? st(true, L("verbunden", "connected")) : x.state === "busy" ? st(null, L("wird geprüft …", "checking …")) : open ? btn(L("Verbinden", "Connect"), "xsave", ready ? "gold s" : "off s", ' data-k="' + k + '"') + btn(L("Abbrechen", "Cancel"), "xopen", "s", ' data-k="' + k + '"') : btn(L("Verbinden", "Connect"), "xopen", "s", ' data-k="' + k + '"')) + "</div></section>";
    }
    function li(t, r) { return "<li><span>" + esc(t) + "</span>" + (r || "") + "</li>"; }
    var w8 = st(null, L("wartet …", "waiting …")), ok = st(true, L("erkannt", "detected"));
    return head("Extras", esc(L("Alles freiwillig. Du kannst das auch später nachholen.", "All optional. You can also do this later."))) + '<div class="grid">' +
      card("wcl", "Warcraft Logs", L("Logs, Boss-Rekorde und euer Speed-Rang auf der Webseite.", "Logs, boss records and your speed rank on the website."),
        li(L("Auf der Seite „Create Client“ anklicken. Name: NexLoot, Redirect URL: http://localhost, dann „Create“.", "On the page click “Create Client”. Name: NexLoot, redirect URL: http://localhost, then “Create”."), btn(L("Seite öffnen", "Open page"), "open", "s", ' data-k="wcl"')) + li(L("„Client ID“ kopieren", "Copy the “Client ID”"), X.wcl.a ? ok : w8) + li(L("„Client Secret“ kopieren", "Copy the “Client Secret”"), X.wcl.b ? ok : w8) + li("", selfForm("x", "ID / Secret")), X.wcl.a && X.wcl.b) +
      card("rh", "Raid-Helper", L("Anmeldungen aus Discord landen direkt im Raid-Setup.", "Sign-ups from Discord go straight into the raid setup."),
        li(L("In Discord auf eurem Server „/apikey“ eingeben und den Schlüssel von Raid-Helper kopieren.", "Type “/apikey” on your Discord server and copy the key from Raid-Helper."), X.rh.b ? ok : w8) + li(L("In Discord einen Kanal eures Servers mit rechts anklicken und „Link kopieren“ wählen.", "Right-click any channel of your server in Discord and choose “Copy Link”."), X.rh.a ? ok : w8) + li("", selfForm("x", L("Schlüssel oder Link", "Key or link"))), X.rh.a && X.rh.b) +
      card("hook", L("Discord-Kanal", "Discord channel"), L("Loot, Setups und Meilensteine werden von selbst gepostet.", "Loot, setups and milestones are posted automatically."),
        li(L("In Discord beim gewünschten Kanal: Zahnrad, „Integrationen“, „Webhooks“, „Neuer Webhook“, dann „Webhook-URL kopieren“.", "In Discord open the channel’s settings, “Integrations”, “Webhooks”, “New Webhook”, then “Copy Webhook URL”."), X.hook.a ? ok : w8) + li("", selfForm("x", "https://discord.com/api/webhooks/…")), X.hook.a) +
      '<section class="box card"><h2>' + esc(L("Mitteilungen aufs Handy", "Phone notifications")) + "</h2><p>" + esc(L("Setup steht, Platz geändert, Raid in einer Stunde.", "Setup ready, spot changed, raid in one hour.")) + '</p><div class="do">' + (S.run.steps.some(function (s) { return s.id === "push" && s.state === "skip"; }) ? st(null, L("später über „Aktualisieren“", "later via “Update”")) : st(true, L("ist schon dabei", "already included"))) + "</div></section></div>" +
      errBox(err) + '<div class="foot">' + btn(X.wcl.state === "ok" || X.rh.state === "ok" || X.hook.state === "ok" ? L("Weiter", "Next") : L("Ohne Extras weiter", "Continue without extras"), "next", "gold right") + "</div>";
  },
  fertig: function () {
    var e = S.end || {}, host = String(e.url || "").replace(/^https:\/\//, ""), up = S.mode === "update";
    if (S.mode === "code") return head(L("Fertig", "Done"), esc(L("Starte WoW und gib /nex ein. Nach dem Raid einmal ausloggen oder /reload, den Rest macht die Companion-App.", "Start WoW and type /nex. After the raid log out once or type /reload, the companion app does the rest."))) + '<section class="hero"><div><h2>' + esc(L("Eure Webseite", "Your website")) + "</h2><strong>" + esc(host) + "</strong></div>" + btn(L("Seite öffnen", "Open site"), "open", "gold", ' data-k="site"') + '</section><div class="foot">' + btn(L("Schließen", "Close"), "finish", "gold right") + "</div>";
    return "<div class=\"big\">" + head(up ? L("Alles ist aktuell", "Everything is up to date") : L("Fertig, eure Gilde läuft", "Done, your guild is up and running"), esc(up ? L("Webseite und Datenbank sind auf dem neuesten Stand. Eure Daten sind unverändert.", "Website and database are up to date. Your data is unchanged.") : L("Öffne jetzt eure Webseite und melde dich mit Discord an. Du wirst damit der erste Offizier.", "Now open your website and sign in with Discord. This makes you the first officer."))) + "</div>" +
      '<section class="hero"><div><h2>' + esc(L("Eure Webseite", "Your website")) + "</h2><strong>" + esc(host) + "</strong></div>" + btn(e.first ? L("Öffnen und Offizier werden", "Open and become officer") : L("Seite öffnen", "Open site"), "open", "gold", ' data-k="' + (e.first ? "first" : "site") + '"') + "</section>" +
      '<div class="grid">' + (e.code ? '<section class="box card"><h2>' + esc(L("Für deine Offiziere", "For your officers")) + "</h2><p>" + esc(L("Mit diesem Code richten sie ihre Companion-App ein. Bitte nur privat verschicken.", "They use this code to set up their companion app. Please send it privately only.")) + '</p><p class="mono">NEXLOOT1:••••••••••••</p><div class="do">' + btn(copied === "code" ? L("Kopiert", "Copied") : L("Code kopieren", "Copy code"), "copy", "s", ' data-k="code"') + "</div></section>" : "") +
      (up && !e.first ? '<section class="box card"><h2>' + esc(L("Kein Offizier mehr da?", "No officer left?")) + "</h2><p>" + esc(L("Mit einem neuen Einmal-Link wird das nächste Discord-Konto, das ihn öffnet, Offizier.", "With a new one-time link, the next Discord account that opens it becomes an officer.")) + '</p><div class="do">' + btn(L("Neuen Link erstellen", "Create a new link"), "newfirst", "s") + "</div></section>" : "") +
      (up ? "" : '<section class="box card"><h2>' + esc(L("Für alle anderen", "For everyone else")) + "</h2><p>" + esc(L("Addon „NexLoot“ bei CurseForge installieren und auf der Webseite mit Discord anmelden. Mehr brauchen sie nicht.", "Install the addon “NexLoot” from CurseForge and sign in on the website with Discord. That is all they need.")) + '</p><div class="do">' + btn(copied === "text" ? L("Kopiert", "Copied") : L("Text für Discord kopieren", "Copy text for Discord"), "copy", "s", ' data-k="text"') + "</div></section>") +
      '<section class="box card"><h2>' + esc(L("Schlüssel löschen", "Delete the keys")) + "</h2><p>" + esc(L("Die beiden Schlüssel „NexLoot“ brauchst du nicht mehr. Lösche sie auf den Seiten, auf denen du sie erstellt hast.", "You no longer need the two “NexLoot” keys. Delete them on the pages where you created them.")) + '</p><div class="do">' + btn("Supabase", "open", "s", ' data-k="sbkey"') + btn("Netlify", "open", "s", ' data-k="nlkey"') + "</div></section></div>" +
      (up || !e.companion ? "" : '<p class="note">' + esc(L("Im Spiel: /nex öffnet NexLoot. Nach dem Raid einmal ausloggen oder /reload, dann steht alles auf der Webseite.", "In game: /nex opens NexLoot. After the raid log out once or type /reload, then everything appears on the website.")) + "</p>") + errBox(err) + '<div class="foot">' + btn(L("Fertig", "Finish"), "finish", "gold right") + "</div>";
  }
};
function names() { return S.mode === "code" ? [["code", L("Verbindungscode", "Connection code")], ["run", L("Einrichtung", "Setup")], ["fertig", L("Fertig", "Done")]] : S.mode === "update" ? [["db", L("Datenbank", "Database")], ["web", L("Webseite", "Website")], ["run", L("Aktualisierung", "Update")], ["fertig", L("Fertig", "Done")]]
  : [["gilde", L("Deine Gilde", "Your guild")], ["db", L("Datenbank", "Database")], ["web", L("Webseite", "Website")], ["discord", "Discord"], ["run", L("Einrichtung", "Setup")], ["extras", "Extras"], ["fertig", L("Fertig", "Done")]]; }
var lastHtml = "";
function draw() {
  if (!S) return;
  var m = $("main"), h = P[S.page](), first = S.page !== shown, l = names(), cur = l.findIndex(function (x) { return x[0] === S.page; });
  var sh = l.map(function (x, i) { var d = i < cur || S.page === "fertig"; return '<li class="' + (d ? "done" : i === cur ? "now" : "") + '"' + (i === cur ? ' aria-current="step"' : "") + "><span>" + (d ? "✓" : i + 1) + "</span>" + esc(x[1]) + "</li>"; }).join(""); if ($("steps").innerHTML !== sh) $("steps").innerHTML = sh;
  var lh = [["de", "Deutsch"], ["en", "English"]].map(function (x) { return '<button type="button" data-a="lang" data-k="' + x[0] + '" aria-pressed="' + ((S.ui === x[0]) + "") + '">' + x[1] + "</button>"; }).join(""); if ($("lang").innerHTML !== lh) $("lang").innerHTML = lh;
  if (h !== lastHtml) { // Feld und Cursor behalten, wenn nur der Zustand daneben wechselt
    var a = document.activeElement, id = a && a.id, ak = a && a.getAttribute && a.getAttribute("data-a"), kk = a && a.getAttribute && a.getAttribute("data-k"), sel = null; try { if (a && a.selectionStart != null) sel = [a.selectionStart, a.selectionEnd]; } catch (e) { /* egal */ }
    lastHtml = h; m.innerHTML = h;
    if (!first && id && $(id)) { $(id).focus(); try { if (sel) $(id).setSelectionRange(sel[0], sel[1]); } catch (e) { /* egal */ } }
    else if (!first && ak) { var b = m.querySelector('[data-a="' + ak + '"]' + (kk ? '[data-k="' + kk + '"]' : "")); if (b) b.focus(); }
  }
  if (first) { shown = S.page; window.scrollTo(0, 0); m.focus(); if (S.page === "web" && S.web.name && !S.web.url && S.mode === "new") api("free", { name: S.web.name }).then(take, function () { /* egal */ }); }
}
function next() {
  var g = S.g;
  if (S.page === "gilde") return act("guild", { guild: val("guild", g.guild), char: val("char", g.char), region: val("region", g.region), server: val("server", g.server), lang: val("lang", g.lang) });
  if (S.page === "db") return S.mode === "update" ? act("updnext", { id: val("inst", S.inst.length ? S.inst[0].id + "/" + S.inst[0].guild : "") }) : act("dbnext");
  if (S.page === "web") return S.mode === "update" ? act("updnext", { id: S.db.pr + "/" + g.guild }) : act("webnext", { name: val("site", S.web.name) });
  if (S.page === "discord") return act("run");
  if (S.page === "code") return act("codenext", { name: val("char", g.char || (S.wow.sel ? S.wow.sel.char : "")) });
  if (S.page === "run" && !S.run.done) return;
  return act("next");
}
function copy(k) {
  var e = S.end || {}, t = k === "redirect" ? S.dc.redirect : k === "code" ? e.code : L("NexLoot ist da! 1. Addon „NexLoot“ über CurseForge installieren. 2. Auf " + e.url + " mit Discord anmelden und deinen Charakter wählen. Am Handy geht die Seite auch als App.", "NexLoot is here! 1. Install the addon “NexLoot” from CurseForge. 2. Sign in with Discord on " + e.url + " and pick your character. On your phone the site also works as an app.");
  var fin = function () { copied = k; draw(); };
  navigator.clipboard.writeText(t).then(fin, function () { var a = document.createElement("textarea"); a.value = t; document.body.appendChild(a); a.select(); try { document.execCommand("copy"); fin(); } finally { a.remove(); } });
}
document.addEventListener("click", function (ev) {
  var b = ev.target.closest("[data-a]"); if (!b) return; var a = b.getAttribute("data-a"), k = b.getAttribute("data-k");
  if (a === "next") next();
  else if (a === "copy") copy(k);
  else if (a === "self") { self = { open: k }; form.self = ""; draw(); if ($("self")) $("self").focus(); }
  else if (a === "selfgo") selfGo();
  else if (a === "lang") act("lang", { lang: k });
  else if (a === "start") act("start", { mode: k });
  else if (a === "open") act("open", { what: k });
  else if (a === "forget") act("forget", { what: k });
  else if (a === "xopen" || a === "xsave") { if (a === "xopen") self = {}; act(a, { k: k }); }
  else if (a === "finish") act("finish").then(function () { gone(L("Fertig. Du kannst dieses Fenster schließen.", "Done. You can close this window.")); window.close(); });
  else act(a);
});
function selfGo() { var t = (form.self || "").trim(); if (!t) { if ($("self")) $("self").focus(); return; } act("paste", { text: t }).then(function () { if (!err) { self = {}; form.self = ""; draw(); } }); }
document.addEventListener("keydown", function (ev) { if (ev.key !== "Enter" || ev.target.tagName !== "INPUT" || ev.target.type !== "text") return; ev.preventDefault(); if (ev.target.id === "self") selfGo(); else next(); });
var freeT;
document.addEventListener("input", function (ev) {
  var f = ev.target.getAttribute("data-f"); if (!f) return;
  if (f === "takeover") { act("takeover", { on: ev.target.checked }); return; }
  form[f] = ev.target.value;
  if (err && f !== "wow") { err = ""; self.bad = ""; draw(); } // wird gerade verbessert
  if (f === "wow") { form = {}; act("wow", { i: ev.target.value }); }
  else if (f === "org") act("org", { id: ev.target.value });
  else if (f === "site") { clearTimeout(freeT); freeT = setTimeout(function () { api("free", { name: form.site }).then(take, function () { /* egal */ }); }, 500); }
  else if (f === "guild") draw();
});
window.addEventListener("pagehide", function () { navigator.sendBeacon("/api/bye", TOKEN); });
document.addEventListener("visibilitychange", function () { if (!document.hidden) poll(); });
if (!TOKEN) gone("Bitte starte NexLoot Setup.exe. / Please start NexLoot Setup.exe.");
else { poll(); poll.t = setInterval(poll, 700); new EventSource("/live?t=" + TOKEN); } // (die offene Verbindung zeigt dem Programm, dass das Fenster noch da ist)
