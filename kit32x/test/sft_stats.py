"""Summarize BlastEm's H_INT acknowledgements and subsequent SFT writes."""
import sys

events = []
for line in open(sys.argv[1], encoding="utf-8"):
    fields = {}
    for token in line.split()[1:]:
        if "=" in token:
            key, value = token.split("=", 1)
            fields[key] = int(value, 16 if key in ("old", "new") else 10)
    if line.startswith(("HINT_RAISE ", "HINT_CATCHUP ", "HINT_ACK ", "SFT_WRITE ")):
        events.append((line.split()[0], fields))

raises = [data for name, data in events if name == "HINT_RAISE"]
catchups = [data for name, data in events if name == "HINT_CATCHUP"]
acks = [(i, data) for i, (name, data) in enumerate(events) if name == "HINT_ACK"]
writes = [(i, data) for i, (name, data) in enumerate(events) if name == "SFT_WRITE"]

if not raises and not catchups and not acks and not writes:
    raise SystemExit("aucune trace H_INT/SFT : vérifier le patch BlastEm et la ROM")

print(
    f"H_INT observées: {len(raises)} HBlank + {len(catchups)} rattrapages; "
    f"acquittements Master: {len(acks)}"
)
print(f"Écritures SFT Master: {len(writes)}")

frame_acks = [
    data for name, data in events
    if name == "HINT_ACK" and data.get("v") == 0
]
frame_periods = [
    (later["sh2"] - earlier["sh2"]) & 0xFFFFFFFF
    for earlier, later in zip(frame_acks, frame_acks[1:])
]
if frame_periods:
    print(
        "Période mesurée entre H_INT ligne 0 (cycles SH2) : "
        f"min {min(frame_periods)}, max {max(frame_periods)}, "
        f"moyenne {sum(frame_periods) / len(frame_periods):.1f}"
    )

on_time = late = other = missing = skipped_vblank = 0
latencies = []
write_cursor = 0
for ack_number, (ack_index, ack) in enumerate(acks):
    if ack["v"] >= 223:
        skipped_vblank += 1
        continue

    while write_cursor < len(writes) and writes[write_cursor][0] <= ack_index:
        write_cursor += 1
    next_ack = (
        acks[ack_number + 1][0]
        if ack_number + 1 < len(acks)
        else len(events)
    )
    if write_cursor < len(writes) and writes[write_cursor][0] < next_ack:
        write = writes[write_cursor][1]
        write_cursor += 1
    else:
        write = None
    if write is None:
        missing += 1
        continue

    if write["v"] == ack["v"] and write["h"] >= 356:
        on_time += 1
        latencies.append(write["sh2"] - ack["sh2"])
    elif write["v"] == ack["v"] + 1 and write["h"] < 356:
        late += 1
    else:
        other += 1

print(
    "SFT après H_INT : "
    f"même HBlank={on_time}, ligne suivante déjà commencée={late}, "
    f"autre alignement={other}, sans écriture={missing}, "
    f"VBlank (pas d'écriture attendue)={skipped_vblank}"
)
if latencies:
    print(
        "Délai acquittement→SFT (cycles SH2) : "
        f"min {min(latencies)}, max {max(latencies)}, "
        f"moyenne {sum(latencies) / len(latencies):.1f}"
    )
