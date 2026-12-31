-- MailWatch: remembers mail with items/money on every character and
-- warns on login before any of it expires. Also remembers bags and bank and
-- suggests which partial stacks are worth merging, and on which character.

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

-- ---- Bags and bank ------------------------------------------------------

local GetSlots = C_Container and C_Container.GetContainerNumSlots or GetContainerNumSlots

local function maxStack(id)
  local n = C_Item and C_Item.GetItemMaxStackSizeByID and C_Item.GetItemMaxStackSizeByID(id)
  if not n and GetItemInfo then n = select(8, GetItemInfo(id)) end
  if not n and C_Item and C_Item.GetItemInfo then n = select(8, C_Item.GetItemInfo(id)) end
  return n
end

-- id, link, count, bound
local function slotItem(bag, slot)
  if C_Container and C_Container.GetContainerItemInfo then
    local i = C_Container.GetContainerItemInfo(bag, slot)
    if i then return i.itemID, i.hyperlink, i.stackCount, i.isBound end
    return
  end
  local _, count, _, _, _, _, link, _, _, id, bound = GetContainerItemInfo(bag, slot)
  return id, link, count, bound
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

local bankOpen
local function scanBags()
  local c = db().chars[myKey]
  c.bags = scanContainers(bagIDs) or c.bags
  if bankOpen then c.bank = scanContainers(bankIDs) or c.bank end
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

-- ---- Stack merging ------------------------------------------------------

local PLACES = { "bags", "bank", "mail" }

-- ---- One plan for all characters ----
-- Every character first merges its own partial stacks, so of each item at most one
-- stack per character (the rest that does not fill a stack) has to travel. The slots
-- saved do not depend on who collects the item, so the collectors are chosen to need
-- the fewest logins, then the fewest letters, then the fewest attachments.

