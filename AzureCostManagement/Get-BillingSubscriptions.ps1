<#
.SYNOPSIS
Lists billing subscriptions for an Azure billing account.

.DESCRIPTION
Queries the Microsoft.Billing billing-subscriptions endpoint for a supplied or
discovered BillingAccountId. The value may be a billing-account name or its
full ARM resource ID. When omitted, the script discovers one accessible billing
account through Azure CLI. The script returns normalized subscription objects,
follows all continuation links, and does not change the active Azure CLI
subscription.

.CONTEXT
ALZ lab - FinOps billing-account subscription inventory.

.AUTHOR
Greg Tate

.NOTES
Program: Get-BillingSubscriptions.ps1
#>

[CmdletBinding()]
param(
    [AllowEmptyString()]
    [string]$BillingAccountId = ''
)

#region CONFIGURATION
# Define the Billing REST API version used for every request.
$ScriptConfig = [ordered]@{
    BillingApiVersion = '2024-04-01'
}
#endregion

#region MAIN
# Run the billing-subscription inventory workflow.
$Main = {
    . $Helpers

    # Validate the Azure CLI dependency, resolve the billing account, and return its subscription inventory.
    Confirm-AzureCliAvailability
    $effectiveBillingAccountId = if ([string]::IsNullOrWhiteSpace($BillingAccountId)) {
        Get-BillingAccountId
    }
    else {
        ConvertTo-BillingAccountName -BillingAccountId $BillingAccountId
    }
    Get-BillingSubscriptions -BillingAccountId $effectiveBillingAccountId
}
#endregion

