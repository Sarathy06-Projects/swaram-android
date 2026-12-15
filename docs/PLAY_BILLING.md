# Google Play Billing Setup

## Plans

- **Free** (`svaram_free`): 15 minutes/month (configurable via `FREE_PLAN_MONTHLY_MINUTES`).
- **Pro** (`svaram_pro_monthly`): 180 minutes/month, \$19.99/month or local equivalent in Play Console (configurable via `PRO_PLAN_MONTHLY_MINUTES` and `PRO_PLAN_PRODUCT_ID`).

## Google Play Console Configuration

1. Create the subscription product `svaram_pro_monthly` in Google Play Console under **Monetize -> Subscriptions**.
2. In Google Cloud Console, enable the **Google Play Android Developer API**.
3. Create a Service Account, download its JSON key, and grant it **View financial data, orders, and cancellation survey responses** + **Manage orders and subscriptions** in Play Console -> **Users and permissions**.
4. Set `GOOGLE_PLAY_PACKAGE_NAME=com.svaram.app` and `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON` (raw JSON or base64-encoded JSON) in Vercel environment variables.
