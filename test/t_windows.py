"""Auf einem echten Windows (GitHub Actions): Ordnersuche, Zwischenablage, verschlüsselte Passwörter, Verknüpfungen, Companion-Start, Fenster.
Aufruf: t_windows.py <Test-Programm.exe> <fertiges Programm.exe>"""
import sys, os, json, time, asyncio, subprocess, tempfile, re, base64, glob, shutil
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from welt import *
from playwright.async_api import async_playwright
EXE, REL = os.path.abspath(sys.argv[1]), os.path.abspath(sys.argv[2]); OUT = os.path.abspath('bilder'); os.makedirs(OUT, exist_ok=True); OK = True
def check(n, v, d=''):
    global OK
    print(('  ok   ' if v else '  FEHL ') + n + ('' if v else '   -> ' + str(d)[:900]), flush=True); OK = OK and bool(v)
def ps(c, t=60): r = subprocess.run(['powershell', '-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-Command', '[Console]::OutputEncoding=[Text.Encoding]::UTF8; ' + c], capture_output=True, timeout=t, env={k: v for k, v in os.environ.items() if k.upper() != 'PSMODULEPATH'}); return r.stdout.decode('utf-8', 'replace').strip() or r.stderr.decode('utf-8', 'replace').strip()
AD, LAD = os.environ['APPDATA'], os.environ['LOCALAPPDATA']; LOG = LAD + r'\NexLoot Setup\protokoll.txt'
def log(): return open(LOG, encoding='utf-8').read() if os.path.exists(LOG) else ''
def comp(): return int(ps("@(Get-CimInstance Win32_Process -Filter \"Name='powershell.exe'\" | ? { $_.CommandLine -like '*NexLootCompanion.ps1*' -and $_.ProcessId -ne $PID }).Count") or 0)
def warte(f, t=20):
    e = time.time() + t
    while time.time() < e:
        if f(): return True
        time.sleep(0.5)
    return False
