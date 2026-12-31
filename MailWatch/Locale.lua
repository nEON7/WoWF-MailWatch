-- Window languages the game itself does not offer. Keys are the English texts,
-- anything missing falls back to English.
-- Texts used on buttons and in dropdowns (marked *) are drawn with the game's own
-- font, so they use only letters that font surely has (no e/r/c with caron etc.).

local _, ns = ...

-- Carlito, SIL Open Font License 1.1, (c) tyPoland Lukasz Dziedzic
ns.FONT = "Interface\\AddOns\\MailWatch\\Carlito-Regular.ttf"
ns.LANGS = { "EN", "CZ", "SK", "PL" }

ns.TEXT = {
  CZ = {
    ["Always"] = "Vždy", ["Expiring only"] = "Jen expirující", ["Never"] = "Nikdy",   -- *
    ["Mail"] = "Pošta", ["Stacks"] = "Stacky", ["%d days"] = "%d dní", ["3 days"] = "3 dny",                -- *
    ["Open at login"] = "Po přihlášení",
    ["Warn before"] = "Varovat předem",
    ["MailWatch - all tracked mail"] = "MailWatch - všechna pošta",
    ["MailWatch - mail expiring within %d days"] = "MailWatch - vyprší do %d dnů",
    ["MailWatch - stacks worth merging"] = "MailWatch - co se vyplatí spojit",
    ["+%d more"] = "+%d dalších",
    ["COD"] = "dobírka",
    ["(returned to sender)"] = "(vráceno odesílateli)",
    ["(probably deleted)"] = "(asi už smazáno)",
    ["(returned mail - deleted when it expires!)"] = "(vrácená pošta - po vypršení zmizí!)",
    ["(sent, mailbox not opened yet)"] = "(odesláno, schránka ještě neotevřena)",
    ["No tracked mail. Open the mailbox on each character once."] = "Žádná pošta. Na každé postavě jednou otevři schránku.",
    ["%s's inbox has %d mails, only %d are visible - empty it!"] = "%s má ve schránce %d dopisů, vidět je jen %d - vyprázdni ji!",
    ["Nothing is expiring soon."] = "Nic brzy nevyprší.",
    ["%s %d in %d partial stacks, saves %d"] = "%s %d ks, načaté stacky: %d, ušetří: %d",
    ["merge on"] = "spojit na",
    ["(send %d from your bags)"] = "(pošli %d z tašek)",
    ["Nothing to merge."] = "Není co spojovat.",
    ["Bags not seen yet (log in once): "] = "Tašky zatím neznám (jednou se přihlas): ",
    ["%d in total, stacks to %d"] = "celkem %d, stack po %d",
    ["bags"] = "tašky", ["bank"] = "banka", ["mail"] = "pošta",
    ["(collect here)"] = "(shromáždit tady)",
    ["From: "] = "Od: ",
    ["Drag to resize"] = "Tažením změníš velikost",
    ["Right-click: automatic size"] = "Pravé tlačítko: automatická velikost",
    ["login warning set to %d days."] = "varování nastaveno na %d dní předem.",
    ["forgot %s."] = "postava %s zapomenuta.",
    ["unknown character %s."] = "postavu %s neznám.",
  },
  SK = {
    ["Always"] = "Vždy", ["Expiring only"] = "Len expirujúce", ["Never"] = "Nikdy",   -- *
    ["Mail"] = "Pošta", ["Stacks"] = "Stacky", ["%d days"] = "%d dní", ["3 days"] = "3 dni",                -- *
    ["Open at login"] = "Po prihlásení",
    ["Warn before"] = "Varovať vopred",
    ["MailWatch - all tracked mail"] = "MailWatch - všetka pošta",
    ["MailWatch - mail expiring within %d days"] = "MailWatch - vyprší do %d dní",
    ["MailWatch - stacks worth merging"] = "MailWatch - čo sa oplatí spojiť",
    ["+%d more"] = "+%d ďalších",
    ["COD"] = "dobierka",
    ["(returned to sender)"] = "(vrátené odosielateľovi)",
    ["(probably deleted)"] = "(asi už zmazané)",
    ["(returned mail - deleted when it expires!)"] = "(vrátená pošta - po vypršaní zmizne!)",
    ["(sent, mailbox not opened yet)"] = "(odoslané, schránka ešte neotvorená)",
    ["No tracked mail. Open the mailbox on each character once."] = "Žiadna pošta. Na každej postave raz otvor schránku.",
    ["%s's inbox has %d mails, only %d are visible - empty it!"] = "%s má v schránke %d listov, vidno len %d - vyprázdni ju!",
    ["Nothing is expiring soon."] = "Nič čoskoro nevyprší.",
    ["%s %d in %d partial stacks, saves %d"] = "%s %d ks, načaté stacky: %d, ušetrí: %d",
    ["merge on"] = "spojiť na",
    ["(send %d from your bags)"] = "(pošli %d z tašiek)",
    ["Nothing to merge."] = "Nie je čo spájať.",
    ["Bags not seen yet (log in once): "] = "Tašky zatiaľ nepoznám (raz sa prihlás): ",
    ["%d in total, stacks to %d"] = "spolu %d, stack po %d",
    ["bags"] = "tašky", ["bank"] = "banka", ["mail"] = "pošta",
    ["(collect here)"] = "(zhromaždiť tu)",
    ["From: "] = "Od: ",
    ["Drag to resize"] = "Ťahaním zmeníš veľkosť",
    ["Right-click: automatic size"] = "Pravé tlačidlo: automatická veľkosť",
    ["login warning set to %d days."] = "varovanie nastavené na %d dní vopred.",
    ["forgot %s."] = "postava %s zabudnutá.",
    ["unknown character %s."] = "postavu %s nepoznám.",
  },
  PL = {
    ["Always"] = "Zawsze", ["Expiring only"] = "Gdy co wygasa", ["Never"] = "Nigdy",  -- *
    ["Mail"] = "Poczta", ["Stacks"] = "Stosy", ["%d days"] = "%d dni", ["3 days"] = "3 dni",                -- *
    ["Open at login"] = "Po zalogowaniu",
    ["Warn before"] = "Ostrzegaj",
    ["MailWatch - all tracked mail"] = "MailWatch - cała poczta",
    ["MailWatch - mail expiring within %d days"] = "MailWatch - wygasa w ciągu %d dni",
    ["MailWatch - stacks worth merging"] = "MailWatch - co warto połączyć",
    ["+%d more"] = "+%d więcej",
    ["COD"] = "za pobraniem",
    ["(returned to sender)"] = "(zwrócono nadawcy)",
    ["(probably deleted)"] = "(pewnie już usunięte)",
    ["(returned mail - deleted when it expires!)"] = "(zwrócona poczta - po wygaśnięciu zniknie!)",
    ["(sent, mailbox not opened yet)"] = "(wysłano, skrzynka jeszcze nieotwarta)",
    ["No tracked mail. Open the mailbox on each character once."] = "Brak poczty. Otwórz raz skrzynkę na każdej postaci.",
    ["%s's inbox has %d mails, only %d are visible - empty it!"] = "%s ma w skrzynce %d listów, widać tylko %d - opróżnij ją!",
    ["Nothing is expiring soon."] = "Nic wkrótce nie wygasa.",
    ["%s %d in %d partial stacks, saves %d"] = "%s %d szt., niepełne stosy: %d, oszczędność: %d",
    ["merge on"] = "połącz na",
    ["(send %d from your bags)"] = "(wyślij %d z toreb)",
    ["Nothing to merge."] = "Nie ma czego łączyć.",
    ["Bags not seen yet (log in once): "] = "Toreb jeszcze nie znam (zaloguj się raz): ",
    ["%d in total, stacks to %d"] = "razem %d, stos po %d",
    ["bags"] = "torby", ["bank"] = "bank", ["mail"] = "poczta",
    ["(collect here)"] = "(zbieraj tutaj)",
    ["From: "] = "Od: ",
    ["Drag to resize"] = "Przeciągnij, aby zmienić rozmiar",
    ["Right-click: automatic size"] = "Prawy przycisk: automatyczny rozmiar",
    ["login warning set to %d days."] = "ostrzeżenie ustawione na %d dni wcześniej.",
    ["forgot %s."] = "zapomniano postać %s.",
    ["unknown character %s."] = "nie znam postaci %s.",
  },
}

-- For the chat, whose font may lack some letters.
local PLAIN = {}
for from, to in ([[á=a ä=a ą=a č=c ć=c ď=d é=e ě=e ę=e í=i ĺ=l ľ=l ł=l ň=n ń=n ó=o ô=o ŕ=r ř=r š=s ś=s ť=t ú=u ů=u ý=y ž=z ź=z ż=z
Á=A Č=C Ć=C Ď=D É=E Ě=E Í=I Ľ=L Ł=L Ň=N Ó=O Ř=R Š=S Ś=S Ť=T Ú=U Ů=U Ý=Y Ž=Z Ź=Z Ż=Z]]):gmatch("(%S+)=(%S)") do PLAIN[from] = to end
function ns.plain(s) return (s:gsub("[\195-\197][\128-\191]", PLAIN)) end
