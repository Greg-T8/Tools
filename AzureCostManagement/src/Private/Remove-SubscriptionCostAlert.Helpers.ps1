<#
# -------------------------------------------------------------------------
# Program: Remove-SubscriptionCostAlert.Helpers.ps1
# Description: Define private helper functions used by Remove-SubscriptionCostAlert.
# Context: ALZ lab - FinOps subscription cost alert module source.
# Author: Greg Tate
# -------------------------------------------------------------------------
#>

$script:SubscriptionCostAlertRemoveHelpers = {
# Define all private functions required by this public operation.
<#
.SYNOPSIS
Defines the Confirm-SubscriptionCostAlertRemoveAnomalyCommandAvailability module function.

.DESCRIPTION
Contains the isolated source definition for the Confirm-SubscriptionCostAlertRemoveAnomalyCommandAvailability module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Confirm-SubscriptionCostAlertRemoveAnomalyCommandAvailability.ps1
#>
function Confirm-SubscriptionCostAlertRemoveAnomalyCommandAvailability {
        # Ensure that a required command is installed before the removal starts.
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
Defines the Confirm-SubscriptionCostAlertRemoveAnomalyRemovalPrerequisite module function.

.DESCRIPTION
Contains the isolated source definition for the Confirm-SubscriptionCostAlertRemoveAnomalyRemovalPrerequisite module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Confirm-SubscriptionCostAlertRemoveAnomalyRemovalPrerequisite.ps1
#>
function Confirm-SubscriptionCostAlertRemoveAnomalyRemovalPrerequisite {
        # Verify Azure CLI and the current Azure sign-in before the deletion operation.
        [CmdletBinding()]
        param()

        Confirm-SubscriptionCostAlertRemoveAnomalyCommandAvailability `
            -CommandName 'az' `
            -FailureMessage 'Azure CLI is required. Install it from https://aka.ms/azure-cli.'

        # Confirm that the current terminal session has an authenticated Azure CLI account and subscription context.
        $null = az account show --output none 2>$null
        if ($LASTEXITCODE -ne 0) {
            throw "Azure CLI is not logged in. Run 'az login' and re-run this script."
        }
    }

<#
.SYNOPSIS
Defines the Confirm-SubscriptionCostAlertRemoveBudgetCommandAvailability module function.

.DESCRIPTION
Contains the isolated source definition for the Confirm-SubscriptionCostAlertRemoveBudgetCommandAvailability module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Confirm-SubscriptionCostAlertRemoveBudgetCommandAvailability.ps1
#>
function Confirm-SubscriptionCostAlertRemoveBudgetCommandAvailability {
        # Ensure that a required command is installed before the removal starts.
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
Defines the Confirm-SubscriptionCostAlertRemoveBudgetRemovalPrerequisite module function.

.DESCRIPTION
Contains the isolated source definition for the Confirm-SubscriptionCostAlertRemoveBudgetRemovalPrerequisite module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Confirm-SubscriptionCostAlertRemoveBudgetRemovalPrerequisite.ps1
#>
function Confirm-SubscriptionCostAlertRemoveBudgetRemovalPrerequisite {
        # Verify Azure CLI and the current Azure sign-in before the deletion operation.
        [CmdletBinding()]
        param()

        Confirm-SubscriptionCostAlertRemoveBudgetCommandAvailability `
            -CommandName 'az' `
            -FailureMessage 'Azure CLI is required. Install it from https://aka.ms/azure-cli.'

        # Confirm that the current terminal session has an authenticated Azure CLI account.
        $null = az account list --all --output none 2>$null
        if ($LASTEXITCODE -ne 0) {
            throw "Azure CLI is not logged in. Run 'az login' and re-run this script."
        }
    }

<#
.SYNOPSIS
Defines the Get-SubscriptionCostAlertRemoveAnomalyCurrentSubscriptionId module function.

.DESCRIPTION
Contains the isolated source definition for the Get-SubscriptionCostAlertRemoveAnomalyCurrentSubscriptionId module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Get-SubscriptionCostAlertRemoveAnomalyCurrentSubscriptionId.ps1
#>
function Get-SubscriptionCostAlertRemoveAnomalyCurrentSubscriptionId {
        # Retrieve the active Azure CLI subscription so it can be restored after removal.
        [CmdletBinding()]
        param()

        $currentSubscriptionId = az account show --query id --output tsv 2>$null

        # Allow removal to continue when there is no current subscription to restore.
        if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($currentSubscriptionId)) {
            return $null
        }

        return $currentSubscriptionId.Trim()
    }

<#
.SYNOPSIS
Defines the Get-SubscriptionCostAlertRemoveAnomalySubscriptionDisplayName module function.

.DESCRIPTION
Contains the isolated source definition for the Get-SubscriptionCostAlertRemoveAnomalySubscriptionDisplayName module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Get-SubscriptionCostAlertRemoveAnomalySubscriptionDisplayName.ps1
#>
function Get-SubscriptionCostAlertRemoveAnomalySubscriptionDisplayName {
        # Retrieve the display name for an Azure subscription that is available to the current account.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$SubscriptionId
        )

        # Query the target subscription without changing the Azure CLI context.
        $subscriptionDisplayName = az account show `
            --subscription $SubscriptionId `
            --query name `
            --output tsv `
            2>$null

        # Stop when Azure CLI cannot provide the display name needed for clear deletion output.
        if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($subscriptionDisplayName)) {
            throw "Unable to determine the display name for Azure subscription '$SubscriptionId'."
        }

        return $subscriptionDisplayName.Trim()
    }

