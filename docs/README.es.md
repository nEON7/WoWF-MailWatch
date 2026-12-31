# WoWF-MailWatch: MailWatch para WoW Forever

[Čeština](README.cs.md) · [Slovenčina](README.sk.md) · [English](../README.md) · **Español** · [Français](README.fr.md) · [Polski](README.pl.md) · [Italiano](README.it.md) · [Deutsch](README.de.md)

Un pequeño addon para **WoW Forever** (interfaz 16001). Recuerda el correo de todos tus personajes y, al iniciar sesión, te avisa antes de que algo caduque. También puede sugerir qué montones incompletos conviene juntar y en qué personaje.

No saca, envía ni mueve nada por su cuenta: cada paso en el buzón o en el banco empieza con tu clic.

<img src="screenshot-mail-es.png" alt="MailWatch - mail" width="400">
<img src="screenshot-stacks-es.png" alt="MailWatch - stacks" width="400">
<img src="screenshot-crafting-es.png" alt="MailWatch - crafting" width="400">
<img src="screenshot-languages.png" alt="MailWatch - 13 languages" width="400">

## Instalación

1. Copia la carpeta `MailWatch` en `World of Warcraft\_forever_\Interface\AddOns\`.
2. Escribe `/reload` en el juego o reinícialo.
3. Abre una vez el buzón con cada personaje. El banco es opcional: lo que hay en él cuenta como material para fabricar.

## Comandos

| Comando | Qué hace |
|---|---|
| `/mw` | abre o cierra la ventana del correo |
| `/mw stacks` | muestra qué pilas conviene juntar, con un solo plan para todos los personajes: quién envía qué a quién y en qué orden conectarse. El menú bajo el título o un clic en una fila muestra un solo personaje. También cuenta los huecos libres, para que no reúna las cosas un personaje con las bolsas llenas. Con el buzón abierto, un botón bajo la ventana saca del correo los objetos de una carta, los junta, prepara la carta y la envía, un clic por paso |
| `/mw craft` | muestra qué puede fabricar cada personaje con los materiales de todos juntos y qué le falta a una receta. Conéctate una vez con cada personaje para que el addon conozca sus recetas |
| `/mw find linen` | muestra quién tiene un objeto y dónde: bolsas, banco, correo o en camino. El cuadro de búsqueda de la parte inferior de la ventana hace lo mismo |
| `/mw storage Name` | quién se lleva lo que no cabe en otro sitio. Sin ajuste es el personaje con más huecos libres en las bolsas, `off` lo desactiva. Lo que tampoco cabe allí se aconseja dejarlo en el correo. Cuando haya abierto su banco una vez, un interruptor arriba en la vista de pilas (desactivado por defecto) lo tiene en cuenta y muestra qué mover allí desde los buzones demasiado llenos |
| `/mw chat` | muestra el correo en el chat |
| `/mw lang cz` | idioma de la ventana: `en`, `cz`, `sk`, `pl`, `de`, `es`, `fr`, `it`, `pt`, `ru`, `kr`, `cn` o `tw` |
| `/mw days 10` | avisa con 10 días de antelación |
| `/mw forget Name` | olvida un personaje |
| `/mw help` | ayuda |

Hay una guía más detallada en [MailWatch/NAVOD.txt](../MailWatch/NAVOD.txt) (solo en checo).

## Vincular varias licencias y cuentas

### Por qué

WoW guarda los datos de los addons por separado para cada licencia (cuenta de WoW):

```
World of Warcraft\_forever_\WTF\Account\
├── LICENCE1\SavedVariables\MailWatch.lua
├── LICENCE2\SavedVariables\MailWatch.lua
└── LICENCE3\SavedVariables\MailWatch.lua
```

Por eso MailWatch solo ve los personajes de la licencia con la que estás jugando. La solución es que todas las licencias usen una misma carpeta `SavedVariables`. Las demás apuntan a ella mediante un enlace de Windows llamado junction:

```
LICENCE1\SavedVariables          carpeta real (licencia principal)
LICENCE2\SavedVariables  ──────► LICENCE1\SavedVariables
LICENCE3\SavedVariables  ──────► LICENCE1\SavedVariables
```

Funciona con varias licencias de una misma cuenta de Battle.net (`12345678#1`, `12345678#2`) y también con **cuentas de Battle.net distintas**. La condición es que se jueguen desde la misma instalación, para que sus carpetas estén en el mismo `WTF\Account`. La carpeta de una licencia solo se crea tras entrar por primera vez en el juego.

