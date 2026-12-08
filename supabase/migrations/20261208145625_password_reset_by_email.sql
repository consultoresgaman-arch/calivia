/*
# Recuperar contraseña también con el correo de recuperación

Antes solo funcionaba escribiendo el nombre de usuario exacto ("Carol Vega"):
quien escribía solo "carol" o su correo no recibía nada, y la app igual
mostraba el mensaje genérico de "si la cuenta existe, te enviamos un correo".

Ahora el identificador puede ser el nombre de usuario (como antes) o el correo
de recuperación, sin importar mayúsculas ni espacios. El nombre exacto tiene
prioridad. Si varias cuentas comparten el mismo correo, se elige la que se
usó más recientemente; el correo incluye el nombre de usuario, así la persona
sabe con cuál entrar.

Las dos funciones siguen siendo solo para service_role (las llaman las Edge
Functions request-password-reset y secure-auth).
*/

CREATE OR REPLACE FUNCTION public.resolve_reset_profile_ids(p_identifier text)
RETURNS TABLE(id uuid, rnk int)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'public', 'extensions'
AS $$
  WITH ident AS (SELECT lower(trim(p_identifier)) AS v),
  by_name AS (
    SELECT p.id FROM public.profiles p, ident
    WHERE lower(trim(p.full_name)) = ident.v
    LIMIT 1
  ),
  by_email AS (
    SELECT p.id,
      row_number() OVER (
        ORDER BY (SELECT max(s.created_at) FROM public.sessions s WHERE s.user_id = p.id) DESC NULLS LAST,
                 p.created_at DESC
      )::int AS rnk
    FROM public.profiles p, ident
    WHERE position('@' IN ident.v) > 0
      AND lower(trim(p.recovery_email)) = ident.v
      AND NOT EXISTS (SELECT 1 FROM by_name)
  )
  SELECT id, 0 FROM by_name
  UNION ALL
  SELECT id, rnk FROM by_email;
$$;

REVOKE ALL ON FUNCTION public.resolve_reset_profile_ids(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.resolve_reset_profile_ids(text) TO service_role;

-- Cambia el tipo de retorno (ahora también devuelve full_name para el correo).
DROP FUNCTION IF EXISTS public.create_password_reset_code(text);

CREATE FUNCTION public.create_password_reset_code(p_name text)
RETURNS TABLE(profile_id uuid, recovery_email text, code text, full_name text)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions'
AS $$
DECLARE
  v_profile public.profiles%ROWTYPE;
  v_code text;
BEGIN
  SELECT * INTO v_profile FROM public.profiles p
    WHERE p.id = (SELECT c.id FROM public.resolve_reset_profile_ids(p_name) c ORDER BY c.rnk LIMIT 1);

  IF NOT FOUND OR v_profile.recovery_email IS NULL OR trim(v_profile.recovery_email) = '' THEN
    RETURN;
  END IF;

  v_code := lpad(((('x' || encode(gen_random_bytes(4), 'hex'))::bit(32)::bigint) % 1000000)::text, 6, '0');

  UPDATE public.password_resets r SET used = true
    WHERE r.profile_id = v_profile.id AND r.used = false;

  INSERT INTO public.password_resets (profile_id, code, expires_at)
  VALUES (v_profile.id, encode(digest(v_code, 'sha256'), 'hex'), now() + interval '15 minutes');

  -- El código en claro solo vuelve a la Edge Function, que lo envía por correo.
  RETURN QUERY SELECT v_profile.id, v_profile.recovery_email, v_code, v_profile.full_name;
END;
$$;

REVOKE ALL ON FUNCTION public.create_password_reset_code(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.create_password_reset_code(text) TO service_role;

CREATE OR REPLACE FUNCTION public.reset_password_with_code(p_name text, p_code text, p_new_password text)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions'
AS $$
DECLARE
  v_profile_id uuid;
  v_reset_id uuid;
BEGIN
  IF p_new_password IS NULL OR length(p_new_password) < 6 THEN
    RETURN false;
  END IF;

  -- Con un correo compartido puede haber varias cuentas candidatas: vale la
  -- que tenga un código vigente que coincida.
  SELECT r.profile_id, r.id INTO v_profile_id, v_reset_id
    FROM public.password_resets r
    WHERE r.profile_id IN (SELECT c.id FROM public.resolve_reset_profile_ids(p_name) c)
      AND r.code = encode(digest(p_code, 'sha256'), 'hex')
      AND r.used = false
      AND r.expires_at > now()
    ORDER BY r.created_at DESC
    LIMIT 1;
  IF v_reset_id IS NULL THEN
    RETURN false;
  END IF;

  UPDATE public.profiles SET password_hash = crypt(p_new_password, gen_salt('bf')) WHERE id = v_profile_id;
  UPDATE public.password_resets SET used = true WHERE profile_id = v_profile_id;
  DELETE FROM public.sessions WHERE user_id = v_profile_id;
  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION public.reset_password_with_code(text, text, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.reset_password_with_code(text, text, text) TO service_role;
