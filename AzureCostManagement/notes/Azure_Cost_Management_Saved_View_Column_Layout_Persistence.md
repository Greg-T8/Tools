# Azure Cost Management Saved View Column Persistence

## Reference Report

| Item               | Detail                                                                                       |
| ------------------ | -------------------------------------------------------------------------------------------- |
| **Issue**          | Dragged/reordered and pinned table columns reset after reopening a saved Cost Analysis view. |
| **Validated view** | Meter Subcategory                                                                            |
| **Scope**          | Microsoft Customer Agreement (MCA) billing account                                           |
| **Date**           | 15 August 2026                                                                               |

> **Conclusion:** The saved Cost Management view persists the analytical query and view configuration, but the observed server-side resource contains no state for column position, pinned/frozen columns, or column widths. The documented `Microsoft.CostManagement/views` schema likewise exposes included columns but no grid-layout properties. The evidence therefore supports treating column drag/pin state as transient Cost Analysis UI state rather than persisted saved-view state.

## 1. Problem Statement

In Azure Cost Management **Cost Analysis**, a saved view was configured to display a table. Columns were manually dragged to the left and pinned. The view was then saved.

When the Cost Analysis page was closed and the saved view reopened, the columns returned to their default positions and the pinning was lost.

The goal of this investigation was to determine whether:

1. The saved view was failing to save correctly.
2. The column layout was being saved but ignored by the Azure portal.
3. Column order and pinning are transient UI settings that are not persisted as part of a Cost Management saved view.

## 2. Investigation Summary

The investigation followed this sequence:

1. Queried the tenant/user-level Cost Management views endpoint.
2. Queried the active subscription scope.
3. Verified the current Azure CLI subscription, tenant, and user context.
4. Examined the Azure portal URL for the saved view.
5. Identified that the saved view was actually scoped to an MCA billing account rather than the subscription.
6. Queried the correct billing-account scope.
7. Retrieved the persisted `Microsoft.CostManagement/views` resources.
8. Inspected the saved **Meter Subcategory** view for column-layout metadata.
9. Cross-checked the observed resource structure against the documented Cost Management view schema.

The server-side object contained the saved query, chart, date range, pivots, aggregation, grouping, metric, and scope information, but no persisted pinned/frozen/column-position/column-width state.

## 3. Commands Used

### 3.1 Initial private-view query

```powershell
az rest `
  --method get `
  --url "https://management.azure.com/providers/Microsoft.CostManagement/views?api-version=2025-03-01"
```

Result:

```json
{
  "value": []
}
```

This indicated that no private Cost Management views were returned for the authenticated tenant/user context.

### 3.2 Subscription-scoped query

```powershell
$sub = az account show --query id -o tsv

az rest `
  --method get `
  --url "https://management.azure.com/subscriptions/$sub/providers/Microsoft.CostManagement/views?api-version=2025-03-01" `
  --query "value[].{Name:name,DisplayName:properties.displayName,Scope:properties.scope}" `
  -o table
```

The query returned no saved views at the subscription scope.

The active Azure CLI context was:

```text
Subscription:    Personal PAYG
Subscription ID: 606a79d9-b8b3-4ece-882c-cec7f0a360ed
Tenant ID:       86aefb18-6571-412e-84fa-8fcae74f33be
User:            me@gregt8.onmicrosoft.com
```

### 3.3 Correct billing-account scope

Inspection of the Azure portal URL showed that the saved view was scoped to the following MCA billing account:

```text
/providers/Microsoft.Billing/billingAccounts/da69903c-2ff4-5987-4028-e5ac5861f59d:0add5b88-a7d4-4c4d-aaaa-6934818ebd6d_2019-05-31
```

The correct query was therefore:

```powershell
$scope = "/providers/Microsoft.Billing/billingAccounts/da69903c-2ff4-5987-4028-e5ac5861f59d:0add5b88-a7d4-4c4d-aaaa-6934818ebd6d_2019-05-31"

az rest `
  --method get `
  --url "https://management.azure.com$scope/providers/Microsoft.CostManagement/views?api-version=2025-03-01" `
  -o json
