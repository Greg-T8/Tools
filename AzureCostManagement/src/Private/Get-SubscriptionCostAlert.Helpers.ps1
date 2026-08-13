<#
# -------------------------------------------------------------------------
# Program: Get-SubscriptionCostAlert.Helpers.ps1
# Description: Define private helper functions used by Get-SubscriptionCostAlert.
# Context: ALZ lab - FinOps subscription cost alert module source.
# Author: Greg Tate
# -------------------------------------------------------------------------
#>

$script:SubscriptionCostAlertGetHelpers = {
# Define all private functions required by this public operation.
<#
.SYNOPSIS
Defines the Confirm-SubscriptionCostAlertGetCommandAvailability module function.

.DESCRIPTION
Contains the isolated source definition for the Confirm-SubscriptionCostAlertGetCommandAvailability module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Confirm-SubscriptionCostAlertGetCommandAvailability.ps1
#>
function Confirm-SubscriptionCostAlertGetCommandAvailability {
        # Ensure a required command is available before running the inventory.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$CommandName,

            [Parameter(Mandatory)]
            [string]$FailureMessage
        )

        # Stop with a clear prerequisite error when Azure CLI is unavailable.
        if (-not (Get-Command -Name $CommandName -ErrorAction SilentlyContinue)) {
            throw $FailureMessage
        }
    }

<#
.SYNOPSIS
Defines the Confirm-SubscriptionCostAlertGetInventoryPrerequisite module function.

.DESCRIPTION
Contains the isolated source definition for the Confirm-SubscriptionCostAlertGetInventoryPrerequisite module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Confirm-SubscriptionCostAlertGetInventoryPrerequisite.ps1
#>
function Confirm-SubscriptionCostAlertGetInventoryPrerequisite {
        # Verify that Azure CLI is installed and authenticated for read-only REST queries.
        [CmdletBinding()]
        param()

        Confirm-SubscriptionCostAlertGetCommandAvailability `
            -CommandName 'az' `
            -FailureMessage 'Azure CLI is required. Install it from https://aka.ms/azure-cli.'

        # Confirm that the current terminal session has an authenticated Azure CLI account.
        $null = az account show --output none 2>$null
        if ($LASTEXITCODE -ne 0) {
            throw "Azure CLI is not logged in. Run 'az login' and re-run this script."
        }
    }

<#
.SYNOPSIS
Defines the Get-SubscriptionCostAlertGetAzureSubscription module function.

.DESCRIPTION
Contains the isolated source definition for the Get-SubscriptionCostAlertGetAzureSubscription module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Get-SubscriptionCostAlertGetAzureSubscription.ps1
#>
function Get-SubscriptionCostAlertGetAzureSubscription {
        # Retrieve subscriptions from the current tenant or every tenant visible to the Azure CLI identity.
        [CmdletBinding()]
        param(
            [switch]$AllTenants
        )

        if ($AllTenants) {
            # Refresh subscription metadata and include non-enabled subscriptions across every available tenant.
            $subscriptionJson = az account list `
                --all `
                --refresh `
                --only-show-errors `
                --output json

            if ($LASTEXITCODE -ne 0) {
                throw 'Unable to list Azure CLI subscriptions across all tenants.'
            }

            try {
                return @(($subscriptionJson | Out-String) | ConvertFrom-Json)
            }
            catch {
                throw 'Azure CLI returned an invalid cross-tenant subscription list.'
            }
        }

        # Retrieve the active tenant ID so tenant-scoped subscription records retain report context.
        $currentTenantId = az account show --query tenantId --output tsv 2>$null
        if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($currentTenantId)) {
            throw 'Unable to determine the current Azure CLI tenant.'
        }

        # List current-tenant subscriptions without accessing subscriptions from other tenants.
        $subscriptionJson = az account subscription list `
            --output json `
            2>$null
        if ($LASTEXITCODE -ne 0) {
            throw "Unable to list subscriptions for Azure tenant '$currentTenantId'."
        }

        try {
            $subscriptionResponse = ($subscriptionJson | Out-String) | ConvertFrom-Json
        }
        catch {
            throw "Azure CLI returned an invalid subscription list for tenant '$currentTenantId'."
        }

        # Normalize array and ARM value-wrapped responses to the subscription shape used by the report.
        $subscriptionValue = if ($subscriptionResponse -is [System.Array]) {
            @($subscriptionResponse)
        }
        elseif ($null -ne $subscriptionResponse.PSObject.Properties['value']) {
            @($subscriptionResponse.value)
        }
        else {
            @($subscriptionResponse)
        }

        # Emit only complete tenant-scoped subscription records for subsequent REST queries.
        foreach ($subscription in $subscriptionValue) {
            if ($null -ne $subscription -and -not [string]::IsNullOrWhiteSpace($subscription.subscriptionId)) {
                [pscustomobject]@{
                    id       = $subscription.subscriptionId
                    name     = $subscription.displayName
                    state    = $subscription.state
                    tenantId = $currentTenantId.Trim()
                }
            }
        }
    }

