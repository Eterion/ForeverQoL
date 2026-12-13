local _, F = ...
local COOLDOWN, BATCH_SIZE = 15 * 60, 400
local db, market, visit, scan
local tooltipHooked, status = false, 'Waiting for login.'
local auctionLineAdded = {}
local progressInset, progressBar, progress
local skillFill, skillArt

local function SetProgressValue(value, total)
    progressBar:SetValue(value)
    if not skillFill then return end
    local fraction = value / total
    skillFill:SetShown(fraction > 0)
    if fraction <= 0 then return end
    skillFill:SetWidth(progressBar:GetWidth() * fraction)
    -- The Professions fill is a two-column flipbook with 34px frames.
    -- Crop the first frame horizontally as the scan progresses.
    local right = skillArt.leftTexCoord + (skillArt.rightTexCoord - skillArt.leftTexCoord) * fraction / 2
    local bottom = skillArt.topTexCoord + (skillArt.bottomTexCoord - skillArt.topTexCoord) * 34 / skillArt.height
    skillFill:SetTexCoord(skillArt.leftTexCoord, right, skillArt.topTexCoord, bottom)
end

local function DrawProgress()
    local moneyBorder = AuctionHouseFrame and AuctionHouseFrame.MoneyFrameBorder
    local moneyInset = AuctionHouseFrame and AuctionHouseFrame.MoneyFrameInset
    if not visit or not progress or not moneyBorder or not moneyInset then return end
    if not progressBar then
        progressInset = CreateFrame('Frame', nil, AuctionHouseFrame, 'InsetFrameTemplate')
        progressInset:SetFrameLevel(moneyInset:GetFrameLevel())
        progressInset:SetWidth(moneyInset:GetWidth())
        progressInset:SetPoint('TOPLEFT', moneyInset, 'TOPRIGHT')
        progressInset:SetPoint('BOTTOMLEFT', moneyInset, 'BOTTOMRIGHT')

        -- The template uses named left/right textures as anchors for its middle.
        local progressFrame = CreateFrame('Frame', 'ForeverQoLAuctionProgressFrame', progressInset, 'ThinGoldEdgeTemplate')
        progressFrame:SetWidth(moneyBorder:GetWidth())
        progressFrame:SetPoint('TOPLEFT', progressInset, 'TOPLEFT', -1, -2)
        progressFrame:SetPoint('BOTTOMLEFT', progressInset, 'BOTTOMLEFT', -1, 3)
        progressBar = CreateFrame('StatusBar', nil, progressFrame)
        progressBar:SetPoint('TOPLEFT', 6, -4)
        progressBar:SetPoint('BOTTOMRIGHT', -6, 4)
        progressBar:SetStatusBarTexture('Interface\\TargetingFrame\\UI-TargetingFrame-BarFill')
        progressBar:SetStatusBarColor(.22, .42, .72)
        skillArt = C_Texture and C_Texture.GetAtlasInfo('Skillbar_Fill_Flipbook_DefaultBlue')
        local texture = skillArt and (skillArt.file or skillArt.filename)
        if texture and skillArt.height >= 34 then
            progressBar:SetStatusBarColor(1, 1, 1, 0)
            skillFill = progressBar:CreateTexture(nil, 'ARTWORK')
            skillFill:SetTexture(texture)
            skillFill:SetPoint('TOPLEFT')
            skillFill:SetPoint('BOTTOMLEFT')
        end
        progressBar.text = progressBar:CreateFontString(nil, 'OVERLAY', 'PriceFontWhite', 1)
        progressBar.text:SetShadowColor(0, 0, 0, 1)
        progressBar.text:SetShadowOffset(1, -1)
        progressBar.text:SetPoint('CENTER')
    end
    progressBar:SetScript('OnUpdate', nil)
    if progress.readyAt then
        progressBar:SetMinMaxValues(0, COOLDOWN)
        local function UpdateCooldown()
            local left = math.max(0, progress.readyAt - GetServerTime())
            SetProgressValue(COOLDOWN - math.min(left, COOLDOWN), COOLDOWN)
            progressBar.text:SetText(('Next scan in %d:%02d'):format(math.floor(left / 60), left % 60))
        end
        local elapsed = 0
        UpdateCooldown()
        progressBar:SetScript('OnUpdate', function(_, delta)
            elapsed = elapsed + delta
            if elapsed < .25 then return end
            elapsed = 0
            UpdateCooldown()
        end)
    else
        progressBar:SetMinMaxValues(0, progress.total)
        SetProgressValue(progress.value, progress.total)
        progressBar.text:SetText(progress.label)
    end
    progressInset:Show()
