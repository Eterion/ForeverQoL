-- Extract encounter/name/model facts from the installed client-table export.
-- No source addon code, stories, audio, or runtime dependency is copied.
local source=assert(arg[1], 'source addon folder required')
local target=arg[2] or 'addon/ForeverQoL/BossData.lua'
assert(loadfile(source..'/Data/Bosses.lua'))()
assert(loadfile(source..'/Data/Creatures.lua'))()
local F={}
assert(loadfile(target))('ForeverQoL',F)
local ids,areas={},{}
for instance,definition in pairs(F.BossRoster) do ids[#ids+1]=instance areas[instance]=definition.areaID end
table.sort(ids)
local out=assert(io.open(target,'w'))
out:write('-- Generated encounter facts; see docs/boss-bar.md for source and limits.\nlocal _, F = ...\nF.BossRoster = {\n')
local total,missing=0,0
for _,instance in ipairs(ids) do
    local rows=assert(SpokenBosses.maps[instance], 'missing instance '..instance)
    out:write(('    [%d] = {areaID=%d, bosses={\n'):format(instance,areas[instance]))
    for _,row in ipairs(rows) do
        local creature=(SpokenBossCreatures[instance] or {})[row.key] or {}
        out:write(('        {key=%q, name=%q, encounters={'):format(row.key,row[1]))
        for i,id in ipairs(row.ids or {row.id}) do out:write((i>1 and ',' or '')..id) end
        out:write('}')
        for _,field in ipairs({'creature','display'}) do
            if creature[field] and creature[field]>0 then out:write((', %s=%d'):format(field=='creature' and 'npcID' or 'displayID',creature[field])) end
        end
        local locales={}
        for k,v in pairs(row) do if type(k)=='string' and k:match('^[a-z][a-z][A-Z][A-Z]$') and type(v)=='string' then locales[#locales+1]=k end end
        table.sort(locales)
        if #locales>0 then
            out:write(', names={')
            for i,k in ipairs(locales) do out:write(('%s%s=%q'):format(i>1 and ',' or '',k,row[k])) end
            out:write('}')
        end
        out:write('},\n');total=total+1
        if not creature.display then missing=missing+1 end
    end
    out:write('    }},\n')
end
out:write('}\n');out:close()
print(('Exported %d encounters in %d instances; %d portraits await live unit data.'):format(total,#ids,missing))
