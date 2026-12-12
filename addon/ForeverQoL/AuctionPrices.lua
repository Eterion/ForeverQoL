local _, F = ...
local COOLDOWN, BATCH_SIZE = 15 * 60, 400
local db, market, visit, scan

local function Plain(value, kind)
    return not (issecretvalue and issecretvalue(value)) and type(value) == kind
end

local function PriceKey(itemID, link, scanIndex)
    local _, _, _, equipLoc = C_Item.GetItemInfoInstant(itemID)
    if not Plain(equipLoc, 'string') then return end
    if equipLoc == '' then return itemID end
    if scanIndex then link = C_AuctionHouse.GetReplicateItemLink(scanIndex) end
    if not Plain(link, 'string') then return end
    local suffix = link:match('item:%d+:[^:]*:[^:]*:[^:]*:[^:]*:[^:]*:([^:|]*)')
    if suffix == nil then return end
    return itemID .. ':' .. (tonumber(suffix) or 0)
end

local function ReadResults()
    local current = scan
    if not current then return end
    if current.reading then scan = nil; return end
    local total = C_AuctionHouse.GetNumReplicateItems()
    if not Plain(total, 'number') or total <= 0 then scan = nil; return end
    current.reading = true
    local prices, index = {}, 0
    local function Step()
        if scan ~= current then return end
        local stop = math.min(index + BATCH_SIZE, total)
        for i = index, stop - 1 do
            local _, _, quantity, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID =
                C_AuctionHouse.GetReplicateItemInfo(i)
            if Plain(itemID, 'number') and itemID > 0 and Plain(quantity, 'number') and quantity > 0
                and Plain(buyout, 'number') and buyout > 0 then
                local key = PriceKey(itemID, nil, i)
                local price = math.max(1, math.floor(buyout / quantity + .5))
                if key and (not prices[key] or price < prices[key]) then prices[key] = price end
            end
        end
        index = stop
        if index < total then
            C_Timer.After(0, Step)
        else
            if next(prices) then db.markets[market] = { prices = prices, updated = current.started } end
            scan = nil
        end
    end
    Step()
end

local function QueueScan(currentVisit)
    local last = db.lastRequest
    local wait = Plain(last, 'number') and COOLDOWN - (GetServerTime() - last) or 0
    C_Timer.After(math.max(1, wait), function()
        if visit ~= currentVisit then return end
        local current = { started = GetServerTime() }
        scan = current
        db.lastRequest = current.started
        if not pcall(C_AuctionHouse.ReplicateItems) then scan = nil; return end
        C_Timer.After(30, function()
            if scan == current then scan = nil end
        end)
    end)
end

local function AddPrice(tooltip, data)
    local snapshot = db.markets[market]
    if not snapshot or tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then return end
    if not Plain(data, 'table') or not Plain(data.id, 'number') then return end
    local link, quantity = data.hyperlink, nil
    if Plain(data.guid, 'string') then
        local location = C_Item.GetItemLocation(data.guid)
        if location and C_Item.DoesItemExist(location) then
            local bound = C_Item.IsBound(location)
            if not Plain(bound, 'boolean') or bound then return end
            quantity = C_Item.GetStackCount(location)
        end
        link = C_Item.GetItemLinkByGUID(data.guid)
    elseif not Plain(data.guid, 'nil') then
        return
    end
    local key = PriceKey(data.id, link)
    local price = key and snapshot.prices[key]
    if not Plain(price, 'number') or price <= 0 then return end
    local minutes = math.max(0, math.floor((GetServerTime() - snapshot.updated) / 60))
    local age = minutes < 1 and 'just scanned' or minutes < 60 and (minutes .. 'm ago')
        or minutes < 1440 and (math.floor(minutes / 60) .. 'h ago') or (math.floor(minutes / 1440) .. 'd ago')
    tooltip:AddDoubleLine('Auction buyout (' .. age .. ')', GetCoinTextureString(price) .. ' each', 1, .82, 0)
    if Plain(quantity, 'number') and quantity > 1 then
        tooltip:AddDoubleLine('Stack of ' .. quantity, GetCoinTextureString(price * quantity), 1, .82, 0)
    end
end

function F.InstallAuctionPrices()
    if not C_AuctionHouse or not C_AuctionHouse.ReplicateItems or not TooltipDataProcessor then return end
    local faction = UnitFactionGroup('player')
    if not faction then return end
    market = table.concat({ GetCurrentRegion(), GetRealmName(), faction }, ':')
    ForeverQoLDB.auctionPrices = type(ForeverQoLDB.auctionPrices) == 'table' and ForeverQoLDB.auctionPrices or {}
    db = ForeverQoLDB.auctionPrices
    db.markets = type(db.markets) == 'table' and db.markets or {}
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, AddPrice)

    local events = CreateFrame('Frame')
    events:RegisterEvent('AUCTION_HOUSE_SHOW')
    events:RegisterEvent('AUCTION_HOUSE_CLOSED')
    events:RegisterEvent('REPLICATE_ITEM_LIST_UPDATE')
    events:SetScript('OnEvent', function(_, event)
        if event == 'AUCTION_HOUSE_SHOW' then
            if visit then return end
            visit = {}
            QueueScan(visit)
        elseif event == 'AUCTION_HOUSE_CLOSED' then
            visit, scan = nil, nil
        else
            ReadResults()
        end
    end)
end
