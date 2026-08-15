<#
# -------------------------------------------------------------------------
# Program: New-SubscriptionCostAlert.Helpers.ps1
# Description: Define private helper functions used by New-SubscriptionCostAlert.
# Context: ALZ lab - FinOps subscription cost alert module source.
# Author: Greg Tate
# -------------------------------------------------------------------------
#>

$script:SubscriptionCostAlertNewHelpers = {
# Define all private functions required by this public operation.
<#
.SYNOPSIS
Defines the Confirm-SubscriptionCostAlertNewAnomalyCommandAvailability module function.

.DESCRIPTION
Contains the isolated source definition for the Confirm-SubscriptionCostAlertNewAnomalyCommandAvailability module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Confirm-SubscriptionCostAlertNewAnomalyCommandAvailability.ps1
#>
function Confirm-SubscriptionCostAlertNewAnomalyCommandAvailability {
        # Ensure that a required command is installed before the deployment starts.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$CommandName,

            [Parameter(Mandatory)]
            [string]$FailureMessage
        )

        # Stop with a clear prerequisite error when the command is unavailable.
        if (-not (Get-Command -Name $CommandName -ErrorAction SilentlyContinue)) {
            throw $FailureMessage
        }
    }

<#
.SYNOPSIS
Defines the Confirm-SubscriptionCostAlertNewAnomalyDeploymentPrerequisite module function.

.DESCRIPTION
Contains the isolated source definition for the Confirm-SubscriptionCostAlertNewAnomalyDeploymentPrerequisite module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Confirm-SubscriptionCostAlertNewAnomalyDeploymentPrerequisite.ps1
#>
function Confirm-SubscriptionCostAlertNewAnomalyDeploymentPrerequisite {
        # Verify Azure CLI, its Bicep integration, and the current Azure sign-in.
        [CmdletBinding()]
        param()

        Confirm-SubscriptionCostAlertNewAnomalyCommandAvailability `
            -CommandName 'az' `
            -FailureMessage 'Azure CLI is required. Install it from https://aka.ms/azure-cli.'

        # Confirm that Azure CLI can invoke Bicep without installing or upgrading it.
        $null = az bicep version 2>$null
        if ($LASTEXITCODE -ne 0) {
            throw "Azure CLI Bicep integration is unavailable. Run 'az bicep install' and re-run this script."
        }

        # Confirm that the current terminal session has an authenticated Azure CLI account.
        $null = az account show --output none 2>$null
        if ($LASTEXITCODE -ne 0) {
            throw "Azure CLI is not logged in. Run 'az login' and re-run this script."
        }
    }

<#
.SYNOPSIS
Defines the Confirm-SubscriptionCostAlertNewAnomalyEmailRecipient module function.

.DESCRIPTION
Contains the isolated source definition for the Confirm-SubscriptionCostAlertNewAnomalyEmailRecipient module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Confirm-SubscriptionCostAlertNewAnomalyEmailRecipient.ps1
#>
function Confirm-SubscriptionCostAlertNewAnomalyEmailRecipient {
        # Reject blank recipient values before serializing them for Azure CLI.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string[]]$EmailRecipient
        )

        # Check every supplied recipient because PowerShell accepts blank strings in arrays.
        foreach ($recipient in $EmailRecipient) {
            if ([string]::IsNullOrWhiteSpace($recipient)) {
                throw 'EmailRecipient cannot contain a blank email address.'
            }
        }
    }

<#
.SYNOPSIS
Defines the Confirm-SubscriptionCostAlertNewAnomalyScheduleEndDate module function.

.DESCRIPTION
Contains the isolated source definition for the Confirm-SubscriptionCostAlertNewAnomalyScheduleEndDate module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Confirm-SubscriptionCostAlertNewAnomalyScheduleEndDate.ps1
#>
function Confirm-SubscriptionCostAlertNewAnomalyScheduleEndDate {
        # Ensure the requested end date complies with the Cost Management five-year limit.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$ScheduleEndDate
        )

        # Parse the required UTC timestamp format before calculating its supported range.
        $endDate = [DateTime]::MinValue
        $isValidDate = [DateTime]::TryParseExact(
            $ScheduleEndDate,
            'yyyy-MM-ddTHH:mmZ',
            [System.Globalization.CultureInfo]::InvariantCulture,
            ([System.Globalization.DateTimeStyles]::AssumeUniversal -bor [System.Globalization.DateTimeStyles]::AdjustToUniversal),
            [ref]$endDate
        )

        if (-not $isValidDate) {
            throw "ScheduleEndDate '$ScheduleEndDate' must use the yyyy-MM-ddTHH:mmZ format."
        }

        # Keep the UTC timestamp in the provider's supported range.
        $currentTime = [DateTime]::UtcNow
        $maximumEndDate = $currentTime.AddYears(5)

        if ($endDate -le $currentTime -or $endDate -gt $maximumEndDate) {
            throw "ScheduleEndDate must be after $($currentTime.ToString("yyyy-MM-ddTHH:mm'Z'")) and no later than $($maximumEndDate.ToString("yyyy-MM-ddTHH:mm'Z'"))."
        }
    }

