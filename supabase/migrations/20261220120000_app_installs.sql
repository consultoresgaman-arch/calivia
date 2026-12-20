/*
# Instalaciones de la app Android

Cada fila es un teléfono con la app instalada: un id que la app genera la
primera vez que se abre (no identifica el teléfono ni a la persona), la versión
que tiene, si vino de Google Play y cuándo se abrió por primera y última vez.
Si la persona inició sesión, se guarda su user_id para saber qué versión usa.

Sirve para contar cuántas personas tienen la app descargada y cuántas siguen
en una versión vieja. Solo la escribe la función app-ping (service_role); nadie
la lee desde la app. Al borrar la cuenta se borran sus filas.
*/

CREATE TABLE IF NOT EXISTS public.app_installs (
  install_id uuid PRIMARY KEY,
  user_id uuid REFERENCES public.profiles(id) ON DELETE CASCADE,
  platform text NOT NULL CHECK (platform IN ('android', 'ios')),
  version_code int NOT NULL CHECK (version_code > 0 AND version_code < 100000),
  version_name text NOT NULL CHECK (char_length(version_name) <= 20),
  from_play_store boolean NOT NULL DEFAULT false,
  first_seen timestamptz NOT NULL DEFAULT now(),
  last_seen timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS app_installs_user_idx ON public.app_installs (user_id);
CREATE INDEX IF NOT EXISTS app_installs_last_seen_idx ON public.app_installs (last_seen DESC);

ALTER TABLE public.app_installs ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.app_installs FROM anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.app_installs TO service_role;