<#
.SYNOPSIS
Defines the Get-SubscriptionCostAlertGetSubscriptionCostAlertRule module function.

.DESCRIPTION
Contains the isolated source definition for the Get-SubscriptionCostAlertGetSubscriptionCostAlertRule module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Get-SubscriptionCostAlertGetSubscriptionCostAlertRule.ps1
#>
function Get-SubscriptionCostAlertGetSubscriptionCostAlertRule {
        # Retrieve scheduled actions and budget configurations for one subscription.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [pscustomobject]$Subscription
        )

        # Build the supported subscription-scope endpoints for alert rule discovery.
        $subscriptionScope = "/subscriptions/$($Subscription.id)"
        $endpointDefinitions = @(
            [pscustomobject]@{
                ResourceType = 'ScheduledAction'
                Url          = "https://management.azure.com$subscriptionScope/providers/Microsoft.CostManagement/scheduledActions?api-version=$($script:SubscriptionCostAlertGetConfig.CostManagementApiVersion)"
            },
            [pscustomobject]@{
                ResourceType = 'Budget'
                Url          = "https://management.azure.com$subscriptionScope/providers/Microsoft.CostManagement/budgets?api-version=$($script:SubscriptionCostAlertGetConfig.CostManagementApiVersion)"
            },
            [pscustomobject]@{
                ResourceType = 'LegacyBudget'
                Url          = "https://management.azure.com$subscriptionScope/providers/Microsoft.Consumption/budgets?api-version=$($script:SubscriptionCostAlertGetConfig.ConsumptionApiVersion)"
            }
        )

        # Track normalized resource keys because legacy budget IDs use a different provider namespace.
        $discoveredResourceKeys = [System.Collections.Generic.HashSet[string]]::new(
            [System.StringComparer]::OrdinalIgnoreCase
        )
        $ruleCount = 0
        $anomalyAlertQuerySucceeded = $true
        $budgetAlertQuerySucceeded = $true
        $hasAnomalyAlert = $false
        $hasBudgetAlert = $false

        # Query each alert rule endpoint and retain errors without blocking remaining endpoint queries.
        foreach ($endpointDefinition in $endpointDefinitions) {
            $queryResult = Invoke-SubscriptionCostAlertGetAzureRestQuery `
                -SubscriptionId $Subscription.id `
                -Url $endpointDefinition.Url `
                -ResourceType $endpointDefinition.ResourceType

            if (-not $queryResult.Succeeded) {
                if ($endpointDefinition.ResourceType -eq 'ScheduledAction') {
                    $anomalyAlertQuerySucceeded = $false
                }
                else {
                    $budgetAlertQuerySucceeded = $false
                }

                New-SubscriptionCostAlertGetInventoryErrorRule `
                    -Subscription $Subscription `
                    -ResourceType $queryResult.ResourceType `
                    -ErrorMessage $queryResult.Error
                continue
            }

            # Convert every scheduled action or unique budget into a report object.
            foreach ($resource in $queryResult.Value) {
                if ($endpointDefinition.ResourceType -eq 'ScheduledAction' -and $resource.kind -eq 'InsightAlert') {
                    $hasAnomalyAlert = $true
                }
                elseif ($endpointDefinition.ResourceType -ne 'ScheduledAction' -and $resource.properties.category -eq 'Cost') {
                    $hasBudgetAlert = $true
                }

                $resourceKey = if ($endpointDefinition.ResourceType -eq 'ScheduledAction') {
                    $resource.id
                }
                else {
                    "Budget/$($resource.name)"
                }

                if (-not $discoveredResourceKeys.Add($resourceKey)) {
                    continue
                }

                $ruleCount += 1

                if ($endpointDefinition.ResourceType -eq 'ScheduledAction') {
                    New-SubscriptionCostAlertGetScheduledActionRule -Subscription $Subscription -ScheduledAction $resource
                }
                else {
                    New-SubscriptionCostAlertGetBudgetRule -Subscription $Subscription -Budget $resource
                }
            }
        }

        # Include required alert types that are absent when their source endpoints were queried successfully.
        if ($anomalyAlertQuerySucceeded -and -not $hasAnomalyAlert) {
            New-SubscriptionCostAlertGetMissingAlertRule `
                -Subscription $Subscription `
                -RuleType 'MissingAnomalyAlert' `
                -ConfigurationSummary 'No subscription-scoped Cost Management InsightAlert is configured.'
        }

        if ($budgetAlertQuerySucceeded -and -not $hasBudgetAlert) {
            New-SubscriptionCostAlertGetMissingAlertRule `
                -Subscription $Subscription `
                -RuleType 'MissingBudgetAlert' `
                -ConfigurationSummary 'No subscription-scoped Cost Management budget is configured.'
        }

        # Make subscriptions without rules visible in the report after all endpoints succeed or fail.
        if ($ruleCount -eq 0) {
            New-SubscriptionCostAlertGetNoRuleInventoryRecord -Subscription $Subscription
        }
    }

