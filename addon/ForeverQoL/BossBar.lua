local _, F = ...
local bar,tooltip,events,tracker
local buttons={}
local preview,queued,installed=false,false,false
local circle='Interface\\CHARACTERFRAME\\TempPortraitAlphaMask'
local skull='Interface\\TargetingFrame\\UI-TargetingFrame-Skull'
local fallback='Interface\\Icons\\INV_Misc_QuestionMark'
local plain=F.BossValueIsPlain
local STEP=46
local combatEvents={'ENCOUNTER_START','ENCOUNTER_END','BOSS_KILL',
    'PLAYER_TARGET_CHANGED','UPDATE_MOUSEOVER_UNIT','NAME_PLATE_UNIT_ADDED',
    'INSTANCE_ENCOUNTER_ENGAGE_UNIT','UNIT_HEALTH','UNIT_FLAGS'}
local currentView

function F.BossBarLayout(count,width)
    local columns=math.max(1,math.min(count,math.floor(math.min(1260,width*.82)/STEP)))
    local rows=math.ceil(count/columns)
    return columns,columns*STEP+20,rows*STEP+30
end
local function showTooltip(button)
    local row=button.row
    if not row then return end
    tooltip:SetOwner(button,'ANCHOR_BOTTOM')
    tooltip:SetText(row.name,1,.84,.48)
    tooltip:AddLine(currentView.name,.7,.67,.59,true)
    local details=row.details
    local low=details and details.level
    local high=details and details.level
    if type(low)=='number' and low>0 then
        local levels=type(high)=='number' and high>low and (low..'–'..high) or tostring(low)
        tooltip:AddLine('Level '..levels..(details and details.creatureType and (' · '..details.creatureType) or ''),.85,.82,.72,true)
    elseif details and details.creatureType then tooltip:AddLine(details.creatureType,.85,.82,.72) end
    tooltip:AddLine(' ')
    if row.dead then tooltip:AddLine('Defeated',.64,.66,.65)
    elseif row.active then tooltip:AddLine('In combat',1,.38,.26)
    else tooltip:AddLine('Not recorded defeated',.83,.77,.6) end
    tooltip:AddLine(('Boss %d of %d'):format(row.index,#currentView.bosses),.6,.58,.52)
    if not button.hasPortrait then tooltip:AddLine('Portrait appears when this boss is seen.',.6,.58,.52,true) end
    if preview then tooltip:AddLine('Preview',.6,.58,.52)
    else tooltip:AddLine('Defeats are tracked for this instance run.',.6,.58,.52,true) end
    tooltip:Show()
end
local function disk(parent,size,color,layer)
    local t=parent:CreateTexture(nil,layer or 'BACKGROUND')
    t:SetSize(size,size);t:SetPoint('CENTER');t:SetTexture(circle)
    t:SetVertexColor(unpack(color));return t
end
local function makeButton(index)
    local button=CreateFrame('Frame',nil,bar)
    button:SetSize(44,44);button:EnableMouse(true)
    disk(button,42,{.09,.065,.035,1})
    button.rim=disk(button,40,{.68,.51,.26,1})
    disk(button,37,{.07,.06,.045,1})
    button.portrait=button:CreateTexture(nil,'ARTWORK')
    button.portrait:SetSize(34,34);button.portrait:SetPoint('CENTER')
    local mask=button:CreateMaskTexture()
    mask:SetTexture(circle,'CLAMPTOBLACKADDITIVE','CLAMPTOBLACKADDITIVE');mask:SetAllPoints(button.portrait)
    button.portrait:AddMaskTexture(mask)
    button.border=button:CreateTexture(nil,'OVERLAY');button.border:SetSize(44,44);button.border:SetPoint('CENTER')
    if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo('BossBanner-PortraitBorder') then
        button.border:SetAtlas('BossBanner-PortraitBorder')
    elseif C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo('GarrMission_PortraitRing_Enemy') then
        button.border:SetAtlas('GarrMission_PortraitRing_Enemy')
    end
    button.skull=button:CreateTexture(nil,'OVERLAY',nil,2)
    button.skull:SetTexture(skull);button.skull:SetSize(30,30);button.skull:SetPoint('CENTER',0,-1)
    button.skull:SetVertexColor(1,1,1,1)
    button.defeated=button:CreateTexture(nil,'OVERLAY',nil,1)
    button.defeated:SetTexture('Interface\\TargetingFrame\\UI-RaidTargetingIcon_7')
    button.defeated:SetSize(18,18);button.defeated:SetPoint('TOPRIGHT',1,1)
    button.number=button:CreateFontString(nil,'OVERLAY','GameFontNormalSmall')
    button.number:SetPoint('BOTTOMRIGHT',-2,0);button.number:SetTextColor(.87,.75,.49)
    button.number:SetShadowColor(0,0,0,1);button.number:SetShadowOffset(1,-1)
    button:SetScript('OnEnter',function(self)
        if not self.row.dead then self.rim:SetVertexColor(1,.83,.43,1) end
        showTooltip(self)
    end)
    button:SetScript('OnLeave',function()
        tooltip:Hide()
        if F.RefreshBossBar then F.RefreshBossBar() end
    end)
    button:SetScript('OnHide',function(self) if tooltip:IsOwned(self) then tooltip:Hide() end end)
    buttons[index]=button;return button
end
local function picture(button,row)
    local definition=row.definition
    local same=button.identity==currentView.instanceID..':'..row.key
    local guid=row.unit and UnitGUID(row.unit)
    local live=plain(guid,'string') and guid==row.guid
    if not same then button.hasPortrait=false;button.identity=currentView.instanceID..':'..row.key end
    if live and SetPortraitTexture then
        SetPortraitTexture(button.portrait,row.unit);button.hasPortrait=true
    elseif definition.displayID and SetPortraitTextureFromCreatureDisplayID then
        if not same or button.displayID~=definition.displayID then
            SetPortraitTextureFromCreatureDisplayID(button.portrait,definition.displayID)
        end
        button.displayID=definition.displayID;button.hasPortrait=true
    elseif row.texture then button.portrait:SetTexture(row.texture);button.hasPortrait=true
    elseif not button.hasPortrait then button.portrait:SetTexture(fallback) end
    button.portrait:SetDesaturated(row.dead==true)
    local shade=row.dead and .15 or 1
    button.portrait:SetVertexColor(shade,shade,shade,1)
end
function F.RefreshBossBar()
    if not bar then return end
    currentView=preview or tracker.state
    if not currentView or ForeverQoLDB.bossBar==false then bar:Hide();tooltip:Hide();return end
    local bosses=currentView.bosses
    local columns,width,height=F.BossBarLayout(#bosses,UIParent:GetWidth())
    bar:SetSize(width,height);bar:Show()
    local dead=0
    for i,row in ipairs(bosses) do
        local button=buttons[i] or makeButton(i);button.row=row
        local rowIndex=math.floor((i-1)/columns)
        local inRow=math.min(columns,#bosses-rowIndex*columns)
        local x=((i-1)%columns-(inRow-1)/2)*STEP
        button:ClearAllPoints();button:SetPoint('TOP',bar,'TOP',x,-25-rowIndex*STEP)
        picture(button,row);button.skull:SetShown(row.dead==true);button.number:SetText(i)
        button.defeated:SetShown(row.dead==true)
        if row.dead then
            dead=dead+1;button.rim:SetVertexColor(.55,.12,.10,1);button.border:SetVertexColor(.65,.24,.20,1)
        elseif row.active then
            button.rim:SetVertexColor(.95,.3,.13,1);button.border:SetVertexColor(1,.48,.28,1)
        else button.rim:SetVertexColor(.68,.51,.26,1);button.border:SetVertexColor(1,1,1,1) end
        button:Show()
    end
    for i=#bosses+1,#buttons do buttons[i]:Hide();buttons[i].row=nil end
    bar.title:SetText(('%s  |cffb9a784%d / %d|r'):format(currentView.name,dead,#bosses))
    if tooltip:IsShown() then
        for _,button in ipairs(buttons) do if button.row and tooltip:IsOwned(button) then showTooltip(button);break end end
    end
end
local function queueRefresh()
    if queued then return end
    queued=true
    C_Timer.After(.05,function() queued=false;F.RefreshBossBar() end)
end
local function observe(unit)
    if not tracker.state or not plain(unit,'string') then return end
    local guid=UnitGUID(unit)
    if not F.BossCreatureGUID(guid) then return end
    tracker:Observe(guid,UnitName(unit),UnitIsDeadOrGhost(unit),{
        level=UnitLevel(unit),creatureType=UnitCreatureType(unit)},unit)
end
local function scanUnits()
    observe('target');observe('focus');observe('mouseover')
    for i=1,8 do observe('boss'..i) end
    for i=1,4 do observe('party'..i..'target') end
end
local function nativeProgress()
    if not tracker.state or not GetLFGDungeonEncounterInfo or not GetLFGDungeonNumEncounters then return end
    local ids,seen={},{}
    local slot=GetPartyLFGID and GetPartyLFGID()
    local activeID=plain(slot,'number') and slot>0 and slot%1048576 or nil
    if C_LFGInfo and C_LFGInfo.GetAllEntriesForCategory then
        local ok,list=pcall(C_LFGInfo.GetAllEntriesForCategory,1)
        if ok and plain(list,'table') then
            for _,id in ipairs(list) do if plain(id,'number') then ids[#ids+1]=id;seen[id]=true end end
        end
    end
    if activeID and not seen[activeID] then ids[#ids+1]=activeID end
    local normalized=tracker.state.name:lower():gsub('[%s%p]','')
    for _,id in ipairs(ids) do
        local name
        if C_LFGInfo and C_LFGInfo.GetDungeonInfo then
            local success,info=pcall(C_LFGInfo.GetDungeonInfo,id)
            if success and plain(info,'table') then name=info.name end
        elseif GetLFGDungeonInfo then
            local success,value=pcall(GetLFGDungeonInfo,id);if success then name=value end
        end
        if id==activeID or (plain(name,'string') and normalized~='' and name:lower():gsub('[%s%p]',''):find(normalized,1,true)) then
            local success,count=pcall(GetLFGDungeonNumEncounters,id)
            if success and plain(count,'number') then
                for index=1,math.min(count,64) do
                    local good,bossName,texture,killed=pcall(GetLFGDungeonEncounterInfo,id,index)
                    -- Similar-name wings/old queues can expose cached kill flags.
                    -- Only the actual current party's LFG entry is authoritative.
                    local inLFG=id==activeID and IsInLFGDungeon and IsInLFGDungeon()
                    inLFG=plain(inLFG,'boolean') and inLFG
                    local completion=false
                    if inLFG then completion=killed end
                    if good then tracker:NativeProgress(bossName,completion,texture) end
                end
            end
        end
    end
end
local listening
local function listen(inside)
    if listening==inside then return end
    listening=inside
    for _,event in ipairs(combatEvents) do
        if inside then events:RegisterEvent(event) else events:UnregisterEvent(event) end
    end
end
local function updateInstance(restore)
    local name,kind,difficulty,_,_,_,_,instanceID=GetInstanceInfo()
    if plain(kind,'string') and kind=='party' and plain(instanceID,'number') and plain(difficulty,'number') and F.BossRoster[instanceID] then
        name=plain(name,'string') and name or 'Dungeon'
        preview=false
        if tracker.state and (tracker.state.instanceID~=instanceID or tracker.state.difficulty~=difficulty) then tracker:Leave() end
        tracker:Enter(instanceID,difficulty,name,restore)
        listen(true);scanUnits();nativeProgress()
    else tracker:Leave();listen(false) end
    queueRefresh()
end
function F.InstallBossBar()
    if installed then return end
    installed=true
    if type(ForeverQoLBossState)~='table' then ForeverQoLBossState={} end
    if type(ForeverQoLDB.bossBar)~='boolean' then ForeverQoLDB.bossBar=true end
    tracker=F.NewBossTracker(ForeverQoLBossState,function()return GetServerTime()end,GetLocale())
    bar=CreateFrame('Frame','ForeverQoLBossBar',UIParent,'BackdropTemplate')
    bar:SetPoint('TOP',UIParent,'TOP',0,-22);bar:SetFrameStrata('LOW');bar:SetClampedToScreen(true)
    bar:SetBackdrop({bgFile='Interface\\Tooltips\\UI-Tooltip-Background',edgeFile='Interface\\Tooltips\\UI-Tooltip-Border',
        tile=true,tileSize=16,edgeSize=12,insets={left=3,right=3,top=3,bottom=3}})
    bar:SetBackdropColor(.045,.037,.025,.86);bar:SetBackdropBorderColor(.5,.4,.24,.8)
    bar.title=bar:CreateFontString(nil,'OVERLAY','GameFontNormalSmall');bar.title:SetPoint('TOP',0,-7)
    tooltip=CreateFrame('GameTooltip','ForeverQoLBossTooltip',UIParent,'GameTooltipTemplate')
    bar:Hide()
    events=CreateFrame('Frame')
    events:SetScript('OnEvent',function(_,event,...)
        if event=='PLAYER_ENTERING_WORLD' then
            local initial,reloaded=...;tracker:Leave();updateInstance(initial or reloaded)
        elseif event=='PLAYER_LEAVING_WORLD' then tracker:Leave();listen(false);bar:Hide();tooltip:Hide()
        elseif event=='ZONE_CHANGED_NEW_AREA' then updateInstance(false)
        elseif event=='ENCOUNTER_START' then local id=...;tracker:Encounter(id,false,true);scanUnits();queueRefresh()
        elseif event=='ENCOUNTER_END' then local id,_,_,_,success=...;tracker:Encounter(id,plain(success,'number') and success==1,false);queueRefresh()
        elseif event=='BOSS_KILL' then local id=...;tracker:Encounter(id,true,false);queueRefresh()
        elseif event=='NAME_PLATE_UNIT_ADDED' then observe(...);queueRefresh()
        elseif event=='UNIT_HEALTH' or event=='UNIT_FLAGS' then
            local unit=...
            if plain(unit,'string') then
                local dead=UnitIsDeadOrGhost(unit)
                if plain(dead,'boolean') and dead then observe(unit);queueRefresh() end
            end
        elseif event=='PLAYER_TARGET_CHANGED' then observe('target');queueRefresh()
        elseif event=='UPDATE_MOUSEOVER_UNIT' then observe('mouseover');queueRefresh()
        elseif event=='INSTANCE_ENCOUNTER_ENGAGE_UNIT' then scanUnits();queueRefresh()
        elseif event=='LFG_UPDATE' or event=='UPDATE_INSTANCE_INFO' then nativeProgress();queueRefresh()
        else queueRefresh() end
    end)
    for _,event in ipairs({'PLAYER_ENTERING_WORLD','PLAYER_LEAVING_WORLD','ZONE_CHANGED_NEW_AREA',
        'DISPLAY_SIZE_CHANGED','UI_SCALE_CHANGED','LFG_UPDATE','UPDATE_INSTANCE_INFO'}) do events:RegisterEvent(event) end
    updateInstance(true)
end
function F.BossBarCommand(command)
    if not installed then return end
    if command=='preview' then
        if tracker.state then print('ForeverQoL: boss preview is available outside dungeons.') return end
        if preview then preview=false
        else
            local demo=F.NewBossTracker({},function()return 0 end,GetLocale())
            preview=demo:Enter(2998,1,'Excavation Site: Wetlands — Preview',false)
            preview.bosses[2].dead=true;preview.bosses[3].active=true
        end
    elseif command=='off' then ForeverQoLDB.bossBar=false;preview=false
    elseif command=='on' then ForeverQoLDB.bossBar=true
    else print('ForeverQoL: /fql bosses on, off, or preview.');return end
    if preview then ForeverQoLDB.bossBar=true end
    F.RefreshBossBar()
end
