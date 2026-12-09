/* V2rayMik panel. No auth: this page lives on the LAN behind the router's
 * dst-nat and nothing else. */
let GEN = "";
let ENTRIES = [];
let TESTED = {};
let BUSY = false;
let CONTAINER_NAME = "v2raymik";

/* Remembered per browser. */
const SIZE = () => localStorage.getItem("testSize") || "50";

const $ = (id) => document.getElementById(id);

async function api(path, body, query) {
  const headers = { "X-Requested-With": "XMLHttpRequest" };
  const tok = localStorage.getItem("v2raymikToken") || "";
  if (tok) headers["X-Admin-Token"] = tok;
  const opt = body === undefined ? { headers } : {
    method: "POST",
    headers: { ...headers, "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams(body).toString()
  };
  opt.credentials = "same-origin";
  const res = await fetch("cgi-bin/" + path + (query ? "?" + query : ""), opt);
  const data = await res.json().catch(() => ({}));
  if (res.status === 401) { showToken(); throw new Error("token required"); }
  return data;
}

function showToken() {
  $("tokenRow").hidden = false;
  $("testMsg").textContent = "Admin token required — enter it below.";
}

$("tokenSave").onclick = () => {
  localStorage.setItem("v2raymikToken", $("tokenInput").value.trim());
  $("tokenRow").hidden = true;
  load().catch(() => { $("testMsg").textContent = "panel failed to load"; });
};

$("subForm").addEventListener("submit", async (e) => {
  e.preventDefault();
  const url = $("subUrl").value.trim();
  const links = $("subLinks").value.trim();
  if (!url && !links) { $("subMsg").textContent = "give a URL or paste a link"; return; }
  $("subMsg").textContent = "loading…";
  try {
    const r = await api("sub", url ? { url } : { links });
    if (!r.ok) { $("subMsg").textContent = r.error || "failed"; return; }
    $("subMsg").textContent = r.count + " configs";
    $("subLinks").value = "";
    TESTED = {};
    await load();
  } catch (_) { $("subMsg").textContent = "failed"; }
});

function flag(code) {
  if (!code || code.length !== 2) return "";
  const base = 0x1F1E6;
  return String.fromCodePoint(base + code.charCodeAt(0) - 65, base + code.charCodeAt(1) - 65);
}

function esc(s) {
  return String(s).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
}

function buildFilterOptions() {
  const fill = (el, values, allLabel) => {
    const cur = el.value;
    el.innerHTML = '<option value="">' + allLabel + "</option>";
    values.forEach((v) => {
      const o = document.createElement("option");
      o.value = v; o.textContent = v;
      el.append(o);
    });
    if (values.includes(cur)) el.value = cur;
  };
  fill($("filterProto"), [...new Set(ENTRIES.map((e) => e.proto).filter(Boolean))].sort(), "All protocols");
  fill($("filterCountry"),
    [...new Set(Object.values(TESTED).map((r) => r.country).filter(Boolean))].sort(), "All countries");
}

function renderRows() {
  const box = $("rows");
  if (!ENTRIES.length) {
    $("filterCount").textContent = "";
    box.innerHTML = '<p class="muted">No configs yet.</p>';
    return;
  }
  buildFilterOptions();
  const q = ($("filterText").value || "").trim().toLowerCase();
  const proto = $("filterProto").value;
  const country = $("filterCountry").value;
  const list = ENTRIES.filter((e) => {
    if (proto && e.proto !== proto) return false;
    if (country && (!TESTED[e.i] || TESTED[e.i].country !== country)) return false;
    if (q && !(e.label + " " + e.host).toLowerCase().includes(q)) return false;
    return true;
  });
  $("filterCount").textContent = list.length + " shown of " + ENTRIES.length;
  if (!list.length) {
    box.innerHTML = '<p class="muted">No configs match the filter.</p>';
    return;
  }
  box.innerHTML = "";
  list.forEach((e) => {
    const res = TESTED[e.i] || {};
    let delay = "not tested";
    if (res.code === 204) delay = '<span class="ok">✓ ' + (res.ms || 0) + " ms</span>";
    else if (res.code) delay = '<span class="bad">✗ ' + (res.ms ? res.ms + " ms" : "timeout") + "</span>";
    else if (res.error) delay = '<span class="bad">✗ ' + esc(res.error) + "</span>";
    const engine = res.engine || e.engine;
    const country = res.country ? flag(res.country) + " " + esc(res.country) : "";
    const speed = res.mbps ? res.mbps + " Mbps" : "";

    const row = document.createElement("div");
    row.className = "cfg";
    row.innerHTML =
      '<div class="info"><div class="name">' + (e.i + 1) + ". " + esc(e.label) + "</div>" +
      '<div class="host">' + esc(e.host) + ":" + esc(e.port) +
        (engine ? ' · <span class="pill">' + esc(engine) + "</span>" : "") + "</div></div>" +
      '<div class="result">' + delay +
        (country ? " · " + country : "") + (speed ? " · " + esc(speed) : "") + "</div>";
    const actions = document.createElement("div");
    actions.className = "btns";
    const testBtn = document.createElement("button");
    testBtn.textContent = "Test";
    testBtn.disabled = BUSY;
    testBtn.onclick = () => testOne(e.i);
    const connBtn = document.createElement("button");
    connBtn.textContent = "Connect";
    connBtn.className = "primary";
    connBtn.disabled = BUSY;
    connBtn.onclick = () => connect(e.i);
    actions.append(testBtn, connBtn);
    row.append(actions);
    box.append(row);
  });
}

function renderHealth(r) {
  $("problemState").textContent = r.problem || "none";
  $("problemState").className = r.problem ? "bad" : "ok";
  $("endpointState").textContent = r.endpoint_ip
    ? r.endpoint_ip + (r.endpoint_port ? ":" + r.endpoint_port : "") : "—";
  const probe = $("probeState");
  if (r.probe_ok === null || r.probe_ok === undefined) {
    probe.textContent = "—"; probe.className = "";
  } else if (r.probe_ok) {
    probe.textContent = "ok · " + (r.probe_ms || 0) + " ms"; probe.className = "ok";
  } else {
    probe.textContent = "failed"; probe.className = "bad";
  }
  $("dnsState").textContent = r.dns_via_tunnel ? "through tunnel" : "not through tunnel";
  $("dnsState").className = r.dns_via_tunnel ? "ok" : "bad";
  updateDeadBanner(r);
}

// --- dead-node alert ---------------------------------------------------------
// The probe in /cgi-bin/state is the traffic truth: tun0 existing says
// nothing about a dead remote node (2026-12-08). The panel polls the light
// state every 30s and, while the probe fails, keeps a red banner up, marks
// the tab title, and — only if the operator enabled it — fires one browser
// notification per dead episode. Nothing switches nodes automatically.
let deadSince = 0;
let deadDismissed = false;
let notifiedAt = 0;

function isDead(r) {
  return r.probe_ok === false || (!r.tun && !!r.problem);
}

function fireNotification(r) {
  if (!("Notification" in window) || Notification.permission !== "granted") return;
  if (notifiedAt === deadSince) return;
  notifiedAt = deadSince;
  const n = new Notification("V2rayMik: the active node looks dead", {
    body: (r.label || "Active node") + " is not passing traffic. Open the panel and switch configs."
  });
  n.onclick = () => { window.focus(); };
}

function updateDeadBanner(r) {
  const banner = $("deadBanner");
  if (!isDead(r)) {
    deadSince = 0;
    deadDismissed = false;
    notifiedAt = 0;
    banner.hidden = true;
    document.title = "V2rayMik";
    return;
  }
  if (!deadSince) deadSince = Date.now();
  banner.hidden = deadDismissed;
  document.title = "✗ Node dead — V2rayMik";
  const btn = $("notifyBtn");
  if ("Notification" in window && Notification.permission === "default") {
    btn.hidden = false;
  } else {
    btn.hidden = true;
    fireNotification(r);
  }
}

$("deadDismiss").onclick = () => {
  deadDismissed = true;
  $("deadBanner").hidden = true;
};

$("notifyBtn").onclick = async () => {
  if (!("Notification" in window)) return;
  const perm = await Notification.requestPermission();
  $("notifyBtn").hidden = true;
  if (perm === "granted") {
    // One notification for the episode already in progress.
    notifiedAt = 0;
    const r = await api("state", undefined, "light=1").catch(() => null);
    if (r) fireNotification(r);
  }
};

// Poll the light state: health fields only, no list re-decode on the router.
async function refreshHealth() {
  const r = await api("state", undefined, "light=1").catch(() => null);
  if (r && r.ok !== false) renderHealth(r);
}
setInterval(refreshHealth, 30000);

function setBusy(b) {
  BUSY = b;
  $("busy").hidden = !b;
  renderRows();
}

async function load() {
  const r = await api("state");
  GEN = r.gen;
  ENTRIES = (r.list && r.list.entries) || [];
  $("activeLabel").textContent = r.label || "environment";
  $("tunState").textContent = r.tun ? "up" : "down";
  $("countState").textContent = r.count;
  CONTAINER_NAME = r.container || "v2raymik";
  $("versionState").textContent = r.version || "dev";
  $("versionLink").href = /^[0-9]/.test(r.version || "")
    ? "https://github.com/zebka/V2rayMik/releases/tag/v" + r.version
    : "https://github.com/zebka/V2rayMik";
  renderHealth(r);
  $("singboxState").textContent = r.singbox || "—";
  $("xrayState").textContent = r.xray || "—";
  $("engineState").textContent = r.run_engine || r.engine || "—";
  renderRows();
}

async function testOne(i) {
  if (BUSY) return;
  setBusy(true);
  $("testMsg").textContent = "testing #" + (i + 1) + "…";
  try {
    const r = await api("test", { i, gen: GEN, mb: SIZE() });
    TESTED[i] = r;
    $("testMsg").textContent = r.code === 204 ? "ok" : (r.error || "unreachable");
  } catch (err) {
    $("testMsg").textContent = "error";
  } finally {
    setBusy(false);
  }
}

$("testSize").value = SIZE();
$("testSize").onchange = (e) => localStorage.setItem("testSize", e.target.value);

$("filterText").addEventListener("input", renderRows);
$("filterProto").addEventListener("change", renderRows);
$("filterCountry").addEventListener("change", renderRows);

async function connect(i) {
  const e = ENTRIES.find((x) => x.i === i);
  if (!e) return;
  if (!TESTED[i] && !confirm("This config has not been tested. Connect anyway?")) return;
  if (!confirm("Move the router's traffic to \"" + e.label + "\"?\nAbout 2–3 seconds of dropped connections.")) return;
  setBusy(true);
  $("testMsg").textContent = "switching…";
  try {
    const r = await api("connect", { i, gen: GEN });
    $("testMsg").textContent = r.ok ? "connected to " + r.label : (r.error || "failed");
  } catch (_) {
    $("testMsg").textContent = "failed";
  } finally {
    setBusy(false);
    await load();
  }
}

function showRepull(latest, rscNeeded) {
  // A bare repull keeps the container's current remote-image, so it can come
  // back with the old release. Name the new image first, then repull.
  const target = "[find where name=\"" + CONTAINER_NAME + "\"]";
  let cmd = "# If you use the Docker Hub mirror, set remote-image=azebka/v2raymik:" + latest + " instead.\n" +
    "/container set " + target + " remote-image=ghcr.io/zebka/v2raymik:" + latest + "\n" +
    "/container/repull " + target;
  const msg = $("rscMsg");
  if (rscNeeded) {
    // This release changes the RouterOS side too. A repull alone keeps the
    // old router settings, so the import line is part of the update, and the
    // panel says so instead of letting the operator find out from a dead node.
    msg.textContent = "This release also changes the RouterOS script — run the import line too, an image update alone is not enough.";
    msg.hidden = false;
    cmd += "\n# The RouterOS script changed in this release — import it as well:\n" +
      '/tool fetch url="https://raw.githubusercontent.com/zebka/V2rayMik/v' + latest + '/router/v2raymik.rsc" dst-path=v2raymik.rsc; /import file-name=v2raymik.rsc';
  } else {
    msg.hidden = true;
  }
  $("repullBox").textContent = "# v" + latest + ": run this on the router\n" + cmd;
  $("repullBox").hidden = false;
  $("repullWrap").hidden = false;
}

$("copyRepull").onclick = async () => {
  try {
    await navigator.clipboard.writeText($("repullBox").textContent);
    $("copyRepull").textContent = "Copied";
  } catch (_) {
    $("copyRepull").textContent = "Select and copy";
  }
};

$("checkUpdate").onclick = async () => {
  const msg = $("updateMsg");
  msg.className = "muted update-note";
  msg.textContent = "checking...";
  $("repullBox").hidden = true;
  $("repullWrap").hidden = true;
  $("copyRepull").textContent = "Copy";
  try {
    const r = await api("update");
    if (!r.latest) {
      msg.textContent = "Could not check: " + (r.error || "no answer from GitHub") + ".";
    } else if (r.update) {
      msg.className = "update-note new";
      msg.textContent = "New release " + r.latest + " is out (you run " + r.current + "). Run this on the router:";
      showRepull(r.latest, r.rsc_reimport);
    } else {
      msg.textContent = "You run the newest release (" + r.current + ").";
    }
  } catch (_) {
    msg.textContent = "Could not check for an update.";
  }
};

load().catch(() => { $("testMsg").textContent = "panel failed to load"; });
