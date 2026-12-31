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
local function buildLines(warnOnly)
  local now, limit = time(), db().warnDays * DAY
  local out = {}
  for _, e in ipairs(collect()) do
    if not warnOnly or (e.state ~= "gone" and e.exp - now < limit) then
      out[#out + 1] = { text = line(e, now), entry = e }
    end
  end
  if not warnOnly then
    if #out == 0 then out[1] = { text = L("No tracked mail. Open the mailbox on each character once.") } end
    for _, c in pairs(db().chars) do
      if c.total and c.shown and c.total > c.shown then
        out[#out + 1] = { text = "|cffff4040"
          .. L("%s's inbox has %d mails, only %d are visible - empty it!", c.name, c.total, c.shown) .. "|r" }
      end
    end
  end
  return out
end

-- ---- Stack merging ------------------------------------------------------

local PLACES = { "bags", "bank", "mail" }

-- Items whose partial stacks would fit into fewer slots if put together.
-- Full stacks stay where they are; the target is the character with a partial
-- stack who already owns the most of the item.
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
  for id, owners in pairs(all) do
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
      g.target = g.owners[1]
      local me = owners[myKey]
      if me and me ~= g.target then      -- partial stacks I can send right now
        g.send = 0
        for _, n in ipairs(me.bags) do if n < max then g.send = g.send + n end end
        if g.send == 0 then g.send = nil end
      end
      out[#out + 1] = g
    end
  end
  table.sort(out, function(a, b)
    if (a.send ~= nil) ~= (b.send ~= nil) then return a.send ~= nil end
    if a.saves ~= b.saves then return a.saves > b.saves end
    if a.total ~= b.total then return a.total > b.total end
    return a.id < b.id
  end)
  return out
end

local function mergeText(g)
  local movers = 0
  for _, o in ipairs(g.owners) do if o ~= g.target and o.stacks > 0 then movers = movers + 1 end end
  local t = L("%s %d in %d partial stacks, saves %d", g.link, g.partial, g.stacks, g.saves) .. " |cffaaaaaa->|r "
    .. (movers > 0 and ("|cff66bbff" .. g.target.name .. "|r") or ("|cffaaaaaa" .. L("merge on") .. "|r " .. g.target.name))
  if g.send then t = t .. " |cff40ff40" .. L("(send %d from your bags)", g.send) .. "|r" end
  return t
end

local function buildStackLines()
  local out = {}
  for _, g in ipairs(findMerges()) do out[#out + 1] = { text = mergeText(g), entry = { merge = g } } end
  if #out == 0 then out[1] = { text = L("Nothing to merge.") } end
  local missing = {}
  for _, c in pairs(db().chars) do if not c.bags then missing[#missing + 1] = c.name end end
  if #missing > 0 then
    table.sort(missing)
    out[#out + 1] = { text = "|cffaaaaaa" .. L("Bags not seen yet (log in once): ") .. table.concat(missing, ", ") .. "|r" }
  end
  return out
end

local function printChat()
  for _, l in ipairs(buildLines(false)) do say(l.text) end
end

local WIDTH, PAD = 480, 12
local MIN_HEIGHT = 130
local TOP, BOTTOM = 36, PAD + 28          -- space above and below the list
local SIDES = PAD + 32                    -- left margin + scroll bar
local win
local showWindow
local view = "all"                        -- "all" mail, "warn" = expiring mail, "stacks"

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

-- label + dropdown for one saved setting; choices() returns { { value, text }, ... }
local function addDropdown(width, key, choices)
  local text = win:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  local d = CreateFrame("DropdownButton", nil, win, "WowStyle1DropdownTemplate")
  d:SetWidth(width)
  d:SetPoint("LEFT", text, "RIGHT", 6, 0)
  d:SetupMenu(function(_, root)
    for _, c in ipairs(choices()) do
      root:CreateRadio(c[2], function() return db()[key] == c[1] end, function()
        db()[key] = c[1]
        showWindow(view, true)
      end)
    end
  end)
  return text, d
end

-- full content of a mail (the row itself shows only the first 3 items)
local function rowTooltip(row)
  local e = row.entry
  if not e then return end
  openTip(row, "ANCHOR_RIGHT")
  if e.merge then
    local g = e.merge
    tip:AddLine(g.link)
    tip:AddLine(L("%d in total, stacks to %d", g.total, g.max), 0.7, 0.7, 0.7)
    for _, o in ipairs(g.owners) do
      local parts = {}
      for _, place in ipairs(PLACES) do
        if #o[place] > 0 then parts[#parts + 1] = L(place) .. " " .. table.concat(o[place], "+") end
      end
      tip:AddDoubleLine(o.name .. (o == g.target and " " .. L("(collect here)") or ""), table.concat(parts, ", "),
        o == g.target and 0.4 or 1, o == g.target and 0.73 or 1, 1, 1, 1, 1)
    end
    showTip()
    return
  end
  tip:AddLine(e.where)
  tip:AddLine(L("From: ") .. (e.m.sender or "?"), 0.7, 0.7, 0.7)
  for _, item in ipairs(e.m.items) do tip:AddLine(item) end
  if (e.m.money or 0) > 0 then tip:AddLine(coinText(e.m.money), 1, 1, 1) end
  if (e.m.cod or 0) > 0 then tip:AddLine(L("COD") .. " " .. coinText(e.m.cod), 1, 1, 1) end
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
  for _, row in ipairs(win.rows) do setFont(row.text, "GameFontHighlight") end
end

-- keepOpen: do not close when no mail is expiring (the settings were just changed)
function showWindow(newView, keepOpen)
  view = newView
  local warnOnly = view == "warn"
  local lines = view == "stacks" and buildStackLines() or buildLines(warnOnly)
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
    if code == "ALL" then      -- until /reload: also languages this client may lack the letters for
      for _, c in ipairs({ "RU", "KR", "CN", "TW" }) do
        if not ns.HAS[c] then ns.HAS[c] = true; ns.LANGS[#ns.LANGS + 1] = c end
      end
      showWindow("all")
      return
    end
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
