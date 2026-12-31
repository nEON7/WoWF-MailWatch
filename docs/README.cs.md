# WoWF-MailWatch: MailWatch pro WoW Forever

**Čeština** · [Slovenčina](README.sk.md) · [English](../README.md) · [Español](README.es.md) · [Français](README.fr.md) · [Polski](README.pl.md) · [Italiano](README.it.md) · [Deutsch](README.de.md)

Malý addon pro **WoW Forever** (rozhraní 16001). Pamatuje si poštu všech tvých postav a po přihlášení varuje, než něco vyprší. Umí také poradit, které načaté stacky se vyplatí spojit a u koho.

Sám od sebe nic nevybírá, neposílá ani nepřesouvá: každý krok u schránky i banky spustíš kliknutím.

<img src="screenshot-mail-cs.png" alt="MailWatch - mail" width="400">
<img src="screenshot-stacks-cs.png" alt="MailWatch - stacks" width="400">
<img src="screenshot-crafting-cs.png" alt="MailWatch - crafting" width="400">
<img src="screenshot-languages.png" alt="MailWatch - 13 languages" width="400">

## Instalace

1. Zkopíruj složku `MailWatch` do `World of Warcraft\_forever_\Interface\AddOns\`.
2. Ve hře dej `/reload` nebo hru spusť znovu.
3. Na každé postavě jednou otevři poštovní schránku. Banka je nepovinná: co je v ní, se počítá jako surovina na výrobu.

## Příkazy

| Příkaz | Co dělá |
|---|---|
| `/mw` | otevře nebo zavře okno s poštou |
| `/mw stacks` | co se vyplatí spojit do stacků, s jedním plánem pro všechny postavy: kdo komu co pošle a v jakém pořadí se přihlašovat. Nabídka pod nadpisem nebo kliknutí na řádek ukáže jednu postavu. Počítá i s volným místem v taškách, takže sběr nedostane postava s plnými taškami. U otevřené schránky tlačítko pod oknem vybere z pošty věci na jeden dopis, spojí je, dopis připraví a odešle, každý krok na jedno kliknutí |
| `/mw craft` | co která postava vyrobí ze surovin všech postav dohromady a co k receptu chybí. Na každé postavě se jednou přihlas, aby addon poznal její recepty |
| `/mw find linen` | kdo má danou věc a kde: v taškách, v bance, v poště nebo na cestě. Totéž umí políčko pro hledání dole v okně |
| `/mw storage Name` | kdo si vezme věci, které se jinam nevejdou. Bez nastavení je to postava s nejvíc volnými místy v taškách, `off` to vypne. Co se nevejde ani tam, to plán poradí nechat v poště. Jakmile jednou otevře banku, přepínač nahoře ve Stackách (ve výchozím stavu vypnutý) ji započítá a vypíše, co do ní přesunout z přecpaných schránek |
| `/mw chat` | vypíše poštu do chatu |
| `/mw lang cz` | jazyk okna: `en`, `cz`, `sk`, `pl`, `de`, `es`, `fr`, `it`, `pt`, `ru`, `kr`, `cn` nebo `tw` |
| `/mw days 10` | varuje 10 dní dopředu |
| `/mw forget Jmeno` | zapomene postavu |
| `/mw help` | nápověda |

Podrobnosti jsou v [MailWatch/NAVOD.txt](../MailWatch/NAVOD.txt).

## Propojení více licencí a účtů

### Proč

WoW ukládá data addonů pro každou licenci zvlášť:

```
World of Warcraft\_forever_\WTF\Account\
├── LICENCE1\SavedVariables\MailWatch.lua
├── LICENCE2\SavedVariables\MailWatch.lua
└── LICENCE3\SavedVariables\MailWatch.lua
```

MailWatch proto sám vidí jen postavy licence, na které právě hraješ. Řešením je, aby všechny licence používaly jednu společnou složku `SavedVariables`. Ostatní na ni povedou odkazem Windows, takzvaným junctionem:

```
LICENCE1\SavedVariables          skutečná složka (hlavní licence)
LICENCE2\SavedVariables  ──────► LICENCE1\SavedVariables
LICENCE3\SavedVariables  ──────► LICENCE1\SavedVariables
```

Funguje to pro více licencí na jednom Battle.netu (`12345678#1`, `12345678#2`) i pro **různé Battle.net účty**. Podmínkou je, že se hrají ze stejné instalace hry, takže mají složky ve stejném `WTF\Account`. Složka licence vznikne až po prvním přihlášení do hry.

