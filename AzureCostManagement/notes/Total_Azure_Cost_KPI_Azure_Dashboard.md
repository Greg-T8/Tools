# Create a Total Azure Cost KPI on an Azure Dashboard Using an Azure Workbook

## Purpose

This guide creates a single **month-to-date total Azure cost KPI** across all subscriptions associated with a **Microsoft Customer Agreement (MCA) Billing Profile**, then pins that KPI directly to a classic Azure Dashboard.

The final dashboard tile looks conceptually like:

```text
$68.68
Month-to-date cost
```

<img src='.img/2026-08-15-13-51-50.png' width=400>

The solution uses:

**Azure Dashboard → Azure Workbook query component → Azure Resource Manager → Cost Management Query API → MCA Billing Profile**

The Cost Management Query API supports querying directly at MCA Billing Profile scope, so the total isn't limited to a single subscription.

---

## Prerequisites

You need:

* Access to Azure Monitor Workbooks.
* Permission to save a workbook in a resource group.
* Cost Management permissions at the MCA Billing Profile scope.
* The MCA:

  * Billing Account ID
  * Billing Profile ID
* An Azure Dashboard where the KPI will be pinned.

Workbooks require write access to the resource group where the workbook is saved. Anyone viewing the workbook also needs access to the workbook and the resources/data it references.

---

# 1. Create a standard Azure Workbook

Navigate to:

**Azure Portal → Monitor → Workbooks**

Create a standard empty workbook.

For this particular use case, use the **standard workbook/query experience**, not **Dashboard (preview)**.

This matters because the workflow relies on pinning an individual **query component** to a classic Azure Dashboard. Microsoft documents individual pinning for workbook text, query, and metrics components.

### Hiccup: Dashboard Preview

The newer Dashboard Preview separates the query into:

```text
Data Source
    ↓
Visualization
```

That works inside the workbook, but it complicated classic Azure Dashboard pinning during this implementation.

The standard workbook instead keeps the API query and visualization together as a pinnable query component.

---

# 2. Add the query

Enter workbook edit mode and select:

**Add → Add query**

For **Data source**, select:

**Azure Resource Manager**

Do **not** select **Azure Resource Graph**.

Azure Workbooks can use the Azure Resource Manager data source to call `management.azure.com` without manually supplying an authorization token. It supports specifying the HTTP method, path, headers, URL parameters, and request body.

Set:

```text
HTTP Method: POST
```

---

# 3. Configure the MCA Billing Profile path

Use this path:

```text
/providers/Microsoft.Billing/billingAccounts/{BillingAccountId}/billingProfiles/{BillingProfileId}/providers/Microsoft.CostManagement/query
```

For example:

```text
/providers/Microsoft.Billing/billingAccounts/<billing-account-id>/billingProfiles/<billing-profile-id>/providers/Microsoft.CostManagement/query
```

The Billing Profile is determined by the **ARM path itself**. You do not select it from a Workbook resource picker.

Microsoft's Cost Management Query API explicitly supports Billing Profile scope in this format.

### Hiccup: I only see Tenant, Management Group, and Subscription

If the editor is asking you to select:

* Tenant
* Management Group
* Subscription

you selected **Azure Resource Graph**, not **Azure Resource Manager**.

Switch the data source to:

**Azure Resource Manager**

You should then see fields for:

* HTTP Method
* Path
* URL Parameters
* Headers
* Body
* Transform/Result Settings

---

# 4. Configure the API version

Under **URL Parameters**, add:

```text
URL Parameter: api-version
Value:         2025-03-01
```

The resulting REST request is equivalent to:

```text
POST https://management.azure.com/{scope}/providers/Microsoft.CostManagement/query?api-version=2025-03-01
```

---

# 5. Add the Cost Management query body

Select **Body** and enter:

```json
{
  "type": "Usage",
  "timeframe": "MonthToDate",
  "dataset": {
    "granularity": "None",
    "aggregation": {
      "totalCost": {
        "name": "PreTaxCost",
        "function": "Sum"
      }
    }
  }
}
```

This requests:

* Current month-to-date costs
* No daily/monthly breakdown
* No subscription grouping
* One aggregated total using `PreTaxCost`

Microsoft's Query API examples use `PreTaxCost` with the `Sum` aggregation and `granularity` set to `None` for aggregated cost queries.

Run the query.

---

## Hiccup: `Dataset is invalid or not supplied`

You may see:

```text
BadRequest: Invalid query definition,
Dataset is invalid or not supplied.
```

This means the ARM path was accepted, but the POST body is missing or invalid.

Verify that the **Body** contains the complete JSON above, particularly:

```json
"dataset": {
```

and:

```json
"aggregation": {
```

---

# 6. Confirm the raw response

A successful response should resemble:

