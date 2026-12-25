using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Threading;

[assembly: AssemblyTitle("NexLoot Setup")]
[assembly: AssemblyProduct("NexLoot Setup")]
[assembly: AssemblyDescription("Richtet NexLoot für eine Gilde ein: Addon, Webseite und Datenbank")]
[assembly: AssemblyCompany("NexLoot")]
[assembly: AssemblyCopyright("MIT License")]
[assembly: AssemblyVersion("1.0.0.0")]
[assembly: AssemblyFileVersion("1.0.0.0")]
[assembly: System.Runtime.Versioning.TargetFramework(".NETFramework,Version=v4.8", FrameworkDisplayName = ".NET Framework 4.8")]

namespace NexLootSetup
{
    public static class Program
    {
        public const string Version = "1.0.0";
        public static bool En = !System.Globalization.CultureInfo.CurrentUICulture.TwoLetterISOLanguageName.Equals("de", StringComparison.OrdinalIgnoreCase);
        public static bool Windows { get { return Path.DirectorySeparatorChar == '\\'; } }
        public static string T(string de, string en) { return En ? en : de; }
        public static long Unix() { return (long)(DateTime.UtcNow - new DateTime(1970, 1, 1, 0, 0, 0, DateTimeKind.Utc)).TotalSeconds; }
        // Zufall für Passwörter und Einmal-Codes: Buchstaben und Ziffern ohne Verwechsler
        public static string Random(int n)
        {
            const string z = "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789"; var c = new char[n]; var b = new byte[1];
            using (var r = new RNGCryptoServiceProvider()) for (int i = 0; i < n;) { r.GetBytes(b); if (b[0] < 256 - 256 % z.Length) c[i++] = z[b[0] % z.Length]; }
            return new string(c);
        }
        static readonly object logLock = new object();
        // Protokoll zum Nachsehen bei Fehlern: %LOCALAPPDATA%\NexLoot Setup\protokoll.txt, ohne Schlüssel
        public static void Log(string s)
        {
            s = System.Text.RegularExpressions.Regex.Replace(s, @"\b(sbp|nfp)_[A-Za-z0-9_-]+|NEXLOOT1:\S+|webhooks/\d+/\S+", "…");
            lock (logLock) try { string d = Path.Combine(Dir(Environment.SpecialFolder.LocalApplicationData), "NexLoot Setup"); Directory.CreateDirectory(d); File.AppendAllText(Path.Combine(d, "protokoll.txt"), DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss") + "  " + s + Environment.NewLine); } catch (Exception) { }
        }

#if TEST
        // Nur für die Tests: nachgebaute Dienste statt der echten, eigener Ordner, kürzere Wartezeiten
        static readonly string[] map = (Environment.GetEnvironmentVariable("NEX_MAP") ?? "").Split(new[] { ' ' }, StringSplitOptions.RemoveEmptyEntries);
        public static string Map(string url) { for (int i = 0; i + 1 < map.Length; i += 2) if (System.Text.RegularExpressions.Regex.IsMatch(url, map[i])) return System.Text.RegularExpressions.Regex.Replace(url, map[i], map[i + 1]); throw new NetEx("Test: keine Umleitung für " + url); }
        public static int Speed(int ms) { return Math.Max(20, ms / 40); }
        public static readonly bool Echt = Environment.GetEnvironmentVariable("NEX_ECHT") == "1"; // auf dem Windows-Prüfrechner: echte Ordner und echte Zwischenablage
        public static string Dir(Environment.SpecialFolder f) { return Echt ? Environment.GetFolderPath(f) : Path.Combine(Environment.GetEnvironmentVariable("NEX_HOME"), f.ToString()); }
        public static string[] TestRoots() { var s = Environment.GetEnvironmentVariable("NEX_WOW"); return s != null ? s.Split(';') : Echt ? null : new string[0]; }
#else
        public static string Map(string url) { return url; }
        public static int Speed(int ms) { return ms; }
        public static string Dir(Environment.SpecialFolder f) { return Environment.GetFolderPath(f); }
        public static string[] TestRoots() { return null; }
#endif

        // Fenster, Browser, Zwischenablage und Ende des Programms
        public class Host
        {
            public Flow Flow; public LocalServer Srv; long seen = Now(), bye; uint clip; bool recheck; readonly ManualResetEvent end = new ManualResetEvent(false);
            readonly Queue<Action> sta = new Queue<Action>();
            static long Now() { return DateTime.UtcNow.Ticks / 10000; }
            bool met; public void Seen() { seen = Now(); bye = 0; }
            public void Met() { if (!met) { met = true; Log("Fenster verbunden"); } Seen(); }
            public void Bye() { bye = Now(); }
            int live; bool ever; long liveEnd; readonly object lk = new object();
            public void Live(int d) { lock (lk) { live += d; if (d > 0) ever = true; if (live == 0) liveEnd = Now(); } }
            public void Quit() { new Timer(delegate { end.Set(); }, null, 600, Timeout.Infinite); }
            public void Recheck() { recheck = true; }
            public void Open(string link)
            {
                string url = Flow.Resolve(link); if (!url.StartsWith("https://")) throw new UserEx("?");
#if TEST
                File.AppendAllText(Path.Combine(Environment.GetEnvironmentVariable("NEX_HOME"), "geoeffnet.txt"), url + "\n");
#else
                Process.Start(new ProcessStartInfo(url) { UseShellExecute = true });
#endif
            }
            public string Folder(string title)
            {
#if TEST
                return Environment.GetEnvironmentVariable("NEX_PICK");
#else
                string r = null; var ok = new ManualResetEvent(false);
                lock (sta) sta.Enqueue(delegate { try { using (var d = new System.Windows.Forms.FolderBrowserDialog { Description = title, ShowNewFolderButton = false }) using (var f = new System.Windows.Forms.Form { TopMost = true, ShowInTaskbar = false, Opacity = 0, StartPosition = System.Windows.Forms.FormStartPosition.CenterScreen, Width = 1, Height = 1 }) { f.Show(); f.Activate(); if (d.ShowDialog(f) == System.Windows.Forms.DialogResult.OK) r = d.SelectedPath; } } finally { ok.Set(); } });
                ok.WaitOne(); return r;
#endif
            }
            [DllImport("user32.dll")] static extern uint GetClipboardSequenceNumber();
            string ClipText()
            {
#if TEST
                if (!Echt) { string f = Path.Combine(Environment.GetEnvironmentVariable("NEX_HOME"), "zwischenablage.txt"); if (!File.Exists(f)) return ""; string t = File.ReadAllText(f); if (!recheck && t == last) return ""; last = t; return t; }
#endif
                uint n = GetClipboardSequenceNumber(); if (n == clip && !recheck) return ""; clip = n;
                try { return System.Windows.Forms.Clipboard.ContainsText() ? System.Windows.Forms.Clipboard.GetText() : ""; } catch (ExternalException) { clip = 0; return ""; }
            }
#if TEST
            string last = "";
#endif
            void Sta()
            {
                while (true)
                {
                    Action a = null; lock (sta) if (sta.Count > 0) a = sta.Dequeue();
                    try
                    {
                        if (a != null) a();
                        else if (Flow.Waiting) { bool r = recheck; string t = ClipText(); if (r) recheck = false; if (t != "" || r) Flow.Clip(t); }
                    }
                    catch (Exception e) { Log("Zwischenablage: " + e.Message); }
                    Thread.Sleep(350);
                }
            }
            static string Edge()
            {
                foreach (string k in new[] { "msedge.exe", "chrome.exe" })
                {
                    foreach (string h in new[] { "HKEY_LOCAL_MACHINE", "HKEY_CURRENT_USER" }) { try { var s = Microsoft.Win32.Registry.GetValue(h + @"\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\" + k, "", null) as string; if (s != null && File.Exists(s.Trim('"'))) return s.Trim('"'); } catch (Exception) { } }
                }
                foreach (string v in new[] { "ProgramFiles(x86)", "ProgramFiles" }) { string f = Path.Combine(Environment.GetEnvironmentVariable(v) ?? "", @"Microsoft\Edge\Application\msedge.exe"); if (File.Exists(f)) return f; }
                return null;
            }
            public void Show()
            {
                Seen(); string e = Windows ? Edge() : null;
                try { if (e != null) { Process.Start(new ProcessStartInfo(e, "--app=" + Srv.Url + " --window-size=1100,780") { UseShellExecute = false }); return; } } catch (Exception x) { Log("Fenster: " + x.Message); }
                if (Windows) Process.Start(new ProcessStartInfo(Srv.Url) { UseShellExecute = true });
            }
            public void Loop(EventWaitHandle again)
            {
                var t = new Thread(Sta) { IsBackground = true, Name = "Zwischenablage" }; t.SetApartmentState(ApartmentState.STA); t.Start();
                while (!end.WaitOne(500))
                {
                    if (again != null && again.WaitOne(0)) Show();
                    long n = Now(); if (Flow.Busy) continue; bool open; long since; lock (lk) { open = live > 0; since = ever && !open ? n - liveEnd : -1; }
                    if (bye > 0 && n - bye > Speed(5000) + 500 || since > 8000 || !open && n - seen > 180000) return;     // Fenster zu (ein neu geladenes meldet sich nach einer Sekunde wieder)
                }
            }
        }

        [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindow(string cls, string title);
        [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
        [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int how);
        [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
        static bool Front() { IntPtr h = FindWindow(null, "NexLoot Setup"); if (h == IntPtr.Zero) return false; if (IsIconic(h)) ShowWindow(h, 9); SetForegroundWindow(h); return true; }

        [STAThread]
        static int Main(string[] args)
        {
            try
            {
                bool neu; EventWaitHandle again = null; Mutex one = null;
                if (Windows)
                {
                    one = new Mutex(true, @"Local\NexLootSetup", out neu); again = new EventWaitHandle(false, EventResetMode.AutoReset, @"Local\NexLootSetupZeigen");
                    if (!neu) { if (!Front()) again.Set(); return 0; }                            // läuft schon: dessen Fenster nach vorn holen, sonst neu öffnen
                }
                Web.Init(); var p = new Payload(); var h = new Host(); h.Flow = new Flow(p, h); h.Srv = new LocalServer(p, h.Flow.Api, h.Live);
                Log("Start, Version " + Version);
                if (args.Contains("--adresse")) Console.WriteLine(h.Srv.Url); else h.Show();
                h.Loop(again); Log("Ende"); GC.KeepAlive(one); return 0;
            }
            catch (Exception e)
            {
                Log("Abbruch: " + e);
#if !TEST
                System.Windows.Forms.MessageBox.Show(T("NexLoot Setup konnte nicht starten: ", "NexLoot Setup could not start: ") + e.Message, "NexLoot Setup");
#else
                Console.Error.WriteLine(e);
#endif
                return 1;
            }
        }
    }
}
