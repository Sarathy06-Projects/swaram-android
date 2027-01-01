import { describe, expect, it, vi } from "vitest";
import { PgDialect } from "drizzle-orm/pg-core";
import {
  buildWeeklyActivitySeries,
  calculateChargeableSeconds,
} from "@/lib/services/usage.service";
import {
  completeTranscriptionJob,
  pruneFreeTierTranscripts,
} from "@/lib/services/transcription.service";
import { ForbiddenError } from "@/lib/errors/api-error";
import {
  authorizeTranscriptionSchema,
  completeTranscriptionSchema,
  updateNotificationsSchema,
} from "@/lib/validation/schemas";

describe("usage calculation and transcription completion", () => {
  it("accepts the full Pro recording including the capture tail", () => {
    const payload = {
      jobId: "ad72bd00-b619-430f-8edb-cc93b85d6518",
      status: "completed",
      audioDurationSeconds: 10800.24,
    };
    expect(completeTranscriptionSchema.safeParse(payload).success).toBe(true);
    expect(calculateChargeableSeconds(payload.audioDurationSeconds, 10800)).toBe(10800);
  });

  it("rounds up fractional seconds and clamps to maxAuthorizedSeconds", () => {
    expect(calculateChargeableSeconds(0, 120)).toBe(0);
    expect(calculateChargeableSeconds(-5, 120)).toBe(0);
    expect(calculateChargeableSeconds(12.2, 120)).toBe(13);
    expect(calculateChargeableSeconds(150, 120)).toBe(120);
  });

  it("prevents completing another user's transcription job", async () => {
    const fakeTxDb = {
      transaction: async (fn: (tx: unknown) => Promise<unknown>) =>
        fn({
          select: () => ({
            from: () => ({
              where: () => ({
                for(mode: string) {
                  expect(mode).toBe("update");
                  return this;
                },
                limit: async () => [
                  {
                    id: "job-1",
                    userId: "owner-user",
                    status: "authorized",
                    maxAuthorizedSeconds: 120,
                  },
                ],
              }),
            }),
          }),
        }),
    } as never;

    await expect(
      completeTranscriptionJob(fakeTxDb, "attacker-user", {
        jobId: "job-1",
        status: "completed",
        transcriptText: "hello",
        audioDurationSeconds: 5,
      }),
    ).rejects.toThrow(ForbiddenError);
  });

  it("returns existing result idempotently on duplicate completion without re-charging", async () => {
    let updateCalled = false;
    const fakeTxDb = {
      transaction: async (fn: (tx: unknown) => Promise<unknown>) =>
        fn({
          select: () => ({
            from: () => ({
              where: () => ({
                for(mode: string) {
                  expect(mode).toBe("update");
                  return this;
                },
                limit: async () => [
                  {
                    id: "job-1",
                    userId: "user-1",
                    status: "completed",
                    audioDurationSeconds: 14,
                    maxAuthorizedSeconds: 120,
                  },
                ],
              }),
            }),
          }),
          update: () => {
            updateCalled = true;
            return {};
          },
        }),
    } as never;

    const result = await completeTranscriptionJob(fakeTxDb, "user-1", {
      jobId: "job-1",
      status: "completed",
      transcriptText: "hello",
      audioDurationSeconds: 14,
    });

    expect(updateCalled).toBe(false);
    expect(result.alreadyProcessed).toBe(true);
    expect(result.chargedSeconds).toBe(14);
  });

  it("charges 0 seconds when a transcription job fails", async () => {
    let updatedValues: Record<string, unknown> | null = null;
    const fakeTxDb = {
      transaction: async (fn: (tx: unknown) => Promise<unknown>) =>
        fn({
          select: () => ({
            from: () => ({
              where: () => ({
                for(mode: string) {
                  expect(mode).toBe("update");
                  return this;
                },
                limit: async () => [
                  {
                    id: "job-2",
                    userId: "user-1",
                    status: "authorized",
                    maxAuthorizedSeconds: 120,
                  },
                ],
              }),
            }),
          }),
          update: () => ({
            set: (vals: Record<string, unknown>) => {
              updatedValues = vals;
              return { where: async () => [] };
            },
          }),
        }),
    } as never;

    const result = await completeTranscriptionJob(fakeTxDb, "user-1", {
      jobId: "job-2",
      status: "failed",
      errorCode: "DEEPGRAM_TIMEOUT",
    });

    expect(result.status).toBe("failed");
    expect(result.chargedSeconds).toBe(0);
    expect(updatedValues).toMatchObject({
      status: "failed",
      errorCode: "DEEPGRAM_TIMEOUT",
    });
  });

  it("skips storing transcript row when historyEnabled is false while still billing usage", async () => {
    let insertedTranscripts = false;
    let selectCall = 0;
    const fakeTxDb = {
      transaction: async (fn: (tx: unknown) => Promise<unknown>) =>
        fn({
          select: () => ({
            from: () => ({
              innerJoin: () => ({
                where: () => ({ orderBy: () => ({ limit: async () => [] }) }),
              }),
              where: () => ({
                for(mode: string) {
                  expect(mode).toBe("update");
                  return this;
                },
                limit: async () => {
                  selectCall++;
                  if (selectCall === 1) {
                    return [
                      {
                        id: "job-3",
                        userId: "user-1",
                        status: "authorized",
                        maxAuthorizedSeconds: 120,
                      },
                    ];
                  }
                  if (selectCall === 2) return [{ id: "period-1", allocatedSeconds: 900 }];
                  return [{ historyEnabled: false }];
                },
              }),
            }),
          }),
          update: () => ({
            set: () => ({
              where: () => ({
                returning: async () => [{ id: "period-1" }],
              }),
            }),
          }),
          insert: (table: unknown) => ({
            values: () => {
              if (String(table).includes("transcripts")) {
                insertedTranscripts = true;
              }
              return {
                onConflictDoNothing: () => ({
                  returning: async () => [],
                }),
              };
            },
          }),
        }),
    } as never;

    const result = await completeTranscriptionJob(fakeTxDb, "user-1", {
      jobId: "job-3",
      status: "completed",
      transcriptText: "Ephemeral private transcript",
      audioDurationSeconds: 5,
      deepgramRequestId: "dg-req-3",
    });

    expect(insertedTranscripts).toBe(false);
    expect(result.chargedSeconds).toBe(5);
    expect(result.transcript?.text).toBe("Ephemeral private transcript");
  });

  it("validates request schemas strictly", () => {
    expect(
      authorizeTranscriptionSchema.parse({ estimatedDurationSeconds: 1800 })
        .estimatedDurationSeconds,
    ).toBe(1800);
    expect(() =>
      authorizeTranscriptionSchema.parse({ estimatedDurationSeconds: 20000 }),
    ).toThrow();
    expect(() =>
      authorizeTranscriptionSchema.parse({ language: "invalid language!!" }),
    ).toThrow();
    expect(() =>
      completeTranscriptionSchema.parse({ jobId: "not-a-uuid", status: "completed" }),
    ).toThrow();
  });

  it("prunes transcripts beyond last 5 for Free accounts", async () => {
    const execute = vi.fn().mockResolvedValue({ rows: [{ count: 2 }] });
    const fakeDb = {
      execute,
    } as never;

    const removed = await pruneFreeTierTranscripts(fakeDb, "user-free", 5);
    expect(execute).toHaveBeenCalledTimes(1);
    const query = new PgDialect().sqlToQuery(execute.mock.calls[0]![0]);
    expect(query.params).toEqual(["user-free", "user-free", 5]);
    expect(query.sql).toContain('order by "transcripts"."created_at" desc, "transcripts"."id" desc');
    expect(query.sql).toContain('select count(*)::int as count from deleted');
    expect(removed).toBe(2);
  });

  it("rejects invalid history retention before issuing SQL", async () => {
    const execute = vi.fn();
    await expect(pruneFreeTierTranscripts({ execute } as never, "user", -1)).rejects.toThrow(RangeError);
    expect(execute).not.toHaveBeenCalled();
  });

  it("computes Mon-Sun weekly dictation activity series and totals", () => {
    const wednesday = new Date("2026-12-16T12:00:00Z"); // Wednesday
    const { weeklyTotalMinutes, weeklyActivity } = buildWeeklyActivitySeries(
      [
        { createdAt: new Date("2026-12-14T08:00:00Z"), secondsCharged: 120 }, // Monday = 2m
        { createdAt: new Date("2026-12-16T09:00:00Z"), secondsCharged: 180 }, // Wednesday = 3m
        { createdAt: new Date("2026-12-16T14:00:00Z"), secondsCharged: 60 }, // Wednesday +1m = 4m
      ],
      wednesday,
    );
    expect(weeklyActivity).toHaveLength(7);
    expect(weeklyActivity.map((d) => d.dayLabel)).toEqual([
      "M",
      "T",
      "W",
      "T",
      "F",
      "S",
      "S",
    ]);
    expect(weeklyActivity[0]?.minutes).toBe(2);
    expect(weeklyActivity[2]?.minutes).toBe(4);
    expect(weeklyActivity[2]?.isToday).toBe(true);
    expect(weeklyTotalMinutes).toBe(6);
  });

  it("validates notifications patch payloads cleanly", () => {
    expect(updateNotificationsSchema.parse({ markAllRead: true }).markAllRead).toBe(
      true,
    );
    expect(() =>
      updateNotificationsSchema.parse({ notificationId: "not-a-uuid" }),
    ).toThrow();
  });
});
