# WoWF-MailWatch: MailWatch per WoW Forever

[Čeština](README.cs.md) · [Slovenčina](README.sk.md) · [English](../README.md) · [Español](README.es.md) · [Français](README.fr.md) · [Polski](README.pl.md) · **Italiano** · [Deutsch](README.de.md)

Un piccolo addon per **WoW Forever** (interfaccia 16001). Ricorda la posta di tutti i tuoi personaggi e all'accesso ti avvisa prima che qualcosa scada. Può anche suggerire quali pile incomplete conviene unire e su quale personaggio.

Non ritira, invia o sposta nulla da solo: ogni passo alla cassetta postale o in banca inizia con un tuo clic.

<img src="screenshot-mail-it.png" alt="MailWatch - mail" width="400">
<img src="screenshot-stacks-it.png" alt="MailWatch - stacks" width="400">
<img src="screenshot-crafting-it.png" alt="MailWatch - crafting" width="400">
<img src="screenshot-languages-it.png" alt="MailWatch - 13 languages" width="400">

## Installazione

1. Copia la cartella `MailWatch` in `World of Warcraft\_forever_\Interface\AddOns\`.
2. Scrivi `/reload` in gioco oppure riavvia il gioco.
3. Apri una volta la cassetta postale con ogni personaggio. La banca è facoltativa: il suo contenuto conta come materiale per creare.

## Comandi

| Comando | Cosa fa |
|---|---|
| `/mw` | apre o chiude la finestra della posta |
| `/mw stacks` | mostra quali pile conviene unire, con un unico piano per tutti i personaggi: chi invia cosa a chi e in quale ordine accedere. Il menu sotto il titolo o un clic su una riga mostra un solo personaggio. Conta anche gli spazi liberi, così non raccoglie un personaggio con le borse piene. Con la cassetta postale aperta, un pulsante sotto la finestra ritira dalla posta gli oggetti per una lettera, li unisce, prepara la lettera e la invia, un clic per passo |
| `/mw craft` | mostra cosa può creare ogni personaggio con i materiali di tutti insieme e cosa manca a una ricetta. Accedi una volta con ogni personaggio perché l'addon ne conosca le ricette |
| `/mw find linen` | mostra chi ha un oggetto e dove: borse, banca, posta o in arrivo. Il campo di ricerca in fondo alla finestra fa lo stesso |
| `/mw storage Name` | chi prende ciò che non entra altrove. Senza impostazione è il personaggio con più spazi liberi nelle borse, `off` lo disattiva. Ciò che non entra nemmeno lì va lasciato nella posta. Dopo che ha aperto la banca una volta, un interruttore in alto nella vista delle pile (spento di default) la include ed elenca cosa spostarvi dalle cassette troppo piene |
| `/mw chat` | elenca la posta in chat |
| `/mw lang cz` | lingua della finestra: `en`, `cz`, `sk`, `pl`, `de`, `es`, `fr`, `it`, `pt`, `ru`, `kr`, `cn` o `tw` |
| `/mw days 10` | avvisa con 10 giorni di anticipo |
| `/mw forget Name` | dimentica un personaggio |
| `/mw help` | aiuto |

Una guida più dettagliata è in [MailWatch/NAVOD.txt](../MailWatch/NAVOD.txt) (solo in ceco).

## Collegare più licenze e account

### Perché

WoW salva i dati degli addon separatamente per ogni licenza (account WoW):

```
World of Warcraft\_forever_\WTF\Account\
├── LICENCE1\SavedVariables\MailWatch.lua
├── LICENCE2\SavedVariables\MailWatch.lua
└── LICENCE3\SavedVariables\MailWatch.lua
```

Per questo MailWatch da solo vede soltanto i personaggi della licenza con cui stai giocando. La soluzione è far usare a tutte le licenze una stessa cartella `SavedVariables`. Le altre vi puntano tramite un collegamento di Windows chiamato junction:

```
LICENCE1\SavedVariables          cartella reale (licenza principale)
LICENCE2\SavedVariables  ──────► LICENCE1\SavedVariables
LICENCE3\SavedVariables  ──────► LICENCE1\SavedVariables
```

Funziona con più licenze su un solo account Battle.net (`12345678#1`, `12345678#2`) e anche con **account Battle.net diversi**. La condizione è giocarle dalla stessa installazione, così che le loro cartelle siano nello stesso `WTF\Account`. La cartella di una licenza viene creata solo dopo il primo accesso al gioco.

