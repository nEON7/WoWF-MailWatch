# WoWF-MailWatch: MailWatch pre WoW Forever

[Čeština](README.cs.md) · **Slovenčina** · [English](../README.md) · [Español](README.es.md) · [Français](README.fr.md) · [Polski](README.pl.md) · [Italiano](README.it.md) · [Deutsch](README.de.md)

Malý addon pre **WoW Forever** (rozhranie 16001). Pamätá si poštu všetkých tvojich postáv a po prihlásení varuje, skôr než niečo vyprší. Vie aj poradiť, ktoré načaté stacky sa oplatí spojiť a u koho.

Sám od seba nič nevyberá, neposiela ani nepresúva: každý krok pri schránke aj banke spustíš kliknutím.

<img src="screenshot-mail-sk.png" alt="MailWatch - mail" width="400">
<img src="screenshot-stacks-sk.png" alt="MailWatch - stacks" width="400">
<img src="screenshot-crafting-sk.png" alt="MailWatch - crafting" width="400">
<img src="screenshot-languages.png" alt="MailWatch - 13 languages" width="400">

## Inštalácia

1. Skopíruj priečinok `MailWatch` do `World of Warcraft\_forever_\Interface\AddOns\`.
2. V hre zadaj `/reload` alebo hru spusti znova.
3. Na každej postave raz otvor poštovú schránku. Banka je nepovinná: čo je v nej, sa počíta ako surovina na výrobu.

## Príkazy

| Príkaz | Čo robí |
|---|---|
| `/mw` | otvorí alebo zavrie okno s poštou |
| `/mw stacks` | čo sa oplatí spojiť do stackov, s jedným plánom pre všetky postavy: kto komu čo pošle a v akom poradí sa prihlasovať. Ponuka pod nadpisom alebo kliknutie na riadok ukáže jednu postavu. Počíta aj s voľným miestom v taškách, takže zber nedostane postava s plnými taškami. Pri otvorenej schránke tlačidlo pod oknom vyberie z pošty veci na jeden list, spojí ich, list pripraví a odošle, každý krok na jedno kliknutie |
| `/mw craft` | čo ktorá postava vyrobí zo surovín všetkých postáv dokopy a čo k receptu chýba. Na každej postave sa raz prihlás, aby addon spoznal jej recepty |
| `/mw find linen` | kto má danú vec a kde: v taškách, v banke, v pošte alebo na ceste. To isté vie políčko na hľadanie dole v okne |
| `/mw storage Name` | kto si vezme veci, ktoré sa inam nezmestia. Bez nastavenia je to postava s najviac voľnými miestami v taškách, `off` to vypne. Čo sa nezmestí ani tam, to plán poradí nechať v pošte. Keď raz otvorí banku, prepínač hore v Stackoch (predvolene vypnutý) ju započíta a vypíše, čo do nej presunúť z preplnených schránok |
| `/mw chat` | vypíše poštu do chatu |
| `/mw lang cz` | jazyk okna: `en`, `cz`, `sk`, `pl`, `de`, `es`, `fr`, `it`, `pt`, `ru`, `kr`, `cn` alebo `tw` |
| `/mw days 10` | varuje 10 dní vopred |
| `/mw forget Name` | zabudne postavu |
| `/mw help` | pomocník |

Podrobnosti sú v [MailWatch/NAVOD.txt](../MailWatch/NAVOD.txt) (v češtine).

## Prepojenie viacerých licencií a účtov

### Prečo

WoW ukladá dáta addonov pre každú licenciu zvlášť:

```
World of Warcraft\_forever_\WTF\Account\
├── LICENCE1\SavedVariables\MailWatch.lua
├── LICENCE2\SavedVariables\MailWatch.lua
└── LICENCE3\SavedVariables\MailWatch.lua
```

MailWatch preto sám vidí len postavy licencie, na ktorej práve hráš. Riešením je, aby všetky licencie používali jeden spoločný priečinok `SavedVariables`. Ostatné naň povedú odkazom Windows, takzvaným junctionom:

```
LICENCE1\SavedVariables          skutočný priečinok (hlavná licencia)
LICENCE2\SavedVariables  ──────► LICENCE1\SavedVariables
LICENCE3\SavedVariables  ──────► LICENCE1\SavedVariables
```

Funguje to pre viac licencií na jednom Battle.nete (`12345678#1`, `12345678#2`) aj pre **rôzne Battle.net účty**. Podmienkou je, že sa hrajú z tej istej inštalácie hry, takže majú priečinky v rovnakom `WTF\Account`. Priečinok licencie vznikne až po prvom prihlásení do hry.

