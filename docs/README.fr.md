# WoWF-MailWatch : MailWatch pour WoW Forever

[Čeština](README.cs.md) · [Slovenčina](README.sk.md) · [English](../README.md) · [Español](README.es.md) · **Français** · [Polski](README.pl.md) · [Italiano](README.it.md) · [Deutsch](README.de.md)

Un petit addon pour **WoW Forever** (interface 16001). Il mémorise le courrier de tous vos personnages et vous avertit à la connexion avant que quelque chose n'expire. Il peut aussi suggérer quelles piles incomplètes regrouper, et sur quel personnage.

Rien n'est retiré, envoyé ou déplacé tout seul : chaque étape à la boîte aux lettres ou à la banque commence par ton clic.

<img src="screenshot-mail-fr.png" alt="MailWatch - mail" width="400">
<img src="screenshot-stacks-fr.png" alt="MailWatch - stacks" width="400">
<img src="screenshot-crafting-fr.png" alt="MailWatch - crafting" width="400">
<img src="screenshot-languages.png" alt="MailWatch - 13 languages" width="400">

## Installation

1. Copiez le dossier `MailWatch` dans `World of Warcraft\_forever_\Interface\AddOns\`.
2. Tapez `/reload` en jeu ou relancez le jeu.
3. Ouvrez une fois la boîte aux lettres avec chaque personnage. La banque est facultative : son contenu compte comme matériaux de fabrication.

## Commandes

| Commande | Effet |
|---|---|
| `/mw` | ouvre ou ferme la fenêtre du courrier |
| `/mw stacks` | montre quelles piles regrouper, avec un seul plan pour tous les personnages : qui envoie quoi à qui et dans quel ordre se connecter. Le menu sous le titre ou un clic sur une ligne affiche un seul personnage. Il tient compte des places libres, pour ne pas faire collecter un personnage aux sacs pleins. Boîte aux lettres ouverte, un bouton sous la fenêtre retire du courrier les objets d'une lettre, les empile, prépare la lettre et l'envoie, un clic par étape |
| `/mw craft` | montre ce que chaque personnage peut fabriquer avec les matériaux de tous réunis et ce qui manque à une recette. Connecte-toi une fois sur chaque personnage pour que l'addon connaisse ses recettes |
| `/mw find linen` | montre qui possède un objet et où : sacs, banque, courrier ou en route. Le champ de recherche en bas de la fenêtre fait la même chose |
| `/mw storage Name` | qui prend ce qui ne tient nulle part ailleurs. Sans réglage, c'est le personnage avec le plus de places libres dans ses sacs, `off` le désactive. Ce qui n'y tient pas non plus est à laisser dans le courrier. Une fois sa banque ouverte, un interrupteur en haut de la vue des piles (désactivé par défaut) la prend en compte et liste ce qu'il faut y déplacer depuis les boîtes trop pleines |
| `/mw chat` | affiche le courrier dans le chat |
| `/mw lang cz` | langue de la fenêtre : `en`, `cz`, `sk`, `pl`, `de`, `es`, `fr`, `it`, `pt`, `ru`, `kr`, `cn` ou `tw` |
| `/mw days 10` | avertit 10 jours à l'avance |
| `/mw forget Name` | oublie un personnage |
| `/mw help` | aide |

Un guide plus détaillé se trouve dans [MailWatch/NAVOD.txt](../MailWatch/NAVOD.txt) (en tchèque uniquement).

## Relier plusieurs licences et comptes

### Pourquoi

WoW enregistre les données des addons séparément pour chaque licence (compte WoW) :

```
World of Warcraft\_forever_\WTF\Account\
├── LICENCE1\SavedVariables\MailWatch.lua
├── LICENCE2\SavedVariables\MailWatch.lua
└── LICENCE3\SavedVariables\MailWatch.lua
```

MailWatch ne voit donc que les personnages de la licence sur laquelle vous jouez. La solution est de faire utiliser à toutes les licences un même dossier `SavedVariables`. Les autres y mènent par un lien Windows appelé junction :

```
LICENCE1\SavedVariables          vrai dossier (licence principale)
LICENCE2\SavedVariables  ──────► LICENCE1\SavedVariables
LICENCE3\SavedVariables  ──────► LICENCE1\SavedVariables
```

Cela fonctionne pour plusieurs licences d'un même compte Battle.net (`12345678#1`, `12345678#2`) comme pour **des comptes Battle.net différents**. Il faut qu'elles soient jouées depuis la même installation du jeu, afin que leurs dossiers se trouvent dans le même `WTF\Account`. Le dossier d'une licence n'est créé qu'après sa première connexion au jeu.

