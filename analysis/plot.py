"""Regenerate the README chart with Python's standard library."""
from pathlib import Path
import csv

out=['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1000 420" font-family="DejaVu Sans,sans-serif" fill="#e5efff">',
     '<rect width="1000" height="420" rx="14" fill="#101d30"/>']
def label(x,y,value,size=15,align="middle"):
    out.append(f'<text x="{x}" y="{y}" font-size="{size}" text-anchor="{align}">{value}</text>')

def line(points,color,adaptive=False):
    dash='stroke-dasharray="7 5"' if adaptive else ''
    data=' '.join(f'{x:.2f},{y:.2f}' for x,y in points)
    out.append(f'<polyline points="{data}" fill="none" stroke="{color}" stroke-width="3" {dash}/>')
    for x,y in points:
        fill=color if adaptive else '#101d30'
        r=3 if adaptive else 6
        out.append(f'<circle cx="{x:.2f}" cy="{y:.2f}" r="{r}" fill="{fill}" stroke="{color}" stroke-width="2"/>')

with open("reports/results.csv") as fp:
    rows=[r for r in csv.DictReader(fp) if r['side']=='4' and r['vcs']=='2']
label(36,35,'4 × 4 mesh    /    2 VCs    /    4 slots per VC',20,'start')
for k,(metric,title,step) in enumerate([('throughput','Delivered flits per node per cycle',.15),('p95_latency','95th percentile latency in cycles',80)]):
    left=75+k*490
    label(left+190,116,title,18)
    for i in range(5):
        y=336-i*50
        label(left-13,y+5,f'{i*step:g}',14,'end')
        out.append(f'<path d="M{left} {y}h380" stroke="#364b67"/>')
    for j,rate in enumerate([.025,.075,.15,.225]):
        label(left+(rate-.025)*1900,363,rate,14)
    for hot,traffic in enumerate(['uniform','hotspot']):
        for adaptive,mode in enumerate(['XY','west-first']):
            color=[['#25dcc3','#80b4ff'],['#ffc45f','#ff8299']][hot][adaptive]
            points=[(left+(float(r['injection'])-.025)*1900,336-float(r[metric])*50/step)
                    for r in rows if r['traffic']==traffic and r['routing']==mode]
            assert len(points)==4
            line(points,color,adaptive)
            if k==0:
                x=36+240*(hot*2+adaptive)
                line([(x,70),(x+32,70)],color,adaptive)
                label(x+48,75,traffic.title()+' · '+mode,15,'start')
label(500,401,'Offered packets per source per cycle',17)
Path('reports/traffic.svg').write_text('\n'.join(out+['</svg>'])+'\n')
