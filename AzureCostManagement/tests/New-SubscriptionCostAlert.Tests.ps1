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
        $command.Parameters['BudgetName'].ParameterSets.Keys | Should -Contain 'Budget'
        $command.Parameters['BudgetName'].ParameterSets.Keys | Should -Not -Contain 'Anomaly'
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

    It 'uses a supplied budget name and derives the default when omitted' {
        # Build configurations for both explicit and default budget naming paths.
        $module = Get-Module -Name SubscriptionCostAlert
        $namedResult = & $module {
            . $script:SubscriptionCostAlertNewHelpers
            function Get-SubscriptionCostAlertNewBudgetSubscriptionDisplayName { 'Engineering' }
            New-SubscriptionCostAlertNewBudgetDeploymentConfig `
                -BudgetName 'engineering-monthly-budget' `
                -HasActualPercent $false `
                -HasForecastedPercent $false
        }
        $defaultResult = & $module {
            . $script:SubscriptionCostAlertNewHelpers
            function Get-SubscriptionCostAlertNewBudgetSubscriptionDisplayName { 'Engineering' }
            New-SubscriptionCostAlertNewBudgetDeploymentConfig `
                -HasActualPercent $false `
                -HasForecastedPercent $false
        }

        # Confirm the explicit name wins and the blank name retains the subscription-derived default.
        $namedResult.BudgetName | Should -Be 'engineering-monthly-budget'
        $defaultResult.BudgetName | Should -Be 'Engineering'
    }

    It 'builds multiple Actual and Forecasted notification conditions' {
        # Build one budget configuration with two thresholds in each notification family.
        $module = Get-Module -Name SubscriptionCostAlert
        $result = & $module {
            . $script:SubscriptionCostAlertNewHelpers
            function Get-SubscriptionCostAlertNewBudgetSubscriptionDisplayName { 'Engineering' }
            New-SubscriptionCostAlertNewBudgetDeploymentConfig `
                -ActualPercent @(80, 120) `
                -HasActualPercent $true `
                -ForecastedPercent @(90, 110) `
                -HasForecastedPercent $true
        }

        # Confirm the deployment payload contains every requested condition exactly once.
        @($result.AlertCondition | Where-Object AlertType -eq 'Actual' | Select-Object -ExpandProperty Percent) | Should -Be @(80, 120)
        @($result.AlertCondition | Where-Object AlertType -eq 'Forecasted' | Select-Object -ExpandProperty Percent) | Should -Be @(90, 110)
    }

    It 'rejects more than five notifications of one threshold type' {
        # Supply six Actual conditions to verify the Azure Cost Management limit is enforced locally.
        $module = Get-Module -Name SubscriptionCostAlert
        {
            & $module {
                . $script:SubscriptionCostAlertNewHelpers
                Get-SubscriptionCostAlertNewBudgetBudgetAlertCondition -AlertCondition @(
                    1..6 | ForEach-Object {
                        [pscustomobject]@{
                            AlertType = 'Actual'
                            Percent   = $_ * 10
                        }
                    }
                )
            }
        } | Should -Throw '*at most five Actual notifications*'
    }
}
