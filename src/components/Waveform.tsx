// \src\components\Waveform.tsx


'use client';
import { useEffect, useRef } from 'react';
import WaveSurfer from 'wavesurfer.js';

interface WaveformProps {
  audioUrl: string;
  onTimeUpdate?: (time: number) => void;
}

export default function Waveform({ audioUrl, onTimeUpdate }: WaveformProps) {
  const waveformRef = useRef<HTMLDivElement>(null);
  const wavesurferRef = useRef<WaveSurfer | null>(null);

  useEffect(() => {
    if (!waveformRef.current) return;

    const wavesurfer = WaveSurfer.create({
      container: waveformRef.current,
      waveColor: '#4F46E5',
      progressColor: '#312E81',
      cursorColor: '#312E81',
      barWidth: 2,
      barRadius: 3,
      cursorWidth: 1,
      height: 100,
      barGap: 2,
    });

    wavesurfer.load(audioUrl);

    wavesurfer.on('audioprocess', () => {
      onTimeUpdate?.(wavesurfer.getCurrentTime());
    });

    // Zoom in/out avec la molette
    wavesurferRef.current = wavesurfer;
    const handleWheel = (e: WheelEvent) => {
      e.preventDefault();
      const zoomFactor = e.deltaY > 0 ? 0.8 : 1.25;
      wavesurfer.zoom(zoomFactor);
    };

    waveformRef.current.addEventListener('wheel', handleWheel, { passive: false });

    return () => {
      wavesurfer.destroy();
      waveformRef.current?.removeEventListener('wheel', handleWheel);
    };
  }, [audioUrl, onTimeUpdate]);

  return <div ref={waveformRef} className="w-full" />;
}