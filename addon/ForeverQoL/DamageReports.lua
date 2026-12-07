local addonName, F = ...
local R = {}
F.DamageReports = R
local hooked, dialog
local MAX_ROWS, MAX_BYTES = 40, 240
local function Plain(value, kind)
    return not (issecretvalue and issecretvalue(value)) and type(value) == kind
end
local function Number(value)
    return Plain(value, 'number') and value == value and value >= 0 and value < math.huge
end
local function Text(value, limit)
    if not Plain(value, 'string') then return nil end
    value = value:gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', ''):gsub('[%c|]', ' ')
    limit = limit or 100
    if #value > limit then
        local byte = value:byte(limit + 1)
        while byte and byte >= 128 and byte < 192 do limit = limit - 1; byte = value:byte(limit + 1) end
        value = value:sub(1, limit)
    end
    return value
end
local function Amount(value)
    if value >= 1000000 then return ('%.2fm'):format(value / 1000000) end
    if value >= 1000 then return ('%.1fk'):format(value / 1000) end
    return ('%.0f'):format(value)
end
local function Blocked()
    if InCombatLockdown() then return 'Reports are available after combat.' end
    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then
        return 'Chat reporting is currently restricted by the game.'
    end
    if C_RestrictedActions and Enum.AddOnRestrictionType and
        C_RestrictedActions.IsAddOnRestrictionActive(Enum.AddOnRestrictionType.Chat) then
        return 'Chat reporting is currently restricted by the game.'
    end
end