<#
.SYNOPSIS
Defines the Confirm-SubscriptionCostAlertNewBudgetCommandAvailability module function.

.DESCRIPTION
Contains the isolated source definition for the Confirm-SubscriptionCostAlertNewBudgetCommandAvailability module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Confirm-SubscriptionCostAlertNewBudgetCommandAvailability.ps1
#>
function Confirm-SubscriptionCostAlertNewBudgetCommandAvailability {
        # Ensure that a required command is installed before the deployment starts.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$CommandName,

            [Parameter(Mandatory)]
            [string]$FailureMessage
        )

        # Stop with a clear prerequisite error when the command is unavailable.
        if (-not (Get-Command -Name $CommandName -ErrorAction SilentlyContinue)) {
            throw $FailureMessage
        }
    }

<#
.SYNOPSIS
Defines the Confirm-SubscriptionCostAlertNewBudgetDeploymentPrerequisite module function.

.DESCRIPTION
Contains the isolated source definition for the Confirm-SubscriptionCostAlertNewBudgetDeploymentPrerequisite module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Confirm-SubscriptionCostAlertNewBudgetDeploymentPrerequisite.ps1
#>
function Confirm-SubscriptionCostAlertNewBudgetDeploymentPrerequisite {
        # Verify Azure CLI, its Bicep integration, and the current Azure sign-in.
        [CmdletBinding()]
        param()

        Confirm-SubscriptionCostAlertNewBudgetCommandAvailability `
            -CommandName 'az' `
            -FailureMessage 'Azure CLI is required. Install it from https://aka.ms/azure-cli.'

        # Confirm that Azure CLI can invoke Bicep without installing or upgrading it.
        $null = az bicep version 2>$null
        if ($LASTEXITCODE -ne 0) {
            throw "Azure CLI Bicep integration is unavailable. Run 'az bicep install' and re-run this script."
        }

        # Confirm that the current terminal session has an authenticated Azure CLI account.
        $null = az account show --output none 2>$null
        if ($LASTEXITCODE -ne 0) {
            throw "Azure CLI is not logged in. Run 'az login' and re-run this script."
        }
    }

<#
.SYNOPSIS
Defines the Confirm-SubscriptionCostAlertNewBudgetEmailRecipient module function.

.DESCRIPTION
Contains the isolated source definition for the Confirm-SubscriptionCostAlertNewBudgetEmailRecipient module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Confirm-SubscriptionCostAlertNewBudgetEmailRecipient.ps1
#>
function Confirm-SubscriptionCostAlertNewBudgetEmailRecipient {
        # Reject blank recipient values before serializing them for Azure CLI.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string[]]$EmailRecipient
        )

        # Check every supplied recipient because PowerShell accepts blank strings in arrays.
        foreach ($recipient in $EmailRecipient) {
            if ([string]::IsNullOrWhiteSpace($recipient)) {
                throw 'EmailRecipient cannot contain a blank email address.'
            }
        }
    }

<#
.SYNOPSIS
Defines the Get-SubscriptionCostAlertNewAnomalyCurrentSubscriptionId module function.

.DESCRIPTION
Contains the isolated source definition for the Get-SubscriptionCostAlertNewAnomalyCurrentSubscriptionId module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Get-SubscriptionCostAlertNewAnomalyCurrentSubscriptionId.ps1
#>
function Get-SubscriptionCostAlertNewAnomalyCurrentSubscriptionId {
        # Retrieve the active Azure CLI subscription so it can be restored after deployment.
        [CmdletBinding()]
        param()

        $currentSubscriptionId = az account show --query id --output tsv
        # Fail if Azure CLI does not return a subscription that can be restored later.
        if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($currentSubscriptionId)) {
            throw 'Unable to determine the current Azure CLI subscription.'
        }

        return $currentSubscriptionId.Trim()
    }

