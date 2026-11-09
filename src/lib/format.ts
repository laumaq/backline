export const fmt = (sec: number) => {
  sec = Math.max(0, Math.round(sec));
  const m = Math.floor(sec / 60);
  const s = sec % 60;
  return `${String(m).padStart(2, "0")}:${String(s).padStart(2, "0")}`;
};

// mm:ss.cc — utile à très fort zoom (précision ~1/100 s)
export const fmtCs = (sec: number) => {
  sec = Math.max(0, sec);
  const m = Math.floor(sec / 60);
  const s = Math.floor(sec % 60);
  const cs = Math.floor((sec * 100) % 100);
  return `${String(m).padStart(2, "0")}:${String(s).padStart(2, "0")}.${String(cs).padStart(2, "0")}`;
};

export const fmtDuration = (sec: number) => {
  if (!Number.isFinite(sec) || sec <= 0) return "0:00";
  const total = Math.round(sec);
  const h = Math.floor(total / 3600);
  const m = Math.floor((total % 3600) / 60);
  const s = total % 60;
  return h > 0
    ? `${h}:${String(m).padStart(2, "0")}:${String(s).padStart(2, "0")}`
    : `${m}:${String(s).padStart(2, "0")}`;
};

export const tsToSec = (ts: string) => {
  const [m, s] = ts.split(":").map(Number);
  return (m || 0) * 60 + (s || 0);
};

export const secToTs = (sec: number) => fmt(sec);

export const frDate = (iso: string) =>
  new Date(iso).toLocaleDateString("fr-BE");

export const frDateTime = (iso: string) =>
  new Date(iso).toLocaleString("fr-BE");

export const slugify = (input: string) =>
  input
    .normalize("NFD")
    .replace(/[̀-ͯ]/g, "")
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/^-+|-+$/g, "")
    .slice(0, 60) || "track";

const TS_RE = /(#\d{1,2}:\d{2})/g;

export const splitTimestamps = (text: string): { text: string; ts: string | null }[] =>
  text.split(TS_RE).map((part) =>
    part.match(/^#\d{1,2}:\d{2}$/)
      ? { text: part, ts: part.slice(1) }
      : { text: part, ts: null }
  );
