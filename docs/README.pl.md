# WoWF-MailWatch: MailWatch dla WoW Forever

[Čeština](README.cs.md) · [Slovenčina](README.sk.md) · [English](../README.md) · [Español](README.es.md) · [Français](README.fr.md) · **Polski** · [Italiano](README.it.md) · [Deutsch](README.de.md)

Mały addon do **WoW Forever** (interfejs 16001). Zapamiętuje pocztę wszystkich twoich postaci i po zalogowaniu ostrzega, zanim coś wygaśnie. Potrafi też podpowiedzieć, które niepełne stosy warto połączyć i na której postaci.

Sam z siebie niczego nie odbiera, nie wysyła ani nie przenosi: każdy krok przy skrzynce i w banku zaczyna się od twojego kliknięcia.

<img src="screenshot-mail-pl.png" alt="MailWatch - mail" width="400">
<img src="screenshot-stacks-pl.png" alt="MailWatch - stacks" width="400">
<img src="screenshot-crafting-pl.png" alt="MailWatch - crafting" width="400">
<img src="screenshot-languages.png" alt="MailWatch - 13 languages" width="400">

## Instalacja

1. Skopiuj folder `MailWatch` do `World of Warcraft\_forever_\Interface\AddOns\`.
2. W grze wpisz `/reload` albo uruchom grę ponownie.
3. Na każdej postaci otwórz raz skrzynkę pocztową. Bank jest opcjonalny: jego zawartość liczy się jako materiały do wytwarzania.

## Komendy

| Komenda | Co robi |
|---|---|
| `/mw` | otwiera lub zamyka okno poczty |
| `/mw stacks` | co warto połączyć w stosy, z jednym planem dla wszystkich postaci: kto komu co wysyła i w jakiej kolejności się logować. Menu pod tytułem lub kliknięcie wiersza pokazuje jedną postać. Uwzględnia też wolne miejsce w torbach, więc zbierać nie będzie postać z pełnymi torbami. Przy otwartej skrzynce przycisk pod oknem wyjmuje z poczty rzeczy na jeden list, łączy je, przygotowuje list i go wysyła, każdy krok jednym kliknięciem |
| `/mw craft` | co każda postać wytworzy z materiałów wszystkich postaci razem i czego brakuje do przepisu. Zaloguj się raz na każdą postać, aby dodatek poznał jej przepisy |
| `/mw find linen` | kto ma dany przedmiot i gdzie: w torbach, w banku, w poczcie czy w drodze. To samo robi pole wyszukiwania na dole okna |
| `/mw storage Name` | kto bierze rzeczy, które nie mieszczą się gdzie indziej. Bez ustawienia jest to postać z największą liczbą wolnych miejsc w torbach, `off` to wyłącza. Co nie zmieści się nawet tam, plan radzi zostawić w poczcie. Gdy raz otworzy bank, przełącznik u góry widoku stosów (domyślnie wyłączony) uwzględni go i pokaże, co przenieść tam z przepełnionych skrzynek |
| `/mw chat` | wypisuje pocztę na czacie |
| `/mw lang cz` | język okna: `en`, `cz`, `sk`, `pl`, `de`, `es`, `fr`, `it`, `pt`, `ru`, `kr`, `cn` lub `tw` |
| `/mw days 10` | ostrzega 10 dni wcześniej |
| `/mw forget Name` | zapomina postać |
| `/mw help` | pomoc |

Dokładniejszy opis jest w [MailWatch/NAVOD.txt](../MailWatch/NAVOD.txt) (tylko po czesku).

## Łączenie wielu licencji i kont

### Dlaczego

WoW zapisuje dane addonów osobno dla każdej licencji (konta WoW):

```
World of Warcraft\_forever_\WTF\Account\
├── LICENCE1\SavedVariables\MailWatch.lua
├── LICENCE2\SavedVariables\MailWatch.lua
└── LICENCE3\SavedVariables\MailWatch.lua
```

Dlatego MailWatch sam widzi tylko postacie licencji, na której właśnie grasz. Rozwiązaniem jest jeden wspólny folder `SavedVariables` dla wszystkich licencji. Pozostałe prowadzą do niego przez łącze systemu Windows, tak zwane junction:

```
LICENCE1\SavedVariables          prawdziwy folder (główna licencja)
LICENCE2\SavedVariables  ──────► LICENCE1\SavedVariables
LICENCE3\SavedVariables  ──────► LICENCE1\SavedVariables
```

Działa to dla wielu licencji na jednym koncie Battle.net (`12345678#1`, `12345678#2`) oraz dla **różnych kont Battle.net**. Warunkiem jest granie z tej samej instalacji gry, aby ich foldery były w tym samym `WTF\Account`. Folder licencji powstaje dopiero po pierwszym zalogowaniu do gry.