#region HELPERS
# Define functions for billing-account normalization, REST queries, and result shaping.
$Helpers = {
    function Confirm-AzureCliAvailability {
        # Ensure Azure CLI is installed before making a billing API request.
        [CmdletBinding()]
        param()

        # Stop with a clear prerequisite error when Azure CLI is unavailable.
        if (-not (Get-Command -Name 'az' -ErrorAction SilentlyContinue)) {
            throw 'Azure CLI is required. Install it from https://aka.ms/installazurecliwindows.'
        }
    }

    function ConvertTo-BillingAccountName {
        # Normalize a billing-account name or ARM resource ID into the REST path value.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$BillingAccountId
        )

        # Reject blank input before evaluating its supported identifier forms.
        $trimmedBillingAccountId = $BillingAccountId.Trim()
        if ([string]::IsNullOrWhiteSpace($trimmedBillingAccountId)) {
            throw 'BillingAccountId cannot be blank.'
        }

        # Extract the final resource name when the caller supplies a full billing-account ARM resource ID.
        $resourceIdMatch = [System.Text.RegularExpressions.Regex]::Match(
            $trimmedBillingAccountId,
            '^/providers/Microsoft\.Billing/billingAccounts/([^/]+)/?$',
            [System.Text.RegularExpressions.RegexOptions]::IgnoreCase
        )
        if ($resourceIdMatch.Success) {
            return $resourceIdMatch.Groups[1].Value
        }

        # Accept a bare billing-account name but reject partial ARM paths and URL fragments.
        if ($trimmedBillingAccountId.Contains('/') -or
            $trimmedBillingAccountId.Contains('?') -or
            $trimmedBillingAccountId.Contains('#')) {
            throw 'BillingAccountId must be a billing-account name or a full Microsoft.Billing billing-account resource ID.'
        }

        return $trimmedBillingAccountId
    }

    function Get-BillingAccountId {
        # Discover the sole billing-account ID available to the current Azure CLI identity.
        [CmdletBinding()]
        [OutputType([string])]
        param()

        # List accessible billing accounts without changing the active Azure CLI subscription.
        $billingAccountOutput = az billing account list `
            --only-show-errors `
            --output json 2>&1

        # Surface Azure CLI details when billing-account discovery is rejected.
        if ($LASTEXITCODE -ne 0) {
            $details = ($billingAccountOutput | Out-String).Trim()
            throw "Unable to retrieve billing accounts. $details"
        }

        # Parse Azure CLI's response before extracting the account names.
        try {
            $billingAccountResponse = $billingAccountOutput | ConvertFrom-Json -ErrorAction Stop
        }
        catch {
            throw "Unable to parse the billing accounts response. $($_.Exception.Message)"
        }

        # Support Azure CLI arrays and ARM-style value wrappers while rejecting unusable account entries.
        $billingAccountRecord = if ($billingAccountResponse -is [System.Array] -or
            $null -eq $billingAccountResponse.PSObject.Properties['value']) {
            @($billingAccountResponse)
        }
        else {
            @($billingAccountResponse.value)
        }
        $billingAccountName = [System.Collections.Generic.List[string]]::new()
        foreach ($billingAccount in $billingAccountRecord) {
            if ($null -eq $billingAccount) {
                continue
            }

            $accountIdentifier = if (-not [string]::IsNullOrWhiteSpace([string]$billingAccount.name)) {
                [string]$billingAccount.name
            }
            else {
                [string]$billingAccount.id
            }
            if (-not [string]::IsNullOrWhiteSpace($accountIdentifier)) {
                $billingAccountName.Add((ConvertTo-BillingAccountName -BillingAccountId $accountIdentifier))
            }
        }

        # Resolve the account automatically only when the current identity can access exactly one account.
        if ($billingAccountName.Count -eq 0) {
            throw 'No accessible billing accounts were returned by the current Azure CLI identity.'
        }
        if ($billingAccountName.Count -gt 1) {
            throw "Multiple billing accounts are available. Specify -BillingAccountId. Available IDs: $($billingAccountName -join ', ')"
        }

        return $billingAccountName[0]
    }

    function Invoke-BillingSubscriptionRequest {
        # Retrieve and parse one paged billing-subscriptions REST response.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$RequestUrl
        )

        # Call the billing endpoint with tenant information enabled for cross-tenant billing records.
        $restOutput = az rest `
            --method get `
            --url $RequestUrl `
            --headers 'x-ms-service-tenant-info=true' `
            --output json 2>&1

        # Surface Azure CLI details when the REST request is rejected.
        if ($LASTEXITCODE -ne 0) {
            $details = ($restOutput | Out-String).Trim()
            throw "Unable to retrieve billing subscriptions. $details"
        }

        # Convert the response before its values and continuation link are read.
        try {
            return $restOutput | ConvertFrom-Json -ErrorAction Stop
        }
        catch {
            throw "Unable to parse the billing subscriptions response. $($_.Exception.Message)"
        }
    }

    function ConvertTo-BillingSubscriptionResult {
        # Shape one billing API resource into the stable subscription inventory contract.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [pscustomobject]$BillingSubscription
        )

        # Read provider properties once before projecting the selected output fields.
        $properties = $BillingSubscription.properties

        return [pscustomobject][ordered]@{
            SubscriptionName  = $properties.displayName
            SubscriptionId    = $properties.subscriptionId
            TenantId          = $properties.provisioningTenantId
            BillingProfile    = $properties.billingProfileDisplayName
            BillingProfileId  = $properties.billingProfileName
            InvoiceSection    = $properties.invoiceSectionDisplayName
            ProductType       = $properties.productType
            Status            = $properties.status
            PurchaseDate      = $properties.purchaseDate
            TermStartDate     = $properties.termStartDate
            TermEndDate       = $properties.termEndDate
            AutoRenew         = $properties.autoRenew
        }
    }

    function Get-BillingSubscriptions {
        # Return every current billing subscription associated with the supplied billing account.
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param(
            [Parameter(Mandatory)]
            [ValidateNotNullOrEmpty()]
            [string]$BillingAccountId
        )

        # Normalize the caller input and initialize the first request URL and result collection.
        $billingAccountName = ConvertTo-BillingAccountName -BillingAccountId $BillingAccountId
        $requestUrl = "https://management.azure.com/providers/Microsoft.Billing/billingAccounts/$billingAccountName/billingSubscriptions?api-version=$($ScriptConfig.BillingApiVersion)"
        $subscription = [System.Collections.Generic.List[object]]::new()

        # Follow each continuation link until every page of billing subscriptions is returned.
        do {
            $response = Invoke-BillingSubscriptionRequest -RequestUrl $requestUrl

            # Skip null API records and project valid records to the established output contract.
            foreach ($billingSubscription in @($response.value)) {
                if ($null -eq $billingSubscription) {
                    continue
                }

                $subscription.Add((ConvertTo-BillingSubscriptionResult -BillingSubscription $billingSubscription))
            }

            $requestUrl = $response.nextLink
        }
        while (-not [string]::IsNullOrWhiteSpace($requestUrl))

        # Return a predictable, display-name-sorted collection to callers.
        return $subscription | Sort-Object -Property SubscriptionName
    }
}
#endregion

#region EXECUTION
# Run the workflow from the script directory and restore the caller's working directory.
try {
    Push-Location -Path $PSScriptRoot
    & $Main
}
finally {
    Pop-Location
}
#endregion
