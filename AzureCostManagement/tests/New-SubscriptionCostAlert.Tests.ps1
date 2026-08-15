<#
.SYNOPSIS
Tests Budget notification threshold configuration for New-SubscriptionCostAlert.

.DESCRIPTION
Exercises the generated module's private Budget configuration helper without
calling Azure CLI or deploying Azure resources.

.CONTEXT
ALZ lab - FinOps subscription cost alert module tests.

.AUTHOR
Greg Tate

.NOTES
Program: New-SubscriptionCostAlert.Tests.ps1
#>

#region MODULE SETUP
# Load the generated module package used by the deployment script.
$modulePath = Join-Path `
    -Path $PSScriptRoot `
    -ChildPath '..\SubscriptionCostAlert\SubscriptionCostAlert.psd1'
Import-Module -Name $modulePath -Force
#endregion

Describe 'New-SubscriptionCostAlert Budget threshold configuration' {
    It 'exposes ActualPercent and ForecastedPercent as Budget-only parameters' {
        # Inspect the generated command interface consumed by CSV deployment mode.
        $command = Get-Command -Name New-SubscriptionCostAlert
        $actualParameter = $command.Parameters['ActualPercent']
        $forecastParameter = $command.Parameters['ForecastedPercent']

        $actualParameter.Name | Should -Be 'ActualPercent'
        $actualParameter.ParameterSets.Keys | Should -Contain 'Budget'
        $actualParameter.ParameterSets.Keys | Should -Not -Contain 'Anomaly'
        $forecastParameter.Name | Should -Be 'ForecastedPercent'
        $forecastParameter.ParameterSets.Keys | Should -Contain 'Budget'
        $forecastParameter.ParameterSets.Keys | Should -Not -Contain 'Anomaly'
    }

    It 'uses the standard 100 percent forecast threshold when no override is supplied' {
        # Build the Budget deployment configuration with the standard alert-condition defaults.
        $module = Get-Module -Name SubscriptionCostAlert
        $result = & $module {
            . $script:SubscriptionCostAlertNewHelpers
            function Get-SubscriptionCostAlertNewBudgetSubscriptionDisplayName { 'Engineering' }
            New-SubscriptionCostAlertNewBudgetDeploymentConfig `
                -ActualPercent 0 `
                -HasActualPercent $false `
                -ForecastedPercent 0 `
                -HasForecastedPercent $false
        }

        # Verify the default forecast and actual notification thresholds remain intact.
        ($result.AlertCondition | Where-Object AlertType -eq 'Forecasted').Percent | Should -Be 100
        ($result.AlertCondition | Where-Object AlertType -eq 'Actual').Percent | Should -Be 120
    }

    It 'uses supplied thresholds for both budget notification conditions' {
        # Build the Budget deployment configuration with per-invocation threshold overrides.
        $module = Get-Module -Name SubscriptionCostAlert
        $result = & $module {
            . $script:SubscriptionCostAlertNewHelpers
            function Get-SubscriptionCostAlertNewBudgetSubscriptionDisplayName { 'Engineering' }
            New-SubscriptionCostAlertNewBudgetDeploymentConfig `
                -ActualPercent 95 `
                -HasActualPercent $true `
                -ForecastedPercent 85 `
                -HasForecastedPercent $true
        }

        # Confirm both configured conditions use their supplied thresholds.
        ($result.AlertCondition | Where-Object AlertType -eq 'Forecasted').Percent | Should -Be 85
        ($result.AlertCondition | Where-Object AlertType -eq 'Actual').Percent | Should -Be 95
    }
}
