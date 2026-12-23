import json
from generate_levels import Block, Gate, solve_bfs

for path, ids in [
    (r"D:\GLYDO\data\levels\packs\pack_051_100.json", [51, 60, 75, 90, 100]),
    (r"D:\GLYDO\data\levels\packs\pack_101_150.json", [101, 105, 110, 112]),
]:
    doc = json.load(open(path, encoding="utf-8"))
    for lv in doc["levels"]:
        if lv["id"] not in ids:
            continue
        p = {(x, y) for x, y in lv["pillars"]}
        g = [Gate(x["side"], x["start"], x["length"], x["color"]) for x in lv["gates"]]
        b = [Block(x["id"], x["color"], tuple((cx, cy) for cx, cy in x["cells"]), tuple(x["origin"])) for x in lv["blocks"]]
        bfs = solve_bfs(lv["width"], lv["height"], p, g, b, max_states=15000, max_depth=18)
        real_opt = bfs[0] if bfs else ">18/unfound"
        print(f"L{lv['id']:03d} ({lv['width']}x{lv['height']}): stored_opt={lv['optimal_moves']:2d}  max_moves={lv['moves_max']:2d}  time={lv['time_limit']:3d}s  REAL_BFS_OPT={real_opt}  method={lv.get('solver_method')}")
