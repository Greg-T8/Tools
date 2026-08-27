<#
# -------------------------------------------------------------------------
# Program: Remove-AllSubscriptionCostAlerts.ps1
# Description: Remove standard Cost Management alerts from selected Azure subscriptions.
# Context: ALZ lab - FinOps cross-subscription cost alert cleanup.
# Author: Greg Tate
# -------------------------------------------------------------------------
.SYNOPSIS
Removes standard Cost Management alerts from selected Azure subscriptions.

.DESCRIPTION
Accepts explicit subscription IDs or a tenant-aware CSV containing
SubscriptionName, SubscriptionId, and TenantID. The workflow previews the
standard budget and anomaly-alert deletion targets, requests one high-impact
confirmation, continues after independent failures, and restores the Azure CLI
subscription that was active before cleanup.

.CONTEXT
ALZ lab - FinOps cross-subscription cost alert cleanup.

.AUTHOR
Greg Tate

.NOTES
Program: Remove-AllSubscriptionCostAlerts.ps1
#>

[CmdletBinding(
    DefaultParameterSetName = 'SubscriptionId',
    SupportsShouldProcess = $true,
    ConfirmImpact = 'High'
)]
param(
    [Parameter(
        Mandatory,
        ParameterSetName = 'SubscriptionId',
        HelpMessage = 'One or more subscription IDs. Azure CLI discovery resolves each subscription name and tenant.'
    )]
    [ValidateNotNullOrEmpty()]
    [string[]]$SubscriptionId,

    [Parameter(
        Mandatory,
        ParameterSetName = 'CsvPath',
        HelpMessage = 'Path to a CSV whose first columns are SubscriptionName, SubscriptionId, and TenantID.'
    )]
    [ValidateNotNullOrEmpty()]
    [string]$CsvPath
)

#region CONFIGURATION
# Define the standard alert names and built module used for each removal.
$ScriptConfig = [ordered]@{
    AnomalyActionName          = 'SubscriptionAnomalyAlert'
    ModuleManifestRelativePath = 'SubscriptionCostAlert\SubscriptionCostAlert.psd1'
}
#endregion

#region MAIN
# Run the tenant-aware cross-subscription cost-alert cleanup workflow.
$Main = {
    . $Helpers

    # Validate every supplied input before Azure CLI or module removal calls occur.
    $removalConfig = if ($PSCmdlet.ParameterSetName -eq 'CsvPath') {
        Import-CsvRemovalConfig -Path $CsvPath
    }
    else {
        Confirm-SubscriptionIdInput -SubscriptionId $SubscriptionId
    }

    # Verify Azure CLI access and import the singular module removal command.
    Confirm-RemovalPrerequisite
    Import-SubscriptionCostAlertModule

    # Resolve direct IDs only after local validation and Azure CLI prerequisites succeed.
    if ($PSCmdlet.ParameterSetName -eq 'SubscriptionId') {
        $removalConfig = Resolve-SubscriptionIdRemovalConfig -SubscriptionId $removalConfig
    }

    # Present, confirm, and process the requested cleanup operation.
    Invoke-StandardCostAlertRemoval -RemovalConfig $removalConfig
}
#endregion