```

This returned the saved Cost Management views at the billing-account scope, including **Meter Subcategory**.

## 4. Why the First Queries Were Empty

The Azure portal URL embedded the Cost Analysis scope directly. Decoding the relevant portion showed:

```text
/providers/Microsoft.Billing/billingAccounts/da69903c-2ff4-5987-4028-e5ac5861f59d:0add5b88-a7d4-4c4d-aaaa-6934818ebd6d_2019-05-31
```

This is an MCA billing-account resource ID.

The earlier subscription query was valid, but it was querying the wrong scope for this saved view. Cost Management views are saved within the scope in which they are created, and the REST API lists views by that scope.

## 5. Server-Side Evidence from the Saved View

The returned resource for **Meter Subcategory** included the following key properties:

| Property      | Observed value                 |
| ------------- | ------------------------------ |
| Resource name | `meter subcategory`            |
| Display name  | `Meter Subcategory`            |
| Chart         | `Table`                        |
| Date range    | `ThisMonth`                    |
| Metric        | `ActualCost`                   |
| Grouping      | `MeterSubCategory`             |
| Created on    | `2026-08-14T08:35:16.0515338Z` |
| Modified on   | `2026-08-14T08:35:16.0515338Z` |

The persisted query was effectively:

```json
"query": {
  "dataSet": {
    "aggregation": {
      "totalCost": {
        "function": "Sum",
        "name": "Cost"
      },
      "totalCostUSD": {
        "function": "Sum",
        "name": "CostUSD"
      }
    },
    "granularity": "None",
    "grouping": [
      {
        "name": "MeterSubCategory",
        "type": "Dimension"
      }
    ]
  },
  "includeMonetaryCommitment": false,
  "timeframe": "None",
  "type": "ActualCost"
}
```

The following properties were **not present** in the returned view resource:

* `columnOrder`
* `pinnedColumns`
* `frozenColumns`
* `columnWidths`
* Any comparable grid-layout metadata

### Additional clue

For **Meter Subcategory**, `createdOn` and `modifiedOn` were identical:

```text
createdOn  = 2026-08-14T08:35:16.0515338Z
modifiedOn = 2026-08-14T08:35:16.0515338Z
```

This is consistent with the observed column drag/pin operation not causing a persisted update to the saved-view resource. This is supporting evidence, not proof by itself.

## 6. Microsoft Schema Cross-Check

Microsoft documents Cost Management views as saved Cost Analysis configurations. Saved views retain analytical settings such as filters, grouping, granularity, chart configuration, and related query settings.

The `Microsoft.CostManagement/views` resource schema includes report configuration properties such as:

* Aggregation
* Grouping
* Sorting
* Metric/query configuration
* An optional `configuration.columns` array

The `configuration.columns` property controls which report columns are included.

The documented schema does **not** expose properties for:

* Pinned/frozen columns
* Interactive column position
* Column widths
* Other comparable grid-layout state

## 7. What Appears to Persist vs. Reset

| Setting                          | Persistence finding       | Basis                                                                          |
| -------------------------------- | ------------------------- | ------------------------------------------------------------------------------ |
| Filters / grouping / granularity | Persisted                 | Documented view behavior and saved resource model                              |
| Chart type                       | Persisted                 | Observed `chart` property; documented view behavior                            |
| Sort configuration               | Supported                 | Schema exposes `dataSet.sorting`; observed in other saved views                |
| Included report columns          | Supported by schema       | `configuration.columns` exists in the schema                                   |
| Interactive column drag/reorder  | Not observed as persisted | No corresponding state in saved resource; no documented grid-position property |
| Pinned/frozen columns            | Not observed as persisted | No corresponding state in saved resource or documented schema                  |
| Column widths                    | Not observed as persisted | No corresponding state in saved resource or documented schema                  |

## 8. Final Assessment

**Finding:** The behavior is best treated as a Cost Analysis UI/product limitation. The table grid allows interactive dragging and pinning, but that grid state is not represented in the saved Cost Management view resource returned by Azure.

An important nuance is that Microsoft documentation describes categories of settings that are saved but does not explicitly state that pinned columns are unsupported. Therefore, the strongest defensible wording is:

> Pinned/reordered grid state is not persisted in the tested Cost Management view and is not represented in the documented `Microsoft.CostManagement/views` schema.

Operationally, the reopen sequence appears to be:

```text
Open saved view
    ↓
Azure loads persisted query/view properties
    ↓
Cost Analysis builds the table grid
    ↓
User drags and pins columns
    ↓
Grid changes in the current UI session
    ↓
Save view
    ↓
No persisted grid-layout properties are present
    ↓
Reopen view → grid returns to its default layout
```

## 9. Practical Options

### Continue using Cost Analysis saved views

Use saved views for analytical configuration such as filters, grouping, time range, chart/table selection, sorting, and other Cost Analysis settings. Reapply column pinning/order when needed.

### Use Power BI for presentation-oriented tables

If persistent column order, widths, frozen/pinned fields, and report formatting are requirements, Power BI is a better fit than the Cost Analysis grid.

### Retest after portal changes

Cost Analysis is a portal experience that can evolve. Periodically retest by modifying the grid layout, saving the view, and retrieving the `Microsoft.CostManagement/views` resource to determine whether Microsoft has added layout metadata.

### Use REST/JSON as the verification method

When saved-view behavior is ambiguous, query the exact view scope and compare the resource before and after a UI change. This avoids relying solely on portal behavior.

## 10. Repeatable Verification Procedure

1. Open the saved Cost Analysis view.
2. Arrange and pin columns as desired.
3. Select **Save**.
4. Identify the view scope from the portal URL or known saved-view scope.
5. List or GET `Microsoft.CostManagement/views` at that exact scope.
6. Compare the JSON before and after the grid change.
7. Look specifically for any new configuration related to column order, pinning/freeze state, or widths.
8. If the JSON is unchanged and the layout resets on reopen, treat the grid customization as non-persisted UI state.

## 11. Command Quick Reference

### List views at the known billing-account scope

```powershell
$scope = "/providers/Microsoft.Billing/billingAccounts/da69903c-2ff4-5987-4028-e5ac5861f59d:0add5b88-a7d4-4c4d-aaaa-6934818ebd6d_2019-05-31"

az rest `
  --method get `
  --url "https://management.azure.com$scope/providers/Microsoft.CostManagement/views?api-version=2025-03-01" `
  --query "value[].{Name:name,DisplayName:properties.displayName,Scope:properties.scope}" `
  -o table
```

### Return only names and queries

```powershell
az rest `
  --method get `
  --url "https://management.azure.com$scope/providers/Microsoft.CostManagement/views?api-version=2025-03-01" `
  --query "value[].{Name:name,DisplayName:properties.displayName,Query:properties.query}" `
  -o json
```

## 12. Sources and Evidence

1. Microsoft Learn — **Save and share customized views**.
2. Microsoft Learn — **Views: List By Scope (REST API, 2025-03-01)**.
3. Microsoft Learn — **Microsoft.CostManagement/views ARM/Bicep schema**.
4. Session evidence — `results.txt` and `results2.txt`, containing REST outputs listing saved views at the billing-account scope and the reduced `DisplayName` / `Name` / `Query` data used to validate the **Meter Subcategory** resource.
