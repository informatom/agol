import {describe, expect, it} from "vitest"
import {CacheLike, OFFLINE_URL, isCacheable, networkFirst} from "./sw"

const origin = "http://localhost:4000"
const url = (path: string) => new URL(path, origin)

function memoryCache(initial: Record<string, string> = {}) {
  const store = new Map<string, Response>(Object.entries(initial).map(([k, v]) => [k, new Response(v)]))
  const key = (r: Request | string) => (typeof r === "string" ? new URL(r, origin).pathname : new URL(r.url).pathname)
  const cache: CacheLike = {
    async match(r) {
      return store.get(key(r))?.clone()
    },
    async put(r, response) {
      store.set(key(r), response)
    },
  }
  return {cache, store}
}

describe("isCacheable", () => {
  it("handles same-origin GET requests for pages and assets", () => {
    expect(isCacheable(url("/"), origin, "GET")).toBe(true)
    expect(isCacheable(url("/assets/js/app.js"), origin, "GET")).toBe(true)
  })

  it("leaves the LiveView socket, live reload and dev tools alone", () => {
    expect(isCacheable(url("/live/websocket"), origin, "GET")).toBe(false)
    expect(isCacheable(url("/phoenix/live_reload/socket"), origin, "GET")).toBe(false)
    expect(isCacheable(url("/dev/dashboard"), origin, "GET")).toBe(false)
  })

  it("leaves other origins and non-GET requests alone", () => {
    expect(isCacheable(new URL("https://example.com/"), origin, "GET")).toBe(false)
    expect(isCacheable(url("/"), origin, "POST")).toBe(false)
  })
})

describe("networkFirst", () => {
  it("returns the network response and caches it", async () => {
    const {cache, store} = memoryCache()
    const response = await networkFirst(new Request(url("/assets/app.css")), {
      fetch: async () => new Response("fresh"),
      open: async () => cache,
    })
    expect(await response.text()).toBe("fresh")
    expect(await store.get("/assets/app.css")?.text()).toBe("fresh")
  })

  it("prefers the network even when a cached copy exists", async () => {
    const {cache} = memoryCache({"/assets/app.js": "stale"})
    const response = await networkFirst(new Request(url("/assets/app.js")), {
      fetch: async () => new Response("fresh"),
      open: async () => cache,
    })
    expect(await response.text()).toBe("fresh")
  })

  it("does not cache error responses", async () => {
    const {cache, store} = memoryCache()
    await networkFirst(new Request(url("/missing")), {
      fetch: async () => new Response("nope", {status: 404}),
      open: async () => cache,
    })
    expect(store.has("/missing")).toBe(false)
  })

  it("falls back to the cached copy when offline", async () => {
    const {cache} = memoryCache({"/assets/app.js": "cached"})
    const response = await networkFirst(new Request(url("/assets/app.js")), {
      fetch: async () => {
        throw new TypeError("offline")
      },
      open: async () => cache,
    })
    expect(await response.text()).toBe("cached")
  })

  it("never caches pages", async () => {
    const {cache, store} = memoryCache()
    const request = {url: url("/").href, mode: "navigate"} as Request
    await networkFirst(request, {fetch: async () => new Response("page"), open: async () => cache})
    expect(store.size).toBe(0)
  })

  it("shows the offline page for pages, even if an old copy is cached", async () => {
    const {cache} = memoryCache({[OFFLINE_URL]: "offline page", "/": "old page"})
    const request = {url: url("/").href, mode: "navigate"} as Request
    const response = await networkFirst(request, {
      fetch: async () => {
        throw new TypeError("offline")
      },
      open: async () => cache,
    })
    expect(await response.text()).toBe("offline page")
  })

  it("rethrows for assets without cached copy", async () => {
    const {cache} = memoryCache()
    await expect(
      networkFirst(new Request(url("/assets/other.js")), {
        fetch: async () => {
          throw new TypeError("offline")
        },
        open: async () => cache,
      }),
    ).rejects.toThrow("offline")
  })
})
