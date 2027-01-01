import { NextResponse } from "next/server";
import type { NextRequest } from "next/server";

const MAX_API_BODY_BYTES = 256 * 1024; // 256 KB max JSON payload (audio goes directly to Deepgram)

export function proxy(request: NextRequest) {
  if (request.nextUrl.pathname.startsWith("/api/")) {
    const contentLength = request.headers.get("content-length");
    if (contentLength) {
      const bytes = Number.parseInt(contentLength, 10);
      if (Number.isFinite(bytes) && bytes > MAX_API_BODY_BYTES) {
        return NextResponse.json(
          {
            error: {
              code: "PAYLOAD_TOO_LARGE",
              message: "Request body exceeds maximum allowed size",
            },
          },
          { status: 413 },
        );
      }
    }
  }

  const response = NextResponse.next();
  response.headers.set("X-Content-Type-Options", "nosniff");
  response.headers.set("X-Frame-Options", "DENY");
  response.headers.set("Referrer-Policy", "no-referrer");
  response.headers.set("Cache-Control", "private, no-store");
  response.headers.set("Vary", "Authorization");
  return response;
}

export const config = {
  matcher: ["/api/:path*"],
};
