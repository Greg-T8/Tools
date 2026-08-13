<#
.SYNOPSIS
Builds and validates the SubscriptionCostAlert PowerShell module.

.DESCRIPTION
Combines public functions and operation-specific private helper bundles into one script module,
copies the manifest and Bicep dependencies, and validates the completed module
package in the Output directory.

.CONTEXT
ALZ lab - FinOps subscription cost alert module build.

.AUTHOR
Greg Tate

.NOTES
Program: Build-SubscriptionCostAlertModule.ps1
#>

[CmdletBinding()]
param(
    [string]$SourcePath,

    [string]$OutputPath
)

#region BUILD CONFIGURATION
# Resolve source paths and define stable package settings.

# Resolve default paths after parameter binding for Windows PowerShell 5.1 compatibility.
if ([string]::IsNullOrWhiteSpace($SourcePath)) {
    $SourcePath = Join-Path -Path $PSScriptRoot -ChildPath 'SrcSubscriptionCostAlert'
}

if ([string]::IsNullOrWhiteSpace($OutputPath)) {
    $OutputPath = Join-Path -Path $PSScriptRoot -ChildPath 'Output'
}

# Define the stable module and source file names used by the build.
$BuildConfiguration = [ordered]@{
    ModuleName             = 'SubscriptionCostAlert'
    ManifestFileName       = 'SubscriptionCostAlert.psd1'
    ModuleFileName         = 'SubscriptionCostAlert.psm1'
    ConfigurationFileName  = 'ModuleConfiguration.ps1'
    TemplateFileNames      = @(
        'subscription-anomaly-alert.bicep'
        'subscription-budget-alert.bicep'
    )
}
#endregion

#region MAIN WORKFLOW
# Orchestrate source validation, package generation, and build validation.

