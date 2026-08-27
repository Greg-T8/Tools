<#
.SYNOPSIS
Tests CSV-driven deployment input and routing for subscription cost alerts.

.DESCRIPTION
Loads only the bulk script helper scriptblock, then uses a temporary module to
verify CSV validation and module invocation without Azure CLI calls.

.CONTEXT
ALZ lab - FinOps cross-subscription cost alert configuration.

.AUTHOR
Greg Tate

.NOTES
Program: Deploy-AllSubscriptionCostAlerts.Tests.ps1
#>

#region TEST SETUP
# The tests extract the bulk script's helper scriptblock without running its main workflow.
#endregion

Describe 'Deploy-AllSubscriptionCostAlerts CSV mode' {
    BeforeAll {
        # Replace the generated module with an in-process recorder for routing tests.
        $global:SubscriptionCostAlertDeploymentCall = [System.Collections.Generic.List[object]]::new()
        $global:AzureCliCommand = [System.Collections.Generic.List[object]]::new()

        function global:az {
            # Simulate Azure CLI tenant authentication and subscription lookups without contacting Azure.
            [CmdletBinding()]
            param(
                [Parameter(ValueFromRemainingArguments)]
                [string[]]$ArgumentList
            )

            $global:AzureCliCommand.Add([pscustomobject]@{
                    Command   = $ArgumentList[0]
                    Arguments = @($ArgumentList)
                })
            $global:LASTEXITCODE = 0

            # Return the original context or a tenant-matched target subscription lookup.
            if ($ArgumentList[0] -eq 'account' -and $ArgumentList[1] -eq 'show') {
                $subscriptionIndex = [array]::IndexOf($ArgumentList, '--subscription')
                if ($subscriptionIndex -lt 0) {
                    return '{"id":"cccccccc-cccc-cccc-cccc-cccccccccccc","tenantId":"cccccccc-cccc-cccc-cccc-cccccccccccc"}'
                }

                $subscriptionId = $ArgumentList[$subscriptionIndex + 1]
                $tenantId = if ($subscriptionId -eq '11111111-1111-1111-1111-111111111111') {
                    'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'
                }
                else {
                    'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'
                }
                return "{`"id`":`"$subscriptionId`",`"tenantId`":`"$tenantId`"}"
            }
        }

        Remove-Module -Name SubscriptionCostAlert -Force -ErrorAction SilentlyContinue
        New-Module -Name SubscriptionCostAlert -ScriptBlock {
            function New-SubscriptionCostAlert {
                # Record the child-command parameters without making an Azure deployment.
                [CmdletBinding(SupportsShouldProcess = $true)]
                param(
                    [string]$SubscriptionId,
                    [string]$AlertType,
                    [string[]]$EmailRecipient,
                    [string]$BudgetName,
                    [int]$BudgetAmount,
                    [int[]]$ActualPercent,
                    [int[]]$ForecastedPercent,
                    [string]$NotificationEmail
                )

                # Capture the effective routing contract for later assertions.
                $global:SubscriptionCostAlertDeploymentCall.Add([pscustomobject]@{
                        AlertType              = $AlertType
                        ActualPercent          = $ActualPercent
                        BudgetName             = $BudgetName
                        BudgetAmount           = $BudgetAmount
                        EmailRecipient         = $EmailRecipient
                        ForecastedPercent      = $ForecastedPercent
                        HasActualPercent       = $PSBoundParameters.ContainsKey('ActualPercent')
                        HasForecastedPercent   = $PSBoundParameters.ContainsKey('ForecastedPercent')
                        NotificationEmail      = $NotificationEmail
                        SubscriptionId         = $SubscriptionId
                        WhatIf                 = $WhatIfPreference
                    })

                # Simulate one isolated remote error while allowing later rows to run.
                if ($SubscriptionId -eq '22222222-2222-2222-2222-222222222222') {
                    throw 'Simulated deployment failure.'
                }
            }

            Export-ModuleMember -Function New-SubscriptionCostAlert
        } | Import-Module
    }

    BeforeEach {
        # Define the script helpers in the test scope before exercising a helper function.
        $bulkScriptPath = Join-Path `
            -Path $PSScriptRoot `
            -ChildPath '..\Deploy-AllSubscriptionCostAlerts.ps1'
        $scriptAst = [System.Management.Automation.Language.Parser]::ParseFile(
            (Resolve-Path -LiteralPath $bulkScriptPath),
            [ref]$null,
            [ref]$null
        )
        $helpersAssignment = $scriptAst.Find(
            {
                param($ast)

                $ast -is [System.Management.Automation.Language.AssignmentStatementAst] -and
                $ast.Left.VariablePath.UserPath -eq 'Helpers'
            },
            $true
        )
        . ($helpersAssignment[0].Right.Expression.ScriptBlock.GetScriptBlock())
        $global:SubscriptionCostAlertDeploymentCall.Clear()
        $global:AzureCliCommand.Clear()
    }

    AfterAll {
        # Remove the temporary module and state used only by this test file.
        Remove-Module -Name SubscriptionCostAlert -Force -ErrorAction SilentlyContinue
        Remove-Item -Path Function:\global:az -ErrorAction SilentlyContinue
        Remove-Variable -Name AzureCliCommand -Scope Global -ErrorAction SilentlyContinue
        Remove-Variable -Name SubscriptionCostAlertDeploymentCall -Scope Global -ErrorAction SilentlyContinue
    }

    It 'declares CsvPath as an isolated parameter set and rejects shared-default parameters' {
        # Inspect the command metadata before invoking conflicting parameter sets.
        $bulkScriptPath = Join-Path `
            -Path $PSScriptRoot `
            -ChildPath '..\Deploy-AllSubscriptionCostAlerts.ps1'
        $command = Get-Command -Name $bulkScriptPath

        $command.Parameters['CsvPath'].ParameterSets.Keys | Should -Be @('CsvPath')
        $command.Parameters['EmailRecipient'].ParameterSets.Keys | Should -Be @('SharedDefaults')

        # Invoke the script with conflicting parameter sets before its workflow can call Azure CLI.
        {
            & $bulkScriptPath `
                -CsvPath '.\alerts.csv' `
                -EmailRecipient 'finops@contoso.com' `
                -BudgetAmount 1000
        } | Should -Throw
    }

    It 'imports valid rows, splits recipients, and retains optional subscription metadata' {
        # Create a representative Budget and Anomaly CSV request.
        $csvPath = Join-Path -Path $TestDrive -ChildPath 'valid-alerts.csv'
        @'
EmailRecipient,AlertType,TenantID,SubscriptionId,SubscriptionName,BudgetAmount,BudgetPercent,ForecastedPercent
finops@contoso.com;owner@contoso.com,Budget,aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa,00000000-0000-0000-0000-000000000000,Engineering,1000,120,90
finops@contoso.com,Anomaly,bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb,11111111-1111-1111-1111-111111111111,Shared Services,,,
'@ | Set-Content -LiteralPath $csvPath -NoNewline

        # Validate the full file without invoking Azure CLI or the child module.
        $deploymentConfig = @(Import-CsvDeploymentConfig -Path $csvPath)

        $deploymentConfig.Count | Should -Be 2
        $deploymentConfig[0].EmailRecipient | Should -Be @('finops@contoso.com', 'owner@contoso.com')
        $deploymentConfig[0].ActualPercent | Should -Be 120
        $deploymentConfig[0].ForecastedPercent | Should -Be 90
        $deploymentConfig[0].RuleType | Should -Be 'BudgetAlert'
        $deploymentConfig[0].TenantId | Should -Be 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'
        $deploymentConfig[1].SubscriptionName | Should -Be 'Shared Services'
        $deploymentConfig[1].RuleType | Should -Be 'AnomalyAlert'
        $global:SubscriptionCostAlertDeploymentCall.Count | Should -Be 0
    }

    It 'requires BudgetPercent and rejects it for Anomaly rows' {
        # Verify the new required header and Anomaly-specific blank-cell contract.
        $missingHeaderPath = Join-Path -Path $TestDrive -ChildPath 'missing-budget-percent.csv'
        @'
EmailRecipient,AlertType,TenantID,SubscriptionId,SubscriptionName,BudgetAmount,ForecastedPercent
finops@contoso.com,Budget,aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa,00000000-0000-0000-0000-000000000000,Engineering,1000,90
'@ | Set-Content -LiteralPath $missingHeaderPath -NoNewline
        $anomalyValuePath = Join-Path -Path $TestDrive -ChildPath 'anomaly-budget-percent.csv'
        @'
EmailRecipient,AlertType,TenantID,SubscriptionId,SubscriptionName,BudgetAmount,BudgetPercent,ForecastedPercent
finops@contoso.com,Anomaly,bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb,11111111-1111-1111-1111-111111111111,Shared Services,,120,
'@ | Set-Content -LiteralPath $anomalyValuePath -NoNewline

        # Reject each violation before the child module is eligible for invocation.
        { Import-CsvDeploymentConfig -Path $missingHeaderPath } |
            Should -Throw '*missing required column(s): BudgetPercent*'
        { Import-CsvDeploymentConfig -Path $anomalyValuePath } |
            Should -Throw '*AlertName, BudgetAmount, and all Actual/Forecasted threshold columns must be blank for Anomaly alerts.*'
        $global:SubscriptionCostAlertDeploymentCall.Count | Should -Be 0
    }

    It 'accepts numbered first threshold columns without legacy aliases' {
        # Verify the numbered schema can represent the first Actual and Forecasted thresholds.
        $csvPath = Join-Path -Path $TestDrive -ChildPath 'numbered-first-thresholds.csv'
        @'
EmailRecipient,AlertType,TenantID,SubscriptionId,SubscriptionName,BudgetAmount,BudgetPercent1,BudgetPercent2,ForecastedPercent1,ForecastedPercent2
finops@contoso.com,Budget,aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa,00000000-0000-0000-0000-000000000000,Engineering,1000,80,120,90,110
'@ | Set-Content -LiteralPath $csvPath -NoNewline

        # Confirm numbered values are normalized into the module's threshold arrays.
        $deploymentConfig = @(Import-CsvDeploymentConfig -Path $csvPath)
        @($deploymentConfig[0].ActualPercent) | Should -Be @(80, 120)
        @($deploymentConfig[0].ForecastedPercent) | Should -Be @(90, 110)
    }

    It 'accepts an optional AlertName and preserves blank-name defaults' {
        # Verify named budget rows carry their name while blank values remain eligible for module defaults.
        $csvPath = Join-Path -Path $TestDrive -ChildPath 'budget-names.csv'
        @'
EmailRecipient,AlertType,TenantID,SubscriptionId,SubscriptionName,AlertName,BudgetAmount,BudgetPercent,ForecastedPercent
finops@contoso.com,Budget,aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa,00000000-0000-0000-0000-000000000000,Engineering,engineering-monthly-budget,1000,80,90
finops@contoso.com,Budget,aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa,11111111-1111-1111-1111-111111111111,Operations,,2000,100,110
'@ | Set-Content -LiteralPath $csvPath -NoNewline

        # Confirm the optional field is retained only when supplied.
        $deploymentConfig = @(Import-CsvDeploymentConfig -Path $csvPath)
        $deploymentConfig[0].AlertName | Should -Be 'engineering-monthly-budget'
        $deploymentConfig[1].AlertName | Should -Be ''
    }

    It 'requires a valid TenantID before contacting Azure' {
        # Create one row without a valid resource-tenant identifier.
        $csvPath = Join-Path -Path $TestDrive -ChildPath 'invalid-tenant.csv'
        @'
EmailRecipient,AlertType,TenantID,SubscriptionId,SubscriptionName,BudgetAmount,BudgetPercent,ForecastedPercent
finops@contoso.com,Budget,not-a-guid,00000000-0000-0000-0000-000000000000,Engineering,1000,120,90
'@ | Set-Content -LiteralPath $csvPath -NoNewline

        # Reject the malformed tenant before the module recorder or Azure CLI can run.
        { Import-CsvDeploymentConfig -Path $csvPath } |
            Should -Throw '*TenantID must be a GUID*'
        $global:SubscriptionCostAlertDeploymentCall.Count | Should -Be 0
        $global:AzureCliCommand.Count | Should -Be 0
    }

    It 'rejects malformed rows and duplicate subscription-alert combinations before deployment' {
        # Create invalid Budget, Anomaly, and duplicate rows to verify complete preflight validation.
        $csvPath = Join-Path -Path $TestDrive -ChildPath 'invalid-alerts.csv'
        @'
EmailRecipient,AlertType,TenantID,SubscriptionId,SubscriptionName,BudgetAmount,BudgetPercent,ForecastedPercent
,Budget,not-a-guid,not-a-guid,Engineering,0,0,0
finops@contoso.com,Anomaly,bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb,11111111-1111-1111-1111-111111111111,Shared Services,1000,120,90
finops@contoso.com,Budget,aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa,22222222-2222-2222-2222-222222222222,Operations,1000,120,90
owner@contoso.com,Budget,aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa,22222222-2222-2222-2222-222222222222,Operations,2000,100,80
'@ | Set-Content -LiteralPath $csvPath -NoNewline

        # Confirm all malformed input is rejected before the module recorder sees any call.
        {
            Import-CsvDeploymentConfig -Path $csvPath
        } | Should -Throw '*CSV validation failed*duplicates row 4*'
        $global:SubscriptionCostAlertDeploymentCall.Count | Should -Be 0
    }

    It 'forwards Budget threshold values and continues after an independent CSV deployment failure' {
        # Create one successful Budget row, one failed Budget row, and one later Anomaly row.
        $csvPath = Join-Path -Path $TestDrive -ChildPath 'routing-alerts.csv'
        @'
EmailRecipient,AlertType,TenantID,SubscriptionId,SubscriptionName,AlertName,BudgetAmount,BudgetPercent,BudgetPercent2,ForecastedPercent,ForecastedPercent2
finops@contoso.com;owner@contoso.com,Budget,aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa,00000000-0000-0000-0000-000000000000,Engineering,engineering-monthly-budget,1000,120,100,90,110
finops@contoso.com,Budget,aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa,22222222-2222-2222-2222-222222222222,Operations,,2000,100,,80,
finops@contoso.com,Anomaly,bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb,11111111-1111-1111-1111-111111111111,Shared Services,,,,,,
'@ | Set-Content -LiteralPath $csvPath -NoNewline

        # Route each valid configuration through the module recorder with WhatIf propagation.
        $deploymentConfig = @(Import-CsvDeploymentConfig -Path $csvPath)
        $WhatIfPreference = $true
        $result = @(Invoke-CsvCostAlertDeployment -DeploymentConfig $deploymentConfig)

        $result.Status | Should -Be @('Succeeded', 'Failed', 'Succeeded')
        $result.CsvRowNumber | Should -Be @(2, 3, 4)
        $global:SubscriptionCostAlertDeploymentCall.Count | Should -Be 3
        @($global:SubscriptionCostAlertDeploymentCall[0].ActualPercent) | Should -Be @(120, 100)
        $global:SubscriptionCostAlertDeploymentCall[0].BudgetName | Should -Be 'engineering-monthly-budget'
        $global:SubscriptionCostAlertDeploymentCall[0].HasActualPercent | Should -BeTrue
        @($global:SubscriptionCostAlertDeploymentCall[0].ForecastedPercent) | Should -Be @(90, 110)
        $global:SubscriptionCostAlertDeploymentCall[0].HasForecastedPercent | Should -BeTrue
        $global:SubscriptionCostAlertDeploymentCall[0].EmailRecipient | Should -Be @('finops@contoso.com', 'owner@contoso.com')
        $global:SubscriptionCostAlertDeploymentCall[2].HasActualPercent | Should -BeFalse
        $global:SubscriptionCostAlertDeploymentCall[2].HasForecastedPercent | Should -BeFalse
        $global:SubscriptionCostAlertDeploymentCall[2].NotificationEmail | Should -Be 'finops@contoso.com'
        $global:SubscriptionCostAlertDeploymentCall[0].WhatIf | Should -BeTrue
        $tenantLogin = @($global:AzureCliCommand | Where-Object { $_.Command -eq 'login' })
        $tenantLogin.Count | Should -Be 2
        $tenantLogin[0].Arguments | Should -Contain 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'
        $tenantLogin[1].Arguments | Should -Contain 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'
    }
}
