import csv, re, subprocess
from pathlib import Path

with open("build/ppa.csv","w") as fp:
    w=csv.writer(fp,lineterminator="\n")
    w.writerow(["virtual_channels","depth","cell_area_um2","setup_slack_ns","period_estimate_ns"])
    for vc,d in [(1,2),(1,4),(1,8),(2,2),(2,8),(2,4)]:
        subprocess.run(["bash","physical/map.sh",str(vc),str(d)],check=True)
        log=Path("build/map.log").read_text()
        path=Path("build/path.rpt").read_text()
        area=float(re.findall(r"Chip area for module .*: ([.0-9]+)",log)[-1])
        slack=float(re.search(r"([-+.0-9]+)\s+slack \(",path)[1])
        w.writerow([vc,d,area,slack,round(10-slack,5)])
        Path(f"build/v{vc}d{d}.rpt").write_text(path)