Collegare solo il file `MailWatch.lua` non basta. Durante il salvataggio WoW lo sostituisce con uno nuovo e il collegamento sparisce.

### Da sapere prima

- **Vengono condivise le impostazioni di tutti gli addon**, non solo di MailWatch. Riguarda le impostazioni dell'account. Quelle dei singoli personaggi restano separate.
- **I dati di MailWatch delle altre licenze non vengono uniti.** Valgono quelli della licenza principale, quindi riapri la cassetta postale e la banca con gli altri personaggi.
- **Più client aperti insieme si sovrascrivono.** Ogni client carica i dati all'accesso e li salva alla disconnessione o con `/reload`. Vince l'ultimo che salva, e ciò che un altro ha salvato nel frattempo va perso. È affidabile se le alterni: esci da una licenza, poi accedi con l'altra.
- I consigli sulle pile combinano solo personaggi dello stesso reame e della stessa fazione.

### Con lo script

1. Chiudi tutti i client di WoW e, per sicurezza, copia l'intera cartella `WTF`.
2. Avvia `PROPOJIT_LICENCE.bat`. Se non trova il gioco, chiede il percorso. Puoi anche passarlo come parametro:
   ```
   PROPOJIT_LICENCE.bat "D:\Games\World of Warcraft"
   ```
3. Inserisci il numero della versione del gioco, poi quello della licenza principale e conferma con `Y` (`N` annulla). Lo script fa le domande in inglese.

Lo script installa l'addon e collega alla licenza principale **tutte le altre** nella cartella. Non cancella i loro dati originali, li rinomina soltanto in `SavedVariables_backup`. Le impostazioni degli addon che mancano nella licenza principale vi vengono copiate. Le licenze già collegate vengono saltate, quindi dopo averne aggiunta un'altra basta riavviarlo e scegliere la stessa principale.

### Manualmente

Se vuoi collegare solo alcune licenze. WoW deve essere chiuso e i comandi vanno scritti nel Prompt dei comandi (`cmd`):

```bat
cd /d "C:\Path\World of Warcraft\_forever_\WTF\Account"
ren "LICENCE2\SavedVariables" SavedVariables_backup
mklink /J "LICENCE2\SavedVariables" "%CD%\LICENCE1\SavedVariables"
```

Verifica: `dir /AL "LICENCE2"` deve mostrare `<JUNCTION>` accanto a `SavedVariables`.

### Annullare

```bat
rmdir "LICENCE2\SavedVariables"
ren "LICENCE2\SavedVariables_backup" SavedVariables
```

> **Attenzione:** rimuovi il collegamento solo con `rmdir` **senza** `/S`. Un'eliminazione ricorsiva potrebbe cancellare i dati della licenza principale.

## Contatti

Domande, errori o idee? Scrivimi oppure apri una segnalazione su [GitHub](https://github.com/nEON7/WoWF-MailWatch/issues).

- BattleTag: **nEON#2173**
- Discord: **neon7t**

## Ringraziamenti

La vista dei mestieri è ispirata a [Keep or Toss: Forever](https://www.curseforge.com/wow/addons/keep-or-toss-forever) di Aquary, che mostra a cosa serve ogni oggetto. MailWatch legge le ricette direttamente dal gioco, quindi funziona anche senza, ma i due si completano bene.

## Licenza

Gratuito con licenza [MIT](../LICENSE). Puoi usare, modificare e condividere l'addon, purché mantenga l'indicazione dell'autore e della fonte: **nEON7**, https://github.com/nEON7/WoWF-MailWatch. Il font incluso, Carlito, è sotto SIL Open Font License 1.1.