<#
.SYNOPSIS
Defines the Get-SubscriptionCostAlertGetSubscriptionMissingCostAlertRule module function.

.DESCRIPTION
Contains the isolated source definition for the Get-SubscriptionCostAlertGetSubscriptionMissingCostAlertRule module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Get-SubscriptionCostAlertGetSubscriptionMissingCostAlertRule.ps1
#>
function Get-SubscriptionCostAlertGetSubscriptionMissingCostAlertRule {
        # Identify required Budget and InsightAlert rules that are absent from one subscription.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [pscustomobject]$Subscription
        )

        # Build the endpoints required to verify anomaly-alert and budget coverage.
        $subscriptionScope = "/subscriptions/$($Subscription.id)"
        $scheduledActionEndpoint = [pscustomobject]@{
            ResourceType = 'ScheduledAction'
            Url          = "https://management.azure.com$subscriptionScope/providers/Microsoft.CostManagement/scheduledActions?api-version=$($script:SubscriptionCostAlertGetConfig.CostManagementApiVersion)"
        }
        $budgetEndpoint = @(
            [pscustomobject]@{
                ResourceType = 'Budget'
                Url          = "https://management.azure.com$subscriptionScope/providers/Microsoft.CostManagement/budgets?api-version=$($script:SubscriptionCostAlertGetConfig.CostManagementApiVersion)"
            }
            [pscustomobject]@{
                ResourceType = 'LegacyBudget'
                Url          = "https://management.azure.com$subscriptionScope/providers/Microsoft.Consumption/budgets?api-version=$($script:SubscriptionCostAlertGetConfig.ConsumptionApiVersion)"
            }
        )

        # Query scheduled actions before determining whether the subscription has an anomaly alert.
        $scheduledActionResult = Invoke-SubscriptionCostAlertGetAzureRestQuery `
            -SubscriptionId $Subscription.id `
            -Url $scheduledActionEndpoint.Url `
            -ResourceType $scheduledActionEndpoint.ResourceType

        if ($scheduledActionResult.Succeeded) {
            $hasAnomalyAlert = @(
                $scheduledActionResult.Value |
                    Where-Object { $_.kind -eq 'InsightAlert' }
            ).Count -gt 0

            if (-not $hasAnomalyAlert) {
                New-SubscriptionCostAlertGetMissingAlertRule `
                    -Subscription $Subscription `
                    -RuleType 'MissingAnomalyAlert' `
                    -ConfigurationSummary 'No subscription-scoped Cost Management InsightAlert is configured.'
            }
        }
        else {
            New-SubscriptionCostAlertGetInventoryErrorRule `
                -Subscription $Subscription `
                -ResourceType $scheduledActionResult.ResourceType `
                -ErrorMessage $scheduledActionResult.Error
        }

        # Query current and legacy budget endpoints before determining whether any budget alert is configured.
        $budgetQuerySucceeded = $true
        $hasBudgetAlert = $false

        foreach ($endpoint in $budgetEndpoint) {
            $budgetResult = Invoke-SubscriptionCostAlertGetAzureRestQuery `
                -SubscriptionId $Subscription.id `
                -Url $endpoint.Url `
                -ResourceType $endpoint.ResourceType

            if ($budgetResult.Succeeded) {
                if ($budgetResult.Value.Count -gt 0) {
                    $hasBudgetAlert = $true
                }
            }
            else {
                $budgetQuerySucceeded = $false
                New-SubscriptionCostAlertGetInventoryErrorRule `
                    -Subscription $Subscription `
                    -ResourceType $budgetResult.ResourceType `
                    -ErrorMessage $budgetResult.Error
            }
        }

        # Report a missing budget only when both budget endpoints were queried successfully.
        if ($budgetQuerySucceeded -and -not $hasBudgetAlert) {
            New-SubscriptionCostAlertGetMissingAlertRule `
                -Subscription $Subscription `
                -RuleType 'MissingBudgetAlert' `
                -ConfigurationSummary 'No subscription-scoped Cost Management budget is configured.'
        }
    }

