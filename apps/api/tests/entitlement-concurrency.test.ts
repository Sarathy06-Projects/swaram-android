import { expect, it, vi } from "vitest";

const { load } = vi.hoisted(() => ({ load: vi.fn() }));
vi.mock("@/lib/database/client", () => ({
  getDb: () => ({ select: () => ({ from: () => ({ where: () => ({ orderBy: () => ({ limit: load }) }) }) }) }),
  getTransactionalDb: vi.fn(),
}));
import { refreshPlayEntitlements } from "@/lib/services/subscription.service";

it("shares simultaneous entitlement reads and does not retain failed or completed work", async () => {
  let finish!: (value: unknown[]) => void;
  load.mockImplementationOnce(() => new Promise(resolve => { finish = resolve; }));
  const pending = Array.from({ length: 100 }, () => refreshPlayEntitlements("user-1"));
  expect(load).toHaveBeenCalledTimes(1);
  finish([]);
  await Promise.all(pending);
  load.mockRejectedValueOnce(new Error("database offline"));
  await expect(refreshPlayEntitlements("user-1")).rejects.toThrow("database offline");
  load.mockResolvedValue([]);
  await refreshPlayEntitlements("user-1");
  await refreshPlayEntitlements("user-2");
  expect(load).toHaveBeenCalledTimes(4);
});
