using System;
using System.Collections.Generic;
using System.IO;
using System.Net;
using System.Net.Sockets;
using System.Text;
using System.Threading;

namespace NexLootSetup
{
    // Winziger Webserver nur für diesen PC (127.0.0.1): zeigt die Oberfläche und nimmt ihre Klicks an.
    // Jeder Aufruf braucht das geheime Wort dieses Starts; andere Webseiten im Browser kommen damit nicht heran.
    public class LocalServer
    {
        public readonly int Port; public readonly string Token = Program.Random(40);
        readonly TcpListener l; readonly Payload p; readonly Func<string, object, object> api; readonly Action<int> live;
        public LocalServer(Payload p, Func<string, object, object> api, Action<int> live)
        {
            this.p = p; this.api = api; this.live = live; l = new TcpListener(IPAddress.Loopback, 0); l.Start(16); Port = ((IPEndPoint)l.LocalEndpoint).Port;
            new Thread(Loop) { IsBackground = true, Name = "Webserver" }.Start();
        }
        public string Url { get { return "http://localhost:" + Port + "/#t=" + Token; } }
        void Loop()
        {
            while (true)
            {
                TcpClient c; try { c = l.AcceptTcpClient(); } catch (SocketException) { return; }
                new Thread(delegate () { try { using (c) Serve(c); } catch (IOException) { } catch (SocketException) { } catch (ObjectDisposedException) { } }) { IsBackground = true }.Start();
            }
        }
        void Serve(TcpClient c)
        {
            c.ReceiveTimeout = 15000; c.SendTimeout = 15000; var s = c.GetStream();
            var head = new List<byte>(1024); int b;
            while ((b = s.ReadByte()) >= 0)
            {
                head.Add((byte)b); int n = head.Count;
                if (n > 32768) { Send(s, 431, "text/plain", new byte[0]); return; }
                if (n >= 4 && head[n - 1] == 10 && head[n - 2] == 13 && head[n - 3] == 10 && head[n - 4] == 13) break;
            }
            var lines = Encoding.ASCII.GetString(head.ToArray()).Split(new[] { "\r\n" }, StringSplitOptions.None); var q = lines[0].Split(' '); if (q.Length < 3) return;
            var h = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            for (int i = 1; i < lines.Length; i++) { int k = lines[i].IndexOf(':'); if (k > 0) h[lines[i].Substring(0, k)] = lines[i].Substring(k + 1).Trim(); }
            string host; h.TryGetValue("Host", out host);
            if (host != "localhost:" + Port && host != "127.0.0.1:" + Port) { Send(s, 421, "text/plain", new byte[0]); return; }
            string path = q[1].Split('?')[0];
            if (path == "/live" && q[0] == "GET" && q[1] == "/live?t=" + Token) { Live(s); return; }
            if (q[0] == "GET" || q[0] == "HEAD")
            {
                string f = path == "/" ? "index.html" : path.TrimStart('/'); var d = p.Get("ui/" + f);
                if (d == null) Send(s, 404, "text/plain", new byte[0]); else Send(s, 200, Mime(f), d);
                return;
            }
            string t; h.TryGetValue("X-NexLoot", out t);
            string len; int size = 0; if (h.TryGetValue("Content-Length", out len)) int.TryParse(len, out size);
            if (size < 0 || size > 1000000) { Send(s, 413, "text/plain", new byte[0]); return; }
            var body = new byte[size]; int at = 0; while (at < size) { int n = s.Read(body, at, size - at); if (n <= 0) return; at += n; }
            string txt = Encoding.UTF8.GetString(body);
            if (path == "/api/bye" && txt == Token) { api("bye", null); Send(s, 204, "text/plain", new byte[0]); return; }                      // sendBeacon beim Schließen kann keinen eigenen Kopf mitschicken
            if (q[0] != "POST" || t != Token || !path.StartsWith("/api/")) { Send(s, 403, "text/plain", new byte[0]); return; }
            object r; int code = 200;
            try { r = api(path.Substring(5), Json.TryParse(txt)); }
            catch (UserEx e) { code = 400; r = Json.Obj("error", e.Message, "id", e.Id); }
            catch (NetEx e) { code = 400; Program.Log("Netz: " + e.Message); r = Json.Obj("error", Program.T("Keine Verbindung ins Internet. Bitte versuche es gleich noch einmal.", "No internet connection. Please try again in a moment."), "id", "net"); }
            catch (Exception e) { code = 500; Program.Log("Fehler in " + path + ": " + e); r = Json.Obj("error", Program.T("Da ist etwas schiefgegangen: ", "Something went wrong: ") + e.Message, "id", ""); }
            Send(s, code, "application/json; charset=utf-8", Encoding.UTF8.GetBytes(Json.Write(r)));
        }
        // Bleibt offen, solange das Fenster da ist. Reißt die Verbindung ab, ist es zu.
        void Live(Stream s)
        {
            var h = Encoding.ASCII.GetBytes("HTTP/1.1 200 X\r\nContent-Type: text/event-stream\r\nCache-Control: no-store\r\nConnection: close\r\n\r\nretry: 1000\n\n"); var z = Encoding.ASCII.GetBytes(":\n\n");
            live(1); try { s.Write(h, 0, h.Length); while (true) { s.Flush(); Thread.Sleep(1000); s.Write(z, 0, z.Length); } } finally { live(-1); }
        }
        static string Mime(string f)
        {
            switch (Path.GetExtension(f)) { case ".html": return "text/html; charset=utf-8"; case ".js": return "text/javascript; charset=utf-8"; case ".css": return "text/css; charset=utf-8"; case ".png": return "image/png"; case ".woff2": return "font/woff2"; case ".svg": return "image/svg+xml"; case ".ico": return "image/x-icon"; default: return "application/octet-stream"; }
        }
        static void Send(Stream s, int code, string type, byte[] d)
        {
            var h = Encoding.ASCII.GetBytes("HTTP/1.1 " + code + " X\r\nContent-Type: " + type + "\r\nContent-Length: " + d.Length + "\r\nCache-Control: no-store\r\nX-Content-Type-Options: nosniff\r\nReferrer-Policy: no-referrer\r\n" +
                "Content-Security-Policy: default-src 'self'; img-src 'self' data:; style-src 'self' 'unsafe-inline'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'\r\nX-Frame-Options: DENY\r\nConnection: close\r\n\r\n");
            s.Write(h, 0, h.Length); s.Write(d, 0, d.Length); s.Flush();
        }
    }
}
