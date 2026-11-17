export type Track = {
  id: string;
  title: string;
  recording_date: string;
  file_url: string;
  status?: string | null;
  version_label?: string | null;
  duration?: number | null;
  tempo_bpm?: number | null;
  offset_sec?: number | null;
  beats_per_bar?: number | null;
  peaks?: unknown;
  structure?: TrackSection[] | null;
};

export type TrackSection = {
  label: string;
  startBar: number;
  endBar: number;
  color?: string;
};

export type Member = { id: string; name: string };
export type CommentType = { id: string; name: string };

export type CommentRow = {
  id: string;
  parent_comment_id: string | null;
  content: string;
  timestamp: string | null;
  created_at: string;
  author_id: string | null;
  resolved: boolean | null;
  author: { name: string } | null;
  types: { type: { name: string } | null }[];
  recipients: { member: { name: string } | null }[];
};

export type Setlist = {
  id: string;
  name: string;
  created_at: string;
  items?: SetlistItem[];
};

export type SetlistItem = {
  id: string;
  setlist_id: string;
  track_id: string;
  position: number;
  notes: string | null;
  track?: Pick<Track, "id" | "title" | "recording_date" | "file_url" | "status" | "duration">;
};

export type TrackStatus = {
  value: string;
  label: string;
  badge: string;
};

export const TRACK_STATUSES: TrackStatus[] = [
  { value: "draft", label: "Brouillon", badge: "bg-zinc-200 text-zinc-700" },
  { value: "in_progress", label: "En travail", badge: "bg-amber-100 text-amber-800" },
  { value: "validated", label: "Validé", badge: "bg-emerald-100 text-emerald-800" },
  { value: "set_ready", label: "Prêt pour le set", badge: "bg-indigo-100 text-indigo-800" },
];

export const statusLabel = (value: string | null | undefined) =>
  TRACK_STATUSES.find((s) => s.value === value)?.label ?? "—";

export const statusBadge = (value: string | null | undefined) =>
  TRACK_STATUSES.find((s) => s.value === value)?.badge ?? "bg-zinc-200 text-zinc-700";
