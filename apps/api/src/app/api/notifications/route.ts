import { NextResponse } from "next/server";
import { requireAuth } from "@/lib/auth/session";
import { getDb } from "@/lib/database/client";
import { handleApiError } from "@/lib/errors/api-error";
import {
  syncAndListNotifications,
  updateUserNotifications,
} from "@/lib/services/notifications.service";
import { updateNotificationsSchema } from "@/lib/validation/schemas";

export async function GET(request: Request) {
  try {
    const auth = await requireAuth(request);
    const db = getDb();
    const result = await syncAndListNotifications(db, auth.userId);
    return NextResponse.json(result);
  } catch (error) {
    return handleApiError(error);
  }
}

export async function PATCH(request: Request) {
  try {
    const auth = await requireAuth(request);
    const body = await request.json().catch(() => ({}));
    const input = updateNotificationsSchema.parse(body);

    const db = getDb();
    const result = await updateUserNotifications(db, auth.userId, input);
    return NextResponse.json(result);
  } catch (error) {
    return handleApiError(error);
  }
}
