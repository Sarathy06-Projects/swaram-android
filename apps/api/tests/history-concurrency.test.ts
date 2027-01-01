import { expect, it, vi } from "vitest";

const { select, countQuery } = vi.hoisted(() => ({ select: vi.fn(), countQuery: vi.fn() }));
vi.mock("@/lib/auth/session", () => ({ requireAuth: async () => ({ userId: "test-user" }) }));
vi.mock("@/lib/database/client", () => ({ getDb: () => ({ select }) }));
vi.mock("@/lib/services/subscription.service", () => ({ refreshPlayEntitlements: async () => {} }));
vi.mock("@/lib/services/usage.service", () => ({ getActiveEntitlement: async () => ({ productId: "pro", planName: "Pro" }) }));
vi.mock("@/lib/services/transcription.service", () => ({ FREE_TRANSCRIPT_HISTORY_LIMIT: 5, pruneFreeTierTranscripts: vi.fn() }));
vi.mock("@/lib/utils/env", () => ({ getPlanConfig: () => ({ paidProductIds: ["pro"] }) }));
import { GET } from "@/app/api/transcription/history/route";

it("starts the history count while the page query is still in flight", async () => {
  let finishPage!: (value: unknown[]) => void;
  const page = new Promise<unknown[]>(resolve => { finishPage = resolve; });
  const builder = {
    from() { return this; },
    innerJoin() { return this; },
    where() { return this; },
    orderBy() { return this; },
    limit() { return this; },
    offset() { return page; },
  };
  countQuery.mockResolvedValue([{ count: 0 }]);
  select.mockReturnValueOnce(builder).mockReturnValueOnce({ from: () => ({ where: countQuery }) });
  const response = GET(new Request("http://localhost/api/transcription/history"));
  try {
    await vi.waitFor(() => expect(countQuery).toHaveBeenCalledOnce());
  } finally {
    finishPage([]);
  }
  const result = await response;
  expect(result.status).toBe(200);
  expect((await result.json()).pagination.total).toBe(0);
});