Prepojiť len súbor `MailWatch.lua` nestačí. WoW ho pri ukladaní nahradí novým a odkaz zmizne.

### Čo vedieť vopred

- **Zdieľajú sa nastavenia všetkých addonov**, nielen MailWatch. Týka sa to nastavení „na účet“. Nastavenia jednotlivých postáv zostávajú oddelené.
- **Dáta MailWatch z ostatných licencií sa nezlúčia.** Platia dáta hlavnej licencie, na ostatných postavách potom znova otvor schránku a banku.
- **Viac klientov naraz sa prepisuje.** Každý klient načíta dáta pri prihlásení a uloží ich pri odhlásení alebo `/reload`. Vyhrá ten, kto uloží posledný, a čo medzitým zapísal iný, sa stratí. Spoľahlivo to funguje, keď licencie striedaš: jednu odhlásiť, potom prihlásiť druhú.
- Rady k stackom berú len postavy rovnakého realmu a rovnakej frakcie.

### Skriptom

1. Zavri všetkých klientov WoW a pre istotu si skopíruj celý priečinok `WTF`.
2. Spusti `PROPOJIT_LICENCE.bat`. Keď hru nenájde, opýta sa na cestu. Dá sa mu zadať aj ako parameter:
   ```
   PROPOJIT_LICENCE.bat "D:\Games\World of Warcraft"
   ```
3. Zadaj číslo verzie hry, potom číslo hlavnej licencie a potvrď `Y` (`N` zruší). Skript sa pýta po anglicky.

Skript nainštaluje addon a na hlavnú licenciu napojí **všetky ostatné** v priečinku. Ich pôvodné dáta nemaže, iba ich premenuje na `SavedVariables_backup`. Nastavenia addonov, ktoré hlavnej licencii chýbajú, do nej skopíruje. Už prepojené licencie preskočí, takže po pridaní ďalšej licencie ho stačí spustiť znova a zvoliť tú istú hlavnú.

### Ručne

Keď chceš prepojiť len niektoré licencie. WoW musí byť zatvorený, príkazy patria do Príkazového riadka (`cmd`):

```bat
cd /d "C:\Path\World of Warcraft\_forever_\WTF\Account"
ren "LICENCE2\SavedVariables" SavedVariables_backup
mklink /J "LICENCE2\SavedVariables" "%CD%\LICENCE1\SavedVariables"
```

Kontrola: `dir /AL "LICENCE2"` má pri `SavedVariables` ukázať `<JUNCTION>`.

### Zrušenie

```bat
rmdir "LICENCE2\SavedVariables"
ren "LICENCE2\SavedVariables_backup" SavedVariables
```

> **Pozor:** odkaz odstraňuj iba cez `rmdir` **bez** `/S`. Rekurzívne mazanie by mohlo zmazať dáta hlavnej licencie.

## Kontakt

Otázka, chyba alebo návrh? Napíš mi, alebo to nahlás na [GitHube](https://github.com/nEON7/WoWF-MailWatch/issues).

- BattleTag: **nEON#2173**
- Discord: **neon7t**

## Poďakovanie

Pohľad Výroba vznikol podľa nápadu z addonu [Keep or Toss: Forever](https://www.curseforge.com/wow/addons/keep-or-toss-forever) (autor Aquary), ktorý pri predmetoch ukazuje, na čo sa hodia. MailWatch číta recepty priamo z hry, takže funguje aj bez neho, ale dobre sa dopĺňajú.

## Licencia

Zadarmo pod licenciou [MIT](../LICENSE). Addon môžeš používať, upravovať aj šíriť ďalej, len pri ňom zachovaj uvedenie autora a zdroja: **nEON7**, https://github.com/nEON7/WoWF-MailWatch. Priložené písmo Carlito má licenciu SIL Open Font License 1.1.