<#
.SYNOPSIS
Defines the Get-SubscriptionCostAlertGetTargetAzureSubscription module function.

.DESCRIPTION
Contains the isolated source definition for the Get-SubscriptionCostAlertGetTargetAzureSubscription module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Get-SubscriptionCostAlertGetTargetAzureSubscription.ps1
#>
function Get-SubscriptionCostAlertGetTargetAzureSubscription {
        # Retrieve one explicitly requested subscription without changing the active Azure CLI context.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$SubscriptionId
        )

        # Query the exact subscription and retain the normalized report fields used by REST inventory calls.
        $subscriptionJson = az account show `
            --subscription $SubscriptionId `
            --query '{id:id, name:name, state:state, tenantId:tenantId}' `
            --output json `
            2>$null
        if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($subscriptionJson)) {
            throw "Azure subscription '$SubscriptionId' was not found or is not available to the current Azure CLI identity."
        }

        # Reject malformed Azure CLI output before issuing any Cost Management REST queries.
        try {
            $subscription = ($subscriptionJson | Out-String) | ConvertFrom-Json
        }
        catch {
            throw "Azure CLI returned invalid subscription data for '$SubscriptionId'."
        }

        # Ensure the response identifies the requested subscription before returning it to the inventory workflow.
        if ([string]::IsNullOrWhiteSpace($subscription.id) -or
            [string]::IsNullOrWhiteSpace($subscription.name)) {
            throw "Azure CLI returned incomplete subscription data for '$SubscriptionId'."
        }

        return [pscustomobject]@{
            id       = $subscription.id
            name     = $subscription.name
            state    = $subscription.state
            tenantId = $subscription.tenantId
        }
    }

