<#
.SYNOPSIS
Tests Get-SubscriptionCostAlert inventory output.

.DESCRIPTION
Verifies normalized budget inventory records retain notification frequency.

.CONTEXT
ALZ lab - FinOps subscription cost alert module tests.

.AUTHOR
Greg Tate

.NOTES
Program: Get-SubscriptionCostAlert.Tests.ps1
#>

# Load the built module so tests exercise the same package consumed by users.
$modulePath = Join-Path `
    -Path $PSScriptRoot `
    -ChildPath '..\SubscriptionCostAlert\SubscriptionCostAlert.psd1'
Import-Module -Name $modulePath -Force

Describe 'Get-SubscriptionCostAlert budget inventory' {
    It 'does not add budget notification frequency to the normalized output' {
        # Create a budget with two notification frequencies returned by Cost Management.
        $subscription = [pscustomobject]@{
            id       = '00000000-0000-0000-0000-000000000000'
            name     = 'Test subscription'
            state    = 'Enabled'
            tenantId = '11111111-1111-1111-1111-111111111111'
        }
        $budget = [pscustomobject]@{
            name       = 'test-budget'
            properties = [pscustomobject]@{
                amount        = 1000
                category      = 'ReservationUtilization'
                notifications = [pscustomobject]@{
                    WeeklyNotification = [pscustomobject]@{
                        contactEmails = @('finops@contoso.com')
                        enabled       = $true
                        frequency     = 'Weekly'
                        operator      = 'LessThan'
                        threshold     = 80
                        thresholdType = $null
                    }
                    MonthlyNotification = [pscustomobject]@{
                        contactEmails = @('owner@contoso.com')
                        enabled       = $true
                        frequency     = 'Monthly'
                        operator      = 'LessThan'
                        threshold     = 70
                        thresholdType = $null
                    }
                }
                scope         = '/subscriptions/00000000-0000-0000-0000-000000000000'
                timeGrain     = 'Last30Days'
                timePeriod    = [pscustomobject]@{
                    endDate   = '2026-12-31T00:00:00Z'
                    startDate = '2026-08-01T00:00:00Z'
                }
            }
        }

        # Invoke the private normalizer in its module scope without calling Azure.
        $module = Get-Module -Name SubscriptionCostAlert
        $result = & $module {
            . $script:SubscriptionCostAlertGetHelpers
            New-SubscriptionCostAlertGetBudgetRule `
                -Subscription $args[0] `
                -Budget $args[1]
        } $subscription $budget

        # Verify notification frequency is retained only in the raw configuration.
        $result.PSObject.Properties.Name | Should -Not -Contain 'Frequency'
        $result.ConfigurationSummary | Should -Not -Match 'Frequency='
    }

    It 'retains scheduled-action frequency only in the configuration summary' {
        # Create a scheduled action with the cadence returned by Cost Management.
        $subscription = [pscustomobject]@{
            id       = '00000000-0000-0000-0000-000000000000'
            name     = 'Test subscription'
            state    = 'Enabled'
            tenantId = '11111111-1111-1111-1111-111111111111'
        }
        $scheduledAction = [pscustomobject]@{
            kind       = 'InsightAlert'
            name       = 'subscriptionanomalyalert'
            properties = [pscustomobject]@{
                displayName       = 'Subscription anomaly alert'
                notification      = [pscustomobject]@{
                    to = @('finops@contoso.com')
                }
                notificationEmail = 'owner@contoso.com'
                schedule          = [pscustomobject]@{
                    endDate   = '2031-08-12T07:40:00Z'
                    frequency = 'Daily'
                    startDate = '2026-08-13T07:00:00Z'
                }
                scope             = '/subscriptions/00000000-0000-0000-0000-000000000000'
                status            = 'Enabled'
                viewId            = '/subscriptions/00000000-0000-0000-0000-000000000000/providers/Microsoft.CostManagement/views/ms:DailyAnomalyByResourceGroup'
            }
        }

        # Invoke the private normalizer in its module scope without calling Azure.
        $module = Get-Module -Name SubscriptionCostAlert
        $result = & $module {
            . $script:SubscriptionCostAlertGetHelpers
            New-SubscriptionCostAlertGetScheduledActionRule `
                -Subscription $args[0] `
                -ScheduledAction $args[1]
        } $subscription $scheduledAction

        # Verify the scheduled-action cadence remains available in the summary only.
        $result.PSObject.Properties.Name | Should -Not -Contain 'Frequency'
        $result.ConfigurationSummary | Should -Match 'Frequency=Daily'
    }
}
