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
    Updates recipients on subscription alerts and configuration on budget alerts.

    .DESCRIPTION
    Replaces, adds, or removes recipients on the selected alert type. For a
    Budget alert, it can also update the amount, Actual and Forecasted
    thresholds, and disable either notification condition.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory)]
        [ValidatePattern('^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$')]
        [string]$SubscriptionId,

        [Parameter(
            HelpMessage = 'Replacement addresses, or @{ Add = "address"; Remove = "address" }. SMTP: prefixes are accepted and removed before Azure is called.'
        )]
        [ValidateNotNull()]
        [object]$EmailRecipient,

        [ValidateSet('All', 'Anomaly', 'Budget')]
        [string]$AlertType = 'All',

        [ValidateNotNullOrEmpty()]
        [string]$ActionName = 'SubscriptionAnomalyAlert',

        [AllowEmptyString()]
        [string]$BudgetName = '',

        [ValidateRange(1, [int]::MaxValue)]
        [int]$BudgetAmount,

        [ValidateRange(1, [int]::MaxValue)]
        [int]$ActualPercent,

        [ValidateRange(1, [int]::MaxValue)]
        [int]$ForecastedPercent,

        [switch]$DisableActual,

        [switch]$DisableForecasted
    )

    # Load this operation's private helpers once per module session.
    if (-not (Get-Command `
            -Name 'Confirm-SubscriptionCostAlertSetUpdatePrerequisite' `
            -CommandType Function `
            -ErrorAction SilentlyContinue)) {
        . $script:SubscriptionCostAlertSetHelpers
    }

    # Identify optional recipient and budget-setting requests before selecting alert targets.
    $hasEmailRecipient = $PSBoundParameters.ContainsKey('EmailRecipient')
    $hasBudgetSetting = (
        $PSBoundParameters.ContainsKey('BudgetAmount') -or
        $PSBoundParameters.ContainsKey('ActualPercent') -or
        $PSBoundParameters.ContainsKey('ForecastedPercent') -or
        $DisableActual.IsPresent -or
        $DisableForecasted.IsPresent
    )
    if (-not $hasEmailRecipient -and -not $hasBudgetSetting) {
        throw 'Specify EmailRecipient or at least one budget setting to update.'
    }
    if ($hasBudgetSetting -and $AlertType -ne 'Budget') {
        throw 'BudgetAmount, ActualPercent, ForecastedPercent, DisableActual, and DisableForecasted require AlertType Budget.'
    }

    # Validate local prerequisites and construct only the requested update operations.
    Confirm-SubscriptionCostAlertSetUpdatePrerequisite
    $recipientChange = if ($hasEmailRecipient) {
        New-SubscriptionCostAlertSetRecipientChange -EmailRecipient $EmailRecipient
    }
    else {
        $null
    }
    $budgetChange = New-SubscriptionCostAlertSetBudgetChange `
        -HasBudgetAmount ($PSBoundParameters.ContainsKey('BudgetAmount')) `
        -BudgetAmount $BudgetAmount `
        -HasActualPercent ($PSBoundParameters.ContainsKey('ActualPercent')) `
        -ActualPercent $ActualPercent `
        -HasForecastedPercent ($PSBoundParameters.ContainsKey('ForecastedPercent')) `
        -ForecastedPercent $ForecastedPercent `
        -DisableActual $DisableActual.IsPresent `
        -DisableForecasted $DisableForecasted.IsPresent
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

        # Apply the requested recipient and configuration operations to the selected budget alert.
        if ($AlertType -in @('All', 'Budget')) {
            Set-SubscriptionCostAlertSetBudgetAlert `
                -Budget $budgetAlert `
                -BudgetChange $budgetChange `
                -CommandContext $PSCmdlet `
                -AlertName $alertConfig.BudgetName `
                -RecipientChange $recipientChange `
                -Url $alertConfig.BudgetAlertUrl
        }
}