function R.GetMembers()
    local members = {}
    local raid = IsInRaid()
    local count = raid and GetNumGroupMembers() or GetNumSubgroupMembers()
    for index = 1, count do
        local unit = (raid and 'raid' or 'party') .. index
        local self, connected = UnitIsUnit(unit, 'player'), UnitIsConnected(unit)
        if Plain(self, 'boolean') and not self and Plain(connected, 'boolean') and connected then
            local name, realm = UnitFullName(unit)
            local cleanName = Text(name)
            local cleanRealm = Plain(realm, 'nil') and '' or Text(realm)
            if cleanName and cleanName ~= '' and cleanRealm then
                local full = cleanName .. (cleanRealm ~= '' and ('-' .. cleanRealm) or '')
                members[#members + 1] = {name=full}
            end
        end
    end
    table.sort(members, function(a, b) return a.name < b.name end)
    return members
end
local function GroupKey()
    local names = {}
    for _, member in ipairs(R.GetMembers()) do names[#names + 1] = member.name end
    return table.concat(names, ';')
end
local function Destination(channel, target)
    if channel == 'SAY' then return true end
    if channel == 'GUILD' then return IsInGuild() end
    if channel == 'PARTY' then return IsInGroup() and not IsInRaid() end
    if channel == 'RAID' then return IsInRaid() end
    if channel == 'INSTANCE_CHAT' then return IsInGroup(LE_PARTY_CATEGORY_INSTANCE) end
    if channel == 'WHISPER' then
        for _, member in ipairs(R.GetMembers()) do if member.name == target then return true end end
    end
    return false
end

local function Build(window, count)
    local reason = Blocked()
    if reason then return nil, reason end
    if not C_DamageMeter or not window or window:IsEditing() then return nil, 'No combat data in Edit Mode.' end
    local meterType, sessionType, sessionID = window:GetDamageMeterType(), window:GetSessionType(), window:GetSessionID()
    if not Number(meterType) or (sessionType ~= nil and not Number(sessionType)) or
        (sessionID ~= nil and not Number(sessionID)) then return nil, 'Meter selection is unavailable.' end
    -- Snapshot the provider already bound to this window. A separate session
    -- query can disagree with the rows currently painted during history changes.
    local scrollBox = window:GetScrollBox()
    local provider = scrollBox and scrollBox:GetDataProvider()
    if not provider then
        return nil, 'Meter data is unavailable or restricted. Try again after combat.'
    end
    count = Number(count) and math.min(MAX_ROWS, math.max(1, math.floor(count))) or 5
    local sources = {}
    for index, source in provider:EnumerateEntireRange() do
        if index > count then break end
        if not Plain(source, 'table') or not Text(source.name) or not Number(source.totalAmount) or
            not (Plain(source.amountPerSecond, 'nil') or Number(source.amountPerSecond)) then
            return nil, 'Meter names or numbers are restricted. Try again after combat.'
        end
        sources[index] = {name=source.name, totalAmount=source.totalAmount, amountPerSecond=source.amountPerSecond}
    end
    local consistent = true
    scrollBox:ForEachFrame(function(frame)
        if not Number(frame.index) then consistent = false; return end
        local source = sources[frame.index]
        if source and (not Plain(frame.sourceName, 'string') or not Number(frame.value) or
            not (Plain(frame.valuePerSecond, 'nil') or Number(frame.valuePerSecond))) then
            consistent = false
        elseif source and (source.name ~= frame.sourceName or source.totalAmount ~= frame.value or
            source.amountPerSecond ~= frame.valuePerSecond) then
            consistent = false
        end
    end)
    if not consistent then return nil, 'The meter rows are still updating. Reselect the fight and try again.' end
    local suffix = ({
        [Enum.DamageMeterType.DamageDone]='DAMAGE_DONE', [Enum.DamageMeterType.Dps]='DPS',
        [Enum.DamageMeterType.HealingDone]='HEALING_DONE', [Enum.DamageMeterType.Hps]='HPS',
        [Enum.DamageMeterType.Absorbs]='ABSORBS', [Enum.DamageMeterType.Interrupts]='INTERRUPTS',
        [Enum.DamageMeterType.Dispels]='DISPELS', [Enum.DamageMeterType.DamageTaken]='DAMAGE_TAKEN',
        [Enum.DamageMeterType.AvoidableDamageTaken]='AVOIDABLE_DAMAGE_TAKEN',
        [Enum.DamageMeterType.Deaths]='DEATHS', [Enum.DamageMeterType.EnemyDamageTaken]='ENEMY_DAMAGE_TAKEN',
    })[meterType]
    if not suffix then return nil, 'That meter statistic is not supported.' end
    local label = Text(_G['DAMAGE_METER_TYPE_' .. suffix]) or suffix:gsub('_', ' ')
    local segment = sessionType == Enum.DamageMeterSessionType.Overall and 'Overall' or 'Current fight'
    if sessionType == Enum.DamageMeterSessionType.Expired then segment = 'Last fight' end
    local duration
    if sessionType == nil and sessionID ~= nil then
        segment = 'Fight ' .. sessionID
        for _, available in ipairs(C_DamageMeter.GetAvailableCombatSessions()) do
            if Plain(available, 'table') and Number(available.sessionID) and available.sessionID == sessionID then
                segment = Text(available.name, 100) or segment
                duration = available.durationSeconds
                break
            end
        end
    end
    local timer = window:GetSessionTimerFontString()
    local timerText = timer and Text(timer:GetText())
    local clock = timerText and timerText:match('^%s*%[%s*([%d:]+)%s*%]%s*$')
    local timing = clock and (' (' .. clock:gsub('^0+(%d+:)', '%1') .. ')') or
        (Number(duration) and (' (%d:%02d)'):format(math.floor(duration / 60), math.floor(duration % 60)) or '')
    local lines = {Text(('[ForeverQoL] %s - %s%s'):format(label, segment, timing), MAX_BYTES)}
    local perSecond = meterType == Enum.DamageMeterType.Dps or meterType == Enum.DamageMeterType.Hps
    local healing = meterType == Enum.DamageMeterType.HealingDone or meterType == Enum.DamageMeterType.Hps or meterType == Enum.DamageMeterType.Absorbs
    local counts = meterType == Enum.DamageMeterType.Interrupts or meterType == Enum.DamageMeterType.Dispels or meterType == Enum.DamageMeterType.Deaths
    -- Preserve the order in Blizzard's bound provider; never sort secrets.
    for index, source in ipairs(sources) do
        if not Plain(source, 'table') or not Text(source.name) or not Number(source.totalAmount) or
            (perSecond and not Number(source.amountPerSecond)) then
            return nil, 'Meter names or numbers are restricted. Try again after combat.'
        end
        local value = perSecond and source.amountPerSecond or source.totalAmount
        local suffix = perSecond and (healing and ' HPS' or ' DPS') or ''
        local detail = ''
        if not perSecond and not counts and Number(source.amountPerSecond) then
            detail = (' (%s %s)'):format(Amount(source.amountPerSecond), healing and 'HPS' or 'DPS')
        end
        local formatted = counts and ('%.0f'):format(value) or Amount(value)
        lines[#lines + 1] = Text(('%d. %s - %s%s%s'):format(index, Text(source.name), formatted, suffix, detail), MAX_BYTES)
    end
    if #lines == 1 then return nil, 'The selected meter has no entries to report.' end
    return lines
end
function R.BuildReport(window, count)
    local ok, lines, reason = pcall(Build, window, count)
    if not ok then return nil, 'The selected meter data could not be read.' end
    return lines, reason
end

local function Status(message)
    if dialog and dialog:IsShown() then dialog.Status:SetText(message) end
end
function R.Cancel(message)
    R.active = nil
    if message then
        Status(message)
        if dialog then dialog.Send:Disable() end
    end
end
local function ValidJob(job)
    local reason = Blocked()
    if reason then return nil, reason end
    if not Destination(job.channel, job.target) then return nil, 'That chat destination is no longer available.' end
    if job.groupKey and job.groupKey ~= GroupKey() then return nil, 'The group changed. Reopen the report.' end
    return true
end
local function Dispatch(job)
    local ok, reason = ValidJob(job)
    if not ok then R.Cancel(reason); return false end
    R.dispatching = job
    local sent = pcall(C_ChatInfo.SendChatMessage, job.lines[job.index], job.channel, nil, job.target)
    R.dispatching = nil
    if not sent or job.failed then
        job.failed = true
        R.Cancel('Chat report stopped: the game blocked sending. You can copy the preview.')
        return false
    end
    job.index = job.index + 1
    Status(('Submitted %d of %d lines.'):format(job.index - 1, #job.lines))
    return true
end
function R.Start(lines, channel, target)
    if R.active then return nil, 'A report is already being sent.' end
    if not C_ChatInfo or not C_ChatInfo.SendChatMessage then return nil, 'Chat sending is unavailable.' end
    if not Plain(lines, 'table') or #lines < 2 or #lines > MAX_ROWS + 1 then return nil, 'Invalid report.' end
    local snapshot = {}
    for _, line in ipairs(lines) do
        if not Plain(line, 'string') or #line > MAX_BYTES or line:find('[\r\n|]') then return nil, 'Invalid report text.' end
        snapshot[#snapshot + 1] = line
    end
    local job = {lines=snapshot, channel=channel, target=target, index=1}
    if channel == 'PARTY' or channel == 'RAID' or channel == 'INSTANCE_CHAT' or channel == 'WHISPER' then job.groupKey = GroupKey() end
    local ok, reason = ValidJob(job)
    if not ok then return nil, reason end
    if channel == 'SAY' then return nil, 'Say sends one line per click from the preview.' end
    R.active = job
    if dialog then dialog.Send:Disable() end
    local function Next()
        if R.active ~= job then return end
        if not Dispatch(job) then return end
        -- Yield between lines so cancellation/restrictions can still stop the
        -- report, without adding a visible pause to every chat message.
        if job.index > #job.lines then R.active = nil else C_Timer.After(0, Next) end
    end
    Next()
    return not job.failed
end

function R.Open(window, channel, target)
    local lines, reason = R.BuildReport(window, R.rows)
    if not lines then F.Print(reason); return end
    if R.active then F.Print('Stop the current report before opening another.'); return end
    if not dialog then
        dialog = CreateFrame('Frame', 'ForeverQoLDamageReportPreview', UIParent, 'BasicFrameTemplateWithInset')
        dialog:SetSize(460, 360); dialog:SetPoint('CENTER'); dialog:SetFrameStrata('DIALOG')
        dialog.TitleText:SetText('Damage meter report')
        local scroll = CreateFrame('ScrollFrame', nil, dialog, 'UIPanelScrollFrameTemplate')
        scroll:SetPoint('TOPLEFT', 16, -38); scroll:SetPoint('BOTTOMRIGHT', -34, 82)
        local edit = CreateFrame('EditBox', nil, scroll)
        edit:SetMultiLine(true); edit:SetAutoFocus(false); edit:SetFontObject(ChatFontNormal); edit:SetWidth(402)
        edit:SetScript('OnTextChanged', function(self, userInput)
            if userInput then self:SetText(dialog.previewText); self:HighlightText(); return end
            self:SetHeight(math.max(210, self:GetNumLines() * 22))
            scroll:UpdateScrollChildRect()
        end)
        edit:SetScript('OnEscapePressed', function() dialog:Hide() end)
        scroll:SetScrollChild(edit); dialog.Edit = edit
        dialog.Status = dialog:CreateFontString(nil, 'OVERLAY', 'GameFontHighlightSmall')
        dialog.Status:SetPoint('BOTTOMLEFT', 16, 46); dialog.Status:SetPoint('BOTTOMRIGHT', -16, 46); dialog.Status:SetHeight(30)
        local send = CreateFrame('Button', nil, dialog, 'UIPanelButtonTemplate')
        send:SetSize(190, 24); send:SetPoint('BOTTOMLEFT', 16, 14); dialog.Send = send
        local stop = CreateFrame('Button', nil, dialog, 'UIPanelButtonTemplate')
        stop:SetSize(100, 24); stop:SetPoint('BOTTOMRIGHT', -16, 14); stop:SetText('Stop')
        stop:SetScript('OnClick', function() R.Cancel('Report stopped.'); dialog.manual = nil end)
        dialog:SetScript('OnHide', function() R.Cancel(); dialog.manual = nil; dialog.Edit:ClearFocus() end)
        send:SetScript('OnClick', function()
            if dialog.channel == 'SAY' then
                if not dialog.manual then dialog.manual = {lines=dialog.lines, channel='SAY', index=1} end
                local job = dialog.manual
                if job.failed or job.index > #job.lines then return end
                if job.nextAt and GetTime() < job.nextAt then Status('Wait a moment before sending the next line.'); return end
                if Dispatch(job) then job.nextAt = GetTime() + 0.8 end
                dialog.Send:SetText(job.index > #job.lines and 'Report submitted' or ('Send line %d to Say'):format(job.index))
                if job.failed or job.index > #job.lines then dialog.Send:Disable() end
            else
                local ok, message = R.Start(dialog.lines, dialog.channel, dialog.target)
                if not ok and message then Status(message) end
            end
        end)
    end
    dialog.lines, dialog.channel, dialog.target, dialog.manual = lines, channel, target, nil
    dialog.previewText = table.concat(lines, '\n')
    dialog.Edit:SetText(dialog.previewText)
    dialog.Send:SetText(channel == 'SAY' and 'Send next line to Say' or 'Send report')
    dialog.Send:SetEnabled(channel ~= nil)
    dialog:Show()
    Status(channel == 'SAY' and 'Say: one line per click. Ctrl+C copies the preview.' or
        (channel and ('Destination: ' .. (target or channel) .. '. Ctrl+C copies the preview.') or 'Preview only. Ctrl+C copies the report.'))
    dialog.Edit:SetFocus(); dialog.Edit:HighlightText()
end

local function ChatColor(description, channel)
    description:AddInitializer(function(frame)
        local color = ChatTypeInfo and ChatTypeInfo[channel]
        if color and frame.fontString then
            -- Native menu finalization retains this enabled color and applies
            -- its standard disabled grey, including when a frame is reused.
            frame.fontString:SetTextColor(color.r, color.g, color.b)
        end
    end)
end

local function ReportMenu(window, report)
    report:CreateTitle('Report to chat')
    for _, option in ipairs({{3,'Top 3'}, {5,'Top 5'}, {10,'Top 10'}, {MAX_ROWS,'All (up to 40)'}}) do
        local count, label = option[1], option[2]
        report:CreateRadio(label, function() return R.rows == count end, function()
            R.rows = count; ForeverQoLDB.damageReportRows = count
        end)
    end
    report:CreateDivider()
    report:CreateButton('Preview / copy', function() R.Open(window) end)
    ChatColor(report:CreateButton('Say (/say)', function() R.Open(window, 'SAY') end), 'SAY')
    local instance = IsInGroup(LE_PARTY_CATEGORY_INSTANCE)
    local party = report:CreateButton('Party', function() R.Open(window, instance and 'INSTANCE_CHAT' or 'PARTY') end)
    party:SetEnabled(IsInGroup() and not IsInRaid())
    ChatColor(party, instance and 'INSTANCE_CHAT' or 'PARTY')
    local raid = report:CreateButton('Raid', function() R.Open(window, instance and 'INSTANCE_CHAT' or 'RAID') end)
    raid:SetEnabled(IsInRaid())
    ChatColor(raid, instance and 'INSTANCE_CHAT' or 'RAID')
    local guild = report:CreateButton('Guild', function() R.Open(window, 'GUILD') end)
    guild:SetEnabled(IsInGuild())
    ChatColor(guild, 'GUILD')
    local whisper = report:CreateButton('Whisper group member')
    ChatColor(whisper, 'WHISPER')
    if not Blocked() then
        local members = R.GetMembers()
        whisper:SetEnabled(#members > 0)
        for _, member in ipairs(members) do
            local name = member.name
            ChatColor(whisper:CreateButton(name, function() R.Open(window, 'WHISPER', name) end), 'WHISPER')
        end
    else whisper:SetEnabled(false) end
end

function R.AttachButton(window)
    if InCombatLockdown() or not window or window.ForeverQoLReportButton or not window.SessionDropdown or
        not window.DamageMeterTypeDropdown or not window.DamageMeterTypeDropdown.TypeName then return end
    local button = CreateFrame('DropdownButton', nil, window, 'WowStyle2DropdownTemplate')
    window.ForeverQoLReportButton = button
    -- Match the segment selector's compact native dropdown and its state art.
    button:SetSize(18, 18)
    -- Native settings has a 27px box around an 18px face. Match its visible
    -- spacing: 2px anchor gap plus half that 9px difference.
    button:SetPoint('RIGHT', window.SessionDropdown, 'LEFT', -6.5, 0)
    -- Keep the compact button art, but use the meter settings menu's insets
    -- and child padding rather than the style-2 menu's minimal padding.
    button.menuMixin = MenuVariants.GetDefaultMenuMixin()
    -- Inline atlas markup in the compact text label can truncate to "...".
    -- Render a texture independently of font metrics and menu selection text.
    button:OverrideText('')
    button.Text:Hide()
    local icon = button:CreateTexture(nil, 'OVERLAY')
    icon:SetSize(14, 14)
    icon:SetPoint('CENTER')
    icon:SetAtlas('friends-icon-battlenet-copy')
    button.ReportIcon = icon
    button:SetDisplacedRegions(2, -1, icon)
    -- Reserve header space without shifting the native segment/settings buttons.
    window.DamageMeterTypeDropdown.TypeName:SetPoint('RIGHT', button, 'LEFT', -5, 0)
    button:HookScript('OnEnter', function(self)
        GameTooltip:SetOwner(self, 'ANCHOR_BOTTOM')
        GameTooltip:SetText('Report to chat')
        GameTooltip:Show()
    end)
    button:HookScript('OnLeave', function() GameTooltip:Hide() end)
    button:SetupMenu(function(_, root)
        local reason = Blocked()
        if reason then root:CreateTitle(reason); return end
        if window:IsEditing() or window:IsNonInteractive() then return end
        ReportMenu(window, root)
    end)
    local function UpdateMouse() button:EnableMouse(not window:IsNonInteractive()) end
    hooksecurefunc(window, 'SetNonInteractive', UpdateMouse)
    UpdateMouse()
    button:Show()
end

function R.InstallHooks()
    if not DamageMeter or not DamageMeter.SetupSessionWindow then return end
    if not hooked then
        hooked = true
        hooksecurefunc(DamageMeter, 'SetupSessionWindow', function(_, _, windowData)
            R.AttachButton(windowData.sessionWindow)
        end)
    end
    if DamageMeter.windowDataList then DamageMeter:ForEachSessionWindow(R.AttachButton) end
end
function R.Initialize()
    local rows = ForeverQoLDB.damageReportRows
    R.rows = (rows == 3 or rows == 5 or rows == 10 or rows == MAX_ROWS) and rows or 5
    R.InstallHooks()
end
local events = CreateFrame('Frame')
for _, event in ipairs({'ADDON_LOADED','PLAYER_REGEN_ENABLED','PLAYER_REGEN_DISABLED','PLAYER_GUILD_UPDATE','ADDON_ACTION_BLOCKED','ADDON_ACTION_FORBIDDEN','UI_ERROR_MESSAGE'}) do events:RegisterEvent(event) end
events:SetScript('OnEvent', function(_, event, first, second)
    if event == 'ADDON_LOADED' or event == 'PLAYER_REGEN_ENABLED' then R.InstallHooks()
    elseif event == 'PLAYER_REGEN_DISABLED' then
        R.Cancel('Report stopped: combat started.')
        if dialog then dialog.manual = nil; dialog.Send:Disable() end
    elseif event == 'PLAYER_GUILD_UPDATE' and R.active and R.active.channel == 'GUILD' then
        R.Cancel('Guild membership changed. Reopen the report.')
    elseif (event == 'ADDON_ACTION_BLOCKED' or event == 'ADDON_ACTION_FORBIDDEN') and R.dispatching then
        R.dispatching.failed = true; R.Cancel('Chat report blocked by the game.')
    elseif event == 'UI_ERROR_MESSAGE' and Plain(second, 'string') and
        (second == ERR_CHAT_THROTTLED or second == ERR_CHAT_RESTRICTED) then
        local job = R.active or R.dispatching or (dialog and dialog.manual)
        if job then job.failed = true; R.Cancel('Report stopped: chat is restricted or throttled.') end
    end
end)
