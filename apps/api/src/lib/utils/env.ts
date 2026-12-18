export function requireEnv(name: string): string {
  const value = process.env[name]?.trim();
  if (!value) {
    throw new Error(`Missing required environment variable: ${name}`);
  }
  return value;
}

export function getOptionalEnv(name: string, fallback = ""): string {
  return process.env[name]?.trim() || fallback;
}

export function getPlanConfig() {
  const freeMinutes = Number.parseInt(process.env.FREE_PLAN_MONTHLY_MINUTES ?? "15", 10);
  const proMinutes = Number.parseInt(process.env.PRO_PLAN_MONTHLY_MINUTES ?? "180", 10);
  const proProductId = getOptionalEnv("PRO_PLAN_PRODUCT_ID", "svaram_pro_monthly");

  const maxProductId = getOptionalEnv("MAX_PLAN_PRODUCT_ID");
  const maxMinutes = Number(getOptionalEnv("MAX_PLAN_MONTHLY_MINUTES", "200"));
  const maxEnabled = maxProductId !== "" && maxProductId !== proProductId &&
    maxProductId !== "svaram_free" && Number.isSafeInteger(maxMinutes) && maxMinutes > 0 &&
    maxMinutes <= 1000000;

  return {
    maxProductId: maxEnabled ? maxProductId : "",
    maxMonthlyMinutes: maxEnabled ? maxMinutes : 0,
    paidProductIds: maxEnabled ? [proProductId, maxProductId] : [proProductId],
    freeProductId: "svaram_free",
    freePlanName: "Free",
    freeMonthlyMinutes: Number.isFinite(freeMinutes) && freeMinutes >= 0 ? freeMinutes : 15,
    proProductId,
    proPlanName: "Pro",
    proMonthlyMinutes: Number.isFinite(proMinutes) && proMinutes >= 0 ? proMinutes : 180,
  };
}
