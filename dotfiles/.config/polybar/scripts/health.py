#!/usr/bin/env python3
"""Responsive, stateful Polybar health widgets for Signalflare."""
from __future__ import annotations
import glob, json, os, re, shutil, subprocess, sys, time
from pathlib import Path
from typing import Any
CREAM="#e8d8c9"; SLATE="#4b607f"; ORANGE="#f3701e"; MUTED="#9aa4b2"; ALERT="#d75f5f"; GREEN="#7f9f7f"; BARS="▁▂▃▄▅▆▇█"
RUNTIME=Path(os.environ.get("XDG_RUNTIME_DIR","/tmp")); MONITOR=re.sub(r"[^A-Za-z0-9_.-]","_",os.environ.get("MONITOR","default")); STATE_DIR=RUNTIME/f"signalflare-health-{os.getuid()}-{MONITOR}"; STATE_DIR.mkdir(parents=True,exist_ok=True)
def color(text:str,fg:str)->str: return f"%{{F{fg}}}{text}%{{F-}}"
def state_path(name:str)->Path: return STATE_DIR/f"{name}.json"
def load(name:str)->dict[str,Any]:
    try: return json.loads(state_path(name).read_text())
    except Exception: return {}
def save(name:str,data:dict[str,Any])->None:
    p=state_path(name); t=p.with_suffix('.tmp'); t.write_text(json.dumps(data)); t.replace(p)
def history(name:str,value:float,length:int=8,extra:dict[str,Any]|None=None)->list[float]:
    data=load(name); values=[float(x) for x in data.get('history',[])][-length+1:]; values.append(max(0.0,value)); out={'history':values,'time':time.time()}; out.update(extra or {}); save(name,out); return values
def spark(values:list[float],max_value:float=100.0,cells:int=8)->str:
    if not values: values=[0.0]
    values=values[-cells:]
    if len(values)<cells: values=[values[0]]*(cells-len(values))+values
    return ''.join(BARS[min(7,int(round(max(0,min(1,v/max_value if max_value else 0))*7)))] for v in values)
def mini_bar(value:float,cells:int)->str:
    used=max(0,min(cells,int(round(value/100*cells)))); return '█'*used+'░'*(cells-used)
def threshold(v:float,w:float,c:float)->str: return ALERT if v>=c else ORANGE if v>=w else CREAM
def cpu_value()->float:
    nums=[int(x) for x in Path('/proc/stat').read_text().splitlines()[0].split()[1:]]; idle=nums[3]+(nums[4] if len(nums)>4 else 0); total=sum(nums); data=load('cpu-raw'); pt=int(data.get('total',total)); pi=int(data.get('idle',idle)); save('cpu-raw',{'total':total,'idle':idle}); dt=total-pt; di=idle-pi; return 0.0 if dt<=0 else max(0,min(100,100*(dt-di)/dt))
def memory_value()->float:
    info={}
    for line in Path('/proc/meminfo').read_text().splitlines(): k,v=line.split(':',1); info[k]=int(v.split()[0])
    total=info.get('MemTotal',1); avail=info.get('MemAvailable',info.get('MemFree',0)); return 100*(total-avail)/total
def disk_value()->float: u=shutil.disk_usage('/'); return 100*u.used/max(1,u.total)
def temperature_value()->float|None:
    vals=[]
    for name in glob.glob('/sys/class/thermal/thermal_zone*/temp'):
        try:
            raw=float(Path(name).read_text().strip()); v=raw/1000 if raw>500 else raw
            if 0<v<130: vals.append(v)
        except Exception: pass
    return max(vals) if vals else None
def default_interface()->str|None:
    try:
        out=subprocess.run(['ip','route','show','default'],text=True,stdout=subprocess.PIPE,stderr=subprocess.DEVNULL,timeout=1).stdout.split(); return out[out.index('dev')+1] if 'dev' in out else None
    except Exception: return None
def network_values()->tuple[float,float,str|None]:
    iface=default_interface()
    if not iface: return 0,0,None
    base=Path('/sys/class/net')/iface/'statistics'
    try: rx=int((base/'rx_bytes').read_text()); tx=int((base/'tx_bytes').read_text())
    except Exception: return 0,0,iface
    now=time.monotonic(); data=load(f'network-raw-{iface}'); elapsed=max(.001,now-float(data.get('time',now))); oldrx=int(data.get('rx',rx)); oldtx=int(data.get('tx',tx)); save(f'network-raw-{iface}',{'rx':rx,'tx':tx,'time':now}); return max(0,(rx-oldrx)/elapsed),max(0,(tx-oldtx)/elapsed),iface
def human_rate(value:float,short:bool=False)->str:
    units=['B','K','M','G']; i=0
    while value>=1024 and i<3: value/=1024; i+=1
    if short: return f"{value:.0f}{units[i]}" if value>=10 or i==0 else f"{value:.1f}{units[i]}"
    return f"{value:.0f}{units[i]}" if value>=100 else f"{value:.1f}{units[i]}" if value>=10 else f"{value:.2f}{units[i]}"
def battery_value()->tuple[float|None,str]:
    for name in sorted(glob.glob('/sys/class/power_supply/BAT*')):
        try: return float((Path(name)/'capacity').read_text().strip()),(Path(name)/'status').read_text().strip()
        except Exception: pass
    return None,'AC'