<#
.SYNOPSIS
Defines the Get-SubscriptionCostAlertRemoveBudgetCurrentSubscriptionId module function.

.DESCRIPTION
Contains the isolated source definition for the Get-SubscriptionCostAlertRemoveBudgetCurrentSubscriptionId module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Get-SubscriptionCostAlertRemoveBudgetCurrentSubscriptionId.ps1
#>
function Get-SubscriptionCostAlertRemoveBudgetCurrentSubscriptionId {
        # Retrieve the active Azure CLI subscription so it can be restored after removal.
        [CmdletBinding()]
        param()

        $currentSubscriptionId = az account show --query id --output tsv 2>$null

        # Allow removal to continue when there is no current subscription to restore.
        if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($currentSubscriptionId)) {
            return $null
        }

        return $currentSubscriptionId.Trim()
    }

<#
.SYNOPSIS
Defines the Get-SubscriptionCostAlertRemoveBudgetSubscriptionDisplayName module function.

.DESCRIPTION
Contains the isolated source definition for the Get-SubscriptionCostAlertRemoveBudgetSubscriptionDisplayName module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Get-SubscriptionCostAlertRemoveBudgetSubscriptionDisplayName.ps1
#>
function Get-SubscriptionCostAlertRemoveBudgetSubscriptionDisplayName {
        # Retrieve the display name for an Azure subscription that is available to the current account.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$SubscriptionId
        )

        # Query the target subscription without changing the Azure CLI context.
        $subscriptionDisplayName = az account show `
            --subscription $SubscriptionId `
            --query name `
            --output tsv `
            2>$null

        # Stop when Azure CLI cannot provide the display name needed for clear deletion output.
        if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($subscriptionDisplayName)) {
            throw "Unable to determine the display name for Azure subscription '$SubscriptionId'."
        }

        return $subscriptionDisplayName.Trim()
    }

<#
.SYNOPSIS
Defines the New-SubscriptionCostAlertRemoveAnomalyAlertConfig module function.

.DESCRIPTION
Contains the isolated source definition for the New-SubscriptionCostAlertRemoveAnomalyAlertConfig module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: New-SubscriptionCostAlertRemoveAnomalyAlertConfig.ps1
#>
function New-SubscriptionCostAlertRemoveAnomalyAlertConfig {
        # Build the target anomaly-alert configuration from the supplied runtime parameters.
        [CmdletBinding()]
        param()

        # Preserve the explicit action name and subscription identifier for the deletion command.
        return [pscustomobject]@{
            ActionName              = $ActionName
            SubscriptionDisplayName = $null
            SubscriptionId          = $SubscriptionId
        }
    }

<#
.SYNOPSIS
Defines the New-SubscriptionCostAlertRemoveBudgetBudgetConfig module function.

