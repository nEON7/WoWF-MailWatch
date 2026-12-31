# WoWF-MailWatch: MailWatch für WoW Forever

[Čeština](README.cs.md) · [Slovenčina](README.sk.md) · [English](../README.md) · [Español](README.es.md) · [Français](README.fr.md) · [Polski](README.pl.md) · [Italiano](README.it.md) · **Deutsch**

Ein kleines Addon für **WoW Forever** (Interface 16001). Es merkt sich die Post all deiner Charaktere und warnt dich nach dem Einloggen, bevor etwas abläuft. Außerdem schlägt es vor, welche angebrochenen Stapel sich zusammenlegen lassen und bei welchem Charakter.

Von allein wird nichts herausgenommen, verschickt oder verschoben: Jeder Schritt am Briefkasten oder in der Bank beginnt mit deinem Klick.

<img src="screenshot-mail-de.png" alt="MailWatch - mail" width="400">
<img src="screenshot-stacks-de.png" alt="MailWatch - stacks" width="400">
<img src="screenshot-crafting-de.png" alt="MailWatch - crafting" width="400">
<img src="screenshot-languages.png" alt="MailWatch - 13 languages" width="400">

## Installation

1. Kopiere den Ordner `MailWatch` nach `World of Warcraft\_forever_\Interface\AddOns\`.
2. Gib im Spiel `/reload` ein oder starte das Spiel neu.
3. Öffne mit jedem Charakter einmal den Briefkasten. Die Bank ist optional: ihr Inhalt zählt als Material zum Herstellen.

## Befehle

| Befehl | Was er macht |
|---|---|
| `/mw` | öffnet oder schließt das Postfenster |
| `/mw stacks` | zeigt, welche Stapel sich zusammenlegen lassen, mit einem Plan für alle Charaktere: wer wem was schickt und in welcher Reihenfolge man sich einloggt. Das Menü unter dem Titel oder ein Klick auf eine Zeile zeigt einen einzelnen Charakter. Freie Taschenplätze werden mitgerechnet, damit kein Charakter mit vollen Taschen sammelt. Bei geöffnetem Briefkasten holt ein Knopf unter dem Fenster die Gegenstände für einen Brief aus der Post, stapelt sie, bereitet den Brief vor und schickt ihn ab, ein Klick pro Schritt |
| `/mw craft` | zeigt, was jeder Charakter aus den Materialien aller Charaktere herstellen kann und was einem Rezept fehlt. Logge dich einmal mit jedem Charakter ein, damit das Addon seine Rezepte kennt |
| `/mw find linen` | zeigt, wer einen Gegenstand hat und wo: Taschen, Bank, Post oder unterwegs. Das Suchfeld unten im Fenster macht dasselbe |
| `/mw storage Name` | wer nimmt, was sonst nirgends hineinpasst. Ohne Einstellung ist es der Charakter mit den meisten freien Taschenplätzen, `off` schaltet es aus. Was auch dort nicht hineinpasst, soll in der Post bleiben. Sobald er einmal die Bank geöffnet hat, zählt ein Schalter oben in der Stapelansicht (standardmäßig aus) sie mit und listet auf, was aus überfüllten Briefkästen dorthin soll |
| `/mw chat` | listet die Post im Chat auf |
| `/mw lang cz` | Sprache des Fensters: `en`, `cz`, `sk`, `pl`, `de`, `es`, `fr`, `it`, `pt`, `ru`, `kr`, `cn` oder `tw` |
| `/mw days 10` | warnt 10 Tage im Voraus |
| `/mw forget Name` | vergisst einen Charakter |
| `/mw help` | Hilfe |

Eine ausführlichere Anleitung steht in [MailWatch/NAVOD.txt](../MailWatch/NAVOD.txt) (nur auf Tschechisch).

## Mehrere Lizenzen und Accounts verbinden

### Warum

WoW speichert Addon-Daten für jede Lizenz (jeden WoW-Account) getrennt:

```
World of Warcraft\_forever_\WTF\Account\
├── LICENCE1\SavedVariables\MailWatch.lua
├── LICENCE2\SavedVariables\MailWatch.lua
└── LICENCE3\SavedVariables\MailWatch.lua
```

Deshalb sieht MailWatch von sich aus nur die Charaktere der Lizenz, auf der du gerade spielst. Die Lösung: Alle Lizenzen nutzen einen gemeinsamen Ordner `SavedVariables`. Die übrigen verweisen über eine Windows-Verknüpfung, eine sogenannte Junction, darauf:

```
LICENCE1\SavedVariables          echter Ordner (Hauptlizenz)
LICENCE2\SavedVariables  ──────► LICENCE1\SavedVariables
LICENCE3\SavedVariables  ──────► LICENCE1\SavedVariables
```

Das funktioniert mit mehreren Lizenzen auf einem Battle.net-Account (`12345678#1`, `12345678#2`) und auch mit **verschiedenen Battle.net-Accounts**. Voraussetzung ist, dass sie aus derselben Spielinstallation gespielt werden, damit ihre Ordner im selben `WTF\Account` liegen. Der Ordner einer Lizenz entsteht erst nach dem ersten Einloggen ins Spiel.

