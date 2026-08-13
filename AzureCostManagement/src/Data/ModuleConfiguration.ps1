<#
.SYNOPSIS
Defines script-scoped configuration used by the SubscriptionCostAlert module.

.DESCRIPTION
Contains shared constants used by the public and private module functions.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: ModuleConfiguration.ps1
#>
$script:SubscriptionCostAlertGetConfig = [ordered]@{
    CostManagementApiVersion = '2025-03-01'
    ConsumptionApiVersion    = '2024-08-01'
}
$script:SubscriptionCostAlertSetConfig = [ordered]@{
    CostManagementApiVersion = '2025-03-01'
}
$script:SubscriptionCostAlertNewAnomalyConfig = [ordered]@{
    BicepTemplateFileName = 'subscription-anomaly-alert.bicep'
}
$script:SubscriptionCostAlertNewBudgetConfig = [ordered]@{
    BicepTemplateFileName = 'subscription-budget-alert.bicep'
    AlertConditions       = @(
        [ordered]@{
            AlertType = 'Forecasted'
            Percent   = 100
        }
        [ordered]@{
            AlertType = 'Actual'
            Percent   = 120
        }
    )
}
$script:SubscriptionCostAlertRemoveAnomalyConfig = [ordered]@{
    CostManagementApiVersion = '2025-03-01'
}
$script:SubscriptionCostAlertRemoveBudgetConfig = $null
