import { getOptionalEnv } from "@/lib/utils/env";

export interface GatewayModelEntry {
  id: string;
  name?: string;
  owned_by?: string;
  enabled?: boolean;
  unavailable_reason?: string;
  recovery_url?: string;
}

export async function listAiGatewayModels(): Promise<{
  reachable: boolean;
  totalModels: number;
  enabledModels: number;
  unavailableReason: string | null;
  recoveryUrl: string | null;
  models: GatewayModelEntry[];
}> {
  const baseUrl = getOptionalEnv("NEON_AI_GATEWAY_BASE_URL");
  const token = getOptionalEnv("NEON_AI_GATEWAY_TOKEN");
  if (!baseUrl || !token) {
    return {
      reachable: false,
      totalModels: 0,
      enabledModels: 0,
      unavailableReason: "not_configured",
      recoveryUrl: null,
      models: [],
    };
  }

  const response = await fetch(`${baseUrl}/v1/models`, {
    method: "GET",
    headers: {
      Authorization: `Bearer ${token}`,
      Accept: "application/json",
    },
    signal: AbortSignal.timeout(10_000),
  });

  if (!response.ok) {
    return {
      reachable: false,
      totalModels: 0,
      enabledModels: 0,
      unavailableReason: `http_${response.status}`,
      recoveryUrl: null,
      models: [],
    };
  }

  const payload = (await response.json()) as { data?: GatewayModelEntry[] };
  const models = payload.data ?? [];
  const enabled = models.filter((m) => m.enabled);
  const firstDisabled = models.find((m) => !m.enabled);

  return {
    reachable: true,
    totalModels: models.length,
    enabledModels: enabled.length,
    unavailableReason:
      enabled.length === 0 ? (firstDisabled?.unavailable_reason ?? null) : null,
    recoveryUrl:
      enabled.length === 0 ? (firstDisabled?.recovery_url ?? null) : null,
    models: models.slice(0, 10),
  };
}
