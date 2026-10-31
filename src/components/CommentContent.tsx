"use client";

import { splitTimestamps } from "@/lib/format";

export default function CommentContent({
  text,
  onSeek,
}: {
  text: string;
  onSeek?: (ts: string) => void;
}) {
  return (
    <>
      {splitTimestamps(text).map((part, i) =>
        part.ts ? (
          <button
            key={i}
            className="text-blue-600 underline"
            onClick={() => onSeek?.(part.ts!)}
          >
            {part.text}
          </button>
        ) : (
          <span key={i}>{part.text}</span>
        )
      )}
    </>
  );
}
