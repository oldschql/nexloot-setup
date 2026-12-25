# NexLoot Setup

[Deutsch](README.de.md)

One program that sets up NexLoot for your WoW Forever guild: the in-game addon, your own website and your own
database, all connected. Nothing runs on somebody else's server. You own both accounts, and both free plans are enough.

## Set up your guild

1. Download **NexLoot-Setup.exe** from [Releases](https://github.com/oldschql/nexloot-setup/releases/latest) and start it.
2. Choose **New setup** and follow the seven steps.
3. At the end the setup opens your website. Sign in with Discord and you are the first officer.

You need Windows 10 or 11, an email address and a Discord account. The setup guides you through creating the free
accounts at [Supabase](https://supabase.com) (database) and [Netlify](https://netlify.com) (website).

Windows may show a blue notice for programs it does not know yet: choose **More info**, then **Run anyway**.

This is the first version. If a step gets stuck, please open an [issue](https://github.com/oldschql/nexloot-setup/issues)
and add a screenshot. The setup remembers where you were, so you can start it again at any time. The companion app that
runs in the background is in German only for now.

![The setup window](docs/setup.png)

| Who | What they need |
|---|---|
| Guild leader | NexLoot-Setup.exe, once |
| Officers | NexLoot-Setup.exe, **I have a connection code** |
| Everyone else | The addon NexLoot from CurseForge, and the website |

## What you get

* **In game:** loot council with votes, wishlists and notes, a check for flasks, food, oils and enchants before the pull, and boss records.
* **On the website:** loot history, raid setups, guild roster with professions, consumables per boss fight, Warcraft Logs with records and speed ranks. It also works as an app on the phone, with a notification when the setup is ready.
* **In Discord:** raid summaries and setups in your channel, sign-ups from Raid-Helper.

![The website](docs/website.png)

## Keys and data

* The setup asks for one key from Supabase and one from Netlify. They are used on your PC only, sent only to these two services, and forgotten when the setup is finished. Delete them on both sites afterwards, the last page has the links.
* The setup window is a local page on your own PC. It cannot be reached from outside.
* Your guild's data is in your own Supabase project. There is no tracking, and no data goes to the authors of NexLoot.

## Update

Start the latest NexLoot-Setup.exe and choose **Update**. Your data stays. Officers see a note on the website when there is a new version.

## Remove

Delete the shortcut "NexLoot Companion" from the Windows startup folder (`shell:startup`) and the folder
`%LOCALAPPDATA%\NexLoot Companion`. Delete the project at Supabase and the site at Netlify if you no longer need them.

## Build it yourself

```
python tools/pack.py installer/payload.zip
dotnet build installer/NexLootSetup.csproj -c Release -o out
```

The program is C# for .NET Framework 4.8 without other libraries. Every push is built and tested on Windows by GitHub Actions.

## License

[MIT](LICENSE). Third-party material: [THIRD-PARTY.md](THIRD-PARTY.md).
