# WoWF-MailWatch: MailWatch for WoW Forever

[Čeština](docs/README.cs.md) · [Slovenčina](docs/README.sk.md) · **English** · [Español](docs/README.es.md) · [Français](docs/README.fr.md) · [Polski](docs/README.pl.md) · [Italiano](docs/README.it.md) · [Deutsch](docs/README.de.md)

A small addon for **WoW Forever** (interface 16001). It remembers the mail of all your characters and warns you after login before anything expires. It can also suggest which partial stacks are worth merging, and on which character.

Nothing is taken, sent or moved on its own: every step at the mailbox or the bank starts with your click.

<img src="docs/screenshot-mail.png" alt="MailWatch - mail" width="400">
<img src="docs/screenshot-stacks.png" alt="MailWatch - stacks" width="400">
<img src="docs/screenshot-crafting.png" alt="MailWatch - crafting" width="400">
<img src="docs/screenshot-search.png" alt="MailWatch - search" width="400">
<img src="docs/screenshot-languages.png" alt="MailWatch - 13 languages" width="400">

## Installation

1. Copy the `MailWatch` folder to `World of Warcraft\_forever_\Interface\AddOns\`.
2. Type `/reload` in game or restart the game.
3. Open the mailbox once on every character. The bank is optional: what is in it counts as crafting material.

## Commands

| Command | What it does |
|---|---|
| `/mw` | opens or closes the mail window |
| `/mw stacks` | shows which stacks are worth merging, with one plan for all characters: who sends what to whom and in which order to log in. The menu under the title, or a click on a row, shows a single character. It also counts free bag slots, so a character with full bags is not chosen to collect. With the mailbox open, a button under the window takes the items of one letter out of the mail, stacks them, fills in the letter and sends it, one click for each step |
| `/mw craft` | shows what each character can craft from the materials of all characters together, and what a recipe is missing. Log in once on every character so the addon learns its recipes |
| `/mw find linen` | shows who has an item and where: bags, bank, mail or on the way. The search box at the bottom of the window does the same |
| `/mw storage Name` | who takes the items that fit nowhere else. Without a setting it is the character with the most free bag slots, `off` turns it off. What does not fit even there is marked to be left in the mail. Once its bank has been opened, a switch at the top of the Stacks view (off by default) counts the bank in and lists what to move there from overfull mailboxes |
| `/mw chat` | lists the mail in chat |
| `/mw lang cz` | window language: `en`, `cz`, `sk`, `pl`, `de`, `es`, `fr`, `it`, `pt`, `ru`, `kr`, `cn` or `tw` |
| `/mw days 10` | warns 10 days ahead |
| `/mw forget Name` | forgets a character |
| `/mw help` | help |

A more detailed guide is in [MailWatch/NAVOD.txt](MailWatch/NAVOD.txt) (in Czech only).

## Linking several licences and accounts

### Why

WoW stores addon data separately for each licence (WoW account):

```
World of Warcraft\_forever_\WTF\Account\
├── LICENCE1\SavedVariables\MailWatch.lua
├── LICENCE2\SavedVariables\MailWatch.lua
└── LICENCE3\SavedVariables\MailWatch.lua
```

So on its own, MailWatch only sees the characters of the licence you are playing on. The solution is to have all licences use one shared `SavedVariables` folder. The others point to it through a Windows folder link called a junction:

```
LICENCE1\SavedVariables          real folder (main licence)
LICENCE2\SavedVariables  ──────► LICENCE1\SavedVariables
LICENCE3\SavedVariables  ──────► LICENCE1\SavedVariables
```

This works for several licences on one Battle.net account (`12345678#1`, `12345678#2`) and for **different Battle.net accounts** too. They must be played from the same game installation, so that their folders are in the same `WTF\Account`. A licence folder is only created after its first login to the game.

Linking just the `MailWatch.lua` file is not enough. WoW replaces it with a new file when saving, and the link is lost.

### Before you start

- **The settings of all addons are shared**, not just MailWatch. This applies to account-wide settings. Per-character settings stay separate.
- **MailWatch data from the other licences is not merged.** The main licence's data is kept, so open the mailbox and bank again on the other characters.
- **Several clients running at once overwrite each other.** Each client loads the data at login and saves it at logout or `/reload`. The last one to save wins, and anything another client saved in the meantime is lost. It is reliable when you take turns: log out of one licence, then log in to the next.
- Stack suggestions only combine characters of the same realm and faction.

### With the script

1. Close all WoW clients and, to be safe, make a copy of the whole `WTF` folder.
2. Run `PROPOJIT_LICENCE.bat`. If it cannot find the game, it asks for the path. You can also pass the path as a parameter:
   ```
   PROPOJIT_LICENCE.bat "D:\Games\World of Warcraft"
   ```
3. Enter the number of the game version, then the number of the main licence, and confirm with `Y` (`N` cancels).

The script installs the addon and links **all other** licences in the folder to the main one. It does not delete their original data, it only renames it to `SavedVariables_backup`. Settings of addons missing from the main licence are copied into it. Licences already linked are skipped, so after adding another licence just run it again and choose the same main one.

### Manually

Use this if you only want to link some of the licences. WoW must be closed, and the commands go into the Command Prompt (`cmd`):

```bat
cd /d "C:\Path\World of Warcraft\_forever_\WTF\Account"
ren "LICENCE2\SavedVariables" SavedVariables_backup
mklink /J "LICENCE2\SavedVariables" "%CD%\LICENCE1\SavedVariables"
```

To check: `dir /AL "LICENCE2"` should show `<JUNCTION>` next to `SavedVariables`.

### Undoing it

```bat
rmdir "LICENCE2\SavedVariables"
ren "LICENCE2\SavedVariables_backup" SavedVariables
```

> **Warning:** remove the link only with `rmdir` **without** `/S`. A recursive delete could erase the main licence's data.

## Contact

Questions, bugs or ideas? Write to me, or open an issue on [GitHub](https://github.com/nEON7/WoWF-MailWatch/issues).

- BattleTag: **nEON#2173**
- Discord: **neon7t**

## Thanks

The Crafting view was inspired by [Keep or Toss: Forever](https://www.curseforge.com/wow/addons/keep-or-toss-forever) by Aquary, which shows what each item is good for. MailWatch reads recipes directly from the game, so it works without it, but the two go well together.

## License

Free under the [MIT](LICENSE) license. You may use, modify and share the addon, as long as you keep the credit to the author and source: **nEON7**, https://github.com/nEON7/WoWF-MailWatch. The bundled font Carlito is under the SIL Open Font License 1.1.
