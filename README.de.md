# NexLoot Setup

[English](README.md)

Ein Programm richtet NexLoot für deine Gilde in WoW Forever ein: das Addon im Spiel, eure eigene Webseite und eure
eigene Datenbank, alles verbunden. Nichts läuft auf fremden Servern. Beide Konten gehören dir, und die kostenlosen
Tarife reichen.

## Gilde einrichten

1. **NexLoot-Setup.exe** unter [Releases](https://github.com/oldschql/nexloot-setup/releases/latest) laden und starten.
2. **Neu einrichten** wählen und den sieben Schritten folgen.
3. Am Ende öffnet das Setup eure Webseite. Melde dich mit Discord an, und du bist der erste Offizier.

Du brauchst Windows 10 oder 11, eine E-Mail-Adresse und ein Discord-Konto. Die kostenlosen Konten bei
[Supabase](https://supabase.com) (Datenbank) und [Netlify](https://netlify.com) (Webseite) legst du unterwegs an.

Windows zeigt bei Programmen, die es noch nicht kennt, einen blauen Hinweis: **Weitere Informationen**, dann
**Trotzdem ausführen**.

Das ist die erste Version. Hakt ein Schritt, schreib bitte ein
[Issue](https://github.com/oldschql/nexloot-setup/issues) mit einem Screenshot. Das Setup merkt sich, wo du warst, du
kannst es jederzeit neu starten. Die Companion-App, die im Hintergrund läuft, gibt es bisher nur auf Deutsch.

![Das Fenster des Setups](docs/setup.png)

| Wer | Was er braucht |
|---|---|
| Gildenleiter | einmal NexLoot-Setup.exe |
| Offiziere | NexLoot-Setup.exe, **Ich habe einen Verbindungscode** |
| Alle anderen | das Addon NexLoot von CurseForge und die Webseite |

## Das bekommt ihr

* **Im Spiel:** Loot Council mit Abstimmung, Wunschlisten und Notizen, eine Prüfung von Flasks, Essen, Ölen und Verzauberungen vor dem Pull und Boss-Rekorde.
* **Auf der Webseite:** Loot-Historie, Raid-Setups, Gildenliste mit Berufen, Consumables je Bosskampf, Warcraft Logs mit Rekorden und Speed-Rang. Sie geht auch als App am Handy, mit Mitteilung, wenn das Setup steht.
* **In Discord:** Raid-Zusammenfassungen und Setups in eurem Kanal, Anmeldungen aus Raid-Helper.

![Die Webseite](docs/website.png)

## Schlüssel und Daten

* Das Setup fragt nach je einem Schlüssel von Supabase und Netlify. Es benutzt sie nur auf deinem PC, schickt sie nur an diese beiden Dienste und vergisst sie am Ende. Lösche sie danach auf beiden Seiten, die letzte Seite hat die Links.
* Das Fenster des Setups ist eine Seite auf deinem eigenen PC. Von außen ist sie nicht erreichbar.
* Die Daten eurer Gilde liegen in eurem eigenen Supabase-Projekt. Es wird nichts mitgezählt, und an die Autoren von NexLoot geht nichts.

## Aktualisieren

Die neueste NexLoot-Setup.exe starten und **Aktualisieren** wählen. Eure Daten bleiben. Gibt es eine neue Version, sehen
Offiziere das auf der Webseite.

## Entfernen

Die Verknüpfung „NexLoot Companion“ aus dem Autostart (`shell:startup`) und den Ordner
`%LOCALAPPDATA%\NexLoot Companion` löschen. Das Projekt bei Supabase und die Seite bei Netlify löschst du dort, wenn
ihr sie nicht mehr braucht.

## Selbst bauen

```
python tools/pack.py installer/payload.zip
dotnet build installer/NexLootSetup.csproj -c Release -o out
```

Das Programm ist C# für .NET Framework 4.8 ohne weitere Bibliotheken. Jede Änderung wird von GitHub Actions auf
Windows gebaut und getestet.

## Lizenz

[MIT](LICENSE). Material von anderen: [THIRD-PARTY.md](THIRD-PARTY.md).