$Main = {
    . $Helpers

    # Build and validate the distributable module package.
    $buildContext = New-SubscriptionCostAlertBuildContext `
        -SourcePath $SourcePath `
        -OutputPath $OutputPath `
        -Configuration $BuildConfiguration
    Confirm-SubscriptionCostAlertSource -BuildContext $buildContext
    New-SubscriptionCostAlertModule -BuildContext $buildContext
    Test-SubscriptionCostAlertModule -BuildContext $buildContext
    New-SubscriptionCostAlertBuildResult -BuildContext $buildContext
}
#endregion

#region HELPER FUNCTIONS
# Define all single-purpose commands used by the module build workflow.

$Helpers = {
    # Resolve and describe every path and setting used by the module build.
    function New-SubscriptionCostAlertBuildContext {
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$SourcePath,

            [Parameter(Mandatory)]
            [string]$OutputPath,

            [Parameter(Mandatory)]
            [System.Collections.IDictionary]$Configuration
        )

        # Normalize paths before validating or creating build artifacts.
        $resolvedSourcePath = [System.IO.Path]::GetFullPath($SourcePath)
        $resolvedOutputPath = [System.IO.Path]::GetFullPath($OutputPath)
        $manifestPath = Join-Path -Path $resolvedSourcePath -ChildPath $Configuration.ManifestFileName
        $manifestData = Import-PowerShellDataFile -Path $manifestPath -ErrorAction Stop
        $moduleOutputPath = Join-Path -Path $resolvedOutputPath -ChildPath $Configuration.ModuleName

        [pscustomobject]@{
            ModuleName             = $Configuration.ModuleName
            SourcePath             = $resolvedSourcePath
            PublicPath             = Join-Path -Path $resolvedSourcePath -ChildPath 'Public'
            PrivatePath            = Join-Path -Path $resolvedSourcePath -ChildPath 'Private'
            DataPath               = Join-Path -Path $resolvedSourcePath -ChildPath 'Data'
            TemplatePath           = Join-Path -Path $resolvedSourcePath -ChildPath 'Templates'
            SourceManifestPath     = $manifestPath
            ConfigurationPath      = Join-Path -Path (Join-Path -Path $resolvedSourcePath -ChildPath 'Data') -ChildPath $Configuration.ConfigurationFileName
            OutputPath             = $resolvedOutputPath
            ModuleOutputPath       = $moduleOutputPath
            OutputManifestPath     = Join-Path -Path $moduleOutputPath -ChildPath $Configuration.ManifestFileName
            OutputModulePath       = Join-Path -Path $moduleOutputPath -ChildPath $Configuration.ModuleFileName
            ManifestData           = $manifestData
            PublicFunctionName     = @($manifestData.FunctionsToExport)
            TemplateFileName       = @($Configuration.TemplateFileNames)
        }
    }

    # Confirm that the manifest, function fragments, configuration, and templates are buildable.
    function Confirm-SubscriptionCostAlertSource {
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [pscustomobject]$BuildContext
        )

        # Enforce the expected root module and explicit public export contract.
        if ($BuildContext.ManifestData.RootModule -ne 'SubscriptionCostAlert.psm1') {
            throw "RootModule must be 'SubscriptionCostAlert.psm1'."
        }

        if ($BuildContext.PublicFunctionName.Count -eq 0) {
            throw 'FunctionsToExport must explicitly list the public functions.'
        }

        # Validate each public source file in manifest export order.
        foreach ($functionName in $BuildContext.PublicFunctionName) {
            $functionPath = Join-Path -Path $BuildContext.PublicPath -ChildPath "$functionName.ps1"
            Confirm-SubscriptionCostAlertPublicFunctionFile `
                -Path $functionPath `
                -ExpectedFunctionName $functionName
        }

        # Validate every private helper bundle and reject an empty private directory.
        $privateHelperFile = @(
            Get-ChildItem -LiteralPath $BuildContext.PrivatePath -Filter '*.ps1' -File |
                Sort-Object -Property Name
        )
        if ($privateHelperFile.Count -eq 0) {
            throw "No private helper files were found in '$($BuildContext.PrivatePath)'."
        }

        foreach ($helperFile in $privateHelperFile) {
            Confirm-SubscriptionCostAlertHelperFile -Path $helperFile.FullName
        }

        # Ensure the non-function configuration fragment parses successfully.
        Confirm-SubscriptionCostAlertScriptFile -Path $BuildContext.ConfigurationPath

        # Ensure every runtime Bicep dependency is present in module source.
        foreach ($templateFileName in $BuildContext.TemplateFileName) {
            $templatePath = Join-Path -Path $BuildContext.TemplatePath -ChildPath $templateFileName
            if (-not (Test-Path -LiteralPath $templatePath -PathType Leaf)) {
                throw "Required template '$templatePath' was not found."
            }
        }
    }

    # Confirm that one public source fragment defines exactly its file-named function.
    function Confirm-SubscriptionCostAlertPublicFunctionFile {
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$Path,

            [Parameter(Mandatory)]
            [string]$ExpectedFunctionName
        )

        # Parse the fragment and inspect only top-level function definitions.
        $scriptAst = Get-SubscriptionCostAlertScriptAst -Path $Path
        $functionDefinition = @(
            $scriptAst.EndBlock.Statements |
                Where-Object { $_ -is [System.Management.Automation.Language.FunctionDefinitionAst] }
        )

        if ($functionDefinition.Count -ne 1) {
            throw "Source file '$Path' must contain exactly one top-level function."
        }

        if ($functionDefinition[0].Name -ne $ExpectedFunctionName) {
            throw "Source file '$Path' defines '$($functionDefinition[0].Name)' instead of '$ExpectedFunctionName'."
        }
    }

    # Confirm that one helper bundle contains a scriptblock with private functions.
    function Confirm-SubscriptionCostAlertHelperFile {
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$Path
        )

        # Parse the helper bundle and inspect its assigned scriptblock.
        $scriptAst = Get-SubscriptionCostAlertScriptAst -Path $Path
        $assignmentStatement = @(
            $scriptAst.EndBlock.Statements |
                Where-Object { $_ -is [System.Management.Automation.Language.AssignmentStatementAst] }
        )

        if ($assignmentStatement.Count -ne 1 -or
            $assignmentStatement[0].Right -isnot [System.Management.Automation.Language.CommandExpressionAst] -or
            $assignmentStatement[0].Right.Expression -isnot [System.Management.Automation.Language.ScriptBlockExpressionAst]) {
            throw "Helper file '$Path' must assign exactly one scriptblock."
        }

        $functionDefinition = @(
            $assignmentStatement[0].Right.Expression.ScriptBlock.FindAll(
                {
                    param($ast)
                    $ast -is [System.Management.Automation.Language.FunctionDefinitionAst]
                },
                $true
            )
        )
        if ($functionDefinition.Count -eq 0) {
            throw "Helper file '$Path' must define at least one private function."
        }
    }

    # Confirm that a PowerShell source file parses without syntax errors.
    function Confirm-SubscriptionCostAlertScriptFile {
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$Path
        )

        # Parsing is sufficient because the configuration fragment is not executed during validation.
        $null = Get-SubscriptionCostAlertScriptAst -Path $Path
    }

    # Parse a PowerShell source file and return its abstract syntax tree.
    function Get-SubscriptionCostAlertScriptAst {
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$Path
        )

        # Reject missing files before asking the parser to inspect them.
        if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
            throw "Required source file '$Path' was not found."
        }

        $parseToken = $null
        $parseError = $null
        $scriptAst = [System.Management.Automation.Language.Parser]::ParseFile(
            $Path,
            [ref]$parseToken,
            [ref]$parseError
        )

        if ($parseError.Count -gt 0) {
            $errorMessage = ($parseError.Message -join '; ')
            throw "PowerShell parsing failed for '$Path': $errorMessage"
        }

        $scriptAst
    }

    # Combine module source and copy all package dependencies into Output.
    function New-SubscriptionCostAlertModule {
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [pscustomobject]$BuildContext
        )

        # Create the standard output package directory without removing unrelated output.
        $null = New-Item -Path $BuildContext.ModuleOutputPath -ItemType Directory -Force

        # Assemble the root module with public functions before private functions.
        $modulePart = New-Object 'System.Collections.Generic.List[string]'
        $modulePart.Add((New-SubscriptionCostAlertModuleHeader))
        $modulePart.Add("#region PUBLIC FUNCTIONS`r`n# Public commands exported by the module.")
        foreach ($functionName in $BuildContext.PublicFunctionName) {
            $functionPath = Join-Path -Path $BuildContext.PublicPath -ChildPath "$functionName.ps1"
            $modulePart.Add((Get-Content -LiteralPath $functionPath -Raw))
        }
        $modulePart.Add('#endregion')
        $modulePart.Add("#region PRIVATE FUNCTIONS`r`n# Internal commands used by the public module surface.")
        foreach ($functionFile in (Get-ChildItem -LiteralPath $BuildContext.PrivatePath -Filter '*.ps1' -File | Sort-Object -Property Name)) {
            $modulePart.Add((Get-Content -LiteralPath $functionFile.FullName -Raw))
        }
        $modulePart.Add('#endregion')
        $modulePart.Add("#region MODULE CONFIGURATION`r`n# Script-scoped constants shared by module functions.")
        $modulePart.Add((Get-Content -LiteralPath $BuildContext.ConfigurationPath -Raw))
        $modulePart.Add('#endregion')
        $modulePart.Add((New-SubscriptionCostAlertExportStatement -FunctionName $BuildContext.PublicFunctionName))

        # Write a deterministic UTF-8 module file and copy the package metadata.
        $moduleContent = ($modulePart -join "`r`n`r`n").TrimEnd() + "`r`n"
        [System.IO.File]::WriteAllText(
            $BuildContext.OutputModulePath,
            $moduleContent,
            (New-Object System.Text.UTF8Encoding($false))
        )
        Copy-Item -LiteralPath $BuildContext.SourceManifestPath -Destination $BuildContext.OutputManifestPath -Force

        # Copy runtime Bicep dependencies beside the built module.
        foreach ($templateFileName in $BuildContext.TemplateFileName) {
            $templatePath = Join-Path -Path $BuildContext.TemplatePath -ChildPath $templateFileName
            Copy-Item -LiteralPath $templatePath -Destination $BuildContext.ModuleOutputPath -Force
        }
    }

    # Create the generated module header required by the shared coding standard.
    function New-SubscriptionCostAlertModuleHeader {
        [CmdletBinding()]
        param()

        @'
<#
# -------------------------------------------------------------------------
# Program: SubscriptionCostAlert.psm1
# Description: Manage subscription-scoped Cost Management alerts.
# Context: ALZ lab - FinOps subscription cost alert module.
# Author: Greg Tate
# -------------------------------------------------------------------------
# This file is generated by Build-SubscriptionCostAlertModule.ps1. Do not edit it.
#>
'@
    }

    # Create the explicit export statement from the manifest public contract.
    function New-SubscriptionCostAlertExportStatement {
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string[]]$FunctionName
        )

        # Quote each function name for a stable, readable generated export list.
        $quotedFunctionName = @(
            $FunctionName |
                ForEach-Object { "    '$_'" }
        )
        "# Export only the supported public command surface.`r`nExport-ModuleMember -Function @(`r`n$($quotedFunctionName -join "`r`n")`r`n)"
    }

    # Validate the manifest, module import, and exact exported command surface.
    function Test-SubscriptionCostAlertModule {
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [pscustomobject]$BuildContext
        )

        # Validate package metadata and parse the generated root module.
        $null = Test-ModuleManifest -Path $BuildContext.OutputManifestPath -ErrorAction Stop
        Confirm-SubscriptionCostAlertScriptFile -Path $BuildContext.OutputModulePath

        # Import the package and compare its actual functions with the manifest contract.
        Remove-Module -Name $BuildContext.ModuleName -Force -ErrorAction SilentlyContinue
        try {
            $module = Import-Module -Name $BuildContext.OutputManifestPath -Force -PassThru -ErrorAction Stop
            $actualFunctionName = @(
                Get-Command -Module $module.Name -CommandType Function |
                    Select-Object -ExpandProperty Name |
                    Sort-Object
            )
            $expectedFunctionName = @($BuildContext.PublicFunctionName | Sort-Object)
            if (($actualFunctionName -join '|') -ne ($expectedFunctionName -join '|')) {
                throw "Built module exports '$($actualFunctionName -join ', ')' instead of '$($expectedFunctionName -join ', ')'."
            }
        }
        finally {
            # Leave the caller's session without the validation import loaded.
            Remove-Module -Name $BuildContext.ModuleName -Force -ErrorAction SilentlyContinue
        }
    }

    # Return a structured summary of the completed module build.
    function New-SubscriptionCostAlertBuildResult {
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [pscustomobject]$BuildContext
        )

        [pscustomobject]@{
            ModuleName       = $BuildContext.ModuleName
            ModuleVersion    = $BuildContext.ManifestData.ModuleVersion
            OutputPath       = $BuildContext.ModuleOutputPath
            ManifestPath     = $BuildContext.OutputManifestPath
            ExportedFunction = @($BuildContext.PublicFunctionName)
            Status           = 'Built'
        }
    }
}
#endregion

#region SCRIPT ENTRY POINT
# Run the build from its project directory and restore the caller's location.

try {
    Push-Location -Path $PSScriptRoot
    & $Main
}
finally {
    Pop-Location
}
#endregion
