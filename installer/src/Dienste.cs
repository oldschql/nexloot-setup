using System;
using System.Collections.Generic;
using System.Text;
using System.Threading;

namespace NexLootSetup
{
    // Supabase: Projekt anlegen und einrichten (Management API, mit dem Schlüssel des Gildenleiters)
    public class Supabase
    {
        const string Api = "https://api.supabase.com/v1";
        readonly string key;
        public Supabase(string key) { this.key = key; }
        static string T(string de, string en) { return Program.T(de, en); }

        Res Check(Res r, string what)
        {
            if (r.Ok) return r;
            if (r.Code == 401) throw new UserEx(T("Supabase nimmt den Schlüssel nicht an. Bitte erstelle einen neuen und kopiere ihn.", "Supabase does not accept the key. Please create a new one and copy it."), "sbkey");
            string why = r.Why();
            if (why.IndexOf("maximum limits", StringComparison.OrdinalIgnoreCase) >= 0 || why.IndexOf("project limit", StringComparison.OrdinalIgnoreCase) >= 0)
                throw new UserEx(T("Im kostenlosen Tarif von Supabase gehen zwei Projekte, und beide sind belegt. Halte dort eins an oder lösche eins und versuche es noch einmal.", "Supabase’s free plan allows two projects and both are in use. Pause or delete one there, then try again."), "limit");
            throw new UserEx("Supabase, " + what + ": " + (why == "" ? "HTTP " + r.Code : why + " (" + r.Code + ")"));
        }
        public List<object> Orgs() { return Json.List(Check(Web.Retry(3, () => Web.Get(Api + "/organizations", key)), T("Konto lesen", "reading the account")).J); }
        // Tarif einer Organisation (free, pro, team ...); "" = nicht feststellbar
        public string PlanOf(string slug) { try { return Json.Str(Check(Web.Retry(2, () => Web.Get(Api + "/organizations/" + Uri.EscapeDataString(slug), key)), "Tarif").J, "plan"); } catch (UserEx) { return ""; } }
        public List<object> Projects() { return Json.List(Check(Web.Retry(3, () => Web.Get(Api + "/projects", key)), T("Projekte lesen", "reading projects")).J); }
        // Kennung (slug) der Organisation, in der das Projekt liegen soll; ohne Organisation wird eine angelegt
        public string Org(string wish, string guild)
        {
            if (wish != "" && wish != "neu") foreach (var o in Orgs()) if (Json.Str(o, "slug") == wish || Json.Str(o, "id") == wish) return Slug(o);
            return Slug(Check(Web.Send("POST", Api + "/organizations", key, Json.Obj("name", guild)), T("Organisation anlegen", "creating the organization")).J);
        }
        public static string Slug(object o) { string s = Json.Str(o, "slug"); return s == "" ? Json.Str(o, "id") : s; }
        public static string Ref(object p) { string s = Json.Str(p, "ref"); return s == "" ? Json.Str(p, "id") : s; }
        public string Create(string org, string name, string region)
        {
            string code = region == "eu" ? "emea" : region == "us" ? "americas" : "apac";
            var r = Check(Web.Send("POST", Api + "/projects", key, Json.Obj("name", name, "organization_slug", org, "db_pass", Program.Random(28), "region_selection", Json.Obj("type", "smartGroup", "code", code)), 90000), T("Projekt anlegen", "creating the project"));
            string id = Ref(r.J); if (id == "") throw new UserEx(T("Supabase hat keine Projekt-Nummer geliefert. Bitte versuche es noch einmal.", "Supabase returned no project id. Please try again."));
            return id;
        }
        public string Status(string pr) { return Json.Str(Check(Web.Retry(4, () => Web.Get(Api + "/projects/" + pr, key)), T("Projekt lesen", "reading the project")).J, "status"); }
        // Wartet, bis die Datenbank läuft und Abfragen annimmt
        public void WaitReady(string pr, Action<string> say)
        {
            var end = DateTime.UtcNow.AddMinutes(12); string st = "";
            while (true)
            {
                st = Status(pr);
                if (st == "ACTIVE_HEALTHY") { try { Sql(pr, "select 1"); return; } catch (UserEx) { if (DateTime.UtcNow > end) throw; } }
                else if (st == "INACTIVE" || st == "PAUSED") { Check(Web.Send("POST", Api + "/projects/" + pr + "/restore", key, Json.Obj()), T("Projekt wecken", "waking up the project")); say(T("Die Datenbank war angehalten und startet wieder.", "The database was paused and is starting again.")); }
                else if (st == "REMOVED" || st == "GOING_DOWN" || st == "INIT_FAILED") throw new UserEx(T("Das Projekt bei Supabase läuft nicht (Zustand ", "The Supabase project is not running (state ") + st + ").");
                if (DateTime.UtcNow > end) throw new UserEx(T("Die Datenbank startet ungewöhnlich lange. Warte ein paar Minuten und klicke dann auf „Nochmal versuchen“.", "The database is taking unusually long to start. Wait a few minutes, then click “Try again”."));
                Thread.Sleep(Program.Speed(5000));
            }
        }
        // Öffentlicher Schlüssel für die Webseite (niemals der geheime)
        public string PublicKey(string pr)
        {
            for (int n = 0; n < 24; n++)
            {
                var l = Json.List(Check(Web.Retry(3, () => Web.Get(Api + "/projects/" + pr + "/api-keys?reveal=true", key)), T("Schlüssel lesen", "reading the keys")).J);
                foreach (var k in l) if (Json.Str(k, "type") == "publishable" && Json.Str(k, "api_key").StartsWith("sb_publishable_")) return Json.Str(k, "api_key");
                foreach (var k in l) if (Json.Str(k, "name") == "anon" && Json.Str(k, "api_key").StartsWith("eyJ")) return Json.Str(k, "api_key");
                Thread.Sleep(Program.Speed(5000));
            }
            throw new UserEx(T("Supabase liefert den öffentlichen Schlüssel noch nicht. Bitte versuche es gleich noch einmal.", "Supabase does not provide the public key yet. Please try again in a moment."));
        }
        public object Sql(string pr, string sql)
        { return Check(Web.Retry(5, () => Web.Send("POST", Api + "/projects/" + pr + "/database/query", key, Json.Obj("query", sql), 120000)), T("Datenbank", "database")).J; }
        public static string Lit(string s) { return "'" + s.Replace("'", "''") + "'"; }
        // Anmeldung mit Discord einschalten; Anmeldung mit E-Mail aus (die Webseite nutzt nur Discord)
        public void Auth(string pr, string site, string id, string secret)
        {
            var o = Json.Obj("site_url", site, "uri_allow_list", site + "," + site + "/**");
            if (id != "") { o["external_discord_enabled"] = true; o["external_discord_client_id"] = id; if (secret != "") o["external_discord_secret"] = secret; o["external_discord_email_optional"] = true; o["external_email_enabled"] = false; }
            Check(Web.Retry(4, () => Web.Send("PATCH", Api + "/projects/" + pr + "/config/auth", key, o)), T("Anmeldung einrichten", "setting up sign-in"));
        }
        public void Deploy(string pr, string name, string source)
        {
            string b = "----NexLoot" + Program.Random(20);
            var body = Web.Multipart(b, "metadata", null, "application/json", Json.Write(Json.Obj("name", name, "entrypoint_path", "index.ts", "verify_jwt", false)), "file", "index.ts", "application/typescript", source);
            Check(Web.Retry(4, () => Web.Call("POST", Api + "/projects/" + pr + "/functions/deploy?slug=" + name, key, body, "multipart/form-data; boundary=" + b, 120000)), T("Funktion hochladen", "uploading the function"));
        }
        public static string Url(string pr) { return "https://" + pr + ".supabase.co"; }
        // Funktion der Datenbank so aufrufen wie die Webseite: nur mit dem öffentlichen Schlüssel
        public static Res Rpc(string url, string anon, string fn, object args)
        {
            var h = new List<string> { "apikey", anon };
            return Web.Retry(3, () => Web.Call("POST", url + "/rest/v1/rpc/" + fn, anon.StartsWith("eyJ") ? anon : null, Encoding.UTF8.GetBytes(Json.Write(args)), "application/json", 30000, h.ToArray()));
        }
    }

