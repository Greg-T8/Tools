// -------------------------------------------------------------------------
// Program: subscription-budget-alert.bicep
// Description: Deploy a subscription-scoped Cost Management budget alert.
// Context: ALZ lab - FinOps subscription budget alert configuration.
// Author: Greg Tate
// -------------------------------------------------------------------------

targetScope = 'subscription'

@description('Name used to identify the Cost Management budget.')
@minLength(1)
@maxLength(63)
param budgetName string

@description('Positive whole-currency amount tracked by the monthly budget.')
@minValue(1)
param budgetAmount int

@description('Email addresses that receive the budget alert notifications.')
@minLength(1)
param emailRecipients array

@description('Configured forecasted or actual budget alert thresholds and operators.')
@minLength(1)
param alertConditions array

@description('UTC timestamp for the first day of the budget month.')
@minLength(20)
@maxLength(20)
param budgetStartDate string

// Convert the configured alert-condition array into the notifications object required by Cost Management.
var notificationDefinition = [
  for alertCondition in alertConditions: {
    name: '${alertCondition.alertType}At${alertCondition.percent}Percent'
    properties: {
      contactEmails: emailRecipients
      enabled: true
      locale: 'en-us'
      operator: alertCondition.operator
      threshold: alertCondition.percent
      thresholdType: alertCondition.alertType
    }
  }
]
var notifications = toObject(
  notificationDefinition,
  notification => notification.name,
  notification => notification.properties
)

// Deploy one monthly Cost Management budget with configured forecast and actual-spend alerts.
resource subscriptionBudget 'Microsoft.CostManagement/budgets@2025-03-01' = {
  name: budgetName
  properties: {
    amount: budgetAmount
    category: 'Cost'
    timeGrain: 'Monthly'
    timePeriod: {
      startDate: budgetStartDate
    }
    notifications: notifications
  }
}

output budgetName string = subscriptionBudget.name
output budgetResourceId string = subscriptionBudget.id
