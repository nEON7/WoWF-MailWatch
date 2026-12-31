-- MailWatch: remembers mail with items/money on every character and
-- warns on login before any of it expires. Also remembers bags and bank and
-- suggests which partial stacks are worth merging, and on which character.
-- Shows what the characters can craft from everything they have together.

local _, ns = ...

local DAY = 86400
local MAIL_DAYS = 30          -- normal mail lifetime
local COD_DAYS = 3            -- COD mail lifetime
local MAX_RECV = ATTACHMENTS_MAX_RECEIVE or 12
local MAX_SEND = ATTACHMENTS_MAX_SEND or 12
local PREFIX = "|cff66bbffMailWatch|r: "
-- newer clients (incl. WoW Forever) only have the C_CurrencyInfo version
local coinText = C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString or GetCoinTextureString

-- only exists on WoW Forever, where characters have surnames
local SURNAME_SEP = Constants and Constants.CharacterNameSeparatorConsts
  and Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR

local me, realm, myKey
local outgoing                -- mail being sent, committed on MAIL_SEND_SUCCESS

local function db()
  MailWatchDB = MailWatchDB or {}
  MailWatchDB.warnDays = MailWatchDB.warnDays or 7
  MailWatchDB.login = MailWatchDB.login or "always"   -- "always", "expiring" or "never"
  if not ns.HAS[MailWatchDB.lang or ""] then MailWatchDB.lang = ns.DEFAULT end   -- see Locale.lua
  MailWatchDB.chars = MailWatchDB.chars or {}
  MailWatchDB.items = MailWatchDB.items or {}         -- itemID -> { link, max stack }
  return MailWatchDB
end

-- text in the chosen language, optionally filled in like format()
local function L(text, ...)
  local t = ns.TEXT[db().lang]
  text = t and t[text] or text
  if select("#", ...) > 0 then return format(text, ...) end
  return text
end

local function say(msg)
  if ns.OWN_FONT[db().lang] then msg = ns.plain(msg) end
  DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. msg)
end

-- "Name" or "Name-Realm" -> "name-realm" (realm without spaces)
-- WoW Forever: "First Surname" (space or hyphen), realm is always our own
local function keyFromName(full)
  if SURNAME_SEP then
    local first, surname = full:match("^([^%s%-]+)[%s%-]+([^%s%-]+)")
    local own = realm:gsub("[%s%-]", ""):lower()
    if first then return first:lower() .. " " .. surname:lower() .. "-" .. own end
    return full:lower() .. "-" .. own
  end
  local name, r = strsplit("-", full, 2)
  r = (r and r ~= "") and r or realm
  return name:lower() .. "-" .. r:gsub("[%s%-]", ""):lower()
end

-- Attachment count; GetInboxItem/GetSendMailItem return order differs between
-- game versions (with or without itemID as the 2nd value).
local function countOf(a, b, c, d)
  if type(b) == "number" then return d end
  return c
end

local function withCount(link, count)
  if count and count > 1 then return link .. "x" .. count end
  return link
end

