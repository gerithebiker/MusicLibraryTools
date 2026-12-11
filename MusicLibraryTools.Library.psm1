# MusicLibraryTools.Library.psm1
# Module to hold reusable functions for the MusicLibraryTools project

# Function to update the Unreal Commander toolbar buttons file with the current user's ID
function Update-UnrealCommanderToolbarButtons {
    param (
        [string]$IniFilePath,
        [string]$TempIniFilePath
    )

    # Get the current user's ID
    $CurrentUserId = $env:USERNAME

    # Read the file content
    $FileContent = Get-Content -Path $TempIniFilePath

    # Replace 'UserID' with the current user's ID
    $UpdatedContent = $FileContent -replace 'UserID', $CurrentUserId

    # Write the updated content back to the file
    Set-Content -Path $IniFilePath -Value $UpdatedContent
    Remove-Item -Path $TempIniFilePath -Force
    Write-Host "Updated 'UserID' in the file '$FilePath' to '$CurrentUserId'."
}

# Function to wait for user input, used for pausing the script
function Start-Waiting {
    Write-Host -ForegroundColor Yellow "Press any key to continue..."
    while ($true) {
        if ($Host.UI.RawUI.KeyAvailable) {
            [void]$Host.UI.RawUI.ReadKey("NoEcho, IncludeKeyDown")
            break
        }
    }   
}

# Function to create a configuration file with source and destination path pairs.
function Set-ConfigFile {
    param (
        [string]$configFilePath  # Path to the configuration file
    )

    $configContent = @()
    $configContent += "# Configuration file created by Install-MusicLibraryTools script."

    # Default exclusions
    $defaultExcludeFiles = "jpg,png,pdf,log,cue,m3u"

    # Collect file scan exclusions
    Write-Host "Configuring file scan exclusions:" -ForegroundColor Green
    Write-ColoredText -AccentColor Green -TextPairs "Enter file extensions to exclude from duplicate scanning (default: ", $defaultExcludeFiles, " )" 
    $excludeFiles = Read-Host #"Enter file extensions to exclude from duplicate scanning (default: $defaultExcludeFiles)"
    if ([string]::IsNullOrWhiteSpace($excludeFiles)) { # User wants the default list
        $excludeFiles = $defaultExcludeFiles
    }

    $excludeDirs = Read-Host "Enter directories to exclude from duplicate scanning. If you hit <enter>, all the folders will be scanned"

    $configContent += "[fileScanExclusions]"
    $configContent += "excludeFiles=$excludeFiles"
    $configContent += "excludeDirs=$excludeDirs"

    # Collect source-destination pairs
    Write-Host "`nConfiguring source-destination pairs:" -ForegroundColor Green
    $pairCounter = 1
    $pairs = @()

    while ($true) {
        $sourcePath = Read-Host "Enter SourcePath for Pair$pairCounter (or type 'done' to finish)"

        if ($sourcePath -eq 'done' -or [string]::IsNullOrWhiteSpace($sourcePath)) {
            break
        }

        if (-not (Test-Path -Path $sourcePath)) {
            Write-Host -ForegroundColor Red "SourcePath '$sourcePath' does not exist. Please try again."
            continue
        }

        $destinationPath = Read-Host "Enter DestinationPath for Pair$pairCounter"

        if (-not (Test-Path -Path $destinationPath)) {
            Write-Host -ForegroundColor Red "DestinationPath '$destinationPath' does not exist. Please try again."
            continue
        }

        $pairs += "Pair$pairCounter = $sourcePath|$destinationPath"
        $pairCounter++
    }

    $configContent += ""
    $configContent += "[sourceDestinationPairs]"
    $configContent += $pairs

    # Write to the configuration file
    if ($configContent.Count -gt 2) {
        $configContent | Out-File -FilePath $configFilePath -Encoding UTF8
        Write-Output "Configuration file created at $configFilePath with the following entries:"
        $configContent | ForEach-Object { Write-Output $_ }
    } else {
        Write-Output "No valid configurations were entered. Exiting..."
    }
    return
} 

