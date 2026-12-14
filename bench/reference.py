"""Packet-level oracle independent of the RTL queue and arbiter implementation."""
from collections import defaultdict
from dataclasses import dataclass
from random import Random
from math import ceil

@dataclass(frozen=True)
class Packet:
    src:int
    dst:int
    due:int
    size:int
    vc:int
    tag:int

    def flit(self, seq, side):
        y,x=divmod(self.dst,side)
        return ((seq==0)<<31 | (seq==self.size-1)<<30 | y<<28 | x<<26 |
                self.tag<<6 | seq)

def workload(side,vcs,rate,hot,cycles,seed,file):
    packets={}
    rows=[]
    for src in range(side*side):
        rng=Random(seed*100+src)
        lines=[]
        for t in range(cycles):
            if rng.random()>=rate:
                continue
            dst=rng.randrange(side*side-1)
            dst+=dst>=src
            if rng.random()<0.5 and hot and src!=0:
                dst=0
            tag=len(packets)+1
            pkt=Packet(src,dst,t,rng.randint(2,6),len(lines)%vcs,tag)
            packets[tag]=pkt
            lines.append(f"{t} {pkt.flit(0,side):08x} {pkt.size} {pkt.vc}")
        rows.extend([str(len(lines)),*lines])
    file.write_text("\n".join(rows)+"\n")
    return packets

def legal(node,dest,side,adaptive):
    y,x=divmod(node,side)
    dy,dx=divmod(dest,side)
    if dx<x:
        return {3}
    allowed=set()
    if dx>x:
        allowed.add(2)
        if not adaptive:
            return allowed
    if dy!=y:
        allowed.add(int(dy>y))
    return allowed

def check(packets,side,vcs,adaptive,cycles,path):
    location={}
    arrivals={}
    last_time={}
    streams=defaultdict(list)
    locks={}
    routes=defaultdict(list)
    completed=set()
    injected=set()
    latency=[]
    queued=[]
    sent=0
    inside=0
    ejected=0
    overtakes=0
    max_tag=defaultdict(int)
    samples=[]
    total_flits=sum(p.size for p in packets.values())
    warm=cycles//5
    for row in path.read_text().splitlines():
        kind,t,node,word,*rest=row.split()
        t,node=int(t),int(node)
        if kind=="C":
            occ=node
            assert occ==inside and 0<=occ<=side*side*5*vcs*4,(t,occ,inside)
            inside+=sent-ejected
            assert int(rest[1])==ejected
            if warm<=t<cycles:
                samples.append((occ,int(word),*map(int,rest)))
            sent=ejected=0
            continue
        flit=int(word,16)
        tag=(flit>>6)&0xfffff
        seq=flit&63
        pkt=packets[tag]
        key=(tag,seq)
        assert seq<pkt.size and flit==pkt.flit(seq,side),("corrupt",row)
        if kind=="I":
            assert node==pkt.src and key not in injected and t>=pkt.due
            injected.add(key)
            sent+=1
            location[key]=node
            last_time[key]=t
            if seq==0:
                arrivals[tag]=t
            continue
        assert location[key]==node and last_time[key]<t,("duplicate or misroute",row)
        last_time[key]=t
        port=int(rest[0]) if kind=="H" else 4
        lane=(node,port,pkt.vc)
        assert locks.get(lane,(tag,0))==(tag,seq),("interleaved or out of order",row)
        if seq+1==pkt.size:
            locks.pop(lane,None)
        else:
            locks[lane]=(tag,seq+1)
        if kind=="H":
            assert port in legal(node,pkt.dst,side,adaptive),("illegal turn",row)
            routes[key].append(port)
            location[key]+=(-side,side,1,-1)[port]
        else:
            assert kind=="O" and pkt.dst==node and int(rest[0])==pkt.vc
            assert routes[key]==routes[tag,0],("body changed path",row)
            assert seq==len(streams[tag])
            streams[tag].append(flit)
            del location[key]
            ejected+=1
            if seq+1==pkt.size:
                assert tag not in completed
                completed.add(tag)
                latency.append(t-arrivals[tag])
                queued.append(t-pkt.due)
                flow=(pkt.src,pkt.dst,pkt.vc)
                overtakes+=tag<max_tag[flow]
                max_tag[flow]=max(tag,max_tag[flow])
    assert not locks and not location and inside==0 and completed==set(packets)
    assert len(injected)==total_flits and len(samples)==cycles-warm
    if not adaptive:
        assert not overtakes
    occupied,blocked,waiting,delivery,alt=map(sum,zip(*samples))
    scale=len(samples)*side*side
    return [len(packets),total_flits,round(sum(latency)/len(latency),3),
            sorted(latency)[ceil(len(latency)*.95)-1],round(sum(queued)/len(queued),3),
            round(delivery/scale,5),round(100*blocked/scale,3),round(100*waiting/scale,3),
            round(100*occupied/(scale*5*vcs*4),3),alt,overtakes,0,0,0]
