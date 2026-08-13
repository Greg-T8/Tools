<#
# -------------------------------------------------------------------------
# Program: Set-SubscriptionCostAlert.Helpers.ps1
# Description: Define private helper functions used by Set-SubscriptionCostAlert.
# Context: ALZ lab - FinOps subscription cost alert module source.
# Author: Greg Tate
# -------------------------------------------------------------------------
#>

$script:SubscriptionCostAlertSetHelpers = {
# Define all private functions required by this public operation.
<#
.SYNOPSIS
Defines the Confirm-SubscriptionCostAlertSetAnomalyAlertResource module function.

.DESCRIPTION
Contains the isolated source definition for the Confirm-SubscriptionCostAlertSetAnomalyAlertResource module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Confirm-SubscriptionCostAlertSetAnomalyAlertResource.ps1
#>
function Confirm-SubscriptionCostAlertSetAnomalyAlertResource {
        # Ensure the retrieved scheduled action is an editable anomaly alert.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [pscustomobject]$AnomalyAlert
        )

        # Verify the scheduled action is the intended anomaly alert and has its recipient collection.
        if ($AnomalyAlert.kind -ne 'InsightAlert' -or
            $null -eq $AnomalyAlert.properties.notification -or
            $null -eq $AnomalyAlert.properties.notification.to) {
            throw 'The requested anomaly alert is not an InsightAlert with notification recipients.'
        }
    }

<#
.SYNOPSIS
Defines the Confirm-SubscriptionCostAlertSetBudgetAlertResource module function.

.DESCRIPTION
Contains the isolated source definition for the Confirm-SubscriptionCostAlertSetBudgetAlertResource module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Confirm-SubscriptionCostAlertSetBudgetAlertResource.ps1
#>
function Confirm-SubscriptionCostAlertSetBudgetAlertResource {
        # Ensure the retrieved budget contains editable notification recipients.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [pscustomobject]$BudgetAlert
        )

        # Verify the budget contains one or more editable notifications.
        if ($BudgetAlert.properties.category -ne 'Cost' -or
            $null -eq $BudgetAlert.properties.notifications -or
            $BudgetAlert.properties.notifications.psobject.Properties.Count -eq 0) {
            throw 'The requested budget alert is not a Cost budget with notification recipients.'
        }
    }

<#
.SYNOPSIS
Defines the Confirm-SubscriptionCostAlertSetCommandAvailability module function.

.DESCRIPTION
Contains the isolated source definition for the Confirm-SubscriptionCostAlertSetCommandAvailability module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Confirm-SubscriptionCostAlertSetCommandAvailability.ps1
#>
function Confirm-SubscriptionCostAlertSetCommandAvailability {
        # Ensure that a required command is installed before the update starts.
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
Defines the Confirm-SubscriptionCostAlertSetUpdatePrerequisite module function.

.DESCRIPTION
Contains the isolated source definition for the Confirm-SubscriptionCostAlertSetUpdatePrerequisite module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Confirm-SubscriptionCostAlertSetUpdatePrerequisite.ps1
#>
function Confirm-SubscriptionCostAlertSetUpdatePrerequisite {
        # Verify Azure CLI availability and an authenticated account before reading alerts.
        [CmdletBinding()]
        param()

        Confirm-SubscriptionCostAlertSetCommandAvailability `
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
Defines the ConvertTo-SubscriptionCostAlertSetEmailAddressList module function.

.DESCRIPTION
Contains the isolated source definition for the ConvertTo-SubscriptionCostAlertSetEmailAddressList module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: ConvertTo-SubscriptionCostAlertSetEmailAddressList.ps1
#>
function ConvertTo-SubscriptionCostAlertSetEmailAddressList {
        # Normalize and de-duplicate one or more recipient values without changing their order.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [object]$EmailAddress
        )

        # Track addresses case-insensitively because Cost Management recipient matching is email based.
        $emailAddressList = [System.Collections.Generic.List[string]]::new()
        $seenEmailAddress = [System.Collections.Generic.HashSet[string]]::new(
            [System.StringComparer]::OrdinalIgnoreCase
        )

        # Convert every supplied scalar or array element into a unique plain email address.
        foreach ($emailAddressItem in @($EmailAddress)) {
            if ($emailAddressItem -isnot [string]) {
                throw 'EmailRecipient values must be strings.'
            }

            $normalizedEmailAddress = ConvertTo-SubscriptionCostAlertSetNormalizedEmailAddress `
                -EmailAddress $emailAddressItem
            if ($seenEmailAddress.Add($normalizedEmailAddress)) {
                $emailAddressList.Add($normalizedEmailAddress)
            }
        }

        # Reject an empty array because both Cost Management alert types require recipients.
        if ($emailAddressList.Count -eq 0) {
            throw 'EmailRecipient must contain at least one email address.'
        }

        return $emailAddressList.ToArray()
    }

<#
.SYNOPSIS
Defines the ConvertTo-SubscriptionCostAlertSetNormalizedEmailAddress module function.