<#
.SYNOPSIS
Defines the Get-SubscriptionCostAlertNewAnomalyDeploymentArgument module function.

.DESCRIPTION
Contains the isolated source definition for the Get-SubscriptionCostAlertNewAnomalyDeploymentArgument module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Get-SubscriptionCostAlertNewAnomalyDeploymentArgument.ps1
#>
function Get-SubscriptionCostAlertNewAnomalyDeploymentArgument {
        # Create Azure CLI arguments that reference the typed temporary parameter file.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [pscustomobject]$DeploymentConfig,

            [Parameter(Mandatory)]
            [string]$ParameterFilePath
        )

        return @(
            '--name'
            $DeploymentConfig.DeploymentName
            '--location'
            $DeploymentConfig.Location
            '--template-file'
            $DeploymentConfig.BicepTemplatePath
            '--parameters'
            "@$ParameterFilePath"
        )
    }

<#
.SYNOPSIS
Defines the Get-SubscriptionCostAlertNewAnomalySubscriptionDisplayName module function.

.DESCRIPTION
Contains the isolated source definition for the Get-SubscriptionCostAlertNewAnomalySubscriptionDisplayName module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Get-SubscriptionCostAlertNewAnomalySubscriptionDisplayName.ps1
#>
function Get-SubscriptionCostAlertNewAnomalySubscriptionDisplayName {
        # Retrieve the display name for the subscription targeted by this deployment.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$SubscriptionId
        )

        # Query the specified subscription without changing the active Azure CLI context.
        $subscriptionDisplayName = az account show `
            --subscription $SubscriptionId `
            --query name `
            --output tsv

        # Fail clearly when Azure CLI cannot resolve a usable display name for the subscription.
        if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($subscriptionDisplayName)) {
            throw "Unable to determine the display name for Azure subscription '$SubscriptionId'."
        }

        return $subscriptionDisplayName.Trim()
    }

<#
.SYNOPSIS
Defines the Get-SubscriptionCostAlertNewBudgetBudgetAlertCondition module function.

.DESCRIPTION
Contains the isolated source definition for the Get-SubscriptionCostAlertNewBudgetBudgetAlertCondition module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Get-SubscriptionCostAlertNewBudgetBudgetAlertCondition.ps1
#>
function Get-SubscriptionCostAlertNewBudgetBudgetAlertCondition {
        # Validate configured alert conditions and translate them into budget notification properties.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [object[]]$AlertCondition
        )

        # Reject an empty configuration because every budget requires at least one useful alert condition.
        if ($AlertCondition.Count -eq 0) {
            throw 'ScriptConfig.AlertConditions must include at least one alert condition.'
        }

        # Keep notification names unique because Azure budget notifications are keyed by their names.
        $notificationName = [System.Collections.Generic.HashSet[string]]::new()

        # Validate each configured condition and add its normalized notification definition.
        foreach ($condition in $AlertCondition) {
            $alertType = [string]$condition.AlertType
            $percentText = [string]$condition.Percent
            $percent = 0

            if (-not [int]::TryParse($percentText, [ref]$percent) -or $percent -lt 1) {
                throw "Alert condition percent '$percentText' must be a positive whole number."
            }

            if ($alertType -ieq 'Forecasted') {
                $normalizedAlertType = 'Forecasted'
                $operator = 'GreaterThanOrEqualTo'
            }
            elseif ($alertType -ieq 'Actual') {
                $normalizedAlertType = 'Actual'
                $operator = 'GreaterThan'
            }
            else {
                throw "Alert condition type '$alertType' must be Forecasted or Actual."
            }

            $name = "$normalizedAlertType`At$percent`Percent"
            if (-not $notificationName.Add($name)) {
                throw "Alert condition '$name' is configured more than once."
            }

            [pscustomobject]@{
                AlertType = $normalizedAlertType
                Operator  = $operator
                Percent   = $percent
            }
        }
    }

<#
.SYNOPSIS
Defines the Get-SubscriptionCostAlertNewBudgetCurrentSubscriptionId module function.

.DESCRIPTION
Contains the isolated source definition for the Get-SubscriptionCostAlertNewBudgetCurrentSubscriptionId module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Get-SubscriptionCostAlertNewBudgetCurrentSubscriptionId.ps1
#>
function Get-SubscriptionCostAlertNewBudgetCurrentSubscriptionId {
        # Retrieve the active Azure CLI subscription so it can be restored after deployment.
        [CmdletBinding()]
        param()

        $currentSubscriptionId = az account show --query id --output tsv
        # Fail if Azure CLI does not return a subscription that can be restored later.
        if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($currentSubscriptionId)) {
            throw 'Unable to determine the current Azure CLI subscription.'
        }

        return $currentSubscriptionId.Trim()
    }

<#
.SYNOPSIS
Defines the Get-SubscriptionCostAlertNewBudgetDeploymentArgument module function.

.DESCRIPTION
Contains the isolated source definition for the Get-SubscriptionCostAlertNewBudgetDeploymentArgument module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Get-SubscriptionCostAlertNewBudgetDeploymentArgument.ps1
#>
function Get-SubscriptionCostAlertNewBudgetDeploymentArgument {
        # Create Azure CLI arguments that reference the typed temporary parameter file.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [pscustomobject]$DeploymentConfig,

            [Parameter(Mandatory)]
            [string]$ParameterFilePath
        )

        return @(
            '--name'
            $DeploymentConfig.DeploymentName
            '--location'
            $DeploymentConfig.Location
            '--template-file'
            $DeploymentConfig.BicepTemplatePath
            '--parameters'
            "@$ParameterFilePath"
        )
    }

<#
.SYNOPSIS
Defines the Get-SubscriptionCostAlertNewBudgetSubscriptionDisplayName module function.

.DESCRIPTION
Contains the isolated source definition for the Get-SubscriptionCostAlertNewBudgetSubscriptionDisplayName module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Get-SubscriptionCostAlertNewBudgetSubscriptionDisplayName.ps1
#>
function Get-SubscriptionCostAlertNewBudgetSubscriptionDisplayName {
        # Retrieve the display name for the subscription targeted by this deployment.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$SubscriptionId
        )

        # Query the specified subscription without changing the active Azure CLI context.
        $subscriptionDisplayName = az account show `
            --subscription $SubscriptionId `
            --query name `
            --output tsv

        # Fail clearly when Azure CLI cannot resolve a usable display name for the subscription.
        if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($subscriptionDisplayName)) {
            throw "Unable to determine the display name for Azure subscription '$SubscriptionId'."
        }

        return $subscriptionDisplayName.Trim()
    }

