import {
  fetchAccounts,
  hintFromUrl,
  isAccountUrl,
  resolveAccount,
  sizedPhoto,
} from "./accounts.js";

const ICON_SIZES = [16, 32];
const SESSION_COOKIES = new Set([
  "SID",
  "LSID",
  "__Secure-1PSID",
  "__Secure-3PSID",
  "__Host-1PLSID",
  "__Host-3PLSID",
]);
const STRIP_ORIGIN_RULE = {
  id: 1,
  priority: 1,
  action: {
    type: "modifyHeaders",
    requestHeaders: [{ header: "origin", operation: "remove" }],
  },
  condition: {
    urlFilter: "|https://accounts.google.com/ListAccounts?",
    requestMethods: ["post"],
    tabIds: [-1],
    resourceTypes: ["xmlhttprequest"],
  },
};

const stripOrigin = chrome.declarativeNetRequest.updateSessionRules({
  removeRuleIds: [STRIP_ORIGIN_RULE.id],
  addRules: [STRIP_ORIGIN_RULE],
});

const REFRESH_ALARM = "refresh";
const DEBOUNCE_MS = 1000;
const SESSION_DEFAULTS = { accounts: [], tabHints: {}, error: null };

const drawCircle = (size, paint) => {
  const canvas = new OffscreenCanvas(size, size);
  const ctx = canvas.getContext("2d");
  ctx.beginPath();
  ctx.arc(size / 2, size / 2, size / 2, 0, Math.PI * 2);
  ctx.clip();
  paint(ctx, size);
  return ctx.getImageData(0, 0, size, size);
};

const initialIcon = (size, label, color) =>
  drawCircle(size, (ctx) => {
    ctx.fillStyle = color;
    ctx.fillRect(0, 0, size, size);
    ctx.fillStyle = "#fff";
    ctx.font = `600 ${Math.round(size * 0.6)}px system-ui, sans-serif`;
    ctx.textAlign = "center";
    ctx.textBaseline = "middle";
    ctx.fillText(label, size / 2, size / 2 + size * 0.04);
  });

const photoIcon = async (size, photo) => {
  const response = await fetch(sizedPhoto(photo, size * 2));
  if (!response.ok) throw new Error(`photo returned ${response.status}`);
  const bitmap = await createImageBitmap(await response.blob());
  return drawCircle(size, (ctx) => ctx.drawImage(bitmap, 0, 0, size, size));
};

const buildIcons = async (account) => {
  const entries = await Promise.all(
    ICON_SIZES.map(async (size) => {
      if (!account) return [size, initialIcon(size, "?", "#80868b")];
      const fallback = () =>
        initialIcon(
          size,
          (account.name || account.email)[0].toUpperCase(),
          "#1a73e8",
        );
      const image = await photoIcon(size, account.photo).catch(fallback);
      return [size, image];
    }),
  );
  return Object.fromEntries(entries);
};

const iconCache = new Map();
const iconsFor = (account) => {
  const key = account ? `${account.email}|${account.photo}` : "";
  if (!iconCache.has(key)) iconCache.set(key, buildIcons(account));
  return iconCache.get(key);
};

const label = ({ name, email }) => (name ? `${name} <${email}>` : email);

const titleFor = (accounts, current) => {
  if (!current) return "Not signed into Google";
  const others = accounts.length - 1;
  return others
    ? `${label(current)}\n${accounts.length} signed in`
    : label(current);
};

let queue = Promise.resolve();
const serialized = (task) => {
  queue = queue.then(task).catch(console.error);
  return queue;
};

const draw = async () => {
  const { accounts, tabHints, error } =
    await chrome.storage.session.get(SESSION_DEFAULTS);
  const [tab] = await chrome.tabs.query({
    active: true,
    lastFocusedWindow: true,
  });
  const tabAccount = tab && resolveAccount(accounts, tabHints[tab.id]);
  let { lastEmail } = await chrome.storage.local.get("lastEmail");
  if (tabAccount && tabAccount.email !== lastEmail) {
    lastEmail = tabAccount.email;
    await chrome.storage.local.set({ lastEmail });
  }
  const current =
    tabAccount ?? resolveAccount(accounts, lastEmail) ?? accounts[0];
  await chrome.storage.session.set({ currentEmail: current?.email ?? null });
  if (error && !accounts.length) {
    await chrome.action.setTitle({
      title: `Google account unavailable: ${error}`,
    });
    return;
  }
  await chrome.action.setIcon({ imageData: await iconsFor(current) });
  await chrome.action.setTitle({ title: titleFor(accounts, current) });
};

const render = () => serialized(draw);

const setHint = (tabId, hint) =>
  serialized(async () => {
    const { tabHints } = await chrome.storage.session.get(SESSION_DEFAULTS);
    if ((tabHints[tabId] ?? null) === hint) return;
    if (hint == null) delete tabHints[tabId];
    else tabHints[tabId] = hint;
    await chrome.storage.session.set({ tabHints });
    await draw();
  });

const refresh = () =>
  serialized(async () => {
    try {
      await stripOrigin;
      const accounts = await fetchAccounts();
      await chrome.storage.session.set({ accounts, error: null });
    } catch (error) {
      await chrome.storage.session.set({ error: String(error) });
    }
    await draw();
  });

let pending;
const scheduleRefresh = () => {
  clearTimeout(pending);
  pending = setTimeout(refresh, DEBOUNCE_MS);
};

chrome.runtime.onInstalled.addListener(() => {
  chrome.alarms.create(REFRESH_ALARM, { periodInMinutes: 30 });
  refresh();
});
chrome.runtime.onStartup.addListener(refresh);
chrome.alarms.onAlarm.addListener(
  ({ name }) => name === REFRESH_ALARM && refresh(),
);
chrome.runtime.onMessage.addListener((message, sender) => {
  if (message === "refresh") refresh();
  else if (typeof message?.hint === "string" && sender.tab?.id != null) {
    setHint(sender.tab.id, message.hint);
  }
});
chrome.cookies.onChanged.addListener(({ cookie }) => {
  if (
    cookie.domain.endsWith("google.com") &&
    SESSION_COOKIES.has(cookie.name)
  ) {
    scheduleRefresh();
  }
});
chrome.tabs.onUpdated.addListener((tabId, { url }) => {
  if (!url) return;
  const hint = hintFromUrl(url);
  if (hint) setHint(tabId, hint);
  else if (!isAccountUrl(url)) setHint(tabId, null);
});
chrome.tabs.onActivated.addListener(render);
chrome.tabs.onRemoved.addListener((tabId) => setHint(tabId, null));
chrome.windows.onFocusChanged.addListener(
  (windowId) => windowId !== chrome.windows.WINDOW_ID_NONE && render(),
);
