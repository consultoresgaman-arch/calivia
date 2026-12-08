/*
# Registro de uso de las respiraciones

Cada fila es una vez que la persona respiró con la app: la respiración guiada
del modal (cuadrada o relajante), el anclaje con vibración o la micro-pausa
que aparece sola. Se guarda al cerrar, con cuánto duró y cuántos ciclos
completó, para saber quién la usa sin depender de que escriba en el chat.

Solo la propia persona inserta y lee sus filas (igual que checkins). No guarda
contenido, solo tipo, patrón y duración.
*/

CREATE TABLE IF NOT EXISTS public.breathing_sessions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  kind text NOT NULL CHECK (kind IN ('guided', 'grounding', 'micro_pause')),
  pattern text CHECK (pattern IN ('box', 'calm')),
  duration_secs int NOT NULL CHECK (duration_secs >= 0 AND duration_secs <= 86400),
  cycles int NOT NULL DEFAULT 0 CHECK (cycles >= 0),
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS breathing_sessions_user_created_idx
  ON public.breathing_sessions (user_id, created_at DESC);

ALTER TABLE public.breathing_sessions ENABLE ROW LEVEL SECURITY;

CREATE POLICY breathing_sessions_insert_own ON public.breathing_sessions
  FOR INSERT TO anon WITH CHECK (user_id = public.current_session_user_id());

CREATE POLICY breathing_sessions_select_own ON public.breathing_sessions
  FOR SELECT TO anon USING (user_id = public.current_session_user_id());

REVOKE ALL ON public.breathing_sessions FROM anon, authenticated;
GRANT SELECT, INSERT ON public.breathing_sessions TO anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.breathing_sessions TO service_role;
