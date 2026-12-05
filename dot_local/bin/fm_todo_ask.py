#!/usr/bin/env python3
"""Todo pane calls: firstmate's "> Your call:" lines as a question, lettered options and a recommendation, and the captain's answer."""
import glob
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import textwrap
import time

STATE = os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"), "rexpad")
RAW_FILE = os.path.join(STATE, "firstmate.status")
ANSWERS_FILE = os.path.join(STATE, "firstmate.answers.json")
SEEN_FILE = os.path.join(STATE, "firstmate.seen.json")
FM_TODO = os.path.expanduser("~/.local/bin/fm-todo")
LEVEL = r"🔴|🟡|♻️|♻|🟢|✅"
LINE = re.compile(rf"^\s*({LEVEL})\s*([0-9]+)\.\s*(.*)$")
TICKET = re.compile(r"\b[A-Z][A-Z]+-[0-9]+\b")
PR = re.compile(r"\bPR #?([0-9]+)\b")
QUESTION = re.compile(r"^Your call:\s*(.+)$", re.I)
OPTION = re.compile(r"^\(([a-z])\)\s*(.+?)(?:\s+-\s+(.+))?$")
RECOMMEND = re.compile(r"^Recommend(?:ed|s)?\s*\(([a-z])\)\s*[:.-]?\s*(.*)$", re.I)
KEY = re.compile(r"\s*\[key=([A-Za-z0-9._-]+)\]")
DECLINE = "none"
HOMES = os.path.expanduser(os.environ.get("FM_TODO_HOMES", "~/.local/share/firstmate*"))
STATUS_LINE = re.compile(r"^([a-z][a-z-]*)((?:\s*\[[^\]]*\])*)\s*:\s*(.*)$")
MATE_LINES = 3


def plain(text):
    text = re.sub(r"\*\*|`", "", text)
    return re.sub(r"\[([^\]]*)\]\([^)]*\)", r"\1", text).strip()


def parse(raw):
    items, cur = {}, None
    for line in raw.split("\n"):
        m = LINE.match(line)
        if m:
            cur = {"level": m[1], "number": int(m[2]), "head": plain(m[3]), "details": [], "calls": [], "key": ""}
            items[cur["number"]] = cur
            continue
        if cur is None or not line.lstrip().startswith(">"):
            continue
        text = line.lstrip()[1:].strip()
        cur["details"].append(text)
        if q := QUESTION.match(text):
            question = q[1]
            if k := KEY.search(question):
                cur["key"], question = k[1], KEY.sub("", question)
            cur["calls"].append({"question": question.strip(), "options": [], "recommend": "", "why": ""})
        elif (o := OPTION.match(text)) and cur["calls"]:
            cur["calls"][-1]["options"].append({"letter": o[1], "label": o[2].strip(), "why": (o[3] or "").strip()})
        elif (r := RECOMMEND.match(text)) and cur["calls"]:
            cur["calls"][-1]["recommend"], cur["calls"][-1]["why"] = r[1], r[2].strip()
    for item in items.values():
        for call in item["calls"]:
            if call["recommend"] not in {o["letter"] for o in call["options"]}:
                call["recommend"] = ""
        first = item["calls"][0] if item["calls"] else {"question": "", "options": [], "recommend": "", "why": ""}
        item.update(question=first["question"], options=first["options"], recommend=first["recommend"], why=first["why"])
        item["ref"], item["qid"] = ref_of(item), qid_of(item)
        item["fp"] = hashlib.sha1(json.dumps([[c["question"], c["options"]] for c in item["calls"]]).encode()).hexdigest()[:10]
    counts = {}
    for item in items.values():
        counts[item["qid"]] = counts.get(item["qid"], 0) + 1
    for item in items.values():
        if counts[item["qid"]] > 1:
            item["qid"] += ":" + hashlib.sha1(item["head"].encode()).hexdigest()[:6]
    return items


def ref_of(item):
    head = item["head"]
    parts = TICKET.findall(head)[:1] + [f"PR #{n}" for n in PR.findall(head)[:1]]
    return " · ".join(parts) or re.sub(r"^\S+\s+-\s+", "", head)


def qid_of(item):
    project = item["head"].split(" ", 1)[0]
    ticket, pr = TICKET.search(item["head"]), PR.search(item["head"])
    anchor = "/".join(x for x in (ticket[0] if ticket else "", f"PR{pr[1]}" if pr else "") if x) or item["key"]
    return f"{project}:{anchor or hashlib.sha1(item['head'].encode()).hexdigest()[:8]}"


def current():
    try:
        with open(RAW_FILE) as f:
            return parse(f.read())
    except OSError:
        return {}


def find(qid):
    return next((i for i in current().values() if i["qid"] == qid), None)


def answers():
    try:
        with open(ANSWERS_FILE) as f:
            data = json.load(f)
        return data if isinstance(data, dict) else {}
    except (OSError, ValueError):
        return {}


