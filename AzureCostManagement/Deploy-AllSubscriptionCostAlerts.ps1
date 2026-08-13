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
Discovers enabled subscriptions in the current Azure CLI account and invokes
the SubscriptionCostAlert module for each standard alert type. One
or more email addresses are used for all alert recipients. The optional
NotificationEmail identifies the anomaly alert's responsible contact; when it
is omitted, the first recipient is used. The script emits one result object per
rule deployment and continues after subscription-specific failures.

.CONTEXT
ALZ lab - FinOps cross-subscription cost alert configuration.

.AUTHOR
Greg Tate

.NOTES
Program: Deploy-AllSubscriptionCostAlerts.ps1
#>

[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [Parameter(
        Mandatory,
        HelpMessage = 'One or more email addresses used as recipients for every anomaly and budget alert.'
    )]
    [ValidateNotNullOrEmpty()]
    [string[]]$EmailRecipient,

    [Parameter(
        Mandatory,
        HelpMessage = 'Positive whole-currency amount used for every monthly subscription budget.'
    )]
    [ValidateRange(1, [int]::MaxValue)]
    [int]$BudgetAmount,

    [Parameter(
        HelpMessage = 'Email address for the anomaly alert responsible contact. Defaults to the first EmailRecipient value.'
    )]
    [AllowEmptyString()]
    [string]$NotificationEmail = ''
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

    # Validate the runtime recipients and current Azure CLI session before importing the module.
    Confirm-EmailRecipient -EmailRecipient $EmailRecipient
    Confirm-DeploymentPrerequisite
    Import-SubscriptionCostAlertModule
    $deploymentConfig = New-DeploymentConfig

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
            BudgetAmount      = $BudgetAmount
            EmailRecipient    = [string[]]$EmailRecipient
            NotificationEmail = $effectiveNotificationEmail
        }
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
            [pscustomobject]$DeploymentConfig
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
        }

        try {
            # Show module deployment output without allowing it to mix with parent result objects.
            & (Get-Command -Name 'SubscriptionCostAlert\New-SubscriptionCostAlert') @childParameter | Out-Host

            return New-DeploymentResult `
                -Subscription $Subscription `
                -RuleType $RuleType `
                -Status 'Succeeded'
        }
        catch {
            # Record a child failure and allow the remaining rules and subscriptions to continue.
            return New-DeploymentResult `
                -Subscription $Subscription `
                -RuleType $RuleType `
                -Status 'Failed' `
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