Nur die Datei `MailWatch.lua` zu verknüpfen reicht nicht. WoW ersetzt sie beim Speichern durch eine neue, und die Verknüpfung geht verloren.

### Vorab wissen

- **Die Einstellungen aller Addons werden geteilt**, nicht nur die von MailWatch. Das betrifft accountweite Einstellungen. Die der einzelnen Charaktere bleiben getrennt.
- **MailWatch-Daten der anderen Lizenzen werden nicht zusammengeführt.** Es gelten die Daten der Hauptlizenz. Öffne daher mit den übrigen Charakteren Briefkasten und Bank erneut.
- **Mehrere gleichzeitig laufende Clients überschreiben sich gegenseitig.** Jeder Client lädt die Daten beim Einloggen und speichert sie beim Ausloggen oder bei `/reload`. Wer zuletzt speichert, gewinnt, und was ein anderer zwischenzeitlich gespeichert hat, geht verloren. Zuverlässig klappt es im Wechsel: eine Lizenz ausloggen, dann die nächste einloggen.
- Stapelvorschläge berücksichtigen nur Charaktere desselben Realms und derselben Fraktion.

### Mit dem Skript

1. Schließe alle WoW-Clients und kopiere zur Sicherheit den ganzen Ordner `WTF`.
2. Starte `PROPOJIT_LICENCE.bat`. Findet es das Spiel nicht, fragt es nach dem Pfad. Du kannst ihn auch als Parameter übergeben:
   ```
   PROPOJIT_LICENCE.bat "D:\Games\World of Warcraft"
   ```
3. Gib die Nummer der Spielversion ein, dann die der Hauptlizenz, und bestätige mit `Y` (`N` bricht ab). Das Skript fragt auf Englisch.

Das Skript installiert das Addon und verbindet **alle anderen** Lizenzen im Ordner mit der Hauptlizenz. Ihre ursprünglichen Daten löscht es nicht, sondern benennt sie nur in `SavedVariables_backup` um. Einstellungen von Addons, die der Hauptlizenz fehlen, werden dorthin kopiert. Bereits verbundene Lizenzen werden übersprungen. Nach dem Hinzufügen einer weiteren Lizenz startest du es also einfach erneut und wählst dieselbe Hauptlizenz.

### Von Hand

Wenn du nur einige Lizenzen verbinden willst. WoW muss geschlossen sein, die Befehle gehören in die Eingabeaufforderung (`cmd`):

```bat
cd /d "C:\Path\World of Warcraft\_forever_\WTF\Account"
ren "LICENCE2\SavedVariables" SavedVariables_backup
mklink /J "LICENCE2\SavedVariables" "%CD%\LICENCE1\SavedVariables"
```

Kontrolle: `dir /AL "LICENCE2"` sollte bei `SavedVariables` den Eintrag `<JUNCTION>` zeigen.

### Rückgängig machen

```bat
rmdir "LICENCE2\SavedVariables"
ren "LICENCE2\SavedVariables_backup" SavedVariables
```

> **Achtung:** Entferne die Verknüpfung nur mit `rmdir` **ohne** `/S`. Rekursives Löschen könnte die Daten der Hauptlizenz löschen.

## Kontakt

Fragen, Fehler oder Ideen? Schreib mir oder eröffne ein Issue auf [GitHub](https://github.com/nEON7/WoWF-MailWatch/issues).

- BattleTag: **nEON#2173**
- Discord: **neon7t**

## Dank

Die Berufe-Ansicht wurde von [Keep or Toss: Forever](https://www.curseforge.com/wow/addons/keep-or-toss-forever) von Aquary angeregt, das zeigt, wozu ein Gegenstand gut ist. MailWatch liest die Rezepte direkt aus dem Spiel und funktioniert auch ohne dieses Addon, aber beide ergänzen sich gut.

## Lizenz

Kostenlos unter der [MIT](../LICENSE)-Lizenz. Du darfst das Addon nutzen, ändern und weitergeben, solange die Angabe von Autor und Quelle erhalten bleibt: **nEON7**, https://github.com/nEON7/WoWF-MailWatch. Die mitgelieferte Schrift Carlito steht unter der SIL Open Font License 1.1.