function Convert-TextToExcel {
    param (
        [string]$InputFile,
        [string]$OutputFile
    )

    # Ensure ImportExcel module is installed
    if (-not (Get-Module -ListAvailable -Name ImportExcel)) {
        Write-Error "The ImportExcel module is not installed. Install it using: Install-Module -Name ImportExcel"
        return
    }

    # Ensure the input file exists
    if (!(Test-Path $InputFile)) {
        Write-Error "Input file not found: $InputFile"
        return
    }

    # Read the text file
    # $lines = Get-Content -Path $InputFile

    # Prepare data for Export-Excel
    $data = @()

    # Read and process each line from the input file
    Get-Content -Path $InputFile | ForEach-Object {
        $item = New-Object PSObject
        if ($_ -match "^\s{4}") {
            $item | Add-Member -MemberType NoteProperty -Name "Path" -Value ""
            $item | Add-Member -MemberType NoteProperty -Name "FileName" -Value $_.TrimStart()
        } else {
            $item | Add-Member -MemberType NoteProperty -Name "Path" -Value $_
            $item | Add-Member -MemberType NoteProperty -Name "FileName" -Value ""
        }
        $data += $item
    }

    # Export the data to Excel using Export-Excel with -AutoSize, -FreezeTopRow, and -BoldTopRow
    $data | Export-Excel -Path $OutputFile -AutoSize -FreezeTopRow -BoldTopRow -TableName "Data"

    Write-ColoredText -TextPairs "Excel file created successfully: ", $OutputFile -AccentColor "Green"
}

function Get-PartialFileHash {
    param (
        [string]$FilePath,
        [int]$BytesToRead = 1MB  # Default: Read first 1MB
    )

    try {
        # ✅ Normalize path to handle special characters
        $normalizedPath = [System.IO.Path]::GetFullPath($FilePath)

        # ✅ Open file safely with full path handling
        $stream = [System.IO.File]::Open($normalizedPath, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::Read)
        $buffer = New-Object byte[] $BytesToRead
        $bytesRead = $stream.Read($buffer, 0, $BytesToRead)  # Read the first X bytes
        $stream.Close()

        # Compute SHA-256 hash on the partial buffer
        $hash = (New-Object Security.Cryptography.SHA256Managed).ComputeHash($buffer[0..($bytesRead-1)])
        return -join ($hash | ForEach-Object { $_.ToString("x2") })  # Convert to hex string
    }
    catch {
        Write-Warning "Function 'Get-PartialFileHash' error hashing file: $FilePath - $_" -ForegroundColor Red
        return $null  # Return null if there's an error
    }
}

function Get-ExclusionsFromINI {
    param ([string]$IniPath = ".\mTools.ini")

    # Ensure the file exists
    if (-not (Test-Path -LiteralPath $IniPath)) {
        Write-Warning "INI file not found: $IniPath"
        return @{excludeFiles=@(); excludeDirs=@()}  # Return empty exclusions if file is missing
    }

    # Read the INI content
    $iniContent = Get-Content -LiteralPath $IniPath | Where-Object { $_ -match "^\s*\[fileScanExclusions\]" -or $_ -match "^\s*(excludeFiles|excludeDirs)\s*=" }

    # Prepare storage for exclusions
    $exclusions = @{excludeFiles=@(); excludeDirs=@()}

    foreach ($line in $iniContent) {
        if ($line -match "^\s*excludeFiles\s*=\s*(.+)") {
            $exclusions["excludeFiles"] = $matches[1] -split ",\s*"  # Split by comma
        }
        elseif ($line -match "^\s*excludeDirs\s*=\s*(.+)") {
            $exclusions["excludeDirs"] = $matches[1] -split ",\s*"  # Split by comma
        }
    }

    return $exclusions
}

