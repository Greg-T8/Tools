<#
.SYNOPSIS
Tests budget configuration updates in Set-SubscriptionCostAlert.

.DESCRIPTION
Uses mocked Cost Management resource reads and writes to verify budget update
behavior without making Azure CLI calls.

.CONTEXT
ALZ lab - FinOps subscription cost alert module tests.

.AUTHOR
Greg Tate

.NOTES
Program: Set-SubscriptionCostAlert.Tests.ps1
#>

# Load the built module so tests exercise the same package consumed by users.
$modulePath = Join-Path `
    -Path $PSScriptRoot `
    -ChildPath '..\SubscriptionCostAlert\SubscriptionCostAlert.psd1'
Import-Module -Name $modulePath -Force

# Hold mocked module state in a type visible to both test and module scopes.
class SubscriptionCostAlertTestState {
    static [object]$Budget
    static [object]$LastBody
    static [string]$SubscriptionId = '00000000-0000-0000-0000-000000000000'
}

Describe 'Set-SubscriptionCostAlert budget configuration' {
    BeforeEach {
        # Start every test with a standard two-condition Cost Management budget.
        [SubscriptionCostAlertTestState]::Budget = [pscustomobject]@{
            eTag       = 'test-etag'
            properties = [pscustomobject]@{
                amount        = 1000
                category      = 'Cost'
                notifications = [pscustomobject]@{
                    ForecastedAt100Percent = [pscustomobject]@{
                        contactEmails = @('finops@contoso.com')
                        enabled       = $true
                        locale        = 'en-us'
                        operator      = 'GreaterThanOrEqualTo'
                        threshold     = 100
                        thresholdType = 'Forecasted'
                    }
                    ActualAt120Percent = [pscustomobject]@{
                        contactEmails = @('finops@contoso.com')
                        enabled       = $true
                        locale        = 'en-us'
                        operator      = 'GreaterThan'
                        threshold     = 120
                        thresholdType = 'Actual'
                    }
                }
                timeGrain     = 'Monthly'
                timePeriod    = [pscustomobject]@{
                    startDate = '2026-08-01T00:00:00Z'
                }
            }
        }
        [SubscriptionCostAlertTestState]::LastBody = $null

        InModuleScope SubscriptionCostAlert {
            # Make private helpers available before mocking the module's Azure boundary.
            . $script:SubscriptionCostAlertSetHelpers

            # Isolate tests from Azure CLI authentication and return the current test budget.
            Mock Confirm-SubscriptionCostAlertSetUpdatePrerequisite {}
            Mock Get-SubscriptionCostAlertSetCostManagementResource {
                [SubscriptionCostAlertTestState]::Budget
            }
            Mock Invoke-SubscriptionCostAlertSetCostManagementResourceUpdate {
                param($Body)
                [SubscriptionCostAlertTestState]::LastBody = $Body
            }
        }
    }

    It 'updates amount and both percentages while disabling Actual' {
        # Apply a complete budget configuration update without changing recipients.
        $result = Set-SubscriptionCostAlert `
            -SubscriptionId ([SubscriptionCostAlertTestState]::SubscriptionId) `
            -AlertType Budget `
            -BudgetName 'engineering-budget' `
            -BudgetAmount 2000 `
            -ActualPercent 90 `
            -ForecastedPercent 80 `
            -DisableActual `
            -Confirm:$false

        # Verify the projected budget body and returned desired state.
        [SubscriptionCostAlertTestState]::LastBody.properties.amount | Should -Be 2000
        [SubscriptionCostAlertTestState]::LastBody.properties.notifications.ActualAt120Percent.threshold | Should -Be 90
        [SubscriptionCostAlertTestState]::LastBody.properties.notifications.ActualAt120Percent.enabled | Should -BeFalse
        [SubscriptionCostAlertTestState]::LastBody.properties.notifications.ForecastedAt100Percent.threshold | Should -Be 80
        [SubscriptionCostAlertTestState]::LastBody.properties.notifications.ForecastedAt100Percent.enabled | Should -BeTrue
        $result.Status | Should -Be 'Updated'
        $result.ActualEnabled | Should -BeFalse
        $result.ForecastedPercent | Should -Be 80
    }

    It 'creates a missing Forecasted notification from existing recipients' {
        # Remove Forecasted to simulate a forecast-only condition being added to a custom budget.
        [SubscriptionCostAlertTestState]::Budget.properties.notifications.PSObject.Properties.Remove('ForecastedAt100Percent')

        # Request the missing condition without supplying replacement recipients.
        $result = Set-SubscriptionCostAlert `
            -SubscriptionId ([SubscriptionCostAlertTestState]::SubscriptionId) `
            -AlertType Budget `
            -BudgetName 'custom-budget' `
            -ForecastedPercent 75 `
            -Confirm:$false

        # Confirm the new notification is enabled and clones the remaining budget recipients.
        [SubscriptionCostAlertTestState]::LastBody.properties.notifications.ForecastedAt75Percent.threshold | Should -Be 75
        [SubscriptionCostAlertTestState]::LastBody.properties.notifications.ForecastedAt75Percent.enabled | Should -BeTrue
        [SubscriptionCostAlertTestState]::LastBody.properties.notifications.ForecastedAt75Percent.contactEmails | Should -Be @('finops@contoso.com')
        $result.ForecastedPercent | Should -Be 75
    }

    It 'adds multiple Actual and Forecasted notifications and returns all thresholds' {
        # Request two new thresholds in each family while retaining the existing standard conditions.
        $result = Set-SubscriptionCostAlert `
            -SubscriptionId ([SubscriptionCostAlertTestState]::SubscriptionId) `
            -AlertType Budget `
            -BudgetName 'engineering-budget' `
            -ActualPercent @(90, 110) `
            -ForecastedPercent @(80, 120) `
            -Confirm:$false

        # Confirm the writable body reconciles each notification family to the requested thresholds.
        @(
            [SubscriptionCostAlertTestState]::LastBody.properties.notifications.psobject.Properties |
                Where-Object { $_.Value.thresholdType -eq 'Actual' } |
                ForEach-Object { $_.Value.threshold }
        ) | Should -Be @(90, 110)
        @(
            [SubscriptionCostAlertTestState]::LastBody.properties.notifications.psobject.Properties |
                Where-Object { $_.Value.thresholdType -eq 'Forecasted' } |
                ForEach-Object { $_.Value.threshold }
        ) | Should -Be @(80, 120)
        @($result.ActualPercent) | Should -Be @(90, 110)
        @($result.ForecastedPercent) | Should -Be @(80, 120)
    }

    It 'rejects a sixth requested notification of one threshold type' {
        # Start with five Actual notifications so an additional threshold would exceed the service limit.
        1..4 | ForEach-Object {
            [SubscriptionCostAlertTestState]::Budget.properties.notifications |
                Add-Member -MemberType NoteProperty -Name "ActualAt$($_ * 10)Percent" -Value ([pscustomobject]@{
                    contactEmails = @('finops@contoso.com')
                    enabled       = $true
                    locale        = 'en-us'
                    operator      = 'GreaterThan'
                    threshold     = $_ * 10
                    thresholdType = 'Actual'
                })
        }

        # Reject the sixth Actual notification before a Cost Management write is attempted.
        {
            Set-SubscriptionCostAlert `
                -SubscriptionId ([SubscriptionCostAlertTestState]::SubscriptionId) `
                -AlertType Budget `
                -BudgetName 'engineering-budget' `
                -ActualPercent 60 `
                -Confirm:$false
        } | Should -Throw '*already has five*'
        [SubscriptionCostAlertTestState]::LastBody | Should -BeNullOrEmpty
    }

    It 'keeps recipient-only budget updates backward compatible' {
        # Replace recipients without specifying any budget settings.
        $result = Set-SubscriptionCostAlert `
            -SubscriptionId ([SubscriptionCostAlertTestState]::SubscriptionId) `
            -AlertType Budget `
            -BudgetName 'engineering-budget' `
            -EmailRecipient 'owner@contoso.com' `
            -Confirm:$false

        # Confirm every existing budget notification receives the requested recipient list.
        [SubscriptionCostAlertTestState]::LastBody.properties.notifications.ActualAt120Percent.contactEmails | Should -Be @('owner@contoso.com')
        [SubscriptionCostAlertTestState]::LastBody.properties.notifications.ForecastedAt100Percent.contactEmails | Should -Be @('owner@contoso.com')
        $result.Status | Should -Be 'Updated'
    }

    It 'does not write unchanged budget settings' {
        # Request the existing amount and threshold values.
        $result = Set-SubscriptionCostAlert `
            -SubscriptionId ([SubscriptionCostAlertTestState]::SubscriptionId) `
            -AlertType Budget `
            -BudgetName 'engineering-budget' `
            -BudgetAmount 1000 `
            -ActualPercent 120 `
            -ForecastedPercent 100 `
            -Confirm:$false

        # Verify no write occurs when the requested desired state is already present.
        [SubscriptionCostAlertTestState]::LastBody | Should -BeNullOrEmpty
        $result.Status | Should -Be 'Unchanged'
    }

    It 'previews a budget update without writing it' {
        # Request a WhatIf update to retain the desired state in the result only.
        $result = Set-SubscriptionCostAlert `
            -SubscriptionId ([SubscriptionCostAlertTestState]::SubscriptionId) `
            -AlertType Budget `
            -BudgetName 'engineering-budget' `
            -BudgetAmount 2000 `
            -WhatIf

        # Ensure ShouldProcess prevents the mocked Cost Management write.
        [SubscriptionCostAlertTestState]::LastBody | Should -BeNullOrEmpty
        $result.Status | Should -Be 'WhatIf'
        $result.BudgetAmount | Should -Be 2000
    }

    It 'rejects budget settings unless Budget is the selected alert type' {
        # Ensure budget-only parameters cannot accidentally update the default All alert selection.
        {
            Set-SubscriptionCostAlert `
                -SubscriptionId ([SubscriptionCostAlertTestState]::SubscriptionId) `
                -BudgetAmount 2000
        } | Should -Throw '*require AlertType Budget*'
    }

    It 'requires at least one requested update' {
        # Reject a no-op invocation before Azure CLI authentication is attempted.
        {
            Set-SubscriptionCostAlert `
                -SubscriptionId ([SubscriptionCostAlertTestState]::SubscriptionId) `
                -AlertType Budget
        } | Should -Throw '*Specify EmailRecipient or at least one budget setting*'
    }
}
