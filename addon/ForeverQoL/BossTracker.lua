local _, F = ...

local function plain(value,kind)
    return not (issecretvalue and issecretvalue(value)) and type(value)==kind
end
F.BossValueIsPlain=plain

local function creatureGUID(guid)
    if not plain(guid,'string') then return end
    local kind,server,map,copy,npc=guid:match('^(%a+)%-[^%-]+%-([^%-]+)%-([^%-]+)%-([^%-]+)%-(%d+)%-')
    if kind~='Creature' and kind~='Vehicle' then return end
    return tonumber(npc),tonumber(map),server..':'..map..':'..copy,copy~='0'
end
F.BossCreatureGUID=creatureGUID

function F.NewBossTracker(saved,clock,locale)
    saved.runs=type(saved.runs)=='table' and saved.runs or {}
    for key,run in pairs(saved.runs) do
        if type(run)~='table' or type(run.killed)~='table' or type(run.updated)~='number' then saved.runs[key]=nil end
    end
    local tracker={saved=saved,clock=clock,locale=locale or 'enUS'}
    function tracker:Save()
        local state=self.state
        if not state then return end
        local record={instanceID=state.instanceID,difficulty=state.difficulty,key=state.copyKey,
            killed={},updated=self.clock()}
        for _,row in ipairs(state.bosses) do if row.dead then record.killed[row.key]=true end end
        self.saved.last=record
        if state.copyKey then self.saved.runs[state.copyKey]=record end
        local count,oldest,oldTime=0
        for key,run in pairs(self.saved.runs) do
            count=count+1
            if key~=state.copyKey and (not oldTime or (run.updated or 0)<oldTime) then oldest,oldTime=key,run.updated or 0 end
        end
        if count>8 and oldest then self.saved.runs[oldest]=nil end
    end
    function tracker:Enter(instanceID,difficulty,name,restore)
        local definition=F.BossRoster[instanceID]
        if not definition then self.state=nil return end
        local previous=self.state
        if previous and previous.instanceID==instanceID and previous.difficulty==difficulty then
            previous.name=name return previous
        end
        local state={instanceID=instanceID,difficulty=difficulty,name=name,areaID=definition.areaID,
            bosses={},byEncounter={},byNPC={},byName={},freshKills={},active={}}
        self.state=state
        local last=self.saved.last
        if not (restore and type(last)=='table' and type(last.killed)=='table' and last.instanceID==instanceID and last.difficulty==difficulty
            and type(last.updated)=='number' and self.clock()-last.updated<21600 and self.clock()>=last.updated) then last=nil end
        -- A reload may restore provisionally. The first instance creature GUID
        -- verifies its copy; a different copy discards these restored kills.
        state.restored=last
        for index,boss in ipairs(definition.bosses) do
            local row={key=boss.key,index=index,definition=boss,
                name=(boss.names and boss.names[self.locale]) or boss.name,
                dead=last and last.killed and last.killed[boss.key]==true or false}
            state.bosses[#state.bosses+1]=row
            state.byName[row.name]=row;state.byName[boss.name]=row
            if boss.npcID then state.byNPC[boss.npcID]=row end
            for _,id in ipairs(boss.encounters) do
                state.byEncounter[id]=state.byEncounter[id] or {}
                table.insert(state.byEncounter[id],row)
            end
        end
        return state
    end
    function tracker:Leave()
        self:Save();self.state=nil
    end
    function tracker:BindGUID(guid)
        local state=self.state
        if not state then return end
        local npc,map,key,unique=creatureGUID(guid)
        if map~=state.instanceID or not unique then return npc end
        key=key..':'..tostring(state.difficulty)
        if key==state.copyKey then return npc end
        -- A known-to-known switch means a fresh copy. Provisional kills in a
        -- newly entered copy can be merged once its first creature is visible.
        if state.copyKey then state.freshKills={} end
        local run=self.saved.runs[key]
        if run and (run.instanceID~=state.instanceID or run.difficulty~=state.difficulty
            or self.clock()-(run.updated or 0)>21600) then run=nil end
        for _,row in ipairs(state.bosses) do
            row.dead=(run and run.killed and run.killed[row.key]==true) or state.freshKills[row.key]==true
            row.active=false
        end
        state.active={};state.copyKey=key;state.restored=nil
        self:Save()
        return npc
    end
    function tracker:Kill(row)
        if not row then return false end
        local changed=not row.dead
        row.dead=true;row.active=false;self.state.freshKills[row.key]=true
        if changed then self:Save() end
        return changed
    end
    function tracker:Encounter(id,success,started)
        local state=self.state
        if not state or not plain(id,'number') then return false end
        local rows=state.byEncounter[id]
        if not rows then return false end
        for _,row in ipairs(rows) do
            row.active=started==true and not row.dead
            if success==true then self:Kill(row) end
        end
        return true
    end
    function tracker:Observe(guid,name,dead,details,unit)
        local state=self.state
        if not state then return end
        local _,map=creatureGUID(guid)
        if map~=state.instanceID then return end
        local npc=self:BindGUID(guid)
        local row=state.byNPC[npc] or (plain(name,'string') and state.byName[name])
        if not row then return end
        row.guid=guid;row.unit=plain(unit,'string') and unit or nil
        if plain(details,'table') then
            row.details={level=plain(details.level,'number') and details.level or nil,
                creatureType=plain(details.creatureType,'string') and details.creatureType or nil}
        end
        if npc then state.byNPC[npc]=row end
        if plain(dead,'boolean') and dead then self:Kill(row) end
        return row
    end
    function tracker:DeathGUID(guid)
        local state=self.state
        if not state then return false end
        local npc,map=creatureGUID(guid)
        if map~=state.instanceID then return false end
        self:BindGUID(guid)
        return self:Kill(state.byNPC[npc])
    end
    function tracker:NativeProgress(name,killed,texture)
        local state=self.state;local row=state and plain(name,'string') and state.byName[name]
        if not row then return false end
        if (plain(texture,'number') and texture>0) or plain(texture,'string') then row.texture=texture end
        if (plain(killed,'boolean') and killed) or (plain(killed,'number') and killed==1) then self:Kill(row) end
        return true
    end
    return tracker
end
