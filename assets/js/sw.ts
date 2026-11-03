// Service worker: makes agol an installable PWA.
//
// The simulation runs on the server, so there is no real offline mode.
// Strategy: network first; the cache is only a fallback when the server can't
// be reached. That way the app never runs stale JS/CSS (important in dev).
// Pages are never cached: offline, a page always gets /offline.html instead of
// an old copy that would just sit there trying to reconnect.
//
// Built by esbuild (profile "sw") to priv/static/sw.js, served at /sw.js.

export const CACHE = "agol-v1"
export const OFFLINE_URL = "/offline.html"
const PRECACHE = [OFFLINE_URL, "/icons/icon.svg", "/manifest.json"]

/** Requests we never touch: other origins, non-GET, LiveView socket, dev tools. */
export function isCacheable(url: URL, origin: string, method: string): boolean {
  if (method !== "GET" || url.origin !== origin) return false
  return !["/live", "/phoenix/live_reload", "/dev/"].some((prefix) => url.pathname.startsWith(prefix))
}

export interface CacheLike {
  match(request: Request | string): Promise<Response | undefined>
  put(request: Request, response: Response): Promise<void>
}

export interface Deps {
  fetch(request: Request): Promise<Response>
  open(): Promise<CacheLike>
}

/** Pages: network, else the offline page. Assets: network, else the cached copy. */
export async function networkFirst(request: Request, deps: Deps): Promise<Response> {
  const cache = await deps.open()
  const page = request.mode === "navigate"
  try {
    const response = await deps.fetch(request)
    if (response.ok && !page) await cache.put(request, response.clone())
    return response
  } catch (error) {
    const fallback = await cache.match(page ? OFFLINE_URL : request)
    if (fallback) return fallback
    throw error
  }
}

// --- Service worker wiring (not covered by unit tests) ---

interface ExtendableEvent extends Event {
  waitUntil(promise: Promise<unknown>): void
}

interface FetchEvent extends ExtendableEvent {
  request: Request
  respondWith(response: Promise<Response>): void
}

interface WorkerScope {
  location: Location
  skipWaiting(): Promise<void>
  clients: {claim(): Promise<void>}
  addEventListener(type: "install" | "activate", listener: (event: ExtendableEvent) => void): void
  addEventListener(type: "fetch", listener: (event: FetchEvent) => void): void
}

// Only register handlers when running as a service worker (not in tests).
const scope = globalThis as unknown as WorkerScope
if (typeof (globalThis as {registration?: unknown}).registration !== "undefined") {
  scope.addEventListener("install", (event) => {
    event.waitUntil(caches.open(CACHE).then((cache) => cache.addAll(PRECACHE)).then(() => scope.skipWaiting()))
  })

  scope.addEventListener("activate", (event) => {
    event.waitUntil(
      caches
        .keys()
        .then((keys) => Promise.all(keys.filter((key) => key !== CACHE).map((key) => caches.delete(key))))
        .then(() => scope.clients.claim()),
    )
  })

  scope.addEventListener("fetch", (event) => {
    const url = new URL(event.request.url)
    if (!isCacheable(url, scope.location.origin, event.request.method)) return
    event.respondWith(networkFirst(event.request, {fetch: (r) => fetch(r), open: () => caches.open(CACHE)}))
  })
}
