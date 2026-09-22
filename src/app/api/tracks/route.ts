// src/app/api/tracks/route.ts
import { supabase } from '@/lib/supabase';
import { NextResponse } from 'next/server';

export async function POST(request: Request) {
  const formData = await request.formData();
  const file = formData.get('file') as File;
  const title = formData.get('title') as string;
  const recordingDate = formData.get('recordingDate') as string;

  const { data: uploadData, error: uploadError } = await supabase.storage
    .from('tracks')
    .upload(`${Date.now()}-${file.name}`, file);

  if (uploadError) {
    return NextResponse.json({ error: uploadError.message }, { status: 500 });
  }

  const { error: dbError } = await supabase.from('tracks').insert({
    title,
    file_url: uploadData.path,
    recording_date: recordingDate,
  });

  if (dbError) {
    return NextResponse.json({ error: dbError.message }, { status: 500 });
  }

  return NextResponse.json({ success: true });
}