function Use-ProgressIndicator {
    param (
        [int]$Current,
        [int]$Total,
        [string]$Message,
        [string]$Prefix = "Processing:",
        [int]$LinesUp = 0
    )

    # Avoid division by zero
    if ($Total -eq 0) { return }

    # Calculate progress percentage
    $progress = [math]::Floor(($Current / $Total) * 100)

    # Get console width for dynamic formatting
    $consoleWidth = [console]::WindowWidth
    $progressText = "$Prefix $Current / $Total ($progress%)"

    # Ensure file names fit within available space
    $progressLength = $progressText.Length
    $maxTextWidth = $consoleWidth - $progressLength - 5  # Extra buffer

    # Truncate message if too long
    if ($Message.Length -gt $maxTextWidth) {
        $Message = $Message.Substring(0, $maxTextWidth - 3) + "..."
    }

    if ($LinesUp -gt 0) {
        $esc = [char]27
        $upSeq = ($esc + "[1A") * $LinesUp
        Write-Host "$upSeq" -NoNewline
    }

    # Clear previous line & update progress
    $clearLine = "`r" + (" " * ($consoleWidth - 1)) + "`r"
    if($LinesUp -gt 0){
        Write-Host "$clearLine`r$progressText $Message" -ForegroundColor Green
    } else {
        Write-Host "$clearLine`r$progressText $Message" -NoNewline -ForegroundColor Green
    }
}

function Use-ProgressIndicator2 {
    param (
        [int]$Current,
        [int]$Total,
        [string]$Message,
        [string]$Line2 = "",
        [string]$Prefix = "Processing:"
    )

    if ($Total -eq 0) { return }

    $progress = [math]::Floor(($Current / $Total) * 100)
    $consoleWidth = [console]::WindowWidth
    $progressText = "$Prefix $Current / $Total ($progress%)"
    $progressLength = $progressText.Length
    $maxTextWidth = $consoleWidth - $progressLength - 5

    # Truncate Line1 and Line2 if needed
    if ($Line1.Length -gt $maxTextWidth) {
        $Line1 = $Line1.Substring(0, $maxTextWidth - 3) + "..."
    }
    if ($Line2.Length -gt $consoleWidth - 5) {
        $Line2 = $Line2.Substring(0, $consoleWidth - 8) + "..."
    }

    # Clear previous line(s)
    $clearLine = "`r" + (" " * ($consoleWidth - 1)) + "`r"
    Write-Host "$clearLine$progressText $Line1" -NoNewline -ForegroundColor Green

    if ($Line2 -ne "") {
        Write-Host ""
        Write-Host (" " * ($progressText.Length + 1) + $Line2) -ForegroundColor DarkGray -NoNewline
    }
}


function Test-FileLocked {
    param ([string]$FilePath)
    $myFile = Resolve-Path $FilePath
    try {
        $fs = [System.IO.File]::Open($myFile, 'Open', 'Write')
        $fs.Close()
        Remove-Item -Force $FilePath
        return $false  # File is NOT locked
    } catch {
        return $true   # File is locked
    }
}

function Write-HostClearLine {
    param (
        [string]$Message,       # Message to display
        [string]$Color = "",     # Default color
        [switch]$NoNewline        # Add a newline at the end
    )
    # Ensure progress bar is cleared after processing
    $consoleWidth = [console]::WindowWidth
    $clearLine = (" " * ($consoleWidth - $message.Length)) + "`r"  # Dynamically clear the line

    # We use no new line here, an if requested, we add a newline at the end
    if($Color -eq "") {
        Write-Host "`r$message$clearLine" -NoNewline
    } else {    
        Write-Host "`r$message$clearLine" -ForegroundColor $Color -NoNewline
    }

    # Do not add new line if requested, double negative logic
    if(-not $NoNewline) {
        Write-Host
    } 
}


