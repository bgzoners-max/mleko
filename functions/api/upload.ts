declare const process: { env?: Record<string, string | undefined> } | undefined;

export interface MediaBucketPutOptions {
  httpMetadata?: {
    contentType?: string;
    cacheControl?: string;
  };
}

export interface MediaBucket {
  put(
    key: string,
    value: ReadableStream<Uint8Array> | ArrayBuffer | ArrayBufferView | string | Blob | null,
    options?: MediaBucketPutOptions,
  ): Promise<unknown>;
  delete(keys: string | string[]): Promise<void>;
}

export interface UploadEnv {
  MEDIA_BUCKET?: MediaBucket;
  SUPABASE_URL?: string;
  SUPABASE_ANON_KEY?: string;
  R2_PUBLIC_BASE_URL?: string;
  RATE_LIMIT_KV?: {
    get(key: string): Promise<string | null>;
    put(key: string, value: string, opts?: { expirationTtl?: number }): Promise<void>;
  };
}

export interface UploadContext {
  request: Request;
  env: UploadEnv;
}

export interface UploadDependencies {
  fetchImpl?: typeof fetch;
}

interface VerifiedUser {
  id: string;
  is_anonymous?: boolean;
  app_metadata?: {
    provider?: string;
  };
}

export const MAX_UPLOAD_BYTES = 10 * 1024 * 1024; // 10 MB

const R2_PUBLIC_BASE_URL = 'https://cdn.domacimarket.rs';

const ALLOWED_BUCKETS = new Set([
  'profiles',
  'product-images',
  'farm-gallery',
]);

const ALLOWED_MIME_TYPES = new Set([
  'image/jpeg',
  'image/png',
  'image/webp',
]);

const EXACT_ALLOWED_ORIGINS = new Set([
  'https://www.domacimarket.rs',
  'https://domacimarket.rs',
  'https://staging.domacimarket.rs',
  'https://domacimarket.pages.dev',
]);

const UUID_REGEX =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const SAFE_SEGMENT_REGEX = /^[A-Za-z0-9._-]+$/;
const SAFE_PROFILE_FILE_REGEX = /^[A-Za-z0-9_-]+\.(jpg|jpeg|png|webp)$/i;
const SAFE_IMAGE_FILE_REGEX = /^[A-Za-z0-9._-]+\.(jpg|jpeg|png|webp)$/i;

export function isAllowedOrigin(origin: string): boolean {
  const clean = origin.trim().replace(/\/+$/, '');
  if (EXACT_ALLOWED_ORIGINS.has(clean)) {
    return true;
  }
  if (/^https:\/\/[a-z0-9-]+\.domacimarket\.pages\.dev$/i.test(clean)) {
    return true;
  }
  if (/^https?:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/i.test(clean)) {
    return true;
  }
  return false;
}

function buildCorsHeaders(originHeader: string | null): {
  allowed: boolean;
  headers: Record<string, string>;
} {
  const baseHeaders: Record<string, string> = {
    Vary: 'Origin',
    'Access-Control-Allow-Methods': 'POST, DELETE, OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type, Authorization, X-Requested-With',
    'Access-Control-Max-Age': '86400',
  };

  if (!originHeader || originHeader.trim().length === 0) {
    return { allowed: true, headers: baseHeaders };
  }

  const normalized = originHeader.trim().replace(/\/+$/, '');
  if (!isAllowedOrigin(normalized)) {
    return { allowed: false, headers: { Vary: 'Origin' } };
  }

  return {
    allowed: true,
    headers: {
      ...baseHeaders,
      'Access-Control-Allow-Origin': normalized,
    },
  };
}

function jsonResponse(
  data: unknown,
  status = 200,
  corsHeaders: Record<string, string> = {},
): Response {
  return new Response(JSON.stringify(data), {
    status,
    headers: {
      ...corsHeaders,
      'Content-Type': 'application/json',
    },
  });
}

function normalizeMimeType(rawHeader: string | null): string {
  if (!rawHeader) return '';
  return rawHeader.split(';')[0].trim().toLowerCase();
}