def record(item, letter, note):
    data = answers()
    data[item["qid"]] = {"fp": item["fp"], "letter": letter, "note": note, "at": int(time.time())}
    cutoff = time.time() - 7 * 86400
    data = {k: v for k, v in data.items() if isinstance(v, dict) and v.get("at", 0) > cutoff}
    tmp = ANSWERS_FILE + ".tmp"
    with open(tmp, "w") as f:
        json.dump(data, f, indent=2)
    os.replace(tmp, ANSWERS_FILE)


def seen():
    try:
        with open(SEEN_FILE) as f:
            data = json.load(f)
        return data if isinstance(data, dict) else {}
    except (OSError, ValueError):
        return {}


def mark_seen(ident, fp):
    data = seen()
    data[ident] = {"fp": fp, "at": int(time.time())}
    cutoff = time.time() - 7 * 86400
    data = {k: v for k, v in data.items() if isinstance(v, dict) and v.get("at", 0) > cutoff}
    tmp = SEEN_FILE + ".tmp"
    with open(tmp, "w") as f:
        json.dump(data, f, indent=2)
    os.replace(tmp, SEEN_FILE)


def send(text):
    text = re.sub(r"[\x00-\x1f\x7f]+", " ", text).strip()
    result = subprocess.run([FM_TODO, "send", text], capture_output=True, text=True)
    if result.returncode != 0:
        raise SystemExit(result.stderr.strip() or "could not reach the firstmate pane")
    subprocess.Popen([FM_TODO, "refresh"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)


def live(qid, fp):
    item = find(qid)
    if item is None or not item["question"]:
        raise SystemExit("That call is no longer on the board.")
    if item["fp"] != fp:
        raise SystemExit("firstmate changed that call since the board drew it. Open it again.")
    return item


def answer(qid, fp, letter, note=""):
    item = live(qid, fp)
    note = " ".join(note.split())
    key = f" [key={item['key']}]" if item["key"] else ""
    if letter == DECLINE:
        send(f"Captain, answer on {item['ref']}: no to every option" + (f" - {note}" if note else "") + key)
    elif letter:
        option = next((o for o in item["options"] if o["letter"] == letter), None)
        if option is None:
            raise SystemExit(f"That call has no option ({letter}).")
        send(f"Captain, answer on {item['ref']}: ({letter}) {option['label']}" + (f" - {note}" if note else "") + key)
    elif note:
        send(f"Captain, answer on {item['ref']}: {note}{key}")
    else:
        return
    record(item, letter, note)


def answer_all(qid, fp, letters, note=""):
    item = live(qid, fp)
    if len(letters) != len(item["calls"]):
        raise SystemExit("Every question needs an answer.")
    parts = []
    for n, (call, letter) in enumerate(zip(item["calls"], letters), 1):
        option = next((o for o in call["options"] if o["letter"] == letter), None)
        if letter != DECLINE and option is None:
            raise SystemExit(f"Question {n} has no option ({letter}).")
        parts.append(f"{n}. {call['question']} " + ("no to every option" if letter == DECLINE else f"({letter}) {option['label']}"))
    note = " ".join(note.split())
    send(f"Captain, answers on {item['ref']}: " + " | ".join(parts) + (f" - {note}" if note else "") + (f" [key={item['key']}]" if item["key"] else ""))
    record(item, ",".join(letters), note)


def menu_rows(qid, fp, chat_url):
    from fm_todo_action import act
    item = live(qid, fp)
    if len(item["calls"]) > 1:
        return [(f"Answer {len(item['calls'])} questions…", chat_url, "*", "")]
    sent = answers().get(qid) or {}
    sent = sent.get("letter") if sent.get("fp") == fp else ""
    rows = []
    for o in item["options"]:
        tag = "sent" if o["letter"] == sent else "recommended" if o["letter"] == item["recommend"] else ""
        star = "*" if o["letter"] == (item["recommend"] or sent) else ""
        rows.append((f"({o['letter']}) {o['label']}", act("answer", qid=qid, fp=fp, letter=o["letter"]), star, tag))
    rows.append(("Decline every option", act("answer", qid=qid, fp=fp, letter=DECLINE), "", "sent" if sent == DECLINE else ""))
    rows.append(("Something else…", chat_url, "" if item["recommend"] or sent else "*", ""))
    return rows


def ago(epoch):
    mins = max(0, int(time.time() - epoch)) // 60
    for size, unit in ((1440, "day"), (60, "hr"), (1, "min")):
        if mins >= size:
            return f"{mins // size} {unit}{'' if mins // size == 1 else 's'} ago"
    return "just now"


def names_of(title, ref, qid, item, details):
    """What an item is about: its tickets, PR numbers, task ids and call key, from its own line, else from the words under it."""
    words = f"{title} {ref} {qid} {item['head'] if item else ''}"
    tickets = set(TICKET.findall(words))
    prs = set(PR.findall(words)) | set(re.findall(r"(?:#|/PR)([0-9]+)", qid))
    tasks = {ref} if re.fullmatch(r"[A-Za-z0-9._]+(?:-[A-Za-z0-9._]+)+", ref) and len(ref) >= 8 and ref not in tickets else set()
    if not (tickets or prs or tasks):
        under = " ".join(details)
        found = set(TICKET.findall(under))
        tickets = found if len(found) <= 2 else set()
        found = set(PR.findall(under)) | set(re.findall(r"/pull/([0-9]+)", under))
        prs = found if len(found) <= 2 else set()
        tasks = set(re.findall(r"\bdata/([A-Za-z0-9._-]{8,})/", under))
    return {"tickets": tickets, "prs": prs, "tasks": tasks, "key": (item["key"] if item else "").lower()}


def mention_of(names):
    parts = ([rf"(?<![A-Za-z0-9]){re.escape(t)}(?![0-9])" for t in names["tickets"]] + [rf"(?:pull/|\bprs?[ -]?#?){n}\b" for n in names["prs"]]
             + [rf"(?<![A-Za-z0-9-]){re.escape(t)}(?![A-Za-z0-9-])" for t in names["tasks"]])
    return re.compile("|".join(parts) or r"(?!)", re.I)


def gist(text):
    """A status line's opening clause: a PR link said as its number, home paths cut to data/..., trailing name=value fields dropped."""
    text = re.sub(r"(?:\bPR (?:#?[0-9]+ )?)?https://github\.com/[^/\s]+/[^/\s]+/pull/([0-9]+)", r"PR #\1", text)
    text = re.sub(r"/\S+?/(data/\S+)", r"\1", text)
    text = re.sub(r"^(?:key=\S+\s+)?(?:captain hold \S+:\s+)?", "", text)
    if child := re.match(r"child \S+ ([A-Za-z ]{2,20}):\s+(.+)$", text):
        text = child[2] if child[1] == "done" else f"{child[1]}: {child[2]}"
    text = re.split(r"(?<=[.!?;])\s", text, maxsplit=1)[0].rstrip(";.")
    text = re.sub(r"(?:\s+[a-z_]+=\S+)+$", "", text)
    for mark in (": ", " - ", ", "):
        at = text.find(mark, 40)
        if len(text) > 140 and at > 0:
            text = text[:at]
    return text[:text.rfind(" (")] if text.count("(") > text.count(")") and " (" in text else text


def around(after, before):
    """When an undated line was written, from the dated lines on either side of it in the same log."""
    old, new = ago(after), ago(before)
    if old == new:
        return f"about {new}"
    count, _, unit = new.removesuffix(" ago").partition(" ")
    return f"{count} to {old}" if unit.rstrip("s") == old.split(" ")[1].rstrip("s") else f"{count} {unit} to {old}"


def ledger_times():
    """When each status line was written, from every home's fleet ledger; a task's first bulk capture is skipped, since turning the ledger on stamps old lines with that moment."""
    out = {}
    for path in glob.glob(os.path.join(HOMES, "state", "fleet-ledger.jsonl")):
        rows = []
        try:
            with open(path, errors="replace") as f:
                for line in f:
                    try:
                        r = json.loads(line)
                    except ValueError:
                        continue
                    if isinstance(r, dict) and r.get("event") == "task.status" and isinstance(r.get("ts"), (int, float)):
                        rows.append((str(r.get("task")), r["ts"], str(r.get("text") or "").strip()[:300]))
        except OSError:
            continue
        first = {}
        for task, ts, _ in rows:
            first[task] = min(ts, first.get(task, ts))
        bulk = {task: sum(1 for t, ts, _ in rows if t == task and ts <= start + 5) > 3 for task, start in first.items()}
        for task, ts, text in rows:
            if not (bulk[task] and ts <= first[task] + 5):
                out[(task, text)] = ts
    return out


def terms(text):
    return set(re.findall(r"[a-z0-9][a-z0-9._/#-]{3,}", text.lower()))


def mate_notes(names, covered=""):
    """What the mates last reported about an item, newest first: one line per key from every home's status logs, minus lines firstmate's words (covered) already say."""
    key = names["key"]
    if not (names["tickets"] or names["prs"] or names["tasks"] or key):
        return []
    mention = mention_of(names)
    strong, weak = [], []
    logs, times = [], ledger_times()
    for path in glob.glob(os.path.join(HOMES, "state", "*.status")):
        try:
            with open(path, errors="replace") as f:
                logs.append((os.path.getmtime(path), os.path.basename(path)[:-7], f.read().split("\n")))
        except OSError:
            continue
    for mtime, task, lines in sorted(logs, key=lambda log: log[0]):
        whole = bool(mention.search(task))
        last = max((i for i, line in enumerate(lines) if line.strip()), default=-1)
        dated = [(i, int(m[1])) for i, line in enumerate(lines) if (m := re.match(r"[a-z-]+(?:\s*\[[^\]]*\])*?\s*\[at=([0-9]+)\]", line))]
        newest = {}
        for i, line in enumerate(lines):
            m = STATUS_LINE.match(line)
            if not m:
                continue
            lead = re.match(r"(?:\s*\[[a-z_]+=[^\]]*\])*\s*", m[3])[0]
            tags = dict(re.findall(r"\[([a-z_]+)=([^\]]*)\]", m[2] + lead))
            said = tags.get("key", "")
            sure = whole or (key and said.lower() == key) or bool(mention.search(said))
            text = plain(re.sub(r"^corr=\S+\s+", "", m[3][len(lead):]))
            if not text or not (sure or mention.search(text)):
                continue
            at = int(tags["at"]) if tags.get("at", "").isdigit() else times.get((task, line.split(":", 1)[1].strip()[:300])) or (mtime if i == last else 0)
            slot = said or f"#{i}"
            newest.pop(slot, None)
            when = ago(at) if at else ""
            if not at:
                after = max((t for j, t in dated if j < i), default=0)
                before = min((t for j, t in dated if j > i), default=mtime)
                when = around(after, before) if after and after <= before else ""
            newest[slot] = (sure, {"label": " · ".join(x for x in (task, m[1], when) if x), "summary": gist(text), "text": text})
        for sure, note in newest.values():
            (strong if sure else weak).append(note)
    known = terms(covered)
    newest = (strong or weak)[-MATE_LINES:][::-1]
    return [n for n in newest if len(terms(n["summary"])) < 4 or len(terms(n["summary"]) & known) < 0.6 * len(terms(n["summary"]))]


def wrap(text, width, indent="  "):
    return textwrap.wrap(text, width, initial_indent=indent, subsequent_indent=indent) or [indent]


def card(title, ref, qid):
    item = find(qid) if qid else None
    width = max(40, shutil.get_terminal_size((80, 24)).columns - 4)
    dim, bold, yellow, off = "\033[2m", "\033[1m", "\033[33m", "\033[0m"
    header = [f"{bold}  {title}{off}"] + ([f"{dim}  {ref}{off}"] if ref and ref not in title else []) + [""]
    details = item["details"] if item else context_lines(title)
    for d in details:
        if QUESTION.match(d) or OPTION.match(d) or RECOMMEND.match(d):
            continue
        header += [f"{dim}{ln}{off}" for ln in wrap(d, width)]
    if item and item["question"]:
        header += [""] + [f"{yellow}{bold}{ln}{off}" for ln in wrap("Your call: " + item["question"], width)]
        if item["recommend"]:
            label = next(o["label"] for o in item["options"] if o["letter"] == item["recommend"])
            header += [f"{yellow}{ln}{off}" for ln in wrap(f"Recommends ({item['recommend']}) {label}" + (f": {item['why']}" if item["why"] else ""), width)]
    options = item["options"] if item and item["question"] else []
    hint = "↑↓ pick a choice · type to add your words · Enter sends · Esc cancels" if options else "Enter sends to firstmate · Esc cancels"
    header += ["", f"{dim}  {hint}{off}"]
    rows = ["-\t✎  send only what I type"] if options else []
    for o in options:
        star = "  ★ recommended" if o["letter"] == item["recommend"] else ""
        rows.append(f"{o['letter']}\t({o['letter']}) {o['label']}" + (f" - {o['why']}" if o["why"] else "") + star)
    result = subprocess.run(
        ["fzf", "--disabled", "--print-query", "--layout=reverse", "--no-sort", "--ansi", "--wrap", "--header-first",
         "--header", "\n".join(header), "--delimiter", "\t", "--with-nth", "2..", "--prompt", "  › ",
         "--pointer", "▶", "--info", "hidden", "--no-scrollbar", "--border", "none", "--color", "header:-1",
         *([] if options else ["--no-separator"])],
        input="\n".join(rows), stdout=subprocess.PIPE, text=True)
    if result.returncode not in (0, 1):
        return
    out = result.stdout.split("\n")
    words = out[0].strip() if out else ""
    pick = out[1].split("\t", 1)[0] if len(out) > 1 and out[1] else "-"
    try:
        if item and item["question"]:
            if pick == "-" and not words:
                return
            answer(qid, item["fp"], "" if pick == "-" else pick, words)
        elif words:
            about = f"{title} ({ref})" if ref else title
            send(f"Captain, about {about}: {words}")
        else:
            return
        print(f"\n  \033[32mSent to firstmate.\033[0m")
        time.sleep(0.7)
    except SystemExit as error:
        print(f"\n  \033[31m{error}\033[0m\n  {dim}Press any key.{off}")
        subprocess.run(["bash", "-c", "read -r -n1 -s"])


def card_plain(text):
    """Text from firstmate for the card: no links, chips or hotkeys of its own."""
    return plain(text).replace("[", "［").replace("]", "］").replace("{{", "{ {").replace("}}", "} }").replace("`", "'")


def card_md(title, ref, qid):
    """The answer/chat card as a rexpad list: firstmate's context pinned on top, each option its own row, the keys pinned below."""
    from fm_todo_action import act
    item = find(qid) if qid else None
    details = item["details"] if item else context_lines(title)
    out = ["# {pin:top}", f"- [ ] {{{{🚢 fm:green}}}} {card_plain(title)}"]
    if ref and ref not in title:
        out.append(f"  : {card_plain(ref)}")
    for d in details:
        if QUESTION.match(d) or OPTION.match(d) or RECOMMEND.match(d):
            continue
        out.append(f"  | {card_plain(d)}")
    options = item["options"] if item and item["question"] else []
    if item and item["question"]:
        out.append(f"  * Your call: {card_plain(item['question'])}")
    if options:
        ranked = sorted(options, key=lambda o: o["letter"] != item["recommend"])
        out += ["", f"# Options · {len(ranked)} {{blue}}"]
        for n, o in enumerate(ranked[:9], 1):
            best = o["letter"] == item["recommend"]
            tag = f"{{{{★ ({o['letter']}):green}}}}" if best else f"{{{{({o['letter']}):blue}}}}"
            out.append(f"- [ ] {tag} {card_plain(o['label'])}")
            why = item["why"] if best and item["why"] else o["why"]
            meta = " · ".join(x for x in ("recommended" if best else "", card_plain(why)) if x)
            if meta:
                out.append(f"  : {meta}")
            face = "green!" if best else ""
            chip = f"{{{{choose · {n}:{face}}}}}" if face else f"{{{{choose · {n}}}}}"
            out.append(f"  : [{chip}]({act('answer', qid=qid, fp=item['fp'], letter=o['letter'])} \"[{n}]\")")
    keys = "1-9 or Enter choose · i add a note, Enter sends it · Esc close" if options else "i write a note · Enter sends it to firstmate · Esc close"
    out += ["", "# {pin:bottom}", f"- [ ] {{{{keys:blue}}}} {keys}"]
    return "\n".join(out) + "\n"


def card_json(title, ref, qid):
    """The answer/chat card for `rexpad card`: the item's words as the body, then firstmate's questions or the item's own actions as choices."""
    from fm_todo_action import act
    item = find(qid) if qid else None
    asks = bool(item and item["question"])
    found = {"lines": [], "chips": [], "section": ""} if item else board_item(title)
    details = item["details"] if item else found["lines"]
    words = [plain(d) for d in details if not (QUESTION.match(d) or OPTION.match(d) or RECOMMEND.match(d))]
    needs = asks or found["section"].startswith("Needs you")
    spec = {"status": "Needs you" if needs else found["section"] or "Firstmate", "color": "yellow" if needs else "blue",
            "ref": plain(ref), "title": plain(title), "sections": [], "rows": [], "options": [],
            "send": card_send(title, ref, qid), "preview": card_preview(title, ref)}
    if words:
        posted = f"Firstmate · board posted {ago(os.path.getmtime(RAW_FILE))}" if item and os.path.exists(RAW_FILE) else "Firstmate"
        spec["sections"].append({"label": posted if item else "Why it is here", "text": "\n".join(words)})
    if asks and len(item["calls"]) > 1:
        spec["questions"], spec["submit"] = [], act("answers", qid=qid, fp=item["fp"])
        for n, call in enumerate(item["calls"], 1):
            best = next((o for o in call["options"] if o["letter"] == call["recommend"]), None)
            spec["questions"].append({
                "label": f"Question {n} of {len(item['calls'])}", "text": plain(call["question"]),
                "recommends": f"({best['letter']}) {plain(best['label'])}" + (f": {plain(call['why'])}" if call["why"] else "") if best else "",
                "options": call_options(call, lambda letter: letter, "key")})
    elif asks:
        call = item["calls"][0]
        spec["callout"] = {"label": "Your call", "text": plain(call["question"])}
        best = next((o for o in call["options"] if o["letter"] == call["recommend"]), None)
        if best:
            spec["rows"].append({"label": "Recommends", "text": f"({best['letter']}) {plain(best['label'])}" + (f": {plain(call['why'])}" if call["why"] else "")})
        spec["options"] = call_options(call, lambda letter: act("answer", qid=qid, fp=item["fp"], letter=letter), "url")
    else:
        item_call(spec, found["chips"], title, ref, qid)
        if len(spec["sections"]) > 1 and spec["sections"][0]["label"] == "Why it is here":
            del spec["sections"][0]
    names = names_of(title, ref, qid, item, details)
    spec["notes"] = mate_notes(names, " ".join(details))
    taken = {o.get("url") for o in spec["options"]}
    spec["facts"] = [f for f in card_facts(names, " ".join(details + [n["text"] for n in spec["notes"]])) if f["url"] not in taken]
    return json.dumps(spec)


def call_options(call, value, field):
    out = [{"key": o["letter"], "label": f"({o['letter']}) {plain(o['label'])}", "why": plain(o["why"]),
            "recommended": o["letter"] == call["recommend"], field: value(o["letter"])}
           for o in sorted(call["options"], key=lambda o: o["letter"] != call["recommend"])[:9]]
    return out + [{"key": DECLINE, "label": "Decline", "why": "no to every option; firstmate hears it with anything you type",
                   "recommended": False, field: value(DECLINE)}]


CHIP = re.compile(r'\[\{\{([^{}]*)\}\}\]\((\S+?)(?: "([^"]*)")?\)')
ACTIONS = {
    "resolve": ("Send firstmate to fix and reply", "it changes code where a thread is right, replies on each and resolves them"),
    "fixci": ("Send firstmate to fix CI", "it reads the failing checks, repairs them and pushes"),
    "merge": ("Merge it", "approvals and checks are in"),
    "retire": ("Ask firstmate to retire it", "it checks nothing is unpushed first"),
    "artifact": ("Open the artifact", "the scout's finished page"),
    "report": ("Open the report", "the scout's written findings"),
    "slack/hand": ("Hand it to firstmate", "it researches and drafts a reply for you to approve"),
    "slack/act:done": ("Mark it done", "it leaves the board"),
    "slack/act:skip": ("Skip it", "it leaves the board without an answer"),
    "slack/act:undo": ("Put it back", "it returns to the open list"),
    "seen": ("Mark as seen", "it leaves New for you"),
    "pane": ("Open the worker's pane", "see what it is doing or waiting on"),
    "edit": ("Open its worktree in the editor", ""),
    "wtdiff": ("Show its live diff", "everything it changed against the base, pushed or not"),
    "diff": ("Review the diff", ""),
    "review-diff": ("Review it in Hunk", "the diff with an agent beside it"),
    "start": ("Start the ticket", ""),
}
FIRST_CHOICE = ("resolve", "fixci", "merge", "retire", "artifact", "slack/hand")


def board_item(title):
    """An item as the board drew it: its text lines, its action chips and the section it sits under."""
    want = re.sub(r"\s+", " ", title).strip()
    for name in ("firstmate", "firstmate.work", "firstmate.tickets", "firstmate.outputs"):
        got = subprocess.run(["rexpad", "--list", name, "get"], capture_output=True, text=True)
        lines, section = got.stdout.split("\n"), ""
        for i, line in enumerate(lines):
            if line.startswith("# "):
                section = re.sub(r"\s*(·.*|\{.*)$", "", line[2:]).strip()
            m = re.match(r"^\s*(\* |- \[.\] )(.*)$", line)
            if not m or not want or want not in board_plain(m[2]):
                continue
            out, chips = [], []
            for sub in lines[i + 1:]:
                t = sub.strip()
                if not sub.startswith("  ") or t.startswith(("* ", "- [")):
                    break
                if t[:2] in ("| ", "> "):
                    out.append(board_plain(t[2:]))
                elif t[:2] == ": ":
                    chips += [(c[1], c[2], c[3] or "") for c in CHIP.finditer(t)]
            return {"lines": [ln for ln in out if ln], "chips": chips, "section": section}
    return {"lines": [], "chips": [], "section": ""}


def context_lines(title):
    return board_item(title)["lines"]


def item_call(spec, chips, title, ref, qid):
    """A board-made card's choices: every action the item offers on the board, the one that settles it first and recommended."""
    from fm_todo_action import ACT, act
    from urllib.parse import parse_qs, urlsplit
    choices, why_first = [], ""
    if qid.startswith("pr:"):
        why_first = pr_threads(spec, qid[3:])
    for chip, url, tip in chips:
        if not url.startswith(ACT + "/"):
            if url.startswith("https://") and "magenta." not in chip:
                host = urlsplit(url).netloc
                where = "Jira" if "atlassian" in host else "Slack" if "slack" in host else "GitHub" if "github" in host else host
                choices.append(("open", f"Open it in {where}", "", url))
            continue
        parts = urlsplit(url)
        path = parts.path.strip("/")
        if path == "chat":
            continue
        op = (parse_qs(parts.query).get("op") or [""])[0]
        known = ACTIONS.get(f"{path}:{op}" if op else path)
        tip = re.sub(r"^\[.\]\s*", "", tip)
        label, why = known or (re.sub(r"(:[a-z]*[!.]?)$", "", chip).rsplit(" ", 1)[0].capitalize(), tip)
        choices.append((path, label, why, url))
    if qid.startswith("jira:"):
        about = f"{title} ({ref})" if ref else title
        choices.append(("tell", "Have firstmate draft a reply", "it reads the ticket and proposes one for you to approve; nothing is posted",
                        act("tell", text=f"Captain, about {about}: read the thread and draft a reply for my approval. Post nothing.")))
    if not choices:
        return
    best = next((c for want in FIRST_CHOICE for c in choices if c[0] == want), choices[0])
    choices.sort(key=lambda c: c is not best)
    spec["callout"] = spec.get("callout") or {"label": "Your call", "text": "What do you want to do with this?"}
    spec["rows"].append({"label": "Recommends", "text": best[1] + (f": {why_first or best[2]}" if why_first or best[2] else "")})
    for n, (path, label, why, url) in enumerate(choices[:8]):
        spec["options"].append({"key": str(n + 1), "label": label, "why": why, "recommended": n == 0, "url": url})


THREADS = ("query($o:String!,$n:String!,$p:Int!){repository(owner:$o,name:$n){pullRequest(number:$p){reviewThreads(first:100){nodes{"
           "isResolved isOutdated path line comments(first:30){nodes{author{login} bodyText}}}}}}}")


def open_threads(repo, number):
    owner, _, name = repo.partition("/")
    env = {k: v for k, v in os.environ.items() if k not in ("GH_TOKEN", "GITHUB_TOKEN")}
    try:
        got = subprocess.run(["gh", "api", "graphql", "-f", f"query={THREADS}", "-f", f"o={owner}", "-f", f"n={name}", "-F", f"p={number}"],
                             capture_output=True, text=True, timeout=8, env=env)
        nodes = json.loads(got.stdout)["data"]["repository"]["pullRequest"]["reviewThreads"]["nodes"]
    except (OSError, ValueError, KeyError, TypeError, subprocess.TimeoutExpired):
        return []
    return [n for n in nodes if not n.get("isResolved") and (n.get("comments") or {}).get("nodes")]


def short(text, limit):
    text = " ".join(str(text or "").split())
    return text if len(text) <= limit else text[:limit - 1].rstrip() + "…"


def pr_threads(spec, pr):
    """Each open review thread on your PR as a section of the card; returns why sending firstmate is the pick."""
    repo, _, number = pr.partition("#")
    try:
        with open(os.path.join(LIBRARY, "my-prs.json")) as f:
            mine = any(f"{r.get('repo')}#{r.get('number')}" == pr for r in json.load(f) if isinstance(r, dict))
    except (OSError, ValueError):
        mine = False
    threads = open_threads(repo, number) if mine and number.isdigit() else []
    if not threads:
        return ""
    stale = sum(1 for t in threads if t.get("isOutdated"))
    for n, t in enumerate(threads[:8], 1):
        notes = t["comments"]["nodes"]
        who = lambda c: "@" + ((c.get("author") or {}).get("login") or "someone")
        where = (t.get("path") or "conversation").rsplit("/", 1)[-1] + (f":{t['line']}" if t.get("line") else "")
        label = f"Thread {n} · {who(notes[0])} · {where}" + (" · code changed since" if t.get("isOutdated") else "")
        text = short(notes[0].get("bodyText"), 420)
        if len(notes) > 1:
            text += f" · {len(notes) - 1} more, last from {who(notes[-1])}: {short(notes[-1].get('bodyText'), 160)}"
        spec["sections"].append({"label": label, "text": text})
    count = f"{len(threads)} review thread{'s' if len(threads) > 1 else ''}"
    spec["callout"] = {"label": "Your call", "text": f"{count} on #{number} are open and nobody is answering them. Who handles them?"}
    return (f"all {stale} sit on code that has changed since, so most need a reply and a resolve, not new code" if stale == len(threads)
            else "it reads each thread, fixes what is right, replies and resolves")


LIBRARY = os.path.expanduser("~/.local/state/lavish-library")
PREVIEWS = os.path.join(STATE, "previews")
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"


def library(name, default):
    try:
        with open(os.path.join(LIBRARY, name)) as f:
            return json.load(f)
    except (OSError, ValueError):
        return default


def artifact_of(keys):
    """The newest Lavish artifact titled with one of the tickets, and the Library's address."""
    try:
        base = open(os.path.join(LIBRARY, "public-url")).read().strip()
    except OSError:
        return None, ""
    hits = [a for a in library("catalog.json", {}).get("artifacts", []) if a.get("exists") and any(k in str(a.get("title") or "") for k in keys)]
    if not hits or not base:
        return None, ""
    return max(hits, key=lambda a: str(a.get("updated") or "")), base


def pr_fact(names, texts):
    """The item's pull request in one line: state, draft, checks and approvals as the Library last read them."""
    status = library("pr-status.json", {}).get("items", {})
    for number in sorted(names["prs"], key=int, reverse=True):
        said = re.search(rf"github\.com/([^/\s]+/[^/\s]+)/pull/{number}\b", texts)
        known = [k for k in status if k.endswith(f"#{number}")]
        repo = said[1] if said else known[0].rsplit("#", 1)[0] if len(known) == 1 else ""
        if not repo:
            continue
        st = status.get(f"{repo}#{number}") or {}
        checks = st.get("checks") or {}
        bits = [f"#{number}", st.get("label") or st.get("state") or "", "draft" if st.get("is_draft") else "",
                f"checks {checks['state']}" + (f", {checks['failed']} failed" if checks.get("failed") else "") if checks.get("state") else "",
                f"{st['approvals']} approval{'' if st['approvals'] == 1 else 's'}" if st.get("approvals") else "",
                "changes requested" if st.get("changes_requested") else ""]
        return {"key": "p", "label": "PR", "text": " · ".join(b for b in bits if b), "url": f"https://github.com/{repo}/pull/{number}"}
    return None


def report_fact(names, texts):
    """The newest report on this machine from a task the item names."""
    from fm_todo_action import act
    mention = mention_of(names)
    said = set(re.findall(r"\bdata/([A-Za-z0-9._-]+)/report\.md", texts))
    paths = [p for pattern in ("data/*/report.md", "data/remote-secondmates/*/data/*/report.md") for p in glob.glob(os.path.join(HOMES, pattern))]
    hits = [p for p in paths if os.path.basename(os.path.dirname(p)) in said or mention.search(os.path.basename(os.path.dirname(p)))]
    if not hits:
        return None
    path = max(hits, key=os.path.getmtime)
    return {"key": "r", "label": "Report", "text": f"{os.path.basename(os.path.dirname(path))} · written {ago(os.path.getmtime(path))}", "url": act("report", file=path)}


def card_facts(names, texts):
    """The evidence behind an item as one short row each, each opened by its own key."""
    art, base = artifact_of(names["tickets"])
    page = {"key": "l", "label": "Page", "text": plain(str(art.get("title") or "")), "url": f"{base}/open/{art.get('id')}"} if art else None
    return [f for f in (pr_fact(names, texts), report_fact(names, texts), page) if f]


def card_preview(title, ref):
    """The newest Lavish artifact for the item's ticket, screenshotted once per version through the Library's preview page."""
    art, base = artifact_of(TICKET.findall(f"{title} {ref}"))
    if not art:
        return None
    ident = str(art.get("id") or "")
    shot = os.path.join(PREVIEWS, re.sub(r"[^A-Za-z0-9_-]", "_", f"{ident}-{str(art.get('digest') or '')[:12]}") + ".png")
    if not os.path.exists(shot) and os.access(CHROME, os.X_OK):
        os.makedirs(PREVIEWS, exist_ok=True)
        try:
            subprocess.run([CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--window-size=1280,900",
                            f"--screenshot={shot}", f"{base}/preview/{ident}"], capture_output=True, timeout=15)
        except (OSError, subprocess.TimeoutExpired):
            pass
    if not os.path.exists(shot):
        return None
    return {"image": shot, "url": f"{base}/open/{ident}", "label": plain(str(art.get("title") or ""))}


def card_send(title, ref, qid):
    """Where Enter in the card's note goes: the call's answer with just the note, else a plain message about the item."""
    from fm_todo_action import act
    item = find(qid) if qid else None
    if item and item["question"]:
        return act("answer", qid=qid, fp=item["fp"], letter="")
    return act("say", title=title, ref=ref)


def board_plain(s):
    s = re.sub(r" \{#\d+\}$", "", s)
    s = re.sub(r"\t.*$", "", s)
    s = re.sub(r"\[([^\]]*)\]\([^)]*\)", r"\1", s)
    s = re.sub(r"\{\{([^{}]*?)(:[a-z]*[!.]?)?\}\}", r"\1", s)
    return s.replace("`", "").replace("**", "").strip()


def main(argv):
    cmd, args = (argv[0], argv[1:]) if argv else ("", [])
    if cmd == "card":
        return card(*(args + ["", "", ""])[:3])
    if cmd == "card-md":
        sys.stdout.write(card_md(*(args + ["", "", ""])[:3]))
        return
    if cmd == "card-json":
        print(card_json(*(args + ["", "", ""])[:3]))
        return
    if cmd == "card-send":
        print(card_send(*(args + ["", "", ""])[:3]))
        return
    if cmd == "show":
        print(json.dumps(find(args[0]) or {}, indent=2))
        return
    if cmd == "parse":
        with open(args[0]) if args else sys.stdin as f:
            print(json.dumps(list(parse(f.read()).values()), indent=2, ensure_ascii=False))
        return
    raise SystemExit("usage: fm_todo_ask.py card TITLE [REF] [QID] | show QID | parse [FILE]")


if __name__ == "__main__":
    main(sys.argv[1:])
