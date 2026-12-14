"""Expected destination and words are calculated outside the SV testbench."""
from pathlib import Path
from reference import Packet

rows=[]
for i in range(160):
    src=i%4
    dst=(src+1+(i//4)%3)%4
    p=Packet(src,dst,0,1+i%8,(i//4)%2,i+1)
    for j in range(p.size):
        rows.append(f"{src} {dst} {p.vc} {p.flit(j,2):08x}")
Path("build/uvm.txt").write_text("\n".join(rows)+"\n")
