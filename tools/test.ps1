param([string]$LuaPath = $env:FOREVERQOL_LUA)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
if (-not $LuaPath) {
    $command = Get-Command lua -ErrorAction SilentlyContinue
    if ($command) { $LuaPath = $command.Source }
    else { $LuaPath = Join-Path $root '../QuestsStarts/work/QuestieDB/tools/lua-binary/lua.exe' }
}
if (-not (Test-Path -LiteralPath $LuaPath)) { throw 'Supply Lua 5.1+ using -LuaPath or FOREVERQOL_LUA.' }
& $LuaPath (Join-Path $root 'tests/run.lua') $root
if ($LASTEXITCODE -ne 0) { throw 'ForeverQoL regression tests failed.' }
& $LuaPath (Join-Path $root 'tests/quest-items.lua') $root
if ($LASTEXITCODE -ne 0) { throw 'Quest-item regression tests failed.' }
& $LuaPath (Join-Path $root 'tests/windows.lua') $root
if ($LASTEXITCODE -ne 0) { throw 'Movable-window regression tests failed.' }
& $LuaPath (Join-Path $root 'tests/damage-reports.lua') $root
if ($LASTEXITCODE -ne 0) { throw 'Damage-report regression tests failed.' }
& $LuaPath (Join-Path $root 'tests/boss-bar.lua') $root
if ($LASTEXITCODE -ne 0) { throw 'Dungeon boss-bar regression tests failed.' }
& $LuaPath (Join-Path $root 'tests/auction-prices.lua') $root
if ($LASTEXITCODE -ne 0) { throw 'Auction-price regression tests failed.' }
$addon = Join-Path $root 'addon/ForeverQoL'
foreach ($file in Get-ChildItem -LiteralPath $addon -Filter '*.lua') {
    $env:FOREVERQOL_PARSE_FILE = $file.FullName
    & $LuaPath -e 'assert(loadfile(os.getenv([[FOREVERQOL_PARSE_FILE]])))'
    if ($LASTEXITCODE -ne 0) { throw "Lua parse failed: $($file.Name)" }
}
Remove-Item Env:FOREVERQOL_PARSE_FILE
foreach ($line in Get-Content -LiteralPath (Join-Path $addon 'ForeverQoL.toc')) {
    if ($line.Trim() -and -not $line.StartsWith('#') -and -not (Test-Path -LiteralPath (Join-Path $addon $line))) { throw "Missing TOC entry: $line" }
}
if ((Get-Content -LiteralPath (Join-Path $addon 'Core.lua') -Raw) -notmatch '(?m)^local developmentBuild = nil --') { throw 'Source must not contain a development build identifier.' }
foreach ($name in @('QuestItemCompleted', 'QuestItemUncertain')) {
    $bytes = [IO.File]::ReadAllBytes((Join-Path $addon "Art/$name.png"))
    if ($bytes.Length -lt 33 -or [BitConverter]::ToString($bytes[0..7]) -ne '89-50-4E-47-0D-0A-1A-0A' -or
        [BitConverter]::ToString($bytes[16..23]) -ne '00-00-00-40-00-00-00-40' -or $bytes[25] -ne 6) {
        throw "Expected a 64x64 RGBA PNG marker: $name"
    }
}
Write-Output 'Shipped Lua syntax, TOC entries, and release build marker passed.'