Propojit jen soubor `MailWatch.lua` nestačí. WoW ho při ukládání nahradí novým a odkaz zmizí.

### Co vědět předem

- **Sdílí se nastavení všech addonů**, ne jen MailWatch. Týká se to nastavení „na účet“. Nastavení jednotlivých postav zůstává oddělené.
- **Data MailWatch z ostatních licencí se nesloučí.** Platí data hlavní licence, na ostatních postavách pak znovu otevři schránku a banku.
- **Víc klientů najednou se přepisuje.** Každý klient načte data při přihlášení a uloží je při odhlášení nebo `/reload`. Vyhraje ten, kdo uloží poslední, a co mezitím zapsal jiný, se ztratí. Spolehlivě to funguje, když licence střídáš: odhlásit jednu, pak přihlásit druhou.
- Rady ke stackům berou jen postavy stejného realmu a stejné frakce.

### Skriptem

1. Zavři všechny klienty WoW a pro jistotu si zkopíruj celou složku `WTF`.
2. Spusť `PROPOJIT_LICENCE.bat`. Když hru nenajde, zeptá se na cestu. Jde mu ji dát i jako parametr:
   ```
   PROPOJIT_LICENCE.bat "D:\Hry\World of Warcraft"
   ```
3. Zadej číslo verze hry, potom číslo hlavní licence a potvrď `Y` (`N` zruší). Skript se ptá anglicky.

Skript nainstaluje addon a na hlavní licenci napojí **všechny ostatní** ve složce. Jejich původní data nemaže, jen je přejmenuje na `SavedVariables_backup`. Nastavení addonů, která hlavní licenci chybí, do ní zkopíruje. Už propojené licence přeskočí, takže ho po přidání další licence stačí spustit znovu a zvolit stejnou hlavní.

### Ručně

Když chceš propojit jen některé licence. WoW musí být zavřený, příkazy patří do Příkazového řádku (`cmd`):

```bat
cd /d "C:\Cesta\World of Warcraft\_forever_\WTF\Account"
ren "LICENCE2\SavedVariables" SavedVariables_backup
mklink /J "LICENCE2\SavedVariables" "%CD%\LICENCE1\SavedVariables"
```

Kontrola: `dir /AL "LICENCE2"` má u `SavedVariables` ukázat `<JUNCTION>`.

### Zrušení

```bat
rmdir "LICENCE2\SavedVariables"
ren "LICENCE2\SavedVariables_backup" SavedVariables
```

> **Pozor:** odkaz odstraňuj jen přes `rmdir` **bez** `/S`. Rekurzivní mazání by mohlo smazat data hlavní licence.

## Kontakt

Dotaz, chyba nebo návrh? Napiš mi, nebo to nahlas na [GitHubu](https://github.com/nEON7/WoWF-MailWatch/issues).

- BattleTag: **nEON#2173**
- Discord: **neon7t**

## Poděkování

Pohled Výroba vznikl podle nápadu z addonu [Keep or Toss: Forever](https://www.curseforge.com/wow/addons/keep-or-toss-forever) (autor Aquary), který u předmětů ukazuje, k čemu se hodí. MailWatch čte recepty přímo ze hry, takže funguje i bez něj, ale dobře se doplňují.

## Licence

Zdarma pod licencí [MIT](../LICENSE). Addon můžeš používat, upravovat i šířit dál, jen u něj zachovej uvedení autora a zdroje: **nEON7**, https://github.com/nEON7/WoWF-MailWatch. Přiložené písmo Carlito má licenci SIL Open Font License 1.1.
