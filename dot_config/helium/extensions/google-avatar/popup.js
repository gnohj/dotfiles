import { sizedPhoto } from "./accounts.js";

const list = document.getElementById("accounts");
const status = document.getElementById("status");

const avatar = ({ name, email, photo }) => {
  if (photo) {
    const img = document.createElement("img");
    img.className = "avatar";
    img.src = sizedPhoto(photo, 64);
    img.alt = "";
    return img;
  }
  const span = document.createElement("span");
  span.className = "avatar";
  span.textContent = (name || email)[0].toUpperCase();
  return span;
};

const row = (account, currentEmail) => {
  const link = document.createElement("a");
  link.className = "account";
  link.href = `https://myaccount.google.com/?authuser=${account.authuser}`;
  link.target = "_blank";

  const who = document.createElement("div");
  who.className = "who";
  for (const [className, text] of [
    ["name", account.name || account.email],
    ["email", account.name ? account.email : ""],
  ]) {
    if (!text) continue;
    const line = document.createElement("div");
    line.className = className;
    line.textContent = text;
    who.append(line);
  }

  link.append(avatar(account), who);
  const badges = [
    account.email === currentEmail && "Active",
    account.authuser === 0 && "Default",
  ].filter(Boolean);
  if (badges.length) {
    const badge = document.createElement("span");
    badge.className = "badge";
    badge.textContent = badges.join(" · ");
    link.append(badge);
  }

  const item = document.createElement("li");
  item.append(link);
  return item;
};

const render = ({ accounts = [], error = null, currentEmail = null }) => {
  list.replaceChildren(
    ...accounts.map((account) => row(account, currentEmail)),
  );
  status.textContent = error
    ? `Could not read Google accounts: ${error}`
    : accounts.length
      ? ""
      : "Not signed into Google in this profile.";
};

chrome.storage.session.get(["accounts", "error", "currentEmail"]).then(render);
chrome.storage.session.onChanged.addListener(() =>
  chrome.storage.session
    .get(["accounts", "error", "currentEmail"])
    .then(render),
);
chrome.runtime.sendMessage("refresh");
