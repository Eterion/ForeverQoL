local root = assert(arg[1])
local checks, timers, sent, messages, now = 0, {}, {}, {}, 0
local combat, lockdown, grouped, raid, guild, instance = false, false, true, false, true, false
local sessionType, sessionID, meterType, calls = 1, nil, 0, {}
local menuCallback,hookCount, menuOwner
local secret = setmetatable({}, {__tostring=function() error('secret formatted') end})
issecretvalue=function(value) return rawequal(value,secret) end
Enum={DamageMeterType={},DamageMeterSessionType={Overall=0,Current=1,Expired=2},AddOnRestrictionType={Chat=5}}
for index,name in ipairs({'DamageDone','Dps','HealingDone','Hps','Absorbs','Interrupts','Dispels','DamageTaken','AvoidableDamageTaken','Deaths','EnemyDamageTaken'}) do Enum.DamageMeterType[name]=index-1 end
LE_PARTY_CATEGORY_INSTANCE=2
DAMAGE_METER_TYPE_DAMAGE_DONE='Damage Done'; DAMAGE_METER_TYPE_DPS='DPS'; DAMAGE_METER_TYPE_HEALING_DONE='Healing Done'
DAMAGE_METER_TYPE_HPS='HPS'; DAMAGE_METER_TYPE_INTERRUPTS='Interrupts'
ERR_CHAT_THROTTLED='Chat throttled'; ERR_CHAT_RESTRICTED='Chat restricted'
local function check(value,label) checks=checks+1; assert(value,label) end
local session={durationSeconds=65,combatSources={
    {name='Alice-Realm',totalAmount=250000,amountPerSecond=5000},
    {name='Bob-Realm',totalAmount=100000,amountPerSecond=2000},
    {name='Cara-Realm',totalAmount=50000,amountPerSecond=1000},
}}
local eventFrame, preview
local function Widget()
    local w={scripts={},shown=false}
    function w:RegisterEvent() end
    function w:SetScript(name,fn) self.scripts[name]=fn end
    function w:HookScript(name,fn) self.scripts[name]=fn end
    function w:ClearAllPoints() self.point=nil end
    function w:OverrideText(text) self.Text:SetText(text) end
    function w:SetupMenu(fn) self.menuGenerator=fn end
    function w:OpenMenu() menuOwner=self; menuCallback=self.menuGenerator end
    function w:SetSize(x,y) self.width,self.height=x,y end
    function w:SetWidth(x) self.width=x end
    function w:SetHeight(y) self.height=y end
    function w:SetPoint(...) self.point={...} end
    function w:SetNormalTexture(t) self.normal=t end
    function w:SetPushedTexture(t) self.pushed=t end
    function w:SetHighlightTexture(t) self.highlight=t end
    function w:EnableMouse(v) self.mouseEnabled=v end
    function w:SetFrameStrata(s) self.strata=s end
    function w:SetText(t) self.text=t; if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self) end end
    function w:SetEnabled(v) self.enabled=v end
    function w:Disable() self.enabled=false end
    function w:Show() self.shown=true end
    function w:Hide() self.shown=false; if self.scripts.OnHide then self.scripts.OnHide() end end
    function w:IsShown() return self.shown end
    function w:CreateFontString() return Widget() end
    function w:CreateTexture() return Widget() end
    function w:SetAtlas(atlas) self.atlas=atlas end
    function w:SetDisplacedRegions(x,y,region) self.displacedRegion=region end
    function w:SetScrollChild(child) self.child=child end
    function w:UpdateScrollChildRect() end
    function w:GetNumLines() local _,count=(self.text or ''):gsub('\n',''); return count+1 end
    function w:SetMultiLine() end
    function w:SetAutoFocus() end
    function w:SetFontObject() end
    function w:SetFocus() self.focused=true end
    function w:ClearFocus() self.focused=false end
    function w:HighlightText() self.highlighted=true end
    return w
end
UIParent={}; ChatFontNormal={}
CreateFrame=function(_,name,parent,template)
    local w=Widget()
    w.template=template
    if template=='WowStyle2DropdownTemplate' then w.Text=Widget() end
    if not name and not parent and not template then eventFrame=w end
    if name=='ForeverQoLDamageReportPreview' then preview=w; w.TitleText=Widget() end
    return w
