from pathlib import Path
from subprocess import run
from itertools import product
from reference import workload,check
import csv

cycles=1600
base=Path("build")
trace=base/"offered.txt"
events=base/"events.txt"
with (base/"results.csv").open("w") as fp:
    writer=csv.writer(fp,lineterminator="\n")
    writer.writerow("side vcs traffic injection routing packets flits mean_latency p95_latency offered_latency throughput blocked_pct source_stall_pct buffer_pct alternate_cycles flow_overtakes loss duplicate flit_order_errors".split())
    for side,vcs,hot,rate in product([2,4],[1,2],[False,True],[.025,.075,.15,.225]):
        packets=workload(side,vcs,rate,hot,cycles,2027,trace)
        for adaptive in (False,True):
            cmd=[str(base/f"s{side}v{vcs}/Vtraffic"),f"+trace={trace}",f"+out={events}",f"+cycles={cycles}"]
            if adaptive:
                cmd.append("+adaptive")
            run(cmd,check=True,timeout=90,stdout=-1)
            data=check(packets,side,vcs,adaptive,cycles,events)
            row=[side,vcs,"hotspot" if hot else "uniform",rate,"west-first" if adaptive else "XY",*data]
            print(*row,flush=True)
            writer.writerow(row)
