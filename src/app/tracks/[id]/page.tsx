// src/app/tracks/[id]/page.tsx

"use client";

import { useEffect, useRef, useState, useSyncExternalStore } from "react";
import { useParams, useRouter } from "next/navigation";
import Link from "next/link";
import { supabase, trackSignedUrl, loadIdentity, saveIdentity, subscribeIdentity } from "@/lib/supabase";
import { partitionSignedUrl } from "@/lib/partitionUpload";
import { useI18n } from "@/lib/i18n";
import { notify } from "@/lib/notify";
import { fmt, fmtCs, frDate, frDateTime, tsToSec } from "@/lib/format";
import { detectTempo, fmtMeasure, measureRangeToSeconds } from "@/lib/tempo";
import { CommentRow, Member, CommentType, Partition, Track, TrackSection, TRACK_STATUSES } from "@/lib/types";
import {
  sectionColorForRange,
  SECTION_COLORS,
  sectionColorToRgba,
  withSectionColors,
} from "@/lib/structure";
import CommentContent from "@/components/CommentContent";

type Filter = "all" | "mine" | "forme" | "unresolved";
type SortMode = "date" | "time";
type AxisMode = "sec" | "measure";
type WS = import("wavesurfer.js").default;

const SEEK_KEY = (id: string) => `backline.seek:${id}`;
// Zoom façon Audacity : jusqu'à la précision échantillon (~44100 px/s à 44,1 kHz)
const ZOOM_MIN = 5;
const ZOOM_MAX = 100000;
const VERTICAL_ZOOM_MIN = 0.25;
const VERTICAL_ZOOM_MAX = 8;
// Au-delà, la timeline affiche les centièmes de seconde
const ZOOM_CS_THRESHOLD = 2000;

