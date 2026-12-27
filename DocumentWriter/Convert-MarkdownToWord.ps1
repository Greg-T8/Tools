<#
.SYNOPSIS
Convert a Markdown file to Word from the repository root entry point.

.DESCRIPTION
Provides a backward-compatible entry point and forwards parameters to the
implementation script in the scripts folder. Converts a Markdown (.md) file
to a Word (.docx) document using Pandoc.

.CONTEXT
DocumentWriter project - root launcher for Markdown to Word conversion.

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

    [string]$ReferenceDoc,

    [switch]$TableOfContents,

    [ValidateRange(1, 6)]
    [int]$TocDepth = 3,

    [string]$PandocExe = 'pandoc'
)

# Resolve the implementation script location inside the scripts folder.
$ImplementationScript = Join-Path $PSScriptRoot 'scripts/Convert-MarkdownToWord.ps1'

# Ensure the implementation script exists before forwarding execution.
if (-not (Test-Path -Path $ImplementationScript -PathType Leaf)) {
    throw "Implementation script not found at: $ImplementationScript"
}

try {
    Push-Location -Path $PSScriptRoot
    & $ImplementationScript @PSBoundParameters
}
finally {
    Pop-Location
}
