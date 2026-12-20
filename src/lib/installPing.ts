import { App as CapacitorApp } from '@capacitor/app';
import { Capacitor, registerPlugin } from '@capacitor/core';
import { getSessionToken } from './session';

// Avisa al servidor que este teléfono tiene la app y qué versión usa, para saber
// cuántas personas la tienen instalada y cuántas siguen en una versión vieja.
// El id se genera aquí y no identifica el teléfono: al reinstalar, cambia.

interface InstallSourcePlugin {
  getInstaller(): Promise<{ installer: string | null }>;
}
const InstallSource = registerPlugin<InstallSourcePlugin>('InstallSource');

const INSTALL_ID_KEY = 'calivia.install_id';
const LAST_PING_KEY = 'calivia.install_ping';   // "<ms>|<sesión>" del último aviso
const MIN_INTERVAL_MS = 6 * 60 * 60 * 1000;

function installId(): string {
  let id = localStorage.getItem(INSTALL_ID_KEY);
  if (!id) {
    id = crypto.randomUUID();
    localStorage.setItem(INSTALL_ID_KEY, id);
  }
  return id;
}

async function ping(): Promise<void> {
  try {
    const session = getSessionToken() ?? '';
    const [at, lastSession] = (localStorage.getItem(LAST_PING_KEY) ?? '0|').split('|');
    // Una vez cada 6 horas, o antes si cambió la sesión (para unir la instalación a la persona).
    if (Date.now() - Number(at) < MIN_INTERVAL_MS && lastSession === session) return;

    const info = await CapacitorApp.getInfo();
    const versionCode = Number.parseInt(info.build, 10);
    if (!Number.isFinite(versionCode)) return;
    let fromPlayStore = false;
    if (Capacitor.getPlatform() === 'android') {
      const { installer } = await InstallSource.getInstaller().catch(() => ({ installer: null }));
      fromPlayStore = installer === 'com.android.vending';
    }

    const res = await fetch(`${import.meta.env.VITE_SUPABASE_URL}/functions/v1/app-ping`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${import.meta.env.VITE_SUPABASE_ANON_KEY}`,
        'x-session-token': session,
      },
      body: JSON.stringify({
        installId: installId(),
        platform: Capacitor.getPlatform(),
        versionCode,
        versionName: info.version,
        fromPlayStore,
      }),
    });
    if (res.ok) localStorage.setItem(LAST_PING_KEY, `${Date.now()}|${session}`);
  } catch (err) {
    console.error('[Calivia] installPing falló:', err);
  }
}

// Al abrir la app y cada vez que vuelve al frente (así también se registra justo
// después de iniciar sesión, al volver de otra app o desbloquear el teléfono).
export function startInstallPing(): void {
  if (!Capacitor.isNativePlatform()) return;
  void ping();
  void CapacitorApp.addListener('resume', () => { void ping(); });
}

// Para llamar justo después de iniciar sesión.
export function pingAfterLogin(): void {
  if (Capacitor.isNativePlatform()) void ping();
}
