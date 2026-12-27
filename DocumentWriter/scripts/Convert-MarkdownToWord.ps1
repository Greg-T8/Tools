<#
.SYNOPSIS
Convert a Markdown file to a Word (.docx) document using Pandoc.

.DESCRIPTION
Reads a Markdown (.md) file and converts it to a Word document via Pandoc.
Supports custom Word templates (--reference-doc), automatic table of contents
generation, and syntax-highlighted code blocks. Uses GitHub Flavored Markdown
as the input format so GFM tables, task lists, and fenced code blocks are
handled correctly.

.CONTEXT
DocumentWriter project - Markdown to Word conversion utility.

.AUTHOR
Greg Tate

.NOTES
Program: Convert-MarkdownToWord.ps1
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateScript({ Test-Path $_ -PathType Leaf })]
    [string]$MarkdownPath,

    [string]$OutputPath,

    [ValidateScript({
        if ($_ -and -not (Test-Path $_ -PathType Leaf)) {
            throw "Reference document not found: $_"
        }
        $true
    })]
    [string]$ReferenceDoc,

    [switch]$TableOfContents,

    [ValidateRange(1, 6)]
    [int]$TocDepth = 3,

    [string]$PandocExe = 'pandoc'
)

# Configuration
$ProjectRoot    = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$ResolvedInput  = (Resolve-Path $MarkdownPath).Path

$Main = {
    . $Helpers

    Confirm-Prerequisite
    $outputFile = Resolve-OutputFile
    Invoke-PandocConversion -OutputFile $outputFile
    Write-Host "Conversion complete: $outputFile" -ForegroundColor Green
}

$Helpers = {

    function Confirm-Prerequisite {
        # Verify that the Pandoc binary is available on the system

        try {
            $null = & $PandocExe --version 2>&1
        }
        catch {
            throw "Pandoc executable not found: $PandocExe. Install from https://pandoc.org or run 'choco install pandoc'."
        }

        if ($LASTEXITCODE -ne 0) {
            throw "Pandoc executable not found: $PandocExe. Install from https://pandoc.org or run 'choco install pandoc'."
        }

        Write-Verbose "Pandoc is available."
    }

    function Resolve-OutputFile {
        # Compute the output .docx file path and ensure the directory exists

        if ($OutputPath) {
            $directory  = [System.IO.Path]::GetDirectoryName($OutputPath)
            $fileName   = [System.IO.Path]::GetFileNameWithoutExtension($OutputPath)
            $extension  = [System.IO.Path]::GetExtension($OutputPath)

            # Default to .docx when no extension is provided
            if ([string]::IsNullOrWhiteSpace($extension)) {
                $extension = '.docx'
            }

            # Default to the project Output directory when only a filename is given
            if ([string]::IsNullOrWhiteSpace($directory)) {
                $directory = Join-Path $ProjectRoot 'output'
            }

            $resolvedOutput = Join-Path $directory "${fileName}${extension}"
        }
        else {
            # Derive output path from the input filename
            $baseName = [System.IO.Path]::GetFileNameWithoutExtension($MarkdownPath)
            $directory = Join-Path $ProjectRoot 'output'
            $resolvedOutput = Join-Path $directory "${baseName}.docx"
        }

        # Create the output directory when it does not exist
        $outputDir = [System.IO.Path]::GetDirectoryName($resolvedOutput)
        if (-not (Test-Path -Path $outputDir -PathType Container)) {
            New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
        }

        return $resolvedOutput
    }

    function Invoke-PandocConversion {
        # Build the Pandoc argument list and execute the conversion
        param(
            [Parameter(Mandatory)]
            [string]$OutputFile
        )

        # Start with the base arguments for GFM input and syntax highlighting
        $pandocArgs = @(
            $ResolvedInput
            '-o', $OutputFile
            '--from=gfm'
            '--syntax-highlighting=kate'
            '--standalone'
        )

        # Append custom Word template when specified
        if (-not [string]::IsNullOrWhiteSpace($ReferenceDoc)) {
            $resolvedRef = (Resolve-Path $ReferenceDoc).Path
            $pandocArgs += "--reference-doc=$resolvedRef"
            Write-Verbose "Using reference document: $resolvedRef"
        }

        # Append table of contents arguments when requested
        if ($TableOfContents) {
            $pandocArgs += '--toc'
            $pandocArgs += "--toc-depth=$TocDepth"
            Write-Verbose "Including table of contents (depth: $TocDepth)."
        }

        Write-Host "Converting: $ResolvedInput -> $OutputFile" -ForegroundColor Cyan
        Write-Verbose "pandoc $($pandocArgs -join ' ')"

        # Execute Pandoc with the assembled arguments
        & $PandocExe @pandocArgs 2>&1 | ForEach-Object {
            if ($_ -is [System.Management.Automation.ErrorRecord]) {
                Write-Warning $_
            }
            else {
                Write-Verbose $_
            }
        }

        # Verify Pandoc completed successfully
        if ($LASTEXITCODE -ne 0) {
            throw "Pandoc conversion failed with exit code $LASTEXITCODE."
        }

        # Confirm the output file was created
        if (-not (Test-Path $OutputFile -PathType Leaf)) {
            throw "Pandoc completed but the output file was not created: $OutputFile"
        }
    }
}

try {
    Push-Location -Path $PSScriptRoot
    & $Main
}
finally {
    Pop-Location
}