```json
{
  "properties": {
    "nextLink": null,
    "columns": [
      {
        "name": "PreTaxCost",
        "type": "Number"
      },
      {
        "name": "Currency",
        "type": "String"
      }
    ],
    "rows": [
      [
        68.6251211882607,
        "USD"
      ]
    ]
  }
}
```

The important portion is:

```json
"rows": [
  [
    68.6251211882607,
    "USD"
  ]
]
```

The first value is the total cost and the second is the billing currency.

---

# 7. Transform the JSON response

Open:

**Transform Settings** or **Result Settings**

Set:

```text
Result Format: JSON Path
```

For **JSON Path Table**, enter:

```text
$.properties.rows
```

Then create these columns:

| Column ID | Column JSON Path | Type          |
| --------- | ---------------- | ------------- |
| Cost      | `$[0]`           | Double/Number |
| Currency  | `$[1]`           | String        |

Azure Workbooks supports JSONPath transformation specifically to convert JSON returned by sources such as Azure Resource Manager into a table that can be used by workbook visualizations.

Run the query again.

The result should now be:

```text
Cost                 Currency
68.6251211882607      USD
```

---

## Hiccup: Cost shows `U` and Currency shows `S`

If the output resembles:

```text
Cost    Currency
U       S
```

check **JSON Path Table**.

The incorrect setting is:

```text
$.properties.rows[*]
```

Use:

```text
$.properties.rows
```

The table path should identify the rows array. The individual column expressions then extract values from each row:

```text
$[0]
$[1]
```

---

# 8. Convert the result to a Stat KPI

Find the query's **Visualization** setting and change it to:

**Stat**

Microsoft's Stat visualization is designed to display a single value returned by a query and supports number formatting, prefixes, tag text, font sizing, and other formatting options.

Open **Stat Settings** and configure:

| Setting                   | Recommended value    |
| ------------------------- | -------------------- |
| Use column                | `Cost`               |
| Aggregation               | `None`               |
| Custom number formatting  | Enabled              |
| Minimum fractional digits | `2`                  |
| Maximum fractional digits | `2`                  |
| Prefix                    | `$`                  |
| Tag text                  | `Month-to-date cost` |
| Font style                | `Auto`               |

Microsoft documents `Use column`, `Aggregation`, custom number formatting, prefixes/suffixes, tag text, and automatic font sizing as Stat options.

The result should now look similar to:

```text
$68.63
Month-to-date cost
```

Optional: apply a static background color if you want the KPI to stand out visually.

---

# 9. Save the workbook

Select **Save** and provide:

* Workbook name, for example:

  * `Total Azure Cost`
* Subscription
* Resource group
* Location

Explicitly save the workbook before pinning.

### Hiccup: Recently saved workbook cannot be loaded

Azure Workbooks has an autosave feature, but autosaved content is stored in browser-local storage and isn't necessarily saved as an Azure resource.

If you encounter something similar to:

```text
The item could not be loaded

Could not get workbook for resourceId...
```

do the following:

1. Explicitly select **Save**.
2. Exit the workbook.
3. Return to **Monitor → Workbooks**.
4. Confirm the workbook appears in the gallery.
5. Open the saved workbook from the gallery.
6. Retry pinning.

Do not rely solely on autosave.

---

# 10. Pin the KPI correctly

This is the most important part of the process.

Open the saved workbook and select:

**Edit**

Then select the **Pin** icon on the top workbook toolbar.

The workbook enters **Pin mode**.

Microsoft documents that entering Edit mode and selecting Pin causes an individual Pin control to appear above pinnable workbook components.

You will see options similar to:

```text
Pin Workbook

To pin individual steps of this workbook,
use the buttons above each step.

Pin All

Done Pinning
```

### Do NOT select `Pin Workbook`

That can result in a tile that simply links to the workbook:

```text
Azure Total Cost
Azure Monitor
[Workbook icon]
```

instead of displaying the actual cost.

### Do NOT use `Pin All`

That attempts to pin all pinnable steps in the workbook.

### Use the individual Pin control

Scroll down to the query/Stat component showing:

```text
$68.63
Month-to-date cost
```

A small **Pin** control appears immediately above that component while the workbook is in Pin mode.

Select **that individual Pin button**.

Then:

1. Select the target Azure Dashboard.
2. Complete the pin operation.
3. Select **Done Pinning**.

Microsoft explicitly supports pinning individual query components this way.

---

# 11. Verify the dashboard tile

Open the Azure Dashboard.

You should now see the actual workbook query component embedded in the dashboard rather than a link to the workbook.

For example:

```text
Total Azure Cost - Billing Profile

       $68.68
  Month-to-date cost
```

The query scope remains the MCA Billing Profile because the scope is hard-coded in the Cost Management REST path:

```text
/providers/Microsoft.Billing/billingAccounts/.../billingProfiles/...
```

It is not limited to the subscription where the workbook itself is stored. Billing Profile scope is a supported Cost Management Query API scope.

---

# 12. Important behavior after pinning