.DESCRIPTION
Contains the isolated source definition for the ConvertTo-SubscriptionCostAlertSetNormalizedEmailAddress module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: ConvertTo-SubscriptionCostAlertSetNormalizedEmailAddress.ps1
#>
function ConvertTo-SubscriptionCostAlertSetNormalizedEmailAddress {
        # Convert one supported recipient value to the plain address stored by Cost Management.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$EmailAddress
        )

        # Reject blank addresses before they are added to an Azure alert.
        $normalizedEmailAddress = $EmailAddress.Trim()
        if ([string]::IsNullOrWhiteSpace($normalizedEmailAddress)) {
            throw 'EmailRecipient cannot contain a blank email address.'
        }

        # Accept Exchange-style SMTP prefixes while rejecting unsupported proxy-address types.
        if ($normalizedEmailAddress -match '^(?i:smtp):') {
            $normalizedEmailAddress = $normalizedEmailAddress.Substring(
                $normalizedEmailAddress.IndexOf(':') + 1
            ).Trim()
        }
        elseif ($normalizedEmailAddress -match '^[^@\s:]+:') {
            throw "EmailRecipient '$EmailAddress' uses an unsupported address type. Cost Management accepts plain addresses or SMTP:address."
        }

        # Ensure the optional SMTP prefix was followed by an address.
        if ([string]::IsNullOrWhiteSpace($normalizedEmailAddress)) {
            throw "EmailRecipient '$EmailAddress' does not contain an email address."
        }

        return $normalizedEmailAddress
    }

<#
.SYNOPSIS
Defines the Get-SubscriptionCostAlertSetCostManagementResource module function.

.DESCRIPTION
Contains the isolated source definition for the Get-SubscriptionCostAlertSetCostManagementResource module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Get-SubscriptionCostAlertSetCostManagementResource.ps1
#>
function Get-SubscriptionCostAlertSetCostManagementResource {
        # Retrieve one existing Cost Management resource as a PowerShell object.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [ValidateSet('AnomalyAlert', 'BudgetAlert')]
            [string]$ResourceType,

            [Parameter(Mandatory)]
            [string]$Url
        )

        # Request the exact resource instead of listing every alert in the subscription.
        $resourceOutput = & az rest `
            --method get `
            --url $Url `
            --only-show-errors `
            2>&1
        if ($LASTEXITCODE -ne 0) {
            $errorMessage = ($resourceOutput | Out-String).Trim()
            throw "Unable to retrieve ${ResourceType}: $errorMessage"
        }

        # Convert the Azure CLI response into an object that can be safely projected for a PUT update.
        try {
            return ($resourceOutput | Out-String) | ConvertFrom-Json
        }
        catch {
            throw "Azure CLI returned invalid $ResourceType data."
        }
    }

<#
.SYNOPSIS
Defines the Get-SubscriptionCostAlertSetSubscriptionDisplayName module function.

