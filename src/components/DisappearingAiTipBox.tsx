import React, { useEffect, useRef, useState } from 'react';
import { Lightbulb, X } from 'lucide-react';

export interface DisappearingAiTipBoxProps {
  title?: string;
  tips: string[];
  durationMs?: number;
  initiallyVisible?: boolean;
  onDismiss?: () => void;
}

/**
 * Midnight Premiere & 24K Gold floating AI Coaching Tip Box (Web/PWA parity).
 * - Animated 6.0-second 24K gold countdown bar
 * - Smooth fade + slide-up exit when timer expires
 * - Tap or swipe up/sideways to dismiss immediately
 * - Collapses into a compact lightbulb recall button
 */
export const DisappearingAiTipBox: React.FC<DisappearingAiTipBoxProps> = ({
  title = 'AI DIRECTOR COACHING',
  tips,
  durationMs = 6000,
  initiallyVisible = true,
  onDismiss,
}) => {
  const [visible, setVisible] = useState<boolean>(
    initiallyVisible && tips.length > 0
  );
  const [progress, setProgress] = useState<number>(100);
  const touchStartY = useRef<number | null>(null);
  const timerRef = useRef<number | null>(null);

  const tipsSignature = tips.join('|');

  useEffect(() => {
    if (tips.length === 0) {
      setVisible(false);
      return;
    }
    if (initiallyVisible) {
      setVisible(true);
    }
  }, [tipsSignature, initiallyVisible, tips.length]);

  useEffect(() => {
    if (!visible) {
      if (timerRef.current !== null) {
        window.cancelAnimationFrame(timerRef.current);
        timerRef.current = null;
      }
      return;
    }

    const startedAt = performance.now();
    setProgress(100);

    const tick = (now: number) => {
      const elapsed = now - startedAt;
      const remainingPct = Math.max(0, 100 - (elapsed / durationMs) * 100);
      setProgress(remainingPct);
      if (remainingPct <= 0) {
        setVisible(false);
        onDismiss?.();
        return;
      }
      timerRef.current = window.requestAnimationFrame(tick);
    };

    timerRef.current = window.requestAnimationFrame(tick);

    return () => {
      if (timerRef.current !== null) {
        window.cancelAnimationFrame(timerRef.current);
        timerRef.current = null;
      }
    };
  }, [visible, durationMs, tipsSignature, onDismiss]);

  if (tips.length === 0) return null;

  const handleDismiss = () => {
    setVisible(false);
    onDismiss?.();
  };

  const handleRecall = () => {
    setProgress(100);
    setVisible(true);
  };

  return (
    <div className="pointer-events-none fixed inset-x-0 top-3 z-50 flex flex-col items-end px-3 sm:px-5">
      {!visible && (
        <button
          type="button"
          onClick={handleRecall}
          aria-label="Show AI Director Coaching Tip"
          className="pointer-events-auto flex h-11 w-11 items-center justify-center rounded-full border border-[#FFD700]/80 bg-[#07090E]/85 text-[#FFD700] shadow-lg backdrop-blur-md transition-transform hover:scale-105 active:scale-95"
        >
          <Lightbulb className="h-5 w-5" />
        </button>
      )}

      <div
        role="status"
        aria-live="polite"
        onClick={handleDismiss}
        onTouchStart={(e) => {
          touchStartY.current = e.touches[0]?.clientY ?? null;
        }}
        onTouchEnd={(e) => {
          const endY = e.changedTouches[0]?.clientY ?? null;
          if (
            touchStartY.current !== null &&
            endY !== null &&
            touchStartY.current - endY > 24
          ) {
            handleDismiss();
          }
          touchStartY.current = null;
        }}
        className={`mx-auto w-full max-w-md cursor-pointer overflow-hidden rounded-2xl border border-[#FFD700]/75 bg-[#07090E]/90 shadow-2xl backdrop-blur-md transition-all duration-300 ${
          visible
            ? 'pointer-events-auto translate-y-0 opacity-100'
            : 'pointer-events-none -translate-y-4 opacity-0'
        }`}
      >
        <div className="px-4 py-3">
          <div className="mb-1.5 flex items-center justify-between gap-2">
            <div className="flex items-center gap-2">
              <Lightbulb className="h-4 w-4 shrink-0 text-[#FFD700]" />
              <span className="font-mono text-[11px] font-black tracking-wider text-[#FFD700]">
                {title.toUpperCase()}
              </span>
            </div>
            <span className="flex items-center gap-1 font-mono text-[9px] font-bold text-slate-400">
              TAP TO HIDE
              <X className="h-3.5 w-3.5" />
            </span>
          </div>
          <ul className="space-y-1">
            {tips.slice(0, 2).map((tip, index) => (
              <li
                key={index}
                className="flex items-start gap-2 text-xs font-semibold leading-snug text-slate-100"
              >
                <span className="mt-1.5 h-1.5 w-1.5 shrink-0 rounded-full bg-[#F5DEB3]" />
                <span>{tip}</span>
              </li>
            ))}
          </ul>
        </div>
        <div className="h-1 w-full bg-slate-800">
          <div
            className="h-full bg-gradient-to-r from-[#F5DEB3] to-[#FFD700]"
            style={{ width: `${progress}%` }}
          />
        </div>
      </div>
    </div>
  );
};
