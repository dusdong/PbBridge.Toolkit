#requires -PSEdition Core
#requires -Version 7.4

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:ProductVersion = '7.11.0'
$script:NormalizationProfile = 'powershell-text-v1'
$script:RequiredWorkspaceTextFields = @('manifestPath', 'sourceLayout', 'scanScope', 'verifyPolicyMode')
$script:SupportedSourceProductVersions = @(
    '7.6.2'
    '7.0.0'
    '7.0.1'
    '7.0.2'
    '7.1.0'
    '7.1.1'
    '7.2.0'
    '7.2.1'
    '7.2.2'
    '7.2.3'
    '7.3.0'
    '7.3.1'
    '7.3.2'
    '7.4.0'
    '7.4.2'
    '7.4.3'
    '7.4.4'
    '7.5.0'
    '7.5.1'
    '7.5.2'
    '7.5.3'
    '7.6.0'
    '7.6.1'
    '7.7.0'
    '7.7.1'
    '7.7.2'
    '7.7.3'
    '7.7.4'
    '7.8.0'
    '7.9.0'
    '7.10.0'
    $script:ProductVersion
) | Select-Object -Unique
$script:WorkspaceConfigurationValues = @'
{
  "sourceLayout": ["beside-pbl-src"],
  "scanScope": ["workspace-targets", "all-targets", "all-pbl"],
  "verifyPolicyMode": ["Disabled", "UseExisting", "RequireExisting"]
}
'@ | ConvertFrom-Json -AsHashtable
$script:ApprovedMigrationBootstrapPatchHashes = @{
    'scripts/pbbridge-template-migrate.ps1' = @(
        '3f6915037db1c70fd64cffe9e9cf11c77fed8c54d68d8f3f741512ceb2397b65'
    )
}
$script:ApprovedMappings = [ordered]@{
    WorkspaceName = 'workspace.id'
    WorkspacePath = 'workspace.pbwPath'
    SourceLayout = 'workspace.sourceLayout'
    ScanScope = 'workspace.scanScope'
    IncludeLibrary = 'workspace.includeLibraries'
    ExcludeLibrary = 'workspace.excludeLibraries'
    VerifyPolicyMode = 'workspace.verifyPolicyMode'
}

function Test-PbBridgeSupportedSourceProductVersion {
    param([AllowEmptyString()][string]$ProductVersion)

    return $ProductVersion -in $script:SupportedSourceProductVersions
}

function Get-PbBridgeSupportedSourceProductVersionText {
    return (@($script:SupportedSourceProductVersions) -join ', ')
}

function Get-PbBridgeSha256 {
    param([Parameter(Mandatory = $true)][string]$Path)

    $stream = [System.IO.File]::OpenRead($Path)
    try {
        $sha = [System.Security.Cryptography.SHA256]::Create()
        try {
            return ([System.BitConverter]::ToString($sha.ComputeHash($stream))).Replace('-', '').ToLowerInvariant()
        }
        finally {
            $sha.Dispose()
        }
    }
    finally {
        $stream.Dispose()
    }
}

function Get-PbBridgeTextSha256 {
    param([Parameter(Mandatory = $true)][AllowEmptyString()][string]$Text)

    $bytes = [System.Text.UTF8Encoding]::new($false).GetBytes($Text)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        return ([System.BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-', '').ToLowerInvariant()
    }
    finally {
        $sha.Dispose()
    }
}

function Get-PbBridgeTextIdentity {
    param([Parameter(Mandatory = $true)][string]$Path)

    $bytes = [System.IO.File]::ReadAllBytes($Path)
    $rawSha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $rawSha256 = ([System.BitConverter]::ToString($rawSha.ComputeHash($bytes))).Replace('-', '').ToLowerInvariant()
    }
    finally {
        $rawSha.Dispose()
    }
    $encodingName = $null
    $offset = 0
    $encoding = $null

    try {
        if ($bytes.Length -ge 4 -and
            $bytes[0] -eq 0x00 -and $bytes[1] -eq 0x00 -and $bytes[2] -eq 0xFE -and $bytes[3] -eq 0xFF) {
            $encodingName = 'utf-32be-bom'
            $offset = 4
            $encoding = [System.Text.UTF32Encoding]::new($true, $false, $true)
        }
        elseif ($bytes.Length -ge 4 -and
            $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE -and $bytes[2] -eq 0x00 -and $bytes[3] -eq 0x00) {
            $encodingName = 'utf-32le-bom'
            $offset = 4
            $encoding = [System.Text.UTF32Encoding]::new($false, $false, $true)
        }
        elseif ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) {
            $encodingName = 'utf-8-bom'
            $offset = 3
            $encoding = [System.Text.UTF8Encoding]::new($false, $true)
        }
        elseif ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE) {
            $encodingName = 'utf-16le-bom'
            $offset = 2
            $encoding = [System.Text.UnicodeEncoding]::new($false, $false, $true)
        }
        elseif ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFE -and $bytes[1] -eq 0xFF) {
            $encodingName = 'utf-16be-bom'
            $offset = 2
            $encoding = [System.Text.UnicodeEncoding]::new($true, $false, $true)
        }
        else {
            $encodingName = 'utf-8'
            $encoding = [System.Text.UTF8Encoding]::new($false, $true)
        }

        $text = $encoding.GetString($bytes, $offset, $bytes.Length - $offset)
        $normalized = $text.Replace("`r`n", "`n").Replace("`r", "`n")
        return [pscustomobject]@{
            rawSha256 = $rawSha256
            normalizedTextSha256 = Get-PbBridgeTextSha256 -Text $normalized
            normalizationProfile = $script:NormalizationProfile
            normalizationSupported = $true
            encoding = $encodingName
            reasonCode = $null
        }
    }
    catch [System.Text.DecoderFallbackException] {
        return [pscustomobject]@{
            rawSha256 = $rawSha256
            normalizedTextSha256 = $null
            normalizationProfile = $script:NormalizationProfile
            normalizationSupported = $false
            encoding = $encodingName
            reasonCode = 'normalization-unsupported'
        }
    }
}

function Test-PbBridgeJsonEquivalent {
    param(
        [AllowNull()]$Left,
        [AllowNull()]$Right
    )

    if ($null -eq $Left -or $null -eq $Right) { return $null -eq $Left -and $null -eq $Right }
    $leftJson = ConvertTo-PbBridgeCanonicalJson -Value $Left
    $rightJson = ConvertTo-PbBridgeCanonicalJson -Value $Right
    return $leftJson -ceq $rightJson
}

function Get-PbBridgeOrdinalSortedStrings {
    param([Parameter(Mandatory = $true)][string[]]$Value)

    $copy = [string[]]@($Value)
    [Array]::Sort($copy, [StringComparer]::Ordinal)
    return ,$copy
}

function Add-PbBridgeCanonicalJsonString {
    param(
        [Parameter(Mandatory = $true)][System.Text.StringBuilder]$Builder,
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$Value
    )

    [void]$Builder.Append('"')
    for ($index = 0; $index -lt $Value.Length; $index++) {
        $current = $Value[$index]
        $code = [int]$current
        if ($code -eq 8) { [void]$Builder.Append('\b'); continue }
        if ($code -eq 9) { [void]$Builder.Append('\t'); continue }
        if ($code -eq 10) { [void]$Builder.Append('\n'); continue }
        if ($code -eq 12) { [void]$Builder.Append('\f'); continue }
        if ($code -eq 13) { [void]$Builder.Append('\r'); continue }
        if ($code -eq 34) { [void]$Builder.Append('\"'); continue }
        if ($code -eq 92) { [void]$Builder.Append('\\'); continue }
        if ($code -lt 32) {
            [void]$Builder.Append(('\u{0:x4}' -f $code))
            continue
        }
        if ([char]::IsHighSurrogate($current)) {
            if ($index + 1 -ge $Value.Length -or -not [char]::IsLowSurrogate($Value[$index + 1])) {
                throw 'governance-canonical-json-invalid-high-surrogate'
            }
            [void]$Builder.Append($current)
            $index++
            [void]$Builder.Append($Value[$index])
            continue
        }
        if ([char]::IsLowSurrogate($current)) {
            throw 'governance-canonical-json-invalid-low-surrogate'
        }
        [void]$Builder.Append($current)
    }
    [void]$Builder.Append('"')
}

function ConvertTo-PbBridgeCanonicalNumber {
    param([Parameter(Mandatory = $true)]$Value)

    $culture = [System.Globalization.CultureInfo]::InvariantCulture
    if ($Value -is [decimal]) {
        if ($Value -eq [decimal]::Zero) { return '0' }
        return $Value.ToString('G29', $culture)
    }
    if ($Value -is [double] -or $Value -is [single]) {
        $number = [double]$Value
        if ([double]::IsNaN($number) -or [double]::IsInfinity($number)) {
            throw 'governance-canonical-json-non-finite-number'
        }
        if ($number -eq 0) { return '0' }
        $text = $number.ToString('R', $culture).Replace('E', 'e')
        if ($text -match '^(?<mantissa>.+)e(?<sign>[+-]?)(?<digits>[0-9]+)$') {
            $digits = $Matches.digits.TrimStart('0')
            if ([string]::IsNullOrEmpty($digits)) { $digits = '0' }
            $sign = if ($Matches.sign -eq '-') { '-' } else { '' }
            return ('{0}e{1}{2}' -f $Matches.mantissa, $sign, $digits)
        }
        return $text
    }
    if ($Value -is [byte] -or $Value -is [sbyte] -or
        $Value -is [int16] -or $Value -is [uint16] -or
        $Value -is [int32] -or $Value -is [uint32] -or
        $Value -is [int64] -or $Value -is [uint64]) {
        return ([System.IFormattable]$Value).ToString($null, $culture)
    }
    throw ('governance-canonical-json-unsupported-number: {0}' -f $Value.GetType().FullName)
}

function Add-PbBridgeCanonicalJsonValue {
    param(
        [Parameter(Mandatory = $true)][System.Text.StringBuilder]$Builder,
        [Parameter(Mandatory = $true)][AllowNull()]$Value
    )

    if ($null -eq $Value) {
        [void]$Builder.Append('null')
        return
    }
    if ($Value -is [bool]) {
        [void]$Builder.Append($(if ($Value) { 'true' } else { 'false' }))
        return
    }
    if ($Value -is [string] -or $Value -is [char]) {
        Add-PbBridgeCanonicalJsonString -Builder $Builder -Value ([string]$Value)
        return
    }
    if ($Value -is [decimal] -or $Value -is [double] -or $Value -is [single] -or
        $Value -is [byte] -or $Value -is [sbyte] -or
        $Value -is [int16] -or $Value -is [uint16] -or
        $Value -is [int32] -or $Value -is [uint32] -or
        $Value -is [int64] -or $Value -is [uint64]) {
        [void]$Builder.Append((ConvertTo-PbBridgeCanonicalNumber -Value $Value))
        return
    }
    if ($Value -is [System.Collections.IDictionary]) {
        [void]$Builder.Append('{')
        $keys = Get-PbBridgeOrdinalSortedStrings -Value ([string[]]@($Value.Keys | ForEach-Object { [string]$_ }))
        $first = $true
        foreach ($key in $keys) {
            if (-not $first) { [void]$Builder.Append(',') }
            $first = $false
            Add-PbBridgeCanonicalJsonString -Builder $Builder -Value $key
            [void]$Builder.Append(':')
            Add-PbBridgeCanonicalJsonValue -Builder $Builder -Value $Value[$key]
        }
        [void]$Builder.Append('}')
        return
    }
    if ($Value -is [System.Collections.IEnumerable]) {
        [void]$Builder.Append('[')
        $first = $true
        foreach ($item in $Value) {
            if (-not $first) { [void]$Builder.Append(',') }
            $first = $false
            Add-PbBridgeCanonicalJsonValue -Builder $Builder -Value $item
        }
        [void]$Builder.Append(']')
        return
    }

    $propertyMap = @{}
    foreach ($property in @($Value.PSObject.Properties | Where-Object MemberType -in @('NoteProperty', 'Property'))) {
        $propertyMap[[string]$property.Name] = $property.Value
    }
    if ($propertyMap.Count -eq 0) {
        throw ('governance-canonical-json-unsupported-value: {0}' -f $Value.GetType().FullName)
    }
    Add-PbBridgeCanonicalJsonValue -Builder $Builder -Value $propertyMap
}

function ConvertTo-PbBridgeCanonicalJson {
    param([Parameter(Mandatory = $true)][AllowNull()]$Value)

    $builder = [System.Text.StringBuilder]::new()
    Add-PbBridgeCanonicalJsonValue -Builder $builder -Value $Value
    return $builder.ToString()
}

function Get-PbBridgeManagedFileDifference {
    param(
        [Parameter(Mandatory = $true)][string]$TargetPath,
        [Parameter(Mandatory = $true)][string]$TemplatePath
    )

    $targetLines = [System.IO.File]::ReadAllLines($TargetPath)
    $templateLines = [System.IO.File]::ReadAllLines($TemplatePath)
    $limit = [Math]::Min($targetLines.Length, $templateLines.Length)
    $firstDifference = $null
    for ($index = 0; $index -lt $limit; $index++) {
        if ($targetLines[$index] -cne $templateLines[$index]) {
            $firstDifference = $index + 1
            break
        }
    }
    if ($null -eq $firstDifference -and $targetLines.Length -ne $templateLines.Length) {
        $firstDifference = $limit + 1
    }

    $targetParse = Get-PbBridgePowerShellAst -Path $TargetPath
    $templateParse = Get-PbBridgePowerShellAst -Path $TemplatePath
    $targetParameters = @($targetParse.ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.ParameterAst] }, $true) |
        ForEach-Object { $_.Name.VariablePath.UserPath } | Sort-Object -Unique)
    $templateParameters = @($templateParse.ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.ParameterAst] }, $true) |
        ForEach-Object { $_.Name.VariablePath.UserPath } | Sort-Object -Unique)

    return [ordered]@{
        firstDifferingLine = $firstDifference
        targetLineCount = $targetLines.Length
        templateLineCount = $templateLines.Length
        addedParameters = @($targetParameters | Where-Object { $_ -notin $templateParameters })
        removedParameters = @($templateParameters | Where-Object { $_ -notin $targetParameters })
        targetSha256 = Get-PbBridgeSha256 -Path $TargetPath
        templateSha256 = Get-PbBridgeSha256 -Path $TemplatePath
    }
}

function Resolve-PbBridgeManagedFileClassification {
    param(
        [Parameter(Mandatory = $true)][string]$TargetPath,
        [Parameter(Mandatory = $true)][string]$TemplatePath,
        [Parameter(Mandatory = $true)][string]$TargetRelativePath,
        [AllowNull()]$ProvenanceRegistry
    )

    $templateIdentity = Get-PbBridgeTextIdentity -Path $TemplatePath
    if (-not (Test-Path -LiteralPath $TargetPath -PathType Leaf)) {
        return [pscustomobject]@{
            classification = 'unmanaged'
            targetExists = $false
            targetSha256 = $null
            targetRawSha256 = $null
            targetNormalizedTextSha256 = $null
            templateSha256 = $templateIdentity.rawSha256
            templateRawSha256 = $templateIdentity.rawSha256
            templateNormalizedTextSha256 = $templateIdentity.normalizedTextSha256
            normalizationProfile = $script:NormalizationProfile
            normalizationSupported = $true
            normalizationReasonCode = $null
            matchedTemplateVersion = $null
            difference = $null
        }
    }

    $targetIdentity = Get-PbBridgeTextIdentity -Path $TargetPath
    if ($targetIdentity.rawSha256 -eq $templateIdentity.rawSha256) {
        return [pscustomobject]@{
            classification = 'managed-current-exact'
            targetExists = $true
            targetSha256 = $targetIdentity.rawSha256
            targetRawSha256 = $targetIdentity.rawSha256
            targetNormalizedTextSha256 = $targetIdentity.normalizedTextSha256
            templateSha256 = $templateIdentity.rawSha256
            templateRawSha256 = $templateIdentity.rawSha256
            templateNormalizedTextSha256 = $templateIdentity.normalizedTextSha256
            normalizationProfile = $script:NormalizationProfile
            normalizationSupported = $targetIdentity.normalizationSupported
            normalizationReasonCode = $targetIdentity.reasonCode
            matchedTemplateVersion = $script:ProductVersion
            difference = $null
        }
    }

    $knownForPath = @()
    if ($null -ne $ProvenanceRegistry) {
        $knownForPath = @($ProvenanceRegistry.files | Where-Object {
            [string]$_.targetPath -eq $TargetRelativePath
        })
    }
    $approvedPatchHashes = @($script:ApprovedMigrationBootstrapPatchHashes[$TargetRelativePath])
    if ($targetIdentity.rawSha256 -in $approvedPatchHashes) {
        return [pscustomobject]@{
            classification = 'managed-known-exact'
            targetExists = $true
            targetSha256 = $targetIdentity.rawSha256
            targetRawSha256 = $targetIdentity.rawSha256
            targetNormalizedTextSha256 = $targetIdentity.normalizedTextSha256
            templateSha256 = $templateIdentity.rawSha256
            templateRawSha256 = $templateIdentity.rawSha256
            templateNormalizedTextSha256 = $templateIdentity.normalizedTextSha256
            normalizationProfile = $script:NormalizationProfile
            normalizationSupported = $targetIdentity.normalizationSupported
            normalizationReasonCode = $targetIdentity.reasonCode
            matchedTemplateVersion = '7.2.2'
            difference = Get-PbBridgeManagedFileDifference -TargetPath $TargetPath -TemplatePath $TemplatePath
        }
    }
    $knownExact = @($knownForPath | Where-Object {
        $raw = if ($_.PSObject.Properties.Name -contains 'rawSha256') { [string]$_.rawSha256 } else { [string]$_.sha256 }
        -not [string]::IsNullOrWhiteSpace($raw) -and $raw -eq $targetIdentity.rawSha256
    })
    if ($knownExact.Count -gt 0) {
        return [pscustomobject]@{
            classification = 'managed-known-exact'
            targetExists = $true
            targetSha256 = $targetIdentity.rawSha256
            targetRawSha256 = $targetIdentity.rawSha256
            targetNormalizedTextSha256 = $targetIdentity.normalizedTextSha256
            templateSha256 = $templateIdentity.rawSha256
            templateRawSha256 = $templateIdentity.rawSha256
            templateNormalizedTextSha256 = $templateIdentity.normalizedTextSha256
            normalizationProfile = $script:NormalizationProfile
            normalizationSupported = $targetIdentity.normalizationSupported
            normalizationReasonCode = $targetIdentity.reasonCode
            matchedTemplateVersion = [string]$knownExact[0].templateVersion
            difference = Get-PbBridgeManagedFileDifference -TargetPath $TargetPath -TemplatePath $TemplatePath
        }
    }

    $knownNormalized = @()
    if ($targetIdentity.normalizationSupported) {
        $knownNormalized = @($knownForPath | Where-Object {
            $_.PSObject.Properties.Name -contains 'normalizedTextSha256' -and
            -not [string]::IsNullOrWhiteSpace([string]$_.normalizedTextSha256) -and
            [string]$_.normalizationProfile -eq $script:NormalizationProfile -and
            [string]$_.normalizedTextSha256 -eq $targetIdentity.normalizedTextSha256
        })
    }
    if ($knownNormalized.Count -gt 0 -or
        ($targetIdentity.normalizationSupported -and
            $targetIdentity.normalizedTextSha256 -eq $templateIdentity.normalizedTextSha256)) {
        $matchedVersion = if ($knownNormalized.Count -gt 0) { [string]$knownNormalized[0].templateVersion } else { $script:ProductVersion }
        return [pscustomobject]@{
            classification = 'managed-known-format-variant'
            targetExists = $true
            targetSha256 = $targetIdentity.rawSha256
            targetRawSha256 = $targetIdentity.rawSha256
            targetNormalizedTextSha256 = $targetIdentity.normalizedTextSha256
            templateSha256 = $templateIdentity.rawSha256
            templateRawSha256 = $templateIdentity.rawSha256
            templateNormalizedTextSha256 = $templateIdentity.normalizedTextSha256
            normalizationProfile = $script:NormalizationProfile
            normalizationSupported = $true
            normalizationReasonCode = $null
            matchedTemplateVersion = $matchedVersion
            difference = Get-PbBridgeManagedFileDifference -TargetPath $TargetPath -TemplatePath $TemplatePath
        }
    }

    return [pscustomobject]@{
        classification = if ($knownForPath.Count -gt 0) { 'managed-modified' } else { 'unmanaged' }
        targetExists = $true
        targetSha256 = $targetIdentity.rawSha256
        targetRawSha256 = $targetIdentity.rawSha256
        targetNormalizedTextSha256 = $targetIdentity.normalizedTextSha256
        templateSha256 = $templateIdentity.rawSha256
        templateRawSha256 = $templateIdentity.rawSha256
        templateNormalizedTextSha256 = $templateIdentity.normalizedTextSha256
        normalizationProfile = $script:NormalizationProfile
        normalizationSupported = $targetIdentity.normalizationSupported
        normalizationReasonCode = $targetIdentity.reasonCode
        matchedTemplateVersion = $null
        difference = Get-PbBridgeManagedFileDifference -TargetPath $TargetPath -TemplatePath $TemplatePath
    }
}

function Test-PbBridgeMeaningfulOverride {
    param([AllowNull()]$Value)

    if ($null -eq $Value) { return $false }
    if ($Value -is [string]) { return -not [string]::IsNullOrWhiteSpace($Value) }
    return $true
}

function New-PbBridgeWorkspaceConfiguration {
    param(
        [Parameter(Mandatory = $true)][string]$TemplateRoot,
        [Parameter(Mandatory = $true)][string]$WorkspaceId,
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$PbwPath
    )

    $templatePath = Join-Path $TemplateRoot 'pbbridge-workspace.example.json'
    if (-not (Test-Path -LiteralPath $templatePath -PathType Leaf)) {
        throw "workspace-config-template-not-found: $templatePath"
    }

    $json = [System.IO.File]::ReadAllText($templatePath, [System.Text.Encoding]::UTF8)
    $json = $json.Replace('<workspace-id>', $WorkspaceId).Replace('<repo-relative-pbw-path>', $PbwPath)
    $template = $json | ConvertFrom-Json
    return [ordered]@{
        schemaName = [string]$template.schemaName
        schemaVersion = [int]$template.schemaVersion
        productVersion = $script:ProductVersion
        id = $WorkspaceId
        pbwPath = $PbwPath
        stateRoot = [string]$template.stateRoot
        manifestPath = [string]$template.manifestPath
        artifactRoot = [string]$template.artifactRoot
        resultRoot = [string]$template.resultRoot
        cacheRoot = [string]$template.cacheRoot
        policyPath = [string]$template.policyPath
        lockRoot = [string]$template.lockRoot
        recoveryRoot = [string]$template.recoveryRoot
        sourceLayout = [string]$template.sourceLayout
        scanScope = [string]$template.scanScope
        includeLibraries = @($template.includeLibraries)
        excludeLibraries = @($template.excludeLibraries)
        verifyPolicyMode = [string]$template.verifyPolicyMode
        resultRetentionDays = [int]$template.resultRetentionDays
    }
}