.DESCRIPTION
Contains the isolated source definition for the Get-SubscriptionCostAlertSetSubscriptionDisplayName module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Get-SubscriptionCostAlertSetSubscriptionDisplayName.ps1
#>
function Get-SubscriptionCostAlertSetSubscriptionDisplayName {
        # Retrieve the display name used by the standard budget-alert deployment.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$SubscriptionId
        )

        # Query the requested subscription without changing the active Azure CLI context.
        $subscriptionDisplayName = az account show `
            --subscription $SubscriptionId `
            --query name `
            --output tsv
        if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($subscriptionDisplayName)) {
            throw "Unable to determine the display name for Azure subscription '$SubscriptionId'."
        }

        return $subscriptionDisplayName.Trim()
    }

<#
.SYNOPSIS
Defines the Invoke-SubscriptionCostAlertSetCostManagementResourceUpdate module function.

.DESCRIPTION
Contains the isolated source definition for the Invoke-SubscriptionCostAlertSetCostManagementResourceUpdate module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Invoke-SubscriptionCostAlertSetCostManagementResourceUpdate.ps1
#>
function Invoke-SubscriptionCostAlertSetCostManagementResourceUpdate {
        # Send a projected resource body through Azure CLI without PowerShell JSON-quoting loss.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [System.Collections.IDictionary]$Body,

            [Parameter(Mandatory)]
            [string]$Url
        )

        # Persist the typed request body temporarily because Azure CLI reads @file JSON reliably.
        $bodyFile = New-TemporaryFile -WhatIf:$false
        try {
            $Body |
                ConvertTo-Json -Depth 20 |
                Set-Content `
                    -LiteralPath $bodyFile.FullName `
                    -Encoding utf8 `
                    -WhatIf:$false

            # Update the exact resource and surface any Azure API failure to the caller.
            $updateOutput = & az rest `
                --method put `
                --url $Url `
                --body "@$($bodyFile.FullName)" `
                --headers 'Content-Type=application/json' `
                --only-show-errors `
                --output none `
                2>&1
            if ($LASTEXITCODE -ne 0) {
                $errorMessage = ($updateOutput | Out-String).Trim()
                throw "Azure CLI could not update the Cost Management alert: $errorMessage"
            }
        }
        finally {
            # Remove the temporary request body even when the Azure API rejects the update.
            Remove-Item `
                -LiteralPath $bodyFile.FullName `
                -Force `
                -ErrorAction SilentlyContinue `
                -WhatIf:$false
        }
    }

<#
.SYNOPSIS
Defines the New-SubscriptionCostAlertSetAlertConfig module function.

.DESCRIPTION
Contains the isolated source definition for the New-SubscriptionCostAlertSetAlertConfig module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: New-SubscriptionCostAlertSetAlertConfig.ps1
#>
function New-SubscriptionCostAlertSetAlertConfig {
        # Build exact resource URLs for the standard or caller-specified alert names.
        [CmdletBinding()]
        param()

        # Use the subscription display name when the standard budget name was not overridden.
        $effectiveBudgetName = if ([string]::IsNullOrWhiteSpace($BudgetName)) {
            Get-SubscriptionCostAlertSetSubscriptionDisplayName -SubscriptionId $SubscriptionId
        }
        else {
            $BudgetName
        }
        $escapedActionName = [System.Uri]::EscapeDataString($ActionName)
        $escapedBudgetName = [System.Uri]::EscapeDataString($effectiveBudgetName)
        $subscriptionScope = "/subscriptions/$SubscriptionId"

        # Return the resource names and fully scoped REST endpoints used for validation and updates.
        return [pscustomobject]@{
            ActionName        = $ActionName
            AnomalyAlertUrl   = "https://management.azure.com$subscriptionScope/providers/Microsoft.CostManagement/scheduledActions/${escapedActionName}?api-version=$($script:SubscriptionCostAlertSetConfig.CostManagementApiVersion)"
            BudgetAlertUrl    = "https://management.azure.com$subscriptionScope/providers/Microsoft.CostManagement/budgets/${escapedBudgetName}?api-version=$($script:SubscriptionCostAlertSetConfig.CostManagementApiVersion)"
            BudgetName        = $effectiveBudgetName
            SubscriptionId    = $SubscriptionId
        }
    }

<#
.SYNOPSIS
Defines the New-SubscriptionCostAlertSetAlertUpdateResult module function.

.DESCRIPTION
Contains the isolated source definition for the New-SubscriptionCostAlertSetAlertUpdateResult module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: New-SubscriptionCostAlertSetAlertUpdateResult.ps1
#>
function New-SubscriptionCostAlertSetAlertUpdateResult {
        # Return one consistent result object for anomaly and budget recipient operations.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$AlertName,

            [Parameter(Mandatory)]
            [ValidateSet('AnomalyAlert', 'BudgetAlert')]
            [string]$AlertType,

            [Parameter(Mandatory)]
            [string[]]$EmailAddress,

            [Parameter(Mandatory)]
            [string[]]$PreviousEmailAddress,

            [Parameter(Mandatory)]
            [ValidateSet('Updated', 'Unchanged', 'WhatIf')]
            [string]$Status,

            [pscustomobject]$BudgetState
        )

        # Emit a concise result while retaining before-and-after recipient collections for automation.
        $result = [ordered]@{
            AlertName              = $AlertName
            AlertType              = $AlertType
            EmailRecipient         = $EmailAddress
            PreviousEmailRecipient = $PreviousEmailAddress
            Status                 = $Status
            SubscriptionId         = $SubscriptionId
        }

        # Include the resulting budget configuration only for budget-alert operations.
        if ($null -ne $BudgetState) {
            $result.BudgetAmount      = $BudgetState.BudgetAmount
            $result.ActualEnabled     = $BudgetState.ActualEnabled
            $result.ActualPercent     = $BudgetState.ActualPercent
            $result.ForecastedEnabled = $BudgetState.ForecastedEnabled
            $result.ForecastedPercent = $BudgetState.ForecastedPercent
        }

        return [pscustomobject]$result
    }

<#
.SYNOPSIS
Defines the New-SubscriptionCostAlertSetBudgetUpdateBody module function.

.DESCRIPTION
Contains the isolated source definition for the New-SubscriptionCostAlertSetBudgetUpdateBody module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: New-SubscriptionCostAlertSetBudgetUpdateBody.ps1
#>
function New-SubscriptionCostAlertSetBudgetUpdateBody {
        # Project a budget into the writable API shape while retaining its existing settings.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [pscustomobject]$Budget,

            [string[]]$EmailAddress
        )

        # Apply a requested recipient list to every existing budget notification.
        if ($PSBoundParameters.ContainsKey('EmailAddress')) {
            foreach ($notificationProperty in $Budget.properties.notifications.psobject.Properties) {
                $notificationProperty.Value.contactEmails = $EmailAddress
            }
        }
        $property = [ordered]@{
            amount        = $Budget.properties.amount
            category      = $Budget.properties.category
            notifications = $Budget.properties.notifications
            timeGrain     = $Budget.properties.timeGrain
            timePeriod    = $Budget.properties.timePeriod
        }

        # Preserve the optional budget filter when the current budget defines one.
        if ($null -ne $Budget.properties.filter) {
            $property.filter = $Budget.properties.filter
        }

        # Include the current entity tag so a concurrent configuration edit is not overwritten.
        $body = [ordered]@{
            properties = $property
        }
        if (-not [string]::IsNullOrWhiteSpace($Budget.eTag)) {
            $body.eTag = $Budget.eTag
        }

        return $body
    }

<#
.SYNOPSIS
Defines the New-SubscriptionCostAlertSetBudgetChange module function.

.DESCRIPTION
Creates a normalized description of the budget settings requested by the caller.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: New-SubscriptionCostAlertSetBudgetChange.ps1
#>
function New-SubscriptionCostAlertSetBudgetChange {
        # Retain parameter-presence metadata so omitted settings remain unchanged.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [bool]$HasBudgetAmount,

            [Parameter(Mandatory)]
            [int]$BudgetAmount,

            [Parameter(Mandatory)]
            [bool]$HasActualPercent,

            [Parameter(Mandatory)]
            [int]$ActualPercent,

            [Parameter(Mandatory)]
            [bool]$HasForecastedPercent,

            [Parameter(Mandatory)]
            [int]$ForecastedPercent,

            [Parameter(Mandatory)]
            [bool]$DisableActual,

            [Parameter(Mandatory)]
            [bool]$DisableForecasted
        )

        # Return a value object that distinguishes an omitted value from a supplied default.
        return [pscustomobject]@{
            ActualPercent          = $ActualPercent
            BudgetAmount          = $BudgetAmount
            DisableActual         = $DisableActual
            DisableForecasted     = $DisableForecasted
            ForecastedPercent     = $ForecastedPercent
            HasActualPercent      = $HasActualPercent
            HasBudgetAmount       = $HasBudgetAmount
            HasForecastedPercent  = $HasForecastedPercent
        }
    }

<#
.SYNOPSIS
Defines the Get-SubscriptionCostAlertSetBudgetNotification module function.

.DESCRIPTION
Finds the unique Actual or Forecasted notification configured on a budget.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Get-SubscriptionCostAlertSetBudgetNotification.ps1
#>
function Get-SubscriptionCostAlertSetBudgetNotification {
        # Locate a single condition safely because one requested percentage cannot target duplicates.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [pscustomobject]$Budget,

            [Parameter(Mandatory)]
            [ValidateSet('Actual', 'Forecasted')]
            [string]$ThresholdType
        )

        # Filter notification properties by their native Cost Management threshold type.
        $notification = @(
            $Budget.properties.notifications.psobject.Properties |
                Where-Object { $_.Value.thresholdType -ieq $ThresholdType }
        )
        if ($notification.Count -gt 1) {
            throw "Budget contains more than one $ThresholdType notification. Update it manually so this command has one unambiguous target."
        }

        if ($notification.Count -eq 1) {
            return $notification[0]
        }
    }

<#
.SYNOPSIS
Defines the Get-SubscriptionCostAlertSetBudgetState module function.

.DESCRIPTION
Returns the budget amount and current Actual and Forecasted notification state.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Get-SubscriptionCostAlertSetBudgetState.ps1
#>
function Get-SubscriptionCostAlertSetBudgetState {
        # Project the requested budget fields into a stable result-object shape.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [pscustomobject]$Budget
        )

        # Resolve each supported notification condition before reading its settings.
        $actualNotification = @(Get-SubscriptionCostAlertSetBudgetNotification `
                -Budget $Budget `
                -ThresholdType 'Actual')
        $forecastedNotification = @(Get-SubscriptionCostAlertSetBudgetNotification `
                -Budget $Budget `
                -ThresholdType 'Forecasted')

        # Return null condition fields when a budget intentionally omits that alert type.
        return [pscustomobject]@{
            ActualEnabled     = if ($actualNotification.Count -eq 1) { $actualNotification[0].Value.enabled } else { $null }
            ActualPercent     = if ($actualNotification.Count -eq 1) { $actualNotification[0].Value.threshold } else { $null }
            BudgetAmount      = $Budget.properties.amount
            ForecastedEnabled = if ($forecastedNotification.Count -eq 1) { $forecastedNotification[0].Value.enabled } else { $null }
            ForecastedPercent = if ($forecastedNotification.Count -eq 1) { $forecastedNotification[0].Value.threshold } else { $null }
        }
    }

<#
.SYNOPSIS
Defines the New-SubscriptionCostAlertSetBudgetNotification module function.

.DESCRIPTION
Creates one Cost Management budget notification for an absent condition.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: New-SubscriptionCostAlertSetBudgetNotification.ps1
#>
function New-SubscriptionCostAlertSetBudgetNotification {
        # Create the minimal writable notification shape for a requested missing condition.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string[]]$EmailAddress,

            [Parameter(Mandatory)]
            [int]$Percent,

            [Parameter(Mandatory)]
            [ValidateSet('Actual', 'Forecasted')]
            [string]$ThresholdType,

            [Parameter(Mandatory)]
            [bool]$Disabled
        )

        # Use the Cost Management operator expected for each supported threshold type.
        $operator = if ($ThresholdType -eq 'Actual') {
            'GreaterThan'
        }
        else {
            'GreaterThanOrEqualTo'
        }

        return [pscustomobject]@{
            contactEmails = $EmailAddress
            enabled       = -not $Disabled
            locale        = 'en-us'
            operator      = $operator
            threshold     = $Percent
            thresholdType = $ThresholdType
        }
    }

<#
.SYNOPSIS
Defines the Get-SubscriptionCostAlertSetBudgetNotificationName module function.

.DESCRIPTION
Creates an unused notification key for a newly added budget condition.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Get-SubscriptionCostAlertSetBudgetNotificationName.ps1
#>
function Get-SubscriptionCostAlertSetBudgetNotificationName {
        # Generate a readable key without colliding with another existing notification.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [pscustomobject]$Budget,

            [Parameter(Mandatory)]
            [int]$Percent,

            [Parameter(Mandatory)]
            [ValidateSet('Actual', 'Forecasted')]
            [string]$ThresholdType
        )

        # Append a numeric suffix only when a custom notification already owns the natural key.
        $baseName = "$ThresholdType`At$Percent`Percent"
        $name = $baseName
        $suffix = 2
        while ($Budget.properties.notifications.psobject.Properties.Name -contains $name) {
            $name = "$baseName-$suffix"
            $suffix++
        }

        return $name
    }

<#
.SYNOPSIS
Defines the Set-SubscriptionCostAlertSetBudgetCondition module function.

.DESCRIPTION
Updates or creates one Actual or Forecasted budget notification condition.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Set-SubscriptionCostAlertSetBudgetCondition.ps1
#>
function Set-SubscriptionCostAlertSetBudgetCondition {
        # Apply only settings explicitly requested for the selected condition type.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [pscustomobject]$Budget,

            [Parameter(Mandatory)]
            [bool]$Disable,

            [Parameter(Mandatory)]
            [string[]]$EmailAddress,

            [Parameter(Mandatory)]
            [bool]$HasPercent,

            [Parameter(Mandatory)]
            [int]$Percent,

            [Parameter(Mandatory)]
            [ValidateSet('Actual', 'Forecasted')]
            [string]$ThresholdType
        )

        # Leave an absent condition untouched unless a requested percentage supplies its definition.
        $notification = @(Get-SubscriptionCostAlertSetBudgetNotification `
                -Budget $Budget `
                -ThresholdType $ThresholdType)
        if ($notification.Count -eq 0) {
            if (-not $HasPercent) {
                return $false
            }

            # Add a missing condition with the requested threshold and the budget's normalized recipients.
            $notificationName = Get-SubscriptionCostAlertSetBudgetNotificationName `
                -Budget $Budget `
                -Percent $Percent `
                -ThresholdType $ThresholdType
            $notificationValue = New-SubscriptionCostAlertSetBudgetNotification `
                -EmailAddress $EmailAddress `
                -Percent $Percent `
                -ThresholdType $ThresholdType `
                -Disabled $Disable
            $Budget.properties.notifications |
                Add-Member `
                    -MemberType NoteProperty `
                    -Name $notificationName `
                    -Value $notificationValue
            return $true
        }

        # Change the existing threshold and/or disable state without altering unrequested properties.
        $changed = $false
        if ($HasPercent -and $notification[0].Value.threshold -ne $Percent) {
            $notification[0].Value.threshold = $Percent
            $changed = $true
        }
        if ($Disable -and $notification[0].Value.enabled -ne $false) {
            $notification[0].Value.enabled = $false
            $changed = $true
        }

        return $changed
    }

<#
.SYNOPSIS
Defines the New-SubscriptionCostAlertSetRecipientChange module function.

.DESCRIPTION
Contains the isolated source definition for the New-SubscriptionCostAlertSetRecipientChange module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: New-SubscriptionCostAlertSetRecipientChange.ps1
#>
function New-SubscriptionCostAlertSetRecipientChange {
        # Translate replacement or Add/Remove syntax into one normalized recipient operation.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [object]$EmailRecipient
        )

        # Treat a hashtable as an incremental update and validate its supported keys.
        if ($EmailRecipient -is [System.Collections.IDictionary]) {
            $hasAdd = $false
            $hasRemove = $false

            foreach ($key in $EmailRecipient.Keys) {
                if ([string]$key -ieq 'Add') {
                    $hasAdd = $true
                }
                elseif ([string]$key -ieq 'Remove') {
                    $hasRemove = $true
                }
                else {
                    throw "EmailRecipient supports only the Add and Remove keys. '$key' is not supported."
                }
            }

            # Require at least one populated delta operation.
            if (-not $hasAdd -and -not $hasRemove) {
                throw 'EmailRecipient hashtable must specify Add, Remove, or both.'
            }

            $addEmailAddress = if ($hasAdd) {
                @(ConvertTo-SubscriptionCostAlertSetEmailAddressList -EmailAddress $EmailRecipient['Add'])
            }
            else {
                @()
            }
            $removeEmailAddress = if ($hasRemove) {
                @(ConvertTo-SubscriptionCostAlertSetEmailAddressList -EmailAddress $EmailRecipient['Remove'])
            }
            else {
                @()
            }

            # Avoid ambiguous intent when the same address appears in both delta lists.
            foreach ($emailAddress in $addEmailAddress) {
                if ($removeEmailAddress -contains $emailAddress) {
                    throw "EmailRecipient cannot add and remove '$emailAddress' in the same operation."
                }
            }

            return [pscustomobject]@{
                AddEmailAddress    = [string[]]$addEmailAddress
                Mode               = 'Modify'
                RemoveEmailAddress = [string[]]$removeEmailAddress
                ReplaceEmailAddress = @()
            }
        }

        # Treat direct string or array input as a full replacement of recipient addresses.
        return [pscustomobject]@{
            AddEmailAddress     = @()
            Mode                = 'Replace'
            RemoveEmailAddress  = @()
            ReplaceEmailAddress = [string[]]@(ConvertTo-SubscriptionCostAlertSetEmailAddressList -EmailAddress $EmailRecipient)
        }
    }

<#
.SYNOPSIS
Defines the New-SubscriptionCostAlertSetScheduledActionUpdateBody module function.

.DESCRIPTION
Contains the isolated source definition for the New-SubscriptionCostAlertSetScheduledActionUpdateBody module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: New-SubscriptionCostAlertSetScheduledActionUpdateBody.ps1
#>
function New-SubscriptionCostAlertSetScheduledActionUpdateBody {
        # Project an anomaly alert into the writable API shape while retaining its existing settings.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [pscustomobject]$ScheduledAction,

            [Parameter(Mandatory)]
            [string[]]$EmailAddress
        )

        # Update only the recipient array on the retrieved notification configuration.
        $ScheduledAction.properties.notification.to = $EmailAddress
        $property = [ordered]@{
            displayName  = $ScheduledAction.properties.displayName
            notification = $ScheduledAction.properties.notification
            schedule     = $ScheduledAction.properties.schedule
            status       = $ScheduledAction.properties.status
            viewId       = $ScheduledAction.properties.viewId
        }

        # Preserve optional writable settings when the existing scheduled action uses them.
        if ($null -ne $ScheduledAction.properties.fileDestination) {
            $property.fileDestination = $ScheduledAction.properties.fileDestination
        }
        if (-not [string]::IsNullOrWhiteSpace($ScheduledAction.properties.notificationEmail)) {
            $property.notificationEmail = $ScheduledAction.properties.notificationEmail
        }

        # Include the current entity tag so a concurrent configuration edit is not overwritten.
        $body = [ordered]@{
            kind       = $ScheduledAction.kind
            properties = $property
        }
        if (-not [string]::IsNullOrWhiteSpace($ScheduledAction.eTag)) {
            $body.eTag = $ScheduledAction.eTag
        }

        return $body
    }

<#
.SYNOPSIS
Defines the New-SubscriptionCostAlertSetUpdatedEmailAddress module function.

.DESCRIPTION
Contains the isolated source definition for the New-SubscriptionCostAlertSetUpdatedEmailAddress module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: New-SubscriptionCostAlertSetUpdatedEmailAddress.ps1
#>
function New-SubscriptionCostAlertSetUpdatedEmailAddress {
        # Apply the requested recipient operation to an alert's existing recipient collection.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [object]$CurrentEmailAddress,

            [Parameter(Mandatory)]
            [pscustomobject]$RecipientChange
        )

        # Normalize the existing collection before comparing or adding recipient values.
        $currentEmailAddressList = @(ConvertTo-SubscriptionCostAlertSetEmailAddressList `
                -EmailAddress $CurrentEmailAddress)
        if ($RecipientChange.Mode -eq 'Replace') {
            return [string[]]$RecipientChange.ReplaceEmailAddress
        }

        # Start with the current recipients, append additions, and then apply removals.
        $updatedEmailAddress = [System.Collections.Generic.List[string]]::new()
        $seenEmailAddress = [System.Collections.Generic.HashSet[string]]::new(
            [System.StringComparer]::OrdinalIgnoreCase
        )
        $removedEmailAddress = [System.Collections.Generic.HashSet[string]]::new(
            [System.StringComparer]::OrdinalIgnoreCase
        )

        foreach ($emailAddress in $RecipientChange.RemoveEmailAddress) {
            $null = $removedEmailAddress.Add($emailAddress)
        }

        foreach ($emailAddress in $currentEmailAddressList) {
            if ($seenEmailAddress.Add($emailAddress) -and -not $removedEmailAddress.Contains($emailAddress)) {
                $updatedEmailAddress.Add($emailAddress)
            }
        }

        # Append requested additions after retaining existing addresses that were not removed.
        foreach ($emailAddress in $RecipientChange.AddEmailAddress) {
            if ($seenEmailAddress.Add($emailAddress) -and -not $removedEmailAddress.Contains($emailAddress)) {
                $updatedEmailAddress.Add($emailAddress)
            }
        }

        # Do not allow a delta update to leave either alert without a recipient.
        if ($updatedEmailAddress.Count -eq 0) {
            throw 'EmailRecipient cannot remove every recipient from a Cost Management alert.'
        }

        return $updatedEmailAddress.ToArray()
    }

