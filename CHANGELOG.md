# Changelog

## 1.22

Fixed: items in sent mail were sometimes listed without a name, as empty brackets. The names are filled in, also in mail saved earlier.

## 1.21

The search has a row of its own with a label, so that it is easy to find.

What is new since 1.6:

- One merging plan for all characters: who sends what to whom and in which order to log in. It counts free bag slots, so nobody collects what would not fit.
- A storage character takes what does not fit elsewhere. Its bank can be counted in with a switch (off by default).
- A button under the window does the work at the mailbox, one click for each step: take the items of one letter out of the mail and stack them, write the letter, send it. The storage character gets a button that empties its mailbox and one that puts things into the bank.
- The Crafting view shows what each character can make from the materials of all characters together, and what is missing.
- Search: who has an item and where - bags, bank, mail or on the way.
- The window can open together with the mailbox and the bank (off by default).
- The window speaks 13 languages.

Log in once on every character so the addon learns its bags and recipes.

## 1.20

A search box at the bottom of the window (or `/mw find linen`) shows who has an item and where: bags, bank, mail or on the way. Gear and soulbound items show up after each character logs in once.

## 1.19

With the bank counted in, the Stacks view says what stays in the mail and why: the storage character has no room, or the owner crafts with it.

## 1.18

The button offers to send a letter only when the attachments really are in it. Attachments the game did not take are tried again, and after closing the mailbox the letter is written again.

## 1.17

With the bank counted in, a character with full bags but room in the bank stays the storage character. Before, another character took over and the buttons at the mailbox and the bank disappeared.

## 1.16

At the bank, the storage character gets a button that puts away trade goods and everything it took out of the mail for storage. Its own food, potions and gear stay in the bags.

## 1.15

A checkbox at the bottom of the window (off by default) opens MailWatch together with the mailbox and the bank, and closes it with them again. At the mailbox, the storage character gets a button that takes out as much mail as fits into the bags.

## 1.14

The third click on the button at the mailbox sends the prepared letter.

## 1.13

A button under the Stacks view does the work at the mailbox, one letter at a time: the first click takes the items out of the mail and stacks them, the second one fills in the letter, and you send it yourself. Mail already on its way to the storage character counts against its free space.

## 1.12

With the bank switch on, partial stacks go straight to the storage character instead of filling up the bags of the others. Only materials the owner crafts with are merged at home.

## 1.11

A switch at the top of the Stacks view counts in the bank of the storage character. It is off by default and shows up once that bank has been opened. When on, the window also lists what to move there from mailboxes that do not fit into the bags; materials the owner crafts with stay.

## 1.10

The plan never overfills bags with a known number of free slots. Items that do not fit go to a storage character (the one with the most free slots, or `/mw storage Name`), and when even that is full, the plan says to leave them in the mail and when that mail expires. The window also shows how many slots a full mailbox would take. The bank is no longer a part of the merging plan, so nobody has to go there; its contents still count as crafting materials.

## 1.9

The merging plan knows how many free bag slots each character has and avoids collecting where it would not fit; the window shows free and needed slots. New Crafting view: what each character can make from the materials of all characters together, and what is missing. Log in once on every character so the addon learns its free slots and recipes.

## 1.8

One merging plan for all characters: the collectors are chosen so that you need the fewest logins and letters, and the window lists the order in which to log in. Use the menu under the title, or click a row, to see the mail and the steps of a single character.

## 1.7

The window speaks 13 languages. German, Spanish, French, Italian, Portuguese, Russian, Korean and Chinese (simplified and traditional) are chosen automatically by the language of the game, Czech, Slovak and Polish (which the game does not offer) by hand. Use the menu at the top of the window or `/mw lang cz`.

## 1.6

First public release: mail expiry warnings across all characters, bag and bank memory, stack merging suggestions.