<#
.SYNOPSIS
Defines the Invoke-SubscriptionCostAlertNewAnomalySubscriptionDeployment module function.

.DESCRIPTION
Contains the isolated source definition for the Invoke-SubscriptionCostAlertNewAnomalySubscriptionDeployment module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Invoke-SubscriptionCostAlertNewAnomalySubscriptionDeployment.ps1
#>
function Invoke-SubscriptionCostAlertNewAnomalySubscriptionDeployment {
        # Preview or deploy the subscription-scoped Bicep template through Azure CLI.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [pscustomobject]$DeploymentConfig
        )

        # Create a temporary typed parameter file before calling either deployment operation.
        $parameterFilePath = New-SubscriptionCostAlertNewAnomalyDeploymentParameterFile -DeploymentConfig $DeploymentConfig

        try {
            # Build a single reusable Azure CLI parameter collection for create and what-if operations.
            $deploymentArgument = Get-SubscriptionCostAlertNewAnomalyDeploymentArgument `
                -DeploymentConfig $DeploymentConfig `
                -ParameterFilePath $parameterFilePath

            if ($WhatIfPreference) {
                Write-Host "Previewing anomaly alert '$($DeploymentConfig.ActionName)' in subscription '$($DeploymentConfig.SubscriptionId) - $($DeploymentConfig.SubscriptionDisplayName)'."
                $deploymentOutput = & az deployment sub what-if @deploymentArgument 2>&1
            }
            else {
                Write-Host "Deploying anomaly alert '$($DeploymentConfig.ActionName)' to subscription '$($DeploymentConfig.SubscriptionId) - $($DeploymentConfig.SubscriptionDisplayName)'."
                $deploymentOutput = & az deployment sub create @deploymentArgument 2>&1
            }

            # Handle expected policy denials without exposing Azure CLI JSON in normal console output.
            if ($LASTEXITCODE -ne 0) {
                $deploymentMessage = ($deploymentOutput | Out-String).Trim()
                if (Test-SubscriptionCostAlertNewAnomalyQuarantinePolicyViolation -DeploymentMessage $deploymentMessage) {
                    Write-Warning "Skipping anomaly alert '$($DeploymentConfig.ActionName)' in subscription '$($DeploymentConfig.SubscriptionId)'. The subscription is protected by the quarantine deployment policy. No alert was deployed."
                    return
                }

                Write-Verbose "Azure CLI deployment details: $deploymentMessage"
                throw "Azure deployment for anomaly alert '$($DeploymentConfig.ActionName)' failed. Re-run with -Verbose to view Azure CLI details."
            }
        }
        finally {
            # Remove the runtime-only parameter file after Azure CLI has consumed it.
            Remove-Item `
                -LiteralPath $parameterFilePath `
                -Force `
                -ErrorAction SilentlyContinue `
                -WhatIf:$false
        }
    }

