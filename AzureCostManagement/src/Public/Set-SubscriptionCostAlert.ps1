<#
.SYNOPSIS
Defines the Set-SubscriptionCostAlert module function.

.DESCRIPTION
Contains the isolated source definition for the Set-SubscriptionCostAlert module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Set-SubscriptionCostAlert.ps1
#>
function Set-SubscriptionCostAlert {
    <#
    .SYNOPSIS
    Updates email recipients on subscription anomaly or budget alerts.

    .DESCRIPTION
    Replaces, adds, or removes recipients on the selected alert type while
    preserving schedules, thresholds, amounts, filters, and notification owner.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory)]
        [ValidatePattern('^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$')]
        [string]$SubscriptionId,

        [Parameter(
            Mandatory,
            HelpMessage = 'Replacement addresses, or @{ Add = "address"; Remove = "address" }. SMTP: prefixes are accepted and removed before Azure is called.'
        )]
        [ValidateNotNull()]
        [object]$EmailRecipient,

        [ValidateSet('All', 'Anomaly', 'Budget')]
        [string]$AlertType = 'All',

        [ValidateNotNullOrEmpty()]
        [string]$ActionName = 'SubscriptionAnomalyAlert',

        [AllowEmptyString()]
        [string]$BudgetName = ''
    )

    . $script:SubscriptionCostAlertSetHelpers

        # Validate local prerequisites and parse the requested replacement or delta operation.
        Confirm-SubscriptionCostAlertSetUpdatePrerequisite
        $recipientChange = New-SubscriptionCostAlertSetRecipientChange -EmailRecipient $EmailRecipient
        $alertConfig = New-SubscriptionCostAlertSetAlertConfig

        # Read and validate the selected anomaly target before applying any changes.
        if ($AlertType -in @('All', 'Anomaly')) {
            $anomalyAlert = Get-SubscriptionCostAlertSetCostManagementResource `
                -ResourceType 'AnomalyAlert' `
                -Url $alertConfig.AnomalyAlertUrl
            Confirm-SubscriptionCostAlertSetAnomalyAlertResource -AnomalyAlert $anomalyAlert
        }

        # Read the budget independently so budget-only updates do not require an anomaly rule.
        if ($AlertType -in @('All', 'Budget')) {
            $budgetAlert = Get-SubscriptionCostAlertSetCostManagementResource `
                -ResourceType 'BudgetAlert' `
                -Url $alertConfig.BudgetAlertUrl
            Confirm-SubscriptionCostAlertSetBudgetAlertResource -BudgetAlert $budgetAlert
        }

        # Apply the requested recipient operation to the selected anomaly alert.
        if ($AlertType -in @('All', 'Anomaly')) {
            Set-SubscriptionCostAlertSetAlertRecipient `
                -Alert $anomalyAlert `
                -AlertName $alertConfig.ActionName `
                -AlertType 'AnomalyAlert' `
                -CommandContext $PSCmdlet `
                -RecipientChange $recipientChange `
                -Url $alertConfig.AnomalyAlertUrl
        }

        # Apply the requested recipient operation to the selected budget alert.
        if ($AlertType -in @('All', 'Budget')) {
            Set-SubscriptionCostAlertSetAlertRecipient `
                -Alert $budgetAlert `
                -AlertName $alertConfig.BudgetName `
                -AlertType 'BudgetAlert' `
                -CommandContext $PSCmdlet `
                -RecipientChange $recipientChange `
                -Url $alertConfig.BudgetAlertUrl
        }
}
