// Deep Breath Tabs: records when each tab was last seen and closes the stale ones the
// Deep Breath app asks it to. Talks only to the app on this Mac, through native messaging.
const HOST = "app.deepbreath.tabs";
const BROWSER = navigator.userAgent.includes("Edg/") ? "edge" : "chrome";
const NEW_TAB = /^(chrome|edge):\/\/(newtab|new-tab-page)\/?$|^about:blank$|^chrome-search:\/\/local-ntp/;

let port = null;
let lastSeen = {};
let installedAt = Date.now();
let ready = load();

async function load() {
  const s = await chrome.storage.local.get(["lastSeen", "installedAt"]);
  lastSeen = s.lastSeen || {};
  if (s.installedAt) installedAt = s.installedAt;
  else await chrome.storage.local.set({ installedAt });
}

function save() { chrome.storage.local.set({ lastSeen }); }

async function mark(tabId) {
  await ready;
  lastSeen[tabId] = Date.now();
  save();
}

chrome.runtime.onStartup.addListener(async () => {
  // Tab ids restart with the browser, so old marks would point at the wrong tabs.
  lastSeen = {};
  save();
});

chrome.tabs.onActivated.addListener(({ tabId }) => { mark(tabId); sendSoon(); });
chrome.tabs.onRemoved.addListener((tabId) => { delete lastSeen[tabId]; save(); sendSoon(); });
chrome.tabs.onCreated.addListener((tab) => { mark(tab.id); sendSoon(); });
chrome.tabs.onUpdated.addListener((_id, info) => { if (info.url || info.audible !== undefined) sendSoon(); });
chrome.windows.onFocusChanged.addListener(async (windowId) => {
  if (windowId === chrome.windows.WINDOW_ID_NONE) return;
  const [tab] = await chrome.tabs.query({ active: true, windowId });
  if (tab) mark(tab.id);
});

// Once a minute: mark the tab in front, keep the link to the app open, refresh the app's copy.
chrome.alarms.create("tick", { periodInMinutes: 1 });
chrome.alarms.onAlarm.addListener(async () => {
  try {
    const win = await chrome.windows.getLastFocused();
    if (win && win.focused) {
      const [tab] = await chrome.tabs.query({ active: true, windowId: win.id });
      if (tab) await mark(tab.id);
    }
  } catch (e) { /* no windows */ }
  connect();
  send();
});

function connect() {
  if (port) return;
  try {
    port = chrome.runtime.connectNative(HOST);
  } catch (e) {
    port = null;
    return;
  }
  port.onMessage.addListener(onMessage);
  port.onDisconnect.addListener(() => { port = null; });
  send();
}

async function snapshot() {
  await ready;
  const tabs = await chrome.tabs.query({});
  return tabs.map((t) => ({
    id: t.id,
    windowId: t.windowId,
    url: t.url || t.pendingUrl || "",
    title: t.title || "",
    pinned: !!t.pinned,
    audible: !!t.audible,
    incognito: !!t.incognito,
    active: !!t.active,
    // Our own clock first; Chrome's last-accessed time seeds tabs opened before the extension.
    lastSeen: lastSeen[t.id] || t.lastAccessed || installedAt,
  }));
}

async function send() {
  if (!port) return;
  try {
    port.postMessage({ type: "snapshot", browser: BROWSER, at: Date.now(), tabs: await snapshot() });
  } catch (e) { port = null; }
}

let timer = null;
function sendSoon() {
  clearTimeout(timer);
  timer = setTimeout(send, 2000);
}

async function onMessage(msg) {
  if (!msg || typeof msg !== "object") return;
  if (msg.type === "refresh") { send(); return; }
  if (msg.type !== "close" || !Array.isArray(msg.tabIds)) return;

  const existing = await chrome.tabs.query({});
  const byId = new Map(existing.map((t) => [t.id, t]));
  const ids = msg.tabIds.filter((id) => byId.has(id) && !byId.get(id).pinned && !byId.get(id).audible);
  const touchedWindows = new Set(ids.map((id) => byId.get(id).windowId));
  let closedTabs = 0;
  try { await chrome.tabs.remove(ids); closedTabs = ids.length; } catch (e) {
    for (const id of ids) { try { await chrome.tabs.remove(id); closedTabs++; } catch (_) {} }
  }

  // A window closes when only blank new-tab pages are left in it.
  let closedWindows = 0;
  for (const windowId of touchedWindows) {
    try {
      const left = await chrome.tabs.query({ windowId });
      if (left.length === 0) { closedWindows++; continue; }
      if (left.every((t) => NEW_TAB.test(t.url || t.pendingUrl || "") && !t.pinned)) {
        await chrome.windows.remove(windowId);
        closedWindows++;
      }
    } catch (e) { closedWindows++; }
  }
  try {
    port && port.postMessage({ type: "closed", browser: BROWSER, requestId: msg.requestId, closedTabs, closedWindows });
  } catch (e) {}
  send();
}

connect();
