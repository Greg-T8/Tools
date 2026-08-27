<#
.SYNOPSIS
Tests tenant-aware bulk Cost Management alert removal routing.

.DESCRIPTION
Loads only the bulk removal helper scriptblock and uses Azure CLI and module
mocks to validate input handling, tenant authentication, and safe outcomes.

.CONTEXT
ALZ lab - FinOps cross-subscription cost alert cleanup.

.AUTHOR
Greg Tate

.NOTES
Program: Remove-AllSubscriptionCostAlerts.Tests.ps1
#>

#region TESTS
# Validate parameter metadata and the isolated helper behavior without Azure calls.
Describe 'Remove-AllSubscriptionCostAlerts parameterized removal' {
    BeforeAll {
        # Capture mocked Azure CLI and child module activity for each test assertion.
        $global:RemovalTestState = [ordered]@{
            ActiveSubscriptionId = 'cccccccc-cccc-cccc-cccc-cccccccccccc'
            ActiveTenantId       = 'cccccccc-cccc-cccc-cccc-cccccccccccc'
            ChildCall            = [System.Collections.Generic.List[object]]::new()
            Command              = [System.Collections.Generic.List[object]]::new()
            MismatchedId         = ''
        }

        function global:az {
            # Simulate Azure CLI discovery, tenant authentication, context selection, and validation.
            [CmdletBinding()]
            param(
                [Parameter(ValueFromRemainingArguments)]
                [string[]]$ArgumentList
            )

            # Record every Azure CLI request and return a successful mock response by default.
            $global:RemovalTestState.Command.Add([pscustomobject]@{
                    Command   = $ArgumentList[0]
                    Arguments = @($ArgumentList)
                })
            $global:LASTEXITCODE = 0

            # Return two visible subscriptions across tenants for direct-ID resolution.
            if ($ArgumentList[0] -eq 'account' -and $ArgumentList[1] -eq 'list') {
                return @'
[
  {"id":"11111111-1111-1111-1111-111111111111","name":"Engineering","tenantId":"aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa"},
  {"id":"22222222-2222-2222-2222-222222222222","name":"Shared Services","tenantId":"bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb"}
]
'@
            }

            # Return requested subscription metadata without changing the active Azure CLI context.
            if ($ArgumentList[0] -eq 'account' -and $ArgumentList[1] -eq 'show') {
                $subscriptionIndex = [array]::IndexOf($ArgumentList, '--subscription')
                $queryIndex = [array]::IndexOf($ArgumentList, '--query')
                if ($subscriptionIndex -ge 0) {
                    $subscriptionId = $ArgumentList[$subscriptionIndex + 1]
                    $tenantId = if ($subscriptionId -eq '22222222-2222-2222-2222-222222222222') {
                        'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'
                    }
                    else {
                        'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'
                    }
                    if ($subscriptionId -eq $global:RemovalTestState.MismatchedId) {
                        $tenantId = 'dddddddd-dddd-dddd-dddd-dddddddddddd'
                    }

                    return "{`"id`":`"$subscriptionId`",`"tenantId`":`"$tenantId`"}"
                }
                if ($queryIndex -ge 0 -and $ArgumentList[$queryIndex + 1] -eq 'id') {
                    return $global:RemovalTestState.ActiveSubscriptionId
                }
                if ($queryIndex -ge 0 -and $ArgumentList[$queryIndex + 1] -eq 'tenantId') {
                    return $global:RemovalTestState.ActiveTenantId
                }

                return
            }

            # Simulate selecting a target tenant and subscription after interactive authentication.
            if ($ArgumentList[0] -eq 'login') {
                $tenantIndex = [array]::IndexOf($ArgumentList, '--tenant')
                $subscriptionIndex = [array]::IndexOf($ArgumentList, '--subscription')
                $global:RemovalTestState.ActiveTenantId = $ArgumentList[$tenantIndex + 1]
                $global:RemovalTestState.ActiveSubscriptionId = $ArgumentList[$subscriptionIndex + 1]
                return
            }

            # Simulate restoring the original Azure CLI subscription after tenant processing.
            if ($ArgumentList[0] -eq 'account' -and $ArgumentList[1] -eq 'set') {
                $subscriptionIndex = [array]::IndexOf($ArgumentList, '--subscription')
                $global:RemovalTestState.ActiveSubscriptionId = $ArgumentList[$subscriptionIndex + 1]
            }
        }

        # Replace the generated module with a recorder that cannot delete Azure resources.
        Remove-Module -Name SubscriptionCostAlert -Force -ErrorAction SilentlyContinue
        New-Module -Name SubscriptionCostAlert -ScriptBlock {
            function Remove-SubscriptionCostAlert {
                # Record child removal arguments instead of calling Azure.
                [CmdletBinding(SupportsShouldProcess = $true)]
                param(
                    [string]$ActionName,
                    [string]$AlertType,
                    [string]$BudgetName,
                    [string]$SubscriptionId
                )

                # Capture the selected module parameter set for the current target.
                $global:RemovalTestState.ChildCall.Add([pscustomobject]@{
                        ActionName     = $ActionName
                        AlertType      = $AlertType
                        BudgetName     = $BudgetName
                        SubscriptionId = $SubscriptionId
                    })
            }

            Export-ModuleMember -Function Remove-SubscriptionCostAlert
        } | Import-Module
    }

    BeforeEach {
        # Load only the helper block so tests do not run the script's Azure workflow.
        $bulkScriptPath = Join-Path `
            -Path $PSScriptRoot `
            -ChildPath '..\Remove-AllSubscriptionCostAlerts.ps1'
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

        # Reset the script configuration and mock state expected by the helper functions.
        $ScriptConfig = [ordered]@{
            AnomalyActionName          = 'SubscriptionAnomalyAlert'
            ModuleManifestRelativePath = 'SubscriptionCostAlert\SubscriptionCostAlert.psd1'
        }
        $global:RemovalTestState.ActiveSubscriptionId = 'cccccccc-cccc-cccc-cccc-cccccccccccc'
        $global:RemovalTestState.ActiveTenantId = 'cccccccc-cccc-cccc-cccc-cccccccccccc'
        $global:RemovalTestState.ChildCall.Clear()
        $global:RemovalTestState.Command.Clear()
        $global:RemovalTestState.MismatchedId = ''
    }

    AfterAll {
        # Remove test-only commands and state after Pester finishes.
        Remove-Module -Name SubscriptionCostAlert -Force -ErrorAction SilentlyContinue
        Remove-Item -Path Function:\global:az -ErrorAction SilentlyContinue
        Remove-Variable -Name RemovalTestState -Scope Global -ErrorAction SilentlyContinue
    }

    It 'declares mutually exclusive SubscriptionId and CsvPath parameter sets' {
        # Inspect metadata without running the script's deletion workflow.
        $bulkScriptPath = Join-Path `
            -Path $PSScriptRoot `
            -ChildPath '..\Remove-AllSubscriptionCostAlerts.ps1'
        $command = Get-Command -Name $bulkScriptPath

        $command.Parameters['SubscriptionId'].ParameterSets.Keys | Should -Be @('SubscriptionId')
        $command.Parameters['CsvPath'].ParameterSets.Keys | Should -Be @('CsvPath')
        {
            & $bulkScriptPath `
                -SubscriptionId '11111111-1111-1111-1111-111111111111' `
                -CsvPath '.\removals.csv'
        } | Should -Throw
    }

    It 'rejects malformed, duplicate, and incorrectly ordered CSV rows before Azure CLI calls' {
        # Create separate invalid CSVs to exercise local validation only.
        $duplicatePath = Join-Path -Path $TestDrive -ChildPath 'duplicate.csv'
        @'
SubscriptionName,SubscriptionId,TenantID
Engineering,11111111-1111-1111-1111-111111111111,aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa
Engineering copy,11111111-1111-1111-1111-111111111111,aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa
'@ | Set-Content -LiteralPath $duplicatePath -NoNewline
        $wrongOrderPath = Join-Path -Path $TestDrive -ChildPath 'wrong-order.csv'
        @'
SubscriptionId,SubscriptionName,TenantID
11111111-1111-1111-1111-111111111111,Engineering,aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa
'@ | Set-Content -LiteralPath $wrongOrderPath -NoNewline

        # Confirm malformed rows stop before any Azure CLI discovery or tenant authentication.
        { Import-CsvRemovalConfig -Path $duplicatePath } |
            Should -Throw '*CSV validation failed*duplicated*'
        { Import-CsvRemovalConfig -Path $wrongOrderPath } |
            Should -Throw '*must begin with columns*'
        $global:RemovalTestState.Command.Count | Should -Be 0
    }

    It 'resolves direct IDs from refreshed Azure CLI discovery before planning removal' {
        # Normalize and resolve one direct ID into its name and tenant metadata.
        $requestedId = @(Confirm-SubscriptionIdInput `
                -SubscriptionId '11111111-1111-1111-1111-111111111111')
        $removalConfig = @(Resolve-SubscriptionIdRemovalConfig -SubscriptionId $requestedId)

        # Verify Azure CLI discovery produces the expected standard-budget target metadata.
        $removalConfig.Count | Should -Be 1
        $removalConfig[0].SubscriptionName | Should -Be 'Engineering'
        $removalConfig[0].TenantId | Should -Be 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'
        $global:RemovalTestState.Command[0].Arguments | Should -Contain '--refresh'
    }

    It 'returns two preview results without authenticating or invoking child removal' {
        # Arrange one fully resolved subscription and force the standard WhatIf branch.
        $removalConfig = @([pscustomobject]@{
                SubscriptionName = 'Engineering'
                SubscriptionId   = '11111111-1111-1111-1111-111111111111'
                TenantId         = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'
            })
        function Confirm-RemovalPlan {
            # Simulate PowerShell declining a WhatIf operation without prompting.
            param()

            return $false
        }
        $WhatIfPreference = $true

        # Execute the non-mutating plan and capture only structured result objects.
        $result = @(Invoke-StandardCostAlertRemoval -RemovalConfig $removalConfig)

        # Confirm both standard targets are previewed and no remote operation is attempted.
        $result.Count | Should -Be 2
        $result.Status | Should -Be @('Previewed', 'Previewed')
        $global:RemovalTestState.Command.Count | Should -Be 0
        $global:RemovalTestState.ChildCall.Count | Should -Be 0
    }

    It 'authenticates once per tenant, validates subscriptions, and restores the original context' {
        # Arrange two subscriptions under one tenant to verify grouped live routing.
        $removalConfig = @(
            [pscustomobject]@{
                SubscriptionName = 'Engineering'
                SubscriptionId   = '11111111-1111-1111-1111-111111111111'
                TenantId         = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'
            },
            [pscustomobject]@{
                SubscriptionName = 'Operations'
                SubscriptionId   = '33333333-3333-3333-3333-333333333333'
                TenantId         = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'
            }
        )
        function Confirm-RemovalPlan {
            # Simulate the single approved high-impact confirmation.
            param()

            return $true
        }

        # Execute the grouped removal routing against mocks only.
        $result = @(Invoke-StandardCostAlertRemoval -RemovalConfig $removalConfig)
        $loginCommand = @($global:RemovalTestState.Command | Where-Object { $_.Command -eq 'login' })
        $restoreCommand = @($global:RemovalTestState.Command | Where-Object {
                $_.Command -eq 'account' -and $_.Arguments -contains 'set'
            })

        # Verify one tenant login, two standard rules per subscription, and context restoration.
        $loginCommand.Count | Should -Be 1
        $result.Status | Should -Be @('Succeeded', 'Succeeded', 'Succeeded', 'Succeeded')
        $global:RemovalTestState.ChildCall.Count | Should -Be 4
        $global:RemovalTestState.ChildCall[0].BudgetName | Should -Be 'Engineering'
        $global:RemovalTestState.ChildCall[1].ActionName | Should -Be 'SubscriptionAnomalyAlert'
        $restoreCommand.Count | Should -Be 1
        $global:RemovalTestState.ActiveSubscriptionId |
            Should -Be 'cccccccc-cccc-cccc-cccc-cccccccccccc'
    }

    It 'reports both targets as failed when a subscription does not match its declared tenant' {
        # Arrange one tenant mismatch after successful tenant authentication.
        $removalConfig = @([pscustomobject]@{
                SubscriptionName = 'Engineering'
                SubscriptionId   = '11111111-1111-1111-1111-111111111111'
                TenantId         = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'
            })
        $global:RemovalTestState.MismatchedId = '11111111-1111-1111-1111-111111111111'
        function Confirm-RemovalPlan {
            # Simulate the single approved high-impact confirmation.
            param()

            return $true
        }

        # Run the tenant validation path without allowing child module invocation.
        $result = @(Invoke-StandardCostAlertRemoval -RemovalConfig $removalConfig)

        # Confirm the mismatch blocks both standard targets while preserving structured output.
        $result.Count | Should -Be 2
        $result.Status | Should -Be @('Failed', 'Failed')
        $result.Error[0] | Should -Match 'belongs to TenantID'
        $global:RemovalTestState.ChildCall.Count | Should -Be 0
    }
}
#endregion