function Merge-PbBridgeWorkspaceConfiguration {
    param(
        [Parameter(Mandatory = $true)][System.Collections.IDictionary]$Configuration,
        [AllowNull()]$ExistingConfiguration,
        [Parameter(Mandatory = $true)][System.Collections.IDictionary]$Overrides,
        [switch]$PbwPathWasExplicit
    )

    foreach ($entry in @{
        'sourceLayout' = 'workspace.sourceLayout'
        'scanScope' = 'workspace.scanScope'
        'includeLibraries' = 'workspace.includeLibraries'
        'excludeLibraries' = 'workspace.excludeLibraries'
        'verifyPolicyMode' = 'workspace.verifyPolicyMode'
    }.GetEnumerator()) {
        if ($Overrides.Contains($entry.Value) -and (Test-PbBridgeMeaningfulOverride -Value $Overrides[$entry.Value])) {
            $Configuration[$entry.Key] = $Overrides[$entry.Value]
        }
    }

    if ($null -eq $ExistingConfiguration) { return }
    foreach ($propertyName in @(
        'pbwPath', 'stateRoot', 'manifestPath', 'artifactRoot', 'resultRoot', 'cacheRoot',
        'policyPath', 'lockRoot', 'recoveryRoot', 'sourceLayout', 'scanScope',
        'includeLibraries', 'excludeLibraries', 'verifyPolicyMode', 'resultRetentionDays', 'projectEncoding')) {
        if ($propertyName -eq 'pbwPath' -and $PbwPathWasExplicit) { continue }
        $property = $ExistingConfiguration.PSObject.Properties[$propertyName]
        # 旧配置可缺省或为 null，但必需字段的显式空白须保留给合并后的语义检查。
        if ($null -ne $property -and $null -ne $property.Value -and
            ($propertyName -in $script:RequiredWorkspaceTextFields -or (Test-PbBridgeMeaningfulOverride -Value $property.Value))) {
            $Configuration[$propertyName] = $property.Value
        }
    }
}

function Resolve-PbBridgePathInsideRoot {
    param(
        [Parameter(Mandatory = $true)][string]$Root,
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$ReasonCode
    )

    $rootFull = [System.IO.Path]::GetFullPath($Root).TrimEnd('\', '/')
    $pathFull = [System.IO.Path]::GetFullPath($Path)
    $prefix = $rootFull + [System.IO.Path]::DirectorySeparatorChar
    if (-not $pathFull.Equals($rootFull, [System.StringComparison]::OrdinalIgnoreCase) -and
        -not $pathFull.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "$ReasonCode`: $pathFull"
    }

    return $pathFull
}

function Get-PbBridgePowerShellAst {
    param([Parameter(Mandatory = $true)][string]$Path)

    $bytes = [System.IO.File]::ReadAllBytes($Path)
    try {
        if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) {
            $content = [System.Text.Encoding]::UTF8.GetString($bytes, 3, $bytes.Length - 3)
        }
        elseif ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE) {
            $content = [System.Text.Encoding]::Unicode.GetString($bytes, 2, $bytes.Length - 2)
        }
        elseif ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFE -and $bytes[1] -eq 0xFF) {
            $content = [System.Text.Encoding]::BigEndianUnicode.GetString($bytes, 2, $bytes.Length - 2)
        }
        else {
            $content = [System.Text.UTF8Encoding]::new($false, $true).GetString($bytes)
        }
    }
    catch [System.Text.DecoderFallbackException] {
        $content = [System.Text.Encoding]::Default.GetString($bytes)
    }

    $tokens = $null
    $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseInput($content, $Path, [ref]$tokens, [ref]$errors)
    [pscustomobject]@{
        ast = $ast
        errors = @($errors | ForEach-Object {
            [pscustomobject]@{
                message = $_.Message
                line = $_.Extent.StartLineNumber
                column = $_.Extent.StartColumnNumber
                text = $_.Extent.Text
            }
        })
    }
}

function Get-PbBridgeStaticAstValue {
    param([Parameter(Mandatory = $true)][System.Management.Automation.Language.Ast]$Expression)

    if ($Expression -is [System.Management.Automation.Language.VariableExpressionAst]) {
        $name = $Expression.VariablePath.UserPath
        if ($name -eq 'null') { return [pscustomobject]@{ success = $true; value = $null; reasonCode = $null } }
        if ($name -eq 'true') { return [pscustomobject]@{ success = $true; value = $true; reasonCode = $null } }
        if ($name -eq 'false') { return [pscustomobject]@{ success = $true; value = $false; reasonCode = $null } }
    }

    $unsafeNodes = @($Expression.FindAll({
        param($node)
        $node -is [System.Management.Automation.Language.CommandAst] -or
        $node -is [System.Management.Automation.Language.ScriptBlockExpressionAst] -or
        $node -is [System.Management.Automation.Language.MemberExpressionAst] -or
        $node -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -or
        $node -is [System.Management.Automation.Language.BinaryExpressionAst] -or
        $node -is [System.Management.Automation.Language.HashtableAst] -or
        ($node -is [System.Management.Automation.Language.VariableExpressionAst] -and
            $node.VariablePath.UserPath -notin @('null', 'true', 'false'))
    }, $true))
    if ($unsafeNodes.Count -gt 0) {
        return [pscustomobject]@{ success = $false; value = $null; reasonCode = 'dynamic-default-expression' }
    }

    try {
        $value = $Expression.SafeGetValue()
    }
    catch {
        return [pscustomobject]@{ success = $false; value = $null; reasonCode = 'static-value-not-provable' }
    }

    $values = if ($value -is [System.Array]) { @($value) } else { @($value) }
    foreach ($item in $values) {
        if ($null -ne $item -and
            $item -isnot [string] -and
            $item -isnot [bool] -and
            $item -isnot [byte] -and
            $item -isnot [int16] -and
            $item -isnot [int32] -and
            $item -isnot [int64] -and
            $item -isnot [decimal] -and
            $item -isnot [double]) {
            return [pscustomobject]@{ success = $false; value = $null; reasonCode = 'unsupported-static-value-type' }
        }
    }

    return [pscustomobject]@{ success = $true; value = $value; reasonCode = $null }
}

function Get-PbBridgeAstCommandNames {
    param([Parameter(Mandatory = $true)][System.Management.Automation.Language.Ast]$Ast)

    return @($Ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true) |
        ForEach-Object { $_.GetCommandName() } |
        Where-Object { -not [string]::IsNullOrWhiteSpace($_) } |
        Sort-Object -Unique)
}

function Get-PbBridgeWrapperScan {
    param(
        [Parameter(Mandatory = $true)][string]$TargetPath,
        [Parameter(Mandatory = $true)][string]$TemplatePath,
        [Parameter(Mandatory = $true)][string]$TargetRelativePath
    )

    $manual = New-Object System.Collections.Generic.List[object]
    $mappings = New-Object System.Collections.Generic.List[object]
    $targetParse = Get-PbBridgePowerShellAst -Path $TargetPath
    if ($targetParse.errors.Count -gt 0) {
        foreach ($error in $targetParse.errors) {
            $manual.Add([pscustomobject]@{
                file = $TargetRelativePath
                code = 'legacy-wrapper-syntax-invalid'
                message = $error.message
                line = $error.line
                column = $error.column
            })
        }
        return [pscustomobject]@{ mappings = $mappings.ToArray(); manual = $manual.ToArray() }
    }

    $templateParse = Get-PbBridgePowerShellAst -Path $TemplatePath
    if ($templateParse.errors.Count -gt 0) {
        foreach ($error in $templateParse.errors) {
            $manual.Add([pscustomobject]@{
                file = $TargetRelativePath
                code = 'candidate-template-syntax-invalid'
                message = $error.message
                line = $error.line
                column = $error.column
            })
        }
        return [pscustomobject]@{ mappings = $mappings.ToArray(); manual = $manual.ToArray() }
    }

    $targetFunctions = @($targetParse.ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true) |
        ForEach-Object { $_.Name } | Sort-Object -Unique)
    $templateFunctions = @($templateParse.ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true) |
        ForEach-Object { $_.Name } | Sort-Object -Unique)
    foreach ($name in @($targetFunctions | Where-Object { $_ -notin $templateFunctions })) {
        $manual.Add([pscustomobject]@{
            file = $TargetRelativePath
            code = 'custom-function-detected'
            message = "受管 wrapper 包含模板外函数：$name。请迁入受支持 hook 或独立非受管脚本。"
            line = $null
            column = $null
        })
    }

    $templateCommands = @(Get-PbBridgeAstCommandNames -Ast $templateParse.ast)
    foreach ($name in @(Get-PbBridgeAstCommandNames -Ast $targetParse.ast | Where-Object { $_ -notin $templateCommands })) {
        $manual.Add([pscustomobject]@{
            file = $TargetRelativePath
            code = 'custom-execution-logic-detected'
            message = "受管 wrapper 包含模板外命令：$name。请迁入受支持 hook 或独立非受管脚本。"
            line = $null
            column = $null
        })
    }

    $parameters = @($targetParse.ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.ParameterAst] }, $true))
    foreach ($parameter in $parameters) {
        $name = $parameter.Name.VariablePath.UserPath
        if (-not $script:ApprovedMappings.Contains($name) -or $null -eq $parameter.DefaultValue) {
            continue
        }

        $extracted = Get-PbBridgeStaticAstValue -Expression $parameter.DefaultValue
        if (-not $extracted.success) {
            $manual.Add([pscustomobject]@{
                file = $TargetRelativePath
                code = $extracted.reasonCode
                message = "参数 $name 的默认值无法静态迁移；迁移器不会执行或复制该表达式。"
                line = $parameter.Extent.StartLineNumber
                column = $parameter.Extent.StartColumnNumber
            })
            continue
        }

        $mappings.Add([pscustomobject]@{
            file = $TargetRelativePath
            parameter = $name
            configPath = $script:ApprovedMappings[$name]
            value = $extracted.value
            sourceText = $parameter.DefaultValue.Extent.Text
        })
    }

    return [pscustomobject]@{ mappings = $mappings.ToArray(); manual = $manual.ToArray() }
}

function Test-PbBridgeCandidateWorkspaceContext {
    param([string]$CliPath, [string]$StagingRoot, [string]$WorkspaceId, [string]$WorkspaceConfigPath)

    $issue = [ordered]@{
        code = 'workspace-context-resolver-rejected'
        fieldPath = 'workspace'
        path = $WorkspaceConfigPath
        line = $null
        column = $null
        message = 'Core workspace resolver 拒绝候选配置。'
        cliExitCode = $null
        cliErrorCode = $null
    }

    $info = [Diagnostics.ProcessStartInfo]::new($CliPath)
    # 沿用调用方的文件系统目录。staging 通过参数传入，避免长路径导致进程无法启动。
    $info.WorkingDirectory = (Get-Location -PSProvider FileSystem).ProviderPath
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $info.StandardOutputEncoding = [Text.Encoding]::UTF8
    $info.StandardErrorEncoding = [Text.Encoding]::UTF8
    foreach ($argument in @('workspace', 'context', '--repo-root', $StagingRoot, '--workspace', $WorkspaceId)) {
        $info.ArgumentList.Add($argument)
    }
    try {
        $process = [Diagnostics.Process]::Start($info)
    }
    catch {
        $issue.message = "无法启动配套 CLI 的 workspace context 查询：$($_.Exception.Message)"
        return [pscustomobject]$issue
    }
    try {
        $stdout = $process.StandardOutput.ReadToEndAsync()
        $stderr = $process.StandardError.ReadToEndAsync()
        $process.WaitForExit()
        $issue.cliExitCode = $process.ExitCode
        $output = $stdout.GetAwaiter().GetResult()
        $diagnostic = $stderr.GetAwaiter().GetResult().Trim()
        if ($diagnostic) { Write-Verbose $diagnostic }
    }
    finally { $process.Dispose() }

    $document = $null
    try {
        $document = [System.Text.Json.JsonDocument]::Parse($output)
    }
    catch [System.Text.Json.JsonException] {
        if ($issue.cliExitCode -eq 0) {
            $issue.code = 'workspace-context-resolver-json-invalid'
            $issue.message = "Core workspace resolver 未返回有效的 JSON：$($_.Exception.Message)"
            return [pscustomobject]$issue
        }
    }

    try {
        $hasObject = $null -ne $document -and $document.RootElement.ValueKind -eq [System.Text.Json.JsonValueKind]::Object
        if ($issue.cliExitCode -ne 0) {
            if ($hasObject) {
                $response = $document.RootElement
                # JSON 的外形可解析时，个别字段仍可能包含无法解码的转义字符。
                try {
                    $errorCode = Get-PbBridgePolicyJsonString -Element $response -Name 'errorCode'
                    if (-not [string]::IsNullOrWhiteSpace($errorCode)) { $issue.cliErrorCode = $errorCode }
                }
                catch [InvalidOperationException] { Write-Verbose "无法解码 workspace context 的 errorCode：$($_.Exception.Message)" }
                try {
                    $errorText = Get-PbBridgePolicyJsonString -Element $response -Name 'error'
                    if (-not [string]::IsNullOrWhiteSpace($errorText)) { $diagnostic = $errorText.Trim() }
                }
                catch [InvalidOperationException] { Write-Verbose "无法解码 workspace context 的 error：$($_.Exception.Message)" }
            }
            if ($diagnostic) {
                $summary = ($diagnostic -split '\r\n|\n|\r', 2)[0]
                if ($summary.Length -gt 512) { $summary = $summary.Substring(0, 512) + '…' }
                $issue.message = "Core workspace resolver 拒绝候选配置：$summary"
            }
        }
        else {
            if ($hasObject) {
                $response = $document.RootElement
                try {
                    $resolvedWorkspaceId = Get-PbBridgePolicyJsonString -Element $response -Name 'workspaceId'
                    $manifestPath = Get-PbBridgePolicyJsonString -Element $response -Name 'manifestPath'
                    $manifestSource = Get-PbBridgePolicyJsonString -Element $response -Name 'manifestSelectionSource'
                }
                catch [InvalidOperationException] {
                    $issue.code = 'workspace-context-resolver-json-invalid'
                    $issue.message = "Core workspace resolver 返回的工作区证据无法解码：$($_.Exception.Message)"
                    return [pscustomobject]$issue
                }
                if (-not [string]::IsNullOrWhiteSpace($resolvedWorkspaceId) -and
                    -not [string]::IsNullOrWhiteSpace($manifestPath) -and
                    -not [string]::IsNullOrWhiteSpace($manifestSource) -and
                    [string]::Equals($resolvedWorkspaceId, $WorkspaceId, [StringComparison]::OrdinalIgnoreCase)) {
                    return
                }
            }
            $issue.code = 'workspace-context-resolver-evidence-invalid'
            $issue.message = 'Core workspace resolver 未返回匹配的工作区身份及完整的 Manifest 选择证据。'
        }
    }
    finally {
        if ($null -ne $document) { $document.Dispose() }
    }

    return [pscustomobject]$issue
}

