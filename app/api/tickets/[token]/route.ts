import { NextRequest, NextResponse } from "next/server";
import { getSupabaseAdmin } from "@/lib/supabase/admin";

export async function GET(_request: NextRequest, context: { params: Promise<{ token: string }> }) {
  const { token } = await context.params;
  if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(token)) {
    return NextResponse.json({ error: "Ticket not found" }, { status: 404 });
  }
  try {
    const db = getSupabaseAdmin();
    const { data, error } = await db.from("tickets")
      .select("ticket_number,status,created_at,called_at,serving_at,completed_at,branches(name),services(name)")
      .eq("public_token", token).maybeSingle();
    if (error || !data) return NextResponse.json({ error: "Ticket not found" }, { status: 404 });
    return NextResponse.json({ ticket: data });
  } catch {
    return NextResponse.json({ error: "Tracking service is not configured" }, { status: 503 });
  }
}