end
InCombatLockdown=function() return combat end
GetTime=function() return now end
C_Timer={After=function(delay,fn) timers[#timers+1]={delay=delay,fn=fn} end}
local function drain()
    while #timers>0 do local timer=table.remove(timers,1); now=now+timer.delay; timer.fn() end
end
local roster={party1={name='Alice',realm='Realm',online=true},party2={name='Bob',realm='Realm',online=true}}
IsInRaid=function() return raid end
IsInGroup=function(category) return category==LE_PARTY_CATEGORY_INSTANCE and instance or (category==nil and grouped) end
IsInGuild=function() return guild end
GetNumGroupMembers=function() return raid and 2 or (grouped and 3 or 0) end
GetNumSubgroupMembers=function() return grouped and 2 or 0 end
UnitIsUnit=function(unit) return unit=='player' end
UnitIsConnected=function(unit) return roster[unit] and roster[unit].online or false end
UnitFullName=function(unit) local r=roster[unit]; if r then return r.name,r.realm end end
C_RestrictedActions={IsAddOnRestrictionActive=function() return lockdown end}
local sendHook
C_ChatInfo={InChatMessagingLockdown=function() return lockdown end,SendChatMessage=function(line,channel,language,target)
    sent[#sent+1]={line=line,channel=channel,target=target,language=language}
    if sendHook then sendHook() end
end}
C_DamageMeter={
    GetCombatSessionFromType=function(t,m) calls[#calls+1]={'type',t,m}; return session end,
    GetCombatSessionFromID=function(id,m) calls[#calls+1]={'id',id,m}; return session end,
    GetAvailableCombatSessions=function() return {{sessionID=7,name='Boss fight',durationSeconds=125}} end,
}
local window={
    IsEditing=function() return false end, GetDamageMeterType=function() return meterType end,
    GetSessionType=function() return sessionType end, GetSessionID=function() return sessionID end,
    SetScript=function() error('must not replace native scripts') end,
    SetPoint=function() error('must not move native meter') end,
    IsNonInteractive=function(self) return self.nonInteractive or false end,
    SetNonInteractive=function(self,value) self.nonInteractive=value end,
}
window.SessionDropdown={SetPoint=function() error('must not move native segment button') end}
window.DamageMeterTypeDropdown={TypeName=Widget()}
local paintedRows, timerText
local provider={EnumerateEntireRange=function() return ipairs(session.combatSources) end}
local scrollBox={
    GetDataProvider=function() return provider end,
    ForEachFrame=function(_, callback)
        for index, row in ipairs(paintedRows or session.combatSources) do
            callback({index=index, sourceName=row.name, value=row.totalAmount, valuePerSecond=row.amountPerSecond})
        end
    end,
}
window.GetScrollBox=function() return scrollBox end
window.GetSessionTimerFontString=function() return {GetText=function() return timerText end} end
timerText='[01:05]'
ForeverQoLDB={}; Menu={ModifyMenu=function() error('must not add reports to settings') end}
MenuVariants={GetDefaultMenuMixin=function() return {} end}
local F={Print=function(message) messages[#messages+1]=message end}
assert(loadfile(root..'/addon/ForeverQoL/DamageReports.lua'))('ForeverQoL',F)
local R=F.DamageReports
R.Initialize()
hookCount=0
hooksecurefunc=function(owner,method,hook)
    if method=='SetupSessionWindow' then hookCount=hookCount+1 end
    local original=owner[method]
    owner[method]=function(...) original(...); hook(...) end
end
DamageMeter={windowDataList={{sessionWindow=window}},SetupSessionWindow=function() end,
    ForEachSessionWindow=function(self,callback)
        for _,data in ipairs(self.windowDataList) do callback(data.sessionWindow) end
    end,
}
MenuUtil={CreateContextMenu=function(owner,callback) menuOwner=owner; menuCallback=callback end}
R.InstallHooks(); R.InstallHooks()
local reportButton=window.ForeverQoLReportButton
check(hookCount==1 and reportButton,'late meter loading installs one setup hook and one button')
check(reportButton.point[1]=='RIGHT' and reportButton.point[2]==window.SessionDropdown and reportButton.point[3]=='LEFT',
    'report button sits immediately left of segment selection')
check(window.DamageMeterTypeDropdown.TypeName.point[2]==reportButton,'statistic label reserves space for the report button')
local sameButton=window.ForeverQoLReportButton
R.InstallHooks(); check(window.ForeverQoLReportButton==sameButton,'repeated addon events do not duplicate controls')
window:SetNonInteractive(true); check(not reportButton.mouseEnabled,'click-through mode also disables the report button')
window:SetNonInteractive(false); check(reportButton.mouseEnabled,'interactive mode restores the report button')
reportButton:OpenMenu()
check(menuOwner==reportButton and menuCallback,'report button opens its own context menu')
local lines,reason=R.BuildReport(window,3)
check(lines and #lines==4 and lines[1]:find('Damage Done - Current fight (1:05)',1,true),'report reflects selected statistic and current duration')
check(lines[2]=='1. Alice-Realm - 250.0k (5.0k DPS)','damage row includes native total and rate')
check(#calls==0,'report reads bound rows without another combat-session query')
sessionType=0; lines=R.BuildReport(window,3)
check(lines[1]:find('Overall',1,true),'overall enum zero is not confused with missing selection')
sessionType=2; lines=R.BuildReport(window,3)
check(lines[1]:find('Last fight',1,true),'expired session is labeled last fight rather than current')
sessionType=nil; sessionID=7; timerText='[02:05]'; lines=R.BuildReport(window,3)
check(lines[1]:find('Boss fight (2:05)',1,true) and #calls==0,'historical report reads bound rows and selected session name')
sessionType=1; lines=R.BuildReport(window,3)
check(lines[1]:find('Current fight',1,true) and not lines[1]:find('Boss fight',1,true),'session type takes precedence over a retained history ID')

-- Historical selection can have different API results and previously painted
-- rows. Keep names and numbers paired, and never query fresh combat sources.
local initialSources=session.combatSources
sessionType=nil; sessionID=7; timerText='[00:52]'
session.combatSources={
    {name='Roxy Quagmire',totalAmount=4572,amountPerSecond=87.9},
    {name='Krofraen Rockhand',totalAmount=3744,amountPerSecond=72},
    {name='Vorr Urtrok',totalAmount=2455,amountPerSecond=47.2},
    {name='Dzun Tzil',totalAmount=2208,amountPerSecond=42.5},
    {name='Tono Vic',totalAmount=1036,amountPerSecond=19.9},
}
local querySources={combatSources={
    {name='Krofraen Rockhand',totalAmount=4157,amountPerSecond=92.4},
    {name='Roxy Quagmire',totalAmount=3289,amountPerSecond=73.1},
}}
C_DamageMeter.GetCombatSessionFromID=function() error('report must not requery historical combat sources') end
C_DamageMeter.GetCombatSessionFromType=function() return querySources end
paintedRows=session.combatSources
lines=R.BuildReport(window,5)
check(lines and lines[2]=='1. Roxy Quagmire - 4.6k (88 DPS)' and
    lines[4]=='3. Vorr Urtrok - 2.5k (47 DPS)' and lines[5]:find('4. Dzun Tzil - 2.2k',1,true),
    'history reports use displayed ordering and name/value pairs despite divergent API results')
check(lines[1]:find('(0:52)',1,true),'displayed timer takes precedence over history metadata duration')
paintedRows={session.combatSources[1], session.combatSources[2]}
check(#R.BuildReport(window,5)==6,'offscreen rows remain available from the same bound provider')
check(session.combatSources[3].name=='Vorr Urtrok' and session.combatSources[3].totalAmount==2455,
    'report leaves native provider rows untouched')
session.combatSources=querySources.combatSources
local _, updating=R.BuildReport(window,5)
check(updating and updating:find('Reselect',1,true),'stale painted rows cannot be silently mixed with a changed provider')
paintedRows={{name=secret,totalAmount=4157,amountPerSecond=92.4}}
check(not R.BuildReport(window,5),'secret painted names fail closed before comparison')
paintedRows={{name='Krofraen Rockhand',totalAmount=secret,amountPerSecond=92.4}}
check(not R.BuildReport(window,5),'secret painted amounts fail closed before comparison')
paintedRows={{name='Krofraen Rockhand',totalAmount=4157,amountPerSecond=secret}}
check(not R.BuildReport(window,5),'secret painted rates fail closed before comparison')
provider=nil
check(not R.BuildReport(window,5),'missing bound provider does not fall back to another stats query')
provider={EnumerateEntireRange=function() return ipairs(session.combatSources) end}
paintedRows=nil; session.combatSources=initialSources; timerText=nil
lines=R.BuildReport(window,3)
check(lines[1]:find('(2:05)',1,true),'history metadata supplies duration if the native timer is hidden')
timerText='[01:05]'
sessionType=1; sessionID=nil; meterType=1; lines=R.BuildReport(window,3)
check(lines[2]=='1. Alice-Realm - 5.0k DPS','DPS mode reports native per-second value as primary')
meterType=2; lines=R.BuildReport(window,3)
check(lines[1]:find('Healing Done',1,true) and lines[2]:find('HPS',1,true),'healing mode uses healing header and rate')
meterType=5; lines=R.BuildReport(window,3)
check(lines[2]=='1. Alice-Realm - 250000','count modes preserve integer totals without invented rates or rounding')
meterType=999; check(not R.BuildReport(window,3),'unsupported modes fail closed')
meterType=0; combat=true; local before=#calls
check(not R.BuildReport(window,3) and #calls==before,'combat blocks API reads before touching secret data')
combat=false; lockdown=true
check(not R.BuildReport(window,3),'chat lockdown prevents report preparation')
lockdown=false
local row=session.combatSources[1]
row.name=secret; check(not R.BuildReport(window,3),'secret names rejected without formatting')
row.name='Alice-Realm'; row.totalAmount=secret; check(not R.BuildReport(window,3),'secret amounts rejected without arithmetic')
row.totalAmount=250000; row.amountPerSecond=secret; meterType=1
check(not R.BuildReport(window,3),'secret primary rates rejected')
row.amountPerSecond=5000; meterType=0
row.name=string.rep('測',100)..'|r\nInjected'
lines=R.BuildReport(window,3)
check(#lines[2]<=240 and not lines[2]:find('[\r\n|]'),'long Unicode names and markup cannot inject extra chat lines')
check(lines[2]:find(string.rep('測',33),1,true),'UTF-8 truncation keeps complete multibyte characters')
row.name='Alice-Realm'
local originalSources=session.combatSources; session.combatSources={}
check(not R.BuildReport(window,3),'empty meter not reported')
session.combatSources=originalSources
local report={'[ForeverQoL] Damage - Current','1. Alice - 100','2. Bob - 50'}
sent={}; check(R.Start(report,'PARTY'),'party reporting starts')
check(#sent==1 and #timers==1 and timers[1].delay==0,'send header immediately and queue the next row without an artificial delay')
check(not R.Start(report,'PARTY') and #sent==1,'double click cannot create overlapping reports')
report[2]='Changed after click'; drain()
check(#sent==3 and sent[2].line=='1. Alice - 100' and not R.active,'report is an immutable snapshot with one chat message per line')
report[2]='1. Alice - 100'
sent={}; R.Start(report,'GUILD'); R.Cancel(); drain()
check(#sent==1,'stop cancels remaining lines')
sent={}; R.Start(report,'PARTY'); combat=true; eventFrame.scripts.OnEvent(nil,'PLAYER_REGEN_DISABLED'); drain(); combat=false
check(#sent==1 and not R.active,'combat cancels queue without resuming automatically')
sent={}; R.Start(report,'PARTY'); roster.party2.online=false; drain()
check(#sent==1,'group recipient change stops pending report')
roster.party2.online=true
sent={}; R.Start(report,'GUILD'); lockdown=true; drain(); lockdown=false
check(#sent==1,'lockdown starting mid-report stops remaining messages')
sent={}; check(R.Start(report,'WHISPER','Alice-Realm'),'whisper accepts current online group member'); drain()
check(#sent==3 and sent[1].target=='Alice-Realm' and sent[1].channel=='WHISPER','whisper report goes only to chosen member')
check(not R.Start(report,'WHISPER','Stranger-Realm'),'whisper rejects targets outside group')
guild=false; check(not R.Start(report,'GUILD'),'guild destination disabled when not guilded'); guild=true
check(not R.Start(report,'RAID'),'raid destination rejected outside raid')
check(not R.Start(report,'SAY'),'say cannot be sent by timer queue')
check(not R.Start({'header','line\nInjected'},'GUILD'),'transport rejects injected newlines')
sent={}; sendHook=function() eventFrame.scripts.OnEvent(nil,'ADDON_ACTION_BLOCKED','ForeverQoL','SendChatMessage') end
check(not R.Start(report,'GUILD'),'blocked API reports failure'); drain()
check(#sent==1 and not R.active,'blocked synchronous send stops without repeated protected-action attempts')
sendHook=function() error('API unavailable') end
check(not R.Start(report,'GUILD') and not R.active,'thrown send errors stop queue')
sendHook=nil
sent={}; R.Start(report,'GUILD'); eventFrame.scripts.OnEvent(nil,'PLAYER_GUILD_UPDATE','player'); drain()
check(#sent==1,'guild changes cancel an active guild report')
sent={}; sendHook=function() eventFrame.scripts.OnEvent(nil,'ADDON_ACTION_BLOCKED','AnotherAddon','SendChatMessage') end
check(not R.Start(report,'GUILD') and not R.active,'blocked chat stops even when taint is attributed to another addon')
sendHook=nil
local fullSources={}
for index=1,50 do fullSources[index]={name='Player'..index,totalAmount=index*100,amountPerSecond=index} end
session.combatSources=fullSources
check(#R.BuildReport(window,3)==4 and #R.BuildReport(window,100)==41,'selected top count and all-report cap are enforced')
session.combatSources=originalSources
local function Node(label)
    local node={label=label,children={}}
    function node:CreateButton(text,fn) local child=Node(text); child.click=fn; self.children[#self.children+1]=child; return child end
    function node:CreateRadio(text,selected,fn) local child=self:CreateButton(text,fn); child.selected=selected; return child end
    function node:CreateTitle(text) self.children[#self.children+1]=Node(text) end
    function node:CreateDivider() end
    function node:SetEnabled(value) self.enabled=value end
    function node:AddInitializer(fn) self.initializer=fn end
    return node
end
local function Find(node,label)
    if node.label==label then return node end
    for _,child in ipairs(node.children) do local found=Find(child,label); if found then return found end end
end
local menu=Node('root'); menuCallback(reportButton,menu)
check(Find(menu,'Party').enabled and Find(menu,'Preview / copy'),'report button menu directly offers destinations and preview')
Find(menu,'Top 10').click()
check(R.rows==10 and ForeverQoLDB.damageReportRows==10,'row choice is saved')
Find(menu,'Preview / copy').click()
check(preview.shown and preview.Edit.text:find('\n',1,true) and not preview.Send.enabled,'preview displays separate lines and cannot accidentally send')
local previewText=preview.Edit.text
preview.Edit.text='edited'; preview.Edit.scripts.OnTextChanged(preview.Edit,true)
check(preview.Edit.text==previewText,'copy preview cannot drift from the immutable report snapshot')
Find(menu,'Say (/say)').click(); sent={}
preview.Send.scripts.OnClick(); check(#sent==1 and sent[1].channel=='SAY' and #timers==0,'say sends a single message from explicit click without a timer')
preview.Send.scripts.OnClick(); check(#sent==1,'say clicks are paced')
now=now+1; preview.Send.scripts.OnClick(); check(#sent==2,'next click sends next report line')
eventFrame.scripts.OnEvent(nil,'UI_ERROR_MESSAGE',1,ERR_CHAT_THROTTLED)
check(not preview.Send.enabled,'manual Say stops after a throttle error')
preview:Hide(); check(not R.active,'closing preview cancels report')
R.Open(window,'GUILD'); sent={}; preview.Send.scripts.OnClick(); preview:Hide(); drain()
check(#sent==1,'closing preview cancels active paced sending')
instance=true; menu=Node('root'); menuCallback({GetParent=function() return window end},menu)
Find(menu,'Party').click(); sent={}; preview.Send.scripts.OnClick(); drain()
check(sent[1].channel=='INSTANCE_CHAT','instance party destination uses the matching instance channel')
instance=false; preview:Hide()
raid=true; roster.raid1={name='Raider',realm='Other',online=true}; roster.raid2={name='Friend',realm='Realm',online=true}
menu=Node('root'); menuCallback({GetParent=function() return window end},menu)
check(Find(menu,'Raid').enabled and not Find(menu,'Party').enabled,'raid menu offers raid rather than party output')
Find(menu,'Raid').click(); sent={}; preview.Send.scripts.OnClick(); drain()
check(#sent==4 and sent[1].channel=='RAID','raid report submits separate header and player rows')
raid=false; preview:Hide()
combat=true; reportButton:OpenMenu(); menu=Node('root'); menuCallback(reportButton,menu)
check(not Find(menu,'Preview / copy') and Find(menu,'Reports are available after combat.'),'report menu offers no actions during combat')
local secondary={}
for key,value in pairs(window) do secondary[key]=value end
secondary.ForeverQoLReportButton=nil
secondary.SessionDropdown={}; secondary.DamageMeterTypeDropdown={TypeName=Widget()}
DamageMeter.windowDataList[2]={sessionWindow=secondary}
DamageMeter:SetupSessionWindow(2,DamageMeter.windowDataList[2])
check(not secondary.ForeverQoLReportButton,'native windows created in combat defer new controls')
combat=false; eventFrame.scripts.OnEvent(nil,'PLAYER_REGEN_ENABLED')
check(secondary.ForeverQoLReportButton and secondary.ForeverQoLReportButton~=reportButton,'secondary windows receive their own button after combat')
local originalOpen=R.Open; local openedWindow
R.Open=function(w) openedWindow=w end
secondary.ForeverQoLReportButton:OpenMenu()
menu=Node('root'); menuCallback(secondary.ForeverQoLReportButton,menu)
Find(menu,'Preview / copy').click()
check(openedWindow==secondary,'secondary report menu uses its own meter window')
R.Open=originalOpen
print(string.format('Passed %d damage-report checks.',checks))
