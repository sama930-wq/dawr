import { NextRequest, NextResponse } from "next/server";
import { getSupabaseAdmin } from "@/lib/supabase/admin";

const allowedChannels = new Set(["web", "qr", "kiosk", "staff"]);

export async function POST(request: NextRequest) {
  try {
    const body: unknown = await request.json();
    if (!body || typeof body !== "object") return NextResponse.json({ error: "Invalid request body" }, { status: 400 });
    const input = body as Record<string, unknown>;
    const branchId = typeof input.branchId === "string" ? input.branchId : "";
    const serviceId = typeof input.serviceId === "string" ? input.serviceId : "";
    const channel = typeof input.channel === "string" ? input.channel : "web";
    const idempotencyKey = request.headers.get("idempotency-key") ?? (typeof input.idempotencyKey === "string" ? input.idempotencyKey : "");
    const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
    if (!uuid.test(branchId) || !uuid.test(serviceId) || !allowedChannels.has(channel) || idempotencyKey.length < 12 || idempotencyKey.length > 120) {
      return NextResponse.json({ error: "branchId, serviceId, channel, and idempotency key are required" }, { status: 400 });
    }
    const supabase = getSupabaseAdmin();
    const { data, error } = await supabase.rpc("create_queue_ticket", {
      p_branch_id: branchId,
      p_service_id: serviceId,
      p_channel: channel,
      p_idempotency_key: idempotencyKey,
    });
    if (error) {
      console.error("ticket.create failed", { code: error.code, message: error.message });
      return NextResponse.json({ error: "Ticket could not be created" }, { status: 422 });
    }
    return NextResponse.json({ ticket: data }, { status: 201 });
  } catch (error) {
    console.error("ticket.create unavailable", error instanceof Error ? error.message : "unknown");
    return NextResponse.json({ error: "Booking service is not configured" }, { status: 503 });
  }
}