<#
.SYNOPSIS
Defines the Invoke-SubscriptionCostAlertNewBudgetSubscriptionDeployment module function.

.DESCRIPTION
Contains the isolated source definition for the Invoke-SubscriptionCostAlertNewBudgetSubscriptionDeployment module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Invoke-SubscriptionCostAlertNewBudgetSubscriptionDeployment.ps1
#>
function Invoke-SubscriptionCostAlertNewBudgetSubscriptionDeployment {
        # Preview or deploy the subscription-scoped Bicep template through Azure CLI.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [pscustomobject]$DeploymentConfig
        )

        # Create a temporary typed parameter file before calling either deployment operation.
        $parameterFilePath = New-SubscriptionCostAlertNewBudgetDeploymentParameterFile -DeploymentConfig $DeploymentConfig

        try {
            # Build a single reusable Azure CLI parameter collection for create and what-if operations.
            $deploymentArgument = Get-SubscriptionCostAlertNewBudgetDeploymentArgument `
                -DeploymentConfig $DeploymentConfig `
                -ParameterFilePath $parameterFilePath

            if ($WhatIfPreference) {
                Write-Host "Previewing budget '$($DeploymentConfig.BudgetName)' in subscription '$($DeploymentConfig.SubscriptionId) - $($DeploymentConfig.SubscriptionDisplayName)'."
                $null = & az deployment sub what-if @deploymentArgument
            }
            else {
                Write-Host "Deploying budget '$($DeploymentConfig.BudgetName)' to subscription '$($DeploymentConfig.SubscriptionId) - $($DeploymentConfig.SubscriptionDisplayName)'."
                $null = & az deployment sub create @deploymentArgument
            }

            if ($LASTEXITCODE -ne 0) {
                throw "Azure deployment for budget '$($DeploymentConfig.BudgetName)' failed."
            }
        }
        finally {
            # Remove the runtime-only parameter file after Azure CLI has consumed it.
            Remove-Item `
                -LiteralPath $parameterFilePath `
                -Force `
                -ErrorAction SilentlyContinue `
                -WhatIf:$false
        }
    }

<#
.SYNOPSIS
Defines the New-SubscriptionCostAlertNewAnomalyDeploymentConfig module function.

