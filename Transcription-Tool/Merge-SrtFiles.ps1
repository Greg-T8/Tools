# -------------------------------------------------------------------------
# Program: Merge-SrtFiles.ps1
# Description: Merges multiple SRT files with time offset adjustments
# Author: Greg Tate
# -------------------------------------------------------------------------

param(
    [string]$ChunkFolder,
    [string]$OutputFile,
    [int]$ChunkDurationSeconds = 3600
)

function Convert-SrtTimestampToMs {
    param([string]$Timestamp)
    if ($Timestamp -match '^(\d{2}):(\d{2}):(\d{2}),(\d{3})$') {
        $h = [int]$Matches[1]
        $m = [int]$Matches[2]
        $s = [int]$Matches[3]
        $ms = [int]$Matches[4]
        return ($h * 3600000) + ($m * 60000) + ($s * 1000) + $ms
    }
    return 0
}

function Convert-MsToSrtTimestamp {
    param([long]$Milliseconds)
    $h = [math]::Floor($Milliseconds / 3600000)
    $remaining = $Milliseconds % 3600000
    $m = [math]::Floor($remaining / 60000)
    $remaining = $remaining % 60000
    $s = [math]::Floor($remaining / 1000)
    $ms = $remaining % 1000
    return "{0:00}:{1:00}:{2:00},{3:000}" -f $h, $m, $s, $ms
}

# Get all SRT files sorted by name
$srtFiles = Get-ChildItem -Path $ChunkFolder -Filter "chunk_*.srt" | Sort-Object Name

$subtitleIndex = 1
$mergedContent = @()

foreach ($srtFile in $srtFiles) {
    # Extract chunk number from filename (chunk_000.srt -> 0)
    $chunkNum = [int]($srtFile.BaseName -replace 'chunk_', '')
    $offsetMs = $chunkNum * $ChunkDurationSeconds * 1000

    Write-Host "Processing: $($srtFile.Name) with offset $($offsetMs/1000)s"

    $content = Get-Content $srtFile.FullName -Raw
    $blocks = $content -split '\r?\n\r?\n' | Where-Object { $_.Trim() }

    foreach ($block in $blocks) {
        $lines = $block -split '\r?\n'

        if ($lines.Count -ge 2) {
            # Find the timestamp line (should be line index 1)
            $timestampLine = $lines[1]

            if ($timestampLine -match '^(\d{2}:\d{2}:\d{2},\d{3}) --> (\d{2}:\d{2}:\d{2},\d{3})$') {
                $startMs = (Convert-SrtTimestampToMs -Timestamp $Matches[1]) + $offsetMs
                $endMs = (Convert-SrtTimestampToMs -Timestamp $Matches[2]) + $offsetMs

                $newStart = Convert-MsToSrtTimestamp -Milliseconds $startMs
                $newEnd = Convert-MsToSrtTimestamp -Milliseconds $endMs

                # Get subtitle text (lines after timestamp)
                $textLines = $lines[2..($lines.Count - 1)] -join "`n"

                $mergedContent += "$subtitleIndex`n$newStart --> $newEnd`n$textLines"
                $subtitleIndex++
            }
        }
    }
}

# Write merged content
$mergedContent -join "`n`n" | Set-Content -Path $OutputFile -Encoding UTF8

Write-Host "Merged $($subtitleIndex - 1) subtitle entries to: $OutputFile"
