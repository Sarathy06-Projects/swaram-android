# Swaram Google Play billing

| Plan | Play product | Billing | Minutes each month | Recording limit | Saved history |
| --- | --- | --- | ---: | --- | --- |
| Free | Internal `svaram_free` | None | 15 | 2 minutes | Latest 5 |
| Pro | `svaram_pro_monthly` | Monthly | 180 | 3 hours | Full |
| Max | Set `MAX_PLAN_PRODUCT_ID` | Annual | 200 | 3 hours | Full |

The recording limit is also capped by remaining time. Free resets on the first of each UTC month. Paid minutes reset monthly on the UTC purchase day, capped at the last day in shorter months, with no rollover. Annual billing and monthly usage windows are separate. A subscription canceled before expiry retains benefits through the paid period. Account hold, pause and expiry remove paid access. Grace retains it through the verified deadline.

## Product setup

1. In Google Play Console, use the app `com.swaram.voiceapp`. Create separate subscription products with one active auto-renewing base plan each. Pro uses one month and Max uses one year. Set prices, countries and availability in Play. This version does not offer introductory prices, prepaid plans, or a direct switch between two active subscriptions.
2. Enable the Google Play Android Developer API. Give the backend service account app-level permissions to view orders and manage subscriptions. Keep its credentials on the server. Configure `GOOGLE_PLAY_PACKAGE_NAME=com.swaram.voiceapp`, `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON`, `PRO_PLAN_PRODUCT_ID`, and the actual annual `MAX_PLAN_PRODUCT_ID`. Blank Max configuration leaves checkout disabled.
3. Use `FREE_PLAN_MONTHLY_MINUTES=15`, `PRO_PLAN_MONTHLY_MINUTES=180` and `MAX_PLAN_MONTHLY_MINUTES=200`. These seed missing products. Check existing rows in `subscription_products` for the right name, ID, monthly allowance, billing period and active flag. Seeding does not overwrite existing rows.
4. Deploy the updated API before enabling purchases. Confirm authenticated `GET /api/usage` returns the configured products. The app uses Google Play's local currency and recurring price, with no fallback price.
5. Test both plans on a Google Play internal track using license testers. Check account selection, cancellation, payment pending, verification, acknowledgement, interrupted checkout, restore after reinstall, refund, hold, renewal and expiry. Check a purchase cannot grant access to a second Swaram account. Verify that tapping Restore twice leaves spent minutes unchanged. Confirm auto-renewal pricing and cancellation links in each target region. Record order state and allowances without saving purchase tokens.

## Operational limits

The client acknowledges verified purchases and checks purchases after sign-in. Active use rechecks stored Play states after 15 minutes and at expiry. This is on-demand reconciliation. There is no push notification handler for Play events or independent acknowledgement worker. Monitor payment and acknowledgement failures during testing. For faster updates, configure authenticated [real-time developer notifications](https://developer.android.com/google/play/billing/rtdn-reference) and a retry worker.

Use [Play Billing lifecycle guidance](https://developer.android.com/google/play/billing/lifecycle/subscriptions) and the [purchase verification guidance](https://developer.android.com/google/play/billing/security) when reviewing test results.
