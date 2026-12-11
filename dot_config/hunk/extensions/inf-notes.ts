// S sends the notes you wrote with c and have not sent yet to Infinitary as one message: a steer to the task's crewmate (INF_TASK_KEY), else a say to the first mate naming the pull request (FM_HUNK_PR). Saved notes live only while Hunk runs, so "sent" is tracked in memory.
import { execFile } from "node:child_process";
import type { HunkExtensionAPI } from "hunkdiff/extension";

const TASK = process.env.INF_TASK_KEY ?? "";
const PR = process.env.FM_HUNK_PR ?? "";
const TICKET = process.env.FM_HUNK_TICKET ?? "";
// INF_AXI is the test seam for a stand-in; the real command is infinitary-axi.
const AXI = process.env.INF_AXI ?? "infinitary-axi";

// Ids of notes already delivered; a failed send leaves them out so S retries them.
const sent = new Set<string>();

// The text of one line on one side of a file's patch, so the reader sees what a note points at.
function lineText(patch: string, side: "old" | "new", line: number): string {
  let oldN = 0;
  let newN = 0;
  for (const raw of patch.split("\n")) {
    const h = /^@@ -(\d+)(?:,\d+)? \+(\d+)(?:,\d+)? @@/.exec(raw);
    if (h) {
      oldN = Number(h[1]);
      newN = Number(h[2]);
      continue;
    }
    if (!oldN && !newN) continue;
    const mark = raw[0];
    if (mark === "\\") continue;
    if (mark === "-") {
      if (side === "old" && oldN === line) return raw.slice(1);
      oldN++;
    } else if (mark === "+") {
      if (side === "new" && newN === line) return raw.slice(1);
      newN++;
    } else {
      if ((side === "old" && oldN === line) || (side === "new" && newN === line))
        return raw.slice(1);
      oldN++;
      newN++;
    }
  }
  return "";
}

function run(args: string[]): Promise<{ ok: boolean; out: string }> {
  return new Promise((resolve) =>
    execFile(AXI, args, { timeout: 20000 }, (error, stdout, stderr) =>
      resolve({ ok: !error, out: String(stderr || stdout).trim() }),
    ),
  );
}

export default function (hunk: HunkExtensionAPI) {
  if (!TASK && !PR) return;
  const target = TASK || PR;
  const work = TICKET && !TASK ? `${TICKET} / ${PR}` : target;

  hunk.registerCommand(
    { id: "send", title: "Send unsent notes to Infinitary", key: "S" },
    async (ctx) => {
      const snap = ctx.review.snapshot();
      if (!snap) return ctx.notify("This review is not available to send", "warning");
      const notes = snap.notes.filter((n) => n.source === "user" && !sent.has(n.id));
      if (!notes.length) return ctx.notify("No unsent notes", "info");

      const pathOf = new Map(snap.files.map((f) => [f.fileKey, f.path]));
      const patchOf = new Map(ctx.selection.files.map((f) => [f.path, f.patch]));
      const items = notes.map((n, i) => {
        const at = n.anchor.preferred;
        const path = pathOf.get(n.fileKey) ?? "?";
        const where = at ? `${path}:${at.line} (${at.side} side)` : path;
        const code = at ? lineText(patchOf.get(path) ?? "", at.side, at.line).trim() : "";
        const stale = n.resolution === "active" ? "" : ` [${n.resolution}: the diff changed since]`;
        return `${i + 1}. ${where}${stale}${code ? `\n   > ${code}` : ""}\n   ${n.summary}`;
      });
      const noun = notes.length === 1 ? "note" : "notes";
      const head = `${notes.length} review ${noun} from Hunk${TASK ? "" : ` on pull request ${PR}`}, one per line of the diff:`;
      const text = [head, ...items].join("\n");

      const ok = await ctx.dialogs.confirm({
        title: `Send ${notes.length} ${noun} on ${work}?`,
      });
      if (!ok) return;
      const args = TASK ? ["task", "steer", TASK, text] : ["say", text];
      const result = await run(args);
      if (!result.ok) return ctx.notify(`Not sent: ${result.out}`, "error");
      for (const n of notes) sent.add(n.id);
      ctx.notify(`Sent ${notes.length} ${noun} to ${target}`, "info");
    },
  );
}
