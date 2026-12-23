# GLYDO Level Generation Report — Batch 1-50

- **Total levels validated:** 50 / 50
- **Failures:** 0
- **Rejected candidates during generation:** 3231
- **Duplicate layout hashes:** 0
- **Board sizes:** {'4x4': 15, '5x5': 35}
- **Boss levels:** [10, 20, 30, 40, 50]
- **Tag counts:** {'trap': 41, 'hammer_friendly': 20, 'shared_gate': 31, 'swap_friendly': 6, 'time_tight': 26}

## Difficulty Curve (Per 10-Level Pack)
| Pack | Avg Optimal Moves | Avg Par Moves | Avg Difficulty | Board Size(s) |
|---|---|---|---|---|
| L1–L10 | 5.40 | 6.40 | 4.81 | 4x4 |
| L11–L20 | 9.20 | 10.20 | 6.97 | 4x4, 5x5 |
| L21–L30 | 11.80 | 12.80 | 8.30 | 5x5 |
| L31–L40 | 11.50 | 12.50 | 7.87 | 5x5 |
| L41–L50 | 12.50 | 13.50 | 8.21 | 5x5 |

## Sample Intro & Booster Flags
- **L1** (`4x4`, opt=3, diff=3.02): intro=`basic_slide`, booster=`None`, boss=`False`, tags=`[]`
- **L3** (`4x4`, opt=4, diff=3.78): intro=`two_colors`, booster=`None`, boss=`False`, tags=`[]`
- **L4** (`4x4`, opt=4, diff=3.9): intro=`None`, booster=`undo`, boss=`False`, tags=`[]`
- **L5** (`4x4`, opt=3, diff=3.14): intro=`blocking`, booster=`None`, boss=`False`, tags=`[]`
- **L7** (`4x4`, opt=7, diff=5.76): intro=`None`, booster=`hint`, boss=`False`, tags=`['trap']`
- **L8** (`4x4`, opt=7, diff=5.76): intro=`stone`, booster=`None`, boss=`False`, tags=`['trap']`
- **L10** (`4x4`, opt=10, diff=8.05): intro=`None`, booster=`restart`, boss=`True`, tags=`['trap']`
- **L12** (`4x4`, opt=8, diff=6.0): intro=`trap`, booster=`None`, boss=`False`, tags=`[]`
- **L15** (`4x4`, opt=5, diff=4.92): intro=`None`, booster=`hammer`, boss=`False`, tags=`[]`
- **L16** (`5x5`, opt=10, diff=7.72): intro=`shape_mix`, booster=`None`, boss=`False`, tags=`['trap']`
- **L20** (`5x5`, opt=9, diff=8.08): intro=`None`, booster=`swap`, boss=`True`, tags=`['trap', 'shared_gate']`
- **L25** (`5x5`, opt=10, diff=7.04): intro=`None`, booster=`freeze`, boss=`False`, tags=`['time_tight', 'trap', 'shared_gate', 'hammer_friendly']`
- **L30** (`5x5`, opt=12, diff=9.24): intro=`None`, booster=`None`, boss=`True`, tags=`['time_tight', 'trap', 'shared_gate']`
- **L40** (`5x5`, opt=12, diff=9.16): intro=`None`, booster=`None`, boss=`True`, tags=`['time_tight', 'trap', 'shared_gate']`
- **L50** (`5x5`, opt=14, diff=9.88): intro=`None`, booster=`None`, boss=`True`, tags=`['time_tight', 'trap', 'shared_gate']`