local function scanInbox()
  local c = db().chars[myKey]
  local now = time()
  local shown, total = GetInboxNumItems()
  local mails = {}
  for i = 1, shown do
    local _, _, sender, subject, money, cod, daysLeft, hasItem, _, wasReturned = GetInboxHeaderInfo(i)
    if daysLeft then
      local items = {}
      if hasItem then
        for j = 1, MAX_RECV do
          local link = GetInboxItemLink(i, j)
          if link then items[#items + 1] = withCount(link, countOf(GetInboxItem(i, j))) end
        end
      end
      if #items > 0 or (money or 0) > 0 or (cod or 0) > 0 then
        mails[#mails + 1] = {
          sender = sender or "?", subject = subject, items = items,
          money = money, cod = cod, returned = wasReturned,
          expires = now + daysLeft * DAY,
        }
      end
    end
  end
  c.mails, c.pending = mails, nil   -- everything sent here so far is now in the inbox
  c.scanned, c.shown, c.total = now, shown, total
end

-- ---- Missing names ------------------------------------------------------

-- The client gives links without a name ("[]") for items it has not loaded yet. The item ID
-- is in them, so the name is filled in later, also in what was saved earlier.
local asked = {}              -- itemID -> true = requested, "done" = the client answered
local function fixLink(text)
  if not text:find("|h[]|h", 1, true) then return text end
  return (text:gsub("(|c[^|]*)(|Hitem:(%d+)[^|]*)|h%[%]|h", function(color, link, id)
    id = tonumber(id)
    local get = C_Item and C_Item.GetItemInfo or GetItemInfo
    local name, full
    if get then name, full = get(id) end
    if name and name ~= "" then
      return (full and full:match("^(|c[^|]*)|H") or color) .. link .. "|h[" .. name .. "]|h"
    end
    if not asked[id] then
      asked[id] = true
      if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
    end
  end))
end

local function fixNames()
  for _, info in pairs(db().items) do
    if info.link then info.link = fixLink(info.link) end
  end
  for _, c in pairs(db().chars) do
    for _, list in ipairs({ c.mails or {}, c.pending or {} }) do
      for _, m in ipairs(list) do
        for i, item in ipairs(m.items or {}) do m.items[i] = fixLink(item) end
      end
    end
    for place, links in pairs(c.other or {}) do
      local fixed = {}
      for link, n in pairs(links) do
        local new = fixLink(link)
        fixed[new] = (fixed[new] or 0) + n
      end
      c.other[place] = fixed
    end
  end
end

-- ---- Bags and bank ------------------------------------------------------

local GetSlots = C_Container and C_Container.GetContainerNumSlots or GetContainerNumSlots

local function maxStack(id)
  local n = C_Item and C_Item.GetItemMaxStackSizeByID and C_Item.GetItemMaxStackSizeByID(id)
  if not n and GetItemInfo then n = select(8, GetItemInfo(id)) end
  if not n and C_Item and C_Item.GetItemInfo then n = select(8, C_Item.GetItemInfo(id)) end
  return n
end

-- id, link, count, bound, locked
local function slotItem(bag, slot)
  if C_Container and C_Container.GetContainerItemInfo then
    local i = C_Container.GetContainerItemInfo(bag, slot)
    if i then return i.itemID, i.hyperlink, i.stackCount, i.isBound, i.isLocked end
    return
  end
  local _, count, locked, _, _, _, link, _, _, id, bound = GetContainerItemInfo(bag, slot)
  return id, link, count, bound, locked
end

local bagIDs, bankIDs = {}, {}
local function findContainers()
  bagIDs, bankIDs = {}, {}
  for bag = 0, NUM_BAG_SLOTS or 4 do bagIDs[#bagIDs + 1] = bag end
  local enum = Enum and Enum.BagIndex
  if enum and enum.ReagentBag then bagIDs[#bagIDs + 1] = enum.ReagentBag end
  local seen = {}
  for _, bag in ipairs(bagIDs) do seen[bag] = true end
  local function addBank(bag)
    if not seen[bag] then seen[bag] = true; bankIDs[#bankIDs + 1] = bag end
  end
  for name, bag in pairs(enum or {}) do      -- old bank bags or new bank tabs
    if name:find("^Bank") or name:find("^CharacterBankTab") or name == "Reagentbank" then addBank(bag) end
  end
  if #bankIDs == 0 then
    addBank(BANK_CONTAINER or -1)
    for i = 1, NUM_BANKBAGSLOTS or 6 do addBank((NUM_BAG_SLOTS or 4) + i) end
  end
end

-- { [itemID] = { count, count, ... } } of everything stackable that can be mailed;
-- nil when the containers are not readable right now
local function scanContainers(ids)
  local out, slots = {}, 0
  for _, bag in ipairs(ids) do
    local n = GetSlots(bag) or 0
    slots = slots + n
    for slot = 1, n do
      local id, link, count, bound = slotItem(bag, slot)
      if id and link and not bound then
        local max = maxStack(id)
        if max and max > 1 then
          db().items[id] = { link = link, max = max }
          out[id] = out[id] or {}
          table.insert(out[id], count or 1)
        end
      end
    end
  end
  if slots > 0 then return out end
end

-- The rest (gear, soulbound and other things that are not stacked), only for the search: link -> count
local function scanOthers(ids)
  local out, slots = {}, 0
  for _, bag in ipairs(ids) do
    local n = GetSlots(bag) or 0
    slots = slots + n
    for slot = 1, n do
      local id, link, count, bound = slotItem(bag, slot)
      if id and link and (bound or (maxStack(id) or 2) < 2) then out[link] = (out[link] or 0) + (count or 1) end
    end
  end
  if slots > 0 then return out end
end

-- Empty slots that take any item, so without quivers, herb bags and the reagent bag
local function freeSlots(ids)
  local get = C_Container and C_Container.GetContainerNumFreeSlots or GetContainerNumFreeSlots
  if not get then return end
  local free, slots = 0, 0
  local reagents = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
  for _, bag in ipairs(ids) do
    local n, family = get(bag)
    slots = slots + (GetSlots(bag) or 0)
    if (family or 0) == 0 and bag ~= reagents then free = free + (n or 0) end
  end
  if slots > 0 then return free end
end

local bankOpen
local function scanBags()
  local c = db().chars[myKey]
  c.free = freeSlots(bagIDs) or c.free
  c.bags = scanContainers(bagIDs) or c.bags
  c.other = c.other or {}
  c.other.bags = scanOthers(bagIDs) or c.other.bags
  if bankOpen then
    c.bank = scanContainers(bankIDs) or c.bank
    c.other.bank = scanOthers(bankIDs) or c.other.bank
    c.bankFree = freeSlots(bankIDs) or c.bankFree
  end
end

local function captureOutgoing(recipient)
  outgoing = nil
  if not recipient or recipient == "" then return end
  local key = keyFromName(recipient)
  if key == myKey or not db().chars[key] then return end   -- only mail to own alts
  local items = {}
  for i = 1, MAX_SEND do
    local link = GetSendMailItemLink(i)
    if link then items[#items + 1] = withCount(link, countOf(GetSendMailItem(i))) end
  end
  local money, cod = GetSendMailMoney() or 0, GetSendMailCOD() or 0
  if #items == 0 and money == 0 and cod == 0 then return end
  outgoing = { key = key, items = items, money = money, cod = cod }
end

local function commitOutgoing()
  if not outgoing then return end
  local c = db().chars[outgoing.key]
  local days = outgoing.cod > 0 and COD_DAYS or MAIL_DAYS
  c.pending = c.pending or {}
  table.insert(c.pending, {
    sender = me, items = outgoing.items, money = outgoing.money, cod = outgoing.cod,
    expires = time() + days * DAY,
  })
  outgoing = nil
end

-- All tracked mail as display entries, soonest first.
-- state: nil = waiting at the recipient, "back" = returned to sender, "gone" = likely deleted
local function collect()
  local d, now = db(), time()
  local out = {}
  local function add(key, c, m, pending)
    local exp, state, where = m.expires, nil, c.name
    if exp <= now then
      if m.returned then
        state = "gone"
      else
        local sc = d.chars[keyFromName(m.sender)]
        if sc and sc.scanned and sc.scanned >= exp then return end  -- sender's own scan holds it now
        key = keyFromName(m.sender)
        exp, state, where = exp + MAIL_DAYS * DAY, "back", m.sender
        if exp <= now then state = "gone" end
      end
    end
    out[#out + 1] = { m = m, exp = exp, state = state, where = where, pending = pending, key = key }
  end
  for key, c in pairs(d.chars) do
    for _, m in ipairs(c.mails or {}) do add(key, c, m) end
    for _, m in ipairs(c.pending or {}) do add(key, c, m, true) end
  end
  table.sort(out, function(a, b) return a.exp < b.exp end)
  return out
end

local function fmtLeft(sec)
  if sec < DAY then return format("%dh", math.ceil(sec / 3600)) end
  return format("%.1fd", sec / DAY)
end

local function contents(m)
  local parts = {}
  for i = 1, math.min(#m.items, 3) do parts[#parts + 1] = m.items[i] end
  if #m.items > 3 then parts[#parts + 1] = L("+%d more", #m.items - 3) end
  if (m.money or 0) > 0 then parts[#parts + 1] = coinText(m.money) end
  if (m.cod or 0) > 0 then parts[#parts + 1] = L("COD") .. " " .. coinText(m.cod) end
  return table.concat(parts, " ")
end

local function line(e, now)
  local left = e.exp - now
  local color = e.state == "gone" and "ff808080"
    or left < 2 * DAY and "ffff4040"
    or left < db().warnDays * DAY and "ffffd100"
    or "ff40ff40"
  local note = ""
  if e.state == "back" then note = " |cffaaaaaa" .. L("(returned to sender)") .. "|r"
  elseif e.state == "gone" then note = " |cffaaaaaa" .. L("(probably deleted)") .. "|r"
  elseif e.m.returned then note = " |cffff4040" .. L("(returned mail - deleted when it expires!)") .. "|r" end
  if e.pending then note = note .. " |cffaaaaaa" .. L("(sent, mailbox not opened yet)") .. "|r" end
  local when = e.state == "gone" and "--" or fmtLeft(left)
  return format("|c%s%s|r %s: %s%s", color, when, e.where, contents(e.m), note)
end

-- Text lines to show: { text, entry }. warnOnly = only mail expiring within warnDays.
local function buildLines(warnOnly, who)
  local now, limit = time(), db().warnDays * DAY
  local out = {}
  for _, e in ipairs(collect()) do
    if (not who or e.key == who) and (not warnOnly or (e.state ~= "gone" and e.exp - now < limit)) then
      out[#out + 1] = { text = line(e, now), entry = e }
    end
  end
  if not warnOnly then
    if #out == 0 and who then out[1] = { text = L("Nothing here."), entry = { char = false } }
    elseif #out == 0 then out[1] = { text = L("No tracked mail. Open the mailbox on each character once.") } end
    for key, c in pairs(db().chars) do
      if (not who or key == who) and c.total and c.shown and c.total > c.shown then
        out[#out + 1] = { text = "|cffff4040"
          .. L("%s's inbox has %d mails, only %d are visible - empty it!", c.name, c.total, c.shown) .. "|r" }
      end
    end
  end
  return out
end

-- ---- Recipes ------------------------------------------------------------

local users                               -- itemID -> { [charKey] = true }, who crafts with it

-- { id, name, made, reagents = { { ids = { itemID, ... }, n = count }, ... } }, from the game itself
local recipes = {}
local function recipeInfo(id)
  if recipes[id] ~= nil then return recipes[id] end
  local get = C_TradeSkillUI and C_TradeSkillUI.GetRecipeSchematic
  if not get then return false end
  local ok, s = pcall(get, id, false)
  if not ok or type(s) ~= "table" or type(s.reagentSlotSchematics) ~= "table" then return false end
  local r = { id = id, name = s.name, made = tonumber(s.quantityMin) or 1, reagents = {} }
  for _, slot in ipairs(s.reagentSlotSchematics) do
    if slot.required ~= false and (slot.quantityRequired or 0) > 0 then
      local ids = {}
      for _, reagent in ipairs(slot.reagents or {}) do
        if reagent.itemID then ids[#ids + 1] = reagent.itemID end
      end
      if #ids == 0 then return false end   -- needs something that cannot be counted
      r.reagents[#r.reagents + 1] = { ids = ids, n = slot.quantityRequired }
    end
  end
  recipes[id] = #r.reagents > 0 and r.name and r or false   -- gathering skills use up nothing
  return recipes[id]
end

-- The game has no list of known recipes while the profession window is closed, but it does
-- tell whether a spell is known and whether that spell is a recipe. So ask for every ID
-- in the ranges the game uses, a small part in each frame.
local RANGES = { { 1, 60000 }, { 400000, 480000 }, { 1200000, 1340000 } }
local PER_FRAME = 4000
local SKILLS = { 40, 129, 142, 164, 165, 171, 185, 186, 197, 202, 333 }   -- professions that make things
local scanning
local function scanRecipes(done)
  if scanning or not IsPlayerSpell or not (C_TradeSkillUI and C_TradeSkillUI.GetRecipeSchematic) then return end
  scanning = true
  local list, range, id = {}, 1, RANGES[1][1]
  local function step()
    for _ = 1, PER_FRAME do
      if id > RANGES[range][2] then
        range = range + 1
        if not RANGES[range] then
          scanning = nil
          local c = db().chars[myKey]
          if #list > 0 or not c.recipes then c.recipes = list end
          c.skills = {}
          local get = C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID
          for _, line in ipairs(SKILLS) do
            local ok, skill = pcall(get or error, line)
            if ok and type(skill) == "table" and (skill.rank or 0) > 0 then c.skills[line] = skill.rank end
          end
          users = nil
          return done()
        end
        id = RANGES[range][1]
      end
      if IsPlayerSpell(id) and recipeInfo(id) then list[#list + 1] = id end
      id = id + 1
    end
    C_Timer.After(0, step)
  end
  step()
end

local function recipeUsers()
  if users then return users end
  users = {}
  for key, c in pairs(db().chars) do
    for _, id in ipairs(c.recipes or {}) do
      local r = recipeInfo(id)
      for _, reagent in ipairs(r and r.reagents or {}) do
        for _, item in ipairs(reagent.ids) do
          users[item] = users[item] or {}
          users[item][key] = true
        end
      end
    end
  end
  return users
end

-- ---- Stack merging ------------------------------------------------------

local PLACES = { "bags", "bank", "mail" }

-- ---- One plan for all characters ----
-- Every character first merges its own partial stacks, so of each item at most one
-- stack per character (the rest that does not fill a stack) has to travel. The slots
-- saved do not depend on who collects the item, so the collectors are chosen to have
-- enough room in their bags, then to need the fewest logins, then to have a use for the
-- item in their professions, then to need the fewest letters and attachments.
-- What does not fit anywhere goes to the storage character, or stays where it is: waiting
-- mail takes no bag slots. The bank is left alone, so that nobody has to go there; only
-- the storage character's one can be counted in, by a click in the window (db().useBank).
-- Then things go straight there, instead of filling up the bags of the others.
local COST_ROOM, COST_STAY, COST_SPACE, COST_LOGIN, COST_STORE, COST_USELESS, COST_LETTER = 1e11, 2e8, 1.5e8, 1e8, 1e6, 1e5, 1e3
local RESERVE = 4                         -- slots left free on the storage character
local STAY = { key = "-" }                -- instead of a collector: leave the item for now

-- The character that takes what does not fit elsewhere: chosen by /mw storage Name, or the
-- one with the most free slots (the same one as long as it has room)
local function storageKey()
  local d = db()
  if d.storage == "off" then return end
  if d.chars[d.storage or ""] then return d.storage end
  local mine, best = d.chars[myKey], nil
  local function room(key)
    local c = d.chars[key or ""]
    if c and c.realm == mine.realm and (not c.faction or not mine.faction or c.faction == mine.faction)
      then
      -- full bags do not matter while there is room in the bank to empty them into
      local bank = d.useBank and c.bankFree or 0
      if (c.free or 0) + bank > RESERVE then return (c.free or 0) + bank, bank > RESERVE end
    end
  end
  local lastRoom, lastBank = room(d.storageLast)
  local banked = false                     -- a bank with room beats a storage without one
  for key in pairs(d.chars) do banked = banked or select(2, room(key)) or false end
  if lastRoom and (lastBank or not banked) then return d.storageLast end
  for key in pairs(d.chars) do
    local n, bank = room(key)
    if n and (bank or not banked) then
      local top = best and room(best)
      if not best or n > top or n == top and key < best then best = key end
    end
  end
  d.storageLast = best
  return best
end

-- Who sends item g when owner t collects it: { { from = owner, n = count }, ... }
local function movesTo(g, t)
  if g.moves_[t.key] then return g.moves_[t.key] end
  if g.bank and t == g.guest then          -- the bank takes all of it, not just the rests
    local out = {}
    for _, o in ipairs(g.owners) do
      if o ~= t and o.partial > 0 then out[#out + 1] = { from = o, n = o.partial, parts = math.ceil(o.partial / g.max) } end
    end
    g.moves_[t.key] = out
    return out
  end
  local movers, sum = {}, t.rest
  for _, o in ipairs(g.owners) do
    if o ~= t and o.rest > 0 then movers[#movers + 1] = { from = o, n = o.rest, parts = 1 }; sum = sum + o.rest end
  end
  table.sort(movers, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.from.key < b.from.key end)
  for i = 1, t == g.guest and 0 or #movers do     -- leave out what would not save a slot anyway
    local n = movers[i].n
    if math.ceil((sum - n) / g.max) < math.ceil(sum / g.max) then movers[i].skip = true; sum = sum - n end
  end
  local out = {}
  for _, m in ipairs(movers) do if not m.skip then out[#out + 1] = m end end
  g.moves_[t.key] = out
  return out
end

-- What happens when t collects g: moves = letters, merges = owners that put stacks together,
-- slots = how the number of used bag slots changes (mail is taken out into the bags).
local function effect(g, t)
  if g.effects[t.key] then return g.effects[t.key] end
  local out = { moves = (g.travels or t == g.guest) and t ~= STAY and movesTo(g, t) or {}, merges = {}, slots = {}, space = 0 }
  local sent, incoming = {}, 0
  for _, m in ipairs(out.moves) do
    sent[m.from.key] = m.n
    incoming = incoming + m.n
  end
  local function owner(o)
    local gets = o == t and incoming or 0
    if gets == 0 and not sent[o.key] and not o.merges then return end
    local change = math.ceil((math.max(0, o.loose - (sent[o.key] or 0)) + gets) / g.max) - o.bagStacks
    if t == STAY and change > 0 then return end        -- merging that needs no room is still fine
    if g.bank and change > 0 and o.key ~= g.bank and not (g.crafters and g.crafters[o.key]) then
      out.space = out.space + change
    end
    if change ~= 0 then out.slots[#out.slots + 1] = { key = o.key, n = change } end
    -- what is sent away completely comes together on the way out of the mailbox
    if gets > 0 or o.merges and o.loose > (sent[o.key] or 0) then out.merges[#out.merges + 1] = o end
  end
  for _, o in ipairs(g.owners) do owner(o) end
  if t == g.guest and not g.guestOwns then owner(t) end
  g.effects[t.key] = out
  return out
end

-- Login order: whoever has nothing more to receive goes first. In a circle
-- (A sends to B and B to A) somebody has to come back later to collect.
-- edges[from][to] = attachments, visits = set of characters to log in to
local function route(edges, visits)
  local wait, sends, todo, left = {}, {}, {}, 0
  for key in pairs(visits) do
    wait[key], sends[key], todo[key], left = 0, edges[key] ~= nil, true, left + 1
  end
  for _, tos in pairs(edges) do for to in pairs(tos) do wait[to] = wait[to] + 1 end end
  local order, seen = {}, {}
  while left > 0 do
    local best
    for key in pairs(todo) do
      if not best or wait[key] < wait[best]
        or wait[key] == wait[best] and ((key == myKey) ~= (best == myKey) and key == myKey
          or (key == myKey) == (best == myKey) and ((sends[key] and not sends[best])
          or sends[key] == sends[best] and key < best)) then best = key end
    end
    -- nobody is free: only a character that still has something to send breaks the circle
    if wait[best] > 0 and not sends[best] then
      for key in pairs(todo) do
        if sends[key] and (not sends[best] or wait[key] < wait[best]
          or wait[key] == wait[best] and key < best) then best = key end
      end
    end
    order[#order + 1] = { key = best, again = seen[best] }
    seen[best] = true
    if wait[best] == 0 then todo[best] = nil; left = left - 1 end
    if sends[best] then
      sends[best] = false
      for to in pairs(edges[best]) do wait[to] = wait[to] - 1 end
    end
  end
  return order
end

-- What a set of collectors costs. Changing one item only touches its own letters;
-- the login count depends just on who writes to whom, so it is remembered.
local function newScore(groups, targets, logins, storage)
  local score = { edges = {}, need = {}, attached = 0, useless = 0, stay = 0, stored = 0, space = 0, over = 0 }
  local edges, need, busy = score.edges, score.need, {}
  local chars = db().chars
  logins = logins or {}
  function score.move(g, t, by)             -- by = 1 adds the work on an item, -1 removes it
    local e = effect(g, t)
    score.space = score.space + e.space * by
    for _, s in ipairs(e.slots) do need[s.key] = (need[s.key] or 0) + s.n * by end
    for _, o in ipairs(e.merges) do
      local n = (busy[o.key] or 0) + by
      busy[o.key] = n > 0 and n or nil
    end
    if t == STAY then score.stay = score.stay + g.saves * by end
    if t == g.guest then score.stored = score.stored + by end
    if #e.moves > 0 and g.useful and not g.useful[t.key] then score.useless = score.useless + by end
    for _, m in ipairs(e.moves) do
      local from = m.from.key
      edges[from] = edges[from] or {}
      local n = (edges[from][t.key] or 0) + m.parts * by
      edges[from][t.key] = n > 0 and n or nil
      if not next(edges[from]) then edges[from] = nil end
      score.attached = score.attached + m.parts * by
    end
  end
  function score.order()
    local visits = {}
    for key in pairs(busy) do visits[key] = true end
    for from, tos in pairs(edges) do
      visits[from] = true
      for to in pairs(tos) do visits[to] = true end
    end
    return route(edges, visits)
  end
  function score.cost()
    local letters, parts, over = 0, {}, 0
    for key, n in pairs(need) do
      local free = chars[key].free         -- nil = not seen yet, do not hold it against anybody
      if free and key == storage then
        free = math.max(0, free - RESERVE) + (db().useBank and chars[key].bankFree or 0)
      end
      if free and n > 0 and n > free then over = over + n - free end
    end
    score.over = over
    for from, tos in pairs(edges) do
      for to, n in pairs(tos) do
        letters = letters + math.ceil(n / MAX_SEND)
        parts[#parts + 1] = from .. ">" .. to
      end
    end
    for key in pairs(busy) do parts[#parts + 1] = key end
    table.sort(parts)
    local id = table.concat(parts, "|")
    logins[id] = logins[id] or #score.order()
    return over * COST_ROOM + score.stay * COST_STAY + score.space * COST_SPACE + logins[id] * COST_LOGIN + score.stored * COST_STORE
      + score.useless * COST_USELESS + letters * COST_LETTER + score.attached
  end
  for i, g in ipairs(groups) do score.move(g, targets[i], 1) end
  return score
end

-- Try several starting points (the plan from last time, the biggest owners, everything
-- to one character) and improve each one item at a time. The earlier start wins a tie,
-- so the plan does not change its mind while it is being carried out.
local function makePlan(groups, storage)
  local last = db().targets or {}
  local hubs, starts = {}, {}
  local function start(choose)
    local t = {}
    for i, g in ipairs(groups) do
      t[i] = g.owners[1]
      for _, o in ipairs(g.options) do if choose(g, o) then t[i] = o; break end end
    end
    starts[#starts + 1] = t
  end
  start(function(g, o) return last[g.id] == o.key end)
  start(function() return true end)
  start(function(_, o) return o == STAY end)          -- always fits, so there is always a plan that does
  for _, g in ipairs(groups) do
    if g.travels then for _, o in ipairs(g.owners) do hubs[o.key] = true end end
  end
  local keys = {}
  for key in pairs(hubs) do keys[#keys + 1] = key end
  table.sort(keys)
  for _, key in ipairs(keys) do start(function(g, o) return o.key == key and o ~= g.guest end) end

  local best, bestCost
  local logins, tries = {}, 0
  for _, t in ipairs(starts) do
    if tries > 2500 then break end         -- many characters: good enough, do not freeze the game
    local score = newScore(groups, t, logins, storage)
    local cost, better = score.cost(), true
    local over = score.over                -- of the accepted plan, not of the last try
    while better do
      better = false
      for i, g in ipairs(groups) do
        for _, o in ipairs(g.options) do
          local old = t[i]
          -- storage and staying are only for what does not fit
          if o ~= old and (g.bank or over > 0 or old == STAY or o ~= STAY and o ~= g.guest) then
            score.move(g, old, -1)
            score.move(g, o, 1)
            local c = score.cost()
            tries = tries + 1
            if c < cost then
              t[i], cost, over, better = o, c, score.over, true
            else
              score.move(g, o, -1)
              score.move(g, old, 1)
            end
          end
        end
      end
    end
    if not bestCost or cost < bestCost then best, bestCost = t, cost end
  end

  -- little room: give it to the items that save the most slots
  local score = newScore(groups, best, logins, storage)
  for i, g in ipairs(groups) do
    for j, h in ipairs(groups) do
      if best[i] ~= STAY or tries > 6000 then break end
      if best[j] ~= STAY and h.saves < g.saves then
        for _, o in ipairs(g.options) do
          if o.key == best[j].key then
            score.move(g, STAY, -1); score.move(h, best[j], -1)
            score.move(g, o, 1); score.move(h, STAY, 1)
            local c = score.cost()
            tries = tries + 1
            if c < bestCost then
              best[i], best[j], bestCost = o, STAY, c
            else
              score.move(g, o, -1); score.move(h, STAY, -1)
              score.move(g, STAY, 1); score.move(h, best[j], 1)
            end
            break
          end
        end
      end
    end
  end

  local plan = { cost = bestCost, order = score.order(), edges = score.edges, chars = {} }
  local targets = {}
  local function char(key)
    plan.chars[key] = plan.chars[key] or { to = {}, from = {}, merge = {}, stay = {}, sending = 0, need = score.need[key] or 0 }
    return plan.chars[key]
  end
  for i, g in ipairs(groups) do
    local t = best[i]
    local e, done = effect(g, t), {}
    g.moves, g.stay, g.merging = e.moves, t == STAY, e.merges
    g.target = t ~= STAY and t or nil
    for _, m in ipairs(g.moves) do
      local c = char(m.from.key)
      c.to[t.key] = c.to[t.key] or {}
      table.insert(c.to[t.key], { g = g, n = m.n, parts = m.parts, owner = m.from })
      c.sending = c.sending + m.parts
      char(t.key).from[m.from.key] = m.from.name
    end
    for _, o in ipairs(e.merges) do
      done[o.key] = true
      table.insert(char(o.key).merge, { g = g, owner = o })
    end
    if g.stay then
      for _, o in ipairs(g.owners) do
        if o.partial > 0 and not done[o.key] then table.insert(char(o.key).stay, { g = g, owner = o }) end
      end
    end
    if #g.moves > 0 or g.stay then targets[g.id] = t.key end
  end
  db().targets = targets
  return plan
end

-- Everything stackable that my characters can mail to each other:
-- itemID -> charKey -> { total, partial, bags = {}, bank = {}, mail = {} }
local function holdings()
  local d = db()
  local mine = d.chars[myKey]
  local all = {}
  local function add(id, key, place, count, link, exp)
    local c = d.chars[key]
    if not c or c.realm ~= mine.realm then return end
    if c.faction and mine.faction and c.faction ~= mine.faction then return end
    local info = d.items[id]
    if not info then
      local max = maxStack(id)
      if not max then return end       -- not cached yet, shows up on the next refresh
      info = { link = link, max = max }
      d.items[id] = info
    end
    if info.max < 2 then return end
    all[id] = all[id] or {}
    local o = all[id][key]
    if not o then
      o = { key = key, name = c.name, total = 0, partial = 0, stacks = 0, loose = 0, bagStacks = 0,
        bags = {}, bank = {}, mail = {} }
      all[id][key] = o
    end
    o.total = o.total + count
    table.insert(o[place], count)
    if exp and (not o.exp or exp < o.exp) then o.exp = exp end
    if count < info.max and place ~= "bank" then     -- the bank is not a part of the plan
      o.partial = o.partial + count
      o.stacks = o.stacks + 1
      o.loose = o.loose + count                      -- ends up in the bags
      if place == "bags" then o.bagStacks = o.bagStacks + 1 end
    end
  end
  for key, c in pairs(d.chars) do
    for _, place in ipairs({ "bags", "bank" }) do
      for id, counts in pairs(c[place] or {}) do
        for _, n in ipairs(counts) do add(id, key, place, n) end
      end
    end
  end
  for _, e in ipairs(collect()) do
    if e.state ~= "gone" and (e.m.cod or 0) == 0 then
      for _, item in ipairs(e.m.items) do
        local id = tonumber(item:match("item:(%d+)"))
        local link, n = item:match("^(.*|r)x(%d+)$")
        if id then add(id, e.key, "mail", tonumber(n) or 1, link or item, e.exp) end
      end
    end
  end
  return all
end

-- Items whose partial stacks would fit into fewer slots if put together, and the plan.
-- Full stacks stay where they are.
local function findMerges()
  local d = db()
  local all, crafters, storage = holdings(), recipeUsers(), storageKey()
  local bank = d.useBank and storage and d.chars[storage].bankFree and storage or nil
  local out = {}
  local ids = {}
  for id in pairs(all) do ids[#ids + 1] = id end
  table.sort(ids)
  for _, id in ipairs(ids) do
    local owners = all[id]
    local max = d.items[id].max
    local g = { id = id, link = d.items[id].link, max = max, total = 0, partial = 0, stacks = 0, owners = {} }
    for _, o in pairs(owners) do
      g.owners[#g.owners + 1] = o
      g.total, g.partial, g.stacks = g.total + o.total, g.partial + o.partial, g.stacks + o.stacks
    end
    g.saves = g.stacks - math.ceil(g.partial / max)
    if g.saves > 0 then
      table.sort(g.owners, function(a, b)
        if (a.stacks > 0) ~= (b.stacks > 0) then return a.stacks > 0 end
        if a.total ~= b.total then return a.total > b.total end
        return a.name < b.name
      end)
      local rests, sum = 0, 0
      for _, o in ipairs(g.owners) do
        o.rest = o.partial % max
        o.merges = o.stacks > math.ceil(o.partial / max)      -- saves a slot without any mail
        if o.rest > 0 then rests, sum = rests + 1, sum + o.rest end
      end
      g.moves_, g.effects, g.travels = {}, {}, rests > math.ceil(sum / max)
      g.options = {}
      for i, o in ipairs(g.owners) do if g.travels or i == 1 then g.options[i] = o end end
      g.bank, g.crafters = bank, crafters[id]
      if bank and owners[bank] and not g.travels then
        g.guest, g.guestOwns = owners[bank], true
        if g.options[1] ~= g.guest then g.options[2] = g.guest end
      elseif storage and not owners[storage] then
        g.guest = { key = storage, name = d.chars[storage].name, total = 0, partial = 0, stacks = 0, rest = 0,
          loose = 0, bagStacks = 0, bags = {}, bank = {}, mail = {} }
        g.options[#g.options + 1] = g.guest
      end
      g.options[#g.options + 1] = STAY
      for _, o in ipairs(g.owners) do       -- matters only when some of the owners can use it
        if crafters[id] and crafters[id][o.key] then g.useful = crafters[id] end
      end
      out[#out + 1] = g
    end
  end
  local plan = makePlan(out, storage)
  for _, g in ipairs(out) do
    for _, m in ipairs(g.moves) do
      if m.from.key == myKey then            -- what I can send right now
        local n = 0
        for _, count in ipairs(m.from.bags) do if count < g.max then n = n + count end end
        g.send = n > 0 and math.min(n, m.n) or nil
      end
    end
  end
  table.sort(out, function(a, b)
    if (a.send ~= nil) ~= (b.send ~= nil) then return a.send ~= nil end
    if a.stay ~= b.stay then return b.stay end
    if a.saves ~= b.saves then return a.saves > b.saves end
    if a.total ~= b.total then return a.total > b.total end
    return a.id < b.id
  end)
  return out, plan
end

local GREY, BLUE = "|cffaaaaaa", "|cff66bbff"

-- "no room, leave it (mail expires in 18.3d)"
local function stayText(owners)
  local exp
  for _, o in ipairs(owners) do if o.exp and (not exp or o.exp < exp) then exp = o.exp end end
  return exp and " " .. GREY .. "(" .. L("mail expires in %s", fmtLeft(exp - time())) .. ")|r" or ""
end

local function mergeText(g)
  local t = L("%s %d in %d partial stacks, saves %d", g.link, g.partial, g.stacks, g.saves) .. " " .. GREY .. "->|r "
  if #g.moves > 0 then
    t = t .. BLUE .. g.target.name .. "|r"
    if g.target == g.guest then t = t .. " " .. GREY .. L("(storage)") .. "|r" end
  elseif g.banked then
    t = t .. BLUE .. g.banked .. "|r " .. GREY .. L("(storage)") .. "|r"
  elseif g.stay and #g.merging == 0 then
    t = t .. L("no room, leave it") .. stayText(g.owners)
  else
    local names = {}
    for _, o in ipairs(g.merging) do names[#names + 1] = o.name end
    t = t .. GREY .. L("merge on") .. "|r " .. table.concat(names, ", ")
  end
  if g.send then t = t .. " |cff40ff40" .. L("(send %d from your bags)", g.send) .. "|r" end
  return t
end

-- "bags 5+3, mail 2": where the partial stacks of an owner are
local function placesText(o, max)
  local parts = {}
  for _, place in ipairs({ "bags", "mail" }) do
    local counts = {}
    for _, n in ipairs(o[place]) do if n < max then counts[#counts + 1] = n end end
    if #counts > 0 then parts[#parts + 1] = L(place) .. " " .. table.concat(counts, "+") end
  end
  if #parts == 0 then return "" end
  return GREY .. "(" .. table.concat(parts, ", ") .. ")|r"
end

local function sortedNames(set)
  local out = {}
  for _, name in pairs(set) do out[#out + 1] = name end
  table.sort(out)
  return table.concat(out, ", ")
end

-- Everything that waits in the mail (without COD): charKey -> itemID -> { n, full, least, link, exp }
local function waiting()
  local d, out = db(), {}
  for _, e in ipairs(collect()) do
    if e.state ~= "gone" and (e.m.cod or 0) == 0 then
      for _, item in ipairs(e.m.items) do
        local id = tonumber(item:match("item:(%d+)")) or 0
        local link, count = item:match("^(.*|r)x(%d+)$")
        count = tonumber(count) or 1
        local max = d.items[id] and d.items[id].max or maxStack(id) or 1
        out[e.key] = out[e.key] or {}
        local w = out[e.key][id] or { id = id, link = link or item, max = max, n = 0, full = 0, least = count, exp = e.exp }
        out[e.key][id] = w
        w.n, w.exp, w.least = w.n + count, math.min(w.exp, e.exp), math.min(w.least, count)
        if count >= max then w.full = w.full + count end
      end
    end
  end
  return out
end

-- Bag slots it takes to empty the whole mailbox, per character
local function mailSlots(mail)
  local d, out = db(), {}
  for key, items in pairs(mail) do
    for id, w in pairs(items) do
      local room = 0                       -- in the stacks that are already in the bags
      for _, count in ipairs(d.chars[key] and d.chars[key].bags and d.chars[key].bags[id] or {}) do room = room + w.max - count end
      out[key] = (out[key] or 0) + math.max(0, math.ceil((w.n - room) / w.max))
    end
  end
  return out
end

-- With the bank counted in: what to move there from mailboxes that do not fit into the
-- bags, soonest expiring first. Left out is what the plan already deals with and what the
-- owner crafts with. Returns charKey -> { { id, link, n, exp }, ..., slots = N } and what is
-- left in the mail: charKey -> { full = no room in the storage, craft = used there, each a list with slots }
local function bankMoves(groups, plan)
  local chars, key = db().chars, storageKey()
  local c = key and chars[key]
  if not db().useBank or not c or not c.bankFree then return {} end
  local mail, planned, all, out, left = waiting(), {}, {}, {}, {}
  local function leave(why, from, w, n)
    left[from] = left[from] or { full = { slots = 0 }, craft = { slots = 0 } }
    local list = left[from][why]
    list.slots = list.slots + math.ceil(n / w.max)
    list[#list + 1] = { id = w.id, link = w.link, n = n }
  end
  local slots, crafters = mailSlots(mail), recipeUsers()
  for _, g in ipairs(groups) do
    for _, m in ipairs(g.moves) do planned[m.from.key .. g.id] = true end
    for _, o in ipairs(g.merging) do planned[o.key .. g.id] = true end
  end
  for from, items in pairs(mail) do
    local f = chars[from]
    if from ~= key and f and f.free and slots[from] > f.free and f.realm == c.realm and f.faction == c.faction then
      for id, w in pairs(items) do
        local n = planned[from .. id] and w.full or w.n
        if n > 0 and crafters[id] and crafters[id][from] then leave("craft", from, w, n)
        elseif n > 0 then
          all[#all + 1] = { from = from, id = id, link = w.link, max = w.max, n = n, exp = w.exp }
        end
      end
    end
  end
  table.sort(all, function(a, b)
    if a.exp ~= b.exp then return a.exp < b.exp end
    if a.from ~= b.from then return a.from < b.from end
    return a.id < b.id
  end)
  local room = c.bankFree + math.max(0, (c.free or 0) - RESERVE) - math.max(0, plan.chars[key] and plan.chars[key].need or 0)
    - (slots[key] or 0)                    -- what already waits in its mailbox or is on the way
  for _, m in ipairs(all) do
    local take = math.max(0, math.min(math.ceil(m.n / m.max), room))
    if m.n > take * m.max then leave("full", m.from, m, m.n - take * m.max) end
    if take > 0 then
      room = room - take
      m.n = math.min(m.n, take * m.max)
      out[m.from] = out[m.from] or { slots = 0 }
      out[m.from].slots = out[m.from].slots + take
      table.insert(out[m.from], m)
    end
  end
  for _, l in pairs(left) do
    table.sort(l.craft, function(a, b) return a.id < b.id end)
  end
  return out, left
end

-- "free slots: 4, needs: 9", red when it does not fit
local function roomText(key, p)
  local free = db().chars[key].free
  if not free then return "" end
  local text = L("free slots: %d", free)
  if p.need > 0 then text = text .. ", " .. L("needs: %d", p.need) end
  if db().chars[key].bankFree then text = text .. ", " .. L("bank") .. ": " .. db().chars[key].bankFree end
  if db().useBank and key == storageKey() then free = free + (db().chars[key].bankFree or 0) end
  return " " .. (p.need > free and "|cffff4040" or GREY) .. "(" .. text .. ")|r"
end

local function buildStackLines(who)
  local groups, plan = findMerges()
  local out, chars = {}, db().chars
  local store = storageKey()
  local moves, left = bankMoves(groups, plan)
  left = left or {}
  local moveTitle = "|cffffd100" .. L("Move to the bank of %s:", store and chars[store].name or "") .. "|r"
  if store and chars[store].bankFree then
    out[1] = { entry = { toggle = true }, text = (db().useBank and "|cff40ff40[x]|r " or GREY .. "[  ]|r ")
      .. L("count in the bank of %s (free: %d)", chars[store].name, chars[store].bankFree) }
  end
  local function moveRows()                -- who has something for the bank
    if not next(moves) then return end
    out[#out + 1] = { entry = { char = store }, text = moveTitle }
    local keys = {}
    for key in pairs(moves) do keys[#keys + 1] = key end
    table.sort(keys)
    for _, key in ipairs(keys) do
      out[#out + 1] = { entry = { char = key }, text = "   " .. BLUE .. chars[key].name .. "|r - " .. L("send: %d", moves[key].slots)
        .. ", " .. L("letters: %d", math.ceil(moves[key].slots / MAX_SEND)) }
    end
  end
  local function leftRows(key)             -- why the rest is not offered anywhere
    for _, why in ipairs(left[key] and { "full", "craft" } or {}) do
      local list, names = left[key][why], {}
      for _, m in ipairs(list) do names[#names + 1] = withCount(m.link, m.n) end
      if #names > 0 then
        out[#out + 1] = { entry = { char = false }, text = GREY .. (why == "full"
          and L("Stays in the mail, %s has no room (stacks: %d):", chars[store].name, list.slots)
          or L("Stays in the mail for crafting here (stacks: %d):", list.slots)) .. "|r " .. table.concat(names, ", ") }
      end
    end
  end
  if who then
    local p = plan.chars[who]
    if not p and not moves[who] and not left[who] and not (who == store and next(moves)) then
      out[#out + 1] = { text = L("Nothing here."), entry = { char = false } }
      return out
    end
    p = p or { to = {}, from = {}, merge = {}, stay = {}, sending = 0, need = 0 }
    for _, step in ipairs(plan.order) do      -- recipients in login order
      local list = p.to[step.key]
      if list and not step.again then
        local parts = 0
        for _, m in ipairs(list) do parts = parts + m.parts end
        out[#out + 1] = { entry = { char = step.key }, text = "|cffffd100" .. L("Send to:") .. "|r " .. BLUE .. chars[step.key].name
          .. "|r " .. GREY .. "(" .. L("letters: %d", math.ceil(parts / MAX_SEND)) .. ")|r" }
        for _, m in ipairs(list) do
          out[#out + 1] = { entry = { merge = m.g }, text = "   " .. withCount(m.g.link, m.n) .. " " .. placesText(m.owner, m.g.max) }
        end
      end
    end
    if #p.merge > 0 then
      local from = next(p.from) and " " .. GREY .. "(" .. L("after mail from:") .. " " .. sortedNames(p.from) .. ")|r" or ""
      out[#out + 1] = { entry = { char = false }, text = "|cffffd100" .. L("Merge here:") .. "|r" .. roomText(who, p) .. from }
      for _, m in ipairs(p.merge) do
        out[#out + 1] = { entry = { merge = m.g }, text = "   " .. m.g.link .. " " .. placesText(m.owner, m.g.max) }
      end
    end
    local banked = {}
    if moves[who] then
      out[#out + 1] = { entry = { char = store }, text = moveTitle .. " " .. GREY .. "("
        .. L("letters: %d", math.ceil(moves[who].slots / MAX_SEND)) .. ")|r" }
      for _, m in ipairs(moves[who]) do
        banked[m.id] = true
        out[#out + 1] = { entry = { char = store }, text = "   " .. withCount(m.link, m.n) .. stayText({ m }) }
      end
    elseif who == store then moveRows() end
    for i = #p.stay, 1, -1 do if banked[p.stay[i].g.id] then table.remove(p.stay, i) end end
    if #p.stay > 0 then
      out[#out + 1] = { entry = { char = false }, text = "|cffffd100" .. L("No room, leave for now:") .. "|r" }
      for _, m in ipairs(p.stay) do
        out[#out + 1] = { entry = { merge = m.g }, text = "   " .. m.g.link .. " " .. placesText(m.owner, m.g.max) .. stayText({ m.owner }) }
      end
    end
    leftRows(who)
    return out
  end

  if #plan.order > 1 then
    out[#out + 1] = { text = "|cffffd100" .. L("Login order:") .. "|r" }
    for i, step in ipairs(plan.order) do
      local p, parts = plan.chars[step.key], {}
      if step.again then parts[1] = L("collect mail")
      else
        if p.sending > 0 then parts[#parts + 1] = L("send: %d", p.sending) end
        if #p.merge > 0 then parts[#parts + 1] = L("merge: %d", #p.merge) end
      end
      out[#out + 1] = { entry = { char = step.key }, text = format("%d. %s%s|r - %s", i, BLUE, chars[step.key].name, table.concat(parts, ", ")) .. (step.again and "" or roomText(step.key, p)) }
    end
  end
  moveRows()
  local banked = {}
  for _, list in pairs(moves) do for _, m in ipairs(list) do banked[m.id] = true end end
  for _, g in ipairs(groups) do if g.stay and banked[g.id] then g.banked = chars[store].name end end
  for _, g in ipairs(groups) do out[#out + 1] = { text = mergeText(g), entry = { merge = g } } end
  if #groups == 0 then out[#out + 1] = { text = L("Nothing to merge.") } end
  local slots = {}
  for key, n in pairs(mailSlots(waiting())) do
    local c = chars[key]
    if c and c.free and n > c.free then slots[key] = format("%s %d (%s)", c.name, n, L("free slots: %d", c.free)) end
  end
  if next(slots) then
    out[#out + 1] = { text = GREY .. L("Slots needed to take out all mail: ") .. sortedNames(slots) .. "|r" }
  end
  for _, why in ipairs({ "full", "craft" }) do
    local names = {}
    for key, l in pairs(left) do
      if l[why].slots > 0 then names[key] = chars[key].name .. " " .. l[why].slots end
    end
    if next(names) then
      out[#out + 1] = { text = GREY .. (why == "full" and L("Stacks that stay in the mail, %s has no room: ", chars[store].name)
        or L("Stacks that stay in the mail for crafting: ")) .. sortedNames(names) .. "|r" }
    end
  end
  local missing, unknown = {}, {}
  for key, c in pairs(chars) do
    if not c.bags then missing[key] = c.name
    elseif not c.free and plan.chars[key] then unknown[key] = c.name end
  end
  if next(missing) then
    out[#out + 1] = { text = GREY .. L("Bags not seen yet (log in once): ") .. sortedNames(missing) .. "|r" }
  end
  if next(unknown) then
    out[#out + 1] = { text = GREY .. L("Free slots not seen yet (log in once): ") .. sortedNames(unknown) .. "|r" }
  end
  return out
end

-- ---- Crafting -----------------------------------------------------------

local function skillText(skills)
  local get = C_TradeSkillUI and C_TradeSkillUI.GetTradeSkillDisplayName
  local out = {}
  for id, skill in pairs(skills or {}) do
    local ok, name = pcall(get or error, id)
    if ok and type(name) == "string" and name ~= "" then out[#out + 1] = name .. " " .. skill end
  end
  table.sort(out)
  return table.concat(out, ", ")
end

local function itemName(id)
  local info = db().items[id]
  if info and info.link then return info.link end
  local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
  if not name and C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
  return name or "#" .. id
end

-- What a character can make from the materials of all characters. Every recipe is counted
-- on its own, as if nothing else was made. Returns recipes that can be made and those
-- that lack a single kind of material.
local function craftable(key, all)
  local can, almost = {}, {}
  for _, id in ipairs(db().chars[key].recipes or {}) do
    local r = recipeInfo(id)
    if r then
      local e = { key = key, craft = r, n = math.huge, here = math.huge, have = {} }
      local lacking, lack = 0, nil
      for i, reagent in ipairs(r.reagents) do
        local total, own, owners = 0, 0, {}
        for _, item in ipairs(reagent.ids) do
          for k, o in pairs(all[item] or {}) do
            total = total + o.total
            owners[k] = (owners[k] or 0) + o.total
            if k == key then own = own + o.total end
          end
        end
        e.have[i] = { total = total, owners = owners }
        e.n = math.min(e.n, math.floor(total / reagent.n))
        e.here = math.min(e.here, math.floor(own / reagent.n))
        if total < reagent.n then lacking, lack = lacking + 1, { reagent = reagent, n = reagent.n - total } end
      end
      if e.n > 0 then can[#can + 1] = e
      elseif lacking == 1 and #r.reagents > 1 then e.lack = lack; almost[#almost + 1] = e end
    end
  end
  local function order(a, b)
    if a.n ~= b.n then return a.n > b.n end
    if a.craft.name ~= b.craft.name then return a.craft.name < b.craft.name end
    return a.craft.id < b.craft.id
  end
  table.sort(can, order)
  table.sort(almost, order)
  return can, almost
end

local FEW = 5                             -- recipes per character in the view of all characters
local function buildCraftLines(who)
  local all, chars = holdings(), db().chars
  local mine, keys, unknown, out = chars[myKey], {}, {}, {}
  for key, c in pairs(chars) do
    local same = c.realm == mine.realm and (not c.faction or not mine.faction or c.faction == mine.faction)
    if same and (not who or key == who) then
      if c.recipes then keys[#keys + 1] = key else unknown[key] = c.name end
    end
  end
  table.sort(keys, function(a, b) return chars[a].name < chars[b].name end)
  for _, key in ipairs(keys) do
    local can, almost = craftable(key, all)
    if #can > 0 or (who and #almost > 0) then
      out[#out + 1] = { entry = { char = key }, text = BLUE .. chars[key].name .. "|r " .. GREY .. skillText(chars[key].skills) .. "|r" }
      local shown = who and #can or math.min(#can, FEW)
      for i = 1, shown do
        local e = can[i]
        local text = format("   %dx %s", e.n * e.craft.made, e.craft.name)
        if e.here > 0 then text = text .. " |cff40ff40(" .. L("here: %d", e.here * e.craft.made) .. ")|r" end
        out[#out + 1] = { entry = e, text = text }
      end
      if #can > shown then
        out[#out + 1] = { entry = { char = key }, text = "   " .. GREY .. L("+%d more", #can - shown) .. "|r" }
      end
      for _, e in ipairs(who and almost or {}) do
        out[#out + 1] = { entry = e, text = "   " .. GREY .. e.craft.name .. " - "
          .. L("missing: %s", "|r" .. e.lack.n .. "x " .. itemName(e.lack.reagent.ids[1])) .. "|r" }
      end
    end
  end
  if #out == 0 then out[1] = { text = L("Nothing can be crafted."), entry = who and { char = false } or nil } end
  if next(unknown) then
    out[#out + 1] = { text = GREY .. L("Recipes not seen yet (log in once): ") .. sortedNames(unknown) .. "|r" }
  end
  return out
end

-- ---- Search -------------------------------------------------------------

local MAX_FOUND = 30
local function buildFindLines(text)
  local found, names, out, chars = {}, {}, {}, db().chars
  text = text:lower()
  local function add(link, name, key, place, n, exp)
    local item = link and link:match("|h%[(.-)%]|h")
    if not item or not item:lower():find(text, 1, true) then return end
    if not found[item] then found[item] = { link = link, total = 0, owners = {} }; names[#names + 1] = item end
    local f = found[item]
    f.total = f.total + n
    local o = f.owners[name] or { key = key }
    f.owners[name] = o
    o[place] = (o[place] or 0) + n
    if exp and (not o.exp or exp < o.exp) then o.exp = exp end
  end
  for key, c in pairs(chars) do
    for _, place in ipairs({ "bags", "bank" }) do
      for id, counts in pairs(c[place] or {}) do
        local info, n = db().items[id], 0
        for _, count in ipairs(counts) do n = n + count end
        add(info and info.link, c.name, key, place, n)
      end
      for link, n in pairs(c.other and c.other[place] or {}) do add(link, c.name, key, place, n) end
    end
  end
  for _, e in ipairs(collect()) do
    if e.state ~= "gone" then
      local owner = chars[e.key]
      for _, item in ipairs(e.m.items) do
        local link, n = item:match("^(.*|r)x(%d+)$")
        add(link or item, owner and owner.name or e.where, e.key, e.pending and "on the way" or "mail", tonumber(n) or 1, e.exp)
      end
    end
  end
  table.sort(names)
  for i = 1, math.min(#names, MAX_FOUND) do
    local f, people = found[names[i]], {}
    out[#out + 1] = { text = withCount(f.link, f.total) }
    for name in pairs(f.owners) do people[#people + 1] = name end
    table.sort(people)
    for _, name in ipairs(people) do
      local o, parts = f.owners[name], {}
      for _, place in ipairs({ "bags", "bank", "mail", "on the way" }) do
        if o[place] then parts[#parts + 1] = L(place) .. " " .. o[place] end
      end
      out[#out + 1] = { text = "   " .. BLUE .. name .. "|r - " .. table.concat(parts, ", ")
        .. (o.exp and " " .. GREY .. "(" .. L("mail expires in %s", fmtLeft(o.exp - time())) .. ")|r" or "") }
    end
  end
  if #names > MAX_FOUND then out[#out + 1] = { text = GREY .. L("+%d more", #names - MAX_FOUND) .. "|r" } end
  if #out == 0 then out[1] = { text = L("Nothing found.") } end
  return out
end

local function printChat()
  fixNames()
  for _, l in ipairs(buildLines(false)) do say(l.text) end
end

local WIDTH, PAD = 480, 12
local MIN_HEIGHT = 210
local TOP, BOTTOM = 62, PAD + 82          -- space above and below the list
local SIDES = PAD + 32                    -- left margin + scroll bar
local win
local showWindow, updateAction
local view = "all"                        -- "all" mail, "warn" = expiring mail, "stacks", "craft"
local state = { who = false }             -- character shown in the window, false = all of them
local find                                -- text in the search box, shown instead of the view

local function clearFind()
  find = nil
  if win and win.search then
    win.search:SetText("")
    win.search:ClearFocus()
  end
end

-- Czech, Slovak and Polish letters are missing in the game's fonts on some clients,
-- so those languages use the font that comes with the addon.
local fonts = {}
local function setFont(fontString, base, bigger)
  if not ns.OWN_FONT[db().lang] then return fontString:SetFontObject(base) end
  if not fonts[base] then
    local font = CreateFont("MailWatch" .. base)
    font:CopyFontObject(base)
    local _, size, flags = font:GetFont()
    font:SetFont(ns.FONT, (size or 12) + (bigger or 1), flags or "")
    fonts[base] = font
  end
  fontString:SetFontObject(fonts[base])
end

-- own tooltip, so that its font can be changed without touching the game's one
local tip
local function openTip(owner, anchor)
  tip = tip or CreateFrame("GameTooltip", "MailWatchTooltip", UIParent, "GameTooltipTemplate")
  tip:SetOwner(owner, anchor)
end
local function showTip()
  for i = 1, tip:NumLines() do
    local base = i == 1 and "GameTooltipHeaderText" or "GameTooltipText"
    for _, side in ipairs({ "Left", "Right" }) do
      local text = _G["MailWatchTooltipText" .. side .. i]
      if text then
        local r, g, b = text:GetTextColor()
        setFont(text, base)
        text:SetTextColor(r, g, b)
      end
    end
  end
  tip:Show()
end
local function hideTip() if tip then tip:Hide() end end

local function loginChoices()
  return { { "always", L("Always") }, { "expiring", L("Expiring only") }, { "never", L("Never") } }
end

local function langChoices()
  local out = {}
  for _, code in ipairs(ns.LANGS) do out[#out + 1] = { code, code } end
  return out
end

local function dayText(n)
  if n == 3 then return L("3 days") end     -- has its own plural in Czech and Slovak
  return L("%d days", n)
end

local function dayChoices()
  local out, cur, found = {}, db().warnDays, false
  for _, n in ipairs({ 3, 7, 14, 30 }) do
    out[#out + 1] = { n, dayText(n) }
    found = found or n == cur
  end
  if not found then out[#out + 1] = { cur, dayText(cur) } end   -- set by /mw days N
  return out
end

local function charChoices()
  local list = {}
  for key, c in pairs(db().chars) do
    list[#list + 1] = { key, c.realm ~= realm and (c.name .. " - " .. (c.realm or "?")) or c.name }
  end
  table.sort(list, function(a, b) if a[2] ~= b[2] then return a[2] < b[2] end return a[1] < b[1] end)
  table.insert(list, 1, { false, L("All characters") })
  return list
end

-- label + dropdown for one setting, saved unless store is given; choices() returns { { value, text }, ... }
local function addDropdown(width, key, choices, store)
  local text = win:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  local d = CreateFrame("DropdownButton", nil, win, "WowStyle1DropdownTemplate")
  d:SetWidth(width)
  d:SetPoint("LEFT", text, "RIGHT", 6, 0)
  d:SetupMenu(function(_, root)
    for _, c in ipairs(choices()) do
      root:CreateRadio(c[2], function() return (store or db())[key] == c[1] end, function()
        (store or db())[key] = c[1]
        if key == "who" then clearFind() end
        showWindow(view, true)
      end)
    end
  end)
  return text, d
end

-- the character a click on a row leads to; a click on the one already shown goes back to all
local function rowChar(e)
  local key
  if not e or e.toggle then return end
  if e.char ~= nil then key = e.char elseif e.merge then key = (e.merge.target or e.merge.owners[1]).key else key = e.key end
  if state.who and (key == state.who or not key) then return false end
  return db().chars[key] and key or nil
end

local function rowClick(row, button)
  if button == "LeftButton" and row.entry and row.entry.toggle then
    db().useBank = not db().useBank or nil
    return showWindow(view, true)
  end
  local key = rowChar(row.entry)
  if button ~= "LeftButton" or key == nil or key == state.who then return end
  state.who = key
  hideTip()
  win.charDrop:GenerateMenu()
  showWindow(view, true)
end

local function clickHint(e)
  local key = rowChar(e)
  if key == nil or key == state.who then return end
  tip:AddLine(L("Click:") .. " " .. (key and db().chars[key].name or L("All characters")), 0.4, 0.73, 1)
end

-- full content of a mail (the row itself shows only the first 3 items)
local function rowTooltip(row)
  local e = row.entry
  if not e or e.toggle then return end
  if e.char ~= nil and (rowChar(e) == nil or rowChar(e) == state.who) then return end
  openTip(row, "ANCHOR_RIGHT")
  if e.char ~= nil then
    clickHint(e)
    showTip()
    return
  end
  if e.craft then
    tip:AddLine(e.craft.name)
    for i, reagent in ipairs(e.craft.reagents) do
      local have, parts = e.have[i], {}
      for key, n in pairs(have.owners) do parts[#parts + 1] = db().chars[key].name .. " " .. n end
      table.sort(parts)
      local ok = have.total >= reagent.n
      tip:AddDoubleLine(reagent.n .. "x " .. itemName(reagent.ids[1]), #parts > 0 and table.concat(parts, ", ") or "0",
        1, 1, 1, ok and 1 or 1, ok and 1 or 0.25, ok and 1 or 0.25)
    end
    clickHint(e)
    showTip()
    return
  end
  if e.merge then
    local g = e.merge
    tip:AddLine(g.link)
    tip:AddLine(L("%d in total, stacks to %d", g.total, g.max), 0.7, 0.7, 0.7)
    for _, o in ipairs(g.owners) do
      local parts = {}
      for _, place in ipairs(PLACES) do
        if #o[place] > 0 then parts[#parts + 1] = L(place) .. " " .. table.concat(o[place], "+") end
      end
      tip:AddDoubleLine(o.name .. (o == g.target and #g.moves > 0 and " " .. L("(collect here)") or ""), table.concat(parts, ", "),
        o == g.target and 0.4 or 1, o == g.target and 0.73 or 1, 1, 1, 1, 1)
    end
    local names = {}
    for key in pairs(recipeUsers()[g.id] or {}) do names[key] = db().chars[key] and db().chars[key].name end
    if next(names) then tip:AddLine(L("Crafts with it: ") .. sortedNames(names), 0.25, 1, 0.25) end
    if g.target and g.target == g.guest and not g.guestOwns then
      tip:AddLine(g.guest.name .. " " .. L("(collect here)") .. " " .. L("(storage)"), 0.4, 0.73, 1)
    end
    clickHint(e)
    showTip()
    return
  end
  tip:AddLine(e.where)
  tip:AddLine(L("From: ") .. (e.m.sender or "?"), 0.7, 0.7, 0.7)
  for _, item in ipairs(e.m.items) do tip:AddLine(item) end
  if (e.m.money or 0) > 0 then tip:AddLine(coinText(e.m.money), 1, 1, 1) end
  if (e.m.cod or 0) > 0 then tip:AddLine(L("COD") .. " " .. coinText(e.m.cod), 1, 1, 1) end
  clickHint(e)
  showTip()
end

-- Fit the rows to the window width. Until the player resizes the window, its
-- height follows the content (up to 60% of the screen, then the list scrolls).
local function layout()
  local w, y = win:GetWidth() - SIDES, 0
  win.content:SetWidth(w)
  for i = 1, win.count or 0 do
    local row = win.rows[i]
    row:SetWidth(w)
    row.text:SetWidth(w)
    local h = math.max(row.text:GetStringHeight(), 12) + 6
    row:SetHeight(h)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 0, -y)
    y = y + h
  end
  win.content:SetHeight(math.max(y, 1))
  if not db().size then
    win:SetHeight(math.min(math.max(y + TOP + BOTTOM, MIN_HEIGHT), UIParent:GetHeight() * 0.6))
  end
  local bar = win.scroll.ScrollBar
  if bar then bar:SetShown(y > win:GetHeight() - TOP - BOTTOM + 1) end
end

-- keep the top left corner fixed, so the window grows downwards
local function anchorTopLeft()
  local left, top = win:GetLeft(), win:GetTop()
  if not left or not top then return end
  local y = top - UIParent:GetHeight()
  win:ClearAllPoints()
  win:SetPoint("TOPLEFT", UIParent, "TOPLEFT", left, y)
  return left, y
end

local function savePosition()
  local x, y = anchorTopLeft()
  if x then db().pos = { "TOPLEFT", "TOPLEFT", x, y } end
end

local function addResizeGrip()
  win:SetResizable(true)
  if win.SetResizeBounds then win:SetResizeBounds(WIDTH, MIN_HEIGHT)
  elseif win.SetMinResize then win:SetMinResize(WIDTH, MIN_HEIGHT) end
  local grip = CreateFrame("Button", nil, win)
  grip:SetSize(16, 16)
  grip:SetPoint("BOTTOMRIGHT", -4, 4)
  grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
  grip:SetScript("OnMouseDown", function(_, button)
    if button ~= "LeftButton" then return end
    anchorTopLeft()
    db().size = { win:GetWidth(), win:GetHeight() }
    win.sizing = true
    win:StartSizing("BOTTOMRIGHT")
  end)
  grip:SetScript("OnMouseUp", function(_, button)
    if win.sizing then
      win:StopMovingOrSizing()
      win.sizing = nil
      db().size = { win:GetWidth(), win:GetHeight() }
      savePosition()
    elseif button == "RightButton" then
      db().size = nil
      win:SetWidth(WIDTH)
    end
    layout()
  end)
  grip:SetScript("OnEnter", function(self)
    openTip(self, "ANCHOR_TOP")
    tip:AddLine(L("Drag to resize"))
    tip:AddLine(L("Right-click: automatic size"), 1, 1, 1)
    showTip()
  end)
  grip:SetScript("OnLeave", hideTip)
  win:SetScript("OnSizeChanged", function() if win.sizing then layout() end end)
end

local function createWindow()
  win = CreateFrame("Frame", "MailWatchFrame", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  win:Hide()
  local size = db().size
  win:SetSize(math.max(size and size[1] or 0, WIDTH), size and size[2] or MIN_HEIGHT)
  win:SetFrameStrata("HIGH")
  win:SetClampedToScreen(true)
  local pos = db().pos
  if pos then win:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
  else win:SetPoint("TOP", UIParent, "TOP", 0, -120) end
  win:SetBackdrop({
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 },
  })
  win:SetBackdropColor(0.05, 0.05, 0.08, 0.95)
  win:SetBackdropBorderColor(0.4, 0.7, 1, 1)

  win:SetMovable(true)
  win:EnableMouse(true)
  win:RegisterForDrag("LeftButton")
  win:SetScript("OnDragStart", win.StartMoving)
  win:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    savePosition()
  end)
  table.insert(UISpecialFrames, "MailWatchFrame")   -- close with Escape
  win:SetScript("OnHide", function() state.who, win.auto = false, nil; clearFind() end)   -- opens with all characters again

  win.title = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  win.title:SetPoint("TOPLEFT", PAD, -PAD)
  local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -2, -2)
  close:SetScript("OnClick", function() win:Hide() end)

  win.tabs = {}
  for i, v in ipairs({ "craft", "stacks", "all" }) do       -- from the right
    local tab = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
    tab:SetSize(72, 22)
    tab:SetPoint("TOPRIGHT", -PAD - (i - 1) * 74, -33)
    tab:SetScript("OnClick", function() clearFind(); showWindow(v) end)
    win.tabs[v] = tab
  end

  win.scroll = CreateFrame("ScrollFrame", "MailWatchScroll", win, "UIPanelScrollFrameTemplate")
  win.scroll:SetPoint("TOPLEFT", PAD, -TOP)
  win.scroll:SetPoint("BOTTOMRIGHT", -32, BOTTOM)
  win.scroll.scrollBarHideable = true
  win.content = CreateFrame("Frame", nil, win.scroll)
  win.content:SetSize(WIDTH - SIDES, 1)
  win.scroll:SetScrollChild(win.content)
  win.rows = {}

  win.loginLabel, win.loginDrop = addDropdown(130, "login", loginChoices)
  win.loginLabel:SetPoint("BOTTOMLEFT", PAD, PAD + 5)
  win.daysLabel, win.daysDrop = addDropdown(95, "warnDays", dayChoices)
  win.daysLabel:SetPoint("LEFT", win.loginDrop, "RIGHT", 12, 0)
  local _, langDrop = addDropdown(62, "lang", langChoices)
  langDrop:ClearAllPoints()
  langDrop:SetPoint("TOPRIGHT", -34, -6)
  win.langDrop = langDrop
  local _, charDrop = addDropdown(212, "who", charChoices, state)
  charDrop:ClearAllPoints()
  charDrop:SetPoint("TOPLEFT", PAD, -32)
  win.charDrop = charDrop
  win.openWith = CreateFrame("CheckButton", nil, win, "UICheckButtonTemplate")
  win.openWith:SetSize(24, 24)
  win.openWith:SetPoint("BOTTOMLEFT", PAD - 4, PAD + 25)
  win.openWith:SetScript("OnClick", function(self) db().openWith = self:GetChecked() and true or nil end)
  win.openWithLabel = win:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  win.openWithLabel:SetPoint("LEFT", win.openWith, "RIGHT", 2, 0)
  win.search = CreateFrame("EditBox", nil, win, "InputBoxTemplate")
  win.search:SetHeight(22)
  win.search:SetAutoFocus(false)
  win.search:SetMaxLetters(40)
  local icon = win:CreateTexture(nil, "OVERLAY")
  icon:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
  icon:SetSize(16, 16)
  icon:SetPoint("BOTTOMLEFT", PAD, PAD + 54)
  icon:SetVertexColor(1, 0.82, 0)
  win.searchLabel = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  win.searchLabel:SetPoint("LEFT", icon, "RIGHT", 4, 2)
  win.search:SetPoint("LEFT", win.searchLabel, "RIGHT", 12, 0)   -- a row of its own, as wide as the window
  win.search:SetPoint("RIGHT", win, "RIGHT", -PAD - 4, 0)
  win.search:SetScript("OnTextChanged", function(self)
    local text = strtrim(self:GetText() or "")
    text = #text > 1 and text or nil
    if text == find then return end
    find = text
    if win:IsShown() then showWindow(view, true) end
  end)
  win.search:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
  win.search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  addResizeGrip()
end

local function getRow(i)
  local row = win.rows[i]
  if not row then
    row = CreateFrame("Frame", nil, win.content)
    row:EnableMouse(true)
    row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    setFont(row.text, "GameFontHighlight")
    row.text:SetPoint("TOPLEFT")
    row.text:SetJustifyH("LEFT")
    row:SetScript("OnEnter", rowTooltip)
    row:SetScript("OnLeave", hideTip)
    row:SetScript("OnMouseUp", rowClick)
    win.rows[i] = row
  end
  return row
end

-- labels, dropdowns and fonts after the language has changed
local function applyLanguage()
  win.lang = db().lang
  setFont(win.title, "GameFontNormal")
  setFont(win.loginLabel, "GameFontNormalSmall", 2)
  setFont(win.daysLabel, "GameFontNormalSmall", 2)
  setFont(win.openWithLabel, "GameFontNormalSmall", 2)
  win.openWithLabel:SetText(L("Open with the mailbox and the bank"))
  setFont(win.searchLabel, "GameFontNormal")
  win.searchLabel:SetText(L("Search"))
  win.loginLabel:SetText(L("Open at login"))
  win.daysLabel:SetText(L("Warn before"))
  win.loginDrop:GenerateMenu()
  win.daysDrop:GenerateMenu()
  win.charDrop:GenerateMenu()
  for _, row in ipairs(win.rows) do setFont(row.text, "GameFontHighlight") end
end

-- ---- Button that does the work at the mailbox ---------------------------
-- Every step starts with a click of the player: the first click takes the items of one
-- letter out of the mail and stacks them, the second one fills in the letter, so that the
-- player can look at it, and the third one sends it.

local job                                 -- running only between a click and the end of its step

local function mailOpen() return MailFrame and MailFrame:IsShown() end

local function bagStacks(id, containers)
  local out = {}
  for _, bag in ipairs(containers or bagIDs) do
    for slot = 1, GetSlots(bag) or 0 do
      local item, _, count, bound, locked = slotItem(bag, slot)
      if item == id and not bound then out[#out + 1] = { bag = bag, slot = slot, n = count or 1, locked = locked } end
    end
  end
  table.sort(out, function(a, b) return a.n > b.n end)
  return out
end

-- The storage character just empties its mailbox, as much as fits into the bags
local function takeBatch()
  local list, batch = {}, { items = {} }
  for _, w in pairs(waiting()[myKey] or {}) do list[#list + 1] = w end
  if #list == 0 then return end
  table.sort(list, function(a, b) if a.exp ~= b.exp then return a.exp < b.exp end return a.id < b.id end)
  local room = (freeSlots(bagIDs) or 0) - 1
  for _, w in ipairs(list) do
    local spare = 0                        -- in the stacks that are already in the bags
    for _, stack in ipairs(bagStacks(w.id)) do spare = spare + math.max(0, w.max - stack.n) end
    local slots = math.max(0, math.ceil((w.n - spare) / w.max))
    local n = w.n
    if slots > room then
      slots = math.max(0, room)
      n = math.min(n, slots * w.max + spare)
    end
    if n >= w.least then                   -- an attachment cannot be taken out in parts
      room = room - slots
      batch.items[#batch.items + 1] = { id = w.id, n = n, max = w.max, left = n }
    end
  end
  return batch
end

-- The next letter of the plan that fits into the bags, or things to merge here:
-- { to = charKey or nil, items = { { id, n, max, partial = take all partial stacks, left = amount of others }, ... } }
local function nextBatch()
  local groups, plan = findMerges()
  local p, moves = plan.chars[myKey], bankMoves(groups, plan)[myKey]
  local list, batch = {}, { items = {} }
  for _, step in ipairs(p and plan.order or {}) do
    if p.to[step.key] and not step.again then
      for _, m in ipairs(p.to[step.key]) do
        list[#list + 1] = { to = step.key, id = m.g.id, n = m.n, max = m.g.max, partial = true,
          parts = m.parts, room = math.max(0, math.ceil(m.owner.loose / m.g.max) - m.owner.bagStacks) }
      end
    end
  end
  for _, m in ipairs(moves or {}) do
    local parts = math.ceil(m.n / m.max)
    list[#list + 1] = { to = storageKey(), id = m.id, n = m.n, max = m.max, parts = parts, room = parts }
  end
  if #list == 0 and myKey == storageKey() then return takeBatch() end
  if #list == 0 then
    for _, m in ipairs(p and p.merge or {}) do
      local pieces = 0
      for _, place in ipairs({ "bags", "mail" }) do
        for _, n in ipairs(m.owner[place]) do if n < m.g.max then pieces = pieces + 1 end end
      end
      if m.owner.key == myKey and pieces > 1 then
        list[#list + 1] = { id = m.g.id, n = 0, max = m.g.max, partial = true, parts = 1,
          room = math.max(0, math.ceil(m.owner.loose / m.g.max) - m.owner.bagStacks) }
      end
    end
  end
  if #list == 0 then return end
  batch.to = list[1].to
  local room, parts, byID = (freeSlots(bagIDs) or 0) - 1, MAX_SEND, {}
  for _, e in ipairs(list) do
    if e.to == batch.to then
      if not e.partial then                -- full stacks can be sent in several letters
        local k = math.min(e.parts, room, parts)
        if k < e.parts then e.n = k * e.max end
        e.parts, e.room = k, k
      end
      if e.parts > 0 and e.parts <= parts and (e.room <= room or e.room == 0) then
        room, parts = room - e.room, parts - e.parts
        local item = byID[e.id]
        if not item then
          item = { id = e.id, n = 0, max = e.max, left = 0 }
          byID[e.id] = item
          batch.items[#batch.items + 1] = item
        end
        item.n = item.n + e.n
        if e.partial then item.partial = true else item.left = item.left + e.n end
      end
    end
  end
  return batch
end

local function endJob(done)
  job = nil
  local c = db().chars[myKey]
  if done and c.batch then
    if c.batch.to then c.batch.ready = true else c.batch = nil end
  end
  scanBags()
  if win and win:IsShown() then showWindow(view, true) end
end

local function bagTotal(id)
  local n = 0
  for _, stack in ipairs(bagStacks(id)) do n = n + stack.n end
  return n
end

-- one attachment that belongs to the letter: mail index, attachment, itemID, count
local function findAttachment(items)
  for i = 1, (GetInboxNumItems()) do
    local _, _, _, _, _, cod = GetInboxHeaderInfo(i)
    if (cod or 0) == 0 then
      for j = 1, MAX_RECV do
        local link = GetInboxItemLink(i, j)
        local id = link and tonumber(link:match("item:(%d+)"))
        for _, item in ipairs(id and items or {}) do
          if item.id == id then
            local count = countOf(GetInboxItem(i, j)) or 1
            if item.partial and count < item.max then return i, j, item, count end
            if item.left >= count and (not item.partial or count >= item.max) then return i, j, item, count, true end
          end
        end
      end
    end
  end
end

local function jobStep()
  if not job then return end
  local this = job
  C_Timer.After(0.2, function() if job == this then jobStep() end end)
  if not mailOpen() then return endJob() end
  if C_Mail and C_Mail.IsCommandPending and C_Mail.IsCommandPending() then return end
  if job.waitFor then                      -- until the last item has arrived in the bags
    if bagTotal(job.waitFor.id) >= job.waitFor.total then job.waitFor = nil
    elseif GetTime() - job.waitFor.since > 4 then return endJob() end
    if job and job.waitFor then return end
  end
  local items = db().chars[myKey].batch.items
  local i, j, item, count, other = findAttachment(items)
  if i then
    local fits = (freeSlots(bagIDs) or 0) > 0
    for _, stack in ipairs(bagStacks(item.id)) do fits = fits or stack.n + count <= item.max end
    if not fits then return endJob(true) end
    if other then item.left = item.left - count end
    local c = db().chars[myKey]
    if not c.batch.to and myKey == storageKey() then
      c.fromMail = c.fromMail or {}        -- these belong to the bank, whatever they are
      c.fromMail[item.id] = true
    end
    job.waitFor = { id = item.id, total = bagTotal(item.id) + count, since = GetTime() }
    return TakeInboxItem(i, j)
  end
  for _, wanted in ipairs(items) do        -- everything is here, put partial stacks together
    local partial = {}
    for _, stack in ipairs(bagStacks(wanted.id)) do
      if stack.locked then
        job.locked = (job.locked or 0) + 1
        return job.locked > 25 and endJob(true) or nil
      end
      if stack.n < wanted.max then partial[#partial + 1] = stack end
    end
    if #partial > 1 and job.merged < 40 and not GetCursorInfo() then
      job.merged, job.locked = job.merged + 1, 0
      local from, to = partial[#partial], partial[1]
      C_Container.PickupContainerItem(from.bag, from.slot)
      C_Container.PickupContainerItem(to.bag, to.slot)
      return
    end
  end
  endJob(true)
end

-- ---- The storage character at the bank ----

-- Trade goods, reagents, gems, recipes and miscellaneous go to the bank by themselves, food,
-- potions, gear, ammunition and quest items only if they came out of the mail as storage
local STORED = { [3] = true, [5] = true, [7] = true, [8] = true, [9] = true, [16] = true }
local function toStore()
  local c = db().chars[myKey]
  local instant = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
  local ids, out, stacks, here = {}, {}, 0, {}
  for _, bag in ipairs(bagIDs) do
    for slot = 1, GetSlots(bag) or 0 do
      local id, _, _, bound = slotItem(bag, slot)
      if id and not bound then
        here[id] = true
        if c.fromMail and c.fromMail[id] or instant and STORED[select(6, instant(id)) or -1] then
          stacks = stacks + 1
          if not ids[id] then ids[id] = true; out[#out + 1] = id end
        end
      end
    end
  end
  for id in pairs(c.fromMail or {}) do if not here[id] then c.fromMail[id] = nil end end
  table.sort(out)
  return out, stacks
end

-- where a stack goes: onto a partial stack in the bank, or into an empty slot
local function bankSlot(id)
  local info = db().items[id]
  local max = info and info.max or maxStack(id) or 1
  for _, stack in ipairs(bagStacks(id, bankIDs)) do
    if not stack.locked and stack.n < max then return stack.bag, stack.slot end
  end
  for _, bag in ipairs(bankIDs) do
    local free, family = C_Container.GetContainerNumFreeSlots(bag)
    if (free or 0) > 0 and (family or 0) == 0 then
      for slot = 1, GetSlots(bag) or 0 do
        if not slotItem(bag, slot) then return bag, slot end
      end
    end
  end
end

local function endStore()
  job = nil
  scanBags()
  if win and win:IsShown() then showWindow(view, true) end
end

local function storeStep()
  if not job then return end
  local this = job
  C_Timer.After(0.2, function() if job == this then storeStep() end end)
  if not bankOpen or GetCursorInfo() then return endStore() end
  for _, containers in ipairs({ bagIDs, bankIDs }) do
    for _, id in ipairs(job.ids) do
      for _, stack in ipairs(bagStacks(id, containers)) do
        if stack.locked then               -- the last move is not finished yet
          job.locked = job.locked + 1
          if job.locked > 25 then endStore() end
          return
        end
      end
    end
  end
  job.locked, job.moves = 0, job.moves + 1
  if job.moves > 300 then return endStore() end
  for _, id in ipairs(job.ids) do
    local stack = bagStacks(id)[1]
    if stack then
      local bag, slot = bankSlot(id)
      if bag then
        C_Container.PickupContainerItem(stack.bag, stack.slot)
        C_Container.PickupContainerItem(bag, slot)
        return
      end
    end
  end
  endStore()
end

-- What the form of the game really holds: itemID -> count, number of attachments
local function attached()
  local ids, slots = {}, 0
  for i = 1, MAX_SEND do
    local link = GetSendMailItemLink(i)
    local id = link and tonumber(link:match("item:(%d+)"))
    if id then ids[id], slots = (ids[id] or 0) + (countOf(GetSendMailItem(i)) or 1), slots + 1 end
  end
  return ids, slots
end

local function attachMissing(batch)
  local have = attached()
  local index, picked = 1, 0
  for _, item in ipairs(batch.items) do
    local left = item.n - (have[item.id] or 0)
    for _, stack in ipairs(bagStacks(item.id)) do
      while index <= MAX_SEND and GetSendMailItemLink(index) do index = index + 1 end
      if stack.n <= left and not stack.locked and index <= MAX_SEND then
        left, picked = left - stack.n, picked + 1
        C_Container.PickupContainerItem(stack.bag, stack.slot)
        ClickSendMailItemButton(index)
        if GetCursorInfo() then ClearCursor() end
        index = index + 1
      end
    end
  end
  return picked
end

-- The game may refuse an attachment, so look at the form and add what is missing
local function fillStep()
  if not job then return end
  local this, c = job, db().chars[myKey]
  local batch = c.batch
  if not mailOpen() or not batch then return endJob() end
  local _, slots = attached()
  if job.tries < 8 and attachMissing(batch) > 0 or job.tries == 0 then
    job.tries = job.tries + 1
    C_Timer.After(0.3, function() if job == this then fillStep() end end)
    return
  end
  if slots > 0 then
    batch.filled = true
    if job.tries >= 8 then say("Some items could not be attached - check the letter before you send it.") end
  elseif job.tries >= 8 then
    say("The game did not accept the attachments - close the mailbox, open it and try again.")
  else
    c.batch = nil                          -- the items are not in the bags any more
  end
  endJob()
end

local function fillLetter(batch)
  local to = db().chars[batch.to]
  if not to or GetCursorInfo() then return end
  if MailFrameTab_OnClick then MailFrameTab_OnClick(MailFrameTab2, 2) end
  ClearSendMail()
  batch.filled = nil
  SendMailNameEditBox:SetText(to.name)
  if SendMailSubjectEditBox:GetText() == "" then SendMailSubjectEditBox:SetText("MailWatch") end
  job = { tries = 0 }
  fillStep()
end

-- Press the Send button of the game, if the form still holds the letter of the batch
local function sendLetter(batch)
  local name = SendMailNameEditBox:GetText()
  if not name or name == "" or keyFromName(name) ~= batch.to then return end
  local wanted, found = {}, false
  for _, item in ipairs(batch.items) do wanted[item.id] = true end
  for i = 1, MAX_SEND do
    local link = GetSendMailItemLink(i)
    if link then
      if not wanted[tonumber(link:match("item:(%d+)"))] then return end
      found = true
    end
  end
  if not found then return end
  if SendMailMailButton then
    if not SendMailMailButton:IsEnabled() then
      say("The Send button of the game is disabled - check the recipient and the money for postage.")
      return
    end
    SendMailMailButton:Click()
  else
    SendMail(name, SendMailSubjectEditBox:GetText(), "")
  end
  return true
end

local sentAt                              -- waiting for the server to take the letter
local function actionClick(_, button)
  local c = db().chars[myKey]
  hideTip()
  if bankOpen and not mailOpen() then
    if button == "RightButton" then job = nil
    elseif not job then
      job = { ids = toStore(), moves = 0, locked = 0 }
      storeStep()
    end
    return updateAction()
  end
  if button == "RightButton" then
    job, c.batch, sentAt = nil, nil, nil
  elseif job or sentAt or not mailOpen() then
    return
  elseif c.batch and c.batch.filled and sendLetter(c.batch) then
    local now = GetTime()
    sentAt = now
    C_Timer.After(5, function() if sentAt == now then sentAt = nil; updateAction() end end)
  elseif c.batch and c.batch.ready then
    if db().chars[c.batch.to] then fillLetter(c.batch) else c.batch = nil end
  else
    c.batch = c.batch or nextBatch()
    if c.batch and #c.batch.items == 0 then c.batch = nil end
    if c.batch then
      job = { merged = 0 }
      jobStep()
    end
  end
  updateAction()
end

function updateAction()
  if not win then return end
  local c = db().chars[myKey]
  if view == "stacks" and bankOpen and not mailOpen() and C_Container and C_Container.PickupContainerItem then
    local ids, stacks = toStore()
    if myKey ~= storageKey() or stacks == 0 then return win.action:Hide() end
    local room = false
    for _, id in ipairs(ids) do room = room or bankSlot(id) ~= nil end
    setFont(win.action.text, "GameFontNormal")
    win.action.text:SetText(job and L("Working...") or room and L("Put into the bank: %d", stacks) or L("The bank is full"))
    win.action:SetEnabled(not job and room)
    return win.action:Show()
  end
  if view ~= "stacks" or not mailOpen() or not (C_Container and C_Container.PickupContainerItem) then return win.action:Hide() end
  local batch = c.batch or nextBatch()
  if not batch then return win.action:Hide() end
  -- the game drops the attachments when the mailbox closes, then the letter is to be written again
  if batch.filled and not job and not sentAt and select(2, attached()) == 0 then batch.filled = nil end
  local name, n = batch.to and db().chars[batch.to] and db().chars[batch.to].name, #batch.items
  local text
  if job or sentAt then text = L("Working...")
  elseif n == 0 then text = L("Make room in your bags first")
  elseif batch.filled then text = L("Send the letter to %s: %d", name or "?", n)
  elseif batch.ready then text = L("Write the letter to %s: %d", name or "?", n)
  elseif batch.to then text = L("Take from mail for %s: %d", name or "?", n)
  elseif batch.items[1].partial then text = L("Take from mail and merge: %d", n)
  else text = L("Take out the mail: %d", n) end
  setFont(win.action.text, "GameFontNormal")
  win.action.text:SetText(text)
  win.action:SetEnabled(not job and not sentAt and n > 0)
  win.action:Show()
end

local function actionTooltip(self)
  if bankOpen and not mailOpen() then
    openTip(self, "ANCHOR_TOP")
    tip:AddLine(self.text:GetText())
    for _, id in ipairs((toStore())) do
      local n = 0
      for _, stack in ipairs(bagStacks(id)) do n = n + stack.n end
      tip:AddLine(itemName(id) .. " x" .. n, 1, 1, 1)
    end
    return showTip()
  end
  local batch = db().chars[myKey].batch or nextBatch()
  if not batch then return end
  openTip(self, "ANCHOR_TOP")
  tip:AddLine(self.text:GetText())
  for _, item in ipairs(batch.items) do
    local info = db().items[item.id]
    tip:AddLine((info and info.link or "#" .. item.id) .. (item.n > 0 and " x" .. item.n or ""), 1, 1, 1)
  end
  if db().chars[myKey].batch then tip:AddLine(L("Right-click: drop this letter"), 0.7, 0.7, 0.7) end
  showTip()
end

local function addActionButton()
  local b = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
  b:SetSize(360, 28)
  b:SetPoint("TOP", win, "BOTTOM", 0, -2)
  b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  b.text:SetPoint("CENTER")
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b:SetScript("OnClick", actionClick)
  b:SetScript("OnEnter", actionTooltip)
  b:SetScript("OnLeave", hideTip)
  b:Hide()
  win.action = b
end

-- keepOpen: do not close when no mail is expiring (the settings were just changed)
function showWindow(newView, keepOpen)
  view = newView
  fixNames()
  local warnOnly = view == "warn"
  if not db().chars[state.who] then state.who = false end
  local who = state.who or nil
  local lines = find and buildFindLines(find) or view == "stacks" and buildStackLines(who) or view == "craft" and buildCraftLines(who)
    or buildLines(warnOnly, who)
  if warnOnly and #lines == 0 and keepOpen then
    lines[1] = { text = L("Nothing is expiring soon.") }
  end
  if #lines == 0 then
    if win then win:Hide() end
    return
  end
  if not win then createWindow(); addActionButton() end
  if win.lang ~= db().lang then applyLanguage() end
  if not keepOpen then     -- /mw days or /mw lang may have changed them
    win.daysDrop:GenerateMenu()
    win.langDrop:GenerateMenu()
    win.charDrop:GenerateMenu()
  end
  win.title:SetText(find and L("MailWatch - search: %s", find) or view == "stacks" and L("MailWatch - stacks worth merging")
    or view == "craft" and L("MailWatch - what can be crafted")
    or warnOnly and L("MailWatch - mail expiring within %d days", db().warnDays)
    or L("MailWatch - all tracked mail"))
  win.openWith:SetChecked(db().openWith or false)
  win.tabs.all:SetText(L("Mail"))
  win.tabs.stacks:SetText(L("Stacks"))
  win.tabs.craft:SetText(L("Crafting"))
  for v, tab in pairs(win.tabs) do tab:SetEnabled(find ~= nil or v ~= view) end
  win:Show()
  for i, l in ipairs(lines) do
    local row = getRow(i)
    row.entry = l.entry
    row.text:SetText(l.text)
    row:Show()
  end
  for i = #lines + 1, #win.rows do win.rows[i]:Hide() end
  win.count = #lines
  if win:GetPoint() ~= "TOPLEFT" then anchorTopLeft() end
  layout()
  updateAction()
end

local function refreshWindow()
  if win and win:IsShown() then showWindow(view, view == "stacks") end
end

local function onLogin()
  local mode = db().login
  if mode == "expiring" then showWindow("warn")
  elseif mode == "always" and #collect() > 0 then showWindow("all") end
end

-- The window can come and go with the mailbox and the bank. It shows the steps of this
-- character, or the whole plan if there is nothing to do here.
local function openWith()
  if not db().openWith or win and win:IsShown() then return end
  local groups, plan = findMerges()
  local moves, left = bankMoves(groups, plan)
  state.who = (plan.chars[myKey] or moves[myKey] or left and left[myKey]) and myKey or false
  showWindow("stacks")
  win.auto = true
end

local function closeWith()
  if win and win.auto and not mailOpen() and not bankOpen then win:Hide() end
end

local function readRecipes()
  scanRecipes(function() if view == "stacks" or view == "craft" then refreshWindow() end end)
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("MAIL_INBOX_UPDATE")
f:RegisterEvent("MAIL_SEND_SUCCESS")
f:RegisterEvent("MAIL_FAILED")
pcall(f.RegisterEvent, f, "GET_ITEM_INFO_RECEIVED")
local redraw
f:SetScript("OnEvent", function(_, event, id, ok)
  if event == "GET_ITEM_INFO_RECEIVED" then      -- a name we asked for has arrived
    if asked[id] ~= true or ok == false then return end
    asked[id] = "done"
    if redraw then return end
    redraw = true
    C_Timer.After(0.3, function() redraw = nil; refreshWindow() end)
    return
  end
  if event == "PLAYER_LOGIN" then
    me, realm = UnitName("player"), GetRealmName()
    local oldKey = keyFromName(me)
    if SURNAME_SEP then
      local first, surname = UnitFullName("player")
      if first and surname and surname ~= "" then me = first .. SURNAME_SEP .. surname end
    end
    myKey = keyFromName(me)
    local chars = db().chars
    if oldKey ~= myKey and chars[oldKey] then   -- saved by 1.0 under the first name only
      chars[myKey] = chars[myKey] or chars[oldKey]
      chars[oldKey] = nil
    end
    local c = chars[myKey] or { mails = {} }
    c.name, c.realm, c.faction = me, realm, UnitFactionGroup("player")
    db().chars[myKey] = c
    hooksecurefunc("SendMail", captureOutgoing)
    findContainers()
    scanBags()
    f:RegisterEvent("BAG_UPDATE_DELAYED")
    f:RegisterEvent("BANKFRAME_OPENED")
    f:RegisterEvent("BANKFRAME_CLOSED")
    pcall(f.RegisterEvent, f, "PLAYERBANKSLOTS_CHANGED")   -- not on every client
    pcall(f.RegisterEvent, f, "NEW_RECIPE_LEARNED")
    f:RegisterEvent("MAIL_SHOW")
    if MailFrame then MailFrame:HookScript("OnHide", function() updateAction(); closeWith() end) end
    C_Timer.After(4, onLogin)
    C_Timer.After(8, readRecipes)
  elseif event == "NEW_RECIPE_LEARNED" then
    C_Timer.After(1, readRecipes)
  elseif event == "BANKFRAME_CLOSED" then
    bankOpen = nil
    updateAction()
    closeWith()
  elseif event == "BAG_UPDATE_DELAYED" or event == "BANKFRAME_OPENED" or event == "PLAYERBANKSLOTS_CHANGED" then
    if event == "BANKFRAME_OPENED" then bankOpen = true end
    scanBags()
    if event == "BANKFRAME_OPENED" then openWith() end
    if view == "stacks" or view == "craft" then refreshWindow() end
  elseif event == "MAIL_INBOX_UPDATE" then
    scanInbox()
    refreshWindow()
  elseif event == "MAIL_SHOW" then
    C_Timer.After(0.5, function()
      if mailOpen() then openWith() end
      refreshWindow()
    end)
  elseif event == "MAIL_SEND_SUCCESS" then
    local c = db().chars[myKey]
    if outgoing and c.batch and c.batch.filled and c.batch.to == outgoing.key then c.batch = nil end
    sentAt = nil
    commitOutgoing()
    refreshWindow()
  elseif event == "MAIL_FAILED" then
    outgoing, sentAt = nil, nil
    updateAction()
  end
end)

SLASH_MAILWATCH1, SLASH_MAILWATCH2 = "/mw", "/mailwatch"
SlashCmdList.MAILWATCH = function(msg)
  local cmd, arg = strsplit(" ", (msg or ""):lower(), 2)
  if cmd == "days" and tonumber(arg) then
    db().warnDays = tonumber(arg)
    say(L("login warning set to %d days.", db().warnDays))
    refreshWindow()
  elseif cmd == "lang" then
    local code = (arg or ""):upper()
    if code == "CS" then code = "CZ" end
    if ns.HAS[code] then
      db().lang = code
      refreshWindow()
    else
      say("/mw lang " .. table.concat(ns.LANGS, " | "):lower())
    end
  elseif cmd == "forget" and arg then
    local key = keyFromName(arg)
    if db().chars[key] then db().chars[key] = nil; say(L("forgot %s.", arg))
    else say(L("unknown character %s.", arg)) end
  elseif cmd == "find" and arg then
    if not (win and win:IsShown()) then showWindow("stacks") end
    win.search:SetText(arg)
  elseif cmd == "help" then
    say("/mw - open/close the window | /mw stacks - what to merge | /mw craft - what can be crafted | /mw find text - who has it and where | /mw storage Name, auto or off - who takes what does not fit | /mw chat - list in chat | /mw days N - warn N days ahead | /mw lang XX - language (" .. table.concat(ns.LANGS, ", "):lower() .. ") | /mw forget Name[-Realm] - drop a character")
  elseif cmd == "chat" then
    printChat()
  elseif cmd == "stacks" or cmd == "stack" then
    if win and win:IsShown() and view == "stacks" then win:Hide() else showWindow("stacks") end
  elseif cmd == "storage" then
    if arg == "off" or arg == "auto" then db().storage = arg == "off" and "off" or nil
    elseif arg and db().chars[keyFromName(arg)] then db().storage = keyFromName(arg)
    elseif arg then return say(L("unknown character %s.", arg)) end
    local key = storageKey()
    say(L("storage character: %s", (key and db().chars[key].name or "-") .. (db().storage and "" or " (auto)")))
    refreshWindow()
  elseif cmd == "craft" then
    if win and win:IsShown() and view == "craft" then win:Hide() else showWindow("craft") end
  elseif win and win:IsShown() and view == "all" then
    win:Hide()
  else
    showWindow("all")
  end
end
