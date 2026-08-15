<#
.SYNOPSIS
Defines the New-SubscriptionCostAlert module function.

.DESCRIPTION
Contains the isolated source definition for the New-SubscriptionCostAlert module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: New-SubscriptionCostAlert.ps1
#>
function New-SubscriptionCostAlert {
    <#
    .SYNOPSIS
    Deploys or previews one subscription Cost Management alert by type.

    .DESCRIPTION
    Creates either a Budget or Anomaly alert while enforcing mutually exclusive
    type-specific parameters. BudgetAmount is required for Budget alerts. An
    optional Budget-only ActualPercent and ForecastedPercent values override
    the standard actual-spend and forecast notification thresholds. The anomaly
    notification owner defaults to the first EmailRecipient value.
    #>
    [CmdletBinding(DefaultParameterSetName = 'Anomaly', SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory)]
        [ValidatePattern('^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$')]
        [string]$SubscriptionId,

        [Parameter(Mandatory)]
        [ValidateSet('Anomaly', 'Budget')]
        [string]$AlertType,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string[]]$EmailRecipient,

        [Parameter(ParameterSetName = 'Budget')]
        [ValidateRange(1, [int]::MaxValue)]
        [int]$BudgetAmount,

        [Parameter(ParameterSetName = 'Budget')]
        [ValidateRange(1, [int]::MaxValue)]
        [int]$ActualPercent,

        [Parameter(ParameterSetName = 'Budget')]
        [ValidateRange(1, [int]::MaxValue)]
        [int]$ForecastedPercent,

        [Parameter(ParameterSetName = 'Anomaly')]
        [AllowEmptyString()]
        [string]$NotificationEmail = '',

        [Parameter(ParameterSetName = 'Anomaly')]
        [ValidateNotNullOrEmpty()]
        [string]$ActionName = 'SubscriptionAnomalyAlert',

        [Parameter(ParameterSetName = 'Anomaly')]
        [AllowEmptyString()]
        [string]$EmailMessage = '',

        [Parameter(ParameterSetName = 'Anomaly')]
        [ValidatePattern('^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}Z$')]
        [string]$ScheduleEndDate = ([DateTime]::UtcNow.AddYears(5).AddDays(-1).ToString("yyyy-MM-ddTHH:mm'Z'")),

        [ValidateNotNullOrEmpty()]
        [string]$Location = 'centralus'
    )

    . $script:SubscriptionCostAlertNewHelpers

    # Enforce the AlertType contract before invoking either specialized private workflow.
    if ($AlertType -eq 'Budget') {
        if (-not $PSBoundParameters.ContainsKey('BudgetAmount')) {
            throw 'BudgetAmount is required when AlertType is Budget.'
        }
        if ($PSCmdlet.ParameterSetName -ne 'Budget') {
            throw 'Budget alert requests cannot include anomaly-only parameters.'
        }

        $DeploymentName = 'finops-budget-alert'
            # Validate runtime prerequisites and recipient values before building deployment inputs.
            Confirm-SubscriptionCostAlertNewBudgetDeploymentPrerequisite
            Confirm-SubscriptionCostAlertNewBudgetEmailRecipient -EmailRecipient $EmailRecipient
            $deploymentConfig = New-SubscriptionCostAlertNewBudgetDeploymentConfig `
                -ActualPercent $ActualPercent `
                -HasActualPercent ($PSBoundParameters.ContainsKey('ActualPercent')) `
                -ForecastedPercent $ForecastedPercent `
                -HasForecastedPercent ($PSBoundParameters.ContainsKey('ForecastedPercent'))

            # Preserve the caller's Azure CLI subscription while targeting the requested subscription.
            $originalSubscriptionId = Get-SubscriptionCostAlertNewBudgetCurrentSubscriptionId

            try {
                Set-SubscriptionCostAlertNewBudgetTargetSubscription -SubscriptionId $deploymentConfig.SubscriptionId
                Invoke-SubscriptionCostAlertNewBudgetSubscriptionDeployment -DeploymentConfig $deploymentConfig
            }
            finally {
                Restore-SubscriptionCostAlertNewBudgetSubscription -SubscriptionId $originalSubscriptionId
            }
        return
    }

    # Reject budget-only options and prepare anomaly defaults.
    if ($PSBoundParameters.ContainsKey('BudgetAmount') -or
        $PSBoundParameters.ContainsKey('ActualPercent') -or
        $PSBoundParameters.ContainsKey('ForecastedPercent') -or
        $PSCmdlet.ParameterSetName -eq 'Budget') {
        throw 'BudgetAmount, ActualPercent, and ForecastedPercent are valid only when AlertType is Budget.'
    }
    if ([string]::IsNullOrWhiteSpace($NotificationEmail)) {
        $NotificationEmail = $EmailRecipient[0]
    }
    $DeploymentName = 'finops-anomaly-alert'
            # Validate runtime prerequisites and service constraints before building deployment inputs.
            Confirm-SubscriptionCostAlertNewAnomalyDeploymentPrerequisite
            Confirm-SubscriptionCostAlertNewAnomalyEmailRecipient -EmailRecipient $EmailRecipient
            Confirm-SubscriptionCostAlertNewAnomalyScheduleEndDate -ScheduleEndDate $ScheduleEndDate
            $deploymentConfig = New-SubscriptionCostAlertNewAnomalyDeploymentConfig

            # Preserve the caller's Azure CLI subscription while targeting the requested subscription.
            $originalSubscriptionId = Get-SubscriptionCostAlertNewAnomalyCurrentSubscriptionId

            try {
                Set-SubscriptionCostAlertNewAnomalyTargetSubscription -SubscriptionId $deploymentConfig.SubscriptionId
                Invoke-SubscriptionCostAlertNewAnomalySubscriptionDeployment -DeploymentConfig $deploymentConfig
            }
            finally {
                Restore-SubscriptionCostAlertNewAnomalySubscription -SubscriptionId $originalSubscriptionId
            }
}
