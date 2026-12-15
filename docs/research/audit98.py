"""Read-only triage for Zigu and 98wubi-tables@6b8b6fb. No downloads or product writes.

python3 docs/research/audit98.py /path/to/Wubi98-Unicode15.1.txt --top 3000
Add --csv to send a per-slot review queue to stdout. Statistics go to stderr.
"""
import argparse
import csv
import json
from collections import Counter
from pathlib import Path
import sys

RES = Path(__file__).resolve().parents[2] / "Sources/ZiguEngine/Resources"


def local_entries(top):
    curated = json.loads((RES / "wubi98_starter.json").read_text(encoding="utf-8"))
    preferred = {}
    for entry in curated["entries"]:
        preferred.setdefault(entry["char"], entry)
    entries = {}
    with (RES / "wubi98_full.tsv").open(encoding="utf-8") as stream:
        for line in stream:
            if not line.strip() or line.startswith("#"):
                continue
            char, _, code, _, labels, *_ = line.rstrip("\r\n").split("\t")
            if char in preferred:
                entry = preferred[char]
                code = entry["wubiFull"]
                roots = ["识" if step["isRecognitionCode"] else step["root"] for step in entry["steps"]]
                source = "starter"
            else:
                roots = labels.split()
                source = "tsv"
            entries.setdefault(char, (code.lower(), roots, source))
            if len(entries) == top:
                break
    return entries


def reference(path, wanted):
    """Keep only the requested characters. PUA identity is scoped to this revision."""
    with path.open("rb") as stream:
        encoding = "utf-16" if stream.read(2) in (b"\xff\xfe", b"\xfe\xff") else "utf-8-sig"
    matches = {}
    with path.open(encoding=encoding) as stream:
        for line in stream:
            char, sep, payload = line.strip().partition("\t")
            if not sep or char not in wanted:
                continue
            parts = payload.split("※,※")
            tokens = parts[0].removeprefix("[※").split("※")
            if len(parts) < 2 or not all(len(t) == 1 for t in tokens):
                raise ValueError(f"Unexpected data format for {char}")
            record = (parts[1].lower(), [f"U+{ord(t):04X}" for t in tokens])
            if char in matches and matches[char] != record:
                raise ValueError(f"Conflicting reference rows for {char}")
            matches[char] = record
    if not matches:
        raise ValueError("No matching rows. Use Wubi98-Unicode15.1.txt, not the full-code-only file.")
    return matches


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("reference", type=Path)
    parser.add_argument("--top", type=int, default=3000)
    parser.add_argument("--csv", action="store_true")
    args = parser.parse_args()
    if args.top < 1:
        parser.error("--top must be positive")
    entries = local_entries(args.top)
    baseline = reference(args.reference, entries)
    states, token_counts, door_labels = Counter(), Counter(), Counter()
    writer = csv.writer(sys.stdout)
    if args.csv:
        writer.writerow(["rank", "char", "source", "local", "baseline", "status", "offset0",
                         "key", "token", "local_label", "reviewed_role", "reviewed_label"])
    for rank, (char, (code, roots, source)) in enumerate(entries.items(), 1):
        ref, tokens = baseline.get(char, ("", []))
        if not ref:
            status = "missing"
        elif ref != code:
            status = "code_conflict"
        elif len(tokens) != len(code):
            status = "length_conflict"
        else:
            status = "needs_review"
        states[status] += 1
        base = [rank, char, source, code, ref, status]
        if status != "needs_review":
            if args.csv:
                writer.writerow(base + [""] * 6)
            continue
        for offset, (key, token) in enumerate(zip(code, tokens)):
            label = roots[offset] if offset < len(roots) else ""
            token_counts[token] += 1
            if token == "U+F0119":
                door_labels[label] += 1
            if args.csv:
                writer.writerow(base + [offset, key.upper(), token, label, "", ""])
    print(f"chars={len(entries)} states={dict(states)} slots={sum(token_counts.values())} "
          f"distinct_tokens={len(token_counts)} U+F0119={dict(door_labels)}", file=sys.stderr)


if __name__ == "__main__":
    main()
