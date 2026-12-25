using System;
using System.Collections.Generic;
using System.IO;
using System.Net;
using System.Text;
using System.Threading;

namespace NexLootSetup
{
    public class Res
    {
        public int Code; public string Text = ""; public object J;
        public bool Ok { get { return Code >= 200 && Code < 300; } }
        // Fehlertext des Dienstes, möglichst lesbar
        public string Why()
        {
            string m = Json.Str(J, "message"); if (m == "") m = Json.Str(J, "msg"); if (m == "") m = Json.Str(J, "error_description"); if (m == "") m = Json.Str(J, "error", "message"); if (m == "") m = Json.Str(J, "error");
            if (m == "" && Json.Get(J, "message") is List<object>) m = Json.Str(J, "message", 0);
            if (m == "" && Json.Get(J, "errors") != null) m = Json.Write(Json.Get(J, "errors"));
            if (m == "") m = Text.Length > 200 || Text.TrimStart().StartsWith("<") ? "" : Text.Trim();
            if (m.Length > 300) m = m.Substring(0, 300) + " …";
            return m;
        }
    }
    public class NetEx : Exception { public NetEx(string m) : base(m) { } }
    // Ein Fehler, den der Mensch vor dem Bildschirm verstehen und beheben kann
    public class UserEx : Exception { public string Id = ""; public UserEx(string m) : base(m) { } public UserEx(string m, string id) : base(m) { Id = id; } }

    public static class Web
    {
        public static void Init()
        {
            ServicePointManager.SecurityProtocol = SecurityProtocolType.Tls12;
            ServicePointManager.DefaultConnectionLimit = 8; ServicePointManager.Expect100Continue = false;
        }
        public static Res Call(string method, string url, string token, byte[] body, string ctype, int timeoutMs, params string[] headers)
        {
            var q = (HttpWebRequest)WebRequest.Create(Program.Map(url));
            q.Method = method; q.Timeout = timeoutMs; q.ReadWriteTimeout = timeoutMs; q.UserAgent = "NexLoot-Setup/" + Program.Version; q.Accept = "application/json"; q.AllowAutoRedirect = false;
            if (!string.IsNullOrEmpty(token)) q.Headers["Authorization"] = "Bearer " + token;
            for (int i = 0; i + 1 < headers.Length; i += 2) q.Headers[headers[i]] = headers[i + 1];
            try
            {
                if (body != null) { q.ContentType = ctype; q.ContentLength = body.Length; using (var s = q.GetRequestStream()) s.Write(body, 0, body.Length); }
                else if (method != "GET" && method != "HEAD") q.ContentLength = 0;
                using (var r = (HttpWebResponse)q.GetResponse()) return Read(r);
            }
            catch (WebException e)
            {
                var r = e.Response as HttpWebResponse;
                if (r == null) throw new NetEx(e.Status + ": " + e.Message);
                using (r) return Read(r);
            }
            catch (IOException e) { throw new NetEx(e.Message); }
        }
        static Res Read(HttpWebResponse r)
        {
            var x = new Res { Code = (int)r.StatusCode };
            using (var s = r.GetResponseStream()) if (s != null) using (var t = new StreamReader(s, Encoding.UTF8)) x.Text = t.ReadToEnd();
            x.J = Json.TryParse(x.Text);
            return x;
        }
        public static Res Get(string url, string token, int timeoutMs = 30000, params string[] headers) { return Call("GET", url, token, null, null, timeoutMs, headers); }
        public static Res Send(string method, string url, string token, object json, int timeoutMs = 60000, params string[] headers)
        { return Call(method, url, token, Encoding.UTF8.GetBytes(Json.Write(json)), "application/json", timeoutMs, headers); }

        // Wiederholt bei Netzproblemen, Überlastung (429) und Serverfehlern (5xx)
        public static Res Retry(int tries, Func<Res> f)
        {
            for (int n = 1; ; n++)
            {
                try
                {
                    var r = f();
                    if (n >= tries || !(r.Code == 429 || r.Code >= 500)) return r;
                }
                catch (NetEx) { if (n >= tries) throw; }
                Thread.Sleep(Program.Speed(Math.Min(15000, 1500 * n * n)));
            }
        }
        public static byte[] Multipart(string boundary, params object[] parts) // Name, Dateiname oder null, Typ, Inhalt (string oder byte[])
        {
            var m = new MemoryStream();
            Action<string> w = delegate (string s) { var b = Encoding.UTF8.GetBytes(s); m.Write(b, 0, b.Length); };
            for (int i = 0; i + 3 < parts.Length; i += 4)
            {
                w("--" + boundary + "\r\nContent-Disposition: form-data; name=\"" + parts[i] + "\"" + (parts[i + 1] != null ? "; filename=\"" + parts[i + 1] + "\"" : "") + "\r\nContent-Type: " + parts[i + 2] + "\r\n\r\n");
                var d = parts[i + 3] as byte[] ?? Encoding.UTF8.GetBytes((string)parts[i + 3]); m.Write(d, 0, d.Length); w("\r\n");
            }
            w("--" + boundary + "--\r\n"); return m.ToArray();
        }
    }
}