<#
.SYNOPSIS
Defines the Invoke-SubscriptionCostAlertGetAzureRestQuery module function.

.DESCRIPTION
Contains the isolated source definition for the Invoke-SubscriptionCostAlertGetAzureRestQuery module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Invoke-SubscriptionCostAlertGetAzureRestQuery.ps1
#>
function Invoke-SubscriptionCostAlertGetAzureRestQuery {
        # Invoke a subscription-scoped Azure REST GET request without changing the active CLI subscription.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$SubscriptionId,

            [Parameter(Mandatory)]
            [string]$Url,

            [Parameter(Mandatory)]
            [string]$ResourceType
        )

        # Capture Azure CLI output so endpoint failures can be represented in the inventory report.
        $response = & az rest `
            --method get `
            --url $Url `
            --subscription $SubscriptionId `
            --only-show-errors `
            --output json 2>&1

        if ($LASTEXITCODE -ne 0) {
            return [pscustomobject]@{
                Succeeded    = $false
                ResourceType = $ResourceType
                Value        = @()
                Error        = ($response | Out-String).Trim()
            }
        }

        try {
            $parsedResponse = ($response | Out-String) | ConvertFrom-Json
            return [pscustomobject]@{
                Succeeded    = $true
                ResourceType = $ResourceType
                Value        = @($parsedResponse.value | Where-Object { $null -ne $_ })
                Error        = $null
            }
        }
        catch {
            return [pscustomobject]@{
                Succeeded    = $false
                ResourceType = $ResourceType
                Value        = @()
                Error        = "Azure CLI returned invalid JSON: $($_.Exception.Message)"
            }
        }
    }

<#
.SYNOPSIS
Defines the New-SubscriptionCostAlertGetBudgetRule module function.

.DESCRIPTION
Contains the isolated source definition for the New-SubscriptionCostAlertGetBudgetRule module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: New-SubscriptionCostAlertGetBudgetRule.ps1
#>
function New-SubscriptionCostAlertGetBudgetRule {
        # Convert a Cost Management budget or reservation-utilization rule into a normalized object.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [pscustomobject]$Subscription,

            [Parameter(Mandatory)]
            [pscustomobject]$Budget
        )

        # Summarize each budget notification while retaining the complete source configuration.
        $notificationSummary = @()
        $recipientEmail = [System.Collections.Generic.List[string]]::new()

        foreach ($notificationProperty in $Budget.properties.notifications.psobject.Properties) {
            $notification = $notificationProperty.Value
            $notificationEmails = @($notification.contactEmails)

            foreach ($emailAddress in $notificationEmails) {
                if (-not [string]::IsNullOrWhiteSpace($emailAddress)) {
                    $recipientEmail.Add($emailAddress)
                }
            }

            $notificationSummary += "$($notification.thresholdType) $($notification.operator) $($notification.threshold)% (Enabled=$($notification.enabled))"
        }

        # Derive a useful status because budget resources do not expose a dedicated enabled property.
        $budgetEndDate = $Budget.properties.timePeriod.endDate
        $status = if ($budgetEndDate -and ([DateTime]$budgetEndDate -lt [DateTime]::UtcNow)) {
            'Expired'
        }
        else {
            'Active'
        }
        $ruleType = if ($Budget.properties.category -eq 'ReservationUtilization') {
            'ReservationUtilizationAlert'
        }
        else {
            'Budget'
        }
        $configurationSummary = "Amount=$($Budget.properties.amount); TimeGrain=$($Budget.properties.timeGrain); Start=$($Budget.properties.timePeriod.startDate); End=$budgetEndDate; Notifications=$($notificationSummary -join ', ')"

        return New-SubscriptionCostAlertGetInventoryRuleRecord `
            -Subscription $Subscription `
            -RuleType $ruleType `
            -RuleName $Budget.name `
            -DisplayName $Budget.name `
            -Status $status `
            -Scope $Budget.properties.scope `
            -NotificationEmail $null `
            -RecipientEmail (($recipientEmail | Select-Object -Unique) -join '; ') `
            -ConfigurationSummary $configurationSummary `
            -Configuration $Budget.properties `
            -ErrorMessage $null
    }

