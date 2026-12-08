import { supabase } from './supabase';

export type BreathingKind = 'guided' | 'grounding' | 'micro_pause';

// Menos que esto es abrir y cerrar sin respirar: no cuenta como uso.
const MIN_SECS = 8;

// Registra una sesión de respiración. Nunca lanza: si falla (sin conexión,
// sesión vencida) se pierde el registro, no la experiencia de la persona.
export function logBreathing(
  userId: string | undefined,
  kind: BreathingKind,
  durationSecs: number,
  opts: { pattern?: 'box' | 'calm'; cycles?: number } = {},
) {
  const secs = Math.round(durationSecs);
  if (!userId || secs < MIN_SECS) return;
  supabase
    .from('breathing_sessions')
    .insert({
      user_id: userId,
      kind,
      pattern: opts.pattern ?? null,
      duration_secs: Math.min(secs, 86400),
      cycles: opts.cycles ?? 0,
    })
    .then(() => {}, () => {});
}
