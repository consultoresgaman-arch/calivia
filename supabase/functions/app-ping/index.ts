import { createClient } from 'npm:@supabase/supabase-js@2.45.4';
import { resolveSession, checkRateLimit, rateLimitedResponse, clientIp } from '../_shared/security.ts';

// La app la llama al abrirse: registra que ese teléfono tiene la app y qué versión.
// No exige sesión, para contar también a quien instaló y nunca entró; si hay
// sesión, une la instalación a la persona.

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Access-Control-Allow-Headers': 'Content-Type, Authorization, X-Client-Info, Apikey, x-session-token',
};

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/;
const VERSION_RE = /^\d{1,3}(\.\d{1,3}){0,2}$/;

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, 'Content-Type': 'application/json' },
  });
}

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') return new Response(null, { status: 200, headers: corsHeaders });
  if (req.method !== 'POST') return json({ error: 'Método no permitido' }, 405);

  try {
    const { installId, platform, versionCode, versionName, fromPlayStore } = await req.json();
    if (typeof installId !== 'string' || !UUID_RE.test(installId)) return json({ error: 'installId inválido' }, 400);
    if (platform !== 'android' && platform !== 'ios') return json({ error: 'platform inválida' }, 400);
    if (!Number.isInteger(versionCode) || versionCode <= 0 || versionCode >= 100000) {
      return json({ error: 'versionCode inválido' }, 400);
    }
    if (typeof versionName !== 'string' || !VERSION_RE.test(versionName)) return json({ error: 'versionName inválido' }, 400);

    const supabase = createClient(
      Deno.env.get('SUPABASE_URL')!,
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!
    );

    if (!(await checkRateLimit(supabase, `app-ping:${clientIp(req)}`, 30, 3600))) {
      return rateLimitedResponse(corsHeaders);
    }

    const session = await resolveSession(supabase, req);
    const row: Record<string, unknown> = {
      install_id: installId,
      platform,
      version_code: versionCode,
      version_name: versionName,
      from_play_store: fromPlayStore === true,
      last_seen: new Date().toISOString(),
    };
    // Sin sesión no se toca user_id: cerrar sesión no borra a quién pertenece el teléfono.
    if (session) row.user_id = session.userId;

    const { error } = await supabase.from('app_installs').upsert(row, { onConflict: 'install_id' });
    if (error) throw error;
    return json({ ok: true });
  } catch (err) {
    console.error('app-ping failed:', err);
    return json({ error: 'Error interno' }, 500);
  }
});
