<#
# -------------------------------------------------------------------------
# Program: Deploy-AllSubscriptionCostAlerts.ps1
# Description: Deploy standard Cost Management alerts to enabled Azure subscriptions.
# Context: ALZ lab - FinOps cross-subscription cost alert configuration.
# Author: Greg Tate
# -------------------------------------------------------------------------
.SYNOPSIS
Deploys or previews standard Cost Management alerts for enabled subscriptions.

.DESCRIPTION
The SharedDefaults parameter set discovers enabled subscriptions in the current
Azure CLI account and invokes the SubscriptionCostAlert module for each
standard alert type. One or more email addresses are used for all alert
recipients. The optional NotificationEmail identifies the anomaly alert's
responsible contact; when it is omitted, the first recipient is used.

The Csv parameter set reads one Budget or Anomaly deployment per row. It
validates every CSV row before contacting Azure, uses SubscriptionId as the
target, and treats SubscriptionName as report-only metadata. The script emits
one result object per rule deployment and continues after remote failures.

.CONTEXT
ALZ lab - FinOps cross-subscription cost alert configuration.

.AUTHOR
Greg Tate

.NOTES
Program: Deploy-AllSubscriptionCostAlerts.ps1
#>

[CmdletBinding(DefaultParameterSetName = 'SharedDefaults', SupportsShouldProcess = $true)]
param(
    [Parameter(
        ParameterSetName = 'SharedDefaults',
        Mandatory,
        HelpMessage = 'One or more email addresses used as recipients for every anomaly and budget alert.'
    )]
    [ValidateNotNullOrEmpty()]
    [string[]]$EmailRecipient,

    [Parameter(
        ParameterSetName = 'SharedDefaults',
        Mandatory,
        HelpMessage = 'Positive whole-currency amount used for every monthly subscription budget.'
    )]
    [ValidateRange(1, [int]::MaxValue)]
    [int]$BudgetAmount,

    [Parameter(
        ParameterSetName = 'SharedDefaults',
        HelpMessage = 'Email address for the anomaly alert responsible contact. Defaults to the first EmailRecipient value.'
    )]
    [AllowEmptyString()]
    [string]$NotificationEmail = '',

    [Parameter(
        ParameterSetName = 'CsvPath',
        Mandatory,
        HelpMessage = 'Path to a CSV containing one Budget or Anomaly alert deployment per row.'
    )]
    [ValidateNotNullOrEmpty()]
    [string]$CsvPath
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

    # Validate the selected input mode before any Azure CLI or module deployment calls.
    if ($PSCmdlet.ParameterSetName -eq 'CsvPath') {
        $deploymentConfig = Import-CsvDeploymentConfig -Path $CsvPath
    }
    else {
        Confirm-EmailRecipient -EmailRecipient $EmailRecipient
        $deploymentConfig = New-DeploymentConfig
    }

    # Verify Azure CLI access and import the module after input validation succeeds.
    Confirm-DeploymentPrerequisite
    Import-SubscriptionCostAlertModule

    if ($PSCmdlet.ParameterSetName -eq 'CsvPath') {
        # Deploy one requested alert per validated CSV row without broad subscription discovery.
        Invoke-CsvCostAlertDeployment -DeploymentConfig $deploymentConfig
        return
    }

    # Discover subscriptions without changing the caller's active Azure CLI subscription.
    $subscription = Get-Subscription

    # Deploy or preview the standard rule set and return one result per subscription rule.
    Invoke-StandardCostAlertDeployment `
        -Subscription $subscription `
        -DeploymentConfig $deploymentConfig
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
            ActualPercent         = 0
            BudgetAmount          = $BudgetAmount
            CsvRowNumber          = 0
            EmailRecipient        = [string[]]$EmailRecipient
            ForecastedPercent     = 0
            HasActualPercent      = $false
            HasForecastedPercent  = $false
            NotificationEmail     = $effectiveNotificationEmail
        }
    }

    function Import-CsvDeploymentConfig {
        # Import and validate every CSV row before any Azure CLI deployment calls occur.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$Path
        )

        # Confirm the file exists and exposes the required deployment columns.
        if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
            throw "CSV file '$Path' was not found."
        }

        $headerLine = Get-Content -LiteralPath $Path -TotalCount 1
        if ([string]::IsNullOrWhiteSpace($headerLine)) {
            throw "CSV file '$Path' must contain a header row."
        }

        try {
            $headerSample = @($headerLine, $headerLine) | ConvertFrom-Csv -ErrorAction Stop
            $headerName = @($headerSample[0].PSObject.Properties.Name)
            $csvRow = @(Import-Csv -LiteralPath $Path -ErrorAction Stop)
        }
        catch {
            throw "Unable to parse CSV file '$Path': $($_.Exception.Message)"
        }

        $requiredColumn = @(
            'EmailRecipient'
            'AlertType'
            'SubscriptionId'
            'SubscriptionName'
            'BudgetAmount'
            'BudgetPercent'
            'ForecastedPercent'
        )
        $missingColumn = @($requiredColumn | Where-Object { $_ -notin $headerName })
        if ($missingColumn.Count -gt 0) {
            throw "CSV file '$Path' is missing required column(s): $($missingColumn -join ', ')."
        }
        if ($csvRow.Count -eq 0) {
            throw "CSV file '$Path' must contain at least one deployment row."
        }

        # Gather every structural row error before allowing any deployment to start.
        $validationError = [System.Collections.Generic.List[string]]::new()
        $deploymentConfig = [System.Collections.Generic.List[object]]::new()
        $deploymentKey = @{}
        $rowNumber = 2

        foreach ($row in $csvRow) {
            $emailRecipient = @(
                ([string]$row.EmailRecipient).Split(';') |
                    ForEach-Object { $_.Trim() } |
                    Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
            )
            $alertType = ([string]$row.AlertType).Trim()
            $subscriptionId = ([string]$row.SubscriptionId).Trim()
            $subscriptionName = ([string]$row.SubscriptionName).Trim()
            $budgetAmountText = ([string]$row.BudgetAmount).Trim()
            $budgetPercentText = ([string]$row.BudgetPercent).Trim()
            $forecastedPercentText = ([string]$row.ForecastedPercent).Trim()
            $budgetAmountValue = 0
            $budgetPercentValue = 0
            $forecastedPercentValue = 0
            $rowIsValid = $true

            # Require a non-empty recipient list, a supported alert type, and a canonical subscription identifier.
            if ($emailRecipient.Count -eq 0) {
                $validationError.Add("Row ${rowNumber}: EmailRecipient must contain at least one semicolon-delimited email address.")
                $rowIsValid = $false
            }
            if ($alertType -notin @('Budget', 'Anomaly')) {
                $validationError.Add("Row ${rowNumber}: AlertType must be Budget or Anomaly.")
                $rowIsValid = $false
            }
            if ($subscriptionId -notmatch '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$') {
                $validationError.Add("Row ${rowNumber}: SubscriptionId must be a GUID.")
                $rowIsValid = $false
            }

            # Apply alert-type-specific column requirements without interpreting SubscriptionName as an Azure lookup key.
            if ($alertType -eq 'Budget') {
                if (-not [int]::TryParse($budgetAmountText, [ref]$budgetAmountValue) -or $budgetAmountValue -lt 1) {
                    $validationError.Add("Row ${rowNumber}: BudgetAmount must be a positive whole number for Budget alerts.")
                    $rowIsValid = $false
                }
                if (-not [int]::TryParse($budgetPercentText, [ref]$budgetPercentValue) -or $budgetPercentValue -lt 1) {
                    $validationError.Add("Row ${rowNumber}: BudgetPercent must be a positive whole number for Budget alerts.")
                    $rowIsValid = $false
                }
                if (-not [int]::TryParse($forecastedPercentText, [ref]$forecastedPercentValue) -or $forecastedPercentValue -lt 1) {
                    $validationError.Add("Row ${rowNumber}: ForecastedPercent must be a positive whole number for Budget alerts.")
                    $rowIsValid = $false
                }
            }
            elseif ($alertType -eq 'Anomaly' -and (
                -not [string]::IsNullOrWhiteSpace($budgetAmountText) -or
                -not [string]::IsNullOrWhiteSpace($budgetPercentText) -or
                -not [string]::IsNullOrWhiteSpace($forecastedPercentText))) {
                $validationError.Add("Row ${rowNumber}: BudgetAmount, BudgetPercent, and ForecastedPercent must be blank for Anomaly alerts.")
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
                        ActualPercent         = $budgetPercentValue
                        BudgetAmount          = $budgetAmountValue
                        CsvRowNumber          = $rowNumber
                        EmailRecipient        = [string[]]$emailRecipient
                        ForecastedPercent     = $forecastedPercentValue
                        HasActualPercent      = ($alertType -eq 'Budget')
                        HasForecastedPercent  = ($alertType -eq 'Budget')
                        NotificationEmail     = $emailRecipient[0]
                        RuleType              = if ($alertType -eq 'Budget') { 'BudgetAlert' } else { 'AnomalyAlert' }
                        SubscriptionId        = $subscriptionId
                        SubscriptionName      = $subscriptionName
                    })
            }

            $rowNumber++
        }

        if ($validationError.Count -gt 0) {
            throw "CSV validation failed:`n - $($validationError -join "`n - ")"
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
            [ValidateSet('Succeeded', 'Failed', 'Skipped')]
            [string]$Status,

            [int]$CsvRowNumber = 0,

            [AllowEmptyString()]
            [string]$Error = ''
        )

        # Return the deployment outcome together with the source subscription metadata.
        return [pscustomobject][ordered]@{
            SubscriptionName  = $Subscription.name
            SubscriptionId    = $Subscription.id
            SubscriptionState = $Subscription.state
            RuleType          = $RuleType
            Status            = $Status
            Error             = $Error
            CsvRowNumber      = if ($CsvRowNumber -gt 0) { $CsvRowNumber } else { $null }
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

            [int]$CsvRowNumber = 0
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
                -Status 'Succeeded' `
                -CsvRowNumber $CsvRowNumber
        }
        catch {
            # Record a child failure and allow the remaining rules and subscriptions to continue.
            return New-DeploymentResult `
                -Subscription $Subscription `
                -RuleType $RuleType `
                -Status 'Failed' `
                -CsvRowNumber $CsvRowNumber `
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

    function Invoke-CsvCostAlertDeployment {
        # Deploy each validated CSV request independently so one remote failure does not stop later rows.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [object[]]$DeploymentConfig
        )

        # Convert CSV metadata into the subscription shape expected by the shared result formatter.
        foreach ($currentDeploymentConfig in $DeploymentConfig) {
            $subscription = [pscustomobject]@{
                id    = $currentDeploymentConfig.SubscriptionId
                name  = $currentDeploymentConfig.SubscriptionName
                state = 'Specified'
            }

            Write-Output (Invoke-ChildDeployment `
                -Subscription $subscription `
                -RuleType $currentDeploymentConfig.RuleType `
                -DeploymentConfig $currentDeploymentConfig `
                -CsvRowNumber $currentDeploymentConfig.CsvRowNumber)
        }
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