export function detectImageMimeFromMagicBytes(
  bytes: Uint8Array,
): 'image/jpeg' | 'image/png' | 'image/webp' | null {
  if (bytes.length < 4) return null;
  // JPEG: FF D8 FF
  if (bytes.length >= 3 && bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff) {
    return 'image/jpeg';
  }
  // PNG: 89 50 4E 47 0D 0A 1A 0A
  if (
    bytes.length >= 8 &&
    bytes[0] === 0x89 &&
    bytes[1] === 0x50 &&
    bytes[2] === 0x4e &&
    bytes[3] === 0x47 &&
    bytes[4] === 0x0d &&
    bytes[5] === 0x0a &&
    bytes[6] === 0x1a &&
    bytes[7] === 0x0a
  ) {
    return 'image/png';
  }
  // WebP: RIFF....WEBP
  if (
    bytes.length >= 12 &&
    bytes[0] === 0x52 &&
    bytes[1] === 0x49 &&
    bytes[2] === 0x46 &&
    bytes[3] === 0x46 &&
    bytes[8] === 0x57 &&
    bytes[9] === 0x45 &&
    bytes[10] === 0x42 &&
    bytes[11] === 0x50
  ) {
    return 'image/webp';
  }
  return null;
}

export function matchesAllowedImageMagicBytes(bytes: Uint8Array): boolean {
  return detectImageMimeFromMagicBytes(bytes) !== null;
}

export function validateAndSanitizeMediaPath(
  rawPath: string | null,
  userId: string,
): { ok: true; cleanPath: string } | { ok: false; status: number; error: string } {
  if (!rawPath || rawPath.trim().length === 0) {
    return { ok: false, status: 400, error: 'Parametar "path" je obavezan.' };
  }

  const trimmed = rawPath.trim();
  if (trimmed.includes('\\') || trimmed.includes('\0')) {
    return { ok: false, status: 400, error: 'Nevažeća putanja.' };
  }

  const withoutLeadingSlash = trimmed.replace(/^\/+/, '');
  if (!withoutLeadingSlash || withoutLeadingSlash.endsWith('/')) {
    return { ok: false, status: 400, error: 'Nevažeća putanja.' };
  }

  const segments = withoutLeadingSlash.split('/');
  for (const seg of segments) {
    if (
      !seg ||
      seg === '.' ||
      seg === '..' ||
      seg.startsWith('.') ||
      seg.includes('..') ||
      !SAFE_SEGMENT_REGEX.test(seg)
    ) {
      return { ok: false, status: 400, error: 'Nevažeća putanja.' };
    }
  }

  const bucket = segments[0];
  if (!ALLOWED_BUCKETS.has(bucket)) {
    return { ok: false, status: 400, error: 'Nedozvoljen storage bucket.' };
  }

  const lastSegment = segments[segments.length - 1];
  if (!SAFE_IMAGE_FILE_REGEX.test(lastSegment)) {
    return {
      ok: false,
      status: 400,
      error: 'Naziv fajla mora imati dozvoljenu ekstenziju slike (.jpg, .jpeg, .png, .webp).',
    };
  }

  const normalizedUserId = userId.toLowerCase();

  if (bucket === 'profiles') {
    if (segments.length === 2) {
      const fileSegment = segments[1];
      if (!SAFE_PROFILE_FILE_REGEX.test(fileSegment)) {
        return { ok: false, status: 400, error: 'Nevažeći naziv profilne slike.' };
      }
      const ownerPrefix = `${normalizedUserId}.`;
      if (!fileSegment.toLowerCase().startsWith(ownerPrefix)) {
        return {
          ok: false,
          status: 403,
          error: 'Nemate dozvolu za izmenu tuđe profilne slike.',
        };
      }
      return { ok: true, cleanPath: segments.join('/') };
    }

    if (segments.length >= 3) {
      if (segments[1].toLowerCase() !== normalizedUserId) {
        return {
          ok: false,
          status: 403,
          error: 'Nemate dozvolu za pristup ovoj putanji.',
        };
      }
      return { ok: true, cleanPath: segments.join('/') };
    }

    return { ok: false, status: 400, error: 'Nevažeća putanja za profilnu sliku.' };
  }

  // product-images i farm-gallery zahtevaju format <bucket>/<userId>/<file...>
  if (segments.length < 3) {
    return { ok: false, status: 400, error: 'Putanja mora sadržati korisnički direktorijum i naziv fajla.' };
  }

  if (segments[1].toLowerCase() !== normalizedUserId) {
    return {
      ok: false,
      status: 403,
      error: 'Nemate dozvolu za upis ili brisanje tuđih fajlova.',
    };
  }

  return { ok: true, cleanPath: segments.join('/') };
}

