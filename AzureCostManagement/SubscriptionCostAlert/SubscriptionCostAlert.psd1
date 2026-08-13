# -------------------------------------------------------------------------
# Program: SubscriptionCostAlert.psd1
# Description: Define metadata and exports for the SubscriptionCostAlert module.
# Context: ALZ lab - FinOps subscription cost alert module.
# Author: Greg Tate
# -------------------------------------------------------------------------

@{
    # Script module loaded when SubscriptionCostAlert is imported.
    RootModule = 'SubscriptionCostAlert.psm1'

    # Initial stable version of the public module contract.
    ModuleVersion = '1.0.0'

    # Unique identifier used to distinguish this module from other modules.
    GUID = '81499eb7-aed8-47de-93ac-9e32fba38282'

    # Module ownership and support metadata.
    Author      = 'Greg Tate'
    CompanyName = 'Independent'
    Copyright   = '(c) 2026 Greg Tate. All rights reserved.'
    Description = 'Creates, retrieves, updates, and removes subscription-scoped Azure Cost Management budget and anomaly alerts.'

    # Minimum supported PowerShell engine version.
    PowerShellVersion = '5.1'

    # This module has no external PowerShell module dependencies.
    RequiredModules = @()

    # Files emitted together in the complete module output package.
    FileList = @(
        'SubscriptionCostAlert.psd1'
        'SubscriptionCostAlert.psm1'
        'subscription-anomaly-alert.bicep'
        'subscription-budget-alert.bicep'
    )

    # Public functions intentionally exposed by this module.
    FunctionsToExport = @(
        'New-SubscriptionCostAlert'
        'Get-SubscriptionCostAlert'
        'Set-SubscriptionCostAlert'
        'Remove-SubscriptionCostAlert'
    )

    # This script module does not export binary cmdlets, variables, or aliases.
    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()

    # PowerShell Gallery and discovery metadata for the module.
    PrivateData = @{
        PSData = @{
            # Search terms describing the services and operations supported by the module.
            Tags = @(
                'Azure'
                'CostManagement'
                'FinOps'
                'Budget'
                'AnomalyAlert'
                'Subscription'
            )

            # Human-readable notes for this module release.
            ReleaseNotes = 'Initial module release with New, Get, Set, and Remove SubscriptionCostAlert functions.'
        }
    }
}