end

local function SetProgress(label, value, total, readyAt)
    progress = {label = label, value = value or 0, total = total or 1, readyAt = readyAt}
    DrawProgress()
end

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

local function ReadResults(current, total)
    current.total = total
    local prices, index = {}, 0
    local function ReadBatch()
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
    end
    local function Step()
        if scan ~= current or current.total ~= total or current.step ~= Step then return end
        local ok, err = pcall(ReadBatch)
        if not ok then
            scan = nil
            status = 'Reading listings failed: ' .. tostring(err)
            SetProgress('Auction scan failed')
            return
        end
        if index < total then
            status = ('Reading auction listings (%d/%d).'):format(index, total)
            SetProgress(('Scanning %d / %d'):format(index, total), index, total)
            C_Timer.After(0, Step)
        else
            if next(prices) then
                db.markets[market] = { prices = prices, updated = current.started }
                status = 'Scan complete (' .. total .. ' listings read).'
                SetProgress('Auction scan complete', total, total)
            else
                status = 'The scan found no usable buyouts.'
                SetProgress('No auction prices found')
            end
            scan = nil
        end
    end
    current.step = Step
    Step()
end

local function HandleResults()
    local current = scan
    if not current then return end
    local total = C_AuctionHouse.GetNumReplicateItems()
    if not Plain(total, 'number') or total <= 0 then
        current.total, current.step = nil, nil
        status = 'The Auction House returned no listings yet.'
        SetProgress('Waiting for listings…')
        return
    end
    -- The client can notify repeatedly for the same result buffer. A changed
    -- row count requires a new read, but duplicate notices must not starve it.
    if current.total ~= total then ReadResults(current, total) end
end

local function QueueScan(currentVisit)
    local last = db.lastRequest
    local wait = Plain(last, 'number') and COOLDOWN - (GetServerTime() - last) or 0
    status = wait > 0 and 'Waiting for the scan cooldown.' or 'Scan scheduled.'
    SetProgress('Starting scan…', nil, nil, wait > 0 and last + COOLDOWN or nil)
    C_Timer.After(math.max(1, wait), function()
        if visit ~= currentVisit then return end
        local current = { started = GetServerTime() }
        scan = current
        db.lastRequest = current.started
        status = 'Scan requested. Waiting for the Auction House.'
        SetProgress('Waiting for listings…')
        if not pcall(C_AuctionHouse.ReplicateItems) then
            scan = nil
            status = 'The client rejected the scan request.'
            SetProgress('Scan request rejected')
            return
        end
        C_Timer.After(30, function()
            if scan ~= current or current.step then return end
            scan = nil
            status = 'The Auction House did not return a readable listing count within 30 seconds.'
            SetProgress('Auction scan timed out')
        end)
    end)
end

