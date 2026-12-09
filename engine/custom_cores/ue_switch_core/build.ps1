param([Parameter(Mandatory)] [string]$Ryujinx,
      [Parameter(Mandatory)] [string]$DotnetRoot,
      [Parameter(Mandatory)] [string]$Out,
      [string]$NugetConfig)
$ErrorActionPreference='Stop'
$src=(Resolve-Path "$Ryujinx/src").Path
$env:DOTNET_ROOT=(Resolve-Path $DotnetRoot).Path
if ((git -C $Ryujinx rev-parse HEAD) -ne '12f681afd6898ba853373d895f7528af36686c7c') { throw 'Unexpected Ryubing revision' }
git -C $Ryujinx apply --ignore-whitespace --reverse --check --quiet "$PSScriptRoot/ryubing.patch" 2>$null
if ($LASTEXITCODE) {
    $modified = git -C $Ryujinx status --porcelain src/Ryujinx.Graphics.OpenGL/OpenGLRenderer.cs
    if (-not $modified) {
        git -C $Ryujinx apply --ignore-whitespace "$PSScriptRoot/ryubing.patch"
        if ($LASTEXITCODE) { throw 'Ryubing patch failed' }
    }
}
$managed=Join-Path $Out ue_switch
$argsBuild=@('build',"$PSScriptRoot/SwitchHost.csproj",'-c','Release',"-p:RyujinxSrc=$src",'-p:AllowUnsafeBlocks=true')
if ($NugetConfig) { $argsBuild+="-p:RestoreConfigFile=$((Resolve-Path $NugetConfig).Path)" }
& "$env:DOTNET_ROOT/dotnet.exe" @argsBuild
if ($LASTEXITCODE) { throw 'Managed build failed' }
$ver=(Get-ChildItem "$env:DOTNET_ROOT/shared/Microsoft.NETCore.App" -Directory -Filter '10.*' | Sort-Object {[version]$_.Name} -Descending | Select-Object -First 1).Name
$headers="$env:DOTNET_ROOT/packs/Microsoft.NETCore.App.Host.win-x64/$ver/runtimes/win-x64/native"
New-Item $managed -ItemType Directory -Force | Out-Null
$bin="$PSScriptRoot/bin/x64/Release/net10.0"
if (-not (Test-Path $bin)) { $bin="$PSScriptRoot/bin/Release/net10.0" }
Get-ChildItem $bin -File | Where-Object Extension -in '.dll','.json' | Copy-Item -Destination $managed -Force
New-Item "$managed/runtimes" -ItemType Directory -Force | Out-Null
Copy-Item "$bin/runtimes/win-x64" "$managed/runtimes" -Recurse -Force
Copy-Item "$env:DOTNET_ROOT/LICENSE.txt","$env:DOTNET_ROOT/ThirdPartyNotices.txt" $managed -Force
foreach ($part in @("host/fxr/$ver","shared/Microsoft.NETCore.App/$ver")) {
    $dest="$managed/dotnet/$part"
    New-Item $dest -ItemType Directory -Force | Out-Null
    Copy-Item "$env:DOTNET_ROOT/$part/*" $dest -Recurse -Force
}
Copy-Item "$Ryujinx/LICENSE.txt" "$managed/Ryubing-LICENSE.txt"
Push-Location $Out
try {
    cl.exe /nologo /std:c++17 /O2 /EHsc /LD "/I$headers" "/I$PSScriptRoot/../common" "$PSScriptRoot/adapter.cpp" "$PSScriptRoot/backend.cpp" /Fe:ue_switch_libretro.dll
    if ($LASTEXITCODE) { throw 'Native build failed' }
} finally { Pop-Location }
