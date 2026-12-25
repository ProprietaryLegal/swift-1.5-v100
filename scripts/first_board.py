#!/usr/bin/env python3
"""first_board.py: the first four V100 with 32 GB that all reach each other by NVLink, as nvidia-smi numbers them."""
import itertools
import re
import subprocess
import sys


def smi(*arguments: str) -> str:
    run = subprocess.run(["nvidia-smi", *arguments], capture_output=True, text=True)
    if run.returncode:
        sys.exit(f"first_board.py: nvidia-smi failed: {(run.stdout + run.stderr).strip()[:300]}")
    return run.stdout


cards = []
for line in smi("--query-gpu=index,name,memory.total", "--format=csv,noheader,nounits").splitlines():
    index, name, memory = line.split(", ")
    if "V100" in name and memory.isdigit() and int(memory) > 30000:  # "[N/A]" is a card that does not answer
        cards.append(int(index))
rows = [re.sub(r"\x1b\[[0-9;]*m", "", line).split() for line in smi("topo", "-m").splitlines()]
links = {int(r[0][3:]): r[1:] for r in rows if len(r) > 1 and re.fullmatch(r"GPU\d+", r[0]) and not re.fullmatch(r"GPU\d+", r[1])}
for four in itertools.combinations(cards, 4):
    if all(links[a][b].startswith("NV") for a, b in itertools.combinations(four, 2)):
        print(",".join(map(str, four)))
        break
else:
    sys.exit(f"first_board.py: no four V100 with 32 GB on one NVLink board; {len(cards)} such cards are here")