## Workbook changes do not automatically update the pinned component

Microsoft states that the workbook state is captured when the component is pinned. If you later change:

* API path
* POST body
* JSONPath transformation
* headers
* Stat formatting
* title

the existing dashboard tile does not inherit those changes.

To update it:

1. Delete the existing dashboard tile.
2. Save the modified workbook.
3. Enter workbook Pin mode again.
4. Pin the individual query component again.

---

# 13. Avoid aggressive auto-refresh

Cost Management isn't real-time telemetry.

Microsoft states that Cost Management data is refreshed approximately every **four hours** and recommends avoiding unnecessary API calls. The Query API also has tenant-level throttling limits.

The documented Query API QPU limits are:

```text
12 QPU / 10 seconds
60 QPU / minute
600 QPU / hour
```

A throttled request returns:

```text
429 Too Many Requests
```

and Microsoft exposes the following response header to indicate how long to back off:

```text
x-ms-ratelimit-microsoft.costmanagement-qpu-retry-after
```

For this dashboard KPI:

**Leave Auto refresh Off unless there is a specific reason to enable it.**

Because the underlying cost data refreshes only periodically, refreshing the dashboard every few minutes generally provides no additional cost information.

---

## Hiccup: Workbook works but dashboard tile returns `429`

During implementation, we encountered this scenario:

```text
Workbook opened directly:
$68.68

Pinned dashboard:
429: Too many requests. Please retry.
```

First:

1. Stop manually refreshing the query repeatedly.
2. Leave Auto refresh Off.
3. Allow the Cost Management throttling interval to clear.
4. Open the workbook directly and test the query once.
5. If the workbook was modified after the tile was pinned, delete and repin the tile.

Microsoft specifically notes that pinned workbook state doesn't change when the source workbook is later modified.

### Optional ClientType workaround

During troubleshooting, an additional custom header was also tested:

```text
Header: ClientType
Value:  AzureWorkbookCostKPI
```

Treat this as an **optional troubleshooting measure**, not as a required field in the published Cost Management Query API contract.

If you add or change this header after the query was already pinned, remember to **delete and repin the dashboard component**.

---

# Troubleshooting quick reference

| Symptom                                          | Cause                                                | Resolution                                                |
| ------------------------------------------------ | ---------------------------------------------------- | --------------------------------------------------------- |
| Only Tenant/MG/Subscription scope picker appears | Azure Resource Graph selected                        | Change Data Source to **Azure Resource Manager**          |
| Billing Profile isn't available in a picker      | Expected behavior                                    | Put the Billing Profile directly in the ARM API path      |
| `Dataset is invalid or not supplied`             | POST body missing/invalid                            | Add the complete Cost Management query body               |
| Result displays `U` / `S`                        | JSONPath table goes one level too deep               | Use `$.properties.rows`, not `$.properties.rows[*]`       |
| No Visualization selector                        | Likely using Preview Data Source item                | Use standard workbook query component                     |
| Dashboard shows workbook icon/link               | Workbook itself was pinned                           | Enter Pin mode and pin the **individual query/Stat step** |
| `This kind of item (15/16) is unsupported`       | Preview-style components pinned to classic dashboard | Rebuild using a standard workbook query component         |
| `Could not get workbook for resourceId`          | Workbook not yet being resolved as saved resource    | Explicitly Save, reopen from Workbooks gallery, retry     |
| Dashboard tile still shows old configuration     | Pin captured old workbook state                      | Delete tile and repin                                     |
| `429 Too Many Requests`                          | Cost Management API throttling                       | Back off, avoid frequent refresh, check retry header      |
| Workbook works but pinned tile doesn't           | Pinned definition may differ from current workbook   | Delete and repin the current query component              |

---

# Complete working configuration

## Data source

```text
Azure Resource Manager
```

## Method

```text
POST
```

## Path

```text
/providers/Microsoft.Billing/billingAccounts/{BillingAccountId}/billingProfiles/{BillingProfileId}/providers/Microsoft.CostManagement/query
```

## URL parameter

```text
api-version = 2025-03-01
```

## Body

```json
{
  "type": "Usage",
  "timeframe": "MonthToDate",
  "dataset": {
    "granularity": "None",
    "aggregation": {
      "totalCost": {
        "name": "PreTaxCost",
        "function": "Sum"
      }
    }
  }
}
```

## JSONPath transformation

```text
JSON Path Table:
$.properties.rows
```

```text
Cost       $[0]    Double
Currency   $[1]    String
```

## Stat

```text
Use column: Cost
Aggregation: None
Decimals: 2
Prefix: $
Tag text: Month-to-date cost
```

## Pinning

```text
Edit
  ↓
Pin
  ↓
Scroll to Stat/query
  ↓
Individual Pin button
  ↓
Select Azure Dashboard
  ↓
Done Pinning
```

**Do not use `Pin Workbook` when the objective is to display the KPI itself.**
