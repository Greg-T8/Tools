<#
# -------------------------------------------------------------------------
# Program: Remove-AllSubscriptionCostAlerts.ps1
# Description: Remove standard Cost Management alerts from configured Azure subscriptions.
# Context: ALZ lab - FinOps cross-subscription cost alert cleanup.
# Author: Greg Tate
# -------------------------------------------------------------------------
.SYNOPSIS
Removes standard Cost Management alerts from configured Azure subscriptions.

.DESCRIPTION
Displays the configured budget and anomaly-alert deletion targets, requests one
high-impact confirmation, and invokes the SubscriptionCostAlert module for each
single-subscription removal. The workflow supports -WhatIf, continues after individual failures,
and restores the Azure CLI subscription that was active before cleanup.

.CONTEXT
ALZ lab - FinOps cross-subscription cost alert cleanup.

.AUTHOR
Greg Tate

.NOTES
Program: Remove-AllSubscriptionCostAlerts.ps1
#>

[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
param()

#region CONFIGURATION
# Define the standard alert names, built module, and explicit subscription allowlist.
$ScriptConfig = [ordered]@{
    AnomalyActionName             = 'SubscriptionAnomalyAlert'
    ModuleManifestRelativePath    = 'Output\SubscriptionCostAlert\SubscriptionCostAlert.psd1'
    Subscription                  = @(
        [pscustomobject][ordered]@{
            DisplayName    = 'tatelab-msdn'
            SubscriptionId = 'e091f6e7-031a-4924-97bb-8c983ca5d21a'
        }
        [pscustomobject][ordered]@{
            DisplayName    = 'tatelab-security'
            SubscriptionId = 'e6ad7655-b3ba-4324-8361-fcfdc59973a5'
        }
        [pscustomobject][ordered]@{
            DisplayName    = 'tatelab-connectivity'
            SubscriptionId = 'c6da1b37-07de-49ef-97fa-ecbc6a4f5bab'
        }
        [pscustomobject][ordered]@{
            DisplayName    = 'tatelab-management'
            SubscriptionId = 'f8799ff0-8660-4355-b2dd-841f094d2a40'
        }
        [pscustomobject][ordered]@{
            DisplayName    = 'tatelab-identity'
            SubscriptionId = '570c6778-b93f-4af6-87c3-34e7b61e2825'
        }
    )
}
#endregion

#region MAIN
# Run the configured cross-subscription cost-alert cleanup workflow.
$Main = {
    . $Helpers

    # Validate prerequisites and import the singular module removal command.
    Confirm-RemovalPrerequisite
    Import-SubscriptionCostAlertModule
    $removalConfig = Get-RemovalConfig

    # Present, confirm, and process the bounded cleanup operation.
    Invoke-StandardCostAlertRemoval -RemovalConfig $removalConfig
}
#endregion

#region HELPERS
# Define functions for validation, cleanup planning, module invocation, and reporting.
$Helpers = {
    function Confirm-CommandAvailability {
        # Ensure that a required command is installed before cleanup starts.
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

    function Confirm-RemovalPrerequisite {
        # Verify that Azure CLI is installed and the current session is authenticated.
        [CmdletBinding()]
        param()

        # Confirm that Azure CLI can be called from the current PowerShell session.
        Confirm-CommandAvailability `
            -CommandName 'az' `
            -FailureMessage 'Azure CLI is required. Install it and re-run this script.'

        # Confirm that Azure CLI has an authenticated account and active subscription.
        $null = az account show --output none 2>$null
        if ($LASTEXITCODE -ne 0) {
            throw "Azure CLI is not logged in. Run 'az login' or select the required profile and re-run this script."
        }
    }

    function Get-RemovalConfig {
        # Resolve the configured alert-removal targets.
        [CmdletBinding()]
        param()

        # Return the configured targets used by the module removal command.
        return [pscustomobject][ordered]@{
            AnomalyActionName = $ScriptConfig.AnomalyActionName
            Subscription      = @($ScriptConfig.Subscription)
        }
    }

    function Import-SubscriptionCostAlertModule {
        # Import the built module that owns the singular alert removal command.
        [CmdletBinding()]
        param()

        # Resolve the module manifest relative to this bulk cleanup script.
        $manifestPath = Join-Path `
            -Path $PSScriptRoot `
            -ChildPath $ScriptConfig.ModuleManifestRelativePath
        if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) {
            throw "Built module manifest '$manifestPath' was not found. Run Build-SubscriptionCostAlert.ps1 first."
        }

        Import-Module -Name $manifestPath -Force -ErrorAction Stop
    }

    function Get-CurrentSubscriptionId {
        # Retrieve the active Azure CLI subscription for defensive restoration after cleanup.
        [CmdletBinding()]
        param()

        # Query the caller's current subscription without changing Azure CLI state.
        $currentSubscriptionId = az account show --query id --output tsv 2>$null

        # Allow cleanup to continue when Azure CLI has no subscription to restore.
        if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($currentSubscriptionId)) {
            return $null
        }

        # Normalize the Azure CLI text response before retaining the identifier.
        return $currentSubscriptionId.Trim()
    }

    function Restore-Subscription {
        # Restore the Azure CLI subscription that was active before bulk cleanup.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$SubscriptionId
        )

        # Avoid changing Azure CLI state when the original subscription is still active.
        $activeSubscriptionId = az account show --query id --output tsv 2>$null
        if (
            $LASTEXITCODE -eq 0 -and
            -not [string]::IsNullOrWhiteSpace($activeSubscriptionId) -and
            $activeSubscriptionId.Trim() -eq $SubscriptionId
        ) {
            return
        }

        # Attempt restoration without replacing the cleanup results with a context error.
        $null = az account set --subscription $SubscriptionId 2>$null
        if ($LASTEXITCODE -ne 0) {
            Write-Warning "Unable to restore Azure CLI subscription '$SubscriptionId'."
        }
    }

    function Get-RemovalTarget {
        # Build the exact budget and anomaly-alert deletion targets for every subscription.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [pscustomobject]$RemovalConfig
        )

        # Emit two bounded targets for each explicitly configured subscription.
        foreach ($subscription in $RemovalConfig.Subscription) {
            Write-Output ([pscustomobject][ordered]@{
                    SubscriptionName = $subscription.DisplayName
                    SubscriptionId   = $subscription.SubscriptionId
                    RuleType         = 'BudgetAlert'
                    ResourceName     = $subscription.DisplayName
                })
            Write-Output ([pscustomobject][ordered]@{
                    SubscriptionName = $subscription.DisplayName
                    SubscriptionId   = $subscription.SubscriptionId
                    RuleType         = 'AnomalyAlert'
                    ResourceName     = $RemovalConfig.AnomalyActionName
                })
        }
    }

    function Show-RemovalPlan {
        # Display every exact resource target before requesting batch confirmation.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [object[]]$RemovalTarget
        )

        # Render the bounded deletion plan as host output rather than pipeline results.
        Write-Host 'The following Cost Management alerts are targeted for deletion:'
        $RemovalTarget |
            Format-Table `
                -Property SubscriptionName, SubscriptionId, RuleType, ResourceName `
                -AutoSize |
            Out-Host
    }

    function Confirm-RemovalPlan {
        # Request one high-impact confirmation for the complete bounded cleanup plan.
        [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
        param(
            [Parameter(Mandatory)]
            [int]$ResourceCount,

            [Parameter(Mandatory)]
            [int]$SubscriptionCount
        )

        # Return the user's decision while allowing PowerShell to handle WhatIf and Confirm.
        return $PSCmdlet.ShouldProcess(
            "$ResourceCount standard Cost Management alerts across $SubscriptionCount configured Azure subscriptions",
            'Delete'
        )
    }

    function ConvertTo-RemovalResult {
        # Create a consistent pipeline object for one removal target.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [pscustomobject]$RemovalTarget,

            [Parameter(Mandatory)]
            [ValidateSet('Previewed', 'Succeeded', 'Failed', 'Cancelled')]
            [string]$Status,

            [AllowEmptyString()]
            [string]$ErrorMessage = ''
        )

        # Return target identity, outcome, and any captured error details.
        return [pscustomobject][ordered]@{
            SubscriptionName = $RemovalTarget.SubscriptionName
            SubscriptionId   = $RemovalTarget.SubscriptionId
            RuleType         = $RemovalTarget.RuleType
            ResourceName     = $RemovalTarget.ResourceName
            Status           = $Status
            Error            = $ErrorMessage
        }
    }

    function Invoke-ChildRemoval {
        # Invoke the matching module removal command and capture its outcome.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [pscustomobject]$RemovalTarget,

            [Parameter(Mandatory)]
            [pscustomobject]$RemovalConfig
        )

        # Supply common module parameters after the parent batch confirmation succeeds.
        $childParameter = @{
            Confirm        = $false
            ErrorAction    = 'Stop'
            SubscriptionId = $RemovalTarget.SubscriptionId
            WhatIf         = $false
        }

        # Select the module parameter set and resource-name parameter for this rule type.
        if ($RemovalTarget.RuleType -eq 'BudgetAlert') {
            $childParameter.AlertType = 'Budget'
            $childParameter.BudgetName = $RemovalTarget.ResourceName
        }
        else {
            $childParameter.AlertType = 'Anomaly'
            $childParameter.ActionName = $RemovalTarget.ResourceName
        }

        # Isolate each child operation so later alert targets remain independent.
        try {
            # Preserve module host and warning output without mixing it with result objects.
            & (Get-Command -Name 'SubscriptionCostAlert\Remove-SubscriptionCostAlert') @childParameter | Out-Host

            # Report a completed or already-absent alert as a successful cleanup result.
            return ConvertTo-RemovalResult `
                -RemovalTarget $RemovalTarget `
                -Status 'Succeeded'
        }
        catch {
            # Record the failure and allow later alert targets to continue processing.
            return ConvertTo-RemovalResult `
                -RemovalTarget $RemovalTarget `
                -Status 'Failed' `
                -ErrorMessage $_.Exception.Message
        }
    }

    function Invoke-StandardCostAlertRemoval {
        # Preview, confirm, and execute the configured alert-removal plan.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [pscustomobject]$RemovalConfig
        )

        # Build and display the ten exact resource targets before confirmation.
        $removalTarget = @(Get-RemovalTarget -RemovalConfig $RemovalConfig)
        Show-RemovalPlan -RemovalTarget $removalTarget

        # Request one confirmation for the complete configured cleanup operation.
        $removalApproved = Confirm-RemovalPlan `
            -ResourceCount $removalTarget.Count `
            -SubscriptionCount $RemovalConfig.Subscription.Count

        # Return one non-mutating result per target when previewed or declined.
        if (-not $removalApproved) {
            $status = if ($WhatIfPreference) { 'Previewed' } else { 'Cancelled' }
            foreach ($target in $removalTarget) {
                Write-Output (ConvertTo-RemovalResult `
                    -RemovalTarget $target `
                    -Status $status)
            }
            return
        }

        # Preserve the caller's Azure CLI context across all child operations.
        $originalSubscriptionId = Get-CurrentSubscriptionId

        # Guarantee final context restoration around the complete removal loop.
        try {
            # Process every alert independently so one failure does not stop cleanup.
            foreach ($target in $removalTarget) {
                Write-Output (Invoke-ChildRemoval `
                    -RemovalTarget $target `
                    -RemovalConfig $RemovalConfig)
            }
        }
        finally {
            # Defensively restore the original context even if a child exits unexpectedly.
            if (-not [string]::IsNullOrWhiteSpace($originalSubscriptionId)) {
                Restore-Subscription -SubscriptionId $originalSubscriptionId
            }
        }
    }
}
#endregion

#region EXECUTION
# Run the workflow from the script directory and restore the caller's working directory.
try {
    Push-Location -Path $PSScriptRoot
    & $Main
}
finally {
    Pop-Location
}
#endregion
