<#
# -------------------------------------------------------------------------
# Program: Deploy-AllSubscriptionCostAlerts.ps1
# Description: Deploy, view, and remove configured Cost Management alerts for Azure subscriptions.
# Context: ALZ lab - FinOps cross-subscription cost alert configuration.
# Author: Greg Tate
# -------------------------------------------------------------------------
.SYNOPSIS
Deploys or removes configured Cost Management alerts for Azure subscriptions.

.DESCRIPTION
InputObject contains one Budget or Anomaly configuration per object. Budget
rows optionally accept AlertName, defaulting to SubscriptionName when blank.
The objects support one BudgetAmount plus up to five BudgetPercent (Actual) and
five ForecastedPercent threshold columns. The script validates every object
before contacting Azure, uses TenantID and SubscriptionId to authenticate and
target each operation, and emits one structured result per input object.
When Remove is supplied, the exact configured budget or anomaly resource is
previewed or removed with one batch confirmation.
Use View with InputObject to inventory the configured subscriptions, or use
ViewAll to inventory every subscription visible in the logged-in tenant.

.EXAMPLE
Import-Csv -Path '.\subscription-cost-alerts.csv' |
    .\Deploy-AllSubscriptionCostAlerts.ps1 -View

Imports the CSV exported from Excel and displays the current alert configuration
for each configured subscription.

.EXAMPLE
Import-Csv -Path '.\subscription-cost-alerts.csv' |
    Where-Object { $_.SubscriptionName -like 'Engineering*' } |
    .\Deploy-AllSubscriptionCostAlerts.ps1 -View

Displays current alert configuration only for filtered subscriptions.

.EXAMPLE
.\Deploy-AllSubscriptionCostAlerts.ps1 -ViewAll

Displays all subscription alert configuration visible in the logged-in tenant.

.EXAMPLE
$alertConfiguration = Import-Csv -Path '.\subscription-cost-alerts.csv'
$alertConfiguration | .\Deploy-AllSubscriptionCostAlerts.ps1 -WhatIf

Imports the CSV exported from Excel and previews every configured alert.

.EXAMPLE
Import-Csv -Path '.\subscription-cost-alerts.csv' |
    Where-Object { $_.AlertType -eq 'Budget' } |
    .\Deploy-AllSubscriptionCostAlerts.ps1 -WhatIf

Imports the CSV exported from Excel, keeps only Budget rows, and previews them.