.DESCRIPTION
Contains the isolated source definition for the New-SubscriptionCostAlertNewAnomalyDeploymentConfig module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: New-SubscriptionCostAlertNewAnomalyDeploymentConfig.ps1
#>
function New-SubscriptionCostAlertNewAnomalyDeploymentConfig {
        # Build the deployment configuration from runtime parameters and the local template path.
        [CmdletBinding()]
        param()

        # Derive a recognizable alert display name from the target subscription's display name.
        $subscriptionDisplayName = Get-SubscriptionCostAlertNewAnomalySubscriptionDisplayName `
            -SubscriptionId $SubscriptionId
        $displayName = "Cost anomaly alert - $subscriptionDisplayName"

        # Resolve the Bicep template relative to this script to support invocation from any directory.
        $bicepTemplatePath = Join-Path `
            -Path $PSScriptRoot `
            -ChildPath $script:SubscriptionCostAlertNewAnomalyConfig.BicepTemplateFileName

        # Stop before Azure CLI execution when the adjacent Bicep template is missing.
        if (-not (Test-Path -LiteralPath $bicepTemplatePath -PathType Leaf)) {
            throw "Bicep template not found: $bicepTemplatePath"
        }

        # Render a human-readable expiry reminder unless the caller supplies a custom email message.
        $expiryDate = [DateTime]::ParseExact(
            $ScheduleEndDate,
            'yyyy-MM-ddTHH:mmZ',
            [System.Globalization.CultureInfo]::InvariantCulture,
            ([System.Globalization.DateTimeStyles]::AssumeUniversal -bor [System.Globalization.DateTimeStyles]::AdjustToUniversal)
        )
        $expiryDisplayDate = $expiryDate.ToString(
            'MMMM d, yyyy',
            [System.Globalization.CultureInfo]::InvariantCulture
        )
        $effectiveEmailMessage = if ([string]::IsNullOrWhiteSpace($EmailMessage)) {
            "Alert expires $expiryDisplayDate. Extend in Cost Management > Cost alerts > Alert rules."
        }
        else {
            $EmailMessage
        }

        if ($effectiveEmailMessage.Length -gt 100) {
            throw 'EmailMessage cannot exceed 100 characters.'
        }

        return [pscustomobject]@{
            ActionName              = $ActionName
            BicepTemplatePath       = (Resolve-Path -LiteralPath $bicepTemplatePath).Path
            DeploymentName          = $DeploymentName
            DisplayName             = $displayName
            EmailMessage            = $effectiveEmailMessage
            EmailRecipient          = $EmailRecipient
            Location                = $Location
            NotificationEmail       = $NotificationEmail
            ScheduleEndDate         = $ScheduleEndDate
            SubscriptionDisplayName = $subscriptionDisplayName
            SubscriptionId          = $SubscriptionId
        }
    }

<#
.SYNOPSIS
Defines the New-SubscriptionCostAlertNewAnomalyDeploymentParameterFile module function.

.DESCRIPTION
Contains the isolated source definition for the New-SubscriptionCostAlertNewAnomalyDeploymentParameterFile module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: New-SubscriptionCostAlertNewAnomalyDeploymentParameterFile.ps1
#>
function New-SubscriptionCostAlertNewAnomalyDeploymentParameterFile {
        # Create a temporary Azure deployment parameter file for the current invocation.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [pscustomobject]$DeploymentConfig
        )

        # Keep all runtime values in a JSON parameter file so Azure CLI receives typed array data.
        $parameterDefinition = [ordered]@{
            '$schema'      = 'https://schema.management.azure.com/schemas/2019-04-01/deploymentParameters.json#'
            contentVersion = '1.0.0.0'
            parameters     = [ordered]@{
                actionName = @{
                    value = $DeploymentConfig.ActionName
                }
                displayName = @{
                    value = $DeploymentConfig.DisplayName
                }
                notificationEmail = @{
                    value = $DeploymentConfig.NotificationEmail
                }
                emailRecipients = @{
                    value = [string[]]$DeploymentConfig.EmailRecipient
                }
                emailMessage = @{
                    value = $DeploymentConfig.EmailMessage
                }
                scheduleEndDate = @{
                    value = $DeploymentConfig.ScheduleEndDate
                }
            }
        }

        # Write the typed parameter definition to a temporary file that is removed after Azure CLI exits.
        $parameterFile = New-TemporaryFile -WhatIf:$false

        try {
            $parameterDefinition |
                ConvertTo-Json -Depth 5 |
                Set-Content `
                    -LiteralPath $parameterFile.FullName `
                    -Encoding utf8 `
                    -WhatIf:$false

            return $parameterFile.FullName
        }
        catch {
            Remove-Item `
                -LiteralPath $parameterFile.FullName `
                -Force `
                -ErrorAction SilentlyContinue `
                -WhatIf:$false
            throw
        }
    }

<#
.SYNOPSIS
Defines the New-SubscriptionCostAlertNewBudgetDeploymentConfig module function.

