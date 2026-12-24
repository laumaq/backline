// /groups/new — création d'un nouveau groupe (auth requis), pleine page.
"use client";

import { useEffect, useState } from "react";
import { useRouter } from "next/navigation";
import { supabase } from "@/lib/supabase";
import { Splash } from "@/components/Logo";
import { CreateGroupForm } from "@/components/CreateGroupForm";

export default function NewGroupPage() {
  const router = useRouter();
  const [ok, setOk] = useState(false);

  useEffect(() => {
    supabase.auth.getSession().then(({ data }) => {
      if (!data.session) router.replace("/login?next=/groups/new");
      else setOk(true);
    });
  }, [router]);

  if (!ok) return <Splash />;
  return (
    <main className="max-w-3xl mx-auto p-4 sm:p-6 sm:p-10">
      <CreateGroupForm fullPage={false} />
    </main>
  );
}