function Test-PbBridgeCandidateTree {
    param(
        [Parameter(Mandatory = $true)][string]$StagingRoot,
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [Parameter(Mandatory = $true)][string]$WorkspaceId,
        [Parameter(Mandatory = $true)][string]$TemplateManifestPath,
        [Parameter(Mandatory = $true)][string]$ToolkitRoot,
        [string[]]$PreservedRelativePath = @()
    )

    $issues = New-Object System.Collections.Generic.List[object]
    $preservedPaths = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($relativePath in @($PreservedRelativePath)) {
        [void]$preservedPaths.Add(([string]$relativePath).Replace('\', '/'))
    }
    foreach ($file in @(Get-ChildItem -LiteralPath $StagingRoot -Recurse -File | Where-Object { $_.Extension -in @('.ps1', '.psm1') })) {
        $relativePath = $file.FullName.Substring($StagingRoot.TrimEnd('\', '/').Length).TrimStart('\', '/').Replace('\', '/')
        if ($preservedPaths.Contains($relativePath)) { continue }
        $parsed = Get-PbBridgePowerShellAst -Path $file.FullName
        foreach ($error in $parsed.errors) {
            $issues.Add([pscustomobject]@{
                code = 'candidate-syntax-invalid'
                path = $file.FullName
                line = $error.line
                column = $error.column
                message = $error.message
            })
        }
    }

    try {
        $templateManifest = Get-Content -LiteralPath $TemplateManifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $bootstrapFiles = @($templateManifest.managedFiles | Where-Object { $_.PSObject.Properties.Name -contains 'assetGroup' -and [string]$_.assetGroup -eq 'migration-bootstrap' })
        if ($bootstrapFiles.Count -ne 2) {
            $issues.Add([pscustomobject]@{ code = 'template-migration-bootstrap-pair-incomplete'; path = $TemplateManifestPath; line = $null; column = $null; message = 'migration-bootstrap manifest 必须且只能声明入口与模块两个成员。' })
        }
        else {
            $bootstrapCandidates = @($bootstrapFiles | ForEach-Object {
                $stagingPath = Join-Path $StagingRoot ([string]$_.targetPath)
                $installedPath = Join-Path $ProjectRoot ([string]$_.targetPath)
                $candidatePath = if (Test-Path -LiteralPath $stagingPath -PathType Leaf) { $stagingPath } else { $installedPath }
                [pscustomobject]@{
                    Manifest = $_
                    Path = $candidatePath
                    Exists = (Test-Path -LiteralPath $candidatePath -PathType Leaf)
                    Source = if ([string]::Equals($candidatePath, $stagingPath, [StringComparison]::OrdinalIgnoreCase)) { 'staging' } else { 'installed-current' }
                }
            })
            if (@($bootstrapCandidates | Where-Object { -not $_.Exists }).Count -gt 0) {
                $issues.Add([pscustomobject]@{ code = 'template-migration-bootstrap-pair-incomplete'; path = $StagingRoot; line = $null; column = $null; message = 'migration-bootstrap 候选缺少入口或模块，禁止半安装。' })
            }
            else {
                foreach ($candidate in $bootstrapCandidates) {
                    $canonicalPath = Join-Path (Split-Path -Parent $TemplateManifestPath) ([string]$candidate.Manifest.templatePath)
                    if ((Get-PbBridgeSha256 -Path $candidate.Path) -ne (Get-PbBridgeSha256 -Path $canonicalPath)) {
                        $issues.Add([pscustomobject]@{ code = 'template-migration-bootstrap-pair-version-mismatch'; path = $candidate.Path; line = $null; column = $null; message = 'migration-bootstrap 候选哈希与当前 canonical 模板不一致。' })
                    }
                }
                $entryPath = [string](@($bootstrapCandidates | Where-Object { [string]$_.Manifest.targetPath -eq 'scripts/pbbridge-template-migrate.ps1' })[0].Path)
                $modulePath = [string](@($bootstrapCandidates | Where-Object { [string]$_.Manifest.targetPath -eq 'scripts/PbBridge.TemplateMigration.psm1' })[0].Path)
                $entryText = Get-Content -LiteralPath $entryPath -Raw -Encoding UTF8
                $moduleText = Get-Content -LiteralPath $modulePath -Raw -Encoding UTF8
                $entryVersion = if ($entryText -match "(?m)ProductVersion\s*=\s*'([^']+)'") { $Matches[1] } else { $null }
                $moduleVersion = if ($moduleText -match "(?m)ProductVersion\s*=\s*'([^']+)'") { $Matches[1] } else { $null }
                if ($entryVersion -ne $script:ProductVersion -or $moduleVersion -ne $script:ProductVersion -or $entryVersion -ne $moduleVersion -or
                    $entryText -notmatch 'Join-Path\s+\$PSScriptRoot\s+''PbBridge\.TemplateMigration\.psm1''') {
                    $issues.Add([pscustomobject]@{ code = 'template-migration-bootstrap-pair-version-mismatch'; path = $entryPath; line = $null; column = $null; message = 'migration-bootstrap 入口与模块的版本或同目录加载握手不一致。' })
                }
            }
        }
    }
    catch {
        $issues.Add([pscustomobject]@{ code = 'template-migration-bootstrap-pair-incomplete'; path = $TemplateManifestPath; line = $null; column = $null; message = $_.Exception.Message })
    }

    $projectConfigPath = Join-Path $StagingRoot '.pbbridge\project.json'
    $workspaceConfigPath = Join-Path $StagingRoot (".pbbridge\workspaces\{0}\workspace.json" -f $WorkspaceId)
    try {
        $projectConfig = Get-Content -LiteralPath $projectConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($projectConfig.schemaName -ne 'pbbridge-project-config' -or
            $projectConfig.schemaVersion -ne 7 -or
            $projectConfig.productVersion -ne $script:ProductVersion) {
            $issues.Add([pscustomobject]@{ code = 'project-config-contract-invalid'; path = $projectConfigPath; line = $null; column = $null; message = 'project.json 必须使用 V7 schema。' })
        }
    }
    catch {
        $issues.Add([pscustomobject]@{ code = 'project-config-json-invalid'; path = $projectConfigPath; line = $null; column = $null; message = $_.Exception.Message })
    }

    try {
        $workspaceConfig = Get-Content -LiteralPath $workspaceConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $propertyNames = @($workspaceConfig.PSObject.Properties.Name)
        $requiredProperties = @(
            'schemaName', 'schemaVersion', 'productVersion', 'id', 'pbwPath', 'stateRoot', 'manifestPath',
            'artifactRoot', 'resultRoot', 'cacheRoot', 'policyPath', 'lockRoot', 'recoveryRoot',
            'sourceLayout', 'scanScope', 'includeLibraries', 'excludeLibraries', 'verifyPolicyMode', 'resultRetentionDays')
        foreach ($propertyName in $requiredProperties) {
            if ($propertyNames -notcontains $propertyName) {
                $issues.Add([pscustomobject]@{ code = 'workspace-config-required-field-missing'; fieldPath = "workspace.$propertyName"; path = $workspaceConfigPath; line = $null; column = $null; message = "workspace.json 缺少必需字段：$propertyName。" })
            }
        }

        if ($workspaceConfig.schemaName -ne 'pbbridge-workspace-config' -or
            $workspaceConfig.schemaVersion -ne 7 -or
            $workspaceConfig.productVersion -ne $script:ProductVersion -or
            $workspaceConfig.id -ne $WorkspaceId -or
            [string]::IsNullOrWhiteSpace([string]$workspaceConfig.pbwPath) -or
            [System.IO.Path]::IsPathRooted([string]$workspaceConfig.pbwPath) -or
            ([string]$workspaceConfig.pbwPath).Split(@('\', '/')) -contains '..') {
            $issues.Add([pscustomobject]@{ code = 'workspace-config-contract-invalid'; fieldPath = 'workspace'; path = $workspaceConfigPath; line = $null; column = $null; message = 'workspace.json 的 V7 schema、id 或 pbwPath 无效。' })
        }

        if ($propertyNames -contains 'manifestPath' -and [string]::IsNullOrWhiteSpace([string]$workspaceConfig.manifestPath)) {
            $issues.Add([pscustomobject]@{ code = 'workspace-config-semantic-field-empty'; fieldPath = 'workspace.manifestPath'; path = $workspaceConfigPath; line = $null; column = $null; message = 'workspace.json 字段不能为空白：manifestPath。' })
        }
        foreach ($fieldName in @('stateRoot', 'manifestPath', 'artifactRoot', 'resultRoot', 'cacheRoot', 'policyPath', 'lockRoot', 'recoveryRoot')) {
            if ($propertyNames -contains $fieldName) {
                $pathValue = [string]$workspaceConfig.$fieldName
                if ([string]::IsNullOrWhiteSpace($pathValue) -or [System.IO.Path]::IsPathRooted($pathValue) -or $pathValue.Split(@('\', '/')) -contains '..') {
                    $issues.Add([pscustomobject]@{ code = 'workspace-config-path-invalid'; fieldPath = "workspace.$fieldName"; path = $workspaceConfigPath; line = $null; column = $null; message = "workspace.json 路径字段必须是 repo 内相对路径：$fieldName。" })
                }
            }
        }
        $enumDiagnosticCodes = [ordered]@{
            sourceLayout = 'workspace-config-source-layout-invalid'
            scanScope = 'workspace-config-scan-scope-invalid'
            verifyPolicyMode = 'workspace-config-verify-policy-invalid'
        }
        foreach ($fieldName in $enumDiagnosticCodes.Keys) {
            if ($propertyNames -notcontains $fieldName) { continue }
            $value = $workspaceConfig.$fieldName
            if ($null -eq $value -or ($value -is [string] -and [string]::IsNullOrWhiteSpace($value))) {
                $issues.Add([pscustomobject]@{ code = 'workspace-config-semantic-field-empty'; fieldPath = "workspace.$fieldName"; path = $workspaceConfigPath; line = $null; column = $null; message = "workspace.json 字段不能为空白：$fieldName。" })
                continue
            }
            if ($value -isnot [string] -or -not [System.Linq.Enumerable]::Contains[string]([string[]]$script:WorkspaceConfigurationValues[$fieldName], $value, [StringComparer]::Ordinal)) {
                $issues.Add([pscustomobject]@{ code = $enumDiagnosticCodes[$fieldName]; fieldPath = "workspace.$fieldName"; path = $workspaceConfigPath; line = $null; column = $null; message = "$fieldName 无效。" })
            }
        }
        if ($propertyNames -contains 'includeLibraries' -and $null -eq $workspaceConfig.includeLibraries) {
            $issues.Add([pscustomobject]@{ code = 'workspace-config-library-filter-null'; fieldPath = 'workspace.includeLibraries'; path = $workspaceConfigPath; line = $null; column = $null; message = 'includeLibraries 不能为 null。' })
        }
        if ($propertyNames -contains 'excludeLibraries' -and $null -eq $workspaceConfig.excludeLibraries) {
            $issues.Add([pscustomobject]@{ code = 'workspace-config-library-filter-null'; fieldPath = 'workspace.excludeLibraries'; path = $workspaceConfigPath; line = $null; column = $null; message = 'excludeLibraries 不能为 null。' })
        }
        if ($propertyNames -contains 'resultRetentionDays' -and [int]$workspaceConfig.resultRetentionDays -le 0) {
            $issues.Add([pscustomobject]@{ code = 'workspace-config-retention-invalid'; fieldPath = 'workspace.resultRetentionDays'; path = $workspaceConfigPath; line = $null; column = $null; message = 'resultRetentionDays 必须大于 0。' })
        }
    }
    catch {
        $issues.Add([pscustomobject]@{ code = 'workspace-config-json-invalid'; path = $workspaceConfigPath; line = $null; column = $null; message = $_.Exception.Message })
    }

    try {
        $manifest = Get-Content -LiteralPath $TemplateManifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($manifest.templateVersion -ne $script:ProductVersion) {
            $issues.Add([pscustomobject]@{ code = 'template-version-mismatch'; path = $TemplateManifestPath; line = $null; column = $null; message = "template manifest 必须为 $script:ProductVersion。" })
        }
    }
    catch {
        $issues.Add([pscustomobject]@{ code = 'template-manifest-invalid'; path = $TemplateManifestPath; line = $null; column = $null; message = $_.Exception.Message })
    }

    $cliPath = Join-Path $ToolkitRoot 'runtime\cli\win-x86\PbBridge.Cli.exe'
    if (Test-Path -LiteralPath $cliPath -PathType Leaf) {
        $resolverIssue = Test-PbBridgeCandidateWorkspaceContext -CliPath $cliPath -StagingRoot $StagingRoot `
            -WorkspaceId $WorkspaceId -WorkspaceConfigPath $workspaceConfigPath
        if ($null -ne $resolverIssue) { $issues.Add($resolverIssue) }
    }

    return $issues.ToArray()
}

function Restore-PbBridgeMigration {
    param([Parameter(Mandatory = $true)][AllowEmptyCollection()][object[]]$Entries)

    $errors = New-Object System.Collections.Generic.List[string]
    foreach ($entry in @($Entries | Sort-Object targetPath -Descending)) {
        try {
            if ($entry.existed) {
                $parent = Split-Path -Parent $entry.targetPath
                if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
                Copy-Item -LiteralPath $entry.backupPath -Destination $entry.targetPath -Force
            }
            elseif (Test-Path -LiteralPath $entry.targetPath) {
                Remove-Item -LiteralPath $entry.targetPath -Force
            }
        }
        catch {
            $errors.Add("$($entry.targetPath): $($_.Exception.Message)")
        }
    }

    return $errors.ToArray()
}

function Get-PbBridgeRecoveryObservation {
    param($Entry)

    $target = $null
    try {
        $target = Get-Item -LiteralPath $Entry.targetPath -Force
    }
    catch [System.Management.Automation.ItemNotFoundException] {
        # 原先缺失的路径必须实际不存在，目录或悬空链接也属于占用。
    }
    $restoredHash = if ($null -ne $target -and -not $target.PSIsContainer -and
        (Test-Path -LiteralPath $Entry.targetPath -PathType Leaf)) {
        Get-PbBridgeSha256 -Path $Entry.targetPath
    }
    [ordered]@{
        restoredRawSha256 = $restoredHash
        matchesOriginal = if ([bool]$Entry.existed) {
            [string]$Entry.originalSha256 -match '^[0-9a-fA-F]{64}$' -and $restoredHash -eq $Entry.originalSha256
        }
        else {
            $null -eq $target
        }
    }
}

function Write-PbBridgeJsonFile {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)]$Value,
        [int]$Depth = 30
    )

    $parent = Split-Path -Parent $Path
    if (-not [string]::IsNullOrWhiteSpace($parent) -and -not (Test-Path -LiteralPath $parent)) {
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
    }
    $json = $Value | ConvertTo-Json -Depth $Depth
    [System.IO.File]::WriteAllText($Path, $json + [Environment]::NewLine, [System.Text.UTF8Encoding]::new($false))
}

function Write-PbBridgeMigrationTerminalAudit {
    param([string]$Path, $Value)

    $temporaryPath = Join-Path ([IO.Path]::GetDirectoryName($Path)) ('.result.{0}.tmp' -f [guid]::NewGuid().ToString('N'))
    try {
        Write-PbBridgeJsonFile -Path $temporaryPath -Value $Value
        [IO.File]::Move($temporaryPath, $Path, $true)
    }
    finally {
        [IO.File]::Delete($temporaryPath)
    }
}

function Resolve-PbBridgeReportProtectedRoot {
    param([string]$Path)

    $full = [IO.Path]::GetFullPath($Path)
    $resolved = $null
    # 保留已清理的路径后缀，并继续查找更上层目录联接或符号链接。
    for ($current = $full; $current; $current = [IO.Path]::GetDirectoryName($current)) {
        try { $item = Get-Item -LiteralPath $current -Force -ErrorAction Stop }
        catch [System.Management.Automation.ItemNotFoundException] { continue }
        if ($null -eq $resolved) {
            $resolved = [IO.Path]::GetFullPath([IO.Path]::GetRelativePath($current, $full), $item.FullName)
        }
        if ($item.LinkTarget) {
            $suffix = [IO.Path]::GetRelativePath($item.FullName, $resolved)
            $target = Resolve-PbBridgeReportProtectedRoot ($item.ResolveLinkTarget($true).FullName)
            return [IO.Path]::GetFullPath($suffix, $target)
        }
    }
    return $resolved ?? $full
}

function Get-PbBridgeReportProtectedPaths {
    param([string]$ProjectRoot, [string]$ToolkitRoot, $Manifest)

    $migrationRoot = Join-Path $ProjectRoot '.pbbridge/local/migrations'
    Resolve-PbBridgeReportProtectedRoot $ToolkitRoot
    Join-Path $ProjectRoot '.pbbridge/PbBridge.Toolkit'
    foreach ($relative in @('.pbbridge/project.json', '.pbbridge/migration-policy.json')) {
        Join-Path $ProjectRoot $relative
    }
    Join-Path $MigrationRoot 'index.json'
    Join-Path $MigrationRoot 'transactions'
    foreach ($entry in (Get-PbBridgeMigrationIndex -MigrationRoot $MigrationRoot).entries) {
        Resolve-PbBridgeReportProtectedRoot ([string]$entry.transactionRoot)
    }
    foreach ($section in @('managedFiles', 'configurationTemplates')) {
        if ($Manifest.PSObject.Properties[$section]) {
            foreach ($entry in $Manifest.$section) {
                # workspace.json is checked for every workspace in the path check.
                if ([string]$entry.targetPath -notlike '*<workspace-id>*') { Join-Path $ProjectRoot ([string]$entry.targetPath) }
            }
        }
    }

    $git = Get-Command git -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    $PSNativeCommandUseErrorActionPreference = $false
    foreach ($root in @($ProjectRoot, $ToolkitRoot)) {
        if ($git -and [IO.Directory]::Exists($root)) {
            $directories = & $git.Source -C $root rev-parse --path-format=absolute --git-dir --git-common-dir 2>$null
            if ($LASTEXITCODE -eq 0) {
                foreach ($directory in $directories) { Resolve-PbBridgeReportProtectedRoot $directory }
                continue
            }
        }
        if (Test-Path -LiteralPath (Join-Path $root '.git')) { throw "无法解析 Git 管理目录：$root" }
    }
}

function Get-PbBridgeMigrationReportFile {
    param([string]$Path, [string]$ProjectRoot, [string[]]$ProtectedPaths)

    $relative = [IO.Path]::GetRelativePath($ProjectRoot, $Path).Replace('\', '/')
    if ($relative -eq '..' -or $relative.StartsWith('../') -or [IO.Path]::IsPathRooted($relative)) {
        throw "migration-output-outside-project: $Path"
    }
    if ([IO.Path]::GetExtension($Path) -ine '.json' -or $relative -match '(?:^|/)\.git(?:/|$)' -or
        $relative -match '^\.pbbridge/workspaces/[^/]+/workspace\.json(?:/|$)' -or
        ($IsWindows -and $relative -match '[:<>"|?*\x00-\x1f]|[. ](?:/|$)|(?:^|/)(?:CON|PRN|AUX|NUL|COM[1-9¹²³]|LPT[1-9¹²³])(?:[.]|/|$)')) {
        throw '路径必须指向独立的普通 JSON 文件。'
    }
    if ($ProtectedPaths.Count -gt 0) {
        # Get-Item 展开 Windows 短文件名，Git 返回的管理路径也可能使用长文件名。
        $comparisonPath = Join-Path (Get-Item -LiteralPath $ProjectRoot -Force).FullName $relative
        $separator = [IO.Path]::DirectorySeparatorChar
        foreach ($protected in $ProtectedPaths) {
            $full = [IO.Path]::GetFullPath($protected).TrimEnd('\', '/')
            if ($comparisonPath.Equals($full, [StringComparison]::OrdinalIgnoreCase) -or
                $comparisonPath.StartsWith($full + $separator, [StringComparison]::OrdinalIgnoreCase) -or
                $full.StartsWith($comparisonPath + $separator, [StringComparison]::OrdinalIgnoreCase)) {
                throw "路径与项目输入或审计位置重合：$full"
            }
        }
    }

    $file = $null
    for ($current = $Path; $current; $current = [IO.Path]::GetDirectoryName($current)) {
        # Get-Item can see a dangling link even when Test-Path reports it missing.
        try { $item = Get-Item -LiteralPath $current -Force -ErrorAction Stop }
        catch [System.Management.Automation.ItemNotFoundException] { continue }
        if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $item.LinkType) {
            throw "路径包含链接：$current"
        }
        if ($IsWindows -and $current.Length -gt $ProjectRoot.TrimEnd('\', '/').Length -and
            [IO.Path]::GetFileName($current) -ine $item.Name) {
            throw "路径包含文件系统别名：$current"
        }
        if ($current -eq $Path -and $item -is [IO.FileInfo] -and
            ($IsWindows -or $item.UnixMode.StartsWith('-'))) {
            $file = $item
        }
        elseif ($current -eq $Path -or $item -isnot [IO.DirectoryInfo]) {
            throw "路径或父路径的类型无效：$current"
        }
    }
    return $file
}

function Test-PbBridgeMigrationReportVersion {
    param([Text.Json.JsonElement]$Version)

    if ($Version.ValueKind -ne [Text.Json.JsonValueKind]::Number) { return $false }
    # 版本值只有一个非零数字 8，并且该数字经指数调整后必须在个位。
    $parts = $Version.GetRawText() -split '[eE]', 2
    $digits = $parts[0].Replace('.', '')
    if ($digits.Trim([char]'0') -cne '8') { return $false }
    $point = $parts[0].IndexOf('.')
    if ($point -lt 0) { $point = $digits.Length }
    $exponent = 0
    if ($parts.Count -eq 2 -and -not [int]::TryParse($parts[1], [Globalization.NumberStyles]::AllowLeadingSign,
            [Globalization.CultureInfo]::InvariantCulture, [ref]$exponent)) { return $false }
    return $exponent -eq ($digits.IndexOf('8') - $point + 1)
}

function Assert-PbBridgeExistingMigrationReport {
    param([IO.Stream]$Stream)

    $reader = [IO.StreamReader]::new($Stream, [Text.UTF8Encoding]::new($false, $true), $true, 1024, $true)
    try { $json = [Text.Json.JsonDocument]::Parse($reader.ReadToEnd()) }
    finally { $reader.Dispose() }
    try {
        $root = $json.RootElement
        $schema = [Text.Json.JsonElement]::new()
        $version = [Text.Json.JsonElement]::new()
        if ($root.ValueKind -ne [Text.Json.JsonValueKind]::Object -or
            -not $root.TryGetProperty('schemaName', [ref]$schema) -or
            $schema.ValueKind -ne [Text.Json.JsonValueKind]::String -or $schema.GetString() -cne 'pbbridge-v7-template-migration' -or
            -not $root.TryGetProperty('schemaVersion', [ref]$version) -or
            -not (Test-PbBridgeMigrationReportVersion $version)) {
            throw '已有文件必须为 pbbridge-v7-template-migration schemaVersion 8 报告。'
        }
    }
    finally { $json.Dispose() }
}

function Write-PbBridgeMigrationReport {
    param($Target, $Value)

    $path = $Target.Path
    try {
        $bytes = [Text.Encoding]::UTF8.GetBytes(($Value | ConvertTo-Json -Depth 30) + [Environment]::NewLine)
        $null = Get-PbBridgeMigrationReportFile -Path $path -ProjectRoot $Target.ProjectRoot -ProtectedPaths $Target.ProtectedPaths
        $parent = [IO.Path]::GetDirectoryName($path)
        if (-not $Target.Refresh -and -not [IO.Directory]::Exists($parent)) {
            $null = [IO.Directory]::CreateDirectory($parent)
            $null = Get-PbBridgeMigrationReportFile -Path $path -ProjectRoot $Target.ProjectRoot -ProtectedPaths $Target.ProtectedPaths
        }
        # 新目标如已被占用，CreateNew 会保留占用文件。刷新使用同一文件句柄检查并写入。
        $mode = if ($Target.Refresh) { [IO.FileMode]::Open } else { [IO.FileMode]::CreateNew }
        $stream = [IO.File]::Open($path, $mode, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
        try {
            if ($Target.Refresh) {
                Assert-PbBridgeExistingMigrationReport -Stream $stream
                $stream.SetLength(0)
                $stream.Position = 0
            }
            $stream.Write($bytes, 0, $bytes.Length)
        }
        finally { $stream.Dispose() }
    }
    catch { throw "migration-output-path-invalid: 导出失败 $path`: $($_.Exception.Message)" }
}

function Get-PbBridgeCanonicalHash {
    param([Parameter(Mandatory = $true)]$Value)

    $canonical = ConvertTo-PbBridgeCanonicalJson -Value $Value
    return Get-PbBridgeTextSha256 -Text $canonical
}

function Get-PbBridgeGovernancePath {
    param(
        [Parameter(Mandatory = $true)]$Value,
        [Parameter(Mandatory = $true)][string]$Context
    )

    $path = $null
    if ($Value -is [System.Collections.IDictionary]) {
        if (-not $Value.Contains('path')) { throw "governance-path-missing: $Context" }
        $path = [string]$Value['path']
    }
    else {
        $property = $Value.PSObject.Properties['path']
        if ($null -eq $property) { throw "governance-path-missing: $Context" }
        $path = [string]$property.Value
    }
    if ([string]::IsNullOrWhiteSpace($path)) { throw "governance-path-empty: $Context" }
    return $path
}

function Sort-PbBridgeGovernancePathItems {
    param(
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][object[]]$Items,
        [Parameter(Mandatory = $true)][string]$Context
    )

    $records = [System.Collections.Generic.List[object]]::new()
    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($item in @($Items)) {
        $path = Get-PbBridgeGovernancePath -Value $item -Context $Context
        if (-not $seen.Add($path)) { throw "governance-path-duplicate: $Context path=$path" }
        $records.Add([pscustomobject]@{ Path = $path; Value = $item })
    }
    $records.Sort([System.Comparison[object]]{
        param($left, $right)
        return [System.StringComparer]::Ordinal.Compare([string]$left.Path, [string]$right.Path)
    })
    return @($records | ForEach-Object { $_.Value })
}

function Test-PbBridgeGovernancePathItemsNormalized {
    param(
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][object[]]$Items,
        [Parameter(Mandatory = $true)][string]$Context
    )

    $previousPath = $null
    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($item in @($Items)) {
        $path = Get-PbBridgeGovernancePath -Value $item -Context $Context
        if (-not $seen.Add($path)) { throw "governance-path-duplicate: $Context path=$path" }
        if ($null -ne $previousPath -and [System.StringComparer]::Ordinal.Compare($previousPath, $path) -gt 0) {
            throw "governance-path-not-normalized: $Context path=$path"
        }
        $previousPath = $path
    }
    return $true
}

function New-PbBridgeMigrationPolicyIssue {
    param([string]$Code, $FieldPath, [string]$Message, [string]$Path = '.pbbridge/migration-policy.json')

    [pscustomobject]@{ code = $Code; path = $Path; fieldPath = $FieldPath; message = $Message }
}

function Get-PbBridgePolicyJsonProperty {
    param([System.Text.Json.JsonElement]$Element, [string]$Name)

    $value = [System.Text.Json.JsonElement]::new()
    $null = $Element.TryGetProperty($Name, [ref]$value)
    return $value
}

function Get-PbBridgePolicyJsonString {
    param([System.Text.Json.JsonElement]$Element, [string]$Name)

    $value = Get-PbBridgePolicyJsonProperty -Element $Element -Name $Name
    if ($value.ValueKind -eq [System.Text.Json.JsonValueKind]::String) { return $value.GetString() }
}

function Find-PbBridgePolicyFieldIssue {
    param([System.Text.Json.JsonElement]$Element, [string[]]$KnownFields, [string]$Prefix)

    $properties = @($Element.EnumerateObject())
    foreach ($field in $KnownFields) {
        $matches = @($properties | Where-Object { $field.Equals($_.Name, [StringComparison]::OrdinalIgnoreCase) })
        if ($matches.Count -gt 1) {
            return New-PbBridgeMigrationPolicyIssue 'migration-policy-field-conflict' ($Prefix + $field) "只保留一个名为 $field 的字段。"
        }
        if ($matches.Count -eq 1 -and -not $field.Equals($matches[0].Name, [StringComparison]::Ordinal)) {
            return New-PbBridgeMigrationPolicyIssue 'migration-policy-field-spelling' ($Prefix + $matches[0].Name) "将字段名改为 $field。"
        }
    }
}

function Read-PbBridgeBootstrapPolicyDocument {
    param([System.Text.Json.JsonElement]$Root, [string]$ProjectRoot, [System.Collections.Generic.List[object]]$Files)

    if ($Root.ValueKind -ne [System.Text.Json.JsonValueKind]::Object) {
        return New-PbBridgeMigrationPolicyIssue 'migration-policy-contract-invalid' '$' '将策略文档写成 JSON 对象。'
    }
    $issue = Find-PbBridgePolicyFieldIssue -Element $Root -KnownFields @('schemaName', 'schemaVersion', 'files', 'productVersion') -Prefix ''
    if ($null -ne $issue) { return $issue }
    $schemaName = Get-PbBridgePolicyJsonString -Element $Root -Name 'schemaName'
    if (-not [string]::Equals($schemaName, 'pbbridge-template-migration-policy', [StringComparison]::Ordinal)) {
        return New-PbBridgeMigrationPolicyIssue 'migration-policy-contract-invalid' 'schemaName' '将 schemaName 设为 pbbridge-template-migration-policy。'
    }
    $version = Get-PbBridgePolicyJsonProperty -Element $Root -Name 'schemaVersion'
    if ($version.ValueKind -ne [System.Text.Json.JsonValueKind]::Number -or $version.GetRawText() -cne '1') {
        return New-PbBridgeMigrationPolicyIssue 'migration-policy-contract-invalid' 'schemaVersion' '将 schemaVersion 设为 JSON 整数 1。'
    }
    $entries = Get-PbBridgePolicyJsonProperty -Element $Root -Name 'files'
    if ($entries.ValueKind -ne [System.Text.Json.JsonValueKind]::Array) {
        return New-PbBridgeMigrationPolicyIssue 'migration-policy-contract-invalid' 'files' '将 files 写成 JSON 数组。'
    }

    $seen = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($entry in $entries.EnumerateArray()) {
        $field = "files[$($Files.Count)]"
        if ($entry.ValueKind -ne [System.Text.Json.JsonValueKind]::Object) {
            return New-PbBridgeMigrationPolicyIssue 'migration-policy-entry-invalid' $field '将文件条目写成 JSON 对象。'
        }
        $issue = Find-PbBridgePolicyFieldIssue -Element $entry -KnownFields @('path', 'ownership', 'action', 'reason') -Prefix "$field."
        if ($null -ne $issue) { return $issue }
        $path = Get-PbBridgePolicyJsonString -Element $entry -Name 'path'
        if ($null -ne $path) { $path = $path.Trim().Replace('\', '/') }
        if ([string]::IsNullOrEmpty($path) -or [IO.Path]::IsPathRooted($path) -or $path -cmatch '^[a-zA-Z]:' -or
            $path.IndexOfAny([char[]]@('*', '?', '[', ']', [char]0)) -ge 0 -or
            @($path.Split('/') | Where-Object {
                $_.Length -eq 0 -or [string]::Equals($_, '.', [StringComparison]::Ordinal) -or
                    [string]::Equals($_, '..', [StringComparison]::Ordinal)
            }).Count -gt 0) {
            return New-PbBridgeMigrationPolicyIssue 'migration-policy-path-invalid' "$field.path" '填写无 glob、无越界的规范仓库相对文件路径。'
        }
        if (-not $seen.Add($path)) {
            return New-PbBridgeMigrationPolicyIssue 'migration-policy-path-conflict' "$field.path" '每个路径只保留一条声明，路径比较忽略大小写。'
        }
        if ([IO.Directory]::Exists([IO.Path]::Combine($ProjectRoot, $path))) {
            return New-PbBridgeMigrationPolicyIssue 'migration-policy-directory-not-allowed' "$field.path" '声明具体文件，删除目录级声明。'
        }
        $ownership = Get-PbBridgePolicyJsonString -Element $entry -Name 'ownership'
        if (-not [string]::Equals($ownership, 'project-custom', [StringComparison]::OrdinalIgnoreCase)) {
            return New-PbBridgeMigrationPolicyIssue 'migration-policy-action-invalid' "$field.ownership" '将 ownership 设为 project-custom。'
        }
        $action = Get-PbBridgePolicyJsonString -Element $entry -Name 'action'
        if (-not [string]::Equals($action, 'preserve', [StringComparison]::OrdinalIgnoreCase)) {
            return New-PbBridgeMigrationPolicyIssue 'migration-policy-action-invalid' "$field.action" '将 action 设为 preserve。'
        }
        $reason = Get-PbBridgePolicyJsonString -Element $entry -Name 'reason'
        if ((Get-PbBridgePolicyJsonProperty -Element $entry -Name 'reason').ValueKind -ne [System.Text.Json.JsonValueKind]::Undefined -and
            [string]::IsNullOrWhiteSpace($reason)) {
            return New-PbBridgeMigrationPolicyIssue 'migration-policy-reason-empty' "$field.reason" '省略 reason 或填写非空白字符串。'
        }

        $Files.Add([ordered]@{ path = $path; ownership = 'project-custom'; action = 'preserve'; reason = $reason })
    }
}

function Read-PbBridgeBootstrapMigrationPolicy {
    param([string]$ProjectRoot, [string]$PolicyPath)

    $result = [pscustomobject]@{ path = $PolicyPath; exists = $true; files = @(); policyHash = $null; issues = @() }
    $text = $null
    try {
        $text = [IO.File]::ReadAllText($PolicyPath, [Text.UTF8Encoding]::new($false, $true))
    }
    catch [IO.FileNotFoundException], [IO.DirectoryNotFoundException] {
        $result.exists = $false
    }
    catch [Text.DecoderFallbackException] {
        $result.issues = @(New-PbBridgeMigrationPolicyIssue 'migration-policy-json-invalid' $null '将策略文件保存为有效的 UTF-8 JSON。')
    }
    catch [IO.IOException], [UnauthorizedAccessException] {
        $result.issues = @(New-PbBridgeMigrationPolicyIssue 'migration-policy-read-failed' $null '确认策略路径指向可读取的文件，再重试。')
    }
    if ($result.issues.Count -gt 0) { return $result }

    $files = [System.Collections.Generic.List[object]]::new()
    if ($result.exists) {
        try {
            # 保留原始 JSON 类型和属性，包括重复键以及形似日期的字符串。
            $document = [System.Text.Json.JsonDocument]::Parse($text)
            try {
                $result.issues = @(Read-PbBridgeBootstrapPolicyDocument -Root $document.RootElement -ProjectRoot $ProjectRoot -Files $files)
            }
            finally { $document.Dispose() }
        }
        catch [System.Text.Json.JsonException], [InvalidOperationException] {
            $result.issues = @(New-PbBridgeMigrationPolicyIssue 'migration-policy-json-invalid' $null '修复策略文件中的 JSON 语法或字符串编码。')
        }
    }
    if ($result.issues.Count -eq 0) {
        $result.files = @(Sort-PbBridgeGovernancePathItems -Items $files.ToArray() -Context 'migration-policy')
        $result.policyHash = Get-PbBridgeCanonicalHash -Value ([ordered]@{
            schemaName = 'pbbridge-template-migration-policy'
            schemaVersion = 1
            files = $result.files
        })
    }
    return $result
}

function Read-PbBridgeMigrationPolicy {
    param([Parameter(Mandatory)][string]$ProjectRoot, [Parameter(Mandatory)][string]$ToolkitRoot)

    $policyPath = Join-Path $ProjectRoot '.pbbridge/migration-policy.json'
    $cliPath = Join-Path $ToolkitRoot 'runtime/cli/win-x86/PbBridge.Cli.exe'
    if (-not (Test-Path -LiteralPath $cliPath)) {
        return Read-PbBridgeBootstrapMigrationPolicy -ProjectRoot $ProjectRoot -PolicyPath $policyPath
    }

    $result = [pscustomobject]@{ path = $policyPath; exists = [IO.File]::Exists($policyPath); files = @(); policyHash = $null; issues = @() }
    try {
        $info = [Diagnostics.ProcessStartInfo]::new($cliPath)
        $info.WorkingDirectory = $ProjectRoot
        $info.UseShellExecute = $false
        $info.CreateNoWindow = $true
        $info.RedirectStandardOutput = $true
        $info.RedirectStandardError = $true
        $info.StandardOutputEncoding = [Text.Encoding]::UTF8
        $info.StandardErrorEncoding = [Text.Encoding]::UTF8
        foreach ($argument in @('toolkit', 'migration-policy', 'inspect', '--repo-root', $ProjectRoot)) {
            $info.ArgumentList.Add($argument)
        }
        Write-Verbose "检查迁移策略时使用 CLI：$cliPath"
        $process = [Diagnostics.Process]::Start($info)
        try {
            $stdout = $process.StandardOutput.ReadToEndAsync()
            $stderr = $process.StandardError.ReadToEndAsync()
            if (-not $process.WaitForExit(20000)) {
                $process.Kill($true)
                $process.WaitForExit()
                throw '策略查询超时。'
            }
            $exitCode = $process.ExitCode
            $output = $stdout.GetAwaiter().GetResult()
            $diagnostic = $stderr.GetAwaiter().GetResult()
            if ($diagnostic) { Write-Verbose $diagnostic.Trim() }
        }
        finally { $process.Dispose() }

        $document = [System.Text.Json.JsonDocument]::Parse($output)
        try {
            $response = $document.RootElement
            if ($exitCode -ne 0) {
                $errorCode = Get-PbBridgePolicyJsonString -Element $response -Name 'errorCode'
                $command = Get-PbBridgePolicyJsonString -Element $response -Name 'command'
                if ($errorCode -ceq 'UNSUPPORTED_COMMAND' -and -not [string]::IsNullOrWhiteSpace($command)) {
                    $result.issues = @(New-PbBridgeMigrationPolicyIssue 'migration-policy-cli-unsupported' $null "CLI 不支持策略查询（退出码 $exitCode），请使用同一份配套 Toolkit 中的迁移模块与 CLI。" $cliPath)
                    return $result
                }
                if ($errorCode -cne 'MIGRATION_POLICY_INVALID' -or $command -cne 'toolkit-migration-policy-inspect') {
                    throw "策略查询异常退出（退出码 $exitCode，错误码 $errorCode）。"
                }
            }

            $issues = @(foreach ($issue in $response.GetProperty('issues').EnumerateArray()) {
                $code = $issue.GetProperty('code').GetString()
                $path = $issue.GetProperty('path').GetString()
                $message = $issue.GetProperty('message').GetString()
                if (-not $code -or -not $path -or -not $message) { throw '策略查询的诊断缺少必要字段。' }
                New-PbBridgeMigrationPolicyIssue $code (Get-PbBridgePolicyJsonString -Element $issue -Name 'fieldPath') $message $path
            })
            $exists = $response.GetProperty('exists').GetBoolean()
            $policyHash = $response.GetProperty('policyHash').GetString()
            $files = $response.GetProperty('files')
            if ($exitCode -ne 0) {
                if ($policyHash -or $files.GetArrayLength() -ne 0 -or $issues.Count -eq 0) { throw '策略查询的拒绝结果无效。' }
                $result.exists = $exists
                $result.issues = $issues
                return $result
            }
            if ($policyHash -cnotmatch '^[0-9a-f]{64}$' -or $issues.Count -ne 0) { throw '策略查询缺少有效哈希或包含意外诊断。' }

            # 直接读取 JSON 字符串，兼容 PowerShell 7.4，避免日期推断。
            $result.files = @(foreach ($entry in $files.EnumerateArray()) {
                $path = $entry.GetProperty('path').GetString()
                $ownership = $entry.GetProperty('ownership').GetString()
                $action = $entry.GetProperty('action').GetString()
                if (-not $path -or $ownership -cne 'project-custom' -or $action -cne 'preserve') { throw '策略查询返回无效的规范化条目。' }
                [ordered]@{ path = $path; ownership = $ownership; action = $action; reason = $entry.GetProperty('reason').GetString() }
            })
            $result.exists = $exists
            $result.policyHash = $policyHash
        }
        finally { $document.Dispose() }
    }
    catch {
        $result.files = @()
        $result.issues = @(New-PbBridgeMigrationPolicyIssue 'migration-policy-cli-failed' $null "配套 CLI 策略查询失败：$($_.Exception.Message) 请核对 Toolkit 的 CLI 后重试。" $cliPath)
    }
    return $result
}

function Get-PbBridgeMigrationIndex {
    param([Parameter(Mandatory = $true)][string]$MigrationRoot)

    $indexPath = Join-Path $MigrationRoot 'index.json'
    if (-not (Test-Path -LiteralPath $indexPath -PathType Leaf)) {
        return [pscustomobject]@{ path = $indexPath; entries = @() }
    }
    try {
        $document = [System.IO.File]::ReadAllText($indexPath, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
        if ([string]$document.schemaName -ne 'pbbridge-template-migration-index' -or [int]$document.schemaVersion -ne 8) {
            throw 'migration-index-contract-invalid'
        }
        return [pscustomobject]@{ path = $indexPath; entries = @($document.entries) }
    }
    catch {
        throw "migration-index-invalid: $indexPath`: $($_.Exception.Message)"
    }
}

function Save-PbBridgeMigrationIndex {
    param(
        [Parameter(Mandatory = $true)][string]$MigrationRoot,
        [Parameter(Mandatory = $true)][string]$PlanHash,
        [Parameter(Mandatory = $true)][string]$MigrationId,
        [Parameter(Mandatory = $true)][string]$TransactionRoot
    )

    $index = Get-PbBridgeMigrationIndex -MigrationRoot $MigrationRoot
    $entries = New-Object System.Collections.Generic.List[object]
    foreach ($entry in @($index.entries | Where-Object { [string]$_.transactionRoot -ne $TransactionRoot })) {
        $entries.Add($entry)
    }
    $entries.Add([ordered]@{
        planHash = $PlanHash
        migrationId = $MigrationId
        transactionRoot = $TransactionRoot
        updatedAt = [DateTimeOffset]::UtcNow.ToString('O')
    })
    $document = [ordered]@{
        schemaName = 'pbbridge-template-migration-index'
        schemaVersion = 8
        productVersion = $script:ProductVersion
        entries = @($entries.ToArray() | Sort-Object planHash)
    }
    Write-PbBridgeJsonFile -Path $index.path -Value $document
    return $document
}

function Resolve-PbBridgeTransactionForPlan {
    param(
        [Parameter(Mandatory = $true)][string]$MigrationRoot,
        [Parameter(Mandatory = $true)][string]$PlanHash
    )

    $index = Get-PbBridgeMigrationIndex -MigrationRoot $MigrationRoot
    $entry = @($index.entries | Where-Object { [string]$_.planHash -eq $PlanHash } | Sort-Object updatedAt -Descending | Where-Object {
        $resultPath = Join-Path ([string]$_.transactionRoot) 'result.json'
        if (-not (Test-Path -LiteralPath $resultPath -PathType Leaf) -or
            (Test-Path -LiteralPath (Join-Path ([string]$_.transactionRoot) 'recovery-manifest.json'))) { return $false }
        $result = [IO.File]::ReadAllText($resultPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
        # Only an unexecuted plan can receive decisions and Apply. Terminal attempts
        # retain their original plan/result/recovery evidence even for the same hash.
        [string]$result.phase -in @('plan', 'decide') -and [string]$result.outcome -in @('ready-to-apply', 'awaiting-decisions', 'no-change')
    }) | Select-Object -First 1
    if ($null -eq $entry) { return $null }
    return [pscustomobject]@{
        migrationId = [string]$entry.migrationId
        transactionRoot = [string]$entry.transactionRoot
    }
}

function Test-PbBridgeRecoverySuccessor {
    param($RecoveryEntry, $FailedResult, [object[]]$IndexEntries, [string]$FailedTransactionRoot,
        [AllowNull()][System.Collections.Generic.List[string]]$EvidencePaths)

    # A matching installation before this failure cannot discharge its writes.
    # Time only orders the evidence; the manifest and actual writes below must
    # also prove the same original existence/raw bytes were restored before Apply.
    try { $failedAt = [DateTimeOffset]$FailedResult.generatedAt }
    catch { return $false }
    foreach ($successor in $IndexEntries) {
        if ([string]$successor.transactionRoot -eq $FailedTransactionRoot) { continue }
        $resultPath = Join-Path ([string]$successor.transactionRoot) 'result.json'
        $manifestPath = Join-Path ([string]$successor.transactionRoot) 'recovery-manifest.json'
        if (-not (Test-Path -LiteralPath $resultPath -PathType Leaf) -or
            -not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) { continue }
        $result = [IO.File]::ReadAllText($resultPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
        try { $successorAt = [DateTimeOffset]$result.generatedAt }
        catch { continue }
        if ($successorAt -le $failedAt) { continue }
        if ([string]$result.phase -ne 'completed' -or
            [string]$result.outcome -notin @('applied', 'applied-with-preserved-customizations') -or
            $result.transaction.installedValidated -isnot [bool] -or
            -not $result.transaction.installedValidated -or
            [string]$successor.migrationId -ne [string]$result.migrationId -or
            [string]$successor.planHash -ne [string]$result.planHash) { continue }
        $manifest = [IO.File]::ReadAllText($manifestPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
        if ([string]$manifest.migrationId -ne [string]$result.migrationId -or
            [string]$manifest.planHash -ne [string]$result.planHash) { continue }
        foreach ($item in @($manifest.entries)) {
            if ([string]$item.targetPath -ne [string]$RecoveryEntry.targetPath -or
                [bool]$item.existed -ne [bool]$RecoveryEntry.existed -or
                [string]$item.originalSha256 -ne [string]$RecoveryEntry.originalSha256) { continue }
            $writes = @($result.actualWrites | Where-Object {
                [string]$_.targetPath -eq [string]$item.targetRelativePath -and
                [string]$_.beforeRawSha256 -eq [string]$item.originalSha256 -and
                [string]$_.afterRawSha256 -eq [string]$item.candidateSha256
            })
            # installedValidated plus the recorded before/after writes is durable
            # restoration evidence, like a proven rollback. Later legitimate
            # configuration edits are checked by current-content validation.
            if ($writes.Count -eq 1 -and [string]$item.candidateSha256 -match '^[0-9a-fA-F]{64}$') {
                if ($null -ne $EvidencePaths) { $EvidencePaths.Add($resultPath); $EvidencePaths.Add($manifestPath) }
                return $true
            }
        }
    }
    return $false
}

function Test-PbBridgeRecordedRollback {
    param($Result, $Recovery)

    if ([string]$Result.outcome -ne 'rolled-back' -or [string]$Result.phase -ne 'completed') { return $false }
    if ($Result.rollback.succeeded -isnot [bool] -or -not $Result.rollback.succeeded -or
        [string]$Recovery.migrationId -ne [string]$Result.migrationId -or
        [string]$Recovery.planHash -ne [string]$Result.planHash) { return $false }
    $restored = @($Result.rollback.restoredFiles)
    if ($restored.Count -ne @($Recovery.entries).Count) { return $false }
    foreach ($entry in @($Recovery.entries)) {
        if ([string]::IsNullOrWhiteSpace([string]$entry.targetRelativePath)) { return $false }
        $rows = @($restored | Where-Object { [string]$_.targetPath -eq [string]$entry.targetRelativePath })
        if ($rows.Count -ne 1 -or $rows[0].matchesOriginal -isnot [bool] -or -not $rows[0].matchesOriginal -or
            [string]$rows[0].expectedRawSha256 -ne [string]$entry.originalSha256) { return $false }
        if ([bool]$entry.existed) {
            if ([string]$entry.originalSha256 -notmatch '^[0-9a-fA-F]{64}$' -or
                [string]$rows[0].restoredRawSha256 -ne [string]$entry.originalSha256) { return $false }
        }
        elseif ($null -ne $rows[0].restoredRawSha256) { return $false }
    }
    return $true
}

function Get-PbBridgeUnresolvedRecovery {
    param([Parameter(Mandatory = $true)][string]$MigrationRoot, [string[]]$ScopePaths = @(),
        [AllowNull()][System.Collections.Generic.List[string]]$EvidencePaths)

    $unresolved = New-Object System.Collections.Generic.List[object]
    $index = Get-PbBridgeMigrationIndex -MigrationRoot $MigrationRoot
    if ($null -ne $EvidencePaths -and (Test-Path -LiteralPath $index.path -PathType Leaf)) { $EvidencePaths.Add($index.path) }
    foreach ($entry in @($index.entries)) {
        $transactionRoot = [string]$entry.transactionRoot
        $resultPath = Join-Path $transactionRoot 'result.json'
        $manifestPath = Join-Path $transactionRoot 'recovery-manifest.json'
        $hasResult = Test-Path -LiteralPath $resultPath -PathType Leaf
        $hasManifest = Test-Path -LiteralPath $manifestPath -PathType Leaf
        if (-not $hasResult -and -not $hasManifest) { continue }
        try {
            $result = if ($hasResult) {
                [System.IO.File]::ReadAllText($resultPath, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
            } else { [pscustomobject]@{ outcome = 'recovery-required' } }
            $hasWrites = $result.PSObject.Properties.Name -contains 'actualWrites' -and @($result.actualWrites).Count -gt 0
            if ([string]$result.outcome -ne 'recovery-required' -and -not $hasWrites -and -not $hasManifest) { continue }
            # 旧结果可能缺少身份字段，此时继续按清单的作用域和实际字节判断。
            $resultProperties = $result.PSObject.Properties
            if ([string]$result.outcome -in @('applied', 'applied-with-preserved-customizations') -and
                $resultProperties['phase'] -and [string]$result.phase -eq 'completed' -and
                $resultProperties['migrationId'] -and [string]$result.migrationId -eq [string]$entry.migrationId -and
                $resultProperties['planHash'] -and [string]$result.planHash -eq [string]$entry.planHash -and
                $resultProperties['transaction'] -and $null -ne $result.transaction -and
                $result.transaction.PSObject.Properties['installedValidated'] -and
                $result.transaction.installedValidated -is [bool] -and $result.transaction.installedValidated) { continue }
            if (-not $hasManifest) {
                if ($null -ne $EvidencePaths) { $EvidencePaths.Add($resultPath); $EvidencePaths.Add($manifestPath) }
                $unresolved.Add([pscustomobject]@{ migrationId = [string]$entry.migrationId; recoveryManifestPath = $manifestPath; targetPath = $null; reason = 'recovery-manifest-missing' })
                continue
            }
            $recovery = [System.IO.File]::ReadAllText($manifestPath, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
            if (@($recovery.entries).Count -eq 0) {
                if ($hasWrites -or ($hasResult -and [string]$result.outcome -eq 'recovery-required')) {
                    if ($null -ne $EvidencePaths) { $EvidencePaths.Add($resultPath); $EvidencePaths.Add($manifestPath) }
                    $unresolved.Add([pscustomobject]@{ migrationId = [string]$entry.migrationId; recoveryManifestPath = $manifestPath; targetPath = $null; reason = 'recovery-manifest-empty' })
                }
                continue
            }
            if ($ScopePaths.Count -gt 0 -and @($recovery.entries | Where-Object { [string]$_.targetPath -in $ScopePaths }).Count -eq 0) { continue }
            if ($null -ne $EvidencePaths) { $EvidencePaths.Add($resultPath); $EvidencePaths.Add($manifestPath) }
            if (Test-PbBridgeRecordedRollback -Result $result -Recovery $recovery) { continue }
            foreach ($recoveryEntry in @($recovery.entries)) {
                $targetPath = [string]$recoveryEntry.targetPath
                $resolved = (Get-PbBridgeRecoveryObservation -Entry $recoveryEntry).matchesOriginal
                if (-not $resolved) {
                    $resolved = Test-PbBridgeRecoverySuccessor -RecoveryEntry $recoveryEntry -FailedResult $result -IndexEntries @($index.entries) -FailedTransactionRoot $transactionRoot -EvidencePaths $EvidencePaths
                }
                if (-not $resolved) {
                    $unresolved.Add([pscustomobject]@{ migrationId = [string]$entry.migrationId; recoveryManifestPath = $manifestPath; targetPath = $targetPath; reason = 'raw-hash-not-restored' })
                }
            }
        }
        catch {
            $unresolved.Add([pscustomobject]@{ migrationId = [string]$entry.migrationId; recoveryManifestPath = (Join-Path $transactionRoot 'recovery-manifest.json'); targetPath = $null; reason = 'recovery-audit-invalid' })
        }
    }
    return $unresolved.ToArray()
}

function Read-PbBridgeDecisionSet {
    param(
        [Parameter(Mandatory = $true)][string]$TransactionRoot,
        [Parameter(Mandatory = $true)][string]$PlanHash
    )

    $path = Join-Path $TransactionRoot 'decisions.json'
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        return [pscustomobject]@{ path = $path; decisions = @(); decisionSetHash = Get-PbBridgeCanonicalHash -Value @() }
    }
    $document = [System.IO.File]::ReadAllText($path, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
    if ([string]$document.schemaName -ne 'pbbridge-template-migration-decisions' -or
        [int]$document.schemaVersion -ne 8 -or [string]$document.planHash -ne $PlanHash) {
        throw "migration-decisions-invalid: $path"
    }
    $decisions = @(Sort-PbBridgeGovernancePathItems -Items @($document.decisions) -Context 'decision-set-read')
    $actualHash = Get-PbBridgeCanonicalHash -Value $decisions
    if ([string]$document.decisionSetHash -ne $actualHash) {
        throw "migration-decisions-hash-mismatch: $path"
    }
    return [pscustomobject]@{ path = $path; decisions = $decisions; decisionSetHash = $actualHash }
}

function Import-PbBridgeReusableDecisions {
    param(
        [Parameter(Mandatory = $true)][string]$MigrationRoot,
        [Parameter(Mandatory = $true)][string]$TransactionRoot,
        [Parameter(Mandatory = $true)][string]$PlanHash,
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][object[]]$DecisionRequests
    )

    Test-PbBridgeGovernancePathItemsNormalized -Items $DecisionRequests -Context 'decision-requests' | Out-Null
    $current = Read-PbBridgeDecisionSet -TransactionRoot $TransactionRoot -PlanHash $PlanHash
    $decisions = New-Object System.Collections.Generic.List[object]
    foreach ($decision in @($current.decisions)) { $decisions.Add($decision) }
    $index = Get-PbBridgeMigrationIndex -MigrationRoot $MigrationRoot
    $changed = $false

    foreach ($request in @($DecisionRequests)) {
        if (@($decisions | Where-Object { [string]::Equals($_.path, $request.path, [StringComparison]::OrdinalIgnoreCase) }).Count -gt 0) { continue }
        foreach ($entry in @($index.entries | Where-Object { [string]$_.transactionRoot -ne $TransactionRoot } | Sort-Object updatedAt -Descending)) {
            $priorPlanPath = Join-Path ([string]$entry.transactionRoot) 'plan.json'
            $priorDecisionPath = Join-Path ([string]$entry.transactionRoot) 'decisions.json'
            if (-not (Test-Path -LiteralPath $priorPlanPath -PathType Leaf) -or
                -not (Test-Path -LiteralPath $priorDecisionPath -PathType Leaf)) { continue }
            try {
                $priorPlan = [System.IO.File]::ReadAllText($priorPlanPath, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
                if ([string]$priorPlan.schemaName -ne 'pbbridge-v7-template-migration-plan' -or
                    [int]$priorPlan.schemaVersion -ne 8 -or
                    [string]$priorPlan.planHash -ne [string]$entry.planHash) { continue }
                $priorRequest = @($priorPlan.decisionRequests | Where-Object {
                    [string]::Equals($_.path, $request.path, [StringComparison]::OrdinalIgnoreCase) -and
                    [string]$_.decisionIdentityHash -eq [string]$request.decisionIdentityHash
                }) | Select-Object -First 1
                if ($null -eq $priorRequest) { continue }
                $priorSet = Read-PbBridgeDecisionSet -TransactionRoot ([string]$entry.transactionRoot) -PlanHash ([string]$entry.planHash)
                $priorDecision = @($priorSet.decisions | Where-Object {
                    [string]::Equals($_.path, $request.path, [StringComparison]::OrdinalIgnoreCase) -and
                    [string]$_.action -eq 'preserve-custom-and-continue' -and
                    [string]$_.decisionIdentityHash -eq [string]$request.decisionIdentityHash
                }) | Select-Object -First 1
                if ($null -eq $priorDecision) { continue }

                $decisions.Add([ordered]@{
                    path = [string]$request.path
                    action = 'preserve-custom-and-continue'
                    reason = [string]$priorDecision.reason
                    actor = if ([string]::IsNullOrWhiteSpace([string]$priorDecision.actor)) { $null } else { [string]$priorDecision.actor }
                    workspaceIds = @($request.workspaceIds | Sort-Object -Unique)
                    decisionIdentityHash = [string]$request.decisionIdentityHash
                    derivedFromPlanHash = [string]$entry.planHash
                })
                $changed = $true
                break
            }
            catch {
                continue
            }
        }
    }

    if ($changed) {
        $sortedDecisions = @(Sort-PbBridgeGovernancePathItems -Items $decisions.ToArray() -Context 'decision-set-write')
        $document = [ordered]@{
            schemaName = 'pbbridge-template-migration-decisions'
            schemaVersion = 8
            productVersion = $script:ProductVersion
            planHash = $PlanHash
            decisionSetHash = Get-PbBridgeCanonicalHash -Value $sortedDecisions
            generatedAt = [DateTimeOffset]::UtcNow.ToString('O')
            decisions = $sortedDecisions
        }
        Write-PbBridgeJsonFile -Path $current.path -Value $document
    }
    return Read-PbBridgeDecisionSet -TransactionRoot $TransactionRoot -PlanHash $PlanHash
}

function Test-PbBridgePreservedCompatibility {
    param(
        [Parameter(Mandatory = $true)][string]$StagingRoot,
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][object[]]$PreservedEntries,
        [Parameter(Mandatory = $true)][string]$ToolkitRoot
    )

    $checks = New-Object System.Collections.Generic.List[object]
    $issues = New-Object System.Collections.Generic.List[object]
    $stagingToolkitLink = Join-Path $StagingRoot '.pbbridge\PbBridge.Toolkit'
    $createdToolkitLink = $false
    $stagingSharedModulePath = Join-Path $StagingRoot 'scripts\PbBridge.Wrapper.psm1'
    $createdSharedModuleSupport = $false
    $smokeRoot = $StagingRoot
    $createdSmokeRoot = $false
    try {
        if (-not (Test-Path -LiteralPath $stagingToolkitLink)) {
            New-Item -ItemType Directory -Path (Split-Path -Parent $stagingToolkitLink) -Force | Out-Null
            New-Item -ItemType Junction -Path $stagingToolkitLink -Target $ToolkitRoot | Out-Null
            $createdToolkitLink = $true
        }
        if (-not (Test-Path -LiteralPath $stagingSharedModulePath -PathType Leaf)) {
            $toolkitSharedModulePath = Join-Path $ToolkitRoot 'templates\external-project\PbBridge.Wrapper.psm1'
            if (Test-Path -LiteralPath $toolkitSharedModulePath -PathType Leaf) {
                New-Item -ItemType Directory -Path (Split-Path -Parent $stagingSharedModulePath) -Force | Out-Null
                Copy-Item -LiteralPath $toolkitSharedModulePath -Destination $stagingSharedModulePath -Force
                $createdSharedModuleSupport = $true
            }
        }
        if ([System.OperatingSystem]::IsWindows()) {
            $smokeRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("pbbridge-migration-smoke-{0}" -f [Guid]::NewGuid().ToString('N'))
            New-Item -ItemType Junction -Path $smokeRoot -Target $StagingRoot | Out-Null
            $createdSmokeRoot = $true
        }

        foreach ($entry in @($PreservedEntries | Sort-Object targetPath -Unique)) {
            $path = Join-Path $smokeRoot ([string]$entry.targetPath)
            $extension = [System.IO.Path]::GetExtension($path)
            if ($extension -notin @('.ps1', '.psm1')) { continue }

            $parse = Get-PbBridgePowerShellAst -Path $path
            $astStatus = if ($parse.errors.Count -eq 0) { 'clear' } else { 'blocked' }
            $checks.Add([pscustomobject]@{ name = 'powershell-ast'; path = [string]$entry.targetPath; status = $astStatus })
            foreach ($error in $parse.errors) {
                $issues.Add([pscustomobject]@{ code = 'preserved-powershell-ast-invalid'; path = [string]$entry.targetPath; line = $error.line; column = $error.column; message = $error.message })
            }
            if ($parse.errors.Count -gt 0) { continue }

            $parameterNames = @($parse.ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.ParameterAst] }, $true) |
                ForEach-Object { $_.Name.VariablePath.UserPath } | Sort-Object -Unique)
            $checks.Add([pscustomobject]@{ name = 'cli-parameters'; path = [string]$entry.targetPath; status = 'clear'; workspaceSelector = if ($parameterNames -contains 'WorkspaceName') { 'wrapper-workspace-name' } else { 'not-applicable' } })

            if ([System.IO.Path]::GetFileName($path) -eq 'PbBridge.Wrapper.psm1') {
                try {
                    $module = Import-Module -Name $path -Force -PassThru -ErrorAction Stop
                    $checks.Add([pscustomobject]@{ name = 'shared-module-import'; path = [string]$entry.targetPath; status = 'clear'; exportedCommandCount = @($module.ExportedCommands.Keys).Count })
                    Remove-Module -ModuleInfo $module -Force -ErrorAction SilentlyContinue
                }
                catch {
                    $checks.Add([pscustomobject]@{ name = 'shared-module-import'; path = [string]$entry.targetPath; status = 'blocked'; exportedCommandCount = 0 })
                    $issues.Add([pscustomobject]@{ code = 'preserved-shared-module-import-failed'; path = [string]$entry.targetPath; line = $null; column = $null; message = $_.Exception.Message })
                }
            }

            if ($extension -eq '.ps1' -and ($parameterNames -contains 'CliHelp' -or $parameterNames -contains 'Help')) {
                $cliPath = Join-Path $ToolkitRoot 'runtime\cli\win-x86\PbBridge.Cli.exe'
                if (Test-Path -LiteralPath $cliPath -PathType Leaf) {
                    $helpArgument = if ($parameterNames -contains 'CliHelp') { '-CliHelp' } else { '-Help' }
                    $helpOutput = & (Get-Process -Id $PID).Path -NoLogo -NoProfile -ExecutionPolicy Bypass -File $path $helpArgument 2>&1 | Out-String
                    $helpExitCode = $LASTEXITCODE
                    $checks.Add([pscustomobject]@{ name = 'recommended-wrapper-help-smoke'; path = [string]$entry.targetPath; status = if ($helpExitCode -eq 0) { 'clear' } else { 'blocked' }; exitCode = $helpExitCode })
                    if ($helpExitCode -ne 0) {
                        $issues.Add([pscustomobject]@{ code = 'preserved-wrapper-help-smoke-failed'; path = [string]$entry.targetPath; line = $null; column = $null; message = $helpOutput.Trim() })
                    }
                }
                else {
                    $checks.Add([pscustomobject]@{ name = 'recommended-wrapper-help-smoke'; path = [string]$entry.targetPath; status = 'not-applicable'; exitCode = $null })
                }
            }
        }
    }
    finally {
        if ($createdSmokeRoot -and (Test-Path -LiteralPath $smokeRoot)) {
            [System.IO.Directory]::Delete($smokeRoot, $false)
        }
        if ($createdToolkitLink -and (Test-Path -LiteralPath $stagingToolkitLink)) {
            [System.IO.Directory]::Delete($stagingToolkitLink, $false)
        }
        if ($createdSharedModuleSupport -and (Test-Path -LiteralPath $stagingSharedModulePath -PathType Leaf)) {
            Remove-Item -LiteralPath $stagingSharedModulePath -Force
        }
    }
    return [pscustomobject]@{ checks = $checks.ToArray(); issues = $issues.ToArray() }
}

function ConvertTo-PbBridgePowerShellSingleQuotedLiteral {
    param([AllowEmptyString()][string]$Value)

    return "'" + $Value.Replace("'", "''") + "'"
}

function New-PbBridgeTemplateMigrationApplyCommand {
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [Parameter(Mandatory = $true)][string]$ToolkitRoot,
        [Parameter(Mandatory = $true)][string]$WorkspaceId,
        [AllowEmptyString()][string]$PbwPath,
        [Parameter(Mandatory = $true)][string]$PlanHash
    )

    $entrypoint = Join-Path ([System.IO.Path]::GetFullPath($ToolkitRoot)) 'templates\external-project\pbbridge-template-migrate.ps1'
    $arguments = @(
        '&',
        (ConvertTo-PbBridgePowerShellSingleQuotedLiteral -Value $entrypoint),
        '-ProjectRoot',
        (ConvertTo-PbBridgePowerShellSingleQuotedLiteral -Value ([System.IO.Path]::GetFullPath($ProjectRoot))),
        '-ToolkitRoot',
        (ConvertTo-PbBridgePowerShellSingleQuotedLiteral -Value ([System.IO.Path]::GetFullPath($ToolkitRoot))),
        '-WorkspaceId',
        (ConvertTo-PbBridgePowerShellSingleQuotedLiteral -Value $WorkspaceId),
        '-PbwPath',
        (ConvertTo-PbBridgePowerShellSingleQuotedLiteral -Value $PbwPath),
        '-Apply',
        '-PlanHash',
        (ConvertTo-PbBridgePowerShellSingleQuotedLiteral -Value $PlanHash)
    )
    return $arguments -join ' '
}

function Invoke-PbBridgeMigrationDecision {
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [Parameter(Mandatory = $true)][string]$ToolkitRoot,
        [Parameter(Mandatory = $true)][string]$PlanHash,
        [Parameter(Mandatory = $true)][string[]]$DecisionPath,
        [Parameter(Mandatory = $true)][string]$Reason,
        [string]$Actor = '',
        $ReportTarget
    )

    if ($PlanHash -notmatch '^[a-f0-9]{64}$') { throw "migration-plan-hash-invalid: $PlanHash" }
    if ([string]::IsNullOrWhiteSpace($Reason)) { throw 'migration-decision-reason-required' }
    $projectRootFull = [System.IO.Path]::GetFullPath($ProjectRoot)
    $migrationRoot = Join-Path $projectRootFull '.pbbridge\local\migrations'
    $transaction = Resolve-PbBridgeTransactionForPlan -MigrationRoot $migrationRoot -PlanHash $PlanHash
    if ($null -eq $transaction) { throw "migration-plan-not-found: $PlanHash" }
    $planPath = Join-Path $transaction.transactionRoot 'plan.json'
    if (-not (Test-Path -LiteralPath $planPath -PathType Leaf)) { throw "migration-plan-not-found: $planPath" }
    $plan = [System.IO.File]::ReadAllText($planPath, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
    if ([string]$plan.schemaName -ne 'pbbridge-v7-template-migration-plan' -or
        [int]$plan.schemaVersion -ne 8 -or [string]$plan.planHash -ne $PlanHash) {
        throw "migration-plan-contract-invalid: $planPath"
    }

    $policy = Read-PbBridgeMigrationPolicy -ProjectRoot $projectRootFull -ToolkitRoot $ToolkitRoot
    if ($policy.issues.Count -gt 0) {
        $issue = $policy.issues[0]
        throw "migration-policy-invalid: $($issue.code) $($issue.path) $($issue.fieldPath) $($issue.message)"
    }
    if ([string]$plan.policy.policyHash -ne [string]$policy.policyHash) {
        throw 'migration-plan-stale: migration-policy-changed'
    }

    $requestedPaths = @($plan.decisionRequests | ForEach-Object { [string]$_.path })
    $existing = Read-PbBridgeDecisionSet -TransactionRoot $transaction.transactionRoot -PlanHash $PlanHash
    $decisions = New-Object System.Collections.Generic.List[object]
    foreach ($decision in @($existing.decisions)) { $decisions.Add($decision) }
    foreach ($rawPath in @($DecisionPath)) {
        $path = $rawPath.Trim().Replace('\', '/')
        $request = $plan.decisionRequests | Where-Object { [string]::Equals($_.path, $path, [StringComparison]::OrdinalIgnoreCase) } | Select-Object -First 1
        if ($null -eq $request) { throw "migration-decision-path-not-in-plan: $path" }
        $policyEntry = $policy.files | Where-Object { [string]::Equals($_.path, $path, [StringComparison]::OrdinalIgnoreCase) } | Select-Object -First 1
        if ($null -eq $policyEntry) { throw "migration-policy-entry-required: $path" }
        $prior = $decisions | Where-Object { [string]::Equals($_.path, $path, [StringComparison]::OrdinalIgnoreCase) } | Select-Object -First 1
        $candidate = [ordered]@{
            path = $path
            action = 'preserve-custom-and-continue'
            reason = $Reason.Trim()
            actor = if ([string]::IsNullOrWhiteSpace($Actor)) { $null } else { $Actor.Trim() }
            workspaceIds = @($request.workspaceIds | Sort-Object -Unique)
            decisionIdentityHash = [string]$request.decisionIdentityHash
            derivedFromPlanHash = $null
        }
        if ($null -ne $prior) {
            if ((Get-PbBridgeCanonicalHash -Value $prior) -ne (Get-PbBridgeCanonicalHash -Value $candidate)) {
                throw "migration-decision-conflict: $path"
            }
            continue
        }
        $decisions.Add($candidate)
    }

    $sortedDecisions = @(Sort-PbBridgeGovernancePathItems -Items $decisions.ToArray() -Context 'decision-set-write')
    $decisionSetHash = Get-PbBridgeCanonicalHash -Value $sortedDecisions
    $decisionDocument = [ordered]@{
        schemaName = 'pbbridge-template-migration-decisions'
        schemaVersion = 8
        productVersion = $script:ProductVersion
        planHash = $PlanHash
        decisionSetHash = $decisionSetHash
        generatedAt = [DateTimeOffset]::UtcNow.ToString('O')
        decisions = $sortedDecisions
    }
    Write-PbBridgeJsonFile -Path $existing.path -Value $decisionDocument

    $decidedPaths = [System.Collections.Generic.HashSet[string]]::new([string[]]@($sortedDecisions.path), [StringComparer]::OrdinalIgnoreCase)
    $waiting = @($requestedPaths | Where-Object { -not $decidedPaths.Contains($_) })
    $resultPath = Join-Path $transaction.transactionRoot 'result.json'
    $result = [ordered]@{
        schemaName = 'pbbridge-v7-template-migration'
        schemaVersion = 8
        productVersion = $script:ProductVersion
        generatedAt = [DateTimeOffset]::UtcNow.ToString('O')
        migrationId = $transaction.migrationId
        phase = 'decide'
        outcome = if ($waiting.Count -eq 0) { 'ready-to-apply' } else { 'awaiting-decisions' }
        planHash = $PlanHash
        decisionSetHash = $decisionSetHash
        decisions = $sortedDecisions
        awaitingDecisions = $waiting
        audit = [ordered]@{
            planPath = $planPath
            decisionsPath = $existing.path
            resultPath = $resultPath
            indexPath = Join-Path $migrationRoot 'index.json'
        }
        nextAction = if ($waiting.Count -eq 0) {
            New-PbBridgeTemplateMigrationApplyCommand `
                -ProjectRoot $projectRootFull `
                -ToolkitRoot $ToolkitRoot `
                -WorkspaceId ([string]$plan.semanticPlan.workspaceId) `
                -PbwPath ([string]$plan.semanticPlan.pbwPath) `
                -PlanHash $PlanHash
        }
        else {
            '继续为 awaitingDecisions 生成 preserve-custom-and-continue 决定。'
        }
    }
    Write-PbBridgeJsonFile -Path $resultPath -Value $result
    if ($null -ne $ReportTarget) { Write-PbBridgeMigrationReport -Target $ReportTarget -Value $result }
    return [pscustomobject]$result
}

function Invoke-PbBridgeTemplateMigration {
    [CmdletBinding(DefaultParameterSetName = 'Plan', SupportsShouldProcess = $true, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory = $true)][string]$ProjectRoot,
        [Parameter(Mandatory = $true)][string]$ToolkitRoot,
        [string]$WorkspaceId = 'default',
        [string]$PbwPath = '',
        [string]$OutputPath = '',
        [Parameter(ParameterSetName = 'Plan')][switch]$Plan,
        [Parameter(Mandatory = $true, ParameterSetName = 'Apply')][switch]$Apply,
        [Parameter(Mandatory = $true, ParameterSetName = 'Decide')][switch]$Decide,
        [Parameter(ParameterSetName = 'Apply')]
        [Parameter(Mandatory = $true, ParameterSetName = 'Decide')]
        [string]$PlanHash = '',
        [Parameter(Mandatory = $true, ParameterSetName = 'Decide')]
        [Alias('Path')]
        [string[]]$DecisionPath,
        [Parameter(Mandatory = $true, ParameterSetName = 'Decide')]
        [string]$Reason,
        [Parameter(ParameterSetName = 'Decide')]
        [string]$Actor = '',
        [ValidateSet('none', 'candidate-syntax', 'candidate-identity', 'file-locked', 'write-truncated', 'post-install-hash', 'rollback-failure')]
        [string]$FailureInjection = 'none'
    )

    $projectRootFull = [System.IO.Path]::GetFullPath($ProjectRoot)
    $toolkitRootFull = [System.IO.Path]::GetFullPath($ToolkitRoot)
    $migrationRoot = Join-Path $projectRootFull '.pbbridge\local\migrations'
    $templateRoot = Join-Path $toolkitRootFull 'templates\external-project'
    $templateManifestPath = Join-Path $templateRoot 'template-manifest.json'
    $explicitReport = -not [string]::IsNullOrWhiteSpace($OutputPath)
    $manifest = $null
    if (-not $Decide -or $explicitReport) {
        if (-not (Test-Path -LiteralPath $templateManifestPath -PathType Leaf)) { throw "template-manifest-not-found: $templateManifestPath" }
        $manifest = Get-Content -LiteralPath $templateManifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
    }
    $reportTarget = $null
    if ($explicitReport) {
        try {
            $path = Resolve-PbBridgePathInsideRoot -Root $projectRootFull -Path $OutputPath -ReasonCode 'migration-output-outside-project'
            $actualProjectRoot = (Get-Item -LiteralPath $projectRootFull -Force).FullName
            $protected = @(Get-PbBridgeReportProtectedPaths -ProjectRoot $actualProjectRoot -ToolkitRoot $toolkitRootFull -Manifest $manifest)
            $file = Get-PbBridgeMigrationReportFile -Path $path -ProjectRoot $projectRootFull -ProtectedPaths $protected
            if ($null -ne $file) {
                if ($file.IsReadOnly) { throw '已有报告为只读，无法刷新。' }
                $stream = [IO.File]::Open($path, [IO.FileMode]::Open, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
                try { Assert-PbBridgeExistingMigrationReport -Stream $stream }
                finally { $stream.Dispose() }
            }
            $reportTarget = @{ Path = $path; ProjectRoot = $projectRootFull; ProtectedPaths = $protected; Refresh = $null -ne $file }
        }
        catch {
            if ($_.Exception.Message.StartsWith('migration-output-outside-project:')) { throw }
            throw "migration-output-path-invalid: $OutputPath`: $($_.Exception.Message)"
        }
    }
    if ($Decide.IsPresent) {
        return Invoke-PbBridgeMigrationDecision `
            -ProjectRoot $projectRootFull `
            -ToolkitRoot $toolkitRootFull `
            -PlanHash $PlanHash `
            -DecisionPath $DecisionPath `
            -Reason $Reason `
            -Actor $Actor `
            -ReportTarget $reportTarget
    }
    if ($WorkspaceId -notmatch '^[a-z0-9_-]+$') { throw "workspace-id-invalid: $WorkspaceId" }
    $provenanceRegistry = $null
    $provenanceRegistryPath = $null
    if ($manifest.PSObject.Properties.Name -contains 'provenanceRegistry' -and
        -not [string]::IsNullOrWhiteSpace([string]$manifest.provenanceRegistry)) {
        $provenanceRegistryPath = Join-Path $templateRoot ([string]$manifest.provenanceRegistry)
        if (-not (Test-Path -LiteralPath $provenanceRegistryPath -PathType Leaf)) {
            throw "managed-provenance-registry-not-found: $provenanceRegistryPath"
        }
        $provenanceRegistry = Get-Content -LiteralPath $provenanceRegistryPath -Raw -Encoding UTF8 | ConvertFrom-Json
        if ([string]$provenanceRegistry.schemaName -ne 'pbbridge-managed-template-provenance' -or
            [int]$provenanceRegistry.schemaVersion -ne 2) {
            throw "managed-provenance-registry-invalid: $provenanceRegistryPath"
        }
    }

    $runId = [guid]::NewGuid().ToString('N')
    if ($null -eq $reportTarget) {
        $reportTarget = @{
            Path = Join-Path $migrationRoot ("results\{0}-{1}.json" -f $WorkspaceId, $runId)
            ProjectRoot = $projectRootFull
            ProtectedPaths = @()
            Refresh = $false
        }
    }
    $transactionRoot = Join-Path $projectRootFull (".pbbridge\local\migrations\transactions\{0}" -f $runId)
    $stagingRoot = Join-Path $transactionRoot 'staging'
    $backupRoot = Join-Path $transactionRoot 'backup'
    $recoveryManifestPath = Join-Path $transactionRoot 'recovery-manifest.json'
    $candidateManifestPath = Join-Path $transactionRoot 'candidate-manifest.json'

    $fieldMappings = New-Object System.Collections.Generic.List[object]
    $manual = New-Object System.Collections.Generic.List[object]
    $decisionRequests = New-Object System.Collections.Generic.List[object]
    $preservedFiles = New-Object System.Collections.Generic.List[object]
    $installFiles = New-Object System.Collections.Generic.List[object]
    $assetClassifications = New-Object System.Collections.Generic.List[object]
    $configValues = [ordered]@{}
    $pbwPathWasExplicit = -not [string]::IsNullOrWhiteSpace($PbwPath)
    $policy = Read-PbBridgeMigrationPolicy -ProjectRoot $projectRootFull -ToolkitRoot $toolkitRootFull
    foreach ($issue in @($policy.issues)) {
        $manual.Add([pscustomobject]@{ file = $issue.path; code = $issue.code; fieldPath = $issue.fieldPath; message = $issue.message; line = $null; column = $null })
    }
    $recoveryScope = @($manifest.managedFiles | ForEach-Object { Join-Path $projectRootFull ([string]$_.targetPath) }) +
        @((Join-Path $projectRootFull '.pbbridge/project.json'), (Join-Path $projectRootFull ".pbbridge/workspaces/$WorkspaceId/workspace.json"))
    foreach ($recovery in @(Get-PbBridgeUnresolvedRecovery -MigrationRoot $migrationRoot -ScopePaths $recoveryScope)) {
        $manual.Add([pscustomobject]@{
            file = [string]$recovery.recoveryManifestPath
            code = 'migration-recovery-required'
            message = "迁移 $($recovery.migrationId) 尚未按 recovery manifest 恢复原始 rawSha256：$($recovery.targetPath)"
            line = $null
            column = $null
        })
    }

    $documentFact = Get-PbBridgeDocumentRuleFact -ProjectRoot $projectRootFull -TemplateRoot $templateRoot -Manifest $manifest
    foreach ($missing in @($documentFact.rules | Where-Object { $_.classification -eq 'required' -and -not $_.matched })) {
        $manual.Add([pscustomobject]@{ file=$missing.path; code=$missing.code; ruleId=$missing.ruleId; snippet=$missing.snippet; scope=$missing.scope; message=$missing.message; line=$null; column=$null })
    }

    foreach ($file in @($manifest.managedFiles | Where-Object { $_.mergeMode -eq 'overwrite-if-template-managed' })) {
        $templatePath = Join-Path $templateRoot ([string]$file.templatePath)
        $targetPath = Resolve-PbBridgePathInsideRoot -Root $projectRootFull -Path (Join-Path $projectRootFull ([string]$file.targetPath)) -ReasonCode 'managed-target-outside-project'
        if (-not (Test-Path -LiteralPath $templatePath -PathType Leaf)) {
            $manual.Add([pscustomobject]@{ file = [string]$file.targetPath; code = 'template-file-missing'; message = "模板文件不存在：$templatePath"; line = $null; column = $null })
            continue
        }

        $classification = Resolve-PbBridgeManagedFileClassification `
            -TargetPath $targetPath `
            -TemplatePath $templatePath `
            -TargetRelativePath ([string]$file.targetPath) `
            -ProvenanceRegistry $provenanceRegistry
        $assetClassifications.Add([pscustomobject]@{
            targetPath = [string]$file.targetPath
            kind = if ($file.PSObject.Properties.Name -contains 'kind') { [string]$file.kind } elseif ([string]$file.templatePath -like '*.psm1') { 'powershell-module' } else { 'powershell-wrapper' }
            assetGroup = if ($file.PSObject.Properties.Name -contains 'assetGroup') { [string]$file.assetGroup } else { $null }
            classification = $classification.classification
            targetExists = $classification.targetExists
            targetSha256 = $classification.targetSha256
            rawSha256 = $classification.targetRawSha256
            normalizedTextSha256 = $classification.targetNormalizedTextSha256
            templateSha256 = $classification.templateSha256
            templateRawSha256 = $classification.templateRawSha256
            templateNormalizedTextSha256 = $classification.templateNormalizedTextSha256
            normalizationProfile = $classification.normalizationProfile
            normalizationSupported = $classification.normalizationSupported
            normalizationReasonCode = $classification.normalizationReasonCode
            matchedTemplateVersion = $classification.matchedTemplateVersion
            difference = $classification.difference
        })

        $relativePath = ([string]$file.targetPath).Replace('\', '/')
        $policyEntry = $policy.files | Where-Object { [string]::Equals($_.path, $relativePath, [StringComparison]::OrdinalIgnoreCase) } | Select-Object -First 1
        $policyPreserve = $classification.targetExists -and $null -ne $policyEntry
        $canAutoInstall = -not $classification.targetExists -or
            (-not $policyPreserve -and $classification.classification -in @('managed-known-exact', 'managed-known-format-variant'))
        if ($classification.targetExists -and
            $classification.classification -in @('managed-known-exact', 'managed-known-format-variant')) {
            if ([System.IO.Path]::GetExtension($targetPath) -in @('.ps1', '.psm1')) {
                $scan = Get-PbBridgeWrapperScan -TargetPath $targetPath -TemplatePath $templatePath -TargetRelativePath ([string]$file.targetPath)
                foreach ($item in $scan.mappings) { $fieldMappings.Add($item) }
                foreach ($item in @($scan.manual | Where-Object {
                    $_.code -in @('legacy-wrapper-syntax-invalid', 'candidate-template-syntax-invalid', 'dynamic-default-expression', 'static-value-not-provable', 'unsupported-static-value-type')
                })) { $manual.Add($item) }
            }
        }

        if ($classification.targetExists -and ($policyPreserve -or $classification.classification -in @('managed-modified', 'unmanaged'))) {
            if ($file.PSObject.Properties.Name -contains 'assetGroup' -and [string]$file.assetGroup -eq 'migration-bootstrap') {
                $manual.Add([pscustomobject]@{
                    file = $relativePath
                    code = 'template-migration-bootstrap-customization-unsupported'
                    message = 'migration-bootstrap 资产组包含未知自定义；请先人工备份并恢复到已知 provenance，禁止单成员保留或升级。'
                    line = $null
                    column = $null
                })
                continue
            }
            $request = [pscustomobject]@{
                path = $relativePath
                classification = $classification.classification
                rawSha256 = $classification.targetRawSha256
                normalizedTextSha256 = $classification.targetNormalizedTextSha256
                templateRawSha256 = $classification.templateRawSha256
                normalizationReasonCode = $classification.normalizationReasonCode
                policyDeclared = $null -ne $policyEntry
                workspaceIds = @($WorkspaceId)
                requiredAction = 'preserve-custom-and-continue'
                decisionIdentityHash = $null
            }
            $decisionRequests.Add($request)
            $preservedFiles.Add([pscustomobject]@{
                targetPath = $relativePath
                targetFullPath = $targetPath
                rawSha256 = $classification.targetRawSha256
                classification = $classification.classification
                workspaceIds = @($WorkspaceId)
            })
        }

        if ($canAutoInstall) {
            $installFiles.Add([pscustomobject]@{
                templatePath = $templatePath
                targetPath = $targetPath
                targetRelativePath = [string]$file.targetPath
                stagingPath = Join-Path $stagingRoot ([string]$file.targetPath)
                assetGroup = if ($file.PSObject.Properties.Name -contains 'assetGroup') { [string]$file.assetGroup } else { $null }
            })
        }
    }

    $bootstrapManifestFiles = @($manifest.managedFiles | Where-Object { $_.PSObject.Properties.Name -contains 'assetGroup' -and [string]$_.assetGroup -eq 'migration-bootstrap' })
    $bootstrapClassifications = @($assetClassifications | Where-Object { [string]$_.assetGroup -eq 'migration-bootstrap' })
    $bootstrapBlocked = @($manual | Where-Object { [string]$_.code -eq 'template-migration-bootstrap-customization-unsupported' }).Count -gt 0
    if ($bootstrapManifestFiles.Count -ne 2 -or $bootstrapClassifications.Count -ne 2) {
        $manual.Add([pscustomobject]@{ file = 'template-manifest.json'; code = 'template-migration-bootstrap-pair-incomplete'; message = 'migration-bootstrap manifest 或候选未完整声明两个成员。'; line = $null; column = $null })
        $bootstrapBlocked = $true
    }
    $bootstrapVersions = @($bootstrapClassifications | Where-Object targetExists | ForEach-Object { [string]$_.matchedTemplateVersion } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Sort-Object -Unique)
    if (@($bootstrapClassifications | Where-Object targetExists).Count -eq 2 -and $bootstrapVersions.Count -ne 1) {
        $manual.Add([pscustomobject]@{ file = 'scripts/migration-bootstrap'; code = 'template-migration-bootstrap-pair-version-mismatch'; message = 'migration-bootstrap 两个现存成员的受管版本不一致。'; line = $null; column = $null })
        $bootstrapBlocked = $true
    }
    $bootstrapNeedsInstall = @($bootstrapClassifications | Where-Object { -not $_.targetExists -or $_.classification -in @('managed-known-exact', 'managed-known-format-variant') }).Count -gt 0
    if ($bootstrapBlocked) {
        for ($index = $installFiles.Count - 1; $index -ge 0; $index--) {
            if ([string]$installFiles[$index].assetGroup -eq 'migration-bootstrap') { $installFiles.RemoveAt($index) }
        }
    }
    elseif ($bootstrapNeedsInstall) {
        foreach ($file in $bootstrapManifestFiles) {
            if (@($installFiles | Where-Object { [string]$_.targetRelativePath -eq [string]$file.targetPath }).Count -gt 0) { continue }
            $templatePath = Join-Path $templateRoot ([string]$file.templatePath)
            if (-not (Test-Path -LiteralPath $templatePath -PathType Leaf)) {
                $manual.Add([pscustomobject]@{ file = [string]$file.targetPath; code = 'template-migration-bootstrap-pair-incomplete'; message = "无法从当前 Toolkit 补齐 migration-bootstrap 候选：$templatePath"; line = $null; column = $null })
                continue
            }
            $targetPath = Resolve-PbBridgePathInsideRoot -Root $projectRootFull -Path (Join-Path $projectRootFull ([string]$file.targetPath)) -ReasonCode 'managed-target-outside-project'
            $installFiles.Add([pscustomobject]@{
                templatePath = $templatePath
                targetPath = $targetPath
                targetRelativePath = [string]$file.targetPath
                stagingPath = Join-Path $stagingRoot ([string]$file.targetPath)
                assetGroup = 'migration-bootstrap'
            })
        }
    }

    foreach ($mapping in $fieldMappings) {
        if ($configValues.Contains($mapping.configPath) -and
            (ConvertTo-Json $configValues[$mapping.configPath] -Compress) -ne (ConvertTo-Json $mapping.value -Compress)) {
            $manual.Add([pscustomobject]@{ file = $mapping.file; code = 'config-value-conflict'; message = "字段 $($mapping.configPath) 存在不同旧默认值。"; line = $null; column = $null })
        }
        else {
            if (Test-PbBridgeMeaningfulOverride -Value $mapping.value) {
                $configValues[$mapping.configPath] = $mapping.value
            }
        }
    }

    if ($configValues.Contains('workspace.id')) {
        $migratedId = [string]$configValues['workspace.id']
        if (-not [string]::IsNullOrWhiteSpace($migratedId) -and $migratedId -notmatch '^[a-z0-9_-]+$') {
            $manual.Add([pscustomobject]@{ file = 'workspace'; code = 'migrated-workspace-id-invalid'; message = "迁移出的 workspace id 无效：$migratedId"; line = $null; column = $null })
        }
        elseif (-not [string]::IsNullOrWhiteSpace($migratedId) -and $WorkspaceId -eq 'default') {
            $WorkspaceId = $migratedId
        }
    }

    $defaultWorkspacePath = ".pbbridge/workspaces/$WorkspaceId/workspace.json"
    $existingWorkspaceConfigPath = Join-Path $projectRootFull $defaultWorkspacePath
    $customWorkspacePath = $null
    $workspaceReferences = New-Object System.Collections.Generic.List[object]
    $existingProjectConfigPath = Join-Path $projectRootFull '.pbbridge\project.json'
    $existingProjectConfig = $null
    if (Test-Path -LiteralPath $existingProjectConfigPath -PathType Leaf) {
        try {
            $existingProjectConfig = Get-Content -LiteralPath $existingProjectConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json -NoEnumerate
            $references = $existingProjectConfig.PSObject.Properties['workspaces']?.Value
            if ($existingProjectConfig.schemaName -ne 'pbbridge-project-config' -or
                $existingProjectConfig.schemaVersion -ne 7 -or
                -not (Test-PbBridgeSupportedSourceProductVersion -ProductVersion ([string]$existingProjectConfig.productVersion))) {
                $manual.Add([pscustomobject]@{ file = '.pbbridge/project.json'; code = 'existing-project-config-contract-invalid'; message = "已有 project.json 不是受支持的 V7 配置，不能自动合并 workspace。支持产品版本：$(Get-PbBridgeSupportedSourceProductVersionText)。"; line = $null; column = $null })
            }
            elseif ($references -isnot [array] -or $references.Count -eq 0) {
                $manual.Add([pscustomobject]@{ file = '.pbbridge/project.json'; code = 'project-workspaces-empty'; message = 'project.json 的 workspaces 必须是非空数组。'; line = $null; column = $null })
            }
            else {
                $seenIds = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
                foreach ($reference in $references) {
                    if ($null -eq $reference -or $reference.PSObject.Properties['id']?.Value -isnot [string] -or
                        $reference.id -cnotmatch '^[a-z0-9_-]+$') {
                        $manual.Add([pscustomobject]@{ file = '.pbbridge/project.json'; code = 'workspace-id-invalid'; message = 'workspace id 仅允许小写字母、数字、下划线和连字符。'; line = $null; column = $null })
                        continue
                    }
                    if (-not $seenIds.Add($reference.id)) {
                        $manual.Add([pscustomobject]@{ file = '.pbbridge/project.json'; code = 'workspace-id-duplicate'; message = "project.json 中的 workspace id 重复：$($reference.id)。"; line = $null; column = $null })
                        continue
                    }
                    if ([string]$reference.id -ne $WorkspaceId) {
                        $workspaceReferences.Add([ordered]@{
                            id = [string]$reference.id
                            configurationPath = $reference.PSObject.Properties['configurationPath']?.Value ?? ".pbbridge/workspaces/$($reference.id)/workspace.json"
                        })
                    }
                    else {
                        $path = $reference.PSObject.Properties['configurationPath']?.Value
                        if ($null -ne $path -and ($path -isnot [string] -or
                            -not [string]::Equals([IO.Path]::GetFullPath($path, $projectRootFull), $existingWorkspaceConfigPath, [StringComparison]::OrdinalIgnoreCase))) {
                            $customWorkspacePath = $path
                            $manual.Add([pscustomobject]@{
                                file = '.pbbridge/project.json'
                                code = 'workspace-configuration-path-manual-migration-required'
                                message = "工作区 $WorkspaceId 的 configurationPath 指向 $path。迁移器仅支持 $defaultWorkspacePath，请先备份并人工核对、合并配置后重新 Plan。"
                                line = $null
                                column = $null
                            })
                        }
                    }
                }
            }
        }
        catch {
            $manual.Add([pscustomobject]@{ file = '.pbbridge/project.json'; code = 'existing-project-config-json-invalid'; message = "已有 project.json 无法解析：$($_.Exception.Message)"; line = $null; column = $null })
        }
    }
    $workspaceReferences.Add([ordered]@{
        id = $WorkspaceId
        configurationPath = $customWorkspacePath ?? $defaultWorkspacePath
    })

    $projectConfig = [ordered]@{
        schemaName = 'pbbridge-project-config'
        schemaVersion = 7
        productVersion = $script:ProductVersion
        workspaces = @($workspaceReferences.ToArray() | Sort-Object { [string]$_.id })
    }
    $existingWorkspaceConfig = $null
    if ($null -eq $customWorkspacePath -and (Test-Path -LiteralPath $existingWorkspaceConfigPath -PathType Leaf)) {
        try {
            $candidateExistingWorkspace = Get-Content -LiteralPath $existingWorkspaceConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json -NoEnumerate
            if ($candidateExistingWorkspace.schemaName -eq 'pbbridge-workspace-config' -and
                $candidateExistingWorkspace.schemaVersion -eq 7 -and
                (Test-PbBridgeSupportedSourceProductVersion -ProductVersion ([string]$candidateExistingWorkspace.productVersion)) -and
                $candidateExistingWorkspace.id -is [string] -and $candidateExistingWorkspace.id -cmatch '^[a-z0-9_-]+$' -and
                $candidateExistingWorkspace.id -eq $WorkspaceId) {
                $existingPbw = $candidateExistingWorkspace.PSObject.Properties['pbwPath']?.Value
                if (-not $pbwPathWasExplicit -and ($existingPbw -isnot [string] -or [string]::IsNullOrWhiteSpace($existingPbw))) {
                    $manual.Add([pscustomobject]@{ file = $defaultWorkspacePath; code = 'workspace-pbw-missing'; fieldPath = 'workspace.pbwPath'; message = 'workspace.json 必须声明 pbwPath，或通过 -PbwPath 显式指定。'; line = $null; column = $null })
                }
                $existingWorkspaceConfig = $candidateExistingWorkspace
            }
            else {
                $manual.Add([pscustomobject]@{ file = ".pbbridge/workspaces/$WorkspaceId/workspace.json"; code = 'existing-workspace-config-contract-invalid'; message = "已有 workspace.json 身份或版本无效，不能稳定合并。支持产品版本：$(Get-PbBridgeSupportedSourceProductVersionText)。"; line = $null; column = $null })
            }
        }
        catch {
            $manual.Add([pscustomobject]@{ file = ".pbbridge/workspaces/$WorkspaceId/workspace.json"; code = 'existing-workspace-config-json-invalid'; message = "已有 workspace.json 无法解析：$($_.Exception.Message)"; line = $null; column = $null })
        }
    }

    if ([string]::IsNullOrWhiteSpace($PbwPath) -and $configValues.Contains('workspace.pbwPath')) {
        $PbwPath = [string]$configValues['workspace.pbwPath']
    }
    if ([string]::IsNullOrWhiteSpace($PbwPath) -and $null -ne $existingWorkspaceConfig) {
        $PbwPath = [string]$existingWorkspaceConfig.PSObject.Properties['pbwPath']?.Value
    }
    if ([string]::IsNullOrWhiteSpace($PbwPath)) {
        $pbwCandidates = @(Get-ChildItem -LiteralPath $projectRootFull -Filter '*.pbw' -File -Recurse)
        if ($pbwCandidates.Count -eq 1) {
            $PbwPath = $pbwCandidates[0].FullName.Substring($projectRootFull.TrimEnd('\', '/').Length).TrimStart('\', '/')
        }
        else {
            $manual.Add([pscustomobject]@{ file = '.pbbridge/workspaces'; code = 'pbw-path-manual-migration-required'; message = '无法唯一确定 PBW；请通过 -PbwPath 指定 repo 内相对路径。'; line = $null; column = $null })
        }
    }
    if (-not [string]::IsNullOrWhiteSpace($PbwPath)) {
        $pbwFull = [System.IO.Path]::GetFullPath($PbwPath, $projectRootFull)
        Resolve-PbBridgePathInsideRoot -Root $projectRootFull -Path $pbwFull -ReasonCode 'pbw-path-outside-project' | Out-Null
        $PbwPath = $pbwFull.Substring($projectRootFull.TrimEnd('\', '/').Length).TrimStart('\', '/').Replace('\', '/')
    }

    $workspaceConfig = New-PbBridgeWorkspaceConfiguration -TemplateRoot $templateRoot -WorkspaceId $WorkspaceId -PbwPath $PbwPath
    Merge-PbBridgeWorkspaceConfiguration -Configuration $workspaceConfig -ExistingConfiguration $existingWorkspaceConfig -Overrides $configValues -PbwPathWasExplicit:$pbwPathWasExplicit
    $workspaceConfig.productVersion = $script:ProductVersion
    $workspaceConfig.id = $WorkspaceId
    if ($pbwPathWasExplicit) { $workspaceConfig.pbwPath = $PbwPath }

    foreach ($fieldName in $script:RequiredWorkspaceTextFields) {
        if ([string]::IsNullOrWhiteSpace([string]$workspaceConfig[$fieldName])) {
            $manual.Add([pscustomobject]@{
                file = ".pbbridge/workspaces/$WorkspaceId/workspace.json"
                code = 'workspace-config-semantic-field-empty'
                fieldPath = "workspace.$fieldName"
                message = "workspace 配置字段不能为空白：$fieldName。"
                line = $null
                column = $null
            })
        }
    }
    if ($null -eq $workspaceConfig.includeLibraries -or $null -eq $workspaceConfig.excludeLibraries) {
        $manual.Add([pscustomobject]@{ file = ".pbbridge/workspaces/$WorkspaceId/workspace.json"; code = 'workspace-config-library-filter-null'; fieldPath = 'workspace.includeLibraries/excludeLibraries'; message = 'includeLibraries 和 excludeLibraries 不能为 null。'; line = $null; column = $null })
    }
    if ([int]$workspaceConfig.resultRetentionDays -le 0) {
        $manual.Add([pscustomobject]@{ file = ".pbbridge/workspaces/$WorkspaceId/workspace.json"; code = 'workspace-config-retention-invalid'; fieldPath = 'workspace.resultRetentionDays'; message = 'resultRetentionDays 必须大于 0。'; line = $null; column = $null })
    }

    $projectConfigChanged = -not (Test-PbBridgeJsonEquivalent -Left $existingProjectConfig -Right ([pscustomobject]$projectConfig))
    $workspaceConfigChanged = $null -eq $customWorkspacePath -and -not (Test-PbBridgeJsonEquivalent -Left $existingWorkspaceConfig -Right ([pscustomobject]$workspaceConfig))
    $configurationPlan = New-Object System.Collections.Generic.List[object]
    if ($projectConfigChanged) {
        $configurationPlan.Add([pscustomobject]@{ targetPath = '.pbbridge/project.json'; action = 'write-v7-project-config' })
    }
    if ($workspaceConfigChanged) {
        $configurationPlan.Add([pscustomobject]@{ targetPath = ".pbbridge/workspaces/$WorkspaceId/workspace.json"; action = 'write-v7-workspace-config' })
    }

    $configurationJson = [ordered]@{ project = $projectConfig; workspace = $workspaceConfig } | ConvertTo-Json -Depth 20 -Compress
    $configurationSha256 = Get-PbBridgeTextSha256 -Text $configurationJson
    $plannedInstallFiles = @(
        @($installFiles.ToArray() | ForEach-Object { [pscustomobject]@{ targetPath = $_.targetRelativePath; action = 'replace-with-v7-template' } }) +
        @($configurationPlan.ToArray())
    )
    $installPlan = New-Object System.Collections.Generic.List[object]
    foreach ($file in $installFiles) {
        $installPlan.Add([pscustomobject]@{
            targetPath = $file.targetRelativePath
            action = if (Test-Path -LiteralPath $file.targetPath -PathType Leaf) { 'replace' } else { 'create' }
            source = 'generated'
            workspaceId = $WorkspaceId
        })
    }
    foreach ($classification in $assetClassifications) {
        if ($classification.targetExists -and $classification.classification -in @('managed-modified', 'unmanaged')) {
            $installPlan.Add([pscustomobject]@{
                targetPath = $classification.targetPath
                action = 'preserve'
                source = 'current'
                workspaceId = $WorkspaceId
            })
        }
    }
    $installPlan.Add([pscustomobject]@{
        targetPath = '.pbbridge/project.json'
        action = if ($projectConfigChanged) { if (Test-Path -LiteralPath $existingProjectConfigPath -PathType Leaf) { 'replace' } else { 'create' } } else { 'no-op' }
        source = if ($projectConfigChanged) { 'generated' } else { 'current' }
        workspaceId = $WorkspaceId
    })
    $installPlan.Add([pscustomobject]@{
        targetPath = ".pbbridge/workspaces/$WorkspaceId/workspace.json"
        action = if ($workspaceConfigChanged) { if (Test-Path -LiteralPath $existingWorkspaceConfigPath -PathType Leaf) { 'replace' } else { 'create' } } else { 'no-op' }
        source = if ($workspaceConfigChanged) { 'generated' } else { 'current' }
        workspaceId = $WorkspaceId
    })
    $hasPlannedChanges = @($installPlan.ToArray() | Where-Object { $_.action -in @('create', 'replace') }).Count -gt 0

    $allWorkspaceIds = @($workspaceReferences.ToArray() | ForEach-Object { [string]$_.id } | Sort-Object -Unique)
    foreach ($request in $decisionRequests) {
        $request.workspaceIds = $allWorkspaceIds
        $request.decisionIdentityHash = Get-PbBridgeCanonicalHash -Value ([ordered]@{
            path = [string]$request.path
            classification = [string]$request.classification
            rawSha256 = [string]$request.rawSha256
            normalizedTextSha256 = [string]$request.normalizedTextSha256
            templateRawSha256 = [string]$request.templateRawSha256
            normalizationProfile = $script:NormalizationProfile
            policyHash = $policy.policyHash
            provenanceRawSha256 = if ($null -ne $provenanceRegistryPath) { Get-PbBridgeSha256 -Path $provenanceRegistryPath } else { $null }
        })
    }
    foreach ($preserved in $preservedFiles) { $preserved.workspaceIds = $allWorkspaceIds }
    $publicMappings = @($fieldMappings.ToArray() | ForEach-Object {
        [ordered]@{
            file = $_.file
            parameter = $_.parameter
            configPath = $_.configPath
            value = $_.value
        }
    })
    $normalizedDecisionRequests = @(Sort-PbBridgeGovernancePathItems -Items $decisionRequests.ToArray() -Context 'plan-decision-requests')
    $semanticPlan = [ordered]@{
        productVersion = $script:ProductVersion
        workspaceId = $WorkspaceId
        workspaceIds = $allWorkspaceIds
        pbwPath = $PbwPath
        template = [ordered]@{
            templateVersion = [string]$manifest.templateVersion
            manifestRawSha256 = Get-PbBridgeSha256 -Path $templateManifestPath
            provenanceRawSha256 = if ($null -ne $provenanceRegistryPath) { Get-PbBridgeSha256 -Path $provenanceRegistryPath } else { $null }
        }
        policy = [ordered]@{
            path = '.pbbridge/migration-policy.json'
            exists = [bool]$policy.exists
            policyHash = $policy.policyHash
            files = @($policy.files)
        }
        sourceConfiguration = [ordered]@{
            projectRawSha256 = if (Test-Path -LiteralPath $existingProjectConfigPath -PathType Leaf) { Get-PbBridgeSha256 -Path $existingProjectConfigPath } else { $null }
            workspaceRawSha256 = if ($null -eq $customWorkspacePath -and (Test-Path -LiteralPath $existingWorkspaceConfigPath -PathType Leaf)) { Get-PbBridgeSha256 -Path $existingWorkspaceConfigPath } else { $null }
        }
        documentInputs = @($documentFact.inputs)
        configurationSha256 = $configurationSha256
        assets = @($assetClassifications.ToArray() | Sort-Object targetPath | ForEach-Object {
            [ordered]@{
                targetPath = $_.targetPath
                classification = $_.classification
                rawSha256 = $_.rawSha256
                normalizedTextSha256 = $_.normalizedTextSha256
                normalizationReasonCode = $_.normalizationReasonCode
                templateRawSha256 = $_.templateRawSha256
                templateNormalizedTextSha256 = $_.templateNormalizedTextSha256
                matchedTemplateVersion = $_.matchedTemplateVersion
                assetGroup = $_.assetGroup
            }
        })
        installPlan = @($installPlan.ToArray() | Sort-Object targetPath)
        decisionRequests = $normalizedDecisionRequests
        fieldMappings = $publicMappings
    }
    $computedPlanHash = Get-PbBridgeCanonicalHash -Value $semanticPlan
    if (-not [string]::IsNullOrWhiteSpace($PlanHash) -and $PlanHash -ne $computedPlanHash) {
        $manual.Add([pscustomobject]@{
            file = 'plan.json'
            code = 'migration-plan-stale'
            message = '当前源文件、目标模板、配置、policy 或 provenance 已与决定绑定计划不同；请重新 Plan。'
            line = $null
            column = $null
        })
    }

    $existingTransaction = Resolve-PbBridgeTransactionForPlan -MigrationRoot $migrationRoot -PlanHash $computedPlanHash
    if ($null -ne $existingTransaction) {
        $runId = $existingTransaction.migrationId
        $transactionRoot = $existingTransaction.transactionRoot
    }
    $stagingRoot = Join-Path $transactionRoot 'staging'
    $backupRoot = Join-Path $transactionRoot 'backup'
    $recoveryManifestPath = Join-Path $transactionRoot 'recovery-manifest.json'
    $candidateManifestPath = Join-Path $transactionRoot 'candidate-manifest.json'
    $planPath = Join-Path $transactionRoot 'plan.json'
    $decisionsPath = Join-Path $transactionRoot 'decisions.json'
    $auditResultPath = Join-Path $transactionRoot 'result.json'
    foreach ($file in $installFiles) { $file.stagingPath = Join-Path $stagingRoot $file.targetRelativePath }
    $applyWhatIfRequested = $Apply -and [bool]$WhatIfPreference
    if ($applyWhatIfRequested) {
        # 预检与不可变审计写入不是项目安装；避免 WhatIf 抑制证据目录后导致结果写入失败。
        $WhatIfPreference = $false
    }
    New-Item -ItemType Directory -Path $transactionRoot -Force | Out-Null
    New-Item -ItemType Directory -Path $stagingRoot -Force | Out-Null
    New-Item -ItemType Directory -Path $backupRoot -Force | Out-Null
    $indexDocument = Save-PbBridgeMigrationIndex -MigrationRoot $migrationRoot -PlanHash $computedPlanHash -MigrationId $runId -TransactionRoot $transactionRoot
    Write-PbBridgeJsonFile -Path (Join-Path $transactionRoot 'index.json') -Value $indexDocument
    $planDocument = [ordered]@{
        schemaName = 'pbbridge-v7-template-migration-plan'
        schemaVersion = 8
        productVersion = $script:ProductVersion
        generatedAt = [DateTimeOffset]::UtcNow.ToString('O')
        migrationId = $runId
        planHash = $computedPlanHash
        policy = $semanticPlan.policy
        decisionRequests = $semanticPlan.decisionRequests
        semanticPlan = $semanticPlan
    }
    Write-PbBridgeJsonFile -Path $planPath -Value $planDocument

    $decisionSet = Import-PbBridgeReusableDecisions `
        -MigrationRoot $migrationRoot `
        -TransactionRoot $transactionRoot `
        -PlanHash $computedPlanHash `
        -DecisionRequests $normalizedDecisionRequests
    $validDecisionPaths = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($decision in $decisionSet.decisions | Where-Object action -eq 'preserve-custom-and-continue') {
        [void]$validDecisionPaths.Add([string]$decision.path)
    }
    $awaitingDecisionCandidates = @($normalizedDecisionRequests | Where-Object {
        -not $_.policyDeclared -or -not $validDecisionPaths.Contains([string]$_.path)
    })
    $awaitingDecisions = $awaitingDecisionCandidates
    $policyMissingPaths = @($awaitingDecisions | Where-Object { -not [bool]$_.policyDeclared } | ForEach-Object { [string]$_.path })
    $decisionMissingPaths = @($awaitingDecisions | Where-Object { [bool]$_.policyDeclared } | ForEach-Object { [string]$_.path })
    $awaitingDecisionState = [ordered]@{
        kind = if ($policyMissingPaths.Count -gt 0 -and $decisionMissingPaths.Count -gt 0) {
            'policy-and-decision-missing'
        }
        elseif ($policyMissingPaths.Count -gt 0) {
            'policy-missing'
        }
        elseif ($decisionMissingPaths.Count -gt 0) {
            'decision-missing'
        }
        else {
            'none'
        }
        policyMissingPaths = $policyMissingPaths
        decisionMissingPaths = $decisionMissingPaths
    }
    if ($Apply -and
        $preservedFiles.Count -gt 0 -and
        $awaitingDecisions.Count -eq 0 -and
        [string]::IsNullOrWhiteSpace($PlanHash)) {
        $manual.Add([pscustomobject]@{
            file = 'plan.json'
            code = 'migration-plan-hash-required'
            message = '存在 preserved 决定时 Apply 必须显式绑定当前 -PlanHash；只有无人工决定的计划允许一次性 Plan+Apply。'
            line = $null
            column = $null
        })
    }
    $publicPreservedFiles = @($preservedFiles.ToArray() | Sort-Object targetPath | ForEach-Object {
        $preserved = $_
        $decision = $decisionSet.decisions | Where-Object { [string]::Equals($_.path, $preserved.targetPath, [StringComparison]::OrdinalIgnoreCase) } | Select-Object -First 1
        [ordered]@{
            targetPath = $preserved.targetPath
            rawSha256 = $preserved.rawSha256
            classification = $preserved.classification
            workspaceIds = $preserved.workspaceIds
            installAction = 'preserve'
            decisionAction = if ($null -ne $decision) { [string]$decision.action } else { $null }
            decisionIdentityHash = if ($null -ne $decision) { [string]$decision.decisionIdentityHash } else { $null }
            decisionSetHash = $decisionSet.decisionSetHash
        }
    })

    $manifestSelectionSource = if ($null -ne $existingWorkspaceConfig -and
        -not [string]::IsNullOrWhiteSpace([string]$existingWorkspaceConfig.PSObject.Properties['manifestPath']?.Value)) {
        'configured-workspace-manifest'
    }
    elseif (Test-Path -LiteralPath (Join-Path $projectRootFull (".pbbridge\workspaces\{0}\artifacts\pbbridge\manifest.json" -f $WorkspaceId)) -PathType Leaf) {
        'existing-workspace-manifest'
    }
    else {
        'canonical-workspace-manifest'
    }

    $phase = if ($Apply) { 'apply' } else { 'plan' }
    $outcome = if ($manual.Count -gt 0) {
        'blocked'
    }
    elseif ($awaitingDecisions.Count -gt 0) {
        'awaiting-decisions'
    }
    elseif ($hasPlannedChanges) {
        'ready-to-apply'
    }
    else {
        'no-change'
    }
    $report = [ordered]@{
        schemaName = 'pbbridge-v7-template-migration'
        schemaVersion = 8
        productVersion = $script:ProductVersion
        generatedAt = [DateTimeOffset]::UtcNow.ToString('O')
        migrationId = $runId
        phase = $phase
        outcome = $outcome
        applyRequested = [bool]$Apply
        planHash = $computedPlanHash
        requestedPlanHash = if ([string]::IsNullOrWhiteSpace($PlanHash)) { $null } else { $PlanHash }
        decisionSetHash = $decisionSet.decisionSetHash
        decisions = @($decisionSet.decisions)
        awaitingDecisions = $awaitingDecisions
        awaitingDecisionState = $awaitingDecisionState
        projectRoot = $projectRootFull
        toolkitRoot = $toolkitRootFull
        workspaceId = $WorkspaceId
        manifestSelection = [ordered]@{
            source = $manifestSelectionSource
            path = [string]$workspaceConfig.manifestPath
            workspaceId = $WorkspaceId
        }
        provenance = [ordered]@{
            registryPath = $provenanceRegistryPath
            registryLoaded = $null -ne $provenanceRegistry
            registrySchemaVersion = if ($null -ne $provenanceRegistry) { [int]$provenanceRegistry.schemaVersion } else { $null }
            normalizationProfile = $script:NormalizationProfile
            classifications = $assetClassifications.ToArray()
        }
        policy = [ordered]@{
            path = $policy.path
            exists = $policy.exists
            policyHash = $policy.policyHash
            files = $policy.files
        }
        fieldMappings = $publicMappings
        manualMigrations = $manual.ToArray()
        installFiles = $plannedInstallFiles
        installPlan = $installPlan.ToArray()
        preservedFiles = $publicPreservedFiles
        compatibility = [ordered]@{ status = 'not-checked'; checks = @(); issues = @() }
        candidateSnapshot = [ordered]@{
            manifestPath = $candidateManifestPath
            snapshotSha256 = $null
            inputs = @()
        }
        config = [ordered]@{ project = $projectConfig; workspace = $workspaceConfig }
        documentInputs = @($documentFact.inputs)
        configurationSha256 = $configurationSha256
        migrationVerdict = if ($manual.Count -gt 0) { 'blocked' } elseif ($awaitingDecisions.Count -gt 0) { 'awaiting-decisions' } elseif ($hasPlannedChanges) { 'changes-planned' } else { 'already-current' }
        audit = [ordered]@{
            planPath = $planPath
            decisionsPath = $decisionsPath
            resultPath = $auditResultPath
            indexPath = Join-Path $migrationRoot 'index.json'
        }
        transaction = [ordered]@{
            root = $transactionRoot
            stagingRoot = $stagingRoot
            backupRoot = $backupRoot
            recoveryManifestPath = $recoveryManifestPath
            candidateManifestPath = $candidateManifestPath
            candidateValidated = $false
            installedValidated = $false
            retentionDays = [int]$workspaceConfig.resultRetentionDays
            cleanupPolicy = 'retain-failed; remove-successful-staging-and-backup; prune-expired-results'
            cleanupStatus = 'not-started'
        }
        actualWrites = @()
        rollback = [ordered]@{ attempted = $false; succeeded = $null; errors = @(); restoredFiles = @() }
        failure = [ordered]@{ reasonCode = $null; detail = $null }
        wrapperSyntaxValid = $false
        wrapperSyntaxScope = 'none'
        nextAction = if ($manual.Count -gt 0) {
            '先处理阻断项并重新 Plan；旧决定不得复用。'
        }
        elseif ($awaitingDecisionState.kind -eq 'policy-and-decision-missing') {
            '先为 policyDeclared=false 的路径补充 .pbbridge/migration-policy.json 并重新 Plan；旧 planHash 已失效，再使用新 planHash 对仍待决定路径执行 Decide。'
        }
        elseif ($awaitingDecisionState.kind -eq 'policy-missing') {
            '为 policyDeclared=false 的路径补充 .pbbridge/migration-policy.json 并重新 Plan；随后使用 -Decide -PlanHash <hash> -DecisionPath <path> -Reason <reason>。'
        }
        elseif ($awaitingDecisionState.kind -eq 'decision-missing') {
            "policy 已声明；使用 -Decide -PlanHash $computedPlanHash -DecisionPath <path> -Reason <reason> 绑定当前计划，不需要再次补充 policy。"
        }
        elseif (-not $hasPlannedChanges) {
            "$script:ProductVersion 配置和受管资产已是当前状态，无需写入。"
        }
        elseif (-not $Apply) {
            New-PbBridgeTemplateMigrationApplyCommand `
                -ProjectRoot $projectRootFull `
                -ToolkitRoot $toolkitRootFull `
                -WorkspaceId $WorkspaceId `
                -PbwPath $PbwPath `
                -PlanHash $computedPlanHash
        }
        else {
            '执行绑定计划的事务安装与 preserved 兼容性验证。'
        }
    }

    if (-not $Apply -or $manual.Count -gt 0 -or $awaitingDecisions.Count -gt 0 -or (-not $hasPlannedChanges)) {
        Write-PbBridgeJsonFile -Path $auditResultPath -Value $report
        Write-PbBridgeMigrationReport -Target $reportTarget -Value $report
        return [pscustomobject]$report
    }

    $applyShouldProceed = $true
    if ($applyWhatIfRequested) {
        $WhatIfPreference = $true
        try {
            $applyShouldProceed = $PSCmdlet.ShouldProcess(
                $projectRootFull,
                "应用 workspace '$WorkspaceId' 的模板迁移计划 $computedPlanHash")
        }
        finally {
            $WhatIfPreference = $false
        }
    }
    else {
        $applyShouldProceed = $PSCmdlet.ShouldProcess(
            $projectRootFull,
            "应用 workspace '$WorkspaceId' 的模板迁移计划 $computedPlanHash")
    }
    if (-not $applyShouldProceed) {
        $report.phase = 'apply'
        $report.outcome = 'ready-to-apply'
        $report.migrationVerdict = 'changes-planned'
        $report.nextAction = New-PbBridgeTemplateMigrationApplyCommand `
            -ProjectRoot $projectRootFull `
            -ToolkitRoot $toolkitRootFull `
            -WorkspaceId $WorkspaceId `
            -PbwPath $PbwPath `
            -PlanHash $computedPlanHash
        Write-PbBridgeJsonFile -Path $auditResultPath -Value $report
        Write-PbBridgeMigrationReport -Target $reportTarget -Value $report
        return [pscustomobject]$report
    }

    $recoveryEntries = New-Object System.Collections.Generic.List[object]
    $recoveryPrepared = $false
    try {
        New-Item -ItemType Directory -Path $stagingRoot -Force | Out-Null
        New-Item -ItemType Directory -Path $backupRoot -Force | Out-Null
        foreach ($file in $installFiles) {
            $stagingParent = Split-Path -Parent $file.stagingPath
            if (-not (Test-Path -LiteralPath $stagingParent)) { New-Item -ItemType Directory -Path $stagingParent -Force | Out-Null }
            Copy-Item -LiteralPath $file.templatePath -Destination $file.stagingPath -Force
        }
        foreach ($preserved in $preservedFiles) {
            $preservedStagingPath = Join-Path $stagingRoot ([string]$preserved.targetPath)
            $preservedParent = Split-Path -Parent $preservedStagingPath
            if (-not (Test-Path -LiteralPath $preservedParent)) { New-Item -ItemType Directory -Path $preservedParent -Force | Out-Null }
            Copy-Item -LiteralPath $preserved.targetFullPath -Destination $preservedStagingPath -Force
            if ((Get-PbBridgeSha256 -Path $preservedStagingPath) -ne [string]$preserved.rawSha256) {
                throw "preserved-staging-hash-mismatch: $($preserved.targetPath)"
            }
        }

        $stagedProjectConfigPath = Join-Path $stagingRoot '.pbbridge\project.json'
        New-Item -ItemType Directory -Path (Split-Path -Parent $stagedProjectConfigPath) -Force | Out-Null
        if ($projectConfigChanged) {
            $projectConfig | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $stagedProjectConfigPath -Encoding UTF8
            $installFiles.Add([pscustomobject]@{ templatePath = $null; targetPath = (Join-Path $projectRootFull '.pbbridge\project.json'); targetRelativePath = '.pbbridge/project.json'; stagingPath = $stagedProjectConfigPath })
        }
        else {
            Copy-Item -LiteralPath $existingProjectConfigPath -Destination $stagedProjectConfigPath -Force
        }

        $stagedWorkspaceConfigPath = Join-Path $stagingRoot (".pbbridge\workspaces\{0}\workspace.json" -f $WorkspaceId)
        New-Item -ItemType Directory -Path (Split-Path -Parent $stagedWorkspaceConfigPath) -Force | Out-Null
        if ($workspaceConfigChanged) {
            $workspaceConfig | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $stagedWorkspaceConfigPath -Encoding UTF8
            $installFiles.Add([pscustomobject]@{ templatePath = $null; targetPath = (Join-Path $projectRootFull (".pbbridge\workspaces\{0}\workspace.json" -f $WorkspaceId)); targetRelativePath = ".pbbridge/workspaces/$WorkspaceId/workspace.json"; stagingPath = $stagedWorkspaceConfigPath })
        }
        else {
            Copy-Item -LiteralPath $existingWorkspaceConfigPath -Destination $stagedWorkspaceConfigPath -Force
        }

        $candidateInputs = New-Object System.Collections.Generic.List[object]
        foreach ($planEntry in @($installPlan.ToArray())) {
            $candidatePath = Join-Path $stagingRoot ([string]$planEntry.targetPath)
            if (-not (Test-Path -LiteralPath $candidatePath -PathType Leaf)) {
                throw "candidate-input-missing: $($planEntry.targetPath)"
            }
            $identity = if ([System.IO.Path]::GetExtension($candidatePath) -in @('.ps1', '.psm1')) { Get-PbBridgeTextIdentity -Path $candidatePath } else { $null }
            $candidateDecision = $decisionSet.decisions | Where-Object { [string]::Equals($_.path, $planEntry.targetPath, [StringComparison]::OrdinalIgnoreCase) } | Select-Object -First 1
            $candidateInputs.Add([pscustomobject]@{
                targetPath = [string]$planEntry.targetPath
                workspaceId = $WorkspaceId
                workspaceIds = if ($null -ne $candidateDecision) { @($candidateDecision.workspaceIds) } else { @($WorkspaceId) }
                source = [string]$planEntry.source
                installAction = [string]$planEntry.action
                rawSha256 = Get-PbBridgeSha256 -Path $candidatePath
                normalizedTextSha256 = if ($null -ne $identity) { $identity.normalizedTextSha256 } else { $null }
                normalizationProfile = if ($null -ne $identity) { $identity.normalizationProfile } else { $null }
                decisionAction = if ($null -ne $candidateDecision) { [string]$candidateDecision.action } else { $null }
                decisionIdentityHash = if ($null -ne $candidateDecision) { [string]$candidateDecision.decisionIdentityHash } else { $null }
                decisionSetHash = if ($null -ne $candidateDecision) { $decisionSet.decisionSetHash } else { $null }
            })
        }
        $candidateManifest = [ordered]@{
            schemaName = 'pbbridge-v7-template-migration-candidate'
            schemaVersion = 8
            productVersion = $script:ProductVersion
            migrationId = $runId
            planHash = $computedPlanHash
            decisionSetHash = $decisionSet.decisionSetHash
            workspaceId = $WorkspaceId
            inputs = $candidateInputs.ToArray()
        }
        $candidateSnapshotSha256 = Get-PbBridgeTextSha256 -Text ($candidateManifest | ConvertTo-Json -Depth 10 -Compress)
        $candidateManifest.snapshotSha256 = $candidateSnapshotSha256
        Write-PbBridgeJsonFile -Path $candidateManifestPath -Value $candidateManifest
        $report.candidateSnapshot.snapshotSha256 = $candidateSnapshotSha256
        $report.candidateSnapshot.inputs = $candidateInputs.ToArray()

        if ($FailureInjection -eq 'candidate-syntax') {
            $candidatePath = @(Get-ChildItem -LiteralPath $stagingRoot -Recurse -File | Where-Object Extension -eq '.ps1') | Select-Object -First 1
            if ($null -ne $candidatePath) { Add-Content -LiteralPath $candidatePath.FullName -Value "`nparam(" -Encoding UTF8 }
        }
        if ($FailureInjection -eq 'candidate-identity') {
            $invalidWorkspaceConfig = Get-Content -LiteralPath $stagedWorkspaceConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
            $invalidWorkspaceConfig.id = 'wrong-workspace'
            $invalidWorkspaceConfig | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $stagedWorkspaceConfigPath -Encoding UTF8
        }
        $candidateIssues = @(Test-PbBridgeCandidateTree `
            -StagingRoot $stagingRoot `
            -ProjectRoot $projectRootFull `
            -WorkspaceId $WorkspaceId `
            -TemplateManifestPath $templateManifestPath `
            -ToolkitRoot $toolkitRootFull `
            -PreservedRelativePath @($preservedFiles | ForEach-Object { [string]$_.targetPath }))
        if ($candidateIssues.Count -gt 0) {
            foreach ($issue in $candidateIssues) { $manual.Add($issue) }
            throw 'candidate-validation-failed'
        }
        $report.transaction.candidateValidated = $true
        $report.wrapperSyntaxValid = $true
        $report.wrapperSyntaxScope = 'candidate'
        $compatibility = Test-PbBridgePreservedCompatibility -StagingRoot $stagingRoot -PreservedEntries $preservedFiles.ToArray() -ToolkitRoot $toolkitRootFull
        $report.compatibility.checks = $compatibility.checks
        $report.compatibility.issues = $compatibility.issues
        $report.compatibility.status = if ($compatibility.issues.Count -eq 0) { 'clear' } else { 'blocked' }
        if ($compatibility.issues.Count -gt 0) {
            foreach ($issue in $compatibility.issues) { $manual.Add($issue) }
            throw 'blocked-incompatible-customization'
        }

        $currentDocuments = Get-PbBridgeDocumentRuleFact -ProjectRoot $projectRootFull -TemplateRoot $templateRoot -Manifest $manifest
        if ((Get-PbBridgeCanonicalHash -Value @($currentDocuments.inputs)) -ne (Get-PbBridgeCanonicalHash -Value @($documentFact.inputs))) {
            $manual.Add([pscustomobject]@{ file='document-rules.json'; code='migration-plan-stale'; message='文档或规则在安装前变化；重新 Plan。'; line=$null; column=$null })
            throw 'candidate-validation-failed'
        }

        foreach ($file in $installFiles) {
            $target = Resolve-PbBridgePathInsideRoot -Root $projectRootFull -Path $file.targetPath -ReasonCode 'install-target-outside-project'
            $existed = Test-Path -LiteralPath $target -PathType Leaf
            $backupPath = Join-Path $backupRoot $file.targetRelativePath
            if ($existed) {
                New-Item -ItemType Directory -Path (Split-Path -Parent $backupPath) -Force | Out-Null
                Copy-Item -LiteralPath $target -Destination $backupPath -Force
            }
            $recoveryEntries.Add([pscustomobject]@{
                targetPath = $target
                targetRelativePath = [string]$file.targetRelativePath
                stagingPath = $file.stagingPath
                backupPath = $backupPath
                existed = $existed
                candidateSha256 = Get-PbBridgeSha256 -Path $file.stagingPath
                originalSha256 = if ($existed) { Get-PbBridgeSha256 -Path $target } else { $null }
            })
        }
        [ordered]@{
            schemaName = 'pbbridge-v7-template-migration-recovery'
            schemaVersion = 8
            productVersion = $script:ProductVersion
            migrationId = $runId
            planHash = $computedPlanHash
            entries = $recoveryEntries.ToArray()
        } | ForEach-Object { Write-PbBridgeJsonFile -Path $recoveryManifestPath -Value $_ }
        $recoveryPrepared = $true

        $commitIndex = 0
        foreach ($entry in $recoveryEntries) {
            $targetParent = Split-Path -Parent $entry.targetPath
            if (-not (Test-Path -LiteralPath $targetParent)) { New-Item -ItemType Directory -Path $targetParent -Force | Out-Null }
            $temporaryPath = Join-Path $targetParent ('.{0}.{1}.tmp' -f ([System.IO.Path]::GetFileName($entry.targetPath)), $runId)
            Copy-Item -LiteralPath $entry.stagingPath -Destination $temporaryPath -Force
            Move-Item -LiteralPath $temporaryPath -Destination $entry.targetPath -Force
            $commitIndex++
            $report.actualWrites = @($recoveryEntries | Select-Object -First $commitIndex | ForEach-Object {
                [ordered]@{
                    targetPath = [string]$_.targetRelativePath
                    beforeRawSha256 = $_.originalSha256
                    afterRawSha256 = $_.candidateSha256
                }
            })
            if ($FailureInjection -eq 'file-locked' -and $commitIndex -eq 1) { throw 'failure-injection-file-locked' }
        }

        if ($FailureInjection -eq 'write-truncated') {
            [System.IO.File]::WriteAllText($recoveryEntries[0].targetPath, 'truncated')
        }
        if ($FailureInjection -in @('post-install-hash', 'rollback-failure')) {
            Add-Content -LiteralPath $recoveryEntries[0].targetPath -Value "`n# hash drift" -Encoding UTF8
        }

        foreach ($entry in $recoveryEntries) {
            if ((Get-PbBridgeSha256 -Path $entry.targetPath) -ne $entry.candidateSha256) {
                throw "post-install-hash-mismatch: $($entry.targetPath)"
            }
        }
        foreach ($preserved in $preservedFiles) {
            if ((Get-PbBridgeSha256 -Path $preserved.targetFullPath) -ne [string]$preserved.rawSha256) {
                throw "post-install-preserved-hash-mismatch: $($preserved.targetPath)"
            }
        }
        $report.transaction.installedValidated = $true
        $report.wrapperSyntaxValid = $true
        $report.wrapperSyntaxScope = 'installed'
        $report.phase = 'completed'
        $report.outcome = if (-not $hasPlannedChanges) { 'no-change' } elseif ($preservedFiles.Count -gt 0) { 'applied-with-preserved-customizations' } else { 'applied' }
        $report.migrationVerdict = if ($hasPlannedChanges) { 'changes-applied' } else { 'already-current' }
        $report.nextAction = if ($hasPlannedChanges) {
                "$script:ProductVersion 配置、受管模板与 preserved 自定义文件已验证；重新生成 workspace facts 并执行 V8 preflight。"
        }
        else {
                "$script:ProductVersion 配置、受管模板和 preserved 自定义文件仍为当前且兼容；无需项目写入。"
        }
    }
    catch {
        $failureDetail = $_.Exception.Message
        $report.failure.reasonCode = if ($failureDetail -eq 'blocked-incompatible-customization') {
            'blocked-incompatible-customization'
        }
        elseif ($failureDetail -eq 'candidate-validation-failed' -or
            $failureDetail.StartsWith('candidate-input-missing:', [StringComparison]::Ordinal)) {
            'candidate-validation-failed'
        }
        elseif ($report.transaction.candidateValidated) {
            'post-install-validation-failed'
        }
        else {
            'candidate-validation-failed'
        }
        $report.failure.detail = $failureDetail
        $report.phase = 'completed'
        if ($failureDetail -eq 'blocked-incompatible-customization') {
            $report.rollback.attempted = $false
            $report.rollback.succeeded = $null
            $report.rollback.errors = @()
            $report.outcome = 'blocked-incompatible-customization'
            $report.migrationVerdict = 'blocked-incompatible-customization'
        }
        else {
            $report.rollback.attempted = $recoveryEntries.Count -gt 0
            $rollbackErrors = [Collections.Generic.List[string]]::new()
            if ($FailureInjection -eq 'rollback-failure') {
                $rollbackErrors.Add('failure-injection-rollback-failed: 按 recovery manifest 手工恢复全部写入路径。')
            }
            else {
                foreach ($errorMessage in @(Restore-PbBridgeMigration -Entries $recoveryEntries.ToArray())) {
                    $rollbackErrors.Add($errorMessage)
                }
            }
            $report.rollback.restoredFiles = @(foreach ($entry in $recoveryEntries) {
                $restoredHash = $null
                $matchesOriginal = $false
                try {
                    $observation = Get-PbBridgeRecoveryObservation -Entry $entry
                    $restoredHash = $observation.restoredRawSha256
                    $matchesOriginal = $observation.matchesOriginal
                    if (-not $matchesOriginal) {
                        $rollbackErrors.Add("rollback-original-state-mismatch: $($entry.targetRelativePath)")
                    }
                }
                catch {
                    $rollbackErrors.Add("rollback-verification-failed: $($entry.targetRelativePath): $($_.Exception.Message)")
                }
                [ordered]@{
                    targetPath = [string]$entry.targetRelativePath
                    expectedRawSha256 = $entry.originalSha256
                    restoredRawSha256 = $restoredHash
                    matchesOriginal = $matchesOriginal
                }
            })
            $report.outcome = 'rolled-back'
            $report.rollback.succeeded = $rollbackErrors.Count -eq 0
            if ($report.rollback.succeeded -and $recoveryPrepared) {
                try {
                    $recovery = [IO.File]::ReadAllText($recoveryManifestPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
                    if (-not (Test-PbBridgeRecordedRollback -Result $report -Recovery $recovery)) {
                        throw '恢复清单与事务身份或逐项核验结果不符。'
                    }
                }
                catch {
                    $rollbackErrors.Add("rollback-manifest-verification-failed: $($_.Exception.Message)")
                }
            }
            $report.rollback.errors = $rollbackErrors.ToArray()
            $report.rollback.succeeded = $rollbackErrors.Count -eq 0
            $report.outcome = if ($rollbackErrors.Count -eq 0) { 'rolled-back' } else { 'recovery-required' }
            $report.migrationVerdict = if ($rollbackErrors.Count -eq 0) { 'failed-and-rolled-back' } else { 'recovery-required' }
        }
        $report.transaction.cleanupStatus = 'retained-after-failure'
        $report.nextAction = if ($report.outcome -eq 'recovery-required') {
            "事务安装及自动回滚失败：$failureDetail。立即按 recovery manifest 恢复记录的目标路径，核对 rawSha256 后再重新 Plan。"
        }
        else {
            "事务安装失败：$failureDetail。检查 recovery manifest 后重新运行 dry-run。"
        }
    }

    $report.fieldMappings = $publicMappings
    $report.manualMigrations = $manual.ToArray()
    if ($report.outcome -in @('applied', 'applied-with-preserved-customizations', 'no-change')) {
        $report.transaction.cleanupStatus = 'pending'
        try {
            Write-PbBridgeMigrationTerminalAudit -Path $auditResultPath -Value $report
            $committed = [IO.File]::ReadAllText($auditResultPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
            if ($committed.schemaName -cne $report.schemaName -or $committed.schemaVersion -ne $report.schemaVersion -or
                $committed.migrationId -cne $runId -or $committed.planHash -cne $computedPlanHash -or
                $committed.phase -cne $report.phase -or $committed.outcome -cne $report.outcome -or
                $committed.transaction.installedValidated -isnot [bool] -or -not $committed.transaction.installedValidated) {
                throw '读回的 result.json 与本次已验证安装不符。'
            }
        }
        catch {
            throw "migration-terminal-audit-commit-failed: $auditResultPath`: $($_.Exception.Message)"
        }

        try {
            foreach ($ephemeralRoot in @($stagingRoot, $backupRoot)) {
                if (Test-Path -LiteralPath $ephemeralRoot) {
                    Remove-Item -LiteralPath $ephemeralRoot -Recurse -Force
                }
                New-Item -ItemType Directory -Path $ephemeralRoot -Force | Out-Null
            }
            $report.transaction.cleanupStatus = 'successful-audit-retained-ephemeral-content-removed'
        }
        catch {
            $report.transaction.cleanupStatus = 'successful-transaction-retained'
            $report.transaction.cleanupError = $_.Exception.Message
        }
        try {
            Write-PbBridgeMigrationTerminalAudit -Path $auditResultPath -Value $report
        }
        catch {
            $report.transaction.cleanupAuditError = $_.Exception.Message
            [Console]::Error.WriteLine("migration-terminal-audit-cleanup-update-failed: $auditResultPath`: $($_.Exception.Message)")
        }
    }
    else {
        Write-PbBridgeMigrationTerminalAudit -Path $auditResultPath -Value $report
    }

    Write-PbBridgeMigrationReport -Target $reportTarget -Value $report
    return [pscustomobject]$report
}

function Get-PbBridgeDocumentRuleFact {
    param([string]$ProjectRoot, [string]$TemplateRoot, $Manifest)
    # Legacy/minimal manifests without documents have no document obligations.
    $documents = @($Manifest.managedFiles | Where-Object { [string]$_.targetPath -in @('AGENTS.md', '.gitignore', '.gitattributes') })
    if ($documents.Count -eq 0) { return [pscustomobject]@{ rules=@(); inputs=@() } }
    $rulesPath = Resolve-PbBridgePathInsideRoot -Root $TemplateRoot -Path (Join-Path $TemplateRoot ([string]$Manifest.documentRules)) -ReasonCode 'document-rules-outside-template'
    $metadata = Get-Content -LiteralPath $rulesPath -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($metadata.schemaName -ne 'pbbridge-template-document-rules' -or $metadata.schemaVersion -ne 1) { throw 'document-rules-invalid' }
    $inputs = @([ordered]@{ path='template/document-rules.json'; rawSha256=Get-PbBridgeSha256 -Path $rulesPath })
    $facts = foreach ($document in $documents) {
        $relative = [string]$document.targetPath
        $target = Resolve-PbBridgePathInsideRoot -Root $ProjectRoot -Path (Join-Path $ProjectRoot $relative) -ReasonCode 'managed-target-outside-project'
        $exists = Test-Path -LiteralPath $target -PathType Leaf
        $inputs += [ordered]@{ path=$relative; rawSha256=if ($exists) { Get-PbBridgeSha256 -Path $target } else { $null } }
        $lines = if ($exists) { @([IO.File]::ReadAllLines($target, [Text.Encoding]::UTF8) | ForEach-Object { $_.Trim() }) } else { @() }
        foreach ($rule in @($metadata.rules | Where-Object path -eq $relative)) {
            $matched = $false
            switch ([string]$rule.kind) {
                'fragment' {
                    $matched = @($lines | Where-Object { ($_ -creplace '^(?:[0-9]+[.] |[-] )', '') -ceq [string]$rule.fragment }).Count -gt 0
                }
                'workspace-command-fragment' {
                    # Only the workspace argument is variable; the surrounding contract
                    # remains exact. Never infer equivalence from arbitrary prose.
                    $expression = [regex]::Escape([string]$rule.fragment).Replace([regex]::Escape('--workspace <id>'), '--workspace (?:<id>|[A-Za-z0-9_.-]+|''[A-Za-z0-9_.-]+''|"[A-Za-z0-9_.-]+")')
                    $matched = @($lines | Where-Object { ($_ -creplace '^(?:[0-9]+[.] |[-] )', '') -cmatch ('^' + $expression + '$') }).Count -gt 0
                }
                'lfs-advice' {
                    $matched = @($lines | Where-Object { -not $_.StartsWith('#') -and $_ -cmatch '(?:^|\s)filter=lfs(?:\s|$)' }).Count -gt 0
                }
                'ignore-directory' {
                    # Accept the declared directory or an enclosing directory. Reject any
                    # negation under that namespace conservatively, including wildcard exceptions.
                    $pattern = [string]$rule.pattern
                    $matched = @($lines | Where-Object { $_.TrimStart('/') -ceq $pattern -or $_.TrimStart('/') -ceq '.pbbridge/' }).Count -gt 0
                    $directory = $pattern.TrimEnd('/')
                    if (@($lines | Where-Object {
                        if (-not $_.StartsWith('!')) { return $false }
                        $exception = $_.Substring(1).TrimStart('/')
                        return $exception -eq '.pbbridge/' -or $exception -eq $directory -or
                            $exception.StartsWith($directory + '/', [StringComparison]::Ordinal) -or
                            $directory -like $exception.TrimEnd('/') -or ($directory + '/probe') -like $exception
                    }).Count -gt 0) { $matched=$false }
                }
                'binary-attribute' {
                    # Prove universal -text using only the consumer extension or a
                    # universal pattern. Any later overlapping text assignment (even
                    # a subset/unsupported glob) invalidates that proof. A subsequent
                    # universal -text restores it; subset assignments cannot do so.
                    $extension = ([string]$rule.pattern).Substring(2)
                    $matched = $false
                    foreach ($line in $lines) {
                        if (-not $line -or $line.StartsWith('#')) { continue }
                        $parts = @($line -split '\s+')
                        if ($parts.Count -lt 2) { $matched=$false; continue }
                        $pattern = $parts[0]
                        $universal = $pattern -cin @([string]$rule.pattern, '*', '**/*')
                        # A literal terminal extension can prove disjointness. Unknown
                        # wildcard/quoted/macro syntax remains potentially overlapping.
                        $disjoint = $pattern -cmatch '[.]([A-Za-z0-9]+)$' -and $Matches[1] -cne $extension
                        if ($disjoint) { continue }
                        foreach ($attribute in $parts[1..($parts.Count-1)]) {
                            if ($attribute -ceq '-text' -or $attribute -ceq 'binary') {
                                if ($universal) { $matched=$true }
                            }
                            elseif ($attribute -cin @('text','!text') -or $attribute.StartsWith('text=', [StringComparison]::Ordinal)) { $matched=$false }
                            elseif ($attribute -cnotmatch '^[-!]?(?:filter|diff|merge|eol|working-tree-encoding|ident|export-ignore|export-subst)(?:=|$)') {
                                # An unrecognized attribute may invoke a text-setting macro.
                                $matched=$false
                            }
                        }
                    }
                }
                default { throw "document-rule-kind-unsupported: $($rule.ruleId)" }
            }
            [pscustomobject]@{ path=$relative; ruleId=[string]$rule.ruleId; classification=[string]$rule.classification; scope=[string]$rule.scope;
                matched=$matched; snippet=('templates/external-project/' + [string]$rule.snippet); code=if ($matched) { 'template-document-rule-matched' } else { 'template-document-rule-missing' };
                message=if ($matched) { "规则 $($rule.ruleId) 已满足；适用范围 $($rule.scope)。" } else { "规则 $($rule.ruleId) 未满足；影响 $($rule.scope)。合并片段 $($rule.snippet) 后重新 Plan / upgrade-check。" } }
        }
    }
    [pscustomobject]@{ rules=@($facts); inputs=@($inputs) }
}

function Get-PbBridgeTemplateUpgradeFact {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$ProjectRoot, [Parameter(Mandatory)][string]$ToolkitRoot,
        [Parameter(Mandatory)][string]$WorkspaceId, [string]$WorkspaceConfigurationPath)

    $templateRoot = Join-Path $ToolkitRoot 'templates/external-project'
    $manifest = Get-Content -LiteralPath (Join-Path $templateRoot 'template-manifest.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    $registry = Get-Content -LiteralPath (Join-Path $templateRoot ([string]$manifest.provenanceRegistry)) -Raw -Encoding UTF8 | ConvertFrom-Json
    $policy = Read-PbBridgeMigrationPolicy -ProjectRoot $ProjectRoot -ToolkitRoot $ToolkitRoot
    $assets = foreach ($file in @($manifest.managedFiles | Where-Object mergeMode -eq 'overwrite-if-template-managed')) {
        $target = Resolve-PbBridgePathInsideRoot -Root $ProjectRoot -Path (Join-Path $ProjectRoot ([string]$file.targetPath)) -ReasonCode 'managed-target-outside-project'
        # Legacy expert wrappers are checked when installed, never required on new-entry projects.
        if ([string]$file.targetPath -in @('scripts/pbbridge-import-sr.ps1', 'scripts/pbbridge-import-plan.ps1') -and
            -not (Test-Path -LiteralPath $target -PathType Leaf)) { continue }
        $fact = Resolve-PbBridgeManagedFileClassification -TargetPath $target -TemplatePath (Join-Path $templateRoot ([string]$file.templatePath)) -TargetRelativePath ([string]$file.targetPath) -ProvenanceRegistry $registry
        [pscustomobject]@{ path = [string]$file.targetPath; classification = $fact.classification;
            current = $fact.classification -eq 'managed-current-exact' -or
                ($fact.classification -eq 'managed-known-format-variant' -and $fact.matchedTemplateVersion -eq $script:ProductVersion);
            preserved = @($policy.files | Where-Object { [string]::Equals($_.path, $file.targetPath, [StringComparison]::OrdinalIgnoreCase) }).Count -eq 1 }
    }
    $documentFact = Get-PbBridgeDocumentRuleFact -ProjectRoot $ProjectRoot -TemplateRoot $templateRoot -Manifest $manifest
    $paths = @($manifest.managedFiles | ForEach-Object { Join-Path $ProjectRoot ([string]$_.targetPath) }) +
        @((Join-Path $ProjectRoot '.pbbridge/project.json'), (Join-Path $ProjectRoot ".pbbridge/workspaces/$WorkspaceId/workspace.json"))
    $workspaceConfig = if ($WorkspaceConfigurationPath) { Resolve-PbBridgePathInsideRoot -Root $ProjectRoot -Path $WorkspaceConfigurationPath -ReasonCode 'workspace-config-outside-project' } else { Join-Path $ProjectRoot ".pbbridge/workspaces/$WorkspaceId/workspace.json" }
    $paths += $workspaceConfig
    $versions = foreach ($path in @('.pbbridge/project.json', $workspaceConfig)) {
        $configPath = if ([IO.Path]::IsPathRooted($path)) { $path } else { Join-Path $ProjectRoot $path }
        $config = Get-Content -LiteralPath $configPath -Raw -Encoding UTF8 | ConvertFrom-Json
        [pscustomobject]@{ path=[IO.Path]::GetRelativePath($ProjectRoot, $configPath).Replace('\','/'); version=[string]$config.productVersion; supported=(Test-PbBridgeSupportedSourceProductVersion ([string]$config.productVersion)); current=[string]$config.productVersion -eq $script:ProductVersion }
    }
    $recoveryEvidence = [System.Collections.Generic.List[string]]::new()
    $recovery = @(Get-PbBridgeUnresolvedRecovery -MigrationRoot (Join-Path $ProjectRoot '.pbbridge/local/migrations') -ScopePaths $paths -EvidencePaths $recoveryEvidence)
    $currentInputs = @((Join-Path $ProjectRoot '.pbbridge/project.json'), $workspaceConfig,
        (Join-Path $templateRoot 'template-manifest.json'), (Join-Path $templateRoot ([string]$manifest.provenanceRegistry))) +
        @($assets | ForEach-Object { Join-Path $ProjectRoot ([string]$_.path) })
    [pscustomobject]@{ versions=@($versions); assets=@($assets); documentRules=@($documentFact.rules); recovery=$recovery; policyIssues=@($policy.issues);
        evidencePaths=@(($currentInputs + @($documentFact.inputs | ForEach-Object { if ($_.path -eq 'template/document-rules.json') { Join-Path $templateRoot 'document-rules.json' } else { Join-Path $ProjectRoot $_.path } }) + $recoveryEvidence.ToArray()) | Select-Object -Unique) }
}

Export-ModuleMember -Function Invoke-PbBridgeTemplateMigration, Get-PbBridgeTemplateUpgradeFact