    // Netlify: Seite anlegen und hochladen
    public class Netlify
    {
        const string Api = "https://api.netlify.com/api/v1";
        readonly string key;
        public Netlify(string key) { this.key = key; }
        static string T(string de, string en) { return Program.T(de, en); }
        Res Check(Res r, string what)
        {
            if (r.Ok) return r;
            if (r.Code == 401) throw new UserEx(T("Netlify nimmt den Schlüssel nicht an. Bitte erstelle einen neuen und kopiere ihn.", "Netlify does not accept the key. Please create a new one and copy it."), "nlkey");
            string why = r.Why(); throw new UserEx("Netlify, " + what + ": " + (why == "" ? "HTTP " + r.Code : why + " (" + r.Code + ")"));
        }
        public string User() { var j = Check(Web.Retry(3, () => Web.Get(Api + "/user", key)), T("Konto lesen", "reading the account")).J; string n = Json.Str(j, "full_name"); return n == "" ? Json.Str(j, "slug") : n; }
        public static bool ValidName(string n) { return System.Text.RegularExpressions.Regex.IsMatch(n, "^[a-z0-9]([a-z0-9-]{1,58}[a-z0-9])$"); }
        // Ist die Adresse noch frei? true, false oder null (nicht feststellbar)
        public static bool? Free(string name)
        {
            try { var r = Web.Get("https://" + name + ".netlify.app/", null, 12000); return r.Code == 404 ? true : r.Code < 400 || r.Code == 401 ? (bool?)false : null; }
            catch (NetEx) { return null; }
        }
        public object Create(string name)
        {
            string slug = ""; foreach (var a in Json.List(Check(Web.Retry(3, () => Web.Get(Api + "/accounts", key)), T("Konto lesen", "reading the account")).J)) { slug = Json.Str(a, "slug"); if (slug != "") break; }
            var r = Web.Send("POST", Api + (slug == "" ? "" : "/" + slug) + "/sites", key, Json.Obj("name", name));
            if (r.Code == 422) throw new UserEx(T("Diese Adresse gibt es schon. Bitte nimm eine andere.", "This address is already taken. Please choose another one."), "taken");
            return Check(r, T("Seite anlegen", "creating the site")).J;
        }
        public object Site(string id) { return Check(Web.Retry(3, () => Web.Get(Api + "/sites/" + Uri.EscapeDataString(id), key)), T("Seite lesen", "reading the site")).J; }
        public List<object> Sites() { return Json.List(Check(Web.Retry(3, () => Web.Get(Api + "/sites?filter=all&per_page=100", key)), T("Seiten lesen", "reading the sites")).J); }
        public static string Url(object site) { string u = Json.Str(site, "ssl_url"); if (u == "") u = Json.Str(site, "url"); if (u.StartsWith("http://")) u = "https://" + u.Substring(7); return u.TrimEnd('/'); }
        public void Upload(string id, byte[] zip, Action<string> say)
        {
            var d = Check(Web.Retry(4, () => Web.Call("POST", Api + "/sites/" + id + "/deploys", key, zip, "application/zip", 180000)), T("Hochladen", "uploading")).J;
            string dep = Json.Str(d, "id"); var end = DateTime.UtcNow.AddMinutes(6);
            while (true)
            {
                string st = Json.Str(d, "state");
                if (st == "ready") return;
                if (st == "error" || st == "rejected") throw new UserEx("Netlify: " + (Json.Str(d, "error_message") == "" ? T("Hochladen hat nicht geklappt.", "the upload failed.") : Json.Str(d, "error_message")));
                if (DateTime.UtcNow > end) throw new UserEx(T("Netlify braucht ungewöhnlich lange. Klicke gleich auf „Nochmal versuchen“.", "Netlify is taking unusually long. Click “Try again” in a moment."));
                Thread.Sleep(Program.Speed(2000));
                d = Check(Web.Retry(4, () => Web.Get(Api + "/deploys/" + dep, key)), T("Hochladen", "uploading")).J;
            }
        }
    }
}
