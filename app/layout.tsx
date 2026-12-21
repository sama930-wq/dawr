import type { Metadata } from "next";
import "./globals.css";
export const metadata: Metadata = { title: "Dawr | منصة إدارة الطوابير", description: "منصة ذكية لإدارة الطوابير والخدمات متعددة المؤسسات" };
export default function RootLayout({ children }: Readonly<{ children: React.ReactNode }>) { return <html lang="ar" dir="rtl"><body>{children}</body></html>; }