function resolveSupabaseConfig(env: UploadEnv): {
  supabaseUrl?: string;
  supabaseAnonKey?: string;
} {
  const procEnv = typeof process !== 'undefined' ? process?.env : undefined;
  const supabaseUrl =
    env.SUPABASE_URL || procEnv?.SUPABASE_URL || procEnv?.NEXT_PUBLIC_SUPABASE_URL;
  const supabaseAnonKey =
    env.SUPABASE_ANON_KEY ||
    procEnv?.SUPABASE_ANON_KEY ||
    procEnv?.NEXT_PUBLIC_SUPABASE_ANON_KEY;
  return { supabaseUrl, supabaseAnonKey };
}

async function authenticateRequest(
  request: Request,
  env: UploadEnv,
  fetchImpl: typeof fetch,
): Promise<
  | { ok: true; user: VerifiedUser }
  | { ok: false; status: number; error: string }
> {
  const authHeader = request.headers.get('Authorization');
  if (!authHeader || !/^Bearer\s+/i.test(authHeader)) {
    return {
      ok: false,
      status: 401,
      error: 'Nedostaje Authorization Bearer token.',
    };
  }

  const token = authHeader.replace(/^Bearer\s+/i, '').trim();
  if (!token) {
    return {
      ok: false,
      status: 401,
      error: 'Nevažeći Authorization Bearer token.',
    };
  }

  const { supabaseUrl, supabaseAnonKey } = resolveSupabaseConfig(env);
  if (!supabaseUrl || !supabaseAnonKey) {
    return {
      ok: false,
      status: 500,
      error: 'Supabase autentifikacija nije konfigurisana na serveru.',
    };
  }

  const baseUrl = supabaseUrl.replace(/\/+$/, '');
  const authRes = await fetchImpl(`${baseUrl}/auth/v1/user`, {
    method: 'GET',
    headers: {
      Authorization: `Bearer ${token}`,
      apikey: supabaseAnonKey,
    },
  });

  if (!authRes.ok) {
    return {
      ok: false,
      status: 401,
      error: 'Sesija je istekla ili token nije validan.',
    };
  }

  const user = (await authRes.json()) as VerifiedUser | null;
  if (!user || typeof user.id !== 'string' || !UUID_REGEX.test(user.id)) {
    return {
      ok: false,
      status: 401,
      error: 'Nevažeći korisnički identitet.',
    };
  }

  if (
    user.is_anonymous === true ||
    user.app_metadata?.provider === 'anonymous'
  ) {
    return {
      ok: false,
      status: 403,
      error: 'Gost nalozi nemaju dozvolu za otpremanje ili brisanje fajlova.',
    };
  }

  return { ok: true, user };
}

async function readBodyWithinLimit(
  body: ReadableStream<Uint8Array>,
  maxBytes: number,
): Promise<
  | { ok: true; bytes: Uint8Array }
  | { ok: false; status: number; error: string }
> {
  const reader = body.getReader();
  const chunks: Uint8Array[] = [];
  let totalBytes = 0;

  while (true) {
    const { done, value } = await reader.read();
    if (done) break;
    if (!value || value.byteLength === 0) continue;

    totalBytes += value.byteLength;
    if (totalBytes > maxBytes) {
      try {
        await reader.cancel();
      } catch {
        // Ignoriši grešku pri prekidu strima
      }
      return {
        ok: false,
        status: 413,
        error: 'Fajl premašuje maksimalnu dozvoljenu veličinu (10 MB).',
      };
    }
    chunks.push(value);
  }

  if (totalBytes === 0) {
    return {
      ok: false,
      status: 400,
      error: 'Telo zahteva ne sme biti prazno.',
    };
  }

  const combined = new Uint8Array(totalBytes);
  let offset = 0;
  for (const chunk of chunks) {
    combined.set(chunk, offset);
    offset += chunk.byteLength;
  }

  return { ok: true, bytes: combined };
}

