import "./globals.css";

export const metadata = {
  title: "QaliFleet",
  description: "The office side of the QaliFleet phones: approvals, records, phones, PINs and the fleet.",
  robots: { index: false, follow: false },
};

export const viewport = { width: "device-width", initialScale: 1 };

export default function RootLayout({ children }) {
  return (
    <html lang="en">
      <body>{children}</body>
    </html>
  );
}
