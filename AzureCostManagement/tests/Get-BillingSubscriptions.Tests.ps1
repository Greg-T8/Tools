<#
.SYNOPSIS
Tests billing-account subscription inventory behavior.

.DESCRIPTION
Loads the standalone script's helper block and replaces Azure CLI with a local
response queue so REST paging and output shaping run without Azure access.

.CONTEXT
ALZ lab - FinOps billing-account subscription inventory tests.

.AUTHOR
Greg Tate

.NOTES
Program: Get-BillingSubscriptions.Tests.ps1
#>

class BillingSubscriptionTestState {
    static [System.Collections.Generic.List[object]]$AzureCliCall
    static [int]$AzureCliExitCode
    static [System.Collections.Generic.Queue[string]]$AzureCliResponse
}

Describe 'Get-BillingSubscriptions' {
    BeforeEach {
        # Load the standalone script helpers without executing its Azure CLI workflow.
        $scriptPath = Join-Path -Path $PSScriptRoot -ChildPath '..\Get-BillingSubscriptions.ps1'
        $scriptAst = [System.Management.Automation.Language.Parser]::ParseFile(
            (Resolve-Path -LiteralPath $scriptPath),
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

        # Seed script configuration and the Azure CLI recorder for each isolated test.
        $global:ScriptConfig = [ordered]@{
            BillingApiVersion = '2024-04-01'
        }
        [BillingSubscriptionTestState]::AzureCliCall = [System.Collections.Generic.List[object]]::new()
        [BillingSubscriptionTestState]::AzureCliExitCode = 0
        [BillingSubscriptionTestState]::AzureCliResponse = [System.Collections.Generic.Queue[string]]::new()

        # Replace Azure CLI with a response queue that records each REST request.
        function global:az {
            param(
                [Parameter(ValueFromRemainingArguments)]
                [object[]]$ArgumentList
            )

            [BillingSubscriptionTestState]::AzureCliCall.Add(@($ArgumentList))
            $global:LASTEXITCODE = [BillingSubscriptionTestState]::AzureCliExitCode
            if ([BillingSubscriptionTestState]::AzureCliResponse.Count -gt 0) {
                return [BillingSubscriptionTestState]::AzureCliResponse.Dequeue()
            }
        }
    }

    AfterEach {
        # Remove the test-only global command and configuration after each case.
        Remove-Item -Path Function:\global:az -ErrorAction SilentlyContinue
        Remove-Variable -Name ScriptConfig -Scope Global -ErrorAction SilentlyContinue
    }

    It 'exposes BillingAccountId as an optional script input' {
        # Inspect the standalone script metadata without executing an Azure query.
        $scriptPath = Join-Path -Path $PSScriptRoot -ChildPath '..\Get-BillingSubscriptions.ps1'
        $command = Get-Command -Name $scriptPath

        $command.Parameters['BillingAccountId'].Attributes.Mandatory | Should -Not -Contain $true
    }

    It 'normalizes bare names and full billing-account resource IDs' {
        # Accept both documented input forms while rejecting partial resource paths.
        ConvertTo-BillingAccountName -BillingAccountId 'account-one:profile-one_2019-05-31' | Should -Be 'account-one:profile-one_2019-05-31'
        ConvertTo-BillingAccountName -BillingAccountId '/providers/Microsoft.Billing/billingAccounts/account-one:profile-one_2019-05-31' | Should -Be 'account-one:profile-one_2019-05-31'
        {
            ConvertTo-BillingAccountName -BillingAccountId '/providers/Microsoft.Billing/billingProfiles/profile-one'
        } | Should -Throw '*BillingAccountId must be*'
    }

    It 'discovers one billing account and requires an explicit choice for multiple accounts' {
        # Resolve the sole accessible billing account returned by Azure CLI discovery.
        [BillingSubscriptionTestState]::AzureCliResponse.Enqueue(@'
[
  {
    "name": "account-one:profile-one_2019-05-31"
  }
]
'@)
        Get-BillingAccountId | Should -Be 'account-one:profile-one_2019-05-31'

        # Reject ambiguous discovery while showing every available billing-account ID.
        [BillingSubscriptionTestState]::AzureCliResponse.Enqueue(@'
[
  {
    "name": "account-one"
  },
  {
    "name": "account-two"
  }
]
'@)
        {
            Get-BillingAccountId
        } | Should -Throw '*Multiple billing accounts are available*account-one*account-two*'
    }

    It 'follows continuation links, skips null records, and returns sorted normalized results' {
        # Queue an out-of-order first page and a second page reached through nextLink.
        [BillingSubscriptionTestState]::AzureCliResponse.Enqueue(@'
{
  "value": [
    {
      "properties": {
        "displayName": "Zulu subscription",
        "subscriptionId": "11111111-1111-1111-1111-111111111111",
        "provisioningTenantId": "22222222-2222-2222-2222-222222222222",
        "billingProfileDisplayName": "Primary Billing Profile",
        "billingProfileName": "billing-profile-one",
        "invoiceSectionDisplayName": "Engineering",
        "productType": "Azure plan",
        "status": "Active",
        "purchaseDate": "2026-01-01T00:00:00Z",
        "termStartDate": "2026-01-01T00:00:00Z",
        "termEndDate": "2027-01-01T00:00:00Z",
        "autoRenew": "On"
      }
    },
    null
  ],
  "nextLink": "https://management.azure.com/next-page"
}
'@)
        [BillingSubscriptionTestState]::AzureCliResponse.Enqueue(@'
{
  "value": [
    {
      "properties": {
        "displayName": "Alpha subscription",
        "subscriptionId": "33333333-3333-3333-3333-333333333333",
        "provisioningTenantId": "44444444-4444-4444-4444-444444444444",
        "billingProfileDisplayName": "Primary Billing Profile",
        "billingProfileName": "billing-profile-one",
        "invoiceSectionDisplayName": "Engineering",
        "productType": "Azure plan",
        "status": "Active",
        "purchaseDate": "2026-01-02T00:00:00Z",
        "termStartDate": "2026-01-02T00:00:00Z",
        "termEndDate": "2027-01-02T00:00:00Z",
        "autoRenew": "Off"
      }
    }
  ]
}
'@)

        # Query both pages and retain the profile function's normalized output shape.
        $result = @(Get-BillingSubscriptions -BillingAccountId 'account-one:profile-one_2019-05-31')
        $firstRequest = ([BillingSubscriptionTestState]::AzureCliCall[0] -join ' ')

        $result.SubscriptionName | Should -Be @('Alpha subscription', 'Zulu subscription')
        $result[0].SubscriptionId | Should -Be '33333333-3333-3333-3333-333333333333'
        $result[0].BillingProfile | Should -Be 'Primary Billing Profile'
        $result[0].InvoiceSection | Should -Be 'Engineering'
        $result[0].AutoRenew | Should -Be 'Off'
        [BillingSubscriptionTestState]::AzureCliCall.Count | Should -Be 2
        $firstRequest | Should -Match 'billingAccounts/account-one:profile-one_2019-05-31/billingSubscriptions\?api-version=2024-04-01'
        $firstRequest | Should -Match 'x-ms-service-tenant-info=true'
    }

    It 'reports malformed billing responses and Azure CLI request failures' {
        # Reject malformed JSON before projecting any subscription result.
        [BillingSubscriptionTestState]::AzureCliResponse.Enqueue('not-json')
        {
            Get-BillingSubscriptions -BillingAccountId 'account-one'
        } | Should -Throw '*Unable to parse the billing subscriptions response*'

        # Surface the Azure CLI error details returned for a failed billing request.
        [BillingSubscriptionTestState]::AzureCliExitCode = 1
        [BillingSubscriptionTestState]::AzureCliResponse.Enqueue('Forbidden')
        {
            Get-BillingSubscriptions -BillingAccountId 'account-one'
        } | Should -Throw '*Unable to retrieve billing subscriptions. Forbidden*'
    }
}
