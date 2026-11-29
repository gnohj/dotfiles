const LIST_ACCOUNTS_URL =
  "https://accounts.google.com/ListAccounts?gpsia=1&source=ChromiumBrowser&json=standard";

export const parseAccounts = (body) => {
  const [tag, entries] = JSON.parse(body);
  if (tag !== "gaia.l.a.r" || !Array.isArray(entries)) return [];
  return entries
    .map((entry, authuser) => ({
      authuser,
      name: typeof entry[2] === "string" ? entry[2] : "",
      email: typeof entry[3] === "string" ? entry[3] : "",
      photo: typeof entry[4] === "string" ? entry[4] : "",
      valid: entry[9] !== 0,
      signedOut: entry[14] === 1,
    }))
    .filter(({ email, valid, signedOut }) => email && valid && !signedOut);
};

export const fetchAccounts = async () => {
  const response = await fetch(LIST_ACCOUNTS_URL, {
    method: "POST",
    credentials: "include",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
  });
  if (!response.ok) throw new Error(`ListAccounts returned ${response.status}`);
  return parseAccounts(await response.text());
};

export const isAccountUrl = (url) => {
  const { protocol, hostname } = new URL(url);
  return protocol === "https:" && /(^|\.)(google|youtube)\.com$/.test(hostname);
};

export const hintFromUrl = (url) => {
  if (!isAccountUrl(url)) return null;
  const { pathname, searchParams } = new URL(url);
  const authuser = searchParams.get("authuser");
  if (authuser) return authuser;
  return pathname.match(/\/u\/(\d+)(\/|$)/)?.[1] ?? null;
};

export const resolveAccount = (accounts, hint) => {
  if (hint == null) return undefined;
  if (/^\d+$/.test(hint)) {
    return accounts.find(({ authuser }) => authuser === Number(hint));
  }
  return accounts.find(
    ({ email }) => email.toLowerCase() === hint.toLowerCase(),
  );
};

export const sizedPhoto = (photo, size) =>
  photo ? `${photo.replace(/=s\d+(-c)?$/, "")}=s${size}-c` : "";
