// Redirige les anciennes routes plates (avant le multi-groupes /[groupId]/...)
// vers le sélecteur de groupes : /tracks -> /groups, etc.
import { NextRequest, NextResponse } from "next/server";

const LEGACY = [
  "tracks",
  "setlists",
  "tasks",
  "planning",
  "chat",
  "finances",
  "partitions",
  "metro",
  "tuner",
  "record",
  "upload",
  "notifications",
  "edit",
  "mix",
];

export function middleware(req: NextRequest) {
  const first = req.nextUrl.pathname.split("/")[1];
  if (LEGACY.includes(first)) {
    return NextResponse.redirect(new URL("/groups", req.url));
  }
  return NextResponse.next();
}

export const config = {
  matcher: ["/tracks/:path*", "/setlists/:path*", "/tasks/:path*", "/planning/:path*", "/chat/:path*", "/finances/:path*", "/partitions/:path*", "/metro/:path*", "/tuner/:path*", "/record/:path*", "/upload/:path*", "/notifications/:path*", "/edit/:path*", "/mix/:path*"],
};