<#
.SYNOPSIS
Defines the New-SubscriptionCostAlertGetInventoryErrorRule module function.

.DESCRIPTION
Contains the isolated source definition for the New-SubscriptionCostAlertGetInventoryErrorRule module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: New-SubscriptionCostAlertGetInventoryErrorRule.ps1
#>
function New-SubscriptionCostAlertGetInventoryErrorRule {
        # Emit a report row when one endpoint cannot be queried for a subscription.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [pscustomobject]$Subscription,

            [Parameter(Mandatory)]
            [string]$ResourceType,

            [Parameter(Mandatory)]
            [string]$ErrorMessage
        )

        return New-SubscriptionCostAlertGetInventoryRuleRecord `
            -Subscription $Subscription `
            -RuleType "$ResourceType`Error" `
            -RuleName $null `
            -DisplayName $null `
            -Status 'Error' `
            -Scope "/subscriptions/$($Subscription.id)" `
            -NotificationEmail $null `
            -RecipientEmail $null `
            -ConfigurationSummary 'Endpoint query failed.' `
            -Configuration $null `
            -ErrorMessage $ErrorMessage
    }

<#
.SYNOPSIS
Defines the New-SubscriptionCostAlertGetInventoryRuleRecord module function.

.DESCRIPTION
Contains the isolated source definition for the New-SubscriptionCostAlertGetInventoryRuleRecord module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: New-SubscriptionCostAlertGetInventoryRuleRecord.ps1
#>
function New-SubscriptionCostAlertGetInventoryRuleRecord {
        # Create a pipeline-friendly rule record with a concise default display configuration.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [pscustomobject]$Subscription,

            [Parameter(Mandatory)]
            [string]$RuleType,

            [string]$RuleName,

            [string]$DisplayName,

            [string]$Status,

            [string]$Scope,

            [string]$NotificationEmail,

            [string]$RecipientEmail,

            [Parameter(Mandatory)]
            [string]$ConfigurationSummary,

            [AllowNull()]
            [object]$Configuration,

            [AllowNull()]
            [string]$ErrorMessage
        )

        # Define the report data before applying a default console display property set.
        $ruleRecord = [pscustomobject][ordered]@{
            SubscriptionName     = $Subscription.name
            SubscriptionId       = $Subscription.id
            SubscriptionState    = $Subscription.state
            TenantId             = $Subscription.tenantId
            RuleType             = $RuleType
            RuleName             = $RuleName
            DisplayName          = $DisplayName
            Status               = $Status
            Scope                = $Scope
            NotificationEmail    = $NotificationEmail
            RecipientEmail       = $RecipientEmail
            ConfigurationSummary = $ConfigurationSummary
            Error                = $ErrorMessage
            Configuration        = $Configuration
        }

        # Keep console output compact while retaining every property for pipeline consumers.
        $displayProperties = [string[]]@(
            'SubscriptionName',
            'SubscriptionId',
            'RuleType',
            'RuleName',
            'Status',
            'RecipientEmail',
            'ConfigurationSummary',
            'Error'
        )
        $defaultDisplayPropertySet = [System.Management.Automation.PSPropertySet]::new(
            'DefaultDisplayPropertySet',
            $displayProperties
        )
        $standardMembers = [System.Management.Automation.PSMemberInfo[]]@(
            $defaultDisplayPropertySet
        )
        $ruleRecord | Add-Member `
            -MemberType MemberSet `
            -Name PSStandardMembers `
            -Value $standardMembers

        return $ruleRecord
    }

<#
.SYNOPSIS
Defines the New-SubscriptionCostAlertGetMissingAlertRule module function.

