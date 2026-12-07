local root=assert(arg[1], 'repository root required')
local F,checks={},0
local function check(value,message)
    assert(value,message);checks=checks+1
end
local function loadAddon(name)
    assert(loadfile(root..'/addon/ForeverQoL/'..name))('ForeverQoL',F)
end
    loadAddon('BossData.lua');loadAddon('BossTracker.lua')
    local realRoster=F.BossRoster
    local count,instances=0,0
    for _,roster in pairs(realRoster) do
        check(roster and #roster.bosses>0,'every mapped dungeon has an encounter roster')
        instances=instances+1
        local keys={}
        for _,boss in ipairs(roster.bosses) do
            check(type(boss.name)=='string' and not keys[boss.key],'boss roster names and keys are usable and unique per instance')
            check(#boss.encounters>0,'every roster entry can match native encounter events')
            keys[boss.key]=true;count=count+1
        end
    end
    check(instances==28 and count==240,'roster covers all 28 current dungeons and 240 encounter entries')
    F.BossRoster={[9001]={areaID=123,bosses={
        {key='alpha',name='Alpha',npcID=11,displayID=21,encounters={101},names={frFR='Alphé'}},
        {key='beta',name='Beta',npcID=12,displayID=22,encounters={102,103}},
        {key='gamma',name='Gamma',npcID=13,encounters={103}},
        {key='delta',name='Delta',encounters={104}},
    }}}
    local now=1000
    local saved={runs={bad=4,broken={}}}
    local function new()return F.NewBossTracker(saved,function()return now end,'frFR')end
    local function guid(npc,copy,map)return ('Creature-0-42-%d-%d-%d-000001'):format(map or 9001,copy or 600,npc or 999)end
    local t=new()
    check(not saved.runs.bad and not saved.runs.broken,'invalid saved cache records are discarded')
    check(t:Enter(9999,1,'Unknown',false)==nil,'unmapped instances do not invent rosters')
    local s=t:Enter(9001,1,'Test dungeon',false)
    check(#s.bosses==4 and s.bosses[1].name=='Alphé','roster exists before targeting a boss and uses localized names')
    t:BindGUID(guid());t:Encounter(101,false,true)
    check(s.bosses[1].active and not s.bosses[1].dead,'starting an encounter highlights it without a kill')
    t:Encounter(101,false,false)
    check(not s.bosses[1].active and not s.bosses[1].dead,'a failed encounter never marks the boss dead')
    t:Encounter(101,true,false)
    check(s.bosses[1].dead and saved.last.killed.alpha,'confirmed kills persist in the character run cache')
    t:Encounter(103,true,false)
    check(s.bosses[2].dead and s.bosses[3].dead,'shared encounter aliases complete each participant')
    check(not t:DeathGUID(guid(999)) and not s.bosses[4].dead,'trash deaths are ignored')
    check(not t:DeathGUID(guid(11,600,9002)),'deaths in another instance are ignored')
    check(not t:DeathGUID('Pet-0-42-9001-600-11-01'),'pets do not masquerade as creature bosses')
    local delta=t:Observe(guid(44),'Delta',false,{level=31,creatureType='Beast'},'target')
    check(delta==s.bosses[4] and delta.details.level==31,'name matching can discover a boss whose creature data was missing')
    check(t:DeathGUID(guid(44)) and s.bosses[4].dead,'a discovered creature ID supports an ordinary combat-log death')
    t:BindGUID(guid(999,700))
    check(not s.bosses[1].dead and not s.bosses[4].dead,'a new instance copy clears kills even with the same map ID')
    t:BindGUID(guid(999,600))
    check(s.bosses[1].dead and s.bosses[4].dead,'returning to the same copy restores its kills')
    t:Leave()
    t=new();s=t:Enter(9001,1,'Test dungeon',true)
    check(s.bosses[1].dead,'reload provisionally restores the same instance run')
    t:BindGUID(guid(999,800))
    check(not s.bosses[1].dead,'creature identity rejects stale reload kills from another copy')
    t:Encounter(102,true,false);t:Leave()
    t=new();s=t:Enter(9001,1,'Test dungeon',false)
    check(not s.bosses[2].dead,'a normal zone entry never blindly restores the last visited run')
    t:Encounter(101,true,false);t:BindGUID(guid(999,900))
    check(s.bosses[1].dead and not s.bosses[2].dead,'kills observed before copy discovery survive binding without stale kills')
    t:NativeProgress('Alphé',false,1234)
    check(s.bosses[1].dead and s.bosses[1].texture==1234,'native portrait metadata does not undo an observed kill')
    t:NativeProgress('Beta',1)
    check(s.bosses[2].dead,'native positive progress accepts the client 1/nil convention')
    for copy=1000,1010 do now=now+1;t:BindGUID(guid(999,copy)) end
    local n=0 for _ in pairs(saved.runs) do n=n+1 end
    check(n<=8 and saved.runs[s.copyKey],'run history is bounded and retains the current copy')
    t:Encounter(101,true,false);t:Leave();now=now+21601
    t=new();s=t:Enter(9001,1,'Test dungeon',true);t:BindGUID(guid(999,1010))
    check(not s.bosses[1].dead,'expired run records are not resurrected')
    F.BossRoster=realRoster

    -- Exercise the real event adapter and visual states without a WoW renderer.
    local globals={'CreateFrame','UIParent','C_Timer','GetInstanceInfo','GetServerTime','GetLocale','UnitGUID','UnitName',
        'UnitIsDeadOrGhost','UnitLevel','UnitCreatureType','SetPortraitTexture','SetPortraitTextureFromCreatureDisplayID',
        'C_Texture','C_LFGInfo','GetLFGDungeonEncounterInfo','GetLFGDungeonNumEncounters','IsInLFGDungeon','GetPartyLFGID',
        'CombatLogGetCurrentEventInfo','ForeverQoLBossState','ForeverQoLDB'}
    local previous={} for _,name in ipairs(globals) do previous[name]=_G[name] end
    local frames,named,timers={},{},{}
    local function object()
        local o={shown=false,scripts={},textures={},children={},events={}}
        function o:SetSize(w,h) self.width,self.height=w,h end
        function o:SetPoint(...) self.point={...} end
        function o:ClearAllPoints() self.point=nil end
        function o:SetAllPoints() end
        function o:SetTexture(file)self.file=file end
        function o:SetVertexColor(...)self.color={...} end
        function o:SetDesaturated(v)self.desaturated=v end
        function o:SetAtlas(a)self.atlas=a end
        function o:AddMaskTexture()end
        function o:SetText(t)self.text=t end
        function o:SetTextColor()end
        function o:SetShadowColor()end
        function o:SetShadowOffset()end
        function o:SetFrameStrata(s)self.strata=s end
        function o:SetClampedToScreen()end
        function o:EnableMouse()end
        function o:SetBackdrop()end
        function o:SetBackdropColor()end
        function o:SetBackdropBorderColor()end
        function o:SetScript(e,fn)self.scripts[e]=fn end
        function o:RegisterEvent(e)
            assert(e~='COMBAT_LOG_EVENT_UNFILTERED','combat-log registration is forbidden by the client')
            self.events[e]=true
        end
        function o:UnregisterEvent(e)
            assert(e~='COMBAT_LOG_EVENT_UNFILTERED','combat-log unregistration is forbidden by the client')
            self.events[e]=nil
        end
        function o:Show()self.shown=true end
        function o:Hide()self.shown=false end
        function o:SetShown(v)self.shown=v end
        function o:IsShown()return self.shown end
        function o:SetOwner(owner)self.owner=owner;self.lines={} end
        function o:IsOwned(owner)return self.owner==owner end
        function o:AddLine(text)table.insert(self.lines,text)end
        function o:CreateTexture()local t=object();table.insert(self.textures,t);return t end
        function o:CreateMaskTexture()return object()end
        function o:CreateFontString()return object()end
        return o
    end
    CreateFrame=function(kind,name,parent)
        local f=object();f.kind=kind
        table.insert(frames,f);if name then named[name]=f end
        if parent and parent.children then table.insert(parent.children,f)end
        return f
    end
    UIParent={GetWidth=function()return 1920 end}
    C_Timer={After=function(_,fn)table.insert(timers,fn)end}
    local function flush()while #timers>0 do table.remove(timers,1)() end end
    local kind,instance,copy='none',0,10
    local units={}
    GetInstanceInfo=function()return 'Excavation Site: Wetlands',kind,1,nil,nil,nil,nil,instance end
    GetServerTime=function()return 2000 end;GetLocale=function()return 'enUS'end
    UnitGUID=function(u)return units[u]and units[u].guid end
    UnitName=function(u)return units[u]and units[u].name end
    UnitLevel=function()return 28 end;UnitCreatureType=function()return 'Beast'end
    UnitIsDeadOrGhost=function(u)return units[u]and units[u].dead or false end
    SetPortraitTextureFromCreatureDisplayID=function(texture,id)texture.displayID=id end
    SetPortraitTexture=function(texture,u)texture.unit=u end
    C_Texture={GetAtlasInfo=function()return {}end}
    C_LFGInfo=nil;GetLFGDungeonEncounterInfo=nil;ForeverQoLBossState={}
    ForeverQoLDB={}
    loadAddon('BossBar.lua');F.InstallBossBar();flush()
    local bar=named.ForeverQoLBossBar;local eventFrame=frames[3]
    local function event(e,...)eventFrame.scripts.OnEvent(eventFrame,e,...);flush()end
    check(not bar.shown and not eventFrame.events.COMBAT_LOG_EVENT_UNFILTERED,'bar and combat-log listener stay off outside a dungeon')
    F.BossBarCommand('preview')
    check(bar.shown and #bar.children==4 and bar.children[2].textures[4].desaturated,'preview displays a muted defeated portrait without entering an instance')
    check(next(ForeverQoLBossState.runs)==nil,'preview never writes run completion')
    kind,instance='party',2998
    event('PLAYER_ENTERING_WORLD',false,false)
    check(bar.shown and eventFrame.events.BOSS_KILL,'supported dungeon entry activates the real boss bar')
    local previousSecret=issecretvalue
    local secretGUID='Creature-0-42-2998-10-260325-01'
    local secretValue=setmetatable({},{__tostring=function()error('secret formatted')end})
    issecretvalue=function(value)return rawequal(value,secretGUID) or rawequal(value,secretValue)end
    units.target={guid=secretGUID,name='Shadetooth',dead=true}
    event('PLAYER_TARGET_CHANGED')
    check(not bar.children[2].textures[4].desaturated,'secret GUIDs are skipped without parsing or inventing kills')
    units.target=nil
    local safeGUID='Creature-0-42-2998-10-260325-02'
    local testTracker=F.NewBossTracker({},function()return 2000 end,'enUS')
    local safeState=testTracker:Enter(2998,1,'Dungeon',false)
    local observed=testTracker:Observe(safeGUID,secretValue,secretValue,{level=secretValue,creatureType=secretValue},'target')
    check(observed and not observed.dead and observed.details.level==nil and observed.details.creatureType==nil,
        'secret names, death flags and tooltip details cannot leak or mark a readable boss dead')
    check(not testTracker:NativeProgress(secretValue,true,secretValue),'secret native progress names are ignored')
    local secretName='Saltspine'
    issecretvalue=function(value)return rawequal(value,secretName) or rawequal(value,secretValue)end
    check(not testTracker:NativeProgress(secretName,true,98) and not safeState.bosses[1].dead,
        'secret strings that match a known boss cannot restore completion')
    issecretvalue=previousSecret
    event('ENCOUNTER_END',3480,'Saltspine',1,5,0)
    check(not bar.children[1].textures[4].desaturated,'a Forever encounter-end success zero does not invent a kill')
    event('BOSS_KILL',3480,'Saltspine')
    check(bar.children[1].textures[4].desaturated and bar.children[1].textures[6].shown,'confirmed kill mutes the portrait and shows its skull')
    check(bar.title.text:find('1 / 4',1,true),'header count follows defeated encounters')
    units.target={guid='Creature-0-42-2998-'..copy..'-260325-01',name='Shadetooth'}
    event('PLAYER_TARGET_CHANGED')
    check(bar.children[1].textures[4].desaturated,'first visible instance creature retains kills observed in this run')
    copy=11;units.target.guid='Creature-0-42-2998-'..copy..'-260325-01'
    event('PLAYER_TARGET_CHANGED')
    check(not bar.children[1].textures[4].desaturated,'fresh copy removes previous skulls from the actual UI')
    C_LFGInfo={GetAllEntriesForCategory=function()return {10,20}end,
        GetDungeonInfo=function()return {name='Excavation Site: Wetlands'}end}
    GetPartyLFGID=function()return 10 end;IsInLFGDungeon=function()return true end
    GetLFGDungeonNumEncounters=function()return 1 end
    local nativeKilled=false
    GetLFGDungeonEncounterInfo=function(id)
        if id==20 then return 'Shadetooth',99,true end
        return 'Saltspine',98,nativeKilled
    end
    event('LFG_UPDATE')
    check(not bar.children[2].textures[4].desaturated,'cached progress from another matching-name LFG entry cannot kill this run\'s boss')
    nativeKilled=1;event('LFG_UPDATE')
    check(bar.children[1].textures[4].desaturated,'the current LFG party can restore native boss completion')
    bar.children[2].scripts.OnEnter(bar.children[2])
    check(named.ForeverQoLBossTooltip.text=='Shadetooth' and #named.ForeverQoLBossTooltip.lines>2,'hover shows the boss name and basic encounter information')
    F.BossBarCommand('off');check(not bar.shown,'boss bar can be hidden independently of quest filters')
    F.BossBarCommand('on');check(bar.shown,'boss bar can be shown again in the current instance')
    local cols=F.BossBarLayout(20,800)
    check(cols<20,'long rosters wrap on narrow screens instead of hiding encounters')
    kind,instance='none',0;event('ZONE_CHANGED_NEW_AREA')
    check(not bar.shown and not eventFrame.events.COMBAT_LOG_EVENT_UNFILTERED,'leaving the dungeon hides the bar and drops combat-log work')
    for _,name in ipairs(globals) do _G[name]=previous[name]end
print(('Passed %d dungeon boss-bar checks.'):format(checks))