.DESCRIPTION
Contains the isolated source definition for the New-SubscriptionCostAlertNewBudgetDeploymentConfig module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: New-SubscriptionCostAlertNewBudgetDeploymentConfig.ps1
#>
function New-SubscriptionCostAlertNewBudgetDeploymentConfig {
        # Build the deployment configuration from runtime parameters and the local template path.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [int]$ActualPercent,

            [Parameter(Mandatory)]
            [bool]$HasActualPercent,

            [Parameter(Mandatory)]
            [int]$ForecastedPercent,

            [Parameter(Mandatory)]
            [bool]$HasForecastedPercent
        )

        # Derive a recognizable budget name from the target subscription's display name.
        $subscriptionDisplayName = Get-SubscriptionCostAlertNewBudgetSubscriptionDisplayName `
            -SubscriptionId $SubscriptionId
        $budgetName = "$subscriptionDisplayName"

        # Copy the standard alert conditions before applying invocation-specific threshold overrides.
        $configuredAlertCondition = @(
            foreach ($condition in $script:SubscriptionCostAlertNewBudgetConfig.AlertConditions) {
                [ordered]@{
                    AlertType = $condition.AlertType
                    Percent   = if ($HasActualPercent -and $condition.AlertType -eq 'Actual') {
                        $ActualPercent
                    }
                    elseif ($HasForecastedPercent -and $condition.AlertType -eq 'Forecasted') {
                        $ForecastedPercent
                    }
                    else {
                        $condition.Percent
                    }
                }
            }
        )

        # Validate the resolved alert conditions before writing deployment inputs.
        $alertCondition = Get-SubscriptionCostAlertNewBudgetBudgetAlertCondition `
            -AlertCondition $configuredAlertCondition

        # Stop before deployment when the derived resource name exceeds the template limit.
        if ($budgetName.Length -gt 63) {
            throw "Derived budget name '$budgetName' exceeds the 63-character limit. Rename the subscription to 56 characters or fewer."
        }

        # Resolve the Bicep template relative to this script to support invocation from any directory.
        $bicepTemplatePath = Join-Path `
            -Path $PSScriptRoot `
            -ChildPath $script:SubscriptionCostAlertNewBudgetConfig.BicepTemplateFileName

        # Stop before Azure CLI execution when the adjacent Bicep template is missing.
        if (-not (Test-Path -LiteralPath $bicepTemplatePath -PathType Leaf)) {
            throw "Bicep template not found: $bicepTemplatePath"
        }

        # Start the monthly budget on the first day of the current UTC month.
        $currentTime = [DateTime]::UtcNow
        $budgetStartDate = [DateTime]::new(
            $currentTime.Year,
            $currentTime.Month,
            1,
            0,
            0,
            0,
            [DateTimeKind]::Utc
        ).ToString("yyyy-MM-ddTHH:mm:ss'Z'")

        return [pscustomobject]@{
            AlertCondition          = $alertCondition
            BicepTemplatePath       = (Resolve-Path -LiteralPath $bicepTemplatePath).Path
            BudgetAmount            = $BudgetAmount
            BudgetName              = $budgetName
            BudgetStartDate         = $budgetStartDate
            DeploymentName          = $DeploymentName
            EmailRecipient          = $EmailRecipient
            Location                = $Location
            SubscriptionDisplayName = $subscriptionDisplayName
            SubscriptionId          = $SubscriptionId
        }
    }

<#
.SYNOPSIS
Defines the New-SubscriptionCostAlertNewBudgetDeploymentParameterFile module function.

