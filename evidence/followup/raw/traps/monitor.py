import subprocess,time,re,os
base=set()
def snap():
    out=subprocess.run(['ss','-tanp'],capture_output=True,text=True).stdout
    rows=set()
    for l in out.splitlines()[1:]:
        if 'LISTEN' in l: continue
        parts=l.split()
        rem=parts[4] if len(parts)>4 else ''
        local=parts[3] if len(parts)>3 else ''
        proc=re.search(r'users:\(\("([^"]+)",pid=(\d+)',l)
        proc=f"{proc.group(1)}:{proc.group(2)}" if proc else '?'
        if rem not in ('0.0.0.0:*','[::]:*',''): rows.add((local,rem,proc))
    return rows
for _ in range(3): base |= snap()
base_endpoints={(r[0],r[1],r[2]) for r in base}
log=open('conn-monitor.log','w',buffering=1)
log.write(f"START {time.strftime('%H:%M:%S')} baseline_rows={len(base)}\n")
seen=set(base); t0=time.time(); end=t0+65
while time.time()<end:
    cur=snap()
    for r in sorted(cur-seen):
        log.write(f"NEW {time.strftime('%H:%M:%S.%f')[:-3]} local={r[0]} remote={r[1]} proc={r[2]}\n")
    seen |= cur
    time.sleep(0.4)
log.write(f"END {time.strftime('%H:%M:%S')}\n")
