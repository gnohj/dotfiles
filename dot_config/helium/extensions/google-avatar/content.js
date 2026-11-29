const EMAIL = /[^\s()<>]+@[^\s()<>]+\.[^\s()<>]+/;
const ACCOUNT_BUTTON =
  'a[href*="accounts.google.com/SignOutOptions"][aria-label], [aria-label^="Google Account:"]';
const GIVE_UP_MS = 30000;
const THROTTLE_MS = 500;

const report = () => {
  const email = document
    .querySelector(ACCOUNT_BUTTON)
    ?.getAttribute("aria-label")
    .match(EMAIL)?.[0];
  if (!email) return false;
  chrome.runtime.sendMessage({ email }).catch(() => {});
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
