// qBittorrent WebUI API shim in front of Decypharr, for nzb360 (and other qBittorrent remotes).
// Sonarr/Radarr's SABnzbd clients also go through it, for the delete fix further down.
//
// Decypharr fakes enough of the qBittorrent API for Sonarr/Radarr, but not the polling routes
// that remote apps use: /api/v2/sync/maindata, /api/v2/transfer/info and a few small ones all
// return 404. This fills those in from Decypharr's own torrents/info + categories and passes
// every other request (login, add, pause, delete, ...) straight through.
// Upstream: https://github.com/sirrobot01/decypharr/issues/516. Drop this once that ships.
//
// Node built-ins only, so it runs on the stock node image with no build step.

import http from "node:http";

const UPSTREAM = process.env.UPSTREAM ?? "http://127.0.0.1:8282";
const PORT = Number(process.env.PORT ?? 8283);

// Headers we forward to Decypharr when we call it ourselves (keeps its auth working if enabled).
const authHeaders = (req) => {
  const h = {};
  for (const k of ["cookie", "authorization"]) if (req.headers[k]) h[k] = req.headers[k];
  return h;
};

const getJSON = async (req, path) => {
  const r = await fetch(UPSTREAM + path, { headers: authHeaders(req) });
  if (!r.ok) throw Object.assign(new Error(`${path}: ${r.status}`), { status: r.status });
  return r.json();
};

const send = (res, status, body, type = "application/json") => {
  const data = typeof body === "string" ? body : JSON.stringify(body);
  res.writeHead(status, { "content-type": type, "content-length": Buffer.byteLength(data) });
  res.end(data);
};

const sum = (list, key) => list.reduce((n, t) => n + (Number(t[key]) || 0), 0);

const serverState = (torrents) => ({
  connection_status: "connected",
  dht_nodes: 0,
  dl_info_speed: sum(torrents, "dlspeed"),
  up_info_speed: sum(torrents, "upspeed"),
  dl_info_data: sum(torrents, "downloaded"),
  up_info_data: sum(torrents, "uploaded"),
  alltime_dl: sum(torrents, "downloaded"),
  alltime_ul: sum(torrents, "uploaded"),
  dl_rate_limit: 0,
  up_rate_limit: 0,
  use_alt_speed_limits: false,
  free_space_on_disk: 0,
  queueing: false,
  refresh_interval: 1500,
});

// Fill the fields qBittorrent always sends; apps crash or show blanks without them.
const normalize = (t) => ({
  upspeed: 0, uploaded: 0, num_leechs: 0, num_complete: 0, num_incomplete: 0, priority: 0,
  seq_dl: false, f_l_piece_prio: false, force_start: false, super_seeding: false,
  auto_tmm: false, tags: "", total_size: t.size, completed: t.downloaded ?? 0,
  last_activity: t.completion_on || t.added_on || 0, seen_complete: t.completion_on || 0,
  time_active: 0, seeding_time: 0, availability: -1, ...t,
});

let rid = 0;

const routes = {
  "/api/v2/sync/maindata": async (req) => {
    const [list, categories] = await Promise.all([
      getJSON(req, "/api/v2/torrents/info"),
      getJSON(req, "/api/v2/torrents/categories"),
    ]);
    const torrents = Object.fromEntries(list.map((t) => [t.hash, normalize(t)]));
    // Always a full update: simplest correct answer, and the list is small.
    return {
      rid: ++rid,
      full_update: true,
      torrents,
      categories,
      tags: [],
      trackers: {},
      server_state: serverState(list),
    };
  },
  "/api/v2/transfer/info": async (req) => {
    const s = serverState(await getJSON(req, "/api/v2/torrents/info"));
    delete s.alltime_dl; delete s.alltime_ul; delete s.free_space_on_disk;
    delete s.use_alt_speed_limits; delete s.refresh_interval; delete s.queueing;
    return s;
  },
  "/api/v2/sync/torrentPeers": async () => ({ rid: ++rid, full_update: true, peers: {} }),
  "/api/v2/torrents/trackers": async () => [],
  "/api/v2/transfer/speedLimitsMode": async () => "0",
  "/api/v2/transfer/downloadLimit": async () => "0",
  "/api/v2/transfer/uploadLimit": async () => "0",
  "/api/v2/app/defaultSavePath": async (req) =>
    (await getJSON(req, "/api/v2/app/preferences")).save_path ?? "",
  "/healthz": async () => "ok",
};

// No speed limits or alt-speed in Decypharr: accept the toggles so the app doesn't error.
const noops = new Set([
  "/api/v2/transfer/toggleSpeedLimitsMode",
  "/api/v2/transfer/setDownloadLimit",
  "/api/v2/transfer/setUploadLimit",
]);

const proxy = (req, res) => {
  const url = new URL(req.url, UPSTREAM);
  const headers = { ...req.headers, host: url.host };
  const up = http.request(url, { method: req.method, headers }, (r) => {
    res.writeHead(r.statusCode ?? 502, r.headers);
    r.pipe(res);
  });
  up.on("error", (e) => send(res, 502, `upstream error: ${e.message}`, "text/plain"));
  req.pipe(up);
};

// SABnzbd delete of an id Decypharr no longer has answers 500 "key not found" (v2.7.2), so the
// arr never drops the item from its queue and retries forever. Real SABnzbd says success.
// Upstream: https://github.com/sirrobot01/decypharr/issues/474 (fix PR #500). Drop this once
// that ships.
const isSabDelete = (path, url) =>
  path === "/sabnzbd/api" && url.searchParams.get("name") === "delete";

const sabDelete = async (req, res) => {
  const r = await fetch(UPSTREAM + req.url, { headers: authHeaders(req) });
  const body = await r.text();
  // Only when every id failed as missing: any other failure still reaches the arr.
  const failures = body.split("Failed to delete ").slice(1);
  if (r.status === 500 && failures.length && failures.every((f) => f.includes("key not found"))) {
    return send(res, 200, { status: true });
  }
  res.writeHead(r.status, { "content-type": r.headers.get("content-type") ?? "application/json" });
  res.end(body);
};

http
  .createServer(async (req, res) => {
    const path = req.url.split("?")[0];
    if (req.method === "GET" && isSabDelete(path, new URL(req.url, UPSTREAM))) {
      return sabDelete(req, res).catch((e) => send(res, 502, String(e.message), "text/plain"));
    }
    if (noops.has(path)) return send(res, 200, "", "text/plain");
    const route = routes[path];
    if (!route) return proxy(req, res);
    try {
      const body = await route(req);
      if (typeof body === "string") send(res, 200, body, "text/plain");
      else send(res, 200, body);
    } catch (e) {
      send(res, e.status ?? 502, String(e.message), "text/plain");
    }
  })
  .listen(PORT, () => console.log(`qbit shim on :${PORT} → ${UPSTREAM}`));
