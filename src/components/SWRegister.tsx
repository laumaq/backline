"use client";

import { useEffect } from "react";

/// Enregistre le service worker (PWA : installable + cache hors-ligne).
export default function SWRegister() {
  useEffect(() => {
    if ("serviceWorker" in navigator) {
      navigator.serviceWorker.register("/sw.js").catch(() => {});
    }
  }, []);
  return null;
}
