// -------------------------------------------------------------------------
// Program: subscription-anomaly-alert.bicep
// Description: Deploy a subscription-scoped Cost Management anomaly alert.
// Context: ALZ lab - FinOps subscription anomaly alert configuration.
// Author: Greg Tate
// -------------------------------------------------------------------------

targetScope = 'subscription'

@description('Name used to identify the Cost Management scheduled action.')
@minLength(1)
param actionName string

@description('Display name shown for the anomaly alert in the Azure portal.')
@minLength(1)
param displayName string

@description('Email address for the person or team responsible for this alert.')
@minLength(1)
param notificationEmail string

@description('Email addresses that receive Cost Management anomaly notifications.')
@minLength(1)
param emailRecipients array

@description('Message included in anomaly alert emails.')
@maxLength(100)
param emailMessage string

@description('UTC timestamp after which the anomaly alert is inactive, in yyyy-MM-ddTHH:mmZ format.')
@minLength(17)
@maxLength(17)
param scheduleEndDate string

// Deploy the FinOps registry module as an enabled shared subscription alert.
module subscriptionAnomalyAlert 'br/public:cost/subscription-scheduled-action:1.0.2' = {
  name: 'subscription-anomaly-alert'
  params: {
    name: actionName
    kind: 'InsightAlert'
    displayName: displayName
    status: 'Enabled'
    notificationEmail: notificationEmail
    emailRecipients: emailRecipients
    emailMessage: emailMessage
    scheduleEndDate: scheduleEndDate
  }
}

output scheduledActionName string = actionName
