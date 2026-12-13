local root = assert(arg[1])
local F, events, post, sellPricePost = {}, nil, nil, nil
local callbacks, requests = {}, 0
local now, bound = 1000, false
local rows = {
    {1, 5, 600}, {1, 2, 200}, {1, 1, 0},
    {2, 1, 300, 'item:2:0:0:0:0:0:-19:42'},
    {2, 1, 900, 'item:2:0:0:0:0:0:-20:43'},
}

ForeverQoLDB = {}
Enum = {TooltipDataType={Item=0}, TooltipDataLineType={SellPrice=11}}
local scanBar, scanFrame, scanInset, scanFill
C_Texture = {GetAtlasInfo=function()
    return {file=123, height=1020, leftTexCoord=.2, rightTexCoord=.6, topTexCoord=.1, bottomTexCoord=.7}
end}
CreateFrame = function(kind, name, parent, template)
    if template=='InsetFrameTemplate' then
        assert(parent==AuctionHouseFrame, 'the scan recess belongs to the auction footer')
        scanInset = {
            SetFrameLevel=function() end, SetWidth=function() end,
            SetPoint=function(_, point, relativeTo, relativePoint, x, y)
                assert(relativeTo==AuctionHouseFrame.MoneyFrameInset and not x and not y
                    and ((point=='TOPLEFT' and relativePoint=='TOPRIGHT')
                        or (point=='BOTTOMLEFT' and relativePoint=='BOTTOMRIGHT')),
                    'the scan and money recesses meet with no extra gap')
            end,
            Show=function(self) self.shown=true end,
            Hide=function(self) self.shown=false end,
        }
        return scanInset
    end
    if kind=='Frame' and parent then
        assert(parent==scanInset and name and template=='ThinGoldEdgeTemplate',
            'the named gold frame is nested inside the scan recess')
        scanFrame = {
            SetWidth=function() end, SetPoint=function() end,
        }
        return scanFrame
    end
    if kind=='StatusBar' then
        assert(parent==scanFrame, 'the fill sits inside the border')
        scanBar = {
            SetSize=function() end, SetPoint=function() end, SetStatusBarTexture=function() end,
            SetStatusBarColor=function() end, GetWidth=function() return 146 end,
            CreateTexture=function()
                scanFill = {
                    SetTexture=function() end, SetPoint=function() end,
                    SetShown=function(self, shown) self.shown=shown end,
                    SetWidth=function(self, width) self.width=width end,
                    SetTexCoord=function(self, ...) self.coords={...} end,
                }
                return scanFill
            end,
            CreateFontString=function()
                return {
                    SetPoint=function() end, SetText=function(self,text) self.value=text end,
                    SetShadowColor=function() end, SetShadowOffset=function() end,
                }
            end,
            SetScript=function(self, _, callback) self.update=callback end,
            SetMinMaxValues=function(self, _, total) self.total=total end,
            SetValue=function(self, value) self.value=value end,
        }
        return scanBar
    end
    return {RegisterEvent=function() end, SetScript=function(_, _, callback) events=callback end}
