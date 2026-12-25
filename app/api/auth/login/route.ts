import { NextResponse } from "next/server";
import { createSupabaseServerClient } from "@/lib/supabase/server";

export async function POST(request: Request) {
  try {
    const body: unknown = await request.json();
    if (!body || typeof body !== "object") {
      return NextResponse.json({ error: "بيانات الدخول غير صحيحة." }, { status: 400 });
    }
    const { email, password } = body as Record<string, unknown>;
    if (typeof email !== "string" || typeof password !== "string" || !email.trim() || !password) {
      return NextResponse.json({ error: "اكتب البريد الإلكتروني وكلمة المرور." }, { status: 400 });
    }

    const supabase = await createSupabaseServerClient();
    const { error } = await supabase.auth.signInWithPassword({
      email: email.trim().toLowerCase(),
      password,
    });

    if (error) {
      return NextResponse.json({ error: "البريد الإلكتروني أو كلمة المرور غير صحيحة." }, { status: 401 });
    }

    return NextResponse.json({ ok: true, redirectTo: "/workspace" });
  } catch {
    return NextResponse.json({ error: "تعذر تسجيل الدخول حاليًا." }, { status: 500 });
  }
}