.EXAMPLE
Import-Csv -Path '.\subscription-cost-alerts.csv' |
    Where-Object { $_.TenantID -eq 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa' } |
    .\Deploy-AllSubscriptionCostAlerts.ps1 -Remove -WhatIf

Imports the CSV exported from Excel, filters to one tenant, and previews removal
of the exact configured alerts for that tenant.

.CONTEXT
ALZ lab - FinOps cross-subscription cost alert configuration.

.AUTHOR
Greg Tate

.NOTES
Program: Deploy-AllSubscriptionCostAlerts.ps1
#>

[CmdletBinding(
    DefaultParameterSetName = 'Deploy',
    SupportsShouldProcess = $true,
    ConfirmImpact = 'High'
)]
param(
    [Parameter(
        ParameterSetName = 'Deploy',
        Mandatory,
        ValueFromPipeline,
        ValueFromPipelineByPropertyName,
        HelpMessage = 'Imported configuration objects describing one Budget or Anomaly alert per object.'
    )]
    [Parameter(
        ParameterSetName = 'Remove',
        Mandatory,
        ValueFromPipeline,
        ValueFromPipelineByPropertyName,
        HelpMessage = 'Imported configuration objects describing one Budget or Anomaly alert per object.'
    )]
    [Parameter(
        ParameterSetName = 'View',
        Mandatory,
        ValueFromPipeline,
        ValueFromPipelineByPropertyName,
        HelpMessage = 'Imported configuration objects describing one Budget or Anomaly alert per object.'
    )]
    [ValidateNotNullOrEmpty()]
    [pscustomobject[]]$InputObject,

    [Parameter(Mandatory, ParameterSetName = 'Remove')]
    [switch]$Remove,

    [Parameter(Mandatory, ParameterSetName = 'View')]
    [switch]$View,

    [Parameter(Mandatory, ParameterSetName = 'ViewAll')]
    [switch]$ViewAll
)

#region CONFIGURATION
# Set the built module manifest used for standard subscription configuration.
$ScriptConfig = [ordered]@{
    ModuleManifestRelativePath = 'SubscriptionCostAlert\SubscriptionCostAlert.psd1'
}
#endregion

#region MAIN
# Run the cross-subscription cost-alert deployment workflow.
$Main = {
    . $Helpers

    # Validate imported configuration objects before any object-based Azure operation.
    $deploymentConfig = if ($PSCmdlet.ParameterSetName -eq 'ViewAll') {
        @()
    }
    else {
        ConvertTo-DeploymentConfig -InputObject $InputObject
    }

    # Verify Azure CLI access and import the module after input validation succeeds.
    Confirm-DeploymentPrerequisite
    Import-SubscriptionCostAlertModule

    if ($PSCmdlet.ParameterSetName -eq 'ViewAll') {
        # View every alert in the currently logged-in tenant through the module inventory command.
        Invoke-AllCostAlertView
        return
    }

    if ($PSCmdlet.ParameterSetName -eq 'View') {
        # View the current alert configuration for each configured subscription.
        Invoke-ConfiguredCostAlertView -DeploymentConfig $deploymentConfig
        return
    }

    if ($Remove) {
        # Remove exactly the configured alert represented by each validated object.
        Invoke-CostAlertRemoval -DeploymentConfig $deploymentConfig
        return
    }

    # Deploy each requested alert without broad subscription discovery.
    Invoke-ConfiguredCostAlertDeployment -DeploymentConfig $deploymentConfig
}
#endregion

#region HELPERS
# Define functions for discovery, module invocation, and result reporting.
$Helpers = {
    function Confirm-CommandAvailability {
        # Ensure that a required command is available before the workflow starts.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$CommandName,

            [Parameter(Mandatory)]
            [string]$FailureMessage
        )

        # Stop with a clear prerequisite error when the required command is unavailable.
        if (-not (Get-Command -Name $CommandName -ErrorAction SilentlyContinue)) {
            throw $FailureMessage
        }
    }

    function Confirm-DeploymentPrerequisite {
        # Verify that Azure CLI is installed and the current session is authenticated.
        [CmdletBinding()]
        param()

        # Confirm that the Azure CLI command can be called from this PowerShell session.
        Confirm-CommandAvailability `
            -CommandName 'az' `
            -FailureMessage 'Azure CLI is required. Install it and re-run this script.'

        # Confirm that the Azure CLI session has an account available for subscription discovery.
        $null = az account show --output none 2>$null
        if ($LASTEXITCODE -ne 0) {
            throw "Azure CLI is not logged in. Run 'az login' or select the required profile and re-run this script."
        }
    }

    function Get-AzureCliContext {
        # Return the active Azure CLI subscription and tenant needed for defensive restoration.
        [CmdletBinding()]
        param()

        # Query the active Azure CLI context as structured JSON so restoration uses explicit identifiers.
        $contextOutput = az account show `
            --query '{id:id,tenantId:tenantId}' `
            --output json `
            --only-show-errors `
            2>&1
        if ($LASTEXITCODE -ne 0) {
            throw 'Unable to determine the current Azure CLI subscription and tenant.'
        }

        # Parse and validate the context before using it to restore the caller's session.
        try {
            $context = ($contextOutput | Out-String | ConvertFrom-Json -ErrorAction Stop)
        }
        catch {
            throw "Unable to parse the current Azure CLI context: $($_.Exception.Message)"
        }
        if ([string]::IsNullOrWhiteSpace($context.id) -or
            [string]::IsNullOrWhiteSpace($context.tenantId)) {
            throw 'Azure CLI did not return an active subscription and tenant.'
        }

        return [pscustomobject]@{
            SubscriptionId = $context.id.Trim()
            TenantId       = $context.tenantId.Trim()
        }
    }

    function Get-AzureCliTenantName {
        # Resolve a tenant display name from the tenants currently known to Azure CLI.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$TenantId
        )

        # Read the tenant directory metadata through ARM so the name is resolved from the tenant ID.
        $tenantRestOutput = az rest `
            --method get `
            --url 'https://management.azure.com/tenants?api-version=2022-12-01' `
            --only-show-errors `
            --output json `
            2>&1
        if ($LASTEXITCODE -eq 0) {
            try {
                $tenantRestData = ($tenantRestOutput | Out-String | ConvertFrom-Json -ErrorAction Stop)
                $tenantRestList = @($tenantRestData.value)
                $tenant = $tenantRestList |
                    Where-Object { $_.tenantId -ieq $TenantId } |
                    Select-Object -First 1
                if ($null -ne $tenant -and
                    -not [string]::IsNullOrWhiteSpace($tenant.displayName)) {
                    return $tenant.displayName.Trim()
                }
            }
            catch {
                # Continue to the Azure CLI metadata fallbacks when ARM data is unavailable.
            }
        }

        # Read the active subscription's tenant display metadata when already signed in.
        $accountOutput = az account show `
            --query '{tenantId:tenantId,tenantDisplayName:tenantDisplayName}' `
            --only-show-errors `
            --output json `
            2>&1
        if ($LASTEXITCODE -eq 0) {
            try {
                $account = ($accountOutput | Out-String | ConvertFrom-Json -ErrorAction Stop)
                if ($account.tenantId -ieq $TenantId -and
                    -not [string]::IsNullOrWhiteSpace($account.tenantDisplayName)) {
                    return $account.tenantDisplayName.Trim()
                }
            }
            catch {
                # Continue to the tenant-list fallback when account metadata is unavailable.
            }
        }

        # Query cached tenant metadata without triggering another interactive sign-in.
        $tenantOutput = az account tenant list `
            --only-show-errors `
            --output json `
            2>&1
        if ($LASTEXITCODE -ne 0) {
            return
        }

        # Parse the tenant list and return the matching Azure CLI tenant display name.
        try {
            $tenantData = ($tenantOutput | Out-String | ConvertFrom-Json -ErrorAction Stop)
        }
        catch {
            return
        }

        $tenantList = if ($null -ne $tenantData.value) {
            @($tenantData.value)
        }
        else {
            @($tenantData)
        }
        $tenant = $tenantList |
            Where-Object { $_.tenantId -ieq $TenantId } |
            Select-Object -First 1

        if ($null -ne $tenant) {
            # Support the Azure CLI tenant property and the older displayName shape.
            $tenantName = if (-not [string]::IsNullOrWhiteSpace($tenant.tenantDisplayName)) {
                $tenant.tenantDisplayName
            }
            else {
                $tenant.displayName
            }

            if (-not [string]::IsNullOrWhiteSpace($tenantName)) {
                return $tenantName.Trim()
            }
        }
    }

    function Test-AzureCliTenant {
        # Determine whether Azure CLI is already authenticated to the requested tenant.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$TenantId
        )

        # Query only the active tenant so a matching sign-in can be reused without prompting.
        $currentTenantOutput = az account show `
            --query tenantId `
            --output tsv `
            --only-show-errors `
            2>&1
        if ($LASTEXITCODE -ne 0) {
            return $false
        }

        # Compare canonical tenant identifiers without changing the current Azure CLI context.
        $currentTenantId = ($currentTenantOutput | Out-String).Trim()
        return $currentTenantId -ieq $TenantId
    }

    function Connect-AzureCliTenant {
        # Authenticate Azure CLI to one input tenant and select a valid subscription in that tenant.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$TenantId,

            [Parameter(Mandatory)]
            [string]$SubscriptionId
        )

        # Sign in once per tenant group so its subscriptions are available to the child module.
        $null = az login `
            --tenant $TenantId `
            --subscription $SubscriptionId `
            --only-show-errors `
            --output none `
            2>&1
        if ($LASTEXITCODE -ne 0) {
            throw "Unable to authenticate Azure CLI to TenantID '$TenantId' for subscription '$SubscriptionId'."
        }
    }

    function Confirm-InputTenantSubscription {
        # Confirm that one configured subscription is accessible from its declared tenant.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$TenantId,

            [Parameter(Mandatory)]
            [string]$SubscriptionId
        )

        # Query the exact target without changing the active subscription selected for the tenant group.
        $subscriptionOutput = az account show `
            --subscription $SubscriptionId `
            --query '{id:id,tenantId:tenantId}' `
            --output json `
            --only-show-errors `
            2>&1
        if ($LASTEXITCODE -ne 0) {
            throw "Subscription '$SubscriptionId' is not accessible after authenticating to TenantID '$TenantId'."
        }

        # Reject stale IDs and cross-tenant mappings before module deployment begins.
        try {
            $subscription = ($subscriptionOutput | Out-String | ConvertFrom-Json -ErrorAction Stop)
        }
        catch {
            throw "Unable to parse Azure CLI subscription data for '$SubscriptionId': $($_.Exception.Message)"
        }
        if ($subscription.id -ine $SubscriptionId) {
            throw "Azure CLI returned subscription '$($subscription.id)' instead of '$SubscriptionId'."
        }
        if ($subscription.tenantId -ine $TenantId) {
            throw "Subscription '$SubscriptionId' belongs to TenantID '$($subscription.tenantId)', not '$TenantId'."
        }
    }

    function Confirm-EmailRecipient {
        # Reject blank recipient or notification-owner values before subscription discovery.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string[]]$EmailRecipient
        )

        # Check every supplied recipient because PowerShell permits blank strings in arrays.
        foreach ($recipient in $EmailRecipient) {
            if ([string]::IsNullOrWhiteSpace($recipient)) {
                throw 'EmailRecipient cannot contain a blank email address.'
            }
        }

        # Reject a supplied notification owner that contains only whitespace.
        if ($NotificationEmail.Length -gt 0 -and
            [string]::IsNullOrWhiteSpace($NotificationEmail)) {
            throw 'NotificationEmail cannot be blank when it is specified.'
        }
    }

    function Get-Subscription {
        # Return every subscription that the current Azure CLI account can discover.
        [CmdletBinding()]
        param()

        # Refresh the account's subscription list without selecting or modifying a subscription.
        $subscriptionJson = (
            az account list `
                --all `
                --refresh `
                --only-show-errors `
                --output json |
                Out-String
        ).Trim()

        if ($LASTEXITCODE -ne 0) {
            throw 'Unable to retrieve subscriptions from the current Azure CLI account.'
        }

        # Return an empty collection when Azure CLI reports no subscriptions for the account.
        if ([string]::IsNullOrWhiteSpace($subscriptionJson)) {
            return @()
        }

        # Convert Azure CLI's JSON response into pipeline-friendly subscription objects.
        try {
            return @($subscriptionJson | ConvertFrom-Json -ErrorAction Stop)
        }
        catch {
            throw "Unable to parse Azure CLI subscription data: $($_.Exception.Message)"
        }
    }

    function New-DeploymentConfig {
        # Resolve values shared by each module deployment invocation.
        [CmdletBinding()]
        param()

        # Use the first recipient as the anomaly alert owner unless the caller supplies one explicitly.
        $effectiveNotificationEmail = if ([string]::IsNullOrWhiteSpace($NotificationEmail)) {
            $EmailRecipient[0]
        }
        else {
            $NotificationEmail
        }

        # Return the shared values required by every module invocation.
        return [pscustomobject]@{
            ActualPercent         = @()
            AlertName             = ''
            BudgetAmount          = $BudgetAmount
            InputIndex            = 0
            EmailRecipient        = [string[]]$EmailRecipient
            ForecastedPercent     = @()
            HasActualPercent      = $false
            HasForecastedPercent  = $false
            NotificationEmail     = $effectiveNotificationEmail
        }
    }

    function ConvertTo-DeploymentConfig {
        # Validate every imported object before any Azure CLI deployment or removal calls occur.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [pscustomobject[]]$InputObject
        )

        # Require at least one imported configuration object.
        $inputRow = @($InputObject)
        if ($inputRow.Count -eq 0) {
            throw 'InputObject must contain at least one imported configuration object.'
        }

        $requiredProperty = @(
            'EmailRecipient'
            'AlertType'
            'TenantID'
            'SubscriptionId'
            'SubscriptionName'
            'BudgetAmount'
        )
        # Gather every structural object error before allowing any Azure operation to start.
        $validationError = [System.Collections.Generic.List[string]]::new()
        $deploymentConfig = [System.Collections.Generic.List[object]]::new()
        $deploymentKey = @{}
        $rowNumber = 1

        foreach ($row in $inputRow) {
            $propertyName = @($row.PSObject.Properties.Name)
            $missingColumn = @($requiredProperty | Where-Object { $_ -notin $propertyName })
            if ($missingColumn.Count -gt 0) {
                $validationError.Add("Input object ${rowNumber} is missing required property(ies): $($missingColumn -join ', ').")
                $rowNumber++
                continue
            }
            $actualColumn = @($propertyName | Where-Object { $_ -match '^BudgetPercent(?:[1-5])?$' })
            $forecastedColumn = @($propertyName | Where-Object { $_ -match '^ForecastedPercent(?:[1-5])?$' })
            if ($actualColumn.Count -eq 0) {
                $validationError.Add("Input object ${rowNumber} is missing BudgetPercent or BudgetPercent1-BudgetPercent5.")
                $rowNumber++
                continue
            }
            if ($forecastedColumn.Count -eq 0) {
                $validationError.Add("Input object ${rowNumber} is missing ForecastedPercent or ForecastedPercent1-ForecastedPercent5.")
                $rowNumber++
                continue
            }
            $unsupportedThresholdColumn = @(
                $propertyName |
                    Where-Object {
                        $_ -match '^(BudgetPercent|ForecastedPercent)(\d+)$' -and
                        [int]$Matches[2] -gt 5
                    }
            )
            if ($unsupportedThresholdColumn.Count -gt 0) {
                $validationError.Add("Input object ${rowNumber} contains unsupported threshold property(ies): $($unsupportedThresholdColumn -join ', '). Maximum supported suffix is 5.")
                $rowNumber++
                continue
            }
            $emailRecipient = @(
                ([string]$row.EmailRecipient).Split(';') |
                    ForEach-Object { $_.Trim() } |
                    Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
            )
            $alertType = ([string]$row.AlertType).Trim()
            $tenantId = ([string]$row.TenantID).Trim()
            $subscriptionId = ([string]$row.SubscriptionId).Trim()
            $subscriptionName = ([string]$row.SubscriptionName).Trim()
            $alertName = ([string]$row.AlertName).Trim()
            $budgetAmountText = ([string]$row.BudgetAmount).Trim()
            $budgetAmountValue = 0
            $actualPercentValue = [System.Collections.Generic.List[int]]::new()
            $forecastedPercentValue = [System.Collections.Generic.List[int]]::new()
            $rowIsValid = $true

            # Require a non-empty recipient list, a supported alert type, and canonical Azure scope identifiers.
            if ($emailRecipient.Count -eq 0) {
                $validationError.Add("Input object ${rowNumber}: EmailRecipient must contain at least one semicolon-delimited email address.")
                $rowIsValid = $false
            }
            if ($alertType -notin @('Budget', 'Anomaly')) {
                $validationError.Add("Input object ${rowNumber}: AlertType must be Budget or Anomaly.")
                $rowIsValid = $false
            }
            if ($tenantId -notmatch '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$') {
                $validationError.Add("Input object ${rowNumber}: TenantID must be a GUID.")
                $rowIsValid = $false
            }
            if ($subscriptionId -notmatch '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$') {
                $validationError.Add("Input object ${rowNumber}: SubscriptionId must be a GUID.")
                $rowIsValid = $false
            }

            # Read threshold columns in positional order while accepting both legacy and numbered first-column names.
            $actualThresholdText = [System.Collections.Generic.List[string]]::new()
            $forecastedThresholdText = [System.Collections.Generic.List[string]]::new()
            for ($thresholdIndex = 1; $thresholdIndex -le 5; $thresholdIndex++) {
                $actualColumnName = if ($thresholdIndex -eq 1) { 'BudgetPercent' } else { "BudgetPercent$thresholdIndex" }
                $actualAliasName = if ($thresholdIndex -eq 1) { 'BudgetPercent1' } else { $null }
                $forecastedColumnName = if ($thresholdIndex -eq 1) { 'ForecastedPercent' } else { "ForecastedPercent$thresholdIndex" }
                $forecastedAliasName = if ($thresholdIndex -eq 1) { 'ForecastedPercent1' } else { $null }
                $actualText = ([string]$row.PSObject.Properties[$actualColumnName].Value).Trim()
                $actualAliasText = if ($null -ne $actualAliasName) {
                    ([string]$row.PSObject.Properties[$actualAliasName].Value).Trim()
                }
                else {
                    ''
                }
                $forecastedText = ([string]$row.PSObject.Properties[$forecastedColumnName].Value).Trim()
                $forecastedAliasText = if ($null -ne $forecastedAliasName) {
                    ([string]$row.PSObject.Properties[$forecastedAliasName].Value).Trim()
                }
                else {
                    ''
                }

                if (-not [string]::IsNullOrWhiteSpace($actualText) -and
                    -not [string]::IsNullOrWhiteSpace($actualAliasText) -and
                    $actualText -ne $actualAliasText) {
                    $validationError.Add("Row ${rowNumber}: BudgetPercent and BudgetPercent1 contain different values; supply only one first Actual threshold value.")
                    $rowIsValid = $false
                }
                if (-not [string]::IsNullOrWhiteSpace($forecastedText) -and
                    -not [string]::IsNullOrWhiteSpace($forecastedAliasText) -and
                    $forecastedText -ne $forecastedAliasText) {
                    $validationError.Add("Row ${rowNumber}: ForecastedPercent and ForecastedPercent1 contain different values; supply only one first Forecasted threshold value.")
                    $rowIsValid = $false
                }

                $actualThresholdValue = if (-not [string]::IsNullOrWhiteSpace($actualText)) {
                    $actualText
                }
                else {
                    $actualAliasText
                }
                $forecastedThresholdValue = if (-not [string]::IsNullOrWhiteSpace($forecastedText)) {
                    $forecastedText
                }
                else {
                    $forecastedAliasText
                }
                $actualThresholdText.Add($actualThresholdValue)
                $forecastedThresholdText.Add($forecastedThresholdValue)
            }

            # Require the subscription display name because it is the deterministic Budget-name fallback.
            if ([string]::IsNullOrWhiteSpace($subscriptionName)) {
                $validationError.Add("Input object ${rowNumber}: SubscriptionName cannot be blank.")
                $rowIsValid = $false
            }

            # Apply alert-type-specific property requirements.
            if ($alertType -eq 'Budget') {
                if (-not [int]::TryParse($budgetAmountText, [ref]$budgetAmountValue) -or $budgetAmountValue -lt 1) {
                    $validationError.Add("Row ${rowNumber}: BudgetAmount must be a positive whole number for Budget alerts.")
                    $rowIsValid = $false
                }
                foreach ($thresholdText in $actualThresholdText) {
                    if ([string]::IsNullOrWhiteSpace($thresholdText)) {
                        continue
                    }
                    $thresholdValue = 0
                    if (-not [int]::TryParse($thresholdText, [ref]$thresholdValue) -or $thresholdValue -lt 1) {
                        $validationError.Add("Row ${rowNumber}: Actual threshold values must be positive whole numbers for Budget alerts.")
                        $rowIsValid = $false
                    }
                    else {
                        $actualPercentValue.Add($thresholdValue)
                    }
                }
                foreach ($thresholdText in $forecastedThresholdText) {
                    if ([string]::IsNullOrWhiteSpace($thresholdText)) {
                        continue
                    }
                    $thresholdValue = 0
                    if (-not [int]::TryParse($thresholdText, [ref]$thresholdValue) -or $thresholdValue -lt 1) {
                        $validationError.Add("Row ${rowNumber}: Forecasted threshold values must be positive whole numbers for Budget alerts.")
                        $rowIsValid = $false
                    }
                    else {
                        $forecastedPercentValue.Add($thresholdValue)
                    }
                }
                if ($actualPercentValue.Count -eq 0) {
                    $validationError.Add("Row ${rowNumber}: at least one Actual threshold is required for Budget alerts.")
                    $rowIsValid = $false
                }
                if ($forecastedPercentValue.Count -eq 0) {
                    $validationError.Add("Row ${rowNumber}: at least one Forecasted threshold is required for Budget alerts.")
                    $rowIsValid = $false
                }
                if (@($actualPercentValue | Select-Object -Unique).Count -ne $actualPercentValue.Count) {
                    $validationError.Add("Row ${rowNumber}: Actual threshold values must be unique within one Budget row.")
                    $rowIsValid = $false
                }
                if (@($forecastedPercentValue | Select-Object -Unique).Count -ne $forecastedPercentValue.Count) {
                    $validationError.Add("Row ${rowNumber}: Forecasted threshold values must be unique within one Budget row.")
                    $rowIsValid = $false
                }
            }
            elseif ($alertType -eq 'Anomaly' -and (
                -not [string]::IsNullOrWhiteSpace($alertName) -or
                -not [string]::IsNullOrWhiteSpace($budgetAmountText) -or
                @($actualThresholdText | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }).Count -gt 0 -or
                @($forecastedThresholdText | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }).Count -gt 0)) {
                $validationError.Add("Row ${rowNumber}: AlertName, BudgetAmount, and all Actual/Forecasted threshold columns must be blank for Anomaly alerts.")
                $rowIsValid = $false
            }

            # Reject competing requests for the same subscription and alert type before Azure is contacted.
            if ($alertType -in @('Budget', 'Anomaly') -and
                $subscriptionId -match '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$') {
                $key = "$subscriptionId|$alertType"
                if ($deploymentKey.Contains($key)) {
                    $validationError.Add("Row ${rowNumber}: duplicates row $($deploymentKey[$key]) for SubscriptionId '$subscriptionId' and AlertType '$alertType'.")
                    $rowIsValid = $false
                }
                else {
                    $deploymentKey[$key] = $rowNumber
                }
            }

            # Retain only fully valid rows; accumulated errors prevent all subsequent Azure calls.
            if ($rowIsValid) {
                $deploymentConfig.Add([pscustomobject]@{
                        ActualPercent         = [int[]]$actualPercentValue.ToArray()
                        AlertName             = $alertName
                        BudgetAmount          = $budgetAmountValue
                        InputIndex            = $rowNumber
                        EmailRecipient        = [string[]]$emailRecipient
                        ForecastedPercent     = [int[]]$forecastedPercentValue.ToArray()
                        HasActualPercent      = ($alertType -eq 'Budget')
                        HasForecastedPercent  = ($alertType -eq 'Budget')
                        NotificationEmail     = $emailRecipient[0]
                        RuleType              = if ($alertType -eq 'Budget') { 'BudgetAlert' } else { 'AnomalyAlert' }
                        TenantId              = $tenantId
                        SubscriptionId        = $subscriptionId
                        SubscriptionName      = $subscriptionName
                    })
            }

            $rowNumber++
        }

        if ($validationError.Count -gt 0) {
            throw "InputObject validation failed:`n - $($validationError -join "`n - ")"
        }

        return @($deploymentConfig)
    }

    function Import-SubscriptionCostAlertModule {
        # Import the built module that owns the singular alert deployment commands.
        [CmdletBinding()]
        param()

        # Resolve the module manifest relative to this bulk deployment script.
        $manifestPath = Join-Path `
            -Path $PSScriptRoot `
            -ChildPath $ScriptConfig.ModuleManifestRelativePath
        if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) {
            throw "Built module manifest '$manifestPath' was not found. Run Build-SubscriptionCostAlertModule.ps1 first."
        }

        Import-Module -Name $manifestPath -Force -ErrorAction Stop
    }

    function New-DeploymentResult {
        # Create a consistent, pipeline-friendly result object for one subscription rule.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [pscustomobject]$Subscription,

            [Parameter(Mandatory)]
            [string]$RuleType,

            [Parameter(Mandatory)]
            [ValidateSet('Previewed', 'Succeeded', 'Failed', 'Skipped')]
            [string]$Status,

            [int]$InputIndex = 0,

            [ValidateSet('Deploy', 'Remove')]
            [string]$Operation = 'Deploy',

            [AllowEmptyString()]
            [string]$TenantId = '',

            [AllowEmptyString()]
            [string]$ResourceName = '',

            [AllowEmptyString()]
            [string]$Error = ''
        )

        # Return the deployment outcome together with the source subscription metadata.
        return [pscustomobject][ordered]@{
            SubscriptionName  = $Subscription.name
            SubscriptionId    = $Subscription.id
            SubscriptionState = $Subscription.state
            TenantId          = $TenantId
            RuleType          = $RuleType
            ResourceName      = $ResourceName
            Operation         = $Operation
            Status            = $Status
            Error             = $Error
            InputIndex        = if ($InputIndex -gt 0) { $InputIndex } else { $null }
        }
    }

    function Invoke-ChildDeployment {
        # Invoke one module deployment command and convert failures into a result object.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [pscustomobject]$Subscription,

            [Parameter(Mandatory)]
            [ValidateSet('AnomalyAlert', 'BudgetAlert')]
            [string]$RuleType,

            [Parameter(Mandatory)]
            [pscustomobject]$DeploymentConfig,

            [int]$InputIndex = 0
        )

        # Create the shared module parameters and add the rule-specific values.
        $childParameter = @{
            ErrorAction    = 'Stop'
            SubscriptionId = $Subscription.id
            WhatIf         = $WhatIfPreference
        }

        if ($RuleType -eq 'AnomalyAlert') {
            $childParameter.AlertType = 'Anomaly'
            $childParameter.EmailRecipient = $DeploymentConfig.EmailRecipient
            $childParameter.NotificationEmail = $DeploymentConfig.NotificationEmail
        }
        else {
            $childParameter.AlertType = 'Budget'
            $childParameter.BudgetName = if ([string]::IsNullOrWhiteSpace($DeploymentConfig.AlertName)) {
                $DeploymentConfig.SubscriptionName
            }
            else {
                $DeploymentConfig.AlertName
            }
            $childParameter.BudgetAmount = $DeploymentConfig.BudgetAmount
            $childParameter.EmailRecipient = $DeploymentConfig.EmailRecipient
            if ($DeploymentConfig.HasActualPercent) {
                $childParameter.ActualPercent = $DeploymentConfig.ActualPercent
            }
            if ($DeploymentConfig.HasForecastedPercent) {
                $childParameter.ForecastedPercent = $DeploymentConfig.ForecastedPercent
            }
        }

        try {
            # Show module deployment output without allowing it to mix with parent result objects.
            & (Get-Command -Name 'SubscriptionCostAlert\New-SubscriptionCostAlert') @childParameter | Out-Host

            return New-DeploymentResult `
                -Subscription $Subscription `
                -RuleType $RuleType `
                -Status $(if ($WhatIfPreference) { 'Previewed' } else { 'Succeeded' }) `
                -InputIndex $InputIndex `
                -TenantId $DeploymentConfig.TenantId `
                -ResourceName $(if ($RuleType -eq 'BudgetAlert') { $childParameter.BudgetName } else { 'SubscriptionAnomalyAlert' })
        }
        catch {
            # Record a child failure and allow the remaining rules and subscriptions to continue.
            return New-DeploymentResult `
                -Subscription $Subscription `
                -RuleType $RuleType `
                -Status 'Failed' `
                -InputIndex $InputIndex `
                -TenantId $DeploymentConfig.TenantId `
                -ResourceName $(if ($RuleType -eq 'BudgetAlert') { $childParameter.BudgetName } else { 'SubscriptionAnomalyAlert' }) `
                -Error $_.Exception.Message
        }
    }

    function Invoke-StandardCostAlertDeployment {
        # Deploy or preview the standard anomaly and budget rules for discovered subscriptions.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [object[]]$Subscription,

            [Parameter(Mandatory)]
            [pscustomobject]$DeploymentConfig
        )

        # Warn clearly when the current Azure CLI identity has no subscriptions to process.
        if ($Subscription.Count -eq 0) {
            Write-Warning 'No subscriptions were returned by the current Azure CLI account.'
            return
        }

        # Process every discovered subscription while skipping entries that cannot accept deployments.
        foreach ($currentSubscription in $Subscription) {
            if ($currentSubscription.state -ine 'Enabled') {
                Write-Output (New-DeploymentResult `
                    -Subscription $currentSubscription `
                    -RuleType 'All' `
                    -Status 'Skipped' `
                    -Error "Subscription state is '$($currentSubscription.state)'.")
                continue
            }

            # Attempt both independent standard rules even when one child deployment fails.
            Write-Output (Invoke-ChildDeployment `
                -Subscription $currentSubscription `
                -RuleType 'AnomalyAlert' `
                -DeploymentConfig $DeploymentConfig)
            Write-Output (Invoke-ChildDeployment `
                -Subscription $currentSubscription `
                -RuleType 'BudgetAlert' `
                -DeploymentConfig $DeploymentConfig)
        }
    }

    function Invoke-ConfiguredCostAlertDeployment {
        # Deploy each tenant group independently so one tenant or remote failure does not stop later objects.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [object[]]$DeploymentConfig
        )

        try {
            # Authenticate once per tenant, then process every requested subscription in that tenant.
            foreach ($tenantGroup in @($DeploymentConfig | Group-Object -Property TenantId)) {
                $tenantDeploymentConfig = @($tenantGroup.Group)

                try {
                    # Reuse the current Azure CLI credentials when they already belong to this tenant.
                    $currentTenantMatches = Test-AzureCliTenant -TenantId $tenantGroup.Name
                    $tenantName = Get-AzureCliTenantName -TenantId $tenantGroup.Name
                    $tenantDisplay = if ([string]::IsNullOrWhiteSpace($tenantName)) {
                        "'$($tenantGroup.Name)' (name unavailable)"
                    }
                    else {
                        "'$($tenantGroup.Name) ($tenantName)'"
                    }

                    if ($currentTenantMatches) {
                        # Report that the existing sign-in will be reused without prompting.
                        Write-Host (
                            "Azure CLI is already signed in to tenant {0}; reusing current credentials for subscription '{1}' ({2})." -f `
                                $tenantDisplay,
                                $tenantDeploymentConfig[0].SubscriptionId,
                                $tenantDeploymentConfig[0].SubscriptionName
                        ) -ForegroundColor Cyan
                    }
                    else {
                        # Show the target before prompting for credentials for a different tenant.
                        Write-Host (
                            "Azure sign-in required for tenant {0} and subscription '{1}' ({2})." -f `
                                $tenantDisplay,
                                $tenantDeploymentConfig[0].SubscriptionId,
                                $tenantDeploymentConfig[0].SubscriptionName
                        ) -ForegroundColor Cyan

                        Connect-AzureCliTenant `
                            -TenantId $tenantGroup.Name `
                            -SubscriptionId $tenantDeploymentConfig[0].SubscriptionId
                    }
                }
                catch {
                    # Emit an isolated failure for every row in a tenant that could not authenticate.
                    foreach ($currentDeploymentConfig in $tenantDeploymentConfig) {
                        $subscription = [pscustomobject]@{
                            id    = $currentDeploymentConfig.SubscriptionId
                            name  = $currentDeploymentConfig.SubscriptionName
                            state = 'Specified'
                        }

                        Write-Output (New-DeploymentResult `
                            -Subscription $subscription `
                            -RuleType $currentDeploymentConfig.RuleType `
                            -Status 'Failed' `
                            -InputIndex $currentDeploymentConfig.InputIndex `
                            -TenantId $currentDeploymentConfig.TenantId `
                            -ResourceName $(if ($currentDeploymentConfig.RuleType -eq 'BudgetAlert') { if ([string]::IsNullOrWhiteSpace($currentDeploymentConfig.AlertName)) { $currentDeploymentConfig.SubscriptionName } else { $currentDeploymentConfig.AlertName } } else { 'SubscriptionAnomalyAlert' }) `
                            -Error $_.Exception.Message)
                    }
                    continue
                }

                # Validate each subscription under its declared tenant before invoking the alert module.
                $subscriptionValidationError = @{}
                foreach ($currentDeploymentConfig in $tenantDeploymentConfig) {
                    if (-not $subscriptionValidationError.ContainsKey($currentDeploymentConfig.SubscriptionId)) {
                        try {
                            Confirm-InputTenantSubscription `
                                -TenantId $currentDeploymentConfig.TenantId `
                                -SubscriptionId $currentDeploymentConfig.SubscriptionId
                            $subscriptionValidationError[$currentDeploymentConfig.SubscriptionId] = ''
                        }
                        catch {
                            $subscriptionValidationError[$currentDeploymentConfig.SubscriptionId] = $_.Exception.Message
                        }
                    }
                }

                # Convert verified input metadata into the subscription shape expected by the shared result formatter.
                foreach ($currentDeploymentConfig in $tenantDeploymentConfig) {
                    $subscription = [pscustomobject]@{
                        id    = $currentDeploymentConfig.SubscriptionId
                        name  = $currentDeploymentConfig.SubscriptionName
                        state = 'Specified'
                    }
                    $validationError = $subscriptionValidationError[$currentDeploymentConfig.SubscriptionId]

                    if (-not [string]::IsNullOrWhiteSpace($validationError)) {
                        Write-Output (New-DeploymentResult `
                            -Subscription $subscription `
                            -RuleType $currentDeploymentConfig.RuleType `
                            -Status 'Failed' `
                            -InputIndex $currentDeploymentConfig.InputIndex `
                            -TenantId $currentDeploymentConfig.TenantId `
                            -ResourceName $(if ($currentDeploymentConfig.RuleType -eq 'BudgetAlert') { if ([string]::IsNullOrWhiteSpace($currentDeploymentConfig.AlertName)) { $currentDeploymentConfig.SubscriptionName } else { $currentDeploymentConfig.AlertName } } else { 'SubscriptionAnomalyAlert' }) `
                            -Error $validationError)
                        continue
                    }

                    Write-Output (Invoke-ChildDeployment `
                        -Subscription $subscription `
                        -RuleType $currentDeploymentConfig.RuleType `
                        -DeploymentConfig $currentDeploymentConfig `
                        -InputIndex $currentDeploymentConfig.InputIndex)
                }
            }
        }
        finally {
            # Intentionally leave the Azure CLI context on the final processed tenant.
        }
    }

    function Restore-SubscriptionContext {
        # Restore the Azure CLI context that was active before viewing or removal.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$SubscriptionId,

            [AllowEmptyString()]
            [string]$TenantId = ''
        )

        if (-not [string]::IsNullOrWhiteSpace($TenantId) -and
            -not (Test-AzureCliTenant -TenantId $TenantId)) {
            $null = az login `
                --tenant $TenantId `
                --subscription $SubscriptionId `
                --only-show-errors `
                --output none `
                2>$null
        }
        else {
            $null = az account set --subscription $SubscriptionId 2>$null
        }
        if ($LASTEXITCODE -ne 0) {
            Write-Warning "Unable to restore Azure CLI subscription '$SubscriptionId'."
        }
    }

    function Add-ViewMetadata {
        # Attach operation and source-input metadata to module inventory records.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [psobject]$Record,

            [Parameter(Mandatory)]
            [ValidateSet('View', 'ViewAll')]
            [string]$Operation,

            [int[]]$InputIndex = @()
        )

        $Record | Add-Member -MemberType NoteProperty -Name Operation -Value $Operation -Force -PassThru |
            Add-Member -MemberType NoteProperty -Name InputIndex -Value ([int[]]$InputIndex) -Force -PassThru
    }

    function New-ViewErrorResult {
        # Create a structured inventory error when a target cannot be queried.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [pscustomobject]$Target,

            [Parameter(Mandatory)]
            [string]$Error
        )

        [pscustomobject][ordered]@{
            SubscriptionName     = $Target.SubscriptionName
            SubscriptionId       = $Target.SubscriptionId
            SubscriptionState    = 'Specified'
            TenantId             = $Target.TenantId
            RuleType             = 'ViewError'
            Status               = 'Error'
            ConfigurationSummary = ''
            Operation             = 'View'
            InputIndex           = [int[]]$Target.InputIndex
            Error                = $Error
        }
    }

    function Invoke-ConfiguredCostAlertView {
        # Inventory each distinct configured subscription while preserving tenant routing.
        [CmdletBinding()]
        param([Parameter(Mandatory)][object[]]$DeploymentConfig)

        $originalContext = Get-AzureCliContext
        try {
            foreach ($tenantGroup in @($DeploymentConfig | Group-Object -Property TenantId)) {
                $tenantTargets = @(
                    $tenantGroup.Group |
                        Group-Object -Property SubscriptionId |
                        ForEach-Object {
                            $first = $_.Group[0]
                            [pscustomobject]@{
                                SubscriptionName = $first.SubscriptionName
                                SubscriptionId   = $first.SubscriptionId
                                TenantId         = $first.TenantId
                                InputIndex       = [int[]]$_.Group.InputIndex
                            }
                        }
                )

                try {
                    $tenantName = Get-AzureCliTenantName -TenantId $tenantGroup.Name
                    $tenantDisplay = if ([string]::IsNullOrWhiteSpace($tenantName)) {
                        "$($tenantGroup.Name) (name unavailable)"
                    }
                    else {
                        "$($tenantGroup.Name) ($tenantName)"
                    }
                    if (Test-AzureCliTenant -TenantId $tenantGroup.Name) {
                        Write-Host "Azure CLI is already signed in to tenant '$tenantDisplay'; reusing current credentials." -ForegroundColor Cyan
                    }
                    else {
                        Write-Host "Azure sign-in required for tenant '$tenantDisplay'." -ForegroundColor Cyan
                        Connect-AzureCliTenant `
                            -TenantId $tenantGroup.Name `
                            -SubscriptionId $tenantTargets[0].SubscriptionId
                    }
                }
                catch {
                    foreach ($target in $tenantTargets) {
                        New-ViewErrorResult -Target $target -Error $_.Exception.Message
                    }
                    continue
                }

                $validationError = @{}
                foreach ($target in $tenantTargets) {
                    try {
                        Confirm-InputTenantSubscription `
                            -TenantId $target.TenantId `
                            -SubscriptionId $target.SubscriptionId
                        $validationError[$target.SubscriptionId] = ''
                    }
                    catch {
                        $validationError[$target.SubscriptionId] = $_.Exception.Message
                    }
                }

                foreach ($target in $tenantTargets) {
                    if (-not [string]::IsNullOrWhiteSpace($validationError[$target.SubscriptionId])) {
                        New-ViewErrorResult -Target $target -Error $validationError[$target.SubscriptionId]
                        continue
                    }

                    try {
                        $records = @(
                            & (Get-Command -Name 'SubscriptionCostAlert\Get-SubscriptionCostAlert') `
                                -SubscriptionId $target.SubscriptionId `
                                -ErrorAction Stop
                        )
                        foreach ($record in $records) {
                            Add-ViewMetadata `
                                -Record $record `
                                -Operation 'View' `
                                -InputIndex $target.InputIndex
                        }
                    }
                    catch {
                        New-ViewErrorResult -Target $target -Error $_.Exception.Message
                    }
                }
            }
        }
        finally {
            # Restore the caller's complete Azure CLI context after any tenant switching.
            Restore-SubscriptionContext `
                -SubscriptionId $originalContext.SubscriptionId `
                -TenantId $originalContext.TenantId
        }
    }

    function Invoke-AllCostAlertView {
        # Inventory every subscription alert visible in the logged-in tenant.
        [CmdletBinding()]
        param()

        $records = @(
            & (Get-Command -Name 'SubscriptionCostAlert\Get-SubscriptionCostAlert') `
                -ErrorAction Stop
        )
        foreach ($record in $records) {
            Add-ViewMetadata -Record $record -Operation 'ViewAll'
        }
    }

    function New-RemovalResult {
        # Create a consistent result object for one configured removal target.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)][pscustomobject]$Target,
            [Parameter(Mandatory)][ValidateSet('Previewed', 'Succeeded', 'Failed', 'Cancelled')][string]$Status,
            [AllowEmptyString()][string]$Error = ''
        )

        [pscustomobject][ordered]@{
            SubscriptionName = $Target.SubscriptionName
            SubscriptionId   = $Target.SubscriptionId
            TenantId         = $Target.TenantId
            RuleType         = $Target.RuleType
            ResourceName     = $Target.ResourceName
            Operation        = 'Remove'
            Status           = $Status
            Error            = $Error
            InputIndex       = $Target.InputIndex
        }
    }

    function Get-RemovalTarget {
        # Translate each validated configuration object into its exact Azure resource target.
        [CmdletBinding()]
        param([Parameter(Mandatory)][object[]]$DeploymentConfig)

        foreach ($config in $DeploymentConfig) {
            [pscustomobject][ordered]@{
                SubscriptionName = $config.SubscriptionName
                SubscriptionId   = $config.SubscriptionId
                TenantId         = $config.TenantId
                RuleType         = $config.RuleType
                ResourceName     = if ($config.RuleType -eq 'BudgetAlert') {
                    if ([string]::IsNullOrWhiteSpace($config.AlertName)) { $config.SubscriptionName } else { $config.AlertName }
                }
                else { 'SubscriptionAnomalyAlert' }
                InputIndex       = $config.InputIndex
            }
        }
    }

    function Invoke-ChildRemoval {
        # Remove one exact configured alert and convert failures into a result object.
        [CmdletBinding()]
        param([Parameter(Mandatory)][pscustomobject]$Target)

        $childParameter = @{
            Confirm        = $false
            ErrorAction    = 'Stop'
            SubscriptionId = $Target.SubscriptionId
            AlertType      = if ($Target.RuleType -eq 'BudgetAlert') { 'Budget' } else { 'Anomaly' }
            WhatIf         = $false
        }
        if ($Target.RuleType -eq 'BudgetAlert') { $childParameter.BudgetName = $Target.ResourceName }
        else { $childParameter.ActionName = $Target.ResourceName }

        try {
            & (Get-Command -Name 'SubscriptionCostAlert\Remove-SubscriptionCostAlert') @childParameter | Out-Host
            New-RemovalResult -Target $Target -Status 'Succeeded'
        }
        catch {
            New-RemovalResult -Target $Target -Status 'Failed' -Error $_.Exception.Message
        }
    }

    function Invoke-CostAlertRemoval {
        # Preview, confirm, authenticate, and remove the exact configured alerts.
        [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
        param([Parameter(Mandatory)][object[]]$DeploymentConfig)

        $targets = @(Get-RemovalTarget -DeploymentConfig $DeploymentConfig)
        Write-Host 'The following configured Cost Management alerts are targeted for removal:'
        $targets | Format-Table SubscriptionName, SubscriptionId, TenantId, RuleType, ResourceName, InputIndex -AutoSize | Out-Host

        $approved = $PSCmdlet.ShouldProcess(
            "$($targets.Count) configured Cost Management alerts across $($DeploymentConfig.Count) input objects",
            'Remove'
        )
        if (-not $approved) {
            $status = if ($WhatIfPreference) { 'Previewed' } else { 'Cancelled' }
            foreach ($target in $targets) { New-RemovalResult -Target $target -Status $status }
            return
        }

        $originalContext = Get-AzureCliContext
        try {
            foreach ($tenantGroup in @($targets | Group-Object TenantId)) {
                $tenantTargets = @($tenantGroup.Group)
                try {
                    if (-not (Test-AzureCliTenant -TenantId $tenantGroup.Name)) {
                        $tenantName = Get-AzureCliTenantName -TenantId $tenantGroup.Name
                        $display = if ([string]::IsNullOrWhiteSpace($tenantName)) { "$($tenantGroup.Name) (name unavailable)" } else { "$($tenantGroup.Name) ($tenantName)" }
                        Write-Host "Azure sign-in required for tenant '$display'." -ForegroundColor Cyan
                        Connect-AzureCliTenant -TenantId $tenantGroup.Name -SubscriptionId $tenantTargets[0].SubscriptionId
                    }
                    $validation = @{}
                    foreach ($target in $tenantTargets) {
                        if (-not $validation.ContainsKey($target.SubscriptionId)) {
                            try { Confirm-InputTenantSubscription -TenantId $target.TenantId -SubscriptionId $target.SubscriptionId; $validation[$target.SubscriptionId] = '' }
                            catch { $validation[$target.SubscriptionId] = $_.Exception.Message }
                        }
                    }
                    foreach ($target in $tenantTargets) {
                        if (-not [string]::IsNullOrWhiteSpace($validation[$target.SubscriptionId])) { New-RemovalResult -Target $target -Status 'Failed' -Error $validation[$target.SubscriptionId] }
                        else { Invoke-ChildRemoval -Target $target }
                    }
                }
                catch {
                    foreach ($target in $tenantTargets) { New-RemovalResult -Target $target -Status 'Failed' -Error $_.Exception.Message }
                }
            }
        }
        finally {
            if ($null -ne $originalContext) {
                Restore-SubscriptionContext `
                    -SubscriptionId $originalContext.SubscriptionId `
                    -TenantId $originalContext.TenantId
            }
        }
    }
}
#endregion

#region EXECUTION
# Run the workflow from the script directory and restore the caller's working directory.
try {
    Push-Location -Path $PSScriptRoot
    # Collect all pipeline objects so validation and confirmation cover the complete batch.
    $pipelineObjects = @($input)
    if ($pipelineObjects.Count -gt 0) {
        $InputObject = [pscustomobject[]]$pipelineObjects
    }
    & $Main
}
finally {
    Pop-Location
}
#endregion
