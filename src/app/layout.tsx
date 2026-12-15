import { Geist, Geist_Mono } from "next/font/google";
import "@/styles/globals.css";
import "flag-icons/css/flag-icons.min.css";
import { ClientProviders } from "@/components/client-providers";

const geistSans = Geist({
  variable: "--font-geist-sans",
  subsets: ["latin"],
});

const geistMono = Geist_Mono({
  variable: "--font-geist-mono",
  subsets: ["latin"],
});

export default function RootLayout({
  children,
}: Readonly<{
  children: React.ReactNode;
}>) {
  return (
    <html lang="en" suppressHydrationWarning>
      <head>
        {/* 12 тем оформления набора дизайна (как в Vice Me): файлы набора без правок в public/cv; до первой отрисовки.
            Выбор хранит программа (src/lib/look.ts → настройки Tauri). */}
        <link rel="stylesheet" href="/cv/cv-xmas.css" />
        <link rel="stylesheet" href="/cv/cv-skins.css" />
        <script src="/cv/cv-theme.js" />
        <script src="/cv/cv-xmas.js" />
        <script src="/cv/cv-skins.js" />
      </head>
      <body
        className={`${geistSans.variable} ${geistMono.variable} antialiased overflow-hidden bg-background`}
      >
        <ClientProviders>{children}</ClientProviders>
      </body>
    </html>
  );
}
