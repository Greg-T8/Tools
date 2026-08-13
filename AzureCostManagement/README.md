# Subscription Cost Management anomaly alert

This utility creates or updates a shared Cost Management anomaly alert for one
Azure subscription. It uses the [FinOps Bicep Registry scheduled-actions
module](https://learn.microsoft.com/en-us/cloud-computing/finops/toolkit/bicep-registry/scheduled-actions)
with `kind: 'InsightAlert'`.

## SubscriptionCostAlert Module

The module uses a source-and-output layout based on the standard PowerShell
module build pattern:

```text
finops/
|-- Build-SubscriptionCostAlertModule.ps1
|-- SrcSubscriptionCostAlert/
|   |-- Public/
|   |-- Private/
|   |   |-- Get-SubscriptionCostAlert.Helpers.ps1
|   |   |-- New-SubscriptionCostAlert.Helpers.ps1
|   |   |-- Set-SubscriptionCostAlert.Helpers.ps1
|   |   `-- Remove-SubscriptionCostAlert.Helpers.ps1
|   |-- Data/
|   |-- Templates/
|   `-- SubscriptionCostAlert.psd1
`-- Output/
    `-- SubscriptionCostAlert/
        |-- SubscriptionCostAlert.psd1
        |-- SubscriptionCostAlert.psm1
        |-- subscription-anomaly-alert.bicep
        `-- subscription-budget-alert.bicep
```

Each public function is maintained in its own source file. The private helpers
are consolidated into four operation-specific files; each assigns a scriptblock
that the corresponding public function dot-sources before it calls its helpers.
The build combines public functions in manifest export order, followed by the
private helper bundles and shared module configuration. Do not edit the
generated `Output/SubscriptionCostAlert/SubscriptionCostAlert.psm1` file.

Build and validate the distributable package before importing it:

```powershell
./Build-SubscriptionCostAlertModule.ps1
```

The build verifies every source fragment, creates the output package, runs
`Test-ModuleManifest`, imports the built module, and confirms that its actual
exports exactly match the manifest. Import the built manifest and inspect the
exported commands:

```powershell
Import-Module ./Output/SubscriptionCostAlert/SubscriptionCostAlert.psd1 -Force
Get-Command -Module SubscriptionCostAlert
```

The module exports exactly these functions:

- `New-SubscriptionCostAlert`
- `Get-SubscriptionCostAlert`
- `Set-SubscriptionCostAlert`
- `Remove-SubscriptionCostAlert`

After import, call the functions without a `.ps1` suffix. The module is the
only interface for these singular Cost Management alert commands.

The Bicep source dependencies are maintained under
`SrcSubscriptionCostAlert/Templates`. The build copies both templates beside the
generated module because the deployment functions resolve them from the
imported module directory. The root copies remain dependencies of the
specialized standalone anomaly and budget scripts.

## Deploy Standard Alerts to All Enabled Subscriptions

`Deploy-AllSubscriptionCostAlerts.ps1` applies the standard anomaly alert and
monthly budget alert to every subscription in the current Azure CLI account
whose state is `Enabled`. It uses one or more email addresses for every alert
recipient and one monthly budget amount. By default, the first recipient is
also the anomaly alert notification owner. Use `-NotificationEmail` to assign a
different responsible contact. The script does not change the active Azure CLI
subscription.

The signed-in identity requires access to list subscriptions, plus permission
to create or update Cost Management scheduled actions and budgets in each
enabled subscription. Subscriptions in any other state are returned as
`Skipped` results and are not modified.

Preview every deployment before applying it:

```powershell
./Deploy-AllSubscriptionCostAlerts.ps1 `
    -EmailRecipient 'finops@contoso.com', 'owner@contoso.com' `
    -BudgetAmount 1000 `
    -WhatIf
```

Remove `-WhatIf` to create or update the standard rules:

```powershell
./Deploy-AllSubscriptionCostAlerts.ps1 `
    -EmailRecipient 'finops@contoso.com', 'alerts@contoso.com' `
    -BudgetAmount 1000 `
    -NotificationEmail 'owner@contoso.com'
```

The script displays child deployment output and returns result objects with
`SubscriptionName`, `SubscriptionId`, `SubscriptionState`, `RuleType`,
`Status`, and `Error`. It continues after a rule failure so review the returned
results for `Failed` entries.

## Create One Subscription Alert by Type

`New-SubscriptionCostAlert` selects the private anomaly or budget deployment
implementation according to `-AlertType`. Its parameter sets prevent
budget-only and anomaly-only options from being combined.

Create or preview a budget alert. `-BudgetAmount` is required when `-AlertType`
is `Budget`:

```powershell
New-SubscriptionCostAlert `
    -SubscriptionId '00000000-0000-0000-0000-000000000000' `
    -AlertType Budget `
    -BudgetAmount 1000 `
    -EmailRecipient 'finops@contoso.com', 'owner@contoso.com' `
    -WhatIf
```

Create or preview an anomaly alert. `-NotificationEmail` is optional and
defaults to the first recipient:

```powershell
New-SubscriptionCostAlert `
    -SubscriptionId '00000000-0000-0000-0000-000000000000' `
    -AlertType Anomaly `
    -EmailRecipient 'finops@contoso.com', 'owner@contoso.com' `
    -NotificationEmail 'owner@contoso.com' `
    -WhatIf
```

## Remove One Subscription Alert by Type

`Remove-SubscriptionCostAlert` delegates deletion to the private anomaly or
budget removal implementation. `-BudgetName` is required for `Budget`, while
`-ActionName` is required for `Anomaly`; the two options are mutually
exclusive.

```powershell
Remove-SubscriptionCostAlert `
    -SubscriptionId '00000000-0000-0000-0000-000000000000' `
    -AlertType Budget `
    -BudgetName 'subscription-budget-name' `
    -WhatIf

Remove-SubscriptionCostAlert `
    -SubscriptionId '00000000-0000-0000-0000-000000000000' `
    -AlertType Anomaly `
    -ActionName 'SubscriptionAnomalyAlert' `
    -WhatIf
```

## Update Subscription Alert Recipients

`Set-SubscriptionCostAlert` changes email recipients on the existing
standard `SubscriptionAnomalyAlert` scheduled action and the existing budget
named after the subscription. It preserves the anomaly notification owner,
schedule, and view, plus the budget amount, period, filters, and notification
thresholds. Both target resources are read and validated before either update
is sent.

Supply one or more plain addresses to replace every existing recipient on both
alerts:

```powershell
Set-SubscriptionCostAlert `
    -SubscriptionId '00000000-0000-0000-0000-000000000000' `
    -EmailRecipient 'finops@contoso.com', 'owner@contoso.com' `
    -WhatIf
```

Use `Add` and/or `Remove` to change addresses without changing the other
recipients. The same operation is applied to the anomaly alert and every
notification on the budget:

```powershell
Set-SubscriptionCostAlert `
    -SubscriptionId '00000000-0000-0000-0000-000000000000' `
    -EmailRecipient @{ Add = 'new-owner@contoso.com'; Remove = 'former-owner@contoso.com' }
```

For Set-Mailbox-style input compatibility, `SMTP:address@contoso.com` is
accepted, but the prefix is removed because Cost Management stores ordinary
email addresses rather than Exchange proxy addresses. The script never allows
an operation that leaves either alert with no recipients. Use `-ActionName` or
`-BudgetName` if the existing alerts do not use the standard names. Remove
`-WhatIf` after reviewing the planned results.

Use `-AlertType Budget` or `-AlertType Anomaly` to update only one alert type.
The default, `-AlertType All`, updates both. `-ActionName` identifies an anomaly
scheduled action; `-BudgetName` identifies a Cost Management budget. For
example, replace only the recipients on a named budget:

```powershell
Set-SubscriptionCostAlert `
    -SubscriptionId '00000000-0000-0000-0000-000000000000' `
    -AlertType Budget `
    -BudgetName 'subscription-budget-name' `
    -EmailRecipient 'finops@contoso.com' `
    -WhatIf
```

## Remove Standard Alerts from Configured Lab Subscriptions

`Remove-AllSubscriptionCostAlerts.ps1` removes the standard budget and anomaly
alert from the five lab subscriptions explicitly listed in its `$ScriptConfig`
section. Each budget name is the configured subscription display name, and each
anomaly scheduled-action name is `SubscriptionAnomalyAlert`.

Preview all ten exact deletion targets without invoking the module removal
command:

```powershell
./Remove-AllSubscriptionCostAlerts.ps1 -WhatIf
```

Remove `-WhatIf` to display the same plan and receive one high-impact
confirmation prompt for the complete cleanup:

```powershell
./Remove-AllSubscriptionCostAlerts.ps1
```

Suppress the batch prompt only when non-interactive deletion of the configured
allowlist is intentional:

```powershell
./Remove-AllSubscriptionCostAlerts.ps1 -Confirm:$false
```

The script uses `Remove-SubscriptionCostAlert`, continues after individual
failures, and restores the Azure CLI subscription that was active before cleanup. It
returns one object per target with `SubscriptionName`, `SubscriptionId`,
`RuleType`, `ResourceName`, `Status`, and `Error`. A missing alert is an
idempotent success and retains the child script's warning; review the returned
results for `Failed` entries.

## Inventory Cost Alert Rules

`Get-SubscriptionCostAlert` inventories subscription-scoped Cost
Management scheduled actions, budgets, and reservation-utilization alert rules
across subscriptions in the current Azure CLI tenant. It is read-only and
returns PowerShell objects with a concise default table view.

```powershell
Get-SubscriptionCostAlert
```

Use `-SubscriptionId` to inventory only one subscription without enumerating
the rest of the current tenant:

```powershell
Get-SubscriptionCostAlert `
    -SubscriptionId '00000000-0000-0000-0000-000000000000'
```

It can be combined with `-Missing` to check only that subscription for missing
budget or anomaly alert coverage.

The signed-in identity needs read access to subscriptions and Cost Management
scheduled actions and budgets. The report includes recipient and
notification-owner email addresses. Subscriptions or endpoints that cannot be
queried appear as error rows, allowing the rest of the inventory to complete.
The standard report also includes `MissingBudgetAlert` and
`MissingAnomalyAlert` rows when either required rule is absent.

Use `-Missing` to show only subscriptions that lack a Budget alert or an
InsightAlert anomaly alert:

```powershell
Get-SubscriptionCostAlert -Missing
```

The missing-rule report returns `MissingBudgetAlert` or `MissingAnomalyAlert`
rows. Endpoint errors are retained so inaccessible subscriptions are not
mistakenly reported as missing.

Use `-AllTenants` to include subscriptions from every tenant available to the
current Azure CLI identity. It can be combined with `-Missing`:

```powershell
Get-SubscriptionCostAlert -Missing -AllTenants
```

## Prerequisites

- PowerShell 7 or Windows PowerShell 5.1.
- Azure CLI with the Bicep integration installed (`az bicep install`).
- An authenticated Azure CLI session (`az login`).
- Permission to manage Cost Management scheduled actions and budgets in each
  target subscription.
