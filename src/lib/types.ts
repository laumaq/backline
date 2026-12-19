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
  key_signature?: string | null;
  capo?: number | null;
  tags?: string[] | null;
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
  key_signature?: string | null;
  capo?: number | null;
  track?: Pick<Track, "id" | "title" | "recording_date" | "file_url" | "status" | "duration">;
};

export type TaskStatus = "todo" | "in_progress" | "done";

export type Task = {
  id: string;
  title: string;
  description: string | null;
  status: TaskStatus;
  assignee_id: string | null;
  track_id: string | null;
  due_date: string | null;
  created_at: string;
  updated_at: string | null;
  assignee?: { name: string } | null;
  track?: { title: string } | null;
};

export type EventKind = "rehearsal" | "concert" | "jam" | "other";

export const EVENT_KIND_LABELS: Record<EventKind, string> = {
  rehearsal: "Répète",
  concert: "Concert",
  jam: "Jam",
  other: "Autre",
};

export type Attendee = {
  member_id: string;
  status: "pending" | "yes" | "no" | "maybe";
  member?: { name: string } | null;
};

export type PollVote = {
  member_id: string;
  choice: "yes" | "no" | "maybe";
  member?: { name: string } | null;
};

export type AvailabilityPoll = {
  id: string;
  rehearsal_id: string | null;
  event_id: string | null;
  question: string;
  created_by: string | null;
  closes_at: string | null;
  created_at: string;
  votes?: PollVote[];
};

export type Rehearsal = {
  id: string;
  title: string | null;
  starts_at: string;
  place: string | null;
  notes: string | null;
  kind: EventKind;
  created_at: string;
  attendees?: Attendee[];
  polls?: AvailabilityPoll[];
  series_id?: string | null;
  recurrence?: "none" | "daily" | "weekly" | "monthly" | null;
  recurrence_until?: string | null;
  recurrence_count?: number | null;
};

export type Event = {
  id: string;
  name: string;
  starts_at: string;
  place: string | null;
  setlist_id: string | null;
  notes: string | null;
  kind: EventKind;
  created_at: string;
  setlist?: { name: string } | null;
  attendees?: Attendee[];
  polls?: AvailabilityPoll[];
};

export type Partition = {
  id: string;
  track_id: string | null;
  title: string;
  file_url: string;
  tags: string[] | null;
  uploaded_by: string | null;
  created_at: string;
  track?: { title: string } | null;
};

export type NotifPrefs = {
  member_id: string;
  mode: "immediate" | "hourly" | "daily";
  on_comment: boolean;
  on_task: boolean;
  on_event: boolean;
  on_poll: boolean;
  on_chat: boolean;
};

export type NotifRow = {
  id: string;
  member_id: string;
  type: "comment" | "task" | "event" | "poll" | "chat";
  title: string;
  body: string | null;
  link: string | null;
  actor_id: string | null;
  read_at: string | null;
  created_at: string;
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