async def main():
    w = Welt(); spiel = r'C:\Program Files (x86)\World of Warcraft\_classic_beta_'; os.makedirs(spiel + r'\WTF\Account\4711#1\Normal\Kaelnord\SavedVariables'); os.makedirs(spiel + r'\WTF\Account\4711#1\SavedVariables'); os.makedirs(spiel + r'\Interface\AddOns'); open(spiel + r'\WTF\Config.wtf', 'w').write('SET portal "EU"\n')
    home = tempfile.mkdtemp(); env = dict(os.environ, NEX_HOME=home, NEX_ECHT='1', NEX_MAP=w.map()); pr = subprocess.Popen([EXE, '--adresse'], env=env, stdout=subprocess.PIPE, text=True); url = pr.stdout.readline().strip(); check('Programm startet', url.startswith('http://localhost:'), url or log())
    clip = lambda t: ps("Set-Clipboard -Value '" + t + "'")
    async with async_playwright() as p:
        b = await p.chromium.launch(channel='msedge'); pg = await b.new_page(viewport={'width': 1084, 'height': 760}, locale='de-DE'); pg.set_default_timeout(30000); await pg.goto(url); await pg.wait_for_selector('h1'); await pg.click('#lang button[data-k="de"]'); await pg.wait_for_function('() => S.ui === "de"')
        async def h1(t, ms=30000):
            try: await pg.wait_for_function('t => document.querySelector("main h1").textContent.includes(t)', arg=t, timeout=ms); return True
            except Exception: return False
        async def weiter(t='Weiter'): await pg.click('.foot button:has-text("%s")' % t)
        await pg.click('.pick button:has-text("Neu einrichten")'); await h1('Deine Gilde'); await pg.wait_for_function('() => S.wow.searched'); st = await pg.evaluate('() => S.wow.sel'); check('WoW-Ordner von selbst gefunden, mit Charakter', st and st['dir'].lower() == spiel.lower() and st['char'] == 'Kaelnord' and st['region'] == 'eu', st); await pg.screenshot(path=OUT + '/1 Gilde.png')
        await pg.fill('#f_guild', 'Sturm & Wächter'); await weiter(); await h1('Eure Datenbank'); clip(w.SB); check('Schlüssel aus der echten Zwischenablage erkannt', await pg.wait_for_selector('.mono:has-text("sbp_ab")')); await weiter(); check('Webseite', await h1('Eure Webseite')); clip(w.NL); await pg.wait_for_selector('.mono:has-text("nfp_")'); await pg.wait_for_selector('.st:has-text("noch frei")'); await weiter(); check('Discord', await h1('Anmelden mit Discord'))
        clip(w.DC[0]); await pg.wait_for_selector('.mono:has-text("%s")' % w.DC[0]); clip(w.DC[1]); await pg.wait_for_selector('.st:has-text("passt")'); await weiter('Alles einrichten'); check('alles eingerichtet', await h1('Alles eingerichtet', 120000), (await pg.inner_text('main')) + log()[-1500:]); await pg.screenshot(path=OUT + '/2 Eingerichtet.png', full_page=True)
        cfg = AD + r'\NexLootCompanion\config.json'; app = LAD + r'\NexLoot Companion'; c = json.load(open(cfg, encoding='utf-8')); x = list(w.proj.values())[0]; check('Einstellungen der Companion-App', c['guild'] == 'Sturm & Wächter' and c['svPath'].lower() == (spiel + r'\WTF\Account\4711#1\SavedVariables\NexLoot.lua').lower() and c['password'].startswith('dpapi:'), c)
        r = ps(". '" + app + r"\NexLootCompanion.ps1' -NoUi; $c = Get-NexCfg (Read-NexConfig); $c.password + '|' + $c.guild + '|' + $c.webUrl"); check('die Companion-App selbst liest Passwort und Gilde richtig', r.endswith(x['setup']['secret'] + '|Sturm & Wächter|https://sturm-waechter.netlify.app'), r[-300:].replace(x['setup']['secret'], '***'))
        l = ps("$s = New-Object -ComObject WScript.Shell; foreach ($d in 'Startup','Programs') { $f = Join-Path ([Environment]::GetFolderPath($d)) 'NexLoot Companion.lnk'; if (Test-Path $f) { $k = $s.CreateShortcut($f); $k.TargetPath + ' ' + $k.Arguments } else { 'fehlt' } }").splitlines(); check('Autostart und Startmenü', len(l) == 2 and all('NexLootCompanion.ps1' in y and 'conhost' in y for y in l), l)
        prot = AD + r'\NexLootCompanion\protokoll.txt'; check('Companion-App läuft', warte(lambda: os.path.exists(prot) and 'Start (Version ' in open(prot, encoding='utf-8').read(), 40) and comp() == 1, (comp(), os.path.exists(prot) and open(prot, encoding='utf-8').read()[-600:])); check('Addon liegt im Spielordner', os.path.exists(spiel + r'\Interface\AddOns\NexLoot\NexLoot.toc'))
        await weiter(); await h1('Extras'); await pg.click('button[data-a="xopen"][data-k="hook"]'); await pg.wait_for_selector('.card.open'); await pg.wait_for_timeout(1200); clip(w.HOOK); await pg.wait_for_selector('.card.open .st:has-text("erkannt")'); await pg.click('button[data-a="xsave"]'); await pg.wait_for_function('() => S.x.hook.state === "ok"', timeout=60000); check('Discord-Kanal eingetragen, Companion-App neu gestartet, nur eine läuft', json.load(open(cfg, encoding='utf-8'))['discord'].startswith('dpapi:') and warte(lambda: comp() == 1, 20), comp())
        await weiter(); check('Fertig', await h1('Fertig, eure Gilde läuft')); await pg.screenshot(path=OUT + '/3 Fertig.png', full_page=True); await pg.click('.foot button:has-text("Fertig")'); check('Programm beendet', warte(lambda: pr.poll() is not None, 10) and pr.returncode == 0, pr.poll()); await b.close()
    ps("Get-CimInstance Win32_Process -Filter \"Name='powershell.exe'\" | ? { $_.CommandLine -like '*NexLootCompanion.ps1*' -and $_.ProcessId -ne $PID } | % { Stop-Process -Id $_.ProcessId -Force }")
    print('Das fertige Programm mit eigenem Fenster', flush=True); ps('Get-Process msedge -ErrorAction SilentlyContinue | Stop-Process -Force'); n = len(log()); pr = subprocess.Popen([REL]); check('Fenster geht auf und meldet sich', warte(lambda: 'Fenster verbunden' in log()[n:], 60), log()[n:]); e = ps("(Get-CimInstance Win32_Process -Filter \"Name='msedge.exe'\" | ? { $_.CommandLine -like '*--app=http://localhost*' } | select -First 1).CommandLine"); check('eigenes Fenster ohne Adressleiste', '--app=http://localhost:' in e, e[:200])
    two = subprocess.Popen([REL]); check('zweiter Start: beendet sich, das erste bleibt', warte(lambda: two.poll() is not None, 15) and pr.poll() is None); time.sleep(3); f = ps("@(Get-Process msedge -ErrorAction SilentlyContinue | ? { $_.MainWindowTitle -eq 'NexLoot Setup' }).Count"); check('kein zweites Fenster', f == '1', f); ps('Add-Type -AssemblyName System.Windows.Forms,System.Drawing; $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds; $i = New-Object System.Drawing.Bitmap $b.Width, $b.Height; [System.Drawing.Graphics]::FromImage($i).CopyFromScreen(0, 0, 0, 0, $i.Size); $i.Save(\'' + OUT + '\\4 Fenster.png\')')
    ps("Get-Process msedge -ErrorAction SilentlyContinue | % { [void]$_.CloseMainWindow() }"); time.sleep(3); print('   Fenster nach dem Schließen:', ps("@(Get-Process msedge -ErrorAction SilentlyContinue | ? { $_.MainWindowTitle }).Count")); check('Fenster zu: Programm endet', warte(lambda: pr.poll() is not None, 30), log()[n:]); v = ps("(Get-Item '" + REL + "').VersionInfo | % { $_.ProductName + ' ' + $_.FileVersion }"); check('Angaben zur Datei', v.startswith('NexLoot Setup 1.'), v)
    w.srv.shutdown(); print('ALLES OK' if OK else 'FEHLER', flush=True); sys.exit(0 if OK else 1)
asyncio.run(main())
