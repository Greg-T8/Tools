<#
.SYNOPSIS
Tests object-driven deployment and removal routing.
.CONTEXT
ALZ lab - FinOps cross-subscription cost alert configuration.
.AUTHOR
Greg Tate
.NOTES
Program: Deploy-AllSubscriptionCostAlerts.Tests.ps1
#>

Describe 'Deploy-AllSubscriptionCostAlerts object mode' {
    BeforeAll {
        $scriptPath = Join-Path $PSScriptRoot '..\Deploy-AllSubscriptionCostAlerts.ps1'
        $ast = [System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path $scriptPath), [ref]$null, [ref]$null)
        $helpers = $ast.Find({ param($node) $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and $node.Left.VariablePath.UserPath -eq 'Helpers' }, $true)
        . $helpers.Right.Expression.ScriptBlock.GetScriptBlock()

        $global:ChildCall = [System.Collections.Generic.List[object]]::new()
        $global:CliCall = [System.Collections.Generic.List[object]]::new()
        $global:ViewCall = [System.Collections.Generic.List[object]]::new()
        function global:az {
            param([Parameter(ValueFromRemainingArguments)][string[]]$ArgumentList)
            $global:CliCall.Add([pscustomobject]@{ Command = $ArgumentList[0]; Arguments = $ArgumentList })
            $global:LASTEXITCODE = 0
            if ($ArgumentList[0] -eq 'account' -and $ArgumentList[1] -eq 'show') {
                if ($ArgumentList -contains '--subscription') {
                    $subscriptionIndex = [array]::IndexOf($ArgumentList, '--subscription')
                    $subscriptionId = $ArgumentList[$subscriptionIndex + 1]
                    return "{`"id`":`"$subscriptionId`",`"tenantId`":`"aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa`"}"
                }
                if ($ArgumentList -contains '--query' -and $ArgumentList -contains 'tenantId') { return 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa' }
                return '{"id":"00000000-0000-0000-0000-000000000000","tenantId":"aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa"}'
            }
            if ($ArgumentList[0] -eq 'account' -and $ArgumentList[1] -eq 'subscription') {
                return '[{"subscriptionId":"00000000-0000-0000-0000-000000000000","displayName":"Engineering","state":"Enabled"}]'
            }
        }
        New-Module -Name SubscriptionCostAlert -ScriptBlock {
            function New-SubscriptionCostAlert { param($SubscriptionId,$AlertType,$EmailRecipient,$BudgetName,$BudgetAmount,$ActualPercent,$ForecastedPercent,$NotificationEmail) $global:ChildCall.Add([pscustomobject]@{ Operation='Deploy'; SubscriptionId=$SubscriptionId; AlertType=$AlertType; BudgetName=$BudgetName; WhatIf=$WhatIfPreference }) }
            function Remove-SubscriptionCostAlert { param($SubscriptionId,$AlertType,$BudgetName,$ActionName) $global:ChildCall.Add([pscustomobject]@{ Operation='Remove'; SubscriptionId=$SubscriptionId; AlertType=$AlertType; BudgetName=$BudgetName; ActionName=$ActionName }) }
            function Get-SubscriptionCostAlert { param($SubscriptionId) $global:ViewCall.Add([pscustomobject]@{ SubscriptionId=$SubscriptionId }); [pscustomobject]@{ SubscriptionId=$SubscriptionId; RuleType='BudgetAlert'; Status='Configured' } }
            Export-ModuleMember -Function New-SubscriptionCostAlert,Remove-SubscriptionCostAlert,Get-SubscriptionCostAlert
        } | Import-Module
    }
    BeforeEach { $global:ChildCall.Clear(); $global:CliCall.Clear(); $global:ViewCall.Clear() }
    AfterAll { Remove-Module SubscriptionCostAlert -Force -ErrorAction SilentlyContinue; Remove-Item Function:\global:az -ErrorAction SilentlyContinue }

    It 'declares only InputObject and Remove and accepts pipeline objects' {
        $command = Get-Command $scriptPath
        $command.Parameters.Keys | Should -Contain 'InputObject'
        $command.Parameters.Keys | Should -Contain 'Remove'
        $command.Parameters.Keys | Should -Contain 'View'
        $command.Parameters.Keys | Should -Contain 'ViewAll'
        $command.Parameters.Keys | Should -Not -Contain 'CsvPath'
        $command.Parameters.Keys | Should -Not -Contain 'SubscriptionId'
        $command.Parameters['InputObject'].Attributes.ValueFromPipeline | Should -BeTrue
        $command.ParameterSets.Name | Should -Contain 'Deploy'
        $command.ParameterSets.Name | Should -Contain 'Remove'
        $command.ParameterSets.Name | Should -Contain 'View'
        $command.ParameterSets.Name | Should -Contain 'ViewAll'
        ($command.ParameterSets | Where-Object Name -eq 'ViewAll').Parameters.Name | Should -Not -Contain 'InputObject'
    }

    It 'rejects combined operation switches before executing the workflow' {
        $row = [pscustomobject]@{ EmailRecipient='ops@example.com'; AlertType='Budget'; TenantID='aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'; SubscriptionId='00000000-0000-0000-0000-000000000000'; SubscriptionName='Engineering'; AlertName=''; BudgetAmount='1000'; BudgetPercent='120'; ForecastedPercent='90' }
        { & $scriptPath -InputObject $row -Remove -View } | Should -Throw
        { & $scriptPath -InputObject $row -ViewAll } | Should -Throw
        $global:ChildCall.Count | Should -Be 0
        $global:ViewCall.Count | Should -Be 0
    }

    It 'validates imported objects and assigns one-based InputIndex values' {
        $rows = @(
            [pscustomobject]@{ EmailRecipient='ops@example.com'; AlertType='Budget'; TenantID='aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'; SubscriptionId='00000000-0000-0000-0000-000000000000'; SubscriptionName='Engineering'; AlertName=''; BudgetAmount='1000'; BudgetPercent='120'; ForecastedPercent='90' },
            [pscustomobject]@{ EmailRecipient='ops@example.com'; AlertType='Anomaly'; TenantID='aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'; SubscriptionId='11111111-1111-1111-1111-111111111111'; SubscriptionName='Shared Services'; BudgetAmount=''; BudgetPercent=''; ForecastedPercent='' }
        )
        $config = @(ConvertTo-DeploymentConfig $rows)
        $config.InputIndex | Should -Be @(1,2)
        $config[0].SubscriptionName | Should -Be 'Engineering'
        $config[1].RuleType | Should -Be 'AnomalyAlert'
    }

    It 'rejects malformed and duplicate objects before Azure calls' {
        $rows = @(
            [pscustomobject]@{ EmailRecipient=''; AlertType='Budget'; TenantID='bad'; SubscriptionId='bad'; SubscriptionName='Engineering'; BudgetAmount='0'; BudgetPercent='0'; ForecastedPercent='0' },
            [pscustomobject]@{ EmailRecipient='ops@example.com'; AlertType='Budget'; TenantID='aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'; SubscriptionId='00000000-0000-0000-0000-000000000000'; SubscriptionName='Engineering'; BudgetAmount='1000'; BudgetPercent='120'; ForecastedPercent='90' },
            [pscustomobject]@{ EmailRecipient='ops@example.com'; AlertType='Budget'; TenantID='aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'; SubscriptionId='00000000-0000-0000-0000-000000000000'; SubscriptionName='Engineering'; BudgetAmount='1000'; BudgetPercent='120'; ForecastedPercent='90' }
        )
        { ConvertTo-DeploymentConfig $rows } | Should -Throw '*InputObject validation failed*'
        $global:CliCall.Count | Should -Be 0
        $global:ChildCall.Count | Should -Be 0
    }

    It 'routes configured deployment and uses SubscriptionName as blank AlertName fallback' {
        $row = [pscustomobject]@{ EmailRecipient='ops@example.com'; AlertType='Budget'; TenantID='aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'; SubscriptionId='00000000-0000-0000-0000-000000000000'; SubscriptionName='Engineering'; AlertName=''; BudgetAmount='1000'; BudgetPercent='120'; ForecastedPercent='90' }
        $config = @(ConvertTo-DeploymentConfig $row)
        $WhatIfPreference = $true
        Invoke-ConfiguredCostAlertDeployment -DeploymentConfig $config | Out-Null
        $global:ChildCall[0].BudgetName | Should -Be 'Engineering'
        $global:ChildCall[0].WhatIf | Should -BeTrue
    }

    It 'previews exact removal targets without child deletion' {
        $row = [pscustomobject]@{ EmailRecipient='ops@example.com'; AlertType='Budget'; TenantID='aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'; SubscriptionId='00000000-0000-0000-0000-000000000000'; SubscriptionName='Engineering'; AlertName=''; BudgetAmount='1000'; BudgetPercent='120'; ForecastedPercent='90' }
        $config = @(ConvertTo-DeploymentConfig $row)
        $WhatIfPreference = $true
        $result = @(Invoke-CostAlertRemoval -DeploymentConfig $config)
        $result.Status | Should -Be 'Previewed'
        $result.ResourceName | Should -Be 'Engineering'
        $global:ChildCall.Count | Should -Be 0
    }

    It 'views each distinct configured subscription through the module inventory command' {
        $row = [pscustomobject]@{ EmailRecipient='ops@example.com'; AlertType='Budget'; TenantID='aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'; SubscriptionId='00000000-0000-0000-0000-000000000000'; SubscriptionName='Engineering'; AlertName=''; BudgetAmount='1000'; BudgetPercent='120'; ForecastedPercent='90' }
        $config = @(ConvertTo-DeploymentConfig $row)
        $result = @(Invoke-ConfiguredCostAlertView -DeploymentConfig $config)
        $global:ViewCall.Count | Should -Be 1
        $global:ViewCall[0].SubscriptionId | Should -Be $row.SubscriptionId
        $result.Operation | Should -Be 'View'
        $result.InputIndex | Should -Be 1
        $global:ChildCall.Count | Should -Be 0
    }

    It 'views all current-tenant alerts through the module command without a subscription ID' {
        $result = @(Invoke-AllCostAlertView)
        $global:ViewCall.Count | Should -Be 1
        $global:ViewCall[0].SubscriptionId | Should -BeNullOrEmpty
        $result.Operation | Should -Be 'ViewAll'
        $global:ChildCall.Count | Should -Be 0
    }
}