// --- Rate limiting (KV-backed sa in-memory fallback) -------------------------
// Cloudflare Pages Functions nemaju globalno stanje bez KV/Durable Objects.
// Kada je RATE_LIMIT_KV konfigurisan, ograničenje je globalno preko svih
// izolata. Inače se koristi per-isolate in-memory mapa kao fallback.
const UPLOAD_RATE_LIMIT = { maxRequests: 20, windowMs: 5 * 60 * 1000 };
const DELETE_RATE_LIMIT = { maxRequests: 60, windowMs: 5 * 60 * 1000 };
const uploadAttempts = new Map<string, number[]>(); // userId -> timestamp[] (fallback)

function rateLimitKey(kind: 'upload' | 'delete', userId: string): string {
  return `rate_limit:${kind}:${userId}`;
}

async function getStoredAttempts(
  env: UploadEnv,
  key: string,
): Promise<number[]> {
  if (env.RATE_LIMIT_KV) {
    try {
      const raw = await env.RATE_LIMIT_KV.get(key);
      if (raw) {
        const parsed = JSON.parse(raw) as number[];
        return Array.isArray(parsed) ? parsed : [];
      }
    } catch {
      // KV greška — padamo na in-memory fallback ispod
    }
  }
  return uploadAttempts.get(key) ?? [];
}

async function storeAttempts(
  env: UploadEnv,
  key: string,
  attempts: number[],
  windowMs: number,
): Promise<void> {
  if (env.RATE_LIMIT_KV) {
    try {
      const ttlSeconds = Math.ceil(windowMs / 1000);
      await env.RATE_LIMIT_KV.put(key, JSON.stringify(attempts), {
        expirationTtl: ttlSeconds,
      });
      return;
    } catch {
      // KV greška — zapažamo u in-memory kao fallback
    }
  }
  uploadAttempts.set(key, attempts);
  // Povremeno čišćenje mape da ne raste neograničeno sa isteklim unosima.
  if (uploadAttempts.size > 1000) {
    const now = Date.now();
    const windowStart = now - windowMs;
    for (const [k, stamps] of uploadAttempts) {
      if (!stamps.some((t) => t > windowStart)) {
        uploadAttempts.delete(k);
      }
    }
  }
}

async function checkRateLimit(
  env: UploadEnv,
  kind: 'upload' | 'delete',
  userId: string,
): Promise<boolean> {
  const now = Date.now();
  const cfg = kind === 'upload' ? UPLOAD_RATE_LIMIT : DELETE_RATE_LIMIT;
  const windowStart = now - cfg.windowMs;
  const key = rateLimitKey(kind, userId);

  const attempts = (await getStoredAttempts(env, key)).filter(
    (t) => t > windowStart,
  );

  if (attempts.length >= cfg.maxRequests) {
    await storeAttempts(env, key, attempts, cfg.windowMs);
    return false;
  }

  attempts.push(now);
  await storeAttempts(env, key, attempts, cfg.windowMs);
  return true;
}