local function AddPrice(tooltip, data)
    local snapshot = db.markets[market]
    if not snapshot or tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then return end
    if not Plain(data, 'table') then return end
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
    local itemID = Plain(data.id, 'number') and data.id
        or Plain(link, 'string') and tonumber(link:match('item:(%d+)'))
    if not itemID then return end
    local key = PriceKey(itemID, link)
    local price = key and snapshot.prices[key]
    if not Plain(price, 'number') or price <= 0 then return end
    local vendorPrice = select(11, C_Item.GetItemInfo(Plain(link, 'string') and link or itemID))
    local labelColor = 'ffb3b3b3'
    if Plain(vendorPrice, 'number') and vendorPrice > 0 then
        -- Both prices are per unit, so the percentage also applies to the stack.
        if price * 100 > vendorPrice * 105 then
            labelColor = 'ff66ff66'
        elseif price * 100 < vendorPrice * 95 then
            labelColor = 'ffff6666'
        end
    end
    if Plain(quantity, 'number') and quantity > 1 then
        price = price * quantity
    end
    local money = MoneyFormatterUtil.FormatMoney(price, GameTooltipMoneyFormat)
    GameTooltip_AddHighlightLine(tooltip, '|c' .. labelColor .. 'Auction:|r ' .. money)
    return true
end

local function AddAfterSellPrice(tooltip, line)
    if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then return end
    if not Plain(line, 'table') or not Plain(line.price, 'number') or tooltip.isShopping then return end
    local info = tooltip:GetProcessingTooltipInfo()
    local data = info and info.tooltipData
    if not Plain(data, 'table') or data ~= tooltip:GetPrimaryTooltipData()
        or not Plain(data.type, 'number') or data.type ~= Enum.TooltipDataType.Item then return end
    if auctionLineAdded[tooltip] ~= data and AddPrice(tooltip, data) then
        auctionLineAdded[tooltip] = data
    end
end

local function AddAtEnd(tooltip, data)
    if auctionLineAdded[tooltip] == data then
        auctionLineAdded[tooltip] = nil
        return
    end
    AddPrice(tooltip, data)
end

function F.InstallAuctionPrices()
    if not db then
        local faction, realm = UnitFactionGroup('player'), GetRealmName()
        if not Plain(faction, 'string') or not Plain(realm, 'string') then
            status = 'Character market is unavailable.'
            return
        end
        market = table.concat({ GetCurrentRegion and GetCurrentRegion() or 0, realm, faction }, ':')
        ForeverQoLDB.auctionPrices = type(ForeverQoLDB.auctionPrices) == 'table' and ForeverQoLDB.auctionPrices or {}
        db = ForeverQoLDB.auctionPrices
        db.markets = type(db.markets) == 'table' and db.markets or {}
        status = 'Waiting for an Auction House visit.'
    end
    if not tooltipHooked and TooltipDataProcessor then
        TooltipDataProcessor.AddLinePostCall(Enum.TooltipDataLineType.SellPrice, AddAfterSellPrice)
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, AddAtEnd)
        tooltipHooked = true
    end
end

function F.AuctionPriceStatus()
    local snapshot = db and db.markets[market]
    return status .. (snapshot and ' A price snapshot is available.' or ' No price snapshot yet.')
        .. (tooltipHooked and '' or ' Tooltip hook unavailable.')
end

local events = CreateFrame('Frame')
events:RegisterEvent('ADDON_LOADED')
events:RegisterEvent('AUCTION_HOUSE_SHOW')
events:RegisterEvent('AUCTION_HOUSE_CLOSED')
events:RegisterEvent('REPLICATE_ITEM_LIST_UPDATE')
events:SetScript('OnEvent', function(_, event, name)
    if event == 'ADDON_LOADED' then
        if name == 'Blizzard_AuctionHouseUI' then DrawProgress() end
    elseif event == 'AUCTION_HOUSE_SHOW' then
        if visit then return end
        F.InstallAuctionPrices()
        if not db then return end
        if not C_AuctionHouse or not C_AuctionHouse.ReplicateItems then
            status = 'The Auction House scan API is unavailable.'
            return
        end
        visit = {}
        QueueScan(visit)
    elseif event == 'AUCTION_HOUSE_CLOSED' then
        if scan then status = 'The Auction House closed before the scan finished.' end
        visit, scan = nil, nil
        progress = nil
        if progressBar then
            progressBar:SetScript('OnUpdate', nil)
            progressInset:Hide()
        end
    else
        HandleResults()
    end
end)