.DESCRIPTION
Contains the isolated source definition for the New-SubscriptionCostAlertRemoveBudgetBudgetConfig module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: New-SubscriptionCostAlertRemoveBudgetBudgetConfig.ps1
#>
function New-SubscriptionCostAlertRemoveBudgetBudgetConfig {
        # Build the target budget configuration from the supplied runtime parameters.
        [CmdletBinding()]
        param()

        # Preserve the explicit budget name and subscription identifier for the deletion command.
        return [pscustomobject]@{
            BudgetName              = $BudgetName
            SubscriptionDisplayName = $null
            SubscriptionId          = $SubscriptionId
        }
    }

<#
.SYNOPSIS
Defines the Remove-SubscriptionCostAlertRemoveAnomalySubscriptionAnomalyAlert module function.

.DESCRIPTION
Contains the isolated source definition for the Remove-SubscriptionCostAlertRemoveAnomalySubscriptionAnomalyAlert module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Remove-SubscriptionCostAlertRemoveAnomalySubscriptionAnomalyAlert.ps1
#>
function Remove-SubscriptionCostAlertRemoveAnomalySubscriptionAnomalyAlert {
        # Delete the specified Cost Management anomaly alert after honoring PowerShell confirmation preferences.
        [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
        param(
            [Parameter(Mandatory)]
            [pscustomobject]$AlertConfig
        )

        # Skip the Azure deletion command when WhatIf or confirmation declines the operation.
        if (-not $PSCmdlet.ShouldProcess(
                "anomaly alert '$($AlertConfig.ActionName)' in subscription '$($AlertConfig.SubscriptionId)'",
                'Delete'
            )) {
            return
        }

        # Build the subscription-scoped REST endpoint and escape the action name for safe URL use.
        $escapedActionName = [Uri]::EscapeDataString($AlertConfig.ActionName)
        $requestUrl = "https://management.azure.com/subscriptions/$($AlertConfig.SubscriptionId)/providers/Microsoft.CostManagement/scheduledActions/$($escapedActionName)?api-version=$($script:SubscriptionCostAlertRemoveAnomalyConfig.CostManagementApiVersion)"

        Write-Host "Deleting anomaly alert '$($AlertConfig.ActionName)' from subscription '$($AlertConfig.SubscriptionId) - $($AlertConfig.SubscriptionDisplayName)'."
        $deleteOutput = az rest `
            --method delete `
            --url $requestUrl `
            --only-show-errors `
            2>&1

        # Treat a missing anomaly alert as an already-completed removal without hiding other Azure errors.
        if ($LASTEXITCODE -ne 0) {
            $deleteMessage = ($deleteOutput | Out-String).Trim()
            if ($deleteMessage -match '(?i)ResourceNotFound|scheduledAction.*(not found|does not exist)|not found.*scheduledAction|\b404\b') {
                Write-Warning "Anomaly alert '$($AlertConfig.ActionName)' was not found in subscription '$($AlertConfig.SubscriptionId)'. No action was taken."
                return
            }

            throw "Azure CLI could not delete anomaly alert '$($AlertConfig.ActionName)' from subscription '$($AlertConfig.SubscriptionId)': $deleteMessage"
        }
    }

<#
.SYNOPSIS
Defines the Remove-SubscriptionCostAlertRemoveBudgetSubscriptionBudget module function.

.DESCRIPTION
Contains the isolated source definition for the Remove-SubscriptionCostAlertRemoveBudgetSubscriptionBudget module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Remove-SubscriptionCostAlertRemoveBudgetSubscriptionBudget.ps1
#>
function Remove-SubscriptionCostAlertRemoveBudgetSubscriptionBudget {
        # Delete the specified Cost Management budget after honoring PowerShell confirmation preferences.
        [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
        param(
            [Parameter(Mandatory)]
            [pscustomobject]$BudgetConfig
        )

        # Skip the Azure deletion command when WhatIf or confirmation declines the operation.
        if (-not $PSCmdlet.ShouldProcess(
                "budget '$($BudgetConfig.BudgetName)' in subscription '$($BudgetConfig.SubscriptionId)'",
                'Delete'
            )) {
            return
        }

        Write-Host "Deleting budget '$($BudgetConfig.BudgetName)' from subscription '$($BudgetConfig.SubscriptionId) - $($BudgetConfig.SubscriptionDisplayName)'."
        $deleteOutput = az consumption budget delete `
            --budget-name $BudgetConfig.BudgetName `
            --only-show-errors `
            2>&1

        # Treat a missing budget as an already-completed removal without hiding other Azure errors.
        if ($LASTEXITCODE -ne 0) {
            $deleteMessage = ($deleteOutput | Out-String).Trim()
            if ($deleteMessage -match '(?i)ResourceNotFound|budget.*(not found|does not exist)|not found.*budget|\b404\b') {
                Write-Warning "Budget '$($BudgetConfig.BudgetName)' was not found in subscription '$($BudgetConfig.SubscriptionId)'. No action was taken."
                return
            }

            throw "Azure CLI could not delete budget '$($BudgetConfig.BudgetName)' from subscription '$($BudgetConfig.SubscriptionId)': $deleteMessage"
        }
    }

<#
.SYNOPSIS
Defines the Restore-SubscriptionCostAlertRemoveAnomalySubscription module function.

.DESCRIPTION
Contains the isolated source definition for the Restore-SubscriptionCostAlertRemoveAnomalySubscription module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Restore-SubscriptionCostAlertRemoveAnomalySubscription.ps1
#>
function Restore-SubscriptionCostAlertRemoveAnomalySubscription {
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
Defines the Restore-SubscriptionCostAlertRemoveBudgetSubscription module function.

.DESCRIPTION
Contains the isolated source definition for the Restore-SubscriptionCostAlertRemoveBudgetSubscription module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Restore-SubscriptionCostAlertRemoveBudgetSubscription.ps1
#>
function Restore-SubscriptionCostAlertRemoveBudgetSubscription {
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
Defines the Set-SubscriptionCostAlertRemoveAnomalyTargetSubscription module function.

.DESCRIPTION
Contains the isolated source definition for the Set-SubscriptionCostAlertRemoveAnomalyTargetSubscription module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Set-SubscriptionCostAlertRemoveAnomalyTargetSubscription.ps1
#>
function Set-SubscriptionCostAlertRemoveAnomalyTargetSubscription {
        # Select the requested subscription when it is available to the current Azure CLI account.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$SubscriptionId
        )

        # Confirm that the target subscription exists and is accessible before changing context.
        $null = az account show `
            --subscription $SubscriptionId `
            --output none `
            2>$null
        if ($LASTEXITCODE -ne 0) {
            Write-Warning "Azure subscription '$SubscriptionId' was not found or is not available to the current account. No anomaly alert was deleted."
            return $false
        }

        $null = az account set --subscription $SubscriptionId 2>$null
        if ($LASTEXITCODE -ne 0) {
            Write-Warning "Azure subscription '$SubscriptionId' could not be selected. No anomaly alert was deleted."
            return $false
        }

        return $true
    }

<#
.SYNOPSIS
Defines the Set-SubscriptionCostAlertRemoveBudgetTargetSubscription module function.

.DESCRIPTION
Contains the isolated source definition for the Set-SubscriptionCostAlertRemoveBudgetTargetSubscription module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Set-SubscriptionCostAlertRemoveBudgetTargetSubscription.ps1
#>
function Set-SubscriptionCostAlertRemoveBudgetTargetSubscription {
        # Select the requested subscription when it is available to the current Azure CLI account.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$SubscriptionId
        )

        # Confirm that the target subscription exists and is accessible before changing context.
        $null = az account show `
            --subscription $SubscriptionId `
            --output none `
            2>$null
        if ($LASTEXITCODE -ne 0) {
            Write-Warning "Azure subscription '$SubscriptionId' was not found or is not available to the current account. No budget was deleted."
            return $false
        }

        $null = az account set --subscription $SubscriptionId 2>$null
        if ($LASTEXITCODE -ne 0) {
            Write-Warning "Azure subscription '$SubscriptionId' could not be selected. No budget was deleted."
            return $false
        }

        return $true
    }

}
