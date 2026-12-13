local path='@pr_elevator/data/settings.json'
local defaults={mode='target',respectWalls=true,frontOffset=0.18,distance=2.0}
local ok,loaded=pcall(pr_lib.loadJson,path,true)
local settings=ok and ElevatorSettings.normalize(loaded) or nil
if not settings then
    settings=defaults
    print(pr_lib.locale()('debug.settings_defaults'))
end
local revision=0
local function snapshot()
    local value=assert(ElevatorSettings.normalize(settings))
    value.revision=revision
    return value
end
local function canManage(src)
    if not src or src<=0 then return false end
    if type(GetResourceState)=='function' and GetResourceState('forge-core')=='started' then
        local success,allowed=pcall(function() return exports['forge-core']:CanManageServerSettings(src) end)
        if success and allowed==true then return true end
    end
    local ace=pr_lib.ace
    if ace and type(ace.isAdminWhitelisted)=='function' and ace.isAdminWhitelisted(src) then return true end
    for _,permission in ipairs({'pr_elevator.admin','admin','group.admin','god'}) do
        if ace and type(ace.isPlayerAceAllowed)=='function' and ace.isPlayerAceAllowed(src,permission) then return true end
    end
    if pr_lib.framework and type(pr_lib.framework.HasPermission)=='function' then
        for _,permission in ipairs({'admin','god'}) do
            local success,allowed=pcall(pr_lib.framework.HasPermission,src,permission)
            if success and allowed==true then return true end
        end
    end
    return false
end
ElevatorSettings.canManage = canManage
pr_lib.cache.set('pr_elevator:settings',snapshot())
pr_lib.callback.register('pr_elevator:server:getSettings',function(src)
    return snapshot(),canManage(src)
end)
pr_lib.callback.register('pr_elevator:server:saveSettings',function(src,value)
    if not canManage(src) then return false,'no_permission' end
    local normalized,reason=ElevatorSettings.normalize(value)
    if not normalized then return false,reason end
    -- Reject stale editors rather than overwriting a newer administrator save.
    if value.revision~=revision then return false,'stale_settings' end
    local saved,result=pcall(pr_lib.saveJson,path,normalized)
    if not saved or result~=true then return false,'save_failed' end
    settings=normalized;revision=revision+1
    local state=snapshot()
    pr_lib.cache.set('pr_elevator:settings',state)
    TriggerClientEvent('pr_elevator:client:settings',-1,state)
    return true,state
end)

exports('CanOpenForgeBossPanel', function(source)
    return GetInvokingResource() == 'forge-boss' and (canManage(source))
end)

local diagnosticCommands = {
    prelevator_dui_status = { help = 'Inspect keypad DUI status' },
    prelevator_dui_preview = { help = 'Preview keypad DUI' },
    prelevator_dui_reset = { help = 'Reset keypad DUI' },
    createkeypad = { help = 'Create a test keypad', code = true },
    testkeypad = { help = 'Test a keypad', code = true },
    prelevator_export_test = { help = 'Test elevator creator' },
}
for name, definition in pairs(diagnosticCommands) do
    pr_lib.addCommand(name, {
        help = definition.help, access = 'admin', ace = 'pr_elevator.admin',
        canAccess = canManage, suggestionAccess = canManage,
        params = definition.code and {{ name = 'code', type = 'string', optional = true }} or nil,
    }, function(source, args)
        if not canManage(source) then return end
        TriggerClientEvent('pr_elevator:client:admin:' .. name, source, args.code)
    end)
end
