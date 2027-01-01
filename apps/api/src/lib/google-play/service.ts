import { GoogleAuth } from "google-auth-library";
import { BadRequestError, UpstreamError } from "@/lib/errors/api-error";
import { requireEnv } from "@/lib/utils/env";

export type NormalizedSubscriptionStatus =
  | "active"
  | "canceled"
  | "in_grace_period"
  | "on_hold"
  | "paused"
  | "expired";

export interface VerifiedPlaySubscription {
  productId: string;
  purchaseToken: string;
  orderId: string | null;
  status: NormalizedSubscriptionStatus;
  startedAt: Date;
  expiresAt: Date;
  autoRenewing: boolean;
  accountId?: string;
}

interface PlaySubscriptionV2Response {
  subscriptionState?: string;
  startTime?: string;
  latestOrderId?: string;
  externalAccountIdentifiers?: { obfuscatedExternalAccountId?: string };
  lineItems?: Array<{
    productId?: string;
    expiryTime?: string;
    latestSuccessfulOrderId?: string;
    autoRenewingPlan?: {
      autoRenewEnabled?: boolean;
    };
  }>;
}

const ANDROID_PUBLISHER_SCOPE = "https://www.googleapis.com/auth/androidpublisher";
let cachedAuth: { raw: string; auth: GoogleAuth } | undefined;

function getPlayAuth(raw: string): GoogleAuth {
  if (!cachedAuth || cachedAuth.raw !== raw) {
    cachedAuth = {
      raw,
      auth: new GoogleAuth({
        credentials: parseServiceAccountCredentials(raw),
        scopes: [ANDROID_PUBLISHER_SCOPE],
      }),
    };
  }
  return cachedAuth.auth;
}

function parseServiceAccountCredentials(raw: string): Record<string, unknown> {
  try {
    const trimmed = raw.trim();
    const jsonString = trimmed.startsWith("{")
      ? trimmed
      : Buffer.from(trimmed, "base64").toString("utf8");
    return JSON.parse(jsonString) as Record<string, unknown>;
  } catch {
    throw new Error("GOOGLE_PLAY_SERVICE_ACCOUNT_JSON is not valid JSON or base64 JSON");
  }
}

export function mapPlaySubscriptionState(state?: string): NormalizedSubscriptionStatus {
  switch (state) {
    case "SUBSCRIPTION_STATE_ACTIVE":
      return "active";
    case "SUBSCRIPTION_STATE_CANCELED":
      return "canceled";
    case "SUBSCRIPTION_STATE_IN_GRACE_PERIOD":
      return "in_grace_period";
    case "SUBSCRIPTION_STATE_ON_HOLD":
      return "on_hold";
    case "SUBSCRIPTION_STATE_PAUSED":
      return "paused";
    case "SUBSCRIPTION_STATE_EXPIRED":
    default:
      return "expired";
  }
}

/**
 * Verifies an Android Google Play subscription purchase token via the
 * Google Play Developer API v3 (purchases.subscriptionsv2.get).
 */
export async function verifyGooglePlaySubscription(options: {
  productId: string;
  purchaseToken: string;
  fetchImpl?: typeof fetch;
}): Promise<VerifiedPlaySubscription> {
  const packageName = requireEnv("GOOGLE_PLAY_PACKAGE_NAME");
  const rawCredentials = requireEnv("GOOGLE_PLAY_SERVICE_ACCOUNT_JSON");
  const auth = getPlayAuth(rawCredentials);

  const client = await auth.getClient();
  const accessTokenResult = await client.getAccessToken();
  const accessToken = accessTokenResult.token;
  if (!accessToken) {
    throw new UpstreamError(
      "Failed to obtain Google Play API access token",
      "PLAY_BILLING_AUTH_FAILED",
    );
  }

  const fetchImpl = options.fetchImpl ?? fetch;
  const url =
    `https://androidpublisher.googleapis.com/androidpublisher/v3/applications/` +
    `${encodeURIComponent(packageName)}/purchases/subscriptionsv2/tokens/` +
    `${encodeURIComponent(options.purchaseToken)}`;

  const response = await fetchImpl(url, {
    method: "GET",
    headers: {
      Authorization: `Bearer ${accessToken}`,
      Accept: "application/json",
    },
    signal: AbortSignal.timeout(10_000),
  });

  if (response.status === 404 || response.status === 410 || response.status === 400) {
    throw new BadRequestError("Invalid Google Play purchase token", "INVALID_PURCHASE_TOKEN");
  }

  if (!response.ok) {
    throw new UpstreamError(
      `Google Play verification failed with status ${response.status}`,
      "PLAY_BILLING_ERROR",
    );
  }

  const data = (await response.json()) as PlaySubscriptionV2Response;
  return parsePlaySubscription(data, options);
}

export function parsePlaySubscription(
  data: PlaySubscriptionV2Response,
  options: { productId: string; purchaseToken: string },
): VerifiedPlaySubscription {
  const lineItem = data.lineItems?.find((item) => item.productId === options.productId);
  if (!lineItem) {
    throw new BadRequestError("Subscription product mismatch", "PRODUCT_MISMATCH");
  }

  if (!lineItem?.expiryTime) {
    throw new BadRequestError("Subscription line item missing expiry time", "INVALID_PURCHASE_DATA");
  }

  const startedAt = new Date(data.startTime ?? "");
  const expiresAt = new Date(lineItem.expiryTime);
  if (!Number.isFinite(startedAt.getTime()) || !Number.isFinite(expiresAt.getTime())) {
    throw new BadRequestError("Invalid subscription dates", "INVALID_PURCHASE_DATA");
  }
  const status = mapPlaySubscriptionState(data.subscriptionState);

  return {
    productId: options.productId,
    purchaseToken: options.purchaseToken,
    orderId: lineItem.latestSuccessfulOrderId ?? data.latestOrderId ?? null,
    accountId: data.externalAccountIdentifiers?.obfuscatedExternalAccountId,
    status,
    startedAt,
    expiresAt,
    autoRenewing: Boolean(lineItem.autoRenewingPlan?.autoRenewEnabled),
  };
}
