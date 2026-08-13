<#
.SYNOPSIS
Defines the Remove-SubscriptionCostAlert module function.

.DESCRIPTION
Contains the isolated source definition for the Remove-SubscriptionCostAlert module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Remove-SubscriptionCostAlert.ps1
#>
function Remove-SubscriptionCostAlert {
    <#
    .SYNOPSIS
    Removes or previews removal of one subscription Cost Management alert by type.

    .DESCRIPTION
    Removes either a Budget or Anomaly alert through mutually exclusive resource
    name parameters and preserves the specialized commands' idempotent behavior.
    #>
    [CmdletBinding(DefaultParameterSetName = 'Anomaly', SupportsShouldProcess = $true, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory)]
        [ValidatePattern('^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$')]
        [string]$SubscriptionId,

        [Parameter(Mandatory)]
        [ValidateSet('Anomaly', 'Budget')]
        [string]$AlertType,

        [Parameter(ParameterSetName = 'Budget')]
        [ValidateNotNullOrEmpty()]
        [ValidateLength(1, 63)]
        [string]$BudgetName,

        [Parameter(ParameterSetName = 'Anomaly')]
        [ValidateNotNullOrEmpty()]
        [string]$ActionName
    )

    . $script:SubscriptionCostAlertRemoveHelpers

    # Enforce the type-specific resource name before invoking a private removal workflow.
    if ($AlertType -eq 'Budget') {
        if (-not $PSBoundParameters.ContainsKey('BudgetName')) {
            throw 'BudgetName is required when AlertType is Budget.'
        }
        if ($PSCmdlet.ParameterSetName -ne 'Budget') {
            throw 'Budget alert removal cannot include anomaly-only parameters.'
        }

            # Validate Azure CLI access and assemble the requested budget details.
            Confirm-SubscriptionCostAlertRemoveBudgetRemovalPrerequisite
            $budgetConfig = New-SubscriptionCostAlertRemoveBudgetBudgetConfig

            # Preserve the caller's Azure CLI subscription while targeting the requested subscription.
            $originalSubscriptionId = Get-SubscriptionCostAlertRemoveBudgetCurrentSubscriptionId

            # Stop without error when the requested subscription is unavailable to the current account.
            if (-not (Set-SubscriptionCostAlertRemoveBudgetTargetSubscription -SubscriptionId $budgetConfig.SubscriptionId)) {
                return
            }

            # Retrieve the target subscription display name for clear deletion output.
            $budgetConfig.SubscriptionDisplayName = Get-SubscriptionCostAlertRemoveBudgetSubscriptionDisplayName `
                -SubscriptionId $budgetConfig.SubscriptionId

            try {
                Remove-SubscriptionCostAlertRemoveBudgetSubscriptionBudget -BudgetConfig $budgetConfig
            }
            finally {
                # Restore the original context only when Azure CLI had an active subscription.
                if (-not [string]::IsNullOrWhiteSpace($originalSubscriptionId)) {
                    Restore-SubscriptionCostAlertRemoveBudgetSubscription -SubscriptionId $originalSubscriptionId
                }
            }
        return
    }

    # Require ActionName and reject the Budget parameter set for anomaly removal.
    if (-not $PSBoundParameters.ContainsKey('ActionName')) {
        throw 'ActionName is required when AlertType is Anomaly.'
    }
    if ($PSCmdlet.ParameterSetName -ne 'Anomaly') {
        throw 'Anomaly alert removal cannot include budget-only parameters.'
    }

            # Validate Azure CLI access and assemble the requested anomaly-alert details.
            Confirm-SubscriptionCostAlertRemoveAnomalyRemovalPrerequisite
            $alertConfig = New-SubscriptionCostAlertRemoveAnomalyAlertConfig

            # Preserve the caller's Azure CLI subscription while targeting the requested subscription.
            $originalSubscriptionId = Get-SubscriptionCostAlertRemoveAnomalyCurrentSubscriptionId

            # Stop without error when the requested subscription is unavailable to the current account.
            if (-not (Set-SubscriptionCostAlertRemoveAnomalyTargetSubscription -SubscriptionId $alertConfig.SubscriptionId)) {
                return
            }

            # Retrieve the target subscription display name for clear deletion output.
            $alertConfig.SubscriptionDisplayName = Get-SubscriptionCostAlertRemoveAnomalySubscriptionDisplayName `
                -SubscriptionId $alertConfig.SubscriptionId

            try {
                Remove-SubscriptionCostAlertRemoveAnomalySubscriptionAnomalyAlert -AlertConfig $alertConfig
            }
            finally {
                # Restore the original context only when Azure CLI had an active subscription.
                if (-not [string]::IsNullOrWhiteSpace($originalSubscriptionId)) {
                    Restore-SubscriptionCostAlertRemoveAnomalySubscription -SubscriptionId $originalSubscriptionId
                }
            }
}