export async function handleUploadRequest(
  request: Request,
  env: UploadEnv,
  deps: UploadDependencies = {},
): Promise<Response> {
  const fetchImpl = deps.fetchImpl ?? fetch;
  const cors = buildCorsHeaders(request.headers.get('Origin'));

  if (!cors.allowed) {
    return jsonResponse(
      { error: 'Origin nije dozvoljen.' },
      403,
      cors.headers,
    );
  }

  if (request.method === 'OPTIONS') {
    return new Response(null, {
      status: 204,
      headers: cors.headers,
    });
  }

  if (request.method !== 'POST' && request.method !== 'DELETE') {
    return jsonResponse(
      { error: 'Metoda nije podržana.' },
      405,
      cors.headers,
    );
  }

  try {
    const authResult = await authenticateRequest(request, env, fetchImpl);
    if (!authResult.ok) {
      return jsonResponse(
        { error: authResult.error },
        authResult.status,
        cors.headers,
      );
    }

    // Rate limit za POST (upis) i DELETE (brisanje) — KV-globalno,
    // per-isolate in-memory kao fallback. DELETE ima dozvoljenu veći prag.
    if (request.method === 'POST') {
      if (!(await checkRateLimit(env, 'upload', authResult.user.id))) {
        return jsonResponse(
          {
            error:
              'Previše otpremanja u kratkom periodu. Pokušajte ponovo za nekoliko minuta.',
          },
          429,
          cors.headers,
        );
      }
    } else if (request.method === 'DELETE') {
      if (!(await checkRateLimit(env, 'delete', authResult.user.id))) {
        return jsonResponse(
          {
            error:
              'Previše brisanja u kratkom periodu. Pokušajte ponovo za nekoliko minuta.',
          },
          429,
          cors.headers,
        );
      }
    }

    const url = new URL(request.url);
    const pathCheck = validateAndSanitizeMediaPath(
      url.searchParams.get('path'),
      authResult.user.id,
    );
    if (!pathCheck.ok) {
      return jsonResponse(
        { error: pathCheck.error },
        pathCheck.status,
        cors.headers,
      );
    }

    if (!env.MEDIA_BUCKET) {
      return jsonResponse(
        {
          error:
            request.method === 'POST'
              ? 'R2 binding MEDIA_BUCKET nije konfigurisan na Cloudflare Pages.'
              : 'R2 binding MEDIA_BUCKET nije konfigurisan.',
        },
        500,
        cors.headers,
      );
    }

    const cleanPath = pathCheck.cleanPath;

    if (request.method === 'DELETE') {
      const bucketName = cleanPath.split('/')[0];
      const isAlreadyThumb = /_400\.(jpg|jpeg|png|webp)$/i.test(cleanPath);
      const keysToDelete =
        bucketName !== 'profiles' && !isAlreadyThumb
          ? [cleanPath, deriveThumbKey(cleanPath)]
          : cleanPath;
      await env.MEDIA_BUCKET.delete(keysToDelete);
      return jsonResponse(
        {
          success: true,
          deletedPath: cleanPath,
        },
        200,
        cors.headers,
      );
    }

    // POST validation: Content-Type, Content-Length, bounded body read, image magic bytes
    const contentType = normalizeMimeType(request.headers.get('Content-Type'));
    const contentLengthHeader = request.headers.get('Content-Length');
    if (contentLengthHeader !== null) {
      const parsedLength = Number(contentLengthHeader);
      if (!Number.isFinite(parsedLength) || parsedLength < 0) {
        return jsonResponse(
          { error: 'Nevažeća vrednost zaglavlja Content-Length.' },
          400,
          cors.headers,
        );
      }
      if (parsedLength > MAX_UPLOAD_BYTES) {
        return jsonResponse(
          { error: 'Zahtev premašuje maksimalnu dozvoljenu veličinu (10 MB).' },
          413,
          cors.headers,
        );
      }
    }

    // Novi klijenti šalju original + thumbnail varijantu (400px za grid) u
    // jednom multipart/form-data zahtevu: polje `file` (original, upisuje se
    // pod traženom `?path=` putanjom) i opciono polje `thumb` (upisuje se pod
    // izvedenom `<stem>_400.<ext>` putanjom — [deriveThumbKey]). Legacy
    // klijenti i dalje šalju obično telo sa jednim fajlom — grana ispod ostaje
    // netaknuta radi potpune retrokompatibilnosti.
    if (contentType.startsWith('multipart/form-data')) {
      return await handleMultipartUpload(
        request,
        env,
        cors,
        authResult.user.id,
        cleanPath,
      );
    }

    if (!ALLOWED_MIME_TYPES.has(contentType)) {
      return jsonResponse(
        {
          error:
            'Nedozvoljen tip fajla. Dozvoljene su samo JPEG, PNG i WebP slike.',
        },
        415,
        cors.headers,
      );
    }

    if (!request.body) {
      return jsonResponse(
        { error: 'Nedostaje telo zahteva (fajl).' },
        400,
        cors.headers,
      );
    }

    const bodyResult = await readBodyWithinLimit(request.body, MAX_UPLOAD_BYTES);
    if (!bodyResult.ok) {
      return jsonResponse(
        { error: bodyResult.error },
        bodyResult.status,
        cors.headers,
      );
    }

    const detectedMime = detectImageMimeFromMagicBytes(bodyResult.bytes);
    if (!detectedMime) {
      return jsonResponse(
        { error: 'Sadržaj fajla ne odgovara validnoj JPEG, PNG ili WebP slici.' },
        415,
        cors.headers,
      );
    }

    if (detectedMime !== contentType) {
      return jsonResponse(
        {
          error:
              'Zaglavlje Content-Type ne odgovara stvarnom formatu slike (magic bytes).',
        },
        415,
        cors.headers,
      );
    }

    await env.MEDIA_BUCKET.put(cleanPath, bodyResult.bytes.buffer as ArrayBuffer, {
      httpMetadata: {
        contentType: detectedMime,
        cacheControl: 'public, max-age=31536000, immutable',
      },
    });

    const baseUrl = (env.R2_PUBLIC_BASE_URL?.trim() || R2_PUBLIC_BASE_URL).replace(
      /\/+$/,
      '',
    );
    const publicUrl = `${baseUrl}/${cleanPath}`;

    return jsonResponse(
      {
        success: true,
        path: cleanPath,
        url: publicUrl,
      },
      200,
      cors.headers,
    );
  } catch (error: unknown) {
    console.error('Greška pri obradi zahteva za medije:', error);
    return jsonResponse(
      { error: 'Greška pri obradi fajla na serveru.' },
      500,
      cors.headers,
    );
  }
}