function Write-ColoredText {
    param (
        [string]$AccentColor = "Cyan",
        [string[]]$TextPairs,
        [switch]$NoNewline,
        [switch]$clearLine
    )

    if($clearLine) {
        Write-HostClearLine -Message "" -Color "White" 
    }
    # Define default color for normal text
    $NormalColor = "White"

    # Ensure TextPairs is not empty
    if (-not $TextPairs -or $TextPairs.Count -eq 0) {
        return
    }

    # Loop through text pairs
    for ($i = 0; $i -lt $TextPairs.Count; $i += 2) {
        # Print normal text
        Write-Host -NoNewline $TextPairs[$i] -ForegroundColor $NormalColor

        # Print accented text if it exists, otherwise print the last normal text
        if ($i + 1 -lt $TextPairs.Count) {
            #Write-Host -NoNewline " "  # Space between normal and accented text
            Write-Host -NoNewline $TextPairs[$i + 1] -ForegroundColor $AccentColor
        }
    }
    # Add new line if requested, double negative logic
    if(-not $NoNewline) {
        Write-Host ""
    } 
}

# Function to get a specific section from the INI file
function Get-IniSection {
    param (
        [Parameter(Mandatory = $true)]
        [string]$IniPath,

        [Parameter(Mandatory = $true)]
        [string]$SectionName
    )

    if (-not (Test-Path $IniPath)) {
        throw "INI file not found at: $IniPath"
    }

    $iniContent = Get-Content -Path $IniPath
    $insideSection = $false
    $sectionContent = @{}

    foreach ($line in $iniContent) {
        if ($line -match "^\[$SectionName\]") {
            $insideSection = $true
            continue
        }

        if ($insideSection -and $line -match '^\[.*\]') {
            break
        }

        if ($insideSection -and $line -notmatch '^\s*($|;.*)') {
            if ($line -match '^(.*?)=(.*)$') {
                $key = $matches[1].Trim()
                $value = $matches[2].Trim()
                $sectionContent[$key] = $value
            }
        }
    }

    return $sectionContent
}

# Simple log rotation function
function Start-LogRotation {
    param (
        [Parameter(Mandatory = $true)]
        [string]$logDir,
        [int]$MaxVersions = 5
    )
    $baseLog = Join-Path $logDir "robocopy.log"
    if (Test-Path $baseLog) {
        for ($i = $MaxVersions; $i -ge 0; $i--) {
            $old = $baseLog + ".$i"
            $new = $baseLog + "." + ($i + 1)
            if (Test-Path $old) { Rename-Item $old $new -Force }
        }
        Rename-Item $baseLog "$baseLog.0" -Force
    }
}

# Robocopy builder 
function Build-RoboCopy {
    param (
        [string]$ConfigFile = "$PSScriptRoot\mTools.ini"
    )
    
    # Read INI 
    $sourceDestPairs = Get-IniSection -FilePath $ConfigFile -Section 'sourceDestinationPairs'
    $robocopySettings = Get-IniSection -FilePath $ConfigFile -Section 'robocopySettings'
    
    $verboseLog = $robocopySettings['verboseLog']
    if (-not $verboseLog) { $verboseLog = "0" }
    
    # Paths 
    $logDir = Join-Path $PSScriptRoot "logs"
    $cmdFile = Join-Path $PSScriptRoot "Sync.cmd"
    $logFile = Join-Path $logDir "robocopy.log"
    
    if (-not (Test-Path $logDir)) {
        New-Item -ItemType Directory -Path $logDir | Out-Null
    }
    
    # Rotate Log 
    Start-LogRotation -BaseLogFile $logFile -MaxVersions 5
    
    # Robocopy switches 
    $robocopyFlags = "/E /COPY:DAT /R:1 /W:1 /NFL /NDL /NP /LOG+:`"$logFile`""
    if ($verboseLog -eq "1") { $robocopyFlags += " /TEE /V" }
    
    # Create CMD file 
    "@echo off`r`n" | Set-Content -Path $cmdFile -Encoding ASCII
    
    # Verify folders and command generation 
    foreach ($pairKey in $sourceDestPairs.Keys) {
        $pair = $sourceDestPairs[$pairKey]
        $parts = $pair -split '\|'
        if ($parts.Count -ne 2) { continue }
    
        $sourceRoot = $parts[0].TrimEnd('\')
        $targetRoot = $parts[1].TrimEnd('\')
    
        Get-ChildItem $sourceRoot -Directory -Recurse -Force -ErrorAction SilentlyContinue | ForEach-Object {
            $sourceDir = $_.FullName
    
            # valódi fájlok keresése
            $hasRealFiles = Get-ChildItem $sourceDir -File -Recurse -Force -ErrorAction SilentlyContinue |
                            Where-Object { $_.Extension -ne ".lnk" }
    
            if ($hasRealFiles) {
                $relative = $sourceDir.Substring($sourceRoot.Length).TrimStart('\')
                $destDir = Join-Path $targetRoot $relative
                $cmdLine = "robocopy `"$sourceDir`" `"$destDir`" $robocopyFlags"
                Add-Content -Path $cmdFile -Value $cmdLine
            }
        }
    }
    
    Write-Host "✅ Robocopy batch file generated:"
    Write-Host "   $cmdFile"    
}