-- Who sends item g when owner t collects it: { { from = owner, n = count }, ... }
local function movesTo(g, t)
  if g.moves_[t.key] then return g.moves_[t.key] end
  local movers, sum = {}, t.rest
  for _, o in ipairs(g.owners) do
    if o ~= t and o.rest > 0 then movers[#movers + 1] = { from = o, n = o.rest }; sum = sum + o.rest end
  end
  table.sort(movers, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.from.key < b.from.key end)
  for i = 1, #movers do                    -- leave out what would not save a slot anyway
    local n = movers[i].n
    if math.ceil((sum - n) / g.max) < math.ceil(sum / g.max) then movers[i].skip = true; sum = sum - n end
  end
  local out = {}
  for _, m in ipairs(movers) do if not m.skip then out[#out + 1] = m end end
  g.moves_[t.key] = out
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
local function newScore(groups, targets, logins)
  local score = { edges = {}, visits = {}, links = {}, attached = 0 }
  local edges, visits = score.edges, score.visits
  logins = logins or {}
  local always = {}
  for _, g in ipairs(groups) do
    for _, o in ipairs(g.owners) do if o.merges then always[o.key] = true; visits[o.key] = true end end
  end
  function score.move(g, t, by)             -- by = 1 adds the letters of an item, -1 removes them
    if not g.travels then return end
    for _, m in ipairs(movesTo(g, t)) do
      local from = m.from.key
      edges[from] = edges[from] or {}
      local n = (edges[from][t.key] or 0) + by
      edges[from][t.key] = n > 0 and n or nil
      if not next(edges[from]) then edges[from] = nil end
      score.attached = score.attached + by
    end
  end
  function score.order()
    for key in pairs(visits) do if not always[key] then visits[key] = nil end end
    for from, tos in pairs(edges) do
      visits[from] = true
      for to in pairs(tos) do visits[to] = true end
    end
    return route(edges, visits)
  end
  function score.cost()
    local letters, parts = 0, {}
    for from, tos in pairs(edges) do
      for to, n in pairs(tos) do
        letters = letters + math.ceil(n / MAX_SEND)
        parts[#parts + 1] = from .. ">" .. to
      end
    end
    table.sort(parts)
    local id = table.concat(parts, "|")
    logins[id] = logins[id] or #score.order()
    return logins[id] * 1000000 + letters * 1000 + score.attached
  end
  for i, g in ipairs(groups) do score.move(g, targets[i], 1) end
  return score
end

-- Try several starting points (the plan from last time, the biggest owners, everything
-- to one character) and improve each one item at a time. The earlier start wins a tie,
-- so the plan does not change its mind while it is being carried out.
local function makePlan(groups)
  local last = db().targets or {}
  local hubs, starts = {}, {}
  local function start(choose)
    local t = {}
    for i, g in ipairs(groups) do
      t[i] = g.owners[1]
      for _, o in ipairs(g.owners) do if choose(g, o) then t[i] = o; break end end
    end
    starts[#starts + 1] = t
  end
  start(function(g, o) return last[g.id] == o.key end)
  start(function() return true end)
  for _, g in ipairs(groups) do
    if g.travels then for _, o in ipairs(g.owners) do hubs[o.key] = true end end
  end
  local keys = {}
  for key in pairs(hubs) do keys[#keys + 1] = key end
  table.sort(keys)
  for _, key in ipairs(keys) do start(function(_, o) return o.key == key end) end

  local best, bestCost
  local logins, tries = {}, 0
  for _, t in ipairs(starts) do
    if tries > 2500 then break end         -- many characters: good enough, do not freeze the game
    local score = newScore(groups, t, logins)
    local cost, better = score.cost(), true
    while better do
      better = false
      for i, g in ipairs(groups) do
        if g.travels then
          for _, o in ipairs(g.owners) do
            local old = t[i]
            if o ~= old then
              score.move(g, old, -1)
              score.move(g, o, 1)
              local c = score.cost()
              tries = tries + 1
              if c < cost then
                t[i], cost, better = o, c, true
              else
                score.move(g, o, -1)
                score.move(g, old, 1)
              end
            end
          end
        end
      end
    end
    if not bestCost or cost < bestCost then best, bestCost = t, cost end
  end

  local score = newScore(groups, best)
  local plan = { cost = bestCost, order = score.order(), edges = score.edges, chars = {} }
  local targets = {}
  local function char(key)
    plan.chars[key] = plan.chars[key] or { to = {}, from = {}, merge = {}, sending = 0 }
    return plan.chars[key]
  end
  for i, g in ipairs(groups) do
    g.target, g.moves = best[i], g.travels and movesTo(g, best[i]) or {}
    for _, m in ipairs(g.moves) do
      local c = char(m.from.key)
      c.to[g.target.key] = c.to[g.target.key] or {}
      table.insert(c.to[g.target.key], { g = g, n = m.n, owner = m.from })
      c.sending = c.sending + 1
      char(g.target.key).from[m.from.key] = m.from.name
    end
    for _, o in ipairs(g.owners) do
      if o.merges or (o == g.target and #g.moves > 0) then table.insert(char(o.key).merge, { g = g, owner = o }) end
    end
    if #g.moves > 0 then targets[g.id] = g.target.key end
  end
  db().targets = targets
  return plan
end

-- Items whose partial stacks would fit into fewer slots if put together, and the plan.
-- Full stacks stay where they are.
local function findMerges()
  local d = db()
  local mine = d.chars[myKey]
  local all = {}     -- itemID -> charKey -> { total, partial, bags = {}, bank = {}, mail = {} }
  local function add(id, key, place, count, link)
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
      o = { key = key, name = c.name, total = 0, partial = 0, stacks = 0, bags = {}, bank = {}, mail = {} }
      all[id][key] = o
    end
    o.total = o.total + count
    table.insert(o[place], count)
    if count < info.max then o.partial = o.partial + count; o.stacks = o.stacks + 1 end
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
        if id then add(id, e.key, "mail", tonumber(n) or 1, link or item) end
      end
    end
  end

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
      g.moves_, g.travels = {}, rests > math.ceil(sum / max)
      out[#out + 1] = g
    end
  end
  local plan = makePlan(out)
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
    if a.saves ~= b.saves then return a.saves > b.saves end
    if a.total ~= b.total then return a.total > b.total end
    return a.id < b.id
  end)
  return out, plan
end

local GREY, BLUE = "|cffaaaaaa", "|cff66bbff"

local function mergeText(g)
  local t = L("%s %d in %d partial stacks, saves %d", g.link, g.partial, g.stacks, g.saves) .. " " .. GREY .. "->|r "
  if #g.moves > 0 then
    t = t .. BLUE .. g.target.name .. "|r"
  else
    local names = {}
    for _, o in ipairs(g.owners) do if o.merges then names[#names + 1] = o.name end end
    t = t .. GREY .. L("merge on") .. "|r " .. table.concat(names, ", ")
  end
  if g.send then t = t .. " |cff40ff40" .. L("(send %d from your bags)", g.send) .. "|r" end
  return t
end

-- "bags 5+3, mail 2": where the partial stacks of an owner are
local function placesText(o, max)
  local parts = {}
  for _, place in ipairs(PLACES) do
    local counts = {}
    for _, n in ipairs(o[place]) do if n < max then counts[#counts + 1] = n end end
    if #counts > 0 then parts[#parts + 1] = L(place) .. " " .. table.concat(counts, "+") end
  end
  return GREY .. "(" .. table.concat(parts, ", ") .. ")|r"
end

local function sortedNames(set)
  local out = {}
  for _, name in pairs(set) do out[#out + 1] = name end
  table.sort(out)
  return table.concat(out, ", ")
end

local function buildStackLines(who)
  local groups, plan = findMerges()
  local out, chars = {}, db().chars
  if who then
    local p = plan.chars[who]
    if not p then return { { text = L("Nothing here."), entry = { char = false } } } end
    for _, step in ipairs(plan.order) do      -- recipients in login order
      local list = p.to[step.key]
      if list and not step.again then
        out[#out + 1] = { entry = { char = step.key }, text = "|cffffd100" .. L("Send to:") .. "|r " .. BLUE .. chars[step.key].name
          .. "|r " .. GREY .. "(" .. L("letters: %d", math.ceil(#list / MAX_SEND)) .. ")|r" }
        for _, m in ipairs(list) do
          out[#out + 1] = { entry = { merge = m.g }, text = "   " .. withCount(m.g.link, m.n) .. " " .. placesText(m.owner, m.g.max) }
        end
      end
    end
    if #p.merge > 0 then
      local from = next(p.from) and " " .. GREY .. "(" .. L("after mail from:") .. " " .. sortedNames(p.from) .. ")|r" or ""
      out[#out + 1] = { entry = { char = false }, text = "|cffffd100" .. L("Merge here:") .. "|r" .. from }
      for _, m in ipairs(p.merge) do
        out[#out + 1] = { entry = { merge = m.g }, text = "   " .. m.g.link .. " " .. placesText(m.owner, m.g.max) }
      end
    end
    return out
  end

  if #plan.order > 1 then
    out[1] = { text = "|cffffd100" .. L("Login order:") .. "|r" }
    for i, step in ipairs(plan.order) do
      local p, parts = plan.chars[step.key], {}
      if step.again then parts[1] = L("collect mail")
      else
        if p.sending > 0 then parts[#parts + 1] = L("send: %d", p.sending) end
        if #p.merge > 0 then parts[#parts + 1] = L("merge: %d", #p.merge) end
      end
      out[#out + 1] = { entry = { char = step.key }, text = format("%d. %s%s|r - %s", i, BLUE, chars[step.key].name, table.concat(parts, ", ")) }
    end
  end
  for _, g in ipairs(groups) do out[#out + 1] = { text = mergeText(g), entry = { merge = g } } end
  if #groups == 0 then out[1] = { text = L("Nothing to merge.") } end
  local missing = {}
  for _, c in pairs(chars) do if not c.bags then missing[#missing + 1] = c.name end end
  if #missing > 0 then
    table.sort(missing)
    out[#out + 1] = { text = GREY .. L("Bags not seen yet (log in once): ") .. table.concat(missing, ", ") .. "|r" }
  end
  return out
end

local function printChat()
  for _, l in ipairs(buildLines(false)) do say(l.text) end
end

local WIDTH, PAD = 480, 12
local MIN_HEIGHT = 156
local TOP, BOTTOM = 62, PAD + 28          -- space above and below the list
local SIDES = PAD + 32                    -- left margin + scroll bar
local win
local showWindow
local view = "all"                        -- "all" mail, "warn" = expiring mail, "stacks"
local state = { who = false }             -- character shown in the window, false = all of them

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
        showWindow(view, true)
      end)
    end
  end)
  return text, d
end

-- the character a click on a row leads to; a click on the one already shown goes back to all
local function rowChar(e)
  local key
  if not e then return end
  if e.char ~= nil then key = e.char elseif e.merge then key = e.merge.target.key else key = e.key end
  if state.who and (key == state.who or not key) then return false end
  return db().chars[key] and key or nil
end

local function rowClick(row, button)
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
  if not e then return end
  if e.char ~= nil and (rowChar(e) == nil or rowChar(e) == state.who) then return end
  openTip(row, "ANCHOR_RIGHT")
  if e.char ~= nil then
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
  win:SetScript("OnHide", function() state.who = false end)   -- opens with all characters again

  win.title = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  win.title:SetPoint("TOPLEFT", PAD, -PAD)
  local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -2, -2)
  close:SetScript("OnClick", function() win:Hide() end)

  win.toggle = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
  win.toggle:SetSize(70, 20)
  win.toggle:SetPoint("TOPRIGHT", -32, -8)
  win.toggle:SetScript("OnClick", function() showWindow(view == "stacks" and "all" or "stacks") end)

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
  langDrop:SetPoint("RIGHT", win.toggle, "LEFT", -6, 0)
  win.langDrop = langDrop
  local _, charDrop = addDropdown(220, "who", charChoices, state)
  charDrop:ClearAllPoints()
  charDrop:SetPoint("TOPLEFT", PAD, -32)
  win.charDrop = charDrop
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
  win.loginLabel:SetText(L("Open at login"))
  win.daysLabel:SetText(L("Warn before"))
  win.loginDrop:GenerateMenu()
  win.daysDrop:GenerateMenu()
  win.charDrop:GenerateMenu()
  for _, row in ipairs(win.rows) do setFont(row.text, "GameFontHighlight") end
end

-- keepOpen: do not close when no mail is expiring (the settings were just changed)
function showWindow(newView, keepOpen)
  view = newView
  local warnOnly = view == "warn"
  if not db().chars[state.who] then state.who = false end
  local who = state.who or nil
  local lines = view == "stacks" and buildStackLines(who) or buildLines(warnOnly, who)
  if warnOnly and #lines == 0 and keepOpen then
    lines[1] = { text = L("Nothing is expiring soon.") }
  end
  if #lines == 0 then
    if win then win:Hide() end
    return
  end
  if not win then createWindow() end
  if win.lang ~= db().lang then applyLanguage() end
  if not keepOpen then     -- /mw days or /mw lang may have changed them
    win.daysDrop:GenerateMenu()
    win.langDrop:GenerateMenu()
    win.charDrop:GenerateMenu()
  end
  win.title:SetText(view == "stacks" and L("MailWatch - stacks worth merging")
    or warnOnly and L("MailWatch - mail expiring within %d days", db().warnDays)
    or L("MailWatch - all tracked mail"))
  win.toggle:SetText(view == "stacks" and L("Mail") or L("Stacks"))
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
end

local function refreshWindow()
  if win and win:IsShown() then showWindow(view) end
end

local function onLogin()
  local mode = db().login
  if mode == "expiring" then showWindow("warn")
  elseif mode == "always" and #collect() > 0 then showWindow("all") end
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("MAIL_INBOX_UPDATE")
f:RegisterEvent("MAIL_SEND_SUCCESS")
f:RegisterEvent("MAIL_FAILED")
f:SetScript("OnEvent", function(_, event)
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
    C_Timer.After(4, onLogin)
  elseif event == "BANKFRAME_CLOSED" then
    bankOpen = nil
  elseif event == "BAG_UPDATE_DELAYED" or event == "BANKFRAME_OPENED" or event == "PLAYERBANKSLOTS_CHANGED" then
    if event == "BANKFRAME_OPENED" then bankOpen = true end
    scanBags()
    if view == "stacks" then refreshWindow() end
  elseif event == "MAIL_INBOX_UPDATE" then
    scanInbox()
    refreshWindow()
  elseif event == "MAIL_SEND_SUCCESS" then
    commitOutgoing()
    refreshWindow()
  elseif event == "MAIL_FAILED" then
    outgoing = nil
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
  elseif cmd == "help" then
    say("/mw - open/close the window | /mw stacks - what to merge | /mw chat - list in chat | /mw days N - warn N days ahead | /mw lang XX - language (" .. table.concat(ns.LANGS, ", "):lower() .. ") | /mw forget Name[-Realm] - drop a character")
  elseif cmd == "chat" then
    printChat()
  elseif cmd == "stacks" or cmd == "stack" then
    if win and win:IsShown() and view == "stacks" then win:Hide() else showWindow("stacks") end
  elseif win and win:IsShown() and view == "all" then
    win:Hide()
  else
    showWindow("all")
  end
end