end
C_Timer = {After=function(delay, callback) callbacks[#callbacks + 1]={delay, callback} end}
local function runTimer(delay)
    for i, timer in ipairs(callbacks) do
        if timer[1]==delay then
            table.remove(callbacks, i)
            timer[2]()
            return
        end
    end
    error('No timer for delay ' .. delay)
end
TooltipDataProcessor = {
    AddTooltipPostCall=function(_, callback) post=callback end,
    AddLinePostCall=function(_, callback) sellPricePost=callback end,
}
GetCurrentRegion = function() return 3 end
GetRealmName = function() return 'Realm' end
local faction
UnitFactionGroup = function() return faction end
GetServerTime = function() return now end
MoneyFormatterUtil = {FormatMoney=tostring}
C_AuctionHouse = {
    ReplicateItems=function() requests=requests+1 end,
    GetNumReplicateItems=function() return #rows end,
    GetReplicateItemInfo=function(i)
        local row=assert(rows[i+1])
        return nil,nil,row[2],nil,nil,nil,nil,nil,nil,row[3],nil,nil,nil,nil,nil,nil,row[1]
    end,
    GetReplicateItemLink=function(i) return rows[i+1][4] end,
}
local vendorPrice
C_Item = {
    GetItemInfo=function() return nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,vendorPrice end,
    GetItemInfoInstant=function(id) return id,nil,nil,id==2 and 'INVTYPE_WEAPON' or '' end,
    GetItemLocation=function() return {} end,
    DoesItemExist=function() return true end,
    IsBound=function() return bound end,
    GetStackCount=function() return 5 end,
    GetItemLinkByGUID=function() return 'item:1' end,
}
local lines = {}
GameTooltip = {}
GameTooltip_AddHighlightLine = function(_, line) lines[#lines+1]=line end
assert(loadfile(root .. '/addon/ForeverQoL/AuctionPrices.lua'))('ForeverQoL', F)
F.InstallAuctionPrices()
assert(not ForeverQoLDB.auctionPrices, 'market data can be unavailable at login')
faction='Alliance'
events(nil, 'AUCTION_HOUSE_SHOW')
AuctionHouseFrame={
    MoneyFrameBorder={GetWidth=function() return 158 end},
    MoneyFrameInset={GetWidth=function() return 165 end, GetFrameLevel=function() return 1 end},
}
events(nil, 'ADDON_LOADED', 'Blizzard_AuctionHouseUI')
assert(scanInset.shown and scanBar.text.value:find('Starting',1,true), 'progress attaches when the auction window loads')
events(nil, 'AUCTION_HOUSE_CLOSED')
assert(not scanInset.shown, 'closing hides the bar and its recess')
table.remove(callbacks, 1)[2]()
assert(requests==0, 'closing before the timer prevents a request')
events(nil, 'AUCTION_HOUSE_SHOW')
table.remove(callbacks, 1)[2]()
assert(requests==1, 'opening the auction house requests a scan automatically')
assert(scanBar.text.value:find('Waiting',1,true) and scanBar.value==0, 'waiting for the server shows no invented progress')
for i=6,401 do rows[i]={3,1,1000} end
rows[1]={1,1,1}
events(nil, 'REPLICATE_ITEM_LIST_UPDATE')
assert(scanBar.value==400 and scanBar.total==401, 'scan bar measures listings read')
assert(F.AuctionPriceStatus():find('No price snapshot',1,true), 'partial reads do not publish prices')
rows[1]={1,5,600}
rows[402]={3,1,1000}
events(nil, 'REPLICATE_ITEM_LIST_UPDATE')
for _=1,10 do events(nil, 'REPLICATE_ITEM_LIST_UPDATE') end
assert(#callbacks==3, 'duplicate notifications do not queue another batch or restart the read')
runTimer(30)
runTimer(0)
runTimer(0)
assert(requests==1 and F.AuctionPriceStatus():find('Scan complete',1,true),
    'a changed count restarts the read and the response deadline does not cancel active batches')
assert(scanBar.value==402 and scanBar.total==402 and scanBar.text.value=='Auction scan complete', 'bar shows completed scan')
assert(scanFill.shown and scanFill.width==146 and math.abs(scanFill.coords[2]-.4)<.00001
    and math.abs(scanFill.coords[4]-.12)<.00001, 'the completed fill uses a single frame of the profession artwork')
post(GameTooltip, {id=1, guid='item-guid'})
assert(#lines==1 and lines[1]=='|cffb3b3b3Auction:|r 500', 'missing vendor prices stay grey and the amount shows the full stack')
local itemData={type=Enum.TooltipDataType.Item, id=1, guid='item-guid'}
GameTooltip.GetProcessingTooltipInfo=function() return {tooltipData=itemData} end
GameTooltip.GetPrimaryTooltipData=function() return itemData end
lines={'Sell Price: 500'}
sellPricePost(GameTooltip, {price=500})
lines[#lines+1]='Later tooltip line'
post(GameTooltip, itemData)
assert(#lines==3 and lines[2]=='|cffb3b3b3Auction:|r 500',
    'auction price follows the native sell price with no duplicate at the end')
for _, example in ipairs({
    {80, 'ff66ff66'}, {125, 'ffff6666'}, {98, 'ffb3b3b3'}, {102, 'ffb3b3b3'},
}) do
    vendorPrice=example[1]
    lines={}
    post(GameTooltip, {id=1, guid='item-guid'})
    assert(lines[1]=='|c' .. example[2] .. 'Auction:|r 500', 'only the label takes the vendor comparison color')
end
vendorPrice=nil
lines={}
post(GameTooltip, {hyperlink='item:2:0:0:0:0:0:-20:99'})
assert(lines[1]=='|cffb3b3b3Auction:|r 900', 'gear keeps distinct suffixes and ignores the unique ID')
lines={}
bound=true
post(GameTooltip, {id=1, guid='item-guid'})
assert(#lines==0, 'bound items omit the price')
events(nil, 'AUCTION_HOUSE_CLOSED')
now=1060
events(nil, 'AUCTION_HOUSE_SHOW')
assert(callbacks[#callbacks][1]==840, 'reopening waits out the remaining cooldown')
assert(scanBar.text.value:find('14:00',1,true) and scanBar.update, 'cooldown shows a live countdown')
now=1061
scanBar.update(scanBar, .5)
assert(scanBar.text.value:find('13:59',1,true), 'countdown advances without another scan request')
now=1900
callbacks[#callbacks][2]()
assert(not scanBar.update, 'countdown updates stop when the scan starts')
rows={}
events(nil, 'REPLICATE_ITEM_LIST_UPDATE')
post(GameTooltip, {id=1, hyperlink='item:1'})
assert(lines[1]=='|cffb3b3b3Auction:|r 100', 'empty response preserves the previous snapshot')
print('Passed automatic auction-price scan and tooltip checks.')
