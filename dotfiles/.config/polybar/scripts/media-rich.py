#!/usr/bin/env python3
from __future__ import annotations
import subprocess, sys, time
CREAM="#e8d8c9"; SLATE="#4b607f"; ORANGE="#f3701e"; MUTED="#9aa4b2"
def run(*args:str)->str:
    try: return subprocess.run(args,text=True,stdout=subprocess.PIPE,stderr=subprocess.DEVNULL,timeout=1,check=False).stdout.strip()
    except Exception: return ''
def color(text:str,fg:str)->str: return f"%{{F{fg}}}{text}%{{F-}}"
def clock(s:float)->str: s=max(0,int(s)); return f"{s//60}:{s%60:02d}"
def marquee(text:str,width:int)->str:
    if len(text)<=width: return text[:width]
    scroll=text+'   •   '; off=int(time.time())%len(scroll); return (scroll+scroll)[off:off+width]
profile=sys.argv[1] if len(sys.argv)>1 else 'wide'
if profile not in {'wide','compact','narrow'}: profile='wide'
status=run('playerctl','status')
if not status:
    labels={'wide':'No active player','compact':'No media','narrow':'MEDIA -'}; print(color('MEDIA',SLATE),color(labels[profile],MUTED) if profile!='narrow' else ''); raise SystemExit(0)
artist=run('playerctl','metadata','xesam:artist'); title=run('playerctl','metadata','xesam:title'); text=' — '.join(x for x in (artist,title) if x) or 'Unknown track'; width={'wide':30,'compact':20,'narrow':14}[profile]; text=marquee(text,width)
try: pos=float(run('playerctl','position') or 0)
except ValueError: pos=0
try: length=float(run('playerctl','metadata','mpris:length') or 0)/1_000_000
except ValueError: length=0
ratio=0 if length<=0 else max(0,min(1,pos/length)); cells={'wide':8,'compact':4,'narrow':0}[profile]; filled=max(0,min(cells,int(round(ratio*cells)))) if cells else 0; progress='━'*filled+'─'*(cells-filled)
if status=='Playing': icon=['▶','▷'][int(time.time())%2]; ic=ORANGE
elif status=='Paused': icon='Ⅱ'; ic=CREAM
else: icon='■'; ic=MUTED
if profile=='wide': elapsed=f"{clock(pos)}/{clock(length)}" if length>0 else clock(pos); print(f"{color(icon,ic)} {color(text,CREAM)} {color(progress,SLATE)} {color(elapsed,MUTED)}")
elif profile=='compact': print(f"{color(icon,ic)} {color(text,CREAM)} {color(progress,SLATE)}")
else: print(f"{color(icon,ic)} {color(text,CREAM)}")
