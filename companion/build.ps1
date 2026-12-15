# Builds ConsumatesCompanion.exe with the C# compiler that is part of Windows. The version is the add-on's.
# powershell -ExecutionPolicy Bypass -File companion\build.ps1
param([string]$Version, [string]$Out, [string[]]$Extra = @(), [string]$Main = 'Program')
$ErrorActionPreference = 'Stop'
if (-not $Version) {
    $Version = (Select-String -LiteralPath "$PSScriptRoot\..\Consumates\Consumates.toc" -Pattern '^## Version:\s*(\S+)').Matches[0].Groups[1].Value
}
if (-not $Out) { $Out = "$PSScriptRoot\..\..\Releases\Consumates\ConsumatesCompanion.exe" }
New-Item -ItemType Directory -Force (Split-Path $Out) | Out-Null
$net = "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319"
$info = Join-Path ([IO.Path]::GetTempPath()) "consumates-$PID.cs"
Set-Content -LiteralPath $info -Encoding UTF8 @"
using System.Reflection;
[assembly: AssemblyVersion("$Version.0")]
[assembly: AssemblyTitle("Consumates Companion")]
[assembly: AssemblyProduct("Consumates Companion")]
"@
try {
    & "$net\csc.exe" /nologo /warn:4 /optimize /platform:x64 /target:winexe "/main:$Main" "/out:$Out" "/win32icon:$PSScriptRoot\companion.ico" "/win32manifest:$PSScriptRoot\app.manifest" `
        "/lib:$net\WPF" /r:PresentationCore.dll /r:PresentationFramework.dll /r:WindowsBase.dll /r:System.Xaml.dll /r:UIAutomationTypes.dll `
        /r:System.Windows.Forms.dll /r:System.Drawing.dll /r:System.Web.Extensions.dll /r:System.IO.Compression.dll /r:System.IO.Compression.FileSystem.dll `
        "/res:$PSScriptRoot\companion.ico,companion.ico" "/res:$PSScriptRoot\ENHANCEMENT.siml,ENHANCEMENT.siml" "/res:$PSScriptRoot\ROGUE.siml,ROGUE.siml" `
        "/res:$PSScriptRoot\LICENSE-WoWSims.txt,LICENSE-WoWSims.txt" "$PSScriptRoot\Engine.cs" "$PSScriptRoot\Windows.cs" "$PSScriptRoot\Changelog.cs" "$PSScriptRoot\App.cs" $info $Extra
    if ($LASTEXITCODE) { throw 'Build failed' }
} finally { Remove-Item -LiteralPath $info }
Write-Host "ConsumatesCompanion $Version -> $((Resolve-Path $Out).Path)"