<#
.SYNOPSIS
Defines the Set-SubscriptionCostAlertSetAlertRecipient module function.

.DESCRIPTION
Contains the isolated source definition for the Set-SubscriptionCostAlertSetAlertRecipient module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Set-SubscriptionCostAlertSetAlertRecipient.ps1
#>
function Set-SubscriptionCostAlertSetAlertRecipient {
        # Update one alert's recipients only when the requested operation changes its configuration.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [pscustomobject]$Alert,

            [Parameter(Mandatory)]
            [string]$AlertName,

            [Parameter(Mandatory)]
            [ValidateSet('AnomalyAlert', 'BudgetAlert')]
            [string]$AlertType,

            [Parameter(Mandatory)]
            [System.Management.Automation.PSCmdlet]$CommandContext,

            [Parameter(Mandatory)]
            [pscustomobject]$RecipientChange,

            [Parameter(Mandatory)]
            [string]$Url
        )

        # Retrieve the canonical recipient list from the alert type's native configuration shape.
        $previousEmailAddress = if ($AlertType -eq 'AnomalyAlert') {
            @(ConvertTo-SubscriptionCostAlertSetEmailAddressList -EmailAddress $Alert.properties.notification.to)
        }
        else {
            @(ConvertTo-SubscriptionCostAlertSetEmailAddressList -EmailAddress (
                    $Alert.properties.notifications.psobject.Properties |
                        ForEach-Object { $_.Value.contactEmails }
                ))
        }
        $updatedEmailAddress = New-SubscriptionCostAlertSetUpdatedEmailAddress `
            -CurrentEmailAddress $previousEmailAddress `
            -RecipientChange $RecipientChange

        # Avoid an Azure write when the requested replacement or delta produces no change.
        if (Test-SubscriptionCostAlertSetEmailAddressListEqual `
                -FirstEmailAddress $previousEmailAddress `
                -SecondEmailAddress $updatedEmailAddress) {
            return New-SubscriptionCostAlertSetAlertUpdateResult `
                -AlertName $AlertName `
                -AlertType $AlertType `
                -EmailAddress $updatedEmailAddress `
                -PreviousEmailAddress $previousEmailAddress `
                -Status 'Unchanged'
        }

        # Honor WhatIf and confirmation preferences before mutating the remote alert resource.
        $target = "$AlertType '$AlertName' in subscription '$SubscriptionId'"
        if (-not $CommandContext.ShouldProcess($target, 'Update alert email recipients')) {
            return New-SubscriptionCostAlertSetAlertUpdateResult `
                -AlertName $AlertName `
                -AlertType $AlertType `
                -EmailAddress $updatedEmailAddress `
                -PreviousEmailAddress $previousEmailAddress `
                -Status 'WhatIf'
        }

        # Construct the alert-type-specific writable body and apply the recipient update.
        $body = if ($AlertType -eq 'AnomalyAlert') {
            New-SubscriptionCostAlertSetScheduledActionUpdateBody `
                -ScheduledAction $Alert `
                -EmailAddress $updatedEmailAddress
        }
        else {
            New-SubscriptionCostAlertSetBudgetUpdateBody `
                -Budget $Alert `
                -EmailAddress $updatedEmailAddress
        }
        Invoke-SubscriptionCostAlertSetCostManagementResourceUpdate -Body $body -Url $Url

        return New-SubscriptionCostAlertSetAlertUpdateResult `
            -AlertName $AlertName `
            -AlertType $AlertType `
            -EmailAddress $updatedEmailAddress `
            -PreviousEmailAddress $previousEmailAddress `
            -Status 'Updated'
    }

<#
.SYNOPSIS
Defines the Set-SubscriptionCostAlertSetBudgetAlert module function.

.DESCRIPTION
Applies requested recipient and configuration changes to one Cost Management budget.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Set-SubscriptionCostAlertSetBudgetAlert.ps1
#>
function Set-SubscriptionCostAlertSetBudgetAlert {
        # Update a named budget only when its requested desired state differs from the current state.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [pscustomobject]$Budget,

            [Parameter(Mandatory)]
            [pscustomobject]$BudgetChange,

            [Parameter(Mandatory)]
            [string]$AlertName,

            [Parameter(Mandatory)]
            [System.Management.Automation.PSCmdlet]$CommandContext,

            [pscustomobject]$RecipientChange,

            [Parameter(Mandatory)]
            [string]$Url
        )

        # Normalize existing recipients once for comparison and for any newly created notification.
        $previousEmailAddress = @(ConvertTo-SubscriptionCostAlertSetEmailAddressList -EmailAddress (
                $Budget.properties.notifications.psobject.Properties |
                    ForEach-Object { $_.Value.contactEmails }
            ))
        $updatedEmailAddress = if ($null -ne $RecipientChange) {
            New-SubscriptionCostAlertSetUpdatedEmailAddress `
                -CurrentEmailAddress $previousEmailAddress `
                -RecipientChange $RecipientChange
        }
        else {
            $previousEmailAddress
        }

        # Track each requested difference before composing the writable body.
        $changed = $false
        if ($null -ne $RecipientChange -and -not (Test-SubscriptionCostAlertSetEmailAddressListEqual `
                -FirstEmailAddress $previousEmailAddress `
                -SecondEmailAddress $updatedEmailAddress)) {
            foreach ($notificationProperty in $Budget.properties.notifications.psobject.Properties) {
                $notificationProperty.Value.contactEmails = $updatedEmailAddress
            }
            $changed = $true
        }
        if ($BudgetChange.HasBudgetAmount -and $Budget.properties.amount -ne $BudgetChange.BudgetAmount) {
            $Budget.properties.amount = $BudgetChange.BudgetAmount
            $changed = $true
        }
        if (Set-SubscriptionCostAlertSetBudgetCondition `
                -Budget $Budget `
                -Disable $BudgetChange.DisableActual `
                -EmailAddress $updatedEmailAddress `
                -HasPercent $BudgetChange.HasActualPercent `
                -Percent $BudgetChange.ActualPercent `
                -ThresholdType 'Actual') {
            $changed = $true
        }
        if (Set-SubscriptionCostAlertSetBudgetCondition `
                -Budget $Budget `
                -Disable $BudgetChange.DisableForecasted `
                -EmailAddress $updatedEmailAddress `
                -HasPercent $BudgetChange.HasForecastedPercent `
                -Percent $BudgetChange.ForecastedPercent `
                -ThresholdType 'Forecasted') {
            $changed = $true
        }

        # Derive the result from the intended state, including any newly created condition.
        $budgetState = Get-SubscriptionCostAlertSetBudgetState -Budget $Budget
        if (-not $changed) {
            return New-SubscriptionCostAlertSetAlertUpdateResult `
                -AlertName $AlertName `
                -AlertType 'BudgetAlert' `
                -BudgetState $budgetState `
                -EmailAddress $updatedEmailAddress `
                -PreviousEmailAddress $previousEmailAddress `
                -Status 'Unchanged'
        }

        # Honor WhatIf and confirmation preferences before persisting the budget update.
        $target = "BudgetAlert '$AlertName' in subscription '$SubscriptionId'"
        if (-not $CommandContext.ShouldProcess($target, 'Update budget alert settings')) {
            return New-SubscriptionCostAlertSetAlertUpdateResult `
                -AlertName $AlertName `
                -AlertType 'BudgetAlert' `
                -BudgetState $budgetState `
                -EmailAddress $updatedEmailAddress `
                -PreviousEmailAddress $previousEmailAddress `
                -Status 'WhatIf'
        }

        # Project only writable Cost Management fields and send the desired configuration.
        $body = New-SubscriptionCostAlertSetBudgetUpdateBody -Budget $Budget
        Invoke-SubscriptionCostAlertSetCostManagementResourceUpdate -Body $body -Url $Url

        return New-SubscriptionCostAlertSetAlertUpdateResult `
            -AlertName $AlertName `
            -AlertType 'BudgetAlert' `
            -BudgetState $budgetState `
            -EmailAddress $updatedEmailAddress `
            -PreviousEmailAddress $previousEmailAddress `
            -Status 'Updated'
    }

<#
.SYNOPSIS
Defines the Test-SubscriptionCostAlertSetEmailAddressListEqual module function.

.DESCRIPTION
Contains the isolated source definition for the Test-SubscriptionCostAlertSetEmailAddressListEqual module function.

.CONTEXT
ALZ lab - FinOps subscription cost alert module source.

.AUTHOR
Greg Tate

.NOTES
Program: Test-SubscriptionCostAlertSetEmailAddressListEqual.ps1
#>
function Test-SubscriptionCostAlertSetEmailAddressListEqual {
        # Compare two recipient lists using case-insensitive email-address semantics.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string[]]$FirstEmailAddress,

            [Parameter(Mandatory)]
            [string[]]$SecondEmailAddress
        )

        # Return immediately when lists cannot represent the same ordered recipient set.
        if ($FirstEmailAddress.Count -ne $SecondEmailAddress.Count) {
            return $false
        }

        # Compare every recipient position without treating casing differences as changes.
        for ($index = 0; $index -lt $FirstEmailAddress.Count; $index++) {
            if (-not [string]::Equals(
                    $FirstEmailAddress[$index],
                    $SecondEmailAddress[$index],
                    [System.StringComparison]::OrdinalIgnoreCase
                )) {
                return $false
            }
        }

        return $true
    }

}