export default function TrackPage() {
  const { id } = useParams<{ id: string }>();
  const router = useRouter();

  const { t } = useI18n();
  const [track, setTrack] = useState<Track | null>(null);
  const [partitions, setPartitions] = useState<Partition[]>([]);
  const [audioUrl, setAudioUrl] = useState<string | null>(null);
  const [comments, setComments] = useState<CommentRow[]>([]);
  const [members, setMembers] = useState<Member[]>([]);
  const [types, setTypes] = useState<CommentType[]>([]);
  const [duration, setDuration] = useState(0);

  const wsRef = useRef<WS | null>(null);
  const containerRef = useRef<HTMLDivElement>(null);
  const zoomRef = useRef(0);
  const amplitudeZoomRef = useRef(1);
  const markersHostRef = useRef<HTMLDivElement | null>(null);
  const textareaRef = useRef<HTMLTextAreaElement>(null);

  const identity = useSyncExternalStore(
    subscribeIdentity,
    loadIdentity,
    () => ""
  );
  const [draft, setDraft] = useState("");
  const [draftTime, setDraftTime] = useState<string | null>(null);
  const [draftTypes, setDraftTypes] = useState<string[]>([]);
  const [draftRecipients, setDraftRecipients] = useState<string[]>([]);
  const [replyTo, setReplyTo] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [formError, setFormError] = useState<string | null>(null);

  const [versions, setVersions] = useState<{ id: string; recording_date: string; version_label: string | null }[]>([]);
  const [mixProjects, setMixProjects] = useState<{ id: string; name: string }[]>([]);
  const [filter, setFilter] = useState<Filter>("all");
  const [sortMode, setSortMode] = useState<SortMode>("date");
  const [editingId, setEditingId] = useState<string | null>(null);
  const [editText, setEditText] = useState("");

  // Métriques musicales + axe de la timeline
  const [axisMode, setAxisMode] = useState<AxisMode>("sec");
  const [tempoDraft, setTempoDraft] = useState("");
  const [offsetDraft, setOffsetDraft] = useState("0");
  const [bpbDraft, setBpbDraft] = useState("4");
  const [keyDraft, setKeyDraft] = useState("");
  const [capoDraft, setCapoDraft] = useState("");
  const [tagsDraft, setTagsDraft] = useState("");
  const [detecting, setDetecting] = useState(false);
  const [zoomPct, setZoomPct] = useState(0);
  const [amplitudeZoom, setAmplitudeZoom] = useState(1);
  const [sectionLabel, setSectionLabel] = useState("");
  const [sectionStartBar, setSectionStartBar] = useState("1");
  const [sectionEndBar, setSectionEndBar] = useState("8");
  const [sectionColor, setSectionColor] = useState<string>(SECTION_COLORS[0]);
  const [customSectionColor, setCustomSectionColor] = useState(false);
  const [editingSectionIndex, setEditingSectionIndex] = useState<number | null>(null);
  const [savingStructure, setSavingStructure] = useState(false);
  const [structureError, setStructureError] = useState<string | null>(null);
  const axisRef = useRef<AxisMode>("sec");
  const metaRef = useRef({ bpm: 0, offset: 0, bpb: 4 });

  useEffect(() => {
    axisRef.current = axisMode;
    const ws = wsRef.current;
    if (ws?.getDuration()) ws.zoom(zoomRef.current);
  }, [axisMode]);

  // -------------------------------------------------------------------------
  // Chargement des données
  // -------------------------------------------------------------------------
  useEffect(() => {
    let cancelled = false;
    (async () => {
      const { data } = await supabase
        .from("tracks")
        .select("id, title, recording_date, file_url, status, version_label, tempo_bpm, offset_sec, beats_per_bar, key_signature, capo, tags, structure")
        .eq("id", id)
        .single();
      if (cancelled) return;
      setTrack(data as Track | null);
      if (data) {
        trackSignedUrl(data.file_url).then((u) => {
          if (!cancelled) setAudioUrl(u);
        });
        const { data: vs } = await supabase
          .from("tracks")
          .select("id, recording_date, version_label")
          .eq("title", data.title)
          .order("recording_date", { ascending: false });
        if (!cancelled) setVersions(vs || []);
      }

      const [{ data: ms }, { data: ts }] = await Promise.all([
        supabase.from("members").select("id, name"),
        supabase.from("comment_types").select("id, name"),
      ]);
      if (cancelled) return;
      setMembers((ms as Member[]) || []);
      setTypes((ts as CommentType[]) || []);
      const { data: ps } = await supabase
        .from("partitions")
        .select("*")
        .eq("track_id", id)
        .order("created_at", { ascending: false });
      if (!cancelled) setPartitions((ps as Partition[]) || []);
      const { data: mxs } = await supabase
        .from("mix_projects")
        .select("id, name, created_at")
        .eq("track_id", id)
        .order("created_at", { ascending: false });
      if (!cancelled) setMixProjects((mxs as { id: string; name: string }[]) || []);
    })();
    return () => {
      cancelled = true;
    };
  }, [id]);

  const loadComments = async () => {
    const { data, error } = await supabase
      .from("comments")
      .select(`
        *,
        author:members!comments_author_id_fkey(name),
        types:comment_types_junction(type:comment_types(name)),
        recipients:comment_recipients_junction(member:members!comment_recipients_junction_member_id_fkey(name))
      `)
      .eq("track_id", id)
      .order("created_at", { ascending: true });

    if (error) console.error("loadComments error:", error);
    setComments((data as unknown as CommentRow[]) || []);
  };

  useEffect(() => {
    // eslint-disable-next-line react-hooks/set-state-in-effect
    loadComments();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [id]);

  // Temps réel : recharge les commentaires quand ils changent (autres membres inclus)
  useEffect(() => {
    const channel = supabase
      .channel(`comments:${id}`)
      .on(
        "postgres_changes",
        { event: "*", schema: "public", table: "comments", filter: `track_id=eq.${id}` },
        () => loadComments()
      )
      .subscribe();
    return () => {
      supabase.removeChannel(channel);
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [id]);

  // Formate un temps pour la timeline/hover : mesures si tempo connu, sinon
  // secondes (centièmes à très fort zoom)
  const formatAxis = (sec: number): string => {
    const { bpm, offset, bpb } = metaRef.current;
    if (axisRef.current === "measure" && bpm > 0)
      return fmtMeasure(sec, bpm, offset, bpb);
    return zoomRef.current > ZOOM_CS_THRESHOLD ? fmtCs(sec) : fmt(sec);
  };

  // Synchronise les refs miroir (tempo/axe) + brouillons quand le track change
  /* eslint-disable react-hooks/set-state-in-effect */
  useEffect(() => {
    if (!track) return;
    const bpm = track.tempo_bpm ?? 0;
    const offset = track.offset_sec ?? 0;
    const bpb = track.beats_per_bar ?? 4;
    metaRef.current = { bpm, offset, bpb };
    setTempoDraft(bpm ? String(bpm) : "");
    setOffsetDraft(String(offset));
    setBpbDraft(String(bpb));
    setKeyDraft(track.key_signature ?? "");
    setCapoDraft(track.capo != null ? String(track.capo) : "");
    setTagsDraft((track.tags ?? []).join(", "));
    setAxisMode(bpm > 0 ? "measure" : "sec");
    amplitudeZoomRef.current = 1;
    setAmplitudeZoom(1);
    setSectionLabel("");
    setSectionStartBar("1");
    setSectionEndBar("8");
    setSectionColor(sectionColorForRange(track.structure ?? [], 1));
    setCustomSectionColor(false);
    setEditingSectionIndex(null);
    setStructureError(null);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [track?.id]);
  /* eslint-enable react-hooks/set-state-in-effect */

  // -------------------------------------------------------------------------
  // Initialisation wavesurfer (URL signée, chargement lazy)
  // -------------------------------------------------------------------------
  useEffect(() => {
    if (!audioUrl || !containerRef.current || wsRef.current) return;

    let cancelled = false;
    let ws: WS | null = null;
    const container = containerRef.current;

    const onWheel = (e: WheelEvent) => {
      if (!ws || !ws.getDuration()) return;
      e.preventDefault();
      if (e.ctrlKey) {
        const factor = e.deltaY > 0 ? 1 / 1.2 : 1.2;
        amplitudeZoomRef.current = Math.min(
          Math.max(amplitudeZoomRef.current * factor, VERTICAL_ZOOM_MIN),
          VERTICAL_ZOOM_MAX
        );
        ws.setOptions({ barHeight: amplitudeZoomRef.current });
        setAmplitudeZoom(amplitudeZoomRef.current);
        return;
      }
      if (zoomRef.current === 0)
        zoomRef.current = container.clientWidth / ws.getDuration();
      const factor = e.deltaY > 0 ? 1 / 1.3 : 1.3;
      zoomRef.current = Math.min(Math.max(zoomRef.current * factor, ZOOM_MIN), ZOOM_MAX);
      ws.zoom(zoomRef.current);
      setZoomPct(Math.round(zoomRef.current));
    };

    const onContextMenu = (e: MouseEvent) => {
      if (!ws || !ws.getDuration()) return;
      e.preventDefault();
      const rect = container.getBoundingClientRect();
      const frac = (e.clientX - rect.left) / rect.width;
      const t = Math.max(0, Math.min(1, frac)) * ws.getDuration();
      setDraftTime(fmt(t));
      setReplyTo(null);
      setTimeout(() => textareaRef.current?.focus(), 0);
    };

    Promise.all([
      import("wavesurfer.js"),
      import("wavesurfer.js/dist/plugins/timeline.esm.js"),
      import("wavesurfer.js/dist/plugins/hover.esm.js"),
    ]).then(([WaveSurferMod, TimelineMod, HoverMod]) => {
      if (cancelled || !container.isConnected) return;

      const WaveSurfer = WaveSurferMod.default;
      const Timeline = TimelineMod.default;
      const Hover = HoverMod.default;

      ws = WaveSurfer.create({
        container,
        height: 100,
        waveColor: "#94a3b8",
        progressColor: "#4f46e5",
        cursorColor: "#4f46e5",
        barHeight: amplitudeZoomRef.current,
        plugins: [
          Timeline.create({
            height: 20,
            formatTimeCallback: (sec: number) => formatAxis(sec),
          }),
          Hover.create({
            lineColor: "#a5b4fc",
            labelColor: "#312e81",
            labelBackground: "#eef2ff",
            formatTimeCallback: (sec: number) => formatAxis(sec),
          }),
        ],
      });

      const instance: WS = ws;

      instance.on("error", () => {});

      instance.on("ready", () => {
        setDuration(instance.getDuration());

        // Reprend la position de lecture après un switch de version (A/B)
        const pending = window.sessionStorage.getItem(SEEK_KEY(id));
        if (pending) {
          const t = Number(pending);
          if (Number.isFinite(t)) instance.setTime(Math.min(t, instance.getDuration()));
          window.sessionStorage.removeItem(SEEK_KEY(id));
        }

        const wrapper = instance.getWrapper();
        if (!markersHostRef.current) {
          const host = document.createElement("div");
          host.style.position = "absolute";
          host.style.inset = "0";
          host.style.pointerEvents = "none";
          host.style.zIndex = "1";
          wrapper.style.position = wrapper.style.position || "relative";
          wrapper.appendChild(host);
          markersHostRef.current = host;
          setComments((prev) => [...prev]);
        }
      });

      instance.load(audioUrl);
      wsRef.current = instance;

      container.addEventListener("wheel", onWheel, { passive: false });
      container.addEventListener("contextmenu", onContextMenu);
    });

    return () => {
      cancelled = true;
      container?.removeEventListener("wheel", onWheel);
      container?.removeEventListener("contextmenu", onContextMenu);
      markersHostRef.current?.remove();
      markersHostRef.current = null;
      const instance = ws;
      ws = null;
      wsRef.current = null;
      zoomRef.current = 0;
      if (instance) {
        try {
          instance.destroy();
        } catch {
          /* ignorer */
        }
      }
    };
  }, [audioUrl, id]);

  const zoomBy = (factor: number) => {
    const ws = wsRef.current;
    if (!ws || !ws.getDuration()) return;
    if (zoomRef.current === 0)
      zoomRef.current = (containerRef.current?.clientWidth ?? 600) / ws.getDuration();
    zoomRef.current = Math.min(Math.max(zoomRef.current * factor, ZOOM_MIN), ZOOM_MAX);
    ws.zoom(zoomRef.current);
    setZoomPct(Math.round(zoomRef.current));
  };

  // -------------------------------------------------------------------------
  // Raccourcis clavier : espace = play/pause, ←/→ = ±5 s, +/− = zoom
  // -------------------------------------------------------------------------
  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      const el = e.target as HTMLElement | null;
      if (el && (el.tagName === "TEXTAREA" || el.tagName === "INPUT" || el.tagName === "SELECT" || el.isContentEditable)) return;
      const ws = wsRef.current;
      if (!ws || !ws.getDuration()) return;
      if (e.code === "Space") {
        e.preventDefault();
        ws.playPause();
      } else if (e.key === "ArrowLeft") {
        e.preventDefault();
        ws.setTime(Math.max(0, ws.getCurrentTime() - 5));
      } else if (e.key === "ArrowRight") {
        e.preventDefault();
        ws.setTime(Math.min(ws.getDuration(), ws.getCurrentTime() + 5));
      } else if (e.key === "+" || e.key === "=") {
        zoomBy(1.5);
      } else if (e.key === "-" || e.key === "_") {
        zoomBy(1 / 1.5);
      }
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, []);


  // -------------------------------------------------------------------------
  // Actions
  // -------------------------------------------------------------------------
  const seekTo = (ts: string) => {
    const ws = wsRef.current;
    if (!ws) return;
    ws.setTime(tsToSec(ts));
    ws.play();
  };

  // -------------------------------------------------------------------------
  // Marqueurs des commentaires sur la waveform
  // -------------------------------------------------------------------------
  useEffect(() => {
    const host = markersHostRef.current;
    if (!host || !duration) return;

    host.innerHTML = "";
    const bpm = track?.tempo_bpm ?? 0;
    const offset = track?.offset_sec ?? 0;
    const beatsPerBar = track?.beats_per_bar ?? 4;
    const barDuration = bpm > 0 ? (60 / bpm) * beatsPerBar : 0;

    if (barDuration > 0 && Number.isFinite(offset) && offset >= 0) {
      withSectionColors(track?.structure ?? []).forEach((section) => {
        const { startSec, endSec } = measureRangeToSeconds(
          section.startBar,
          section.endBar,
          bpm,
          offset,
          beatsPerBar
        );
        if (startSec >= duration) return;

        const band = document.createElement("div");
        band.style.position = "absolute";
        band.style.left = `${(Math.max(0, startSec) / duration) * 100}%`;
        band.style.width = `${(Math.max(0, Math.min(endSec, duration) - Math.max(startSec, 0)) / duration) * 100}%`;
        band.style.top = "0";
        band.style.bottom = "0";
        const color = section.color ?? SECTION_COLORS[0];
        band.style.backgroundColor = sectionColorToRgba(color, 0.16);
        band.style.borderLeft = `2px solid ${sectionColorToRgba(color, 0.8)}`;
        band.style.borderRight = `2px solid ${sectionColorToRgba(color, 0.8)}`;
        band.style.boxSizing = "border-box";
        band.style.pointerEvents = "none";
        band.style.zIndex = "1";

        const label = document.createElement("span");
        label.textContent = section.label;
        label.style.position = "absolute";
        label.style.left = "3px";
        label.style.top = "2px";
        label.style.maxWidth = "calc(100% - 6px)";
        label.style.overflow = "hidden";
        label.style.textOverflow = "ellipsis";
        label.style.whiteSpace = "nowrap";
        label.style.padding = "1px 3px";
        label.style.borderRadius = "3px";
        label.style.backgroundColor = sectionColorToRgba(color, 0.88);
        label.style.color = "#18181b";
        label.style.fontSize = "10px";
        band.appendChild(label);
        host.appendChild(band);
      });

      const firstBar = Math.max(0, Math.ceil(-offset / barDuration));
      for (let barIndex = firstBar; ; barIndex++) {
        const barTime = offset + barIndex * barDuration;
        if (barTime > duration) break;
        const line = document.createElement("div");
        line.style.position = "absolute";
        line.style.left = `${(barTime / duration) * 100}%`;
        line.style.top = "0";
        line.style.bottom = "0";
        line.style.width = "1px";
        line.style.backgroundColor = "rgba(79, 70, 229, 0.32)";
        line.style.pointerEvents = "none";
        line.style.zIndex = "2";
        line.title = `Mesure ${barIndex + 1}`;
        host.appendChild(line);
      }
    }

    comments
      .filter((c) => !c.parent_comment_id && c.timestamp)
      .forEach((c) => {
        const btn = document.createElement("button");
        const left = (tsToSec(c.timestamp!) / duration) * 100;

        btn.style.position = "absolute";
        btn.style.left = `${left}%`;
        btn.style.top = "50%";
        btn.style.transform = "translate(-50%, -50%)";
        btn.style.pointerEvents = "auto";
        btn.title = `${c.author?.name ?? "?"} : ${c.content.slice(0, 60)}`;
        btn.style.width = "16px";
        btn.style.height = "16px";
        btn.style.borderRadius = "9999px";
        btn.style.backgroundColor = c.resolved ? "#9ca3af" : "#4f46e5";
        btn.style.border = "2px solid white";
        btn.style.cursor = "pointer";
        btn.style.zIndex = "3";

        btn.onclick = (ev) => {
          ev.stopPropagation();
          seekTo(c.timestamp!);
        };

        host.appendChild(btn);
      });
  }, [
    comments,
    duration,
    track?.beats_per_bar,
    track?.offset_sec,
    track?.structure,
    track?.tempo_bpm,
  ]);

  const pickIdentity = (mid: string) => {
    saveIdentity(mid);
  };

  const switchVersion = (targetId: string) => {
    const t = wsRef.current?.getCurrentTime?.();
    if (t && Number.isFinite(t)) window.sessionStorage.setItem(SEEK_KEY(targetId), String(t));
    router.push(`/tracks/${targetId}`);
  };

  const post = async () => {
    if (!draft.trim() || !identity || busy) return;
    setBusy(true);
    setFormError(null);

    const { data: inserted, error } = await supabase
      .from("comments")
      .insert({
        track_id: id,
        author_id: identity,
        content: draft,
        parent_comment_id: replyTo,
        timestamp: draftTime,
      })
      .select("id")
      .single();

    if (error) {
      setFormError(error.message);
      setBusy(false);
      return;
    }
    notify(
      "comment",
      `Nouveau commentaire sur « ${track?.title ?? "morceau"} »`,
      draft.trim().slice(0, 140),
      `/tracks/${id}`
    ).catch(() => {});

    for (const t of draftTypes) {
      const { error: e1 } = await supabase
        .from("comment_types_junction")
        .insert({ comment_id: inserted.id, type_id: t });
      if (e1) console.error("type insert error:", e1);
    }
    for (const r of draftRecipients) {
      const { error: e2 } = await supabase
        .from("comment_recipients_junction")
        .insert({ comment_id: inserted.id, member_id: r });
      if (e2) console.error("recipient insert error:", e2);
    }

    setDraft("");
    setDraftTypes([]);
    setDraftRecipients([]);
    setReplyTo(null);
    setDraftTime(null);
    setBusy(false);
    loadComments();
  };

  const saveEdit = async () => {
    if (!editingId || !editText.trim()) return;
    const { error } = await supabase
      .from("comments")
      .update({ content: editText, updated_at: new Date().toISOString() })
      .eq("id", editingId);
    if (error) setFormError(error.message);
    setEditingId(null);
    setEditText("");
    loadComments();
  };

  const deleteComment = async (cid: string) => {
    if (!window.confirm("Supprimer ce commentaire (et ses réponses) ?")) return;
    await supabase.from("comments").delete().eq("parent_comment_id", cid);
    const { error } = await supabase.from("comments").delete().eq("id", cid);
    if (error) setFormError(error.message);
    loadComments();
  };

  const toggleResolved = async (c: CommentRow) => {
    const { error } = await supabase
      .from("comments")
      .update({ resolved: !c.resolved })
      .eq("id", c.id);
    if (error) setFormError(error.message);
    loadComments();
  };

  const setTrackStatus = async (value: string) => {
    if (!track) return;
    setTrack({ ...track, status: value });
    const { error } = await supabase.from("tracks").update({ status: value }).eq("id", id);
    if (error) setFormError(error.message);
  };

  const [titleDraft, setTitleDraft] = useState("");
  const [renaming, setRenaming] = useState(false);
  const [applyToAllVersions, setApplyToAllVersions] = useState(true);

  const startRename = () => {
    if (!track) return;
    setTitleDraft(track.title);
    setRenaming(true);
  };

  const saveTitle = async () => {
    if (!track || !titleDraft.trim() || titleDraft.trim() === track.title) {
      setRenaming(false);
      return;
    }
    const newTitle = titleDraft.trim();
    const oldTitle = track.title;
    setTrack({ ...track, title: newTitle });
    setRenaming(false);
    let error: { message: string } | null = null;
    if (applyToAllVersions) {
      // Toutes les versions portant l'ancien titre suivent le renommage
      const res = await supabase
        .from("tracks")
        .update({ title: newTitle })
        .eq("title", oldTitle);
      error = res.error;
    } else {
      const res = await supabase
        .from("tracks")
        .update({ title: newTitle })
        .eq("id", id);
      error = res.error;
    }
    if (error) setFormError(error.message);
  };

  const persistStructure = async (sections: TrackSection[]) => {
    if (!track || savingStructure) return false;
    setSavingStructure(true);
    setStructureError(null);
    const { error } = await supabase
      .from("tracks")
      .update({ structure: sections })
      .eq("id", id);
    setSavingStructure(false);
    if (error) {
      setStructureError(error.message);
      return false;
    }
    setTrack((current) => current ? { ...current, structure: sections } : current);
    setEditingSectionIndex(null);
    return true;
  };

  const saveStructureSection = async () => {
    const label = sectionLabel.trim();
    const startBar = Number(sectionStartBar);
    const endBar = Number(sectionEndBar);
    if (!label) {
      setStructureError("Donne un nom à cette section.");
      return;
    }
    if (
      !Number.isInteger(startBar) ||
      !Number.isInteger(endBar) ||
      startBar < 1 ||
      endBar < startBar
    ) {
      setStructureError("Les mesures doivent être des entiers positifs et la fin après le début.");
      return;
    }
    const sections = withSectionColors(track?.structure ?? []);
    const color =
      editingSectionIndex === null && !customSectionColor
        ? sectionColorForRange(sections, startBar)
        : sectionColor;
    const section = { label, startBar, endBar, color };
    if (editingSectionIndex !== null && sections[editingSectionIndex]) {
      sections[editingSectionIndex] = section;
    } else {
      sections.push(section);
    }
    sections.sort((a, b) => a.startBar - b.startBar);
    if (await persistStructure(sections)) {
      setSectionLabel("");
      setSectionStartBar("1");
      setSectionEndBar("8");
      setSectionColor(sectionColorForRange(sections, 1));
      setCustomSectionColor(false);
    }
  };

  const editStructureSection = (index: number) => {
    const section = withSectionColors(track?.structure ?? [])[index];
    if (!section) return;
    setSectionLabel(section.label);
    setSectionStartBar(String(section.startBar));
    setSectionEndBar(String(section.endBar));
    setSectionColor(section.color ?? SECTION_COLORS[0]);
    setCustomSectionColor(true);
    setEditingSectionIndex(index);
    setStructureError(null);
  };

  const removeStructureSection = async (index: number) => {
    const sections = (track?.structure ?? []).filter((_, i) => i !== index);
    await persistStructure(sections);
  };

  const anchorNow = () => {
    const ws = wsRef.current;
    if (!ws || !ws.getDuration()) return;
    setDraftTime(fmt(ws.getCurrentTime()));
    setReplyTo(null);
    setTimeout(() => textareaRef.current?.focus(), 0);
  };

  const newMixProject = async () => {
    const me = loadIdentity();
    const name = `Mix ${new Date().toISOString().substring(0, 16).replace("T", " ")}`;
    const { data, error } = await supabase
      .from("mix_projects")
      .insert({ track_id: id, name, author_id: me || null })
      .select("id")
      .single();
    if (!error && data) router.push(`/mix/${data.id}`);
  };

  const saveMeta = async () => {
    if (!track) return;
    const bpm = tempoDraft.trim() ? Number(tempoDraft) : null;
    const offset = Number(offsetDraft) || 0;
    const bpb = Number(bpbDraft) || 4;
    if (!Number.isFinite(offset) || offset < 0) {
      setFormError("Départ invalide.");
      return;
    }
    if (bpm !== null && (!Number.isFinite(bpm) || bpm <= 0)) {
      setFormError("Tempo invalide.");
      return;
    }
    const key = keyDraft.trim() || null;
    const capoRaw = capoDraft.trim();
    const capo = capoRaw ? Number(capoRaw) : null;
    const tags = tagsDraft
      .split(",")
      .map((t) => t.trim())
      .filter(Boolean);
    const next = {
      ...track,
      tempo_bpm: bpm,
      offset_sec: offset,
      beats_per_bar: bpb,
      key_signature: key,
      capo,
      tags,
    };
    setTrack(next);
    metaRef.current = { bpm: bpm ?? 0, offset, bpb };
    setAxisMode(bpm ? "measure" : "sec");
    const { error } = await supabase
      .from("tracks")
      .update({
        tempo_bpm: bpm,
        offset_sec: offset,
        beats_per_bar: bpb,
        key_signature: key,
        capo,
        tags,
      })
      .eq("id", id);
    if (error) setFormError(error.message);
  };

  const autoDetect = async () => {
    if (!audioUrl || detecting) return;
    setDetecting(true);
    setFormError(null);
    const bpm = await detectTempo(audioUrl);
    setDetecting(false);
    if (bpm === null) {
      setFormError("Tempo non détecté (audio trop court ou silencieux ?).");
      return;
    }
    setTempoDraft(String(bpm));
    const offset = Number(offsetDraft) || 0;
    const bpb = Number(bpbDraft) || 4;
    if (!Number.isFinite(offset) || offset < 0) {
      setFormError("Départ invalide.");
      setDetecting(false);
      return;
    }
    setTrack((t) => (t ? { ...t, tempo_bpm: bpm } : t));
    metaRef.current = { bpm, offset, bpb };
    setAxisMode("measure");
    await supabase
      .from("tracks")
      .update({ tempo_bpm: bpm, offset_sec: offset, beats_per_bar: bpb })
      .eq("id", id);
  };

  // -------------------------------------------------------------------------
  // Dérivés : filtres + tri des commentaires racines
  // -------------------------------------------------------------------------
  let roots = comments.filter((c) => !c.parent_comment_id);
  if (filter === "mine") roots = roots.filter((c) => c.author_id === identity);
  if (filter === "forme") {
    const myMember = members.find((m) => m.id === identity);
    roots = roots.filter((c) =>
      myMember ? c.recipients?.some((r) => r.member?.name === myMember.name) : false
    );
  }
  if (filter === "unresolved") roots = roots.filter((c) => !c.resolved);
  if (sortMode === "time")
    roots = [...roots].sort((a, b) => {
      const ta = a.timestamp ? tsToSec(a.timestamp) : Infinity;
      const tb = b.timestamp ? tsToSec(b.timestamp) : Infinity;
      return ta - tb || a.created_at.localeCompare(b.created_at);
    });

  const repliesOf = (cid: string) =>
    comments.filter((c) => c.parent_comment_id === cid);

  if (!track)
    return (
      <main className="max-w-3xl mx-auto p-8">
        <div className="h-6 w-40 animate-pulse rounded bg-zinc-200 dark:bg-zinc-800" />
      </main>
    );

  // -------------------------------------------------------------------------
  // Rendu
  // -------------------------------------------------------------------------
  return (
    <main className="max-w-3xl mx-auto p-8 space-y-6">
      <Link href="/" className="text-blue-600 text-sm">
        ← Retour
      </Link>
      <div className="flex items-center gap-3 flex-wrap">
        {renaming ? (
          <div className="flex items-center gap-2 flex-wrap">
            <input
              value={titleDraft}
              onChange={(e) => setTitleDraft(e.target.value)}
              onKeyDown={(e) => {
                if (e.key === "Enter") saveTitle();
                if (e.key === "Escape") setRenaming(false);
              }}
              autoFocus
              className="rounded border px-2 py-1 text-xl font-bold dark:bg-zinc-900 dark:border-zinc-700"
            />
            <label className="flex items-center gap-1 text-xs text-zinc-500">
              <input
                type="checkbox"
                checked={applyToAllVersions}
                onChange={(e) => setApplyToAllVersions(e.target.checked)}
              />
              toutes les versions de « {track.title} »
            </label>
            <button
              onClick={saveTitle}
              className="rounded bg-blue-600 px-3 py-1 text-sm text-white"
            >
              OK
            </button>
            <button
              onClick={() => setRenaming(false)}
              className="rounded border px-3 py-1 text-sm dark:border-zinc-700"
            >
              Annuler
            </button>
          </div>
        ) : (
          <h1 className="text-2xl font-bold">{track.title}</h1>
        )}
        {!renaming && (
          <button
            onClick={startRename}
            title="Renommer le morceau"
            className="rounded border px-2 py-1 text-xs dark:border-zinc-700"
          >
            ✏️ Renommer
          </button>
        )}
        <select
          value={track.status ?? "draft"}
          onChange={(e) => setTrackStatus(e.target.value)}
          className="rounded border px-2 py-1 text-xs bg-white dark:bg-zinc-900 dark:border-zinc-700"
          title="Statut du morceau"
        >
          {TRACK_STATUSES.map((s) => (
            <option key={s.value} value={s.value}>
              {s.label}
            </option>
          ))}
        </select>
      </div>
      <p className="text-zinc-500">
        Enregistré le {frDate(track.recording_date)}
        {track.version_label ? ` · ${track.version_label}` : ""}
      </p>

      {/* Partitions liées à ce morceau */}
      <section className="rounded-lg border p-3 space-y-2 dark:border-zinc-800">
        <div className="flex items-center gap-2">
          <h2 className="text-sm font-semibold">📄 {t("partitions.title")}</h2>
          <Link
            href={`/partitions?track=${id}`}
            className="ml-auto text-xs text-blue-600 hover:underline"
          >
            {t("partitions.allTracks")} →
          </Link>
        </div>
        {partitions.length === 0 ? (
          <p className="text-xs text-zinc-500">
            <Link href={`/partitions?track=${id}`} className="text-blue-600 hover:underline">
              {t("partitions.titlePh")}
            </Link>
          </p>
        ) : (
          <ul className="space-y-1">
            {partitions.map((p) => (
              <li key={p.id} className="flex items-center gap-2 text-sm">
                <button
                  onClick={async () =>
                    window.open(await partitionSignedUrl(p.file_url), "_blank")
                  }
                  className="text-blue-600 hover:underline"
                >
                  📄 {p.title}
                </button>
                {(p.tags ?? []).map((tag) => (
                  <span
                    key={tag}
                    className="rounded bg-indigo-100 px-1.5 py-0.5 text-xs text-indigo-800 dark:bg-indigo-950 dark:text-indigo-200"
                  >
                    #{tag}
                  </span>
                ))}
              </li>
            ))}
          </ul>
        )}
      </section>

      {/* Métriques musicales : tempo, départ, mesures */}
      <div className="flex flex-wrap items-end gap-2 rounded-lg border p-3 text-sm dark:border-zinc-800">
        <div>
          <label className="block text-xs text-zinc-500" htmlFor="tempo">
            Tempo (BPM)
          </label>
          <input
            id="tempo"
            type="number"
            min="30"
            max="300"
            step="0.1"
            value={tempoDraft}
            onChange={(e) => setTempoDraft(e.target.value)}
            placeholder="ex. 120"
            className="mt-1 w-24 rounded border p-1.5 dark:bg-zinc-900 dark:border-zinc-700"
          />
        </div>
        <div>
          <label className="block text-xs text-zinc-500" htmlFor="offset">
            Départ (s)
          </label>
          <input
            id="offset"
            type="number"
            min="0"
            step="0.01"
            value={offsetDraft}
            onChange={(e) => setOffsetDraft(e.target.value)}
            className="mt-1 w-20 rounded border p-1.5 dark:bg-zinc-900 dark:border-zinc-700"
          />
        </div>
        <div>
          <label className="block text-xs text-zinc-500" htmlFor="bpb">
            Temps / mesure
          </label>
          <select
            id="bpb"
            value={bpbDraft}
            onChange={(e) => setBpbDraft(e.target.value)}
            className="mt-1 rounded border p-1.5 bg-white dark:bg-zinc-900 dark:border-zinc-700"
          >
            {[2, 3, 4, 5, 6, 7, 8].map((n) => (
              <option key={n} value={n}>
                {n}/4
              </option>
            ))}
          </select>
        </div>
        <div>
          <label className="block text-xs text-zinc-500" htmlFor="key">
            Tonalité
          </label>
          <input
            id="key"
            value={keyDraft}
            onChange={(e) => setKeyDraft(e.target.value)}
            placeholder="ex. Mi mineur"
            className="mt-1 w-32 rounded border p-1.5 dark:bg-zinc-900 dark:border-zinc-700"
          />
        </div>
        <div>
          <label className="block text-xs text-zinc-500" htmlFor="capo">
            Capo
          </label>
          <input
            id="capo"
            type="number"
            min="0"
            max="12"
            value={capoDraft}
            onChange={(e) => setCapoDraft(e.target.value)}
            className="mt-1 w-20 rounded border p-1.5 dark:bg-zinc-900 dark:border-zinc-700"
          />
        </div>
        <div className="min-w-40 flex-1">
          <label className="block text-xs text-zinc-500" htmlFor="tags">
            Tags (séparés par des virgules)
          </label>
          <input
            id="tags"
            value={tagsDraft}
            onChange={(e) => setTagsDraft(e.target.value)}
            placeholder="ex. énergique, reprise"
            className="mt-1 w-full rounded border p-1.5 dark:bg-zinc-900 dark:border-zinc-700"
          />
        </div>
        <button
          onClick={saveMeta}
          className="rounded border px-3 py-1.5 dark:border-zinc-700"
        >
          Enregistrer
        </button>
        <button
          onClick={autoDetect}
          disabled={detecting || !audioUrl}
          className="rounded bg-indigo-100 px-3 py-1.5 text-indigo-900 disabled:opacity-50 dark:bg-indigo-950 dark:text-indigo-200"
        >
          {detecting ? "Analyse…" : "🔍 Détecter le tempo"}
        </button>
        {track.tempo_bpm ? (
          <span className="text-xs text-zinc-500">
            axe :{" "}
            <button
              onClick={() => setAxisMode(axisMode === "sec" ? "measure" : "sec")}
              className="rounded border px-2 py-1 font-medium text-blue-600 dark:border-zinc-700"
            >
              {axisMode === "sec" ? "secondes" : "mesures"}{" "}
              {axisMode === "measure" ? `(M1 = ${fmt(0 + (track.offset_sec ?? 0))})` : "→"}
            </button>
          </span>
        ) : (
          <span className="text-xs text-zinc-400">
            renseigne un tempo pour afficher l&apos;axe en mesures
          </span>
        )}
      </div>

      {track.tempo_bpm ? (
        <section className="space-y-3 rounded-lg border p-3 dark:border-zinc-800">
          <div>
            <h2 className="text-sm font-semibold">Structure du morceau</h2>
            <p className="text-xs text-zinc-500">
              Définis les sections par plage de mesures ; elles seront repérées sur la piste.
            </p>
          </div>
          <div className="flex flex-wrap items-end gap-2 text-sm">
            <div className="min-w-36 flex-1">
              <label className="block text-xs text-zinc-500" htmlFor="section-label">
                Section
              </label>
              <input
                id="section-label"
                value={sectionLabel}
                onChange={(e) => setSectionLabel(e.target.value)}
                placeholder="Intro, couplet, refrain…"
                className="mt-1 w-full rounded border p-1.5 dark:bg-zinc-900 dark:border-zinc-700"
              />
            </div>
            <div>
              <label className="block text-xs text-zinc-500" htmlFor="section-start">
                Mesure début
              </label>
              <input
                id="section-start"
                type="number"
                min="1"
                step="1"
                value={sectionStartBar}
                onChange={(e) => {
                  setSectionStartBar(e.target.value);
                  if (!customSectionColor) {
                    setSectionColor(
                      sectionColorForRange(
                        track.structure ?? [],
                        Number(e.target.value) || 1
                      )
                    );
                  }
                }}
                className="mt-1 w-24 rounded border p-1.5 dark:bg-zinc-900 dark:border-zinc-700"
              />
            </div>
            <div>
              <label className="block text-xs text-zinc-500" htmlFor="section-end">
                Mesure fin
              </label>
              <input
                id="section-end"
                type="number"
                min="1"
                step="1"
                value={sectionEndBar}
                onChange={(e) => setSectionEndBar(e.target.value)}
                className="mt-1 w-24 rounded border p-1.5 dark:bg-zinc-900 dark:border-zinc-700"
              />
            </div>
            <button
              onClick={saveStructureSection}
              disabled={savingStructure}
              className="rounded bg-indigo-600 px-3 py-1.5 text-white disabled:opacity-50"
            >
              {savingStructure
                ? "Enregistrement…"
                : editingSectionIndex === null
                  ? "Ajouter"
                  : "Enregistrer"}
            </button>
            {editingSectionIndex !== null && (
              <button
                onClick={() => {
                  setEditingSectionIndex(null);
                  setSectionLabel("");
                  setSectionStartBar("1");
                  setSectionEndBar("8");
                  setSectionColor(sectionColorForRange(track.structure ?? [], 1));
                  setCustomSectionColor(false);
                  setStructureError(null);
                }}
                disabled={savingStructure}
                className="rounded border px-3 py-1.5 dark:border-zinc-700"
              >
                Annuler
              </button>
            )}
            <div className="flex items-center gap-2">
              <label className="text-xs text-zinc-500" htmlFor="section-color">
                Couleur
              </label>
              <input
                id="section-color"
                type="color"
                value={sectionColor}
                onChange={(e) => {
                  setSectionColor(e.target.value);
                  setCustomSectionColor(true);
                }}
                className="h-9 w-12 cursor-pointer rounded border bg-white p-1 dark:border-zinc-700 dark:bg-zinc-900"
                aria-label="Couleur de la section"
              />
            </div>
          </div>
          {structureError && (
            <p className="text-sm text-red-600" role="alert">{structureError}</p>
          )}
          {(track.structure ?? []).length > 0 ? (
            <ul className="flex flex-wrap gap-2">
              {withSectionColors(track.structure ?? []).map((section, index) => (
                <li
                  key={`${section.startBar}-${section.endBar}-${section.label}-${index}`}
                  className="flex items-center gap-2 rounded border px-2 py-1 text-xs text-zinc-900 dark:text-zinc-100"
                  style={{
                    backgroundColor: sectionColorToRgba(section.color ?? SECTION_COLORS[0], 0.16),
                    borderColor: sectionColorToRgba(section.color ?? SECTION_COLORS[0], 0.7),
                  }}
                >
                  <span>{section.label} · M{section.startBar}–M{section.endBar}</span>
                  <button
                    onClick={() => editStructureSection(index)}
                    disabled={savingStructure}
                    className="underline"
                  >
                    Modifier
                  </button>
                  <button
                    onClick={() => removeStructureSection(index)}
                    disabled={savingStructure}
                    className="text-red-700 underline dark:text-red-300"
                  >
                    Supprimer
                  </button>
                </li>
              ))}
            </ul>
          ) : (
            <p className="text-xs text-zinc-400">Aucune section définie.</p>
          )}
        </section>
      ) : (
        <p className="text-xs text-zinc-400">
          Renseigne un tempo pour définir la structure en mesures.
        </p>
      )}

      {/* Sélecteur de version (conserve la position de lecture) */}
      {versions.length > 1 && (
        <div className="flex items-center gap-2">
          <label className="text-sm text-zinc-500" htmlFor="version-select">
            Version :
          </label>
          <select
            id="version-select"
            value={id}
            onChange={(e) => switchVersion(e.target.value)}
            className="rounded border px-3 py-1.5 text-sm bg-white dark:bg-zinc-900 dark:border-zinc-700"
          >
            {versions.map((v) => (
              <option key={v.id} value={v.id}>
                {frDate(v.recording_date)}
                {v.version_label ? ` · ${v.version_label}` : ""}
                {v.id === id ? " (actuelle)" : ""}
              </option>
            ))}
          </select>
        </div>
      )}

      {/* Waveform + timeline */}
      <div className="border rounded-lg p-4 overflow-x-auto dark:border-zinc-800">
        {!audioUrl ? (
          <div className="h-[120px] animate-pulse rounded bg-zinc-200 dark:bg-zinc-800" />
        ) : (
          <div ref={containerRef} className="min-w-full" />
        )}
        <p className="text-xs text-zinc-400 mt-2">
          Molette = zoom horizontal · Ctrl + molette = zoom vertical · clic =
          navigation · clic droit = commenter à ce timing · espace = lecture ·
          ←/→ = ±5 s · ordonnées ×{amplitudeZoom.toFixed(2)}
          {zoomPct > 0 && (
            <span className="ml-2 font-mono">zoom {zoomPct} px/s</span>
          )}
        </p>
      </div>

      <div className="flex gap-2 flex-wrap">
        <button
          onClick={() => wsRef.current?.playPause()}
          className="rounded bg-blue-600 px-4 py-2 text-white"
        >
          ▶ / ⏸
        </button>
        <button
          onClick={anchorNow}
          className="rounded bg-indigo-100 px-4 py-2 text-indigo-900 dark:bg-indigo-950 dark:text-indigo-200"
        >
          ＋ commenter à ce moment
        </button>
        <Link
          href={`/edit?base=${id}`}
          className="rounded border px-4 py-2 text-sm hover:bg-zinc-100 dark:border-zinc-700 dark:hover:bg-zinc-800"
        >
          ✂️ Remplacer une section…
        </Link>
        <div className="flex items-center gap-2">
          <details className="relative">
            <summary className="rounded border px-4 py-2 text-sm cursor-pointer hover:bg-zinc-100 dark:border-zinc-700 dark:hover:bg-zinc-800 list-none">
              🎚 {t("mix.projects")} ({mixProjects.length})
            </summary>
            <div className="absolute z-10 mt-1 rounded border bg-white shadow p-2 space-y-1 min-w-56 dark:bg-zinc-900 dark:border-zinc-700">
              {mixProjects.map((p) => (
                <Link
                  key={p.id}
                  href={`/mix/${p.id}`}
                  className="block px-2 py-1 text-sm rounded hover:bg-zinc-100 dark:hover:bg-zinc-800"
                >
                  🎚 {p.name}
                </Link>
              ))}
              <button
                onClick={newMixProject}
                className="block w-full text-left px-2 py-1 text-sm rounded text-blue-600 hover:bg-zinc-100 dark:hover:bg-zinc-800"
              >
                {t("mix.newProject")}
              </button>
            </div>
          </details>
        </div>
      </div>

      {/* Sélection identité (persistée) */}
      <div className="flex items-center gap-2 flex-wrap">
        <span className="text-sm font-medium">Je suis :</span>
        {members.map((m) => (
          <label key={m.id} className="flex items-center gap-1 text-sm">
            <input
              type="radio"
              name="identity"
              checked={identity === m.id}
              onChange={() => pickIdentity(m.id)}
            />
            {m.name}
          </label>
        ))}
      </div>

      {/* Formulaire commentaire */}
      <div className="border rounded-lg p-4 space-y-3 dark:border-zinc-800">
        {replyTo && (
          <p className="text-xs text-zinc-500">
            Réponse à un commentaire —{" "}
            <button className="text-blue-600" onClick={() => setReplyTo(null)}>
              annuler
            </button>
          </p>
        )}
        {draftTime && (
          <p className="text-xs text-zinc-500">
            Ancré à{" "}
            <button className="text-blue-600 underline" onClick={() => seekTo(draftTime)}>
              #{draftTime}
            </button>{" "}
            —{" "}
            <button className="text-red-600" onClick={() => setDraftTime(null)}>
              retirer
            </button>
          </p>
        )}

        <textarea
          ref={textareaRef}
          value={draft}
          onChange={(e) => setDraft(e.target.value)}
          placeholder="Ton commentaire… (tu peux inclure #mm:ss)"
          className="w-full rounded border p-2 dark:bg-zinc-900 dark:border-zinc-700"
        />

        <div className="flex flex-wrap gap-3 text-sm">
          {types.map((t) => (
            <label key={t.id} className="flex items-center gap-1">
              <input
                type="checkbox"
                checked={draftTypes.includes(t.id)}
                onChange={(e) =>
                  setDraftTypes(
                    e.target.checked
                      ? [...draftTypes, t.id]
                      : draftTypes.filter((x) => x !== t.id)
                  )
                }
              />
              {t.name}
            </label>
          ))}
        </div>

        <div className="flex flex-wrap gap-3 text-sm">
          {members.map((m) => (
            <label key={m.id} className="flex items-center gap-1">
              <input
                type="checkbox"
                checked={draftRecipients.includes(m.id)}
                onChange={(e) =>
                  setDraftRecipients(
                    e.target.checked
                      ? [...draftRecipients, m.id]
                      : draftRecipients.filter((x) => x !== m.id)
                  )
                }
              />
              → {m.name}
            </label>
          ))}
        </div>

        {formError && <p className="text-sm text-red-600">{formError}</p>}

        <button
          onClick={post}
          disabled={!identity || !draft.trim() || busy}
          className="rounded bg-blue-600 px-4 py-2 text-white disabled:opacity-50"
        >
          {replyTo ? "Répondre" : "Commenter"}
        </button>
      </div>

      {/* Filtres + tri */}
      <div className="flex flex-wrap items-center gap-2 text-sm">
        <span className="text-zinc-500">Afficher :</span>
        {(
          [
            ["all", "Tous"],
            ["mine", "Mes commentaires"],
            ["forme", "Pour moi"],
            ["unresolved", "Non résolus"],
          ] as [Filter, string][]
        ).map(([value, label]) => (
          <button
            key={value}
            onClick={() => setFilter(value)}
            className={`rounded-full border px-3 py-1 text-xs ${
              filter === value
                ? "border-blue-600 bg-blue-600 text-white"
                : "hover:border-zinc-400 dark:border-zinc-700"
            }`}
          >
            {label}
          </button>
        ))}
        <span className="ml-auto flex gap-2 text-xs">
          <button
            onClick={() => setSortMode("date")}
            className={`rounded border px-2 py-1 ${sortMode === "date" ? "border-blue-600 text-blue-600" : "dark:border-zinc-700"}`}
          >
            Par date
          </button>
          <button
            onClick={() => setSortMode("time")}
            className={`rounded border px-2 py-1 ${sortMode === "time" ? "border-blue-600 text-blue-600" : "dark:border-zinc-700"}`}
          >
            Par position dans le morceau
          </button>
        </span>
      </div>

      {/* Liste des commentaires */}
      <div className="space-y-4">
        {roots.length === 0 && (
          <p className="text-sm text-zinc-500">Aucun commentaire pour ce filtre.</p>
        )}
        {roots.map((c) => (
          <div
            key={c.id}
            className={`border rounded-lg p-4 dark:border-zinc-800 ${c.resolved ? "opacity-60" : ""}`}
          >
            <p className="text-sm text-zinc-500">
              <strong>{c.author?.name ?? "?"}</strong> · {frDateTime(c.created_at)}
              {c.resolved && (
                <span className="ml-2 rounded bg-emerald-100 px-2 py-0.5 text-xs text-emerald-800">
                  résolu ✓
                </span>
              )}
            </p>

            {c.timestamp && (
              <button
                className="mt-1 text-xs text-blue-600 underline"
                onClick={() => seekTo(c.timestamp!)}
              >
                ⏱ #{c.timestamp}
              </button>
            )}

            {editingId === c.id ? (
              <div className="mt-1 space-y-2">
                <textarea
                  value={editText}
                  onChange={(e) => setEditText(e.target.value)}
                  className="w-full rounded border p-2 dark:bg-zinc-900 dark:border-zinc-700"
                />
                <div className="flex gap-2 text-xs">
                  <button
                    onClick={saveEdit}
                    className="rounded bg-blue-600 px-3 py-1 text-white"
                  >
                    Enregistrer
                  </button>
                  <button
                    onClick={() => setEditingId(null)}
                    className="rounded border px-3 py-1 dark:border-zinc-700"
                  >
                    Annuler
                  </button>
                </div>
              </div>
            ) : (
              <p className="mt-1">
                <CommentContent text={c.content} onSeek={seekTo} />
              </p>
            )}

            {c.types?.length > 0 && (
              <div className="mt-2 flex gap-2 flex-wrap">
                {c.types.map((t, i) => (
                  <span key={i} className="rounded bg-zinc-200 dark:bg-zinc-800 px-2 py-0.5 text-xs">
                    {t.type?.name}
                  </span>
                ))}
              </div>
            )}

            {c.recipients?.length > 0 && (
              <div className="mt-1 flex gap-2 flex-wrap">
                {c.recipients.map((r, i) => (
                  <span key={i} className="rounded bg-blue-100 dark:bg-blue-950 px-2 py-0.5 text-xs">
                    → {r.member?.name}
                  </span>
                ))}
              </div>
            )}

            <div className="mt-2 flex gap-3 text-xs">
              <button className="text-blue-600" onClick={() => setReplyTo(c.id)}>
                Répondre
              </button>
              <button className="text-blue-600" onClick={() => toggleResolved(c)}>
                {c.resolved ? "Rouvrir" : "Marquer résolu ✓"}
              </button>
              {c.author_id === identity && (
                <>
                  <button
                    className="text-blue-600"
                    onClick={() => {
                      setEditingId(c.id);
                      setEditText(c.content);
                    }}
                  >
                    Modifier
                  </button>
                  <button className="text-red-600" onClick={() => deleteComment(c.id)}>
                    Supprimer
                  </button>
                </>
              )}
            </div>

            <div className="mt-3 ml-4 space-y-2 border-l-2 pl-3 dark:border-zinc-700">
              {repliesOf(c.id).map((r) => (
                <div key={r.id}>
                  <p className="text-xs text-zinc-500">
                    <strong>{r.author?.name ?? "?"}</strong> · {frDateTime(r.created_at)}
                  </p>
                  <p className="text-sm">
                    <CommentContent text={r.content} onSeek={seekTo} />
                  </p>
                </div>
              ))}
            </div>
          </div>
        ))}
      </div>
    </main>
  );
}