#region HELPERS
# Define functions for input validation, tenant routing, module invocation, and reporting.
$Helpers = {
    function Confirm-CommandAvailability {
        # Ensure that a required command is installed before cleanup starts.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$CommandName,

            [Parameter(Mandatory)]
            [string]$FailureMessage
        )

        # Stop with a clear prerequisite error when the command is unavailable.
        if (-not (Get-Command -Name $CommandName -ErrorAction SilentlyContinue)) {
            throw $FailureMessage
        }
    }

    function Confirm-RemovalPrerequisite {
        # Verify that Azure CLI is installed and the current session is authenticated.
        [CmdletBinding()]
        param()

        # Confirm that Azure CLI can be called from the current PowerShell session.
        Confirm-CommandAvailability `
            -CommandName 'az' `
            -FailureMessage 'Azure CLI is required. Install it and re-run this script.'

        # Confirm that Azure CLI has an authenticated account and active subscription.
        $null = az account show --output none 2>$null
        if ($LASTEXITCODE -ne 0) {
            throw "Azure CLI is not logged in. Run 'az login' or select the required profile and re-run this script."
        }
    }

    function ConvertTo-NormalizedGuid {
        # Validate and normalize one identifier that must be a GUID.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$Value,

            [Parameter(Mandatory)]
            [string]$FieldName,

            [Parameter(Mandatory)]
            [string]$Context
        )

        # Reject blank and malformed identifiers before Azure CLI is called.
        $parsedGuid = [guid]::Empty
        if (-not [guid]::TryParse($Value.Trim(), [ref]$parsedGuid)) {
            throw "$Context $FieldName must be a GUID."
        }

        # Return the canonical identifier form used for duplicate detection and matching.
        return $parsedGuid.ToString()
    }

    function Confirm-SubscriptionIdInput {
        # Validate direct subscription IDs before Azure CLI discovery is attempted.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string[]]$SubscriptionId
        )

        # Normalize every ID and reject duplicate requests before any target can be resolved.
        $normalizedSubscriptionId = [System.Collections.Generic.List[string]]::new()
        $seenSubscriptionId = [System.Collections.Generic.HashSet[string]]::new(
            [System.StringComparer]::OrdinalIgnoreCase
        )
        foreach ($currentSubscriptionId in $SubscriptionId) {
            $normalizedId = ConvertTo-NormalizedGuid `
                -Value $currentSubscriptionId `
                -FieldName 'SubscriptionId' `
                -Context 'Parameter value'
            if (-not $seenSubscriptionId.Add($normalizedId)) {
                throw "SubscriptionId '$normalizedId' was supplied more than once."
            }

            $normalizedSubscriptionId.Add($normalizedId)
        }

        return @($normalizedSubscriptionId)
    }

    function Get-AzureCliSubscription {
        # Retrieve all subscriptions visible to the authenticated Azure CLI account.
        [CmdletBinding()]
        param()

        # Refresh account data without selecting or modifying a target subscription.
        $subscriptionOutput = az account list `
            --all `
            --refresh `
            --only-show-errors `
            --output json `
            2>&1
        if ($LASTEXITCODE -ne 0) {
            throw 'Unable to retrieve subscriptions from the current Azure CLI account.'
        }

        # Treat an empty discovery result as a valid response with no usable targets.
        $subscriptionJson = ($subscriptionOutput | Out-String).Trim()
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

    function Resolve-SubscriptionIdRemovalConfig {
        # Resolve direct subscription IDs to the subscription names and tenant IDs required for removal.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string[]]$SubscriptionId
        )

        # Index Azure CLI discovery data so all requested IDs are resolved before removal planning.
        $subscriptionById = @{}
        foreach ($azureSubscription in Get-AzureCliSubscription) {
            if (-not [string]::IsNullOrWhiteSpace($azureSubscription.id)) {
                $subscriptionById[$azureSubscription.id] = $azureSubscription
            }
        }

        # Resolve each requested ID and retain all errors before any deletion can start.
        $validationError = [System.Collections.Generic.List[string]]::new()
        $removalConfig = [System.Collections.Generic.List[object]]::new()
        foreach ($currentSubscriptionId in $SubscriptionId) {
            if (-not $subscriptionById.ContainsKey($currentSubscriptionId)) {
                $validationError.Add("SubscriptionId '$currentSubscriptionId' was not returned by Azure CLI discovery.")
                continue
            }

            $azureSubscription = $subscriptionById[$currentSubscriptionId]
            if ([string]::IsNullOrWhiteSpace($azureSubscription.name)) {
                $validationError.Add("Azure CLI did not return a subscription name for '$currentSubscriptionId'.")
                continue
            }

            try {
                $tenantId = ConvertTo-NormalizedGuid `
                    -Value $azureSubscription.tenantId `
                    -FieldName 'TenantID' `
                    -Context "Azure CLI subscription '$currentSubscriptionId'"
            }
            catch {
                $validationError.Add($_.Exception.Message)
                continue
            }

            $removalConfig.Add([pscustomobject][ordered]@{
                    SubscriptionName = $azureSubscription.name.Trim()
                    SubscriptionId   = $currentSubscriptionId
                    TenantId         = $tenantId
                    Source           = 'SubscriptionId'
                })
        }

        # Fail the complete operation when any requested ID cannot be resolved.
        if ($validationError.Count -gt 0) {
            throw "Subscription ID validation failed: $($validationError -join ' ')"
        }

        return @($removalConfig)
    }

    function Import-CsvRemovalConfig {
        # Import and validate every tenant-aware CSV row before Azure CLI removal calls occur.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$Path
        )

        # Confirm the file exists and starts with the required ordered column names.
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

        # Require the documented column order because these fields define destructive targets.
        $requiredColumn = @('SubscriptionName', 'SubscriptionId', 'TenantID')
        $expectedHeader = $requiredColumn -join ','
        $actualHeader = if ($headerName.Count -ge $requiredColumn.Count) {
            @($headerName[0..2]) -join ','
        }
        else {
            ''
        }
        if ($actualHeader -cne $expectedHeader) {
            throw "CSV file '$Path' must begin with columns: SubscriptionName,SubscriptionId,TenantID."
        }
        if ($csvRow.Count -eq 0) {
            throw "CSV file '$Path' must contain at least one subscription row."
        }

        # Validate the complete file and retain every error so no partial cleanup can start.
        $validationError = [System.Collections.Generic.List[string]]::new()
        $seenSubscriptionId = [System.Collections.Generic.HashSet[string]]::new(
            [System.StringComparer]::OrdinalIgnoreCase
        )
        $removalConfig = [System.Collections.Generic.List[object]]::new()
        $rowNumber = 2
        foreach ($row in $csvRow) {
            $subscriptionName = ([string]$row.SubscriptionName).Trim()
            $rowIsValid = $true

            # Require the budget name supplied by the CSV to be nonblank.
            if ([string]::IsNullOrWhiteSpace($subscriptionName)) {
                $validationError.Add("Row ${rowNumber}: SubscriptionName cannot be blank.")
                $rowIsValid = $false
            }

            # Normalize the subscription and tenant identifiers before using them as Azure targets.
            try {
                $subscriptionId = ConvertTo-NormalizedGuid `
                    -Value ([string]$row.SubscriptionId).Trim() `
                    -FieldName 'SubscriptionId' `
                    -Context "Row $rowNumber"
            }
            catch {
                $validationError.Add($_.Exception.Message)
                $rowIsValid = $false
            }
            try {
                $tenantId = ConvertTo-NormalizedGuid `
                    -Value ([string]$row.TenantID).Trim() `
                    -FieldName 'TenantID' `
                    -Context "Row $rowNumber"
            }
            catch {
                $validationError.Add($_.Exception.Message)
                $rowIsValid = $false
            }

            # Reject duplicate subscriptions because every subscription has one standard alert pair.
            if ($rowIsValid -and -not $seenSubscriptionId.Add($subscriptionId)) {
                $validationError.Add("Row ${rowNumber}: SubscriptionId '$subscriptionId' is duplicated.")
                $rowIsValid = $false
            }

            # Retain only valid rows after the full-file validation pass completes.
            if ($rowIsValid) {
                $removalConfig.Add([pscustomobject][ordered]@{
                        SubscriptionName = $subscriptionName
                        SubscriptionId   = $subscriptionId
                        TenantId         = $tenantId
                        Source           = 'CsvPath'
                    })
            }

            $rowNumber++
        }

        # Stop before Azure operations when the CSV contains any malformed target.
        if ($validationError.Count -gt 0) {
            throw "CSV validation failed: $($validationError -join ' ')"
        }

        return @($removalConfig)
    }

    function Import-SubscriptionCostAlertModule {
        # Import the built module that owns the singular alert removal command.
        [CmdletBinding()]
        param()

        # Resolve the module manifest relative to this bulk cleanup script.
        $manifestPath = Join-Path `
            -Path $PSScriptRoot `
            -ChildPath $ScriptConfig.ModuleManifestRelativePath
        if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) {
            throw "Built module manifest '$manifestPath' was not found. Run Build-SubscriptionCostAlertModule.ps1 first."
        }

        Import-Module -Name $manifestPath -Force -ErrorAction Stop
    }

    function Get-CurrentSubscriptionId {
        # Retrieve the active Azure CLI subscription for defensive restoration after cleanup.
        [CmdletBinding()]
        param()

        # Query the caller's current subscription without changing Azure CLI state.
        $currentSubscriptionId = az account show --query id --output tsv 2>$null
        if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($currentSubscriptionId)) {
            return $null
        }

        # Normalize the Azure CLI text response before retaining the identifier.
        return ($currentSubscriptionId | Out-String).Trim()
    }

    function Restore-Subscription {
        # Restore the Azure CLI subscription that was active before bulk cleanup.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$SubscriptionId
        )

        # Avoid changing Azure CLI state when the original subscription is still active.
        $activeSubscriptionId = az account show --query id --output tsv 2>$null
        if (
            $LASTEXITCODE -eq 0 -and
            -not [string]::IsNullOrWhiteSpace($activeSubscriptionId) -and
            ($activeSubscriptionId | Out-String).Trim() -eq $SubscriptionId
        ) {
            return
        }

        # Attempt restoration without replacing the cleanup results with a context error.
        $null = az account set --subscription $SubscriptionId 2>$null
        if ($LASTEXITCODE -ne 0) {
            Write-Warning "Unable to restore Azure CLI subscription '$SubscriptionId'."
        }
    }

    function Test-AzureCliTenant {
        # Determine whether Azure CLI is already authenticated to the requested tenant.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$TenantId
        )

        # Query only the active tenant so matching credentials can be reused without prompting.
        $currentTenantOutput = az account show `
            --query tenantId `
            --output tsv `
            --only-show-errors `
            2>&1
        if ($LASTEXITCODE -ne 0) {
            return $false
        }

        # Compare canonical tenant identifiers without changing the current Azure CLI context.
        return (($currentTenantOutput | Out-String).Trim() -ieq $TenantId)
    }

    function Connect-AzureCliTenant {
        # Authenticate Azure CLI to one target tenant and select a valid subscription in that tenant.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$TenantId,

            [Parameter(Mandatory)]
            [string]$SubscriptionId
        )

        # Sign in once per tenant group so its subscriptions are available to child removals.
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

    function Confirm-TenantSubscription {
        # Confirm that a selected subscription is accessible from its declared or resolved tenant.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$TenantId,

            [Parameter(Mandatory)]
            [string]$SubscriptionId
        )

        # Query the exact target without changing the subscription selected for the tenant group.
        $subscriptionOutput = az account show `
            --subscription $SubscriptionId `
            --query '{id:id,tenantId:tenantId}' `
            --output json `
            --only-show-errors `
            2>&1
        if ($LASTEXITCODE -ne 0) {
            throw "Subscription '$SubscriptionId' is not accessible after authenticating to TenantID '$TenantId'."
        }

        # Reject stale IDs and cross-tenant mappings before module removal begins.
        try {
            $subscription = (($subscriptionOutput | Out-String).Trim() | ConvertFrom-Json -ErrorAction Stop)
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

    function Get-RemovalTarget {
        # Build the exact budget and anomaly-alert deletion targets for every requested subscription.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [object[]]$RemovalConfig
        )

        # Emit the two standard alert targets for each validated subscription.
        foreach ($subscription in $RemovalConfig) {
            Write-Output ([pscustomobject][ordered]@{
                    SubscriptionName = $subscription.SubscriptionName
                    SubscriptionId   = $subscription.SubscriptionId
                    TenantId         = $subscription.TenantId
                    RuleType         = 'BudgetAlert'
                    ResourceName     = $subscription.SubscriptionName
                })
            Write-Output ([pscustomobject][ordered]@{
                    SubscriptionName = $subscription.SubscriptionName
                    SubscriptionId   = $subscription.SubscriptionId
                    TenantId         = $subscription.TenantId
                    RuleType         = 'AnomalyAlert'
                    ResourceName     = $ScriptConfig.AnomalyActionName
                })
        }
    }

    function Show-RemovalPlan {
        # Display every exact resource target before requesting batch confirmation.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [object[]]$RemovalTarget
        )

        # Render the deletion plan as host output rather than pipeline results.
        Write-Host 'The following Cost Management alerts are targeted for deletion:'
        $RemovalTarget |
            Format-Table `
                -Property SubscriptionName, SubscriptionId, TenantId, RuleType, ResourceName `
                -AutoSize |
            Out-Host
    }

    function Confirm-RemovalPlan {
        # Request one high-impact confirmation for the complete cleanup plan.
        [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
        param(
            [Parameter(Mandatory)]
            [int]$ResourceCount,

            [Parameter(Mandatory)]
            [int]$SubscriptionCount
        )

        # Return the user's decision while allowing PowerShell to handle WhatIf and Confirm.
        return $PSCmdlet.ShouldProcess(
            "$ResourceCount standard Cost Management alerts across $SubscriptionCount Azure subscriptions",
            'Delete'
        )
    }

    function ConvertTo-RemovalResult {
        # Create a consistent pipeline object for one removal target.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [pscustomobject]$RemovalTarget,

            [Parameter(Mandatory)]
            [ValidateSet('Previewed', 'Succeeded', 'Failed', 'Cancelled')]
            [string]$Status,

            [AllowEmptyString()]
            [string]$ErrorMessage = ''
        )

        # Return target identity, outcome, and any captured error details.
        return [pscustomobject][ordered]@{
            SubscriptionName = $RemovalTarget.SubscriptionName
            SubscriptionId   = $RemovalTarget.SubscriptionId
            TenantId         = $RemovalTarget.TenantId
            RuleType         = $RemovalTarget.RuleType
            ResourceName     = $RemovalTarget.ResourceName
            Status           = $Status
            Error            = $ErrorMessage
        }
    }

    function Invoke-ChildRemoval {
        # Invoke the matching module removal command and capture its outcome.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [pscustomobject]$RemovalTarget
        )

        # Supply common module parameters after the parent batch confirmation succeeds.
        $childParameter = @{
            Confirm        = $false
            ErrorAction    = 'Stop'
            SubscriptionId = $RemovalTarget.SubscriptionId
            WhatIf         = $false
        }

        # Select the module parameter set and resource-name parameter for this rule type.
        if ($RemovalTarget.RuleType -eq 'BudgetAlert') {
            $childParameter.AlertType = 'Budget'
            $childParameter.BudgetName = $RemovalTarget.ResourceName
        }
        else {
            $childParameter.AlertType = 'Anomaly'
            $childParameter.ActionName = $RemovalTarget.ResourceName
        }

        # Isolate each child operation so later alert targets remain independent.
        try {
            & (Get-Command -Name 'SubscriptionCostAlert\Remove-SubscriptionCostAlert') @childParameter | Out-Host
            return ConvertTo-RemovalResult `
                -RemovalTarget $RemovalTarget `
                -Status 'Succeeded'
        }
        catch {
            # Record the failure and allow later alert targets to continue processing.
            return ConvertTo-RemovalResult `
                -RemovalTarget $RemovalTarget `
                -Status 'Failed' `
                -ErrorMessage $_.Exception.Message
        }
    }

    function Invoke-TenantRemoval {
        # Authenticate, validate, and remove alert targets for one tenant without stopping later tenants.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [object[]]$RemovalTarget,

            [Parameter(Mandatory)]
            [string]$TenantId
        )

        # Authenticate once per tenant before validating or removing any tenant targets.
        try {
            if (-not (Test-AzureCliTenant -TenantId $TenantId)) {
                Write-Host "Azure sign-in required for TenantID '$TenantId'." -ForegroundColor Cyan
                Connect-AzureCliTenant `
                    -TenantId $TenantId `
                    -SubscriptionId $RemovalTarget[0].SubscriptionId
            }
        }
        catch {
            # Emit one isolated failure for every target in a tenant that cannot authenticate.
            foreach ($target in $RemovalTarget) {
                Write-Output (ConvertTo-RemovalResult `
                    -RemovalTarget $target `
                    -Status 'Failed' `
                    -ErrorMessage $_.Exception.Message)
            }
            return
        }

        # Validate each subscription once before either standard alert removal begins.
        $subscriptionValidationError = @{}
        foreach ($target in $RemovalTarget) {
            if ($subscriptionValidationError.ContainsKey($target.SubscriptionId)) {
                continue
            }

            try {
                Confirm-TenantSubscription `
                    -TenantId $TenantId `
                    -SubscriptionId $target.SubscriptionId
                $subscriptionValidationError[$target.SubscriptionId] = ''
            }
            catch {
                $subscriptionValidationError[$target.SubscriptionId] = $_.Exception.Message
            }
        }

        # Invoke every independently validated target while preserving later target processing.
        foreach ($target in $RemovalTarget) {
            $validationError = $subscriptionValidationError[$target.SubscriptionId]
            if (-not [string]::IsNullOrWhiteSpace($validationError)) {
                Write-Output (ConvertTo-RemovalResult `
                    -RemovalTarget $target `
                    -Status 'Failed' `
                    -ErrorMessage $validationError)
                continue
            }

            Write-Output (Invoke-ChildRemoval -RemovalTarget $target)
        }
    }

    function Invoke-StandardCostAlertRemoval {
        # Preview, confirm, and execute the requested alert-removal plan.
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [object[]]$RemovalConfig
        )

        # Build and display the exact resource targets before confirmation.
        $removalTarget = @(Get-RemovalTarget -RemovalConfig $RemovalConfig)
        Show-RemovalPlan -RemovalTarget $removalTarget
        $removalApproved = Confirm-RemovalPlan `
            -ResourceCount $removalTarget.Count `
            -SubscriptionCount $RemovalConfig.Count

        # Return one non-mutating result per target when previewed or declined.
        if (-not $removalApproved) {
            $status = if ($WhatIfPreference) { 'Previewed' } else { 'Cancelled' }
            foreach ($target in $removalTarget) {
                Write-Output (ConvertTo-RemovalResult `
                    -RemovalTarget $target `
                    -Status $status)
            }
            return
        }

        # Preserve the caller's Azure CLI subscription across all tenant operations.
        $originalSubscriptionId = Get-CurrentSubscriptionId
        try {
            # Process tenant groups independently so one sign-in or target failure does not stop cleanup.
            foreach ($tenantGroup in @($removalTarget | Group-Object -Property TenantId)) {
                Write-Output (Invoke-TenantRemoval `
                    -RemovalTarget @($tenantGroup.Group) `
                    -TenantId $tenantGroup.Name)
            }
        }
        finally {
            # Defensively restore the original context even if a child exits unexpectedly.
            if (-not [string]::IsNullOrWhiteSpace($originalSubscriptionId)) {
                Restore-Subscription -SubscriptionId $originalSubscriptionId
            }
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