def show_metric(label:str,short_label:str,name:str,value:float,warning:float,critical:float,profile:str,max_value:float=100)->None:
    vals=history(name,value); fg=threshold(value,warning,critical)
    if profile=='wide': print(f"{color(label,SLATE if name!='disk' else ORANGE)} {color(spark(vals,max_value,8),fg)} {color(f'{value:2.0f}%',fg)}")
    elif profile=='compact': print(f"{color(short_label,SLATE if name!='disk' else ORANGE)}{color(spark(vals,max_value,4),fg)}{color(f'{value:.0f}',fg)}")
    else: print(color(f"{short_label}{value:.0f}",fg))
def show_cpu(profile:str)->None: show_metric('CPU','C','cpu',cpu_value(),70,90,profile)
def show_memory(profile:str)->None: show_metric('RAM','M','memory',memory_value(),75,90,profile)
def show_disk(profile:str)->None: show_metric('SSD','D','disk',disk_value(),80,92,profile)
def show_temperature(profile:str)->None:
    v=temperature_value()
    if v is None: print(color('T-',MUTED) if profile!='wide' else f"{color('TEMP',SLATE)} {color('n/a',MUTED)}"); return
    vals=history('temperature',v); fg=threshold(v,72,88)
    if profile=='wide': print(f"{color('TEMP',SLATE)} {color(spark(vals,100,8),fg)} {color(f'{v:.0f}°',fg)}")
    elif profile=='compact': print(f"{color('T',SLATE)}{color(spark(vals,100,3),fg)}{color(f'{v:.0f}°',fg)}")
    else: print(color(f"T{v:.0f}",fg))
def show_network(profile:str)->None:
    down,up,iface=network_values()
    if iface is None: print(color('NET offline',ALERT) if profile=='wide' else color('N-',ALERT)); return
    dh=history('net-down',down,extra={'iface':iface}); uh=history('net-up',up,extra={'iface':iface}); scale=max(1024.0,*(dh+uh))
    if profile=='wide': print(f"{color('↓',SLATE)}{color(spark(dh,scale,5),CREAM)} {human_rate(down)} {color('↑',ORANGE)}{color(spark(uh,scale,5),ORANGE)} {human_rate(up)}")
    elif profile=='compact': print(f"{color('↓',SLATE)}{color(spark(dh,scale,2),CREAM)}{human_rate(down,True)} {color('↑',ORANGE)}{color(spark(uh,scale,2),ORANGE)}{human_rate(up,True)}")
    else: print(f"{color('↓',SLATE)}{human_rate(down,True)} {color('↑',ORANGE)}{human_rate(up,True)}")
def show_battery(profile:str)->None:
    v,status=battery_value()
    if v is None: print(f"{color('AC',SLATE)}" if profile!='wide' else f"{color('AC',SLATE)} {color('desktop',MUTED)}"); return
    fg=ALERT if v<=15 and status=='Discharging' else ORANGE if v<=30 else CREAM; charging=status=='Charging'; frame='↯' if charging and int(time.time())%2 else 'B'
    if profile=='wide': print(f"{color('↯' if charging else 'BAT',ORANGE if charging else SLATE)} {color(mini_bar(v,5),fg)} {color(f'{v:.0f}%',fg)}")
    elif profile=='compact': print(f"{color(frame,ORANGE if charging else SLATE)}{color(mini_bar(v,3),fg)}{color(f'{v:.0f}',fg)}")
    else: print(f"{color(frame,ORANGE if charging else SLATE)}{color(f'{v:.0f}',fg)}")
def show_pulse(profile:str)->None:
    mem=memory_value(); disk=disk_value(); temp=temperature_value() or 0; crit=mem>=92 or disk>=95 or temp>=90; warn=mem>=80 or disk>=85 or temp>=75; frame=['·','•','●','•'][int(time.time())%4]; fg,label=(ALERT,'CRIT') if crit else (ORANGE,'WARN') if warn else (GREEN,'OK'); print(f"{color(frame,fg)} {color(label,fg)}" if profile!='narrow' else color(frame,fg))
def show_summary(profile:str)->None:
    c=cpu_value(); m=memory_value(); d=disk_value(); t=temperature_value() or 0; fg=ALERT if max(c,m,d)>=92 or t>=90 else ORANGE if max(c,m,d)>=80 or t>=75 else GREEN; pulse=['·','•','●','•'][int(time.time())%4]; print(f"{color(pulse,fg)} {color(f'C{c:.0f}',threshold(c,70,90))} {color(f'M{m:.0f}',threshold(m,75,90))} {color(f'D{d:.0f}',threshold(d,80,92))}")
def main()->int:
    mode=sys.argv[1] if len(sys.argv)>1 else 'pulse'; profile=sys.argv[2] if len(sys.argv)>2 else os.environ.get('PARROT_BAR_PROFILE','wide')
    if profile not in {'wide','compact','narrow'}: profile='wide'
    actions={'pulse':show_pulse,'cpu':show_cpu,'memory':show_memory,'disk':show_disk,'temperature':show_temperature,'network':show_network,'battery':show_battery,'summary':show_summary}; fn=actions.get(mode)
    if not fn: print(f'unknown health widget: {mode}',file=sys.stderr); return 2
    fn(profile); return 0
if __name__=='__main__': raise SystemExit(main())
