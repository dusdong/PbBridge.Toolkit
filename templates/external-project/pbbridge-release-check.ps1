#requires -PSEdition Core
#requires -Version 7.4

# PbBridge-TemplateVersion: 7.11.0
param(
    [string]$ProjectRoot = "",
    [string]$WorkspaceName = "",
    [string]$ResultJsonPath = "",
    [switch]$AllowNoRemote,
    [switch]$AllowBlockedResult,
    [switch]$Compact,
    [switch]$Help,
    [switch]$CliHelp
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"
$wrapperModulePath = Join-Path $PSScriptRoot 'PbBridge.Wrapper.psm1'
if (-not (Test-Path -LiteralPath $wrapperModulePath -PathType Leaf)) {
    throw "未找到共享 wrapper module：$wrapperModulePath"
}
Import-Module $wrapperModulePath -Force -ErrorAction Stop
if ($Help.IsPresent) { Show-PbBridgeWrapperHelp -WrapperName "pbbridge-release-check.ps1" -CliCommand "pbbridge release check"; exit 0 }
if ($CliHelp.IsPresent) { Invoke-PbBridgeCliHelp -ProjectRoot $ProjectRoot -Arguments @("release", "check", "--help"); exit 0 }

function Resolve-ProjectRoot {
    param([string]$ExplicitRoot)

    if (-not [string]::IsNullOrWhiteSpace($ExplicitRoot)) {
        return [System.IO.Path]::GetFullPath($ExplicitRoot)
    }

    if (-not [string]::IsNullOrWhiteSpace($PSScriptRoot)) {
        return [System.IO.Path]::GetFullPath((Split-Path -Parent $PSScriptRoot))
    }

    return [System.IO.Path]::GetFullPath((Get-Location).Path)
}

function Invoke-PbBridgeCliWrapper {
    param(
        [Parameter(Mandatory = $true)][string]$Root,
        [Parameter(Mandatory = $true)][string[]]$Arguments,
        [Parameter(Mandatory = $true)][string]$CommandLogName
    )

    $cliExe = Resolve-PbBridgeCliPath -ProjectRoot $Root
    $commandResult = Invoke-PbBridgeNativeCommand -FilePath $cliExe -Arguments $Arguments -WorkingDirectory $Root -CaptureStdout
    Complete-PbBridgeNativeCommand -Result $commandResult
}

$root = Resolve-ProjectRoot -ExplicitRoot $ProjectRoot
$cliArgs = @("release", "check", "--project-root", $root)
if (-not [string]::IsNullOrWhiteSpace($WorkspaceName)) { $cliArgs += @("--workspace", $WorkspaceName.Trim()) }
if (-not [string]::IsNullOrWhiteSpace($ResultJsonPath)) { $cliArgs += @("--result", $ResultJsonPath) }
if ($AllowNoRemote.IsPresent) { $cliArgs += "--allow-no-remote" }
if ($AllowBlockedResult.IsPresent) { $cliArgs += "--allow-blocked-result" }
if ($Compact.IsPresent) { $cliArgs += "--compact" }

Invoke-PbBridgeCliWrapper -Root $root -Arguments $cliArgs -CommandLogName "release-check"
