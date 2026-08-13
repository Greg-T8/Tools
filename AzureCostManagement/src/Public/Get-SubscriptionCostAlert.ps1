<#
.SYNOPSIS
Defines the Get-SubscriptionCostAlert module function.

.DESCRIPTION
Contains the isolated source definition for the Get-SubscriptionCostAlert module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Get-SubscriptionCostAlert.ps1
#>
function Get-SubscriptionCostAlert {
    <#
    .SYNOPSIS
    Lists Cost Management scheduled actions and budgets for one or more Azure subscriptions.

    .DESCRIPTION
    Queries one specified subscription, the current tenant, or all visible tenants
    and returns normalized Cost Management alert configuration records.
    #>
    [CmdletBinding(DefaultParameterSetName = 'CurrentTenant')]
    param(
        [switch]$Missing,

        [Parameter(Mandatory, ParameterSetName = 'AllTenants')]
        [switch]$AllTenants,

        [Parameter(Mandatory, ParameterSetName = 'Subscription')]
        [ValidatePattern('^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$')]
        [string]$SubscriptionId
    )

    . $script:SubscriptionCostAlertGetHelpers

        # Verify Azure CLI authentication before querying the requested subscription scope.
        Confirm-SubscriptionCostAlertGetInventoryPrerequisite

        # Resolve either the explicitly requested subscription or the selected discovery scope.
        $subscriptions = if ($PSCmdlet.ParameterSetName -eq 'Subscription') {
            @(Get-SubscriptionCostAlertGetTargetAzureSubscription -SubscriptionId $SubscriptionId)
        }
        else {
            @(Get-SubscriptionCostAlertGetAzureSubscription -AllTenants:$AllTenants)
        }

        # Collect and emit the requested alert configuration rows for every accessible Azure CLI subscription.
        foreach ($subscription in $subscriptions) {
            if ($Missing) {
                Get-SubscriptionCostAlertGetSubscriptionMissingCostAlertRule -Subscription $subscription
            }
            else {
                Get-SubscriptionCostAlertGetSubscriptionCostAlertRule -Subscription $subscription
            }
        }
}