No basta con enlazar solo el archivo `MailWatch.lua`. WoW lo sustituye por uno nuevo al guardar y el enlace se pierde.

### Antes de empezar

- **Se comparten los ajustes de todos los addons**, no solo los de MailWatch. Esto afecta a los ajustes de cuenta. Los de cada personaje siguen separados.
- **Los datos de MailWatch de las demás licencias no se combinan.** Se conservan los de la licencia principal, así que vuelve a abrir el buzón y el banco con los demás personajes.
- **Varios clientes a la vez se sobrescriben.** Cada cliente carga los datos al iniciar sesión y los guarda al cerrarla o con `/reload`. Prevalece el último que guarda, y se pierde lo que otro haya guardado entretanto. Es fiable si alternas: cierra sesión en una licencia y luego entra con la otra.
- Las sugerencias de montones solo combinan personajes del mismo reino y facción.

### Con el script

1. Cierra todos los clientes de WoW y, por seguridad, haz una copia de toda la carpeta `WTF`.
2. Ejecuta `PROPOJIT_LICENCE.bat`. Si no encuentra el juego, pide la ruta. También puedes pasarla como parámetro:
   ```
   PROPOJIT_LICENCE.bat "D:\Games\World of Warcraft"
   ```
3. Introduce el número de la versión del juego, luego el de la licencia principal y confirma con `Y` (`N` cancela). El script pregunta en inglés.

El script instala el addon y vincula **todas las demás** licencias de la carpeta a la principal. No borra sus datos originales, solo los renombra a `SavedVariables_backup`. Los ajustes de addons que falten en la licencia principal se copian en ella. Las licencias ya vinculadas se omiten, así que, tras añadir otra, basta con ejecutarlo de nuevo y elegir la misma principal.

### Manualmente

Si solo quieres vincular algunas licencias. WoW debe estar cerrado y los comandos se escriben en el Símbolo del sistema (`cmd`):

```bat
cd /d "C:\Path\World of Warcraft\_forever_\WTF\Account"
ren "LICENCE2\SavedVariables" SavedVariables_backup
mklink /J "LICENCE2\SavedVariables" "%CD%\LICENCE1\SavedVariables"
```

Comprobación: `dir /AL "LICENCE2"` debe mostrar `<JUNCTION>` junto a `SavedVariables`.

### Deshacerlo

```bat
rmdir "LICENCE2\SavedVariables"
ren "LICENCE2\SavedVariables_backup" SavedVariables
```

> **Atención:** elimina el enlace solo con `rmdir` **sin** `/S`. Un borrado recursivo podría eliminar los datos de la licencia principal.

## Contacto

¿Preguntas, errores o ideas? Escríbeme o abre una incidencia en [GitHub](https://github.com/nEON7/WoWF-MailWatch/issues).

- BattleTag: **nEON#2173**
- Discord: **neon7t**

## Agradecimientos

La vista de oficios se inspira en [Keep or Toss: Forever](https://www.curseforge.com/wow/addons/keep-or-toss-forever), de Aquary, que muestra para qué sirve cada objeto. MailWatch lee las recetas directamente del juego, así que funciona sin él, pero se complementan bien.

## Licencia

Gratis bajo la licencia [MIT](../LICENSE). Puedes usar, modificar y compartir el addon, siempre que mantengas la mención del autor y la fuente: **nEON7**, https://github.com/nEON7/WoWF-MailWatch. La fuente incluida, Carlito, usa la SIL Open Font License 1.1.
