export function Skeleton({ className = "" }: { className?: string }) {
  return (
    <div
      aria-hidden
      className={`animate-pulse rounded bg-zinc-200 dark:bg-zinc-800 ${className}`}
    />
  );
}

export function TrackCardSkeleton() {
  return (
    <div className="rounded-lg border bg-white dark:bg-zinc-900 dark:border-zinc-800 shadow-sm p-4 space-y-2">
      <Skeleton className="h-3 w-24" />
      <Skeleton className="h-4 w-40" />
      <Skeleton className="h-8 w-full" />
    </div>
  );
}