.DESCRIPTION
Contains the isolated source definition for the New-SubscriptionCostAlertGetMissingAlertRule module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: New-SubscriptionCostAlertGetMissingAlertRule.ps1
#>
function New-SubscriptionCostAlertGetMissingAlertRule {
        # Emit a report row that identifies one required cost-alert type absent from a subscription.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [pscustomobject]$Subscription,

            [Parameter(Mandatory)]
            [string]$RuleType,

            [Parameter(Mandatory)]
            [string]$ConfigurationSummary
        )

        return New-SubscriptionCostAlertGetInventoryRuleRecord `
            -Subscription $Subscription `
            -RuleType $RuleType `
            -RuleName '<missing>' `
            -DisplayName $null `
            -Status 'Missing' `
            -Scope "/subscriptions/$($Subscription.id)" `
            -NotificationEmail $null `
            -RecipientEmail $null `
            -ConfigurationSummary $ConfigurationSummary `
            -Configuration $null `
            -ErrorMessage $null
    }

<#
.SYNOPSIS
Defines the New-SubscriptionCostAlertGetNoRuleInventoryRecord module function.

.DESCRIPTION
Contains the isolated source definition for the New-SubscriptionCostAlertGetNoRuleInventoryRecord module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: New-SubscriptionCostAlertGetNoRuleInventoryRecord.ps1
#>
function New-SubscriptionCostAlertGetNoRuleInventoryRecord {
        # Emit a report row when no scheduled actions or budgets are found for a subscription.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [pscustomobject]$Subscription
        )

        return New-SubscriptionCostAlertGetInventoryRuleRecord `
            -Subscription $Subscription `
            -RuleType 'NoRules' `
            -RuleName '<missing>' `
            -DisplayName $null `
            -Status $null `
            -Scope "/subscriptions/$($Subscription.id)" `
            -NotificationEmail $null `
            -RecipientEmail $null `
            -ConfigurationSummary 'No subscription-scoped scheduled actions or budgets found.' `
            -Configuration $null `
            -ErrorMessage $null
    }

<#
.SYNOPSIS
Defines the New-SubscriptionCostAlertGetScheduledActionRule module function.

.DESCRIPTION
Contains the isolated source definition for the New-SubscriptionCostAlertGetScheduledActionRule module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: New-SubscriptionCostAlertGetScheduledActionRule.ps1
#>
function New-SubscriptionCostAlertGetScheduledActionRule {
        # Convert a Cost Management scheduled action into a normalized alert rule object.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [pscustomobject]$Subscription,

            [Parameter(Mandatory)]
            [pscustomobject]$ScheduledAction
        )

        # Classify anomaly alerts separately from scheduled email reports.
        $ruleType = if ($ScheduledAction.kind -eq 'InsightAlert') {
            'AnomalyAlert'
        }
        elseif ($ScheduledAction.kind -eq 'Email') {
            'ScheduledEmail'
        }
        else {
            'ScheduledAction'
        }
        $recipientEmail = @($ScheduledAction.properties.notification.to) -join '; '
        $schedule = $ScheduledAction.properties.schedule
        $configurationSummary = "Frequency=$($schedule.frequency); Start=$($schedule.startDate); End=$($schedule.endDate); View=$($ScheduledAction.properties.viewId)"

        return New-SubscriptionCostAlertGetInventoryRuleRecord `
            -Subscription $Subscription `
            -RuleType $ruleType `
            -RuleName $ScheduledAction.name `
            -DisplayName $ScheduledAction.properties.displayName `
            -Status $ScheduledAction.properties.status `
            -Scope $ScheduledAction.properties.scope `
            -NotificationEmail $ScheduledAction.properties.notificationEmail `
            -RecipientEmail $recipientEmail `
            -ConfigurationSummary $configurationSummary `
            -Configuration $ScheduledAction.properties `
            -ErrorMessage $null
    }

}
