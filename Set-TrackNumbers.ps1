
<#
.SYNOPSIS
    Updates FLAC disc and track number metadata based on filenames.

.DESCRIPTION
    Set-TrackNumbers.ps1 extracts disc and track numbers from
    FLAC filenames and updates the corresponding Vorbis Comment
    metadata fields using metaflac.

    Supported filename prefixes:
        101  -> DISCNUMBER=1,  TRACKNUMBER=101
        201  -> DISCNUMBER=2,  TRACKNUMBER=201
        1001 -> DISCNUMBER=10, TRACKNUMBER=1001

    Only DISCNUMBER and TRACKNUMBER are modified.
    All other metadata and filenames remain unchanged.

    The script uses the MusicLibraryTools library module and reads
    the metaflac executable path from the [Tools] section of
    mTools.ini, located in the script directory.

    By default, the script runs in dry-run mode.
    No files are modified unless -Apply is specified.

.PARAMETER Path
    Directory containing the FLAC files to process.
    Subdirectories are not processed.

.PARAMETER Apply
    Enables actual metadata modification.
    Without this switch, the script only displays planned changes.

.EXAMPLE
    .\Set-TrackNumbers.ps1 -Path "D:\Music\Album"

    Preview metadata changes without modifying files.

.EXAMPLE
    .\Set-TrackNumbers.ps1 -Path "D:\Music\Album" -Apply

    Update DISCNUMBER and TRACKNUMBER metadata.

.NOTES
    Script Name : Set-TrackNumbers.ps1
    Project     : MusicLibraryTools
    Version     : 0.1
    Author      : Geri
    Requires    : PowerShell 7+, MusicLibraryTools.Library.psm1,
                  metaflac.exe

    Configuration:
        mTools.ini
        [Tools]
        MetaflacPath=<path to metaflac.exe>

    The original file modification timestamps are preserved
    using metaflac's --preserve-modtime option.

    WARNING:
        Existing DISCNUMBER and TRACKNUMBER tags are overwritten
        when -Apply is specified.
#>


#-----------------------------------------------------------[Parameters]-----------------------------------------------------------

param(
    [Parameter(Mandatory = $true)]
    [string]$Path,

    [switch]$Apply
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'


#-----------------------------------------------------------[Functions]------------------------------------------------------------

# Import MusicLibraryTools library module
$LibraryPath = Join-Path $env:APPDATA 'MusicLibraryTools\MusicLibraryTools.Library.psm1'

if (-not (Test-Path -LiteralPath $LibraryPath -PathType Leaf)) {
    throw "Library module not found: $LibraryPath"
}

Import-Module -Name $LibraryPath -ErrorAction Stop


#----------------------------------------------------------[Declarations]----------------------------------------------------------

# Script version
$ScriptVersion = '0.1'

# Configuration file
$configFile = Join-Path $PSScriptRoot 'mTools.ini'

if (-not (Test-Path -LiteralPath $configFile -PathType Leaf)) {
    throw "Configuration file not found: $configFile"
}

# Read external tool configuration
$toolsConfig = Get-IniSection -IniPath $configFile -SectionName 'Tools'

if (-not $toolsConfig -or
    -not $toolsConfig.Contains('MetaflacPath')) {
    throw "MetaflacPath not found in [Tools] section: $configFile"
}

$metaflac = [string]$toolsConfig['MetaflacPath']
$metaflac = $metaflac.Trim()

if ([string]::IsNullOrWhiteSpace($metaflac)) {
    throw "MetaflacPath is empty in: $configFile"
}

if (-not (Test-Path -LiteralPath $metaflac -PathType Leaf)) {
    throw "metaflac.exe not found: $metaflac"
}

# Resolve working directory
$workingDir = (Resolve-Path -LiteralPath $Path).ProviderPath

if (-not (Test-Path -LiteralPath $workingDir -PathType Container)) {
    throw "Not a directory: $workingDir"
}

# Get FLAC files
$files = @(Get-ChildItem -LiteralPath $workingDir -File -Filter '*.flac')

$changed = 0
$skipped = 0
$failed  = 0
$planned = 0


#-----------------------------------------------------------[Execution]------------------------------------------------------------

Write-Host ""
Write-Host "Set-TrackNumbers v$ScriptVersion"
Write-Host "Working directory: $workingDir"
Write-Host "Mode: $(if ($Apply) {'APPLY'} else {'DRY RUN'})"
Write-Host ""

foreach ($file in $files) {

    # Accept three or four digits followed by a separator
    $match = [regex]::Match(
        $file.BaseName,
        '^(?<number>\d{3,4})(?:\s*[-._]\s*|\s+)'
    )

    if (-not $match.Success) {
        Write-Host "SKIP: $($file.Name)"
        $skipped++
        continue
    }

    $number = $match.Groups['number'].Value

    # Last two digits = track within disc
    $disc  = [int]$number.Substring(0, $number.Length - 2)
    $track = [int]$number.Substring($number.Length - 2)

    if ($disc -lt 1 -or $track -lt 1) {
        Write-Warning "Invalid track number: $($file.Name)"
        $skipped++
        continue
    }

    Write-Host ("{0} => DISCNUMBER={1}, TRACKNUMBER={2}" -f `
        $file.Name, $disc, $number)

    $planned++

    if (-not $Apply) {
        continue
    }

    # Update only DISCNUMBER and TRACKNUMBER
    try {
        & $metaflac --preserve-modtime `
            --remove-tag=DISCNUMBER `
            --remove-tag=TRACKNUMBER `
            "--set-tag=DISCNUMBER=$disc" `
            "--set-tag=TRACKNUMBER=$number" `
            $file.FullName

        if ($LASTEXITCODE -ne 0) {
            throw "metaflac returned exit code $LASTEXITCODE"
        }

        $changed++
    }
    catch {
        Write-Warning "FAILED: $($file.Name) - $_"
        $failed++
    }
}


#-----------------------------------------------------------[Summary]--------------------------------------------------------------

Write-Host ""
Write-Host "Files found : $($files.Count)"
Write-Host "Skipped     : $skipped"

if ($Apply) {
    Write-Host "Updated     : $changed"
    Write-Host "Failed      : $failed"
}
else {
    Write-Host "Planned     : $planned"
    Write-Host "DRY RUN - no files modified"
}

if ($failed -gt 0) {
    exit 1
}
