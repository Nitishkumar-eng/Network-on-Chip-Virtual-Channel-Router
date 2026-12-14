"""Run from the repository root after make test."""
from pathlib import Path
import sys
import subprocess
from graphlib import TopologicalSorter
from collections import defaultdict
sys.path.insert(0,"bench")
from reference import legal, Packet, check

def dependencies(side,adaptive):
    graph=defaultdict(set)
    step=(-side,side,1,-1)
    routes=0
    def visit(node,dest,prev=None):
        nonlocal routes
        if node==dest:
            routes+=1
            return
        for port in legal(node,dest,side,adaptive):
            nxt=node+step[port]
            edge=(node,nxt)
            graph[edge]
            if prev is not None:
                graph[edge].add(prev)
            visit(nxt,dest,edge)
    for src in range(side**2):
        for dst in range(side**2):
            if src!=dst:
                visit(src,dst)
    order=list(TopologicalSorter(graph).static_order())
    assert len(order)==4*side*(side-1)
    print(f"{side}x{side} {'west-first' if adaptive else 'XY'}: {routes} paths, {len(order)} channels, {sum(map(len,graph.values()))} dependencies, acyclic")

for s in (2,4):
    for policy in (0,1):
        dependencies(s,policy)
base=Path("build")
trace=base/"ordered.txt"
events=base/"ordered.log"
packets={}
rows=[]
for src in range(16):
    rows.append("24")
    for i in range(24):
        tag=len(packets)+1
        p=Packet(src,15-src,0,1+i%8,src%2,tag)
        rows.append(f"0 {p.flit(0,4):08x} {p.size} {p.vc}")
        packets[tag]=p
trace.write_text("\n".join(rows)+"\n")
subprocess.run(["build/s4v2/Vtraffic",f"+trace={trace}",f"+out={events}","+cycles=400"],check=True,stdout=-1)
result=check(packets,4,2,False,400,events)
assert result[-4:]==[0]*4
print(f"Ordered XY: {result[0]} packets, {result[1]} flits, no overtakes, loss, duplicates or intra-packet errors")
lines=events.read_text().splitlines()
i=next(i for i,l in enumerate(lines) if l.startswith("O ") and int(l.split()[3],16)>>30==2)
for name in ("loss","duplicate","order"):
    bad=lines.copy()
    if name=="loss":
        del bad[i]
    elif name=="duplicate":
        k=next(k for k,l in enumerate(lines) if l.startswith("I "))
        bad.insert(k,lines[k])
    else:
        j=next(j for j in range(i+1,len(lines)) if lines[j].startswith("O ") and
               (int(lines[j].split()[3],16)&0x3ffffff)==(int(lines[i].split()[3],16)&0x3ffffff)+1)
        a,b=bad[i].split(),bad[j].split()
        a[3],b[3]=b[3],a[3]
        bad[i],bad[j]=" ".join(a)," ".join(b)
    corrupted=base/f"{name}.log"
    corrupted.write_text("\n".join(bad)+"\n")
    try:
        check(packets,4,2,False,400,corrupted)
    except AssertionError:
        print(f"Rejected injected {name} error")
    else:
        raise RuntimeError(name)