.DESCRIPTION
Contains the isolated source definition for the New-SubscriptionCostAlertNewBudgetDeploymentParameterFile module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: New-SubscriptionCostAlertNewBudgetDeploymentParameterFile.ps1
#>
function New-SubscriptionCostAlertNewBudgetDeploymentParameterFile {
        # Create a temporary Azure deployment parameter file for the current invocation.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [pscustomobject]$DeploymentConfig
        )

        # Keep all runtime values in a JSON parameter file so Azure CLI receives typed array data.
        $parameterDefinition = [ordered]@{
            '$schema'      = 'https://schema.management.azure.com/schemas/2019-04-01/deploymentParameters.json#'
            contentVersion = '1.0.0.0'
            parameters     = [ordered]@{
                budgetName = @{
                    value = $DeploymentConfig.BudgetName
                }
                budgetAmount = @{
                    value = $DeploymentConfig.BudgetAmount
                }
                emailRecipients = @{
                    value = [string[]]$DeploymentConfig.EmailRecipient
                }
                alertConditions = @{
                    value = [object[]]$DeploymentConfig.AlertCondition
                }
                budgetStartDate = @{
                    value = $DeploymentConfig.BudgetStartDate
                }
            }
        }

        # Write the typed parameter definition to a temporary file that is removed after Azure CLI exits.
        $parameterFile = New-TemporaryFile -WhatIf:$false

        try {
            $parameterDefinition |
                ConvertTo-Json -Depth 5 |
                Set-Content `
                    -LiteralPath $parameterFile.FullName `
                    -Encoding utf8 `
                    -WhatIf:$false

            return $parameterFile.FullName
        }
        catch {
            Remove-Item `
                -LiteralPath $parameterFile.FullName `
                -Force `
                -ErrorAction SilentlyContinue `
                -WhatIf:$false
            throw
        }
    }

<#
.SYNOPSIS
Defines the Restore-SubscriptionCostAlertNewAnomalySubscription module function.

.DESCRIPTION
Contains the isolated source definition for the Restore-SubscriptionCostAlertNewAnomalySubscription module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Restore-SubscriptionCostAlertNewAnomalySubscription.ps1
#>
function Restore-SubscriptionCostAlertNewAnomalySubscription {
        # Restore the Azure CLI subscription that was active before this script ran.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$SubscriptionId
        )

        # Avoid an unnecessary Azure CLI state change when the original subscription is still active.
        $activeSubscriptionId = az account show --query id --output tsv 2>$null
        if ($LASTEXITCODE -eq 0 -and $activeSubscriptionId.Trim() -eq $SubscriptionId) {
            return
        }

        $null = az account set --subscription $SubscriptionId 2>$null
        if ($LASTEXITCODE -ne 0) {
            Write-Warning "Unable to restore Azure CLI subscription '$SubscriptionId'."
        }
    }

<#
.SYNOPSIS
Defines the Restore-SubscriptionCostAlertNewBudgetSubscription module function.

.DESCRIPTION
Contains the isolated source definition for the Restore-SubscriptionCostAlertNewBudgetSubscription module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Restore-SubscriptionCostAlertNewBudgetSubscription.ps1
#>
function Restore-SubscriptionCostAlertNewBudgetSubscription {
        # Restore the Azure CLI subscription that was active before this script ran.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$SubscriptionId
        )

        # Avoid an unnecessary Azure CLI state change when the original subscription is still active.
        $activeSubscriptionId = az account show --query id --output tsv 2>$null
        if ($LASTEXITCODE -eq 0 -and $activeSubscriptionId.Trim() -eq $SubscriptionId) {
            return
        }

        $null = az account set --subscription $SubscriptionId 2>$null
        if ($LASTEXITCODE -ne 0) {
            Write-Warning "Unable to restore Azure CLI subscription '$SubscriptionId'."
        }
    }

<#
.SYNOPSIS
Defines the Set-SubscriptionCostAlertNewAnomalyTargetSubscription module function.

.DESCRIPTION
Contains the isolated source definition for the Set-SubscriptionCostAlertNewAnomalyTargetSubscription module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Set-SubscriptionCostAlertNewAnomalyTargetSubscription.ps1
#>
function Set-SubscriptionCostAlertNewAnomalyTargetSubscription {
        # Select the requested subscription before invoking the subscription-scope deployment.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$SubscriptionId
        )

        $null = az account set --subscription $SubscriptionId
        if ($LASTEXITCODE -ne 0) {
            throw "Unable to select Azure subscription '$SubscriptionId'."
        }
    }

<#
.SYNOPSIS
Defines the Set-SubscriptionCostAlertNewBudgetTargetSubscription module function.

.DESCRIPTION
Contains the isolated source definition for the Set-SubscriptionCostAlertNewBudgetTargetSubscription module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Set-SubscriptionCostAlertNewBudgetTargetSubscription.ps1
#>
function Set-SubscriptionCostAlertNewBudgetTargetSubscription {
        # Select the requested subscription before invoking the subscription-scope deployment.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$SubscriptionId
        )

        $null = az account set --subscription $SubscriptionId
        if ($LASTEXITCODE -ne 0) {
            throw "Unable to select Azure subscription '$SubscriptionId'."
        }
    }

<#
.SYNOPSIS
Defines the Test-SubscriptionCostAlertNewAnomalyQuarantinePolicyViolation module function.

.DESCRIPTION
Contains the isolated source definition for the Test-SubscriptionCostAlertNewAnomalyQuarantinePolicyViolation module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Test-SubscriptionCostAlertNewAnomalyQuarantinePolicyViolation.ps1
#>
function Test-SubscriptionCostAlertNewAnomalyQuarantinePolicyViolation {
        # Identify the known policy denial that protects quarantined subscriptions from deployments.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$DeploymentMessage
        )

        return (
            $DeploymentMessage -match 'RequestDisallowedByPolicy' -and
            $DeploymentMessage -match 'Deny-Resource-Deployment-Quarantine|Deny resource deployment in quarantine subscriptions'
        )
    }

}