Relier seulement le fichier `MailWatch.lua` ne suffit pas. WoW le remplace par un nouveau lors de l'enregistrement et le lien disparaît.

### À savoir avant de commencer

- **Les réglages de tous les addons sont partagés**, pas seulement ceux de MailWatch. Cela concerne les réglages de compte. Ceux de chaque personnage restent séparés.
- **Les données MailWatch des autres licences ne sont pas fusionnées.** Celles de la licence principale sont conservées ; rouvrez donc la boîte aux lettres et la banque avec les autres personnages.
- **Plusieurs clients ouverts en même temps s'écrasent mutuellement.** Chaque client charge les données à la connexion et les enregistre à la déconnexion ou au `/reload`. Le dernier à enregistrer l'emporte, et ce qu'un autre a enregistré entre-temps est perdu. C'est fiable si vous alternez : déconnectez une licence, puis connectez l'autre.
- Les conseils sur les piles ne combinent que des personnages du même royaume et de la même faction.

### Avec le script

1. Fermez tous les clients WoW et, par sécurité, copiez tout le dossier `WTF`.
2. Lancez `PROPOJIT_LICENCE.bat`. S'il ne trouve pas le jeu, il demande le chemin. Vous pouvez aussi le passer en paramètre :
   ```
   PROPOJIT_LICENCE.bat "D:\Games\World of Warcraft"
   ```
3. Saisissez le numéro de la version du jeu, puis celui de la licence principale, et confirmez avec `Y` (`N` annule). Le script pose ses questions en anglais.

Le script installe l'addon et relie **toutes les autres** licences du dossier à la principale. Il ne supprime pas leurs données d'origine, il les renomme seulement en `SavedVariables_backup`. Les réglages d'addons absents de la licence principale y sont copiés. Les licences déjà reliées sont ignorées : après l'ajout d'une licence, il suffit de le relancer et de choisir la même principale.

### Manuellement

Si vous ne voulez relier que certaines licences. WoW doit être fermé, et les commandes se tapent dans l'Invite de commandes (`cmd`) :

```bat
cd /d "C:\Path\World of Warcraft\_forever_\WTF\Account"
ren "LICENCE2\SavedVariables" SavedVariables_backup
mklink /J "LICENCE2\SavedVariables" "%CD%\LICENCE1\SavedVariables"
```

Vérification : `dir /AL "LICENCE2"` doit afficher `<JUNCTION>` à côté de `SavedVariables`.

### Annuler

```bat
rmdir "LICENCE2\SavedVariables"
ren "LICENCE2\SavedVariables_backup" SavedVariables
```

> **Attention :** supprimez le lien uniquement avec `rmdir`, **sans** `/S`. Une suppression récursive pourrait effacer les données de la licence principale.

## Contact

Une question, un bug ou une idée ? Écrivez-moi ou ouvrez un ticket sur [GitHub](https://github.com/nEON7/WoWF-MailWatch/issues).

- BattleTag: **nEON#2173**
- Discord: **neon7t**

## Remerciements

La vue des métiers s'inspire de [Keep or Toss: Forever](https://www.curseforge.com/wow/addons/keep-or-toss-forever), d'Aquary, qui montre à quoi sert chaque objet. MailWatch lit les recettes directement dans le jeu et fonctionne donc sans lui, mais les deux se complètent bien.

## Licence

Gratuit sous licence [MIT](../LICENSE). Vous pouvez utiliser, modifier et partager l'addon, à condition de conserver la mention de l'auteur et de la source : **nEON7**, https://github.com/nEON7/WoWF-MailWatch. La police fournie, Carlito, est sous SIL Open Font License 1.1.