/// Izvodi R2 ključ thumbnail varijante iz već validirane putanje originala:
/// `product-images/u1/abc.jpg` → `product-images/u1/abc_400.jpg`.
/// Preslikana je sa klijentske logike u
/// `lib/services/media/storage_service.dart` (`StorageService.deriveR2ThumbPath`)
/// i `lib/utils/image_url_utils.dart` (`r2ThumbnailUrl`).
export function deriveThumbKey(cleanPath: string): string {
  const lastSlash = cleanPath.lastIndexOf('/');
  const dirPart = lastSlash >= 0 ? cleanPath.slice(0, lastSlash + 1) : '';
  const filePart =
    lastSlash >= 0 ? cleanPath.slice(lastSlash + 1) : cleanPath;
  const dot = filePart.lastIndexOf('.');
  const stem = dot > 0 ? filePart.slice(0, dot) : filePart;
  const ext = dot > 0 ? filePart.slice(dot) : '';
  return `${dirPart}${stem}_400${ext}`;
}

type MultipartReadResult =
  | { ok: true; bytes: Uint8Array; mimeType: string }
  | { ok: false; status: number; error: string };

/** Čita opciono/obavezno slikovno polje iz multipart forme sa istim rigoroznim
 * validacijama kao i legacy single-file tok (magic bytes, limit 10 MB). */
async function readMultipartImage(
  form: FormData,
  fieldName: string,
): Promise<MultipartReadResult | null> {
  const value = form.get(fieldName);
  if (value == null) return null; // polje ne postoji
  if (typeof value === 'string' || !(value instanceof File)) {
    return {
      ok: false,
      status: 400,
      error: `Polje "${fieldName}" mora biti fajl, ne tekstualna vrednost.`,
    };
  }
  if (value.size === 0) {
    return {
      ok: false,
      status: 400,
      error: `Fajl u polju "${fieldName}" je prazan.`,
    };
  }
  if (value.size > MAX_UPLOAD_BYTES) {
    return {
      ok: false,
      status: 413,
      error: 'Fajl premašuje maksimalnu dozvoljenu veličinu (10 MB).',
    };
  }
  const bytes = new Uint8Array(await value.arrayBuffer());
  const magic = detectImageMimeFromMagicBytes(bytes);
  if (!magic) {
    return {
      ok: false,
      status: 415,
      error: `Sadržaj fajla "${fieldName}" nije validna JPEG, PNG ili WebP slika.`,
    };
  }
  const declared = normalizeMimeType(value.type);
  if (declared && declared !== magic) {
    return {
      ok: false,
      status: 415,
      error: `Deklarisan tip fajla "${fieldName}" ne odgovara stvarnom formatu (magic bytes).`,
    };
  }
  return { ok: true, bytes, mimeType: magic };
}

