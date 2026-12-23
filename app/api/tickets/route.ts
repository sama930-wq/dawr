import { createHash } from "node:crypto";
import { NextRequest, NextResponse } from "next/server";
import { getSupabaseAdmin } from "@/lib/supabase/admin";

const allowedChannels = new Set(["web", "qr", "kiosk", "staff"]);
const MAX_BODY_BYTES = 16 * 1024;
const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

function getClientFingerprint(request: NextRequest) {
  // The hosting platform must overwrite these proxy headers; never accept a
  // client-provided custom fingerprint as an authorization signal.
  const forwardedFor = request.headers.get("x-forwarded-for");
  const realIp = request.headers.get("x-real-ip");
  const clientIp = forwardedFor?.split(",")[0]?.trim() || realIp?.trim() || "unknown";
  return createHash("sha256").update(clientIp).digest("hex");
}

export async function POST(request: NextRequest) {
  const contentLength = Number(request.headers.get("content-length") ?? "0");
  if (Number.isFinite(contentLength) && contentLength > MAX_BODY_BYTES) {
    return NextResponse.json({ error: "Request body is too large" }, { status: 413 });
  }

  let body: unknown;
  try {
    body = await request.json();
  } catch {
    return NextResponse.json({ error: "Request body must be valid JSON" }, { status: 400 });
  }

  if (!body || typeof body !== "object" || Array.isArray(body)) {
    return NextResponse.json({ error: "Invalid request body" }, { status: 400 });
  }

  const input = body as Record<string, unknown>;
  const branchId = typeof input.branchId === "string" ? input.branchId : "";
  const serviceId = typeof input.serviceId === "string" ? input.serviceId : "";
  const channel = typeof input.channel === "string" ? input.channel : "web";
  const idempotencyKey =
    request.headers.get("idempotency-key") ??
    (typeof input.idempotencyKey === "string" ? input.idempotencyKey : "");

  if (
    !UUID_PATTERN.test(branchId) ||
    !UUID_PATTERN.test(serviceId) ||
    !allowedChannels.has(channel) ||
    idempotencyKey.length < 12 ||
    idempotencyKey.length > 120
  ) {
    return NextResponse.json(
      { error: "branchId, serviceId, channel, and idempotency key are required" },
      { status: 400 },
    );
  }

  try {
    const supabase = getSupabaseAdmin();
    const { data, error } = await supabase.rpc("create_queue_ticket", {
      p_branch_id: branchId,
      p_service_id: serviceId,
      p_channel: channel,
      p_idempotency_key: idempotencyKey,
      p_client_fingerprint: getClientFingerprint(request),
    });

    if (error) {
      console.error("ticket.create failed", { code: error.code, message: error.message });
      const limited = error.message?.toLowerCase().includes("rate limit");
      return NextResponse.json(
        { error: limited ? "Too many booking attempts. Try again shortly." : "Ticket could not be created" },
        { status: limited ? 429 : 422 },
      );
    }

    return NextResponse.json({ ticket: data }, { status: 201 });
  } catch (error) {
    console.error("ticket.create unavailable", error instanceof Error ? error.message : "unknown");
    return NextResponse.json({ error: "Booking service is not configured" }, { status: 503 });
  }
}