function ConvertFrom-IniValue {
    param (
        [AllowEmptyString()]
        [string]$Value
    )

    if ($null -eq $Value) {
        return $null
    }

    $valueToProcess = $Value.Trim()

    if (
        $valueToProcess.Length -ge 2 -and
        $valueToProcess.StartsWith('"') -and
        $valueToProcess.EndsWith('"')
    ) {
        return $valueToProcess.Substring(
            1,
            $valueToProcess.Length - 2
        )
    }

    return $valueToProcess
}

function Get-IniSection {
    param (
        [Parameter(Mandatory = $true)]
        [string]$IniPath,

        [Parameter(Mandatory = $true)]
        [string]$SectionName
    )

    if (-not (Test-Path -LiteralPath $IniPath -PathType Leaf)) {
        throw "INI file not found at: $IniPath"
    }

    $iniContent = Get-Content -LiteralPath $IniPath
    $insideSection = $false
    $sectionContent = [ordered]@{}

    foreach ($line in $iniContent) {

        if ($line -match '^\s*\[(?<Section>[^\]]+)\]\s*$') {
            if ($Matches.Section -ieq $SectionName) {
                $insideSection = $true
                continue
            }

            if ($insideSection) {
                break
            }

            continue
        }

        if (
            $insideSection -and
            $line -notmatch '^\s*(?:$|[;#])'
        ) {
            if ($line -match '^\s*(?<Key>[^=]+?)\s*=(?<Value>.*)$') {
                $key = $Matches.Key.Trim()
                $value = ConvertFrom-IniValue -Value $Matches.Value

                $sectionContent[$key] = $value
            }
        }
    }

    return $sectionContent
}

function Test-IsExcludedDirectory {
    param (
        [Parameter(Mandatory = $true)]
        [string]$DirectoryName,

        [AllowEmptyCollection()]
        [string[]]$Patterns
    )

    foreach ($pattern in $Patterns) {
        if (
            -not [string]::IsNullOrWhiteSpace($pattern) -and
            $DirectoryName -like $pattern
        ) {
            return $true
        }
    }

    return $false
}

function Rename-SingleImage {
    param(
        [Parameter(Mandatory = $true)]
        [string]$workingDir
    )

    $imageExtensions = @('.jpg', '.jpeg', '.png', '.webp', '.bmp', '.gif', '.tif', '.tiff')

    $imageFiles = @(Get-ChildItem -LiteralPath $workingDir -File |
        Where-Object { $_.Extension.ToLowerInvariant() -in $imageExtensions })

    if ($imageFiles.Count -ne 1) {
        Write-Host "The number of image files in $workingDir is ${imageFiles.Count}, I cannot do the rename..."
        return
    }

    $image = $imageFiles[0]
    $newName = "folder$($image.Extension)"
    $targetPath = Join-Path $workingDir $newName

    if ($image.Name -cne $newName -and
        -not (Test-Path -LiteralPath $targetPath)) {

        Rename-Item -LiteralPath $image.FullName -NewName $newName
    }
}