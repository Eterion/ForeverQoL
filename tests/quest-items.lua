local root = assert(arg[1])
local F, checks = {}, 0
local function check(value, message) checks = checks + 1; assert(value, message) end
local function load(name) assert(loadfile(root .. '/addon/ForeverQoL/' .. name))('ForeverQoL', F) end
load('QuestItemData.lua')
local generated = F.QuestItemData
local itemCount, questCount, links, missing = 0, 0, 0, 0
for id, item in pairs(generated.items) do
    check(type(id) == 'number' and #item >= 3 and type(item[2]) == 'boolean', 'compact item requires associations and spell flag')
    local last = 0
    for index = 3, #item do
        local quest = item[index]
        check(quest > last, 'associations sorted and deduplicated')
        last = quest
        links = links + 1
        if not generated.quests[quest] then missing = missing + 1 end
    end
    itemCount = itemCount + 1
end
for id, quest in pairs(generated.quests) do
    check(type(id) == 'number' and type(quest[1]) == 'string' and type(quest[2]) == 'boolean', 'compact quest schema')
    questCount = questCount + 1
end
check(itemCount > 3000 and questCount > 3000, 'Forever data coverage must not silently collapse')
check(generated.revision == 'aa1d7e7294596cf50a6fd0946dfae0d969cb9623', 'known source revision')
local completed, active, repeatable, log, timers, guid, info, native, hooks, marker, frameEvent
local function reset()
    completed, active, repeatable, log, timers, hooks = {}, {}, {}, {}, {}, {}
    guid, info, native = 'player-one', {itemID = 100}, {}
    ForeverQoLDB = {}
end
reset()
F.QuestItemData = {items = {
    [100] = {12, false, 1},
    [101] = {12, false, 1, 2},
    [102] = {12, false, 3},
    [103] = {7, false, 1},
    [104] = {12, false, 999},
    [105] = {12, true, 1},
    [106] = {12, false, 1, 4},
}, quests = {
    [1] = {'One quest', false},
    [2] = {'Later quest', false},
    [3] = {'Repeat quest', true},
    [4] = {'Other quest', false},
}}
C_QuestLog = {
    IsQuestFlaggedCompleted = function(id) return completed[id] or false end,
    IsOnQuest = function(id) return active[id] or false end,
    IsRepeatableQuest = function(id) return repeatable[id] or false end,
    GetTitleForQuestID = function(id) return id == 1 and 'Localized quest' or nil end,
    GetNumQuestLogEntries = function() return #log end,
    GetInfo = function(index) return log[index] end,
}
C_Container = {
    GetContainerItemInfo = function() return info end,
    GetContainerItemQuestInfo = function() return native end,
}
C_Item = {GetItemInfoInstant = function() return nil end}
UnitGUID = function() return guid end
C_Timer = {After = function(_, fn) timers[#timers + 1] = fn end}
NUM_TOTAL_EQUIPPED_BAG_SLOTS = 5
CreateFrame = function()
    return { RegisterEvent = function() end, SetScript = function(_, _, fn) frameEvent = fn end }
end
local button = {
    icon = {},
    GetBagID = function() return 0 end, GetID = function() return 1 end,
    CreateTexture = function(_, _, layer, _, sublevel)
        marker = {layer = layer, sublevel = sublevel,
            SetPoint = function(self, ...) self.point = {...} end,
            SetSize = function(self, width, height) self.width, self.height = width, height end,
            SetAtlas = function(self, atlas) self.atlas = atlas; self.texture = nil end,
            SetTexture = function(self, texture) self.texture = texture; self.atlas = nil end,
            Show = function(self) self.shown = true end,
            Hide = function(self) self.shown = false end}
        return marker
    end,
}
C_Texture = {GetAtlasInfo = function() return {} end}
local bagFrame = {IsShown = function() return true end, EnumerateValidItems = function() return ipairs({button}) end}
ContainerFrameUtil_EnumerateContainerFrames = function() return ipairs({bagFrame}) end
ContainerFrame_GenerateFrame = function() end
local tooltip = {lines = {}, SetBagItem = function() end, AddLine = function(self, line) self.lines[#self.lines + 1] = line end,
    Show = function() end}
GameTooltip = tooltip
hooksecurefunc = function(owner, method, fn)
    if type(owner) == 'string' then hooks[owner] = method else hooks[method] = fn end
end
local function drain()
    while #timers > 0 do table.remove(timers, 1)() end
end
load('QuestItems.lua')
local Q = F.QuestItems
local function Changed() Q.OnEvent(nil, 'QUEST_LOG_UPDATE') end
Q.Initialize()
drain()
check(Q.GetStatus(0, 1) == nil, 'unstarted or future quest is not obsolete')
completed[1] = true
Changed()
local status = Q.GetStatus(0, 1)
check(status and not status.removed and Q.GetDetails(status)[1] == 'Completed: Localized quest.', 'completed use names localized quest without quest ID')
Q.RefreshButtons()
check(marker and marker.shown and marker.texture:find('QuestItemCompleted.png', 1, true), 'completed quest uses receive silver check artwork')
check(marker.width == 16 and marker.height == 16 and marker.point[1] == 'CENTER' and marker.point[2] == button.icon
    and marker.point[3] == 'TOPLEFT' and marker.point[4] == 6 and marker.point[5] == -6
    and marker.layer == 'OVERLAY' and marker.sublevel == 7, 'compact marker straddles item-art corner without covering most of the item')
check(status.heading == 'Known quest uses completed', 'completed marker describes quest evidence rather than a sale recommendation')
check(type(hooks.UpdateQuestItem) == 'function' and type(hooks.SetBagItem) == 'function', 'hooks native item refresh and bag tooltip')
hooks.SetBagItem(tooltip, 0, 1)
check(table.concat(tooltip.lines, '\n'):find('All known quests') and table.concat(tooltip.lines, '\n'):find('Completed:'), 'tooltip explains evidence and limited scope')
check(not table.concat(tooltip.lines, '\n'):find('#1'), 'tooltip does not append quest IDs')
active[1] = true
Changed()
check(Q.GetStatus(0, 1) == nil, 'active use overrides completed history')
hooks.UpdateQuestItem(button)
check(not marker.shown, 'active quest clears marker on native refresh')
active[1] = nil
Changed()
info.itemID = 101
check(Q.GetStatus(0, 1) == nil, 'shared item kept for unfinished followup')
completed[2] = true
Changed()
check(Q.GetStatus(0, 1) ~= nil, 'shared item marked only when all known uses complete')
info.itemID = 102; completed[3] = true
check(Q.GetStatus(0, 1) == nil, 'source repeatable flag prevents obsolete marker')
info.itemID = 100; repeatable[1] = true
Changed()
check(Q.GetStatus(0, 1) == nil, 'client repeatability protects item')
repeatable[1] = nil
Changed()
info.itemID = 103
check(Q.GetStatus(0, 1) == nil, 'ordinary crafting material not treated as obsolete quest item')
info.itemID = 104
check(Q.GetStatus(0, 1) == nil, 'missing quest metadata stays uncertain')
info.itemID = 105
check(Q.GetStatus(0, 1) == nil, 'spell-learning item protected')
info.itemID = 100; native = {isActive = true}
check(Q.GetStatus(0, 1) == nil, 'client active use protects unknown relationships')
native = {isQuestItem = true}
check(Q.GetStatus(0, 1) ~= nil, 'generic quest-item flag is not mistaken for an active use')
native = {questID = 999}
check(Q.GetStatus(0, 1) == nil, 'extra native quest relation cannot be ignored')
native = {}
check(Q.GetStatus(6, 1) == nil and Q.GetStatus(-1, 1) == nil, 'only equipped bags receive markers')
info = nil
Q.UpdateButton(button)
check(not marker.shown, 'empty recycled slot clears marker')
info = {itemID = 9999}
check(Q.GetStatus(0, 1) == nil, 'unknown item never guessed obsolete')
info.itemID = 100; completed[1] = nil
Q.OnEvent(nil, 'QUEST_REMOVED', 1)
drain()
status = Q.GetStatus(0, 1)
check(status and status.removed and Q.GetDetails(status)[1]:find('Removed from log:'), 'explicit removal records removed quest with reason')
Q.RefreshButtons()
check(marker.texture:find('QuestItemUncertain.png', 1, true) and marker.shown, 'removed use receives amber question-mark artwork')
check(status.heading == 'Quest use uncertain' and status.explanation:find('may be needed again', 1, true),
    'uncertain marker explicitly explains that the quest item may still be needed')
C_Texture.GetAtlasInfo = function() error('marker must not depend on atlas availability') end
button.ForeverQoLQuestMarkerKind = nil
Q.UpdateButton(button)
check(marker.shown and marker.texture:find('QuestItemUncertain.png', 1, true), 'uncertain artwork works without native atlas support or Dialogue UI')
completed[1] = true
Changed()
Q.UpdateButton(button)
check(marker.shown and marker.texture:find('QuestItemCompleted.png', 1, true), 'uncertain-to-completed transition replaces the marker texture')
completed[1] = nil
C_Texture.GetAtlasInfo = function() return {} end
Q.OnEvent(nil, 'QUEST_ACCEPTED', 1)
drain()
check(Q.GetStatus(0, 1) == nil, 'accepting again clears removed state')
log = {{questID = 1}}
Q.ReadQuestLog()
log = {}
Q.ReadQuestLog()
check(Q.GetStatus(0, 1) == nil, 'collapsed or incomplete log never proves abandonment')
Q.OnEvent(nil, 'QUEST_REMOVED', 1, true)
drain()
check(Q.GetStatus(0, 1) == nil, 'ending quest replay is not treated as abandonment')
Q.OnEvent(nil, 'QUEST_REMOVED', 1)
Q.OnEvent(nil, 'QUEST_TURNED_IN', 1)
drain()
check(Q.GetStatus(0, 1) and not Q.GetStatus(0, 1).removed, 'turn-in event resolves removal race before history refresh')
Q.turnedIn[1] = nil
Q.OnEvent(nil, 'QUEST_REMOVED', 1)
guid = 'player-two'; Q.Initialize(); drain()
check(Q.GetStatus(0, 1) == nil, 'abandonment state isolated per character')
guid = 'player-one'; Q.Initialize(); drain()
check(Q.GetStatus(0, 1).removed, 'abandonment survives character state reload')
info.itemID = 106
check(Q.GetStatus(0, 1) == nil, 'removed use cannot hide another future use')
local count = #timers
Q.ScheduleRefresh(); Q.ScheduleRefresh(); Q.ScheduleRefresh()
check(#timers == count + 1, 'event storms coalesce into one refresh')
drain()
-- Count native work after cache invalidation, including deferred detail text.
local originalCompleted, originalTitle = C_QuestLog.IsQuestFlaggedCompleted, C_QuestLog.GetTitleForQuestID
local questCalls, titleCalls, logScans, iconWrites = 0, 0, 0, 0
C_QuestLog.IsQuestFlaggedCompleted = function(id) questCalls = questCalls + 1; return originalCompleted(id) end
C_QuestLog.GetTitleForQuestID = function(id) titleCalls = titleCalls + 1; return originalTitle(id) end
C_QuestLog.GetNumQuestLogEntries = function() logScans = logScans + 1; return #log end
local originalSetTexture = marker.SetTexture
marker.SetTexture = function(self, texture) iconWrites = iconWrites + 1; originalSetTexture(self, texture) end
info.itemID, completed[1], native = 100, true, {}
Q.Invalidate()
local cachedStatus = Q.GetStatus(0, 1)
local consistent = true
for _ = 1, 100 do if Q.GetStatus(0, 1) ~= cachedStatus then consistent = false end end
check(consistent, 'unchanged item reuses evaluated status')
check(questCalls == 1 and titleCalls == 0 and cachedStatus.details == nil, 'repeated marker lookups query completion once and build no tooltip text')
Q.GetDetails(cachedStatus); Q.GetDetails(cachedStatus)
check(titleCalls == 1, 'tooltip detail names are resolved once per status')
button.ForeverQoLQuestMarkerKind = nil
Q.UpdateButton(button)
Q.UpdateButton(button)
check(iconWrites == 1, 'unchanged marker avoids repeated texture writes')
Q.ScheduleRefresh(); drain()
check(logScans == 0, 'bag-only refresh does not scan quest log')
Q.OnEvent(nil, 'QUEST_LOG_UPDATE'); Q.OnEvent(nil, 'QUEST_LOG_UPDATE'); drain()
check(logScans == 1, 'quest event burst triggers one quest-log scan')
local lastStatus = Q.GetStatus(0, 1)
Q.OnEvent(nil, 'BAG_UPDATE_DELAYED'); drain()
check(Q.GetStatus(0, 1) ~= lastStatus, 'bag change releases prior item cache')
lastStatus = Q.GetStatus(0, 1)
Q.OnEvent(nil, 'ITEM_DATA_LOAD_RESULT', 9999, true)
check(#timers == 0 and Q.GetStatus(0, 1) == lastStatus, 'unrelated item loads do not schedule scans or clear cache')
Q.OnEvent(nil, 'QUEST_DATA_LOAD_RESULT', 1, true)
check(Q.GetStatus(0, 1) ~= lastStatus, 'loaded quest data invalidates cached details')
drain()
completed[1], active[1] = false, true
Q.OnEvent(nil, 'QUEST_ACCEPTED', 1)
check(Q.GetStatus(0, 1) == nil, 'acceptance invalidates cache immediately before deferred refresh')
drain()
active[1] = false
Q.OnEvent(nil, 'QUEST_REMOVED', 1)
check(Q.GetStatus(0, 1).removed, 'removal invalidates cache immediately')
drain()
Q.OnEvent(nil, 'QUEST_TURNED_IN', 1)
check(not Q.GetStatus(0, 1).removed, 'turn-in invalidates removed status immediately')
drain()
check(type(frameEvent) == 'function', 'module registers event dispatcher')
print(string.format('Passed %d quest-item checks (%d generated items, %d quests, %d links, %d unresolved links kept conservative).', checks, itemCount, questCount, links, missing))