Połączenie samego pliku `MailWatch.lua` nie wystarczy. WoW przy zapisie zastępuje go nowym i łącze znika.

### Co warto wiedzieć wcześniej

- **Wspólne są ustawienia wszystkich addonów**, nie tylko MailWatch. Dotyczy to ustawień konta. Ustawienia poszczególnych postaci pozostają osobne.
- **Dane MailWatch z pozostałych licencji nie zostaną scalone.** Obowiązują dane głównej licencji, więc na pozostałych postaciach otwórz ponownie skrzynkę i bank.
- **Kilka klientów naraz nadpisuje się nawzajem.** Każdy klient wczytuje dane przy logowaniu i zapisuje je przy wylogowaniu lub `/reload`. Wygrywa ten, kto zapisze ostatni, a to, co w międzyczasie zapisał inny, przepada. Działa to niezawodnie, gdy grasz na zmianę: wyloguj jedną licencję, potem zaloguj drugą.
- Podpowiedzi o stosach łączą tylko postacie z tego samego realmu i tej samej frakcji.

### Skryptem

1. Zamknij wszystkie klienty WoW i na wszelki wypadek skopiuj cały folder `WTF`.
2. Uruchom `PROPOJIT_LICENCE.bat`. Jeśli nie znajdzie gry, zapyta o ścieżkę. Można ją też podać jako parametr:
   ```
   PROPOJIT_LICENCE.bat "D:\Games\World of Warcraft"
   ```
3. Podaj numer wersji gry, potem numer głównej licencji i potwierdź `Y` (`N` anuluje). Skrypt pyta po angielsku.

Skrypt instaluje addon i podłącza do głównej licencji **wszystkie pozostałe** w folderze. Nie usuwa ich oryginalnych danych, tylko zmienia nazwę na `SavedVariables_backup`. Ustawienia addonów, których brakuje w głównej licencji, zostaną do niej skopiowane. Licencje już połączone są pomijane, więc po dodaniu kolejnej wystarczy uruchomić go ponownie i wybrać tę samą główną.

### Ręcznie

Gdy chcesz połączyć tylko niektóre licencje. WoW musi być zamknięty, a komendy wpisuje się w Wierszu polecenia (`cmd`):

```bat
cd /d "C:\Path\World of Warcraft\_forever_\WTF\Account"
ren "LICENCE2\SavedVariables" SavedVariables_backup
mklink /J "LICENCE2\SavedVariables" "%CD%\LICENCE1\SavedVariables"
```

Sprawdzenie: `dir /AL "LICENCE2"` powinno pokazać `<JUNCTION>` przy `SavedVariables`.

### Cofnięcie

```bat
rmdir "LICENCE2\SavedVariables"
ren "LICENCE2\SavedVariables_backup" SavedVariables
```

> **Uwaga:** usuwaj łącze tylko przez `rmdir` **bez** `/S`. Usuwanie rekurencyjne mogłoby skasować dane głównej licencji.

## Kontakt

Pytanie, błąd lub pomysł? Napisz do mnie albo zgłoś to na [GitHubie](https://github.com/nEON7/WoWF-MailWatch/issues).

- BattleTag: **nEON#2173**
- Discord: **neon7t**

## Podziękowania

Widok wytwarzania powstał z inspiracji dodatkiem [Keep or Toss: Forever](https://www.curseforge.com/wow/addons/keep-or-toss-forever) (autor: Aquary), który pokazuje, do czego przydaje się przedmiot. MailWatch czyta przepisy prosto z gry, więc działa także bez niego, ale oba dobrze się uzupełniają.

## Licencja

Za darmo na licencji [MIT](../LICENSE). Możesz używać addonu, zmieniać go i udostępniać dalej, zachowując informację o autorze i źródle: **nEON7**, https://github.com/nEON7/WoWF-MailWatch. Dołączona czcionka Carlito jest na licencji SIL Open Font License 1.1.
