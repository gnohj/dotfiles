const EMAIL = /[^\s()<>]+@[^\s()<>]+\.[^\s()<>]+/;
const SESSION_INDEX = /"SESSION_INDEX":"?(\d+)/;
const ACCOUNT_BUTTON =
  'a[href*="accounts.google.com/SignOutOptions"][aria-label], [aria-label^="Google Account:"]';
const GIVE_UP_MS = 30000;
const THROTTLE_MS = 500;

const youtubeHint = () => {
  for (const script of document.scripts) {
    const match = script.textContent.match(SESSION_INDEX);
    if (match) return match[1];
  }
  return null;
};

const googleHint = () =>
  document
    .querySelector(ACCOUNT_BUTTON)
    ?.getAttribute("aria-label")
    .match(EMAIL)?.[0] ?? null;

const findHint = /(^|\.)youtube\.com$/.test(location.hostname)
  ? youtubeHint
  : googleHint;

const report = () => {
  const hint = findHint();
  if (!hint) return false;
  chrome.runtime.sendMessage({ hint }).catch(() => {});
  return true;
};

if (!report()) {
  let scheduled = false;
  const observer = new MutationObserver(() => {
    if (scheduled) return;
    scheduled = true;
    setTimeout(() => {
      scheduled = false;
      if (report()) observer.disconnect();
    }, THROTTLE_MS);
  });
  observer.observe(document.documentElement, {
    childList: true,
    subtree: true,
  });
  setTimeout(() => observer.disconnect(), GIVE_UP_MS);
}