/** Obrada multipart uploada: `file` (original) + opciono `thumb` (400px). */
async function handleMultipartUpload(
  request: Request,
  env: UploadEnv,
  cors: { allowed: boolean; headers: Record<string, string> },
  userId: string,
  cleanPath: string,
): Promise<Response> {
  if (!env.MEDIA_BUCKET) {
    return jsonResponse(
      { error: 'R2 binding MEDIA_BUCKET nije konfigurisan na Cloudflare Pages.' },
      500,
      cors.headers,
    );
  }

  const form = await request.formData();

  const main = await readMultipartImage(form, 'file');
  if (main == null) {
    return jsonResponse(
      { error: 'Multipart zahtev mora sadržavati polje "file".' },
      400,
      cors.headers,
    );
  }
  if (!main.ok) {
    return jsonResponse({ error: main.error }, main.status, cors.headers);
  }

  const thumbRaw = await readMultipartImage(form, 'thumb');
  if (thumbRaw != null && !thumbRaw.ok) {
    return jsonResponse({ error: thumbRaw.error }, thumbRaw.status, cors.headers);
  }
  const thumb = thumbRaw != null && thumbRaw.ok ? thumbRaw : null;

  const bucket = cleanPath.split('/')[0];
  let thumbPath: string | null = null;
  if (thumb) {
    if (bucket === 'profiles') {
      // Profilne slike koriste cache-bust `?t=` i male su (512px) — thumb
      // varijanta nema smisla i klijent je nikada ne šalje. Odbijanje štiti
      // posebna vlasnička pravila `profiles` bucket-a od izvedenih imena.
      return jsonResponse(
        { error: 'Thumbnail varijanta nije podržana za profilne slike.' },
        400,
        cors.headers,
      );
    }
    thumbPath = deriveThumbKey(cleanPath);
    const thumbCheck = validateAndSanitizeMediaPath(thumbPath, userId);
    if (!thumbCheck.ok) {
      return jsonResponse(
        { error: thumbCheck.error },
        thumbCheck.status,
        cors.headers,
      );
    }
  }

  // Paralelan upis oba objekta — isti immutable Cache-Control kao originali.
  const httpMetadata = (mimeType: string) => ({
    httpMetadata: {
      contentType: mimeType,
      cacheControl: 'public, max-age=31536000, immutable',
    },
  });

  await Promise.all([
    env.MEDIA_BUCKET.put(cleanPath, main.bytes, httpMetadata(main.mimeType)),
    thumbPath && thumb
      ? env.MEDIA_BUCKET.put(
          thumbPath,
          thumb.bytes,
          httpMetadata(thumb.mimeType),
        )
      : Promise.resolve(),
  ]);

  const baseUrl = (env.R2_PUBLIC_BASE_URL?.trim() || R2_PUBLIC_BASE_URL).replace(
    /\/+$/,
    '',
  );
  const publicUrl = `${baseUrl}/${cleanPath}`;

  return jsonResponse(
    {
      success: true,
      path: cleanPath,
      url: publicUrl,
      // `undefined` se ne serijalizuje u JSON — thumbPath je prisutan samo kad je thumb uploadovan.
      thumbPath: thumbPath ?? undefined,
    },
    200,
    cors.headers,
  );
}

export async function onRequestOptions(context: UploadContext): Promise<Response> {
  return handleUploadRequest(context.request, context.env);
}

export async function onRequestPost(context: UploadContext): Promise<Response> {
  return handleUploadRequest(context.request, context.env);
}

export async function onRequestDelete(context: UploadContext): Promise<Response> {
  return handleUploadRequest(context.request, context.env);
}
